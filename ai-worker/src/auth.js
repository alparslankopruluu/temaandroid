// Firebase ID token verification with WebCrypto only.
// Checks: RS256 header with a known key id, signature against Google's securetoken public keys,
// audience in the allowed Firebase projects, matching issuer, expiry, issued-at and auth time.

export const GOOGLE_JWKS_URL =
  "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";
const MAX_TOKEN_LENGTH = 4096;
const CLOCK_SKEW_SECONDS = 60;
const UID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

export class AuthError extends Error {
  constructor(reason) {
    super(reason);
    this.name = "AuthError";
    this.reason = reason;
  }
}

export function base64UrlToBytes(value) {
  if (typeof value !== "string" || !/^[A-Za-z0-9_-]*$/.test(value)) throw new AuthError("malformed");
  const base64 = value.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

function decodeJSONSegment(segment) {
  try {
    const value = JSON.parse(new TextDecoder().decode(base64UrlToBytes(segment)));
    if (value === null || typeof value !== "object" || Array.isArray(value)) throw new Error("not an object");
    return value;
  } catch {
    throw new AuthError("malformed");
  }
}

/** Pure claim checks, exported for tests. Returns { uid, project }. */
export function checkClaims(payload, projects, nowSeconds) {
  const { aud, iss, exp, iat, sub } = payload;
  if (typeof aud !== "string" || !projects.includes(aud)) throw new AuthError("audience");
  if (iss !== `https://securetoken.google.com/${aud}`) throw new AuthError("issuer");
  if (typeof exp !== "number" || exp <= nowSeconds) throw new AuthError("expired");
  if (typeof iat !== "number" || iat > nowSeconds + CLOCK_SKEW_SECONDS) throw new AuthError("issued_at");
  const authTime = payload.auth_time;
  if (typeof authTime !== "number" || authTime > nowSeconds + CLOCK_SKEW_SECONDS) throw new AuthError("auth_time");
  if (typeof sub !== "string" || !UID_PATTERN.test(sub)) throw new AuthError("subject");
  return { uid: sub, project: aud };
}

/**
 * Verifies a Firebase ID token.
 * @param {string} token raw JWT
 * @param {{ projects: string[], nowSeconds?: number, getKey: (kid: string) => Promise<CryptoKey|null> }} options
 */
export async function verifyFirebaseToken(token, { projects, nowSeconds = Math.floor(Date.now() / 1000), getKey }) {
  if (typeof token !== "string" || token.length === 0 || token.length > MAX_TOKEN_LENGTH) {
    throw new AuthError("malformed");
  }
  const segments = token.split(".");
  if (segments.length !== 3) throw new AuthError("malformed");
  const [headerSegment, payloadSegment, signatureSegment] = segments;
  const header = decodeJSONSegment(headerSegment);
  if (header.alg !== "RS256") throw new AuthError("algorithm");
  if (typeof header.kid !== "string" || header.kid.length === 0) throw new AuthError("key_id");
  const payload = decodeJSONSegment(payloadSegment);
  const identity = checkClaims(payload, projects, nowSeconds);

  const key = await getKey(header.kid);
  if (!key) throw new AuthError("key_id");
  const signature = base64UrlToBytes(signatureSegment);
  const signed = new TextEncoder().encode(`${headerSegment}.${payloadSegment}`);
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, signed);
  if (!valid) throw new AuthError("signature");
  return identity;
}

/** Reads max-age from a Cache-Control header, bounded to [60 s, 6 h]. */
export function maxAgeSeconds(cacheControl) {
  const match = (cacheControl ?? "").match(/max-age=(\d+)/);
  const value = match ? Number(match[1]) : 3600;
  return Math.min(Math.max(value, 60), 6 * 3600);
}

/** Fetches and caches Google's signing keys for the isolate's lifetime, honouring Cache-Control max-age. */
export function googleKeyStore(fetchImpl = fetch) {
  let cache = { keys: new Map(), expiresAt: 0 };
  async function refresh(nowMs) {
    const response = await fetchImpl(GOOGLE_JWKS_URL, { cf: { cacheTtl: 3600 } });
    if (!response.ok) throw new Error(`jwks ${response.status}`);
    const body = await response.json();
    const keys = new Map();
    for (const jwk of body.keys ?? []) {
      if (jwk.kty !== "RSA" || typeof jwk.kid !== "string") continue;
      const key = await crypto.subtle.importKey(
        "jwk",
        { kty: "RSA", n: jwk.n, e: jwk.e, alg: "RS256", ext: true },
        { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
        false,
        ["verify"],
      );
      keys.set(jwk.kid, key);
    }
    cache = { keys, expiresAt: nowMs + maxAgeSeconds(response.headers.get("cache-control")) * 1000 };
  }
  let lastRefresh = 0;
  return async function getKey(kid) {
    const now = Date.now();
    // An unknown key id refreshes at most once a minute so forged ids cannot hammer Google.
    const unknownKid = !cache.keys.has(kid) && now - lastRefresh > 60_000;
    if (now >= cache.expiresAt || unknownKid) {
      lastRefresh = now;
      await refresh(now);
    }
    return cache.keys.get(kid) ?? null;
  };
}

// Pro check through RevenueCat's REST subscriber lookup. The app logs RevenueCat in with the Firebase
// UID, so the token's uid is the RevenueCat app user id. Only the public SDK key is used.

export const ENTITLEMENT = "pro";

export class EntitlementLookupError extends Error {
  constructor(reason) {
    super(reason);
    this.name = "EntitlementLookupError";
  }
}

/** Pure check on a v1 subscriber payload. */
export function entitlementActive(payload, nowMs, entitlement = ENTITLEMENT) {
  const item = payload?.subscriber?.entitlements?.[entitlement];
  if (!item || typeof item !== "object") return false;
  const expires = item.expires_date;
  if (expires === null) return true; // lifetime
  const grace = item.grace_period_expires_date;
  const latest = Math.max(Date.parse(expires ?? "") || 0, Date.parse(grace ?? "") || 0);
  return latest > nowMs;
}

export const LOOKUP_TIMEOUT_MS = 5000;

export async function isProSubscriber(uid, { apiKey, fetchImpl = fetch, nowMs = Date.now(), timeoutMs = LOOKUP_TIMEOUT_MS }) {
  if (typeof apiKey !== "string" || apiKey.length === 0) throw new EntitlementLookupError("unconfigured");
  let response;
  try {
    response = await fetchImpl(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
      headers: { authorization: `Bearer ${apiKey}`, accept: "application/json", "x-platform": "ios" },
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    throw new EntitlementLookupError("network");
  }
  if (!response.ok) throw new EntitlementLookupError(`status_${response.status}`);
  let payload;
  try {
    payload = await response.json();
  } catch {
    throw new EntitlementLookupError("decode");
  }
  return entitlementActive(payload, nowMs);
}

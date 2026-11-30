// Test helpers: an in-memory KV and a locally generated RSA key that signs Firebase-shaped tokens.

export class MemoryKV {
  constructor() {
    this.map = new Map();
    this.puts = [];
    this.failGet = false;
    this.failPut = false;
  }
  async get(key) {
    if (this.failGet) throw new Error("kv down");
    return this.map.has(key) ? this.map.get(key) : null;
  }
  async put(key, value, options) {
    if (this.failPut) throw new Error("kv down");
    this.puts.push({ key, value, options });
    this.map.set(key, value);
  }
  async delete(key) {
    this.map.delete(key);
  }
}

const encoder = new TextEncoder();

export function base64Url(input) {
  const bytes = typeof input === "string" ? encoder.encode(input) : new Uint8Array(input);
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export async function makeSigner() {
  const pair = await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true,
    ["sign", "verify"],
  );
  const kid = "test-key";
  async function sign(payload, header = { alg: "RS256", kid, typ: "JWT" }) {
    const head = base64Url(JSON.stringify(header));
    const body = base64Url(JSON.stringify(payload));
    const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", pair.privateKey, encoder.encode(`${head}.${body}`));
    return `${head}.${body}.${base64Url(signature)}`;
  }
  const getKey = async (requested) => (requested === kid ? pair.publicKey : null);
  return { sign, getKey, kid };
}

export function claims(nowSeconds, overrides = {}) {
  const project = overrides.aud ?? "screenmotion-dev";
  return {
    iss: `https://securetoken.google.com/${project}`,
    aud: project,
    auth_time: nowSeconds - 100,
    user_id: "user_123",
    sub: "user_123",
    iat: nowSeconds - 10,
    exp: nowSeconds + 3600,
    firebase: { sign_in_provider: "anonymous" },
    ...overrides,
  };
}

// Test helpers: Durable Object stand-ins, and a locally generated RSA key that signs Firebase-shaped tokens.

import { DailyLedger, UserLedger } from "../src/ledger.js";

const tick = () => new Promise((resolve) => setImmediate(resolve));

/** Async storage that yields on every call, so unserialized callers really interleave. */
export class MemoryStorage {
  constructor() {
    this.map = new Map();
  }
  async get(key) {
    await tick();
    return this.map.has(key) ? structuredClone(this.map.get(key)) : undefined;
  }
  async put(key, value) {
    await tick();
    this.map.set(key, structuredClone(value));
  }
  async delete(key) {
    await tick();
    return this.map.delete(key);
  }
  async list({ prefix = "" } = {}) {
    await tick();
    const keys = [...this.map.keys()].filter((key) => key.startsWith(prefix)).sort();
    return new Map(keys.map((key) => [key, structuredClone(this.map.get(key))]));
  }
  async deleteAll() {
    this.map.clear();
  }
  async getAlarm() {
    return this.alarmAt ?? null;
  }
  async setAlarm(time) {
    this.alarmAt = time;
  }
}

/**
 * Mirrors objects.js: every method runs one at a time, as blockConcurrencyWhile guarantees.
 * `serialized: false` gives the racy behaviour plain read-then-write storage would have.
 */
export function objectStub(ledger, { serialized = true } = {}) {
  let queue = Promise.resolve();
  return new Proxy({}, {
    get(_, method) {
      return (...args) => {
        if (!serialized) return ledger[method](...args);
        const run = queue.then(() => ledger[method](...args));
        queue = run.catch(() => {});
        return run;
      };
    },
  });
}

/** One stub per object name, as Durable Object ids work. */
export function objectNamespace() {
  const users = new Map();
  const daily = objectStub(new DailyLedger(new MemoryStorage()));
  return {
    users,
    userState: (_env, name) => {
      if (!users.has(name)) users.set(name, objectStub(new UserLedger(new MemoryStorage())));
      return users.get(name);
    },
    dailyCap: () => daily,
  };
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

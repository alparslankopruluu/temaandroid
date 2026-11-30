import assert from "node:assert/strict";
import { test } from "node:test";
import { createHandler } from "../src/index.js";
import { MemoryKV, claims, makeSigner } from "./helpers.js";

const NOW = new Date("2026-12-01T12:00:00Z");
const NOW_S = Math.floor(NOW.getTime() / 1000);
const JPEG = "/9j/" + "A".repeat(64);
const signer = await makeSigner();

function setup({ isPro = false, image = JPEG, cap = "100", proThrows = false, modelThrows = false } = {}) {
  const prompts = [];
  const handler = createHandler({
    getKey: signer.getKey,
    now: () => NOW,
    isPro: async () => {
      if (proThrows) throw new Error("rc down");
      return isPro;
    },
    runModel: async (prompt) => {
      prompts.push(prompt);
      if (modelThrows) throw new Error("model down");
      return image;
    },
  });
  const env = { QUOTA: new MemoryKV(), FIREBASE_PROJECTS: "screenmotion-dev,screenmotion-prod", DAILY_CAP: cap, FREE_TOTAL: "2", PRO_MONTHLY: "20" };
  return { handler, env, prompts };
}

async function request(handler, env, { path = "/v1/generate", method = "POST", body, token, headers = {} } = {}) {
  const auth = token ?? (await signer.sign(claims(NOW_S)));
  const init = { method, headers: { authorization: `Bearer ${auth}`, "content-type": "application/json", ...headers } };
  if (body !== undefined) init.body = typeof body === "string" ? body : JSON.stringify(body);
  const response = await handler(new Request(`https://ai.example${path}`, init), env);
  return { status: response.status, json: await response.json(), headers: response.headers };
}

const pick = { subject: "aurora", style: "photo", mood: "midnight" };

test("a free user generates twice and is then told the quota is reached", async () => {
  const { handler, env, prompts } = setup();
  const first = await request(handler, env, { body: pick });
  assert.equal(first.status, 200);
  assert.equal(first.json.contentType, "image/jpeg");
  assert.equal(first.json.width, 768);
  assert.equal(first.json.height, 1664);
  assert.deepEqual(first.json.quota, { plan: "free", limit: 2, used: 1, remaining: 1, resetsAt: null });
  assert.equal(first.headers.get("access-control-allow-origin"), null);
  assert.equal(first.headers.get("cache-control"), "no-store");
  assert.equal((await request(handler, env, { body: { ...pick, depth: true } })).json.quota.remaining, 0);
  const third = await request(handler, env, { body: pick });
  assert.equal(third.status, 429);
  assert.equal(third.json.error, "quota_exceeded");
  assert.equal(prompts.length, 2);
});

test("quota endpoint reports the plan and whether the service has room", async () => {
  const { handler, env } = setup({ isPro: true });
  const result = await request(handler, env, { path: "/v1/quota", method: "GET" });
  assert.equal(result.status, 200);
  assert.deepEqual(result.json, { plan: "pro", limit: 20, used: 0, remaining: 20, resetsAt: "2027-01-01T00:00:00.000Z", available: true });
});

test("missing, invalid or foreign tokens are unauthorized", async () => {
  const { handler, env } = setup();
  assert.equal((await request(handler, env, { body: pick, token: "nope" })).status, 401);
  const foreign = await signer.sign(claims(NOW_S, { aud: "other-project" }));
  assert.equal((await request(handler, env, { body: pick, token: foreign })).status, 401);
  const response = await handler(new Request("https://ai.example/v1/quota"), env);
  assert.equal(response.status, 401);
});

test("browser origins, oversized bodies, free text and wrong methods are refused", async () => {
  const { handler, env, prompts } = setup();
  assert.equal((await request(handler, env, { body: pick, headers: { origin: "https://evil.example" } })).status, 403);
  assert.equal((await request(handler, env, { body: "x".repeat(600) })).status, 413);
  assert.equal((await request(handler, env, { body: { ...pick, prompt: "anything" } })).status, 400);
  assert.equal((await request(handler, env, { body: "{not json" })).status, 400);
  assert.equal((await request(handler, env, { body: pick, headers: { "content-type": "text/plain" } })).status, 415);
  assert.equal((await request(handler, env, { method: "GET" })).status, 405);
  assert.equal((await request(handler, env, { path: "/v1/other", method: "GET" })).status, 404);
  assert.equal(prompts.length, 0);
});

test("the daily cap and a RevenueCat outage fail closed as busy", async () => {
  const capped = setup({ cap: "1" });
  assert.equal((await request(capped.handler, capped.env, { body: pick })).status, 200);
  const other = await signer.sign(claims(NOW_S, { sub: "user_456" }));
  const blocked = await request(capped.handler, capped.env, { body: pick, token: other });
  assert.equal(blocked.status, 503);
  assert.equal(blocked.json.error, "busy");

  const unset = setup({ cap: "" });
  assert.equal((await request(unset.handler, unset.env, { body: pick })).status, 503);
  assert.equal(unset.prompts.length, 0);

  const rc = setup({ proThrows: true });
  assert.equal((await request(rc.handler, rc.env, { body: pick })).status, 503);
  assert.equal(rc.prompts.length, 0);
});

test("a failed generation refunds the user's allowance", async () => {
  for (const options of [{ modelThrows: true }, { image: "not-an-image" }]) {
    const { handler, env } = setup(options);
    const failed = await request(handler, env, { body: pick });
    assert.equal(failed.status, 502);
    assert.equal(failed.json.error, "generation_failed");
    const quota = await request(handler, env, { path: "/v1/quota", method: "GET" });
    assert.equal(quota.json.remaining, 2);
  }
});

test("a parallel request from the same user is refused while one is running", async () => {
  const { handler, env } = setup();
  await env.QUOTA.put("lock:screenmotion-dev:user_123", "1");
  assert.equal((await request(handler, env, { body: pick })).status, 409);
});

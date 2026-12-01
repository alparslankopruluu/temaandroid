import assert from "node:assert/strict";
import { test } from "node:test";
import { createHandler, parseGenerateBody } from "../src/handler.js";
import { claims, makeSigner, objectNamespace } from "./helpers.js";

const NOW = Date.parse("2026-12-01T12:00:00Z");
const NOW_S = Math.floor(NOW / 1000);
const JPEG = "/9j/" + "A".repeat(64);
const signer = await makeSigner();
let counter = 0;
const newId = () => `req-${String(++counter).padStart(16, "0")}`;

function setup({ pro = true, image = JPEG, cap = "60", proThrows = false, modelThrows = false, modelDelay = 0, rateLimited = false } = {}) {
  const calls = { model: 0, revenuecat: 0 };
  const objects = objectNamespace();
  const state = { pro };
  const handler = createHandler({
    getKey: signer.getKey,
    now: () => NOW,
    userState: objects.userState,
    dailyCap: objects.dailyCap,
    rateLimit: async () => !rateLimited,
    lookupPro: async () => {
      calls.revenuecat += 1;
      if (proThrows) throw new Error("rc down");
      return state.pro;
    },
    runModel: async () => {
      calls.model += 1;
      if (modelDelay) await new Promise((resolve) => setTimeout(resolve, modelDelay));
      if (modelThrows) throw new Error("model down");
      return image;
    },
  });
  const env = { FIREBASE_PROJECTS: "screenmotion-dev,screenmotion-prod", DAILY_CAP: cap };
  return { handler, env, calls, state };
}

async function request(handler, env, { path = "/v1/generate", method = "POST", body, token, headers = {} } = {}) {
  const auth = token ?? (await signer.sign(claims(NOW_S)));
  const init = { method, headers: { authorization: `Bearer ${auth}`, "content-type": "application/json", ...headers } };
  if (body !== undefined) init.body = typeof body === "string" ? body : JSON.stringify(body);
  const response = await handler(new Request(`https://ai.example${path}`, init), env);
  return { status: response.status, json: await response.json(), headers: response.headers };
}

const pick = (requestId = newId()) => ({ subject: "aurora", style: "photo", mood: "midnight", requestId });

test("a Pro user generates at 880x1904 and the allowance counts down", async () => {
  const { handler, env } = setup();
  const first = await request(handler, env, { body: pick() });
  assert.equal(first.status, 200);
  assert.equal(first.json.contentType, "image/jpeg");
  assert.equal(first.json.width, 880);
  assert.equal(first.json.height, 1904);
  assert.deepEqual(first.json.quota, { plan: "pro", limit: 20, used: 1, remaining: 19, resetsAt: "2027-01-01T00:00:00.000Z" });
  assert.equal(first.headers.get("access-control-allow-origin"), null);
  assert.equal(first.headers.get("cache-control"), "no-store");
});

test("without Pro, generation is refused before any model call", async () => {
  const { handler, env, calls } = setup({ pro: false });
  const refused = await request(handler, env, { body: pick() });
  assert.equal(refused.status, 403);
  assert.equal(refused.json.error, "pro_required");
  assert.equal(calls.model, 0);
  const quota = await request(handler, env, { path: "/v1/quota", method: "GET" });
  assert.deepEqual(quota.json, { plan: "free", limit: 0, used: 0, remaining: 0, resetsAt: null, available: true });
});

test("parallel generate requests from one user produce one image and one charge", async () => {
  const { handler, env, calls } = setup({ modelDelay: 20 });
  const token = await signer.sign(claims(NOW_S));
  const results = await Promise.all(Array.from({ length: 10 }, () => request(handler, env, { body: pick(), token })));
  assert.equal(results.filter((r) => r.status === 200).length, 1);
  assert.equal(results.filter((r) => r.status === 409).length, 9);
  assert.equal(calls.model, 1);
  const quota = await request(handler, env, { path: "/v1/quota", method: "GET", token });
  assert.equal(quota.json.used, 1);
});

test("parallel users cannot exceed the global daily cap", async () => {
  const { handler, env, calls } = setup({ cap: "5", modelDelay: 5 });
  const tokens = await Promise.all(Array.from({ length: 12 }, (_, n) => signer.sign(claims(NOW_S, { sub: `user_${n}` }))));
  const results = await Promise.all(tokens.map((token) => request(handler, env, { body: pick(), token })));
  assert.equal(results.filter((r) => r.status === 200).length, 5);
  assert.equal(results.filter((r) => r.status === 503).length, 7);
  assert.equal(calls.model, 5);
  // Users turned away by the cap got their charge back.
  for (const [n, result] of results.entries()) {
    const quota = await request(handler, env, { path: "/v1/quota", method: "GET", token: tokens[n] });
    assert.equal(quota.json.used, result.status === 200 ? 1 : 0);
  }
});

test("a retry with the same request id returns the same image without charging again", async () => {
  const { handler, env, calls } = setup();
  const body = pick();
  const first = await request(handler, env, { body });
  const retry = await request(handler, env, { body });
  assert.equal(retry.status, 200);
  assert.equal(retry.json.image, first.json.image);
  assert.equal(retry.json.quota.used, 1);
  assert.equal(calls.model, 1);
});

test("RevenueCat is asked once and then cached; refresh=1 skips only a cached no", async () => {
  const { handler, env, calls, state } = setup({ pro: false });
  for (let n = 0; n < 4; n += 1) await request(handler, env, { path: "/v1/quota", method: "GET" });
  assert.equal(calls.revenuecat, 1);
  state.pro = true; // the user just bought Pro
  const fresh = await request(handler, env, { path: "/v1/quota?refresh=1", method: "GET" });
  assert.equal(fresh.json.plan, "pro");
  assert.equal(calls.revenuecat, 2);
  await request(handler, env, { path: "/v1/quota?refresh=1", method: "GET" });
  assert.equal(calls.revenuecat, 2, "a cached yes is trusted");
});

test("missing, invalid or foreign tokens are unauthorized", async () => {
  const { handler, env } = setup();
  assert.equal((await request(handler, env, { body: pick(), token: "nope" })).status, 401);
  const foreign = await signer.sign(claims(NOW_S, { aud: "other-project" }));
  assert.equal((await request(handler, env, { body: pick(), token: foreign })).status, 401);
  assert.equal((await handler(new Request("https://ai.example/v1/quota"), env)).status, 401);
});

test("origins, rate limits, oversized bodies, free text, bad ids and wrong methods are refused", async () => {
  const { handler, env, calls } = setup();
  assert.equal((await request(handler, env, { body: pick(), headers: { origin: "https://evil.example" } })).status, 403);
  assert.equal((await request(handler, env, { body: "x".repeat(600) })).status, 413);
  assert.equal((await request(handler, env, { body: { ...pick(), prompt: "anything" } })).status, 400);
  assert.equal((await request(handler, env, { body: { ...pick(), requestId: "short" } })).status, 400);
  assert.equal((await request(handler, env, { body: { subject: "aurora", style: "photo", mood: "calm" } })).status, 400);
  assert.equal((await request(handler, env, { body: "{not json" })).status, 400);
  assert.equal((await request(handler, env, { body: pick(), headers: { "content-type": "text/plain" } })).status, 415);
  assert.equal((await request(handler, env, { method: "GET" })).status, 405);
  assert.equal((await request(handler, env, { path: "/v1/other", method: "GET" })).status, 404);
  const limited = setup({ rateLimited: true });
  const response = await request(limited.handler, limited.env, { path: "/v1/quota", method: "GET" });
  assert.equal(response.status, 429);
  assert.equal(response.json.error, "rate_limited");
  assert.equal(calls.model, 0);
});

test("an unset daily cap and a RevenueCat outage fail closed as busy", async () => {
  const unset = setup({ cap: "" });
  assert.equal((await request(unset.handler, unset.env, { body: pick() })).status, 503);
  assert.equal(unset.calls.model, 0);
  const rc = setup({ proThrows: true });
  assert.equal((await request(rc.handler, rc.env, { body: pick() })).status, 503);
  assert.equal(rc.calls.model, 0);
});

test("a failed generation refunds the allowance", async () => {
  for (const options of [{ modelThrows: true }, { image: "not-an-image" }]) {
    const { handler, env } = setup(options);
    const failed = await request(handler, env, { body: pick() });
    assert.equal(failed.status, 502);
    assert.equal(failed.json.error, "generation_failed");
    const quota = await request(handler, env, { path: "/v1/quota", method: "GET" });
    assert.equal(quota.json.remaining, 20);
  }
});

test("request id validation", () => {
  assert.equal(parseGenerateBody({ subject: "fox", style: "photo", mood: "calm", requestId: "1B9D6BCD-BBFD-4B2D-9B5D-AB8DFBBD4BED" }).requestId,
    "1B9D6BCD-BBFD-4B2D-9B5D-AB8DFBBD4BED");
  assert.equal(parseGenerateBody({ subject: "fox", style: "photo", mood: "calm", requestId: "../../etc/passwd-xxxxx" }), null);
  assert.equal(parseGenerateBody({ subject: "fox", style: "photo", mood: "calm", requestId: 12 }), null);
});

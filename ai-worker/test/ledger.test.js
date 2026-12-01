import assert from "node:assert/strict";
import { test } from "node:test";
import { CHUNK_CHARS, DailyLedger, LOCK_MS, NOT_PRO_CACHE_MS, PRO_CACHE_MS, RESULT_TTL_MS, UserLedger } from "../src/ledger.js";
import { MemoryStorage, objectStub } from "./helpers.js";

const NOW = Date.parse("2026-12-10T12:00:00Z");
const rid = (n) => `request-${String(n).padStart(12, "0")}`;

function user({ serialized = true } = {}) {
  const storage = new MemoryStorage();
  return { storage, stub: objectStub(new UserLedger(storage), { serialized }) };
}

test("parallel reservations from one user: exactly one wins the lock and one generation is charged", async () => {
  const { stub } = user();
  const results = await Promise.all(Array.from({ length: 25 }, (_, n) => stub.reserve({ requestId: rid(n), limit: 20, nowMs: NOW })));
  assert.equal(results.filter((r) => r.status === "reserved").length, 1);
  assert.equal(results.filter((r) => r.status === "in_progress").length, 24);
  assert.equal((await stub.usage({ limit: 20, nowMs: NOW })).used, 1);
});

test("without serialization the same calls would race (why the Durable Object matters)", async () => {
  const { stub } = user({ serialized: false });
  const results = await Promise.all(Array.from({ length: 25 }, (_, n) => stub.reserve({ requestId: rid(n), limit: 20, nowMs: NOW })));
  assert.ok(results.filter((r) => r.status === "reserved").length > 1);
});

test("sequential generations stop at twenty a month and resume next month", async () => {
  const { stub } = user();
  for (let n = 0; n < 20; n += 1) {
    assert.equal((await stub.reserve({ requestId: rid(n), limit: 20, nowMs: NOW })).status, "reserved");
    await stub.complete({ requestId: rid(n), image: "/9j/x", contentType: "image/jpeg", nowMs: NOW });
  }
  const refused = await stub.reserve({ requestId: rid(20), limit: 20, nowMs: NOW });
  assert.equal(refused.status, "quota");
  assert.equal(refused.quota.remaining, 0);
  const january = Date.parse("2027-01-01T00:00:01Z");
  assert.equal((await stub.reserve({ requestId: rid(21), limit: 20, nowMs: january })).status, "reserved");
});

test("a refund reverses only its own charge, once", async () => {
  const { stub } = user();
  await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW });
  await stub.complete({ requestId: rid(1), image: "/9j/a", contentType: "image/jpeg", nowMs: NOW });
  await stub.reserve({ requestId: rid(2), limit: 20, nowMs: NOW });
  // A late refund for the finished first request must not erase anything.
  assert.equal(await stub.refund({ requestId: rid(1) }), false);
  assert.equal((await stub.usage({ limit: 20, nowMs: NOW })).used, 2);
  assert.equal(await stub.refund({ requestId: rid(2) }), true);
  assert.equal(await stub.refund({ requestId: rid(2) }), false);
  assert.equal((await stub.usage({ limit: 20, nowMs: NOW })).used, 1);
  assert.equal((await stub.reserve({ requestId: rid(3), limit: 20, nowMs: NOW })).status, "reserved", "refund released the lock");
});

test("a finished request is returned again for fifteen minutes without a charge", async () => {
  const { stub } = user();
  await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW });
  const image = "/9j/" + "Q".repeat(CHUNK_CHARS * 2 + 10);
  await stub.complete({ requestId: rid(1), image, contentType: "image/jpeg", nowMs: NOW });
  const again = await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW + 60_000 });
  assert.equal(again.status, "finished");
  assert.equal(again.image, image);
  assert.equal((await stub.usage({ limit: 20, nowMs: NOW })).used, 1);
  assert.equal(await stub.result(rid(1), NOW + RESULT_TTL_MS + 1), null);
  await stub.reserve({ requestId: rid(2), limit: 20, nowMs: NOW + RESULT_TTL_MS + 1 });
  assert.equal(await stub.result(rid(1), NOW), null, "expired chunks are purged");
});

test("a retry after a crashed attempt re-takes the expired lock without charging again", async () => {
  const { stub } = user();
  await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW });
  assert.equal((await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW + 1000 })).status, "in_progress");
  const retry = await stub.reserve({ requestId: rid(1), limit: 20, nowMs: NOW + LOCK_MS + 1 });
  assert.equal(retry.status, "reserved");
  assert.equal((await stub.usage({ limit: 20, nowMs: NOW })).used, 1);
});

test("Pro status is cached ten minutes, not-Pro two minutes", async () => {
  const { stub } = user();
  assert.equal(await stub.cachedPro(NOW), null);
  await stub.storePro(true, NOW);
  assert.equal(await stub.cachedPro(NOW + PRO_CACHE_MS - 1), true);
  assert.equal(await stub.cachedPro(NOW + PRO_CACHE_MS), null);
  await stub.storePro(false, NOW);
  assert.equal(await stub.cachedPro(NOW + NOT_PRO_CACHE_MS - 1), false);
  assert.equal(await stub.cachedPro(NOW + NOT_PRO_CACHE_MS), null);
});

test("the global daily cap admits exactly the cap under parallel load and fails closed", async () => {
  const daily = objectStub(new DailyLedger(new MemoryStorage()));
  const granted = await Promise.all(Array.from({ length: 150 }, () => daily.reserve({ day: "2026-12-10", cap: 60 })));
  assert.equal(granted.filter(Boolean).length, 60);
  assert.equal(await daily.open({ day: "2026-12-10", cap: 60 }), false);
  assert.equal(await daily.reserve({ day: "2026-12-11", cap: 60 }), true);
  assert.equal(await daily.reserve({ day: "2026-12-11", cap: 0 }), false);
  assert.equal(await daily.open({ day: "2026-12-12", cap: 0 }), false);
});

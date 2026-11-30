import assert from "node:assert/strict";
import { test } from "node:test";
import {
  CapError, allowance, dailyCapOpen, dayKey, monthKey, nextMonthStart, parseCap, parseCount, readAllowance,
  reserveDailySlot, usageKey, writeUsage,
} from "../src/quota.js";
import { entitlementActive } from "../src/revenuecat.js";
import { MemoryKV } from "./helpers.js";

const DEC = new Date("2026-12-31T23:30:00Z");
const JAN = new Date("2027-01-01T00:10:00Z");

test("free users get two generations in total", () => {
  assert.deepEqual(allowance({ isPro: false, used: 0, now: DEC }), { plan: "free", limit: 2, used: 0, remaining: 2, resetsAt: null });
  assert.equal(allowance({ isPro: false, used: 1, now: DEC }).remaining, 1);
  assert.equal(allowance({ isPro: false, used: 2, now: DEC }).remaining, 0);
  assert.equal(allowance({ isPro: false, used: 7, now: DEC }).remaining, 0);
  assert.equal(allowance({ isPro: false, used: 7, now: DEC }).used, 2);
});

test("Pro users get twenty per calendar month and the bucket rolls over", () => {
  const december = allowance({ isPro: true, used: 20, now: DEC });
  assert.equal(december.remaining, 0);
  assert.equal(december.resetsAt, "2027-01-01T00:00:00.000Z");
  assert.notEqual(usageKey({ project: "p", uid: "u", isPro: true, now: DEC }), usageKey({ project: "p", uid: "u", isPro: true, now: JAN }));
  assert.equal(usageKey({ project: "p", uid: "u", isPro: false, now: DEC }), usageKey({ project: "p", uid: "u", isPro: false, now: JAN }));
});

test("calendar keys use UTC", () => {
  assert.equal(monthKey(DEC), "2026-12");
  assert.equal(dayKey(JAN), "2027-01-01");
  assert.equal(nextMonthStart(new Date("2027-02-14T12:00:00Z")).toISOString(), "2027-03-01T00:00:00.000Z");
});

test("corrupt counters count as used up", () => {
  assert.equal(parseCount(null, 2), 0);
  assert.equal(parseCount("1", 2), 1);
  assert.equal(parseCount("-1", 2), 2);
  assert.equal(parseCount("abc", 20), 20);
});

test("usage round-trips through KV per project and user", async () => {
  const kv = new MemoryKV();
  await writeUsage(kv, { project: "screenmotion-prod", uid: "u1", isPro: true, now: DEC, used: 3 });
  assert.equal((await readAllowance(kv, { project: "screenmotion-prod", uid: "u1", isPro: true, now: DEC })).remaining, 17);
  assert.equal((await readAllowance(kv, { project: "screenmotion-dev", uid: "u1", isPro: true, now: DEC })).remaining, 20);
  assert.equal((await readAllowance(kv, { project: "screenmotion-prod", uid: "u1", isPro: true, now: JAN })).remaining, 20);
  assert.ok(kv.puts[0].options.expirationTtl > 31 * 24 * 3600);
});

test("the daily cap counts up, stops at the cap and fails closed", async () => {
  const kv = new MemoryKV();
  assert.equal(await reserveDailySlot(kv, { cap: 2, now: DEC }), 1);
  assert.equal(await reserveDailySlot(kv, { cap: 2, now: DEC }), 2);
  await assert.rejects(reserveDailySlot(kv, { cap: 2, now: DEC }), (e) => e instanceof CapError && e.reason === "reached");
  assert.equal(await reserveDailySlot(kv, { cap: 2, now: JAN }), 1);
  assert.equal(await dailyCapOpen(kv, { cap: 2, now: DEC }), false);

  await assert.rejects(reserveDailySlot(kv, { cap: 0, now: DEC }), (e) => e.reason === "unconfigured");
  await assert.rejects(reserveDailySlot(undefined, { cap: 5, now: DEC }), (e) => e.reason === "unconfigured");
  const broken = new MemoryKV();
  broken.failGet = true;
  await assert.rejects(reserveDailySlot(broken, { cap: 5, now: DEC }), (e) => e.reason === "storage");
  assert.equal(await dailyCapOpen(broken, { cap: 5, now: DEC }), false);
  const readOnly = new MemoryKV();
  readOnly.failPut = true;
  await assert.rejects(reserveDailySlot(readOnly, { cap: 5, now: DEC }), (e) => e.reason === "storage");
});

test("cap configuration parses strictly", () => {
  assert.equal(parseCap("300"), 300);
  assert.equal(parseCap(undefined), 0);
  assert.equal(parseCap("-4"), 0);
  assert.equal(parseCap("1.5"), 0);
  assert.equal(parseCap("lots"), 0);
});

test("RevenueCat entitlement check honours expiry, grace and lifetime", () => {
  const now = Date.parse("2026-12-01T00:00:00Z");
  const sub = (pro) => ({ subscriber: { entitlements: pro ? { pro } : {} } });
  assert.equal(entitlementActive(sub(null), now), false);
  assert.equal(entitlementActive(sub({ expires_date: "2026-12-20T00:00:00Z" }), now), true);
  assert.equal(entitlementActive(sub({ expires_date: "2026-11-20T00:00:00Z" }), now), false);
  assert.equal(entitlementActive(sub({ expires_date: "2026-11-20T00:00:00Z", grace_period_expires_date: "2026-12-02T00:00:00Z" }), now), true);
  assert.equal(entitlementActive(sub({ expires_date: null }), now), true);
  assert.equal(entitlementActive({}, now), false);
  assert.equal(entitlementActive({ subscriber: { entitlements: { other: { expires_date: null } } } }, now), false);
});

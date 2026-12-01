import assert from "node:assert/strict";
import { test } from "node:test";
import { allowance, dayKey, freeAllowance, monthKey, nextMonthStart, parsePositive } from "../src/quota.js";
import { entitlementActive } from "../src/revenuecat.js";

const DEC = new Date("2026-12-31T23:30:00Z");

test("Pro gets twenty per calendar month", () => {
  assert.deepEqual(allowance({ used: 3, limit: 20, now: DEC }), {
    plan: "pro", limit: 20, used: 3, remaining: 17, resetsAt: "2027-01-01T00:00:00.000Z",
  });
  assert.equal(allowance({ used: 20, limit: 20, now: DEC }).remaining, 0);
  assert.equal(allowance({ used: 25, limit: 20, now: DEC }).used, 20);
});

test("corrupt counters count as used up", () => {
  assert.equal(allowance({ used: -1, limit: 20, now: DEC }).remaining, 0);
  assert.equal(allowance({ used: "abc", limit: 20, now: DEC }).remaining, 0);
});

test("users without Pro have no allowance", () => {
  assert.deepEqual(freeAllowance(), { plan: "free", limit: 0, used: 0, remaining: 0, resetsAt: null });
});

test("calendar keys use UTC", () => {
  assert.equal(monthKey(DEC), "2026-12");
  assert.equal(dayKey(new Date("2027-01-01T00:10:00Z")), "2027-01-01");
  assert.equal(nextMonthStart(new Date("2027-02-14T12:00:00Z")).toISOString(), "2027-03-01T00:00:00.000Z");
});

test("cap configuration parses strictly", () => {
  assert.equal(parsePositive("60"), 60);
  assert.equal(parsePositive(undefined), 0);
  assert.equal(parsePositive("-4"), 0);
  assert.equal(parsePositive("1.5"), 0);
  assert.equal(parsePositive("lots"), 0);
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

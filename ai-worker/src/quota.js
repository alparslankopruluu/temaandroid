// Per-user allowances and the global daily cap, stored in Workers KV.
// Free: a lifetime total. Pro: a calendar-month bucket (UTC). Global: one counter per UTC day.

export const DEFAULT_LIMITS = Object.freeze({ freeTotal: 2, proMonthly: 20 });

export class CapError extends Error {
  constructor(reason) {
    super(reason);
    this.name = "CapError";
    this.reason = reason;
  }
}

export function monthKey(date) {
  return `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, "0")}`;
}

export function dayKey(date) {
  return `${monthKey(date)}-${String(date.getUTCDate()).padStart(2, "0")}`;
}

export function nextMonthStart(date) {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 1));
}

export function usageKey({ project, uid, isPro, now }) {
  return isPro ? `pro:${project}:${uid}:${monthKey(now)}` : `free:${project}:${uid}`;
}

/** Parses a stored counter; anything unexpected counts as fully used so errors never grant extra images. */
export function parseCount(raw, ceiling) {
  if (raw === null || raw === undefined) return 0;
  const value = Number(raw);
  if (!Number.isInteger(value) || value < 0) return ceiling;
  return value;
}

/** Pure allowance arithmetic. */
export function allowance({ isPro, used, now, limits = DEFAULT_LIMITS }) {
  const limit = isPro ? limits.proMonthly : limits.freeTotal;
  const clamped = Math.max(0, used);
  return {
    plan: isPro ? "pro" : "free",
    limit,
    used: Math.min(clamped, limit),
    remaining: Math.max(0, limit - clamped),
    resetsAt: isPro ? nextMonthStart(now).toISOString() : null,
  };
}

export async function readAllowance(kv, { project, uid, isPro, now, limits = DEFAULT_LIMITS }) {
  const ceiling = isPro ? limits.proMonthly : limits.freeTotal;
  const raw = await kv.get(usageKey({ project, uid, isPro, now }));
  return allowance({ isPro, used: parseCount(raw, ceiling), now, limits });
}

/** Records one generation for the user. Pro buckets expire after the month plus a margin. */
export async function writeUsage(kv, { project, uid, isPro, now, used }) {
  const options = isPro ? { expirationTtl: 40 * 24 * 3600 } : undefined;
  await kv.put(usageKey({ project, uid, isPro, now }), String(Math.max(0, used)), options);
}

/** Parses the configured daily cap. Missing or invalid configuration means zero: fail closed. */
export function parseCap(value) {
  const cap = Number(value);
  return Number.isInteger(cap) && cap > 0 ? cap : 0;
}

/**
 * Reserves one slot of the global daily cap. Throws CapError when the cap is reached, unset,
 * or KV cannot be read or written, so an outage never turns into unbounded spend.
 */
export async function reserveDailySlot(kv, { cap, now }) {
  if (!kv || cap <= 0) throw new CapError("unconfigured");
  const key = `global:${dayKey(now)}`;
  let count;
  try {
    count = parseCount(await kv.get(key), cap);
  } catch {
    throw new CapError("storage");
  }
  if (count >= cap) throw new CapError("reached");
  try {
    await kv.put(key, String(count + 1), { expirationTtl: 3 * 24 * 3600 });
  } catch {
    throw new CapError("storage");
  }
  return count + 1;
}

/** Whether today's cap still has room; used by the quota endpoint. Errors count as full. */
export async function dailyCapOpen(kv, { cap, now }) {
  if (!kv || cap <= 0) return false;
  try {
    return parseCount(await kv.get(`global:${dayKey(now)}`), cap) < cap;
  } catch {
    return false;
  }
}

/** Short per-user lock so one account cannot run parallel generations. KV's minimum TTL is 60 s. */
export async function acquireLock(kv, { project, uid }) {
  const key = `lock:${project}:${uid}`;
  if ((await kv.get(key)) !== null) return false;
  await kv.put(key, "1", { expirationTtl: 60 });
  return true;
}

export async function releaseLock(kv, { project, uid }) {
  await kv.delete(`lock:${project}:${uid}`);
}

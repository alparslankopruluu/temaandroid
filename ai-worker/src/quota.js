// Calendar and allowance arithmetic. Generation is Pro-only: 20 per UTC calendar month.

export const PRO_MONTHLY = 20;

export function monthKey(date) {
  return `${date.getUTCFullYear()}-${String(date.getUTCMonth() + 1).padStart(2, "0")}`;
}

export function dayKey(date) {
  return `${monthKey(date)}-${String(date.getUTCDate()).padStart(2, "0")}`;
}

export function nextMonthStart(date) {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 1));
}

/** Pro allowance for the month containing `now`. Corrupt counters count as used up. */
export function allowance({ used, limit, now }) {
  const count = Number.isInteger(used) && used >= 0 ? used : limit;
  return {
    plan: "pro",
    limit,
    used: Math.min(count, limit),
    remaining: Math.max(0, limit - count),
    resetsAt: nextMonthStart(now).toISOString(),
  };
}

/** What a user without Pro sees: nothing to spend until they subscribe. */
export function freeAllowance() {
  return { plan: "free", limit: 0, used: 0, remaining: 0, resetsAt: null };
}

/** Parses a configured positive integer. Missing or invalid means zero, which keeps the service closed. */
export function parsePositive(value) {
  const number = Number(value);
  return Number.isInteger(number) && number > 0 ? number : 0;
}

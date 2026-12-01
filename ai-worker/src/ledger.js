// Money-path state, written against a minimal async storage interface ({ get, put, delete }).
// In production each ledger lives inside a SQLite-backed Durable Object and every call runs inside
// blockConcurrencyWhile, so each method is one serialized read-modify-write. Nothing here touches KV.

import { allowance, monthKey } from "./quota.js";

export const LOCK_MS = 120_000;
export const RESULT_TTL_MS = 15 * 60_000;
export const PRO_CACHE_MS = 10 * 60_000;
export const NOT_PRO_CACHE_MS = 2 * 60_000;
export const CHUNK_CHARS = 1_000_000; // Durable Object values are limited to 2 MB each.

/** One object per Firebase project + UID: Pro cache, generation lock, monthly usage, finished images. */
export class UserLedger {
  constructor(storage) {
    this.storage = storage;
  }

  async cachedPro(nowMs) {
    const entry = await this.storage.get("pro");
    return entry && entry.until > nowMs ? entry.value : null;
  }

  async storePro(value, nowMs) {
    await this.storage.put("pro", { value: value === true, until: nowMs + (value ? PRO_CACHE_MS : NOT_PRO_CACHE_MS) });
  }

  async usage({ limit, nowMs }) {
    const now = new Date(nowMs);
    const used = (await this.storage.get(`used:${monthKey(now)}`)) ?? 0;
    return allowance({ used, limit, now });
  }

  /**
   * Atomically: return a finished image for this request id, refuse while another generation runs,
   * refuse when the month is used up, or charge one generation and take the lock.
   */
  async reserve({ requestId, limit, nowMs }) {
    await this.purge(nowMs);
    const finished = await this.result(requestId, nowMs);
    if (finished) return { status: "finished", ...finished };
    const lock = await this.storage.get("lock");
    if (lock && lock.until > nowMs) return { status: "in_progress" };
    const now = new Date(nowMs);
    const earlier = await this.storage.get(`charge:${requestId}`);
    if (earlier) {
      // A retry after a crashed attempt whose lock expired: already paid for, so do not charge again.
      await this.storage.put("lock", { requestId, until: nowMs + LOCK_MS });
      const used = (await this.storage.get(`used:${earlier.month}`)) ?? 0;
      return { status: "reserved", quota: allowance({ used, limit, now }) };
    }
    const month = monthKey(now);
    const used = (await this.storage.get(`used:${month}`)) ?? 0;
    if (used >= limit) return { status: "quota", quota: allowance({ used, limit, now }) };
    await this.storage.put(`used:${month}`, used + 1);
    await this.storage.put("lock", { requestId, until: nowMs + LOCK_MS });
    await this.storage.put(`charge:${requestId}`, { month });
    return { status: "reserved", quota: allowance({ used: used + 1, limit, now }) };
  }

  /** Reverses this request's own charge, at most once. Another request's charge is never touched. */
  async refund({ requestId }) {
    const charge = await this.storage.get(`charge:${requestId}`);
    if (charge) {
      const used = (await this.storage.get(`used:${charge.month}`)) ?? 0;
      await this.storage.put(`used:${charge.month}`, Math.max(0, used - 1));
      await this.storage.delete(`charge:${requestId}`);
    }
    await this.releaseLock(requestId);
    return Boolean(charge);
  }

  /** Keeps the finished image for retries with the same request id, then releases the lock. */
  async complete({ requestId, image, contentType, nowMs }) {
    const chunks = Math.ceil(image.length / CHUNK_CHARS);
    for (let index = 0; index < chunks; index += 1) {
      await this.storage.put(`result:${requestId}:${index}`, image.slice(index * CHUNK_CHARS, (index + 1) * CHUNK_CHARS));
    }
    const expires = nowMs + RESULT_TTL_MS;
    await this.storage.put(`result:${requestId}`, { contentType, chunks, expires });
    const index = (await this.storage.get("results")) ?? [];
    index.push({ requestId, expires, chunks });
    await this.storage.put("results", index);
    await this.storage.delete(`charge:${requestId}`);
    await this.releaseLock(requestId);
  }

  async result(requestId, nowMs) {
    const meta = await this.storage.get(`result:${requestId}`);
    if (!meta || meta.expires <= nowMs) return null;
    let image = "";
    for (let index = 0; index < meta.chunks; index += 1) {
      image += (await this.storage.get(`result:${requestId}:${index}`)) ?? "";
    }
    return { image, contentType: meta.contentType };
  }

  async releaseLock(requestId) {
    const lock = await this.storage.get("lock");
    if (lock && lock.requestId === requestId) await this.storage.delete("lock");
  }

  async purge(nowMs) {
    const index = (await this.storage.get("results")) ?? [];
    const keep = [];
    for (const entry of index) {
      if (entry.expires > nowMs) {
        keep.push(entry);
        continue;
      }
      await this.storage.delete(`result:${entry.requestId}`);
      for (let chunk = 0; chunk < entry.chunks; chunk += 1) await this.storage.delete(`result:${entry.requestId}:${chunk}`);
    }
    if (keep.length !== index.length) await this.storage.put("results", keep);
  }
}

/** One global object: generations started per UTC day. */
export class DailyLedger {
  constructor(storage) {
    this.storage = storage;
  }

  async reserve({ day, cap }) {
    if (!(cap > 0)) return false;
    const count = (await this.storage.get(`day:${day}`)) ?? 0;
    if (count >= cap) return false;
    await this.storage.put(`day:${day}`, count + 1);
    return true;
  }

  async open({ day, cap }) {
    if (!(cap > 0)) return false;
    return ((await this.storage.get(`day:${day}`)) ?? 0) < cap;
  }
}

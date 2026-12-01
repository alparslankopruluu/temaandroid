// SQLite-backed Durable Objects. Every RPC runs inside blockConcurrencyWhile, so each ledger call is
// one serialized transaction: parallel requests for the same user or day queue instead of racing.
// The per-user object also deletes expired images, charges and empty state on an alarm.

import { DurableObject } from "cloudflare:workers";
import { DailyLedger, UserObject } from "./ledger.js";

export class UserState extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.core = new UserObject(ctx.storage);
  }

  call(method, args) {
    return this.ctx.blockConcurrencyWhile(() => this.core.run(method, args, Date.now()));
  }

  alarm() {
    return this.ctx.blockConcurrencyWhile(() => this.core.alarm(Date.now()));
  }

  cachedPro(nowMs) { return this.call("cachedPro", [nowMs]); }
  storePro(value, nowMs) { return this.call("storePro", [value, nowMs]); }
  usage(options) { return this.call("usage", [options]); }
  reserve(options) { return this.call("reserve", [options]); }
  refund(options) { return this.call("refund", [options]); }
  complete(options) { return this.call("complete", [options]); }
  result(requestId, nowMs) { return this.call("result", [requestId, nowMs]); }
}

export class DailyCap extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.ledger = new DailyLedger(ctx.storage);
  }

  reserve(options) { return this.ctx.blockConcurrencyWhile(() => this.ledger.reserve(options)); }
  open(options) { return this.ctx.blockConcurrencyWhile(() => this.ledger.open(options)); }
  release(options) { return this.ctx.blockConcurrencyWhile(() => this.ledger.release(options)); }
}

# ScreenMotion AI Worker

Backend for AI Studio, the guided wallpaper generator in the iOS app. The app sends three curated ids
(subject, style, mood), a depth flag and a request id; the Worker owns the id-to-prompt tables in
`src/prompts.js`, so no user text ever reaches the model. **Generation is Pro-only** (a free trial counts).

## Model decision (2026-12-01)

**Cloudflare Workers AI, `@cf/black-forest-labs/flux-2-klein-9b`, rendered at 880×1904.**

- FLUX.2 [klein] 9B accepts `width`/`height` from 256 to 1920 px. 880×1904 (both multiples of 16, close to
  the iPhone 19.5:9 ratio) is close to the largest portrait at that ratio inside the limit. Cloudflare positions
  it as higher quality than the 4B variant; steps are fixed at 4, so latency is a few seconds.
- Price from the Workers AI pricing page: $0.015 for the first megapixel (1024×1024) plus $0.002 per
  further megapixel. 880×1904 = 1.60 MP, so **about $0.016 per image, at most $0.017** if partial
  megapixels are billed whole (≈1,545 neurons at $0.011 per 1,000).
- Alternatives considered: `flux-2-klein-4b` is cheaper but lower quality; `leonardo/lucid-origin`
  and `flux-2-dev` cost 4–5× more for a wallpaper shown at phone resolution; `flux-1-schnell` has no
  size control. fal is not needed, so there is no provider secret: the Worker uses the account's `AI` binding.

## API

Both endpoints require `Authorization: Bearer <Firebase ID token>` (dev or prod project). Responses are
JSON with `cache-control: no-store`. Requests carrying an `Origin` header (browsers) are refused; no
CORS headers are ever sent. Both endpoints are limited per IP (20 requests a minute).

| Endpoint | Request | Success |
|---|---|---|
| `GET /v1/quota[?refresh=1]` | – | `{"plan":"pro"\|"free","limit":20\|0,"used":0,"remaining":20,"resetsAt":ISO\|null,"available":true}` |
| `POST /v1/generate[?refresh=1]` | `{"subject":"aurora","style":"photo","mood":"midnight","depth":false,"requestId":"<uuid>"}` (≤512 bytes, `application/json`, no other keys) | `{"image":"<base64>","contentType":"image/jpeg","width":880,"height":1904,"quota":{…}}` |

Errors are `{"error":"<code>"}`: `unauthorized` 401, `pro_required` 403, `invalid_request` 400,
`payload_too_large` 413, `unsupported_media_type` 415, `in_progress` 409, `quota_exceeded` 429 (with
`quota`), `rate_limited` 429, `busy` 503 (daily cap reached, RevenueCat unavailable or unconfigured),
`generation_failed` 502 (allowance refunded).

`refresh=1` is sent by the app when its own purchase state says Pro; it skips a cached "not Pro" so a
fresh buyer is not held back. A cached "Pro" is always trusted for its 10 minutes.

## Rules

- **Identity:** RS256 signature against Google's securetoken JWKs (cached per isolate by `max-age`, unknown
  key ids refresh at most once a minute), `aud` in `FIREBASE_PROJECTS`, `iss = https://securetoken.google.com/<aud>`,
  `exp` in the future, `iat`/`auth_time` not in the future (60 s skew), `sub` 1–128 safe characters.
- **Pro:** `GET https://api.revenuecat.com/v1/subscribers/<uid>` with the public iOS SDK key and a 5 s
  timeout (the app logs RevenueCat in with the Firebase UID before calling). `pro` is active when
  `expires_date` is null or in the future, or the grace period has not ended. The answer is cached in the
  user's Durable Object: Pro for 10 minutes, not Pro for 2 minutes. A lookup failure answers `busy`.
- **Quota:** 20 generations per UTC calendar month per Firebase project + UID; `resetsAt` is the first of
  next month. Users without Pro get `pro_required` before any model call.
- **Serialized money path:** one SQLite-backed Durable Object per user (`UserState`) holds the Pro cache,
  the generation lock, the monthly counter, per-request charges and finished images; one global object
  (`DailyCap`) counts generations per UTC day. Every RPC runs inside `blockConcurrencyWhile`, so each
  check-and-update is one serialized step. There is no KV and no read-modify-write outside these objects.
- **Order of a generation:** finished image for this request id? return it free → Pro check → user object
  reserves (refuses if another generation is running or the month is used up, else charges one and takes
  a 2-minute lock) → daily object reserves a slot (refusal refunds the user) → model → on failure the
  request's own charge is refunded, on success the image is stored and the lock released.
- **Idempotent retries:** the finished image is kept in the user's object for 15 minutes under its request
  id (chunked under the 2 MB value limit) and returned again without a charge. A refund only reverses the
  charge recorded for its own request id, once. A retry after a crashed attempt re-takes the expired lock
  without charging again, but one charge runs the model at most twice; a third attempt is refunded and
  answered `retry_limit` (422).
- **Timely deletion:** every change schedules a Durable Object alarm for the next expiry. The alarm deletes
  images after 15 minutes, charge records after an hour, an expired lock or Pro cache and past months'
  usage, and deletes the object's storage once nothing is left.
- **Per-IP limit key:** the full IPv4 address, or the /64 network of an IPv6 address.
- **Global daily cap:** `DAILY_CAP` (60) generations per UTC day across all users. A missing or invalid
  value keeps the service closed. A slot is not returned when the model fails.
- **Privacy:** no `console` output, Workers observability off, prompts are never stored and images only
  for the 15-minute retry window inside the requesting user's object.

## Cost and how the cap bounds it

- 1,000 generations ≈ **$16–17** in Workers AI usage (≈1.55 M neurons). Durable Object requests
  (~7 per generation) and storage are negligible at this volume; SQLite-backed objects are available on
  the Workers Free plan, and Workers AI includes 10,000 free neurons a day (~6 images).
- With `DAILY_CAP = 60` the worst case is 60 × $0.017 ≈ **$1.02 per day, about $31 per month**, whatever
  traffic or abuse looks like. Change `DAILY_CAP` in `wrangler.jsonc` and redeploy to move the ceiling.
- Per user: 20 images a month, and only while Pro is active.

## Tests

```bash
cd ai-worker && node --test test/*.test.js
```

Node's built-in runner and WebCrypto only: locally generated RSA keys sign Firebase-shaped tokens, the
ledgers run on an in-memory storage that yields on every call, wrapped in a queue that mirrors
`blockConcurrencyWhile`; the model, RevenueCat and the rate limiter are injected fakes. No network access.
`ledger.test.js` also shows that the same calls without serialization would over-grant.

## Deploy (lead only, in this order)

1. `cd ai-worker`
2. `wrangler whoami` — confirm the ScreenMotion Cloudflare account (the same one as `screenmotion-legal`)
   and that Workers AI is enabled on it.
3. Check that no other Worker on the account uses rate-limit `namespace_id` `4701`; change it in
   `wrangler.jsonc` if one does.
4. `node --test test/*.test.js` — all tests pass.
5. `wrangler deploy` — this applies migration `v1`, which creates the SQLite-backed `UserState` and
   `DailyCap` Durable Object classes. No KV namespace or secret is needed. Note the
   `https://screenmotion-ai.<subdomain>.workers.dev` URL.
6. Smoke test without a token: `curl -s https://screenmotion-ai.<subdomain>.workers.dev/v1/quota`
   must return `{"error":"unauthorized"}` with status 401.
7. Set `AI_STUDIO_BASE_URL` in `project.yml` to that origin, run `xcodegen generate`, and build. With the
   value empty the app shows "AI Studio is coming soon".
8. On a device with a dev build and a sandbox Pro subscription, generate once and check `GET /v1/quota`
   shows `used: 1`; with no subscription, Generate must open the paywall.

The RevenueCat value in `wrangler.jsonc` is the public iOS SDK key that already ships in the app, not a
secret. If the owner prefers it out of the repository: `wrangler secret put REVENUECAT_PUBLIC_KEY` and remove
it from `vars`.

Optional hardening in the dashboard: a Workers AI spend alert.

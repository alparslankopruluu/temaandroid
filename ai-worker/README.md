# ScreenMotion AI Worker

Backend for AI Studio, the guided wallpaper generator in the iOS app. The app sends three curated ids
(subject, style, mood) and a depth flag; the Worker owns the id-to-prompt tables in `src/prompts.js`,
so no user text ever reaches the model.

## Model decision (2026-12-01)

**Cloudflare Workers AI, `@cf/black-forest-labs/flux-2-klein-9b`, rendered at 768×1664.**

- FLUX.2 [klein] 9B accepts `width`/`height` from 256 to 1920 px, so a native 768×1664 portrait
  (both multiples of 16, roughly the iPhone 19.5:9 ratio) is in range. Cloudflare positions it as
  higher quality than the 4B variant; steps are fixed at 4, so latency is a few seconds.
- Price from the Workers AI pricing page: $0.015 for the first megapixel plus $0.002 per further
  megapixel. 768×1664 = 1.28 MP, so **about $0.0156 per image** (≈1,418 neurons at $0.011 per 1,000).
- Alternatives considered: `flux-2-klein-4b` is ~$0.0023/image but lower quality; `leonardo/lucid-origin`
  (~$0.06/image) and `flux-2-dev` (~$0.08/image at 25 steps) cost 4–5× more for a wallpaper that iOS
  shows at phone resolution; `flux-1-schnell` has no size control. fal is not needed, so there is no
  provider secret: the Worker uses the account's own `AI` binding.
- The output is 768×1664; the app shows and saves it as is. If later we want 1170×2532 or larger,
  an upscale step can be added behind the same API without app changes.

## API

Both endpoints require `Authorization: Bearer <Firebase ID token>` (dev or prod project). Responses are
JSON with `cache-control: no-store`. Requests carrying an `Origin` header (browsers) are refused; no
CORS headers are ever sent.

| Endpoint | Request | Success |
|---|---|---|
| `GET /v1/quota` | – | `{"plan":"free"\|"pro","limit":2,"used":0,"remaining":2,"resetsAt":null\|ISO,"available":true}` |
| `POST /v1/generate` | `{"subject":"aurora","style":"photo","mood":"midnight","depth":false}` (≤512 bytes, `application/json`, no other keys) | `{"image":"<base64>","contentType":"image/jpeg","width":768,"height":1664,"quota":{…}}` |

Errors are `{"error":"<code>"}`: `unauthorized` 401, `invalid_request` 400, `payload_too_large` 413,
`unsupported_media_type` 415, `in_progress` 409, `quota_exceeded` 429 (with `quota`), `busy` 503
(daily cap reached, RevenueCat or KV unavailable), `generation_failed` 502 (allowance refunded).

## Rules

- **Identity:** RS256 signature against Google's securetoken JWKs (cached per isolate by `max-age`),
  `aud` in `FIREBASE_PROJECTS`, `iss = https://securetoken.google.com/<aud>`, `exp` in the future,
  `iat`/`auth_time` not in the future (60 s skew), `sub` 1–128 safe characters.
- **Pro:** `GET https://api.revenuecat.com/v1/subscribers/<uid>` with the public iOS SDK key (the app
  logs RevenueCat in with the Firebase UID). The `pro` entitlement is active when `expires_date` is
  null or in the future, or the grace period has not ended. A lookup failure answers `busy`; it never
  grants or charges anything.
- **Quotas (KV):** free = 2 generations in total per Firebase project + UID; Pro = 20 per UTC calendar
  month (`resetsAt` is the first of next month). Usage is counted before the model call and refunded
  if the model fails. A 60 s per-user lock blocks parallel requests.
- **Global daily cap:** `DAILY_CAP` generations per UTC day across all users. A missing or invalid
  cap, or a KV read/write error, closes the service (`busy`) instead of spending.
- **Privacy:** no `console` output, Workers observability off, prompts and images are never stored.
- **Known limit:** KV is eventually consistent, so two requests from the same user landing in
  different Cloudflare locations within ~60 s could each pass the checks. The worst case is a few extra
  images per user, and the global cap still bounds total spend. A Durable Object counter would make it
  exact if abuse shows up.

## Cost and how the cap bounds it

- 1,000 generations ≈ **$15.60** in Workers AI usage (1.42 M neurons), plus negligible Workers and KV
  operations (each generation is ~4 KV reads and ~4 writes; KV writes cost $5 per million).
- Requires the Workers Paid plan ($5/month), which includes 10,000 free neurons per day (~7 images).
- With `DAILY_CAP = 300` the worst case is 300 × $0.0156 ≈ **$4.70 per day, ~$141 per month**, whatever
  traffic or abuse looks like. Lower or raise `DAILY_CAP` in `wrangler.jsonc` and redeploy to change
  the ceiling. Per-user limits keep a single account to 2 (free) or 20 per month (Pro) images.

## Tests

```bash
cd ai-worker && node --test test/*.test.js
```

The tests use only Node's built-in runner and WebCrypto: locally generated RSA keys sign Firebase-shaped
tokens, an in-memory KV stands in for Workers KV, and the model and RevenueCat are injected fakes. No
network access is needed.

## Deploy (lead only, in this order)

1. `cd ai-worker`
2. `wrangler whoami` — confirm the ScreenMotion Cloudflare account (the same one as `screenmotion-legal`),
   and that it is on the Workers Paid plan with Workers AI enabled.
3. `wrangler kv namespace create screenmotion-ai-quota` — copy the printed `id` into
   `kv_namespaces[0].id` in `wrangler.jsonc`, replacing `REPLACE_WITH_KV_NAMESPACE_ID`, and commit it.
4. `node --test test/*.test.js` — all tests pass.
5. `wrangler deploy` — note the `https://screenmotion-ai.<subdomain>.workers.dev` URL.
6. Smoke test without a token: `curl -s https://screenmotion-ai.<subdomain>.workers.dev/v1/quota`
   must return `{"error":"unauthorized"}` with status 401.
7. Set `AI_STUDIO_BASE_URL` in `project.yml` (base settings, or per configuration) to that origin,
   run `xcodegen generate`, and build. With the value empty the app shows "AI Studio is coming soon".
8. On a device with a dev build, generate once and check `GET /v1/quota` shows `used: 1`.

No secret is needed. The RevenueCat value in `wrangler.jsonc` is the public iOS SDK key that already
ships in the app; the image model runs on the account's `AI` binding. If the owner later prefers to keep
the RevenueCat key out of the repository, it can be moved with `wrangler secret put REVENUECAT_PUBLIC_KEY`
and removed from `vars`.

Optional hardening the owner can do in the dashboard: a Workers AI spend alert, and a WAF rate-limit
rule on `/v1/generate` per IP.

# Wallpaper content pipeline (iOS 1.0.5 static library)

Builds the static wallpaper library served by the `content-worker/` Cloudflare Worker
(contract: "Wallpaper manifest v1" in `docs/plans/ios-1.0.5-expansion.md`). Everything here is
local and free except generation (step 2), which spends Wiro credit under the owner's
USD 25 cap. Nothing in `scripts/wallpapers/` uploads or deploys.

| Script | Does |
|---|---|
| `scripts/wallpapers/build_prompts.py` | writes `prompts.json` (480 prompts, deterministic) |
| `scripts/wallpapers/make_requests.py` | writes the exact Wiro request bodies (offline) |
| `scripts/wallpapers/make_placeholders.py` | synthetic sources for a dry run (offline) |
| `scripts/wallpapers/pipeline.py` | sources -> HEIC + thumbnails + review sheets + manifest |
| `scripts/wallpapers/validate.py` | checks the manifest and every file it references |

Tools: Python 3 standard library, `ffmpeg`/`ffprobe` (Homebrew), `sips` (macOS), `wrangler`
(already installed) for the deploy.

## Library

480 prompts, 48 per category (`space nature ocean city cars animals abstract minimal neon
anime`). 120 free (every fourth prompt in each category), 360 Pro; 60 in the `depth`
collection (6 per category); 41 true-black AMOLED pieces (tag `amoled`). Original subjects
only: no brands, logos, characters, real people, text or watermarks; every car prompt says
"generic unbadged". Light, palette and style rotate on different strides; a light or palette is
left out when the subject already names one, so prompts do not contradict themselves. To change
the list, edit `build_prompts.py`, append (never reorder: ids are positions) and re-run it.

## Run it

Pick a work folder outside the repo, e.g. `WC=~/wallpaper-work`. `OUT` below is
`content-worker/public/wallpapers/v1`.

1. **Requests** (free): `python3 scripts/wallpapers/make_requests.py --out $WC/requests`
   writes 20 batches of 25 `run_model` bodies. Pilot:
   `--ids w0001,w0009,w0056,w0103,w0151,w0193,w0199,w0247,w0295,w0343,w0391,w0439 --batch 12`
   (all ten categories, Depth w0001 and w0193, AMOLED w0343 and w0391).
2. **Generate** (paid, Wiro): run each body with `run_model` (`wait: false`), keep every task
   id, wait with `wait_for_task`, save the output as `$WC/src/<id>.<png|jpg>`. Read the first
   task's real cost with `get_task_price`, keep a running ledger, and stop before the cap.
3. **Process** (free, resumable):
   ```
   python3 scripts/wallpapers/pipeline.py --src $WC/src --work $WC/work \
       --out content-worker/public/wallpapers/v1 --release-date 2026-12-03
   ```
   Unchanged ids are skipped on re-runs; dates already in the manifest are never moved.
   Options: `--visible 300 --per-day 3 --heic-quality 75 --dup-threshold 5 --dup-rms 12
   --jobs N --force`. Summary: `$WC/work/summary.json`.
4. **Review**: `$WC/work/review/sheet-<category>.jpg` (one sheet per category, every accepted
   image, 12 across, 2400 px wide; ids in `sheets.txt`) and `$WC/work/review/review.html`
   (every id with flags and reasons). Delete a bad source from `$WC/src`, regenerate it
   (`make_requests.py --ids ...`) if the budget allows, and run step 3 again. A deleted source
   with no replacement drops out of the manifest.
5. **Validate**: `python3 scripts/wallpapers/validate.py content-worker/public/wallpapers/v1
   --today 2026-12-03` (exit 1 on any error; warns on orphan files and odd schedules).
6. **Deploy** (lead only): `npx wrangler deploy --config content-worker/wrangler.jsonc` from
   the repository root, on the machine that holds the media.

## Automatic checks (pipeline)

Rejected: source does not decode; under 20 KB; short side under 1000 px; aspect (w/h) outside
0.40-0.60; mostly blank (luma range under 12 or std-dev under 1 on a 1/16 sample); HEIC over
8 MB or thumbnail over 150 KB; near-duplicate of an earlier id (dHash within 5 bits **and**
colour-grid RMS within 12, counting only cells with content so different subjects on true
black are not matched). Flagged for a human: upscale above x1.6, AMOLED piece with under 40%
true black, every Depth item. Thumbnails take the best JPEG quality that lands at or under
55 KB.

Scheduling: accepted items interleave round-robin across categories; the first 300 get the
release date (day 0 = 2026-12-03), the rest three per day after it. Rejects shorten the tail
and leave no gaps. Re-running keeps existing dates; new or regenerated ids take the next free
slots.

## Review checklist: accept an image only if

- [ ] No text, letters, numbers, signage, logos, badges, emblems or watermark, even blurred.
- [ ] No recognisable brand design (car grilles, lamps, wheels), character, celebrity or
      trademarked landmark.
- [ ] No faces of realistic people; anime figures are seen from behind or tiny.
- [ ] Anatomy and structure hold up at full size: animal legs and eyes, wheels, horizons.
- [ ] Sharp at 100% on a 6.9" phone; no smeared texture, banding or JPEG blocks.
- [ ] Works as a wallpaper: the clock area (top quarter) and dock area (bottom ~12%) do not
      cut through a key detail; nothing important within 5% of the side edges.
- [ ] Depth items: one subject in the lower two thirds, top third calm enough for the clock.
- [ ] AMOLED items: background is true black, not dark grey.
- [ ] Fits its category and does not repeat a neighbour on the contact sheet.
- [ ] Nothing violent, sexual, scary for a 4+ rating, or culturally offensive.

## Hosting: Cloudflare Workers static assets

`content-worker/` is an assets-only Worker (no script, pattern of `legal-worker/`):
`wrangler.jsonc` points `assets.directory` at `public/`; `public/_headers` serves
`/wallpapers/v1/manifest.json` with `no-store` and `/wallpapers/v1/t/*`, `/f/*` with
`public, max-age=31536000, immutable`. Media is git-ignored; only `manifest.json` and
`_headers` are committed under `public/`. Because media is immutable, never replace a
published file: give a changed image a new id.

Expected public URLs after the deploy (account subdomain from the legal worker):
`https://screenmotion-content.kprl884.workers.dev/wallpapers/v1/manifest.json`, `.../t/<id>.jpg`,
`.../f/<id>.heic`. The app's `REMOTE_CONTENT_MANIFEST_URL` change is the integration worker's job.

Cloudflare limits to keep in mind (public docs): static asset requests are free and not
metered as Worker invocations; each asset may be at most 25 MiB; a Worker version may hold
20,000 assets on the free plan. 480 items = 960 files. Every deploy uploads `public/` as the
whole new version, so a deploy from a checkout without `f/` and `t/` would publish a library
with missing media: deploy only where the media lives, after `validate.py`.

## Dry run (synthetic placeholders)

Sources: `make_placeholders.py --bad` (480 seeded gradients with grain at 1456x3152, AMOLED
ids mostly black, plus four planted faults). Output went to a scratch folder, never to
`content-worker/`.

- Rejected exactly the four planted faults: blank (w0004), square (w0010), 400x866 (w0020),
  exact copy (w0030 of w0029). 476 accepted, 59 flagged (the Depth items, as designed).
- Schedule with `--release-date 2026-12-03`: 300 visible on 2026-12-03, then 3 a day to
  2027-01-31. `validate.py`: 0 errors, 0 warnings. A corrupted copy (unknown category, `../`
  path, bad colour, duplicate id) failed with 4 errors.
- Timing, 10 jobs: 123 s for 480 images (0.26 s each). A re-run with nothing changed skips
  every id. Ten category sheets at 2400x1732.
- Sizes: HEIC 634 MB (1.33 MB average, inflated by grain noise), thumbnails 8.9 MB, manifest
  72 KB. Calibration with eight of the app's illustrations at the same settings: HEIC
  0.41 MB. The thumbnail encoder targets 55 KB.
- `wrangler dev` on a scratch copy of the worker: manifest `no-store`, thumbnail and HEIC
  `immutable` with `image/jpeg` and `image/heic`, `_headers` itself not served. A missing
  media path returns 404 with the immutable header too, so never publish a manifest that
  names files the deploy does not include (`validate.py` checks this).

**Expected real library:** HEIC 0.4-2.0 MB per image, thumbnails about 50 KB, so roughly
0.2-1.0 GB for 480 items.

## Model and cost (Wiro)

**Model:** Wiro `bytedance/seedream-v4-5` (Seedream 4.5), `resolution: "4k"`,
`aspectRatio: "9:21"`, `maxImages: 1`, `watermark: "false"`. 4K at 9:21 is about 2.7k x 6.3k,
taller than 9:19.5, so the pipeline crops about 7% of the height and **downsizes** to
2160x4680: no upscaler, paid or local. Listed price: **$0.04 per output file**. Alternatives
seen on Wiro: `bytedance/seedream-5-5` ($0.028-$0.043 per run, but at most 2K, which would
need a x1.5 upscale) and `bytedance/seedream-v4` ($0.03, at most 1440x2560).

| | images | listed cost |
|---|---|---|
| Pilot | 12 | $0.48 |
| Full list | 480 | $19.20 |
| Pilot + full list | 492 | $19.68 |
| Left for regenerating rejects under the $25 cap | up to 133 | $5.32 |

Request body per id (`make_requests.py` writes all of them):

```json
{"model": "bytedance/seedream-v4-5",
 "params": {"prompt": "<prompts.json prompt>", "resolution": "4k", "aspectRatio": "9:21",
            "maxImages": 1, "watermark": "false"}}
```

**Status (2026-12-01):** not started. The first paid call (pilot id w0001) was refused by the
session's permission system, so no task was submitted and nothing was spent. The real price per
4K task has therefore not been confirmed with `get_task_price`. To proceed, allow
`mcp__wiro__run_model` for the session that runs the pilot (or run the pilot bodies from
`make_requests.py` by hand), then follow steps 2-6.

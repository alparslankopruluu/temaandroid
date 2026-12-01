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
| `scripts/wallpapers/selected-1.0.5.txt` | the 150 ids generated for 1.0.5 |
| `scripts/wallpapers/excluded-1.0.5.tsv` | ids rejected by human review, with the reason |
| `scripts/wallpapers/daily-1.0.5.txt` | the one-a-day release order from 2026-12-01 |
| `scripts/wallpapers/free-1.0.5.txt` | the free ids (3 per category, back catalogue); all others Pro |

Tools: Python 3 standard library, `ffmpeg`/`ffprobe` (Homebrew), `sips` (macOS), Pillow (only for
the labels on contact sheets), `wrangler` (already installed) for the deploy.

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
3. **Process** (free, resumable, about 30 s for 150 images with 8 jobs):
   ```
   python3 scripts/wallpapers/pipeline.py --src $WC/real --work $WC/run \
       --out content-worker/public/wallpapers/v1 --ids scripts/wallpapers/selected-1.0.5.txt \
       --exclude scripts/wallpapers/excluded-1.0.5.tsv --daily-order scripts/wallpapers/daily-1.0.5.txt \
       --free scripts/wallpapers/free-1.0.5.txt \
       --daily-from 2026-12-01 --visible 100
   ```
   Unchanged ids are skipped on re-runs; dates already in the manifest are kept (pass
   `--reschedule` only before the library is published). Other options: `--features '{...}'`,
   `--recipe standard` (empty string omits the key), `--heic-quality 75`, `--dup-threshold 10
   --dup-rms 20`, `--jobs N`, `--force`. Summary: `$WC/run/summary.json`.
4. **Review**: `$WC/run/review/sheet-<category>.jpg` (one labelled sheet per category: id and
   PRO/FREE/DEPTH/AMOLED, 8 across, from the final thumbnails), `qa.csv` (every id: status,
   reason, date, colour, black share, upper-third busyness, edge bands, tags after QA, near
   duplicates, bytes) and `review.html`. Check the risky sets at full resolution (cars: emblems,
   brand names, plates; street scenes: legible words, logos; faces, sideways images, collages).
   Put a failing id in `excluded-1.0.5.tsv` with the reason and run step 3 again; removing the
   line restores it.
5. **Validate**: `python3 scripts/wallpapers/validate.py content-worker/public/wallpapers/v1
   --today 2026-12-04 --daily-from 2026-12-01` (exit 1 on any error, including a missing file
   or two items on one day from `--daily-from`; warns on orphan files and the free share).
6. **Deploy** (lead only): `npx wrangler deploy --config content-worker/wrangler.jsonc` from
   the repository root, on the machine that holds the media.

## Automatic checks (pipeline)

Output: the source is centre-cropped to 9:19.5 without scaling. Seedream 4.5 9:21 4K gives
1789x4176; the full image is **1788x3876** (150 rows off top and bottom, one column off the right)
because `sips` writes HEIC only at even widths (it silently made 1788 wide files from a 1789 crop,
except for one near-black image). The manifest contract's 1789 should read 1788; the app does not
depend on the exact size. A source narrower than 1788 or shorter than 3876 is rejected: never
upscaled. Thumbnail 540x1170, best JPEG quality at or under 55 KB (about 49 KB on average).

Rejected: source does not decode; under 20 KB; aspect (w/h) outside 0.40-0.47; smaller than the
output; mostly blank (luma range under 12 or std-dev under 1); HEIC over 8 MB or thumbnail over
150 KB; a **uniform edge band** (3+ flat lines on a 270x585 sample, lighter than luma 24, ending in
a step of 12+ into the content), i.e. a frame or paper margin. Near-black bands are not frames:
they are the background of dark and AMOLED pieces. The detector cannot tell a flat white sky from
a mat that covers half the frame, so split frames still need the eye (w0342, w0340).

Re-tagged, never rejected: `amoled` stays only when at least 50% of the frame is true black (luma
10 or less); `depth` stays only when at most 6% of upper-third pixels show an edge (a neighbour
differs by more than 10 levels), calibrated on the 1.0.5 set by eye. Near-duplicate pairs (dHash
within 10 bits **and** colour-grid RMS within 20) are reported in `qa.csv`, not rejected.

Scheduling: the app's "Today's wallpaper" is the **first item in manifest order dated exactly
today** (`WallpaperRules.todays`) and the grid shows items dated today or earlier, newest first.
So every item gets its own day: the `--daily-order` ids (then any surplus) drop one per day from
`--daily-from`; the remaining `--visible` items, round-robin across categories, are dated one per
day backwards from the day before. Re-running keeps existing dates; new ids take the next free
day after the last one.

Manifest: `features` = `{"aiStudio": true, "iconThemes": false, "island": true}`;
`livePhotoRecipe` = `"standard"`, the name of `LivePhotoCompatibility.standard`, which
`WallpaperMotionRules.defaultRecipe` falls back to (a missing or unknown name maps there too).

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

**Real library (1.0.5):** HEIC 0.43 MB average at 1788x3876, thumbnails about 49 KB: 67 MB for
142 items.

## 1.0.5 build (2026-12-01)

150 real sources -> **142 items** (8 excluded by review: 5 cars with emblems or a real model's
design, a cafe with menu lettering and a person, two split frames). 100 dated 2026-08-23..11-30
(visible on release), 42 daily drops 2026-12-01..2027-01-11. Free 30/142 (21%): exactly 3 per
category, all in the back catalogue (`free-1.0.5.txt` overrides the `prompts.json` flags); every
daily drop is Pro and free for everyone on its own day. 44 Depth, 10 AMOLED after QA. Publish folder 67.2 MB
(HEIC 60.4 MB, 0.43 MB average, largest 1.07 MB; thumbnails 6.9 MB). `validate.py`: 0 errors,
0 warnings. `wrangler dev` (compatibility date 2026-09-20 works as is): manifest 200
`no-store` + CORS, `f/*.heic` 200 `image/heic` immutable, `t/*.jpg` 200 `image/jpeg` immutable,
`_headers` 404. Evidence (sheets, `qa.csv`, `report.md`) stays in the lead's scratch folder.

## Prompt lessons (Wiro seedream-v4-5, 4k, 9:21)

From the lead's run of 185 tasks:

- Output is 1789x4176 at $0.04 per image, about 15 s each. A task with `maxImages` above 1 and an
  enumerated prompt returns collages: generate one image per task.
- Never write "portrait" (it produced human faces twice) or "phone wallpaper" (it drew a fake
  phone interface). Tail that worked: "upright vertical composition, highly detailed, clean, no
  people, no text, no logos, no watermark, no user interface"; for minimal items replace "highly
  detailed" with "minimal".
- Depth clause that worked: "subject in the lower two thirds, upper third calm empty negative
  space". AMOLED clause: "on a pure black background, most of the frame pure black, deep blacks"
  (no hex code).
- Wide subjects (cars from the side, skylines, hill towns, herds) come out rotated sideways about
  one time in five. Add "the sky is at the top of the image and the ground at the bottom, level
  horizon", and ask for a front or three-quarter view with "wheels on the ground".
- "Generic unbadged" cars still come out as recognisable real models with emblems (5 of 15 cars
  were excluded in 1.0.5). Ask for "a futuristic science-fiction concept car of completely
  original design, smooth seamless bodywork, a full-width light bar, no grille, no emblem, no
  badge, no number plate, no lettering"; avoid "truck" with that wording (it drew a real pickup
  lookalike).
- Flat or "paper texture" illustration styles often return a framed poster with margins. Add
  "full-bleed image filling the whole frame edge to edge, no border, no frame, no paper margins";
  for pure-black minimal items, drawing them in code is more reliable (w0344, `moon.py`).
- "no people" is not fully reliable on abstract smoke or fashion-like prompts; add "abstract, no
  person, no human figure, no face".
- About 12% of first-pass images were rejected: budget for it.
- Network drops made MCP calls fail in bursts. A failed call was never charged, but check the task
  list before resubmitting so nothing is paid twice.

## Model and cost (Wiro)

**Model:** Wiro `bytedance/seedream-v4-5` (Seedream 4.5), `resolution: "4k"`,
`aspectRatio: "9:21"`, `maxImages: 1`, `watermark: "false"`. 4K at 9:21 is about 2.7k x 6.3k,
taller than 9:19.5; the real output is 1789x4176, which the pipeline crops to 1788x3876 without
scaling: no upscaler, paid or local. Listed price: **$0.04 per output file**. Alternatives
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

**Status (2026-12-01):** the lead generated 185 tasks (150 kept, provenance in the scratch
`map.tsv`) at $0.04 each; see "1.0.5 build" above for the processed library.

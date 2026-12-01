# Wallpaper content pipeline (iOS 1.0.5 static library)

Builds `remote-content/public/wallpapers/v1/` (contract: "Wallpaper manifest v1" in
`docs/plans/ios-1.0.5-expansion.md`). Everything here is local and free except step 2, which
spends money on fal and needs the lead's approval. Nothing in `scripts/wallpapers/` uploads or
deploys.

| Script | Does |
|---|---|
| `scripts/wallpapers/build_prompts.py` | writes `prompts.json` (480 prompts, deterministic) |
| `scripts/wallpapers/make_requests.py` | writes the exact fal request bodies (offline) |
| `scripts/wallpapers/make_placeholders.py` | synthetic sources for a dry run (offline) |
| `scripts/wallpapers/pipeline.py` | sources -> HEIC + thumbnails + review sheets + manifest |
| `scripts/wallpapers/validate.py` | checks the manifest and every file it references |

Tools: Python 3 standard library, `ffmpeg`/`ffprobe` (Homebrew), `sips` (macOS).

## Library

480 prompts, 48 per category (`space nature ocean city cars animals abstract minimal neon
anime`). 120 free (every fourth prompt in each category), 360 Pro; 60 in the `depth`
collection (6 per category); 41 true-black AMOLED pieces (tag `amoled`). Original subjects
only: no brands, logos, characters, real people, text or watermarks; every car prompt says
"generic unbadged". Light, palette and style rotate on different strides so neighbours differ.
To change the list, edit `build_prompts.py`, append (never reorder: ids are positions) and
re-run it.

## Run it

Pick a work folder outside the repo, e.g. `WC=~/wallpaper-work`.

1. **Requests** (free): `python3 scripts/wallpapers/make_requests.py --out $WC/requests`
   writes 20 batches of 25 `submit_jobs` request lists plus `upscale-template.json`.
2. **Generate** (paid, lead only): submit each batch to `bytedance/seedream/v5.5/text-to-image`,
   keep every job handle, wait for results, save each image as `$WC/src/<id>.png`. Run one
   batch first and review it before the other 19. Optional upscale pass: see "Estimate".
3. **Process** (free, resumable):
   ```
   python3 scripts/wallpapers/pipeline.py --src $WC/src --work $WC/work \
       --out remote-content/public/wallpapers/v1 --release-date YYYY-MM-DD
   ```
   Unchanged ids are skipped on re-runs; dates already in the manifest are never moved.
   Options: `--visible 300 --per-day 3 --heic-quality 75 --dup-threshold 5 --dup-rms 12
   --jobs N --force`. Output summary: `$WC/work/summary.json`.
4. **Review**: open `$WC/work/review/review.html` (every id with flags and reasons) and the
   contact sheets `$WC/work/review/sheet-<category>-NN.jpg` (ids in `sheets.txt`). Delete a
   bad source from `$WC/src`, regenerate it
   (`make_requests.py --ids w0012,w0040`) and run step 3 again.
5. **Validate**: `python3 scripts/wallpapers/validate.py remote-content/public/wallpapers/v1
   --today YYYY-MM-DD` (exit 1 on any error; warns on orphan files and odd schedules).
6. **Deploy** (lead only): `scripts/deploy-remote-themes.py` stages the whole
   `remote-content/public` folder, so it deploys the wallpapers too.

## Automatic checks (pipeline)

Rejected: source does not decode; under 20 KB; short side under 1000 px; aspect (w/h) outside
0.40-0.60; mostly blank (luma range under 12 or std-dev under 1 on a 1/16 sample); HEIC over
8 MB or thumbnail over 400 KB; near-duplicate of an earlier id (dHash within 5 bits **and**
6x13 colour-grid RMS within 12). Flagged for a human: upscale above x1.6, AMOLED piece with
under 40% true black, every Depth item.

Scheduling: accepted items interleave round-robin across categories; the first 300 get the
release date, the rest three per day after it. Rejects shorten the tail and do not leave
gaps. Re-running keeps existing dates; new or regenerated ids go to the next free slots.

## Review checklist: accept an image only if

- [ ] No text, letters, numbers, signage, logos, badges, emblems or watermark, even blurred.
- [ ] No recognisable brand design (car grilles, lamps, wheels), character, celebrity or real
      place landmark that reads as a specific trademark.
- [ ] No faces of realistic people; anime figures are seen from behind or tiny.
- [ ] Anatomy and structure hold up at full size: animal legs/eyes, wheels, hands, horizons.
- [ ] Sharp at 100% on a 6.9" phone; no smeared upscale texture, banding or JPEG blocks.
- [ ] Works as a wallpaper: the clock area (top quarter) and dock area (bottom ~12%) are not
      cut through a key detail; nothing important within 5% of the side edges.
- [ ] Depth items: one subject in the lower two thirds, top third calm enough for the clock.
- [ ] AMOLED items: background is true black, not dark grey.
- [ ] Fits its category and does not repeat a neighbour on the contact sheet.
- [ ] Nothing violent, sexual, scary for a 4+ rating, or culturally offensive.

## Hosting

`firebase.json`: `/wallpapers/v1/manifest.json` is `no-store`; `/wallpapers/v1/@(t|f)/**`
is `public, max-age=31536000, immutable`. Because media is immutable, never replace a
published file: give a changed image a new id. Media is git-ignored; only `manifest.json` and
`README.md` are committed (README is public once deployed).

**Deploy hazard:** Firebase Hosting replaces the entire site on every deploy. A theme deploy
from a checkout without `f/` and `t/` removes the whole library from the live site. Keep the
generated media in one place (or restore it) before any Hosting deploy.

Firebase Hosting quotas (public docs, checked 2026-12-01): no-cost tier 10 GB stored and
10 GB/month transfer, sites disabled after a short grace period when transfer runs out;
Blaze $0.026/GB stored and $0.15/GB transferred beyond those. Stored releases count toward
storage; set a release retention limit. The quota is per project, shared with the theme
catalog.

## Dry run (synthetic placeholders, 2026-12-01)

Sources: `make_placeholders.py --bad` (480 seeded gradients with grain at 1456x3152, AMOLED
ids mostly black, plus four planted faults). Output went to a scratch folder, not to
`remote-content/`.

- Rejected exactly the four planted faults: blank (w0004), square (w0010), 400x866 (w0020),
  exact copy (w0030 of w0029). 476 accepted, 59 flagged for review (Depth items, which is
  expected). An earlier colour-blind duplicate check falsely matched different subjects on
  true black; the check now compares only cells with content.
- Schedule with `--release-date 2026-12-15`: 300 visible on 2026-12-15, then 3 a day to
  2027-02-12 (59 days). `validate.py`: 0 errors, 0 warnings, in 0.7 s. A corrupted copy
  (unknown category, `../` path, bad colour, duplicate id) failed with 4 errors.
- Timing, 10 jobs: 107 s for 480 images (0.22 s each) on an idle Mac; 40 min on the same Mac
  when simulators from other sessions pushed load above 600. A re-run with nothing changed
  skips every id and takes 18 s, contact sheets included.
- Sizes: HEIC 634 MB (1.33 MB average, inflated by the grain noise), thumbnails 8.9 MB,
  manifest 80 KB. Calibration with eight of the app's illustrations at the same settings:
  HEIC 0.41 MB, thumbnail 0.12 MB.

**Expected real library:** HEIC 0.4-2.0 MB per image (illustration to detailed photo),
thumbnails about 0.12 MB, so roughly 0.25-1.0 GB for 480 items. That fits the 10 GB storage
quota with room for several retained releases. Transfer is the constraint: one user scrolling
every thumbnail moves about 55 MB, so the no-cost 10 GB/month covers about 180 such sessions.
Real traffic needs the Blaze plan (then about $0.15 per extra GB). The plan of
`screenmotion-prod` is not visible from the repository: check Firebase console > project
settings > Usage and billing.

## Estimate for the real run (read-only pricing, 2026-12-01)

**Model:** `bytedance/seedream/v5.5/text-to-image` on fal. It takes custom sizes up to
4,624,220 pixels at any ratio, so it renders 9:19.5 natively at **1456x3152** (ratio 0.4619
against 0.4615). Listed price $0.03 per unit; the pricing API names the unit only "units",
read here as one image. It has no seed and no negative-prompt field, so the exclusions are in
the prompt text (`negative` in `prompts.json` is kept for models that accept one).

**Upscale:** `fal-ai/seedvr/upscale/image` (SeedVR2), $0.001 per output megapixel, factor 1.5
-> 2184x4728 (10.3 MP, about $0.0103), which the pipeline brings to 2160x4680. Free fallback:
skip it, and `pipeline.py` scales 1456x3152 -> 2160x4680 with Lanczos (x1.48) locally.

| | per image | 552 images (480 + 15% rejects) |
|---|---|---|
| Seedream 5.5 generation | $0.030 | $16.56 |
| SeedVR2 x1.5 upscale | $0.0103 | $5.70 |
| **Total with paid upscale** | **$0.040** | **$22.26** |
| Total with free local upscale | $0.030 | $16.56 |

Alternative considered: `blackforestlabs/flux-3/text-to-image` with `aspect_ratio: "1:2"`,
`resolution: "4k"` (listed $0.048 per image, about $26.50 for 552; the 4K tier price is not
confirmed by the pricing API), then a crop of 8% width and no upscaler.

Generate request, one per id (`make_requests.py` writes all 480 as 20 batches of 25):

```json
{"endpoint_id": "bytedance/seedream/v5.5/text-to-image",
 "input": {"prompt": "<prompts.json prompt>", "image_size": {"width": 1456, "height": 3152},
           "num_images": 1, "output_format": "png", "background": "opaque",
           "watermark": false, "enable_safety_checker": true}}
```

Upscale request, per accepted image:

```json
{"endpoint_id": "fal-ai/seedvr/upscale/image",
 "input": {"image_url": "<Seedream result url>", "upscale_mode": "factor", "upscale_factor": 1.5,
           "noise_scale": 0.1, "output_format": "png", "enable_safety_checker": true}}
```

Recommended order: one batch of 25 (about $0.75 without upscale), review its contact sheet
with and without SeedVR2, then the remaining 19 batches, then regenerate the rejects with
`--ids`. The fal account reported "ready" (no billing block) on 2026-12-01; that does not
confirm the balance covers the run.

# ScreenMotion content worker

Static-assets-only Cloudflare Worker (pattern: `legal-worker/`) that serves the wallpaper
library (contract: "Wallpaper manifest v1" in `docs/plans/ios-1.0.5-expansion.md`):

- `public/wallpapers/v1/manifest.json`: committed, written by `scripts/wallpapers/pipeline.py`.
- `public/wallpapers/v1/f/<id>.heic` (1788x3876) and `t/<id>.jpg` (540x1170, about 50 KB):
  generated, git-ignored, never edited in place. They are cached as immutable for a year, so a
  changed image needs a new id.
- `public/_headers`: manifest `no-store`; media immutable.

Check before a deploy: `python3 scripts/wallpapers/validate.py content-worker/public/wallpapers/v1 --daily-from 2026-12-01`.

Deploy (lead only, from the repository root, with the media present):
`npx wrangler deploy --config content-worker/wrangler.jsonc`.
A deploy uploads the whole `public/` folder as the new version, so deploy only from the
machine that holds the generated media. Expected URL:
`https://screenmotion-content.kprl884.workers.dev/wallpapers/v1/manifest.json`.
Runbook: `docs/qa/wallpaper-content-pipeline.md`.

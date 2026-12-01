# Wallpaper library v1

Static 4K wallpapers served from Firebase Hosting (contract: "Wallpaper manifest v1" in
`docs/plans/ios-1.0.5-expansion.md`).

- `manifest.json`: committed. Written by `scripts/wallpapers/pipeline.py`; the committed copy has
  no items until the real run lands.
- `f/<id>.heic` (2160x4680) and `t/<id>.jpg` (540x1170): generated, git-ignored, never edited in
  place. Media is served with a one-year immutable cache, so a changed image needs a new id.
- Check with `python3 scripts/wallpapers/validate.py remote-content/public/wallpapers/v1`.

Firebase Hosting replaces the whole site on every deploy: deploy only from a checkout that has
the full `f/` and `t/` folders, or the library disappears. Runbook:
`docs/qa/wallpaper-content-pipeline.md`. This file is public once deployed; keep it free of
anything private.

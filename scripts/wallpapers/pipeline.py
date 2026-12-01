#!/usr/bin/env python3
"""Turn generated source images into the static wallpaper library (manifest v1).

    python3 scripts/wallpapers/pipeline.py --src SRC --work WORK \
        --out content-worker/public/wallpapers/v1 --ids scripts/wallpapers/selected-1.0.5.txt \
        --exclude scripts/wallpapers/excluded-1.0.5.tsv --daily-order scripts/wallpapers/daily-1.0.5.txt \
        --daily-from 2026-12-01 --visible 100

For every prompt in prompts.json with a source file SRC/<id>.(png|jpg|jpeg|webp|heic):
  1. check the source (decodes, size, aspect, byte size); never upscale,
  2. centre-crop to 9:19.5 without scaling (Seedream 9:21 4K = 1789x4176 -> 1788x3876: the HEIC
     encoder only writes even widths), encode OUT/f/<id>.heic (sips) and a 540x1170 JPEG OUT/t/<id>.jpg (ffmpeg, ~55 KB),
  3. measure dominant colour, perceptual hash, blankness, true-black share, uniform borders and
     how calm the upper third is,
  4. reject blank frames, bordered/framed images and ids listed in --exclude (outputs move to
     WORK/rejected/); report near-duplicate pairs; drop the `amoled` tag when the image is not
     mostly true black and the `depth` collection when the upper third is busy,
  5. write labelled contact sheets, review.html and qa.csv under WORK/review/,
  6. write OUT/manifest.json with the release schedule (see `schedule`).

Idempotent and resumable: WORK/state.json records each id's source signature; an id whose
source and outputs are unchanged is skipped. Dates already in OUT/manifest.json are kept unless
--reschedule, so re-running never moves a published item. Python standard library, ffmpeg,
ffprobe and sips; Pillow only for the text labels on contact sheets (unlabelled without it).
Nothing here uploads or deploys.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
PIPELINE_VERSION = 5   # bump to force every id to re-encode after a processing change
FULL_W, FULL_H = 1788, 3876            # 9:19.5 from Seedream 4.5 9:21 4K (1789 wide): HEVC needs an even width
THUMB_W, THUMB_H = 540, 1170
SAMPLE_W, SAMPLE_H = 270, 585          # analysis sample (about 1/6.6 of full)
GRID_W, GRID_H = 6, 13
SOURCE_EXTS = (".png", ".jpg", ".jpeg", ".webp", ".heic")
ASPECT_RANGE = (0.40, 0.47)            # source width / height; must be at or taller than 9/19.5
MIN_SOURCE_BYTES = 20_000
MAX_FULL_BYTES = 8_000_000
MAX_THUMB_BYTES = 150_000
THUMB_TARGET_BYTES = 55_000
THUMB_QSCALES = (2, 3, 4, 5, 6, 7, 8, 9, 11, 13, 15, 19, 24)
BLACK_LUMA = 10                        # "true black" on OLED after JPEG/HEIC noise
AMOLED_MIN_BLACK = 0.50                # keep the amoled tag only when at least half the frame is true black
DEPTH_MAX_BUSY = 0.06                  # share of upper-third pixels with a visible edge (calibrated by eye)
BORDER_MIN_LINES = 3                   # uniform lines (sample px, ~1.1%) at an edge that count as a band
CATEGORY_ORDER = ["space", "nature", "ocean", "city", "cars", "animals", "abstract", "minimal", "neon", "anime"]
DEFAULT_FEATURES = {"aiStudio": True, "iconThemes": False, "island": True}
# LivePhotoCompatibility.standard is the app's built-in default (WallpaperMotionRules.defaultRecipe).
DEFAULT_RECIPE = "standard"


# ---------------------------------------------------------------- helpers

def run(cmd: list[str], *, capture: bool = False) -> bytes:
    result = subprocess.run(cmd, stdout=subprocess.PIPE if capture else subprocess.DEVNULL,
                            stderr=subprocess.PIPE, check=False)
    if result.returncode != 0:
        raise RuntimeError(f"{cmd[0]} failed: {result.stderr.decode(errors='replace').strip()[-400:]}")
    return result.stdout if capture else b""


def probe(path: Path) -> tuple[int, int]:
    out = run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
               "-of", "csv=p=0:s=x", str(path)], capture=True).decode().strip().splitlines()
    width, height = out[0].split("x")[:2]
    return int(width), int(height)


def source_signature(path: Path) -> str:
    st = path.stat()
    return f"v{PIPELINE_VERSION}:{path.name}:{st.st_size}:{st.st_mtime_ns}"


def find_sources(src: Path) -> dict[str, Path]:
    found: dict[str, Path] = {}
    for path in sorted(src.iterdir()):
        if path.suffix.lower() in SOURCE_EXTS and not path.name.startswith("."):
            found.setdefault(path.stem, path)
    return found


def dhash(gray: list[int], width: int, height: int) -> int:
    """64-bit difference hash from a 9x8 area-averaged grid."""
    cells: list[float] = []
    for gy in range(8):
        y0, y1 = gy * height // 8, (gy + 1) * height // 8
        for gx in range(9):
            x0, x1 = gx * width // 9, (gx + 1) * width // 9
            total = sum(sum(gray[y * width + x0:y * width + x1]) for y in range(y0, y1))
            cells.append(total / max(1, (y1 - y0) * (x1 - x0)))
    bits = 0
    for gy in range(8):
        for gx in range(8):
            bits = (bits << 1) | (cells[gy * 9 + gx] > cells[gy * 9 + gx + 1])
    return bits


def _stats(values: list[int]) -> tuple[float, float]:
    mean = sum(values) / len(values)
    return mean, (sum((v - mean) ** 2 for v in values) / len(values)) ** 0.5


def border_bands(gray: list[int], width: int, height: int) -> dict[str, dict]:
    """Per edge: how many lines from the edge are flat and alike, and the step into the content.

    A band is a run of lines (rows for top/bottom, columns for left/right) that are each nearly
    uniform (std < 3) and within 4 levels of the outermost line. A real frame or paper margin is a
    band followed by a step: the next lines are busy or clearly different. A smooth sky is a run of
    uniform rows too, but it fades without a step, so `step` tells them apart."""
    def line(edge: str, k: int) -> list[int]:
        if edge == "top":
            return gray[k * width:(k + 1) * width]
        if edge == "bottom":
            return gray[(height - 1 - k) * width:(height - k) * width]
        x = k if edge == "left" else width - 1 - k
        return gray[x::width]

    result = {}
    for edge in ("top", "bottom", "left", "right"):
        limit = (height if edge in ("top", "bottom") else width) // 8
        first_mean, _ = _stats(line(edge, 0))
        lines = 0
        band_mean = first_mean
        for k in range(limit):
            mean, std = _stats(line(edge, k))
            if std >= 3 or abs(mean - first_mean) > 4:
                break
            lines += 1
        step = 0.0
        if 0 < lines < limit:
            inner = [_stats(line(edge, k)) for k in range(lines, min(limit, lines + 3))]
            step = max(max(abs(m - band_mean), s) for m, s in inner)
        result[edge] = {"lines": lines, "mean": round(band_mean, 1), "step": round(step, 1)}
    return result


def analyse(rgb: bytes) -> dict:
    n = SAMPLE_W * SAMPLE_H
    if len(rgb) != n * 3:
        raise RuntimeError(f"analysis sample has {len(rgb)} bytes, expected {n * 3}")
    gray = [(rgb[i] * 299 + rgb[i + 1] * 587 + rgb[i + 2] * 114) // 1000 for i in range(0, n * 3, 3)]
    mean, std = _stats(gray)
    buckets: Counter = Counter()
    sums: dict[int, list[int]] = {}
    for i in range(0, n * 3, 3):
        r, g, b = rgb[i], rgb[i + 1], rgb[i + 2]
        key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5)
        buckets[key] += 1
        acc = sums.setdefault(key, [0, 0, 0])
        acc[0] += r; acc[1] += g; acc[2] += b
    key, count = buckets.most_common(1)[0]
    r, g, b = (round(v / count) for v in sums[key])
    # 6x13 mean-colour grid: a second, colour-aware signature for the duplicate check
    grid: list[int] = []
    for gy in range(GRID_H):
        y0, y1 = gy * SAMPLE_H // GRID_H, (gy + 1) * SAMPLE_H // GRID_H
        for gx in range(GRID_W):
            x0, x1 = gx * SAMPLE_W // GRID_W, (gx + 1) * SAMPLE_W // GRID_W
            cell = [0, 0, 0]
            for y in range(y0, y1):
                row = rgb[(y * SAMPLE_W + x0) * 3:(y * SAMPLE_W + x1) * 3]
                for ch in range(3):
                    cell[ch] += sum(row[ch::3])
            area = (y1 - y0) * (x1 - x0)
            grid += [round(v / area) for v in cell]
    # calm upper third: share of pixels whose right or lower neighbour differs by more than 10 levels
    top = SAMPLE_H // 3
    busy = 0
    for y in range(top - 1):
        row, below = y * SAMPLE_W, (y + 1) * SAMPLE_W
        for x in range(SAMPLE_W - 1):
            v = gray[row + x]
            if abs(v - gray[row + x + 1]) > 10 or abs(v - gray[below + x]) > 10:
                busy += 1
    top_mean, top_std = _stats(gray[:top * SAMPLE_W])
    return {
        "color": f"#{r:02X}{g:02X}{b:02X}",
        "dhash": f"{dhash(gray, SAMPLE_W, SAMPLE_H):016x}",
        "grid": grid,
        "lumaStd": round(std, 2),
        "lumaRange": max(gray) - min(gray),
        "blackShare": round(sum(1 for v in gray if v <= BLACK_LUMA) / n, 3),
        "topBusy": round(busy / ((top - 1) * (SAMPLE_W - 1)), 4),
        "topStd": round(top_std, 1),
        "borders": border_bands(gray, SAMPLE_W, SAMPLE_H),
    }


def border_verdict(borders: dict) -> str | None:
    """A uniform band at an edge that ends in a clear step into the content = frame or margin."""
    # a near-black band is the background of a dark or AMOLED piece, not a mat: only lighter bands count
    framed = [e for e, b in borders.items()
              if b["lines"] >= BORDER_MIN_LINES and b["step"] >= 12 and b["mean"] > 24]
    if not framed:
        return None
    detail = ", ".join(f"{e} {borders[e]['lines']}px@{borders[e]['mean']:.0f}" for e in framed)
    return f"uniform border at {detail} (sample px of {SAMPLE_W}x{SAMPLE_H})"


# ---------------------------------------------------------------- per-image work

def process_one(item: dict, source: Path, out: Path, heic_quality: int) -> dict:
    record: dict = {"source": str(source), "sig": source_signature(source), "flags": []}
    started = time.monotonic()
    try:
        size = source.stat().st_size
        width, height = probe(source)
    except (OSError, RuntimeError, ValueError, IndexError) as error:
        return {**record, "status": "rejected", "reason": f"unreadable source: {error}"}
    record["sourceSize"] = [width, height]
    if size < MIN_SOURCE_BYTES:
        return {**record, "status": "rejected", "reason": f"source only {size} bytes"}
    aspect = width / height
    if not ASPECT_RANGE[0] <= aspect <= ASPECT_RANGE[1]:
        return {**record, "status": "rejected", "reason": f"aspect {aspect:.3f} outside {ASPECT_RANGE}"}
    # never upscale: the source must cover FULL_W x FULL_H after a crop
    if width < FULL_W or height < FULL_H:
        return {**record, "status": "rejected", "reason": f"source {width}x{height} smaller than {FULL_W}x{FULL_H}"}
    scaled_h = height if width < FULL_W * 1.01 else round(height * FULL_W / width)
    record["cropRows"] = scaled_h - FULL_H

    full = out / "f" / f"{item['id']}.heic"
    thumb = out / "t" / f"{item['id']}.jpg"
    with tempfile.TemporaryDirectory(prefix="wc-") as tmp:
        master = Path(tmp) / "master.png"
        small = Path(tmp) / "thumb.png"
        # a source up to 1% wider than FULL_W is only cropped; a wider one is first scaled down to FULL_W
        fit = "" if width < FULL_W * 1.01 else f"scale={FULL_W}:-2:flags=lanczos,"
        graph = (f"[0:v]{fit}crop={FULL_W}:{FULL_H},format=rgb24,split=3[m][t][s];"
                 f"[t]scale={THUMB_W}:{THUMB_H}:flags=lanczos[tt];"
                 f"[s]scale={SAMPLE_W}:{SAMPLE_H}:flags=area[ss]")
        try:
            rgb = run(["ffmpeg", "-v", "error", "-y", "-i", str(source), "-filter_complex", graph,
                       "-map", "[m]", "-frames:v", "1", "-compression_level", "1", str(master),
                       "-map", "[tt]", "-frames:v", "1", str(small),
                       "-map", "[ss]", "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"],
                      capture=True)
            # best JPEG quality that lands at or under the thumbnail byte target
            for q in THUMB_QSCALES:
                run(["ffmpeg", "-v", "error", "-y", "-i", str(small), "-q:v", str(q), str(thumb)])
                if thumb.stat().st_size <= THUMB_TARGET_BYTES:
                    break
            run(["sips", "-s", "format", "heic", "-s", "formatOptions", str(heic_quality),
                 str(master), "--out", str(full)])
        except RuntimeError as error:
            return {**record, "status": "rejected", "reason": f"encode failed: {error}"}
    record.update(analyse(rgb))
    record["fullSize"] = [FULL_W, FULL_H]
    record["fullBytes"] = full.stat().st_size
    record["thumbBytes"] = thumb.stat().st_size
    record["seconds"] = round(time.monotonic() - started, 2)
    if record["lumaRange"] < 12 or record["lumaStd"] < 1.0:
        return {**record, "status": "rejected", "reason": "mostly blank frame"}
    framed = border_verdict(record["borders"])
    if framed:
        return {**record, "status": "rejected", "reason": framed}
    if record["fullBytes"] > MAX_FULL_BYTES:
        return {**record, "status": "rejected", "reason": f"HEIC {record['fullBytes']} bytes over {MAX_FULL_BYTES}"}
    if record["thumbBytes"] > MAX_THUMB_BYTES:
        return {**record, "status": "rejected", "reason": f"thumb {record['thumbBytes']} bytes over {MAX_THUMB_BYTES}"}
    return {**record, "status": "accepted"}


def effective_metadata(item: dict, rec: dict) -> tuple[list[str], list[str], list[str]]:
    """Tags and collections after the automatic QA, plus the reasons for anything dropped."""
    tags, collections, notes = list(item["tags"]), list(item.get("collections", [])), []
    if "amoled" in tags and rec.get("blackShare", 0) < AMOLED_MIN_BLACK:
        tags.remove("amoled")
        notes.append(f"amoled tag dropped: {rec.get('blackShare', 0):.0%} true black (< {AMOLED_MIN_BLACK:.0%})")
    if "depth" in collections and rec.get("topBusy", 1) > DEPTH_MAX_BUSY:
        collections.remove("depth")
        notes.append(f"depth dropped: upper third busy {rec.get('topBusy', 1):.1%} (> {DEPTH_MAX_BUSY:.0%})")
    return tags, collections, notes


# ---------------------------------------------------------------- library steps

def move_rejected(item_id: str, out: Path, work: Path) -> None:
    target = work / "rejected"
    target.mkdir(parents=True, exist_ok=True)
    for path in (out / "f" / f"{item_id}.heic", out / "t" / f"{item_id}.jpg"):
        if path.exists():
            shutil.move(str(path), str(target / path.name))


def duplicate_pairs(prompts: list[dict], state: dict, threshold: int, max_rms: float) -> list[tuple]:
    """Report pairs with the same structure (dHash within `threshold` bits) AND colours (grid RMS)."""
    recs = [(p["id"], state[p["id"]]) for p in prompts
            if state.get(p["id"], {}).get("status") in ("accepted", "rejected") and "dhash" in state[p["id"]]]
    pairs = []
    for i, (a, ra) in enumerate(recs):
        for b, rb in recs[i + 1:]:
            bits = bin(int(ra["dhash"], 16) ^ int(rb["dhash"], 16)).count("1")
            if bits > threshold:
                continue
            ga, gb = ra["grid"], rb["grid"]
            # only cells where either image has content, so different subjects on black do not match
            diffs = [(ga[k + c] - gb[k + c]) ** 2 for k in range(0, len(ga), 3)
                     if max(ga[k:k + 3] + gb[k:k + 3]) > 24 for c in range(3)]
            rms = (sum(diffs) / len(diffs)) ** 0.5 if diffs else 0.0
            if rms <= max_rms:
                pairs.append((a, b, bits, round(rms, 1)))
    return pairs


def round_robin(items: list[dict]) -> list[str]:
    by_category: dict[str, list[dict]] = {c: [] for c in CATEGORY_ORDER}
    for item in items:
        by_category.setdefault(item["category"], []).append(item)
    order: list[str] = []
    for i in range(max((len(v) for v in by_category.values()), default=0)):
        for category in by_category:
            if i < len(by_category[category]):
                order.append(by_category[category][i]["id"])
    return order


def schedule(accepted: list[dict], previous: dict[str, str], daily_from: dt.date, visible: int,
             daily_order: list[str]) -> dict[str, str]:
    """One item per day, so the app's "Today" (first item dated today) is never ambiguous.

    The daily tail is `daily_order` (ids, in order) followed by any accepted id not in the
    back catalogue; it starts on `daily_from`, one per day. The back catalogue (`visible` items,
    round-robin across categories) is dated one per day backwards from the day before
    `daily_from`, so it is visible on release and sorts newest first without ties. Dates in
    `previous` are kept; new ids take the next free day after the last one in use."""
    ids = {p["id"] for p in accepted}
    tail = [i for i in daily_order if i in ids]
    back = [i for i in round_robin([p for p in accepted if p["id"] not in tail]) if i not in previous]
    extra = back[visible:]
    back = back[:visible]
    tail += [i for i in round_robin([p for p in accepted if p["id"] in extra])]
    dates: dict[str, str] = {i: previous[i] for i in ids if i in previous}
    used = set(dates.values())
    day = daily_from - dt.timedelta(days=1)
    for item_id in back:
        if item_id in dates:
            continue
        while day.isoformat() in used:
            day -= dt.timedelta(days=1)
        dates[item_id] = day.isoformat()
        used.add(day.isoformat())
    day = max([daily_from] + [dt.date.fromisoformat(d) + dt.timedelta(days=1) for d in used if d >= daily_from.isoformat()])
    for item_id in tail:
        if item_id in dates:
            continue
        dates[item_id] = day.isoformat()
        day += dt.timedelta(days=1)
    return dates


def label(item: dict, tags: list[str], collections: list[str]) -> str:
    parts = [item["id"], "PRO" if item["pro"] else "FREE"]
    if "depth" in collections:
        parts.append("DEPTH")
    if "amoled" in tags:
        parts.append("AMOLED")
    return " ".join(parts)


def contact_sheets(prompts: list[dict], state: dict, meta: dict, out: Path, review: Path, cols: int = 8) -> int:
    """One labelled sheet per category of accepted images, built from the final thumbnails."""
    review.mkdir(parents=True, exist_ok=True)
    for old in review.glob("sheet-*.jpg"):
        old.unlink()
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        print("Pillow missing: contact sheets skipped", file=sys.stderr)
        return 0
    cell_w, cell_h, bar = 300, 650, 34
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Helvetica.ttc", 22)
    except OSError:
        font = ImageFont.load_default()
    sheets, lines = 0, []
    for category in CATEGORY_ORDER:
        ids = [p for p in prompts if p["category"] == category and state.get(p["id"], {}).get("status") == "accepted"]
        if not ids:
            continue
        rows = -(-len(ids) // cols)
        sheet = Image.new("RGB", (cols * cell_w, rows * (cell_h + bar)), (17, 17, 17))
        draw = ImageDraw.Draw(sheet)
        for n, item in enumerate(ids):
            x, y = (n % cols) * cell_w, (n // cols) * (cell_h + bar)
            with Image.open(out / "t" / f"{item['id']}.jpg") as im:
                sheet.paste(im.convert("RGB").resize((cell_w - 6, cell_h - 6)), (x + 3, y + bar + 3))
            draw.text((x + 6, y + 6), label(item, *meta[item["id"]][:2]), fill="white", font=font)
        name = f"sheet-{category}.jpg"
        sheet.save(review / name, quality=85)
        lines.append(f"{name}: " + " ".join(p["id"] for p in ids))
        sheets += 1
    (review / "sheets.txt").write_text("Row-major order, left to right, top to bottom.\n" + "\n".join(lines) + "\n")
    return sheets


def qa_table(prompts: list[dict], state: dict, meta: dict, dates: dict, dup_pairs: list, review: Path) -> None:
    twins: dict[str, list[str]] = {}
    for a, b, bits, rms in dup_pairs:
        twins.setdefault(a, []).append(f"{b} ({bits}b/{rms})")
        twins.setdefault(b, []).append(f"{a} ({bits}b/{rms})")
    with (review / "qa.csv").open("w", newline="") as handle:
        w = csv.writer(handle)
        w.writerow(["id", "category", "pro", "status", "reason", "date", "source", "output", "color",
                    "blackShare", "topBusy", "topStd", "borders", "tags", "collections", "retag", "nearDuplicates",
                    "fullBytes", "thumbBytes"])
        for item in prompts:
            rec = state.get(item["id"])
            if not rec:
                continue
            tags, collections, notes = meta.get(item["id"], (item["tags"], item.get("collections", []), []))
            borders = " ".join(f"{e[0]}{b['lines']}/{b['step']:.0f}" for e, b in rec.get("borders", {}).items())
            w.writerow([item["id"], item["category"], "pro" if item["pro"] else "free", rec["status"],
                        rec.get("reason", ""), dates.get(item["id"], ""), "x".join(map(str, rec.get("sourceSize", []))),
                        "x".join(map(str, rec.get("fullSize", []))), rec.get("color", ""), rec.get("blackShare", ""),
                        rec.get("topBusy", ""), rec.get("topStd", ""), borders, " ".join(tags), " ".join(collections),
                        "; ".join(notes), "; ".join(twins.get(item["id"], [])), rec.get("fullBytes", ""),
                        rec.get("thumbBytes", "")])


def review_page(prompts: list[dict], state: dict, out: Path, review: Path) -> None:
    rows = []
    for item in prompts:
        rec = state.get(item["id"])
        if not rec:
            continue
        thumb = out / "t" / f"{item['id']}.jpg"
        if rec["status"] != "accepted":
            thumb = review.parent / "rejected" / f"{item['id']}.jpg"
        img = f"<img src='{html.escape(thumb.resolve().as_uri())}' loading=lazy>" if thumb.exists() else ""
        flags = "; ".join(rec.get("flags", []))
        rows.append(f"<div class='c {rec['status']}'>{img}<b>{item['id']}</b> {item['category']} "
                    f"{'PRO' if item['pro'] else 'FREE'} <span style='background:{rec.get('color', '#000')}'>&nbsp;&nbsp;</span>"
                    f"<br>{html.escape(rec.get('reason', '') or flags)}</div>")
    page = ("<!doctype html><meta charset=utf-8><title>Wallpaper review</title><style>"
            "body{background:#111;color:#ddd;font:12px system-ui}.c{display:inline-block;width:200px;vertical-align:top;"
            "margin:6px}.c img{width:200px}.rejected,.excluded{outline:2px solid #e44}</style>" + "".join(rows))
    (review / "review.html").write_text(page, encoding="utf-8")


def write_manifest(out: Path, prompts: list[dict], state: dict, meta: dict, dates: dict[str, str],
                   features: dict, recipe: str | None) -> dict:
    items = []
    for item in sorted((p for p in prompts if p["id"] in dates), key=lambda p: (dates[p["id"]], p["id"])):
        rec = state[item["id"]]
        tags, collections, _ = meta[item["id"]]
        entry = {"id": item["id"], "category": item["category"], "tags": tags}
        if collections:
            entry["collections"] = collections
        entry.update({"color": rec["color"], "thumb": f"t/{item['id']}.jpg", "full": f"f/{item['id']}.heic",
                      "pro": item["pro"], "date": dates[item["id"]]})
        items.append(entry)
    manifest = {
        "version": 1,
        "generatedAt": dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "features": features,
    }
    if recipe:
        manifest["livePhotoRecipe"] = recipe
    manifest["categories"] = [{"id": c, "titleKey": f"wall.category.{c}"} for c in CATEGORY_ORDER]
    manifest["items"] = items
    text = json.dumps(manifest, ensure_ascii=False, separators=(",", ":")) + "\n"
    tmp = out / ".manifest.json.tmp"
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, out / "manifest.json")
    return manifest


def read_list(path: Path | None) -> list[str]:
    if not path:
        return []
    return [line.split()[0] for line in path.read_text().splitlines() if line.strip() and not line.startswith("#")]


def read_exclusions(path: Path | None) -> dict[str, str]:
    result: dict[str, str] = {}
    if path:
        for line in path.read_text().splitlines():
            if line.strip() and not line.startswith("#"):
                item_id, _, reason = line.partition("\t")
                result[item_id.strip()] = reason.strip() or "excluded by review"
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--src", type=Path, required=True, help="folder of generated images named <id>.<ext>")
    parser.add_argument("--work", type=Path, required=True, help="state, rejects and review sheets (not deployed)")
    parser.add_argument("--out", type=Path, required=True, help="hosting folder, content-worker/public/wallpapers/v1")
    parser.add_argument("--prompts", type=Path, default=HERE / "prompts.json")
    parser.add_argument("--ids", type=Path, help="only these ids (one per line); default every id with a source")
    parser.add_argument("--exclude", type=Path, help="TSV id<TAB>reason of images rejected by human review")
    parser.add_argument("--daily-order", type=Path, help="ids for the one-a-day tail, in release order")
    parser.add_argument("--free", type=Path, help="ids that are free (one per line); every other id becomes Pro, "
                        "overriding the pro flags in prompts.json")
    parser.add_argument("--daily-from", type=dt.date.fromisoformat, required=True,
                        help="first day of the one-a-day tail; the back catalogue is dated before it")
    parser.add_argument("--visible", type=int, default=100, help="back-catalogue size, visible before --daily-from")
    parser.add_argument("--reschedule", action="store_true", help="ignore dates in the existing manifest (pre-launch only)")
    parser.add_argument("--features", default=json.dumps(DEFAULT_FEATURES), help="features object as JSON")
    parser.add_argument("--recipe", default=DEFAULT_RECIPE, help="livePhotoRecipe; empty string omits the key")
    parser.add_argument("--heic-quality", type=int, default=75)
    parser.add_argument("--dup-threshold", type=int, default=10, help="max dHash bit distance for a reported pair")
    parser.add_argument("--dup-rms", type=float, default=20.0, help="max colour-grid RMS (0-255) for a reported pair")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--force", action="store_true", help="re-encode every id even when unchanged")
    parser.add_argument("--no-sheets", action="store_true")
    args = parser.parse_args()

    for tool in ("ffmpeg", "ffprobe", "sips"):
        if not shutil.which(tool):
            print(f"missing tool: {tool}", file=sys.stderr)
            return 2
    prompts = json.loads(args.prompts.read_text(encoding="utf-8"))["prompts"]
    wanted = set(read_list(args.ids))
    if wanted:
        prompts = [p for p in prompts if p["id"] in wanted]
    exclusions = read_exclusions(args.exclude)
    if args.free:
        free = set(read_list(args.free))
        unknown_free = free - {p["id"] for p in prompts}
        if unknown_free:
            print(f"--free lists ids that are not selected: {sorted(unknown_free)}", file=sys.stderr)
            return 2
        prompts = [{**p, "pro": p["id"] not in free} for p in prompts]
    features = json.loads(args.features)
    args.work.mkdir(parents=True, exist_ok=True)
    for sub in ("f", "t"):
        (args.out / sub).mkdir(parents=True, exist_ok=True)
    state_path = args.work / "state.json"
    state: dict = json.loads(state_path.read_text()) if state_path.exists() else {}
    manifest_path = args.out / "manifest.json"
    previous: dict = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    previous_dates = {} if args.reschedule else {
        i["id"]: i["date"] for i in previous.get("items", []) if "id" in i and "date" in i}

    sources = find_sources(args.src)
    todo, skipped = [], 0
    for item in prompts:
        source = sources.get(item["id"])
        if not source:
            continue
        rec = state.get(item["id"], {})
        outputs = (args.out / "f" / f"{item['id']}.heic").exists() and (args.out / "t" / f"{item['id']}.jpg").exists()
        parked = (args.work / "rejected" / f"{item['id']}.jpg").exists()
        unchanged = rec.get("sig") == source_signature(source)
        if not args.force and unchanged and (outputs or parked or rec.get("status") == "rejected"):
            skipped += 1
            continue
        todo.append((item, source))

    started = time.monotonic()
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = {pool.submit(process_one, item, source, args.out, args.heic_quality): item for item, source in todo}
        for done, future in enumerate(futures, 1):
            state[futures[future]["id"]] = future.result()
            if done % 25 == 0:
                state_path.write_text(json.dumps(state, indent=1))
                print(f"  {done}/{len(todo)} encoded", flush=True)
    encode_seconds = time.monotonic() - started

    # human exclusions apply on top of the automatic verdict and are reversible
    for item in prompts:
        rec = state.get(item["id"])
        if not rec:
            continue
        if item["id"] in exclusions and rec["status"] in ("accepted", "excluded"):
            rec["status"], rec["reason"] = "excluded", exclusions[item["id"]]
        elif rec["status"] == "excluded":
            rec["status"] = "accepted"
            rec.pop("reason", None)
    for item in prompts:
        rec = state.get(item["id"])
        if rec and item["id"] not in sources:
            rec["status"], rec["reason"] = "missing", "source removed"
        if rec and rec["status"] != "accepted":
            move_rejected(item["id"], args.out, args.work)
        elif rec:
            for sub, name in (("f", f"{item['id']}.heic"), ("t", f"{item['id']}.jpg")):
                parked, live = args.work / "rejected" / name, args.out / sub / name
                if not live.exists() and parked.exists():
                    shutil.move(str(parked), str(live))
            if not (args.out / "f" / f"{item['id']}.heic").exists():
                rec["status"], rec["reason"] = "rejected", "outputs missing; re-run with --force"
    state_path.write_text(json.dumps(state, indent=1))

    accepted = [p for p in prompts if state.get(p["id"], {}).get("status") == "accepted"]
    meta = {p["id"]: effective_metadata(p, state[p["id"]]) for p in prompts
            if state.get(p["id"], {}).get("status") in ("accepted", "excluded", "rejected") and "color" in state[p["id"]]}
    dates = schedule(accepted, previous_dates, args.daily_from, args.visible, read_list(args.daily_order))
    manifest = write_manifest(args.out, prompts, state, meta, dates, features, args.recipe or None)
    pairs = duplicate_pairs(prompts, state, args.dup_threshold, args.dup_rms)

    review = args.work / "review"
    review.mkdir(parents=True, exist_ok=True)
    qa_table(prompts, state, meta, dates, pairs, review)
    sheets = 0
    if not args.no_sheets:
        sheets = contact_sheets(prompts, state, meta, args.out, review)
        review_page(prompts, state, args.out, review)

    statuses = Counter(state[p["id"]]["status"] for p in prompts if p["id"] in state)
    day0 = args.daily_from.isoformat()
    summary = {
        "prompts": len(prompts), "sources": sum(1 for p in prompts if p["id"] in sources), "encoded": len(todo),
        "skipped": skipped, "statuses": dict(statuses), "encodeSeconds": round(encode_seconds, 1),
        "fullMB": round(sum(state[p["id"]]["fullBytes"] for p in accepted) / 1e6, 1),
        "thumbMB": round(sum(state[p["id"]]["thumbBytes"] for p in accepted) / 1e6, 1),
        "manifestKB": round(manifest_path.stat().st_size / 1e3, 1), "items": len(manifest["items"]),
        "datedBefore" + day0: sum(d < day0 for d in dates.values()),
        "daily": sum(d >= day0 for d in dates.values()),
        "firstDate": min(dates.values(), default="-"), "lastDate": max(dates.values(), default="-"),
        "retagged": {i: m[2] for i, m in meta.items() if m[2] and state[i]["status"] == "accepted"},
        "nearDuplicatePairs": pairs, "contactSheets": sheets,
    }
    (args.work / "summary.json").write_text(json.dumps(summary, indent=1))
    print(json.dumps(summary, indent=1))
    for item in prompts:
        rec = state.get(item["id"])
        if rec and rec["status"] != "accepted":
            print(f"  {rec['status']}: {item['id']} - {rec.get('reason')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Turn generated source images into the static wallpaper library (manifest v1).

    python3 scripts/wallpapers/pipeline.py --src SRC --work WORK \
        --out remote-content/public/wallpapers/v1 --release-date 2026-12-15

For every prompt in prompts.json with a source file SRC/<id>.(png|jpg|jpeg|webp|heic):
  1. check the source (decodes, short side, aspect, byte size),
  2. centre-crop and Lanczos-scale to 2160x4680, encode OUT/f/<id>.heic (sips) and a
     540x1170 JPEG OUT/t/<id>.jpg (ffmpeg),
  3. measure dominant colour, perceptual hash, blankness and true-black share,
  4. reject near-duplicates and blank frames (outputs move to WORK/rejected/),
  5. write contact sheets and review.html under WORK/review/,
  6. write OUT/manifest.json with the release schedule.

Idempotent and resumable: WORK/state.json records each id's source signature; an id whose
source and outputs are unchanged is skipped. Dates already in OUT/manifest.json are kept,
so re-running never moves a published item. Only the Python standard library, ffmpeg,
ffprobe and sips are used. Nothing here uploads or deploys.
"""

from __future__ import annotations

import argparse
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
PIPELINE_VERSION = 3   # bump to force every id to re-encode after a processing change
FULL_W, FULL_H = 2160, 4680
THUMB_W, THUMB_H = 540, 1170
SAMPLE_W, SAMPLE_H = 135, 292          # analysis sample (1/16 of full)
GRID_W, GRID_H = 6, 13
SOURCE_EXTS = (".png", ".jpg", ".jpeg", ".webp", ".heic")
MIN_SHORT_SIDE = 1000
ASPECT_RANGE = (0.40, 0.60)            # source width / height; target is 9/19.5 = 0.4615
MIN_SOURCE_BYTES = 20_000
MAX_FULL_BYTES = 8_000_000
MAX_THUMB_BYTES = 150_000
THUMB_TARGET_BYTES = 55_000            # aim near 50 KB; the scale stops at q 24 for very busy images
THUMB_QSCALES = (3, 5, 7, 9, 12, 15, 19, 24)
CATEGORY_ORDER = ["space", "nature", "ocean", "city", "cars", "animals", "abstract", "minimal", "neon", "anime"]
DEFAULT_FEATURES = {"aiStudio": True, "iconThemes": True, "island": True}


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


def analyse(rgb: bytes) -> dict:
    n = SAMPLE_W * SAMPLE_H
    if len(rgb) != n * 3:
        raise RuntimeError(f"analysis sample has {len(rgb)} bytes, expected {n * 3}")
    gray = [(rgb[i] * 299 + rgb[i + 1] * 587 + rgb[i + 2] * 114) // 1000 for i in range(0, n * 3, 3)]
    mean = sum(gray) / n
    std = (sum((g - mean) ** 2 for g in gray) / n) ** 0.5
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
    return {
        "color": f"#{r:02X}{g:02X}{b:02X}",
        "dhash": f"{dhash(gray, SAMPLE_W, SAMPLE_H):016x}",
        "grid": grid,
        "lumaStd": round(std, 2),
        "lumaRange": max(gray) - min(gray),
        "blackShare": round(sum(1 for v in gray if v <= 8) / n, 3),
    }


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
    if min(width, height) < MIN_SHORT_SIDE:
        return {**record, "status": "rejected", "reason": f"source {width}x{height} below {MIN_SHORT_SIDE}px short side"}
    aspect = width / height
    if not ASPECT_RANGE[0] <= aspect <= ASPECT_RANGE[1]:
        return {**record, "status": "rejected", "reason": f"aspect {aspect:.3f} outside {ASPECT_RANGE}"}
    scale_up = FULL_H / height if aspect <= FULL_W / FULL_H else FULL_W / width
    if scale_up > 1.6:
        record["flags"].append(f"upscaled x{scale_up:.2f}: check softness")

    full = out / "f" / f"{item['id']}.heic"
    thumb = out / "t" / f"{item['id']}.jpg"
    with tempfile.TemporaryDirectory(prefix="wc-") as tmp:
        master = Path(tmp) / "master.png"
        small = Path(tmp) / "thumb.png"
        graph = (f"[0:v]scale={FULL_W}:{FULL_H}:force_original_aspect_ratio=increase:flags=lanczos,"
                 f"crop={FULL_W}:{FULL_H},format=rgb24,split=3[m][t][s];"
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
    record["fullBytes"] = full.stat().st_size
    record["thumbBytes"] = thumb.stat().st_size
    record["seconds"] = round(time.monotonic() - started, 2)
    if record["lumaRange"] < 12 or record["lumaStd"] < 1.0:
        return {**record, "status": "rejected", "reason": "mostly blank frame"}
    if record["fullBytes"] > MAX_FULL_BYTES:
        return {**record, "status": "rejected", "reason": f"HEIC {record['fullBytes']} bytes over {MAX_FULL_BYTES}"}
    if record["thumbBytes"] > MAX_THUMB_BYTES:
        return {**record, "status": "rejected", "reason": f"thumb {record['thumbBytes']} bytes over {MAX_THUMB_BYTES}"}
    if "amoled" in item["tags"] and record["blackShare"] < 0.4:
        record["flags"].append(f"amoled but only {record['blackShare']:.0%} true black")
    if "depth" in item.get("collections", []):
        record["flags"].append("depth: confirm top third is calm")
    return {**record, "status": "accepted"}


# ---------------------------------------------------------------- library steps

def move_rejected(item_id: str, out: Path, work: Path) -> None:
    target = work / "rejected"
    target.mkdir(parents=True, exist_ok=True)
    for path in (out / "f" / f"{item_id}.heic", out / "t" / f"{item_id}.jpg"):
        if path.exists():
            shutil.move(str(path), str(target / path.name))


def near_duplicates(prompts: list[dict], state: dict, threshold: int, max_rms: float) -> None:
    """Duplicate = same structure (dHash within `threshold` bits) AND same colours (grid RMS)."""
    kept: list[tuple[str, int, list[int]]] = []
    for item in prompts:
        rec = state.get(item["id"])
        if not rec or rec.get("status") not in ("accepted", "duplicate"):
            continue
        value, grid = int(rec["dhash"], 16), rec["grid"]

        def same(h: int, g: list[int]) -> bool:
            if bin(value ^ h).count("1") > threshold:
                return False
            # compare only cells where either image has content, so two different small
            # subjects on true black are not called duplicates just because the black matches
            diffs = [(grid[k + c] - g[k + c]) ** 2 for k in range(0, len(g), 3)
                     if max(grid[k:k + 3] + g[k:k + 3]) > 24 for c in range(3)]
            if not diffs:
                return True
            return (sum(diffs) / len(diffs)) ** 0.5 <= max_rms

        twin = next((other for other, h, g in kept if same(h, g)), None)
        if twin:
            rec["status"], rec["reason"] = "duplicate", f"near-duplicate of {twin}"
        else:
            rec["status"] = "accepted"
            rec.pop("reason", None)
            kept.append((item["id"], value, grid))


def schedule(accepted: list[dict], previous: dict[str, str], release: dt.date, visible: int,
             per_day: int) -> dict[str, str]:
    """Round-robin across categories; first `visible` dated at release, then `per_day` a day."""
    by_category: dict[str, list[dict]] = {c: [] for c in CATEGORY_ORDER}
    for item in accepted:
        by_category.setdefault(item["category"], []).append(item)
    order: list[str] = []
    depth = max((len(v) for v in by_category.values()), default=0)
    for i in range(depth):
        for category in by_category:
            if i < len(by_category[category]):
                order.append(by_category[category][i]["id"])
    dates: dict[str, str] = {i: previous[i] for i in order if i in previous}
    used = Counter(dates.values())
    day, cap = release, visible
    for item_id in order:
        if item_id in dates:
            continue
        while used[day.isoformat()] >= cap:
            day, cap = day + dt.timedelta(days=1), per_day
        dates[item_id] = day.isoformat()
        used[day.isoformat()] += 1
    return dates


def contact_sheets(prompts: list[dict], state: dict, out: Path, review: Path, cols: int, width: int) -> int:
    """One sheet per category with every accepted image, `cols` across, `width` px wide."""
    review.mkdir(parents=True, exist_ok=True)
    for old in review.glob("sheet-*.jpg"):
        old.unlink()
    cell_w = width // cols
    cell_h = cell_w * THUMB_H // THUMB_W
    lines, sheets = [], 0
    for category in CATEGORY_ORDER:
        ids = [p["id"] for p in prompts if p["category"] == category
               and state.get(p["id"], {}).get("status") == "accepted"]
        if not ids:
            continue
        per_sheet = -(-len(ids) // cols) * cols
        for start in range(0, len(ids), per_sheet):
            chunk = ids[start:start + per_sheet]
            name = f"sheet-{category}.jpg"
            cmd = ["ffmpeg", "-v", "error", "-y"]
            for item_id in chunk:
                cmd += ["-i", str(out / "t" / f"{item_id}.jpg")]
            pads = per_sheet - len(chunk)
            for _ in range(pads):
                cmd += ["-f", "lavfi", "-i", f"color=c=0x202020:s={THUMB_W}x{THUMB_H}:d=1"]
            scaled = "".join(f"[{i}:v]scale={cell_w - 8}:{cell_h - 8},pad={cell_w}:{cell_h}:4:4:color=0x111111[c{i}];"
                             for i in range(per_sheet))
            layout = "|".join(f"{(i % cols) * cell_w}_{(i // cols) * cell_h}" for i in range(per_sheet))
            graph = scaled + "".join(f"[c{i}]" for i in range(per_sheet)) + f"xstack=inputs={per_sheet}:layout={layout}"
            run(cmd + ["-filter_complex", graph, "-frames:v", "1", "-q:v", "4", str(review / name)])
            lines.append(f"{name}: " + " ".join(chunk))
            sheets += 1
    (review / "sheets.txt").write_text("Row-major order, left to right, top to bottom.\n" + "\n".join(lines) + "\n")
    return sheets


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
                    f"<br>{html.escape(rec.get('reason', '') or flags)}<p>{html.escape(item['prompt'][:220])}</p></div>")
    page = ("<!doctype html><meta charset=utf-8><title>Wallpaper review</title><style>"
            "body{background:#111;color:#ddd;font:12px system-ui}.c{display:inline-block;width:200px;vertical-align:top;"
            "margin:6px}.c img{width:200px}.rejected,.duplicate{outline:2px solid #e44}</style>" + "".join(rows))
    (review / "review.html").write_text(page, encoding="utf-8")


def write_manifest(out: Path, prompts: list[dict], state: dict, dates: dict[str, str], previous: dict) -> dict:
    items = []
    for item in sorted((p for p in prompts if p["id"] in dates), key=lambda p: (dates[p["id"]], p["id"])):
        rec = state[item["id"]]
        entry = {"id": item["id"], "category": item["category"], "tags": item["tags"]}
        if item.get("collections"):
            entry["collections"] = item["collections"]
        entry.update({"color": rec["color"], "thumb": f"t/{item['id']}.jpg", "full": f"f/{item['id']}.heic",
                      "pro": item["pro"], "date": dates[item["id"]]})
        items.append(entry)
    manifest = {
        "version": 1,
        "generatedAt": dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "features": previous.get("features", DEFAULT_FEATURES),
        "livePhotoRecipe": previous.get("livePhotoRecipe", "default"),
        "categories": [{"id": c, "titleKey": f"wall.category.{c}"} for c in CATEGORY_ORDER],
        "items": items,
    }
    text = json.dumps(manifest, ensure_ascii=False, separators=(",", ":")) + "\n"
    tmp = out / ".manifest.json.tmp"
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, out / "manifest.json")
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--src", type=Path, required=True, help="folder of generated images named <id>.<ext>")
    parser.add_argument("--work", type=Path, required=True, help="state, rejects and review sheets (not deployed)")
    parser.add_argument("--out", type=Path, required=True, help="hosting folder, e.g. remote-content/public/wallpapers/v1")
    parser.add_argument("--prompts", type=Path, default=HERE / "prompts.json")
    parser.add_argument("--release-date", type=dt.date.fromisoformat, required=True)
    parser.add_argument("--visible", type=int, default=300, help="items visible on the release date")
    parser.add_argument("--per-day", type=int, default=3, help="items released each day after that")
    parser.add_argument("--heic-quality", type=int, default=75)
    parser.add_argument("--dup-threshold", type=int, default=5, help="max dHash bit distance for a near-duplicate")
    parser.add_argument("--dup-rms", type=float, default=12.0, help="max colour-grid RMS (0-255) for a near-duplicate")
    parser.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    parser.add_argument("--force", action="store_true", help="re-encode every id even when unchanged")
    parser.add_argument("--no-sheets", action="store_true")
    args = parser.parse_args()

    for tool in ("ffmpeg", "ffprobe", "sips"):
        if not shutil.which(tool):
            print(f"missing tool: {tool}", file=sys.stderr)
            return 2
    prompts = json.loads(args.prompts.read_text(encoding="utf-8"))["prompts"]
    args.work.mkdir(parents=True, exist_ok=True)
    for sub in ("f", "t"):
        (args.out / sub).mkdir(parents=True, exist_ok=True)
    state_path = args.work / "state.json"
    state: dict = json.loads(state_path.read_text()) if state_path.exists() else {}
    manifest_path = args.out / "manifest.json"
    previous: dict = json.loads(manifest_path.read_text()) if manifest_path.exists() else {}
    previous_dates = {i["id"]: i["date"] for i in previous.get("items", []) if "id" in i and "date" in i}

    sources = find_sources(args.src)
    unknown = sorted(set(sources) - {p["id"] for p in prompts})
    todo, skipped = [], 0
    for item in prompts:
        source = sources.get(item["id"])
        if not source:
            continue
        rec = state.get(item["id"], {})
        outputs = (args.out / "f" / f"{item['id']}.heic").exists() and (args.out / "t" / f"{item['id']}.jpg").exists()
        unchanged = rec.get("sig") == source_signature(source)
        if not args.force and unchanged and (outputs or rec.get("status") in ("rejected", "duplicate")):
            skipped += 1
            continue
        todo.append((item, source))

    started = time.monotonic()
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = {pool.submit(process_one, item, source, args.out, args.heic_quality): item for item, source in todo}
        for done, future in enumerate(futures, 1):
            item = futures[future]
            state[item["id"]] = future.result()
            if done % 50 == 0:
                state_path.write_text(json.dumps(state, indent=1))
                print(f"  {done}/{len(todo)} encoded", flush=True)
    encode_seconds = time.monotonic() - started

    near_duplicates(prompts, state, args.dup_threshold, args.dup_rms)
    for item in prompts:
        rec = state.get(item["id"])
        if rec and rec["status"] != "accepted":
            move_rejected(item["id"], args.out, args.work)
        elif rec and item["id"] in sources:
            # a former near-duplicate whose twin is gone: bring its outputs back
            for sub, name in (("f", f"{item['id']}.heic"), ("t", f"{item['id']}.jpg")):
                parked, live = args.work / "rejected" / name, args.out / sub / name
                if not live.exists() and parked.exists():
                    shutil.move(str(parked), str(live))
            if not (args.out / "f" / f"{item['id']}.heic").exists():
                rec["status"], rec["reason"] = "rejected", "outputs missing; re-run with --force"
        elif rec and item["id"] not in sources:
            rec["status"], rec["reason"] = "missing", "source removed"
            move_rejected(item["id"], args.out, args.work)
    state_path.write_text(json.dumps(state, indent=1))

    accepted = [p for p in prompts if state.get(p["id"], {}).get("status") == "accepted"]
    dates = schedule(accepted, previous_dates, args.release_date, args.visible, args.per_day)
    manifest = write_manifest(args.out, prompts, state, dates, previous)

    sheets = 0
    if not args.no_sheets:
        sheets = contact_sheets(prompts, state, args.out, args.work / "review", cols=12, width=2400)
        review_page(prompts, state, args.out, args.work / "review")

    statuses = Counter(state[p["id"]]["status"] for p in prompts if p["id"] in state)
    full_bytes = sum(state[p["id"]]["fullBytes"] for p in accepted)
    thumb_bytes = sum(state[p["id"]]["thumbBytes"] for p in accepted)
    last = max(dates.values()) if dates else "-"
    summary = {
        "prompts": len(prompts), "sources": len(sources), "encoded": len(todo), "skipped": skipped,
        "statuses": dict(statuses), "encodeSeconds": round(encode_seconds, 1),
        "secondsPerImage": round(encode_seconds / len(todo), 2) if todo else 0,
        "fullMB": round(full_bytes / 1e6, 1), "thumbMB": round(thumb_bytes / 1e6, 1),
        "manifestKB": round(manifest_path.stat().st_size / 1e3, 1),
        "items": len(manifest["items"]), "visibleOnRelease": sum(d == args.release_date.isoformat() for d in dates.values()),
        "lastDropDate": last, "contactSheets": sheets, "unknownSourceFiles": unknown,
        "flagged": sum(1 for p in accepted if state[p["id"]].get("flags")),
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

#!/usr/bin/env python3
"""Validate a wallpaper manifest v1 and, unless --manifest-only, every file it references.

    python3 scripts/wallpapers/validate.py remote-content/public/wallpapers/v1

Errors fail the run (exit 1); warnings are printed only. Standard library only: image sizes
are read from the JPEG SOF marker and the HEIC 'ispe' boxes, no decoder is needed.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import struct
import sys
from collections import Counter
from pathlib import Path, PurePosixPath

CATEGORIES = {"space", "nature", "ocean", "city", "cars", "animals", "abstract", "minimal", "neon", "anime"}
COLLECTIONS = {"depth"}
ID = re.compile(r"^w\d{4,6}$")
TAG = re.compile(r"^[a-z0-9][a-z0-9-]{0,23}$")
COLOR = re.compile(r"^#[0-9A-Fa-f]{6}$")
FULL_SIZE, THUMB_SIZE = (1788, 3876), (540, 1170)   # 9:19.5 crop of Seedream 9:21 4K; HEVC needs an even width
MAX_MANIFEST_BYTES = 1_000_000
MAX_FULL_BYTES, MAX_THUMB_BYTES = 8_000_000, 150_000


def jpeg_size(path: Path) -> tuple[int, int] | None:
    data = path.read_bytes()
    if data[:2] != b"\xff\xd8":
        return None
    i = 2
    while i + 9 < len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2):
            height, width = struct.unpack(">HH", data[i + 5:i + 9])
            return width, height
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    return None


def heic_size(path: Path) -> tuple[int, int] | None:
    head = path.read_bytes()[:256_000]
    if head[4:8] != b"ftyp" or head[8:12] not in (b"heic", b"heix", b"mif1", b"msf1"):
        return None
    sizes, start = [], 0
    while (at := head.find(b"ispe", start)) != -1:
        sizes.append(struct.unpack(">II", head[at + 8:at + 16]))
        start = at + 4
    return max(sizes, key=lambda s: s[0] * s[1]) if sizes else None


def safe_file(root: Path, relative: object, folder: str, suffix: str, errors: list[str], where: str) -> Path | None:
    if not isinstance(relative, str):
        errors.append(f"{where}: path missing")
        return None
    path = PurePosixPath(relative)
    if path.is_absolute() or ".." in path.parts or len(path.parts) != 2 or path.parts[0] != folder or path.suffix != suffix:
        errors.append(f"{where}: path must be {folder}/<name>{suffix}, got {relative!r}")
        return None
    return root / folder / path.name


def validate(root: Path, manifest_only: bool, today: dt.date | None,
             daily_from: dt.date | None = None) -> tuple[list[str], list[str], dict]:
    errors: list[str] = []
    warnings: list[str] = []
    raw = (root / "manifest.json").read_bytes()
    if len(raw) > MAX_MANIFEST_BYTES:
        errors.append(f"manifest is {len(raw)} bytes, over {MAX_MANIFEST_BYTES}")
    manifest = json.loads(raw)
    if manifest.get("version") != 1:
        errors.append("version must be 1")
    try:
        dt.datetime.fromisoformat(str(manifest.get("generatedAt", "")).replace("Z", "+00:00"))
    except ValueError:
        errors.append("generatedAt must be an ISO timestamp")
    features = manifest.get("features", {})
    if not isinstance(features, dict) or not all(isinstance(v, bool) for v in features.values()):
        errors.append("features must map names to booleans")
    if not isinstance(manifest.get("livePhotoRecipe", "default"), str):
        errors.append("livePhotoRecipe must be a string")
    cats = manifest.get("categories", [])
    cat_ids = [c.get("id") for c in cats if isinstance(c, dict)]
    if set(cat_ids) != CATEGORIES or len(cat_ids) != len(CATEGORIES):
        errors.append(f"categories must list exactly {sorted(CATEGORIES)}")
    for c in cats:
        if c.get("titleKey") != f"wall.category.{c.get('id')}":
            errors.append(f"category {c.get('id')}: titleKey must be wall.category.{c.get('id')}")

    items = manifest.get("items")
    if not isinstance(items, list):
        return errors + ["items must be a list"], warnings, {}
    seen: set[str] = set()
    referenced: set[Path] = set()
    dates: Counter = Counter()
    full_total = thumb_total = 0
    for index, item in enumerate(items):
        where = f"items[{index}]"
        if not isinstance(item, dict):
            errors.append(f"{where}: not an object")
            continue
        item_id = item.get("id")
        where = f"{where} {item_id}"
        if not isinstance(item_id, str) or not ID.match(item_id):
            errors.append(f"{where}: bad id")
        elif item_id in seen:
            errors.append(f"{where}: duplicate id")
        seen.add(str(item_id))
        if item.get("category") not in CATEGORIES:
            errors.append(f"{where}: unknown category {item.get('category')!r}")
        tags = item.get("tags", [])
        if not isinstance(tags, list) or not all(isinstance(t, str) and TAG.match(t) for t in tags):
            errors.append(f"{where}: tags must be short lowercase strings")
        collections = item.get("collections", [])
        if not isinstance(collections, list) or not set(collections) <= COLLECTIONS:
            errors.append(f"{where}: collections must be a subset of {sorted(COLLECTIONS)}")
        if not isinstance(item.get("color"), str) or not COLOR.match(item["color"]):
            errors.append(f"{where}: color must be #RRGGBB")
        if not isinstance(item.get("pro"), bool):
            errors.append(f"{where}: pro must be a boolean")
        try:
            dates[dt.date.fromisoformat(item.get("date", "")).isoformat()] += 1
        except (TypeError, ValueError):
            errors.append(f"{where}: date must be YYYY-MM-DD")
        for key, folder, suffix, size, cap, reader in (
                ("thumb", "t", ".jpg", THUMB_SIZE, MAX_THUMB_BYTES, jpeg_size),
                ("full", "f", ".heic", FULL_SIZE, MAX_FULL_BYTES, heic_size)):
            path = safe_file(root, item.get(key), folder, suffix, errors, f"{where}.{key}")
            if path is None or manifest_only:
                continue
            referenced.add(path)
            if not path.is_file():
                errors.append(f"{where}.{key}: missing file {path}")
                continue
            nbytes = path.stat().st_size
            if not 0 < nbytes <= cap:
                errors.append(f"{where}.{key}: {nbytes} bytes outside 1..{cap}")
            actual = reader(path)
            if actual != size:
                errors.append(f"{where}.{key}: size {actual}, expected {size[0]}x{size[1]}")
            if key == "full":
                full_total += nbytes
            else:
                thumb_total += nbytes

    if not manifest_only:
        for folder in ("f", "t"):
            for path in sorted((root / folder).glob("*")) if (root / folder).is_dir() else []:
                if path.is_file() and not path.name.startswith(".") and path not in referenced:
                    warnings.append(f"orphan file not in manifest (would still be deployed): {path}")

    count = len(items)
    stats = {"items": count, "fullMB": round(full_total / 1e6, 1), "thumbMB": round(thumb_total / 1e6, 1),
             "manifestKB": round(len(raw) / 1e3, 1)}
    if count:
        first = min(dates)
        free = sum(1 for i in items if isinstance(i, dict) and i.get("pro") is False)
        depth = sum(1 for i in items if isinstance(i, dict) and "depth" in i.get("collections", []))
        per_cat = Counter(i.get("category") for i in items if isinstance(i, dict))
        stats.update({"firstDate": first, "lastDate": max(dates), "visibleOnFirstDate": dates[first],
                      "free": free, "depth": depth, "perCategory": dict(sorted(per_cat.items()))})
        if not 0.2 <= free / count <= 0.32:
            warnings.append(f"free share {free / count:.0%} outside 20-32%")
        busy = {d: n for d, n in dates.items() if d != first and n > 3}
        if busy:
            warnings.append(f"days with more than 3 drops after launch: {busy}")
        if daily_from:
            # the app's "Today" is the first item dated today: from daily_from on, exactly one per day, no gaps
            start = daily_from.isoformat()
            crowded = {d: n for d, n in dates.items() if d >= start and n != 1}
            if crowded:
                errors.append(f"days from {start} with more than one item: {crowded}")
            tail = sorted(d for d in dates if d >= start)
            if tail:
                span = (dt.date.fromisoformat(tail[-1]) - daily_from).days + 1
                if span != len(tail):
                    errors.append(f"daily drops from {start} to {tail[-1]} leave {span - len(tail)} days without an item")
            stats["dailyFrom"] = start
            stats["daily"] = len(tail)
            stats["datedBefore"] = sum(n for d, n in dates.items() if d < start)
        if today:
            stats["visibleOn" + today.isoformat()] = sum(n for d, n in dates.items() if d <= today.isoformat())
    return errors, warnings, stats


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("root", type=Path, help="folder holding manifest.json, t/ and f/")
    parser.add_argument("--manifest-only", action="store_true", help="skip file checks (e.g. a fresh checkout)")
    parser.add_argument("--today", type=dt.date.fromisoformat, help="also report how many items are visible on this day")
    parser.add_argument("--daily-from", type=dt.date.fromisoformat,
                        help="require exactly one item per day, without gaps, from this day on")
    args = parser.parse_args()
    try:
        errors, warnings, stats = validate(args.root, args.manifest_only, args.today, args.daily_from)
    except (OSError, json.JSONDecodeError) as error:
        print(f"ERROR: cannot read manifest: {error}", file=sys.stderr)
        return 1
    for line in warnings[:50]:
        print(f"WARN: {line}")
    for line in errors[:100]:
        print(f"ERROR: {line}", file=sys.stderr)
    print(json.dumps(stats, indent=1))
    print(f"{'FAILED' if errors else 'OK'}: {len(errors)} errors, {len(warnings)} warnings")
    return 1 if errors else 0


if __name__ == "__main__":
    raise SystemExit(main())

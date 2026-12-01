#!/usr/bin/env python3
"""Dry-run helper: write a synthetic placeholder image for every prompt id (no network, no cost).

    python3 scripts/wallpapers/make_placeholders.py --out /tmp/wc/src [--bad]

Each image is a seeded ffmpeg gradient with grain at the planned model size (1456x3152 PNG),
AMOLED ids are mostly true black. --bad replaces four ids with deliberately faulty files
(blank, square, tiny, exact copy) to prove the pipeline rejects them.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
BAD = {"w0004": "blank", "w0010": "square", "w0020": "tiny", "w0030": "copy-of-w0029"}


def colours(seed: str, n: int) -> list[str]:
    digest = hashlib.sha256(seed.encode()).hexdigest()
    return [f"0x{digest[i * 6:i * 6 + 6]}" for i in range(n)]


def make(item: dict, out: Path, width: int, height: int, bad: bool) -> None:
    target = out / f"{item['id']}.png"
    kind = BAD.get(item["id"]) if bad else None
    if target.exists() and not kind:
        return
    look_id = "w0029" if kind == "copy-of-w0029" else item["id"]   # same seed => same pixels
    seed = int(look_id[1:])
    c = colours(look_id, 4)
    if kind == "blank":
        source = f"color=c={c[0]}:s={width}x{height}:d=1"
        vf = "null"
    else:
        w, h = (width, width) if kind == "square" else (400, 866) if kind == "tiny" else (width, height)
        source = (f"gradients=s={w}x{h}:c0={c[0]}:c1={c[1]}:c2={c[2]}:c3={c[3]}:nb_colors=4:"
                  f"seed={seed}:type={['linear', 'radial', 'circular', 'spiral'][seed % 4]}:d=1")
        vf = "noise=alls=10:allf=t"
        if "amoled" in item["tags"]:
            inside = f"lt(hypot(X-W*{0.3 + (seed % 5) * 0.1:.1f},Y-H*0.62),W*0.18)"
            vf += (f",format=gbrp,geq=r='if({inside},r(X,Y),0)':g='if({inside},g(X,Y),0)'"
                   f":b='if({inside},b(X,Y),0)'")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", source, "-vf", vf,
                    "-frames:v", "1", "-compression_level", "1", str(target)], check=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--prompts", type=Path, default=HERE / "prompts.json")
    parser.add_argument("--size", default="1456x3152")
    parser.add_argument("--bad", action="store_true")
    parser.add_argument("--jobs", type=int, default=8)
    args = parser.parse_args()
    width, height = (int(v) for v in args.size.split("x"))
    args.out.mkdir(parents=True, exist_ok=True)
    prompts = json.loads(args.prompts.read_text())["prompts"]
    with ThreadPoolExecutor(args.jobs) as pool:
        list(pool.map(lambda p: make(p, args.out, width, height, args.bad), prompts))
    print(f"placeholders ready in {args.out} ({len(prompts)} ids{', 4 faulty' if args.bad else ''})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

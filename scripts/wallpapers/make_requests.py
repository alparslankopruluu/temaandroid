#!/usr/bin/env python3
"""Write the exact Wiro request bodies for the real run. Offline: submits nothing, costs nothing.

    python3 scripts/wallpapers/make_requests.py --out WORK/requests [--ids w0001,w0002] [--batch 25]

Writes generate-NNN.json batches for Wiro `bytedance/seedream-v4-5` (Seedream 4.5): one
`run_model` call per prompt id, `key` = id. 4K at 9:21 renders about 2.7k x 6.3k, which the
pipeline centre-crops the 1789x4176 output to 9:19.5 (1788x3876) without scaling, so no upscaler is needed.
Save each result as SRC/<id>.<ext> (png or jpeg), then run pipeline.py.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
MODEL = "bytedance/seedream-v4-5"
LISTED_PRICE_USD = 0.04   # Wiro listing, "per output file"; confirm with get_task_price on the first task


def params(prompt: dict) -> dict:
    return {"prompt": prompt["prompt"], "resolution": "4k", "aspectRatio": "9:21",
            "maxImages": 1, "watermark": "false"}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--prompts", type=Path, default=HERE / "prompts.json")
    parser.add_argument("--ids", help="comma-separated subset, e.g. a pilot or rejects to regenerate")
    parser.add_argument("--batch", type=int, default=25)
    args = parser.parse_args()
    prompts = json.loads(args.prompts.read_text())["prompts"]
    if args.ids:
        wanted = set(args.ids.split(","))
        prompts = [p for p in prompts if p["id"] in wanted]
    args.out.mkdir(parents=True, exist_ok=True)
    for start in range(0, len(prompts), args.batch):
        chunk = prompts[start:start + args.batch]
        body = [{"key": p["id"], "model": MODEL, "params": params(p)} for p in chunk]
        (args.out / f"generate-{start // args.batch + 1:03d}.json").write_text(json.dumps(body, indent=1))
    batches = (len(prompts) + args.batch - 1) // args.batch
    print(f"{len(prompts)} requests in {batches} batches -> {args.out}; "
          f"listed cost ${len(prompts) * LISTED_PRICE_USD:.2f} at ${LISTED_PRICE_USD}/image")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

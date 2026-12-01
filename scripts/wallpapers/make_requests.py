#!/usr/bin/env python3
"""Write the exact fal request bodies for the real run. Offline: submits nothing, costs nothing.

    python3 scripts/wallpapers/make_requests.py --out WORK/requests [--ids w0001,w0002] [--batch 25]

Writes generate-NNN.json batches for bytedance/seedream/v5.5/text-to-image (one request per
prompt id, `index` = position, `key` = id) and upscale-template.json for the optional
fal-ai/seedvr/upscale/image pass. Save each result as SRC/<id>.png, then run pipeline.py.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
GENERATE_ENDPOINT = "bytedance/seedream/v5.5/text-to-image"
UPSCALE_ENDPOINT = "fal-ai/seedvr/upscale/image"
# 9:19.5 at the model's 4,624,220-pixel ceiling, multiples of 16: 1456x3152 (ratio 0.4619)
IMAGE_SIZE = {"width": 1456, "height": 3152}


def generate_input(prompt: dict) -> dict:
    return {
        "prompt": prompt["prompt"],
        "image_size": IMAGE_SIZE,
        "num_images": 1,
        "output_format": "png",
        "background": "opaque",
        "watermark": False,
        "enable_safety_checker": True,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--prompts", type=Path, default=HERE / "prompts.json")
    parser.add_argument("--ids", help="comma-separated subset, e.g. rejects to regenerate")
    parser.add_argument("--batch", type=int, default=25)
    args = parser.parse_args()
    prompts = json.loads(args.prompts.read_text())["prompts"]
    if args.ids:
        wanted = set(args.ids.split(","))
        prompts = [p for p in prompts if p["id"] in wanted]
    args.out.mkdir(parents=True, exist_ok=True)
    for start in range(0, len(prompts), args.batch):
        chunk = prompts[start:start + args.batch]
        body = {"endpoint_id": GENERATE_ENDPOINT,
                "requests": [{"index": i, "key": p["id"], "endpoint_id": GENERATE_ENDPOINT,
                              "input": generate_input(p)} for i, p in enumerate(chunk)]}
        (args.out / f"generate-{start // args.batch + 1:03d}.json").write_text(json.dumps(body, indent=1))
    (args.out / "upscale-template.json").write_text(json.dumps({
        "endpoint_id": UPSCALE_ENDPOINT,
        "input": {"image_url": "<seedream result url>", "upscale_mode": "factor", "upscale_factor": 1.5,
                  "noise_scale": 0.1, "output_format": "png", "enable_safety_checker": True},
        "note": "1456x3152 x1.5 = 2184x4728; pipeline.py centre-crops/scales to 2160x4680",
    }, indent=1))
    print(f"{len(prompts)} generate requests in {(len(prompts) + args.batch - 1) // args.batch} batches -> {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""Read-only source texture audit; no game or GPU rendering.

Optional QA dependency: Pillow, with WebP support. Albedo is decoded as
sRGB; normal/ORM are data channels and are deliberately not linearized.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Iterable

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ASSETS = ROOT / "assets/environment/shared_pbr/v1"
LUMA = (0.2126, 0.7152, 0.0722)
CHANNELS = ("r", "g", "b")


def srgb_linear(value: float) -> float:
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


LINEAR = tuple(srgb_linear(i / 255.0) for i in range(256))
RAW = tuple(i / 255.0 for i in range(256))


def weighted_mean(hist: Iterable[int], values: Iterable[float]) -> float:
    bins = tuple(hist)
    count = sum(bins)
    if count <= 0:
        raise ValueError("empty histogram")
    return sum(n * v for n, v in zip(bins, values)) / count


def quantile(hist: list[int], values: tuple[float, ...], fraction: float) -> float:
    count = sum(hist)
    if not 0 <= fraction <= 1 or count <= 0:
        raise ValueError("invalid quantile")
    target = max(1, int(count * fraction + 0.999999999))
    cumulative = 0
    for index, value in enumerate(hist):
        cumulative += value
        if cumulative >= target:
            return values[index]
    raise ValueError("invalid histogram")


def rgb_histogram(path: Path) -> tuple[tuple[int, int], list[list[int]]]:
    with Image.open(path) as image:
        rgb = image.convert("RGB")
        histogram = rgb.histogram()
        return rgb.size, [histogram[i * 256:(i + 1) * 256] for i in range(3)]


def relative_detail(hist: list[int], mean: float, strength: float, low: float, high: float) -> dict:
    # Reproduce P8's bounded albedo modulation, not Godot lighting.
    ratios = [v / max(mean, .01) for v in LINEAR]
    mod = [1 + strength * (max(low, min(high, v)) - 1) for v in ratios]
    count = sum(hist)
    return {
        "mean_multiplier": weighted_mean(hist, mod),
        "clipped_fraction": sum(n for n, ratio in zip(hist, ratios) if ratio < low or ratio > high) / count,
    }


def audit(root: Path) -> dict:
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    sets = {}
    file_count = 0
    for role, source in sorted(manifest["sources"].items()):
        row = {"asset": source["asset"], "files": {}}
        expected = {f"{role}_{kind}.webp" for kind in ("albedo", "normal", "orm")}
        if set(source["files"]) != expected:
            raise ValueError(f"{role}: unexpected map set")
        for name, info in sorted(source["files"].items()):
            path = root / name
            data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            if digest != info["sha256"] or len(data) != info["bytes"]:
                raise ValueError(f"{name}: manifest mismatch")
            size, hist = rgb_histogram(path)
            if size != (source["resolution"], source["resolution"]):
                raise ValueError(f"{name}: manifest resolution mismatch")
            albedo = name.endswith("_albedo.webp")
            values = LINEAR if albedo else RAW
            means = [weighted_mean(h, values) for h in hist]
            stats = {
                "sha256": digest, "bytes": len(data), "size": list(size),
                "encoding": "srgb_to_linear" if albedo else "raw_data",
                "mean_rgb": means,
                "p10_rgb": [quantile(h, values, .1) for h in hist],
                "p90_rgb": [quantile(h, values, .9) for h in hist],
            }
            if albedo:
                stats["linear_mean_luma"] = sum(w * m for w, m in zip(LUMA, means))
                stats["normalized_detail_example"] = [
                    relative_detail(h, m, .65, .45, 1.75) for h, m in zip(hist, means)
                ]
            row["files"][name] = stats
            file_count += 1
        sets[role] = row
    return {"schema": 1, "source_texture_only": True, "gpu_or_fps_measured": False,
            "verified_files": file_count, "sets": sets}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = audit(args.assets)
    # Do not overwrite historical evidence.
    with args.out.open("x", encoding="utf-8") as output:
        json.dump(result, output, indent=2)
        output.write("\n")
    print(f"Verified {result['verified_files']} source textures from {len(result['sets'])} sets.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

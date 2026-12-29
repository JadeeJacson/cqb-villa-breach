#!/usr/bin/env python3
"""CPU albedo-only swatches for the independent Q1 calibration gallery.

No lighting, normal/roughness shading, tone mapping or GPU is simulated.
Source palette and shader constants are deliberately frozen for this comparison.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from audit_scan_materials import DEFAULT_ASSETS, LINEAR, LUMA, srgb_linear, weighted_mean

ROWS = (
    ("Wood", "wood", (.55, .38, .24), (.1223, .0886, .0710)),
    ("Light wood", "wood", (.75, .60, .42), (.1223, .0886, .0710)),
    ("Dark wood", "wood", (.33, .23, .16), (.1223, .0886, .0710)),
    ("Fabric", "fabric", (.38, .42, .50), (.4647, .4762, .4854)),
    ("Dark fabric", "fabric", (.17, .19, .23), (.4647, .4762, .4854)),
)
ARMS = (("Flat anchor", -1.0), ("Raw multiply", 0.0),
        ("35% correction", .35), ("Normalized", 1.0))


def linear_srgb(value: float) -> int:
    value = max(0.0, min(1.0, value))
    return round(255 * (12.92 * value if value <= .0031308 else 1.055 * value ** (1 / 2.4) - .055))


def curves(tint: tuple[float, ...], means: tuple[float, ...], correction: float) -> list[list[float]]:
    result = []
    for channel in range(3):
        base = srgb_linear(tint[channel])
        values = []
        for scan in LINEAR:
            relative = max(.45, min(1.75, scan / max(means[channel], .01)))
            normalized = 1 + .65 * (relative - 1)
            multiplier = 1 if correction < 0 else scan * (1 - correction) + normalized * correction
            values.append(max(0, min(1, base * multiplier)))
        result.append(values)
    return result


def preview(assets: Path, image_path: Path, report_path: Path) -> dict:
    manifest = json.loads((assets / "manifest.json").read_text(encoding="utf-8"))
    images = {}
    for role in ("wood", "fabric"):
        name = f"{role}_albedo.webp"
        file = assets / name
        if hashlib.sha256(file.read_bytes()).hexdigest() != manifest["sources"][role]["files"][name]["sha256"]:
            raise ValueError(f"{name}: manifest mismatch")
        with Image.open(file) as image:
            images[role] = image.convert("RGB")
    canvas = Image.new("RGB", (1160, 938), "#252a31")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default(size=22)
    small = ImageFont.load_default(size=16)
    draw.text((28, 20), "Q1 | Material albedo calibration", fill="#f0f2f5", font=font)
    draw.text((28, 54), "Source-pixel comparison only; not a Godot render or lighting simulation.", fill="#c4cad4", font=small)
    cols = [170 + 244 * i for i in range(4)]
    for x, (label, _) in zip(cols, ARMS):
        draw.text((x, 90), label, fill="#f0f2f5", font=small)
    report = {"schema": 1, "source_pixel_albedo_only": True, "gpu_or_fps_measured": False, "rows": []}
    for i, (label, role, tint, means) in enumerate(ROWS):
        img = images[role]
        hist = [channel.histogram() for channel in img.split()]
        anchor = sum(w * srgb_linear(c) for w, c in zip(LUMA, tint))
        row = {"name": label, "role": role, "authored_tint_srgb": tint, "scan_mean": means, "arms": {}}
        y = 118 + i * 160
        draw.text((28, y + 39), label, fill="#f0f2f5", font=font)
        for x, (name, correction) in zip(cols, ARMS):
            maps = curves(tint, means, correction)
            mean = [weighted_mean(h, v) for h, v in zip(hist, maps)]
            luma = sum(w * v for w, v in zip(LUMA, mean))
            ratio = luma / anchor
            row["arms"][name] = {"linear_mean_rgb": mean, "linear_mean_luma": luma,
                                  "fraction_of_flat_anchor": ratio}
            rgb = Image.merge("RGB", [channel.point([linear_srgb(v) for v in vals])
                                      for channel, vals in zip(img.split(), maps)])
            canvas.paste(rgb.resize((225, 119), Image.Resampling.LANCZOS), (x, y))
            draw.text((x, y + 124), f"{ratio * 100:.1f}% of anchor", fill="#c4cad4", font=small)
        report["rows"].append(row)
    if image_path.exists() or report_path.exists():
        raise FileExistsError("choose new output paths")
    canvas.save(image_path)
    with report_path.open("x", encoding="utf-8") as output:
        json.dump(report, output, indent=2)
        output.write("\n")
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assets", type=Path, default=DEFAULT_ASSETS)
    parser.add_argument("--image", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    preview(args.assets, args.image, args.report)

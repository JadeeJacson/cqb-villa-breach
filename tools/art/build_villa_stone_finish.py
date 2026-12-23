"""Bake an original periodic 3.2m limestone slab, without slab joins or UV edits.

Run from any directory: python3 tools/art/build_villa_stone_finish.py
Requires numpy and Pillow. No external photographs or downloaded assets.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/environment/villa_honed_stone"


def noise(x, y, cells, seed):
    """Smooth noise on a torus: all levels agree at opposite UV borders."""
    corners = np.random.default_rng(seed).uniform(-1, 1, (cells, cells))
    px, py = x * cells, y * cells
    ix, iy = np.floor(px).astype(int), np.floor(py).astype(int)
    sx, sy = px - ix, py - iy
    sx, sy = sx * sx * (3 - 2 * sx), sy * sy * (3 - 2 * sy)
    def at(dx, dy):
        return corners[(iy + dy) % cells, (ix + dx) % cells]
    return ((1 - sx) * at(0, 0) + sx * at(1, 0)) * (1 - sy) + ((1 - sx) * at(0, 1) + sx * at(1, 1)) * sy


def maps(size=1024):
    y, x = (np.indices((size, size), dtype=np.float64) + .5) / size
    wx = x + .094 * noise(x, y, 4, 28) + .021 * noise(x, y, 12, 32)
    wy = y + .075 * noise(x, y, 4, 15) + .018 * noise(x, y, 15, 17)
    coarse = noise(wx, wy, 6, 23)
    mottle = .59 * noise(wx, wy, 14, 19) + .27 * noise(wx, wy, 32, 47) + .14 * noise(wx, wy, 68, 73)
    grain = noise(wx, wy, 247, 7)
    # A folded bedding plane with a fine split that rejoins in the parent
    # vein. Both envelopes dissolve locally to avoid mechanical stripes.
    bed = 2 * wx + 3 * wy + .38 * noise(wx, wy, 3, 49) + .058 * mottle
    def ridge(phase, width):
        return np.exp(-(np.sin(np.pi * phase) / width) ** 2)
    exposure = np.clip(.40 + 1.20 * noise(wx, wy, 5, 12), 0, 1)
    vein = ridge(bed, .12) * (.32 + .68 * exposure)
    split = ridge(bed + .10 + .13 * noise(wx, wy, 5, 63), .045) * exposure
    chalk = ridge(bed - .21 - .12 * coarse, .16) * np.clip(.38 + .85 * mottle, 0, 1)
    pore = np.clip((grain - .67) * 2.8, 0, 1) * (.45 + .55 * np.maximum(0, coarse))
    tone = 11 * coarse + 10 * mottle + 4 * grain - 24 * vein - 15 * split + 13 * chalk - 10 * pore
    warmth = 2.4 * coarse + 2 * exposure
    color = np.stack([177 + tone + warmth, 163 + tone, 143 + tone - warmth], axis=2)
    rough = .51 + .042 * mottle + .034 * grain + .045 * vein + .026 * pore
    return (Image.fromarray(np.uint8(np.clip(color, 0, 255).round())),
            Image.fromarray(np.uint8(np.clip(rough * 255, 0, 255).round())))


def build(out):
    out.mkdir(parents=True, exist_ok=True)
    color, rough = maps()
    color.save(out / "slab_albedo.jpg", quality=94, subsampling=0, optimize=True)
    rough.resize((512, 512), Image.Resampling.LANCZOS).save(out / "slab_roughness.png", optimize=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=OUT)
    build(parser.parse_args().output)

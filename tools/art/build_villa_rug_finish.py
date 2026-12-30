#!/usr/bin/env python3
"""Bake the villa living-room rug's full-face textile artwork.

Inputs are the CC0 linen maps already packed in material_linen.gltf. New dye
pattern, pile relief and matte-finish treatment are original project artwork.
No network fetch, scene, indices, mesh or physics modifications.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import io
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/environment/villa_living/material_linen.gltf"
DEST = ROOT / "assets/environment/villa_textile_finish"
WIDTH, LENGTH, TILE = 3.65, 3.90, .65
SIZE = 2048
MATERIAL_SIZE = 1024


def linen_maps():
    gltf = json.loads(SOURCE.read_text())
    buffers = [base64.b64decode(b["uri"].split(",")[1]) for b in gltf["buffers"]]
    images = {}
    for image in gltf["images"]:
        view = gltf["bufferViews"][image["bufferView"]]
        start = view.get("byteOffset", 0)
        data = buffers[view["buffer"]][start:start + view["byteLength"]]
        images[image["name"].removeprefix("linen_")] = Image.open(io.BytesIO(data)).convert("RGB")
    return images


def repeated(source, size):
    """Match the original local-metre UV projection; wrap and filter each tile."""
    pixels = np.asarray(source, dtype=np.float32) / 255
    height, width = pixels.shape[:2]
    # Input source V already follows glTF's top-to-bottom image convention.
    u = ((np.arange(size) + .5) / size - .5) * (WIDTH / TILE) * width - .5
    v = (((np.arange(size) + .5) / size - .5) * (LENGTH / TILE) + 1) * height - .5
    iu, iv = np.floor(u).astype(int), np.floor(v).astype(int)
    fx, fy = (u - iu)[None, :, None], (v - iv)[:, None, None]
    a = pixels[np.ix_(iv % height, iu % width)]
    b = pixels[np.ix_(iv % height, (iu + 1) % width)]
    c = pixels[np.ix_((iv + 1) % height, iu % width)]
    d = pixels[np.ix_((iv + 1) % height, (iu + 1) % width)]
    return ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy).astype(np.float32)


def textile(size):
    """Distance in metres from the real hem, not a repeated border per UV tile."""
    x = (np.arange(size, dtype=np.float32)[None, :] + .5) / size * WIDTH
    y = (np.arange(size, dtype=np.float32)[:, None] + .5) / size * LENGTH
    edge = np.minimum(np.minimum(x, WIDTH - x), np.minimum(y, LENGTH - y))
    feather = max(WIDTH, LENGTH) / size * 1.3

    def band(start, end):
        return np.clip((edge - start) / feather, 0., 1.) * np.clip((end - edge) / feather, 0., 1.)

    # Quiet oat/olive wool field, with natural thin/thick woven borders.
    field = np.empty((size, size, 3), np.float32)
    field[...] = [0.935, 0.930, 0.875]

    def tint(mask, rgb):
        field[:] += mask[..., None] * (np.array(rgb, np.float32) - field)

    tint(band(0, .038), [.67, .68, .60])              # bound edge
    tint(band(.042, .063), [1., .97, .84])            # fine outer welt
    tint(band(.075, .204), [.72, .76, .68])           # muted jacquard band
    tint(band(.212, .228), [1., .97, .86])            # inside piping
    tint(band(.241, .255), [.65, .67, .60])

    # Continuous perimeter herringbone. Corners share the same nearest-edge
    # pattern; mirrored orientation means the pairs turn into one another.
    x_edge = np.minimum(x, WIDTH - x)
    y_edge = np.minimum(y, LENGTH - y)
    along = np.where(x_edge < y_edge, y - LENGTH * .5, x - WIDTH * .5)
    pitch = .085
    phase = np.abs((along / pitch + .5) % 1. - .5)
    zig = np.abs(phase - (edge - .104) / .14) < .065
    motif = band(.108, .172) * zig.astype(np.float32)
    tint(motif, [.96, .95, .85])

    # Broad-scale subtle variation across dyed yarn batches, not painted dirt.
    variation = 1. + .020 * np.sin(x * 47. + np.sin(y * 13.)) + .016 * np.cos(y * 61. + x * 1.7)
    field *= variation[..., None]
    # Raised binding and tightly woven details have only very small relief.
    pile = -.020 * band(0, .038) + .016 * band(.042, .063) + .012 * motif
    return field, pile


def put(path, pixels, quality):
    image = Image.fromarray(np.uint8(np.round(np.clip(pixels, 0, 1) * 255)), "RGB")
    image.save(path, quality=quality, subsampling=0, optimize=True)


def build(dest):
    dest.mkdir(parents=True, exist_ok=True)
    original = linen_maps()
    field, _ = textile(SIZE)
    grain = repeated(original["color"], SIZE)
    put(dest / "living_rug_albedo.jpg", grain * field, 84)
    _, pile = textile(SIZE)
    normal = repeated(original["normal"], SIZE) * 2. - 1.
    # Existing fine woven normals remain at their original physical frequency.
    # Integrate shallow altered pile with the source normals and renormalize.
    dy, dx = np.gradient(pile)
    normal[..., 0] -= dx * 3.
    normal[..., 1] += dy * 3.   # OpenGL +Y convention, image V increases downward
    normal /= np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-6)
    put(dest / "living_rug_normal.jpg", normal * .5 + .5, 85)
    field, _ = textile(MATERIAL_SIZE)
    orm = repeated(original["orm"], MATERIAL_SIZE)
    orm[..., 0] = np.clip(.60 + orm[..., 0] * .4, 0, 1)   # soft cavity AO, not a baked scene shadow
    orm[..., 1] = np.clip(.70 + orm[..., 1] * .26 - .045 * (1. - field[..., 0]), 0, 1)
    orm[..., 2] = 0.  # wool is a dielectric, never a metallic tint
    put(dest / "living_rug_orm.jpg", orm, 88)
    record = {
        "source": SOURCE.relative_to(ROOT).as_posix(),
        "source_sha256": hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
        "source_asset": "https://polyhaven.com/a/rough_linen",
        "source_license": "CC0-1.0",
        "recipe": "build_villa_rug_finish.py / symmetric full-face woven border in metres",
        "dimensions_metres": [WIDTH, LENGTH],
        "files": {},
    }
    for path in sorted(dest.glob("living_rug_*.jpg")):
        record["files"][path.name] = {
            "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
            "bytes": path.stat().st_size,
            "size": Image.open(path).size,
        }
    (dest / "manifest.json").write_text(json.dumps(record, indent=2) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=DEST)
    build(parser.parse_args().out)

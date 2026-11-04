# -*- coding: utf-8 -*-
"""AR 家族第一人称手臂材质贴图生成器（样板，2026-11-04）。

程序化生成 1024 级可平铺 PBR 贴图，替代 hands_v4 的 128 级小贴图：
  fabric_detail.png  袖子织物：R=织纹明度变化 G=粗糙度基底(≈0.87) B=磨损/色差
  fabric_normal.png  平纹编织法线（经纬交织微纹理）
  leather_detail.png 手套革面：R=粒面明度 G=粗糙度基底(≈0.55) B=毛孔暗斑
  leather_normal.png 革面粒纹法线（细颗粒）
通道语义与 scripts/fps/ar/fps_ar_surface.gdshader 对齐。
用法：python3 tools/fps/gen_ar_arm_tiles.py
输出（真源）：assets/fps/ar/arm_materials/material_tiles.json
  —— 与 hands_v4/material_tiles.json 同 schema 的 base64 PNG 包（仓库 .gitignore
  排除 assets/**/*.png 松散贴图，JSON 才是入库真源）；同名 .png 仅作本地预览。
"""
import numpy as np
from PIL import Image
import os

SEED = 20261104
SIZE = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "fps", "ar", "arm_materials")
rng = np.random.default_rng(SEED)


def tileable_noise(size, cells):
    """周期点阵值噪声（天然可平铺）。cells 必须是整数周期数。"""
    grid = rng.random((cells, cells))
    y, x = np.mgrid[0:size, 0:size]
    fx = x / size * cells
    fy = y / size * cells
    x0 = np.floor(fx).astype(int) % cells
    y0 = np.floor(fy).astype(int) % cells
    x1 = (x0 + 1) % cells
    y1 = (y0 + 1) % cells
    tx = fx - np.floor(fx)
    ty = fy - np.floor(fy)
    sx = tx * tx * (3 - 2 * tx)
    sy = ty * ty * (3 - 2 * ty)
    top = grid[y0, x0] * (1 - sx) + grid[y0, x1] * sx
    bot = grid[y1, x0] * (1 - sx) + grid[y1, x1] * sx
    return top * (1 - sy) + bot * sy


def fbm(size, base_cells, octaves=4):
    out = np.zeros((size, size))
    amp, cells = 1.0, base_cells
    for _ in range(octaves):
        out += amp * tileable_noise(size, cells)
        amp *= 0.55
        cells *= 2
    return out / out.max()


def height_to_normal(h, strength):
    gx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    gy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    n = np.dstack([-gx, -gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


import base64, io, json

_tiles = {}


def save(name, arr):
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray(arr)
    img.save(os.path.join(OUT, name))  # 本地预览（gitignored）
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    _tiles[name[:-4]] = base64.b64encode(buf.getvalue()).decode("ascii")
    print(name, arr.shape, arr.dtype)


y, x = np.mgrid[0:SIZE, 0:SIZE]

# ---------------- fabric ----------------
# 平纹编织高度：经纬纱线交替隆起（周期 8px/纱），叠加纱线内纤维丝与大尺度不均匀。
weave = np.sin(x * np.pi / 4.0) * np.sin(y * np.pi / 4.0)
weave = np.sign(weave) * np.abs(weave) ** 0.6
thread = fbm(SIZE, 64, 3)          # 纱线级起伏
fiber = fbm(SIZE, 256, 2)          # 纤维丝
mottle = fbm(SIZE, 6, 3)           # 大尺度色差/旧化
fabric_h = weave * 0.68 + (thread - 0.5) * 0.26 + (fiber - 0.5) * 0.10

fabric_r = np.clip(0.86 + weave * 0.035 + (thread - 0.5) * 0.07 + (mottle - 0.5) * 0.07, 0.55, 1.0)
worn = np.clip((mottle - 0.55) * 1.6, 0.0, 1.0) * 0.5 + np.clip((fiber - 0.62) * 2.0, 0.0, 1.0) * 0.18
fabric_g = np.clip(0.87 + (thread - 0.5) * 0.07 - worn * 0.05 + (fbm(SIZE, 24, 2) - 0.5) * 0.04, 0.82, 0.95)
fabric_b = np.clip(0.5 + (mottle - 0.5) * 0.55 + worn * 0.25, 0.0, 1.0)
save("fabric_detail.png", (np.dstack([fabric_r, fabric_g, fabric_b]) * 255).astype(np.uint8))
save("fabric_normal.png", height_to_normal(fabric_h, 0.8))

# ---------------- leather ----------------
grain = fbm(SIZE, 96, 4)                       # 粒面
cells = fbm(SIZE, 48, 3)                       # 革块分区
pores = (fbm(SIZE, 384, 1) > 0.86).astype(float) * 0.5 + np.clip(fbm(SIZE, 192, 2) - 0.72, 0, 1) * 0.8
leather_h = (grain - 0.5) * 0.55 + (cells - 0.5) * 0.3 - pores * 0.35
leather_r = np.clip(0.84 + (grain - 0.5) * 0.22 + (cells - 0.5) * 0.10 - pores * 0.18, 0.5, 1.0)
leather_g = np.clip(0.55 + (grain - 0.5) * 0.13 + (cells - 0.5) * 0.06, 0.42, 0.72)
leather_b = np.clip(pores + np.clip((cells - 0.6) * 1.2, 0, 1) * 0.35, 0.0, 1.0)
save("leather_detail.png", (np.dstack([leather_r, leather_g, leather_b]) * 255).astype(np.uint8))
save("leather_normal.png", height_to_normal(leather_h, 0.85))
doc = {"format": "cqb-original-procedural-pbr-tiles-ar-sample-v1", "seed": SEED,
       "tile_resolution": SIZE, "textures_png_base64": _tiles}
with open(os.path.join(OUT, "material_tiles.json"), "w", encoding="utf-8") as fh:
    json.dump(doc, fh)
print("done ->", os.path.abspath(OUT), "| material_tiles.json keys:", sorted(_tiles))

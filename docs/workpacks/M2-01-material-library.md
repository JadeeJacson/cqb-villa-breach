# [WP M2-01] 材质库

- **目标**：整栋别墅所有表面用同一套命名的 PBR 材质（`VL_*`），贴图有来源记录、导入设置统一、运行时一个入口获取；灰盒房间换上真实材质后不再"全白"。
- **环境**：🟦 沙箱（下载 CC0 贴图、写脚本、出材质球图）；🟩 本地可补 Forward+ 观感复核。
- **依赖**：M1。
- **拥有文件**：
  - `data/art/villa_m2_materials.json`（新，材质定义）
  - `scripts/world/villa_m2/material_library.gd`（新）
  - `assets/environment/villa_m2/materials/<VL_Name>/*`（贴图）
  - `data/art/villa_texture_sources.json`（**追加**行，不改已有行）
  - `tests/villa_m2/material_board.gd/.tscn`（新，材质球展示 + 校验）
  - `scripts/world/villa_full_builder.gd`：只允许把 `_triplanar()` 的材质来源换成 `MaterialLibrary.get()`
- **只读输入**：`villa_living_builder.gd` 中 shared 材质的创建方式（`shared[name] = m` 附近）、`assets/environment/villa_living/manifest.json` 的 `texture_provenance`。
- **不做**：不建模；不调灯；不改 living/service 已验收的外观（它们继续用原 shared 材质，除非名字相同且外观一致）。

## 1. 材质清单（首批 18 个，名字冻结后只增不改）

| 名称 | 用途 | surf（脚步/弹着） | triplanar | 建议来源 |
| --- | --- | --- | --- | --- |
| VL_FloorOak | 室内木地板（已有） | wood | 是 | 沿用 |
| VL_Plaster | 室内墙（已有） | concrete | 是 | 沿用 |
| VL_Stone | 石材（已有） | stone | 是 | 沿用 |
| VL_Walnut | 深色木家具（已有） | wood | 否 | 沿用 |
| VL_FabricOat / Olive / Rust | 布艺（已有） | fabric | 否 | 沿用 |
| VL_Rug / VL_Curtain | 地毯/窗帘（已有） | fabric | 否 | 沿用 |
| VL_TileBath | 浴室墙地砖 | tile | 是 | ambientCG Tiles 系列 |
| VL_Marble | 台面/主卧浴室 | stone | 是 | ambientCG Marble |
| VL_Carpet | 卧室地毯 | fabric | 是 | ambientCG Carpet |
| VL_RenderExterior | 外墙抹灰 | concrete | 是 | ambientCG Plaster |
| VL_ConcreteRoof | 屋顶/女儿墙 | concrete | 是 | ambientCG Concrete |
| VL_WoodDeck | 露台/廊下木地台 | wood | 是 | ambientCG WoodFloor |
| VL_Paving | 室外铺地 | stone | 是 | ambientCG PavingStones |
| VL_Gravel / VL_Grass | 西院/后院地面 | gravel / grass | 是 | ambientCG Gravel / Grass |
| VL_MetalRail | 栏杆/门把/金属件 | metal | 否 | 纯参数（无贴图） |
| VL_Glass | 窗玻璃 | glass | 否 | 纯参数（透明、粗糙 0.05） |
| VL_PaintedWood | 门套/踢脚/白漆木 | wood | 否 | 纯参数 |

## 2. 定义文件 `data/art/villa_m2_materials.json`

```json
{
  "version": 1,
  "texture_root": "res://assets/environment/villa_m2/materials/",
  "materials": {
    "VL_TileBath": {
      "albedo": "VL_TileBath/albedo.jpg", "normal": "VL_TileBath/normal.jpg", "roughness": "VL_TileBath/roughness.jpg",
      "albedo_tint": [1, 1, 1], "roughness_scale": 1.0, "metallic": 0.0,
      "triplanar": true, "uv_scale": 0.5,
      "surf": "tile", "source": "ambientCG Tiles074 1K-JPG (CC0)"
    },
    "VL_Glass": {
      "albedo_tint": [0.85, 0.9, 0.92], "alpha": 0.18, "roughness_scale": 0.05, "metallic": 0.0,
      "triplanar": false, "surf": "glass", "source": "parametric"
    }
  }
}
```
- 贴图：**1K（1024²）JPG** 为默认，地板/外墙可 2K；单张 ≤ 2 MB。下载用 ambientCG 的 `https://ambientcg.com/get?file=<AssetId>_1K-JPG.zip`，只保留 Color/NormalGL/Roughness（Godot 用 **OpenGL 法线**，别拿 DX 版）。
- `.import`：在 Godot 首次导入后，albedo `compress/mode=2`（VRAM）、法线 `compress/normal_map=1`，`mipmaps/generate=true`。把 `.import` 文件也提交。
- 每张贴图在 `data/art/villa_texture_sources.json` 追加：`{"file": "...", "source_url": "...", "license": "CC0-1.0", "downloaded": "2026-10-xx", "sha256": "..."}`。

## 3. 运行时 `scripts/world/villa_m2/material_library.gd`（骨架）

```gdscript
extends RefCounted
const DEF := "res://data/art/villa_m2_materials.json"
static var _cache := {}
static var _def: Dictionary = {}

static func get_material(name: String, fallback: StandardMaterial3D = null) -> StandardMaterial3D:
    if _cache.has(name): return _cache[name]
    if _def.is_empty(): _def = JSON.parse_string(FileAccess.get_file_as_string(DEF))
    var row: Dictionary = _def.materials.get(name, {})
    if row.is_empty():
        if fallback != null: return fallback          # 已有 shared 材质（living 等）
        push_warning("material_library: unknown " + name); return null
    var m := StandardMaterial3D.new(); m.resource_name = name
    var root: String = _def.texture_root
    if row.has("albedo"): m.albedo_texture = load(root + row.albedo)
    m.albedo_color = Color(row.albedo_tint[0], row.albedo_tint[1], row.albedo_tint[2], row.get("alpha", 1.0))
    if row.get("alpha", 1.0) < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    if row.has("normal"): m.normal_enabled = true; m.normal_texture = load(root + row.normal)
    if row.has("roughness"):
        m.roughness_texture = load(root + row.roughness); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
    m.roughness = row.get("roughness_scale", 1.0); m.metallic = row.get("metallic", 0.0)
    if row.get("triplanar", false):
        m.uv1_triplanar = true; m.uv1_world_triplanar = true
        m.uv1_scale = Vector3.ONE * float(row.get("uv_scale", 0.35)); m.uv1_triplanar_sharpness = 4.0
    m.set_meta("surf", row.get("surf", "concrete"))
    _cache[name] = m
    return m

static func apply_to(node: Node) -> int:              # 按 glTF 材质名替换整棵子树的表面材质
    var n := 0
    for mi in node.find_children("*", "MeshInstance3D", true, false):
        for i in mi.mesh.get_surface_count():
            var src := mi.mesh.surface_get_material(i)
            if src == null: continue
            var lib := get_material(src.resource_name)
            if lib != null: mi.set_surface_override_material(i, lib); n += 1
    return n
```
接入：`villa_full_builder.gd::_triplanar()` 改为 `var source = MaterialLibrary.get_material(name, shared.get(name))`；M2-00 装配器实例化 glTF 后调用 `MaterialLibrary.apply_to(node)`（与 M2-00 作者在 PR 里约定，谁后合入谁加这一行）。

## 4. 验收

| # | 命令/方法 | 通过标准 |
| --- | --- | --- |
| 1 | `tests/villa_m2/material_board.tscn`（headless）：遍历 JSON，每个材质 `get_material` 非空、贴图存在、尺寸 ≤2048、法线贴图已标记 normal | 0 failed |
| 2 | 同场景非 headless 出图：每个材质一个 1×1 m 立方体 + 球，排成网格，相机正视 → `material_board.png` | 逐个肉眼检查无粉红缺图、法线方向正确（凹凸感一致） |
| 3 | `shot_villa_full.tscn` 16 张前后对比（M2-08 脚本） | 墙/地不再纯白，纹理比例合理（地板条宽 ~0.12–0.2 m，砖缝不糊） |
| 4 | `verify_villa_full.tscn` | 704/0（只换材质不应影响） |
| 5 | 贴图总量统计（脚本 `du -ch assets/environment/villa_m2/materials`） | 写进 QA；首批目标 ≤ 60 MB 源文件 |

## 风险
- 直接在 shared 材质上改会影响已验收的客厅 → 只对 **M1 灰盒房间**换材质；living/service 保持原样。
- triplanar 在斜面/小物件上会拉伸 → 家具材质 `triplanar=false`，依赖 glTF UV。

# [WP M2-05] 外立面、窗、屋顶与接缝

- **目标**：别墅从外面看像一栋房子：外墙有窗（可透视、挡人）、窗台/窗框、外墙材质与腰线、屋顶女儿墙；修掉 M1 已知接缝；去掉屋顶上不可达的导航面。
- **环境**：🟦 · **依赖**：M1；M2-01 的 `VL_RenderExterior / VL_ConcreteRoof / VL_Glass / VL_PaintedWood`（未合入前先用 VL_Plaster/VL_Stone）
- **拥有文件**（本包是结构唯一拥有者）：`tools/villa_m1/build_full_villa_spec.py`、`data/levels/villa_full_m1.json`、`tools/villa_m1/render_plan.py`、`tools/villa_m1/render_axonometric.py`、`docs/qa/m2-05/**`；`scripts/world/villa_full_builder.gd` 中 **新增 kind 的实例化分支**（`window`、`trim`）。
- **不做**：不改任何 room/portal/door/anchor 的 id 与位置；不改 living/service/batch1 规格（它们的外墙若需窗，写接口请求给集成者）。

## 1. 窗：作为"墙洞"而不是 portal
窗不是通行门洞，不进 `portals`（否则导航/路线会以为能走）。在生成器新增 `WINDOWS` 表，复用现有切墙逻辑：

```python
# tools/villa_m1/build_full_villa_spec.py
WINDOWS = [
    # id, room, axis, wall_coord c, along m(中心), floor_y, width, sill_h, head_h
    ("m2.win.study_w", "west.study", "x", -8.0, -8.5, F1, 1.6, 0.9, 2.2),
    ("m2.win.master_s", "upper.master", "z", 2.4, -4.0, F2, 2.0, 0.6, 2.3),
    # …每个房间外墙 1–2 个；浴室窗 sill 1.5（高窗，挡视线）
]
```
切墙：现在 `cuts[(axis,c,y)]` 的元素是 `(h0, h1, head, pid)`，墙段在洞下方不留（门）。扩为 `(h0, h1, head, pid, sill)`，门 `sill=0`；在 `wall_rows.emit` 里洞的位置额外 `emit(h0, h1, y0, y0 + sill, "_Sill%d")`。窗的 `cuts` key 的 y 用楼层地面 `fy`，与门一致。

几何输出（`geometry` 追加，kind 新值）：
- `window_glass`：厚 0.02 的盒子，材质 VL_Glass，`surf: "glass"`，**collision_layer = 1（挡人）**，同时 `set_meta("see_through", true)`——视线/射击穿透规则交给 M5（在 QA 里写明当前 AI 视线射线会被玻璃挡住）。
- `trim`：窗框（4 根 0.06×0.06 条）、窗台板（外伸 0.05），VL_PaintedWood，无碰撞。

`villa_full_builder.gd` 对 `kind in ["window_glass","trim"]` 走专门分支：trim 只建 MeshInstance3D；glass 建 MeshInstance3D + StaticBody3D（layer 1）。

## 2. 外墙材质与腰线
- 生成器给每段墙判定"是否外墙"（一侧不在任何室内房间内 → 外墙），外墙外表面加一层 0.02 厚 `facade` 皮（VL_RenderExterior，无碰撞），避免改动室内墙材质。
- 1F/2F 之间 y≈3.2–3.4 加腰线带（`trim`，0.2 高、外凸 0.05），**同时盖住 M1 已知的 3.2–3.4 m 外立面接缝**。
- 基座：外墙底部 0.3 高 VL_Stone 勒脚。

## 3. 屋顶
- 屋顶板上方加女儿墙 0.6 高（VL_ConcreteRoof，有碰撞）。
- 导航：屋顶不可达面在 `bake()` 后仍存在。修法（二选一，写进 QA）：a) 屋顶板放到 `collision_layer = 1<<4`（不参与导航源），另加一层 layer 1 的薄板只在需要挡子弹时用；b) 在 bake 用的 `NavigationMesh` 设 `filter_baking_aabb` 只包含 y < 6.5。推荐 b，改动在 `bake()`，需与 M2-00 无冲突（bake 由本包拥有修改）。

## 4. 验收
| # | 命令 | 通过标准 |
| --- | --- | --- |
| 1 | `python3 tools/villa_m1/build_full_villa_spec.py` | 规格重建成功；`base_sha256` 校验不变（不改基础规格） |
| 2 | `verify_villa_full.tscn` | 704/0；新增断言：每扇窗 1) 射线从室外到室内被挡（layer 1） 2) 窗台高度正确 3) 墙段总面积 = 原面积 − 窗洞面积（±0.01） |
| 3 | 导航：bake 后不存在 y > 6.5 的多边形 | 0 个 |
| 4 | 出图：`shot_villa_full.tscn` 01、15、16 + 新增四个立面正视机位 | 每面墙都有窗/腰线；无缝隙漏光、无 Z-fighting |
| 5 | `render_plan.py` 重画平面图 | 窗用细线标出 |

## 风险
- 切墙改动会影响所有墙段 id 的后缀编号 → 墙段 id 不在冻结名单内（只 room/portal/door/anchor/route 冻结），但需全文搜索测试里有没有引用具体墙段 id。
- 玻璃挡住 AI 视线会改变战术行为——这是已知的、需 M5 解决的规则问题，不在本包绕过。

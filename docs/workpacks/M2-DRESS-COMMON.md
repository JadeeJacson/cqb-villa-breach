# 房间装配批次通用流程（M2-02 / 03 / 04 共用）

先读 [M2-00](M2-00-room-dressing-contract.md)（JSON 格式）和 [M2-01](M2-01-material-library.md)（材质名）。

## 两段式：先 kit 占位跑通，再换正式资产
1. **kit 阶段（必须先做，约 1 次会话）**：每个房间写 `data/levels/villa_m2/dressing/<room>.json`，所有家具用 `"kit": {"type":"box","size":[...],"material":"VL_*"}` 盒子占位，碰撞盒与盒子同尺寸。目的：先把**布局、通道、掩体、视线**定下来并通过 M1 全量回归。`status: "kit"`。推送一次。
2. **asset 阶段**：逐件把 `kit` 换成 glTF（`asset` 字段），碰撞盒保持或收紧（只为挡人用的简化盒，不用视觉网格自动碰撞）。`status: "asset"`。每完成 1 个房间推送一次。

## 资产怎么做（三选一，按环境）
- **A. Blender 脚本生成（推荐，可重建）**：`tools/art/villa_m2/build_<batch>.py`，`blender -b -P` 运行，输出 `assets/environment/villa_m2/<room>/<prop>.gltf`（**glTF Separate/Embedded 文本格式**，与 villa_living 一致，便于 MCP 推送）。参照现有 `tools/art/build_villa_living.py` 的写法：bmesh 拼几何、倒角 0.005–0.01 m、按 `VL_*` 命名材质、原点在底面中心、+Y 向上、模型正面朝 −Z。沙箱可下载 Blender 4.5.4 LTS Linux 便携版（`blender-4.5.4-linux-x64.tar.xz`，约 300 MB，解压即用，`-b` 无需显示器）。
- **B. Godot 程序化（无 Blender 时）**：用 `scripts/world/furniture_kit.gd` 的组合件（box/cylinder 组合），在 JSON 里 `kit.type` 扩展为 `"kit_preset":"bed_king"`；预设写在本批次自己的 `scripts/world/villa_m2/kits_<batch>.gd`。质量标注 `status:"kit"`，不能当 final。
- **C. 外部 CC0 模型**（Poly Haven 等）：只在 A/B 做不好的复杂件（植物、马桶、龙头）用；记录来源到 `assets/environment/villa_m2/<room>/SOURCES.md`；三角面 ≤ 5k/件；材质改名为 `VL_*`。

每个房间目录放 `manifest.json`（格式照 `assets/environment/villa_living/manifest.json`：file/sha256/bytes/triangles/material_names/来源）。

## CQB 布局规则（每个房间都要满足，写进 notes）
1. **主通道**净宽 ≥ 0.9 m（门 → 房间中心 → 其他门），写成 `keep_clear`。
2. **门内 1 m** 不放任何挡人家具（装配器自动检查）；门后"死角"可放低矮物件制造需要清角的位置。
3. 每个房间 **至少 1 个低掩体**（≈0.8–1.0 m：床侧、书桌、沙发背）和 **不超过 2 个高遮挡**（衣柜/书架），避免整屋看不清。
4. **视线**：从每个门口站姿（1.62 m）看进去，至少能看到房间 60% 地面；写出"进门第一眼看见什么"。
5. 不挡锚点：`m1.*` 锚点周围 0.35 m 半径不放碰撞。目标锚点（如 `m1.master` objective）保持可达且可站。
6. 软装（地毯、挂画、书本、瓶罐）一律无碰撞；地毯厚度 ≤ 0.01 m 避免绊脚。
7. 家具底面贴地（y=楼层地面），靠墙件离墙 0.01–0.02 m，防 Z-fighting。

## 每批次验收（统一）
| # | 命令 | 通过标准 |
| --- | --- | --- |
| 1 | `M2_DRESS=1 $G --headless --path . res://tests/villa_m2/verify_dressing.tscn` | 0 failed（契约检查覆盖本批次文件） |
| 2 | `M2_DRESS=1 $G --headless --path . res://tests/villa_m1/verify_villa_full.tscn` | **704/0**，路线全部双向通过（家具不堵路） |
| 3 | 出图：`M2_DRESS=1` + M2-08 的房间机位（或 `shot_villa_full` 的对应编号） | 每房间 ≥2 张（门口第一视角 + 对角），无悬空/穿模/缺材质 |
| 4 | 三角面统计（manifest 汇总） | 每房间 ≤ 60k 三角形，单件 ≤ 8k（超出写原因） |

QA 目录：`docs/qa/<wp>/README.md`，每房间一节：布局说明、进门视线描述、掩体清单、截图名、三角面、未完成项。

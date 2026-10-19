# Villa M1 — 完整地图结构 QA 记录

分支：`feat/villa-m1-full-structure-20261016`（基于 PR #9 `feat/villa-rooms-batch1-20261015` head `be3d87cf`）
Godot 4.7.2 stable（官方 linux x86_64），无 GPU 沙箱，`--headless`。

## 范围（M1 门槛）
- 全图结构可玩：29 个房间（1F 15 / 2F 14，含 6 个室外区域）、32 个门洞（门 21 + 北卧室门 1 / 开口 9 / 楼梯 1）。
- 关键路线双向通过：每条 route 正反两向，各跑 1 次真实输入 Player + 2 次（左/右让行）生产 Buddy 电机。
- 接缝/门洞/楼梯无已知阻断：门关闭射线阻挡、开启后放行；开口射线通畅；锚点胶囊站立检测。
- 计划图与运行时同源：`tools/villa_m1/build_full_villa_spec.py` → `data/levels/villa_full_m1.json`；
  运行时 `scripts/world/villa_full_builder.gd` 与平面图 `tools/villa_m1/render_plan.py` / 轴测图 `render_axonometric.py` 读同一批 JSON。
  基础规格（living/service/bedroom）sha256 写入 full spec，漂移即拒绝构建（需重新生成）。

不在 M1 范围（后续阶段）：最终灯光/阴影审计（新房间只有无阴影补光）、灰盒房间的美术资产替换、窗户/玻璃、屋顶外观、敌人 AI 战术、硬件 FPS。

## 新增房间
| 楼层 | id | 说明 |
|---|---|---|
| 1F | west.hall / west.study / west.storage | 西翼走廊、书房、储藏室（灰盒） |
| 1F | exterior.courtyard / exterior.west / exterior.rear_west | 客厅北窗外有顶廊下、西院、后院西段（外环：西院↔后院↔车库后门） |
| 2F | upper.west_hall / bedroom_b / bath | 二层西走廊、次卧、公共浴室 |
| 2F | upper.master / closet / master_bath | 主卧套房（客厅上方，任务目标锚点 `m1.master`） |
| 2F | upper.lounge / terrace | 餐厅上方起居室、画廊上方露台（1.1 m 矮墙） |
| 2F | upper.north_bedroom | PR #9 batch1 北卧室正式接入（导入资产 + 原碰撞 + 门） |

对已发布几何的改动（只在 M1 构建器内，不改原 JSON/资产）：拆除未开洞的 `UpperNorth`、`UpperWest`、`UpperGallerySouth`、`LivingNorthB` 并以带门洞的灰盒墙替换；`UpperPlanter`/`upper.plant` 挪到起居室东南角（原位置堵住画廊西开口）。

## 运行
```
godot --headless --editor --path . --import
godot --headless --path . res://tests/villa_m1/verify_villa_full.tscn          # M1 门槛（约 10+ 分钟）
M1_ROUTE_FILTER=m1.mission godot --headless --path . res://tests/villa_m1/verify_villa_full.tscn   # 只跑部分路线
godot --path . res://scenes/dev/villa_full_m1.tscn                             # 可玩预览：F1 正门 F2 后门 F3 侧门 F4 西院 F5 主卧 F8 露台
python3 tools/villa_m1/build_full_villa_spec.py && python3 tools/villa_m1/render_plan.py && python3 tools/villa_m1/render_axonometric.py
```
（PNG 证据由脚本再生成；GitHub MCP 只能提交文本，故图片不入库。）

## 结果记录（如实保留失败）
### Run 1 — 失败（门铰链侧）
`m1.route.hall_storage` 双向、`storage_yard` 部分失败：储藏室门铰链在西侧门框，开启后门板像刀片立在从西侧接近的路径上，Player 反向卡在 (-2.24, -11.46)，Buddy 卡在门板旁。摘录见 `logs/run1-hinge-failure-excerpt.txt`。
修复：生成器按“门板扫入的房间”选择离房间墙角更近的门框作铰链，开启后门板贴墙（yaw 0/180/±90）。

### Run 2 — 失败（外门向西院开启）
铰链修复后储藏室路线全部通过；新失败：`m1.route.courtyard_yard` 双向、`m1.route.yard_rear` 双向。书房/储藏室外门从室内推开后门板向 3 m 宽西院伸出 1.36 m，横在南北通行路径上（Player 卡在 (-9.04,-7.26) 和 (-8.72,-12.93)）。摘录 `logs/run2-exterior-leaf-failure-excerpt.txt`。
修复：外门 portal 改为 `exterior.west → 室内`，门板向室内开启（建筑常规）。子集复跑 `courtyard_yard,yard_rear,study_yard,storage_yard`：182 checks / 0 failed。
Run 2 全量汇总：638 checks / 15 failed，失败全部为同一外门门板问题（另含 `m1.mission.west_to_terrace.reverse` 同样卡在书房外门门板 (-9.04,-7.26)），其余 55 条 walk 方向全部通过。汇总 `logs/run2-summary.txt`。
测试走路器的 15 s 墙钟上限对 40–50 m 整屋路线过紧（两进程并行时会提前截断），M1 测试改为 60 s 墙钟 + 按路径长度的帧上限。

### Run 3 — 通过（最终全量）
`verify_villa_full.tscn`：**704 checks / 0 failed**，退出码 0。
- 33 条路线（客厅 6 + 服务区 5 + M1 22，含 4 条跨层任务主线）× 正反两向：Player 66/66 到达目标房间、无瞬移；Buddy 132/132 到达、无 unstuck 恢复。
- 每条导航路径只经由声明的门洞跨房间（0 处未声明穿越）——计划图与运行时同源。
- 22 扇门（含原入口门/7 扇服务门/13 扇新门/北卧室门）关闭阻挡、开启放行；4 处 M1 开口物理通畅；全部锚点胶囊站立通过。
- 整屋导航一次烘焙 388 多边形，可查询。
明细：`logs/run3-final-summary.md`。

## 已知限制 / 后续
- 新房间为灰盒（共享 PBR + triplanar），无家具、无窗；后续逐房间用导入资产替换，保持 spec id 不变。
- 新房间补光无阴影、北卧室灯阴影暂关；灯光审计（阴影预算、漏光）留到灯光阶段。
- 1F 吊顶与 2F 楼板在部分区域为重叠盒体（沿用 living wing 既有做法），外立面 3.2–3.4 m 接缝在灯光/外观阶段处理。
- 屋顶上表面会生成不可达的导航多边形（无楼梯连接，不影响路线），后续可用烘焙 AABB 过滤。
- 无敌人 AI 战术、硬件 FPS、人工试玩认证。

## 实机效果图（预览，非最终画面）
`tests/villa_m1/shot_villa_full.tscn`：构建整屋、打开全部门，16 个固定机位（外景/各层房间/鸟瞰）输出 PNG。
```
DISPLAY=:99 M1_SHOT_DIR=/data/shots [M1_SHOT_ONLY=01_front_exterior,15_aerial_sw] \
  godot --path . --audio-driver Dummy --resolution 960x540 --rendering-method gl_compatibility \
  res://tests/villa_m1/shot_villa_full.tscn
```
- 仅出图用：临时 WorldEnvironment（纯色天空+环境光）、无阴影太阳光、120 m 草地平面；默认隐藏房间点光源（`M1_SHOT_OMNI=1` 开启），`M1_SHOT_SUN_SHADOW=1` 开太阳阴影。
- 无 GPU 沙箱（Xvfb + llvmpipe）首两帧着色器编译约 20–50 s，之后约 4–5 s/张；GPU 机器秒级。
- 画面为灰盒材质+临时灯光，只用于看结构，不代表 M2 美术/光照验收。

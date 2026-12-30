# DefensePlan 格式定稿（cqb.defense_plan v2）

Bot 学习系统 · 局间布防计划（设计文档 `BOT_LEARNING_DESIGN.md` 5.2 的落地格式；
该原文在远程沙箱、本机不存在，本机规格补录见 `docs/BOT-LEARNING-P0-P2.md`）。
生成器：`tools/telemetry/build_defense_plan.py`（离线工具）。
v1（P1 前半）只生成、只审查；**v2（P1 后半）起随游戏落仓并由运行时加载器
`scripts/telemetry/defense_plan_runtime.gd` 读取**。v2 相对 v1 的变化只有
第 7 节的楼层拆分，§1–§6 口径不变。

---

## 1. 顶层字段

| 字段 | 类型 | 说明 |
|---|---|---|
| `format` | string | 固定 `"cqb.defense_plan"` |
| `version` | int | 2（v1 产物仍可被加载器读，见 §7） |
| `map_id` | string | 与 heatmap_data 的 map_id 一致 |
| `generated_from` | object | 溯源：`heatmap_file`（文件名）、`heatmap_format`、`heatmap_rounds`（源局数）、`heatmap_event_counts`（源事件计数快照） |
| `seed` | int | 生成种子；同 heatmap + 同种子 → 产物逐字节一致 |
| `digest` | int | 决定性摘要：种子 ⊕ 源数据指纹（与 S4 导演 digest 同口径的离线版：对源 heatmap 的规范化 JSON 做整数散列）。运行时接线时可用它复现同一份计划 |
| `rules` | object | 本次生成用的全部规则参数（夹具上下限、增益系数、触发阈值），逐项写进产物，审查时不用回头查代码 |
| `stations` | array | 站位权重表，见 §2 |
| `stations_source` | string | 站位池口径：`authored`（关卡数据文件里的敌人锚点/hold 锚点）/ `authored_candidates`（关卡锚点但非刷怪点，如商场观察点）/ `telemetry_derived`（由 JSONL 中敌方首帧位置跨局聚类反推）。**口径决定可信度，审查表里逐图列明** |
| `patrols` | array | 巡逻路线权重，见 §3；无真实巡逻数据的图为空数组并在 `patrols_note` 写明原因 |
| `patrols_note` | string | 巡逻段口径说明 |
| `throwable_tweak` | object \| null | 投掷配置微调，见 §4；未触发为 null 并在 `throwable_note` 写明未触发原因（占比与阈值） |
| `throwable_note` | string | |
| `audit` | object | 调整量审计，见 §5 |

## 2. stations[]（站位权重表）

每项：

| 字段 | 说明 |
|---|---|
| `id` | 站位 id。authored 口径 = 关卡数据里的锚点 id（如 `room.door.A11`）；telemetry_derived 口径 = `derived.<n>`（聚类序号，按坐标排序定序，保证决定性） |
| `pos` | [x, y, z] 站位坐标 |
| `base` | 基线权重，恒为 1.0（P1 前半没有历史权重表，基线就是均一） |
| `route_heat` | 该站位覆盖增益的原始量：在站位半径 `coverage_radius_m`（默认 6 m）内，heatmap 的「路线热度」总和。路线热度 = dwell 样本数 + 流线转移计数 ×`flow_weight`（默认 4，流线一条转移约等于一次通过，量纲与驻留样本不可直接相加，故给显式系数并写进 rules）。口径注记：dwell/flow 是全 actor 口径（清剿局里由进攻方轨迹主导），不是纯玩家轨迹——P1 前半的样本来自脚本操作员，真人数据攒够后口径自然变准，公式不变 |
| `gain` | 归一化增益 ∈ [0, 1]：`route_heat / 全图最大 route_heat` |
| `multiplier` | 最终倍率 = clamp(1 + `gain_coef` × gain, `clamp_lo`, `clamp_hi`)，默认 gain_coef=1.0、夹 [0.5, 2.0]。再经 §2.1 保底修正 |
| `floored` | bool，该站位是否被保底规则抬过（审计用） |

v1 已知口径限制（v2 已解，见 §7）：heatmap 的网格是 XZ 柱口径（跨楼层混合，
没有楼层维），多层图站位的 route_heat 会混入上下层同柱的热度。

### 2.1 保底规则（设计 5.2「最低站位不许低于基线 1/3」的实现）

倍率夹具的下限是 0.5（基线的 1/2），本身已高于 1/3；但若将来 gain 公式
改成可加惩罚项，倍率可能被压得更低。故保底独立成一条后置规则，与夹具分开：

```
floor_min = base / 3            # = 0.333…
for s in stations:              # 决定性顺序：按 id 排序后逐个处理
    if s.multiplier < floor_min:
        s.multiplier = floor_min
        s.floored = true
audit.floored_count = 被抬站位数
```

即：任何站位的最终倍率不得低于基线的三分之一，与增益公式如何演化无关。
审查表会列 `floored_count` 与全图最低倍率，人工核对。

### 2.2 归一化注记

权重在接线阶段（P1 后半）用作抽样权重时再归一化；本格式存的是**倍率**
不是概率，避免审查时被归一化掩盖单点幅度。倍率分布的审查指标见 §5。

## 3. patrols[]（巡逻路线权重）

每项：`id`（路线 id，如教学楼 spec 的 `a1`）、`points`（途经点锚点 id 数组）、
`traffic`（该路线各途经点半径 3 m 内的路线热度总和）、`multiplier`。

规则（设计 5.2 第 2 条）：冷门路线上调、主路线不动——

```
share = traffic / 全图路线 traffic 总和
if share < cold_share (默认 0.15):  multiplier = min(1.5, 1 + (cold_share - share) / cold_share * 0.5)
else:                               multiplier = 1.0
```

上调上限 +50%（1.5）写死在 rules。无 spec 巡逻数据的图（别墅/北仓/商场/
双环旅馆的敌人 patrol_points 都是单点据守）patrols 为空 + note 说明，
**不拿流线硬凑巡逻路线**。

## 4. throwable_tweak（投掷配置微调）

触发条件（设计 5.2 第 3 条）：入口集中度 > 60%——

- 入口口径：heatmap_data.doors.by_cell 的位置格（door_breach 事件只有逐局
  实例 id，跨局身份只能按位置对齐，见 build_heatmap 的 doors 段注记）。
- `top_share` = 最大格 count / door_breach 总数。`top_share > 0.60` 才触发。
- 触发时产物：`{"door_cell":[x,z], "share":…, "delta": +1 或 -1,
  "item":"flash", "direction_station_ids":[…]}` —— delta 的正负由种子决定
  （digest 奇偶，二选一随机但决定性）；方向站位 = 站位池中距该门格
  ≤ 10 m 的站位（「该入口方向的守军」的操作化定义）。
- 幅度一颗封顶：delta 绝对值恒为 1，格式层不允许出现更大的数。

## 5. audit（调整量审计字段）

| 字段 | 说明 |
|---|---|
| `station_count` | 站位数 |
| `max_multiplier` / `min_multiplier` | 全图倍率极值 |
| `floored_count` | 保底触发数（§2.1） |
| `weight_entropy` | 倍率分布的香农熵（按 0.25 宽分箱），审查「有没有全堆一个门」用：站位全均一时期望熵最高，极端集中时熵显著下降 |
| `bands` | `{high: 倍率 ≥1.5 的站位数, mid: 1.0–1.5, low: <1.0}` |
| `patrol_adjusted` | 被上调的巡逻路线数 |
| `throwable_triggered` | bool |
| `inputs_digest` | 源 heatmap 规范化 JSON 的 sha256 前 16 位（与 `digest` 不同：这是文件级溯源，digest 是运行时可复现的整数摘要） |

## 6. 决定性

- 生成器不读时钟、不读随机源；一切「随机」由 `seed` 经整数散列派生。
- JSON 输出键序固定（生成器内显式构造 + `sort_keys` 落盘），浮点统一
  round 到 4 位小数后输出。
- 自带校验：`--verify-determinism` 同输入同种子跑两遍比对字节，
  不一致 exit 1。图册流水线默认开启。

## 7. v2 楼层拆分（P1 后半）

- `stations[]` 新增 `floor`（层序，定不了层为 −1）与 `floor_unknown`（bool）。
  定层口径：作者锚点站位用其真实 Y 按该图楼层带划分；遥测反推站位
  （别墅/商场）用其**来源轨迹的 Y 中位数**定层（生成器内部字段 `floor_y`，
  不进产物；产物 `pos` 仍是簇质心，与 v1 同坐标口径）。
- 楼层带与运行时 `scripts/world/floors.gd` 的 BANDS 同源同界（[lo, hi)）；
  classroom / tv_station 不在 floors.gd 表内，离线侧按实测可行走面标高
  （教学楼 0/4.8/8.4/12.0、电视台 0/3.4/6.8/10.2）的中点自备带，带表随
  heatmap 的 `floor_bands` 字段落盘溯源。
- 热力增益按层隔离：heatmap 新增 `grid.dwell_by_floor` /
  `grid.flow_top_by_floor`（跨层流线转移不计入任一层）；站位只吃同层
  dwell + 同层流线，`gain` 也按**本层最大值**归一化。巡逻点热度同理按点定层。
- `floor_unknown` 的站位 `multiplier` 强制 1.0、`gain` 记 0：定不了层就不奖
  不罚，不许拿别层的热度冒充。
- 投掷微调的方向站位仍沿用 XZ 口径（door_breach 跨局只能按位置格聚合，
  格本身无层身份）；触发条件与幅度不变。
- `audit` 新增 `heatmap_version`（生成它的 heatmap 格式版本）、
  `floor_unknown_count`、`floor_fallback_xz`（输入 heatmap 无按层网格时的
  v1 兼容回落标记，正常 v2 产物恒 false）；`generated_from` 同步带
  `heatmap_version` 与 `heatmap_floor_model`。
- 落仓位置：`data/telemetry/defense_plans/<map_id>.json`（六图各一份）。

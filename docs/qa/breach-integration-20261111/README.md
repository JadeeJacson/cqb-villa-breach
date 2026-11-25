# 破坏技术正式集成 · 接线层与 freight 双房间切片（2026-11-25 更新）

> 对应 `destruction-spike/docs/destruction_game_design.md` §6.12.5 的三条产品化欠账。
> **2026-11-25：面板墙本体与 freight 双房间开洞已落地；collapse 模块仍未集成。**

## 1 结论先行

| §6.12.5 待办 | 本轮状态 | 证据 |
|---|---|---|
| ① 挂游戏正式爆炸入口全覆盖 | **已核实并钉住**：手雷/闪光、门陷阱、爆破引信共 5 处 / 3 脚本，全部走 `EventBus.explosion`；`ExplosionDamage` 仍是唯一爆炸伤害入口 | `verify_breach_wiring` ② 组 |
| ② navmesh 动态开口 | **真实落地**：freight 两道面板墙开洞后，整批几何提交完再发异步重烘焙；双房间路径 42.57m→6.84m，复位后恢复 | `verify_breach_slice` |
| ③ 声音传播随洞更新 | **接线落地**：破洞登记 `door:null` 开口边；实际听感尚未实机验收 | `verify_breach_wiring` ⑤ 组 + `breach_slice` |

**作用域红线**：`BreachWiring.enabled` 的静态出厂值仍为 `false`；只有 freight 在成功建图后显式开启，
离场时断开事件并恢复关闭。其他地图与主游戏不开启，保持零漂移。
本层仍不订阅 `EventBus`、不做伤害结算；freight 订阅事件只负责面板几何、开口登记与重烘焙。

## 2 实现

- `scripts/destruction/panel_wall.gd`：9 片面板 / 20 键账、零收缩合并皮、逐片凸碰撞、锚点连通脱落、延迟原子几何提交、碎片预算只影响视觉。
- `scripts/tdm/freight_map.gd`：中央两间侧翼房、两道可炸面板墙、爆炸事件接线、整批提交后重烘焙、烘焙期间 dirty 复检、回合复位。
- `scripts/destruction/breach_wiring.gd`：实例 `claim()` / `release()` 作用域，防止并行地图互相关闭；`note_blast()` / `request_rebake()` /
  `register_opening()` / `hearing_edges()` / `opening_atten()` / `reset()`。
- `tests/destruction/verify_breach_wiring.gd` + `.tscn`，注册为回归套件
  `breach_wiring`（`run_regression.py` SPECS，进入 `--all`，**不在默认六件套**）。
- 静态白名单：递归扫描 `res://scripts/**/*.gd`，统计 `EventBus.explosion.emit(`
  的命中文件与次数，断言恰好 5 处 / 3 个脚本（`throwable.gd` 2 + `door.gd` 2 + `match.gd` 1），
  且各自带 `is_flash` true/false 分流与 `Effects.explosion` 演出。

## 3 实测

```powershell
cd F:\Dev\Projects\game-lab\cqb-villa-breach
python tests/run_regression.py --godot <Godot 4.7.2 console> `
  --output F:\Dev\Projects\game-lab\_scratch\regress\breach-wiring-20261111 `
  --suites breach_wiring
```

`breach_wiring` 34 项、`panel_wall` 30 项、`breach_slice` 17 项均通过，0 引擎错误。
`breach_slice` 使用真实 freight 导航：完整隔墙时跨房 42.57m，爆炸开后 6.84m；
复位后隔墙与导航均恢复。碎片预算 0 与 24 的洞口面积逐字相同，证明预算不改变结构判定。

**零漂移侧证**：新增套件与 SPECS 条目后，默认六件套的组合、377→379 项实测口径
与 `DEFAULT_SUITES` 均未改动；`--all` 只是多跑这一套。

## 4 仍未落地（不得宣称完成）

1. **实机听感**：开口边已登记，但 `hears.gd` 的启用与房间边合并仍属主线潜行层；本轮没有自动验收声音传播。
2. **多高度 / 蹲姿 LOS**：组件验的是固定 1.5m 世界射线；玩家趴姿、Bot 探头与碎块遮挡需实机补看。
3. **更多破坏对象**：当前只集成两面 4×3m 面板墙；家具、门、玻璃、混凝土与多层楼板未纳入同一套账。
4. **性能与硬件验收**：动态重烘焙、碎片物理与真实 4060 帧率需单独采样，headless 通过不代替硬件验收。
5. R19 留账的「breach 落定冻结斜倚蠕动个案」仍属试点账，不在本仓。

## 5 后续顺序（有依赖）

当前顺序已完成「几何 → 原子提交 → 整批重烘焙 → 路径/LOS 断言」。
下一轮只扩展新对象时，必须先补该对象的组件契约，再接入 freight 或新图；
不要用接线层绿灯代替开洞、导航、声音或硬件性能验收。

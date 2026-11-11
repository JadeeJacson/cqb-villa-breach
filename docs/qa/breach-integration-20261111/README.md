# 破坏技术正式集成 · 接线层落地（2026-11-11）

> 对应 `destruction-spike/docs/destruction_game_design.md` §6.12.5 的三条产品化欠账。
> **本轮完成的是「洞形成之后」的接线与契约，不是开洞玩法本体。**
> R19 的 18 片面板墙 / 键账 / BFS 脱落规则位于 VILLA BREACH 试点分支，
> 本机 `cqb-villa-breach` 只有 `main`，没有 `breach/` 目录，也没有 collapse 模块。

## 1 结论先行

| §6.12.5 待办 | 本轮状态 | 证据 |
|---|---|---|
| ① 挂游戏正式爆炸入口全覆盖（手雷 / 闪光 is_flash 分流、环境爆炸物、任务脚本爆炸；定 breach 与 collapse 入口分工） | **已核实并钉住**：当前全仓爆炸只有 4 个发射点，全部走 `EventBus.explosion(pos, is_flash)`；`ExplosionDamage` 是唯一伤害结算（2026-11-03 P4-1 已收敛）。新增静态白名单守卫，防止将来新增绕过路径 | `verify_breach_wiring` ② 组 + `scripts/destruction/breach_wiring.gd:note_blast` |
| ② navmesh 动态开口 | **接口落地（默认关闭）**：`request_rebake()` 走仓库既有异步烘焙口径，只发请求不等结果；`breach_wiring` 不替调用方等，避免重蹈 2026-10-14「解析线程与生怪并发」的非确定性 | `verify_breach_wiring` ④ 组 |
| ③ 声音传播随洞更新 | **接口落地（默认关闭）**：破洞登记成 `door:null` 开口边，与 `rooms.gd:edges()` 的窗边同口径，`hears.edge_atten` 按 `OPENING` 衰减，不另造系数 | `verify_breach_wiring` ⑤ 组 |

**出厂红线**：`BreachWiring.enabled` 恒为 `false`。关闭时所有 API 空操作，
游戏行为与接入前逐字一致；契约测试第 1 组 6 项断言专钉这条。
本层**不订阅 EventBus、不做伤害结算、不自行烘焙**，只提供可调用接口。

## 2 实现

- `scripts/destruction/breach_wiring.gd`：`note_blast` / `request_rebake` /
  `register_opening` / `hearing_edges` / `opening_atten` / `reset`。
- `tests/destruction/verify_breach_wiring.gd` + `.tscn`，注册为回归套件
  `breach_wiring`（`run_regression.py` SPECS，进入 `--all`，**不在默认六件套**）。
- 静态白名单：递归扫描 `res://scripts/**/*.gd`，统计 `EventBus.explosion.emit(`
  的命中文件与次数，断言恰好 4 处 / 2 个脚本（`throwable.gd` 2 + `door.gd` 2），
  且各自带 `is_flash` true/false 分流与 `Effects.explosion` 演出。

## 3 实测

```powershell
cd F:\Dev\Projects\game-lab\cqb-villa-breach
python tests/run_regression.py --godot <Godot 4.7.2 console> `
  --output F:\Dev\Projects\game-lab\_scratch\regress\breach-wiring-20261111 `
  --suites breach_wiring
```

`import passed / 0 engine errors`；
`breach_wiring passed=true, checks=29, failed=0, engine_errors=0, warnings=1, 4.33s`。
日志在 `_scratch/regress/breach-wiring-20261111/`。

**零漂移侧证**：新增套件与 SPECS 条目后，默认六件套的组合、377→379 项实测口径
与 `DEFAULT_SUITES` 均未改动；`--all` 只是多跑这一套。

## 4 仍未落地（不得宣称完成）

1. **开洞几何本体**：18 片面板墙、共享键账、BFS 脱落、霰弹 / 爆破双入口、
   落定冻结、确定性哈希——全部在远程试点分支，本机无代码。没有真墙，
   ②③ 只能做接口级验证，不能做「开洞后 Bot 真能穿洞」的端到端证明。
2. **breach 与 collapse 的入口分工 / 同爆并发口径**：§6.12.5 第 1 条的后半段
   需要两个子系统同时存在才有意义，本轮未定。
3. **navmesh 真实开口**：`request_rebake` 只验证「请求已发出」，未验证
   「重烘焙后导航多边形真的连通了洞两侧」。要做这条得有真墙 + 路径查询断言。
4. **声音实机**：`hears.gd` 的 `enabled` 出厂也是 false（仅别墅潜行变体开），
   且本层没改 `hears.gd` / `rooms.gd`；接线点在 `hearing_edges()` 的返回值，
   由未来调用方合并进 `Rooms.edges()` 的结果。
5. **实机观感**：LOS 多高度 / 蹲姿射线组、声音听感，headless 证不了。
6. R19 留账的「breach 落定冻结斜倚蠕动个案」仍属试点账，不在本仓。

## 5 后续顺序（有依赖）

先把试点分支的 `breach/` 几何取回并在正式工程里复现六项验收（§6.12.3），
再让开洞成功回调依次调用 `request_rebake()` 与 `register_opening()`，
最后补 navmesh 连通断言与实机 LOS / 听感。**在 1 完成前打开 `enabled` 没有意义**。

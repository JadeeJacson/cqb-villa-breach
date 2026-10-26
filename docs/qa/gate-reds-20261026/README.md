# 门禁红修复 · 2026-10-26

基线：`main 062b9358`，全量 45 套 **43 绿 / 2 红**（`_scratch/regress/handover-20261026-all`）。

## 1. art_entry：4 条引擎错误（确定性）

- 现象：21 条断言全过、退出码 0，但 `main_menu.gd` `_ready()` 在两次
  `await get_tree().process_frame` 期间被测试切走场景，`get_tree()` 返回 null，
  产生 `Parameter "data.tree" is null` + `Invalid access ... process_frame` 共 4 条引擎错误。
- 根因：10-25 `dadc149b` 为左列自适应新增两帧等待；测试在 `_wait_main()` 返回后立即发
  `environment_requested`，落在等待窗口内。单人独立复跑两次均为同一组错误。
- 修法（生产根因）：`main_menu._ready()` 先抓住 `tree` 局部引用，每次 await 回来确认
  `is_inside_tree()`，被换场景就直接返回；`_fit_left_column()` 与面板连接前各有一道。
  **测试保留原来的快速切场景压力路径**（撤掉了先前的测试等待补丁），让它继续复现这条竞态。
- 复验：`art_entry 21/0`、`ui 31/0`，0 引擎错误、0 警告（`handover-a-guard`）。

## 2. verify：巡逻敌人在 navmesh 上移动（0 个）

- 现象：831 项里 1 红；同一份代码 4 次复跑 **1 绿 3 红**，失败项固定同一条。
- 根因：该断言数「4 秒观察窗里场上任意一人位移 >0.4m」，依赖随机布点里恰好有人起步、
  且没被同伴/家具顶住；会走的人是否在观察窗内实际移动不是确定的。稍后的「据守闸门」成对账
  已经能稳定证明 patrol/rush 岗拿到导航目标。
- 修法：
  1. `_check_sense` 保留确定性的前置「场上至少有一名 behavior 为 patrol/rush 的敌人」；
  2. 在 `_check_hold_gate` 增加「会走的人拿到真实导航目标（离哨位 >0.5m）」的断言，
     用固定的 6m 声源与成对账，不再依赖布点噪声。
- 复验：夹具修复单独跑为 `verify 832/0`；并行十枪整改 `b87106e3` 合并后当前 main 为
  `verify 825/0`（减少的是枪械线重复断言，不是本夹具回退），0 引擎错误、0 警告。

## 全量复验

- 当前 main（含并行枪械提交 `b87106e3` 与本次 `115b41b2`）全量 `--all` **48 套：48/48 绿，0 失败，
  0 引擎错误**（`_scratch/regress/handover-a-final/summary.json`；intimidation 551s、ops 182s）。
- 快速四件套当前为 325 项（compile 127 / ui 31 / foundation 110 / mission_launch 57）。
- `verify` 当前 825/0（并行十枪整改合并后；本夹具修复单独跑时为 832/0）。
- 其后 `d1f09f93`（商场噩梦档刷兵越界修复）并入；最新 HEAD 快速四件套复跑 **325/0**。
  该提交只动 mall_reset 两条，不在 48 套内，故全量仍以 `115b41b2` 那轮为准。
- 生产别墅 runner（`run_villa_round2.py`，不在上面 48 套内）本轮另查：
  - `verify_full_mission` 直跑 89/0，实际约 115s；runner 的 100s 预算在隔离冷缓存下会超时，属预算过紧，不是玩法红。
  - `play_full_mission` 直跑（900s 预算）第 2 轮取证处 1 红：`[PLAY-BLOCKER] B1Floor_Collision`
    挡在 `(-7.405,-3.199,-5.842) → (-7.8,-3.2,-3.4)`，固定种子 20261019。该 runner 的 480s 预算也会超时。
    这项**未关闭**，需要单独归因（是 B1 地面坎/台阶还是测试操作路径），本轮不把它当绿。

## 边界与回退

- `verify` 只改测试夹具，不改玩法数值、地图、存档或默认入口。
- `main_menu` 只加生命周期守卫，不改布局参数与 UI 行为；`art_entry` 的快速路径仍是回归覆盖。
- 回退：`git revert 115b41b2`（UI 守卫）与 `git revert eac71e80`（verify 夹具）即可；旧红记录保留在
  `_scratch/regress/handover-20261026-*`。

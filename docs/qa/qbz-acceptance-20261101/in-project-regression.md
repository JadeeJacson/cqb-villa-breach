# QBZ-191 入库：工程内闸门记录（2026-11-01）

引擎 `4.7.2.stable.official.ed1daf0bf`，Blender 4.5.4。素材先在隔离工程过了
`accept.py` 两段（见同目录 `acceptance.json` / `native-report.json`：checks 7462，
failures []，qbz 208 网格 / 42,332 三角 / 全长 0.9526m），再进正式工程重新导入、重跑同一批断言。

## 通过的闸门

| 闸门 | 命令 | 结果 |
| --- | --- | --- |
| 素材装配（正式工程内） | `res://tests/verify_realistic_weapons.tscn` | `REALISTIC_WEAPONS_DONE checks=7462 failures=0` |
| 全枪路由 | `res://tests/verify_unified_arsenal.tscn` | `UNIFIED_ARSENAL_DONE checks=45 failed=0`（阈值 42） |
| 武器名录实验室 | `res://tests/content_hub/verify_roster.tscn` | `checks=59 failed=0`；带 `--out=` 截图版 66/0 |
| 瞄具事务 | `--script res://tests/verify_optic_transaction.gd -- qbz` | `checks=6 failures=[]`（br01 同跑对照，输出一致） |
| 数值/多重集（verify 内） | `res://tests/verify.tscn` 的装备段 | 十一把枪零件/穿透/响度/候选圈 6/3/2/低致命弹 全部 OK |
| 生产 runner 批次 | `run_regression.py --no-import --suites compile unified_arsenal fps_ar d3_attachments mission_launch` | 五套全 PASS：145 / 45 / 97 / 16 / 57，`_qa/cqb-20261101-qbz/regression/summary.json` |
| 日常四件套补齐 | `--suites ui foundation`（另两件在上一行） | 全 PASS：compile 145 / ui 37 / foundation 110 / mission_launch 57，`_qa/cqb-20261101-qbz/regression-ui/` |

出图（窗口模式，非 headless，输出在工程外）：
`_scratch/weapon-unified-visual-20261101/` 九枪 × hip/ads/action 共 33 张，
`_scratch/roster-20261101/roster-qbz.png` 等七张侧视外观图。

导入：`--headless --path . --editor --import --quit` 后 qbz 目录 37 个 `.import` 到位，
`whole.gltf`/`whole.bin`（打包中间件，运行时不引用、兄弟家族目录也都不留）已删除。
删除后**重跑** `accept.py`（同目录 `acceptance.json` / `native-report.json` 就是这一轮）：
两段仍全绿、checks 仍 7462 —— 交付清单确实只需要五模块 + `interface.json`。

`unified_arsenal` 的最低检查数已从 42 抬到实测值 45（`tests/run_regression.py`），
免得以后少一条断言还照样绿；那一行了别人在途的 classroom 改动，**未随本片提交**。

## 可重建性（贴图与 .blend 都不在库里，这条是交付的前提）

`assets/**/*.png` 与 `art_sources/**/source/` 都被 gitignore，所以仓里只有五模块 glTF +
`interface.json` + `.gltf.import`（与 ar 一样是 11 个受版本管理的文件）。
删掉中间件之后从脚本重跑一遍全链：

```
blender 4.5.4 -t 4 -b --python-exit-code 1 --python .../build_qbz.py      → exit 0
python .../package_modules.py qbz                                          → exit 0
blender 4.5.4 -t 4 -b --python-exit-code 1 --python .../test_source.py -- qbz report.json
                                                                            → exit 0，failures []
```

五个模块与 `interface.json` 逐个 `cmp` **与提交里的字节完全一致**（core 1,113,364 /
foreend 928,512 / furniture 641,765 / magazine 450,275 / optic 470,779 bytes）。
重建产生的 `whole.gltf`/`whole.bin` 再次删除，工作区对 `assets/` 无残留改动。

## 未通过的闸门与归因

`res://tests/verify.tscn` 整轮：**573 项断言，49 失败，最后 `TIMEOUT，卡在步骤 MALL_WAIT`**。
这不是本切片造成的，证据是同一台机器上 `git worktree` 拉了一份**纯 HEAD（20794cb1，无任何未提交改动）**
的空工程、重新导入、跑同一场景：

- HEAD 基线：573 项，**46 失败**，同样 `TIMEOUT 卡在步骤 MALL_WAIT`；
- 两边失败集合逐条比对：13 条导航超时只是坐标小数位不同（同一批），
  「回退枪模原生锚点」「准心钉判定盒」两边同时存在。

即别墅导航/掩体/地面材质/商场 MALL_WAIT 这一整片在 HEAD 上就已经红了，
属于并行在建的家具别墅与商场/教学楼迁移，与本片的武器改动无关。

工作区比 HEAD 多的 3 条里，`本局的构建器就是任务表 0 号那张图` 和紧随其后的
`SCRIPT ERROR: Invalid access to property or key 'PLAYER_ENTRY'`（`tests/verify.gd:1192`）
来自工作区里**别人未提交**的 `scripts/world/missions.gd`（新增 `runtime_builder()` 把别墅重定向到
`villa_mission_builder.gd`），`verify.gd` 那条接线断言还没跟上 —— 归家具别墅那片收口，
本片不动别人的在途文件。

原始日志：`_qa/cqb-20261101-qbz/verify.log`、`_qa/cqb-head-baseline-20261101/verify.log`。

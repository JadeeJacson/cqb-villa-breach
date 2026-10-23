# 北仓重置 · 验证与未通过项

**WIP，不是“完整重制已完成”。默认北仓没有切换。**

## 同源与执行范围

蓝图 `data/levels/depot_reset.json`、配方 `data/art/depot_reset_recipes.json`、几何 `geometry.gd` 同时供独立预览、物理检查与实验生产适配器使用。独立夹具没有伪造 GameState、Player、Buddy、Enemy；它明确只有空间代理、预览门和原项目 LevelDefinition 校验器。生产适配器只动态加载原类，依赖失败必须停止，不回落代理。

环境：Godot **4.7.2.stable.official.ed1daf0bf**；Linux/X11/Xvfb；Mesa llvmpipe；Compatibility；1280×720；Dummy 音频。不是 Windows/RTX4060，不是正式 Forward+ 性能，不是真人键鼠或盲玩。

## 已执行

- Python 10 项单元检查：房间不重叠、锚点净空、全锚点栅格可达、封死办公室/堵住起点两个负例、稳定 ID、独立随机流、三个入口、9m 出生保护、配方存在性。最新把专用物证台也计入障碍。栅格为保守矩形膨胀，仅检查作者几何，不替代门扇/引擎导航。
- R8 引擎 **520 项、0 失败**：29 锚点/28 路线，两半径 `.34/.375`、高度 `1.8m`，每条路线正反走，门扇分别停在两侧100°。不仅 `map_get_path`，还用 CharacterBody3D `move_and_slide` 到达终点。门关闭射线/胶囊扫掠阻挡、打开通行另测。
- R9/R11/R12 引擎 **685 项、0 失败**：加上真实柱碰撞测量的4个掩体元数据，以及4种种子×9/12/14人数的生产布局计数、可重复性、9m保护。这里的“生产布局”只是适配器纯数据契约，不是 Enemy/Buddy 行为验收。
- R11 静态网格分12m块、按材质合批，保持所有独立碰撞。网格实例656→102。六个视角绘制调用从 `[2919,2621,2289,2240,2162,127]` 降到 `[520,480,401,402,409,83]`，视角顺序 dock/receiving/storage/packing/corridor/office。这是软件渲染夹具计数，不承诺目标显卡 FPS；合批后部分视角三角形增加，是分块包围盒剔除变粗的代价。
- 最终R12与全新交付目录各自完成685项、0失败；全新目录Godot编辑器导入无SCRIPT ERROR，蓝图再次生成SHA256不变。
- `production_lab.gd` 通过 Godot `--check-only` 语法检查；**不等于真实角色已创建成功**。
- R2/R8/R11/R12真实渲染与逐张观察记录见 `VISUAL.md`。只看过的图才记“已查看”；不把渲染成功当美术通过。

## 未过 / 未执行，不能关闭

1. 完整工程依赖尚未在本地恢复齐全；正式全工程导入、生产实验场景启动、生产门/武器/人物实例化未验。
2. 真 Player 的蹲、侧倾、翻越、门缝、伤害与武器交互；真 Buddy 的跟随/让路/破门；真 Enemy 的感知、士气、射击、真实导航驾驶器阈值与掩体选取都未实测。代理的半径并不能替代这些行为。
3. 当前普通门是1.6m单扇的宽门原型。正式 Door 使用完整宽度/0.06m厚，预览门略窄/0.055m厚；必须重新跑生产门碰撞、反夹与双侧开门，不得套用代理成绩。
4. 实验任务只计本地清剿/解救解绑/物证+返回前场，无正式评级/导演/增援；人质解绑不等于护送撤离。正式任务桥、评级基准和多次重开回归尚未完成。
5. 材质为 StandardMaterial 参数和配方色块，未完成精模 glTF、PBR贴图、磨损/货物变化/外立面/管线细节。未把素材库整包拷入，不声称已复用其最终烘焙模型。
6. 仓储约28m和员工廊约24m长直线是显式例外。目标“同时主要威胁方向≤2”和12–20分钟体验只是设计目标，没有正式AI交火/盲玩证据。
7. 4个柱掩体按真实碰撞射线/高度写元数据，未伪造旧 FurnitureKit 规格；柱较窄，并不承诺掩护整个人体。真实武器穿透、三射线遮挡与敌人选点仍须验证。
8. 完整既有回归、Windows/RTX4060/Forward+、60秒以上性能样本、实键鼠通关和美术验收未执行。纸箱/木材映射 `wood` 可被既有规则穿透；钢件/混凝土映射不是现实弹道认证。

## 复现

在完整分支目录运行：

```sh
python tools/depot_reset/generate.py
python tools/depot_reset/check.py --report
python tools/depot_reset/standalone.py --output /outside/repo/depot-spatial
godot --headless --path /outside/repo/depot-spatial --editor --quit
# 导出报告路径为绝对路径。shell 若不支持下面写法，请先设置环境变量。
DEPOT_REPORT=/outside/repo/report.json godot --headless --path /outside/repo/depot-spatial --fixed-fps 60 res://scenes/dev/depot_reset_verify.tscn
godot --path /outside/repo/depot-spatial
```

预览：WASD、鼠标、E开门、Shift快走、Esc释放鼠标；**不是正式F交互键位**。重制蓝图固定，无随机建筑布局。

生产实验入口（未验收，完整库下才可尝试）：

```sh
python tools/depot_reset/production_fixture.py --output /outside/repo/depot-production
godot --headless --path /outside/repo/depot-production --editor --quit
godot --path /outside/repo/depot-production -- --depot-seed=20261023
```

工具复制完整库、剔除`.git/.godot`等缓存，仅改复制品的主场景和独立用户目录 `VillaBreachDepotResetLab`。实验脚本在普通用户目录拒绝启动；不挂GameManager，不发run_finished，不记评级成就。**复制成功不是完整性校验/生产入口验收**。实验按 F交互、Q/E侧倾、X喊话、F1/F2/Z队友、F5重开、Esc释放鼠标。不要直接替换 `Missions`。

## 失败履历

保留所有尝试：R1 276/30；R2 276/4；R3 248/28；R4 260/19；R5 264/12；R6 272/4；R7 276/0；R8 520/0；R9/R11/R12 685/0。检查总数因不可达路线跳过动态测试、后续增加测试而变化，不是减少断言藏失败。

R1问题：打开的门扇未进入静态导航，路径切入门叶；R2剩余办公室/门洞切角；R3增大导航半径后暴露断路；R4/R5扩廊并错开相对门叶区；R6办公室双桌/专用物证台封口；R7精简办公摆放；R8双侧门与胶囊扫掠；R9实测掩体和布局契约；R11合批后重新跑同一685项。

原始日志/JSON在 `raw/`，包含失败尝试和初期缺图形库错误。仅有 VSync 不支持提示不能作为性能失败/通过结论。截图的SHA256索引见 `SCREENSHOTS.json`；图片随交付预览包提供，未在Git中伪装PNG为文本。

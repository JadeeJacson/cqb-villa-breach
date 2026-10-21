# M3 / 人物布料材质首批

## 当前状态校正（2026-10-21）

- GitHub 实际状态：PR [#36](https://github.com/JadeeJacson/cqb-villa-breach/pull/36) 与 [#37](https://github.com/JadeeJacson/cqb-villa-breach/pull/37) 已分别于北京时间 2026-10-21 09:59:23 / 09:59:51 合并到 `main`。本文下方的 Draft／未合并表述是当时的历史状态，不代表当前分支状态。
- **代码合并不等于验收全部通过**。最后交付记录仍有综合 `verify` 804 项 / 3 失败（举枪胸口伤害、IR-40 迫降事件、普通 AR 实弹对照）；不能把普通 AR 同样零伤害当作 IR-40 成功。原始失败和未复现的逮捕超时均保留，不在文档更新中宣布修复。
- 角色专项 12/12 套、853 项及家具别墅 11/11 套、626 项是该次冻结源码的历史实测，不是本次重跑或最新主线全绿证明。
- 现行入口：[人物当前状态](CHARACTER-CURRENT-STATUS-2026-10-21.md)。历史记录仅用于追溯。

**以下为原研究/材质切片记录；原V2观察场保留，但正式游戏已在后续工作中接入V2衍生的原生蒙皮角色。不要将当时“生产未改”解释为当前游戏仍只有方块人。**

## 以下为历史交付记录（保留原始失败及当时状态）

本批是 M3「人物与动作」的材质切片，不代表 M3 完成，也没有把研究骨架替换进正式 AI。
基于别墅第二轮分支 `feat/villa-round2-runtime-20261019` 的 `675ce56799cce144053bd54f64546cfbee959bee`。

## 已实现

- 正式 Enemy / Buddy / Hostage 的衣服改用人物专用 `CharacterMaterials`，不再共用世界材质工厂的默认高光响应。
- 布料为非金属、无清漆，specular 0.12；战术背心为独立 cordura 织纹、specular 0.16；roughness 0.96，叠加细微粗糙度和切线空间法线。不是通过降低灯光、曝光或把所有表面统一涂黑实现。
- 512×512 原创确定性程序织纹；微法线、粗糙度使用 mipmaps 和各向异性过滤，远处衰减。不同人物配色共用纹理缓存，不调用全局随机数。
- 修复 HumanoidRig 同骨多部件材质误绑：原先 Chest 的背心、Head 的头盔读取该骨第一个分组。现在按每个部件自己的 group；脸部用 skin，人质裤装使用原本传入但未生效的 pants。骨名、网格尺寸、关节和姿态均未修改。
- 正式嫌犯/队友的硬质头盔、靴子使用独立聚合物/皮革响应；皮肤、眼睛、武器和手铐不套布料法线。世界/武器 `Effects.mat` 未修改。
- 已有稳定 V2 研究人物的 Uniform_Slate / Pants_Charcoal / Carrier_Charcoal 使用复制材质覆盖；保留原始 albedo/UV/蒙皮/动画，原始 glTF 不改。未知材质不猜测，TrainingRifle/Cuffs 明确排除。

## 范围边界

- V2 仍然是隔离研究场景；正式人物依然是既有 HumanoidRig。没有合并 V3 或 ragdoll 草稿。
- 这不是新增服装模型、布料模拟、换装系统或全套人物美术重制。现有几何褶皱、版型、手套和靴子的细节仍受原模型限制。
- 未修改已接受的别墅灯光/阴影；没有重开第一轮 420 张逐图复核或音频退出修复事项。
- 本次 Linux llvmpipe / Forward+ 实渲染不等于 Windows / RTX4060 实时帧率、动态抗闪烁和主观试玩验收。

## 验证入口

```bash
G=/path/to/Godot_v4.7.2-stable_linux.x86_64
$G --headless --path . --editor --import
python3 tests/run_character_materials.py --godot "$G" --output /outside/project/materials
# 可加 --captures；生成截图不等于通过人工视觉验收。
python3 tests/run_villa_round2.py --godot "$G" --output /outside/project/round2
python3 tests/run_regression.py --godot "$G" --suites compile verify ops ui buddy --legacy-villa --output /outside/project/legacy
```

真实截图：

```bash
M3_CAPTURE=/outside/project/cloth-full.png "$G" --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 res://tests/character_materials/capture.tscn
# 加 M3_CLOSEUP=1 为衣服/背心近景；再加 M3_NIGHT=1 为夜间手电压力画面。
```

对照截图固定机位、姿态、灯光；没有拼画、修图或 AI 生成游戏画面。before 为改动前原始源文件运行，after 为同捕获器的本分支实现。夜间灯光仅属于测试场景，不修改别墅场景。
第一次 256px / 8px 周期织纹在近景显得过粗，保留试验记录，最终改为 512px / 4px 周期并减弱法线。首次编辑曾因同名局部行的批量替换造成 GDScript 作用域错误；修正后重新运行，不能拿失败运行或中断运行充作通过。

## 下一个 M3 交付

用一个代表性角色验证持枪靠肩/视线、站立↔蹲伏、低姿↔瞄准、举手↔跪地/上铐过渡，再做正式状态与动画桥接、脚接触/命中挂点验证。保留当前正式角色作为可回退路径；研究骨架在这些门槛通过前不直接替换全部 AI。

## 回退

回退本批提交即可恢复原人物材质。没有改写 glTF、骨架资产、地图、存档结构或共享世界材质；不需要资产格式迁移。

验收结果、原始日志与图像索引见 `docs/qa/character-materials/ACCEPTANCE.md`。

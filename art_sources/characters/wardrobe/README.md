# M3 服装形体与褶皱样板作者源

这是从已提交 V2 服装派生的隔离样板，不是正式 AI 替换，也不是已完成的整套人物美术。

## 输入、许可与输出

- 固定输入为 `assets/characters/v2/parts/02_Combat_Shirt.gltf` 与 `03_Combat_Trousers.gltf`，SHA-256 在生成器中固定；改动输入会被拒绝，不静默适配。
- 人体/骨架/原服装基础来自项目已有 MPFB2 CC0 派生 V2，沿用其许可和来源声明，见 `../v2/LICENSE.ASSETS.md`、`../v2/MPFB-LICENSE.md`。本批局部版型加工、折痕、收边和权重处理为项目脚本制作。
- 这是对真实网格的确定性作者处理，不是贴图假褶皱、AI 概念图或手工高模雕刻；没有声称本批使用 Blender 重建/雕刻源。
- 运行时写入 `assets/characters/wardrobe/`，不改写 V2 原始资产。玩家只需 Godot，不需要 Python / NumPy。

## 生成

本次实际执行环境为 Python 3.13 / NumPy 2.5.3。作者依赖见 `requirements.txt`。

```bash
python3 art_sources/characters/wardrobe/build_garment.py
python3 tests/character_wardrobe/validate_assets.py --rebuild-check --report /outside/project/assets.json
godot --headless --path . --editor --import
python3 tests/run_character_materials.py --godot /path/to/godot --wardrobe --output /outside/project/contracts
```

生成器只写本派生目录，重新运行会覆盖生成的 glTF、manifest 和 build_report。手工精修请另存到独立名字，并相应更新样板 manifest，不要覆盖固定 V2 输入。

## 本批实现

- 上衣/裤装一次细分，为主要几何折痕提供真实顶点；上衣拆成两个共享同一原始接缝的模块，分段只为保持文本 glTF 文件可提交，不制造两件衣服或重复面。
- 局部放量，肩肘、袖口、腰腹、髋腿、膝与踝附近做有方向的 ridge/valley 折痕，不是全身加噪声。法线按真实变形后几何重算。
- 腋下/裆部凹区的 offset 有局部约束：禁止翻面和将面压到原面积的四分之一以下。受约束区域不是强行放大成折痕。
- 袖口从真实开口边界生成 3mm 收边，不靠猜测圆柱半径；领口是有实际厚度的开前立领。
- 细分插值保留最多八个端点影响，并在原始蒙皮权重场上做距离加权的 screened 局部平滑。输出标准 `JOINTS_0/1` 与 `WEIGHTS_0/1`，Godot 实际导入八权重；没有重新定义骨架、rest、inverse bind 或动作。
- 领口跟随胸部上衣，避免最近邻在肩/颈骨之间跳变。袖口各厚度层共用同一边缘参考权重，避免层间撕裂。
- 不采用曾数值通过但视觉上改变腋下形态的全局解析权重重映射；保留了失败和淘汰记录。
- 复用已完成的布料材质，不借调整别墅灯光/阴影改善外观。原有武器、皮肤、硬件与动作资源不改。

## 查看

Windows：运行仓库根目录 `start-character-wardrobe-lab.bat`，可先设置 `GODOT_EXE` 指向 Godot 4.7.2 可执行文件。

跨平台：

```bash
godot --path . res://tests/character_wardrobe/capture.tscn
```

默认是隔离样板查看器：1低姿、2瞄准、3蹲姿、4蹲走、5举手跪地、6上铐，A/D旋转，空格暂停，Esc退出。按键预览不是正式任务状态桥接，也不等于动作跨帧过渡已验收。

离线实渲染：

```bash
M3_GARMENT_VIEW=upper M3_GARMENT_CAPTURE=/outside/project/upper.png godot --path . --audio-driver Dummy --fixed-fps 60 --resolution 1280x720 res://tests/character_wardrobe/capture.tscn
```

可选 view：`full`、`upper`、`crouch`、`crouch_walk`、`kneel`、`cuffed`、`back`、`fit`；加 `M3_GARMENT_BASELINE=1` 使用原 V2 做相同灯光/机位的对照。

`fit` 是明确的 bind-pose 衣型检查，隐藏武器、手铐、背心和相关织带/标签，不是正式持枪画面。其余验收视图保留该动作应有的装备可见性，不通过隐藏物体冒充修复。

## 范围限制

- 保留原服装总体版型，本批是局部形体/主要折痕与收边首版，不是整套服装重新打版、完整手工高模、面部/手套/靴子重制或布料模拟。
- 同一 164 骨架、9 个动作，13 个蒙皮模块；约 78,466 三角形，相比原 55,192 增加。尚未做完整 LOD 和目标设备性能预算，不能直接推广成所有正式人物。
- 24 个离散动作采样的有限性、地面范围、接缝和局部边长伸长门槛不等于全面自碰撞/装备碰撞证明；3倍是本样板防爆网格门槛，不是布料物理/美术拉伸合格标准。
- 后续仍需精确靠肩/瞄线、动作过渡、脚滑/IK/命中一致性与正式状态桥接。未合并 V3 / ragdoll 草稿，未扩地图、枪械或别墅装修。

最终验收与原始证据见 `docs/qa/character-wardrobe/ACCEPTANCE.md`。

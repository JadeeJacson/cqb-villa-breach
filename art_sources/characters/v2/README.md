# 人物 V2：蒙皮与原生肢体 IK 编辑源

这是独立角色样板，不是已替换主游戏的最终角色。164个变形骨、9段烘焙动作；人体来自MPFB的CC0数据，服装加工、装备、四张基础纹理和本轮动作由项目制作，没有复制旧HumanoidRig姿态表。

## 固定输入与生成

- Blender **4.5.4 LTS**、Godot **4.7.2**、Python3。
- 安装并启用官方MPFB **2.0.18**扩展`bl_ext.user_default.mpfb`。源码固定commit：`d0a32e57a7f915cb2f2b95410e2117648c7bbb7e`。
- 插件代码GPLv3与人体/骨架/权重/宏观target数据CC0分开处理。声明见[MPFB-LICENSE](MPFB-LICENSE.md)，资产许可全文见[LICENSE.ASSETS](LICENSE.ASSETS.md)；本库不分发插件代码。
- 固定成人男性宏参数和默认族群混合，不将上游基础人体称为项目完全原创。四张项目PNG纹理从提交的标准glTF无损恢复。

仓库根目录执行（将`blender`替换为实际4.5.4路径）：

```sh
python art_sources/characters/v2/tools/extract_textures.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/create_foundation.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/build_character.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/add_authoring_rig.py
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/test_authoring_roundtrip.py
```

依次检查`FOUNDATION_CREATED`、`CHARACTER_V2_BUILD_DONE`、`AUTHORING_RIG_DONE checks=33 failures=0`、`AUTHORING_ROUNDTRIP_DONE checks=14 failures=0`，以及退出码、traceback与覆盖数，不只看末行通过。固定扩展重新安装后，以上完整链已在空源目录实际重建。

生成文件相对本目录：

| 文件 | 用途 |
| --- | --- |
| `source/foundation.generated.blend` | 固定参数CC0人体与原始权重 |
| `source/buddy_v2.generated.blend` | 164变形骨、九段烘焙动作的导出源 |
| `source/buddy_v2.authoring.generated.blend` | 真正原生约束的肢体IK编辑源，纹理已打包 |
| `runtime/buddy_v2.glb` | 标准文本glTF包装的中间文件 |

生成器只写`.generated.blend`。**手工精修另存不含`.generated`的新名**，避免再次生成覆盖。二进制手工源的Git LFS提交/拉取链未完成；本库交付可重建脚本与文本运行时，不把本机二进制源冒充已入仓版本策略。玩家运行不需要Blender/Python。

## 编辑原生源

打开`buddy_v2.authoring.generated.blend`，Pose Mode用G/R操作手/足IK目标及肘/膝pole，共八个实际控制器。四条原生两骨IK、Copy Transforms、驱动和控件保存在文件内，不依赖Python callback。

- 骨架自定义属性`Limb_IK=1`启用IK；`0`恢复原FK/烘焙动作。164个变形骨的rest和蒙皮未被重写，24个机制骨不导出运行时。
- 默认只显示IK控件；按需显示骨集合02的解剖FK/手指，集合03机制默认隐藏。
- **目标只初始化到ready第一帧**。播放其他原烘焙动作前关闭IK；在其他姿态开始编辑前需重新对齐目标。没有自动FK/IK匹配、完整面部控制或游戏内IK适配器。
- 移动控件不等于新动作已进入Godot；制作后必须烘焙到变形骨、导出和重新验收。

## 几何、逐图、导入

```sh
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/test_weapon_clearance.py -- --report art_sources/characters/v2/diagnostics/hold.json
blender --background --python-exit-code 1 --python art_sources/characters/v2/tools/render_character.py
python art_sources/characters/v2/tools/package_gltf.py art_sources/characters/v2/runtime/buddy_v2.glb assets/characters/v2
```

448个整数/半帧样本检查真实变形枪托与衣服/装备三角形、临时封口衣服体积的包含性、双手相对参考与防反折。诊断封口不写入导出服装；开放袖口最近法线符号不是内外判据。95°是研究门槛，不是医学/人体工学标准。数值检查不能替代14源视图逐图目检与Godot实际导入。

包装后也要将生成的`runtime/character_definition.json`、`build_summary.json`更新到`assets/characters/v2/`。每份模块是标准自包含UTF-8 glTF2.0（buffer/PNG为data URI），不是GLB改后缀。11份模块共同保留关节顺序/rest/inverse bind，仅主资源携带动作；包装器转接到唯一Skeleton3D和AnimationPlayer，销毁重复骨架。缺模块/动作或骨架不兼容必须失败，不能回退旧方块人。

## 运行与门禁

Windows运行`start-character-v2-lab.bat`，可用环境变量`GODOT_EXE`指定引擎；或：

```sh
godot --path . res://scenes/labs/character_v2_lab.tscn
python art_sources/characters/v2/tools/accept_character_v2.py --godot /path/to/godot --project . --evidence /path/to/qa --negative-fixtures
```

要求至少59项正例、零失败/引擎错误，另验证缺模块、缺动作、错误inverse bind三个负例。生成目录、PNG提取与导入缓存不入Git；`.uid`保留。完整范围、失败和未验收项目见[阶段说明](../../../docs/CHARACTER-V2-STUDY.md)。

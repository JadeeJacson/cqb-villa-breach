# 枪械外观写实化 V1：独立 AR / AK 美术候选

制作人认为 carbine_v1 仅适合作为 Demo，本片明确另建两种外观候选：现代平顶 AR 风格、木质护木/固定托 AK 风格。旧模板及 carbine-v1.0 接口保留，不就地覆盖。

本片目标是可在 Godot 近景检查的外形/曲面/材质候选，不是完整正式枪械系统。AR 优先做轮廓、上/下机匣层次、管状托连接、镂空可调托、圆角八面护木、弹匣弧线、外部控件和小型瞄具；AK 独立做固定木托、上下护木、上方管线、冲压机匣轮廓、铆钉、曲线弹匣和铁瞄轮廓。只做外部游戏网格，无真实内部机构/制造或装配数据。

**接口为新命名空间 realism-ar-v1 / realism-ak-v1**，不得声称与 carbine-v1.0 无缝替换；不动人物骨架或生产武器。两者独立弹匣，动画挂点保存及导出。AK 的游戏展示脱离路径不等同真实装配操作，人物完整换弹另验。

Blender 4.5.4 LTS / Godot 4.7.2。生成器只写 source/*.generated.blend；手工精修另存其他名字。art_sources/.gdignore 保留。完整二进制 Git LFS 链尚未建立，不能宣称 .blend 已完整版本化。

参考来源、许可和实际照片观察见 REFERENCES.md。改名、不完全相同不是法律豁免；不复制商用网格、贴图、商标或铭文。完成度、真实测试与失败记录随后在本 PR 增量补入，未执行不标通过。

## 本轮候选结果与重建

这不是把旧 Demo 换色：AR 117 网格 / 33,492 三角形，AK 65 网格 / 18,702 三角形。每把十个保存并导出的接触/视线锚点，独立弹匣和独立外部拉柄。原始制作与表面纹理由本项目生成；照片仅用于观察外形，没有复用照片像素或第三方网格。

当前为**近景外观候选，不是最终写实/AAA 或生产完成**。可重复平铺的 256px 底色/128px 粗糙度图已真实导入；专属 UV 资产、独特磨损/污渍、烘焙法线、LOD/网格合批优化、枪械操作动画、人物联合验收及生产接入未完成。不将结构绿灯当用户美术方向批准。

```sh
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/build_realism.py -- ar
python art_sources/weapons/realism_v1/tools/package_modules.py ar
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/build_realism.py -- ak
python art_sources/weapons/realism_v1/tools/package_modules.py ak
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/test_source.py -- ar /path/to/source-ar.json
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/test_source.py -- ak /path/to/source-ak.json
python art_sources/weapons/realism_v1/tools/accept.py --godot /path/to/godot --project . --clean /new/empty-project-path --evidence /path/to/evidence
godot --path . --resolution 1600x900 res://scenes/labs/realistic_weapon_lab.tscn
```

`blender` 必须为 4.5.4 LTS；Godot 必须 4.7.2。Windows 可用 start-realistic-weapon-lab.bat，GODOT_EXE 指定引擎。A/K 换候选，1–6 侧/反侧/顶/机匣/全景/井口，M 分离弹匣、Space 展示位移、R 复位。此启动命令已在 Linux 实测；Windows 未测。

构建阶段 whole.gltf/bin/PNG 是标准导出中间文件，不是交付清单，勿额外提交。发布只提交每把 core / foreend / furniture / magazine / optic.gltf 和 interface.json；运行时 glTF 均包含标准 data URI buffer/PNG，无假 GLB 后缀。source/*.generated.blend 真实生成、另开重验，但完整 LFS 链未建立，未声称源二进制已入仓。

接口详见 docs/WEAPONS-SPEC.md#weapon-realism-v1-interface；本轮证据见 docs/qa/weapon-realism-v1/README.md。旧 carbine_v1 和人物训练枪均保留。

## qbz（2026-11-01 入库，第十一把枪的美术侧）

比 ar/ak 高一档细节：208 网格 / 42,332 三角形 / 全长 0.9526 m，锚点集与 ar、br01 逐字相同，
另带 `WPN_Bolt` 与 `WPN_ChargeHandle` 两个空节点 —— 第一人称 AR 视图把这两件当硬前置，
少了就整支装配失败回退白盒，所以 `tests/verify_realistic_weapons.gd` 里对 qbz 单独钉了这四条
（镜座 / 抛壳口朝向 / 拉机柄 / 枪机节点）加一组瞄具互斥断言（`none` / `embedded` / `sq01_frameless`）。

```sh
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/build_qbz.py
python art_sources/weapons/realism_v1/tools/package_modules.py qbz
blender -t 4 -b --python-exit-code 1 --python art_sources/weapons/realism_v1/tools/test_source.py -- qbz /path/to/source-qbz.json
python art_sources/weapons/realism_v1/tools/accept.py --godot /path/to/godot --project . --clean /new/empty-project-path --evidence docs/qa/qbz-acceptance-20261101
```

`accept.py` 这次补齐了隔离工程的复制清单：光学事务那轮之后装配器会 preload
`weapon_attachment_catalog.gd`、`scripts/optics/*` 与 `assets/models/optics/**`，
少抄一项会让隔离闸门连解析都过不去，从而**静默不再覆盖任何东西**。
外形量尺记录与参考照片在仓库外（见 REFERENCES.md 的 qbz 条），构建脚本不读它们。

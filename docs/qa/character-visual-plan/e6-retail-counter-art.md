# E6 · 商场装饰陈列柜原创美术样板

针对用户前期反馈的桌柜/饰面白模问题，不继续堆人物微小材质候选，先制作一个实际可重复生成的**纯装饰家具资产**：约1.88×0.72×0.94 m的木饰面陈列柜，19根竖向木饰条、窄金属收口与后侧饰条、退入踢脚、带圆角的瓷砖/石材纹理台面。不改变正式商城布局、遮挡、碰撞、玩法或环境设置。展台仅为固定摄影机美术审查。

## 原创几何与真实扫描材质

使用原项目已核验的 ambientCG CC0 材质清单 assets/environment/shared_pbr/v1/manifest.json。只用 Wood062、Metal010 和 Tiles078 的实际已准备albedo、OpenGL normal、ORM（G粗糙度/B金属度），9个源WebP逐一SHA256核对。原素材来源 [ambientCG CC0 license](https://docs.ambientcg.com/license/)。本次没有再次下载不明来源材质，源文件复用而非复制外部实现。

Blender4.3.2 制作原创模型，木饰条及侧板的UV按垂直木纹方向铺设，其余按实际面方向与尺寸映射；圆角、加权面法线、薄金属收口和真实材质高光。导出的GLB内9张WebP图逐字节与原源图一致（EXT_texture_webp，已实际检查Godot导入）；材质直接接扫描albedo和roughness/metallic，不再叠乘深色tint。没有新增碰撞或角色控制。R通道AO未额外接到材质，避免冒称使用完整ORM。

## 实际高/低资源档位

| 档位 | 三角形 | GLB文件长度 | 几何/材质 |
|---|---:|---:|---|
| high | 5,264 | 1,297,604 B | 3段圆角；19根竖饰条；4材质网格 |
| low | 1,232 | 1,131,492 B | 1段圆角；饰条数量和外形一致；4材质网格 |

low 三角形较high减76.60%，文件长度减12.80%（源贴图仍完整，不是GPU显存或实际FPS）。两个档位的模型外界尺寸和19条饰面一致；当前只改变圆角段数，不改变物体布局。源几何外界最小高度 .01m；独立艺术物体可用模型边界对齐，不声称物理接触。生成两次实际GLB逐字节一致。

Godot4.7.2 独立真实导入两资产，35/35离线断言，包括实际材质、三角形、原外界、切换/回退，零最终引擎ERROR/WARNING。不是原生GPU渲染/正式地图性能验收。

## 实际固定展台与复建

已在同一独立资产的实际GLB导入Blender渲染固定wide/detail视角；两档同灯光与相机，实际Cycles CPU 32samples、900×640、seed27。图像只用于同源美术/几何比较，低档不自动推广。未改正式角色/地图，无生产级画质和实际FPS结论。

运行（仓库根目录，原本地纹理路径）：

    blender -b --python tools/character_visual_lab/build_retail_counter.py -- --textures assets/environment/shared_pbr/v1 --output artifacts/retail_counter_art_lab
    godot --path . res://scenes/labs/retail_counter_art.tscn
    godot --headless --path . --script res://tests/retail_counter_art_contract.gd

可重复CPU检视：blender -b --python tools/character_visual_lab/render_retail_counter.py -- --asset <已导出GLB> --out <目录>。F1/F2切高低候选，F3宽/细节视角。资产由原清单合法来源与原创几何组成，可按需生成，不默认放置到地图。见[e6-evidence.json](e6-evidence.json)。

**实际图像取舍**：wide下低档保留竖向木纹、饰条缝和台面整体结构，detail中低档圆角高光稍硬；近观优先high，low作为远观可选。台面使用原瓷砖图，细看能看见原有小接缝以及掠光高亮，不冒称为没有接缝的天然整石。未修改源贴图。

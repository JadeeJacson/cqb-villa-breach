# 中立角色肖像：能看清毛流的眉毛和带径向纹理的虹膜

上一版已将原来的眉部网格贴回皮肤并保留蒙皮，但 **60 个眉部顶点的 UV 全都落在同一个点**。近看像两根颜色均匀、边缘平直的深色条；眼球、瞳孔本来就在，这次不是重新造眼睛。

![同一绑定姿态、正式头部与面部模块；左旧右新。](neutral-face-finish-preview.jpg)

- 顺着原有五段眉弓展开 UV，左右眉均从眉头指向眉尾。原创毛流图逐渐由直立转为侧向，保留稀疏的眉头和收细的眉尾。复用原表面，用 alpha 裁切而不是再叠一层透明卡片；低 mip 也保留断续的毛流轮廓。
- 虹膜沿原眼球正面平面投影，保留原来的棕色调，增加细小的放射状色丝、瞳孔附近色环和稍暗的外缘。眼白仅在靠边处轻微暖化。瞳孔表面没改，没有自发光、高光贴片或新网格。
- 三图分别为眉毛 512×64、虹膜 512²、眼白 256²，启用 mipmap 和显存压缩。PNG 源合计约 325 KiB；此环境中三张 Godot s3tc 导入资源合计约 256 KiB（含 mipmap），不是帧率测量。
- 只改三个面部表面的 UV 和材质，不动头部肤色、蒙皮、164 骨骨架、动画或其他模块。检查覆盖除这三套 UV 外的**整块原始二进制缓冲区**以及节点/蒙皮/材质槽/几何等结构，与更改前完全相同。打包时只对已知来源且签名匹配的中立模型应用，对不同的外部美术资源不覆写。

## 复验

```sh
python3 art_sources/characters/v2/tools/bake_neutral_face_finish.py
python3 art_sources/characters/v2/tools/face_finish.py
python3 tests/tools/test_neutral_face_asset.py
python3 tests/run_regression.py --godot /path/to/godot --suites neutral_face_finish neutral_brow neutral_skin character_fabric
blender -b -t 4 --python tools/art/render_neutral_face.py -- assets/characters/v2/parts/00_Skin_HeadNeck.gltf assets/characters/v2/parts/08_Equipment_BoneBound.gltf /tmp/portrait.png portrait
```

比较图是相同灯光、镜头和渲染种子下，正式头部和原始眼眉表面在绑定姿态的 Blender Cycles CPU 离线渲染（全脸和近景两种构图）。不是实时 Windows 游戏截图，不是新的人脸动画，也不表示所有远景人物都会看到这些细节。Godot 4.7.2 的真实导入另行检查三张贴图、UV 覆盖、裁切材质、瞳孔保留、mip 第 0/2/4 级毛发覆盖率。原版 17 项中有 9 项失败，新版跑到完整的 23/23。另有可重复烘焙、原包装重建、幂等与指纹回归。

依据：[Khronos glTF 2.0 贴图和 alpha 裁切](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html#alpha-coverage)、[Godot StandardMaterial3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)。毛流和色素纹理由项目原创脚本生成，无外部照片或新增第三方素材。

完整的本阶段验收在 Godot 4.7.2 官方 Linux headless 中另跑了一次：导入成功，25 个相关套件共 950/950 项通过，进程退出码均为 0，未见引擎错误。两条警告分别为编辑器跳过嵌套的隔离测试工程、菜单测试刻意传入空镜头时走备用路径。此数不代表全仓所有玩法套件，更不代表 GPU 实机帧率。

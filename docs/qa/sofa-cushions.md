# 客厅沙发：两只亚麻抱枕

别墅客厅和主菜单里的那张米色沙发，抱枕原来很像两块圆角泡沫：每一侧都有一片约 32 × 32 厘米的平面，只有边缘变圆。现在橄榄绿靠枕有一枝浅色叶纹，陶土红靠枕有三枚菱纹和两条细线；每只都从较薄的缝边逐渐鼓到枕心，而不是把图案直接贴到原先的方块上。

![原沙发实材质的同机位前后照片、局部，以及从实际导出几何测量的枕心剖面](sofa-cushions-preview.jpg)

## 改了什么

- 两面各由 10 × 10 格布面组成，周围接闭合的窄包边。四角和边中间收拢，靠近对角处留有小幅布面收缩。两个款式的收褶位置不完全相同。枕心实测总厚度约 **137 毫米**。旧枕面一个最大三角形有 **523.57 平方厘米**；现在分别是 **21.85、21.87 平方厘米**。下方剖面显示这是真实曲面，不是法线贴图的错觉。它们仍是静态软装，没有布料实时模拟。
- 单只原来 588 个三角面，现在 **560 个**。对重合的 UV 边做焊接检验，每只 282 个空间顶点、840 条边，每条边都有两面且方向相反，光照法线朝外。整张沙发仍是原来的 6 个网格，**8,860 → 8,804 面**；两只靠枕的新网格仍各有 5 级引擎简化索引。沙发底座、铜脚、主体、座位滚边的网格属性逐字节相同。原节点的放置和角度没变。不调整地图布局、座椅交互或物理规则。
- 第一次改形后做了实材质摄影：正面仍像一张平板。第二轮加厚边部、放松边线、增加局部收褶，并让两种图样沿布面落位。图中的参考线来自云端同一台 Godot 的真实截面；四张照片用相同机位、灯光和 Cycles CPU 88 样本，不是 Windows 游戏截图或帧率测量。

## 织纹和资料来源

已有 [Poly Haven Rough Linen](https://polyhaven.com/a/rough_linen)（CC0）继续提供纤维底色、粗糙度、AO 和法线。叶枝与菱纹由本项目的生成器绘制，没有下载新的外部图片。两张新的 512 × 512 染色图共 **95,088 字节**，启用 mipmap；本次 Linux 导入的两份 s3tc 文件共 349,656 字节。仍按 0.65 米／次平铺还原原来的亚麻纤维尺寸，只替换这两只枕套的底色；其他椅垫保留素色。已在原生材质检查中核实两款枕套复用各自原底料的粗糙度、AO、法线对象和强度，并显式使用非金属表面。

Godot 导出 glTF 审查快照时，会随较小的新颜色图把组合 ORM 从 1024 缩为 512；不能说两份导出 ORM 文件字节一致。独立检查核实缩放后 AO／粗糙度的平均通道偏差均低于 2/255，原纤维法线图像字节一致。这与运行时复用原纹理对象是两项不同的检查。

## 怎样复查

- 正式别墅与菜单装配、原生网格、两款独立材质、未改椅垫、UV/切线、原生导出：**57/57**。
- 旧／新整张沙发原生 GLB 逐批核对，包括闭合性、面积、枕心厚度和其他四个表面：**56/56**。带原版输入的源文件与素材再生 **33/33**；Blender 作者函数 **12/12**。
- 完整工程十一套相关无窗口回归 **603/603**，零引擎错误。两个警告分别为已有嵌套测试工程提示、测试刻意提供空镜位时的后备镜头提示。未重新导出整栋旧 Blender 源工程；原整体导出的历史指纹保留，本阶段迁移仅修补两只靠枕的数据，并单独登记最新作者脚本。

```sh
python tests/run_regression.py --godot /path/to/godot --suites \
  sofa_cushions garden_canopy villa_rug_finish villa_dining_glaze villa_books \
  villa_stone_finish villa_gallery villa_leaf_finish curtain_breeze menu_background backdrop_rest
# 获取上一阶段未修改的实际资产，对照相同的保护性迁移：
git show 4a947f92:assets/environment/villa_living/sofa.gltf > /tmp/original-sofa.gltf
python tools/art/check_sofa_cushion_source.py --original /tmp/original-sofa.gltf
blender -b --python-exit-code 1 --python tools/art/check_sofa_cushion_authoring.py
# 先创建 /absolute/sofa，导出当前版本的真实整张沙发：
godot --headless --path . res://tests/visuals/test_sofa_cushions.tscn -- /absolute/sofa
blender -b --python-exit-code 1 --python tools/art/render_sofa_cushions.py -- /absolute/sofa/sofa.glb /absolute/photos
# 有两次原生导出时，还可复查网格、材质及照片对照：
python tools/art/check_sofa_cushion_export.py /absolute/before/sofa.glb /absolute/sofa/sofa.glb
```

参考：[Godot 的标准 PBR 材质、法线与细节贴图](https://docs.godotengine.org/en/latest/tutorials/3d/standard_material_3d.html)、[Blender Mesh：UV、角法线和作者自定义法线](https://docs.blender.org/api/current/bpy.types.Mesh.html)。同一房间的[地毯织纹](villa-rug-finish.md)仍独立使用。

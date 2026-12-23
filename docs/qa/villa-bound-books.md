# 别墅书柜：四款原创布面精装书

左为旧版本，右为新版本。上排是起居室书柜，下排是餐边柜顶部。两版均从完整 Godot 工程实例化原有家具、应用正式材质后导出 GLB，再用相同摄影机、灯光、曝光和采样种子进行 Blender Cycles CPU 渲染。图中没有另外摆放的示意书模。这是受控光照下的资产对照，不是 Windows 实机截图，也不证明帧率提升。

![别墅书柜和餐边柜原生家具升级前后对比](villa-bound-books-preview.jpg)

## 有什么不同

原来的书是整块均匀颜色，书顶与书脊没有区别。现在摆放了四本虚构的美术小册：米色 **ATLAS**、绿色 **FORMS**、赭色 **TIDES**、蓝色 **LINES**。每款有原创线条字、不同的封面几何构图、书脊徽记和卷号。书页切口是浅纸色，保留包板边缘；细布纹和局部烫印的反光不同。四款已有金属书脊条仍是原来的独立几何和材质。

| 家具原型 | 每件书数 | 正式摆放 |
|---|---:|---:|
| 书柜 | 33 | 1 |
| 餐边柜 | 5 | 4 |
| 电视柜 | 4 | 1 |

三种原型合计 **42 本**，在正式布置中覆盖 **57 本**。没有改动家具位置、碰撞、交互或照明。水平摆放的茶几书和墙画纸张不套用竖书图集。

## 资产与成本

- 正式模型上为书脊、两块封面板、前切口和上下切口分配 UV 区域。三个原型的 **7,896 个书本三角形**不增不减；所有家具三角形的每个索引角点位置及法线前后一致。所有节点变换、材质槽与非目标网格的 UV 也有独立指纹校验。图集边界需要拆分顶点，书本部分的 glTF 顶点记录由 6,048 增至 8,016；没有多生成面、实例或材质槽。
- 12 个书本表面共用一份 Godot 材质；使用一张 1024×1024 原创色彩图和一张 512×512 粗糙度/金属度图。源文件合计约 330 KiB，本次 Linux 的带 mipmap S3TC 导入件合计约 854 KiB。不声称新增贴图没有渲染开销。
- 图案、字母和页纹均由项目脚本生成，无外部图像或字体依赖。全模型导出来源的旧哈希留在清单中；当前作者脚本给以后生成的新书设置相同 UV，并有 Blender 四款原型小样检查。同步作者指纹时，另核对了既有纹理准备脚本的历史差异：唯一变化是读取 JSON 时显式使用 UTF-8，原纹理与其来源未被替换。

## 发现并修正的两个问题

1. 原版专项 **65 项中 28 项失败**。新材质首次通过大部分检查，但默认导入缺少 mipmap，已为两图显式启用。
2. 第一版图集在书脊上能读，但从正外侧看，两边封面的标题左右反了。首次真实斜视渲染暴露了此问题；新增独立方向测试，对三种正式模型的 42 本书逐面检验。修正后重新导出、渲染，封面的 ATLAS、LINES 和书脊都从正确方向阅读。

完整工程的 Godot 4.7.2 专项 **67/67**，另带三个实际家具导出时 **70/70**。11 套相关回归 **586/586**；另有独立 Villa 资产专项合计 **15/15**（含此阶段的 5 项）、通用离线检查 **30/30**、4 款 Blender 作者样本通过。没有在用户的 Windows 上运行或测量目标硬件帧率。

复验命令：

```sh
python tools/art/build_villa_book_finish.py
python tests/tools/test_villa_book_asset.py
python tests/tools/test_villa_assets.py
blender -b --python-exit-code 1 --python tools/art/check_villa_book_authoring.py
python tests/run_regression.py --godot /path/to/godot --suites \
  villa_books villa_leaf_finish villa_lathe_uv villa_stone_finish villa_dining_glaze \
  villa_rug_finish prop_roughness prop_mipmaps prop_normals neutral_rest compile
# 先建输出目录；从 Godot 正式材质导出本版的三件家具，再渲染两个对照机位。
godot --headless --path . res://tests/visuals/test_villa_books.tscn -- /absolute/path/glbs
blender -b --python tools/art/render_villa_books.py -- /absolute/path/glbs /absolute/path/images
```

设计参考：[Blender：展开与 UV 岛](https://docs.blender.org/manual/en/latest/modeling/meshes/uv/unwrapping/introduction.html?highlight=island)、[Godot：StandardMaterial3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)、[Godot：图像导入](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)。

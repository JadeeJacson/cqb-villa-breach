# 商场环境美术：四时小馆

原有咖啡店摆了菜单夹，却只有金属底座、立杆和夹子，没夹任何东西。现在 B1、1F、2F、3F 分别是冬、春、夏、秋四期原创中英菜单。每张保留一眼能辨的季节大字、独立配色与插画、两项饮品和价格；近看是纸卡，背面是米色纸，不是镜像的字。

![真实一楼咖啡柜台与原菜单夹，修复前后同机位参考。下排是四张原创印刷稿。](mall-cafe-print-preview.jpg)

顺便纠正了同一柜台的摆放：原柜台面高 0.96 m，菜单夹原本整个伸出实物台面前缘，收银机底部比台面高 4 cm，纸杯比台面高 2 cm。现在四层各三件东西的底座四角都压在真实台面上，验证容差 1 mm。复用原来的柜台和陈设模型，不改门、通行空间、碰撞、光源或关卡逻辑。

## 资源与复现

- 纸张 125 × 166.7 mm、厚 0.55 mm；放在立杆前、夹钳后。每张只增加一块静态不透明表面，不加物理体或投影。四套 UV 共用一张 768 × 1024 的 [原创印刷图集](../../assets/environment/mall_reset/cafe/seasonal_menu_atlas.png) 和一个粗糙纸材质。正面用缩小过滤，背面和裁边只采空白纸色。
- 设计可从仓库自带的 Noto Sans SC、Barlow Condensed 字体重建，未依赖系统字体或外部图片。仓库根目录运行 `python3 tools/mall_reset/build_seasonal_menu_atlas.py`（需 Pillow）。在本次工具环境中重生成得到相同文件哈希。
- 参考 Godot 官方[图片导入](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)与[3D 性能建议](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html)，使用带 mipmap 的印刷图集、共享材质，避免为每条菜单文字创建场景节点。没有声称由此提升整图帧率。

## 怎么验证

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites cafe_print cafe_print_map
```

官方 Godot 4.7.2。第一套读取生产楼层数据、真实咖啡店工厂和原来的夹具，验证纸片接触夹口、正反面 UV、共享纹理、mipmap 和装饰边界。底座接触用射线逐角对照**可见柜台的三角面**，不是拿一个估算高度当结果。原工厂没有纸卡；只插纸但未调整物件位置时，四层共 12 项台面接触检查仍为红，调整后 51/51。第二套启动完整商场构建器的无角色美术模式，验证四层各找到正确夹具上的一张，4/4。

对照图从修前与修后的实际咖啡柜台工厂导出柜台、收银机、纸杯和菜单夹，在 Blender Cycles CPU 中使用相同机位、补光和曝光。没有为了拍图移动道具；新图的摆放变化就是此次修复。它是离线对照，不是 Windows 游戏截图。

# 让客厅吊灯的金属反光有表面细节

原先的圆吊灯在整只灯罩上使用同一个粗糙度，倒映的灯光像两块均匀的亮斑。现在高光会沿着黄铜的圆周纹理轻微变化。仍是原来的暖黄铜色，也仍然由现有光源照亮；灯罩轮廓、乳白扩散板和吊线均未重做。

![同一只实际吊灯在低机位与高机位的对照，左为原版，右为新材质](villa-spun-brass-preview.jpg)

这是对正式资源 `pendant_round` 的修订，位于别墅客厅 `living.practical`。图片来自 Godot 原生网格与材质导出的 GLB，在同一 Blender Cycles CPU 软箱、80 样本和固定摄影机下渲染；不是 Windows 游戏截图，也不是新加了反射探针或运行时灯光。

## 纹理先要贴得对

灯罩的截面从外沿上到顶部，又沿内壁回到底沿。原 UV 仅按高度取 V：与地面平行的下沿 **96 个三角面** 全挤成一根线，圆周接缝另有 **20 面** 的横坐标从接近 1 跳回 0。原为纯色，问题不明显；直接贴金属纹理会在这些位置拉出横线。

现在 U 按圆周角分布，V 按整个内外截面的实际弧长分布。实际检查全部 **960 面**，零塌缩、零跨缝，仅为接缝拆出 **11 个纹理顶点**。原来 1,392 面的整灯仍是 1,392 面。逐三角角点对照父版本：位置和法线、其他网格的 UV、场景变换、材质槽完全相同。生成 glTF 的 Blender 作者函数也更新并用实际截面验证 480 个四边面、1,920 个角 UV；没有重建整个别墅或原始 .blend 文件。

## 高光随灯光变化，不画在贴图里

- 新增两张小型 512×512 图：金属粗糙度和切线空间法线，均可用仓库脚本离线重建、周向连续、启用 mipmap。没有增加底色纹理或绘制节点。其余落地灯、餐厅线形灯、书柜铜件继续用原材质。
- 原生导出中的底色与原版数值完全相同。金属度从 0.78 到 0.90，实际导出粗糙度 G 通道为 **0.227–0.482**，由贴图控制高光的宽窄而不是伪造亮暗。灯罩不发光，扩散板、悬挂件及其原材质不变。没有对光照强度、阴影规则或物理系统做改动。
- 第一版实际渲染里纹理太强，看起来像压出了一道道沟。检查原生图后减弱粗糙度起伏，并把法线强度从 0.36 降到 **0.14**，使它近看是抛光纹，正常距离仍读作光滑金属。这里没有实现镜面反射系统，也没有把各向异性纹理过滤误当作各向异性光照。

## 验收

旧版同样的专项连同导出执行 19 项，其中 5 项失败。新版运行时专项 **22/22**，含原生导出为 **23/23**；另有 23 项相关离线资源检查，验证原始网格、图像生成、签名和材质口径。完整工程 12 套相关回归 **577/577**，无引擎错误。独立解析最终 GLB，确认其余两个网格的所有属性和材质均未变化、正常采样 roughness G 和法线，并检查低机位及高机位的两组成品渲染。

```sh
python tools/art/build_villa_spun_brass.py --output /tmp/metal-maps
python tools/art/repair_villa_spun_brass.py  # 本版已修好，重复运行不改文件
blender -b --python-exit-code 1 --python tools/art/check_villa_brass_authoring.py
python -m unittest discover -s tests/tools -p 'test_villa*asset.py' -v
python tests/run_regression.py --godot /path/to/godot --suites villa_spun_brass villa_gallery villa_books villa_leaf_finish villa_dining_glaze villa_stone_finish villa_lathe_uv villa_rug_finish steady_fixtures lamp_startup menu_background compile
# 在父版本和本版本分别使用专项导出，输出目录须已建好
godot --headless --path . res://tests/visuals/test_villa_spun_brass.tscn -- /absolute/new/pendant.glb
python tools/art/check_villa_brass_export.py /absolute/old/pendant.glb /absolute/new/pendant.glb assets/environment/villa_spun_brass
blender -b --python tools/art/render_villa_brass.py -- /absolute/new/pendant.glb /absolute/review
```

参考：[Godot StandardMaterial3D 的金属度、粗糙度和法线贴图](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)、[Godot 图片导入与法线压缩](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)。

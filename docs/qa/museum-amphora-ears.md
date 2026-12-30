# 双耳陶瓶：看得出厚度的弧形陶耳

[上次修了瓶身](museum-amphora.md)，没有动原来两侧的耳。灯光打到侧面时，耳的中段像扭转的薄带，出现一条突兀的黑色折痕。检查实际网格发现，这不只是材质太亮：旧耳的截面少了一整条纵向连接，两个接合端也没有封口。每只耳有 18 条边只连着一个面；左右轮廓也并非严格镜像。

![相同视角的整瓶和右耳局部，并排对照闭合陶耳前后](museum-amphora-ears-preview.jpg)

- 两只耳现在沿平滑曲线从瓶口下方弯至肩腹交界。中段近圆，接头略宽而扁，仍能透过瓶耳与瓶身之间的开口看到背景。圆周最后一段和两个端盖都真正闭合，不以双面材质遮掩裂缝。
- 耳与瓶身共用原来的陶泥材质及两张贴图，只取无彩绘的内侧纹理区域，不额外贴一张相同陶色。实际导出最初为两种材质、五张图；现在为一种材质、两张图。瓶身的顶点位置、法线、切线、UV、三角索引、变换、原材质与贴图字节均未动。
- 整瓶仍是三个网格。每只耳从 36 面到 128 面，整瓶现在是 **1,152 面**，在原目录的 **1,170 面预算**以内；这里没有宣称性能提升。
- 首次修订虽通过闭合检查，用原生 GLB 从瓶心沿径向测量时，发现上接头局部仍可能突出约 1.5 mm。把上端往瓶壁里移后，两个实际尺寸、左右两只耳的所有端盖顶点都落在瓶壁的内外表面之间，在三个高度横向检查也都留有空隙。没有改碰撞与游戏交互。

## 复核

基准专项 **24 项、10 项失败**；现有 58 cm 目录款与 40 cm 展柜尺寸的实测专项 **24/24**，连同原生导出 **26/26**。每只耳单独焊合位置后异常边、朝向与 UV 错误均为零。独立解析两份最终 GLB，跨版本及几何复查 **46/46**。9 套相关 Godot 运行时回归 **462/462**，无引擎错误。预览取自同灯光、同相机的 Blender Cycles CPU 渲染，不是 Windows/GPU 游戏截图。

```sh
python tests/run_regression.py --godot /path/to/godot --suites museum_ears museum_amphora mug_handle lotus_vessel planter_shell prop_roughness prop_mipmaps villa_gallery compile
# 上一版单独运行 test_museum_amphora.tscn，存入 /absolute/parent；先建好目录。
godot --headless --path . res://tests/visuals/test_museum_ears.tscn -- /absolute/current
python tools/art/check_museum_ears_export.py /absolute/parent /absolute/current
blender -b --python-exit-code 1 --python tools/art/render_museum_amphora.py -- /absolute/current /absolute/review
```

参考：[Godot Vector3 的贝塞尔曲线位置与导数](https://docs.godotengine.org/en/stable/classes/class_vector3.html)、[SurfaceTool 的绕序和顶点属性](https://docs.godotengine.org/en/stable/classes/class_surfacetool.html)。

# 程序化贴图：把材质已经选择的 mip 过滤真正接通

道具材质原本使用带 mipmap 的线性过滤（部分场景还启用各向异性），但是程序化贴图实际只生成第 0 层。刚恢复的木纹、布纹等细节在远处使用过滤时尤其需要下采样层级，否则纹理在很少屏幕像素里重复采到最高频细节。

现在生成的贴图附带完整 mip 链：颜色、粗糙度、静态 alpha 图使用普通下采样，法线单独启用 Godot 的向量重新归一化。第 0 层的原像素、分辨率、颜色空间标记和材质定义都不改变。非二次幂贴图也生成至 1×1。

![真实茶几原纹理经 Godot 生成的 mip 各级（为观察差异，按最近邻放大）](prop-mipmaps-preview.jpg)

## 不必重新计算整张程序化贴图

旧缓存若分辨率和角色全部正确，只是缺 mip，读取时直接用原图补出层级，仍算健康的磁盘命中。成功生成后写回可再生的缓存资源；下一次读取不再生成、保存。前一阶段已经修正的法线数据同样可用。

本次拿实际茶几 512² 的三张图做原图字节比对：颜色、法线、粗糙度三个第 0 层完全一致。

| 一张 512² RGBA8 贴图 | 改前 | 改后 |
|---|---:|---:|
| 附加 mip 层数 | 0 | 9 |
| 原始图像字节 | 1,048,576 | 1,398,100 |

增加约三分之一的原始纹理字节，是支持过滤层级的明确成本，不代表整个游戏显存增加三分之一。三张真实 512² 缓存的独立 Linux headless 升级（读、建层、写）5 次中位数约 13.4 ms，再次从该缓存读取中位数 4.5 ms；每次升级记录三次保存，下一次不再保存。这是本机的小样测试，不外推 Windows 存储/显卡速度。

参考 [Godot Image.generate_mipmaps](https://docs.godotengine.org/en/stable/classes/class_image.html#class-image-method-generate-mipmaps) 的法线归一化选项，以及 [StandardMaterial3D 的 texture filter](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)。新层级为渲染器提供正确的缩小采样数据；没有实机 GPU 对照，不宣称已经量得走动时的闪纹改善或 FPS 增益。

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites prop_mipmaps prop_normals prop_cache prop_roughness
```

实际材质、64、31 等尺寸的图的逻辑行为与磁盘升级用官方 Godot 4.7.2 检查。原版专项 47 项失败 42 项；修复后 47/47，检查完整层级、原像素、归一法线、颜色空间、有效旧文件升级以及二次命中。图示不是游戏截图，而是上述茶几真实生成的原始 mip 数据。

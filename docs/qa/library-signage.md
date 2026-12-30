# 图书馆标牌：保住首尾笔画

还书台的 `RETURN`、报刊架的 `NEWS`、卡片目录的 `CAT` 原先都有墨迹压在边框上。以前用 `u × 0.88 + 0.06` 查字形，实际只采到整行字的中段，首尾笔画没有画全；再把方形贴图拉到细长牌面，短词尤其变形。

![同一批道具，左旧右新](library-signage-comparison.png)

两列图均取自 Godot 4.7.2 实例化的原始道具：直接导出牌面的 128×128 反照率，再按对象网格的真实宽高比例展示。这是**材质读回**，不是 GPU 游戏场景截图；不包含照明或距离测试。网格尺寸、颜色、光泽参数和碰撞不变。

| 牌面 | 实体宽 × 高 | 原来压入外沿 7 像素的文字像素 | 现在 |
| --- | --- | ---: | ---: |
| RETURN | 0.54 × 0.10 m | 1,434 | 0 |
| NEWS | 0.46 × 0.11 m | 1,380 | 0 |
| CAT | 0.42 × 0.09 m | 1,339 | 0 |

现在先排完整的 5×7 字格，每两个字之间留一列。再把点阵居中放入边框内：图书馆的牌把实际宽高比传给绘制器，让每个点在道具上接近正方形。未传入尺寸的既有牌仍按各自贴图布局，但同样不再裁掉字边。空标签保留底色与可选边框，不访问不存在的字符。只有号牌换缓存键，旧版号牌不会遮住修复，其他道具不用重烘。

### 复查

```sh
python3 tests/run_regression.py --godot /path/to/godot --suites plate_legibility prop_cache prop_mipmaps
godot --headless --path . -s res://tests/probe_tex2.gd
```

专项从三个正式道具取材质，逐格比对首字、末字、次序、上下方向和字距；另外检查世界空间点形、边距、可选边框、空标签、独立的宽高比缓存与 mipmap。修复前，相同的首批 29 项有 15 项失败。旧探针同时继续检查“111”比“888”淡和“T”的重心高于“L”。

参考：[Godot ImageTexture](https://docs.godotengine.org/en/stable/classes/class_imagetexture.html) 与 [Godot 图像导入：Mipmap](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html#mipmaps)。这里用程序化小字号而不是新字体资产，保留游戏里既有的点阵标牌设计。

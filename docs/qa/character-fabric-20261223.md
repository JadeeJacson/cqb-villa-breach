# 角色布料：修复平铺法线，缩短首次生成等待

两款布料本来就是周期织样，但旧实现会对每张 512×512 图的每个像素重新求织纹高度。纹理第一列和第一行用到了负坐标；整数除法朝零截断，边缘部分 texel 的法线因此与内侧同一纹样不符。旧实现的真实材质回读，两种布料都未通过接缝测试。

改成先生成完整的 16×16 周期单元，以正向环绕坐标采样法线，再用 [Godot Image.blit_rect](https://docs.godotengine.org/en/stable/classes/class_image.html#class-image-method-blit-rect) 将原始字节填满 512×512。最后按 [Image.generate_mipmaps](https://docs.godotengine.org/en/stable/classes/class_image.html#class-image-method-generate-mipmaps) 生成九级 mip，法线继续逐级归一化。没有更改衣物颜色、UV 密度、纹理尺寸、过滤器、人物轮廓或玩法。

## 实测而不是 FPS 推断

官方 Godot 4.7.2、同一 Linux headless 云环境、相同采样脚本；每次清空测试进程中的材质/纹理缓存，计时首次建好两种布料，取 7 次中位数。不含进程启动。

| 两种材质的冷生成 | 最快 | 中位数 | 最慢 |
|---|---:|---:|---:|
| 修改前 | 998.4 ms | 1019.6 ms | 1374.4 ms |
| 修改后 | 5.5 ms | 5.5 ms | 10.9 ms |

独立复跑随代码提交的计时器，中位数为 6.4 ms。这是该构造函数的 CPU 路径，不是整个关卡缩短一秒，也不是 Windows 显卡 FPS 或实机观感。未设跨硬件的毫秒门槛。

把新旧材质中的实际纹理读回、按 RGB8 全图逐像素比较：两张粗糙度图连同 mip 链完全一致；两张基础法线图分别只改了 384 / 767 个第一行或第一列的像素，其余像素逐字节相同。原有 16×16 内侧织样的签名、单位法线、各色的纹理共享与两种布料不串图均有回归覆盖。

- 功能：`python tests/run_regression.py --godot <4.7.2> --suites character_fabric`。原实现 15 项中两项失败（两种布的法线接缝）；修后 15/15。
- 自测冷生成：`godot --headless --path . --script res://tests/visuals/test_character_fabric.gd -- --bench-fabric`。
- 同次项目复验：clock_motion 12/12、compile 153/153、原有 UI 46/46；暖导入与套件零错误、零警告。

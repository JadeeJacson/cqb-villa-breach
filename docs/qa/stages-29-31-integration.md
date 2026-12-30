# 三个增量合在一起后的完整工程验证

**验收对象：** [`7c597f1`](https://github.com/JadeeJacson/cqb-villa-breach/commit/7c597f17868db63becb5d990ddc4ba0064b1c8bc)（Git tree：`02b05eb239af4334169d73b0e6452804f737d8be`）。仅使用私有开发分支 `dot/continuous-development`；此页不代表默认分支已合并。

| 改动 | 怎么看到 | 对应提交 |
| --- | --- | --- |
| [盆栽起风与停风](plant-wind-settle.md) | 五种盆栽从原姿态平滑起风，停风后叶子不再僵在斜角。 | [`a3e5799`](https://github.com/JadeeJacson/cqb-villa-breach/commit/a3e57990faf127ef0abcdc667dd7cd85f997b831) |
| [中立肖像眨眼及图片](neutral-blink.md) | 角色实验场按 **F** 靠近脸，按 **V** 或点按钮眨一次；不改变已暂停的身体姿势。 | [`b5fd4b1`](https://github.com/JadeeJacson/cqb-villa-breach/commit/b5fd4b1066b01c9c6a7ec0111a266787cb2733c2) |
| [陶瓷杯修复前后图片](ceramic-mug.md) | 把手接到杯壁，单面杯身受光方向正确；餐桌、客房托盘和商场餐饮桌都复用成品。 | [`7c597f1`](https://github.com/JadeeJacson/cqb-villa-breach/commit/7c597f17868db63becb5d990ddc4ba0064b1c8bc) |

## 结果

在完整源码树（8,167 个跟踪文件）上用官方 **Godot 4.7.2.stable / Linux** 跑下面列出的全部检查，不是把三个阶段各自的结果相加。正式复导入完成，**21 个相关套件合计 873/873**，零引擎错误、零超时；另有 **14/14** 个独立 Python 材质、形变和打包测试通过。导入和测试之后，所有跟踪文件内容仍与上述提交匹配。

- 道具与材质：`mug_handle` (42)、`plant_wind_settle` (72)、`leaf_silhouette` (23)、`prop_mipmaps` (47)、`prop_normals` (64)、`prop_cache` (18)、`prop_roughness` (23)。
- 角色：`neutral_blink` (28)、`portrait_framing` (30)、`neutral_skin` (15)、`neutral_brow` (12)、`neutral_face_finish` (23)。
- 界面、环境与编译：`curtain_breeze` (120)、`menu_background` (23)、`backdrop_rest` (18)、`interface_motion` (36)、`graphics_keyboard` (27)、`villa_dining_glaze` (41)、`villa_rug_finish` (22)、`villa_stone_finish` (36)、`compile` (153)。

首次在空缓存中导入时，编辑器在字体生成前尝试读取原项目主题，输出了临时的字体/主题错误。首次导入完成后重跑，正式导入与回归没有引擎错误。正式过程只有两条预期警告：测试目录内另有一个独立工程，以及空镜头测试走备用机位。此验收不是整款游戏的全部测试、Windows 实机画面或帧率基准。

## 复验命令

```sh
# 全新检出时先让编辑器导入字体、场景和素材
godot --headless --editor --path . --import --quit
python3 tests/run_regression.py --godot /path/to/godot --suites \
  mug_handle plant_wind_settle neutral_blink portrait_framing neutral_skin neutral_brow \
  neutral_face_finish leaf_silhouette prop_mipmaps prop_normals prop_cache prop_roughness \
  curtain_breeze menu_background backdrop_rest interface_motion graphics_keyboard \
  villa_dining_glaze villa_rug_finish villa_stone_finish compile
python3 -m unittest discover -s tests/tools -p 'test_neutral*asset.py' -v
```

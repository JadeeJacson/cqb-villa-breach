# D · 着衣人物资产品质迭代

2026-12-27 08:37 UTC−6 用户要求持续推进，质量优先，素材不合适可以自己用 Blender 制作。C阶段的无纹理手臂、标准人形不作为正式写实素材。本阶段只做普通着衣人形的独立艺术资产、普通姿势/动画、材质及资源品质验证，不改正式角色、控制、武器或玩法。

## D1 · 真实着衣人形和两轮美术选择

比较 Quaternius（原 CC0 动作基线仍好用，但样式是风格化人形）、[MPFB 官方 Blender 扩展](https://extensions.blender.org/add-ons/mpfb/) 及 [MakeHuman 核心资源许可](https://static.makehumancommunity.org/about/license.html)，采用 MPFB 2.0.18 固定 [提交 d0a32e5](https://github.com/makehumancommunity/mpfb2/tree/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e)，程序 GPL-3.0+ 独立安装运行，不将程序打包进游戏；[核心资产CC0](https://github.com/makehumancommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.md)。通过 [官方 system assets](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) 的 manifest 核对具体 10 个选择（young_asian_male、low-poly、brown、eyebrow004、eyelashes01、short01、male_casualsuit01、shoes02、teeth_base、tongue01 均 CC0），只提取所需 47 份文件及许可来源，归属为 makehuman_system。两个原始下载包 SHA256 固定在脚本，模型开发不依赖不明来历资产。

- 真正生成两版完整成年着衣人物（皮肤、面部、眼睛/眉毛/睫毛、头发、衣着、鞋）。初版 short03 + casualsuit03 + shoes03：面部被长刘海遮住一半、条纹衬衫有高频细节，虽优于白模仍不选用。审阅实际原始服装/发型缩略图，改为 short01、casualsuit01、shoes02；适度年龄与身体比例参数，日常普通服装，非真人特定肖像。
- 第二版从原始 CC0 数据实际构建 Blender 4.3.2 可编辑 .blend 与 game-engine GLB，53骨、9个加权网格、10张嵌入纹理、47,214源三角形。导出器初始把全部材质设为透明混合；逐张核对原 diffuse（RGB或 alpha 全255），仅衣服、鞋、身体、舌 4个确实不透明材质改为 OPAQUE，保留有透明纹理或需进一步审查的5个材质原设置。几何/骨架/原纹理二进制不改。
- 当前优选实际 `human-opaque.glb` 21,153,044 B、SHA256 f50dfbb10ba24cd7141943c3e71f3b1a7c58cd184a42c8c22b2271054abf3972。初版源24,932,672 B；因不同资产，不把差值归因于性能优化。导出器明确报告缺 Draco 库、纹理 sampler 合并提示和>4 joint influence归一化；生成可正常读的普通未压缩 glTF，尚未证明动画变形无损。
- 用实际导出的第二版资产重新导入 Blender，普通 A-pose略放松双臂作为艺术快照，Cycles CPU40 samples，640×800全身/640×640近脸。目视：实际脸、手、织物、头发、衣领褶皱明显改善；仍有腿下部浅色斑点（需区分UV材质与穿模）、鞋面过亮、手指姿态和近脸发束质感待进一步打磨。不是最终写实角色、不是 Godot 原生画面。任何动画、真实GPU、生产角色适配仍待验证。
- 原生 Godot 4.7.2 ed1daf0bf 独立项目真实 GLB 导入，39/39合同、零引擎 ERROR/WARNING；实际53骨、9个有skin的mesh、9个有贴图材质、4不透明、47,214三角形及三个固定观测机位通过。没有游戏控制/物理体、没有正式角色替换。独立场景 `scenes/labs/dressed_character.tscn`，F1全身、F2面部、F3后侧。

### 重建与验收
```text
python tools/character_visual_lab/dressed/prepare.py --blender <Blender 4.2+ executable>
```
建议测试过的 Blender 4.3.2。可选 `--mpfb-archive`、`--asset-archive` 指定原始缓存包，避免重复下载。脚本只在临时隔离配置构建固定 MPFB 安装、生成二进制，不修改现有 Blender 配置，不覆盖已生成目录；产物在原 gitignore 的 `artifacts/character_dressed_lab/`，包含可编辑 .blend、原GLB与不透明材质校准GLB、源资产 manifest hash 与CC0许可。生成失败不发布部分目录。源码入库，二进制/上游程序/原始包不入库。 
```text
godot --headless --path . --script res://tests/dressed_character_contract.gd
blender -b --python tools/character_visual_lab/dressed/render.py -- --asset-dir artifacts/character_dressed_lab
```
Godot可执行文件使用实际4.7.2路径。渲染为CPU审查，不需GPU。下轮优先D2：真实普通姿势/衣着形态验证和针对目视瑕疵的小改动；先解决素材和变形问题，再做纹理预算和资源LOD，对比原始数据保真，未达写实目标不推广。
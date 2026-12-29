# E1 · 人物皮肤细节：独立双照明素材研究

D阶段做出了真实着衣普通人物与两袖空手艺术资产，原皮肤贴图只有一致粗糙度0.5、没有表面法线。E1 使用同一真实源素材、固定普通姿态、同一机位与灯光对比，研究少量可复现的微表面细节；不把随机噪声冒充真实人像扫描。

## 实际渲染条件

云端无已配置 DISPLAY、无 /dev/dri、无 Vulkan ICD，尝试已安装的 dummy Xorg 失败（不能建立本地监听 socket）。故本次没有 Godot 原生画面或 GPU 帧时间证据，不反复尝试绕过。使用 Blender 4.3.2 Cycles CPU 48 samples，固定 seed12、实际最终导入的GLB、全身人物近脸640×640与两袖普通空手640×360，共20幅（两种模型×原始/4候选×柔光/侧掠光）。掠光用来暴露过强微法线与粗糙度不均。实际 Godot 4.7.2 只离线验证数据导入和独立展台切换，不将其当作渲染结果。

## 四候选、保留源数据

只附加由固定随机种子生成的两张纹理（切线空间法线、G通道粗糙度；B金属度0），不修改原始CC0皮肤漫反射、几何、UV、骨架、动画或其余材质。原 BIN 整段不改；源仅允许 D3a conservative 和 D4 两个明确 SHA256 的独立普通艺术资产。四个档位按同一管线重建。

| 版本 | 纹理尺寸 | 全身 GLB增加 | 两袖 GLB增加 | 真实画面判断 |
|---|---:|---:|---:|---|
| subtle | 512 | 466,452 B | 466,448 B | 有细节但侧掠光仍出现略宽的粗糙度斑块 |
| medium | 512 | 608,572 B | 608,568 B | 面部/手部出现明显不自然的凹凸，拒绝 |
| fine | 1024 | 1,625,380 B | 1,625,376 B | 表现克制，成本相对较高 |
| fine_compact | 512 | 408,920 B | 408,916 B | 在所查两种光照效果接近fine，选择为可选精细材质对照 |

精细档法线XY最大幅约0.072、程序粗糙度0.447–0.532。相对原始全图 RGB RMS（8 bit）人体柔/掠光0.3274/0.5792，空手0.3866/0.4814；1024 fine为0.3185/0.5529、0.3623/0.4124。用于同机位差异量，不是美术质量客观评分。真实最终候选的微变化在选定近景中不明显破坏原面部/手的明暗，又避免 medium 的粗糙假皮肤，不宣称显著写实提升。保持原始默认，需要时独立对照。

全身候选12,946,848 B（源12,537,928，+3.26%），两袖5,557,400 B（源5,148,484，+7.94%）。候选同源重建字节一致。Godot 4.7.2 检查实际纹理、G粗糙度通道、骨骼/网格/动作数、固定相位切换及回退：独立合同58/58，零引擎ERROR/WARNING。原正式场景与角色不变。

## 运行独立艺术对照

已准备D5资产包后，从仓库根目录运行：

```text
python tools/character_visual_lab/dressed/skin_micro_surface.py --source artifacts/character_dressed_lab/human-motion-conservative.glb --profile fine_compact --output artifacts/character_dressed_lab/human-motion-skin-fine.glb
python tools/character_visual_lab/dressed/skin_micro_surface.py --source artifacts/character_dressed_lab/human-arms-motion.glb --profile fine_compact --output artifacts/character_dressed_lab/human-arms-skin-fine.glb
godot --path . res://scenes/labs/skin_surface_studio.tscn
godot --headless --path . --script res://tests/skin_surface_import_contract.gd
```

Python依赖NumPy和Pillow；可重复渲染实际GLB：`blender -b --python tools/character_visual_lab/dressed/render_skin_surface.py -- --asset <GLB> --kind body --out <目录>`（或`--kind arms`）。展台F1原始/F2精细/F3人物与手臂/F4柔光和掠光。仅固定普通艺术姿势；不接入角色或操作，不声称与CPU摄影棚完全同光。未完成原生GPU材质和资源开销验收。详见[e1-evidence.json](e1-evidence.json)。

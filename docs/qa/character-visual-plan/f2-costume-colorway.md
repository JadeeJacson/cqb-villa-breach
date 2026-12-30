# F2 · 全身和第一人称服装外观连续性

独立固定摄影棚：同一人物的全身与第一人称空手模型共享确切的衣料贴图（原 JPEG SHA-256 `9fbcf4e838bd67f03c5d27a406d46b5d597d4b045f3b3bf267b2fffd98bf95ff`）。原 E5 人物是普通服饰，保持几何、皮肤、骨骼、UV、Normal、动作和原始贴图不变；色档不是新增服装几何或战斗动作。

| 方案 | 线性 RGB 因子 | 判断 |
|---|---|---|
| 原始 | 1,1,1 | 默认保留 |
| Warm slate | 1,.94,.66 | 灰蓝上衣，原明暗褶皱保留 |
| Graphite | .78,.65,.49 | 更深中性灰蓝，暖色牛仔，近景与全身一致 |

从同一真实源 GLB 重复构建四种对照 GLB，BIN 全部逐字节相同，JSON 除单衣料 baseColorFactor 完全一样，每体只增加 36/40 B 描述。真实 Blender 4.3.2 Cycles CPU 48 samples 6 张固定机位原图：body 720×900 Idle .8s；arms 900×540 OpenHandsLift 1s。较深 graphite 确实可见，但并不是防护装具或新动作，不夸大质量改善。

实际 Godot 4.7.2 导入候选确认线性 glTF 因子转换为 sRGB Color 后与独立 gallery 的局部材质重写相等。Gallery 仅加载一个当前原 E5 模型，浅复制一份衣料 material；复用同一 source albedo/normal objects，不重复加载不同颜色的 GLB。切换颜色过程中原模型、播放相位、动画状态、原材料以及纹理身份不变；切换 body/arms 后旧模型释放。实际测试 149/149（含多次色档、实物候选比较、旧对象释放和无效选择）。不据此宣称 GPU/显存节省。

## 使用

解压用户已有 E5 包的 `artifacts/`，原源模型不需要重新下载，启动 `scenes/labs/costume_colorway.tscn`。F1 全身、F2 第一人称空手展示、F3 配色、F4 原素材普通动作。默认原色。只改变独立展台，正式游戏没有改动，也没有新建武器/操作/攻击或动作控制。

验证可选实际导出颜色档（用于对照，而非 gallery 必需）：

```sh
python tools/character_visual_lab/dressed/build_costume_colorway.py --source-dir artifacts/character_dressed_lab --out artifacts/costume_colorway
godot --headless --path <isolated> --script tests/costume_colorway_contract.gd
blender -b --python tools/character_visual_lab/dressed/render_costume_colorway.py -- --source artifacts/character_dressed_lab --variants artifacts/costume_colorway --out <out> --kind body --samples 48
# 另以 --kind arms 重复原图输出
```

见 [F2 实际证据](f2-evidence.json)。下一步是美术动作的连续画面，不把这组色档说成战斗动画系统；原生 Forward+、正式地图/角色、用户设备未验证。

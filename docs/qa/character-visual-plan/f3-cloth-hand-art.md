# F3 · 第一人称布质手部外观候选

原 E5 第一人称空手模型的手形和衣袖保持，尝试一套通用深灰针织装饰表面。不是防护装备、真实手套裁片、真实操作模拟或角色控制；只展示普通空手 Idle/Lift 的外观效果。

## 实际筛选

| 变体 | 观察及决定 |
|---|---|
| plain/welt | 近景织纹出现棋格感，边界 welt 看不清，不选 |
| panel | 降低织纹强度，手背装饰片在实际机位不明显，不选 |
| projected | 在真实 E5 OpenHandsLift 1 秒姿势用摄像机射线投影手绘装饰缝线至实际 UV（538 命中、0 未命中），但近观亮线偏重 |
| projected-soft | 细窄、低对比缝线及暗灰织纹，近/远机位真实观察，选为**可回退艺术候选** |
| projected-shell | 尝试同色材质在原手部蒙皮几何焊接位置沿法线偏移最多 1.25 mm，3,686 条位置记录；可见优势很小，故不采用额外几何改变 |

七组（含原版）×两固定真实机位，Blender 4.3.2 Cycles CPU 48 samples，960×540 宽、720×720 近。选中版本仍是同手部几何的材质研究，不宣称真实独立缝制手套、手指厚度或完整服装配饰资产。原 E5 skin 保留默认；近景皮肤和手套的外观差异可单独查看。

## 实际资源与交付

选中 GLB `hands-cloth-selected.glb`，SHA-256 `c92454c53086a6c95a6e9968a0f78303c5ae17451ca09e976d31779aa7729868`，5,877,956 B，原 E5 为 5,557,400 B。5,521,208 B 原 BIN 前缀、所有位置、UV、权重及原动画逐字节保留；新增三个 2K PNG 实际共 320,088 B（颜色、微法线、粗糙度）。从源 hand-only UV 真覆盖绘制蒙版并膨胀保留过滤边缘，未使用 atlas 区域设恒定颜色，压缩体积不等于显存；plain/welt 体积大且视觉不选，不声称两种不同方案等价。

源普通人物纹理 CC0 许可证随 D/E 原资产；新增装饰缝线和织纹由本轮程序生成。源码从同一源重新投影并构建选中版本已逐字节复验。仅选中模型作为艺术候选资产交付，其他版本可复现不需要长期复制大 GLB。

用户已有 D5/E5 源资产；新包仅将 `artifacts/cloth_hand_lab/` 复制到当前分支对应路径，搭配现有 D5/E5 文件，不覆盖旧 gallery。启动 `scenes/labs/cloth_hand.tscn`。F1/F2 普通站立式空手与抬手展示，F3 原/细皮肤/布质候选，F4 对齐 F2 graphite 衣袖配色。布质外观默认不启用。

真实 Godot 4.7.2 58/58：实际网格/蒙皮数组相同、源衣料纹理数据相同、布面纹理变化、回退逐项匹配，旧节点释放；暂停/播放两种场景保持原动画及时间。初次发现暂停后的 `current_animation` 为空、错误重播导致 53/56；改为 `assigned_animation` 后真实复验。未修改原 D4 gallery 或正式角色/地图；非原生 GPU、全游戏或真实战斗动画验收。

复现建模（源为 E5 的 `human-arms-skin-fine.glb`）：

```sh
blender -b --python tools/character_visual_lab/dressed/project_cloth_seams.py -- --source <source.glb> --out seam-projection.json
python tools/character_visual_lab/dressed/build_cloth_hand.py --source <source.glb> --out <out> --profiles projected-soft --projection seam-projection.json
# 将生成的 hands-cloth-projected-soft.glb 复制为 artifacts/cloth_hand_lab/hands-cloth-selected.glb
godot --headless --path <isolated> --script tests/cloth_hand_contract.gd
```

视频使用选中表面、同一原始两个普通源动作、实际 Blender CPU 4 秒 18fps，graphite 衣袖以同一线性因子叠加；属于现有动画的全新外观样片，而非新增战斗动作。固定相机，无剧情/控制模拟。

[证据](f3-evidence.json)

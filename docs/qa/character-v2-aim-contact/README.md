# 人物 V2：瞄准候选检查点，未完成贴肩验收

PR #2 / `feat/character-v2-aim-contact`。从真实远端 main `e1126c5ed4a8e19700b791001054384ea48afa23`创建；不用本地合成Git历史。最终交付为源码与证据，仓库运行时资产仍是PR #1版本；直接启动lab看到的是既有运行时，必须按制作README重建/包装才观察本候选。**禁止把此PR当已完成贴肩的小片合并。**

## 本轮真实结果

| 输入/范围 | 结果 | 证据 |
| --- | --- | --- |
| 原版+强化新门禁 | 97/97失败，瞳孔轴线约119mm、接触覆盖0 | runs/baseline-strengthened.json |
| 最终保留检查点+新门禁 | 97/97失败；轴线最大约0.01mm，孔贯通，但后垫—肩前约18.5mm、接触覆盖0 | runs/checkpoint-aim.json |
| 同一最终输入旧持枪门禁 | 448/0，双手漂移<1µm、无枪托衣服/装备相交 | runs/checkpoint-hold.json |
| 最终原生源 | 33/0，重开蒙皮14/0 | runs/checkpoint-authoring.log、checkpoint-roundtrip.log |
| 最终包装的干净独立Godot | 59/0，引擎错误/警告0；缺模块/动作/错误inverse-bind三负例正确拒绝 | runs/godot-checkpoint/ |
| 最终新瞄准门禁三负例 | 缺轴线/缺aim/瞳孔漂移，各以具体原因非零拒绝；不授予原输入通过 | runs/aim-negative-checkpoint/ |
| 当前实际图形 | 2张Godot、1张Blender逐图记录，均不授予最终瞄准/美术通过 | runs/visual-review.json |

448、33、14、59是本次最终源/导入输入重新运行的成绩，不复用PR #1旧数字，也不能抵消新贴肩失败。图形为Linux llvmpipe Compatibility，Dummy音频，每组有1条V-Sync警告；音频与Windows/RTX4060未验。缺XCursor/Wayland初次启动失败日志保留。

## 实现与明确边界

新增右肩旋转、共享武器参考、两角度颈部解算（40°硬限）、真实眼球方向约束。没有平移整个角色或手工写骨长度来伪造接触。训练瞄具仍是同尺寸工程样板，只把原实心框改为四框开放孔；生产武器系统不变。枪托重做候选被否决，最终原轮廓恢复。

新门禁以实际后垫三角形每约4mm做重心网格采样（不是仅用稀疏倒角顶点），以实际肩前面片求最近距离，接触需≤6mm、跨度≥25mm且覆盖≥10%；这仅为工程接触候选门槛，不是医学标准或布料接触物理。瞳孔需距孔轴≤3mm、在后方≥50mm、方向差≤2°；孔内必须真实射线贯通。几何门禁不代替眼窝/眼球、倾头、肩颈接缝与瞄具逐图检查。

候选07向后17mm，局部接触约2.8%/14mm仍不够，且全448采样97个aim样本装备相交，已撤销。最终重新生成并验收回退后的输入；不将候选06的绿灯移用于候选07或新检查点。完整run-ledger按源SHA归类，早期两份hold文件实际仍为候选01输入，有明确说明，不冒称新源通过。候选02/03超颈部限额构建失败停止，候选05改后垫导致其他clip相交，均保留原日志。一次计算机凭据准备失败没有执行命令，恢复后才执行；不算模型失败/通过。

制作源始于本轮空目录固定MPFB基础人体，纹理从固定远端原版标准glTF提取；固定输入见tested-inputs.json。baseline-strengthened在隔离目录复用同一固定foundation，再跑原生成器用于新门禁红灯；不称第二次全链空目录重建。文本运行时用于本机验收但未提交，二进制.blend/LFS版本链未完成。

## 复现命令

先按art_sources/characters/v2/README.md固定扩展、纹理提取和基础生成，再执行本分支build_character.py。生成只写.generated.blend，手修另存；保留art_sources/.gdignore。

```sh
blender -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_aim_contact.py -- --report /tmp/aim.json
blender -b --python-exit-code 1 --python art_sources/characters/v2/tools/test_weapon_clearance.py -- --report /tmp/hold.json
python art_sources/characters/v2/tools/test_aim_contact_faults.py --blender /path/to/blender --source art_sources/characters/v2/source/buddy_v2.generated.blend --evidence /tmp/aim-negative
```

当前第一条必须97样本失败并退出1，不能因后两条通过而宣布总体绿灯。`--legacy-baseline`只给固定原版无瞄具标签源的显式反证诊断，不用于候选最终验收。缺资源/动作/轴线明确报错，不回退旧程序人。

原生编辑源、包装及Godot命令仍见制作README。不要在缺新门禁结果时发布重建资产。当前只有瞳孔/瞄具几何候选，不接受真实贴肩或最终瞄准；未开始ready↔aim/站蹲/举手跪下转换、脚接触/事件。生产Enemy/Buddy/Hitboxes、地图、主入口、任务规则均未改。本轮verify/ops/UI/Buddy全量未跑；其余旧边界、人体CC0/代码GPL许可分离、肩颈材质/命中区/布娃娃/LOD/LFS限制不变。

下一验收门槛：不增加衣服/装备穿插的真实肩前接触，眼窝/瞳孔/瞄具同镜头逐图接受；通过后才推进转换片。不通过就继续保留草稿，不绕过保护规则或CI权限。

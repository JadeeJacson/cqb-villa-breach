# M3 服装几何样板验收记录

## 结论

**隔离样板局部通过；整包回归未通过，PR 保持 Draft，不合并。M3 未完成。**

本批实现真实上衣/裤装局部放量与主要几何折痕、袖口和开前领口厚度，并保留原布料材质。不是仅提高粗糙度，不是重做全部角色，不是新的正式 AI 资产替换。

基于未合并的 `feat/m3-character-cloth-20261019`（PR27，基线 `215d53e887a57ec64edf85a5dd03e0efd6d167e9`），新分支 `feat/m3-garment-shape-20261019`。没有合并、强推或改 main，没有接入 V3/ragdoll 草稿，没有新增地图/枪械/装修，也没有改已确认别墅灯光、阴影与音频退出修复。

## 资产与制作

- 作者源：`art_sources/characters/wardrobe/build_garment.py`，Python 3.13 / NumPy 2.5.3，固定输入 SHA，确定性生成并可独立重建；沿用原 V2 MPFB2 CC0 基础与许可说明。没有声称使用 Blender 手工雕刻。
- 派生资产：`assets/characters/wardrobe/`。原 V2 glTF 不改写。13 个蒙皮模块、164 骨、9 个原动作、实际导入 78,466 三角形（原 55,192）。尚未有最终 LOD/目标设备预算。
- 局部真实折痕方向覆盖肩肘、袖口、腰腹、髋腿、膝踝；总体版型仍沿用基础资产，远景差异克制，不夸大为整套打版终稿。
- 袖口取真实开口边界，领口有 3mm 厚度。凹区位移约束后静态无翻面。最终保留原蒙皮权重场局部平滑并导出八影响，Godot 实际导入已验证；不改骨架、rest、inverse-bind 或动作。
- 曾淘汰一版数值过关但把腋下撑宽的全局解析权重方案。最终采用源权重局部平滑；袖口厚度层共用边缘权重，领口跟随上衣胸骨。没有提高 3 倍防爆网格阈值来迁就失败。

## 已执行检查

引擎：官方 Godot `4.7.2.stable.official.ed1daf0bf`。所有检查均为本批实际执行；下面的失败没有用历史 PASS 或重试覆盖。

| 检查 | 结果 |
|---|---|
| 固定输入、几何/蒙皮/材质、干净重建字节一致与变更输入拒绝 | 55 项，0 失败 |
| 既有正式角色/样板布料材质合同 | 108 项，0 失败 |
| 原 V2 骨架/动作合同 | 59 项，0 失败 |
| 新衣型骨架/动作/地面合同 | 59 项，0 失败 |
| 新衣型 CPU 蒙皮变形采样 | 107 项，0 失败；8 动作×3 时刻、4 件服装 |
| 上述四个引擎合同 | 均退出 0、引擎错误 0、警告 0 |
| 样板查看器操作 smoke | `GARMENT_LAB_READY` / `GARMENT_LAB_SMOKE_DONE`，退出 0、错误/警告 0 |
| 真实引擎图 | 最终 8 视角 + 原 V2 3 张同机位对照，逐张查看；另检查中文查看器 UI 图 |
| 整栋别墅自动合同 | 前 10 套通过，共 599 项、0 失败；完整实玩 suite 失败，见下文 |
| 历史 compile / ops / ui / buddy | 61 / 230 / 21 / 72 项，均 0 断言失败；ops 和 buddy 各有一条退出时 ObjectDB 警告（均 4 instances），不写成零警告 |
| 历史 verify | 802 项，1 失败，见下文 |

棚光实渲染使用 Xvfb、llvmpipe、Forward+、固定 60 步离线执行，**不是实时 60 FPS 证明**。首次图形检查因机器缺少 Xvfb/libXcursor 无法启动，补齐运行库后重新完成真实渲染；没有用无图 headless 充当视觉证据。

## 未关闭的回归阻塞

1. `round2-release/play_full_mission.log`：首轮主动 AI 实玩处理敌人时，自动操作员卡在 `B1ExternalFlight_Handrail_-1_Collision`。位置约 `(-10.249,-2.496,-11.160)`，目标 `(-8.528,-3.199,-13.317)`，HP100；10 项检查中 1 失败，退出 1，无引擎错误/警告。未完成三轮任务闭环，**不能写 626 项全部通过**。
2. `legacy-release/verify.log`：最长一次“想走却走不动”为 5.82s，AI 门前自救断言失败；802 项中 1 失败，退出 1，无引擎错误/警告。

本批未修改这些地图、生产 AI 或上述回归脚本；新服装类没有在正式任务中被实例化。但本次未做完整基础分支 A/B 复现，**不能据此认定为既有缺陷、环境问题或纯随机误差，更不能宣称已修复**。保留首次失败原日志，不关闭断言、不缩碰撞、不隐藏楼梯、不偷偷改路径来获得绿色结果。下一步先隔离复现并归因这两项，再决定最小必要修复；在此之前不把本 PR 标可合并、不推广正式人物。

## 查看 / 复现

Windows 运行根目录 `start-character-wardrobe-lab.bat`（可先设 `GODOT_EXE`）。跨平台：

```bash
godot --path . res://tests/character_wardrobe/capture.tscn
python3 tests/character_wardrobe/validate_assets.py --rebuild-check --report /outside/project/assets.json
python3 tests/run_character_materials.py --godot /path/to/godot --wardrobe --output /outside/project/contracts
python3 tests/run_villa_round2.py --godot /path/to/godot --output /outside/project/round2
python3 tests/run_regression.py --godot /path/to/godot --suites compile verify ops ui buddy --legacy-villa --output /outside/project/legacy
python3 docs/qa/character-wardrobe/unpack_evidence.py --output /outside/project/garment-evidence
```

查看器：1低姿、2瞄准、3蹲姿、4蹲走、5举手跪地、6上铐；A/D旋转、空格暂停、Esc退出。

`fit` 图为明确隐藏背心/武器/相关织带的绑定姿态衣型检查，不冒充正式装备画面。其余姿态保留应有装备。全部原 PNG、原日志、汇总、源文件 SHA 与视觉观察在分片 ZIP 中；`evidence-index.json` 验证每个分片、完整 ZIP 与解包文件 SHA-256，解包器禁止写入工程目录。

## 仍未完成的 M3 工作

衣物离散采样不证明完整动态自碰撞/装备碰撞；当前裸身只有可见头颈，不能证明衣物对完整人体零穿插。3 倍局部边长门槛只是防止爆网格，不是物理布料拉伸标准。仍需精确靠肩/瞄线、动作过渡、脚滑/IK、命中一致性、生产状态桥接，以及面部、手套、靴子精修。先排除回归阻塞，再继续这些工作，不进入 M4 新枪械/新地图。

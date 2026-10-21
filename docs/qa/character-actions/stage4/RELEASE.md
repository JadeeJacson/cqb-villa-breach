# 所有人物动作与全bot门处理 · 交付验收

生产源码检查点：`67b1636c79af4bbfb828c73819b528dc136aa373`；其后仅归档测试/文档，不更改已测试代码。PR37叠在PR36，保持Draft，不自动合main。

## 完成范围
- 头颈朝向与真实视锥、固定步瞄准/蒙皮同步，LOS不追踪隐藏目标；低准备斜下枪口、手肘与持枪跑步；保留认可的35度全身联动探头。
- 敌人真实弃枪一次、空手举起、单膝到双膝、颤抖/随机观察，上铐落手背并；人质初始双膝背铐、支撑起立、不解铐护送。
- 队友OK原生指环、短看玩家/点头、冷却/遮挡/交战中断；站/蹲原地支撑脚锁定、交替小步、髋胸头联动及180度。
- **所有bot（Enemy/Buddy/Hostage及场景派生类）**用真实接触/行进方向找门，墙遮挡有效；可开关闭门、处理窄缝、关闭挡另一条路的全开叶；防夹不能关时物理退步后重试。门退步独立于RVO取消逻辑，最多0.9m位移/1.2s，有地面/胶囊扫掠检查，保留原命令/目标，新命令/投降取消过期退让。
- 人质护送真实碰撞门板，不再穿门；仍背铐和防伤害，专用512存在位仅参与门防夹。人质不获得踹锁/开锁能力；战术bot沿用既有锁门破开策略。并非新增伸手握把动画。
- 修复人质在近路径点直接奔目标导致切角撞门框的问题，行走朝向跟随路径；场景退让继续固定物理步蒙皮，不冻结脚/上身。

## 同一冻结源码最终结果
人物专项430项 + 既有门反例11项 + 全bot门/实际退让/命令中断57项 = **498/0**。见release/*.log和focused-summary.json。

本次所列六套均通过：
| 套件 | 检查 | 失败 | 引擎错误 | 警告 |
| --- | --- | --- | --- | --- |
| compile | 66 | 0 | 0 | 0 |
| door_space | 64 | 0 | 0 | 0 |
| verify | 803 | 0 | 0 | 0 |
| ops | 230 | 0 | 0 | 0 |
| ui | 21 | 0 | 0 | 0 |
| buddy | 72 | 0 | 0 | 1 |

每个原始日志与SHA256在release-regression/summary.json，退出码也记录其中。ObjectDB退出泄漏警告不是零警告；不把通过说成没有任何资源问题。

## 历史失败与保留问题
1. 原11.03秒门口阻塞已不再在本轮复验中触发失败，2.45秒阈值未放宽，原红日志保留。不得据有限场景称所有地图永不堵。
2. 实体门碰撞暴露的人质切角是本轮真实问题：ops230/1时仅走1.3m；修复后独立ops230/0，两段4秒护送4.3m、4.2m，后一段实际门处理2次。最终结果仍以上表为准，不抹去旧红。
3. 全库编译首轮因本地恢复遗漏4个远端旧文件而43错误；从GitHub原样恢复blood_lab、villa_art_slice、level_sample_lab、nav_audit_contract后66/0，不改它们源码、不删编译目标，失败日志保留。
4. 主verify曾因小队排名前提错把“包含自己”的两人算成不应出现第三人而红；现同时验准确人数及只能是被测两人。输入通过真实parse+flush事件管线，不绕过玩家入口。导航/枪口/滑移阈值未放宽。
5. **旧货车下坠缺陷未在人物分支修改**：实测old_pos=(-15,-32.40547,19)，空车刚体没有碰撞形状，用车体位置作导航起点会吸附到错误楼层，出现7.49m残段；也有车体较高时查询恰好通过的轮次。因此即使本表全绿，也不能说车辆已修复或全项目稳定验收。getaway_truck.gd与恢复基线SHA256相同：1677940c54b398a90cda566e043acef22925944c7b37f976769446535a0c9e92。不把起点换成另一点来藏红，不接管车辆美术/地图并行工作。

## GIF、实录与恢复
两段实际GIF已在会话交付；stage3/restraint-recording.json及turn-cues-recording.json保存可恢复MP4（base64+SHA256），远端Git blob和本地逐一匹配、解码校验通过。原工作区已重新挂载，此前“最终文件丢失”的阶段性判断已更正，源码/加强测试/原始日志/录像恢复包现已实际推送。

实录是Godot4.7.2/Linux llvmpipe，12fps受控生产角色：投降/上铐/保铐起立14.583秒、站蹲转向/OK/点头/中断17.083秒。已检查支撑动作11张、转向/手势12张选帧及两张交付GIF解码样本，不声称逐帧看完整录像、整局自主AI或Windows性能。它们没有开关门镜头；门能力由真实胶囊/门体测试、实际退步、主回归及护送计数支撑，不能拿这两段GIF冒充门操作录像。

```sh
GODOT=/path/to/Godot_v4.7.2-stable_linux.x86_64
$GODOT --headless --path . --editor --import
for s in actions_stage1 restraint_integration turn_in_place cues_vision restraint_timeline pose_feedback lean_linkage verify door_turn_recovery all_bots_doors; do
  $GODOT --headless --path . res://tests/character_gameplay/$s.tscn
done
python tests/run_regression.py --godot "$GODOT" --suites compile door_space verify ops ui buddy --legacy-villa --no-import --output /tmp/characters-and-doors
python -c 'import json,base64,hashlib; j=json.load(open("docs/qa/character-actions/stage3/restraint-recording.json")); b=base64.b64decode(j["base64"]); assert hashlib.sha256(b).hexdigest()==j["sha256"]; open("restraint.mp4","wb").write(b)'
# 另一段替换为turn-cues-recording.json；真实画面重录用现有actions_complete_preview.tscn。
```

# 恢复点 4 · 完整实际渲染与明确拒收的拇指候选

Draft PR: https://github.com/JadeeJacson/cqb-villa-breach/pull/38 。本提交只补工具/测试/证据/恢复说明，不改变d9de837的运行时版本。**前半段尚未全部完成，不合并。**

## 当前实际交付

- F2：袖口收缩修正已在隔离lab接入；原H3指标通过，低模袖口开口/美术接缝未精修。
- F3：可复用确定性动作采样 + AK独立配置、分段节奏和轻微受力回稳已接入；不改库存语义、不接生产Player。
- F1：审计及求解工具已做，新的拇指握形明确未验收、未替换运行时hands_v2。虎口、自相交、关节解剖限位、左手持匣检查仍待做。不能把本次动作层/袖口进展写成全部完成。

## 最终版本的真实录像证据

d9de837源码，Godot 4.7.2 Compatibility / llvmpipe，330实际渲染帧、固定30Hz、11秒。顺序：完整战术换弹 → ADS → 满匣重试 → 显式消耗1发 → 中途取消并倒放恢复 → reset。事件无失败、IK无失败；逐帧验证总弹量仅在显式consume/reset处变更，取消后库存与尝试前一致。保留原五事件秒数0.34/1.30/1.46/2.42/2.80。

- 完整轨迹 `capture-rhythm.json`；引擎/来源hash/视频hash、已检查帧列表见 `capture-rhythm-summary.json`。
- 已查看12个实际关键帧组成的检查表，不声称逐帧人工看完330帧或已完成主观手感验收。动作强度仍需实机调参。
- 视频作为本轮会话附件交付，文件名 `AK-reload-rhythm-stage.mp4`，无音轨；不在源码仓库中存二进制。可按下面命令重建。
- 旧lab HUD标题仍写HANDS V2：这是未改动的旧标签。实际袖子资产为hands_v3、握形仍为hands_v2，以源码hash为准，不是视频造假/覆盖。
- VSync驱动warning单列；不是Windows或目标硬件性能测试。
- 最终分段节奏版本重新导出14换弹时点×双侧，H3全28样本过0.70：`cuff-v3-reload-final-rhythm.json`，避免拿变速前样本当最终结果。

## 拇指拒收记录

`solve_thumb_opposition.py` 为候选生成器，而非验收器；仅主要枪械实体参与优化，不证明虎口、关节限位或手部自相交安全。完整实际网格审计和多角度人工拒收独立执行。

- 第一版只考虑握把/护木，右指腹距离改善但穿枪身21.52mm，已淘汰。
- 第二版含主要枪械实体约束：右ADS指腹中位绝对距离8.220mm > 冻结8mm，穿入约0.553mm；左约7.033mm、穿入0.458mm。左右3姿态6项仍3失败。
- 右候选ADS上视近景存在不自然的卷曲/虎口形状，数字接近门槛也不采用。左接触子门槛通过仍不等于完整F1通过；需联动持匣过渡和自相交检查。
- 保留四个 `rejected-solve-*.json` 和实际蒙皮 `rejected-thumb-RL-collision-trial.json`，下次不得把它们当作已通过形状。
- `compose_thumb_shapes.py` 正确按“旧delta × shaped_start⁻¹ × solved_local”合成，只改拇指旋转；新增单测保护不重复叠加旧握形，并保留其它手指/shape/standoff。
- 当前Python单测9项通过；Godot动作12395检查、换弹4172检查的通过结果见上一提交。

## 复现

```sh
# 完整实际渲染；需有图形环境，headless不能冒充GPU成片。
CQB_RELOAD_CAPTURE_DIR=/absolute/frames CQB_RELOAD_CAPTURE_FPS=30 godot --audio-driver Dummy --path . res://scenes/labs/fps_ak_reload_lab.tscn
ffmpeg -framerate 30 -i /absolute/frames/frame-%04d.png -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart /absolute/AK-reload-rhythm-stage.mp4
# 以下生成的只是明确未通过的旧候选，不可替换运行时。
python tools/fps/compose_thumb_shapes.py assets/fps/ak/hands_v2/grip_shapes.json /absolute/baseline-dump /absolute/rejected-shapes.json docs/qa/fps-hands-feel/rejected-solve-R-collision.json docs/qa/fps-hands-feel/rejected-solve-L-collision.json
CQB_THUMB_SHAPES=/absolute/rejected-shapes.json CQB_SURFACE_OUT=/absolute/candidate-dump CQB_SURFACE_VIEW=res://tools/fps/thumb_candidate_view.gd CQB_SURFACE_MODE=ads godot --headless --audio-driver Dummy --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_thumb_contact.py /absolute/candidate-dump docs/qa/fps-hands-feel/thumb-fixture.json /absolute/rejected-audit.json
```

求解器离线依赖见tools/fps/requirements-thumb.txt；本轮numpy/scipy版本见capture摘要。小工程仅逐文件恢复，不是全仓库clone；隔离project.godot、引擎和缓存不提交。

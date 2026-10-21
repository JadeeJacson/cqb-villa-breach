# 长任务阶段1：复杂环境验证（stage31）

新增独立 Field Matrix：6枪击 +6爆炸场景，每组3页、每页2人、8秒完整物理过程。墙/家具、双向楼梯、侧移/后退惯性、脚边与背后爆炸。真实射线命中头/小腿，爆炸沿用2倍、逐部位世界遮挡；不改伤害判死。

`verify_death_field.gd`：60 checks /0 failures。12人全部进入 frozen 并在最终支撑处生成血泊；包含 presentation_settled 和 timeout_forced，不冒充自然sleep。枪击6条真实命中。稀疏袖子/手套顶点瞬态最大世界穿入约3.24cm；7.5cm仅为严重穿透回归阈值，**不是零穿模证明**。已有历史全皮肤净距问题未清账。

完整真实Godot4.7.2录制 gun/blast各24秒，60Hz物理/10fps采样，无生成运动。原始度量、渲染日志与结果在logs/stage31。未更改现有身体响应算法，当前阶段验证不等于所有游戏场景覆盖。

入口 scenes/labs/character_death_field_showcase.tscn；R重置，]换页，环境RAGDOLL_FIELD_GROUP=gun/blast。tools/qa/capture_death_phase.py支持完整录制；加入独立测试runner。本阶段只运行新增60项；完整回归留到阶段4。

保持PR29草稿未合并，不碰生产Enemy/Buddy/Hitboxes、根project.godot、角色资产与正在制作的移动动作。

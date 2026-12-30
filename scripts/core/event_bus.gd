extends Node
## 全局事件总线 —— 所有跨系统通信走这里，避免系统间硬引用。
## 信号由发送方 emit，监听方 connect；节点销毁时连接自动失效。

# ---- 玩家侧（声音类事件走 SoundBus，这里只留非声音的状态通知）----
signal player_damaged(hp: float, from_pos: Vector3)     # 玩家受击（HUD 方向指示 + 震动）
signal player_died                                       # 玩家死亡

# ---- 世界 / AI 侧 ----
signal explosion(pos: Vector3, is_flash: bool)           # 爆炸/闪光弹起爆（致盲演出，不是声音）
signal breach_opened(pos: Vector3)                       # P3 计划-突袭：墙体破洞形成（守方按动静重新布防）
signal enemy_died(enemy: Node)                           # 敌人死亡（带 enemy 引用）
signal enemy_surrendered(enemy: Node)                     # 敌人投降
signal enemy_arrested(enemy: Node)                        # 投降者被上铐逮捕
signal roe_violated(enemy: Node)                          # 玩家命中受保护嫌犯；致命举手命中另走 executed
signal alert_share(from: Node, target_pos: Vector3)      # 敌人间喊话共享情报
signal hostage_died(hostage: Node)                        # 人质伤亡 → 任务失败条件
signal hostage_rescued(hostage: Node)                     # 人质获准带铐起立并护送离开危险区
signal evidence_taken(evidence: Node)                     # 一件物证被封进证物袋

# ---- 门生命周期（door-interaction 3.1：交互可观测。训练课/成就/复盘订阅这个，
# 不依赖 door.gd 的静态计数。动作发生时发一次，动画逐帧不发。身份不进信号：
# 成就的「谁干的」走它自己的埋点口径，这里只广播「门发生了什么」）----
signal door_nudged(door: Node)                            # 点按开了一条缝（crack_open）
signal door_opened(door: Node)                            # 开到底（按住缓开/踹开/AI 推开/霰弹破锁）
signal door_closed(door: Node)                            # 关回（玩家 F / AI 带上）
signal door_kicked(door: Node)                            # 踹门动作（含没踹开的那几脚与 AI 踹锁）

# ---- 战斗反馈 / 统计 ----
signal hit_confirmed(killed: bool)                       # 玩家命中反馈（HUD 准星）
signal stats_shot_fired                                  # 玩家扣一次扳机
signal stats_shot_hit                                    # 该次扣扳机命中了敌人
signal shot_landed(pos: Vector3, normal: Vector3)         # 玩家每发弹丸的最终落点+贴面法线（训练幽灵弹着层用）
signal throwable_detonated(projectile: Node)              # 投掷物起爆带出手者身份（走在 explosion 前；成就「亮瞎我自己」用）
signal enemy_rebelled(enemy: Node)                        # 投降嫌犯反水重新拿起枪（成就「上过当」用）

# ---- 流程 ----
signal run_started
signal run_finished(result: Dictionary)                  # 结算数据
signal level_ready(enemy_count: int)

# ---- 商场图专属：抢劫卡车 ----
signal truck_escaped                                      # 卡车越过 escape_marker → 任务失败
signal truck_timer(time_left: float)                     # 卡车倒计时（HUD 订阅）

# ---- 玩法目标（同一张图上的不同打法：清剿 / 解救 / 守点 / 突袭）----
signal hostage_evacuated(hostage: Node)                  # 人质自己走到了撤离点（解救的计数单位）
signal reinforcement_spawned(pos: Vector3, wave: int)    # 敌方增援从入口进来了一个人
signal hold_timer(left: float)                           # 守点剩余读秒（只在玩家站圈内时才递减）
signal charge_timer(left: float)                         # 炸药装置读秒
signal charge_defused(charge: Node)                      # 装置被拆掉
signal charge_detonated(pos: Vector3)                    # 装置起爆 → 当场失败
## 场上剧情节点：指挥台／队友的一句无线电台词，按事件触发（第一波抵达、只剩三十秒、人齐了…）
## 每个 key 一局只播一次，由导演那边守着；清剿局一条都不发（那一局的播报与接系统前相同）。
signal objective_beat(text: String, urgent: bool)

# ---- Tactical buddy request lifecycle (continuous follow/hold/sector remain executing) ----
signal buddy_command_changed(buddy: Node, command_id: int, action: int, phase: String, reason: String)

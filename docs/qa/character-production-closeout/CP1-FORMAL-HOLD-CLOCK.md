# CP1补充：自动游玩长按时钟错配（不是改门或地图）

## 原始失败保留

main #62合并后无并行Godot负载运行正式三轮任务：前两轮完成（各3逮捕/6击杀/3证据），第三轮外楼梯→地下证据时反复开关b1_p_outside_utility，最终22检查/1失败、exit1，无引擎错误/布娃娃拒绝。保留原日志，不能宣称三轮完成。

建立显式摆位、移除AI的独立实际Player/正式关卡通行夹具。它是诊断夹具，不是无传送全任务成绩。未改旧驱动时：外门初始关闭和初始打开两例均失败，2/2；外门/arrival门在0→.28之间反复切换。此前第二轮arrival卡点与此行为吻合，但不能仅凭位置认定所有历史卡点同因。

## 机制与最小修复

Player._tick_door_hold依赖Time.get_ticks_msec，HOLD_TO_SLOW=.22秒真实时间。原自动驱动却只持F至.26秒模拟delta；--fixed-fps加速运行时真实持键不足220ms，只有crack，接下来再次F就关回去。原注释把两种时钟等同，是测试驱动错误。

只改tests/villa_round2/play_full_mission.gd：保持F，逐帧等待正式Player._hold_fired确认或2s有限超时，再正常松键。不重写_hold_started/_hold_fired、不直接调用门打开API、不改任何玩家/门/AI/关卡生产代码、到达阈值、评分或任务计数。

同一诊断夹具修后2/0，exit0，无ERROR/WARNING；记录到真实确认wall_age_ms=222/223/222/225。路径真实穿过外楼梯、utility/store/arrival/lounge门。正式编译72/0；完整三轮重新运行中，此检查点不提前宣称27/0。

## 输入与回退

旧驱动Git blob核对main为1709d3776fec238ed2e582cfdc5997c10daa0da5。旧/新夹具只替换驱动该段，其他默认入口、project.godot、玩家和门保持相同。回退该测试文件即可，不回退#62或#59。新fixture的摆位/AI移除只用于独立诊断，不进入正式游戏或正式任务驱动。

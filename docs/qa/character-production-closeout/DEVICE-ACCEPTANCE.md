# 人物/布娃娃目标机验收（尚未验收）

目标：Windows / RTX4060笔记本，1080p，真实键鼠与耳机。Linux headless/llvmpipe不能代替；本文件是准备好的操作入口，不是证书。

## 可选真实入口记录器

`tools/qa/character_device_session.gd`只作为显式`--script`运行，加载project.godot现有main_scene；不注册autoload、不改默认F5/菜单/存档/画质/physics。使用当前Godot4.7.2。PowerShell示例（路径按实际安装替换）：

```powershell
$project = 'C:\games\cqb-villa-breach'
$godot = 'C:\tools\Godot_v4.7.2-stable_win64.exe'
$env:CHARACTER_CERT_OUT = 'C:\cqb-qa\character-device-run01'
$env:CHARACTER_CERT_SECONDS = '900'
$env:CHARACTER_CERT_NOTE = 'main SHA / map / difficulty / time / loadout / resolution / power mode / driver'
& $godot --path $project --script res://tools/qa/character_device_session.gd 2>&1 | Tee-Object -FilePath 'C:\cqb-qa\character-device-run01-console.log'
```

输出目录必须绝对且在工程外，先创建C:\cqb-qa父目录用于控制台日志。默认300秒，允许1..3600秒；F12结束记录并退出该次游戏。不要在正式性能采样加`--headless`、`--fixed-fps`、软件渲染或Dummy音频。正常关闭程序时标记interrupted_not_accepted，不伪造完整验收。

- `session.json`：引擎/系统/CPU/显卡/渲染器、默认入口、关键源码SHA256、时长、实测样本数与操作者备注。
- `frame-counters.csv`：真实微秒墙钟帧间隔、另列engine delta、CPU process/physics监视值、draw calls/图元/对象/节点、内存。CPU监视值可能对应前一引擎帧；保留载入/菜单/切场景，不偷偷删尖峰。
- **不是GPU timestamp或GPU帧时间**；GPU帧时间/低帧需另用可信GPU/PresentMon等设备工具并记录版本/设置。工具始终写acceptance=not_assessed，不自动宣布60FPS通过。
- 当前沙箱仅验证真实默认入口headless启动、计时停止、CSV12字段/样本数/源码指纹/未验收标记；不是4060成绩。

## 同输入验收表（每行人工记录通过/失败、时间戳、录像/日志）

1. 记录仓库SHA、Godot版本、Windows、笔记本供电/功耗模式、驱动、1080p实际渲染分辨率、画质/阴影/VSync/帧率限制、地图/难度/时段/装备、人数。
2. 原主菜单→装备→正式别墅；8方向走/停、站蹲、慢转/快速180、门口/楼梯，近/中/远第三人称观察。不用受控preview替代真实玩法。
3. 持枪站/蹲/探头/射击/换弹；手/枪托/肩颈/瞄准，不把单帧漂亮视作连续性通过。
4. 敌人举手早/中/晚受击，多次非致死命中不得逐枪下沉；单膝→双膝→上铐、取枪叛变/中断；救人后手铐保持。
5. 队友门/闪/破片指令及取消、倒地→实际救援/中断→再倒地/流血死亡；失能角色应拒绝指令。
6. 敌/友/人质站蹲跪/行走/楼梯/墙角，正侧背枪击、爆炸/遮挡；观察死亡初始衔接、肢体/衣物/装备/墙地接触、单次掉枪和血池最终位置。
7. 耳机核对头/身体/武器接触声位置、节流、楼层、音量/音色，无刷声或悬空声源。
8. 同帧多人死亡与持续游玩：记录CPU/GPU曲线、最坏帧与内存；8/16/24为隔离压力输入，不通过改变死亡时机或分帧隐藏尖峰。当前24人CPU激活尖峰已知未达标。
9. 清理：默认120秒后尸体表现及声音/掉枪资源释放，任务计数/死者权威actor保留；再次开局/菜单往返，不出现释放后访问。
10. 完整三轮正常任务处置/取证/步行撤离/复盘，期间逐条登记失败，不只提供平均FPS。日志含错误或缺失项不得标“整体验收通过”。

严格物理389/10仍列为已知诊断失败，按用户最新范围不阻塞本次功能提交；旧综合804/5为历史检查点，R5按现行三枪+刀/托管视图合同迁移后已816/0并有负向反例（见R5-FPS-CONTRACT-20261024.md）。本设备流程不能自动抹绿严格物理或替代目标机认证。若发现新增严重问题先保存原始输入/视频/日志并回到对应工作包，不直接调宽门槛。

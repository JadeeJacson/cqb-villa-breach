# 活跃任务 / HUD 续接证据

## 最新检查点：切片战斗 HUD 与活跃单人自动任务（2026-10-16）

承接已远端保存的 `5e88f10` 输入修复；提交前再次确认分支顶端仍是该提交，没有覆盖他人后续成果。引擎仍为官方 Godot 4.7.2 ed1daf0bf。沙箱约 38 分钟时保存本阶段，不等 80 分钟重置。

### 本阶段实际修改
- 仅在独立 CQB dev 切片补战斗 HUD：当前武器名、真实弹匣/备用弹量、换弹状态与操作提示；准星跟随生产散布值，ADS/任务结束时隐藏。使用现有 UI 字体/描边，CanvasLayer 10 高于生产枪械层 5。不是正式任务 HUD 重构。
- 快捷键继续为 **F1 内梯重开、F2 外梯重开、F4 当前入口重开；R 换弹、1/2/3 切枪**。输入回归增加三项 HUD 断言后，红版 21/3，首次绿版 21/1（未等 UI 首次更新的夹具问题），修正等待帧后两轮 **21/0**；保留全部日志。
- 新增 `verify_basement_live_mission.tscn`：三名生产 Enemy 的物理/感知/移动/射击始终活跃；通过实际 Player 输入/运动/射击/F 门交互/取证/上层撤离完成任务。不冻结敌人，不改角色位置或 HP，不直接调用 damage/arrest/take/win，不改任务规则或到达门槛。仅路径点 Y 按既有物理支撑契约投影；每一步仍检查水平移动 <= .18m。
- **没有修改房间/门位/家具/导航代理或全局 AI。** 当前没有实测依据支持改蓝图；原 M1 JSON、正式主菜单、F5 入口不变。

### 最终实测与失败保留
- 最终连续四局：内梯 **29/0、29/0**；外梯 **25/0、25/0**，均三名嫌犯处理 + 账本 + 真实上层撤离。最大水平步长 .0607/.0608m；首局内梯 HP89.3，其余 HP100。外梯追踪复核此前另有 25/0，不合并不同分支的检查数。
- 自动控制知道敌人位置并精确瞄准，有真实 LOS 遮挡与武器射击，但不是人类反应/压力/平衡验收。成功局均击毙三名持枪威胁，**未在这些完整任务中演示投降上铐**；上铐分支存在不等于完整实战已验证。
- 保留 inside1–7、outside1–8 的失败/通过日志。早期夹具强迫停在可能被邻门占用的 portal 样点，改为连续穿门到既有房间锚点；没有搬角色或改几何。inside5 已触发真实撤离但夹具仍要求向被冻结的终点继续走，现观察现有 at_exit 胜利契约，不改撤离范围。
- 外梯重复失败（outside4/6/7，均13/2）不是稳定通过：追踪看到 AI 在接近过程中开始开门，而失败 F 没有实际 close_door 调用。仅加输入分发等待的尝试仍失败（outside7）；最终在接近后再次等待真实门运动结束，再重取实时门状态/交互目标，消除夹具瞄准运动门板的错误时序假设（outside8及连续四局）。不将此称为生产 Door、AI 或任意动态门状态绕行已修复。
- 最终 CQB 核心回归仍 **510/0（30次家具绕行）**；Python **8/0**；实际 dev 场景最终 import 退出0。没有无依据重跑全游戏，历史748/0、194/0、201/0不冒称本轮新成绩。
- **退出泄漏仍存在**：最终四局分别3、0、6、4个 ObjectDB，早期追踪失败最多17个；没有处理、没有屏蔽，不称无警告。详细以各日志为准。

### 真实图形观察的范围
Linux Xvfb + llvmpipe/OpenGL compatibility；已看见真实第一人称画面、内梯向下移动、门交互提示和新 HUD。为软件渲染观测，QA 临时控制器将已压缩纹理一次性解压为相同像素的 ImageTexture（不保存资产），使用现有 Low 策略、640×360窗口、512阴影 atlas；仍保留该策略的世界遮挡，**不是默认 Forward+ 灯光或目标机性能验收**。原 Balanced 1280×720 入口静帧也已观察，不升级成完整灯光检查。

软件渲染极慢；图形观察在门口持续暴露后被真实敌人击杀，任务失败。没有关闭 AI 或强制回血来制造通过。完整家具贴近/蹲姿视线、两入口人工完整实战、漏光、声音、长时交火、人质/误伤和 Windows RTX4060 **仍未验收**。当前枪械画面仍为现有占位效果，未做精细美术。

### 复现与继续
```bash
# 固定物理步长，限制提交频率；真实 F 长按使用 wall-clock，调度仍会影响战况
B1_LIVE_ENTRY=inside godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_live_mission.tscn
B1_LIVE_ENTRY=outside godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_live_mission.tscn
# 可加 B1_LIVE_TRACE=1，使用已有 Door.trace 输出实际调用栈
godot --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_b1/verify_basement_slice_input.tscn
```

先在正常 GPU 上完成两入口人工第一人称走图，再按局部实测修家具/细节；不因脚本精确射击通过就开始换正式任务入口。双人26个互穿失败继续挂起并保留。本节为最新范围；下方旧进度、失败和操作历史不删除。源指纹与逐次结果见 `takeover-live-hud-source-sha256.json`、`TAKEOVER-LIVE-HUD.md`。


## 逐次日志收尾（保留所有红色结果）

- `takeover-cqb-hud-final.log`: [B1-CQB-SLICE] furniture_walks=30 checks=510 failed=0
- `takeover-final-hud-import.log`: 
- `takeover-live-mission-final-1-inside.log`: [B1-LIVE-MISSION] entry=inside checks=29 failed=0 frames=2140 max_step=0.0607 shots=9 hp=89.3 handled=3 evidence=1 won=true; WARNING: 3 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-final-2-outside.log`: [B1-LIVE-MISSION] entry=outside checks=25 failed=0 frames=1491 max_step=0.0608 shots=13 hp=100.0 handled=3 evidence=1 won=true
- `takeover-live-mission-final-3-inside.log`: [B1-LIVE-MISSION] entry=inside checks=29 failed=0 frames=2368 max_step=0.0607 shots=9 hp=100.0 handled=3 evidence=1 won=true; WARNING: 6 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-final-4-outside.log`: [B1-LIVE-MISSION] entry=outside checks=25 failed=0 frames=1644 max_step=0.0608 shots=10 hp=100.0 handled=3 evidence=1 won=true; WARNING: 4 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-inside1.log`: [B1-LIVE-MISSION] entry=inside checks=11 failed=1 frames=2510 max_step=0.0607 shots=8 hp=30.1 handled=3 evidence=0 won=false
- `takeover-live-mission-inside2.log`: [B1-LIVE-MISSION] entry=inside checks=13 failed=3 frames=2595 max_step=0.3299 shots=9 hp=5.4 handled=3 evidence=0 won=false
- `takeover-live-mission-inside3.log`: [B1-LIVE-MISSION] entry=inside checks=13 failed=3 frames=2470 max_step=0.3800 shots=11 hp=100.0 handled=3 evidence=0 won=false
- `takeover-live-mission-inside4.log`: [B1-LIVE-MISSION] entry=inside checks=32 failed=3 frames=3172 max_step=0.3080 shots=14 hp=100.0 handled=3 evidence=1 won=false
- `takeover-live-mission-inside5.log`: [B1-LIVE-MISSION] entry=inside checks=28 failed=1 frames=3800 max_step=0.0607 shots=12 hp=100.0 handled=3 evidence=1 won=true
- `takeover-live-mission-inside6.log`: [B1-LIVE-MISSION] entry=inside checks=29 failed=0 frames=2327 max_step=0.0607 shots=11 hp=100.0 handled=3 evidence=1 won=true
- `takeover-live-mission-inside7.log`: [B1-LIVE-MISSION] entry=inside checks=29 failed=0 frames=2354 max_step=0.0607 shots=12 hp=100.0 handled=3 evidence=1 won=true; WARNING: 5 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside1.log`: [B1-LIVE-MISSION] entry=outside checks=13 failed=2 frames=1161 max_step=0.0608 shots=6 hp=100.0 handled=2 evidence=0 won=false; WARNING: 4 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside2.log`: [B1-LIVE-MISSION] entry=outside checks=13 failed=2 frames=1072 max_step=0.0608 shots=4 hp=100.0 handled=1 evidence=0 won=false; WARNING: 2 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside3.log`: [B1-LIVE-MISSION] entry=outside checks=27 failed=0 frames=1793 max_step=0.0608 shots=13 hp=100.0 handled=3 evidence=1 won=true
- `takeover-live-mission-outside4.log`: [B1-LIVE-MISSION] entry=outside checks=13 failed=2 frames=793 max_step=0.0608 shots=12 hp=100.0 handled=3 evidence=0 won=false; WARNING: 10 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside5-trace.log`: [B1-LIVE-MISSION] entry=outside checks=25 failed=0 frames=1584 max_step=0.0608 shots=13 hp=100.0 handled=3 evidence=1 won=true
- `takeover-live-mission-outside6-trace.log`: [B1-LIVE-MISSION] entry=outside checks=13 failed=2 frames=929 max_step=0.0608 shots=10 hp=100.0 handled=3 evidence=0 won=false; WARNING: 17 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside7-trace.log`: [B1-LIVE-MISSION] entry=outside checks=13 failed=2 frames=755 max_step=0.0608 shots=10 hp=100.0 handled=3 evidence=0 won=false; WARNING: 8 ObjectDB instances were leaked at exit (run with `--verbose` for details).
- `takeover-live-mission-outside8-trace.log`: [B1-LIVE-MISSION] entry=outside checks=25 failed=0 frames=1447 max_step=0.0608 shots=13 hp=100.0 handled=3 evidence=1 won=true
- `takeover-python-final.log`: Ran 8 tests in 0.018s
- `takeover-slice-hud-final.log`: [B1-SLICE-INPUT] checks=21 failed=0
- `takeover-slice-hud-green1.log`: [B1-SLICE-INPUT] checks=21 failed=1
- `takeover-slice-hud-green2.log`: [B1-SLICE-INPUT] checks=21 failed=0
- `takeover-slice-hud-red.log`: [B1-SLICE-INPUT] checks=21 failed=3

## 临时图形观测器（不进入生产场景）

`takeover-visual-controller.gd.txt` 是当时实际控制器的文本存档（仅纠正状态打印中 Low/分辨率误标），复制到 tests/villa_b1/live_console.gd 并创建继承 Node3D 的对应 tscn 后可复现。它继承实际 dev 切片，不冻结敌人或搬角色。先建 /data/live 与 /data/qa-b1，启动 Xvfb :99，再以 DISPLAY=:99 和 --rendering-method gl_compatibility 运行。每6帧读取 /data/live/command.json（id须递增），状态写 /data/live/state.json；支持 look目标、walk目标、press/release动作、ticks自动释放。按真实导航路线上行，只有路径点Y投影。必须聚焦窗口以免输入被焦点切换清空。软件渲染仍可能很慢，不保证实时可玩。

成功图像入口画面与失败暴露画面同步保存于 Notion 进度；不能把黑色 building 启动帧当成验收。由于此处通过文本 MCP 提交，未将二进制图片伪装为仓库 PNG。

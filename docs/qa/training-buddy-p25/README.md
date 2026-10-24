# P25 — 正式队友基础实操（WIP，不是所有阶段完成）

基线 d0879875b63551ec3ecafa27096b47bf3d9e02af；引擎 Godot 4.7.2.stable.official.ed1daf0bf。部分源码按 blob SHA 校验恢复到非 Git 沙箱；未生成替代 Git 历史。普通增量提交 PR56，默认主入口、存档格式和既有正式地图未替换。

## 制作内容与边界

主菜单→训练→战术练习→队友（独立场景）。正式 Player、Buddy、HUD、真实碰撞和导航烘焙；导航查询真实就绪后才生成角色。没有 Enemy、GameManager、奖励或生涯写入。新场景库存初始化明示，不继承靶场。

观察器只接收绑定 Buddy 的新 executing 命令并持续观察：待命原地（≤0.65m）且玩家距离≥5m持续1秒；归队初距≥5m、队友实际移动≥2.5m且末距≤3.5m持续1秒；占区留在原区域≤2m、玩家距离≥5m持续1秒。改派/取消、错误命令和其他角色事件不能完成当前步骤。死亡或倒地中止。暂停冻结物理和观察，重练不传送、不补充库存；返还原训练入口，释放队友与信号连接。

**尚不教授/不认证：破门、队友投掷、上铐、遮挡战术和实战协同。** 本批只推进 F 的三个基础命令，不关闭 E/F，更不关闭 A–H。

## 验证结果

- 根回归 import clean；compile 90/0、UI 22/0、verify 820/0、ops 230/0、buddy 72/0；exit0，引擎错误/警告均0。verify/ops/buddy 是 runner 显式 legacy-villa 范围，不是全玩法完整任务证明。
- 本批训练：flow27/0、tactics33/0、buddy-live61/0、layout146/0、briefing291/0。第一次综合 throwing31/1 原因是新增第5个真实入口后旧测试仍要求4个；保留失败，改为5后 throwing31/0、briefing291/0，错误/警告0。
- buddy-live 实际 InputEventAction 操作正式角色，不直接调用队友完成函数/传送/改血/补弹；含真实改派取消、暂停、开火扣弹、重练保留消耗、返回清理。唯一人工 EventBus 注入仅用于错误 actor 负例，不是成功路径证据。
- 原生 X11/Compatibility/llvmpipe 960×540：66/0、exit0、0脚本/引擎错误；1条驱动不支持 VSync 的环境警告。使用 `--fixed-fps 60 --disable-render-loop`，仅5次显式真实 viewport draw；**不是60FPS或目标硬件性能测试**。
- 原生最初错误：缺 libXcursor；随后自动渲染220秒超时；首次 offline draw 虽66/0却有3条 X11 `NO GRAB`，不能作 clean pass。最终本地 Xlib 映射真实窗口解决抓取失败（attempts/map-x11.py），未删除生产抓鼠逻辑、未过滤错误。native4日志保留驱动警告，不冒称全警告为0。
- 五张最终PNG状态：选择、介绍、练习、暂停、完成；已目视检查文字与按键完整，HUD与练习提示不重叠。练习及完成原图无损 base64，`images.json`记录五图SHA256。用 `base64 -d buddy-practice.png.base64 > buddy-practice.png` 解码核验。

## 失败/环境恢复全部保留

attempts/buddy-before：尚无新增场景的预期负例（shell未单独记录引擎退出码）。tactics-baseline：33/0但缺原资产引擎报错，不能判绿。buddy-first：错误固定帧等待/缺光学源码→90秒超时；恢复原源码，改等真实当前场景就绪预算15秒。buddy-second：32/0但2条导航体素警告，radius/height对齐为0.5/2.0。buddy-final：61/2，测试误用不存在的shoot输入，改用真实fire后buddy-corrected61/0。training-regression：正式地图 hash gate 拒绝缺失 garden 依赖，恢复原始 GLTF 与清单后重跑，不关闭 hash gate。所有尝试日志含失败和超时，见 attempts 与各套件目录。

## 复现

```
python tests/run_regression.py --godot /path/to/godot --suites compile ui verify ops buddy --output /tmp/p25-root
python tests/run_villa_round2.py --godot /path/to/godot --suites verify_training_flow verify_training_tactics_live verify_training_buddy_live verify_training_layout verify_training_throwing_live verify_training_briefing --output /tmp/p25-training
```

Native（软件渲染离线取图，不代替人工鼠标手感、声音、Windows/RTX4060、陌生人盲测）：启动 Xvfb :97，安装 X11/Mesa/libXcursor；运行 attempts/map-x11.py 映射窗口，再运行：

```
DISPLAY=:97 LIBGL_ALWAYS_SOFTWARE=1 BUDDY_TRAINING_CAPTURE_DIR=/tmp/p25-images godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility --fixed-fps 60 --disable-render-loop --resolution 960x540 --path . res://tests/villa_round2/verify_training_buddy_live.tscn -- --offline-draw
```

## 回退/未验收

普通 revert 本批提交；或移除 training_flow.gd 新增队友入口并恢复旧投掷测试按钮数，删除本批新场景/脚本及对应compile/runner条目。UID只新增，不重写已有UID。无强推、无伪造 main merge。PR仍需真实 main 冲突整合，不能以文本推送替代共同父历史；CI访问限制、Windows干净构建、4060帧率、盲测和其余A–H仍未关闭。

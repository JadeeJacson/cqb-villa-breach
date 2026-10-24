# P26 — 正式队友破门与开缝投掷教学（WIP）

普通追加同一 PR56，基线 P25 `561fa1f1d4e84882253a7d28ccb293f9144e2bf9`。没有更新main、强推、修改存档或替换默认主入口。Godot 4.7.2.stable.official.ed1daf0bf，非 Git 运行依赖闭包；恢复源按 Git blob 核验，不伪造检出/历史。

## 实际新增

训练→战术练习→基础队友入口→「破门与开缝投掷（独立场景）」。使用正式 Player、Buddy、Door、Throwable、HUD 与碰撞/烘焙导航。没有 Enemy/Hostage/GameManager、奖励/生涯事件、免伤或成功注入。

- 破门：新 executing 命令绑定此门，实际开门并 completed 才完成，accepted/换枚举不算；测试实际输入 Z，让队友真实移动>1m并打开门。
- 破门后的准备页**明确说明并由真实按钮触发训练门正常关闭**，不当作玩家交互/队友成就。等实际 closed 且不再 busy 才进入开缝投掷；不改角色位置、HP或库存。
- 正式 Buddy 新增 `projectile_released(Throwable)`，在扣自身库存、实体加入场景和设置落点后发出。观察器只认当前命令/此门/绑定队友/正确种类/库存恰减1的实体；随后必须收到这枚实体实际 effects/damage 后的 `detonated`，并且命令已完成。
- 实际 U/N 两次开缝投掷，库存8→7、6→5；暂停冻结导航、门和物理引信；早期真实改派不能推进，重练正常关门但不补库存/不传送。返回释放队友和作用域信号。
- 场景有实体分隔墙与1.4m门洞，站在门外远处走通正常路线；不等于遮挡战术/人质附近拒投/上铐/战斗认证。本批不重做这些已存在生产机制，也不宣称它们已被新教程覆盖。

## 新测试与结果（分组，不是全部默认套件一次通过）

- 新实操最终 headless **72/0**，exit0、0引擎错误/警告。旧基础队友随新增链接有62/0；flow27、tactics33、layout146、throwing31、briefing291全部exit0、0引擎错误/警告。
- 影响面 compile93/UI22/buddy72/verify820/ops230，import clean；均exit0、0引擎错误/警告。verify/ops/buddy保持 runner 的明确 legacy-villa 范围，不冒充四玩法新验收。
- 独立原生 X11/Compatibility/llvmpipe 新用户目录 **77/0**、exit0、0脚本/引擎错误，保留1条驱动不支持VSync警告。五张960×540真实viewport PNG已逐张目检：介绍、练习、破门后准备、持雷暂停、完成。标题/正文/按钮完整，练习提示不遮挡HUD；真实库存与生命周期反馈可见。
- 原生采用固定模拟60Hz/关闭自动render loop/5次显式force_draw；不是实时60FPS、4060性能、人工鼠标手感或真实声音验收。Xvfb窗口映射 helper 解决环境抓鼠问题，未去除生产抓鼠、过滤错误或无视退出码。见attempts/map-x11.py。
- 两张最终PNG为无损base64，解码即可按images.json核验；其余三张指纹亦保存。

## 首轮失败与修正，不丢红账

`door-first` **64/6**、exit1；不是生产投掷失败：测试在介绍暂停期间提前读取Buddy库存0，但正式库存到首个物理帧才按玩家携带量×2发放；另一个断言在观察器step1刚变化时抢先检查下一物理帧才打开的准备弹窗。修正只等待真实首物理帧/界面帧，新增确认真实库存来源的断言，不写库存或门状态、不放宽动作/起爆条件。`door-second` **65/0**（未含后续新增暂停文案/布局检查）；最终72/0加原生77/0验证最后源码。原始日志与退出码全部保留。

负例中仅“其他actor命令事件”和“另一个未入树实体的detonated调用”为明确人工拒绝输入，不是成功路径；成功全由正式输入、导航、门动画和物理引信驱动。准备页正常关门是披露的训练场操作，不是被验证的玩家关门教程。

## 复现

```
python tests/run_villa_round2.py --godot /path/to/godot --output /tmp/p26-training --suites verify_training_buddy_door_live verify_training_buddy_live verify_training_flow verify_training_tactics_live verify_training_layout verify_training_throwing_live verify_training_briefing
python tests/run_regression.py --godot /path/to/godot --output /tmp/p26-root --suites compile ui verify ops buddy
```

原生先启动Xvfb :97与映射helper，再运行：

```
DISPLAY=:97 LIBGL_ALWAYS_SOFTWARE=1 BUDDY_TRAINING_CAPTURE_DIR=/tmp/p26-images godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility --fixed-fps 60 --disable-render-loop --resolution 960x540 --path . res://tests/villa_round2/verify_training_buddy_door_live.tscn -- --offline-draw
base64 -d buddy-door-practice.png.base64 > buddy-door-practice.png
```

## 回退与未完成

普通revert本批即可退回P25；生产Buddy只新增真实释放通知，原命令/库存/弹道/超时规则不变，原有UID未重写。新门教程脚本/场景/测试与3个新UID可独立删除，撤销基础队友入口/暂停hook与runner/compile条目即可。

仍缺队友上铐教学、全部玩法实操/撤离复盘打磨、完整世界整局可移植回放与预算、参考人物人工认可、main真实冲突整合、干净Windows发行、RTX4060和陌生玩家/听感验收。**本批不标A–H全部完成，不自动合并。** main最后复核仍6c296ae13b35400ec4cbefc36452c12fbab6bb71，未借文本提交伪造merge父历史。

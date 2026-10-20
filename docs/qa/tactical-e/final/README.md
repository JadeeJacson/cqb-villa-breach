> 后续夜视外观已按制作人要求改为全屏、淡灰绿，见 [最新修订](../fullscreen/README.md)。以下为上一轮交付记录，圆形视野描述与截图不再代表最新外观。

# E1–E5 · 最终工程交付与验收

## 结论与基线

E1 夜视、E2 手电感知、E3 闪光弹、E4 破片手雷、E5 搭档命令的本轮功能制作与 Linux 工程验收完成，交付 PR #30。**不是 Windows/RTX4060 性能或真人键鼠/听感验收通过，也不是整个 M5/M3/M4 全部完成。** 未自动合并 main。

基准 main `93aa2da72e1ded5c4fb5de8edb45963ff512adf2`；生产代码最终修复提交 `a0f2dad4ad51497b21885d19717911adfd21b117`（后续提交补测试退出清理和本报告/截图，不改变玩法）。源码逐文件指纹见 `source-sha256.json`。原始阶段失败与中间结果保留，不能将它们与最终结果混算。

## 已实现

| 用户范围 | 生产行为 | 主要入口 |
| --- | --- | --- |
| E1 专用夜视 | 世界独立16×16测光、开启期间4Hz采样；暗处增益、强光压制/恢复、颗粒/圆形视野；世界与第一人称武器共同后处理，HUD/准星保持可读；闪光不会被夜视免疫；I默认键可重绑、强度/噪声保存；死亡/重入默认关闭 | Player、PostFX、NightVisionState、GameState、PauseMenu、HUD |
| E2 手电感知 | 从真实SpotLight位置/光轴/锥角/距离及墙门射线产生照射证据，替换宽泛方向点积捷径；保留原AI视距/FOV/目标射线；夜视不发出世界光 | Player.flashlight_exposure_at、Enemy._can_see_node |
| E3 闪光弹 | 玩家/AI眼点真实光学遮挡；保留近距/朝向规则、既有耳鸣与恢复；握持、拔销、出手、反弹、引信、闪光；既有声音总线接入真实爆炸事件 | WeaponManager、ThrowView、Throwable、Enemy、HUD、Effects |
| E4 破片手雷 | 保留原半径、距离伤害和责任归属；脚/躯干/实际头眼姿态三点遮挡，不让蹲姿使用幽灵站姿头部；源在墙内不漏伤；释放位点实球形查询，不能在另一侧生成；玩家/搭档共用Throwable | EffectOcclusion、Throwable、WeaponManager、Buddy |
| E5 搭档可靠执行 | 命令ID与 accepted→executing→completed/failed/cancelled；拒绝新单不破坏原有效命令；门失效/超时/无弹药/人质风险/倒地/无俘虏有原因；新单取消旧单；沿用真实导航/门口恢复/角色碰撞，不瞬移 | Buddy、VillaMissionBuddy、EventBus、HUD |

跟随、守位、扇区是持续执行命令，保持 executing，直到重新下令/取消；不伪造“完成”。有限任务在实际开门、成功投出、实际逮捕后才 completed。守位不自动收俘，玩家继续主导。

光学仅跳过已注册的有效 `glass_fx` 实体，继续查玻璃后面的墙；破片不因“透明”就忽略实体玻璃。没有新增穿透、绕射、声波仿真或人质/友军伤害规则。投掷视图使用与当前程序化人物一致的独立低多边形手套/前臂通道，不冒充 M3 完整骨骼动画或接管 PR29。

## 最终实测矩阵

引擎为官方 `4.7.2.stable.official.ed1daf0bf`，未降级、未用其他版本冒充。全部下列日志可从本目录恢复。

| 检查 | 最终结果 | 范围 / 记录 |
| --- | --- | --- |
| E生产专项 | **89/89**，0错误/警告 | effects20、buddy22、vision28、throw19；`targeted-release/` |
| 共享遮挡物理探针 | **47/47**，0错误/警告 | 隔离真实物理，仅辅助基础；`helper/` |
| 完整别墅11套件 | **626/626**，0错误/警告 | `villa/`，不借用历史计数 |
| 兼容UI/Buddy/行动/主冒烟 | **21/72/230/802**，0失败；最终各套件均有0警告结果 | `compatibility/` + `ops-cleanup/`，见下方退出警告说明 |
| 默认Forward+真实渲染 | **26/26**、9张1280×720图，0错误/警告 | Vulkan1.3.289 + llvmpipe；`render/`，逐张检查过，不是headless视觉断言 |
| Windows、RTX4060帧时间、真人键鼠/空间听感 | **未测** | 不以软件渲染耗时当帧率，不声称目标硬件达标 |

### 完整别墅验收具体边界

11套件分别为：完整任务81、全路线462、动态门6、交互遮挡7、门侧锁6、门扇扫掠4、初始闪光4、视图模型卡顿4、自主AI13、正式流程12、完整实玩27。

- 全路线462是实际Player/Buddy **motor**走路夹具，不是全部自主命令的证明。只在每条试验开始时布置角色，不在行进中搬位置。
- 自主AI13另外验证真实Buddy/Enemy在一层→二层、地下→一层、一层→地下的自主运动与严格非瞬移阈值；不是只看NavigationServer返回路径。
- 完整实玩27用真实Player运动、武器弹药、实际AI和F/V交互，完成**3轮战斗、逮捕/击杀、3份证据、三层走访、步行撤离**；`play_full_mission.log`含3条 won=true。
- 正式流程12通过真实伤害触发失败、重试、暂停、退出菜单、重新进入，验证角色集正确释放/不重复。

### 视觉检查与修复

九图依次为暗室普通视野、暗室NVG、强光NVG、受闪NVG、恢复NVG、设置、拔销、出手、复枪。检查了世界/枪共同响应、准星/弹药可读、设置不重叠和独立投掷通道。画面中的矩形边缘来自夹具墙体本身，不是游戏中的NVG屏幕裁切。

默认Forward+初次逐图检查暴露高增益暗部同心色带。已验证并接入 **夜视期间的Viewport.use_debanding**，关闭/死亡/退出PostFX恢复原偏好；不改默认世界光照、不全局常开。最终02/05图不再出现该同心色带。实测增益约暗处11.81→强光0.65→恢复11.96；这是夹具结果，不是所有地图的亮度标定。

OpenGL Compatibility补充渲染曾完成24项，但Xvfb/Mesa驱动报一条不支持改变VSync警告，严格runner判 false；完整日志在 `compatibility-render-environment/`，**不把它改写成全绿**。正式交付门槛使用项目默认Forward+，最终26项零警告。

### 声音退出清理与原始证据

旧 Buddy/verify 直接SceneTree.quit会偶发原生播放对象退出泄漏；改用工程已有的 `AudioManager.request_quit`，不改断言/阈值或屏蔽警告。最终复测这两项零警告。行动套件重复运行时也出现7个ObjectDB退出对象警告，随后仅做同样的测试收尾修正，`ops-cleanup/`为新的230/0、零警告复测；`compatibility/ops.log`仍保留原警告，不用旧日志替换它。

## 复现

完整检出该PR分支（不要仅复制E脚本而遗漏地图glTF/JSON/字体）。将所有输出放在工程外；各profile隔离。

```bash
GODOT=/absolute/path/Godot_v4.7.2-stable_linux.x86_64
python3 tools/run_tactical_e.py --godot "$GODOT" --output /absolute/out/e-targeted
python3 tools/run_tactical_e_probe.py --godot "$GODOT" --output /absolute/out/e-helper
python3 tests/run_villa_round2.py --godot "$GODOT" --output /absolute/out/e-villa
python3 tests/run_regression.py --godot "$GODOT" --output /absolute/out/e-compat --suites ui buddy ops verify --legacy-villa
python3 tools/run_tactical_e_render.py --godot "$GODOT" --output /absolute/out/e-render --renderer forward_plus
python3 tools/decode_tactical_e_captures.py --output /absolute/out/e-review-jpeg
```

图形runner需要Xvfb/xauth、libXcursor、Mesa Vulkan/lavapipe、vulkan-loader；Amazon Linux可安装 `xorg-x11-server-Xvfb xorg-x11-xauth libXcursor mesa-dri-drivers mesa-vulkan-drivers vulkan-loader`。此次恢复保留了/data工程与引擎，但系统包丢失；补装后实际重新渲染，不把依赖缺失的失败冒充代码回归。

官方引擎压缩包 SHA256：`cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4`。源资产、引擎、日志和恢复资料在沙箱/data；远端分支才是防重置备份，不保证/data跨重置。

## 截图恢复与剩余实机验收

`render-review.zip.base64` 是**明确编码的ZIP文本**，不是伪装PNG；内含9张原生尺寸的有损JPEG复核副本。decoder校验ZIP和每图SHA再恢复。原PNG指纹见 `render/summary.json` 与 `render-review-manifest.json`；原始无损PNG留在/data并可由图形runner重建，未声称JPEG字节等同PNG。

目标机下一步验收清单：Windows正式启动；暗室/强光/玻璃/楼梯间切换I与T；NVG开关/死亡/重试后原画面和设置恢复；投掷绑定键连续操作、贴墙释放、反弹及耳鸣恢复；门口/跨层反复命令与取消；1080p/1440p帧时间和真实键鼠/耳机感受。测试者记录分支SHA、GPU驱动、渲染器和profile，未测项不得勾选。

## 后续制作已进入一层西翼

B1 Stage2实现不变。新阶段PR20及9件西翼家具、真实Player16次通行、最终151/0见 `docs/qa/villa-west/RESUME.md`；最新运行入口为独立 `scenes/dev/villa_west_m1.tscn`。以下保留B1本身的完整续接记录。

## 已保存结果：B1 可见内容 Stage 2 / PR #19

在同一阶段PR继续完成7个室内区域及室外下沉入口的第二轮可见细节；实现检查点49353a9、9fd8c59已远端保存，最终修正与证据见本节对应提交。分支`feat/villa-b1-visual-stage1-20261016`，PR19仍Draft、未自动合并；目标为原M1分支。

- 8扇门补双面木门框；实体门洞净宽与门叶高度不变。11件家具共享同一材质，补细微墙面颗粒、木纹、布面及地砖层次；墙/地采用世界三平面映射，已修正首轮拉伸斑纹。
- 补休息室公告板纸张、档案室时钟、设备间管夹/阀门、开关、房间/方向牌及下沉入口排水格栅。房间、门位、原家具实心碰撞包络与JSON依赖hash不变；未新增落地障碍物或世界灯。浅表装饰无额外碰撞，不当新掩体，开放家具空隙仍不开放通行/穿射。
- 实际环境摄影共11张：7室内、室外入口/排水口、酒窖及档案室低眼高。已逐张检查；同像素重拍文件用SHA256比对确认一致。960×540、75°FOV、2048阴影atlas；同源Builder+B1切片家具，隐藏其他楼层/灯、无角色/HUD。不是概念图、不是默认Forward+/GPU性能验收；楼梯开口的隐藏上层不作正常整图漏光证据。低眼高是相机观察，不等于真实角色蹲行测试。
- 最终美术/包络/门框/材质/墙面四角/排水支撑契约 **97/0**。材质共享首轮90/5、门洞中标牌96/1红日志保留；改实际代码/安装位置，未降低断言。标牌移到实体西墙z=-12.10。
- 本轮CQB **510/0，30次真实家具绕行**；Python **8/0**；实际dev场景最终import退出0，无SCRIPT ERROR/ERROR。
- 美术变化后的两入口活跃自动整局：内梯 **28/0**、外梯 **25/0**，均处理3名威胁、取账本并上层撤离；最大水平单步.0607/.0608m，原.18m断言不变。探针与旧版相同，断言计数受已开门的分支影响，没有删除失败断言。精确瞄准自动控制不是人工平衡/压力验收，也未证明投降上铐整局。退出仍有 **7/6 ObjectDB** 警告，未修复。

本轮交付是全区覆盖的程序化可见内容第二版，不是整栋别墅或B1最终精细资产成品。剩余：精细模型/门叶美术、声音、真实角色站蹲与贴近观感、正常Forward+全角度漏光、人工两入口整局/上铐体验、目标Windows GPU性能。正式M1入口/F5/主菜单不变。

结果图及原图ZIP保存到Notion制作进度，避免仅留本地。源与图片指纹见`visual-stage2-sha256.json`，日志`detail-*.log`。恢复先读本节及`STAGE2-RESUME.md`，不覆盖部分恢复工作区之外的文件。

## 已保存结果：B1 可见内容 Stage 1 / PR #19

阶段 PR：https://github.com/JadeeJacson/cqb-villa-breach/pull/19，目标为现有 M1 分支，保持 Draft、未自动合并。首阶段实现 e03f93f 已远端保存，后续细节修正与最终证据追加在同一 PR。

已逐张打开检查7个室内区域的实际Godot环境图：酒窖、档案室、休息区、设备间、储藏间、梯底分流厅、后勤厅。图片原尺寸960×540，原图与zip保存于Notion进度及本次会话，源与图像SHA256见 visual-stage1-sha256.json；不是AI生成概念图。摄影入口使用实际整图Builder中的同源B1与切片家具，隐藏其他楼层及其灯、不生成角色/HUD；隔离视图的楼梯开口看不到隐藏的上层，不能当作正常整图漏光验收。

看图迭代：柜体内退让露出抽屉/拉手，洗衣机外壳内退让露出滚筒；酒瓶标签改为贴合瓶身的环带；小滚筒装饰不额外投射近距离小阴影；梯口原光源在楼梯开口下，移到 z=-8.4 的相邻实体天花，灯具不再悬空。保持7个B1世界光源与遮挡，不扩大家具碰撞包络。

最终尺寸/可见层/灯具支撑契约 **52/0**：原45项+7盏灯真实天花支撑。保留首轮45/1（档案柜外沿）和后续52/1（梯口天花支撑）红日志；均改实际构件/灯位，不放宽断言。最终CQB回归 **510/0，30次家具绕行**，Python8项通过，最终场景import退出0；这是自动回归，不升级成完整人工任务验收。

当前是第一批程序化可见内容，非全层精修成品：原保守整块家具碰撞仍保留，不承诺开放货架空隙、桌下通行/穿射；门框、墙面纹理层次、更多生活物件和精细美术仍待做。灯光是初步冷暖/灯具布置；图像观察不代表全角度漏光、声音、Forward+或RTX4060性能通过。下一阶段局部精修门框与材质、补站/蹲视线，继续保留真实物理尺寸和针对性回归。

## 最新阶段：B1 可见内容 stage 1（2026-10-16）

本阶段在 `feat/villa-b1-visual-stage1-20261016` 上工作，基于 M1 分支 `4f62689` 建立独立阶段 PR，目标合回 `feat/villa-m1-full-structure-20261016`；不是另行分工，不自动合并。先保存实现与证据，再更新截图与最终回归。

已接入实际 B1 builder 与 CQB encounter：11件原家具占位的程序化可见构件、酒瓶、档案抽屉/拉手/索引、桌面纸张、沙发坐垫、货箱、洗衣机滚筒/面板；墙裙/踢脚线、60cm砖缝、房间牌及服务管；原7盏B1光源增加可见灯具并区分冷暖，不增加世界光源数。没有改房间、门位、碰撞尺寸、导航代理或任务规则，B1及切片JSON/hash原样保留。

新增 `villa_basement_dressing.gd`，基本构件在整图B1预览中应用；5件CQB专属家具仅在切片加入，导航烘焙前完成。显示上的开放货架/桌下空间仍保留原保守整块碰撞，不宣称已经细化为逐构件射线或可破坏结构。

新增真实引擎环境摄影入口 `scenes/dev/capture_basement_art.tscn`，同一套实际builder/家具代码、站立眼高位置、75°FOV。为隔离软件渲染成本仅隐藏非B1楼层与其灯；无玩家/敌人/HUD，因此是环境展示图，不是完整任务实战截图。Compatibility/llvmpipe、960×540、2048阴影atlas，关闭不支持的SSAO/glow；不代表默认Forward+或目标机性能。压缩纹理仅为软件观测按同像素解压，不保存或替换资产。

尺寸契约首轮45/1：档案柜抽屉外沿约1mm误差；直接将抽屉/拉手内收，未放宽断言，第二轮45/0。首轮图还发现整块柜体遮住抽屉、设备外壳遮住滚筒，已局部退让可见外壳，不动碰撞。保留红日志。静态照片与结构验证不代替活跃AI、声音、漏光或性能验收。

下一步：检查并发布修正后的逐房图片；保存最终CQB通行回归与图像指纹；再做门框细节、墙面材质层次和站/蹲视线。当前仍为阶段程序化美术，不是全层精修完成。

## 当前制作计划：B1 单人切片

1. **先完成逐房第一人称检查**：补开发用的逐房观测/截图流程，检查内外两条进路、站姿与蹲姿、家具贴近、门扇扫掠及门后落脚。软件环境观察过慢的问题先在开发工具层解决；静态画面观察与活跃 AI 实战分开记录，不修改正式碰撞或尺寸来取图。
2. **逐项局部修正**：有卡点先移家具、调门边细节或交互提示，必要时才按证据改结构。每个修改补原失败的针对性回归，维持真实尺寸与连续移动要求。
3. **补完整任务体验**：两种入口分别验证交火、换弹、投降后接近上铐、账本提示与上层撤离。现有精确瞄准自动任务只当集成回归，不能替代人工节奏与据守压力验收。
4. **再处理表现与稳定性**：检查灯光/漏光、声源、任务重开与退出泄漏；占位和玩法稳定后逐件替换精细家具，每换一件复查碰撞、开门、视线和交火。

每阶段提交代码、日志与本页进度；保留仍在范围内的失败记录，不放宽通过条件。当前自动成绩不升级为人工完整验收，正式 M1 入口暂不替换。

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

先在正常 GPU 上完成两入口人工第一人称走图，再按局部实测修家具/细节；不因脚本精确射击通过就开始换正式任务入口。本节为最新范围；下方旧进度、失败和操作历史不删除。源指纹与逐次结果见 `takeover-live-hud-source-sha256.json`、`TAKEOVER-LIVE-HUD.md`。

## 最新检查点：单人切片输入冲突已修复（2026-10-16）

独立接手确认远端仍为 `49348e9`，未覆盖后续提交。新沙箱恢复官方 Godot `4.7.2.stable.official.ed1daf0bf` 与实际资源。关键基线复现 Python **8/0**、CQB **510/0**（30次家具绕行），不冒称新一轮全图回归。

真实输入链发现：切片 `R` 重开抢占换弹、`1/2` 重开与切枪重叠。现仅将切片整局重开改为 **F1 内梯、F2 外梯、F4 当前入口**；**R 换弹、1/2/3 切枪**保留生产语义。无地图、共享角色、武器代码或任务规则变更。

新增 `tests/villa_b1/verify_basement_slice_input.tscn`，通过引擎分发物理键事件，不直接调用输入回调。最终等量红绿：原版 **18 checks / 9 failed**，修复 **18/0**；覆盖真实换弹、第二武器槽、非重开反例、三种整局重开的新实例/计数/上层出生点。早期日志保留：首版测试误用逻辑键且 headless 不支持鼠标捕获，随后改为真实物理键并明确 headless 光标为 NOT-ASSESSED；green1 18/2、red2 17/8、green2 18/0，最终固定计数见 red3/green3。没有把夹具错误当生产缺陷。

第一人称/活跃 AI 完整任务仍在推进，**尚未通过**。当前软件图形环境首帧等待过长，不能把 building 黑屏称为画面验收。无音频/Windows 4060 性能结论。历史 4 ObjectDB 泄漏仍未修复。

本节取代下方历史快捷键说明；不改写历史失败和已验收范围。

## 当前检查点：家具占位先行，独立 CQB 任务切片

2026-10-16 12:51 Asia/Shanghai；单人开发。当前制作以本节及顶部最新计划为准。

### 实现
- 6 件原有 B1 大件 + 5 件切片家具：档案桌、椅、沙发、工作台、储物箱，共 11 件真实尺寸 Mesh/Collision 灰盒，先占地后布置敌人／证物。不是精细资产或可破坏家具。
- 开门扫掠实测发现沙发、箱子、原储架和设备机挡门，局部调整它们及储藏锚点，不修改房间／门／双梯蓝图。切片家具在导航烘焙之前加入。
- 修正动态门板不参加静态导航烘焙导致路径穿过全开叶片：增加 layer128、mask0 的不可见导航专用标准开门体，演员／弹道／视线不与其碰撞。只表达 portal.start 默认推开 100° 姿态，不代表全部动态门状态。8 个代理的尺寸／位置／旋转均与真实 Door 打开后的叶片对照通过。
- 固定种子 2026101601，酒窖／设备间／档案室各 1 名原生产 hold 敌人；真实 Player、Enemy、Door、Evidence 和 GameManager 计数／事件。无需搭档。
- 任务：制服三名持枪嫌犯（举手未上铐不算），取账本，再到任意楼梯上层入口撤离。B1 同 XZ 不算撤离。独立 SliceManager 结束，不发 run_finished，不进入正式评分／战绩存档；退出恢复 mission/op。
- 沙发仅临时采用现有 wood 穿透标记（木框），不是绝对硬掩体。未统一敌人弹道穿透、金属厚度或破坏系统。

### 当前源代码实测
- CQB 早期 run8/run9 各 **486/0**；追加 8 门 ×3 项导航代理契约检查后 run10 **510/0**，真实家具绕行 30 次（13 条 B1 路线 + 两个入口至账本，均双向）。静态测试冻结敌人，不将此称为交火中通行通过。
- 变更后整图影响回归 **748/0**：原 M1 33+B1 13 条双向，Player92、Buddy184。Buddy 仅目标驱动，不是完整 AI 行为验收。
- 动态 Door API + Player 仍 **32 cases / 194/0**，不是手动 F 门验收。
- 独立结构夹具变更后初次 **175/9**：重烘焙产生导航点 Y 与物理地面差值，夹具沿用旧高度点卡住。随后复用生产测试已有“附近物理支撑、仅投影 Y”的规则，新增每路线支撑断言后 **201/0**（26 次真实胶囊移动）；不改 XZ、运动代码、原阈值或终点。保留失败日志。
- Python **8/0**。实际 dev 场景导入与 headless smoke 退出0。
- 三处站位闭门遮挡、开门可见、真实 Enemy 感知及固定站位射击伤害、真实 Player 取证、生产逮捕事件去重、上下层撤离及胜败无战役结果路径均有断言。不是实时自主交火、平衡性或敌人跨层战术验收。
- 新切片短测试仍有 **4 ObjectDB instances leaked at exit**，未修复；不能称为无警告。保留原日志，不屏蔽。

### 本轮失败如何修正
run1：物理服务器未同步后即测证物射线，夹具等待3物理帧；run3/run4：家具碰到两侧0–100°门扇（5°步进）；run5–run7 与整图家具首轮：路径穿全开外门。只局部移动家具并增加真实标准开门导航源；不跳过失败案例、不降低到达门槛。扫掠检查只针对家具，不是墙面全角度门扇防夹验收。

### 运行与下一步
在完整 Godot 4.7.2 项目打开 `scenes/dev/villa_basement_cqb_slice.tscn` 按 F6。1 内梯整局重开，2 外梯整局重开，R 当前入口重开，Esc 切光标；非中途传送。保留原主菜单和 F5 主入口。

下一步先做真实第一人称视检／活跃 AI 单人实战：两入口各完整完成任务，检查开门角度、家具贴近／蹲姿视线、敌人据守、证物提示与退出；再补灰盒细节和材质。尚未验收画面／声音、长时间实战、完整门状态动态重规划、人质／误伤、Windows4060 性能；不得直接替换正式任务。

复现：
```bash
python3 -m unittest discover -s tests/villa_b1 -p 'test_*.py' -v
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_encounter.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_production.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_structure.tscn
godot --headless --fixed-fps 60 --path . res://tests/villa_b1/verify_basement_doors.tscn
```

下方内容为历史阶段记录；与本节冲突的下一步优先级以本节为准。

# M1 B1 production integration — resume checkpoint

Updated 2026-10-16 12:17 Asia/Shanghai. Single developer, no parallel agents.

## Durable baseline
- Branch: `feat/villa-m1-full-structure-20261016`.
- B1 implementation commit: `e90229c8d201d64acb9ccb5485adc95d8805826d`.
- 175/0 independent structural checks twice; Python 8/0. These are NOT production integration results.
- Next gate: `tests/villa_b1/verify_basement_production.tscn` using real Player, MovingBuddy, Door and imported villa assets; 46 routes both ways.
- Production suite now passed twice: 748/0 each, 92 Player + 184 Buddy walks. Preview smoke 10/0, dynamic Door API + Player 32 cases / 194/0. See README and run5/run6 logs. Next: first-person inspection and active single-player combat slice.
- Notion: https://app.notion.com/p/f1babd9add504831a9d6a63239d4df61

## Current recovery procedure
Private repository files can be acquired through GitHub MCP `get_file_contents` directory listings with `fields=[path,type,download_url]`, pinned to a commit. Download exact returned URLs immediately; never log, commit or reuse expired authentication query strings. No need to clone with missing credentials.

Local disposable resource staging was `/data/cqb-runtime`; prior authored checkpoint `/data/cqb-b1`; independent fixture `/data/b1-fixture`. Do not push a partial resource tree over the repository. Fetch only missing dependencies, then use the actual project autoload configuration and Godot 4.7.2.

Already downloaded at checkpoint: scripts player/core/ai/world, living assets. Service/batch1 assets, weapons, props and root level definitions were being downloaded. Still inspect/fetch original tests/villa_m1, data/levels/villa_rooms/batch1.json and exact transitive dependencies. Rebuild import cache rather than saving .godot.

Official Linux engine used: Godot 4.7.2 stable `ed1daf0bf`. Run import before production scene. Record completion marker, checks/failures, script errors and exit status; preserve failed logs, fix root causes, do not weaken assertions to call a pass.

## Scope constraints
Keep base M1/main menu untouched. B1 overlay opens generated west study and west yard floors only, preserving imported living/service art. No fine art or combat completion claims. After a completed production gate, checkpoint code + logs + updated plan + Notion. User warns sandbox may reset at 80 minutes; checkpoint early and repeatedly. At this checkpoint sandbox uptime was about 41 minutes.

Latest dependency staging is ready for actual dev preview and production tests. Import using the explicit dev scene to avoid requiring the untouched main-menu scene in this partial checkout. Tests use actual map/actor files and autoloads, not structural mock doors. The waypoint Y projection fix is harness-only; map and motors unchanged. Sandbox uptime around 52 minutes at this checkpoint. Short fast audio tests have recorded shutdown warnings; do not call all logs warning-free.

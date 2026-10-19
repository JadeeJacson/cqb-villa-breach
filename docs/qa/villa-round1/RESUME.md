## 制作人最新决定 · 2026-10-19：第一轮收口，第二轮接续

本节取代下文历史段落中“第一轮仍未完成 / 必须补完420张精查后才可继续”的当前状态表述。制作人明确：**“不用这么精细，1.2.视为完成，第一轮收尾，准备进入第二轮”**，并授权“按照计划完整完成”。

- 到达厅门口取景与剩余420张规范截图逐张复核：按制作人决定视为第一轮完成，不再作为阻塞项；不继续补拍/精查，也不转移成第二轮同名待办。
- 这是制作人范围确认，不是已经拍到合格机位或420张已逐张检验的技术声明。保留失败镜头、历史矩阵、原始日志；不批量改成passed，不修改历史门槛来制造全绿。
- 当前阴影已获认可，保留现状。音频退出生命周期修复沿用本文件紧随的最新有效结论，不再把旧13实例泄漏当作当前待修问题。
- 第一轮阶段性收口不等于新别墅完整AI任务/动态门导航/三次任务循环/Windows实机性能全部通过。
- 第二轮按同一栋别墅的任务与行为整合推进；不插入新枪械、新地图或额外装修。人物V3、武器实验支线不顺带合并。
- PR23原base依赖保持；本次不自动合并整条堆叠PR。第一轮范围确认与GitHub合并状态分别记录。

执行入口：`docs/VILLA-ROUND2-2026-10-19.md`。以下为原样保留的历史实测和恢复资料，不得重新当作当前第1轮待办。

---

## Current override: user approved shadows; audio lifecycle fix verified

User: “关于阴影效果我看了，可以通过了”. Current shadow appearance is accepted; do not keep its prior grain/projection aesthetics as blockers or redesign it. This is not approval of420 unreviewed images/all geometry or the full matrix.

Audio fix production7980389a9a6e4e59c8757a012f7b5d095082c9e7: stream detachment, restartable ambient, weak-reference native playback retirement before graceful quit. Final18/18 unique-log tests clean,10 quick exits, actual main-menu quit, window/paused/exit-code cases, exterior508/0+92walks and upper256/0+28walks, no leak warnings in these final tests. Historical13-instance warning remains an old observation, not the current result. See `../audio-cleanup-20261018/README.md`, SHADOW-APPROVAL.md and final-verified/. No shadow/model settings changed or matrix rows bulk promoted. Other whole-villa visual/door acceptance and Windows real-audio validation remain separate.

## Latest continuation 2026-10-18 — long-run capture COMPLETE, Round1 INCOMPLETE

Read `closeout3-20261018/FINAL-HANDOFF.md` and `capture-summary.json` first. Productione87c51b, tests1fb3528; latest branch HEAD also contains final capture indexes.448 canonical actual normal PNGs (388 original+60 open), hashes/source fingerprints verified and all raw PNGs found in saved archives.33 review records cover28 canonical images only:15 candidates/13blocked;420 still not individually reviewed. No bulk acceptance.

Site PBR/normals and transmitting diffuser/17 finite-source corrections; living ceiling ring isolated to actual metal projection, living.04 trial rejected. Kitchen/dining/upper successful retargets retained; arrival reverse remains failed/obstructed. Courtyard grain and mirror teeth unresolved. Original480CSV unchanged, gate exit1 also flags narrative physical retest_status; no writeback bypass. Final exterior507/0+92 traversals still emits13 ObjectDB leak warning. First round NOT complete; do not merge or label full villa accepted. Exact raw ZIP SHA256/Notion archive pages in archive-index.json. Earlier sections below are historical.

## Latest continuation: ce8429 postrepair visual review, authorization pending

Read closeout2/FINAL-REVIEW.md first. Productionce8429;142 final images manually reviewed;14ZIP709rawPNG verified. Existing matrix388blocked/92physicalpassed unchanged; write-back safety-blocked, user approval requested. PR23 Draft/open; no merge, no Round2 bypass. Earlier sections below are historical.

# 第一轮收口 / 引擎基线与庭院巡检检查点

## 最新检查点：388视角粗筛、家具细化与 B1 实体扶手

生产提交：4e691d1c76e176e5975a5df046e4a79f306c8d86（织物被面/连续酒瓶/釉面卫浴/酒架端面）；9607ce248c382b15ea19ed185b71703bd9704774（B1两段扶手与门扫掠）。第一轮仍未完成，保持 PR23 Draft/open，不合并，原 base 不变。

两段原楼梯各新增一条非门扫掠侧全长扶手和6根踏面立柱，共14个可见实体及匹配物理碰撞体。双侧原型撞门被否决，未缩小门角/旧碰撞或排除门。有效缺失红3检查2失败，双侧原型65检查2失败，最终51/0；全部30门双向0–100°、5°步进检查。37区域/30门/46路线、原梯级坡面和正式入口不变。

最终回归：外部507/0及92次连续Player通行；上层255/0及28次通行；细部23/0、床品31/0、硬网格8/0、闭合网格3/0、阴影22/0、预览11/0和8/0；Python6/0、6/0、6/0、矩阵12/0。退出日志本次未见旧ObjectDB警告不等于已修其根因。完整AI任务/动态门态/声音/3循环/目标Windows性能未验收。

388原图（37×4+30×2×4）已全部人工接触表粗筛；矩阵388 blocked、92物理路线passed、0未检，门槛仍退出1。blocked不是388处已证实缺陷，也不是截图即验收。24张精拍和19张补拍为4e691源码指纹；9张扶手改后图为9607ce五源码指纹，均已查看。补拍纠正厨房柜内、衣柜只拍地板、到达厅门被梯侧遮挡；部分角度仍重复/过近/暗，不能签收门头铰链。

未完成：室外有限平台之外近黑背景、庭院椅下和部分室内阴影颗粒、楼梯暴露侧面UV与上口接头、门头/铰链及开放门态近景、柜体/建筑接缝；西储藏反向等镜头仍需重拍。正常ambient .32、无检查手电、整栋未裁剪，Linux llvmpipe Forward+不是目标GPU性能证据。

恢复：已枚举788文件无缺失，最近恢复审计782记录SHA匹配、6有意变化；该审计早于新扶手，不是单一提交完整clone。本地无.git，先查PR最新HEAD，禁止旧恢复脚本覆盖新源码。增量原图/日志包及SHA见whole-survey/bundle-index.json和Notion证据页；不含引擎/缓存/凭据/授权URL。后续从当前分支最新HEAD继续，不能从旧020830覆盖。

## 历史检查点：被面、连续酒瓶、卫浴与酒架端面收口

从020830e续接；生产变化和真实红绿见finish-detail/RESUME.md。原外部507/0+92、上层255/0+28；新增细部23/0、网格3/0。全栋388机位粗筛正在执行，不等同逐图验收；480矩阵仍未通过。音频退出与阴影颗粒保留，第一轮未完成。不合并；后续从PR23最新HEAD恢复，不覆盖新Kit。所有工程/工具/证据在/data。

## 最新检查点：床品局部修整与24张细部图

第一轮仍进行中，不是整栋候选版。生产/工具提交`72a4474f485566695654fd2acfbadfa766f534f2`，仅圆润两床的枕头和床垫；外包尺寸、每床10个原碰撞体、37区域/30门/46路线与正式入口保持。R1-MDL-002局部改善，被面/织物未完成。

本批原家具修改前后外部507/0+92次生产通行、上层255/0+28次通行；改后硬网格8/0、上层预览8/0、外部预览11/0、阴影策略22/0、规格Python6/0、矩阵单测12/0。新床品测试有效红31检查3失败→绿31/0；脚手架最初Nil错误独立保留，不冒充产品红。退出音频ObjectDB仍外部3个、上层5个，根因未修。

24张原PNG已实际逐张查看：基线主卧/酒窖/公卫12张Forward+；改后主卧4张同机位Forward+、次卧4张Forward+、主卧4张Compatibility。主卧与酒窖旧镜头覆盖错误已纠正；正常ambient.32、整栋未裁剪，仍是llvmpipe软件渲染，不是Windows GPU/性能证据。

矩阵门槛退出1：92路线passed仅物理/导航，20blocked，368未检查。四区16视角只从未检改blocked，已有庭院4blocked保留。门框、酒架阴影/瓶形/材质、公卫马桶/材质、床被面与其他区域门两侧/楼梯仍待收口；R1-VIS-001未关闭。完整AI、动态门态、声音、3次任务循环、泄漏与目标性能均未通过。

详见`bedding-detail/RESUME.md`、`REVIEW.md`、`COMMANDS.md`、图像/源码指纹与`logs/`。原图增量ZIP及4张直接查看图见<mention url="https://app.notion.com/p/c42d258d7ef54b8b9337e192b4d37bb4">M1 别墅｜床品局部修整与24张细部证据</mention>，已重载确认媒体来源保存为Notion附件。ZIP SHA256 `92e5ed824db596ae748f2d912e049c0968083f3dc593e161586c8c9990ea1a97`，8,702,467字节、72文件含清单、24原图，verify_evidence.py已校验71载荷；这是增量，不是完整工程。

本地仍无.git；有SHA的已枚举336文件中333匹配、2个art_sources说明文件缺失、Kit1个有意差异；17个无SHA条目未校验，其他子树未完整枚举。保持正式入口，禁止旧同步覆盖新Kit。PR23仍Draft/open，不合并，恢复先检查远端最新HEAD。

## 以下为历史批次记录

以下“当前”、成绩和生产状态只代表各自批次，以最新节为准。

状态：**第一轮进行中，不是“视觉与模型候选版”交付**。新增巡检工具与证据；尚未修改生产模型、材质、灯光或正式入口。下一步应继续实际全区域巡检和按证据修复，不能把本检查点当作收尾完成。

## 远端与恢复

- Draft PR23: https://github.com/JadeeJacson/cqb-villa-breach/pull/23 。分支 `feat/villa-round1-closeout-20261016`，base `feat/villa-exterior-finish-stage1-20261016`（PR22）。未经授权不合并。
- 上游准确提交 `a38634262cf55edafc46b1b5f7b36e5334a689b8`；首个本轮工具检查点 `aa63d88c80b003413e7cb81ef8f77a10fc528764`。恢复应取PR23最新HEAD，不退回旧PR22覆盖本轮工作。包含本文的提交由远端PR显示，以免自引用SHA。
- 接手时核实PR19/20/21/22均open、Draft、未合并；仍为依赖链19→20→21→22。
- **GitHub连接有权限**。本地Git无认证不代表连接不可用；已经用连接返回的授权下载URL恢复，不需要用户ZIP。禁止将短时URL或令牌提交。
- `recovered-files-sha256.json`记录531个已枚举文件下载成功，**不是全仓库完整性证明**。本地为逐文件恢复目录，无Git历史。已恢复本次测试引用的场景/脚本/字体/环境资源；三份环境manifest共57个原glTF指纹匹配。未全面枚举的角色资源、美术源文件等仍须补全；不擅改正式入口。
- 原 `scenes/main.tscn`已恢复，引用原 `scripts/main.gd`，保持原状。
- Linux x86_64，官方 Godot `4.7.2.stable.official.ed1daf0bf`。工程 `/data/cqb-villa-breach`；引擎 `/data/engine/Godot_v4.7.2-stable_linux.x86_64`。Xvfb :99，Mesa24.2.6 llvmpipe LLVM15，无目标Windows GPU。

## 本轮重新执行的结果（不是复制历史成绩）

| 检查 | 本轮结果 | 原始证据 |
|---|---|---|
| 外部规格Python基线 | 初次4通过/2缺文件错误，恢复原garden.gltf后6/0 | baseline-python.log / baseline-python-green.log |
| 新矩阵工具单测 | 12/0 | matrix-tests.log |
| Godot导入 | 前3次恢复依赖错误；第4次退出0，无SCRIPT ERROR/ERROR/WARNING | import-first/second/third/fourth.log；早期import-partial-red.log |
| 原外部家具/碰撞/路线引擎套件 | 507检查/0失败，92次生产Player连续通行；退出0 | engine-furniture-second.log |
| 原预览套件 | 11检查/0失败，退出0 | engine-preview.log |
| 原正式入口启动smoke | headless运行120帧退出0，无错误；**不是任务完成或战斗验收** | formal-entry-smoke.log |
| 实际庭院四视角摄影 | 4张960×540原图，正常夜景ambient0.32、无检查手电、未裁剪楼层；退出0 | capture-courtyard.log / screenshots/index.json |
| 矩阵验收门槛 | **未通过**：92passed /4blocked /384not_checked，预期退出1 | inspection-matrix.csv / matrix-gate.log |

原家具测试第一次因恢复副本缺测试继承链无法加载，运行终止后保留 `engine-furniture-first.log`；补齐原始测试，未改变断言，再取得绿色结果。507/92只覆盖原套件定义，**不等于活跃AI、声音、站蹲全检或整栋视觉通过**。本次通过日志未出现ObjectDB退出警告，不代表历史根因已修复。

## 检查矩阵与四视角观察

UTF-8 CSV，17列480条：37区域×4视角=148、30门×两侧×4=240、46路线×双向=92。来源指纹见 `inspection-matrix.sources.json`。工具按真实living→service→full→B1合成与anchor patch生成，不用旧蓝图替代实际平台。

92条路线已逐条与 `[EXTERIOR-WALK] route.direction` 原始通过日志匹配，标记仅限headless物理/导航范围。门态变化、站蹲动作、AI实战未据此签收。其余384项未检查。

庭院stand/crouch/close/reverse四张已逐张查看，但仅是局部诊断视图，4项仍blocked。摄影视角不等于实际Player碰撞验证；站姿1.62m、蹲姿0.98m取生产Player常量。没有将截图数充当完整区域验收。

- R1-VIS-001（已观察，根因未定）：Compatibility站/蹲/反向图可见靠窗墙面条带。追加同机同镜头Vulkan Forward+单帧原图后，窗侧墙面仍可见条带，地面也有细密图案/阴影伪影；不能再说只在Compatibility出现。当前两个后端均为llvmpipe软件渲染，尚未隔离光源/材质/驱动原因，不能盲调参数或宣称修复；需目标GPU复现。
- 近景能看到长椅木条/金属支撑与花箱边缘；尚不足以签收全部背面、底面、门窗收口或材质尺度。没有确认新阻断缺陷，也没有宣称该区域无缺陷。
- 全部图片保持整栋场景，仅环境摄影无AI/HUD；SSAO和glow按原摄影脚本关闭，shadow atlas2048、FOV75，详见index与摄影源码。不是目标画质或性能证据。

### 原图保存与校验

GitHub连接此工具只接受文本文件，故将**未经缩放/后处理的PNG字节**无损保存为 `screenshots/*.png.base64`，各原图SHA256/大小见 `screenshots/index.json`。它们不是PNG伪装扩展名；先恢复后看原图：

```bash
python3 docs/qa/villa-round1/screenshots/restore_png.py
```

恢复脚本先校验SHA256再输出PNG，已本地执行并验证5张。不要把运行生成的PNG、`.godot`、`.import`或CSV翻译缓存当作生产更改提交；目录`.gdignore`阻止Godot把检查CSV误导入翻译。

## 实际命令

```bash
python3 -m unittest discover -s tests/villa_exterior -p 'test_*.py' -v
python3 -m unittest discover -s tests/villa_round1 -p 'test_*.py' -v
# Godot变量G指向上述4.7.2引擎；运行目录为工程根
G=/data/engine/Godot_v4.7.2-stable_linux.x86_64
"$G" --headless --editor --path . --import
# 导入退出0也须检查日志中的SCRIPT ERROR / ERROR，不能仅看退出码。
timeout 180 "$G" --headless --fixed-fps 60 --max-fps 120 --path . res://tests/villa_exterior/verify_exterior_furniture.tscn
# 原预览验证场景
"$G" --headless --path . res://tests/villa_exterior/verify_exterior_preview.tscn
timeout 45 "$G" --headless --path . --quit-after 120
DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg LP_NUM_THREADS=2 ROUND1_ART_OUTPUT=/data/qa-round1/courtyard timeout 180 "$G" --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 960x540 res://scenes/dev/capture_villa_round1.tscn
python3 tools/villa_m1/inspection_matrix.py check # 当前预期退出1，不能说验收通过
```

`seed`只在首次建新表执行，禁止覆盖已有检查记录。工具拒绝更改覆盖身份、来源指纹漂移、无证据标通过。即使将来全表填满，仍需人工证据复核和本计划其他门槛。

## 接续工作与未验证

从PR23最新HEAD恢复，先补齐全仓库/资源枚举，读取既有外部、二层RESUME及规格。继续B1/一层/二层/全部既有室外平台实际站蹲近看反向巡检；补充家具、窗、楼梯对象级索引。按实测缺陷修复模型、材质、灯光并回归门扫掠与原路线；不要为了制造“修复”修改未复现问题。

整栋Forward+视觉、目标Windows性能、整栋细部视觉、完整活跃AI任务、声音/动态门态导航、3次完整任务循环仍未验证。当前只能交进行中的检查点，不能称首轮候选版或整栋完成。不删内容、不缩小家具、不放宽碰撞、不降低断言、不自动合并。

## 追加：软件Forward+实际探测

安装vulkan-loader及mesa-vulkan-drivers后，Vulkan1.3.289 / Forward+ / llvmpipe实际启动，正常夜景同镜头庭院站姿960×540截图保存成功、退出0。**不是物理GPU性能证据，也不是整栋Forward+验收。** 原图为screenshots/courtyard-stand-forward-plus.png.base64；与另外4张一起通过restore_png.py还原并校验。R1-VIS-001仍保留，矩阵不改通过。

首次命令误用`gl_forward_plus`被Godot拒绝，保留forward-plus-probe-cli-red.log；改为正确`forward_plus`后成功，见forward-plus-probe.log。参数错误不记为产品失败。

```bash
DISPLAY=:99 XDG_RUNTIME_DIR=/data/xdg LP_NUM_THREADS=2 VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.x86_64.json ROUND1_ART_OUTPUT=/data/qa-round1/forward-plus ROUND1_ART_VIEWS=courtyard-stand timeout 180 "$G" --path . --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy --resolution 960x540 res://scenes/dev/capture_villa_round1.tscn
```

## 续执行：庭院局部阴影修复与29张原图

生产代码提交af8eb54191cf97c3302b0702aef5780f92f6177f，仅庭院壁灯shadow_bias .03→.14；保留阴影与其他灯、几何、碰撞和正式入口。后续HEAD可能包含证据文档更新，以PR23最新HEAD为准。R1-VIS-001部分改善、未关闭：Forward+大面积地面/墙面伪影改善，椅下颗粒仍在；Compatibility条带仍在。未强推.4/.8控制参数，不声称双后端修复。

当前新环境实际复测：原规格6/0，原家具507/0+92生产通行，原预览11/0，新阴影结构22/0（修改前22检查1失败）；原断言没有改。ObjectDB警告复现，verbose指向音频Stream/Playback；只定位类别，未根因修复。

双后端原尺寸庭院8张+跨B1/一层/二层/露台8张+13张控制实验共29张已实际生成、逐张看过。主卧仅床角、酒窖未见酒架，必须补镜头，不据此签收区域。矩阵仍92passed/4blocked/384not_checked，首轮未完成。

详见continuation/REVIEW.md、COMMANDS.md、image-index.json、完整红绿日志和bundle-index.json。原PNG与585文件局部运行加速快照封存在Notion附件（不是全仓库clone，不含引擎/缓存/授权凭据）：https://app.notion.com/p/b936db416da046bab379fd240221d6c6 。先核对GitHub最新HEAD，运行continuation/verify_bundle.py校验附件SHA256、585文件与29原图，再重新导入。关键640×360同镜头对照在continuation/*.png.base64，其他原图在附件。不能用快照覆盖更新，不能将软件后端当目标Windows GPU。

# 首批：北侧二层卧室（独立预览，Draft）

## 基线、设计与边界

- 本批从 PR #3 最新 HEAD `8084d8e6596fd15f93524d29eb1a5b8cf2bcfea6` 分出 `feat/villa-rooms-batch1-20261015`。交付前再次远端核对，PR #3 HEAD 未变。不是从旧检查点 b3bad42f 或 main 分出。
- 沙箱最初无仓库、Godot、Blender 或旧备份。通过 GitHub MCP 逐文件取回所需文本，按返回 Git blob SHA1 校验；原始下载 URL 的 29 次 404 失败保留于 logs/reference-recovery.json。**这是部分文本快照，不是完整 clone、不是恢复旧二进制或 Git 历史。**
- 已先读 villa-runtime-current、villa-service-runtime、villa-light-isolation，以及当前六灯审计、起居翼规格与生成器。旧蓝图 2F=3.2 与新起居翼 2F=3.4 不一致，未照旧蓝图猜位置。用户明确选择“采用北侧新卧室方案：Y=3.4，轴线6×5.6m，按拟定门位开始独立制作”。本房是**获批新设计**，不是声称旧平面图本来就有它。
- 轴线 X[0,6]，Z[-10.6,-5]，地面 Y=3.4，净顶 Y=6.5；22cm 墙后净内边 X[.11,5.89]、Z[-10.49,-5.11]。
- 南门铰链 (4.6,3.4,-5)，门洞 X[4.6,5.8]、净高2.2m；生产 Door 门板宽1.2m、高2.162m、离地.018m。预期邻接起居翼 UpperGallery，但该公共 UpperNorth 目前仍为实墙。
- 本批**没有**在公共墙开洞、接公共楼板、改公共导航、主入口、菜单或任务链。预览中 Z[-5,-2.8] 的小平台只是可移除的 preview staging，不声称它是已接好的公共走廊。平台不是房间最终家具。

## 独占文件与交付资产

| 位置 | 内容 |
| --- | --- |
| tools/art/villa_rooms/ | 本批生成器、精确源恢复工具；不改旧 living/service 生成器 |
| art_sources/villa_rooms/batch1/ | .gdignore、原始可编辑源无损分片、SHA256、贴图来源；恢复后生成真实 .blend |
| assets/environment/villa_rooms/batch1/ | 11个几何 glTF + 5个PBR目录 glTF + manifest，全部嵌入 buffer/image |
| data/levels/villa_rooms/batch1.json | 获批坐标、门、碰撞、灯、锚点和本房材质绑定 |
| scripts/world/villa_rooms/ | 独立 builder/preview，不修改公共实现 |
| scenes/dev/villa_rooms/north_bedroom.tscn | 手工预览入口 |
| tests/villa_rooms/ | 静态、源检查、真实通行、原生截图、仅QA隔离接收面 |
| docs/qa/villa-rooms-batch1/ | 本批新日志、结果、逐图观察、原图无损证据分片 |

房内有床架/床脚、布艺床头、带软褶被面、枕头/滚边/床旗，两只抽屉床头柜和石面，四门衣柜和把手，南墙写字桌与收进桌侧的软包凳，笔记本/笔/杯/书，原创抽象浮雕，带包边地毯，真实窗框/玻璃/分片褶帘，两只床头灯与有开口灯罩/扩散面的吊灯，生产铰链门对应的胡桃木门叶/合页/双侧把手。不是占位盒或诊断面充当家具。

原 glTF 共27,582三角（含材质目录平面），126个可编辑源网格；运行使用合并细节网格和 **19个静态Box碰撞 + 1个平台Box + 生产门Box**，无家具逐三角碰撞。规范源见 manifest 和 audit 日志，不套用旧房间通过数字。

### 编辑源、材质与防重置

- Blender **4.5.3 LTS**, build `67807e1800cc`；内置 glTF exporter **4.5.48**。Godot **4.7.2.stable.official.ed1daf0bf**。
- 新 `.blend` SHA256 `8d8e613dfadacdf99ab29021e5484d3459f900820a8f5b5cace57805973ac0a7`，1,569,172 bytes。重新打开后129对象/126网格/15张FILE图像，**15/15 packed，未打包0**，保留可编辑褶皱和分件。
- GitHub MCP 当前只支持文本写入，因此原始二进制**无损Base64分片**存放 source_chunks，不冒充 .blend 文件本身。运行 `python tools/art/villa_rooms/restore_sources.py` 恢复逐字相同的原始 `.blend`；校验字节数及SHA256，拒绝覆盖不同源。分片往返已实测。`.gdignore` 防止 authoring 源被 Godot 再导入。
- 原始贴图为 Poly Haven CC0：wood_floor、fine_grained_wood、rough_linen、marble_01、plastered_wall_03；沿用仓库 prepare_villa_textures.py 的处理方式，但在工程外独立执行，**未覆盖共享贴图清单**。准备记录及15张处理图SHA256见 texture_provenance.json。颜色1K，normal/ORM 512；法线/粗糙度/金属度是真实贴图绑定，不只平均色。
- 15张处理图同时打包进可编辑源，并嵌入五个运行材质目录。无需依赖沙箱缓存才能查看模型或运行房间；重新生成才需要处理缓存。
- 本批没有导出或覆盖任何旧起居翼/服务翼发布资产，也没有把它们的重建候选称作旧源或等价导出。

## 实际验收结果

原生命令/日志路径/退出码见 `runs.json`、`logs/`。下列都是本批新跑，不借用其他 agent 计数。

| 验收 | 本批结果 | 范围与限制 |
| --- | --- | --- |
| 静态资产 | exit0，16资源的hash、内嵌buffer/image、有限数、UV/单位法线/索引、门/壳体碰撞规格一致 | 不等于实机通行 |
| 重新打开 Blender | exit0，15/15图打包，126可编辑网格 | 新源，不认证旧源导出等价 |
| 最终 Balanced | **30 passed / 0 failed / exit0** | 真实门/交互/手电，Player及Buddy八条定向实际通行 |
| 最终 Low | **30 passed / 0 failed / exit0** | 同上；本房Low保留三盏灯的遮挡，关闭本房SSAO/glow |
| 原生完整家具截图 round3 | 6张960×540，exit0，逐张原图查看 | Forward+ / Vulkan / **llvmpipe软件渲染**，不是硬件性能或人工全游戏 |
| 实墙隔离 round3 | 三灯均通过，12张640×360，exit0 | 三个具名实墙/接收面的有限隔离，不是全楼无串光 |

真实通行：landing↔inside、inside↔bedfoot、inside↔window、bedfoot↔wardrobe，每方向分别由生产 Player 和 Buddy 走。Player 用生产输入动作/移动/碰撞；Buddy夹具只覆写目标选择，保留生产 `_physics_process`、`_move_nav`、避让、重力、门推开与原胶囊/1米到达距离。**不是只查导航路径，也不是完整小队命令树认证。** 起终点摆位属于测试准备，途中没有传送、胶囊缩放或换移动算法。门路线额外要求整颗胶囊过墙；最大单物理帧位移约0.06412m，自救事件0。完整结果和每条路线终点均在最终两份日志。

历史退出警告（原证据保留）：本节所称“最终”是初次提交的 round3/30项版本，Balanced 曾有 **11 ObjectDB instances leaked** WARNING。后续收尾诊断定位到 AudioStreamWAV / AudioStreamPlaybackWAV；只在独占 QA 加入生产停音 API 和单调时钟真实等待，六次新跑 Balanced/Low 各三次 **31/0、exit0，verbose 无 ERROR/WARNING、泄漏或 orphan 记录**。这是夹具退出流程修正，不是生产 AudioManager 修复或全游戏音频认证。具体见 [CLOSEOUT.md](CLOSEOUT.md) 与 closure/；旧失败日志不替换。

### 灯光隔离的具体含义

仅在 `light_isolation.tscn` 动态创建标明 DIAGNOSTIC 的接收板，镜头在被照面这一侧；隐藏非shell家具/灯罩/窗帘以隔离建筑墙遮挡，保留真实导入 shell。每灯分别保存关灯、实墙Balanced、实墙Low、只移除指定实墙四帧。该测试**不**认证完整灯罩自遮挡或家具间接光；完整灯具见六张家具截图。

- Pendant / RoomEast：移墙增量亮度 .42417。
- BedsideW / RoomWest：移墙增量 .23514。
- BedsideE / RoomNorthB：移墙增量 .57449。
- 三者关灯与完整墙中心测区亮度均0；不是凭黑图下结论，只有移墙正例有效才允许判通过。
- 三组关灯/完整墙图共9张逐像素完全一致；查看其一原图，并逐一查看三个不同移墙原图，映射/hash在 pixel_equality.json。12图均保留，无替换失败帧。
- 只对这三盏新灯保留阴影；不触碰旧八灯allowlist或给未知全楼灯统一开阴影。本房光源半径从.055改为0以消除本批看到的PCSS颗粒，只改独占 builder，未改全局质量策略。

### 完整家具原图观察（round3逐张）

1. 01 Balanced：床/衣柜/床头柜/灯/窗帘/地毯完整可辨，床侧通道已打开。旧软阴影噪点消失；点光源硬遮光边界仍明显。
2. 02 Low：同机位家具不消失、墙仍遮光；吊灯壳体变暗且失去glow，属于当前Low美术限制，不包装成最终灯具表现。
3. 03 南墙/门/写字区：桌、凳、完整桌脚、门叶/把手可见；凳已收进桌侧，门区未被家具占用。门外是未装修的预览平台，不是完整公共走廊。
4. 04 反向窗/灯：两个床头灯、吊灯罩、窗轨、帘褶与床可辨；窗外没有制作真实景观，玻璃反光较简化。
5. 05 关灯：扩散面自发光同步熄灭；低强度冷环境仍可见，不称“全黑”或间接光准确。
6. 06 实际生产手电：房灯关闭后真实Spot照亮床/窗帘，衣柜侧保持暗；仍显示原生产武器视图叠层，**不代表人物或武器已验收**。

所有原图含早期失败/旧软阴影轮次均放在 evidence 分片中；运行 `python tests/villa_rooms/restore_evidence.py` 校验并恢复PNG。最终原图不做重绘/补光/去噪后处理。

## 失败轮次（原样保留）

- import round1 虽exit0却有 GameManager 缺失编译错误，不算通过；补回原始依赖后重新导入。
- verify round1：`--script` 入口在autoload编译前解析脚本，缺单例/后续Nil，timeout exit124。改为正式tscn夹具入口，没有伪造单例。
- verify round2：21/6、exit1。Buddy过早停在门内但胶囊未全过墙；窗前桌凳/床头柜挤住动线。
- verify round3：17/10、exit1。独立RID map与生产agent的world高度偏移不一致，且家具布局仍未给出足够间隙。没有改生产agent默认值；改成独立预览世界一致的栅格、去掉重复壳体碰撞，并把整个写字组移到南墙。
- verify round4：27/0 exit0；round5补上生产交互和手电成为30/0 exit0；最终点阴影版本再跑Balanced/Low各30/0。
- shots round1：1280×720的软件渲染超120s，exit124，仅保存1张，不能说六图完成。round2 六张exit0，逐图发现软阴影颗粒；round3改为本房点阴影，六张exit0。
- isolation round1：三灯正例不足，exit1，不允许黑图判通过；round2只移除灯罩，东床头灯仍被窗帘挡住，exit1；round3明确改成shell-only隔离，三个移墙正例才全有效，exit0。未降亮度阈值来“修绿”。

## 复现

在完整依赖基线的仓库中：

```bash
python tools/art/villa_rooms/restore_sources.py
python tests/villa_rooms/audit_assets.py
blender --background art_sources/villa_rooms/batch1/north_bedroom.generated.blend --python tests/villa_rooms/audit_source.py -- /tmp/bedroom-source-audit.json
godot --headless --editor --import
godot --path . scenes/dev/villa_rooms/north_bedroom.tscn
godot --headless --path . --fixed-fps 60 tests/villa_rooms/verify_batch1.tscn
godot --headless --path . --fixed-fps 60 tests/villa_rooms/verify_batch1.tscn -- --low
```

本机未恢复菜单/字体二进制，因此实际使用 `python tests/villa_rooms/prepare_fixture.py /data/bedroom-fixture` 创建工程外最小QA副本，复制已校验的生产玩法脚本原字节，**只在夹具project配置省略Achievements/UI autoload及缺失icon/main入口**。没有给生产文件打桩。真实运行路径/版本见runs.json；不可把夹具导入exit0称作完整工程导入通过。

```bash
xvfb-run -a godot --path /data/bedroom-fixture --audio-driver Dummy --resolution 960x540 tests/villa_rooms/shot_batch1.tscn -- --output=/tmp/bedroom-shots
xvfb-run -a godot --path /data/bedroom-fixture --audio-driver Dummy --resolution 640x360 tests/villa_rooms/light_isolation.tscn -- --output=/tmp/bedroom-isolation
```

预览F6只切本房后处理，F7只切本房灯；生产交互/手电/小队输入没有改绑定。Esc只放开鼠标，**未恢复或认证游戏菜单**。完整仓库复现尚待人类在生产工程确认，以上不能宣称已在完整工程执行。

## 后续公共集成的最小接口（本批未实施）

1. 场景agent协调 UpperNorth 的门洞 X[4.6,5.8]、Y[3.4,5.6]；不得把本批南墙与旧整墙重叠装入。
2. 决定保留哪一方的边界墙/楼板/天花；本批完整壳体仅用于独立预览，不可直接双份拼接。
3. 独立模型 `RoomModels`、简化碰撞表、Door.create 的门位及门板模型可复用；材质对象本批局部实例，命名虽沿用VL_但不改共享资源。
4. 公共导航需由场景agent纳入自己的区域/网格重新烘焙，并重跑完整Player/Buddy路线。**当前builder只供独立世界，会配置该世界nav栅格，不可直接实例化到已有公共世界。** 同理WorldEnvironment和preview平台不可随房间复制进公共场景。
5. 三盏新灯的局部质量行为及隔离证据供公共策略评审，不擅自加入共享allowlist。菜单、任务链及房间图登记另外协调。

未验收：公共接缝/楼层连接/全楼照明，完整小队AI命令树，敌人战斗布点，主菜单/任务/恢复链，全游戏回归、Windows、4060或任何硬件FPS/显存、发行包、最终家具/灯罩美术。当前先交Draft，不开第二房间掩盖这些待办。

## 收尾状态

初次提交的资产/模型/画面未在收尾中重做，也没有把旧图称作新拍。收尾只更新独占QA生命周期、重复运行器、实际预览输入测试和交接记录。当前结论及最终命令以 [CLOSEOUT.md](CLOSEOUT.md) 为准；公共集成、美术限制及完整游戏/硬件未验收范围继续保留。

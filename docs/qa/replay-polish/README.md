# 回放打磨 P08：时钟精度与长局边界

- 基线：唯一PR56，`25b1a24`；先保存真实旧源码，再写在原版上会红的专项。旧recorder原样保留供之后A/B基准，不拿重写的伪实现当baseline。
- 发现：逐帧round(delta*speed)丢失/多算小数，0.25/0.3/0.5/1.25倍率下1000个1μs与一个1000μs不一致；暂停/seek/变速状态也受影响。固定点余数按1ppm倍率累积，未降低采样率。
- 发现：bounds返回Vector2i是32位，约35.8分钟后会话微秒边界溢出。改为包含start_us/end_us的64位int字典，三处lab调用已迁移，文件schema未改。
- 修复前原生专项39检查/17失败/exit1/0引擎错误；修复后39/0/exit0/0引擎错误。涵盖7种倍率的分割一致性、事件只跨过一次、暂停/seek/变速余数语义与1小时偏移。
- 关联回归：核心10153/0、precision39/0、实际场景39/0、原生软件图形41/0。图形有一个V-Sync warning；源码指纹及退出码见precision-associated-summary.json，前后原始日志均保留。
- 本轮第一次--render预检发现重置后xvfb-run已不在系统；该次runner明确拒绝、未出summary，不算通过。重新经Amazon官方包仓确认并安装Xvfb/libXcursor后跑了上述关联图形验证；不是用headless冒充画面。
- 本片尚未优化Recorder、未改UI外观、未接生产人物/死亡/AI；完整主游戏compile/verify/ops/UI/buddy和Windows4060未跑。独立切片可正常revert，其他已通过基线不为接手全量重跑。

复现：`python tests/replay/run_isolated.py --godot /path/to/4.7.2 --output /outside/source/fresh --render`。修复前反例可用真实25b1a24的Player及原.x调用恢复，不降低检查数或容差。所有后续继续PR56。


## P09 采样热路径优化（不牺牲数据/校验）

- 原先每帧扫描整个已保留帧数组查清理锚点；现在按真实下一关键帧到期时间排清理，仅在确有锚点可替换时扫描/切片。begin重置调度，文件中保留的帧/事件不变。
- 身份校验从GDScript逐字符Variant比较改为一次编译的native PCRE，使用\A与\z真首尾锚点，仍严格ASCII集合/1..64长度/类型。没跳过验证、没降低30Hz、没删actor/payload/事件或放宽误差。
- 289项独立契约覆盖1..255码点、类型/长短/换行/Unicode和连续三次录制生命周期含1/2小时偏移。核心10153/0、precision39/0、契约289/0、场景39/0、原生图形41/0；0引擎错误，图形原有一个V-Sync警告。工具单测59通过。
- 首次契约显示290/0但String.chr(0)本身产生Unicode parsing error，因此判为失败，保留capture-contract-initial-unicode-error.log，不算绿。非法NUL构造不再伪装合法String：删除该错误夹具项，空串/null另有覆盖；最终明确是289，不沿用290。外部门禁新增Unicode parsing error检测，Python负例验证会拒绝该类日志。

### 同机配对原生基准（真实旧实现，不是模拟baseline）

源baseline为25b1a24的原始Format/Recorder；5组AB/BA交替、10个全新Godot进程，每种case先热身600次、再测1800次。每variant/case共9000次，全部36000个测量样本和所有运行均保留，没有删峰值/失败。只计record_frame调用，不含30actor状态构造、真实骨架采集、渲染或写盘；pose_2k是每actor2KiB合成opaque bytes，不是生产骨骼。云端共享CPU调度未受控。

| case | variant | calls | median μs | P95 μs | P99 μs | max μs |
| --- | --- | --- | --- | --- | --- | --- |
| compact | after | 9000 | 172 | 195 | 471 | 1534 |
| compact | before | 9000 | 241 | 276 | 554 | 8486 |
| pose_2k | after | 9000 | 178 | 201 | 298 | 1757 |
| pose_2k | before | 9000 | 244 | 276 | 334 | 4127 |


两个case的最后整份snapshot逐字节SHA256在全部10次运行完全一致；独立CSV/排序路径复核了pandas的数量、均值、中位、P95、P99与峰值。五组的单独结果另存per-run，不只报一轮最好成绩。每个原CSV均跑数据profile：0重复、0缺失；variant/repeat为每文件常量是实验标签，复合键variant+repeat+case+sample全局唯一。峰值依旧超过300μs，因此没有签每帧0.3ms或Windows4060性能通过。

证据：capture-benchmark-evidence.json（含真实源SHA256、逐文件指纹与完整运行结果）、summary/per-run CSV。原始10次CSV/engine.log/capture.json和manifest以capture-raw.tar.gz.base64保存，SHA见同名sha256文件；这是明确的编码文本，不冒称直接二进制。还原到源码外后可复核全部样本，不需要相信摘要。

```bash
# 完整Git检出中，从真实旧commit恢复基准到工程外
mkdir -p /outside/baseline
git archive 25b1a24 scripts/replay | tar -x -C /outside/baseline
python tests/replay/run_capture_benchmark.py --godot /path/to/4.7.2 --before /outside/baseline/scripts/replay --output /outside/fresh-raw --repeats 5
# 只分析需要pandas；游戏模块/基准入口不依赖pandas
python tests/replay/analyze_capture_benchmark.py --raw /outside/fresh-raw --output /outside/analysis
```

本片未改文件schema、帧量化、生产入口/AI/存档。优化前代码和全部raw来自真实历史，性能改动可独立正常revert。主游戏/目标机/生产死亡回放仍未验，权限403没有再重试。


## P10 操作与中断恢复收口

- 场景局部键盘：Space播放/暂停、Left/Right真实采样逐帧、Home重启、Ctrl/Meta+S保存、Ctrl/Meta+O读取；忽略按键echo，先于GUI消费已处理事件。按钮仍可正常鼠标操作，不改全局InputMap。尤其Save聚焦时按Space不能误触保存。
- 真实Viewport键盘分发专项：使用真实P08实验室作基线，10检查/5失败/exit1 → 当前10/0/exit0，均0引擎错误。首次专项fixture的类型推断Parse Error导致外部超时124，前后两份失败日志单列保留；修正为显式float后才取得有效红绿证据，不把超时算通过。
- 新增显式RECOVER INTERRUPTED SAVE：完整验证.tmp后才允许提升；已有有效目标一律拒绝覆盖；损坏原件先移到.corrupt；备份冲突/非法临时文件/目录目标均拒绝且保留现场。提升失败尝试回滚并报告两个返回码；不自动恢复、不删除文件。17项真实文件系统测试全通过；实际按钮恢复、重置、原件保留、临时文件消失与重复拒绝又有5项场景检查。
- 恢复只适用于受信任、单进程目录；不是跨进程加锁协议或掉电耐久性保证。本次未注入操作系统rename失败，失败回滚分支只做代码审阅，不宣称已动态覆盖。恢复格式合法不等于适配器可播放：实验室仍独立拒绝非replay-lab内容。
- 最终同一源码完整原生回归：core10153/0、capture_contract289/0、precision39/0、recovery17/0、shortcuts10/0、lab46/0、真实软件图形48/0；所有退出码0、引擎错误0，图形保留1个V-Sync warning；Python工具59单测通过。final-summary.json包含实际测试源码SHA256，日志不在项目内运行后直接复制留证。
- 960×640原生截图已目检：快捷提示、显式恢复入口与下方时间轴/操作区不重叠，6个胶囊和marker可见。截图是Godot原生Viewport软件渲染，不是概念图。还原：`base64 -d native-lab-polished.png.base64 > native-lab-polished.png && sha256sum -c native-lab-polished.png.sha256`。
- 此次只交付独立回放模块和开发实验室打磨；没有主游戏compile/verify/ops/UI/buddy、真实死亡/骨架接入、Windows/4060或朋友测试。默认游戏入口未改，仍仅PR56，未重试403或新建PR。

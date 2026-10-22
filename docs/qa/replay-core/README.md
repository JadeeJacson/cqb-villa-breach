# H5 回放核心 P06：独立模块完成，未接入主局

## 实现与边界

新增` scripts/replay/`五个无autoload依赖模块：严格格式/量化、8秒死亡回放环形录制、数据播放器、压缩文件存取、纯视觉木偶。录状态结果，不重放输入；不依赖GameState/EventBus/SoundBus/AI/导航/伤害/评分。没有改主入口、生产角色、存档格式，也没有开启默认录制。

支持：30Hz上限（微秒时间戳）；8秒可见窗口＋起点前最近5秒关键帧；位置毫米/四元数16位量化；每个actor的离散payload；有序关键事件、持久效果set/remove；0.25–4倍播放/暂停/seek；位置lerp/旋转最短弧slerp；样本边界精确状态、生成/消失离散处理；seek不重放声音/开火瞬态；持久效果从关键帧重建；压缩文件的版本/长度/哈希与schema门禁、同目录暂存后替换。

这是可调用并经过实际引擎验收的核心，不是完整H5：尚未接生产对象采样、EventBus、死亡冻结/视角按钮、生产骨架15骨/关节适配、动画seek、整局后台写盘/10份保留、自由镜头/楼层剖面。不会拿胶囊木偶当精品人物，也不声称已经能看玩家真实死亡回放。

## 可复现

```bash
python tests/replay/run_isolated.py --godot /path/to/Godot4.7.2 --output /outside/source/fresh-replay
python -m unittest discover -s tests/tools -v
```

runner复制完整真实模块到全新Godot工程，没有替身实现；测试/日志/生成回放/user全部在源码外。原生导入生成UID正常保存入库，无缓存/回放产物入库。所有门禁核对版本、退出码、唯一完成标记、精确覆盖数与引擎错误，不接受半截日志/超时/恒exit0。

## 本轮实测

官方4.7.2.stable.official.ed1daf0bf：最终10153检查/0失败/0引擎错误，exit0。多数检查是60秒、30actor逐样本往返，不代表10153种功能。覆盖120种旋转/位置误差、30对象1800采样、50次固定种子随机拖动与独立完整事件流归约对照、顺播/seek效果一致、暂停/变速/时间边界、瞬态只发一次、生成/消失、深拷贝隔离、持久效果/帧/事件预算及非法输入、文件往返与损坏拒绝、纯视觉木偶。人工构造一个live节点未被修改；不是生产AI/SoundBus完整集成测试。

最终本机指标：mean capture260.27μs、max1854μs；环形留301帧，编码841980B，压缩57542B。它只是云端Linux合成30对象/空骨架payload的录制调用测量（不含调用方采集）；峰值**超过每帧0.3ms目标**，不得签目标机性能通过。不是15分钟整局<10MB实测，也不能线性推算；目标GPU与生产骨架需后验。

工具门禁55单测通过，其中本片新增9个回放结果解析器单测；不是55个整局场景。以前的启动/命中框原生套件本片未改代码，未重新借用它们的历史结果声称新回归。

## 全部尝试，不隐瞒红

1. `attempt1-fixture-parse.log`：夹具静态不可能类型检查导致Parse Error，尚未跑到模块。
2. `attempt2-red.log`：10142/2281失败；2280个精确边界因alpha0仍slerp产生浮点变化，1个文件往返失败；原生ZSTD不支持动态解压并报错。
3. `attempt3-intermediate-green.log`：修边界不插值、改GZIP有界动态解压/解压前校验，10143/0。
4. `attempt4-puppet-green.log`：木偶身份/重复配置/非法输入边界补齐，10148/0。
5. `core.log`和`summary.json`：容量headroom防持久事件把下一关键帧挤爆，10153/0。额外边界是加覆盖，不放宽原精度/容差。

## 接入 API 与纪律

```gdscript
var recorder = preload("res://scripts/replay/replay_recorder.gd").new()
recorder.begin({"commit": "source-sha", "map": "villa", "seed": "123", "difficulty": "normal"})
# 传复制的值，不传Node/Resource/Callable；payload是有自己版本的opaque bytes。
recorder.record_frame(0, [{"id": "player", "position": Vector3.ZERO, "rotation": Quaternion.IDENTITY, "payload": PackedByteArray()}])
recorder.record_event(10000, "blood", "enemy:1", PackedByteArray([1]), "blood:1")
recorder.record_frame(33333, [])
var tape = recorder.snapshot()
var viewer = preload("res://scripts/replay/replay_player.gd").new()
if viewer.load_tape(tape):
    var sample = viewer.seek_us(20000) # transforms/effects/events=[]，不会发游戏事件
    viewer.play()
    sample = viewer.advance_us(10000) # 返回跨过的表现事件，由隔离回放层处理
```

- 时钟使用未暂停的运行时间，单调且一天以内；采样间隔33333μs..1s。中断超过1秒必须begin新录制，不能伪造缺失帧；should_sample只负责频率，record_frame仍完整验参。
- 事件先有初帧，可与帧同时间戳，record调用全局单调；事件之后要完成对应采样才能snapshot。死亡在采样间隙时，适配器需明确flush冻结状态到下一个合法采样时间，不丢最后伤害事件；可增加≤33.334ms末尾保持，未做生产接线。
- ID只能字母数字/_.:-，最长64；元信息只收16个以内短字符串。最多64actor/帧、8192B/actor、65536B全体actor行、60000B持久效果、4096事件、128持久effect；事件2048B；限额失败显式返回false/last_error，调用方必须上报/停录，不静默丢数据。
- seek压在可见8秒范围，保留前置关键帧仅用于恢复，不能误显示更早时段。opaque payload按左样本离散选择，骨架/姿态解码由后续适配器负责；不把未知二进制当可执行脚本。
- 文件显式路径由可信调用者给，64MiB解压上限；SHA256校验raw长度＋压缩bytes后才解压，bytes_to_var不允许对象。校验不是签名/真实性证明；不要把未经审核的敌对文件宣称安全沙箱。现存.tmp保留并拒绝覆写，写盘/rename失败有错，旧成功包不被先清空；没有线程写盘和自动目录管理。

## 回退/下一步

独立新增文件可整片移除；未修改生产入口。下一小片可制作可操作回放实验室/场景UI验证，仍不冒签完整H5；之后完整工程恢复时才做真实生产采样/死亡回放挂接。所有后续仍追加PR56。

## P07 可操作实验室：完成独立场景，未接生产

后续已制作`scenes/labs/replay_core_lab.tscn`、Windows显式启动器和`docs/REPLAY-CORE-LAB.md`。实际UI播放/暂停/逐采样/拖动/变速/保存/读取，非法加载保留当前播放。纯视觉六胶囊＋持久红marker，未伪装正式人物/真实战斗。

最终全新工程统一runner：核心10153/0，headless场景39/0，真实图形41/0；0引擎错误，图形保留1个V-Sync warning。工具门禁58通过，新增回放门禁共12（本片比P06再加3）。源指纹、指标、退出码见`summary-with-lab-final.json`。本次核心均值259.96μs/峰值1854μs、压缩环形57542B；仍不通过每帧0.3ms/目标硬件验收，不把合成数据当生产骨架采样性能。

实际图形工具来自Amazon Linux官方仓库：xorg-x11-server-Xvfb21.1.13-5.amzn2023.0.11，libXcursor1.2.1-7.amzn2023.0.1；Mesa24.2.6/llvmpipe LLVM15.0.7。没有用其他Godot版本、静态网页或AI生成图冒充游戏渲染。

### 原生图像逐张检查

- 早期`replay-lab-render2/native-lab.png`已目检：六个胶囊、4个marker、标题/时间轴/七项操作区可见；控件未出屏，非生产美术验收。
- 最终`native-lab.png`为960×640原生Viewport实拍，已独立目检：PLAY处于鼠标悬停、1x选择、10/12s、6actor/4persistent/0crossed标签正确，无可见文字裁切或按钮重叠；地面边线有软件渲染锯齿，不声称最终美术、抗锯齿或FPS达标。
- 图片通过文本MCP保存为`native-lab.png.base64`，不是直接可显示PNG；SHA见`native-lab.png.sha256`。还原到工程外：

```bash
python -c "import base64,pathlib; pathlib.Path('/outside/source/native-lab.png').write_bytes(base64.b64decode(pathlib.Path('docs/qa/replay-core/native-lab.png.base64').read_bytes()))"
```

### P07失败与差异（均保留）

- 首次实验室夹具Variant推断Parse Error，进程到60秒外部超时exit124；修显式Vector2i后信号版37/0。
- 首次图形启动缺libXcursor，fallback Wayland亦缺依赖并报错/退出泄漏；装官方libXcursor后X11真实渲染39/0（早期检查数，非当前41）。不把环境失败当代码通过。
- 加GUI鼠标测试两次37检查/2失败；诊断发现独立headless项目默认viewport64×64导致按钮坐标在屏外。不是靠重跑冒绿：夹具显式1280×720后37/0，随后另验最小960×640。首两次按钮通过原生Viewport鼠标事件分发，其余控件真实信号；场景显示最小窗口也已显式设定。
- 加固定12字节marker载荷与拒绝异种adapter的2个检查后，最终场景39/0、图形41/0。全部日志命名见本目录，新增检查没删旧反例。

主游戏compile/verify/ops/UI/buddy、真实人物动作、生产SoundBus/AI前后状态、Windows4060/音频/朋友测试依旧未跑；本片只动独立回放目录/入口与测试。回退可移除P07新增lab文件，P06核心仍独立可用；所有成果继续同一PR56。

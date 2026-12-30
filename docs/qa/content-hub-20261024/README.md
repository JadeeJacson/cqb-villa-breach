# 内容入口与文字整理 · 2026-10-24（WIP 边界保留）

基准：main `57e1da8e151ebce6f419cf8a1c9822ead846fa6f`。用户要求整理主线内容、做好观察/实验入口，同时精简无关和过时文字。工作分支 `organize/content-hub-20261024`；先前可恢复检查点 `985d90da` / `232d6d46`。

## 本轮实际改动

- 游戏内 Hub 不再只显示两项 integration：统一45项登记（44个已有场景、1个不可运行占位），提供推荐/武器/人物/地图/表现与回放/历史分类和搜索。推荐搜索跨非历史分类，历史必须主动进入。
- 注册 AR / CS01 / M870 动作、P17、北仓重置、街区、回放核心等；保留旧登记ID和启动器。缺场景、源码专属、Web不支持独立进程等原因明确展示。
- 独立子进程沿用当前渲染器；候选游戏只在启动时设置白名单开关，成功/失败都恢复父进程的既有值、空值与未设置状态。仍保留原有装备/解锁；不自动赠枪，不改默认枪表。
- 北仓任务和真实实体调试场通过专用 SceneTree bootstrap，在真实autoload读档前选中已有独立档 `VillaBreachDepotResetLab`。**保留 production_lab 对共享生涯的拒绝检查**，没有绕过保护。该新入口先限完整源码工程。
- 武器陈列扩为六款：AR/AK/SMG/管式霰弹枪/BR01/CS01；新B/C键真实切换，保留管式供弹无弹匣的反例。陈列适配1280×720、统一暗底与中文操作说明，不再宣称所有FPS都“未接”。
- 主菜单保持默认场景和既有快捷路由：新入口名「内容与实验室」，旧起居翼明确叫旧切片；移除虚构版本尾号，补4匕首按键与简洁装备文字，底部状态避开回放库。模态面板打开时隐藏背景标题/按钮/快捷入口，避免背景点击。
- 修正 UI 审计尺对完全滚出视口文字仍报出屏的错误；原最小反例3项/1失败，新版3项/0失败。不是屏蔽真实可见文字，部分裁剪与完整可见两类反证保持。
- README 278行→55行；功能表174行→67行。旧文逐字归档，不删历史失败日志、实验场景、UID、测试、源资产或仍有引用的旧模块。未做未经依赖分析的批量“清理代码”。

## 本轮实测（不等于全游戏验收）

官方引擎：`4.7.2.stable.official.ed1daf0bf`。Linux Compatibility/Mesa llvmpipe，Audio Dummy。所有完成标记、退出码和引擎错误一起检查。

| 范围 | 本轮结果 | 真实边界 |
| --- | --- | --- |
| 菜单/Hub/搜索/长文案/环境隔离专项 | 最终161项/0失败 | 真实UI、字体、5个autoload；不实例化生产世界 |
| 真子进程 | 真实引擎子进程写回PID及候选flag，成功退出；父进程继续 | 通用握手场，不是AR/CS01/M870整局实玩 |
| 北仓读档顺序 | passed=true；真实GameState读到独立档mission=1，不是共享档mission=3；共享档字节不变 | 验证bootstrap/autoload/目录；没有运行北仓实际战斗场景 |
| 六款模型与陈列 | 56项/0失败；6款真实资产加载、供弹类型、复位、18次视角选择、B/C切换、UI与6张PNG输出 | 真实模型导入；不等于FPS/第三人称/美术终验 |
| 滚动审计最小反例 | 原3/1 → 新3/0，原始日志保留 | 同一测试、不放宽判据 |
| 场景存在性 | 44个场景在基准main的目录或直接文件读取中确认 | 只证明文件存在，不是所有依赖闭包或全部场景启动通过 |
| 实际图形 | 初轮11张UI、最终11张UI、模型两轮各6张；所选原始PNG持久化见下 | 局部截图与人工所选检查，不是Windows/目标GPU性能 |

### 必须讲清的局部工程

`scope.json` 列出真实源码。菜单夹具保留真实 EventBus/SoundBus/AudioManager/GameState/Achievements；Player/Buddy/Enemy/Effects 是外部夹具内未实例化的最小类型壳。它不包含真实主世界和完整实验依赖，因此Hub里相应实验按钮在这些截图中会正确显示缺失，**不拿这种截图冒充完整安装的实验启动验收**。全源码工程中注册的场景存在性另核对。

`tests/content_hub/verify.tscn` 可在完整工程直接运行；`tools/verify_content_hub.py` 则显式重建上述局部夹具，不改项目源码和真实用户档。单独字体冷导入是Godot首次导入时autoload预载TTF顺序的准备步骤，不是忽略导入错误。

### 原失败与警告

- 第1轮缺Effects/Enemy类型依赖，137项中4失败；都保留原日志，不计通过。
- 补齐外部类型壳并修复模态与裁剪后，137/0；新增真实子进程与隔离保护146/0；最终增加已解锁长装备/生涯、成就目录和12条真实提示后160/0；最后补AR搜索不误匹配character内部编号的反例，161/0。
- 冷复现第1次本地缺已核实WeaponData而停止；恢复指纹后第2次因TTF先于autoload导入的6条错误而停止。第3/4/5次改为显式字体冷导入后，菜单与独立档完整收尾。没有用退出0掩盖错误。
- 原生图形驱动不支持切换VSync的warning保留；没有把它藏掉或当GPU验收。Dummy只验证UI/进程，不验声音。
- 模型两轮均56/0；第二轮只统一陈列暗底并用hero视角留图。各原始日志在 `logs/`。

## 未验证 / 没有宣称完成

完整主分支的 compile/ui/verify/ops/buddy 全套、所有44个场景依赖与交互、AR/CS01/M870正式任务全流程、北仓实际战斗、发行包/网页/Windows启动、第三人称掉落、硬件性能、真实键鼠耳机与最终声画没有本轮全量通过结论。已有布娃娃严格落地、综合回归和性能债务不因本轮菜单测试通过而关闭。候选仍WIP，合并不等于验收。

## 重现

```bash
# 日志和临时存档放工程外；工具严格检查版本、退出码、引擎错误与完成标记。
python tools/verify_content_hub.py --godot /path/to/Godot4.7.2 --output /outside/repo/content-qa
# 图形环境；Linux软件渲染可在命令前加 LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a
python tools/verify_content_hub.py --godot /path/to/Godot4.7.2 --output /outside/repo/content-capture --capture
# 完整源码工程导入后：
godot --headless --path . res://tests/content_hub/verify.tscn
godot --headless --path . --script res://tests/content_hub/verify_scroll_clip.gd
godot --path . --rendering-method gl_compatibility res://tests/content_hub/verify_roster.tscn -- --out=/outside/repo/models
```

`native-captures.json` 是所选Godot原始PNG字节的base64文本运输，含sha256，不是HTML伪造界面。恢复到工程外：

```python
import base64, hashlib, json, pathlib
source = pathlib.Path("docs/qa/content-hub-20261024/native-captures.json")
out = pathlib.Path("/tmp/cqb-content-evidence"); out.mkdir(exist_ok=True)
for image in json.loads(source.read_text())["images"]:
    raw = base64.b64decode(image["data"])
    assert hashlib.sha256(raw).hexdigest() == image["sha256"]
    (out / image["name"]).write_bytes(raw)
```

## 回退与保留

只做普通增量提交和普通merge。需要撤回时对本PR实际merge SHA用 `git revert -m 1 <sha>`；不reset/force-push。旧启动器、旧场景、原模块和历史证据始终保留；不删除源分支。回退只影响入口、菜单文案、陈列和UI裁剪尺，不更改任务/存档协议。最终准确SHA以PR与main记录为准。

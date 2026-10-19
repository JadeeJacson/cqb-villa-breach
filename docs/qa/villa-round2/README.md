# 别墅第二轮 · 当前交付状态

**第二轮工程接入与自动化验收已完成，PR25未合并。** 正式整栋入口已接入；最终11套件626检查/0失败，三次真实清剿闭环完成，实际菜单/运行/暂停画面已查看。Windows实机性能/听感/手感为后续M7未测，不冒充已验收。

最新完整结论、复现命令、限制与原始证据：[第二轮验收](full/ACCEPTANCE.md)。最终机器结果：[accepted/summary.json](full/accepted/summary.json)。下文检查点02为历史原文，“WIP/不替换正式入口”等句不再描述当前状态；失败日志不删除、不改绿。

---

# 第二轮检查点 02：运行时、场景流程与实际渲染

## 当前状态

**WIP，第二轮未完成，不合并、不替换正式任务入口。** 第一轮按制作人决定收口，原420张未逐张验收的历史事实保留，不再作为第一轮待办。阴影保持认可现状；已有音频退出修复不重列待修。无新枪械、新地图、额外装修。

基于第一轮收口提交74c525b291b37b254f5b7e659b4bdc1f13199bf5；首个实现提交131d55cdd67d03e416e9845e179eafd363b86822。独立入口：`scenes/dev/villa_round2_runtime.tscn`。

在当前整栋精装别墅中复用既有B1三嫌犯、账本、撤离目标及生产Player/Enemy/Evidence/GameManager。37房间/30门环境真实创建；不叠加旧B1样板家具。出生点使用当前LevelDefinition锚点，核验实际胶囊占用、导航归属、水平误差和既有max_climb垂直契约；没有缩小胶囊、改地板或改变原Builder.bake门槛。

## 实际结果（不是完整任务验收）

| 检查 | 结果 | 证据与限制 |
| --- | --- | --- |
| 最终编辑器导入 | 退出0，无错误/警告 | logs/import-final.log |
| 新运行时 | 64检查/0失败，退出0，无错误/警告 | logs/runtime-ui-font.log；三次构建→120活跃AI帧→释放，不是三次完整任务 |
| 场景流程 | 21检查/0失败，退出0，无错误/警告 | logs/flow-second.log；真实换场景/重试/返回菜单；胜败由合成事件驱动，不冒充玩家完成射击拘捕和撤离 |
| 原verify | 802检查/0失败 | core/verify.log；退出时5个ObjectDB实例警告 |
| 原ops | 230检查/0失败 | core/ops.log；退出时4个ObjectDB实例警告 |
| 原UI | 21检查/0失败 | core/ui.log；无警告 |
| 原Buddy | 72检查/0失败 | core/buddy.log；退出时4个ObjectDB实例警告，不代表已接入新任务 |
| 原核心套件导入 | 退出0，无错误/警告 | core/import.log；完整结果见core/summary.json |
| 实际Forward+图形启动与退出 | 退出0，无错误/警告；两图保存0 | logs/visual-third.log；1280×720，Linux/Xvfb/Vulkan llvmpipe软件渲染，Dummy音频 |

逐张看过本次运行/暂停两张原始图：任务提示中文可读，暂停显示继续/重试/返回主菜单；不作为全图装修、手感、帧率或Windows验收。图形采集显式force_draw，仅检查渲染输出；不是实时性能样本。原始PNG以无损base64留存在visual/，索引包含字节数/SHA256/尺寸，restore.py可原样还原。

核心套件存在上述未归类退出清理警告，因此只报测试检查通过，不报零警告。新增运行时和场景流程退出无此警告。没有证据将它归因为已修复音频问题回归，也未改写历史音频结论。

## 负向与失败记录

- 新运行时包含非法入口、被实体占用的出生点、过早撤离、仅有物证不能胜利；真实动画开关B1和上层代表门；清理后无Player/Enemy残留且任务选择还原。
- runtime-first：新增脚手架局部Vector3推断编译失败，停止进程后修复；不是产品缺陷红绿测试。
- runtime-second/third：错误把碰撞脚点与高0.185m的Recast导航面用3D距离直接比较；修正为出生点适用契约，原bake的5cm3D门槛不动。fourth=30/0，之后56/0、64/0。
- flow-driver-setup-failure：测试驱动在根节点忙时add_child，修为call_deferred；后续21/0。
- visual-display-dependency-failure：环境缺少Xcursor等库，补齐依赖。
- visual-second：本地恢复缺icon.svg且暂停后等重绘超时，退出124，不计通过；恢复原始Git blob并修正测试驱动等待策略后，visual-third退出0。原超时日志保留，旧图不冒充最终图。

## 环境与恢复边界

官方Godot4.7.2.stable.official.ed1daf0bf；安装包SHA256 cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4。Linux软件GPU测试，不替代Windows RTX4060、真实听感或键鼠试玩。

本地是固定103f52fc生产基线逐文件恢复，不是完整git clone。原恢复清单445个路径校验Git blob一致、19个下载失败；后来补回原icon.svg（Git blob da5e95e1d0c4d0ee6fbcb6f06b1f2b1d1fded809），未宣称全仓恢复。不能访问旧Notion快照，未用旧内容覆盖现状。GitHub MCP普通增量提交，不推合成历史、凭据、缓存、引擎、签名链接。

## 复现

```bash
G=/path/to/Godot_v4.7.2-stable_linux.x86_64
"$G" --headless --editor --path . --import
"$G" --headless --path . res://tests/villa_round2/verify_runtime.tscn
"$G" --headless --path . res://tests/villa_round2/verify_flow.tscn
python tests/run_regression.py --godot "$G" --suites verify ops ui buddy --output /tmp/round2-core
# 图形环境已就绪时；不使用--headless
ROUND2_CAPTURE_DIR=/tmp/round2-visual "$G" --path . --audio-driver Dummy --resolution 1280x720 res://tests/villa_round2/capture_smoke.tscn
```

## 第二轮尚未完成的范围

1. 全栋任务布点、搭档接入、跨楼层AI与动态门实际执行；当前仅B1目标接入整栋环境。
2. 非合成事件的完整任务胜败/物证/撤离，三次完整任务循环及相应影响面回归。
3. 正式任务入口替换及可回退提交；堆叠Draft依赖仍不合并。
4. 核心套件退出警告归类；Windows RTX4060、真实键鼠/听感验证。

这些是第二轮工作，不重新打开第一轮已接受的取景与精细逐图复核。

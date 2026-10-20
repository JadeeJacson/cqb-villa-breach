# FPS hands / reload-feel · 恢复点 1

分支 `feat/fps-hands-feel-20261020`，来自 main eaa78ee。当前仅新增拇指专用表面审计、冻结接触子门槛、原版失败报告与 Python 单测；尚未修复握形，尚未完成 F1/F2/F3，不合并。

## 本轮真实执行

- 官方 Godot 4.7.2，发行包 SHA256 已匹配发布 digest；实际版本 `4.7.2.stable.official.ed1daf0bf`。
- 使用 MCP 提供的授权逐文件下载恢复最小工程，不是完整克隆；原版源码/资产未覆盖远端。签名链接不入库。引擎外置，隔离 project.godot 仅本地。
- 最小资产导入退出0、无 ERROR/WARNING。原版 `dump_hand_surface.gd` 导出 hip/mid/ads 实际 CPU 蒙皮。
- 新审计只认命名握把/护木，不认碰到任意武器零件：原版6个左右手×姿态样本均失败（exit1）。右指腹最小间隙36.58mm/中位50.80mm，左13.18mm/23.93mm。
- Python 单测7项通过，涵盖孤立贴点、张开、穿入、空patch、NaN、缺字段反例。不是游戏回归通过。
- Godot llvmpipe 实际渲染20张近景，render exit0；V-Sync驱动warning单列。已查看 ADS右外/内两图，未声称20图全审。

## 复现

```sh
CQB_SURFACE_OUT=/absolute/new-dump CQB_SURFACE_VIEW=res://scripts/fps/ak/fps_ak_reload_view.gd CQB_SURFACE_MODE=ads godot --headless --audio-driver Dummy --path . --script res://tools/fps/dump_hand_surface.gd
python tools/fps/audit_thumb_contact.py /absolute/new-dump docs/qa/fps-hands-feel/thumb-fixture.json /absolute/thumb-report.json
python -m unittest discover -s tests/tools -p test_thumb_contact.py
```

## 恢复后第一步

核对最新分支HEAD，再开发可独立测试的拇指多轴屈曲/对掌求解器；保持其它手指与rest/骨长/缩放不变。指腹patch ID已冻结，但虎口/对掌区域视觉夹具仍待冻结（F1不能宣称完成）。再增加左手持匣样本和取消流程审计，修复后跑原换弹契约与表面审计。F2 ADS袖口原失败继续保留；F3节奏/受力尚未改。

不要为进度把旧数字认作本轮；当前未安装Blender、未跑阶段二/生产全量/Windows。工具与可重建证据要及时远端保存。

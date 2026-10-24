# 商场重置 R0｜离线检查点

2026-10-23；只验证设计数据，不验地图运行。基线 main e482cf62a4b650019571d5e2a146c75b42ee831c。

## 实际执行

```
python3 tools/mall_reset/check_blueprint.py
python3 -m unittest discover -s tests/mall_reset -v
```

- 离线作者数据检查：exit 0；19 rooms / 30 portals；offline_errors=[]。
- unittest：实际执行 12 tests / 0 failures；逐一禁用 portal 的子测试包含全部30个 portal。完整本轮日志见 `offline-tests.log`。
- 正常路径与反例：重复ID、重叠、越界端点、过窄入口、悬空锚点、图断连、错误引用都正确被拒绝；公共入口关闭、中庭通行关闭和单 portal 禁用后仍有主目标图路径。
- 这不是12项游戏功能、真实通行或完整LevelDefinition契约通过。静态检查对合法形状JSON设计，类型错误等可抛异常；不能作为通用格式解析器。
- 仅新增文件；发布前检查尾部空格与语法编译，并生成源文件 SHA256（见 manifest.json）。无完整克隆，**未执行仓库级 git diff --check**，不冒称已执行。

## 未执行

Godot 4.7.2、原生 LevelDefinition.read/parse、compile、UI、verify、ops、buddy、几何生成/导入、真实玩家/AI、截图、射击/交互、任务和RTX4060性能全部未运行/未评估。本机只确认 Python/git；PATH没有 godot/godot4。未据此声称其他目录绝对不存在引擎。

## 范围和回退

仅新增 `docs/MALL-RESET-2026-10-23.md`、此 QA 目录、`data/levels/mall_reset_1f_blueprint.json`、`tools/mall_reset/check_blueprint.py`、`tests/mall_reset/test_blueprint.py`。不改 project.godot、游戏入口、旧地图、存档、角色/武器或来源库。分支 `feat/mall-reset-blueprint-20261023` 保留Draft；普通revert本片提交即可回退。

下一步：设计文档 R1；取得并核验公开建筑平面/剖面，补齐服务空间、拆分后勤长条、核对site生成器实际能力，才制作真实引擎独立连续切片。

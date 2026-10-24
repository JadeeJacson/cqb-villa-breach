# 北仓重置 · main 收尾记录

## 合并范围与授权

2026-10-23，用户明确要求「收尾，然后提交到main」。按 `AGENTS.md` 的用户当场授权例外，以 **WIP／未验收** 交付 PR #77；合并提交号以 GitHub PR 的实际合并记录为准，不预填成功结果。

收尾前核对 main `cbc94084f88716e9aa2484630441e8abf6f18012`、任务分支 `b81348118f6a4a48b4187a58971386639424f610`。原任务 121 个变更文件均为新增；本次仅新增本记录，并在最新 main 的 README、FEATURE-MAP 上插入 WIP 入口说明，保留人物、别墅街区等并行工作和原始换行。使用普通 merge，不重写历史，不强推。

默认 `project.godot`、主菜单地图入口、原北仓 builder、共享 Player/AI/武器和生涯存档格式均未改动。独立场景 `scenes/dev/depot_reset_mission.tscn`，推荐通过 `python tools/depot_reset/launch_mission.py --godot /path/to/Godot` 在隔离副本启动。必须使用 Godot 4.7.2。

## 已有证据与本次未验证项

- R38 官方 Linux Godot 4.7.2 干净副本：import、smoke、mission、flow、player、buddy、combat、space 八阶段通过；详见 `docs/qa/depot-reset/r38/report.json` 与对应日志。结果为此前实际运行，不冒称本次再次运行。
- R40：打包清单校验与冷解压后官方 Linux 引擎导入、默认任务启动通过，见 `docs/qa/depot-reset/package-r40/`。Windows 引擎仅随包提供，未在 Windows 执行。
- 本次未重跑合并后全仓库命名套件 compile/ui/verify/ops/buddy，不将局部新地图测试代称全游戏回归。用户明确授权下采用可回退的新增入口，不切换默认流程。
- GitHub check-runs 读取返回 403（token 无该读取权限）；combined status 没有已上报状态（total_count=0）。不能据此声称 CI 通过或正在执行。若 GitHub 分支保护阻止合并，不绕过保护。
- 最终美术、Windows 实机、RTX 4060 笔记本性能、完整人工盲玩/战斗平衡仍未验收；评级时间是未校准初值。自动夹具退出存在少量已记录 ObjectDB 残留警告。

## 回退与后续

优先停用独立新地图入口即可避开此功能；共享默认地图与生涯无需迁移。需要源码回退时，对 GitHub 实际生成的 #77 merge commit 建立普通 revert PR（选 main 第一父提交），不 reset/强推、不回退无关并行提交。已生成的隔离测试存档不自动写回正式生涯目录。

此前 R38 交付文档中「尚未合入 main」是当时的历史状态；当前是否合并、准确 SHA 以 #77 为准。后续制作优先级为人工战斗与三入口体验校准、精修灯光/道具与掩体识别、Windows/GPU 性能及整仓回归，不能把本次授权合并解释为制作人验收通过。

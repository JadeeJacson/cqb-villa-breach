# 商场重制 R4：打包与交付收尾

最新地图收尾与验收见 [R5](MALL-RESET-R5.md)；本文保留 R4 当时的状态与失败边界。

本轮完成商场代码侧收尾、可复现门禁与原生候选导出配置；不是整款游戏最终发行。操作、任务、回退延续 [R3](MALL-RESET-R3.md)。别墅、角色和枪械生产脚本没有重写，不合并并行 main。

## 实际打包问题与修复

R3 资源存在检查不足以证明完整包能运行。独立 PCK 实测发现死亡配置 JSON 漏包；Godot 转换 `.tres` 后，角色加载器需要的原始动画字节不在包内，导致 `ready_idle` SHA 校验失败。默认别墅也存在原始 glTF 哈希契约。

三个导出预设均包含 `data/**/*.json` 与 `assets/**/*.json`。已有导出插件保留十份持枪动画原始字节以及默认别墅的原始 glTF，同时保留 Godot 正常导入 remap；商场八份 glTF `.source` 原有机制保留。没有删除生产 SHA 检查、伪造动画或用盒子替代角色。

## 可复现命令

官方 Godot **4.7.2.stable.official.ed1daf0bf**：

```sh
python tools/run_mall_reset.py --godot /path/to/Godot4.7.2 --validate --logs /tmp/mall-source
python tools/run_mall_pack_checks.py --godot /path/to/Godot4.7.2 --logs /tmp/mall-pack
```

商场源码八套门禁要求零引擎错误、零警告。测试退出改用已有 `AudioManager.request_quit` 等待原生音频引用清理，不忽略 ObjectDB 警告。

完整包 runner 顺序执行导入、实际 PCK 导出、空目录完整性、空目录生产流程。每阶段 180 秒墙钟上限；非零退出、错误/警告、缺完成标记均失败。配置/存档写入独立临时目录，不能借源码目录回退掩盖漏包。

## 测试范围

- 商场源码八套：582 条，包括实际玩家/同伴楼梯、全部商店后门胶囊净空、门/命中盒、生产入口、暂停冻结、上铐撤离和独立记录。
- PCK 字节检查：九份商场来源哈希、三份地图数据、十份持枪动画原始 SHA 与 Animation 资源、死亡配置。
- PCK 生产流程：36 条，标准双人/十二名嫌犯，全部十三个 AI 原生皮肤与 movement_ready；真实 main 入口；暂停/楼层图/HUD；一次实际伤害死亡和物理死亡演出；未上铐阻断撤离；两份证物/上铐/出口/真实结算；同种子重试；无隐藏交火的菜单回退；未修改的默认别墅完整构建与真实菜单可见。

完整包测试只用一次 `Enemy.take_damage` 检查死亡，其余嫌犯程序设投降后实际 `Enemy.arrest`；使用实际证物 `take`。出口位置程序驱动，**不是人类手动交火通关，也不是十二次击杀测试**。

最终日志、manifest、源码 SHA 见 [R4 验收](qa/mall-reset/r4/README.md)。源码快照按 PR 固定提交恢复缺少的已有资源并核验 Git blob SHA，不是全仓库 fresh clone。

## 原生候选导出

新增 Linux x86_64 和 Windows x86_64 预设，内嵌 PCK。安装同版本官方模板后：

```sh
Godot4.7.2 --headless --path /path/to/project --export-release Linux /absolute/VillaBreach.x86_64
Godot4.7.2 --headless --path /path/to/project --export-release Windows /absolute/VillaBreach.exe
```

**生成候选文件不等于成品运行通过。** Windows 未运行。Linux 原生图形检查在中断前的 Xvfb 软件环境中未完成，取得的画面仍黑屏，因此不算图形通过；不能以 PCK 的 36 条冒称 release 可执行文件同样通过。官方 release 模板禁止 `--path` / `--scene` 覆盖，未修改模板绕过。Web 预设只用于 PCK 门禁，不是浏览器成品验收。

## 仍然阻断发布的事项

中断前曾跑全局 compile/UI/ops/buddy，分别 72/24/230/72 条通过；旧 verify 打印五条枪械断言失败及一条士气断言失败后未继续产出完成标记，254.13 秒时人工中止（退出 -15）。**verify 失败、未完成**，不能把缺最终统计的 checks=0 当通过。

用户中断后本地环境恢复至 R3 快照：上述全局测试的原始日志未保留，本文仅记录会话中已经观察的结果，不把它们伪装为本次重跑证据。当前交付重新重建并运行商场与 PCK 门禁，原始日志单独归档。没有修改旧断言换绿灯，尚未证明全局失败与商场有无因果关系。

保持 draft，不自动合并。尚需：旧 verify 与并行 main 合并后集成、Linux 原生图形与 Windows 运行、RTX 4060 Forward+ 帧时/显存/温度、人工完整交火通关、商业级最终美术/灯光/声学。不能把 headless 或软件渲染当作这些签字。

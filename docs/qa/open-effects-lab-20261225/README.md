# Open Effects · 综合效果实验版（WIP）

**仅供源码工程学习与对照；主线角色、命中/AI、正式地图、物理引擎配置、画质设置和存档格式均未修改。** 本 PR 不宣称正式战斗集成或画质验收。

## 运行

1. 在本分支的游戏根目录准备 Godot 4.7.2 stable、Python 3 和 Git。准备脚本只处理公开项目，**不需要 GitHub token 或其他密钥**。
2. 一次准备（Windows PowerShell，按本仓库 AGENTS.md 的引擎路径）：

   ```powershell
   python tools/open_effects_lab/prepare.py --godot "F:\Dev\Projects\game-lab\engines\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"
   ```

   如果 GitHub 连接失败，可加 `--git-proxy http://127.0.0.1:7897`（仅用于临时公开仓克隆，需本机代理已开启）；无需更改游戏设置。也可用 `--source-cache <目录>` 指向已下载且包含所锁定提交的四个 Git 仓库（ragdoll、motion、arms、subway）。脚本检查每一份上游 Git blob 指纹并拒绝 LFS 指针；资产准备、引擎导入、动作库烘焙和冒烟检验全部成功后才发布 `runtime/`（本地忽略、不会入库）。已有 runtime 不覆盖；要重装先关闭实验并将其移至工程外备份。
3. 打开正常游戏，**内容与实验室 → 推荐 → Open Effects · 综合效果实验版**。也可直接在编辑器运行 `scenes/labs/open_effects_lab.tscn`。
4. 不运行准备脚本也可体验基础房间，真实扫描材质及三个独立程序会明确提示尚未准备。不自动下载、不访问用户身份信息。

## 对照项

- 可走动的室内实验室 (WASD / 鼠标；Esc 释放)，并非正式地图。
- F1：基础光照 ↔ SSAO / SSIL / SSR / Glow / 体积雾 / SDFGI + 反射探针。
- F2：普通金属镜面 ↔ V-Sekai 平面反射（实际 SubViewport 镜面，不是静态贴图）。单平面、单眼桌面版；禁用时停止镜面 viewport 更新。未使用上游需要引擎补丁的屏幕空间模式。
- F3：基础纯色 ↔ ambientCG Tiles085 与 Wood062 的 Albedo、NormalGL、Roughness 扫描纹理。
- F4/F5：原生 Jolt/Godot 物理后端的道具刚体、GPU 粒子观察与清空；最多 36 个动态道具。这里只是视觉物理样板，不替代原游戏破坏系统。
- 三个独立实验窗口：Active Ragdoll、ItsAshn Motion Matching 与 GDQuest 手臂动画。前两者使用 CC0 Quaternius 人形模型；手臂仅播放原始模型动画，无武器逻辑或战斗判定。原有 M3、布娃娃、第一人称动作入口均保留。
- Motion Matching 现为这套标准模型的 317 帧 / 6 段 / 31 特征 / 2 标签烘焙结果；这不是生产的 164 骨角色。原角色重定向、武器绑定、同步与全套动作库的质量比较仍未做。

## 来源与许可

| 模块 | 来源（固定提交） | 许可与处理 |
|---|---|---|
| 镜面 | [V-Sekai/godot_planar_reflection](https://github.com/V-Sekai/godot_planar_reflection/tree/acb5c70b9f42958bd007de49013cdc37b8e682de) | MIT，镜面脚本/资源随代码入库并保留 LICENSE；适配桌面单眼及 headless 退出，不注册全局 XR 对象 |
| 布娃娃 | [DanilKhmyrov/godot-active-ragdoll](https://github.com/DanilKhmyrov/godot-active-ragdoll/tree/09c62fdcc74f4706cad5a7a2a6d66fec1e53e99e) | MIT 源码、CC0 人形动画；精确文件按 manifest 获取 |
| 动作匹配 | [ItsAshn/godot-motion-matching](https://github.com/ItsAshn/godot-motion-matching/tree/4caa8cd5a7d3ebedc2605b92b284a16c519a4c7a) | MIT；首次 import 后生成 demo，修正 debug 节点在离树时创建导致的 RID 泄漏；不改匹配核心 |
| 手臂 | [GDQuest FPS Arms](https://github.com/gdquest-demos/godot-4-FPS-arms/tree/c76bc362b488e71c375837226eebdb15f5e4e5b2) | 美术 CC BY-NC-SA 4.0，来源 LICENSE 随本地资产；只在本地学习用，不打包/发布美术 |
| 材质 | [Overgrown Subway](https://github.com/mikatomik/Godot-4-Overgrown-Subway-Demo/tree/b3d0d0f8f13561aa9edc787a9fa0322939784ab6)，[ambientCG Tiles085](https://ambientcg.com/a/Tiles085)、[Wood062](https://ambientcg.com/a/Wood062) | CC0 扫描材质；只选具名 ambientCG 纹理，不拿该场景非商业藤蔓及音频 |

上游运行文件、模型和资源按 `tools/open_effects_lab/sources.json` 记录的提交 SHA 与 blob SHA 下载；未使用不明授权的二进制。保留原仓和本地 README/许可证；实验采用独立子项目，避免全局脚本名称、导入器与生产骨架污染。未把实时网格切割库接到正式破坏逻辑（检索的候选当前分支主要为 OLD_VERSIONS）。

## 验证与边界

- 云端准确版本 Godot 4.7.2.stable.official.ed1daf0bf。
- 私有仓完整 Git HTTPS 克隆未获授权凭证；用 GitHub 已授权连接器读取并在原分支父提交上增量写入。测试采用仓库真实 registry 文件 + 新场景的隔离工程，**未运行全仓 compile/UI 或真实主菜单进场**。
- 首试：上游镜面注册 XR 接口在 headless 退出 abort；改为桌面帧更新后退出正常。上游 Ragdoll git archive 排除了 demo/project.godot；改为按 Git blob 获取。Motion 首次 import 缺生成的主场景，初版 bake 有离树 MeshInstance 的 RID 泄漏；按上述适配后完整 prepare（3 个 import、bake、每个 child 120 帧）通过，无新增引擎 ERROR。
- 隔离场已导入；有扫描材质 18/18、未准备 17/17 检查通过，覆盖真实 registry、画质开关、镜面停止刷新、材质切换、刚体预算、清空。重新从发布后的 runtime 启动三个子项目各 120 帧，均正常退出；手臂 8 条动画加载（含 RESET）。
- **未验证**：实际 Forward+ 画面、镜面视觉正确性、鼠标手感、真实 Windows RTX4060 性能、主工程 autoload 接线与端到端菜单启动。无截图/FPS 或生产验收宣称。需要在本机用上述入口实际体验，按需要挑选成熟方案，再另行做生产角色或地图适配。
- 回退：切回 main 即原版；本分支仅新增实验文件、修改独立注册表及文档，生成的 runtime 可独立备份或清除，不与生产数据共享。

复跑隔离 smoke：`godot --headless --path . res://tests/open_effects_lab/smoke.tscn`；完成标记为 OPEN_EFFECTS_SMOKE，并检查退出码、failures 和引擎错误。

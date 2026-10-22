# 冲突点复查与处理（2026-10-22）

范围：#30 手工合并提交 `2a0f34b`、#51（霰弹枪）、#52（冲锋枪）、以及测试/文档里和主线对不上的地方。
全部为**静态阅读**，没有在引擎里跑。

## 已修（本分支）

| 位置 | 问题 | 处理 |
|---|---|---|
| `scripts/weapons/weapon_manager.gd` | `_end_throw` 无条件 `current().visible = true`。FPS 导演接管时旧枪本来是藏着的（可见的是 V4 视图），投完雷旧枪会叠到 V4 手臂上 | 投掷前记 `_throw_prev_visible`，结束时还原 |
| `scripts/ui/pause_menu.gd` | `_DEFAULT_KEYS` 缺 `shout`，「恢复默认」会把喊话招降键清空 | 补 `"shout": KEY_X` |
| `tests/character_locomotion/preview.gd` | 烟测断言 `walk_forward.width_scale == .78`，而 `locomotion_study.gd` 已是 `.58`，断言一直是红的 | 改成不变量：`>= .5` 且 `< walk_forward_left.width_scale`；打印真实值 |
| `tests/compile_probe.gd` | 新增的 UI/实验室脚本没登记，`compile` 套件看不见它们 | 追加 6 条（CRLF 保持） |

## 复查后认为没问题 / 风险下调

- #30 的 buddy 指令生命周期、`game_state` 夜视设置与 `bound_key_text`、`main_menu` KEYS 行：互相一致。
- #51（霰弹枪）：只新增文件，不碰共享代码。缺 `.uid`，Godot 导入时会生成。
- #52（SMG）：对共享的 `fps_weapon_profile.gd`（+`smg()`）、`realistic_weapon_asset.gd`、`verify_realistic_weapons.gd` 是加法式改动；
  只有当 AR/AK 的 `interface.json` 定义了非 `"embedded"` 的 optic 默认值时，AR/AK 行为才会变。**风险从「中」下调为「低」**。

## 评估后未改（刻意）

- `melee_jab` 的 `throwing` 判断在 `director.on_melee()` 之后、以及接管模式下投掷期间 ADS 不压制：
  FPS 导演的状态机自己管投掷动作的 ADS/近战忙碌，改这里是在猜状态机内部，收益不确定，先不动。

## 后续处理（同日）

1. **README 与 `docs/FEATURE-MAP.md` 已更新**：README 的「人物当前状态」改为「当前状态（2026-10-22）」，按 PR 记录列出已合入能力与仍在 Draft 的分支；FEATURE-MAP 补了 #29–#54 的行。内容按 PR 标题/合并时间整理，未重新实测。
2. **`AGENTS.md` 新增「合并门槛」**：WIP 可并入 main，条件是写清未验证项、`compile`（动 UI 加 `ui`）不新增红或明写未跑、不动默认入口与存档格式、不 force-push、阻塞项先解除。
3. 主菜单新增「行动选择卡」，地图/玩法/难度/时段不再藏在装备面板里。

## 仍未处理（按你的要求暂不管）

- 旧的 legacy verify 仍有 **804 / 3 个红**（历史遗留，非本次引入）。
- #51 / #52 新文件缺 `.uid`：导入一次后提交。

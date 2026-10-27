# 真人语音接入（cqb 语音包 · 27 组 155 条）

更新：2026-10-27。本文件记录「语音包怎么进工程、每句挂在谁身上、怎么调、还差什么」。
原始包说明与逐条台本在 `assets/voice/PACK_README.md`，机器可读清单在 `assets/voice/manifest.json`。

## 这一版做了什么

`assets/voice/` 里 155 条中文男声 mp3 从「躺在工程外的 zip 里」变成**真的在场上被说出来**：

- 主角会喝止、协同、报点；
- 队友会回应、报接触、受伤、倒地、据守；
- 敌人按兵种分嗓子：RIFLE 会问「什么动静？」，RUSH 开口就冲，MARKSMAN 话少到只留「瞄准了」；
- 人质被割开束带时求饶，被流弹打中时惨叫。

**同时保证没装语音包也不会变哑**：每一句都有合成音兜底（原来的无线电哔声），行为与接入前一致。

## 接入架构

`scripts/core/audio_manager.gd` 里加了一层**与合成音表并行的语音层**（两套命名空间，互不相干）：

| 部件 | 位置 | 说明 |
| --- | --- | --- |
| 分组表 `VOICE_GROUPS` | `audio_manager.gd` | 分组名 → 条数。**明写**，不扫目录：导出的包里目录清单不一定还在，少一条要当场看得出来 |
| 懒加载 `_voice_cache` | `audio_manager.gd` | 第一次播到某一组才 `load()` 那几条，之后命中缓存。155 条不必一次全进内存 |
| 随机挑选 | `voice_stream()` | 用**独立 RNG**（`_voice_rng`）挑台词，不吃游戏主循环的 `randf()` —— 否则「同一 seed 同一局」会被台词顺序搅乱 |
| 2D 语音池 | `_voice_players` | 4 个播放器轮转。台词比音效长，共用一个播放器会把话掐断 |
| 合成兜底 | `play_voice_2d/3d` 的 `fallback` 参数 | 分组缺失/文件没导入 → 退回 `_bank` 里的合成音。`fallback` 留空 = 不兜底（这一声就没有） |
| 音量总闸 `VOICE_TRIM_DB` | `audio_manager.gd` | 真人台词统一压 **-8dB**，再叠调用点自己的音量 |

两个调用入口，命名空间不同：

```gdscript
AudioManager.play_2d("buddy_ack")                     # 合成音（HUD 电台咔哒仍走这条）
AudioManager.play_voice_2d("buddy_ack", -8.0, "buddy_ack")   # 语音包（真人台词），兜底键同名
```

**音高不二次叠加**：语音包自带 RUSH 高音高、MARKSMAN 低音高，语速也烘在 mp3 里，
所以真人语音一律按 pitch 1.0 播；`KIND_CFG[kind]["voice_pitch"]` 只作用于**合成兜底**那条哔声。

## 接线表：谁、在什么事件上、喊哪一句

### 主角（`scripts/player/player.gd`）

| 分组 | 事件 | 位置 | 合成兜底 |
| --- | --- | --- | --- |
| `player_threat` | 按喊话键喝止敌人 | `player.gd:242` | `voice_contact` |
| `player_order` | 给队友下破门/闪光/破片命令 | `player.gd:493` | `voice_contact` |
| `player_report` | 主角挨打后报点 | `player.gd:868` | `voice_contact` |

`player_report` 带 4s 冷却（`REPORT_CD`）：一梭子 5 发不能喊 5 遍报点。

### 队友（`scripts/ai/buddy.gd`）

| 分组 | 事件 | 位置 |
| --- | --- | --- |
| `buddy_hold` | 据守 / 占区回应 | `buddy.gd:598` `721` |
| `buddy_ack` | 收到命令的确认 | `buddy.gd:604` `861` `881` `902` `1299` `1366` |
| `buddy_contact` | 投掷前摇（喊一声让所有人反应） | `buddy.gd:989` |
| `buddy_engage` | 自主交战发现目标 | `buddy.gd:1165` |
| `buddy_hurt` | 中弹 | `buddy.gd:1238` `1270` |
| `buddy_down` | 倒地 | `buddy.gd:1261` `1322` |

`buddy_contact` 的合成兜底是 `voice_contact`（其余五组与分组同名）。

### 敌人（`scripts/ai/enemy.gd`）

敌人按**语义 + 兵种**取句，映射表在 `enemy.gd` 的 `VOICE_GROUP` / `VOICE_FALLBACK`，
统一入口是 `enemy.gd:1012` 的 `_say(semantic, pos, vol_db, max_dist)`。

| 语义 | 事件 | 位置 | RIFLE | RUSH | MARKSMAN |
| --- | --- | --- | --- | --- | --- |
| `suspect` | 被惊动、还不知道是谁 | `enemy.gd:1033` | `rifle_suspect` | —（静） | —（静） |
| `contact` | 看见目标、报给同伙 | `enemy.gd:1176` | `rifle_engage` | —（静） | —（静） |
| `reengage` | 追丢了又咬回来 | `enemy.gd:1179` | `rifle_reengage` | —（静） | —（静） |
| `threat` | 本轮交火第一枪开口威胁 | `enemy.gd:2193` | `enemy_threat` | `rush_engage` | `marksman_engage` |
| `flush` | 破门 / 扔雷前摇 | `enemy.gd:1429` `1511` | `rifle_flush` | `rush_flush` | `marksman_flush` |
| `man_down` | 看见同伙倒地 | `enemy.gd:1136` | `rifle_mandown` | `rush_mandown` | `marksman_mandown` |
| `reload` | 换弹 | `enemy.gd:1626` | `rifle_reload` | `rifle_reload` | `rifle_reload` |
| `flank` | 失去视线、搜索包抄 | `enemy.gd:1712` | `rifle_flank` | `rifle_flank` | `rifle_flank` |
| `confirmed` | 打中玩家 | `enemy.gd:2239` | `rifle_confirmed` | `rifle_confirmed` | `rifle_confirmed` |
| `surrender` | 举手投降 | `enemy.gd:2458` | `rifle_surrender` | `rifle_surrender` | `rifle_surrender` |
| `threat` | 反水（投降后反扑） | `enemy.gd:2615` | 同上 | 同上 | 同上 |

人盾看守（`scripts/ai/shield_guard.gd`，噩梦档）处决前摇那一声也走 `threat` 语义
（`shield_guard.gd:89`）：它喊的是「站住！别动！」，而且**这一声必须留兜底**——
前摇的声音是给玩家的公平窗口（文件头注释写明「前摇有声音，听得见就来得及反应」），
缺了就等于偷偷处决。

「—（静）」= 这个兵种在这一语义上没有专属台词：那一格留白，不是 bug。
RUSH 不会像 RIFLE 那样先问「什么动静？」，MARKSMAN 更是话少 —— 这是刻意的角色差异。
留白时那一声仍走合成兜底（与接入前一致），不硬套别的兵种的嗓子。

### 人质（`scripts/ai/hostage.gd`）

| 分组 | 事件 | 位置 | 合成兜底 |
| --- | --- | --- | --- |
| `hostage_calm` | 玩家割开束带救他 | `hostage.gd:343` | `buddy_ack` |
| `hostage_hurt` | 被流弹打中 | `hostage.gd:363` | `voice_man_down` |

## 明确的边界（别误读成已验收）

1. **台词只负责「说出来」，不改变 AI 听觉**。接入前后 `SoundBus.ping(...)` 的位置与参数**逐字未动**，
   敌人不会因为听见台词而多警觉一分。这是刻意的：改听觉就是改玩法平衡，得单独评估。
2. **音量没有实机校准**。`VOICE_TRIM_DB = -8.0` 是按「TTS 峰值接近满刻度、合成音只有 0.2~0.4 振幅」估的，
   headless 跑不出听感。实机听一轮，只动这一个常数。
3. **RUSH / MARKSMAN 没有「起疑」和「报点给同伙」两句**，所以这两种兵在接敌前是安静的。
   补台词要重新生成语音包，不是改代码能解决的。
4. **`hostage_hurt_01` 是纯喊叫**（「啊——！」），没有字内容，属正常。
5. 语音包只进了**场上的合成音位**；回放/战术复盘录制仍然只录引擎音轨，不含台词。

## 怎么加新台词

1. 语音包出新文件，命名 `<分组>_<两位编号>.mp3`（如 `rifle_engage_07.mp3`）。
2. 放进 `assets/voice/`，同步改 `audio_manager.gd` 的 `VOICE_GROUPS` 条数。
3. 跑 `voice_bank` 套件：表与磁盘对不上、出现没登记的孤儿文件，都会红。
4. 想让角色说这一组，还要在 `enemy.gd` 的 `VOICE_GROUP` / `buddy.gd` / `player.gd` / `hostage.gd` 接上语义。

漏了第 2 步会怎样：文件在磁盘上但表里没有 → 那一组永远不会被播到，套件会红（孤儿文件检查）。

## 验收记录

本轮实跑（Godot 4.7.2-stable，本机）：

| 套件 | 结果 | 证明什么 |
| --- | --- | --- |
| `voice_bank`（新增） | 132 项断言 / 0 失败 | 27 组 155 条表↔磁盘一致、无孤儿文件、每组都能取到 AudioStreamMP3、随机挑选不恒定、角色侧分组名无拼错、兜底路径正确、2D 池不挤在一个播放器、3D 走真人采样、**真的 Enemy 喊出来就是真人采样 / 留白兵种退回合成音** |
| `compile` | 129 / 0 | 全部脚本能 parse（含新增套件与 `shield_guard.gd`） |
| `ui` | 31 / 0 | UI 回归未受影响 |
| `foundation` | 110 / 0 | 基础层未受影响 |
| `mission_launch` | 57 / 0 | 任务启动链未受影响 |
| `ambient_layers` | 24 / 0 | 音频层（`AudioManager`）未受影响 |
| `fps_feel` | 200 / 0 | 音效表断言（`impact_tile` / 弹壳等）未受影响 |
| `buddy` | 72 / 0 | 队友行为未受语音改接线影响 |
| `intimidation` | 10 / 0 | 威慑 / 犹豫 / 投降链未受影响（跑了 349s） |
| `verify_audio_cleanup`（手动） | 18 / 0 | `stop_all()` 新增的 2D 语音池回收没有破坏既有清理契约 |

**没有实机跑过、因此不声称通过的部分**：真实听感（音量、混音、台词与画面的时机）、
发行包导出后 mp3 是否随包正确加载、整局实战里的台词密度。

## 相关文件

- 原始包说明：`assets/voice/PACK_README.md`
- 机器可读清单：`assets/voice/manifest.json`
- 语音层实现：`scripts/core/audio_manager.gd`（`VOICE_GROUPS` / `play_voice_2d` / `play_voice_3d`）
- 敌人接线表：`scripts/ai/enemy.gd`（`VOICE_GROUP` / `VOICE_FALLBACK` / `_say`）
- 契约套件：`tests/audio_lifecycle/verify_voice_bank.gd`

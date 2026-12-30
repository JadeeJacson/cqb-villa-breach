# 真人语音包（架构 × 验收 × 155 条清单）

> 2026-11-15 物理归并，**内容零丢失**：各文档原文逐字保留，按主题分章。assets/voice/PACK_README.md 原处留指针。
> 原文件名以章节标题标注，旧引用对应本卷同名章节锚点。

## 目录

- [VOICE-PACK-2026-10-27](#voice-pack-2026-10-27)
- [PACK_README](#pack_readme)

---

<a id="voice-pack-2026-10-27"></a>

## VOICE-PACK-2026-10-27（原 docs\VOICE-PACK-2026-10-27.md）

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

## 多个敌人同时说话怎么办（仲裁层）

**问题**：一次交火里 8 个敌人会同时触发「发现目标」，紧接着又是「开火威胁」，
再叠上换弹、搜索、命中 —— 十几秒里能有二十来句台词。全叠在一起谁都听不清，
玩家只会得到「那边很吵」，而不是「那边有几个人在喊」。

**做法**：`scripts/core/voice_director.gd` 是一层仲裁，只回答三件事：
**这句要不要说、什么时候说、谁先说**。真正播出去还是 `AudioManager` 的活。

| 规则 | 常量 | 作用 |
| --- | --- | --- |
| **一句一句来** | `MIN_GAP = 0.45s` | 八个敌人同时喊，喊成**参差**的一串，不是一坨。这就是「参差」的落点 |
| **同时最多几句** | `MAX_CONCURRENT = 3` | 在说的台词不超过 3 条，其余排队 |
| **队列上限** | `QUEUE_MAX = 6` | 排队的不超过 6 条，多的直接丢（不无限堆积） |
| **同一个人不连着说** | `SOURCE_COOLDOWN = 3.0s` | 一个敌人不会在冷却期内连喊两句 |
| **同一组不重复** | `GROUP_COOLDOWN = 2.0s` | 「换弹！换弹！换弹！」最烦人；八个敌人喊同一句也只放一句出去 |
| **关键台词不等** | 优先级 3 | 破门前摇、投降、处决预告 —— **立即播**，不进队列、不受冷却。这类错过了就是不公平 |
| **队列满了先丢 chatter** | 优先级 1 | 换弹/搜索/命中这类先被丢；新的那条比队列里所有都低 → 直接丢新的 |
| **听不见的不占预算** | — | 超出 `max_dist` 的喊声直接丢：它本来也听不见，还稀释了真正该听的那些 |
| **说话者没了就不说了** | — | 排到一半时那个敌人已经被回收 → 这句丢掉。死人不会还在喊，mission 结束后的残留台词也不该飘到结算画面 |

优先级按语义配在 `enemy.gd` 的 `VOICE_PRIORITY`：

- **3（关键，立即播）**：`flush`（破门前摇）、`surrender`（投降）
- **2（重要，排队但不被挤掉）**：`threat`（开火威胁）、`contact`（接敌）、`reengage`（重新激战）、`man_down`（队友倒地）；人质的 `hostage_hurt`、队友的 `buddy_contact`、主角的 `player_threat` / `player_order` / `player_report`
- **1（次要，满时先丢）**：`suspect`、`reload`、`flank`、`confirmed`；队友的其余电台词、人质的 `hostage_calm`

**注意**：合成兜底（没装语音包时的电台哔声）**不参与仲裁** —— 接入前的行为逐字保留。
仲裁只管真人台词。

**为什么时钟是外部传进去的**：`VoiceDirector.admit(job, now)` / `take_ready(now)` 收外部时间，
所以回归可以用合成时间驱动断言（不靠真实等待，不飘）。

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
6. **仲裁的数值是估的，没实机校准**。`MIN_GAP = 0.45s`、`MAX_CONCURRENT = 3`、
   `GROUP_COOLDOWN = 2.0s` 这些数是按「一句中文台词约 1.2~1.8s」推的，
   headless 听不出「密」和「乱」的分界。实机听一轮再定，六个数都是独立可调的。

## 调音旋钮（实机听感只动这几个）

| 想改什么 | 动哪儿 | 现值 |
| --- | --- | --- |
| 整体音量 | `audio_manager.gd` → `VOICE_TRIM_DB` | `-8.0` dB |
| 参差程度（多密） | `voice_director.gd` → `MIN_GAP` | `0.45` s（越小越密） |
| 同时能几句 | `voice_director.gd` → `MAX_CONCURRENT` | `3` |
| 一个人多久能再说 | `voice_director.gd` → `SOURCE_COOLDOWN` | `3.0` s |
| 同一句台词多久能再出现 | `voice_director.gd` → `GROUP_COOLDOWN` | `2.0` s |
| 排队的上限 | `voice_director.gd` → `QUEUE_MAX` | `6` |
| 哪些算关键（立即播） | `enemy.gd` → `VOICE_PRIORITY` | 见上面的优先级表 |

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
| `voice_bank`（新增） | 133 项断言 / 0 失败 | 27 组 155 条表↔磁盘一致、无孤儿文件、每组都能取到 AudioStreamMP3、随机挑选不恒定、角色侧分组名无拼错、兜底路径正确、2D 池不挤在一个播放器、3D 走真人采样、**真的 Enemy 喊出来就是真人采样 / 留白兵种退回合成音** |
| `voice_arbitration`（新增） | 25 项断言 / 0 失败 | 八人同喊只放一句、同源同组冷却、最小间隔（参差）、并发上限、关键台词立即播且不记账、队列上限与溢出丢弃、优先级插队、**说话者没了不播** |
| `compile` | 131 / 0 | 全部脚本能 parse（含新增套件、`shield_guard.gd`、`voice_director.gd`） |
| `ui` | 31 / 0 | UI 回归未受影响 |
| `foundation` | 110 / 0 | 基础层未受影响 |
| `mission_launch` | 57 / 0 | 任务启动链未受影响 |
| `ambient_layers` | 24 / 0 | 音频层（`AudioManager`）未受影响 |
| `fps_feel` | 200 / 0 | 音效表断言（`impact_tile` / 弹壳等）未受影响 |
| `buddy` | 72 / 0 | 队友行为未受语音改接线影响 |
| `intimidation` | 10 / 0 | 威慑 / 犹豫 / 投降链未受影响（跑了 359s） |
| `verify_audio_cleanup`（手动） | 18 / 0 | `stop_all()` 新增的 2D 语音池回收没有破坏既有清理契约 |

**没有实机跑过、因此不声称通过的部分**：真实听感（音量、混音、台词与画面的时机）、
发行包导出后 mp3 是否随包正确加载、整局实战里的台词密度。

## 相关文件

- 原始包说明：`assets/voice/PACK_README.md`
- 机器可读清单：`assets/voice/manifest.json`
- 语音层实现：`scripts/core/audio_manager.gd`（`VOICE_GROUPS` / `play_voice_2d` / `play_voice_3d`）
- 仲裁层：`scripts/core/voice_director.gd`
- 敌人接线表：`scripts/ai/enemy.gd`（`VOICE_GROUP` / `VOICE_FALLBACK` / `VOICE_PRIORITY` / `_say`）
- 契约套件：`tests/audio_lifecycle/verify_voice_bank.gd`（接线与资源）、`tests/audio_lifecycle/verify_voice_arbitration.gd`（仲裁）


---

<a id="pack_readme"></a>

## PACK_README（原 assets\voice\PACK_README.md）

# cqb 语音包 · 155 条中文男声

全部按 `audio_manager.gd` 现有 bank key 与 enemy.gd / buddy.gd / player.gd / hostage.gd 的真实触发点归类，未新增任何语义。

## 音色分配

| 角色 | 音色 | 说明 |
|---|---|---|
| 主角 | `沉稳高管` | player |
| 队友 | `电台男主播` | buddy |
| 敌人 RIFLE | `霸道青年` | rifle |
| 敌人 RUSH | `青涩青年(+高pitch/快speed)` | rush |
| 敌人 MARKSMAN | `不羁青年(低pitch/慢speed)` | marksman |
| 人质 | `青年大学生` | hostage |

## 分组清单


### `player_threat` — 主角 · 6 条
- 对应 key：`（新增）主角喝止`
- 情绪/语速/音高：angry / 1.05 / +0

- `player_threat_01.mp3` — 站住！手放开！
- `player_threat_02.mp3` — 放下枪！
- `player_threat_03.mp3` — 出来！双手举起来！
- `player_threat_04.mp3` — 站住！再动我就开枪了！
- `player_threat_05.mp3` — 慢慢走过来，别耍花样！
- `player_threat_06.mp3` — 你已经被包围了！

### `player_order` — 主角 · 6 条
- 对应 key：`（新增）主角协同`
- 情绪/语速/音高：neutral / 1.05 / +0

- `player_order_01.mp3` — 掩护我！我进去了！
- `player_order_02.mp3` — 左边清了，右边还有人！
- `player_order_03.mp3` — 跟上！三秒到位！
- `player_order_04.mp3` — 我这边有情况，需要支援！
- `player_order_05.mp3` — 先别进来！我在处理！
- `player_order_06.mp3` — 退后，往我这边靠！

### `player_report` — 主角 · 6 条
- 对应 key：`（新增）主角报点`
- 情绪/语速/音高：surprised / 1.15 / +2

- `player_report_01.mp3` — 注意！门口有人！  _(抽检转写:手雷都趴下)_
- `player_report_02.mp3` — 后面！有人绕过来了！
- `player_report_03.mp3` — 手雷！都趴下！
- `player_report_04.mp3` — 二楼有动静！
- `player_report_05.mp3` — 停！别动，那儿有陷阱！
- `player_report_06.mp3` — 那边！别露头！

### `buddy_engage` — 队友 · 6 条
- 对应 key：`buddy_engage`
- 情绪/语速/音高：angry / 1.2 / +0

- `buddy_engage_01.mp3` — 发现目标！
- `buddy_engage_02.mp3` — 看到了！左边那个！
- `buddy_engage_03.mp3` — 交火！
- `buddy_engage_04.mp3` — 正在压制！
- `buddy_engage_05.mp3` — 打中了！
- `buddy_engage_06.mp3` — 他在动，要跑了！

### `buddy_hurt` — 队友 · 6 条
- 对应 key：`buddy_hurt`
- 情绪/语速/音高：sad / 1.05 / +1

- `buddy_hurt_01.mp3` — 我中弹了！
- `buddy_hurt_02.mp3` — 被打中了！掩护我！
- `buddy_hurt_03.mp3` — 手臂挨了一下！
- `buddy_hurt_04.mp3` — 需要火力掩护！
- `buddy_hurt_05.mp3` — 我快不行了！
- `buddy_hurt_06.mp3` — 该死，疼死了！

### `buddy_down` — 队友 · 5 条
- 对应 key：`buddy_down`
- 情绪/语速/音高：sad / 0.85 / +2

- `buddy_down_01.mp3` — 我倒了！  _(抽检转写:我到了)_
- `buddy_down_02.mp3` — 别管我！继续推进！
- `buddy_down_03.mp3` — 队友已倒下！
- `buddy_down_04.mp3` — 快……快来扶我……
- `buddy_down_05.mp3` — 别管尸体！往里进！

### `buddy_hold` — 队友 · 5 条
- 对应 key：`buddy_hold`
- 情绪/语速/音高：neutral / 0.95 / -1

- `buddy_hold_01.mp3` — 我守着这个门！
- `buddy_hold_02.mp3` — 这个位置我不动！
- `buddy_hold_03.mp3` — 我卡住这个角了，安全！
- `buddy_hold_04.mp3` — 守住入口，别让他们进来！
- `buddy_hold_05.mp3` — 我这边盯着，你们过去！

### `buddy_ack` — 队友 · 7 条
- 对应 key：`buddy_ack`
- 情绪/语速/音高：neutral / 1.1 / +0

- `buddy_ack_01.mp3` — 收到！  _(抽检转写:看到了)_
- `buddy_ack_02.mp3` — 明白！
- `buddy_ack_03.mp3` — 看到了！
- `buddy_ack_04.mp3` — 确认！
- `buddy_ack_05.mp3` — 好的，行动！
- `buddy_ack_06.mp3` — 收到，正在过来！
- `buddy_ack_07.mp3` — 知道了！

### `buddy_contact` — 队友 · 5 条
- 对应 key：`voice_contact(队友)`
- 情绪/语速/音高：surprised / 1.2 / +1

- `buddy_contact_01.mp3` — 等等！前面有人！
- `buddy_contact_02.mp3` — 有情况！
- `buddy_contact_03.mp3` — 停！发现目标！
- `buddy_contact_04.mp3` — 我这边有动静！
- `buddy_contact_05.mp3` — 有敌人！准备接敌！

### `rifle_engage` — 敌人 RIFLE · 6 条
- 对应 key：`voice_contact(交火)`
- 情绪/语速/音高：angry / 1.15 / +1

- `rifle_engage_01.mp3` — 发现他们了！  _(抽检转写:找到了)_
- `rifle_engage_02.mp3` — 有人！有人！
- `rifle_engage_03.mp3` — 在那边！开火！
- `rifle_engage_04.mp3` — 找到了！
- `rifle_engage_05.mp3` — 他们在这儿，别让跑了！
- `rifle_engage_06.mp3` — 杀！

### `rifle_suspect` — 敌人 RIFLE · 5 条
- 对应 key：`voice_contact(怀疑)`
- 情绪/语速/音高：neutral / 0.92 / +0

- `rifle_suspect_01.mp3` — 什么动静？
- `rifle_suspect_02.mp3` — 有人吗？
- `rifle_suspect_03.mp3` — 出来！
- `rifle_suspect_04.mp3` — 那边是谁？
- `rifle_suspect_05.mp3` — 别躲了，我知道你在那儿！

### `rifle_flush` — 敌人 RIFLE · 5 条
- 对应 key：`voice_contact(破门前摇)`
- 情绪/语速/音高：angry / 1.25 / +2

- `rifle_flush_01.mp3` — 破门！
- `rifle_flush_02.mp3` — 准备清房！
- `rifle_flush_03.mp3` — 一、二，进！
- `rifle_flush_04.mp3` — 我数到三就冲！
- `rifle_flush_05.mp3` — 守住门口！

### `rifle_reengage` — 敌人 RIFLE · 5 条
- 对应 key：`voice_contact(重新激战)`
- 情绪/语速/音高：angry / 1.1 / +1

- `rifle_reengage_01.mp3` — 还没完呢！  _(抽检转写:还蛮像的)_
- `rifle_reengage_02.mp3` — 别得意！
- `rifle_reengage_03.mp3` — 我还站着呢！
- `rifle_reengage_04.mp3` — 你打不倒我！
- `rifle_reengage_05.mp3` — 再来！

### `rifle_mandown` — 敌人 RIFLE · 6 条
- 对应 key：`voice_man_down`
- 情绪/语速/音高：sad / 1.15 / +2

- `rifle_mandown_01.mp3` — 老张倒了！
- `rifle_mandown_02.mp3` — 他们打伤了我们的人！
- `rifle_mandown_03.mp3` — 掩护我！这有人中弹了！
- `rifle_mandown_04.mp3` — 来个人！这边撑不住了！
- `rifle_mandown_05.mp3` — 他们下死手了！
- `rifle_mandown_06.mp3` — 该死！我这边有人倒了！

### `rifle_reload` — 敌人 RIFLE · 5 条
- 对应 key：`voice_reload`
- 情绪/语速/音高：angry / 1.2 / +1

- `rifle_reload_01.mp3` — 换弹！  _(抽检转写:出来我知道你在附近)_
- `rifle_reload_02.mp3` — 没子弹了！
- `rifle_reload_03.mp3` — 掩护我换弹！
- `rifle_reload_04.mp3` — 弹匣空了！
- `rifle_reload_05.mp3` — 等我一下，马上好！

### `rifle_flank` — 敌人 RIFLE · 6 条
- 对应 key：`voice_flank`
- 情绪/语速/音高：angry / 1.1 / +0

- `rifle_flank_01.mp3` — 人呢？  _(抽检转写:他跑哪去了)_
- `rifle_flank_02.mp3` — 他跑哪去了？
- `rifle_flank_03.mp3` — 出来，我知道你在附近！
- `rifle_flank_04.mp3` — 搜！他肯定没跑远！
- `rifle_flank_05.mp3` — 守住出口！
- `rifle_flank_06.mp3` — 散开，别让他跑了！

### `rifle_confirmed` — 敌人 RIFLE · 5 条
- 对应 key：`voice_confirmed`
- 情绪/语速/音高：angry / 1.15 / +2

- `rifle_confirmed_01.mp3` — 打中了！
- `rifle_confirmed_02.mp3` — 中弹了，继续火力！
- `rifle_confirmed_03.mp3` — 他流血了！
- `rifle_confirmed_04.mp3` — 再来一发！
- `rifle_confirmed_05.mp3` — 别让他跑了！

### `rifle_surrender` — 敌人 RIFLE · 6 条
- 对应 key：`surrender`
- 情绪/语速/音高：fearful / 1.1 / +3

- `rifle_surrender_01.mp3` — 别开枪！我投降！
- `rifle_surrender_02.mp3` — 我投降！别杀我！
- `rifle_surrender_03.mp3` — 枪扔了！我投降！
- `rifle_surrender_04.mp3` — 够了！我投降！
- `rifle_surrender_05.mp3` — 别开枪！我出来！
- `rifle_surrender_06.mp3` — 求你了，我投降！

### `enemy_threat` — 敌人 RIFLE · 6 条
- 对应 key：`（新增）敌人威胁`
- 情绪/语速/音高：angry / 1.05 / +0

- `enemy_threat_01.mp3` — 站住！  _(抽检转写:出来受死)_
- `enemy_threat_02.mp3` — 放下枪！
- `enemy_threat_03.mp3` — 你跑不掉了！
- `enemy_threat_04.mp3` — 出来受死！
- `enemy_threat_05.mp3` — 把手举起来！
- `enemy_threat_06.mp3` — 别动！

### `rush_engage` — 敌人 RUSH · 6 条
- 对应 key：`voice_contact(RUSH)`
- 情绪/语速/音高：angry / 1.35 / +4

- `rush_engage_01.mp3` — 干掉他们！别让他们喘气！  _(抽检转写:冲啊一个都别放跑)_
- `rush_engage_02.mp3` — 冲啊！一个都别放跑！
- `rush_engage_03.mp3` — 就在那边！快！
- `rush_engage_04.mp3` — 打！狠狠打！
- `rush_engage_05.mp3` — 别躲了老子看见你了！
- `rush_engage_06.mp3` — 兄弟们上！

### `rush_flush` — 敌人 RUSH · 6 条
- 对应 key：`voice_contact(RUSH破门)`
- 情绪/语速/音高：angry / 1.4 / +5

- `rush_flush_01.mp3` — 都跟我上！门我来踹！  _(抽检转写:让开我先进)_
- `rush_flush_02.mp3` — 让开！我先进！
- `rush_flush_03.mp3` — 冲进去再说！
- `rush_flush_04.mp3` — 三秒破门，谁都别拦我！
- `rush_flush_05.mp3` — 快快快！磨蹭什么！
- `rush_flush_06.mp3` — 我第一个进去！

### `rush_mandown` — 敌人 RUSH · 6 条
- 对应 key：`voice_man_down(RUSH)`
- 情绪/语速/音高：sad / 1.3 / +3

- `rush_mandown_01.mp3` — 小李！小李你别死！  _(抽检转写:给你报酬)_
- `rush_mandown_02.mp3` — 操！谁打的！
- `rush_mandown_03.mp3` — 我他妈不管了，冲！
- `rush_mandown_04.mp3` — 他们杀了我们的人！都别想走！
- `rush_mandown_05.mp3` — 快撤！不对，冲上去！
- `rush_mandown_06.mp3` — 给他报仇！

### `marksman_engage` — 敌人 MARKSMAN · 6 条
- 对应 key：`voice_contact(狙击)`
- 情绪/语速/音高：neutral / 0.9 / -4

- `marksman_engage_01.mp3` — 目标暴露。
- `marksman_engage_02.mp3` — 我这边。
- `marksman_engage_03.mp3` — 别动。
- `marksman_engage_04.mp3` — 瞄准了。
- `marksman_engage_05.mp3` — 别出声。
- `marksman_engage_06.mp3` — 就一个。

### `marksman_flush` — 敌人 MARKSMAN · 6 条
- 对应 key：`voice_contact(狙击破门)`
- 情绪/语速/音高：neutral / 0.85 / -4

- `marksman_flush_01.mp3` — 准备。  _(抽检转写:看我的)_
- `marksman_flush_02.mp3` — 进。
- `marksman_flush_03.mp3` — 守住门口。
- `marksman_flush_04.mp3` — 别让他们出来。
- `marksman_flush_05.mp3` — 就位。
- `marksman_flush_06.mp3` — 看我的。

### `marksman_mandown` — 敌人 MARKSMAN · 6 条
- 对应 key：`voice_man_down(狙击)`
- 情绪/语速/音高：neutral / 0.88 / -4

- `marksman_mandown_01.mp3` — 他倒了。  _(抽检转写:孟总继续)_
- `marksman_mandown_02.mp3` — 冷静。继续。
- `marksman_mandown_03.mp3` — 换个位置。
- `marksman_mandown_04.mp3` — 别慌。
- `marksman_mandown_05.mp3` — 还剩几个？
- `marksman_mandown_06.mp3` — 听我指挥。

### `hostage_calm` — 人质 · 6 条
- 对应 key：`buddy_ack(人质被安抚)`
- 情绪/语速/音高：fearful / 0.9 / +3

- `hostage_calm_01.mp3` — 我、我不动……
- `hostage_calm_02.mp3` — 别杀我……
- `hostage_calm_03.mp3` — 求求你们……
- `hostage_calm_04.mp3` — 我趴着，我趴着呢……
- `hostage_calm_05.mp3` — 我什么都不知道……
- `hostage_calm_06.mp3` — 别开枪，我投降……

### `hostage_hurt` — 人质 · 6 条
- 对应 key：`voice_man_down(人质被误伤)`
- 情绪/语速/音高：fearful / 1.25 / +5

- `hostage_hurt_01.mp3` — 啊——！  _(抽检转写:啊)_
- `hostage_hurt_02.mp3` — 救命！有人打中我了！
- `hostage_hurt_03.mp3` — 别、别开枪！
- `hostage_hurt_04.mp3` — 我不想死……
- `hostage_hurt_05.mp3` — 有人吗！救救我！
- `hostage_hurt_06.mp3` — 别打了！

## 接入说明

1. 把 mp3 放进 `res://` 下任意目录（如 `assets/voice/`）。
2. 在 `audio_manager.gd` 加 `_load_voice_bank()`，用 `AudioStreamMP3.load_from_file()` 或直接 `load()` 读入，
   覆盖同名 key：`_bank[key] = stream`。key 命名见上表。
3. **每组随机挑一条播**：把每组存成 `Array`，播放时 `pick_random()`。
4. **注意音高叠加**：本包已把角色性格烘进音频，`enemy.gd:50-52` 的 `KIND_CFG[kind]["voice_pitch"]`
   （RIFLE 1.0 / RUSH 1.15 / MARKSMAN 0.9）应改为 1.0，否则会二次变调。
5. 这些 key 都挂了 `SoundBus.ping(SHOUT)`，接进来后依然吃 `hears.gd` 的穿墙遮挡衰减，不要绕过 `SoundBus` 直连。

## 已知问题

- **上游限流严重**：一次请求 10 条时成功率约 40%。已按 `file_name` 映射逐条对齐，最终 155/155 齐备。
- **少量台词语速偏快**（RUSH 组 speed 1.35~1.40 + 高 pitch），抽检时 ASR 识别率偏低。可能需要下调语速重生成这几组。
- `hostage_hurt` 第 1 条「啊——！」是纯喊叫，ASR 无内容输出，属正常。

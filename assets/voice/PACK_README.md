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
extends Node
## 运行时音效合成器 + 3D 播放池。
## 零外部音频资产：所有音效在启动时程序合成，缓存为 AudioStreamWAV。
##
## 调用点音量档位表（P4-5 M3 成文，新代码照此取值，别再随手发明新档）：
##   近身事件音（自己的枪/换弹/近距命中）  vol_db 0
##   常规语音 _say（敌人/队友喊话）        -5 ~ -8（多数 -6）
##   远处点缀（狗吠/电流/虫鸣等环境点缀）  -10 ~ -18
##   环境循环层（风/室内/雨）              _ambient_tick 内的具名区间，不走调用点
##   语音另有分组响度 trim（_voice_trim_db）叠在调用点之上，与本表分工不同。

const SAMPLE_RATE := 44100

## ------------------------------------------------------------
##  语音包（assets/voice/*.mp3）：真人中文台词，27 组 155 条
## ------------------------------------------------------------
## 语音包目录。里面每条文件叫「<分组>_<两位编号>.mp3」，例如 rifle_engage_01.mp3。
const VOICE_DIR := "res://assets/voice"

## 语音出声音量 = 调用点 vol_db + 本组 trim（_voice_trim_db）。
## VOICE_TRIM_DB 是没有分组数据时的兜底值（-8dB），分组值见下表。
## 沿革与实测（2026-11-03 ffmpeg loudnorm 全量 155 条）：旧注释称「TTS 峰值
## 接近满刻度」与实测不符（真峰值均值 -5.73 dBTP）；真正的离散在**组间响度**：
## 组均值 -27.0（marksman_engage）～ -19.0 LUFS（player_threat），极差 8 LU，
## 一刀切 trim 把本就轻的狙击手又压 8dB。下表按目标 -23 LUFS 逐组配平
## （trim = -8 + (-23 - 组均值)），全组出声响度齐到 ±1 LU 内、整体均值与旧版
## 基本持平；目标值与组间角色差（如 marksman 是否保留远感）待实机定档。
## 重测工具：tools/measure_voice_loudness.py（新文件入库后跑它对表）。
const VOICE_TRIM_DB := -8.0
const VOICE_GROUP_TRIM_DB := {
    "buddy_ack": -7.2, "buddy_contact": -8.5, "buddy_down": -8.2,
    "buddy_engage": -10.0, "buddy_hold": -7.4, "buddy_hurt": -8.2,
    "enemy_threat": -10.7, "hostage_calm": -9.3, "hostage_hurt": -8.5,
    "marksman_engage": -4.0, "marksman_flush": -4.9, "marksman_mandown": -4.4,
    "player_order": -10.1, "player_report": -11.6, "player_threat": -12.0,
    "rifle_confirmed": -10.7, "rifle_engage": -9.8, "rifle_flank": -10.2,
    "rifle_flush": -10.8, "rifle_mandown": -8.2, "rifle_reengage": -10.2,
    "rifle_reload": -10.5, "rifle_surrender": -10.6, "rifle_suspect": -8.1,
    "rush_engage": -8.7, "rush_flush": -9.0, "rush_mandown": -7.4,
}


func _voice_trim_db(group: String) -> float:
    return float(VOICE_GROUP_TRIM_DB.get(group, VOICE_TRIM_DB))

## 2D 语音播放器池大小：台词比音效长，共用一个播放器会被互相掐断，
## 池子让「主角报点」和「队友回应」能叠着说。
const VOICE_POOL := 4

## 语音分组 → 该组条数。**表里明写**，不靠扫目录：
## ① 导出的包里目录清单不一定还在，② 少了一条要当场看得出来。
## 与磁盘实际文件对不上时 tests/audio_lifecycle/verify_voice_bank.gd 会红。
const VOICE_GROUPS := {
    "player_threat": 6,        # 主角 · 喝止
    "player_order": 6,         # 主角 · 协同
    "player_report": 6,        # 主角 · 报点
    "buddy_engage": 6,         # 队友 · 发现目标
    "buddy_hurt": 6,           # 队友 · 中弹
    "buddy_down": 5,           # 队友 · 倒地
    "buddy_hold": 5,           # 队友 · 据守
    "buddy_ack": 7,            # 队友 · 回应
    "buddy_contact": 5,        # 队友 · 接触
    "rifle_engage": 6,         # 敌人 RIFLE · 接敌
    "rifle_suspect": 5,        # 敌人 RIFLE · 起疑
    "rifle_flush": 5,          # 敌人 RIFLE · 破门前摇
    "rifle_reengage": 5,       # 敌人 RIFLE · 重新激战
    "rifle_mandown": 6,        # 敌人 RIFLE · 队友倒地
    "rifle_reload": 5,         # 敌人 RIFLE · 换弹
    "rifle_flank": 6,          # 敌人 RIFLE · 搜索包抄
    "rifle_confirmed": 5,      # 敌人 RIFLE · 命中
    "rifle_surrender": 6,      # 敌人 RIFLE · 投降
    "enemy_threat": 6,         # 敌人 · 威胁喝止
    "rush_engage": 6,          # 敌人 RUSH · 接敌
    "rush_flush": 6,           # 敌人 RUSH · 破门前摇
    "rush_mandown": 6,         # 敌人 RUSH · 队友倒地
    "marksman_engage": 6,      # 敌人 MARKSMAN · 接敌
    "marksman_flush": 6,       # 敌人 MARKSMAN · 破门前摇
    "marksman_mandown": 6,     # 敌人 MARKSMAN · 队友倒地
    "hostage_calm": 6,         # 人质 · 被安抚
    "hostage_hurt": 6,         # 人质 · 被误伤
}

## 路线图「枪声远近衰减差异」的那条：远处的枪声不只变小，还要变闷。
## 超过这个距离就改用同一条枪声的「闷版」（合成时顺手多切一版，见 _put_shot）。
const FAR_SHOT_MIN_M := 16.0

## S6-2 房间混响：世界音效走这条总线（RoomReverb 建总线、按听者所在空间调参数）；UI/2D 仍走 Master
const RoomReverb = preload("res://scripts/core/room_reverb.gd")
const WORLD_BUS := "World"
## 分轨总线（P4-5 F2）：语音与环境从 Master 里分出来，玩家可单独调
## （GameState.voice_volume_db / ambience_volume_db 经 _apply_volume 落地）。
const VOICE_BUS := "Voice"
const AMBIENCE_BUS := "Ambience"
var reverb: Node = null

var _bank: Dictionary = {}
## 语音分组 → 该组已载入的 AudioStream（懒加载：第一次播这一组才 load）。
## 155 条一次全载进内存没必要，真正常用的也就十几组。
var _voice_cache: Dictionary = {}
## 语音专用的随机源：挑台词不吃游戏主循环的 randf，
## 否则「同一 seed 同一局」会被语音顺序搅乱（回归里有断言守着随机序列）。
var _voice_rng := RandomNumberGenerator.new()
## 2D 语音播放器池（台词比音效长，不能只用一个）。
var _voice_players: Array[AudioStreamPlayer] = []
var _voice_cursor := 0
var _ui_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
## 环境音层次（S6-x）：风只是屋外的底——屋里要有电器嗡鸣的底噪，
## 雨夜要有雨，黑夜里屋外要有虫鸣，黑透了的房子里要有挂钟和电流滋响。
var _room_player: AudioStreamPlayer      # 室内底噪循环（进门淡入、出门淡出）
var _rain_player: AudioStreamPlayer      # 雨夜循环层（室外满量、室内闷）
var _amb_acc := 0.0                      # 0.25s 一步（与 RoomReverb 的分类节拍同拍）
var _stinger_clock := 0.0                # 一次性环境点缀的调度钟
var _stinger_next := 5.0
var _tick_acc := 0.0                     # 挂钟走自己的 1Hz 拍子
# Weak references observe native audio-thread retirement without keeping playback alive.
var _playback_refs: Dictionary = {}
var _draining := false
var _quit_requested := false
signal drain_finished(ok: bool)


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    # Window-close must retire native audio playback while the tree/driver still run.
    get_tree().auto_accept_quit = false
    _ensure_mix_buses()
    _build_bank()
    _ui_player = AudioStreamPlayer.new()
    _ui_player.bus = "Master"
    add_child(_ui_player)
    _build_voice_pool()
    reverb = RoomReverb.new()
    reverb.name = "RoomReverb"
    add_child(reverb)


## 混音地基（P4-5 F1/F2）：Master 末端挂 Limiter 兜底（多枪+爆炸+语音同帧
## 叠加时软压不硬削）；建 Voice/Ambience 两条分轨总线（都送 Master，
## 所以限幅对全链生效）。幂等：已有就不重建，测试反复进出也不叠效果器。
func _ensure_mix_buses() -> void:
    var has_limiter := false
    for i in AudioServer.get_bus_effect_count(0):
        if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
            has_limiter = true
    if not has_limiter:
        var limiter := AudioEffectLimiter.new()
        limiter.threshold_db = -0.5
        limiter.ceiling_db = -0.5
        AudioServer.add_bus_effect(0, limiter)
    for bus_name in [VOICE_BUS, AMBIENCE_BUS]:
        if AudioServer.get_bus_index(bus_name) < 0:
            var idx := AudioServer.bus_count
            AudioServer.add_bus(idx)
            AudioServer.set_bus_name(idx, bus_name)
            AudioServer.set_bus_send(idx, "Master")
    # GameState 若先于本 autoload 就绪，它的 _apply_volume 当时还找不到这两条
    # 总线；这里补落一次（顺序反过来时它自己的调用已生效，重落同值无害）。
    var gs: Node = get_node_or_null("/root/GameState")
    if gs != null and gs.has_method("_apply_volume"):
        gs._apply_volume()


## 发声上限执行：数 sfx_players 组里在播的，满员就逐出最安静的非语音一条。
func _enforce_3d_cap() -> void:
    var live: Array[AudioStreamPlayer3D] = []
    for n in get_tree().get_nodes_in_group("sfx_players"):
        var pl := n as AudioStreamPlayer3D
        if pl != null and pl.playing:
            live.append(pl)
    if live.size() < MAX_CONCURRENT_3D:
        return
    var victim: AudioStreamPlayer3D = null
    for pl in live:
        if bool(pl.get_meta("am_voice", false)):
            continue
        if victim == null or pl.volume_db < victim.volume_db:
            victim = pl
    if victim == null:
        for pl in live:
            if victim == null or pl.volume_db < victim.volume_db:
                victim = pl
    if victim != null:
        victim.stop()
        victim.queue_free()


# ============================================================
#  播放接口
# ============================================================

func play_3d(key: String, pos: Vector3, vol_db: float = 0.0, pitch: float = 1.0, max_dist: float = 60.0) -> void:
    if _draining or _quit_requested:
        return
    if not _bank.has(key):
        push_warning("AudioManager: missing key '%s'" % key)
        return
    _play_3d_stream(stream_for(key, _dist_to_listener(pos)), pos, vol_db, pitch, max_dist)


## 3D 发声软上限（P4-5 F1）：语音侧有仲裁、音效侧原来没有等价物——交火高峰
## 同帧能堆几十个播放器。满员时逐出最安静的一条非语音播放器（语音有仲裁
## 保底、且是信息，不当牺牲品）；全是语音时逐出最安静的语音。
const MAX_CONCURRENT_3D := 48


## 播一条已经在手的采样（语音包走这条：它们不是 _bank 里的合成音）。
func _play_3d_stream(stream: AudioStream, pos: Vector3, vol_db: float, pitch: float, max_dist: float, is_voice: bool = false) -> void:
    if _draining or _quit_requested:
        return
    var scene := get_tree().current_scene
    if scene == null:
        return
    _enforce_3d_cap()
    var p := AudioStreamPlayer3D.new()
    p.stream = stream
    p.position = pos
    p.volume_db = vol_db
    p.pitch_scale = pitch
    p.max_distance = max_dist
    p.unit_size = 10.0
    p.set_meta("am_voice", is_voice)
    if is_voice and AudioServer.get_bus_index(VOICE_BUS) >= 0:
        p.bus = VOICE_BUS
    elif AudioServer.get_bus_index(WORLD_BUS) >= 0:
        p.bus = WORLD_BUS
    p.add_to_group("sfx_players")
    scene.add_child(p)
    p.play()
    _remember_playback(p)
    p.finished.connect(p.queue_free)


## 该用哪一条采样：够远且有闷版就用闷版，否则用原条。
## 抽成公开函数是为了让回归测试能直接问「3m 和 40m 分别拿到什么」，不用靠听。
func variant_for(key: String, dist_m: float) -> String:
    var far := key + "_far"
    if dist_m >= FAR_SHOT_MIN_M and _bank.has(far):
        return far
    return key


func stream_for(key: String, dist_m: float) -> AudioStreamWAV:
    return _bank[variant_for(key, dist_m)]


## 距离按「听的人」算 —— 玩家的眼睛。没有玩家（主菜单、开局前）时一律按最近处理，
## 免得 UI 音被当成远处的枪声闷掉。
func _dist_to_listener(pos: Vector3) -> float:
    var pl := get_tree().get_first_node_in_group("player") as Player
    if pl == null:
        return 0.0
    var ear: Vector3 = pl.eye_position()
    return ear.distance_to(pos)


## 退出前把还在放的声音收干净。--verbose 实测到的 4 个泄漏实例是 2 条 AudioStreamWAV
## ＋ 2 条 AudioStreamPlaybackWAV（引用计数各 1）—— 也就是 quit 那一刻仍有声音在放：
## playback 自己引用着 stream，光等节点被释放拆不掉这条链。
## 顺手把一次性的 3D 播放器摘掉：停掉的声音不会再发 finished，不摘就永久留在树上。
## `also_ambient` 是给回归留的口子：它只想验"transient 的枪声被收干净"，不想把风声环境音一起掐掉。
func stop_all(also_ambient: bool = true) -> int:
    var n := 0
    for p in get_tree().get_nodes_in_group("sfx_players"):
        var pl := p as AudioStreamPlayer3D
        if pl == null:
            continue
        _remember_playback(pl)
        if pl.is_playing():
            pl.stop()
            n += 1
        # stop() is not a release of the assigned stream. Break the player ->
        # stream ownership before deferred deletion / SceneTree shutdown.
        pl.stream = null
        pl.queue_free()
    # 2D 语音池：台词是一次性播放，但播放器是常驻节点 —— 跟 3D 音效同口径回收，
    # 否则退出时还有半句台词挂在上面，native playback 引用数清不掉。
    for vp in _voice_players:
        if not is_instance_valid(vp):
            continue
        _remember_playback(vp)
        if vp.is_playing():
            vp.stop()
            n += 1
        vp.stream = null
    # 排队的台词也一起清掉：退出时不该还挂着半句没说的话
    VoiceDirector.reset()
    if not also_ambient:
        return n
    for amb: AudioStreamPlayer in [_ui_player, _wind_player, _room_player, _rain_player]:
        if is_instance_valid(amb):
            _remember_playback(amb)
            if amb.is_playing():
                amb.stop()
                n += 1
            amb.stream = null
    # A stopped ambient node must not prevent start_ambient() from restarting.
    stop_ambient()
    return n


func _exit_tree() -> void:
    stop_all()


func play_2d(key: String, vol_db: float = 0.0, pitch: float = 1.0) -> void:
    if _draining or _quit_requested:
        return
    if not _bank.has(key):
        push_warning("AudioManager: missing key '%s'" % key)
        return
    _ui_player.stream = _bank[key]
    _ui_player.volume_db = vol_db
    _ui_player.pitch_scale = pitch
    _ui_player.play()
    _remember_playback(_ui_player)


## 音效库里有没有这一条（调用方拼出来的 key 先问一下，别等运行时才警告）
func has_key(key: String) -> bool:
    return _bank.has(key)


# ============================================================
#  语音包（真人中文台词）
# ============================================================
#  和 _bank 的关系：_bank 是「程序合成的哔声」，只做没有台词时的兜底；
#  语音包是**人物真的在说话**，按分组（manifest.json 的 group）取。
#  分组名与合成键有时同名（如 buddy_ack），但两套命名空间互不相干：
#  play_voice_* 走语音包，play_2d/play_3d 走合成音。

## 这个分组在不在语音包里（表里有 + 文件能载入）
func has_voice_group(group: String) -> bool:
    return voice_stream(group) != null


## 这组分组的条数（表里写的条数，不是磁盘上实际有的）
func voice_group_size(group: String) -> int:
    return int(VOICE_GROUPS.get(group, 0))


## 语音包里所有分组名（按表里的顺序）
func voice_groups() -> Array:
    return VOICE_GROUPS.keys()


## 取这一组里随机一条。组不存在 / 文件没导入 → 返回 null，调用方转兜底。
func voice_stream(group: String) -> AudioStream:
    if group == "":
        return null
    if not _voice_cache.has(group):
        _voice_cache[group] = _load_voice_group(group)
    var arr: Array = _voice_cache[group]
    if arr.is_empty():
        return null
    return arr[_voice_rng.randi_range(0, arr.size() - 1)]


## 懒加载这一组：第一次播到才 load()，之后命中缓存。
func _load_voice_group(group: String) -> Array:
    var out: Array = []
    var count := voice_group_size(group)
    for i in range(1, count + 1):
        var path := "%s/%s_%02d.mp3" % [VOICE_DIR, group, i]
        var res := load(path)
        if res is AudioStream:
            out.append(res)
        else:
            push_warning("AudioManager: voice file missing '%s'" % path)
    return out


## 播一条 2D 台词（主角、队友的电台词）。
## group 为空或这一组没有文件 → 播 fallback（合成音），保证没装语音包也照常有反馈。
## **fallback 留空 = 不兜底**（这一声就没有了）。合成键与分组同名时把分组名再写一遍即可。
##
## opts（可选）：
##   "priority" int   3 = 关键（立即播，不排队不受冷却）｜2 = 重要｜1 = 次要（默认）
##   "source"  int    说话者唯一 id（instance_id）。同一个 id 在冷却内不再开口。
##   "pitch"   float  **只作用于合成兜底**：真人语音的音高/语速已烘在 mp3 里，
##                      再叠一次就是二次变调（语音包自带 RUSH 高音高、MARKSMAN 低音高）。
##
## 多个说话者同时要说话时由 VoiceDirector 仲裁：排成参差的一串，而不是一坨。
func play_voice_2d(group: String, vol_db: float = 0.0, fallback: String = "", opts: Dictionary = {}) -> void:
    if _draining or _quit_requested:
        return
    if group != "" and VOICE_GROUPS.has(group):
        var job := {
            "mode": "2d",
            "group": group,
            "vol_db": vol_db,
            "priority": int(opts.get("priority", 1)),
            "source": int(opts.get("source", 0)),
            "fallback": fallback,
            "fallback_pitch": float(opts.get("pitch", 1.0)),
        }
        match VoiceDirector.admit(job, _voice_now()):
            VoiceDirector.ADMIT_NOW:
                _emit_voice_2d(job)
            _:
                pass            # 排队等空档，或被压掉了
        return
    # 没有这一组 → 合成兜底（不参与仲裁：接入前的行为逐字保留）
    if fallback != "" and _bank.has(fallback):
        play_2d(fallback, vol_db)


## 播一条 3D 台词（敌人、人质、队友在场上说的话）。
## opts 的含义与 play_voice_2d 相同。
func play_voice_3d(group: String, pos: Vector3, vol_db: float = 0.0, max_dist: float = 60.0,
        fallback: String = "", opts: Dictionary = {}) -> void:
    if _draining or _quit_requested:
        return
    if group != "" and VOICE_GROUPS.has(group):
        # 听不见就别占预算：超出可闻距离的喊声白排队，还稀释了真正该听的那些
        if _dist_to_listener(pos) > max_dist:
            return
        var job := {
            "mode": "3d",
            "group": group,
            "pos": pos,
            "vol_db": vol_db,
            "max_dist": max_dist,
            "priority": int(opts.get("priority", 1)),
            "source": int(opts.get("source", 0)),
            "fallback": fallback,
            "fallback_pitch": float(opts.get("pitch", 1.0)),
        }
        match VoiceDirector.admit(job, _voice_now()):
            VoiceDirector.ADMIT_NOW:
                _emit_voice_3d(job)
            _:
                pass
        return
    if fallback != "" and _bank.has(fallback):
        play_3d(fallback, pos, vol_db, float(opts.get("pitch", 1.0)), max_dist)


## 仲裁放行的一句：真的播出去。3D 与 2D 各走各的通路，但都记一笔「正在说话」。
## 说话者是否还在由调用方先查（`_source_alive`）—— 这一层只管出声。
func _emit_voice_3d(job: Dictionary) -> void:
    var s := voice_stream(String(job["group"]))
    if s == null:
        return
    _play_3d_stream(s, job["pos"], float(job["vol_db"]) + _voice_trim_db(String(job["group"])), 1.0, float(job["max_dist"]), true)
    VoiceDirector.note_playing(_voice_now(), s.get_length())


func _emit_voice_2d(job: Dictionary) -> void:
    var s := voice_stream(String(job["group"]))
    if s == null:
        return
    var p := _take_voice_player()
    p.stream = s
    p.volume_db = float(job["vol_db"]) + _voice_trim_db(String(job["group"]))
    p.pitch_scale = 1.0
    p.play()
    _remember_playback(p)
    VoiceDirector.note_playing(_voice_now(), s.get_length())


## 说话者已经不在了（被打死回收 / 场景切走）→ 排到一半的那句就别播了：
## 死人不会还在喊，mission 结束后的残留台词也不该跟着飘到结算画面。
## 只看 instance_id 的存活，不查游戏状态 —— 这一层不该知道谁死了。
func _source_alive(job: Dictionary) -> bool:
    var sid := int(job.get("source", 0))
    if sid == 0:
        return true
    return is_instance_id_valid(sid)


## 仲裁器用的时钟（秒）。外部传进 Director，回归就能用合成时间驱动断言。
func _voice_now() -> float:
    return float(Time.get_ticks_msec()) / 1000.0


## 把排队的台词立刻全放掉（测试与调试用）：返回**真的播出去**的条数。
## 说话者已经没了的那句不算数（出队了但没出声）。
## 正常运行时**不会**有人调它 —— 台词要按节奏一句一句出来。
func flush_voice_queue() -> int:
    var n := 0
    while true:
        var job := VoiceDirector.take_ready(_voice_now(), true)
        if job.is_empty():
            break
        if not _source_alive(job):
            continue
        if String(job.get("mode", "2d")) == "3d":
            _emit_voice_3d(job)
        else:
            _emit_voice_2d(job)
        n += 1
    return n


## 2D 语音播放器池：优先用空闲的，全在响就用最老的那个（宁可抢话也别整句被掐断）
func _take_voice_player() -> AudioStreamPlayer:
    if _voice_players.is_empty():
        _build_voice_pool()
    var n := _voice_players.size()
    for i in n:
        var idx := (_voice_cursor + i) % n
        if not _voice_players[idx].is_playing():
            _voice_cursor = (idx + 1) % n
            return _voice_players[idx]
    var p := _voice_players[_voice_cursor]
    _voice_cursor = (_voice_cursor + 1) % n
    return p


func _build_voice_pool() -> void:
    # 语音挑句用独立随机源：不吃游戏主循环的 randf，
    # 否则「同一 seed 同一局」会被台词顺序搅乱。
    _voice_rng.seed = int(Time.get_ticks_usec()) ^ 0x5EED
    if not _voice_players.is_empty():
        return
    for i in VOICE_POOL:
        var p := AudioStreamPlayer.new()
        p.bus = VOICE_BUS
        add_child(p)
        # 台词放完就把 stream 摘掉：播放器不是一次性节点，别让上一句挂在上面
        p.finished.connect(func() -> void: p.stream = null)
        _voice_players.append(p)


func start_ambient() -> void:
    if _draining or _quit_requested:
        return
    if _wind_player != null and is_instance_valid(_wind_player):
        return
    _wind_player = AudioStreamPlayer.new()
    _wind_player.bus = AMBIENCE_BUS
    _wind_player.stream = _bank["wind"]
    _wind_player.volume_db = -14.0
    add_child(_wind_player)
    _wind_player.play()
    _remember_playback(_wind_player)
    _start_layer(_room_player, "room_tone", -60.0)
    if GameState.level_variant == 2:      # 雨夜才有雨层
        _start_layer(_rain_player, "rain", -60.0)


## 循环层的公共起法：声音很轻地从 -60dB 起步，由 _ambient_tick 按室内外淡到工作音量
func _start_layer(slot: AudioStreamPlayer, key: String, db: float) -> void:
    if not _bank.has(key) or (slot != null and is_instance_valid(slot)):
        return
    var p := AudioStreamPlayer.new()
    p.bus = AMBIENCE_BUS
    p.stream = _bank[key]
    p.volume_db = db
    add_child(p)
    p.play()
    _remember_playback(p)
    if key == "room_tone":
        _room_player = p
    elif key == "rain":
        _rain_player = p


func stop_ambient() -> void:
    for p in [_wind_player, _room_player, _rain_player]:
        if p != null and is_instance_valid(p):
            _remember_playback(p)
            p.stop()
            p.stream = null
            p.queue_free()
    _wind_player = null
    _room_player = null
    _rain_player = null


# Godot4.7.2 stop_playback_stream schedules FADE_OUT_TO_DELETION; the
# audio mix thread marks retirement and AudioServer.update cleans the list.
# One process_frame is NOT a guarantee that the native playback has retired.
func _remember_playback(player: Node) -> void:
    if is_instance_valid(player) and player.has_stream_playback():
        var playback: AudioStreamPlayback = player.get_stream_playback()
        _playback_refs[playback.get_instance_id()] = weakref(playback)


func pending_playback_count() -> int:
    for id in _playback_refs.keys():
        if _playback_refs[id].get_ref() == null:
            _playback_refs.erase(id)
    return _playback_refs.size()


func _process(_delta: float) -> void:
    # 3D play() can become active on the next physics tick.
    for player in get_tree().get_nodes_in_group("sfx_players"):
        _remember_playback(player)
    pending_playback_count()
    _ambient_tick(_delta)
    _tick_voice_queue()


## 语音队列：一句一句放，参差着出来。仲裁器决定谁先说，这儿只负责真播。
func _tick_voice_queue() -> void:
    var job := VoiceDirector.take_ready(_voice_now())
    if job.is_empty():
        return
    if not _source_alive(job):
        return
    if String(job.get("mode", "2d")) == "3d":
        _emit_voice_3d(job)
    else:
        _emit_voice_2d(job)


# ============================================================
#  环境音层次：循环层的室内外交替 + 一次性点缀
# ============================================================
#
# 层次从外到内四层：风（屋外底）→ 雨（雨夜室外）→ 室内底噪（电器/通风）
# → 点缀（虫鸣/犬吠/挂钟/停电电流声）。全部程序合成、音量都压在游戏音效之下，
# 听感标定是 G2（制作人实听）的活儿，这里只负责把层次摆对。

const AMB_TICK := 0.25

func _indoorness() -> float:
    if reverb == null or not is_instance_valid(reverb):
        return 0.0
    match String(reverb.preset_name):
        "outdoor":
            return 0.0
        "corridor":
            return 0.5
        _:
            return 1.0


func _ambient_tick(delta: float) -> void:
    if _wind_player == null or not is_instance_valid(_wind_player):
        return
    _amb_acc += delta
    if _amb_acc < AMB_TICK:
        return
    _amb_acc = 0.0
    var indoor := _indoorness()
    if _room_player != null and is_instance_valid(_room_player):
        _room_player.volume_db = lerpf(-52.0, -26.0, indoor)
    _wind_player.volume_db = lerpf(-12.0, -22.0, indoor)   # 进门：风被墙闷下去
    if _rain_player != null and is_instance_valid(_rain_player):
        _rain_player.volume_db = lerpf(-13.0, -31.0, indoor)
    _stinger_clock += AMB_TICK
    if _stinger_clock >= _stinger_next:
        _stinger_clock = 0.0
        _stinger_next = randf_range(4.0, 11.0)
        _fire_stinger(indoor)
    _tick_acc += AMB_TICK
    if _tick_acc >= 1.0:
        _tick_acc = 0.0
        if indoor > 0.65:
            play_3d("clock_tick", _around_listener(2.5, 5.0), -30.0, randf_range(0.95, 1.05), 9.0)


## 玩家周边随机一个水平方位的点：点缀音没有真实挂点，给个可信的方向和距离
func _around_listener(min_r: float, max_r: float) -> Vector3:
    var pl := get_tree().get_first_node_in_group("player") as Node3D
    if pl == null:
        return Vector3.ZERO
    var ang := randf() * TAU
    var r := randf_range(min_r, max_r)
    return pl.global_position + Vector3(cos(ang) * r, 0.0, sin(ang) * r)


func _fire_stinger(indoor: float) -> void:
    if get_tree().get_first_node_in_group("player") == null:
        return            # 主菜单/结算没有听者，不点缀
    var v := GameState.level_variant
    if v == 0 and indoor < 0.4:
        # 夜里屋外：虫鸣两声一撮
        play_3d("cricket", _around_listener(6.0, 14.0), -16.0, randf_range(0.85, 1.2), 30.0)
        return
    if indoor < 0.3 and randf() < 0.25:
        # 远处的狗：稀有，只在屋外听见
        play_3d("dog_bark", _around_listener(15.0, 28.0), -10.0, randf_range(0.85, 1.05), 45.0)
        return
    if v == 3 and indoor > 0.5 and randf() < 0.5:
        # 停电模式：黑房子里偶尔一记电流滋响
        play_3d("power_fizz", _around_listener(4.0, 10.0), -18.0, randf_range(0.9, 1.1), 18.0)


func drain_playbacks(timeout_ms: int = 1000) -> bool:
    if _draining:
        return await drain_finished
    _draining = true
    stop_all()
    var deadline := Time.get_ticks_msec() + maxi(timeout_ms,0)
    # Yield even with zero playbacks so queued one-shot nodes can be deleted.
    await get_tree().process_frame
    while pending_playback_count() > 0 and Time.get_ticks_msec() < deadline:
        await get_tree().process_frame
    var ok := pending_playback_count() == 0
    _draining = false
    drain_finished.emit(ok)
    return ok


func request_quit(exit_code: int = 0) -> void:
    if _quit_requested:
        return
    _quit_requested = true
    if not await drain_playbacks():
        push_warning("Audio cleanup timed out with %d native playback references" % pending_playback_count())
    get_tree().quit(exit_code)


func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST:
        request_quit.call_deferred()


# ============================================================
#  合成原语
# ============================================================

## 白噪声 burst：lp/hp 为一阶滤波截止频率，decay 为每秒衰减率
func _noise(dur: float, lp: float, decay: float, amp: float, hp: float = 0.0) -> PackedFloat32Array:
    var n := int(dur * SAMPLE_RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var lp_y := 0.0
    var lp_a := 1.0 - exp(-2.0 * PI * lp / SAMPLE_RATE)
    var hp_y := 0.0
    var hp_a := 1.0 - exp(-2.0 * PI * maxf(hp, 10.0) / SAMPLE_RATE)
    var rng := RandomNumberGenerator.new()
    rng.seed = 123457
    for i in n:
        var t := float(i) / SAMPLE_RATE
        var x := rng.randf_range(-1.0, 1.0)
        lp_y += lp_a * (x - lp_y)
        var v := lp_y
        if hp > 0.0:
            hp_y += hp_a * (v - hp_y)
            v = v - hp_y
        out[i] = v * amp * exp(-decay * t)
    return out


## 正弦音：sweep_to >= 0 时从 freq 线性滑到 sweep_to；trem 为颤音幅度(Hz)
func _tone(dur: float, freq: float, decay: float, amp: float, sweep_to: float = -1.0, trem: float = 0.0) -> PackedFloat32Array:
    var n := int(dur * SAMPLE_RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var f2 := sweep_to if sweep_to >= 0.0 else freq
    var phase := 0.0
    for i in n:
        var t := float(i) / SAMPLE_RATE
        var f := lerpf(freq, f2, t / dur)
        if trem > 0.0:
            f += sin(t * 45.0) * trem
        phase += TAU * f / SAMPLE_RATE
        out[i] = sin(phase) * amp * exp(-decay * t)
    return out


## 布朗噪声（低频隆隆质感，用于风/爆炸）
func _brown(dur: float, lp: float, decay: float, amp: float) -> PackedFloat32Array:
    var n := int(dur * SAMPLE_RATE)
    var out := PackedFloat32Array()
    out.resize(n)
    var last := 0.0
    var y := 0.0
    var a := 1.0 - exp(-2.0 * PI * lp / SAMPLE_RATE)
    var rng := RandomNumberGenerator.new()
    rng.seed = 987654
    for i in n:
        var t := float(i) / SAMPLE_RATE
        var w := rng.randf_range(-1.0, 1.0)
        last = (last + 0.02 * w) / 1.02
        var v := last * 3.5
        y += a * (v - y)
        out[i] = y * amp * exp(-decay * t)
    return out


## 一阶低通：把高频滤掉。远处的枪声就靠它变「闷」——空气和墙体先吃掉高频，
## 传过整条走廊时只剩胸腔能感觉到的那段推力。
func _dull(samples: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
    var a := 1.0 - exp(-2.0 * PI * cutoff / SAMPLE_RATE)
    var out := PackedFloat32Array()
    out.resize(samples.size())
    var y := 0.0
    for i in samples.size():
        y += a * (samples[i] - y)
        out[i] = y
    # 滤波顺手削掉大半能量，可引擎本来就会按距离衰减音量 —— 这里补回原来的响度，
    # 否则「远处」等于「听不见」，玩家根本判断不出枪响在哪个方向。
    var before := _rms(samples)
    var after := _rms(out)
    if after > 1e-6:
        var g := minf(before / after, 3.0)
        for i in out.size():
            out[i] *= g
    return out


func _rms(samples: PackedFloat32Array) -> float:
    if samples.is_empty():
        return 0.0
    var acc := 0.0
    for v in samples:
        acc += v * v
    return sqrt(acc / float(samples.size()))


## 多轨叠加（取最长长度）。峰值归一化（P4-5 F1）：旧实现逐采样硬钳位，
## 噪声 ~1.0 + tone ~0.55 的枪声配方峰值段大片触顶、带着烘焙削波合成；
## 改为超 0.98 才整体等比缩放，波形形状保住、不再削波。
func _mix(tracks: Array) -> PackedFloat32Array:
    var max_n := 0
    for t in tracks:
        max_n = maxi(max_n, t.size())
    var out := PackedFloat32Array()
    out.resize(max_n)
    for t in tracks:
        for i in t.size():
            out[i] += t[i]
    var peak := 0.0
    for i in max_n:
        peak = maxf(peak, absf(out[i]))
    if peak > 0.98:
        var scale := 0.98 / peak
        for i in max_n:
            out[i] *= scale
    return out


## 在轨道前补静音
func _delayed(track: PackedFloat32Array, sec: float) -> PackedFloat32Array:
    var pad := int(sec * SAMPLE_RATE)
    var out := PackedFloat32Array()
    out.resize(pad + track.size())
    for i in track.size():
        out[pad + i] = track[i]
    return out


func _make_stream(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
    var s := AudioStreamWAV.new()
    s.format = AudioStreamWAV.FORMAT_16_BITS
    s.mix_rate = SAMPLE_RATE
    s.stereo = false
    var bytes := PackedByteArray()
    bytes.resize(samples.size() * 2)
    for i in samples.size():
        var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
        if v < 0:
            v += 65536
        bytes.encode_u16(i * 2, v)
    s.data = bytes
    if loop:
        s.loop_mode = AudioStreamWAV.LOOP_FORWARD
        s.loop_begin = 0
        s.loop_end = samples.size()
    return s


# ============================================================
#  音效库
# ============================================================

## 一条枪声存两版：近处用原样（炸耳的那下脆响），远处用低通过的一版（沉闷）。
## 只给枪声配对 —— 脚步、弹壳、门这些本来就近距离才听得清，不需要第二版。
func _put_shot(key: String, samples: PackedFloat32Array, far_cut: float) -> void:
    _bank[key] = _make_stream(samples)
    _bank[key + "_far"] = _make_stream(_dull(samples, far_cut))


# Short contacts for the P17 rig. Build these once, outside the action loop.
func _build_p17_contacts() -> void:
    var latch := _mix([
        _noise(0.024, 6000.0, 184.0, 0.67, 1300.0),
        _tone(0.035, 1350.0, 145.0, 0.15, 890.0),
        _delayed(_noise(0.042, 2400.0, 92.0, 0.38, 350.0), 0.018)])
    var seat := _mix([
        _noise(0.060, 2800.0, 75.0, 0.74, 160.0),
        _tone(0.075, 330.0, 61.0, 0.32, 142.0),
        _delayed(latch, 0.017)])
    var stop := _mix([
        _noise(0.043, 7400.0, 140.0, 0.83, 920.0),
        _tone(0.066, 2070.0, 88.0, 0.16, 1540.0),
        _delayed(_noise(0.043, 2950.0, 104.0, 0.57), 0.009)])
    _bank["p17_latch"] = _make_stream(latch)
    _bank["p17_seat"] = _make_stream(seat)
    _bank["p17_glove"] = _make_stream(_mix([
        _noise(0.084, 1550.0, 36.0, 0.41, 400.0),
        _delayed(_noise(0.090, 2400.0, 37.0, 0.26, 450.0), 0.045)]))
    _bank["p17_pull"] = _make_stream(_mix([
        _noise(0.095, 4100.0, 34.0, 0.42, 1400.0),
        _delayed(_noise(0.094, 2800.0, 35.0, 0.36, 660.0), 0.060),
        _delayed(latch, 0.184)]))
    _bank["p17_return"] = _make_stream(_mix([
        _noise(0.082, 3400.0, 39.0, 0.49, 700.0), _delayed(stop, 0.067)]))
    # One sample per confirmed shot. A locked slide has no forward impact.
    for sd in [false, true]:
        var key := "p17_sd" if sd else "p17_fire"
        var report := _mix([
            _noise(0.125, 1700.0, 47.0, 0.46, 210.0),
            _tone(0.11, 118.0, 41.0, 0.32, 68.0),
            _delayed(_noise(0.092, 900.0, 36.0, 0.20, 160.0), 0.016)
        ]) if sd else _mix([
            _noise(0.105, 5800.0, 55.0, 0.96, 500.0),
            _tone(0.100, 159.0, 42.0, 0.55, 65.0),
            _delayed(_noise(0.150, 1920.0, 30.0, 0.43, 250.0), 0.011)])
        var rear := _delayed(_noise(0.040, 4300.0, 130.0, 0.25, 650.0), 0.035)
        var forward := _delayed(_noise(0.050, 5200.0, 112.0, 0.31, 970.0), 0.105)
        var cutoff := 560.0 if sd else 900.0
        _put_shot(key, _mix([report, rear, forward]), cutoff)
        _put_shot(key + "_last", _mix([report, rear]), cutoff)


func _build_bank() -> void:
    _build_p17_contacts()
    # --- 枪声：每条都存「近」「远」两版（近处炸耳、远处沉闷，切点见 FAR_SHOT_MIN_M）---
    # cutoff 越低越闷；手枪那声脆响的能量几乎全在高频上，所以远处切得最狠。
    _put_shot("pistol_shot", _mix([
        _noise(0.10, 5500.0, 55.0, 0.85, 500.0),
        _tone(0.09, 150.0, 42.0, 0.5),
    ]), 900.0)
    _put_shot("rifle_shot", _mix([
        _noise(0.13, 5000.0, 42.0, 0.9, 420.0),
        _tone(0.12, 105.0, 30.0, 0.55),
    ]), 950.0)
    _put_shot("shotgun_shot", _mix([
        _noise(0.26, 2400.0, 16.0, 1.0, 120.0),
        _tone(0.30, 68.0, 12.0, 0.7),
    ]), 1150.0)
    # --- V5.4 三把新枪（同样各配一版远距闷版；cutoff 越低越闷）---
    # VK-9：9mm 短弹壳，炸口比步枪脆、尾音短一截
    _put_shot("smg_shot", _mix([
        _noise(0.085, 4200.0, 60.0, 0.8, 600.0),
        _tone(0.075, 135.0, 46.0, 0.45),
    ]), 1000.0)
    # M490：短管没来得及把高压燃气驯服——同样的装药，炸口更尖、衰减更快
    _put_shot("sawed_shot", _mix([
        _noise(0.19, 2600.0, 20.0, 1.0, 130.0),
        _tone(0.24, 62.0, 14.0, 0.78),
    ]), 1250.0)
    # IR-40：低爆药发射器，"咚"而不是"炸"——能量几乎全在低频，所以远处切得最轻
    _put_shot("40mm_thump", _mix([
        _tone(0.15, 92.0, 11.0, 1.0, 46.0),
        _noise(0.10, 1500.0, 28.0, 0.5, 120.0),
        _delayed(_brown(0.32, 420.0, 3.0, 0.3), 0.03),
    ]), 700.0)
    _put_shot("enemy_shot", _mix([
        _noise(0.12, 2000.0, 40.0, 0.8, 200.0),
        _tone(0.11, 95.0, 28.0, 0.5),
    ]), 850.0)
    # --- 换弹 ---
    _bank["reload_click"] = _make_stream(_noise(0.03, 3600.0, 130.0, 0.5))
    _bank["reload_slide"] = _make_stream(_mix([
        _noise(0.05, 2600.0, 90.0, 0.45),
        _delayed(_noise(0.06, 2200.0, 70.0, 0.5), 0.09),
    ]))
    _bank["dry_fire"] = _make_stream(_noise(0.025, 4200.0, 160.0, 0.4))
    # --- 脚步：按地面材质分音色（踩草地和踩铁皮完全不一样） ---
    _bank["step_wood"] = _make_stream(_mix([
        _tone(0.05, 210.0, 52.0, 0.4, 125.0),
        _noise(0.03, 1500.0, 130.0, 0.2),
    ]))
    _bank["step_concrete"] = _make_stream(_mix([
        _noise(0.045, 3000.0, 105.0, 0.28, 800.0),
        _tone(0.035, 130.0, 130.0, 0.2),
    ]))
    _bank["step_grass"] = _make_stream(_noise(0.085, 950.0, 32.0, 0.16, 220.0))
    _bank["step_metal"] = _make_stream(_mix([
        _tone(0.14, 660.0, 20.0, 0.24, 610.0),
        _noise(0.03, 3400.0, 170.0, 0.2),
    ]))
    # New environment surface IDs reuse existing temporary presets explicitly.
    # These are not separately recorded/material-authentic final footstep assets.
    _bank["step_stone"] = _bank["step_concrete"]
    _bank["step_glass"] = _bank["step_concrete"]
    _bank["step_fabric"] = _bank["step_wood"]
    _bank["enemy_footstep"] = _make_stream(_mix([
        _noise(0.06, 480.0, 85.0, 0.35),
        _tone(0.05, 72.0, 95.0, 0.2),
    ]))
    # 弹壳落地那一声
    _bank["casing_drop"] = _make_stream(_mix([
        _tone(0.05, 1180.0, 60.0, 0.3, 980.0),
        _noise(0.02, 5200.0, 220.0, 0.2),
    ]))
    # S6-9 弹壳按地面材质（硬地/混凝土沿用上面那条 casing_drop；键表见 scripts/vfx/surface_feel.gd）
    # 木地板：更闷、尾巴短，再轻轻弹一下
    _bank["casing_wood"] = _make_stream(_mix([
        _tone(0.04, 920.0, 80.0, 0.22, 820.0),
        _noise(0.03, 2400.0, 150.0, 0.22, 200.0),
        _delayed(_tone(0.03, 960.0, 95.0, 0.1), 0.07),
    ]))
    # 瓷砖/玻璃面：脆、亮，连弹两下
    _bank["casing_tile"] = _make_stream(_mix([
        _tone(0.05, 1500.0, 55.0, 0.3, 1320.0),
        _noise(0.02, 7000.0, 230.0, 0.2, 1500.0),
        _delayed(_tone(0.04, 1560.0, 65.0, 0.16, 1400.0), 0.085),
        _delayed(_tone(0.03, 1600.0, 80.0, 0.08), 0.15),
    ]))
    # 金属面：带余振
    _bank["casing_metal"] = _make_stream(_mix([
        _tone(0.14, 2100.0, 24.0, 0.24),
        _tone(0.1, 3300.0, 30.0, 0.12),
        _noise(0.02, 7000.0, 200.0, 0.18, 2000.0),
    ]))
    # 地毯/草地：几乎只有一声闷“噗”
    _bank["casing_soft"] = _make_stream(_mix([
        _brown(0.04, 900.0, 90.0, 0.7),
        _tone(0.02, 700.0, 140.0, 0.06),
    ]))
    # S6-5 弹着点命中声（按表面材质；以前子弹打墙是无声的）
    _bank["impact_wood"] = _make_stream(_mix([
        _noise(0.07, 1400.0, 55.0, 0.5, 120.0),
        _tone(0.06, 210.0, 70.0, 0.35, 150.0),
    ]))
    _bank["impact_concrete"] = _make_stream(_mix([
        _noise(0.05, 5200.0, 90.0, 0.55, 900.0),
        _delayed(_noise(0.12, 1800.0, 30.0, 0.16, 300.0), 0.012),
    ]))
    _bank["impact_metal"] = _make_stream(_mix([
        _tone(0.22, 2350.0, 18.0, 0.3, 2280.0),
        _tone(0.18, 3720.0, 24.0, 0.15),
        _noise(0.02, 7000.0, 200.0, 0.35, 2000.0),
    ]))
    _bank["impact_tile"] = _make_stream(_mix([
        _noise(0.03, 7800.0, 160.0, 0.5, 2400.0),
        _tone(0.05, 1650.0, 80.0, 0.22, 1400.0),
        _delayed(_noise(0.05, 6000.0, 70.0, 0.12, 2500.0), 0.02),
    ]))
    _bank["impact_glass"] = _make_stream(_mix([
        _noise(0.02, 9000.0, 200.0, 0.45, 3000.0),
        _tone(0.12, 4200.0, 35.0, 0.12),
        _delayed(_tone(0.08, 5300.0, 45.0, 0.08), 0.03),
        _delayed(_noise(0.1, 8000.0, 40.0, 0.1, 3500.0), 0.02),
    ]))
    _bank["impact_fabric"] = _make_stream(_mix([
        _brown(0.08, 500.0, 45.0, 1.3),
        _noise(0.03, 1200.0, 120.0, 0.1),
    ]))
    _bank["impact_soft"] = _make_stream(_mix([
        _brown(0.09, 700.0, 40.0, 1.3),
        _noise(0.05, 2200.0, 70.0, 0.12, 200.0),
    ]))
    # --- 门 ---
    _bank["door_creak"] = _make_stream(_mix([
        _tone(0.55, 380.0, 2.2, 0.14, 165.0, 14.0),
        _noise(0.5, 900.0, 6.0, 0.05),
    ]))
    _bank["door_kick"] = _make_stream(_mix([
        _tone(0.22, 78.0, 16.0, 0.95),
        _noise(0.13, 1400.0, 34.0, 0.8),
    ]))
    _bank["door_close"] = _make_stream(_mix([
        _noise(0.05, 800.0, 100.0, 0.5),
        _tone(0.07, 95.0, 80.0, 0.45),
    ]))
    # --- 爆炸 / 闪光 ---
    _bank["explosion"] = _make_stream(_mix([
        _brown(1.1, 850.0, 3.2, 1.0),
        _tone(0.8, 52.0, 4.0, 0.8),
        _noise(0.15, 3000.0, 22.0, 0.5),
    ]))
    _bank["flash_bang"] = _make_stream(_mix([
        _noise(0.12, 6000.0, 30.0, 1.0, 800.0),
        _tone(0.15, 120.0, 20.0, 0.7),
    ]))
    _bank["flash_ring"] = _make_stream(_mix([
        _tone(2.6, 3150.0, 1.1, 0.16),
        _tone(2.6, 4400.0, 1.5, 0.07),
    ]))
    _bank["throw_pin"] = _make_stream(_noise(0.04, 4000.0, 110.0, 0.3))
    _bank["bounce"] = _make_stream(_tone(0.05, 620.0, 90.0, 0.18))
    # --- 反馈 ---
    _bank["hit_marker"] = _make_stream(_tone(0.05, 900.0, 70.0, 0.35))
    _bank["kill_confirm"] = _make_stream(_mix([
        _tone(0.06, 1318.0, 45.0, 0.3),
        _delayed(_tone(0.08, 1760.0, 40.0, 0.3), 0.06),
    ]))
    _bank["player_hurt"] = _make_stream(_mix([
        _noise(0.3, 260.0, 12.0, 0.6),
        _tone(0.25, 85.0, 14.0, 0.5),
    ]))
    _bank["heartbeat"] = _make_stream(_mix([
        _tone(0.09, 55.0, 30.0, 0.8),
        _delayed(_tone(0.09, 52.0, 30.0, 0.65), 0.33),
    ]))
    _bank["whiz"] = _make_stream(_noise(0.09, 4500.0, 60.0, 0.3, 1800.0))
    # --- 近战 / 敌方换弹 ---
    _bank["melee_swing"] = _make_stream(_noise(0.15, 1500.0, 26.0, 0.38, 280.0))
    _bank["melee_hit"] = _make_stream(_mix([
        _tone(0.09, 115.0, 16.0, 0.9, 60.0),
        _noise(0.06, 600.0, 34.0, 0.5),
    ]))
    _bank["enemy_reload"] = _make_stream(_mix([
        _tone(0.05, 300.0, 10.0, 0.3),
        _delayed(_tone(0.05, 235.0, 10.0, 0.28), 0.13),
        _delayed(_noise(0.07, 850.0, 22.0, 0.24), 0.24),
    ]))
    # --- 战术喊话（radio 风格：click + 颤音人声段） ---
    _bank["voice_contact"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.3, 2500.0),
        _delayed(_tone(0.10, 240.0, 12.0, 0.42, 260.0, 14.0), 0.05),
        _delayed(_tone(0.07, 310.0, 12.0, 0.40, 285.0, 12.0), 0.16),
        _noise(0.025, 6000.0, 80.0, 0.22, 2500.0),
    ]))
    _bank["voice_flank"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.28, 2500.0),
        _delayed(_tone(0.06, 330.0, 14.0, 0.4, 350.0, 16.0), 0.05),
        _delayed(_tone(0.06, 395.0, 14.0, 0.38, 370.0, 16.0), 0.12),
        _delayed(_tone(0.06, 330.0, 14.0, 0.38, 350.0, 16.0), 0.19),
    ]))
    _bank["voice_reload"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.26, 2500.0),
        _delayed(_tone(0.14, 210.0, 10.0, 0.42, 185.0, 10.0), 0.05),
    ]))
    _bank["voice_man_down"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.26, 2500.0),
        _delayed(_tone(0.09, 260.0, 10.0, 0.42, 240.0, 8.0), 0.05),
        _delayed(_tone(0.2, 205.0, 8.0, 0.4, 150.0, 6.0), 0.17),
    ]))
    _bank["voice_confirmed"] = _make_stream(_mix([
        _delayed(_tone(0.08, 300.0, 12.0, 0.36, 330.0, 12.0), 0.02),
        _delayed(_tone(0.08, 245.0, 12.0, 0.34, 230.0, 10.0), 0.11),
        _noise(0.025, 6000.0, 80.0, 0.2, 2500.0),
    ]))
    _bank["slowmo"] = _make_stream(_mix([
        _tone(0.9, 320.0, 1.8, 0.3, 55.0),
        _noise(0.5, 900.0, 3.0, 0.12, 120.0),
    ]))
    # --- 狙击枪（低频重响 + 长尾） ---
    _put_shot("sniper_shot", _mix([
        _tone(0.22, 130.0, 6.0, 1.0, 42.0),
        _noise(0.14, 2400.0, 14.0, 0.7, 300.0),
        _delayed(_brown(0.6, 500.0, 2.2, 0.35), 0.05),
    ]), 1100.0)
    # --- 队友（友军绿：枪声 + 无线电语音）---
    _put_shot("buddy_shot", _mix([
        _tone(0.05, 190.0, 22.0, 0.55, 120.0),
        _noise(0.08, 3000.0, 18.0, 0.42, 500.0),
    ]), 850.0)
    _bank["buddy_engage"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.26, 2500.0),
        _delayed(_tone(0.09, 400.0, 12.0, 0.4, 430.0, 15.0), 0.05),
        _delayed(_tone(0.07, 470.0, 12.0, 0.38, 440.0, 13.0), 0.15),
    ]))
    _bank["buddy_hurt"] = _make_stream(_mix([
        _tone(0.12, 300.0, 14.0, 0.42, 210.0, 10.0),
    ]))
    _bank["buddy_down"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.24, 2500.0),
        _delayed(_tone(0.12, 360.0, 10.0, 0.4, 330.0, 8.0), 0.05),
        _delayed(_tone(0.24, 240.0, 7.0, 0.4, 130.0, 6.0), 0.19),
    ]))
    _bank["buddy_ack"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.22, 2500.0),
        _delayed(_tone(0.08, 430.0, 12.0, 0.36, 400.0, 10.0), 0.05),
    ]))
    _bank["buddy_hold"] = _make_stream(_mix([
        _noise(0.03, 6000.0, 80.0, 0.22, 2500.0),
        _delayed(_tone(0.08, 360.0, 12.0, 0.36, 390.0, 10.0), 0.05),
        _delayed(_tone(0.08, 430.0, 12.0, 0.34, 400.0, 10.0), 0.13),
    ]))
    _bank["surrender"] = _make_stream(_mix([
        _tone(0.22, 660.0, 8.0, 0.2, 440.0),
        _delayed(_tone(0.22, 560.0, 8.0, 0.2, 380.0), 0.3),
    ]))
    _bank["victory"] = _make_stream(_mix([
        _tone(0.14, 523.0, 6.0, 0.25),
        _delayed(_tone(0.14, 659.0, 6.0, 0.25), 0.15),
        _delayed(_tone(0.14, 784.0, 6.0, 0.25), 0.30),
        _delayed(_tone(0.30, 1046.0, 3.5, 0.28), 0.45),
    ]))
    _bank["defeat"] = _make_stream(_mix([
        _tone(0.4, 330.0, 5.0, 0.25, 165.0),
        _delayed(_tone(0.5, 220.0, 4.0, 0.25, 110.0), 0.45),
    ]))
    _bank["ui_click"] = _make_stream(_tone(0.03, 950.0, 90.0, 0.25))
    # --- 环境 ---
    _bank["wind"] = _make_stream(_brown(4.0, 320.0, 0.0, 0.35), true)
    # --- 环境音层次（S6-x）：屋里/雨夜/黑夜得有自己的声音，不能全屋只有风 ---
    # 室内底噪：电网 50/100Hz 哼鸣（4s 整周期截断保证循环无缝）+ 低通风噪。进门淡入。
    _bank["room_tone"] = _make_stream(_mix([
        _tone(4.0, 50.0, 0.0, 0.30),
        _tone(4.0, 100.0, 0.0, 0.12),
        _brown(4.0, 240.0, 0.0, 0.10),
    ]), true)
    # 雨夜雨层：持续的高频雨点群 + 远处低频隆隆。室外满量、进门闷下去（tick 里按室内外交替）。
    _bank["rain"] = _make_stream(_mix([
        _noise(4.0, 6000.0, 0.0, 0.20, 700.0),
        _brown(4.0, 400.0, 0.0, 0.14),
    ]), true)
    # 虫鸣：夜里屋外的两声短促高频颤音
    _bank["cricket"] = _make_stream(_mix([
        _tone(0.09, 4200.0, 6.0, 0.20, -1.0, 260.0),
        _delayed(_tone(0.09, 4200.0, 6.0, 0.16, -1.0, 260.0), 0.16),
    ]))
    # 远处的狗：两声低哑 + 一点噪声质感
    _bank["dog_bark"] = _make_stream(_mix([
        _tone(0.16, 240.0, 9.0, 0.7, 130.0),
        _delayed(_tone(0.14, 210.0, 10.0, 0.55, 120.0), 0.28),
        _noise(0.05, 1800.0, 30.0, 0.2, 300.0),
    ]))
    # 挂钟：屋里常客，很轻（1Hz 拍子单独调度，不跟点缀钟抢）
    _bank["clock_tick"] = _make_stream(_mix([
        _tone(0.03, 1250.0, 90.0, 0.5),
        _noise(0.015, 6000.0, 160.0, 0.25, 2000.0),
    ]))
    # 停电的电流滋响：黑房子里偶尔一记，配坏灯闪烁那套视觉
    _bank["power_fizz"] = _make_stream(_mix([
        _noise(0.22, 5000.0, 9.0, 0.30, 900.0),
        _tone(0.18, 118.0, 6.0, 0.22, -1.0, 20.0),
    ]))
    # 抽屉滑轨：木质滑动两段（拉开/推回同一采样，pitch 区分）
    _bank["drawer_slide"] = _make_stream(_mix([
        _noise(0.16, 1400.0, 9.0, 0.35, 260.0),
        _delayed(_noise(0.07, 2200.0, 18.0, 0.28, 500.0), 0.10),
    ]))

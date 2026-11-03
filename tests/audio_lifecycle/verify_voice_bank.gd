extends Node3D
## 语音包（assets/voice）接入契约。
##
## 这套件守三件事：
## ① **表与磁盘对得上** —— audio_manager.gd 的 VOICE_GROUPS 是明写的，
##    磁盘上的 mp3 是真源；两边一旦漂移（改了条数没改表、或扔进来一个没登记的文件）
##    这里必须红。语音包作者是按 manifest.json 出的 27 组 155 条，数字写死做哨兵。
## ② **每个角色喊的每一句都喊得出来** —— enemy/buddy/player/hostage 用到的分组
##    必须都在包里，且分组名不能拼错（拼错 → 那句台词永远静默，运行时看不出来）。
## ③ **没有语音包也不能变哑** —— 分组缺失时走合成兜底，兜底键必须在合成音表里；
##    而且没有兜底时要真的安静（不凭空多出一声哔）。
##
## 完成标记：[VOICE-BANK] checks=N failed=N

const VOICE_DIR := "res://assets/voice"

var checks := 0
var failed := 0

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] " + label)
    else:
        print("  OK   " + label)


func _ready() -> void:
    _run.call_deferred()


func _run() -> void:
    # ---------- ① 表 ↔ 磁盘 ----------
    var groups: Dictionary = AudioManager.VOICE_GROUPS
    check(groups.size() == 27, "voice pack has 27 groups (manifest.json)")
    var declared_total := 0
    for g: String in groups.keys():
        declared_total += int(groups[g])
    check(declared_total == 155, "voice pack declares 155 lines total")

    var dir := DirAccess.open(VOICE_DIR)
    check(dir != null, "voice directory is reachable at " + VOICE_DIR)
    var on_disk := {}
    if dir != null:
        for f in dir.get_files():
            if f.ends_with(".mp3"):
                on_disk[f] = true
    check(on_disk.size() == 155, "155 mp3 files on disk (got %d)" % on_disk.size())

    for g: String in groups.keys():
        var n := int(groups[g])
        var missing := ""
        for i in range(1, n + 1):
            var f := "%s_%02d.mp3" % [g, i]
            if not on_disk.has(f):
                missing = f
                break
        check(missing == "", "group '%s' files %d..%d all present%s" % [g, 1, n, "" if missing == "" else " (missing " + missing + ")"])

    # 反向：磁盘上不许有没登记的文件（登记漏了 = 那一组永远不会被播到）
    var orphan := ""
    for f: String in on_disk.keys():
        var stem := f.get_basename()
        var cut := stem.rfind("_")
        if cut <= 0 or not stem.substr(cut + 1).is_valid_int():
            orphan = f
            break
        var g2 := stem.substr(0, cut)
        if not groups.has(g2):
            orphan = f
            break
    check(orphan == "", "every mp3 on disk belongs to a declared group%s" % ("" if orphan == "" else " (orphan " + orphan + ")"))

    # ---------- ② 每一组都真的能取到 ----------
    for g: String in groups.keys():
        check(AudioManager.has_voice_group(g), "group '%s' loads at least one line" % g)
        var s := AudioManager.voice_stream(g)
        check(s is AudioStreamMP3, "group '%s' resolves to an imported AudioStreamMP3" % g)

    # 随机挑选：同一个组连取多次不能永远是同一条
    var seen := {}
    for i in 40:
        var s := AudioManager.voice_stream("rifle_engage")
        if s != null:
            seen[s.get_instance_id()] = true
    check(seen.size() > 1, "voice lines are picked at random inside a group (%d distinct in 40 draws)" % seen.size())

    # ---------- ③ 角色侧接线 ----------
    for kind: int in Enemy.VOICE_GROUP.keys():
        var per: Dictionary = Enemy.VOICE_GROUP[kind]
        for semantic: String in per.keys():
            var g := String(per[semantic])
            check(g == "" or groups.has(g), "enemy kind %d semantic '%s' -> known group '%s'" % [kind, semantic, g])
    for semantic: String in Enemy.VOICE_FALLBACK.keys():
        var key := String(Enemy.VOICE_FALLBACK[semantic])
        check(key == "" or AudioManager.has_key(key), "enemy semantic '%s' fallback key '%s' exists in the synth bank" % [semantic, key])

    for g in ["buddy_engage", "buddy_hurt", "buddy_down", "buddy_hold", "buddy_ack", "buddy_contact"]:
        check(groups.has(g), "buddy uses existing group '%s'" % g)
    for g in ["player_threat", "player_order", "player_report"]:
        check(groups.has(g), "player uses existing group '%s'" % g)
    for g in ["hostage_calm", "hostage_hurt"]:
        check(groups.has(g), "hostage uses existing group '%s'" % g)

    # ---------- ④ 兜底路径 ----------
    AudioManager.play_voice_2d("no_such_group", -6.0, "voice_contact")
    check(AudioManager._ui_player.stream != null, "missing group falls back to the synth bank line")
    AudioManager.stop_all()
    await get_tree().process_frame
    AudioManager.play_voice_2d("no_such_group", -6.0, "")
    check(AudioManager._ui_player.stream == null, "missing group without fallback stays silent")
    AudioManager.play_voice_2d("", -6.0, "voice_contact")
    check(AudioManager._ui_player.stream != null, "empty group still falls back")
    AudioManager.stop_all()

    # ---------- ④b 响度增益表覆盖（P4-5）：每组有 trim、无孤儿、值在合理带 ----------
    # 响度数值本身由 tools/measure_voice_loudness.py 对表（ffmpeg 实测），这里守结构。
    var trims: Dictionary = AudioManager.VOICE_GROUP_TRIM_DB
    for g: String in groups.keys():
        check(trims.has(g), "loudness trim covers group " + g)
        if trims.has(g):
            var t := float(trims[g])
            check(t >= -16.0 and t <= 0.0, "trim in sane band for " + g)
    for g: String in trims.keys():
        check(groups.has(g), "no orphan loudness trim " + g)

    # ---------- ⑤ 2D 语音池：台词不能全挤在一个播放器上 ----------
    check(AudioManager._voice_players.size() == AudioManager.VOICE_POOL, "2D voice pool has VOICE_POOL players")
    var ids := {}
    for i in 3:
        ids[AudioManager._take_voice_player().get_instance_id()] = true
    check(ids.size() >= 2, "concurrent lines use different pool players (%d distinct of 3)" % ids.size())

    # ---------- ⑥ 3D 语音走的是真人采样 ----------
    VoiceDirector.reset()
    AudioManager.play_voice_3d("rifle_engage", Vector3.ZERO, -6.0, 26.0, "voice_contact")
    # 台词进仲裁队列，不是立刻出声 —— 这里显式把队列放掉再数
    check(AudioManager.flush_voice_queue() == 1, "one queued 3D line is released on flush")
    var players := get_tree().get_nodes_in_group("sfx_players")
    var voiced := 0
    for p in players:
        if p is AudioStreamPlayer3D and (p as AudioStreamPlayer3D).stream is AudioStreamMP3:
            voiced += 1
    check(voiced == 1, "3D voice creates one spatial player carrying an mp3 (got %d)" % voiced)

    # ---------- ⑦ 敌人接线端到端：真的 Enemy 喊出来就该是真人采样 ----------
    # 先把上一段的播放器收干净，否则计数会叠（3D 播放器要等 finished 才释放）
    AudioManager.stop_all()
    await get_tree().process_frame

    # RIFLE 的「接敌」有专属台词 → mp3
    var foe := Enemy.new()
    foe.kind = Enemy.Kind.RIFLE
    foe._say("contact", Vector3.ZERO, -6.0, 26.0)
    AudioManager.flush_voice_queue()
    await get_tree().process_frame
    var mp3_count := 0
    var wav_count := 0
    for p in get_tree().get_nodes_in_group("sfx_players"):
        if p is AudioStreamPlayer3D:
            if (p as AudioStreamPlayer3D).stream is AudioStreamMP3:
                mp3_count += 1
            elif (p as AudioStreamPlayer3D).stream is AudioStreamWAV:
                wav_count += 1
    check(mp3_count == 1 and wav_count == 0, "RIFLE contact line is a real mp3 (mp3=%d wav=%d)" % [mp3_count, wav_count])

    # RUSH 没有「接敌」这句（留白）→ 退回合成哔声，而不是硬套 RIFLE 的嗓子
    AudioManager.stop_all()
    await get_tree().process_frame
    foe.kind = Enemy.Kind.RUSH
    foe._say("contact", Vector3.ZERO, -6.0, 26.0)
    await get_tree().process_frame
    mp3_count = 0
    wav_count = 0
    for p in get_tree().get_nodes_in_group("sfx_players"):
        if p is AudioStreamPlayer3D:
            if (p as AudioStreamPlayer3D).stream is AudioStreamMP3:
                mp3_count += 1
            elif (p as AudioStreamPlayer3D).stream is AudioStreamWAV:
                wav_count += 1
    check(mp3_count == 0 and wav_count == 1, "RUSH contact line stays on the synth fallback (mp3=%d wav=%d)" % [mp3_count, wav_count])
    foe.free()

    # ---------- ⑥b 合成音库量尺（P4-5 M1）：键集哨兵 + 每条峰值不触顶 ----------
    # 新配方入库即有参照：峰值 >0.99 说明配方在 _mix 归一化之外还有单轨触顶。
    check(AudioManager._bank.size() >= 71, "synth bank holds >=71 keys (%d)" % AudioManager._bank.size())
    for key: String in AudioManager._bank.keys():
        var st := AudioManager._bank[key] as AudioStreamWAV
        if st == null:
            continue
        var peak := 0.0
        var data := st.data
        if st.format == AudioStreamWAV.FORMAT_16_BITS:
            for i in range(0, data.size() - 1, 2):
                var v := absf(float(data.decode_s16(i)) / 32768.0)
                peak = maxf(peak, v)
        elif st.format == AudioStreamWAV.FORMAT_8_BITS:
            for i in data.size():
                peak = maxf(peak, absf(float(data[i]) - 128.0) / 128.0)
        check(peak <= 0.991, "bank peak sane: %s (%.3f)" % [key, peak])

    # ---------- ⑥ 混音地基（P4-5 F1/F2）：限幅在位 / 分轨总线 / _mix 不削波 / 发声上限 ----------
    var has_limiter := false
    for i in AudioServer.get_bus_effect_count(0):
        if AudioServer.get_bus_effect(0, i) is AudioEffectLimiter:
            has_limiter = true
    check(has_limiter, "master bus carries a limiter")
    check(AudioServer.get_bus_index(AudioManager.VOICE_BUS) >= 0, "voice bus exists")
    check(AudioServer.get_bus_index(AudioManager.AMBIENCE_BUS) >= 0, "ambience bus exists")
    check(AudioManager._voice_players[0].bus == AudioManager.VOICE_BUS, "voice pool rides the voice bus")
    var mixed: PackedFloat32Array = AudioManager._mix([PackedFloat32Array([1.0, -1.0]), PackedFloat32Array([0.55, -0.55])])
    check(absf(mixed[0]) <= 0.981 and absf(mixed[1]) <= 0.981, "_mix peak-normalizes instead of clipping")
    check(is_equal_approx(mixed[0], -mixed[1]), "_mix normalization keeps waveform shape")
    for i in AudioManager.MAX_CONCURRENT_3D + 6:
        AudioManager._play_3d_stream(AudioManager._bank["wind"], Vector3.ZERO, -20.0, 1.0, 60.0)
    var live3d := 0
    for n in get_tree().get_nodes_in_group("sfx_players"):
        if (n as AudioStreamPlayer3D).playing:
            live3d += 1
    check(live3d <= AudioManager.MAX_CONCURRENT_3D, "3d sfx concurrency capped (%d)" % live3d)
    for n in get_tree().get_nodes_in_group("sfx_players"):
        (n as AudioStreamPlayer3D).stop()
        (n as Node).queue_free()

    AudioManager.stop_all()
    await get_tree().process_frame
    # 退出前把原生播放引用等退休：播放器被摘掉不等于 playback 已经退休，
    # 漏了这步会在退出时留下 "N resources still in use"（引擎错误，门禁会红）。
    await AudioManager.drain_playbacks()
    await get_tree().process_frame
    print("[VOICE-BANK] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)

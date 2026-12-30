extends Node3D
## 语音仲裁契约：多个敌人同时开口时，别糊成一团。
##
## 这套件用**合成时间**驱动 VoiceDirector（时钟是外部传进去的），
## 所以断言不靠真实等待，不会飘。它守四件事：
##
## ① **同组连发压掉**：八个敌人同时喊「发现他们了！」，只放一句出去。
## ② **同源连发压掉**：一个敌人在冷却期内不接着说第二句。
## ③ **参差**：句子之间有最小间隔，不是一坨同时响。
## ④ **关键台词优先**：破门前摇/投降这类立即播；队列满了先丢 chatter。
##
## 完成标记：[VOICE-ARBITRATION] checks=N failed=N

var checks := 0
var failed := 0

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[FAIL] " + label)
    else:
        print("  OK   " + label)


## 造一条待播的台词请求（Director 只看 group / priority / source）
func _job(group: String, priority: int, source: int) -> Dictionary:
    return {"group": group, "priority": priority, "source": source}


func _ready() -> void:
    _run.call_deferred()


func _run() -> void:
    # ---------- ① 同组连发被压掉 ----------
    VoiceDirector.reset()
    var admitted := 0
    var dropped := 0
    for i in 8:
        var r := VoiceDirector.admit(_job("rifle_engage", 2, 1000 + i), 0.0)
        if r == VoiceDirector.ADMIT_QUEUED:
            admitted += 1
        elif r == VoiceDirector.ADMIT_DROPPED:
            dropped += 1
    check(admitted == 1, "8 enemies shouting the same line -> only 1 gets through (got %d)" % admitted)
    check(dropped == 7, "the other 7 are dropped as duplicates (got %d)" % dropped)
    check(int(VoiceDirector.stats()["queued"]) == 1, "queue holds exactly one line")

    # ---------- ② 同源连发被压掉 ----------
    VoiceDirector.reset()
    admitted = 0
    for i in 4:
        var r := VoiceDirector.admit(_job("grp_%d" % i, 1, 2000), 0.0)
        if r == VoiceDirector.ADMIT_QUEUED:
            admitted += 1
    check(admitted == 1, "one speaker gets one line per cooldown (got %d)" % admitted)

    # 冷却过去以后同一个源可以再说
    var r2 := VoiceDirector.admit(_job("grp_later", 1, 2000), VoiceDirector.SOURCE_COOLDOWN + 0.1)
    check(r2 == VoiceDirector.ADMIT_QUEUED, "the same speaker may speak again after the cooldown")

    # ---------- ③ 最小间隔：一句一句来 ----------
    VoiceDirector.reset()
    VoiceDirector.admit(_job("a", 1, 1), 0.0)
    VoiceDirector.admit(_job("b", 1, 2), 0.0)
    check(not VoiceDirector.take_ready(0.0).is_empty(), "the first queued line is ready right away")
    check(VoiceDirector.take_ready(VoiceDirector.MIN_GAP * 0.5).is_empty(),
        "the next line waits for the minimum gap (stagger, not a wall of sound)")
    check(not VoiceDirector.take_ready(VoiceDirector.MIN_GAP + 0.01).is_empty(),
        "the next line comes out once the gap has passed")

    # ---------- ④ 并发上限 ----------
    VoiceDirector.reset()
    VoiceDirector.admit(_job("x", 1, 1), 0.0)
    VoiceDirector.admit(_job("y", 1, 2), 0.0)
    VoiceDirector.admit(_job("z", 1, 3), 0.0)
    VoiceDirector.admit(_job("w", 1, 4), 0.0)
    var taken := 0
    var t := 0.0
    while taken < VoiceDirector.MAX_CONCURRENT:
        var job := VoiceDirector.take_ready(t, true)
        if job.is_empty():
            break
        VoiceDirector.note_playing(t, 2.0)   # 每句都还没说完
        taken += 1
    check(taken == VoiceDirector.MAX_CONCURRENT, "at most %d lines speak at once (got %d)" % [VoiceDirector.MAX_CONCURRENT, taken])
    check(VoiceDirector.take_ready(t + 0.1).is_empty(),
        "a further line waits while the concurrency budget is full")
    check(not VoiceDirector.take_ready(t + 2.5).is_empty(),
        "the budget frees up once the spoken lines end")

    # ---------- ⑤ 关键台词：立即播，且不受冷却限制 ----------
    VoiceDirector.reset()
    check(VoiceDirector.admit(_job("flush", 3, 1), 0.0) == VoiceDirector.ADMIT_NOW,
        "a critical line (telegraph / surrender) is spoken immediately")
    check(VoiceDirector.admit(_job("flush", 3, 2), 0.0) == VoiceDirector.ADMIT_NOW,
        "critical lines are not suppressed by the cooldown")
    check(int(VoiceDirector.stats()["queued"]) == 0, "critical lines do not enter the queue")
    # 关键台词不记账：不能压住同一个人的下一句，也不能让别人的同组台词被静音
    check(VoiceDirector.admit(_job("other", 1, 1), 0.0) == VoiceDirector.ADMIT_QUEUED,
        "a critical line does not silence the same speaker's next line")
    check(VoiceDirector.admit(_job("flush", 1, 2), 0.0) == VoiceDirector.ADMIT_QUEUED,
        "a critical line does not mute another speaker's line of the same group")

    # ---------- ⑥ 队列上限与溢出丢弃 ----------
    VoiceDirector.reset()
    for i in 20:
        VoiceDirector.admit(_job("g%02d" % i, 1, 5000 + i), 0.0)
    check(int(VoiceDirector.stats()["queued"]) <= VoiceDirector.QUEUE_MAX,
        "the queue never exceeds its cap (%d of %d)" % [int(VoiceDirector.stats()["queued"]), VoiceDirector.QUEUE_MAX])
    check(int(VoiceDirector.stats()["dropped"]) > 0, "overflow lines are dropped instead of piling up")

    # 队列满了以后，优先级更高的挤得进去，低的进不去
    VoiceDirector.reset()
    for i in VoiceDirector.QUEUE_MAX:
        VoiceDirector.admit(_job("q%02d" % i, 1, 6000 + i), 0.0)
    check(VoiceDirector.admit(_job("low", 1, 7000), 0.0) == VoiceDirector.ADMIT_DROPPED,
        "a low-priority line is refused when the queue is full")
    check(VoiceDirector.admit(_job("high", 3, 7001), 0.0) == VoiceDirector.ADMIT_NOW,
        "a critical line still gets through when the queue is full")

    # ---------- ⑦ 优先级插队 ----------
    VoiceDirector.reset()
    VoiceDirector.admit(_job("minor1", 1, 8001), 0.0)
    VoiceDirector.admit(_job("minor2", 1, 8002), 0.0)
    VoiceDirector.admit(_job("important", 2, 8003), 0.0)
    var first := VoiceDirector.take_ready(0.0)
    check(String(first.get("group", "")) == "important", "the important line speaks before the chatter (got %s)" % String(first.get("group", "")))

    # ---------- ⑧ 端到端：八个敌人同时开口，场上只有一句在响 ----------
    VoiceDirector.reset()
    # 说话者必须是**活的对象**：仲裁层会查 instance_id 的存活，
    # 死了的人不会还在喊（这里用真实的节点 id，不用假的数字）。
    var speakers: Array = []
    for i in 8:
        var n := Node.new()
        n.name = "Speaker%d" % i
        add_child(n)
        speakers.append(n)
    for i in 8:
        AudioManager.play_voice_3d("rifle_engage", Vector3.ZERO, -6.0, 26.0, "voice_contact",
            {"priority": 2, "source": (speakers[i] as Node).get_instance_id()})
    var flushed := AudioManager.flush_voice_queue()
    await get_tree().process_frame
    var mp3_players := 0
    for p in get_tree().get_nodes_in_group("sfx_players"):
        if p is AudioStreamPlayer3D and (p as AudioStreamPlayer3D).stream is AudioStreamMP3:
            mp3_players += 1
    check(flushed == 1, "8 simultaneous requests release exactly one line (got %d)" % flushed)
    check(mp3_players == 1, "only one voice player carries an mp3 in the world (got %d)" % mp3_players)

    # ---------- ⑨ 说话者没了，排到一半的那句不播 ----------
    AudioManager.stop_all()
    await get_tree().process_frame
    VoiceDirector.reset()
    var ghost := Node.new()
    add_child(ghost)
    AudioManager.play_voice_3d("rifle_engage", Vector3.ZERO, -6.0, 26.0, "voice_contact",
        {"priority": 2, "source": ghost.get_instance_id()})
    ghost.free()
    var ghost_flushed := AudioManager.flush_voice_queue()
    await get_tree().process_frame
    var ghost_players := 0
    for p in get_tree().get_nodes_in_group("sfx_players"):
        if p is AudioStreamPlayer3D and (p as AudioStreamPlayer3D).stream is AudioStreamMP3:
            ghost_players += 1
    check(ghost_flushed == 0, "a line whose speaker is gone is not spoken (got %d)" % ghost_flushed)
    check(ghost_players == 0, "no voice player is created for a gone speaker (got %d)" % ghost_players)

    AudioManager.stop_all()
    await get_tree().process_frame
    # 退出前等原生播放引用退休：播放器摘掉不等于 playback 已退休，
    # 漏这步会在退出时留下 "N resources still in use"（引擎错误，门禁会红）。
    await AudioManager.drain_playbacks()
    print("[VOICE-ARBITRATION] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)

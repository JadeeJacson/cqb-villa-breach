extends Node3D
## Bot 学习 P0 遥测契约（设计第 3/4 节）：
## ① 合成角色 + 事件喂记录器 → 读回 JSONL 断言格式与字段；
## ② 记录器开销实测（打印微秒数，不设感觉阈值，只断言有界）；
## ③ 样本数据（若存在）跑离线统计工具 → 断言产物存在且关键指标非空。
##
## 样本目录默认 user://telemetry_samples（由样本生成流程写入）；
## 可用 --telemetry-samples=<abs path> 覆盖。没有样本时第 ③ 段跳过并明确打印，
## 不冒充通过——样本缺失由 P0 施工流程负责补齐，套件只验已到手的账。
## 跑法：run_regression --suites telemetry；完成标记 [TELEMETRY]。

const Recorder = preload("res://scripts/telemetry/telemetry_recorder.gd")

var checks := 0
var failures := 0


func _ok(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failures += 1
    print("  OK   " if value else "[FAIL] ", label)


func _ready() -> void:
    var t := Timer.new()
    t.wait_time = 280.0
    t.one_shot = true
    t.timeout.connect(func() -> void:
        print("[TELEMETRY] checks=%d failed=%d WATCHDOG" % [checks, failures])
        AudioManager.request_quit(1))
    add_child(t)
    t.start()
    _run.call_deferred()


func _run() -> void:
    var out_path := OS.get_environment("CQB_TELEMETRY_VERIFY_OUT")
    if out_path == "":
        out_path = "user://telemetry_verify/sample.jsonl"

    # ---- ① 合成局：两个真角色（Enemy/Buddy 用最小实例）+ 全套事件 ----
    var rec: Node = Recorder.new()
    add_child(rec)
    rec.begin_round({
        "map_id": "verify", "map_index": 0, "mode": "sweep", "op": 0,
        "seed": 424242, "difficulty": 0, "output_path": out_path,
        "rooms": [{"id": "room.a", "floor_elev": 0.0, "bounds": [-5.0, 5.0, -5.0, 5.0]}],
        "cover_points": [{"id": "cover.1", "pos": [1.0, 0.0, 1.0]}],
    })
    var enemy := Enemy.new()
    enemy.position = Vector3(1, 0, 1)
    add_child(enemy)
    var buddy := Buddy.new()
    buddy.position = Vector3(-2, 0, -2)
    add_child(buddy)
    rec.bind_player(null)
    # 发现走 _process 采样太慢等：直接调内部采样两次（同一接口，样本即账）
    rec._discover()
    rec._sample()
    Recorder.evt("shot", {"shooter": Recorder.actor_id(enemy), "shooter_role": "enemy",
        "weapon": "ak", "pos": Recorder.v3(enemy.global_position), "target": "", "pellets": 1})
    Recorder.evt("hit", {"victim": Recorder.actor_id(buddy), "victim_role": "buddy",
        "attacker": Recorder.actor_id(enemy), "attacker_role": "enemy", "amount": 10.0,
        "part": "torso", "head": false, "hp_after": 110.0, "pos": Recorder.v3(buddy.global_position),
        "from_pos": Recorder.v3(enemy.global_position), "dist": 4.24, "shot_id": 7})
    Recorder.evt("hit", {"victim": Recorder.actor_id(enemy), "victim_role": "enemy",
        "attacker": Recorder.actor_id(buddy), "attacker_role": "buddy", "amount": 5.0,
        "part": "torso", "head": false, "hp_after": 95.0, "pos": Recorder.v3(enemy.global_position),
        "from_pos": Recorder.v3(buddy.global_position), "dist": 4.24, "shot_id": 8})
    Recorder.evt("first_contact", {"enemy": Recorder.actor_id(enemy),
        "pos": Recorder.v3(enemy.global_position), "target": Recorder.actor_id(buddy),
        "target_role": "buddy", "target_pos": Recorder.v3(buddy.global_position)})
    # 同一敌人第二次接敌必须被去重
    Recorder.evt("first_contact", {"enemy": Recorder.actor_id(enemy),
        "pos": Recorder.v3(enemy.global_position), "target": "", "target_role": "", "target_pos": []})
    Recorder.evt("throwable", {"throwable_kind": "flash", "pos": [0.0, 0.0, 0.0],
        "instigator": Recorder.actor_id(enemy), "instigator_role": "enemy"})
    Recorder.evt("objective", {"key": "verify_beat", "op": 0})
    rec._sample()
    rec.finish_round({"won": true, "reason": "", "time": 12.5, "kills": 1,
        "surrenders": 0, "arrests": 0, "shots_fired": 3, "shots_hit": 2, "rank": "A"})
    var overhead := int(rec.get("overhead_usec"))
    rec.queue_free()
    await get_tree().process_frame

    _ok(FileAccess.file_exists(out_path), "JSONL 已落盘: " + out_path)
    var lines := FileAccess.get_file_as_string(out_path).split("\n", false)
    _ok(lines.size() >= 8, "行数 >= 8（meta+样本+事件+round_end），实际 %d" % lines.size())
    var meta: Dictionary = JSON.parse_string(lines[0]) if lines.size() > 0 else {}
    _ok(String(meta.get("type", "")) == "meta" and String(meta.get("format", "")) == "cqb.telemetry",
        "首行是 cqb.telemetry 元数据")
    _ok(int(meta.get("seed", 0)) == 424242 and String(meta.get("map_id", "")) == "verify",
        "元数据带 seed 与 map_id")
    _ok(String(meta.get("profile_version", "")) == Recorder.PROFILE_VERSION, "元数据带 profile 版本占位")
    _ok((meta.get("rooms", []) as Array).size() == 1 and (meta.get("cover_points", []) as Array).size() == 1,
        "元数据带房间表与掩体点")
    var kinds := {}
    var samples := 0
    var sample_fields_ok := true
    var contact_mover := ""
    for i in range(1, lines.size()):
        var row: Dictionary = JSON.parse_string(lines[i])
        if String(row.get("type", "")) == "sample":
            samples += 1
            for key in ["t", "actor", "role", "pos", "floor", "yaw", "stance", "hp", "state", "room"]:
                if not row.has(key):
                    sample_fields_ok = false
            if String(row.get("room", "")) != "room.a":
                sample_fields_ok = false
        elif String(row.get("type", "")) == "event":
            kinds[String(row.get("kind", ""))] = int(kinds.get(String(row.get("kind", "")), 0)) + 1
            if String(row.get("kind", "")) == "first_contact":
                contact_mover = String(row.get("first_mover", ""))
    _ok(samples >= 4, "轨迹样本 >= 4（2 角色 x 2 轮），实际 %d" % samples)
    _ok(sample_fields_ok, "样本字段齐全且 room 按房间表命中 room.a")
    for kind in ["shot", "throwable", "objective", "round_end"]:
        _ok(int(kinds.get(kind, 0)) == 1, "事件 %s 恰一条" % kind)
    _ok(int(kinds.get("hit", 0)) == 2, "hit 两条（敌我各挨打一次）")
    _ok(int(kinds.get("first_contact", 0)) == 1, "first_contact 按敌人去重为一条")
    _ok(contact_mover == "player", "先手判定：该敌人先挨打（hit 在接敌前）→ player（实际 %s）" % contact_mover)
    _ok(overhead > 0, "记录开销有实测读数（%d us/局合成量级）" % overhead)

    # ---- ② 关闭开关口径：无 active 时 evt 空转不崩 ----
    Recorder.evt("shot", {"shooter": "nobody"})
    _ok(Recorder.active == null, "finish 后 active 已清，evt 空转安全")

    # ---- ③ 样本统计（有样本才验，不冒充） ----
    var samples_dir := ""
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--telemetry-samples="):
            samples_dir = arg.trim_prefix("--telemetry-samples=")
    if samples_dir == "":
        samples_dir = ProjectSettings.globalize_path("user://telemetry/villa")
    var jsonls: Array = []
    if DirAccess.dir_exists_absolute(samples_dir):
        for name in DirAccess.get_files_at(samples_dir):
            if name.ends_with(".jsonl"):
                jsonls.append(samples_dir.path_join(name))
    if jsonls.is_empty():
        print("[TELEMETRY-SAMPLES] none found at ", samples_dir, " -- section 3 skipped (not faked)")
    else:
        var tool := "res://tools/telemetry/build_heatmap.py"
        var out_dir := OS.get_environment("CQB_TELEMETRY_VERIFY_STATS")
        if out_dir == "":
            out_dir = ProjectSettings.globalize_path("user://telemetry_verify/stats")
        var args := [ProjectSettings.globalize_path(tool), "--out", out_dir]
        args.append_array(jsonls)
        var output: Array = []
        var code := OS.execute("python3", args, output, true)
        _ok(code == 0, "统计工具退出码 0（%s）" % (output[0] if output.size() > 0 else ""))
        var data_path := out_dir.path_join("heatmap_data.json")
        _ok(FileAccess.file_exists(data_path), "heatmap_data.json 已产出")
        if FileAccess.file_exists(data_path):
            var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_path))
            _ok(int(data.get("rounds", 0)) == jsonls.size(), "统计局数与样本文件数一致（%d）" % jsonls.size())
            var counts: Dictionary = data.get("event_counts", {})
            _ok(int(counts.get("shot", 0)) > 0 and int(counts.get("hit", 0)) > 0
                and int(counts.get("kill", 0)) > 0, "样本关键事件非空 shot/hit/kill（%s）" % str(counts))
            _ok(not (data.get("grid", {}) as Dictionary).get("combat_density", {}).is_empty(),
                "交火网格非空")
            _ok(FileAccess.file_exists(out_dir.path_join("heatmap_combat.png"))
                and FileAccess.file_exists(out_dir.path_join("heatmap_deaths.png"))
                and FileAccess.file_exists(out_dir.path_join("heatmap_dwell.png"))
                and FileAccess.file_exists(out_dir.path_join("heatmap_flow.png"))
                and FileAccess.file_exists(out_dir.path_join("heatmap_rooms.png"))
                and FileAccess.file_exists(out_dir.path_join("heatmap_cover.png")),
                "热力图 PNG 六件（五类图+流线）齐全")

    print("[TELEMETRY] checks=%d failed=%d" % [checks, failures])
    AudioManager.request_quit(0 if failures == 0 else 1)

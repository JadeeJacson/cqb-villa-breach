extends Node3D
## 诊断件（不进门禁）：量 TDM 机动风格的玩家弹道手感改动。
##   A) 散布法：腰射 / 半程 / 举到位，逐枪，并与 HUD 准星读同一个值
##   B) 真局整匣扫射：准星上抬曲线（0.5s/1.0s/匣尾峰值）+ 屏幕抖动峰值
##   C) 举枪连射时弹着是否严格沿准星走（压枪图已关）
## 跑法：Godot --headless --path . res://tests/tdm/probe_player_feel.tscn

const Style = preload("res://scripts/tdm/combat_style.gd")

const LOADOUTS := {
    "ak": ["ak", "m870", "p17"],
    "ar15": ["ar15", "m870", "p17"],
    "vk9": ["vk9", "m870", "p17"],
    "br01": ["br01", "m870", "p17"],
    "m870": ["ak", "m870", "p17"],
    "m490": ["ak", "m490", "p17"],
    "p17": ["ak", "m870", "p17"],
}

var rows: Array[Dictionary] = []


func _ready() -> void:
    _run.call_deferred()


func _sync(frames := 3) -> void:
    for _i in frames:
        await get_tree().physics_frame


func _run() -> void:
    await _probe_cone_table()
    await _probe_live_recoil()
    for r in rows:
        print("[FEEL] ", JSON.stringify(r))
    print("[FEEL-DONE] rows=%d" % rows.size())
    get_tree().quit(0)


func _match(style: String, loadout: Array) -> Node3D:
    var game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    game.config = {"time_limit": 600, "kill_limit": 99999, "map": "cargo",
        "style": style, "ai_level": "elite", "loadout": loadout}
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    return game if game.phase == "running" else null


## A) 散布法表（不依赖真局，用一个真 TdmPlayer 实例即可）
func _probe_cone_table() -> void:
    var game := await _match("mobile", ["ak", "m870", "p17"])
    if game == null:
        rows.append({"kind": "error", "where": "cone table match"})
        return
    var player: Node3D = game.player
    # 出生帧玩家在落地前，is_on_floor=false 会把滞空惩罚算进腰射：等它站稳再量
    for _i in 60:
        await get_tree().physics_frame
        if player.is_on_floor():
            break
    for gun in LOADOUTS.keys():
        var data: WeaponData = WeaponData.make(gun)
        for ads in [0.0, 0.5, 0.85, 0.95, 1.0]:
            for spd in [0.0, 5.0, 7.0]:
                player.weapon_mgr.ads_amount = ads
                player.velocity = Vector3(spd, 0.0, 0.0)
                rows.append({"kind": "cone", "style": "mobile", "gun": gun, "ads": ads,
                    "speed": spd, "hip": data.spread_hip_deg, "floor": player.is_on_floor(),
                    "bullet_deg": player.fire_spread(data, 99.0)})
    # 准星一致性只对「手上真拿着的枪」成立：current_spread_px 读的是 current().data
    for idx in 3:
        player.weapon_mgr.current_index = idx
        var held = player.weapon_mgr.current()
        for ads in [0.0, 0.5, 0.95, 1.0]:
            for spd in [0.0, 6.0]:
                player.weapon_mgr.ads_amount = ads
                player.velocity = Vector3(spd, 0.0, 0.0)
                await get_tree().physics_frame
                var bullet: float = player.fire_spread(held.data, 99.0)
                var reticle: float = player.weapon_mgr.current_spread_px() / 9.0
                rows.append({"kind": "reticle", "gun": String(held.data.id), "ads": ads,
                    "speed": spd, "bullet_deg": bullet, "reticle_deg": reticle,
                    "match": is_equal_approx(bullet, reticle)})
    player.velocity = Vector3.ZERO
    game.free()
    await _sync(1)


## B) 真局整匣扫射：上抬曲线 + 抖动
func _probe_live_recoil() -> void:
    for style in ["mobile", "classic"]:
        for gun in ["ak", "vk9", "p17", "m870"]:
            var game := await _match(style, LOADOUTS[gun])
            if game == null:
                rows.append({"kind": "error", "where": "recoil " + style + "/" + gun})
                return
            var player: Node3D = game.player
            var data: WeaponData = WeaponData.make(gun)
            player.weapon_mgr.current_index = WeaponData.slot_of(gun)
            await _sync(3)
            if style == "mobile":
                Input.action_press("aim")
                await _sync(30)
            var peak_pitch := 0.0
            var pitch_at := {}
            var peak_shake := 0.0
            # 半自动枪的开火沿走 _unhandled_input，Input.action_press 只改状态不产生事件，
            # 所以这里统一直接调 weapon_mgr 的开火入口：真实 try_fire + 真实后坐路径。
            for frame in int(2.6 * 60.0):
                await get_tree().physics_frame
                player.weapon_mgr._try_shoot()
                var w = player.weapon_mgr.current()
                if w.ammo_in_mag < 3:
                    w.ammo_in_mag = w.data.mag_size
                var pitch := rad_to_deg(float(player.get("_recoil_pitch")))
                peak_pitch = maxf(peak_pitch, pitch)
                peak_shake = maxf(peak_shake, float(player.get("_shake")))
                if frame == 30:
                    pitch_at["0.5s"] = pitch
                if frame == 60:
                    pitch_at["1.0s"] = pitch
            Input.action_release("aim")
            rows.append({"kind": "recoil", "style": style, "gun": gun,
                "rpm": data.rpm, "vert": data.recoil_vert, "horiz": data.recoil_horiz,
                "scale": 1.0 if style == "classic" else Style.mobile_recoil_vert(String(data.model_kind)),
                "peak_deg": peak_pitch, "at": pitch_at, "shake_peak": peak_shake,
                "pattern_on": player.spray_pattern_enabled(),
                "shots": player.weapon_mgr.current().spray_index})
            game.free()
            await _sync(2)

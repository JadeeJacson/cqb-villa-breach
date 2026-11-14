extends Node3D
## 压枪弹道表契约：首发零偏、同表恒定、连发爬升、停火归零。
## 纯函数真值 + weapon 状态机两段验。

const BallisticsRef = preload("res://scripts/tactics/ballistics.gd")

var checks := 0
var failed := 0


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func run() -> void:
    # 纯函数段
    check(BallisticsRef.pattern_offset("ak", 0) == Vector2.ZERO, "first shot zero bias")
    check(BallisticsRef.pattern_offset("ar15", 5) == BallisticsRef.pattern_offset("ar15", 5),
        "pattern deterministic")
    check(BallisticsRef.pattern_offset("ak", 5) != BallisticsRef.pattern_offset("ar15", 5),
        "per-weapon distinct patterns")
    check(BallisticsRef.pattern_offset("ak", 6).length() > BallisticsRef.pattern_offset("ak", 1).length(),
        "spray climbs with shot index")
    check(BallisticsRef.pattern_offset("ak", 40).y > 0.0, "climb holds upward component")
    var biased: Vector3 = BallisticsRef.bias_dir(Vector3(0, 0, -1), Vector2(0, 2.0))
    check(biased.y > 0.01 and biased.z < -0.9, "bias_dir tilts upward")
    check(BallisticsRef.bias_dir(Vector3(0, 0, -1), Vector2.ZERO) == Vector3(0, 0, -1),
        "zero bias is passthrough")

    # 枪匠一期（弹匣/枪托）纯函数契约
    var d0 = WeaponData.make("ak")
    var base_mag: int = d0.mag_size
    var base_reload: float = d0.reload_time
    var d_ext = WeaponData.make("ak")
    WeaponData.apply_loadout(d_ext, false, WeaponData.OPTIC_DOT, false, "extended", "stable")
    check(d_ext.mag_size == int(round(float(base_mag) * 1.5)), "extended mag grows the magazine")
    check(d_ext.reload_time > base_reload, "extended mag reloads slower")
    var d_quick = WeaponData.make("ak")
    WeaponData.apply_loadout(d_quick, false, WeaponData.OPTIC_DOT, false, "quick", "light")
    check(d_quick.mag_size < base_mag and d_quick.reload_time < base_reload,
        "quick mag trades capacity for speed")
    check(d_quick.recoil_vert > d0.recoil_vert, "light stock kicks harder")
    check(d_quick.spread_hip_deg < d0.spread_hip_deg, "light stock handles faster")
    var d_std = WeaponData.make("ak")
    WeaponData.apply_loadout(d_std, false, WeaponData.OPTIC_DOT, false, "std", "std")
    check(d_std.mag_size == base_mag and d_std.reload_time == base_reload
        and d_std.recoil_vert == d0.recoil_vert, "std parts are identity")

    # weapon 状态机段（advance_spray：连发推进、停火 0.35s 归零）
    var w = load("res://scripts/weapons/weapon.gd").new()
    w.data = WeaponData.make("ak")
    add_child(w)
    w.advance_spray(0.016)
    check(w.spray_index == 0 and w._since_shot > 0.35, "initial state reset")
    w._since_shot = 0.0
    w.spray_index = 3
    w.advance_spray(0.1)
    check(w.spray_index == 3, "index survives mid-spray")
    w.advance_spray(0.3)
    check(w.spray_index == 0, "0.35s idle resets the pattern")
    print("[SPRAY] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)

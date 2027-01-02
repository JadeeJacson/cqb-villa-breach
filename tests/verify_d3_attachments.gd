extends Node3D
## D3 每枪配件与保存的最小行为契约：
## 1) 没配置的枪回落旧全局字段（老存档零迁移，行为逐位一致）；
## 2) per-gun 写入互不串枪；
## 3) 装配应用：apply_loadout 吃 per-gun 值，三把枪各按各的配置落地；
## 4) 存档往返：save → 清内存 → load，per-gun 配置恢复；
## 5) 解锁闸：没解锁时写入被收回（与旧全局字段同一口径）。

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)
func _ready() -> void:
    run.call_deferred()

func run() -> void:
    # 解锁闸打开（隔离用户目录里默认什么都没打出来）
    GameState.career["unlocked"] = {"suppressor": true, "scope": true}
    GameState.suppressor = true
    GameState.optic = WeaponData.OPTIC_SCOPE
    GameState.gun_attachments = {}

    # 1. 回落：没配置的枪吃旧全局字段
    var a: Dictionary = GameState.attachments_for("ar15")
    ok(bool(a["suppressor"]) and int(a["optic"]) == WeaponData.OPTIC_SCOPE,
        "未配置的枪回落旧全局字段（抑制器+三倍镜）")

    # 2. per-gune 写入不串枪
    GameState.set_gun_suppressor("m870", false)
    GameState.set_gun_optic("m870", WeaponData.OPTIC_DOT)
    var m: Dictionary = GameState.attachments_for("m870")
    var ar: Dictionary = GameState.attachments_for("ar15")
    ok(not bool(m["suppressor"]) and int(m["optic"]) == WeaponData.OPTIC_DOT,
        "m870 自己的配置生效（无抑制器+红点）")
    ok(bool(ar["suppressor"]) and int(ar["optic"]) == WeaponData.OPTIC_SCOPE,
        "ar15 不被 m870 的写入带走（不串枪）")

    # 3. 装配应用：三把枪各按各的配置落地
    var built := {}
    for gid in ["ar15", "m870", "p17"]:
        var att: Dictionary = GameState.attachments_for(gid)
        var optic_for: int = WeaponData.OPTIC_DOT if gid in ["cs01", "ar_longrail"] else int(att["optic"])
        built[gid] = WeaponData.make(gid)
        WeaponData.apply_loadout(built[gid], bool(att["suppressor"]), optic_for)
    ok(bool(built["ar15"].suppressed) and int(built["ar15"].optic) == WeaponData.OPTIC_SCOPE,
        "ar15 按自己的配置装配（抑制器+三倍镜）")
    ok(not bool(built["m870"].suppressed) and int(built["m870"].optic) == WeaponData.OPTIC_DOT,
        "m870 按自己的配置装配（裸枪+红点）")
    ok(bool(built["p17"].suppressed), "p17 回落旧全局字段装配（抑制器）")

    # 4. 存档往返
    GameState.save_settings()
    GameState.gun_attachments = {}
    GameState._load_settings()
    var restored: Dictionary = GameState.attachments_for("m870")
    ok(not bool(restored["suppressor"]) and int(restored["optic"]) == WeaponData.OPTIC_DOT,
        "存档往返后 m870 的 per-gun 配置恢复（save→清内存→load）")
    var restored_ar: Dictionary = GameState.attachments_for("ar15")
    ok(bool(restored_ar["suppressor"]), "未单独配置的枪往返后仍回落旧全局字段")

    # 5. 解锁闸：没解锁时写入被收回
    GameState.career["unlocked"] = {}
    GameState.set_gun_suppressor("vk9", true)
    ok(not bool(GameState.attachments_for("vk9")["suppressor"]),
        "抑制器没解锁时 per-gun 写入被收回（不凭空给）")
    GameState.set_gun_optic("vk9", WeaponData.OPTIC_SCOPE)
    ok(int(GameState.attachments_for("vk9")["optic"]) == WeaponData.OPTIC_DOT,
        "三倍镜没解锁时 per-gun 写入回落红点")

    # 6. D3 战术侧挂（手电）：per-gun 写入 + 装配落地 + 枪身真的长出光体
    GameState.set_gun_flashlight("ar15", true)
    GameState.set_gun_flashlight("m870", false)
    ok(bool(GameState.attachments_for("ar15")["flashlight"])
        and not bool(GameState.attachments_for("m870")["flashlight"]),
        "手电侧挂 per-gune 写入（ar15 装、m870 不装）")
    var flash_gun := WeaponData.make("ar15")
    var flash_att: Dictionary = GameState.attachments_for("ar15")
    WeaponData.apply_loadout(flash_gun, bool(flash_att["suppressor"]), int(flash_att["optic"]), bool(flash_att["flashlight"]))
    ok(bool(flash_gun.flash_mounted), "apply_loadout 第四参落位（flash_mounted=true）")
    var flash_off := WeaponData.make("m870")
    WeaponData.apply_loadout(flash_off, false, WeaponData.OPTIC_DOT, false)
    ok(not bool(flash_off.flash_mounted), "未装侧挂的枪 flash_mounted 保持 false")

    # 7. 枪身实物：装侧挂的枪建出来有光体（SpotLight3D 挂 _muzzle 下、阴影关）
    var cam2 := Camera3D.new()
    add_child(cam2)
    var w2 := Weapon.new()
    add_child(w2)
    w2.setup(null, cam2, flash_gun, null)
    var light := w2.get("_weapon_light") as SpotLight3D
    ok(light != null and light.get_parent() == w2.get("_muzzle"),
        "装侧挂的枪真的长出光体（SpotLight3D 挂 _muzzle 下）")
    ok(light != null and not light.shadow_enabled, "枪灯阴影关闭（影子预算纪律）")
    var bare := Weapon.new()
    add_child(bare)
    bare.setup(null, cam2, flash_off, null)
    ok(bare.get("_weapon_light") == null, "未装侧挂的枪没有光体（不凭空给几何）")

    # 8. 经典 AK 的机瞄不依赖倍镜解锁。把偏好写盘后再清空内存，防止只测到 setter。
    if WeaponData.classic_ak("ak"):
        GameState.optic = WeaponData.OPTIC_DOT
        GameState.gun_attachments = {}
        GameState.set_gun_flashlight("ak", true)
        _round_trip()
        var ak := GameState.attachments_for("ak")
        ok(ak.flashlight and int(ak.optic) == WeaponData.OPTIC_IRON,
            "只设置枪灯的 AK 读档后仍然使用默认机瞄")
        for sight in [WeaponData.OPTIC_DOT, WeaponData.OPTIC_IRON, WeaponData.OPTIC_SCOPE]:
            GameState.career["unlocked"] = {"scope": sight == WeaponData.OPTIC_SCOPE}
            GameState.set_gun_optic("ak", sight)
            _round_trip()
            ok(int(GameState.attachments_for("ak").optic) == sight,
                "AK 读档后保留已选的%s" % WeaponData.optic_name(sight))
            ok(int(GameState.attachments_for("p17").optic) == WeaponData.OPTIC_DOT,
                "AK 更换瞄具不改变 P17 的配置")
        GameState.gun_attachments = {}
        GameState.optic = WeaponData.OPTIC_SCOPE
        _round_trip()
        ok(int(GameState.attachments_for("ak").optic) == WeaponData.OPTIC_SCOPE,
            "已解锁三倍镜的旧全局设置仍可用于 AK")
    print("[D3-ATTACH] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)


func _round_trip() -> void:
    GameState.save_settings()
    GameState.gun_attachments = {}
    GameState.optic = WeaponData.OPTIC_DOT
    GameState.career["unlocked"] = {}
    GameState._load_settings()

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
    print("[D3-ATTACH] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)

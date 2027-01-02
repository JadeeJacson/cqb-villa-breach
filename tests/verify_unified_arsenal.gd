extends Node

const Data = preload("res://scripts/weapons/weapon_data.gd")
const ArProfileT = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const Cs01ProfileT = preload("res://scripts/fps/cs01/fps_cs01_profile.gd")
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const M870Model = preload("res://scripts/weapons/m870_model.gd")
const RealismM870 = preload("res://scripts/weapons/realism_m870_model.gd")
const M870View = preload("res://scripts/fps/shotgun/m870_fps_view.gd")

var checks := 0
var failed := 0

func _ready() -> void:
    call_deferred("run")

func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failed += 1
        print("[ARSENAL] FAIL ", label)

func run() -> void:
    # MP5 追加到主武器槽，原枪序和默认装备不变。
    check(Data.CATALOG.size() == 15, "fifteen distinct weapons")
    check(Data.ids_for_slot(0).size() == 10 and Data.ids_for_slot(1).size() == 3 and Data.ids_for_slot(2).size() == 2, "10/3/2 slot distribution")
    check(GameState.gun_choices(0).size() == 10 and GameState.gun_choices(1).size() == 3 and GameState.gun_choices(2).size() == 2, "all guns available without career unlock")
    check(GameState.gun_id(0) == "ak", "default remains the actual AK")
    _check_migration()
    _check_cold_load_attachments()
    _check_attachment_applicability()
    _check_npc_damage_sourcing()
    _check_gun_contracts()
    var routes := {
        "ak": "res://scripts/fps/ak/fps_ak47_view.gd",
        "ar_longrail": "res://scripts/fps/ar/fps_ar_view.gd",
        "m4a1": "res://scripts/fps/m4a1/view.gd",
        "ar15": "res://scripts/fps/ar/fps_ar_view.gd",
        "br01": "res://scripts/fps/ar/fps_ar_view.gd",
        "qbz": "res://scripts/fps/ar/fps_ar_view.gd",
        "scar_l": "res://scripts/fps/ak/fps_ak_v4_view.gd",
        "cs01": "res://scripts/fps/cs01/fps_cs01_view.gd",
        "mp5": "res://scripts/fps/mp5/view.gd",
        "vk9": "res://scripts/fps/smg/fps_smg_view.gd",
        "m490": "res://scripts/fps/special/fps_special_view.gd",
        "ir40": "res://scripts/fps/special/fps_special_view.gd",
        "p17": "res://scripts/fps/pistol/fps_g17_view.gd",
    }
    for id in routes:
        await _check_director(id, routes[id])
    await _check_secondary_special()
    await _check_shotgun("m870")
    await _check_shotgun("m870_realism")
    print("UNIFIED_ARSENAL_DONE checks=%d failed=%d" % [checks, failed])
    get_tree().quit(0 if failed == 0 else 1)

func _check_migration() -> void:
    var keep_guns: Array[String] = GameState.loadout_guns.duplicate()
    var keep_attachments: Dictionary = GameState.gun_attachments.duplicate(true)
    var cfg := ConfigFile.new()
    cfg.set_value("loadout", "guns", ["ar15", "m870", "p17"])
    cfg.set_value("loadout", "gun_attachments", {"ar15": {"optic": 0}, "ar_longrail": {"optic": 0}})
    cfg.set_value("loadout", "id_version", 0)
    cfg.save(GameState.SETTINGS_PATH)
    GameState._load_settings()
    check(GameState.loadout_guns[0] == "ak", "legacy ar15 save migrates to the actual AK")
    check(GameState.gun_attachments.has("ak") and GameState.gun_attachments.has("ar15"), "legacy attachment ids migrate with weapon identity")
    GameState.loadout_guns[0] = "ar15"
    GameState.save_settings()
    GameState._load_settings()
    check(GameState.loadout_guns[0] == "ar15", "new true AR is not migrated twice")
    GameState.loadout_guns = keep_guns
    GameState.gun_attachments = keep_attachments
    GameState.save_settings()


func _check_cold_load_attachments() -> void:
    # F1 回归（2026-11-03）：_load_settings 里 per-gun 配件清洗曾排在 career
    # 赋值之前，冷启动时 is_unlocked 读默认空档，已解锁玩家的满配会被清掉。
    var keep_guns: Array[String] = GameState.loadout_guns.duplicate()
    var keep_attachments: Dictionary = GameState.gun_attachments.duplicate(true)
    var keep_career: Dictionary = GameState.career.duplicate(true)
    var cfg := ConfigFile.new()
    cfg.set_value("progress", "career", {"unlocked": {"suppressor": true, "scope": true}})
    cfg.set_value("loadout", "gun_attachments", {"ak": {"suppressor": true, "optic": 1, "flashlight": true}})
    cfg.set_value("loadout", "id_version", 1)
    cfg.set_value("mission", "id_version", 1)
    cfg.save(GameState.SETTINGS_PATH)
    GameState.career = {"unlocked": {}}
    GameState.gun_attachments = {}
    GameState._load_settings()
    var row: Dictionary = GameState.gun_attachments.get("ak", {})
    check(bool(row.get("suppressor", false)) and int(row.get("optic", 0)) == 1,
        "cold load keeps unlocked per-gun attachments (F1)")
    # 反向钉：没解锁的存档仍须被收回（清洗的防手改目的不能丢）
    var cfg2 := ConfigFile.new()
    cfg2.set_value("progress", "career", {"unlocked": {}})
    cfg2.set_value("loadout", "gun_attachments", {"ak": {"suppressor": true, "optic": 1}})
    cfg2.set_value("loadout", "id_version", 1)
    cfg2.set_value("mission", "id_version", 1)
    cfg2.save(GameState.SETTINGS_PATH)
    GameState.career = {"unlocked": {}}
    GameState.gun_attachments = {}
    GameState._load_settings()
    var row2: Dictionary = GameState.gun_attachments.get("ak", {})
    check(not bool(row2.get("suppressor", false)) and int(row2.get("optic", 0)) == 0,
        "cold load still revokes locked per-gun attachments")
    GameState.loadout_guns = keep_guns
    GameState.gun_attachments = keep_attachments
    GameState.career = keep_career
    GameState.save_settings()


func _check_attachment_applicability() -> void:
    # P4-2 S4/F4 契约：配件适用性的唯一真值在 WeaponData（sup_avail / fixed_optic）。
    # ar_longrail 入目录后（2026-11-17 军备末阶修复，克隆 ar15）：
    # 可装抑制器 8→9 把、固定红点目录内 6→7 把。
    var sup_ok_ids: Array[String] = []
    var fixed_ids: Array[String] = []
    for e in Data.CATALOG:
        var id := String(e["id"])
        if Data.make(id).sup_avail:
            sup_ok_ids.append(id)
        if Data.make(id).fixed_optic:
            fixed_ids.append(id)
    check(sup_ok_ids == ["ak", "ar15", "ar_longrail", "vk9", "br01", "qbz", "scar_l", "cs01", "m4a1", "mp5", "p17"],
        "suppressor applicability set is exactly the eleven mountable guns")
    check(fixed_ids == ["ar15", "ar_longrail", "br01", "qbz", "cs01", "m4a1", "mp5", "m490", "ir40"],
        "fixed optics include MP5 irons")
    check(Data.fixed_optic_of("ar_longrail") and not Data.fixed_optic_of("scar_l"),
        "ar_longrail fixed, scar_l free (inheritance exception holds)")
    # setter 闸门：配置层不许存下实战不认的值（解锁已开的前提下仍要拦适用性）
    var keep_attachments: Dictionary = GameState.gun_attachments.duplicate(true)
    var keep_career: Dictionary = GameState.career.duplicate(true)
    GameState.career = {"unlocked": {"suppressor": true, "scope": true}}
    GameState.set_gun_suppressor("m870", true)
    check(not bool(GameState.attachments_for("m870")["suppressor"]),
        "setter refuses suppressor on a gun that cannot mount it")
    GameState.set_gun_optic("ar15", Data.OPTIC_SCOPE)
    check(int(GameState.attachments_for("ar15")["optic"]) == Data.OPTIC_DOT,
        "setter forces dot on a fixed-optic gun")
    GameState.set_gun_optic("mp5", Data.OPTIC_SCOPE)
    check(GameState.attachments_for("mp5").optic == Data.OPTIC_IRON, "MP5 uses the fixed iron sight")
    var mp5 := Data.make("mp5")
    Data.apply_loadout(mp5, true, Data.OPTIC_SCOPE, false, "extended")
    check(mp5.optic == Data.OPTIC_IRON and mp5.ads_fov == Data.make("mp5").ads_fov and
        mp5.suppressed and mp5.mag_size == 45, "MP5 ignores an incompatible scope but keeps other gear")
    var old_global: int = GameState.optic
    GameState.optic = Data.OPTIC_DOT
    GameState.gun_attachments.erase("ak")
    check(int(GameState.attachments_for("ak").optic) == Data.OPTIC_IRON, "new AK uses iron sights")
    GameState.set_gun_optic("ak", Data.OPTIC_DOT)
    check(int(GameState.attachments_for("ak").optic) == Data.OPTIC_DOT, "explicit red dot overrides irons")
    GameState.set_gun_optic("scar_l", Data.OPTIC_IRON)
    check(int(GameState.attachments_for("scar_l").optic) == Data.OPTIC_DOT, "iron option stays AK-only")
    GameState.optic = old_global
    GameState.set_gun_optic("ak", Data.OPTIC_SCOPE)
    check(int(GameState.attachments_for("ak")["optic"]) == Data.OPTIC_SCOPE,
        "setter still allows scope on a free-optic gun")
    GameState.gun_attachments = keep_attachments
    GameState.career = keep_career


func _check_npc_damage_sourcing() -> void:
    # P4-2 S1 契约：NPC 伤害改由枪表派生（敌人三兵种各绑一把枪、搭档绑 vk9），
    # 派生带必须与旧写死值逐值相等——同源化只改来源，不改平衡。
    var rifle: Array = Enemy.damage_band(Enemy.KIND_CFG[Enemy.Kind.RIFLE])
    check(absf(float(rifle[0]) - 10.0) < 0.01 and absf(float(rifle[1]) - 14.0) < 0.01,
        "enemy rifle band derives to [10,14] from ak")
    var rush: Array = Enemy.damage_band(Enemy.KIND_CFG[Enemy.Kind.RUSH])
    check(absf(float(rush[0]) - 7.0) < 0.01 and absf(float(rush[1]) - 11.0) < 0.01,
        "enemy rush band derives to [7,11] from m870 per-pellet")
    var mm: Array = Enemy.damage_band(Enemy.KIND_CFG[Enemy.Kind.MARKSMAN])
    check(absf(float(mm[0]) - 24.0) < 0.01 and absf(float(mm[1]) - 32.0) < 0.01,
        "enemy marksman band derives to [24,32] from br01")
    check(String(Enemy.KIND_CFG[Enemy.Kind.RIFLE]["gun"]) == "ak"
        and String(Enemy.KIND_CFG[Enemy.Kind.RUSH]["gun"]) == "m870"
        and String(Enemy.KIND_CFG[Enemy.Kind.MARKSMAN]["gun"]) == "br01",
        "enemy kinds bind ak / m870 / br01")
    check(Buddy.BUDDY_GUN == "vk9", "buddy binds vk9")
    var vk := Data.make("vk9").damage
    check(absf(vk * float(Buddy.BUDDY_DMG_FRAC[0]) - 11.0) < 0.01
        and absf(vk * float(Buddy.BUDDY_DMG_FRAC[1]) - 15.0) < 0.01,
        "buddy band derives to [11,15] from vk9")
    check(Ballistics.cone_dir(Vector3.FORWARD, 0.0) == Vector3.FORWARD,
        "unified cone_dir passes through at zero spread")


func _check_gun_contracts() -> void:
    # P4-2 M1/M2 逐枪契约：各枪的 [伤害, 射速, 弹容, 备弹, 换弹, 穿透]
    # 逐把钉死（此前只有默认三把在 verify 里有契约，改 br01/scar_l 数值无声无息），
    # 外加音效键必须真实存在于音库、视图族显式声明且与生产路由一致。
    # 克隆声明：ar15 与 ak 数值逐字相同、m870_realism 与 m870 逐字相同——
    # 是有意的克隆（靠视图/模型区分），基函数改值时这两行会一起变红提醒。
    var rows := {
        "ak": [27.0, 780.0, 30, 90, 2.15, 34.0, "rifle_shot", "ak"],
        "ar_longrail": [27.0, 780.0, 30, 90, 2.15, 34.0, "rifle_shot", "ar"],
        "m4a1": [27.0, 780.0, 30, 90, 2.15, 34.0, "rifle_shot", "m4a1"],
        "ar15": [27.0, 780.0, 30, 90, 2.15, 34.0, "rifle_shot", "ar"],
        "mp5": [19.0, 800.0, 30, 90, 1.92, 12.0, "smg_shot", "mp5"],
        "vk9": [19.0, 1050.0, 32, 96, 1.72, 12.0, "smg_shot", "smg"],
        "br01": [32.0, 650.0, 20, 80, 2.3, 34.0, "rifle_shot", "ar"],
        "qbz": [25.0, 820.0, 30, 90, 2.05, 34.0, "rifle_shot", "ar"],
        "scar_l": [27.0, 625.0, 30, 90, 2.1, 34.0, "rifle_shot", "ak"],
        "cs01": [19.0, 800.0, 30, 90, 1.72, 12.0, "smg_shot", "cs01"],
        "m870": [13.0, 68.0, 6, 24, 2.6, 6.0, "shotgun_shot", "m870"],
        "m870_realism": [13.0, 68.0, 6, 24, 2.6, 6.0, "shotgun_shot", "m870"],
        "m490": [13.0, 150.0, 2, 16, 1.42, 4.0, "sawed_shot", "special"],
        "p17": [34.0, 420.0, 17, 68, 1.35, 16.0, "pistol_shot", "pistol"],
        "ir40": [30.0, 110.0, 5, 15, 2.2, 8.0, "40mm_thump", "special"],
    }
    for id in rows:
        var d = Data.make(String(id))
        var r: Array = rows[id]
        var ok: bool = absf(d.damage - float(r[0])) < 0.001 and absf(d.rpm - float(r[1])) < 0.001 \
            and d.mag_size == int(r[2]) and d.reserve == int(r[3]) \
            and absf(d.reload_time - float(r[4])) < 0.001 and absf(d.penetration - float(r[5])) < 0.001 \
            and d.sound_key == String(r[6]) and d.view_family == String(r[7])
        check(ok, "gun contract holds for %s (numbers/sound/view family)" % id)
        check(AudioManager._bank.has(d.sound_key), "sound key exists in audio bank for %s" % id)
    # profile 时间缩放基线与基枪换弹时间的等式：基线脱锚 = 全族动画静默错速
    check(absf(ArProfileT.BASE_RELOAD - Data.make("ak").reload_time) < 0.001,
        "AR profile baseline equals ak reload_time")
    check(absf(Cs01ProfileT.BASE_RELOAD - Data.make("vk9").reload_time) < 0.001,
        "CS01 profile baseline equals vk9 reload_time")


func _check_director(id: String, expected: String) -> void:
    var wm = Fixtures.FakeWm.new()
    var player = Fixtures.FakePlayer.new()
    var rig = Fixtures.FakeRig.new()
    add_child(wm)
    add_child(player)
    add_child(rig)
    var weapon = Fixtures.FakeWeapon.new()
    var data = Data.make(id)
    weapon.data.id = data.id
    weapon.data.model_kind = data.model_kind
    weapon.data.view_family = data.view_family
    weapon.data.mag_size = data.mag_size
    weapon.data.reserve = data.reserve
    weapon.data.rpm = data.rpm
    weapon.data.auto_fire = data.auto_fire
    weapon.data.reload_time = data.reload_time
    weapon.ammo_in_mag = weapon.data.mag_size
    weapon.mags.clear()
    weapon.mags.append(weapon.data.mag_size)
    wm.add_child(weapon)
    wm.weapons.append(weapon)
    var director = Director.new()
    wm.add_child(director)
    var ok: bool = director.setup(wm, player, rig)
    wm.director = director
    director.on_weapon_changed()
    var path := str(director.view.get_script().resource_path) if ok and director.view != null else "?"
    check(ok and director.is_managed() and path == expected, id + " production route " + path)
    if ok and director.view != null:
        check(String(director.view.failure).is_empty() and director.view.weapon != null, id + " real FPS model assembled")
        if "contact_error" in director.view:
            var errors: Dictionary = director.view.contact_error
            check(float(errors.get("R", 0.0)) < 0.03 and float(errors.get("L", 0.0)) < 0.03, id + " initial hand contacts " + str(errors))
    wm.free()
    player.free()
    rig.free()
    await get_tree().process_frame

func _check_secondary_special() -> void:
    var wm = Fixtures.FakeWm.new()
    var player = Fixtures.FakePlayer.new()
    var rig = Fixtures.FakeRig.new()
    add_child(wm)
    add_child(player)
    add_child(rig)
    for id in ["ak", "m490", "p17"]:
        var weapon = Fixtures.FakeWeapon.new()
        var data = Data.make(id)
        weapon.data.id = data.id
        weapon.data.model_kind = data.model_kind
        weapon.data.view_family = data.view_family
        weapon.data.mag_size = data.mag_size
        weapon.data.rpm = data.rpm
        weapon.data.reload_time = data.reload_time
        wm.add_child(weapon)
        wm.weapons.append(weapon)
    var director = Director.new()
    wm.add_child(director)
    var ok: bool = director.setup(wm, player, rig)
    wm.director = director
    check(ok and director.has_slot(1), "secondary special view cached in real three-slot loadout")
    wm.current_index = 1
    director.on_weapon_changed()
    check(director.is_managed() and String(director.weapon.data.id) == "m490", "AK to M490 switches production ownership")
    check(String(director.view.get_script().resource_path) == "res://scripts/fps/special/fps_special_view.gd", "AK to M490 keeps the new model instead of legacy whitebox")
    wm.free()
    player.free()
    rig.free()
    await get_tree().process_frame


func _check_shotgun(id: String) -> void:
    var model := Node3D.new()
    add_child(model)
    var adapter = RealismM870.new() if id == "m870_realism" else M870Model.new()
    model.add_child(adapter)
    check(adapter.build(), id + " adapter build " + adapter.failure)
    if not adapter.failure.is_empty():
        model.free()
        return
    check(adapter.install_dot(), id + " optic install " + adapter.failure)
    adapter.optic.camera = null
    var sight := Node3D.new()
    sight.name = "M870_AimReference"
    model.add_child(sight)
    var view := M870View.new()
    add_child(view)
    check(view.setup(model, adapter, null), id + " FPS arms " + view.failure)
    view.sample(0.0, {"ads": 0.0, "phase": "idle", "action": 0, "action_t": 0.0, "action_p": 0.0, "speed": 0.0})
    check(view.contact_error.R < 0.03 and view.contact_error.L < 0.03, id + " initial hand contacts")
    view.free()
    await get_tree().process_frame

extends Node3D
## 《零号频道》M1 主播冒烟：状态机全链 + 凝滞双条件 + 消散双路径 + 冷却表 +
## 出生房规则 + 楼梯间禁区 + 10 次闭环 + mode 场景接线（无枪开局/调试预告真生成）。
## 纯逻辑组用真实 level 房间数据 + 假导航（直线）/假 gaze（开关量，锥角/距离判定在 mode 层），
## tick(dt) 注入时间，不等真实帧；场景组才进真实电视台。
## 跑法：Godot_console --headless --path . res://tests/horror/stalker_smoke.tscn
const DATA_PATH := "res://data/horror/channel_zero.json"
const LEVEL_PATH := "res://data/levels/tv_station/tv_station.level.json"
const MODE_SCENE := "res://scenes/horror/channel_zero.tscn"
const ENTRY := Vector3(0.6, 0.0, 28.0)

var checks: Array = []
var _data: Dictionary = {}
var _rooms: Array = []
var _floors: Array = []
var _fake_player: Node3D
var _look := true
var _flash := true

func check(label: String, ok: bool, details: Variant = null) -> void:
	checks.append({"name": label, "ok": ok, "details": details})
	print("[STALKER] ", label, ": ", ok, " ", details)

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

# ---------- 假环境（房间判定与 mode 同算法，数据用真实 level.json） ----------
func _fake_room_at(at: Vector3) -> String:
	var best_floor := ""
	var best_diff := 1.7
	for row in _floors:
		if row is Dictionary:
			var diff := absf(at.y - float(row.get("elevation", 0.0)))
			if diff < best_diff:
				best_diff = diff
				best_floor = String(row.get("id", ""))
	if best_floor == "":
		return ""
	for row in _rooms:
		if not (row is Dictionary) or String(row.get("floor", "")) != best_floor:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() == 4 and at.x >= float(b[0]) and at.x <= float(b[1]) and at.z >= float(b[2]) and at.z <= float(b[3]):
			return String(row.get("id", ""))
	return ""

func _fake_room_center(room: String) -> Vector3:
	for row in _rooms:
		if not (row is Dictionary) or String(row.get("id", "")) != room:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			return Vector3.INF
		var elev := 0.0
		for f in _floors:
			if f is Dictionary and String(f.get("id", "")) == String(row.get("floor", "")):
				elev = float(f.get("elevation", 0.0))
		return Vector3((float(b[0]) + float(b[1])) * 0.5, elev, (float(b[2]) + float(b[3])) * 0.5)
	return Vector3.INF

func _fake_floor_of_room(room: String) -> String:
	for row in _rooms:
		if row is Dictionary and String(row.get("id", "")) == room:
			return String(row.get("floor", ""))
	return ""

func _fake_nav(from: Vector3, to: Vector3) -> PackedVector3Array:
	return PackedVector3Array([from, to])

func _fake_gaze() -> bool:
	return _look and _flash

func _make_unit(cooldown: float = 45.0) -> Dictionary:
	var screens := HorrorScreens.new(_data)
	var st := HorrorStalker.new()
	add_child(st)
	st.setup({
		"cfg": _data.get("stalker", {}),
		"cooldown_sec": cooldown,
		"screens": screens,
		"progression": HorrorProgression.new(_data),
		"player": _fake_player,
		"screens_data": _data.get("screens", []),
		"nav_path": Callable(self, "_fake_nav"),
		"gaze": Callable(self, "_fake_gaze"),
		"room_at": Callable(self, "_fake_room_at"),
		"room_center": Callable(self, "_fake_room_center"),
		"floor_of_room": Callable(self, "_fake_floor_of_room"),
	})
	return {"st": st, "screens": screens}

func _spawn_unit(unit: Dictionary, room: String = "corridor1") -> bool:
	var st: HorrorStalker = unit["st"]
	var screens: HorrorScreens = unit["screens"]
	if not st.start_herald(room):
		return false
	screens.advance(7.0)
	return st.on_herald_due()

## 期望出生房：独立按数据重算——玩家楼层屏幕房里距玩家最远且 ≥10m 者。
func _expected_spawn_room(player_pos: Vector3) -> String:
	var floor_id := _fake_floor_of_room(_fake_room_at(player_pos))
	var best := ""
	var best_dist := -1.0
	for row in _data.get("screens", []):
		if not (row is Dictionary) or String(row.get("floor", "")) != floor_id:
			continue
		var room := String(row.get("room", ""))
		var center := _fake_room_center(room)
		if not center.is_finite():
			continue
		var dist := center.distance_to(player_pos)
		if dist >= 10.0 and dist > best_dist:
			best_dist = dist
			best = room
	return best

func _reset_fake_player() -> void:
	_fake_player.global_position = ENTRY
	_look = true
	_flash = true

## 把真玩家的视角对正目标点：Player 的朝向由 _yaw/_pitch 在物理帧里落到
## 本体/相机（player.gd:857-858），测试直接写这两个量再等帧生效。
func _aim_player_at(p: Player, target: Vector3) -> void:
	var eye := p.global_position + Vector3(0, 1.6, 0)
	var d := target - eye
	p.set("_yaw", atan2(-d.x, -d.z))
	p.set("_pitch", asin(clampf(d.y / maxf(d.length(), 0.01), -1.0, 1.0)))
	p.set("_recoil_yaw", 0.0)
	p.set("_recoil_pitch", 0.0)

func _ready() -> void:
	seed(20261105)
	HorrorSettings.clear_all()  # M4：设置文件跨套件共享 user://，开跑先归零保确定性
	_data = _load_json(DATA_PATH)
	var level := _load_json(LEVEL_PATH)
	_rooms = level.get("rooms", [])
	_floors = level.get("floors", [])
	_fake_player = Node3D.new()
	_fake_player.name = "FakePlayer"
	add_child(_fake_player)
	_reset_fake_player()

	# ① 数据段 + 速度落在玩家步行/冲刺实测常量之间
	var cfg: Dictionary = _data.get("stalker", {})
	var speed := float(cfg.get("walk_speed", -1.0))
	check("stalker_data_speed_between_walk_and_sprint", not cfg.is_empty()
		and speed > Player.WALK_SPEED and speed < Player.SPRINT_SPEED
		and int(cfg.get("hits_to_disperse", 0)) == 3 and float(cfg.get("freeze_gaze_sec", 0.0)) == 6.0,
		{"speed": speed, "walk": Player.WALK_SPEED, "sprint": Player.SPRINT_SPEED, "cfg_keys": cfg.keys()})

	# ②④ 预告后不生成、screens 有 pending；到期后 HERALDED→HUNTING
	var unit_a := _make_unit()
	var sta: HorrorStalker = unit_a["st"]
	var scr_a: HorrorScreens = unit_a["screens"]
	var started := sta.start_herald("corridor1")
	var state_after_herald := sta.state
	check("herald_no_entity_yet_pending_in_screens", started and state_after_herald == HorrorStalker.HERALDED
		and not sta.visible and sta.spawn_room == "" and scr_a.pending().size() == 1,
		{"state": state_after_herald, "pending": scr_a.pending().size()})
	scr_a.advance(6.9)
	var early_due := sta.on_herald_due()
	scr_a.advance(0.2)
	var due_ok := sta.on_herald_due()
	check("state_chain_heralded_to_hunting_on_due", not early_due and due_ok and sta.state == HorrorStalker.HUNTING,
		{"early_due_spawned": early_due, "state": sta.state})
	# ③ 出生房 = 最远屏幕房且 ≥10m
	var expected := _expected_spawn_room(ENTRY)
	check("spawn_farthest_screen_room_min_dist", sta.spawn_room == expected and expected != ""
		and sta.global_position.distance_to(ENTRY) >= 10.0,
		{"spawn": sta.spawn_room, "expected": expected, "dist": sta.global_position.distance_to(ENTRY)})

	# ⑤ gaze+手电 → FROZEN 且不移动
	var pos_before := sta.global_position
	sta.tick(0.5)
	sta.tick(1.0)
	check("gaze_with_flashlight_freezes_no_move", sta.state == HorrorStalker.FROZEN
		and sta.global_position.distance_to(pos_before) < 0.01,
		{"state": sta.state, "moved": sta.global_position.distance_to(pos_before), "gaze_time": sta.gaze_time})
	# 照射计时衰减不清零：断 gaze 后回巡猎，计时回落但不归零
	_look = false
	sta.tick(0.1)
	sta.tick(0.5)
	check("gaze_time_decays_not_resets", sta.state == HorrorStalker.HUNTING and sta.gaze_time > 0.1 and sta.gaze_time < 1.5,
		{"state": sta.state, "gaze_time": sta.gaze_time})
	# ⑦ 持续照射 → DISPERSED → COOLDOWN
	_look = true
	sta.tick(0.5)
	sta.tick(5.0)
	var dispersed_ok := sta.state == HorrorStalker.DISPERSED
	sta.tick(0.7)
	check("sustained_gaze_disperses_then_cooldown", dispersed_ok and sta.state == HorrorStalker.COOLDOWN,
		{"dispersed": dispersed_ok, "state": sta.state})

	# ⑥ 反证：gaze 成立但手电关 → 不凝滞
	_reset_fake_player()
	var unit_b := _make_unit()
	var stb: HorrorStalker = unit_b["st"]
	var spawned_b := _spawn_unit(unit_b)
	_flash = false
	stb.tick(0.5)
	check("gaze_without_flashlight_no_freeze", spawned_b and stb.state == HorrorStalker.HUNTING,
		{"state": stb.state})
	# ⑧ 受击 3 次 → DISPERSED（与照射独立的第二条路径）
	_flash = true
	var hit1 := stb.register_hit()
	var hit2 := stb.register_hit()
	var still_hunting := stb.state == HorrorStalker.HUNTING
	var hit3 := stb.register_hit()
	check("three_hits_disperse", hit1 and hit2 and still_hunting and hit3 and stb.state == HorrorStalker.DISPERSED,
		{"state": stb.state, "hits_reset": stb.hits})
	# ⑨ 冷却按 normal=45s：到期回 DORMANT，不许真等（tick 注入时间）
	stb.tick(0.7)
	var cooldown_at_entry := stb.state_timer
	stb.tick(44.0)
	var still_cooling := stb.state == HorrorStalker.COOLDOWN
	stb.tick(1.1)
	check("cooldown_45s_expires_to_dormant", cooldown_at_entry == 45.0 and still_cooling and stb.state == HorrorStalker.DORMANT,
		{"at_entry": cooldown_at_entry, "still_cooling": still_cooling, "state": stb.state})

	# ⑩ 楼梯间禁区：玩家进 stairwell1 → 主播转 DORMANT 并消失
	_reset_fake_player()
	var unit_c := _make_unit()
	var stc: HorrorStalker = unit_c["st"]
	var spawned_c := _spawn_unit(unit_c)
	_fake_player.global_position = _fake_room_center("stairwell1")
	stc.tick(0.3)
	check("stairwell_ban_despawns", spawned_c and stc.state == HorrorStalker.DORMANT and not stc.visible,
		{"state": stc.state, "visible": stc.visible})
	_reset_fake_player()

	# ⑪ 完整闭环连跑 10 次：预告→生成→凝滞消散→冷却→再预告，终态一致无卡死
	var unit_d := _make_unit(0.5)
	var std: HorrorStalker = unit_d["st"]
	var cycles_ok := 0
	for i in 10:
		_reset_fake_player()
		if not std.start_herald("corridor1"):
			break
		unit_d["screens"].advance(7.0)
		if not std.on_herald_due() or std.state != HorrorStalker.HUNTING:
			break
		std.tick(6.5)
		if std.state != HorrorStalker.DISPERSED:
			break
		std.tick(0.7)
		if std.state != HorrorStalker.COOLDOWN:
			break
		std.tick(0.6)
		if std.state != HorrorStalker.DORMANT:
			break
		cycles_ok += 1
	check("full_cycle_10x_no_stuck", cycles_ok == 10, {"cycles_ok": cycles_ok, "final_state": std.state})

	# ⑫ M2 抓获规则：贴身 <1.2m 累计 1.0s 触发；0.9s 后脱离衰减、不触发（反证）
	_reset_fake_player()
	_look = false
	var unit_e := _make_unit()
	var ste: HorrorStalker = unit_e["st"]
	var spawned_e := _spawn_unit(unit_e)
	_fake_player.global_position = ste.global_position + Vector3(0.8, 0, 0)
	ste.tick(0.45)
	ste.tick(0.45)
	var no_catch_at_09 := ste.caught_count == 0 and ste.state == HorrorStalker.HUNTING and ste.catch_time > 0.8
	_fake_player.global_position = ENTRY
	ste.tick(1.5)
	var decayed_clean := ste.catch_time == 0.0 and ste.caught_count == 0
	_fake_player.global_position = ste.global_position + Vector3(0.8, 0, 0)
	ste.tick(0.6)
	ste.tick(0.5)
	check("m2_catch_after_1s_contact_not_09s", spawned_e and no_catch_at_09 and decayed_clean
		and ste.caught_count == 1 and ste.state == HorrorStalker.DORMANT,
		{"at_09": no_catch_at_09, "decayed": decayed_clean, "caught": ste.caught_count, "state": ste.state})
	_reset_fake_player()
	_look = true

	# ---------- 场景组：mode 真接线 ----------
	var packed: PackedScene = load(MODE_SCENE)
	var mode = packed.instantiate()
	add_child(mode)
	var waited := 0
	while mode.get("level_ready") != true and String(mode.get("build_error")) == "" and waited < 1800:
		await get_tree().physics_frame
		waited += 1
	var weapons_disarmed := false
	if mode.player != null and mode.player.weapon_mgr != null:
		weapons_disarmed = true
		for w in mode.player.weapon_mgr.weapons:
			if w.visible or int(w.ammo_in_mag) != 0:
				weapons_disarmed = false
	var herald_started: bool = mode.debug_force_herald("corridor1")
	var state_heralded: bool = mode.stalker != null and mode.stalker.state == HorrorStalker.HERALDED
	var hunt_waited := 0
	while mode.stalker != null and mode.stalker.state != HorrorStalker.HUNTING and hunt_waited < 1500:
		await get_tree().physics_frame
		hunt_waited += 1
	var spawn_dist := -1.0
	if mode.stalker != null and mode.player != null:
		spawn_dist = mode.stalker.global_position.distance_to(mode.player.global_position)
	check("mode_unarmed_and_debug_herald_spawns_stalker", mode.get("level_ready") == true and mode.stalker != null
		and weapons_disarmed and herald_started and state_heralded
		and mode.stalker.state == HorrorStalker.HUNTING and spawn_dist >= 9.99,
		{"ready": mode.get("level_ready"), "disarmed": weapons_disarmed, "heralded": state_heralded,
			"state": mode.stalker.state if mode.stalker != null else "null", "spawn_room": mode.stalker.spawn_room if mode.stalker != null else "",
			"spawn_dist": spawn_dist, "hunt_waited": hunt_waited})

	# M2 出生贴网格：落位在导航网上（nav_snap 实测 <0.5m）且离开出生房中心 1m 禁区
	#（会议桌占位口径：桌在会议室中心带，见结账）。出生房中心由真实 level 数据重算。
	var spawn_center := _fake_room_center(mode.stalker.spawn_room) if mode.stalker != null else Vector3.INF
	var spawn_off_center := Vector2(mode.stalker.last_spawn_pos.x - spawn_center.x, mode.stalker.last_spawn_pos.z - spawn_center.z).length() if mode.stalker != null else -1.0
	check("m2_spawn_on_navmesh_off_room_center", mode.stalker != null and mode.stalker.spawn_nav_dist >= 0.0
		and mode.stalker.spawn_nav_dist < 0.5 and spawn_off_center > 1.0,
		{"spawn_room": mode.stalker.spawn_room if mode.stalker != null else "", "nav_dist": mode.stalker.spawn_nav_dist if mode.stalker != null else -1,
			"off_center": spawn_off_center, "spawn_pos": mode.stalker.last_spawn_pos if mode.stalker != null else Vector3.INF})
	# M2 gaze 遮挡反证：走廊→会议室的视线被墙挡（同向同距的隔墙版），同室视线不挡
	var wall_blocked: bool = mode.gaze_line_blocked(Vector3(11.0, 1.6, 13.75), Vector3(15.5, 1.6, 8.75))
	var room_clear: bool = mode.gaze_line_blocked(Vector3(14.0, 1.6, 10.0), Vector3(17.0, 1.6, 9.0))
	check("m2_gaze_occlusion_wall_blocks_room_clear", wall_blocked and not room_clear,
		{"wall_blocked": wall_blocked, "room_clear_blocked": room_clear})
	# M2 抓获回滚（mode 集成）：快照后改账 → apply_caught → 位置/进程/弹药全回快照、主播回 DORMANT
	mode.ammo_count = 7
	mode.capture_checkpoint("stairwell1")
	var snap_pos: Vector3 = mode.checkpoint.get("pos", Vector3.INF)
	mode.ammo_count = 99
	mode.progression.achieve("power_f2_main")
	mode.apply_caught()
	var player_back: bool = mode.player != null and mode.player.global_position.distance_to(snap_pos) < 0.6
	check("m2_caught_rolls_back_to_checkpoint", player_back and mode.ammo_count == 7
		and not mode.progression.is_achieved("power_f2_main") and mode.stalker.state == HorrorStalker.DORMANT
		and mode.caught_count >= 1 and mode.caught_overlay_alpha > 0.3,
		{"player_back": player_back, "ammo": mode.ammo_count, "rolled_back": not mode.progression.is_achieved("power_f2_main"),
			"stalker": mode.stalker.state, "caught": mode.caught_count, "overlay": mode.caught_overlay_alpha})

	# ---------- M2.5 真授予 / 槽位禁用 / 命中接线（场景组续） ----------
	var wm = mode.player.weapon_mgr if mode.player != null else null
	var ammo_before: int = mode.ammo_count
	# ㉑ 无枪期：四类槽位全禁用，切枪（霰弹槽/刀槽）全拒，刀不算装备
	var all_disabled: bool = wm != null and not wm.slot_enabled("pistol") and not wm.slot_enabled("rifle") \
		and not wm.slot_enabled("shotgun") and not wm.slot_enabled("knife")
	var idx_start: int = wm.current_index if wm != null else -1
	if wm != null:
		wm._switch_to(1)
		wm._switch_to(3)
	check("m25_unarmed_slots_disabled_switch_rejected", all_disabled and wm != null \
		and wm.current_index == idx_start and not wm.is_knife_equipped(),
		{"all_disabled": all_disabled, "current": wm.current_index if wm != null else -1, "knife_eq": wm.is_knife_equipped() if wm != null else null})
	# ㉒ pickup p17 → 真授予：槽 2 出现真 p17、pistol 槽启用、切到手枪、
	#    horror 账与真枪发数对齐（账 = 匣内 + 备匣总数）
	mode.pickup("p17")
	var p17_idx: int = mode._weapon_index("p17")
	var equip_waited := 0
	while wm != null and p17_idx >= 0 and wm.current_index != p17_idx and equip_waited < 300:
		await get_tree().physics_frame
		equip_waited += 1
	var p17_rounds := -1
	if wm != null and p17_idx >= 0:
		p17_rounds = wm.weapons[p17_idx].ammo_in_mag + wm.weapons[p17_idx].reserve_rounds()
	check("m25_p17_real_grant_and_equip", mode.has_pistol and p17_idx == 2 and wm != null \
		and wm.slot_enabled("pistol") and wm.current_index == p17_idx \
		and mode.ammo_count == ammo_before + 12 and p17_rounds == mode.ammo_count,
		{"idx": p17_idx, "current": wm.current_index if wm != null else -1, "waited": equip_waited,
			"account": mode.ammo_count, "gun_rounds": p17_rounds})
	# ㉓ 持手枪时步枪槽仍禁用（切 0 被拒）；补给对齐：账 +15 后真枪同步 +15
	if wm != null:
		wm._switch_to(0)
	mode.add_pistol_ammo(15)
	var p17_rounds2 := -1
	if wm != null and p17_idx >= 0:
		p17_rounds2 = wm.weapons[p17_idx].ammo_in_mag + wm.weapons[p17_idx].reserve_rounds()
	check("m25_rifle_still_disabled_and_ammo_sync", wm != null and wm.current_index == p17_idx \
		and mode.ammo_count == ammo_before + 27 and p17_rounds2 == mode.ammo_count,
		{"current": wm.current_index if wm != null else -1, "account": mode.ammo_count, "gun_rounds": p17_rounds2})
	# ㉔ 命中接线：玩家进 1F 走廊（22m 直道、射界无遮挡——街道口径实测会被
	#    建筑立面挡枪，见结账）、主播真实预告生成后摆到正前方 2.5m，走真开火
	#    路径（WeaponManager._try_shoot → Weapon 真弹道 → 落点归因 register_hit）
	mode.player.global_position = Vector3(28.0, 0.05, 13.75)
	mode.player.velocity = Vector3.ZERO
	mode.player.flashlight_on = true
	var herald25: bool = mode.debug_force_herald("corridor1")
	var hunt25 := 0
	while mode.stalker != null and mode.stalker.state != HorrorStalker.HUNTING and hunt25 < 1500:
		await get_tree().physics_frame
		hunt25 += 1
	var st25: HorrorStalker = mode.stalker
	var anchor25 := Vector3(25.5, 0.0, 13.75)
	if st25 != null:
		st25.global_position = anchor25
		st25.rotation.y = -PI / 2.0
	_aim_player_at(mode.player, anchor25 + Vector3(0, 1.1, 0))
	for i in 3:
		await get_tree().physics_frame
	if wm != null:
		wm._try_shoot()
	var hits_after_one: int = st25.hits if st25 != null else -99
	# 反证：背对主播（朝 +X 走廊另一头）开一发，落点远离主播身体圆柱，不计数
	_aim_player_at(mode.player, mode.player.global_position + Vector3(6.0, 1.0, 0))
	for i in 20:
		await get_tree().physics_frame
	if wm != null:
		wm._try_shoot()
	var hits_after_back: int = st25.hits if st25 != null else -99
	check("m25_real_fire_hits_stalker_backfire_no_count", herald25 and st25 != null \
		and hits_after_one == 1 and hits_after_back == 1,
		{"herald": herald25, "hunt_waited": hunt25, "after_one": hits_after_one, "after_back": hits_after_back,
			"state": st25.state if st25 != null else "null"})
	# ㉕ 正面再两发（每发前重摆位/重瞄准，等开火冷却）：第 3 发走消散
	for shot in 2:
		if st25 != null:
			st25.global_position = anchor25
			st25.rotation.y = -PI / 2.0
		_aim_player_at(mode.player, anchor25 + Vector3(0, 1.1, 0))
		for i in 20:
			await get_tree().physics_frame
		if wm != null:
			wm._try_shoot()
	check("m25_three_real_hits_disperse", st25 != null and st25.state == HorrorStalker.DISPERSED,
		{"state": st25.state if st25 != null else "null", "hits_reset": st25.hits if st25 != null else -99})
	# ㉖ pickup m870 → 真授予：槽 1 真霰弹、shotgun 槽启用、切到霰弹、账=枪 4 发
	mode.pickup("m870")
	var m870_idx: int = mode._weapon_index("m870")
	var equip2_waited := 0
	while wm != null and m870_idx >= 0 and wm.current_index != m870_idx and equip2_waited < 300:
		await get_tree().physics_frame
		equip2_waited += 1
	var m870_rounds := -1
	if wm != null and m870_idx >= 0:
		m870_rounds = wm.weapons[m870_idx].ammo_in_mag + wm.weapons[m870_idx].reserve_rounds()
	check("m25_m870_real_grant_and_equip", mode.has_shotgun and m870_idx == 1 and wm != null \
		and wm.slot_enabled("shotgun") and wm.current_index == m870_idx \
		and mode.shotgun_ammo == 4 and m870_rounds == 4,
		{"idx": m870_idx, "current": wm.current_index if wm != null else -1, "waited": equip2_waited,
			"account": mode.shotgun_ammo, "gun_rounds": m870_rounds})
	# ㉗ 主线默认行为不变（全开 = 出厂语义）：切枪恢复可用；grant 非法 id
	#    返回 -1 且 weapons 不变（默认全开时 _switch_to 行为与旧版一致的钉子）
	var default_ok := false
	var bad_grant := -99
	var size_before := -1
	if wm != null:
		for kind in ["pistol", "rifle", "shotgun", "knife"]:
			wm.set_slot_enabled(kind, true)
		size_before = wm.weapons.size()
		bad_grant = wm.grant_weapon("no_such_gun", [])
		wm._switch_to(0)
		var back_waited := 0
		while wm.current_index != 0 and back_waited < 300:
			await get_tree().physics_frame
			back_waited += 1
		default_ok = bad_grant == -1 and wm.weapons.size() == size_before and wm.current_index == 0
	check("m25_mainline_default_switch_and_grant_guard", default_ok,
		{"bad_grant": bad_grant, "size_before": size_before, "size_after": wm.weapons.size() if wm != null else -1,
			"current": wm.current_index if wm != null else -1})

	# ---------- M4 无预告模式（场景组续） ----------
	# 开无预告后：预告提交被 screens 压掉（pending 恒空、英雄屏卡不切
	# 预告态），主播冷却被补偿到上限 75；mode 取走被压预告后按补偿
	# 冷却排直接生成——测试把计时拨到将到期，验证生成真实发生且
	# 全程没有任何一条预告上屏。
	mode.stalker.reset_to_dormant()
	mode.player.flashlight_on = false  # 关手电防生成后立刻被凝视冻住，断言只看生成本身
	var enc_before: int = mode.encounter_count
	mode.set_no_herald(true)
	var nh_armed_setup: bool = mode.no_herald_mode and mode.screens.heralds_suppressed \
		and mode.stalker.cooldown_sec == 75.0
	mode.screens.submit_herald("corridor1", {"figure": "anchor"})
	for i in 5:
		await get_tree().physics_frame
	var nh_pending_empty: bool = mode.screens.pending().is_empty()
	var nh_armed: bool = mode.no_herald_timer_left() > 0.0
	mode.update_hero_cards()
	var nh_card_idle: bool = mode.hero_card_state("scr_studio_wall") == "idle"
	mode.set("_no_herald_timer", 0.05)
	var nh_waited := 0
	while mode.stalker.state != HorrorStalker.HUNTING and nh_waited < 600:
		await get_tree().physics_frame
		nh_waited += 1
	check("m4_no_herald_suppresses_and_spawns_directly", nh_armed_setup and nh_pending_empty and nh_armed
		and nh_card_idle and mode.stalker.state == HorrorStalker.HUNTING
		and mode.encounter_count == enc_before + 1 and mode.screens.pending().is_empty(),
		{"setup": nh_armed_setup, "pending_empty": nh_pending_empty, "armed": nh_armed,
			"card_idle": nh_card_idle, "state": mode.stalker.state, "encounters": mode.encounter_count,
			"waited": nh_waited})
	mode.set_no_herald(false)
	HorrorSettings.clear_all()

	# ---------- 收尾 ----------
	var failures := checks.filter(func(x): return not x.ok).size()
	var report: Dictionary = {"scope": "channel_zero stalker smoke", "engine": Engine.get_version_info().string, "checks": checks, "failures": failures}
	FileAccess.open("user://channel-zero-stalker-smoke.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print("[STALKER-COMPLETE] checks=", checks.size(), " failures=", failures)
	if is_instance_valid(Effects.level_root):
		Effects.level_root = null
	for child in get_children():
		child.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)

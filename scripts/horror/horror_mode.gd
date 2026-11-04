extends Node3D
## 《零号频道》可运行入口：装配电视台（只建图，不刷敌人/人质/物证），
## 接上进程（HorrorProgression）/屏幕（HorrorScreens）/导演（HorrorDirector）三件套，
## 按玩家所在房间驱动 enter_room 事件。玩法真值在数据与三件套里，本脚本只做场景接线。
const Builder = preload("res://scripts/world/site/tv_station_mission_builder.gd")
const DATA_PATH := "res://data/horror/channel_zero.json"
const LEVEL_PATH := "res://data/levels/tv_station/tv_station.level.json"
const LIGHT_FACTORS := {"normal": 1.0, "blackout": 0.05, "broadcast": 0.4}
## 灯具摆件种类（与 tv_station_mission_builder.LIGHT_FIXTURES 同表）：这些摆件的
## 自发光面板纳入灯光状态表——blackout 熄灭、其余状态点亮（M2 灯光做精）。
const LIGHT_FIXTURE_KINDS := ["ceiling_panel_light", "studio_light_hanging", "caged_lamp", "softbox_light"]
## broadcast 分组系数：全楼 0.4 / 2F 层 0.55 / 演播厅 0.85 且点光转红（ON AIR）。
const BROADCAST_F2_FACTOR := 0.55
const BROADCAST_STUDIO_FACTOR := 0.85

var director: HorrorDirector
var progression: HorrorProgression
var screens: HorrorScreens
var stalker: HorrorStalker
var current_room: String = ""
var lighting_state: String = "normal"
var last_subtitle: String = ""
var player: Player
var level_ready: bool = false
var build_error: String = ""
## 手电 flag：有玩家时每帧同步 Player.flashlight_on（玩家自带真手电，见 player.gd），
## mode 的这个值只作无玩家时的回落与测试注入口。
var flashlight_on: bool = true
var horror_difficulty: String = "normal"
## horror 出生配装覆盖：开局无枪（见 _apply_unarmed_start 的能力边界），pickup p17 后置位。
var unarmed: bool = true
var has_pistol: bool = false
var has_shotgun: bool = false
## 资源计数（horror 侧账，存档回滚的最小实现，设计 3.5）：手枪 spare 发数 / 霰弹发数。
var ammo_count: int = 0
var shotgun_ammo: int = 0
## 武器授予接缝（M2 适配层保留）：默认空 = 走 grant_weapon 内置的真授予
## （账 → WeaponManager 真枪同步，M2.5）；外部注入 Callable 可整段覆盖授予动作。
var weapon_grant_handler: Callable
## 存档点快照（抓获回滚）：{room, pos, achieved, ammo, has_pistol, has_shotgun}。
var checkpoint: Dictionary = {}
var caught_count: int = 0
var caught_overlay_alpha: float = 0.0
## 真交互（M2 第一批）：准星指向的交互点与屏幕提示。
var prompt_text: String = ""
var prompt_visible: bool = false

var _data: Dictionary = {}
var _claimed_heralds: Array = []

var _rooms: Array = []
var _floors: Array = []
var _light_base: Dictionary = {}
var _light_base_color: Dictionary = {}
var _fixture_meshes: Array = []
var fixtures_emissive_on: bool = true
var _fixture_dark_mat: StandardMaterial3D
var _interactables: Array = []
var _consumed_interact: Dictionary = {}
var _aimed_now: Dictionary = {}
var _hero_cards: Dictionary = {}
var _room_labels: Dictionary = {}
var _prompt_label: Label
var _subtitle_label: Label
var _caught_rect: ColorRect

func _ready() -> void:
	_setup()

func _setup() -> void:
	var data := _load_json(DATA_PATH)
	_data = data
	_load_level_rooms()
	if not data.is_empty():
		progression = HorrorProgression.new(data)
		screens = HorrorScreens.new(data)
		director = HorrorDirector.new(data, progression, screens)
		director.action_sink = Callable(self, "_on_director_action")
		_interactables = data.get("interactables", [])
	var initialized: Dictionary = await Builder.initialize(self)
	if not bool(initialized.get("ok", false)):
		build_error = String(initialized.get("error", "builder_failed"))
		push_warning("[CHANNELZERO] build failed: " + build_error)
		return
	player = Player.new()
	player.position = Builder.get_player_entry_for(self)
	add_child(player)
	_apply_unarmed_start()
	_setup_stalker(data)
	_setup_fixtures()
	_setup_hero_cards()
	_setup_ui()
	capture_checkpoint("street")
	level_ready = true
	print("[CHANNELZERO] level ready, entry=", player.position)

## 主播接线：依赖全部以 ctx 注入（导航走 SiteLevel.nav_path、房间/楼层/中心点走本类
## 对 level.json 的读法、gaze 在本类按玩家相机+真手电判定），状态机本体不碰场景细节。
func _setup_stalker(data: Dictionary) -> void:
	if data.is_empty():
		return
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	var meta: Dictionary = data.get("meta", {})
	var cooldowns: Dictionary = meta.get("stalker_cooldown_sec", {})
	stalker = HorrorStalker.new()
	stalker.name = "Stalker"
	add_child(stalker)
	stalker.setup({
		"cfg": data.get("stalker", {}),
		"cooldown_sec": float(cooldowns.get(horror_difficulty, 45.0)),
		"screens": screens,
		"progression": progression,
		"player": player,
		"screens_data": data.get("screens", []),
		"nav_path": Callable(level, "nav_path") if level != null else Callable(),
		"nav_snap": Callable(self, "_nav_snap"),
		"caught": Callable(self, "_on_stalker_caught"),
		"gaze": Callable(self, "_stalker_gaze"),
		"room_at": Callable(self, "_room_at"),
		"room_center": Callable(self, "_room_center"),
		"floor_of_room": Callable(self, "_floor_of_room"),
	})
	# 命中接线（M2.5）：主线 Weapon 每发弹丸的最终落点经 EventBus.shot_landed
	# 广播（weapon.gd 注明只在玩家武器路径发）；落点归因在 _on_shot_landed。
	if not EventBus.shot_landed.is_connected(_on_shot_landed):
		EventBus.shot_landed.connect(_on_shot_landed)


## 命中归因：用真弹丸的真实落点判「打中主播」——不另算射线，散布/穿透/遮挡
## 全部沿用主线弹道结论。主播身上的受击 Area（Hitboxes.LAYER）会让弹丸停在
## 体表，落点天然贴身；判据 = 落点落在主播身体圆柱内（以脚下为原点，
## 半径 0.5、高 0..2.05）。霰弹逐丸广播、逐丸计数：近距离一发多丸命中
## 自然凑满消散阈值，与设计「1 发 M870 近距离消散」同义。
func _on_shot_landed(at: Vector3, _normal: Vector3) -> void:
	if stalker == null or not is_instance_valid(stalker):
		return
	if stalker.state != HorrorStalker.HUNTING and stalker.state != HorrorStalker.FROZEN:
		return
	var local := at - stalker.global_position
	if local.y < -0.1 or local.y > 2.05:
		return
	if Vector2(local.x, local.z).length() > 0.5:
		return
	stalker.register_hit()

## horror 出生配装覆盖（M2.5 起走 WeaponManager 正式 API，方案见
## docs/CHANNEL-ZERO-M2.md 主线协调节）：四类槽位全禁用（切枪被拒、持枪不开火、
## 刀不算装备）+ 全槽视图隐藏 + 弹匣/备弹清零，开局即无枪可打。
## M1 的逐帧压制已删——禁用位是状态而非每帧覆盖，授予时逐类放开即可。
func _apply_unarmed_start() -> void:
	unarmed = true
	if player == null or player.weapon_mgr == null:
		return
	var wm := player.weapon_mgr
	for kind in ["pistol", "rifle", "shotgun", "knife"]:
		wm.set_slot_enabled(kind, false)
	for w in wm.weapons:
		w.visible = false
		w.ammo_in_mag = 0
		w.mags.clear()

## 测试/调试驱动口：直接给主播下预告（走 stalker 自己的 submit_herald 路径）。
func debug_force_herald(room: String) -> bool:
	if stalker == null:
		return false
	return stalker.start_herald(room)

## gaze 判定：手电开（玩家真手电状态）且主播在相机前向锥角内、距离内。
func _stalker_gaze() -> bool:
	if stalker == null or player == null or not is_instance_valid(player) or player.cam == null:
		return false
	flashlight_on = player.flashlight_on
	if not flashlight_on:
		return false
	var cam := player.cam
	var origin := cam.global_position
	var target := stalker.global_position + Vector3(0.0, 1.6, 0.0)
	var to := target - origin
	if to.length() > stalker.gaze_max_dist or to.length() < 0.01:
		return false
	var forward := -cam.global_transform.basis.z
	if rad_to_deg(forward.angle_to(to.normalized())) >= stalker.gaze_cone_deg:
		return false
	# 遮挡（M2 修正 M1 捕获发现）：视线被世界几何挡住就不算「看着它」——隔墙凝滞作废。
	# 碰撞层 1 = site 静态几何（site_level_builder 的 LAYER_STATIC）；玩家在层 2、
	# 主播无碰撞体，都不会自挡。关着的门挡视线是正确行为（门体在静态/门层被命中即挡）。
	return not gaze_line_blocked(origin, target)


## 相机→目标点的视线遮挡查询（只取世界几何层 1）。测试可直接调用做正反证。
func gaze_line_blocked(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return not space.intersect_ray(query).is_empty()


## 导航最近点吸附（主播出生贴网格用，注入 stalker 的 ctx.nav_snap）。
func _nav_snap(at: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, at)


## 主播抓获回调（状态机已回 DORMANT）：全屏静电占位 + 回存档点 + 资源回滚。
func _on_stalker_caught() -> void:
	apply_caught()

## 房间中心点（bounds 中心 + 楼层标高）；未知房返回非有限值，调用方据此跳过。
func _room_center(room: String) -> Vector3:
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

func _floor_of_room(room: String) -> String:
	for row in _rooms:
		if row is Dictionary and String(row.get("id", "")) == room:
			return String(row.get("floor", ""))
	return ""

## 导演提交的预告里 figure=="anchor" 的是真实预告（主播意图），由主播认领；
## figure=="player_self"（ev_p_midnight）是玩家自己的未来影像，不生成实体。
## 主播自己 start_herald 的预告带 stalker 标记，已是 HERALDED，不重复认领。
func _claim_director_heralds() -> void:
	if screens == null or stalker == null:
		return
	for item in screens.pending():
		if not (item is Dictionary):
			continue
		var payload: Variant = item.get("payload", {})
		if not (payload is Dictionary) or String(payload.get("figure", "")) != "anchor":
			continue
		if payload.has("stalker"):
			continue
		var sig := String(item.get("room", "")) + "|" + str(float(item.get("due", 0.0)))
		if _claimed_heralds.has(sig):
			continue
		_claimed_heralds.append(sig)
		stalker.adopt_herald(String(item.get("room", "")))

func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func _load_level_rooms() -> void:
	var level := _load_json(LEVEL_PATH)
	_rooms = level.get("rooms", [])
	_floors = level.get("floors", [])
	_room_labels.clear()
	for row in _rooms:
		if row is Dictionary:
			_room_labels[String(row.get("id", ""))] = String(row.get("label", ""))

func _physics_process(delta: float) -> void:
	if not level_ready or director == null:
		return
	if player == null or not is_instance_valid(player):
		return
	flashlight_on = player.flashlight_on
	var room := _room_at(player.global_position)
	if room != "" and room != current_room:
		current_room = room
		director.enter_room(room)
		# 存档点（设计 3.5）：进楼梯间即刷新快照——楼梯间是主播禁区，天然安全点。
		if room.begins_with("stairwell") and String(checkpoint.get("room", "")) != room:
			capture_checkpoint(room)
	elif room == "" and current_room != "":
		# 楼层判定落空（楼梯中段等）时不清空，避免在边界反复重触发。
		pass
	_update_interact_prompt()
	update_hero_cards()
	_claim_director_heralds()
	# 预告时钟由导演推进；到期交付里 figure=="anchor" 且正是主播在等的那条 → 实体生成。
	var due := director.advance(delta)
	if stalker != null:
		for item in due:
			if not (item is Dictionary):
				continue
			var payload: Variant = item.get("payload", {})
			if payload is Dictionary and String(payload.get("figure", "")) == "anchor" \
					and stalker.state == HorrorStalker.HERALDED \
					and stalker.target_room == String(item.get("room", "")):
				stalker.on_herald_due()
		stalker.tick(delta)

## 先定楼层（y 最接近的 elevation 且差 <1.7），再在该层 rooms 里做点内判定。
## level.json 的 bounds 是 [x_min, x_max, z_min, z_max]（与 Builder 的读法一致）。
func _room_at(at: Vector3) -> String:
	var best_floor := ""
	var best_diff := 1.7
	for row in _floors:
		if not (row is Dictionary):
			continue
		var diff := absf(at.y - float(row.get("elevation", 0.0)))
		if diff < best_diff:
			best_diff = diff
			best_floor = String(row.get("id", ""))
	if best_floor == "":
		return ""
	for row in _rooms:
		if not (row is Dictionary):
			continue
		if String(row.get("floor", "")) != best_floor:
			continue
		var b: Array = row.get("bounds", [])
		if b.size() != 4:
			continue
		if at.x >= float(b[0]) and at.x <= float(b[1]) and at.z >= float(b[2]) and at.z <= float(b[3]):
			return String(row.get("id", ""))
	return ""

func interact(key: String) -> Array:
	if director == null:
		return []
	return director.notify("interact", key)

func pickup(key: String, amount: int = 0) -> Array:
	if director == null:
		return []
	if key == "p17" or key == "m870":
		grant_weapon(key)
	elif key == "pistol_ammo":
		add_pistol_ammo(amount if amount > 0 else 12)
	elif key == "shotgun_ammo":
		add_shotgun_ammo(amount if amount > 0 else 4)
	return director.notify("pickup", key)


## 武器授予（M2.5 真授予）：账先落 horror 侧（p17 首次 +12 发 / m870 首次 +4 发，
## 与 M1/M2 同口径），再把账同步进 WeaponManager 的真枪（_sync_weapon_state），
## 最后切到刚授予的枪。weapon_grant_handler 仍可由外部注入覆盖整个授予动作
## （M2 适配层接缝保留）；注入时 handler 自理账与同步，本函数直接转交。
func grant_weapon(id: String) -> void:
	if weapon_grant_handler.is_valid():
		weapon_grant_handler.call(id)
		return
	match id:
		"p17":
			if not has_pistol:
				ammo_count += 12  # 第一章配给（设计 3.5 分章账）
			has_pistol = true
		"m870":
			if not has_shotgun:
				shotgun_ammo += 4
			has_shotgun = true
		_:
			return
	unarmed = false
	_sync_weapon_state()
	_switch_to_weapon(id)


## 弹药补给（对齐口径同 _sync_weapon_state：账上加数 → 同步进真枪）。
## 当前数据表尚无弹药拾取点位（45 发是数据层总账），事件表落点时直调本函数；
## pickup("pistol_ammo") 无 amount 时按 p17 本体配给同额（12）走。
func add_pistol_ammo(n: int) -> void:
	if n <= 0:
		return
	ammo_count += n
	if has_pistol:
		_sync_weapon_state()


func add_shotgun_ammo(n: int) -> void:
	if n <= 0:
		return
	shotgun_ammo += n
	if has_shotgun:
		_sync_weapon_state()


## 对齐口径（horror 账 ↔ 真枪）：账上发数恒等于真枪 (ammo_in_mag + 全部备匣发数)。
## 同步方向永远是账 → 枪：授予/补给/抓获回滚改完账后调本函数把枪重写成账面状态——
## 持有：启用该槽、匣内优先装满、余数按满匣拆备匣；未持有：禁用该槽并清空该枪弹药，
## 若正持着它则收起视图（禁用位保证它切不回来、打不响）。
func _sync_weapon_state() -> void:
	if player == null or not is_instance_valid(player) or player.weapon_mgr == null:
		return
	_sync_one_weapon("p17", "pistol", has_pistol, ammo_count)
	_sync_one_weapon("m870", "shotgun", has_shotgun, shotgun_ammo)


func _sync_one_weapon(id: String, kind: String, owned: bool, total_rounds: int) -> void:
	var wm := player.weapon_mgr
	var idx := _weapon_index(id)
	if owned:
		if idx < 0:
			idx = wm.grant_weapon(id, [])
		if idx < 0:
			return
		wm.set_slot_enabled(kind, true)
		var w := wm.weapons[idx]
		var in_mag := mini(total_rounds, w.data.mag_size)
		w.ammo_in_mag = in_mag
		w.mags.clear()
		var rest := total_rounds - in_mag
		while rest > 0:
			var chunk := mini(rest, w.data.mag_size)
			w.mags.append(chunk)
			rest -= chunk
	else:
		wm.set_slot_enabled(kind, false)
		if idx >= 0:
			var w := wm.weapons[idx]
			w.ammo_in_mag = 0
			w.mags.clear()
			if wm.current_index == idx:
				w.visible = false


func _weapon_index(id: String) -> int:
	if player == null or not is_instance_valid(player) or player.weapon_mgr == null:
		return -1
	var wm := player.weapon_mgr
	for i in wm.weapons.size():
		if wm.weapons[i].data != null and String(wm.weapons[i].data.id) == id:
			return i
	return -1


func _switch_to_weapon(id: String) -> void:
	var idx := _weapon_index(id)
	if idx >= 0 and player != null and is_instance_valid(player) and player.weapon_mgr != null:
		player.weapon_mgr._switch_to(idx)

## 灯光三态（M2 做精）：按组落——全楼系数 + 楼层组系数 + 演播厅红调，
## 叠加灯具摆件自发光开关（blackout 熄灭灯板，只剩屏幕类自发光与手电）。
## 系数乘在每盏灯的初始能量/颜色上（首次调用时逐灯记录，防重复相乘/叠色）。
func apply_lighting_state(state: String) -> void:
	lighting_state = state
	for light in _collect_lights(self):
		var key: int = light.get_instance_id()
		if not _light_base.has(key):
			_light_base[key] = light.light_energy
			_light_base_color[key] = light.light_color
		var room := String(light.name).trim_prefix("room_light_")
		var factor := float(LIGHT_FACTORS.get(state, 1.0))
		var color: Color = _light_base_color[key]
		if state == "broadcast":
			if _floor_of_room(room) == "f2":
				factor = BROADCAST_F2_FACTOR
			if room == "studio":
				factor = BROADCAST_STUDIO_FACTOR
				color = Color(1.0, 0.22, 0.16)  # ON AIR 红：只染演播厅的点光
		light.light_energy = float(_light_base[key]) * factor
		light.light_color = color
	_set_fixtures_emissive(state != "blackout")


## 抽样查询（测试/调试）：某房间的代表点光当前能量与颜色。
func room_light_sample(room: String) -> Dictionary:
	for light in _collect_lights(self):
		if String(light.name) == "room_light_" + room:
			return {"energy": light.light_energy, "color": light.light_color}
	return {}

func _collect_lights(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is OmniLight3D:
			out.append(child)
		out.append_array(_collect_lights(child))
	return out

func _on_director_action(action: Dictionary, _event_id: String) -> void:
	match String(action.get("type", "")):
		"subtitle":
			last_subtitle = String(action.get("text", ""))
			if _subtitle_label != null:
				_subtitle_label.text = last_subtitle
			print("[CHANNELZERO] ", last_subtitle)
		"lighting":
			apply_lighting_state(String(action.get("state", "normal")))
		"sound":
			print("[CHANNELZERO] sound: ", String(action.get("id", "")))
		"spawn_shadow":
			print("[CHANNELZERO] spawn_shadow: ", String(action.get("room", "")))
		_:
			print("[CHANNELZERO] action: ", action)


# ============================================================
#  灯具摆件自发光（M2）：blackout 时给灯具网格盖一层无自发光的暗材质当「熄灭」，
#  恢复时清掉 override 回到目录原材质。屏幕类摆件不在灯具表里，永远自发光——
#  这正是 blackout 态「只剩屏幕光」的构造来源。
# ============================================================

func _setup_fixtures() -> void:
	_fixture_dark_mat = StandardMaterial3D.new()
	_fixture_dark_mat.albedo_color = Color(0.05, 0.05, 0.06)
	_fixture_dark_mat.roughness = 0.95
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null or level.get("props_data") == null:
		return
	var by_id: Dictionary = level.props_builder.by_id
	for rec in level.props_data.get("props", []):
		if not (rec is Dictionary) or not LIGHT_FIXTURE_KINDS.has(String(rec.get("kind", ""))):
			continue
		var node: Node = by_id.get(String(rec.get("id", "")), null)
		if node != null:
			_collect_meshes(node)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		_fixture_meshes.append({"mi": node, "surfaces": node.mesh.get_surface_count()})
	for child in node.get_children():
		_collect_meshes(child)


func fixture_count() -> int:
	return _fixture_meshes.size()


func _set_fixtures_emissive(on: bool) -> void:
	fixtures_emissive_on = on
	for row in _fixture_meshes:
		var mi: MeshInstance3D = row["mi"]
		if not is_instance_valid(mi):
			continue
		for s in int(row["surfaces"]):
			mi.set_surface_override_material(s, null if on else _fixture_dark_mat)


# ============================================================
#  英雄屏预告卡（M2 第一版）：定位到真实摆件（演播厅 led_wall_curved /
#  导播间 monitor_wall）朝向房间中心放一块程序化屏面；有本层 pending 预告时
#  切「预告卡」态（红调自发光 + 目标房名 Label3D），否则待机。
#  真第二相机渲染只做记录不做实现（性能账见结账），本版是状态卡。
# ============================================================

const HERO_CARD_PROPS := {"scr_studio_wall": "studio.led_wall_curved1", "scr_control_wall": "control_room.monitor_wall1"}

func _setup_hero_cards() -> void:
	var state: Dictionary = Builder.state(self)
	var level: Object = state.get("level", null)
	if level == null or level.get("props_builder") == null:
		return
	var by_id: Dictionary = level.props_builder.by_id
	for screen_id in HERO_CARD_PROPS.keys():
		var node: Node = by_id.get(String(HERO_CARD_PROPS[screen_id]), null)
		if node == null or not (node is Node3D):
			continue
		var room := ""
		for row in _data.get("screens", []):
			if row is Dictionary and String(row.get("id", "")) == screen_id:
				room = String(row.get("room", ""))
		var center := _room_center(room)
		var at: Vector3 = (node as Node3D).global_position
		var flat_center := Vector3(center.x, at.y, center.z)
		var dir := flat_center - Vector3(at.x, at.y, at.z)
		dir.y = 0.0
		var card := Node3D.new()
		card.name = "HeroCard_" + screen_id
		add_child(card)
		card.global_position = at + (dir.normalized() * 0.9 if dir.length() > 0.01 else Vector3.ZERO) + Vector3(0, 0.4, 0)
		if dir.length() > 0.01:
			card.look_at(Vector3(center.x, card.global_position.y, center.z), Vector3.UP)
			card.rotate_y(PI)  # QuadMesh/Label3D 的正面是 +Z，look_at 的朝向是 -Z
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.05, 0.07, 0.1)
		mat.emission_enabled = true
		mat.emission = Color(0.25, 0.45, 0.8)
		mat.emission_energy_multiplier = 0.7
		var quad := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.2, 1.1)
		qm.material = mat
		quad.mesh = qm
		card.add_child(quad)
		var label := Label3D.new()
		label.text = "零号频道"
		label.font_size = 128
		label.pixel_size = 0.0022  # 字高 ≈0.28m：6 字预告文案收进 2.2m 卡面（首拍实测过大已修）
		label.modulate = Color(0.9, 0.95, 1.0)
		label.position = Vector3(0, 0, 0.03)
		card.add_child(label)
		card.set_meta("card_state", "idle")
		_hero_cards[screen_id] = {"node": card, "mat": mat, "label": label, "room": room}


func hero_card_state(screen_id: String) -> String:
	if not _hero_cards.has(screen_id):
		return ""
	return String(_hero_cards[screen_id]["node"].get_meta("card_state", "idle"))


func update_hero_cards() -> void:
	if screens == null:
		return
	var pending := screens.pending()
	for screen_id in _hero_cards.keys():
		var card: Dictionary = _hero_cards[screen_id]
		var floor_id := _floor_of_room(String(card["room"]))
		var target := ""
		for item in pending:
			if item is Dictionary and _floor_of_room(String(item.get("room", ""))) == floor_id:
				target = String(item.get("room", ""))
				break
		var node: Node3D = card["node"]
		var mat: StandardMaterial3D = card["mat"]
		var label: Label3D = card["label"]
		if target != "":
			node.set_meta("card_state", "herald")
			mat.emission = Color(1.0, 0.3, 0.15)
			mat.emission_energy_multiplier = 1.6
			label.text = "预告 ▶ " + String(_room_labels.get(target, target))
			label.modulate = Color(1.0, 0.75, 0.6)
		else:
			node.set_meta("card_state", "idle")
			mat.emission = Color(0.25, 0.45, 0.8)
			mat.emission_energy_multiplier = 0.7
			label.text = "零号频道"
			label.modulate = Color(0.9, 0.95, 1.0)


# ============================================================
#  UI（M2 最小）：字幕条 + 交互提示 + 抓获静电全屏占位。全部代码建，不动主线 HUD。
# ============================================================

func _setup_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HorrorUI"
	add_child(layer)
	_caught_rect = ColorRect.new()
	_caught_rect.color = Color(0.8, 0.85, 0.9, 0.0)
	_caught_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_caught_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_caught_rect)
	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.anchor_left = 0.15
	_subtitle_label.anchor_right = 0.85
	_subtitle_label.anchor_top = 0.68
	_subtitle_label.anchor_bottom = 0.76
	_subtitle_label.add_theme_font_size_override("font_size", 20)
	layer.add_child(_subtitle_label)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.anchor_left = 0.25
	_prompt_label.anchor_right = 0.75
	_prompt_label.anchor_top = 0.78
	_prompt_label.anchor_bottom = 0.84
	_prompt_label.add_theme_font_size_override("font_size", 18)
	_prompt_label.visible = false
	layer.add_child(_prompt_label)


func _process(delta: float) -> void:
	if caught_overlay_alpha > 0.0:
		caught_overlay_alpha = maxf(0.0, caught_overlay_alpha - delta * 1.2)
		if _caught_rect != null:
			_caught_rect.color.a = caught_overlay_alpha


func _unhandled_input(event: InputEvent) -> void:
	if not level_ready:
		return
	if event.is_action_pressed("ui_cancel"):
		return_to_menu()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and not _aimed_now.is_empty():
		activate_interactable(_aimed_now)


## 回主菜单：走主线现行路径（main.tscn 冷启 auto_start=false 即落菜单），
## 不改默认入口、不碰存档。
func return_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# ============================================================
#  真交互第一批（M2）：data.interactables 数据化点位；准星（相机前向锥）命中
#  最近点 → 提示；interact 键 → mode.interact/pickup。判定函数可独立测。
# ============================================================

const INTERACT_RANGE := 2.2
const INTERACT_CONE_DEG := 25.0

func interactable_aimed(from: Vector3, forward: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := INTERACT_RANGE
	for row in _interactables:
		if not (row is Dictionary):
			continue
		var id := String(row.get("id", ""))
		if id == "" or _consumed_interact.has(id):
			continue
		var p: Array = row.get("pos", [])
		if p.size() != 3:
			continue
		var at := Vector3(float(p[0]), float(p[1]), float(p[2]))
		var to := at - from
		var dist := to.length()
		if dist > INTERACT_RANGE or dist < 0.01 or dist >= best_dist:
			continue
		if rad_to_deg(forward.angle_to(to.normalized())) > INTERACT_CONE_DEG:
			continue
		best = row
		best_dist = dist
	return best


func _update_interact_prompt() -> void:
	if player == null or player.cam == null:
		return
	_aimed_now = interactable_aimed(player.cam.global_position, -player.cam.global_transform.basis.z)
	if _aimed_now.is_empty():
		prompt_text = ""
	else:
		var verb := "拿取" if String(_aimed_now.get("kind", "")) == "pickup" else "互动"
		prompt_text = "[F] %s · %s" % [verb, String(_aimed_now.get("label", ""))]
	prompt_visible = prompt_text != ""
	if _prompt_label != null:
		_prompt_label.text = prompt_text
		_prompt_label.visible = prompt_visible


func activate_interactable(row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "" or _consumed_interact.has(id):
		return
	_consumed_interact[id] = true
	_aimed_now = {}
	prompt_text = ""
	prompt_visible = false
	if String(row.get("kind", "")) == "pickup":
		pickup(id)
	else:
		interact(id)


# ============================================================
#  存档点与抓获回滚（M2 最小实现，设计 3.5）：快照 = 进程 achieved + 资源计数 +
#  武器持有；抓获 = 静电占位 + 送回快照点 + 整体回滚 + 主播回 DORMANT。
#  章首/楼梯间口径：出生点（街道）为初始快照，之后每进一个新楼梯间刷新。
# ============================================================

func capture_checkpoint(room: String) -> void:
	if progression == null:
		return
	var pos := Vector3.INF
	if player != null and is_instance_valid(player):
		pos = player.global_position
	if room != "street":
		var center := _room_center(room)
		if center.is_finite():
			pos = center
	if not pos.is_finite():
		return
	checkpoint = {
		"room": room, "pos": pos,
		"achieved": progression.achieved(),
		"ammo": ammo_count, "shotgun_ammo": shotgun_ammo,
		"has_pistol": has_pistol, "has_shotgun": has_shotgun,
	}


func apply_caught() -> void:
	caught_count += 1
	caught_overlay_alpha = 0.95
	if _caught_rect != null:
		_caught_rect.color.a = caught_overlay_alpha
	if stalker != null:
		stalker.reset_to_dormant()
	if checkpoint.is_empty() or progression == null:
		return
	progression.restore(checkpoint.get("achieved", []), false)
	ammo_count = int(checkpoint.get("ammo", 0))
	shotgun_ammo = int(checkpoint.get("shotgun_ammo", 0))
	has_pistol = bool(checkpoint.get("has_pistol", false))
	has_shotgun = bool(checkpoint.get("has_shotgun", false))
	_sync_weapon_state()  # 回滚的是账，真枪跟着账一起退回快照状态（M2.5 对齐口径）
	if player != null and is_instance_valid(player):
		player.global_position = checkpoint["pos"]
	current_room = ""
	last_subtitle = "信号噪点吞没了你——你回到了存档点。"
	if _subtitle_label != null:
		_subtitle_label.text = last_subtitle
	print("[CHANNELZERO] caught -> checkpoint ", String(checkpoint.get("room", "")))

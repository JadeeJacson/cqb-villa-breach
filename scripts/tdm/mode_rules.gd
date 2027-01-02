extends RefCounted
## 对局规则层（P1）：五种模式只差计分/装备推进/胜负，对局框架
## （重生/伤害/播报/相机/布娃娃）全部共用；demolition 由 bomb_rules 独立驱动回合。
##   tdm      击杀即分（现行口径）
##   kc       杀确认：击杀掉狗牌，敌拾＋1 分、友拾＝没收（deny）
##   hardpoint 硬点：单点占控计时得分，无人占或两队同占不计分，60s 轮换三点
##   gungame  军备竞赛：杀一个晋一把（12 把），下一生效；率先打完全表者胜
##   ffa      个人战（2026-12-04 试水，固定双环旅馆）：十人各为一队（team=slot），
##            击杀计个人分（host.scores[slot]），率先达标或时限最高分者胜
## 纯规则对象：场景节点（狗牌）挂 match 下，判定用距离查询（不进物理层）。

const MODES := ["tdm", "kc", "hardpoint", "gungame", "demolition", "ffa"]
## 军备轮换表：12 把主/破门/副武器混排（末把 ar_longrail 收尾）。
const GUN_ORDER: Array[String] = ["ak", "ar15", "vk9", "m870", "qbz", "p17", "br01",
    "m490", "scar_l", "ir40", "cs01", "ar_longrail"]
## 武器限制（自定义房）：类别 → 首把代表枪（bot 与玩家回落同源）。
## LOCKS 是选项表的唯一真值（设置面板/存档校验都从这里取）。
const LOCKS := ["all", "ar", "shotgun", "pistol", "smg"]
const LOCK_GUNS := {"all": "ak", "ar": "ar15", "shotgun": "m870", "pistol": "p17", "smg": "vk9"}
const LOCK_IDS := {
    "ar": ["ak", "ar15", "m4a1", "br01", "qbz", "scar_l", "cs01", "ar_longrail"],
    "shotgun": ["m870", "m870_realism", "m490"],
    "pistol": ["p17", "ir40"],
    "smg": ["vk9", "mp5"],
}

var mode := "tdm"
var host: Node3D
var levels: Dictionary = {}
var zone_index := 0
var zone_left := 60.0
var zone_points: Array[Vector3] = []
var zone_accum: Array[float] = [0.0, 0.0]
var tags: Array = []


func _init(m: Node3D, mode_id: String) -> void:
    host = m
    mode = mode_id if mode_id in MODES else "tdm"
    if mode == "hardpoint" and m.map != null and m.map.has_method("hardpoint_points"):
        # 占点吸附到导航面：蓝图 y 与烘焙面常差 0.2-0.3（体素量化），
        # 直接用蓝图点会在"是否站在点上"的判定里吃纵向漂移。
        var rid: RID = m.map.nav.get_navigation_map()
        for p: Vector3 in m.map.hardpoint_points():
            zone_points.append(NavigationServer3D.map_get_closest_point(rid, p))


static func display_name(mode_id: String) -> String:
    return {"tdm": "团队死斗", "kc": "杀确认", "hardpoint": "硬点", "gungame": "军备竞赛",
        "demolition": "爆破", "ffa": "个人战"}.get(mode_id, "团队死斗")


func score_label(limit: int) -> String:
    match mode:
        "kc":
            return "%d 确认获胜" % limit
        "hardpoint":
            return "%d 分获胜" % limit
        "gungame":
            return "率先打完 %d 把" % GUN_ORDER.size()
        "ffa":
            return "%d 杀获胜" % limit
    return "%d 杀获胜" % limit


## 击杀入账：tdm 立即计分；kc 掉狗牌；hardpoint 杀人不计分；gungame 进阶；
## ffa 计个人分（team=slot，scores 已按人扩容）。
func credit_kill(killer_slot: int, killer_team: int, victim_slot: int, victim_team: int) -> void:
    match mode:
        "tdm":
            host.scores[killer_team] += 1
        "ffa":
            if killer_slot >= 0 and killer_slot < host.scores.size():
                host.scores[killer_slot] += 1
        "kc":
            _spawn_tag(victim_slot, victim_team)
        "gungame":
            if killer_slot >= 0:
                levels[killer_slot] = int(levels.get(killer_slot, 0)) + 1
                _hot_swap(killer_slot)
    _check_win()


## 进阶即换（热换枪）：玩家整槽重建（导演重挂），bot 换枪+视图。
## 不再等重生——经典军备竞赛的节奏就是杀完手里立刻是下一把。
func _hot_swap(slot: int) -> void:
    var actor = host.roster[slot].actor
    if not is_instance_valid(actor) or actor.is_dead:
        return
    var next := gun_for(slot)
    if actor is Player:
        actor.weapon_mgr.rebuild_loadout([next, next, next])
    elif actor.has_method("apply_gun"):
        actor.apply_gun(next)


## 每帧驱动：狗牌拾取/过期、硬点计时、轮换。
func tick(delta: float) -> void:
    match mode:
        "kc":
            _tick_tags(delta)
        "hardpoint":
            _tick_zone(delta)


func _check_win() -> void:
    if host.phase != "running":
        return
    if mode == "gungame":
        for key: Variant in levels:
            if int(levels[key]) >= GUN_ORDER.size():
                host.scores[int(host.roster[int(key)].team)] = host.score_limit
                host.finish_match()
                return
        return
    if mode == "ffa":
        for s in host.scores.size():
            if host.scores[s] >= host.score_limit:
                host.finish_match()
                return
        return
    if host.scores[0] >= host.score_limit or host.scores[1] >= host.score_limit:
        host.finish_match()


## 玩家/bot 的当前枪（gungame 按进度；其余按武器限制回落）。
func gun_for(slot: int) -> String:
    if mode == "gungame":
        return GUN_ORDER[clampi(int(levels.get(slot, 0)), 0, GUN_ORDER.size() - 1)]
    return String(LOCK_GUNS.get(String(host.config.get("weapon_lock", "all")), "ak"))


## 玩家选枪过限制闸：类别外的枪回落类别首把。gungame 不看选枪。
func admit_gun(id: String) -> String:
    if mode == "gungame":
        return id
    var lock := String(host.config.get("weapon_lock", "all"))
    if lock == "all" or not LOCK_IDS.has(lock):
        return id
    var list: Array = LOCK_IDS[lock]
    return id if id in list else String(list[0])


## 最近狗牌（杀确认 bot 目标用）；无牌返回 INF。
func nearest_tag(from: Vector3) -> Vector3:
    var best := Vector3.INF
    var best_d := INF
    for tag: Dictionary in tags:
        var node: Node3D = tag.node
        if not is_instance_valid(node):
            continue
        var d: float = from.distance_to(node.position)
        if d < best_d:
            best_d = d
            best = node.position
    return best


# ==== 杀确认：狗牌 ====


func _spawn_tag(victim_slot: int, victim_team: int) -> void:
    var row: Dictionary = host.roster[victim_slot]
    var actor = row.actor
    var at: Vector3 = actor.global_position + Vector3.UP * 0.15 if is_instance_valid(actor) else Vector3.ZERO
    var holder := Node3D.new()
    holder.name = "DogTag"
    host.add_child(holder)
    holder.position = at
    var plate := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = Vector3(0.38, 0.05, 0.24)
    plate.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("d8c15a")
    mat.emission_enabled = true
    mat.emission = Color("8a7420")
    mat.emission_energy_multiplier = 1.2
    plate.material_override = mat
    holder.add_child(plate)
    var tag := Label3D.new()
    tag.text = "狗牌"
    tag.font_size = 26
    tag.pixel_size = 0.005
    tag.position.y = 0.5
    tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    tag.modulate = Color("f0e2a0")
    holder.add_child(tag)
    tags.append({"node": holder, "team": victim_team, "owner": str(row.name),
        "left": 20.0, "base_y": at.y, "spin": 0.0})


func _tick_tags(delta: float) -> void:
    for i in range(tags.size() - 1, -1, -1):
        var tag: Dictionary = tags[i]
        tag.left = float(tag.left) - delta
        tag.spin = float(tag.spin) + delta * 2.2
        var node: Node3D = tag.node
        if not is_instance_valid(node):
            tags.remove_at(i)
            continue
        node.position.y = float(tag.base_y) + 0.12 + sin(float(tag.spin)) * 0.06
        node.rotation.y = float(tag.spin)
        var taken := false
        for row: Dictionary in host.roster:
            var actor = row.actor
            if not is_instance_valid(actor) or actor.is_dead:
                continue
            if actor.global_position.distance_to(node.position) > 1.7:
                continue
            var team := int(row.team)
            var confirmed := team != int(tag.team)
            if confirmed:
                host.scores[team] += 1   # 确认：敌方狗牌 +1
            # 友拾＝deny（拿走对方确认机会），不加分；播报给「确认/没收」词面。
            host.feed.append({"killer": str(row.name), "victim": String(tag.owner),
                "team": team if confirmed else -1, "head": false, "pen": false,
                "kind": "确认" if confirmed else "没收"})
            while host.feed.size() > 5:
                host.feed.pop_front()
            taken = true
            break
        if taken or float(tag.left) <= 0.0:
            node.queue_free()
            tags.remove_at(i)
            _check_win()


# ==== 硬点 ====


func _tick_zone(delta: float) -> void:
    if zone_points.is_empty():
        return
    zone_left -= delta
    if zone_left <= 0.0:
        zone_index = (zone_index + 1) % zone_points.size()
        zone_left = 60.0
        zone_accum = [0.0, 0.0]
    var center: Vector3 = zone_points[zone_index]
    var counts := [0, 0]
    for row: Dictionary in host.roster:
        var actor = row.actor
        if not is_instance_valid(actor) or actor.is_dead:
            continue
        if actor.global_position.distance_to(center) <= 4.5:
            counts[int(row.team)] += 1
    var holder := -1
    if counts[0] > 0 and counts[1] == 0:
        holder = 0
    elif counts[1] > 0 and counts[0] == 0:
        holder = 1
    if holder >= 0:
        zone_accum[holder] = float(zone_accum[holder]) + delta
        if float(zone_accum[holder]) >= 1.0:
            var pts := int(zone_accum[holder])
            zone_accum[holder] = float(zone_accum[holder]) - float(pts)
            host.scores[holder] += pts
            _check_win()


## 当前占方（-1=无人/争夺）。
func zone_holder() -> int:
    if zone_points.is_empty():
        return -1
    var center: Vector3 = zone_points[zone_index]
    var counts := [0, 0]
    for row: Dictionary in host.roster:
        var actor = row.actor
        if is_instance_valid(actor) and not actor.is_dead                 and actor.global_position.distance_to(center) <= 4.5:
            counts[int(row.team)] += 1
    if counts[0] > 0 and counts[1] == 0:
        return 0
    if counts[1] > 0 and counts[0] == 0:
        return 1
    return -1


func zone_status() -> Dictionary:
    return {"index": zone_index, "left": zone_left,
        "center": zone_points[zone_index] if not zone_points.is_empty() else Vector3.ZERO}

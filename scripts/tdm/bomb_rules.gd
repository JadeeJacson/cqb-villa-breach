extends RefCounted

signal phase_changed(next_phase: String)
signal round_finished(team: int, reason: String)
signal match_finished(team: int)
signal bomb_detonated(position: Vector3, attacker_slot: int)
signal objective_completed(slot: int, kind: String)

const TEAM_SIZE := 5
const PREPARE := "prepare"
const LIVE := "live"
const PLANTED := "planted"
const ROUND_END := "round_end"
const MATCH_END := "match_end"
const INTERACT_RANGE := 2.2

var mode := "demolition"
var host: Node3D
var phase := "idle"
var round_number := 0
var attacking_team := 0
var scores: Array[int] = [0, 0]
var alive: Array[bool] = []
var remaining := 0.0
var rounds_to_win := 5
var switch_after := 4
var prepare_seconds := 12.0
var round_seconds := 120.0
var fuse_seconds := 40.0
var plant_seconds := 4.0
var defuse_seconds := 7.0
var intermission_seconds := 5.0
var carrier := -1
var bomb_state := "none"
var bomb_position := Vector3.ZERO
var planted_site := ""
var planted_by := -1
var interactor := -1
var interaction := ""
var interaction_site := ""
var interaction_elapsed := 0.0
var winner := -1
var round_winner := -1
var result_reason := ""
var sites: Dictionary = {}
var site_radius := 3.0
var _detonating := false


func _init(m: Node3D = null) -> void:
    host = m
    if host != null and host.map != null and host.map.has_method("bomb_sites"):
        configure_sites(host.map.bomb_sites())


func configure_sites(entries: Array) -> void:
    sites.clear()
    for entry: Variant in entries:
        if not entry is Dictionary:
            continue
        var id := String(entry.get("id", ""))
        var center: Variant = entry.get("center", Vector3.ZERO)
        if id in ["A", "B"] and center is Vector3:
            sites[id] = {"center": center, "radius": maxf(0.5, float(entry.get("radius", site_radius)))}


func start_round() -> void:
    if phase not in ["idle", ROUND_END]:
        return
    round_number += 1
    attacking_team = 0 if round_number <= switch_after else 1
    alive.assign([true, true, true, true, true, true, true, true, true, true])
    carrier = attacking_team * TEAM_SIZE + (round_number - 1) % TEAM_SIZE
    bomb_state = "carried"
    bomb_position = Vector3.ZERO
    planted_site = ""
    planted_by = -1
    round_winner = -1
    result_reason = ""
    cancel_interaction()
    remaining = prepare_seconds
    _set_phase(PREPARE)


func tick(delta: float) -> void:
    if delta <= 0.0 or phase in ["idle", MATCH_END]:
        return
    if not interaction_valid():
        cancel_interaction()
    var left := delta
    while left > 0.0 and phase != MATCH_END:
        var until_interaction := INF
        if interactor >= 0:
            var duration := plant_seconds if interaction == "plant" else defuse_seconds
            until_interaction = maxf(0.0, duration - interaction_elapsed)
        var step := minf(left, minf(remaining, until_interaction))
        remaining = maxf(0.0, remaining - step)
        if interactor >= 0:
            interaction_elapsed += step
        left -= step
        # At an exact deadline, the round/fuse wins; the interaction must finish earlier.
        if remaining <= 0.0:
            match phase:
                PREPARE:
                    remaining = round_seconds
                    _set_phase(LIVE)
                LIVE:
                    _finish_round(1 - attacking_team, "time_expired")
                PLANTED:
                    _detonating = true
                    bomb_detonated.emit(bomb_position, planted_by if planted_by >= 0 else attacking_team * TEAM_SIZE)
                    _finish_round(attacking_team, "detonated")
                    _detonating = false
                ROUND_END:
                    start_round()
            continue
        if until_interaction <= step:
            _complete_interaction()
        elif step <= 0.0:
            break


func team_of(slot: int) -> int:
    return slot / TEAM_SIZE


func active_actor(slot: int) -> bool:
    return slot >= 0 and slot < alive.size() and alive[slot]


func actor_position(slot: int) -> Vector3:
    if host == null or slot < 0 or slot >= host.roster.size():
        return Vector3.INF
    var actor: Variant = host.roster[slot].get("actor")
    if actor is Node3D and is_instance_valid(actor):
        return actor.global_position
    return Vector3.INF


func nearest_site(slot: int) -> String:
    var at := actor_position(slot)
    var best := ""
    var best_distance := INF
    for id: String in sites:
        var distance := at.distance_to(sites[id]["center"])
        if distance < best_distance:
            best = id
            best_distance = distance
    return best


func begin_plant(slot: int, site: String) -> bool:
    if phase != LIVE or bomb_state != "carried" or carrier != slot or not active_actor(slot):
        return false
    if team_of(slot) != attacking_team or not sites.has(site) or interactor >= 0:
        return false
    if not in_range_of(slot, sites[site]["center"], float(sites[site]["radius"]) + 0.35):
        return false
    if not clear_line(slot, sites[site]["center"] + Vector3.UP * 0.15):
        return false
    interactor = slot
    interaction = "plant"
    interaction_site = site
    interaction_elapsed = 0.0
    return true


func begin_defuse(slot: int) -> bool:
    if phase != PLANTED or not active_actor(slot) or team_of(slot) == attacking_team or interactor >= 0:
        return false
    if not in_range_of(slot, bomb_position, INTERACT_RANGE):
        return false
    if not clear_line(slot, bomb_position + Vector3.UP * 0.15):
        return false
    interactor = slot
    interaction = "defuse"
    interaction_site = planted_site
    interaction_elapsed = 0.0
    return true


func interaction_valid() -> bool:
    if interactor < 0:
        return true
    if not active_actor(interactor):
        return false
    if interaction == "plant":
        return carrier == interactor and bomb_state == "carried" and phase == LIVE \
            and sites.has(interaction_site) \
            and in_range_of(interactor, sites[interaction_site]["center"], float(sites[interaction_site]["radius"]) + 0.35) \
            and clear_line(interactor, sites[interaction_site]["center"] + Vector3.UP * 0.15)
    if interaction == "defuse":
        return phase == PLANTED and bomb_state == "planted" \
            and in_range_of(interactor, bomb_position, INTERACT_RANGE) \
            and clear_line(interactor, bomb_position + Vector3.UP * 0.15)
    return false


func in_range_of(slot: int, point: Vector3, radius: float) -> bool:
    if host == null:
        return true
    var at := actor_position(slot)
    return at.is_finite() and at.distance_to(point) <= radius


func clear_line(slot: int, point: Vector3) -> bool:
    if host == null:
        return true
    var at := actor_position(slot)
    if not at.is_finite():
        return true
    var actor: Variant = host.roster[slot].get("actor")
    var eye := at + Vector3.UP * 1.55
    if actor is Node3D and actor.has_method("eye_position"):
        eye = actor.eye_position()
    var query := PhysicsRayQueryParameters3D.create(eye, point, 1)
    return host.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func cancel_interaction() -> void:
    interactor = -1
    interaction = ""
    interaction_site = ""
    interaction_elapsed = 0.0


func drop_bomb(slot: int, at: Vector3) -> bool:
    if carrier != slot or bomb_state != "carried" or phase not in [LIVE, PREPARE]:
        return false
    carrier = -1
    bomb_state = "dropped"
    bomb_position = at
    if interactor == slot:
        cancel_interaction()
    return true


func pickup_bomb(slot: int) -> bool:
    if bomb_state != "dropped" or phase != LIVE or not active_actor(slot) or team_of(slot) != attacking_team:
        return false
    if not in_range_of(slot, bomb_position, INTERACT_RANGE):
        return false
    carrier = slot
    bomb_state = "carried"
    return true


func eliminate(slot: int, at: Vector3) -> void:
    if phase not in [LIVE, PLANTED] or not active_actor(slot):
        return
    alive[slot] = false
    if carrier == slot:
        drop_bomb(slot, at)
    if interactor == slot:
        cancel_interaction()
    resolve_elimination()


func resolve_elimination() -> void:
    if _detonating or phase not in [LIVE, PLANTED]:
        return
    var counts: Array[int] = [0, 0]
    for slot in alive.size():
        if alive[slot]:
            counts[team_of(slot)] += 1
    if phase == LIVE and counts[attacking_team] == 0:
        _finish_round(1 - attacking_team, "attack_eliminated")
    elif counts[1 - attacking_team] == 0:
        _finish_round(attacking_team, "defense_eliminated")


func objective_for(slot: int) -> Vector3:
    var attacker := team_of(slot) == attacking_team
    if attacker:
        if carrier == slot and phase == LIVE:
            var site := nearest_site(slot)
            return sites[site]["center"] if sites.has(site) else Vector3.INF
        if bomb_state == "dropped" and phase == LIVE:
            return bomb_position
        if phase == PLANTED:
            return bomb_position
        if carrier >= 0:
            return actor_position(carrier)
        var site := "A" if slot % 2 == 0 else "B"
        return sites[site]["center"] if sites.has(site) else Vector3.INF
    if phase == PLANTED:
        return bomb_position
    var site := "B" if slot % 2 == 0 else "A"
    return sites[site]["center"] if sites.has(site) else Vector3.INF


func gun_for(_slot: int) -> String:
    if host != null and host.has_method("locked_gun"):
        return String(host.locked_gun(String(host.config.get("weapon_lock", "all"))))
    return "ak"


func admit_gun(id: String) -> String:
    if host != null and host.has_method("admit_locked_gun"):
        return String(host.admit_locked_gun(id, String(host.config.get("weapon_lock", "all"))))
    return id


func credit_kill(_killer_slot: int, _killer_team: int, _victim_slot: int, _victim_team: int) -> void:
    pass


func nearest_tag(_from: Vector3) -> Vector3:
    return Vector3.INF


func zone_status() -> Dictionary:
    return {}


func score_label(_limit: int) -> String:
    return "先赢 %d 回合" % rounds_to_win


func phase_label() -> String:
    return {"prepare": "准备", "live": "交火", "planted": "已安放",
        "round_end": "回合结束", "match_end": "比赛结束"}.get(phase, phase)


func role_label(team: int) -> String:
    return "进攻方" if team == attacking_team else "防守方"


func reason_label() -> String:
    return {"detonated": "炸弹引爆", "defused": "炸弹已拆除", "time_expired": "回合超时",
        "attack_eliminated": "进攻方全灭", "defense_eliminated": "防守方全灭"}.get(result_reason, result_reason)


func _complete_interaction() -> void:
    var actor_slot := interactor
    if interaction == "plant":
        planted_site = interaction_site
        planted_by = actor_slot
        bomb_state = "planted"
        carrier = -1
        if sites.has(planted_site):
            bomb_position = sites[planted_site]["center"]
        else:
            bomb_position = actor_position(actor_slot)
        cancel_interaction()
        remaining = fuse_seconds
        _set_phase(PLANTED)
        objective_completed.emit(actor_slot, "plant")
    elif interaction == "defuse":
        bomb_state = "defused"
        objective_completed.emit(actor_slot, "defuse")
        _finish_round(1 - attacking_team, "defused")


func _finish_round(team: int, reason: String) -> void:
    if phase not in [LIVE, PLANTED]:
        return
    cancel_interaction()
    round_winner = team
    result_reason = reason
    scores[team] += 1
    remaining = intermission_seconds
    if scores[team] >= rounds_to_win:
        winner = team
        _set_phase(MATCH_END)
    else:
        _set_phase(ROUND_END)
    round_finished.emit(team, reason)
    if phase == MATCH_END:
        match_finished.emit(team)


func _set_phase(next_phase: String) -> void:
    phase = next_phase
    phase_changed.emit(phase)


func snapshot() -> Dictionary:
    return {"phase": phase, "round": round_number, "attacking_team": attacking_team,
        "scores": scores.duplicate(), "remaining": remaining, "alive": alive.duplicate(),
        "carrier": carrier, "bomb_state": bomb_state, "bomb_position": bomb_position,
        "site": planted_site, "interactor": interactor, "interaction": interaction,
        "interaction_elapsed": interaction_elapsed, "winner": winner,
        "planted_by": planted_by,
        "round_winner": round_winner, "reason": result_reason,
        "phase_label": phase_label(), "reason_label": reason_label()}

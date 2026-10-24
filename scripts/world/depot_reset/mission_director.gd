extends "res://scripts/world/objective_director.gd"
const DepotRules = preload("res://scripts/world/depot_reset/mission_rules.gd")
var _evac_seen: Dictionary = {}

func setup_depot(host_node: Node3D,manager) -> void:
    host = host_node
    gm = manager
    op = Objectives.RESCUE
    row = {"op":op,"name":"北仓重置 · 封存行动","evidence_need":3,
        "exfil":{"center":Vector3(-18,0,21),"radius":2.5},
        "beats":{"cut_first":"保持八米内引导人质，送回西南撤离区。", "evac_one":"一名人质已安全撤离。"}}

func takes_over_clear_rule() -> bool:
    return true

func is_complete() -> bool:
    var actor := get_tree().get_first_node_in_group("player") as Node3D
    var inside := actor!=null and Objectives.inside_zone(actor.global_position,row.exfil.center,float(row.exfil.radius),1)
    return DepotRules.complete(_gi("_handled"),_gi("enemy_total"),evacuated,_gi("hostage_total"),_gi("evidence_taken"),evidence_need(),inside)

func _on_hostage_evacuated(hostage: Node) -> void:
    # Only a real, scene-owned, arrived civilian may advance the objective.
    if not is_instance_valid(hostage) or not host.is_ancestor_of(hostage) or not bool(hostage.get("evacuated")):
        return
    var key := hostage.get_instance_id()
    if _evac_seen.has(key):
        return
    _evac_seen[key] = true
    super._on_hostage_evacuated(hostage)

func objective_line() -> String:
    return "封存北仓 · 返回西南撤离区　·　制服 %d/%d · 撤离 %d/%d · 证据 %d/%d" % [_gi("_handled"),_gi("enemy_total"),evacuated,_gi("hostage_total"),_gi("evidence_taken"),evidence_need()]

func timer_line() -> String:
    return ""

extends Node3D
## Independent M1 gameplay slice. Reuses production enemies/evidence/counters and
## pure objective predicates, but never emits run_finished or writes campaign rank.
const Builder = preload("res://scripts/world/villa_basement_builder.gd")
const Definition = preload("res://scripts/world/level_definition.gd")
const Objectives = preload("res://scripts/world/objectives.gd")
const SPEC := "res://data/levels/villa_basement_encounter_m1.json"
signal completed(won: bool)

class SliceManager extends GameManager:
    signal slice_finished(won: bool)
    func _win_now() -> void:
        is_running=false
        slice_finished.emit(true)
    func _on_player_died() -> void:
        if is_running:
            is_running=false
            slice_finished.emit(false)

var sample: Dictionary = {}
var spec: Dictionary = {}
var actor: Player
var manager: GameManager
var enemies: Array[Enemy] = []
var ledger: Evidence
var ready_for_play := false
var finished := false
var won := false
var _old_mission := -1
var _old_op := -1

static func read() -> Dictionary:
    var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEC))
    return value if value is Dictionary else {}

static func specification_error(value: Dictionary, def: RefCounted) -> String:
    if value.get("version")!=1 or value.get("stage")!="m1_b1_cqb_slice" or value.get("base_sha256")!=FileAccess.get_sha256(Builder.Geometry.SPEC):
        return "encounter_baseline_or_version_changed"
    if not value.get("seed") is float and not value.get("seed") is int:
        return "explicit_seed_required"
    var ids := {}
    for row in value.get("enemies",[]):
        if ids.has(row.get("id")) or row.get("behavior")!="hold" or not Definition._vec(row.get("position"),3) or not def.portals.has(row.get("watch")):
            return "invalid_defender"
        if def.locate(Definition.vec3(row.position)).get("room_id","")!=row.get("room"):
            return "defender_wrong_room"
        ids[row.id]=true
    if ids.size()!=3:
        return "slice_requires_three_defenders"
    for entry in ["inside","outside"]:
        if not def.anchors.has(value.get("entries",{}).get(entry,"")):
            return "invalid_entry"
    for ident in value.get("exits",[]):
        if not def.anchors.has(ident):
            return "invalid_exit"
    if value.get("exits",[]).size()!=2 or float(value.get("exit_radius",0))<=0:
        return "invalid_exit_contract"
    var evidence: Dictionary = value.get("evidence",{})
    if not Definition._vec(evidence.get("position"),3) or not Definition._vec(evidence.get("approach"),3) or def.locate(Definition.vec3(evidence.approach)).get("room_id","")!=evidence.get("room"):
        return "invalid_evidence_approach"
    return ""

func build(entry: String = "inside") -> Dictionary:
    spec=read()
    sample=Builder.create(self)
    if not sample.ok:
        return sample
    var error := specification_error(spec,sample.definition)
    if not error.is_empty() or not spec.entries.has(entry):
        return {"ok":false,"error":error if not error.is_empty() else "unknown_slice_entry"}
    for row in spec.props:
        Builder.Geometry.box(sample.nav_region,sample.b1_visual,row,sample.materials.shared)
    var art: Script = load("res://scripts/world/villa_basement_dressing.gd")
    var art_mats: Dictionary = sample.b1_art_materials
    for row in spec.props:
        art.dress_prop(sample.b1_visual,row,art_mats)
    var nav: Dictionary = await Builder.bake(sample.root)
    if not nav.ready:
        return {"ok":false,"error":nav}
    _old_mission=GameState.mission
    _old_op=GameState.op
    GameState.mission=0  # Current villa floor bands include actual B1/1F/2F feet.
    GameState.op=Objectives.SWEEP
    actor=Player.new()
    actor.position=Definition.vec3(sample.definition.anchors[spec.entries[entry]].position)+Vector3.UP*.03
    add_child(actor)
    actor._yaw=PI*.5 if entry=="inside" else 0.0
    actor.rotation.y=actor._yaw
    manager=SliceManager.new()
    manager.director=self
    add_child(manager)
    manager.slice_finished.connect(_on_finished)
    # Fixed placements; explicit seed only for existing production actor variations.
    seed(int(spec.seed))
    for row in spec.enemies:
        var enemy := Enemy.new()
        enemy.name=String(row.id).replace(".","_")
        enemy.kind=Enemy.Kind.RIFLE
        enemy.behavior=row.behavior
        enemy.position=Definition.vec3(row.position)
        enemy.patrol_points=[enemy.position]
        enemy.squad_id=10+enemies.size()
        var portal: Dictionary = sample.definition.portals[row.watch]
        var watch := (Definition.vec3(portal.start)+Definition.vec3(portal.end))*.5
        var direction := watch-enemy.position
        enemy.home_yaw=atan2(direction.x,direction.z)+PI
        enemy.rotation.y=enemy.home_yaw
        enemy.stance="alert"
        enemy._post_set=true  # Authored watch replaces random nearest-door/back-facing setup.
        add_child(enemy)
        enemy._player=actor
        enemies.append(enemy)
    ledger=Evidence.new()
    ledger.setup(spec.evidence.label,Definition.vec3(spec.evidence.position))
    add_child(ledger)
    manager.begin(enemies.size(),0,1)
    _exit_markers()
    ready_for_play=true
    return {"ok":true}

func takes_over_clear_rule() -> bool:
    return true

func at_exit(at: Vector3) -> bool:
    for ident in spec.exits:
        var center := Definition.vec3(sample.definition.anchors[ident].position)
        if Objectives.inside_zone(at,center,float(spec.exit_radius),GameState.mission):
            return true
    return false

func objective_complete(at: Vector3) -> bool:
    return Objectives.sweep_done(manager._handled.size(),manager.enemy_total) and manager.evidence_taken>=manager.evidence_total and at_exit(at)

func _process(_delta: float) -> void:
    if ready_for_play and manager.is_running and objective_complete(actor.global_position):
        manager.report_objective_win()

func _on_finished(value: bool) -> void:
    finished=true
    won=value
    for enemy in enemies:
        enemy.set_physics_process(false)
    actor.set_physics_process(false)
    completed.emit(value)
    Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _exit_markers() -> void:
    for ident in spec.exits:
        var marker := MeshInstance3D.new()
        var mesh := CylinderMesh.new()
        mesh.top_radius=float(spec.exit_radius)
        mesh.bottom_radius=float(spec.exit_radius)
        mesh.height=.012
        marker.mesh=mesh
        marker.position=Definition.vec3(sample.definition.anchors[ident].position)+Vector3.UP*.018
        marker.material_override=Effects.mat(Color(.15,.65,.35),Color(.04,.2,.06))
        sample.root.add_child(marker)

func _exit_tree() -> void:
    if _old_mission>=0:
        GameState.mission=_old_mission
        GameState.op=_old_op
    if sample.get("root")==Effects.level_root:
        Effects.level_root=null

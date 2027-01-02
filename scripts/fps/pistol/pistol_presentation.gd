extends Node3D
## Shared pistol events. The director and Weapon own the action clock and inventory.
const Profile=preload("res://scripts/fps/pistol/fps_pistol_profile.gd")
const Asset=preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
const Shared=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Motion=preload("res://scripts/fps/pistol/pistol_component_motion.gd")
const Actions=preload("res://scripts/fps/ak/fps_hand_action.gd")
const Frame=preload("res://scripts/fps/core/fps_view_frame.gd")
var seated_transform=Transform3D.IDENTITY
var out_transform=Transform3D.IDENTITY
var arms:Node3D
var animation:AnimationPlayer
var weapon:Node3D
var camera:Camera3D
var automatic=false
var failure=""
var motion_strength=0.7
var motion_clock=0.0
var amount=0.0
var trigger_pull=0.0
var _trigger_t=1.0e9
var hand_action={}
var prop_kind="frag"
var optic_id="none"
var optic:Node3D
var components=Motion.new()
var magazine:Node3D
var spare:Node3D
var slide:Node3D
var barrel:Node3D
var contact_error={"R":0.0,"L":0.0}
var snapshot={"action":0,"action_t":0.0,"action_p":0.0,"ads":0.0}
var committed=false
var needs_release=false
var recovery_t=-1.0
var _cancel_t=1.0
var markers:Array[String]=[]
var _ammo=17
var hand_prop:MeshInstance3D

func _layers(n:Node) -> void:
    if n is VisualInstance3D:n.layers=1<<9
    for c in n.get_children():_layers(c)
func set_optic(id:String) -> bool:
    var r=Asset.set_optic(weapon,id)
    if not r.failures.is_empty():return false
    optic_id=id;optic=r.get("node")
    if optic!=null:optic.set_process(false);_layers(optic)
    return true
func fire_ready() -> bool:
    return not components.locked and not needs_release and recovery_t<0.0
func confirmed_shot(ammo_after:int) -> void:
    if components.shot(ammo_after):_trigger_t=0.0
func enter(ammo_now:int) -> void:
    _ammo=ammo_now;_trigger_t=1.0e9
    # Do not derive readiness from a full magazine after an interrupted empty reload.
    if not needs_release:components.reset_from_weapon(ammo_now)
    cancel_action(false)
    _cancel_t=1.0 # Re-entry begins from a clean seated presentation.
func begin_reload(empty:bool) -> void:
    committed=false;markers.clear();_cancel_t=1.0
    if empty:components.reset_from_weapon(0)
func marker(name:String,ammo_now:int) -> void:
    if markers.has(name):return
    markers.append(name)
    if name=="slide_release":
        if components.release_slide(ammo_now,committed):needs_release=false
func commit_reload(ammo_now:int) -> void:
    committed=true;needs_release=components.locked and ammo_now>0
func _can_recover(action:int) -> bool:
    return action in [0,1]
func sync_state(delta:float,snap:Dictionary,ammo_now:int) -> void:
    if not is_finite(delta) or delta<0:return
    _ammo=ammo_now;snapshot=snap;motion_clock+=delta;_cancel_t+=delta;_trigger_t+=delta
    components.advance(delta)
    # Committed empty reload interrupted before release: recover visibly when safe.
    if needs_release and _can_recover(int(snap.action)):
        if recovery_t<0:recovery_t=0.0
    if recovery_t>=0.0:
        recovery_t+=delta
        if recovery_t>=0.24 and needs_release:
            components.release_slide(ammo_now,true);needs_release=false
    if recovery_t>=0.40:recovery_t=-1.0
    sample(float(snap.ads))
func cancel_action(_was_committed: bool) -> void:
    snapshot = {"action":0, "action_t":0.0, "action_p":0.0, "ads":amount}
    _cancel_t = 0.0

func sample(_value: float) -> void:
    pass

func _show_prop(show_prop:bool) -> void:
    if hand_prop==null:
        hand_prop=MeshInstance3D.new();hand_prop.name="PistolSupportHandProp"
        var mesh=CylinderMesh.new();mesh.top_radius=0.026;mesh.bottom_radius=0.026;mesh.height=0.085
        hand_prop.mesh=mesh;hand_prop.layers=1<<9;add_child(hand_prop)
    if hand_prop.get_meta("kind","")!=prop_kind:
        var material=StandardMaterial3D.new()
        material.albedo_color=Color("4a5a3a") if prop_kind=="frag" else Color("8d9199")
        material.roughness=0.7;hand_prop.material_override=material
        hand_prop.set_meta("kind",prop_kind)
    hand_prop.visible=show_prop

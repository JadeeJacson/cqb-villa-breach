extends RefCounted
## Compact semantic proxy. No rig traversal, per-bone compression or live simulation.
## Payload v1: 4-byte magic, flags:u32, crouch:f32, pitch:f32, phase:f32.
const MAGIC := 0x31544354
const DEAD := 1
const SURRENDER := 2
const CUFFED := 4
const RELOAD := 8
const SHOT := 16
const VISIBLE := 32
var source: Node3D
var puppet: Node3D
var last_error := ""
var category := "object"
var shot_pending := false
var _previous_mag := -1
var phase := 0.0
var body: Node3D
var aim: Node3D
var hands: Node3D
var marker: Node3D

static func material(color: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.albedo_color = color
    return m

static func box(parent: Node3D, label: String, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
    var n := MeshInstance3D.new(); n.name = label
    var mesh := BoxMesh.new(); mesh.size = size; n.mesh = mesh
    n.material_override = material(color); n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    n.position = at; parent.add_child(n)
    return n

func build(actor: Node3D) -> void:
    source = actor; puppet = Node3D.new()
    var color := Color(0.95,0.25,0.18)
    if actor is Player: category = "player"; color = Color(0.2,0.65,1.0)
    elif actor is Buddy: category = "buddy"; color = Color(0.2,0.85,0.4)
    elif actor is Enemy: category = "enemy"
    elif actor is Hostage: category = "hostage"; color = Color(1.0,0.85,0.25)
    elif actor is Door: category = "door"
    puppet.name = "tactical_" + category
    if category == "door":
        var shape: CollisionShape3D = actor._body.get_child(0)
        box(puppet,"Body",shape.shape.size,shape.position,Color(0.55,0.36,0.20))
    elif category in ["player","buddy","enemy","hostage"]:
        body = Node3D.new(); body.name = "Body"; puppet.add_child(body)
        box(body,"Torso",Vector3(.43,.65,.27),Vector3(0,1.05,0),color)
        box(body,"Head",Vector3(.24,.27,.24),Vector3(0,1.56,0),color.lightened(.25))
        box(body,"LegL",Vector3(.17,.70,.19),Vector3(-.13,.36,0),color.darkened(.28))
        box(body,"LegR",Vector3(.17,.70,.19),Vector3(.13,.36,0),color.darkened(.28))
        aim = Node3D.new(); aim.name = "Aim"; aim.position.y = 1.28; body.add_child(aim)
        box(aim,"Direction",Vector3(.07,.06,.65),Vector3(.15,0,-.4),Color(.2,.22,.26))
        marker = box(aim,"Fire",Vector3(.12,.12,.22),Vector3(.15,0,-.83),Color(1,.9,.3)); marker.visible = false
        hands = box(body,"HandsUp",Vector3(.75,.09,.12),Vector3(0,1.65,0),Color(1,.9,.3)); hands.visible = false
        box(puppet,"Role",Vector3(.25,.05,.25),Vector3(0,1.85,0),color)
    else:
        box(puppet,"Body",Vector3(.18,.18,.18),Vector3.ZERO,Color(.95,.6,.2))

func adopt(root: Node3D) -> void:
    puppet = root
    category = str(root.name).get_slice("_",1)
    body = root.get_node_or_null("Body"); aim = root.get_node_or_null("Body/Aim")
    marker = root.get_node_or_null("Body/Aim/Fire"); hands = root.get_node_or_null("Body/HandsUp")

func layout_matches(actor: Node3D) -> bool:
    return source == actor and is_instance_valid(puppet)

func capture() -> PackedByteArray:
    if not is_instance_valid(source): last_error = "proxy source removed"; return PackedByteArray()
    var flags := VISIBLE if source.visible else 0; var crouch := 0.0; var pitch := 0.0; var mag := -1
    if source is Player:
        if source.is_dead: flags |= DEAD
        crouch = source._crouch_amt; pitch = source._pitch
        var weapon: Weapon = source.weapon_mgr.current()
        if weapon != null:
            mag = weapon.ammo_in_mag
            if weapon.is_reloading: flags |= RELOAD
    elif source is Enemy:
        if source.state == Enemy.State.DEAD: flags |= DEAD
        if source.state == Enemy.State.SURRENDER: flags |= SURRENDER
        if source.state == Enemy.State.ARRESTED: flags |= CUFFED
        crouch = source._crouch_amt; pitch = deg_to_rad(source._aim_pitch); mag = source._mag
        if source._reload_timer > 0: flags |= RELOAD
    elif source is Buddy:
        if source.is_dead or source.is_downed: flags |= DEAD
        mag = source._mag
        if source._reload_timer > 0: flags |= RELOAD
    elif source is Hostage:
        if source.state == Hostage.State.DEAD: flags |= DEAD
        if source.state == Hostage.State.TIED: flags |= CUFFED
    if shot_pending or (_previous_mag >= 0 and mag >= 0 and mag < _previous_mag): flags |= SHOT
    _previous_mag = mag; shot_pending = false
    if source is CharacterBody3D: phase += source.velocity.length() * .05 * 5.0
    var p := PackedByteArray(); p.resize(20)
    p.encode_u32(0,MAGIC); p.encode_u32(4,flags)
    p.encode_float(8,clampf(crouch,0,1)); p.encode_float(12,clampf(pitch,-PI,PI)); p.encode_float(16,fmod(phase,TAU))
    return p

func _reject(reason: String) -> bool:
    last_error = reason
    return false

func apply(p: PackedByteArray) -> bool:
    if not is_instance_valid(puppet) or p.size() != 20 or p.decode_u32(0) != MAGIC: return _reject("tactical payload header")
    if category not in ["player","buddy","enemy","hostage","door","object"]: return _reject("tactical role")
    var flags := p.decode_u32(4); var crouch := p.decode_float(8); var pitch := p.decode_float(12); var gait := p.decode_float(16)
    if flags > 63 or not is_finite(crouch) or crouch < 0 or crouch > 1 or not is_finite(pitch) or absf(pitch) > PI+0.001 or not is_finite(gait) or absf(gait) > TAU+.001: return _reject("tactical flags/pose bounds")
    if category in ["player","buddy","enemy","hostage"]:
        if body == null or aim == null or marker == null or hands == null or not body.has_node("LegL") or not body.has_node("LegR") or not body.has_node("Torso"): return _reject("tactical humanoid layout")
    puppet.visible = bool(flags & VISIBLE)
    if aim != null:
        body.rotation.z = PI*.5 if flags & DEAD else 0.0
        body.position.y = -.45 if flags & (SURRENDER|CUFFED) else -crouch*.4
        aim.rotation.x = pitch
        aim.visible = not bool(flags & (DEAD|SURRENDER|CUFFED))
        marker.visible = bool(flags & SHOT)
        hands.visible = bool(flags & SURRENDER)
        body.get_node("LegL").rotation.x = sin(gait)*.3
        body.get_node("LegR").rotation.x = -sin(gait)*.3
        body.get_node("Torso").scale.y = .8 if flags & RELOAD else 1.0
    last_error = ""
    return true

func dispose() -> void:
    if is_instance_valid(puppet): puppet.free()
    source = null; puppet = null

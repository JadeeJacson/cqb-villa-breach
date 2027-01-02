extends Node3D
## F6 from scenes/dev/m4a1_range.tscn. A local test lane, using the same
## Player, viewmodel, shooting and audio as a mission. No save writes.
@export_enum("m4a1", "mp5") var primary: String = "m4a1"

class RangePlayer:
    extends Player
    var primary_id: String
    func loadout_gun_id(slot: int) -> String:
        return primary_id if slot==0 else super.loadout_gun_id(slot)

const DARK := Color("21282d")
const PANEL := Color("414b50")
const TRIM := Color("77858a")
const AMBER := Color("e7ac49")
var player: Player
var rounds: Label
var title: Label
var inputs: Label

func _ready() -> void:
    _room()
    var shooter := RangePlayer.new()
    shooter.primary_id = primary
    player = shooter
    add_child(player)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    var overlay := CanvasLayer.new()
    overlay.layer = 10
    add_child(overlay)
    title = _text(overlay,Vector2(38,29),24,primary.to_upper())
    inputs = _text(overlay,Vector2(38,662),15,"K   INSPECT        R   RELOAD        RMB   AIM        F6   RESET        ESC   EXIT")
    rounds = _text(overlay,Vector2(1080,644),28,"")

func _process(_dt: float) -> void:
    var w := player.weapon_mgr.current()
    title.text = w.data.display_name
    rounds.text = "%02d   /   %02d" % [w.ammo_in_mag,w.reserve_rounds()]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode==KEY_ESCAPE:
            AudioManager.request_quit()
        elif event.keycode==KEY_F6:
            get_tree().reload_current_scene()

func _text(layer: CanvasLayer, pos: Vector2, size: int, value: String) -> Label:
    var label := Label.new()
    label.position = pos
    label.text = value
    label.add_theme_font_size_override("font_size",size)
    label.add_theme_constant_override("outline_size",4)
    label.add_theme_color_override("font_outline_color",Color(0,0,0,.5))
    layer.add_child(label)
    return label

func _block(pos: Vector3, size: Vector3, color: Color, solid := false, glow := false) -> void:
    var node := MeshInstance3D.new()
    var block := BoxMesh.new()
    block.size = size
    node.mesh = block
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = .86
    mat.metallic = .12
    if glow:
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = 2.0
    node.material_override = mat
    node.position = pos
    add_child(node)
    if solid:
        var wall := StaticBody3D.new()
        wall.position = pos
        add_child(wall)
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collision.shape = shape
        wall.add_child(collision)

func _room() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = DARK
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("b4c7df")
    env.ambient_light_energy = .43
    world.environment = env
    add_child(world)
    for angles in [Vector3(-64,-53,1.55),Vector3(-18,134,1.15),Vector3(-15,31,.35)]:
        var key := DirectionalLight3D.new()
        key.rotation_degrees = Vector3(angles.x,angles.y,0)
        key.light_energy = angles.z
        add_child(key)
    _block(Vector3(0,-.1,-5),Vector3(14,.2,18),Color("32393b"),true)
    _block(Vector3(0,4.7,-5),Vector3(14,.2,18),DARK,true)
    for i in range(-3,4):
        _block(Vector3(i*2,0,-5),Vector3(.016,.004,18),DARK)
        _block(Vector3(i*2,2.3,-13),Vector3(1.97,4.6,.4),PANEL,true)
        _block(Vector3(i*2,2.3,3),Vector3(1.97,4.6,.4),PANEL,true)
        for j in 6:
            _block(Vector3(i*2,.43+j*.7,-12.75),Vector3(1.91,.66,.11),DARK)
    for i in range(-1,7):
        var z := -2.0*i
        _block(Vector3(0,0,z),Vector3(14,.006,.024),DARK)
        _block(Vector3(0,4.39,z),Vector3(14,.34,.25),PANEL)
        for x in [-4,0,4]:
            _block(Vector3(x,4.54,z-1),Vector3(2.7,.12,.43),Color("c2d5e0"),false,true)
    for side in [-1,1]:
        _block(Vector3(side*6.9,2.3,-5),Vector3(.2,4.6,18),PANEL,true)
        _block(Vector3(side*1.7,.002,-5),Vector3(.046,.008,15),AMBER)
        for i in 5:
            var z := -2.9*i
            _block(Vector3(side*5.9,2.3,z),Vector3(.53,4.6,.55),DARK)
            _block(Vector3(side*5.9,2.43,z+.28),Vector3(.06,2.7,.02),Color("9fc7d1"),false,true)
            _block(Vector3(side*5.95,1.0,z-1.45),Vector3(.44,.08,2.9),AMBER)
        for j in 8:
            _block(Vector3(side*(1.95+j*.39),.006,-3),Vector3(.22,.009,.32),AMBER)
        _block(Vector3(side*3,.45,-4),Vector3(2.9,.9,.24),DARK,true)
        _block(Vector3(side*3,1.5,-4),Vector3(.17,3,.26),PANEL,true)
        _block(Vector3(side*3,3.67,-4),Vector3(.19,1.52,.27),TRIM)
        _block(Vector3(side*3,.94,-4),Vector3(2.9,.07,.28),TRIM)
    for side in [-1,1]:
        for i in 6:
            _block(Vector3(side*6.77,2.1,1-i*2.3),Vector3(.14,3.85,2.27),DARK)
            _block(Vector3(side*6.68,.66,1-i*2.3),Vector3(.1,.82,2.24),PANEL)
        for i in 3:
            _block(Vector3(side*(2.02+.96*i),.45,-3.86),Vector3(.91,.79,.03),PANEL)
            _block(Vector3(side*(2.02+.96*i),.68,-3.84),Vector3(.72,.024,.02),DARK)
        for z in [-2.0,-8.0]:
            var pool := OmniLight3D.new()
            pool.position = Vector3(5.5*side,1.4,z)
            pool.light_color = Color("fba34b") if side>0 else Color("71bddd")
            pool.omni_range = 4.0
            pool.light_energy = 1.8
            add_child(pool)
            _block(pool.position + Vector3(0,.17,-.07),Vector3(.16,.05,.09),pool.light_color,false,true)
            _block(pool.position + Vector3(0,.01,-.07),Vector3(.26,.25,.13),DARK)
    for lane in range(-1,2):
        var x := lane*3.7
        _block(Vector3(x,3.64,-9),Vector3(.056,1.98,.056),TRIM)
        _block(Vector3(x,1.86,-9),Vector3(1.12,1.66,.06),Color("817c6e"),true)
        _block(Vector3(x,1.64,-8.96),Vector3(.64,.87,.025),DARK)
        _block(Vector3(x,2.14,-8.96),Vector3(.28,.36,.03),DARK)
        for side in [-1,1]:
            _block(Vector3(x+side*.21,1.65,-8.937),Vector3(.017,.44,.016),AMBER)
            _block(Vector3(x,1.65+side*.21,-8.937),Vector3(.44,.017,.016),AMBER)
        var sign := Label3D.new()
        sign.text = "0%d"%(lane+2)
        sign.font_size = 96
        sign.pixel_size = .006
        sign.position = Vector3(x,3.15,-8.81)
        sign.modulate = Color("e3bd6a")
        add_child(sign)

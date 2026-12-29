extends Node3D
## Isolated ornamental geometry comparison. One visible plant, one material,
## no gameplay settings, no collision, no per-frame script or alpha fade.
const Rosette := preload("res://scripts/world/materials/rooted_rosette.gd")
const STEP := 3
const SWITCH_DISTANCE := 5.0
const MARGIN := .5
const SIZE := Vector3(1.8, .82, 1.8)
const SOIL := .15
const VIEW_AXIS := Vector3(0, .34, 1)
const TARGET := Vector3(0, .45, 0)
var full_mesh: ArrayMesh
var reduced_mesh: ArrayMesh
var sample: MeshInstance3D
var camera: Camera3D
var heading: Label
var mode := "full"
var distance := 3.0
var reduced := false

# The native source emits six indices per side of each longitudinal strip.
# Reuse the exact root, interior retained rows and tip; preserve vertex
# normals, colors and UVs. This only works for the known full rosette layout.
static func reduced_indices(source: Array) -> PackedInt32Array:
    var original: PackedInt32Array=source[Mesh.ARRAY_INDEX]
    var result := PackedInt32Array()
    if original.size()!=Rosette.LEAF_COUNT*Rosette.SEGMENTS*12:
        return result
    for leaf in Rosette.LEAF_COUNT:
        for row in range(0,Rosette.SEGMENTS,STEP):
            for side in 2:
                var first := (leaf*Rosette.SEGMENTS+row)*12+side*6
                var last := (leaf*Rosette.SEGMENTS+row+STEP-1)*12+side*6
                result.append_array(PackedInt32Array([original[first],original[last+1],original[last+2],original[first+3],original[last+4],original[first+5]]))
    return result

static func reduce_mesh(full: ArrayMesh) -> ArrayMesh:
    var source := full.surface_get_arrays(0)
    var indices := reduced_indices(source)
    if indices.is_empty(): return full
    var builder := SurfaceTool.new()
    builder.begin(Mesh.PRIMITIVE_TRIANGLES)
    for index in indices:
        builder.set_normal(source[Mesh.ARRAY_NORMAL][index])
        builder.set_color(source[Mesh.ARRAY_COLOR][index])
        builder.set_uv(source[Mesh.ARRAY_TEX_UV][index])
        builder.add_vertex(source[Mesh.ARRAY_VERTEX][index])
    builder.index()
    return builder.commit()

static func next_reduced(previous: bool, requested_mode: String, camera_distance: float) -> bool:
    if requested_mode=="reduced": return true
    if requested_mode!="auto": return false
    if previous: return camera_distance>=SWITCH_DISTANCE-MARGIN
    return camera_distance>SWITCH_DISTANCE+MARGIN

func _ready() -> void:
    sample=Rosette.create(SIZE,SOIL,Color("#385746"),Color("#668060"),27)
    sample.name="Plant"
    add_child(sample)
    full_mesh=sample.mesh
    reduced_mesh=reduce_mesh(full_mesh)
    var env := WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#343a43")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=.65
    add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-50,-30,0)
    light.light_energy=1.2
    light.shadow_enabled=false
    add_child(light)
    var pot := MeshInstance3D.new()
    var vessel := CylinderMesh.new()
    vessel.top_radius=.66
    vessel.bottom_radius=.54
    vessel.height=.22
    pot.mesh=vessel
    pot.position.y=SOIL-.11
    var pot_material := StandardMaterial3D.new()
    pot_material.albedo_color=Color("#63574a")
    pot_material.roughness=.92
    pot.material_override=pot_material
    add_child(pot)
    camera=Camera3D.new()
    camera.fov=35
    camera.current=true
    add_child(camera)
    var overlay := CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(16,12)
    overlay.add_child(heading)
    select_mode("full")
    select_distance(3.0)

func select_mode(requested: String) -> void:
    mode=requested if requested in ["full","reduced","auto"] else "full"
    update_sample()

func select_distance(requested: float) -> void:
    distance=clampf(requested,2.5,9.0)
    camera.position=TARGET+VIEW_AXIS.normalized()*distance
    camera.look_at(TARGET)
    update_sample()

func update_sample() -> void:
    reduced=next_reduced(reduced,mode,distance)
    sample.mesh=reduced_mesh if reduced else full_mesh
    heading.text="F1 full | F2 reduced | F3 auto | Left/right: distance +/-0.25 m\n%s / %.2f m / %d source triangles (not FPS)"%[mode,distance,sample.mesh.surface_get_array_index_len(0)/3]

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_mode("full")
            KEY_F2: select_mode("reduced")
            KEY_F3: select_mode("auto")
            KEY_LEFT: select_distance(distance-.25)
            KEY_RIGHT: select_distance(distance+.25)

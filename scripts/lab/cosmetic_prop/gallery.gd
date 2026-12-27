extends Node3D
## Non-functional original decorative sculpture. Pure turntable and art LOD study.
const ASSET_DIR:="res://artifacts/character_cosmetic_prop_lab/"
var pivot: Node3D
var models: Array[Node3D]=[]
var selected:=0
var spinning:=false
var heading: Label
var animation: AnimationPlayer

func _ready()->void:
    _studio()
    if not load_models():
        heading.text="COSMETIC ART STUDY | Prepare the original asset with Blender.\nblender -b --python tools/character_visual_lab/build_cosmetic_prop.py"
        return
    select_lod(0)

func load_models()->bool:
    if not models.is_empty():
        return false
    var prepared:Array[Node3D]=[]
    for name in ["high","low"]:
        var path: String=ASSET_DIR+name+".glb"
        if not FileAccess.file_exists(path):
            for node in prepared: node.free()
            return false
        var doc:=GLTFDocument.new()
        var state:=GLTFState.new()
        if doc.append_from_file(path,state)!=OK:
            for node in prepared: node.free()
            return false
        var node:=doc.generate_scene(state) as Node3D
        if node==null:
            for old in prepared: old.free()
            return false
        prepared.append(node)
    for index in 2:
        pivot.add_child(prepared[index])
        models.append(prepared[index])
    return true

func select_lod(index:int)->bool:
    if index not in [0,1] or models.size()!=2:
        return false
    selected=index
    for which in 2:
        models[which].visible=which==index
    _caption()
    return true

func triangles(index:int)->int:
    var total:=0
    for node:MeshInstance3D in models[index].find_children("*","MeshInstance3D",true,false):
        for surface in node.mesh.get_surface_count():
            var arrays:=node.mesh.surface_get_arrays(surface)
            total+=(arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size())/3
    return total

func _caption()->void:
    heading.text="ORIGINAL COSMETIC SCULPTURE  /  %s / %d triangles\nF1 detailed  F2 low  F3 turntable on/off"%["high" if selected==0 else "low",triangles(selected)]

func set_spin(value:bool)->void:
    spinning=value
    if value:
        animation.play("turntable")
    else:
        animation.pause()

func _studio()->void:
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#26343e")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("#dce5ef")
    env.environment.ambient_light_energy=.8
    add_child(env)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-50,-35,0)
    light.light_energy=2.3
    light.light_color=Color("#ffe7d1")
    add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-32,150,0)
    fill.light_energy=.8
    fill.light_color=Color("#95c8ff")
    add_child(fill)
    var plinth:=MeshInstance3D.new()
    var mesh:=CylinderMesh.new()
    mesh.top_radius=.45
    mesh.bottom_radius=.45
    mesh.height=.07
    plinth.mesh=mesh
    plinth.position.y=-.17
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color("#52616c")
    mat.roughness=.75
    plinth.material_override=mat
    add_child(plinth)
    pivot=Node3D.new()
    pivot.name="Pivot"
    add_child(pivot)
    animation=AnimationPlayer.new()
    add_child(animation)
    var clip:=Animation.new()
    clip.length=8.0
    clip.loop_mode=Animation.LOOP_LINEAR
    var track:=clip.add_track(Animation.TYPE_VALUE)
    clip.track_set_path(track,NodePath("Pivot:rotation:y"))
    clip.track_insert_key(track,0.0,0.0)
    clip.track_insert_key(track,8.0,TAU)
    var library:=AnimationLibrary.new()
    library.add_animation("turntable",clip)
    animation.add_animation_library("",library)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=1.0
    camera.position=Vector3(.75,.55,1.2)
    camera.current=true
    add_child(camera)
    camera.look_at(Vector3.ZERO)
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    heading=Label.new()
    heading.position=Vector2(16,14)
    overlay.add_child(heading)

func _unhandled_key_input(event:InputEvent)->void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1: select_lod(0)
            KEY_F2: select_lod(1)
            KEY_F3: set_spin(not spinning)

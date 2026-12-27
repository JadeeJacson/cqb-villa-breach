extends Node3D
## A static photographic art exhibit, not a game map or character controller.
const ASSET_ROOT := "res://artifacts/finish_collection/"
var art: Node3D
var quality := "high"
var palette := "sage"
var sharing_enabled := false
var caption: Label

func _ready() -> void:
    var world := WorldEnvironment.new()
    world.environment=Environment.new()
    world.environment.background_mode=Environment.BG_COLOR
    world.environment.background_color=Color("#5b6874")
    world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color=Color("#e1e9f2")
    world.environment.ambient_light_energy=.65
    add_child(world)
    for setup in [[Vector3(-45,-32,0),Color("#ffebd5"),1.6],[Vector3(-30,55,0),Color("#d0e5ff"),.8]]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=setup[0]
        light.light_color=setup[1]
        light.light_energy=setup[2]
        add_child(light)
    var floor:=MeshInstance3D.new()
    var plane:=PlaneMesh.new()
    plane.size=Vector2(16,10)
    floor.mesh=plane
    var floor_material:=StandardMaterial3D.new()
    floor_material.albedo_color=Color("#64717b")
    floor_material.roughness=.82
    floor.material_override=floor_material
    floor.position.y=-.003
    add_child(floor)
    # Separate studio stand supporting the upright ceiling finish sample.
    var stand:=MeshInstance3D.new()
    var box:=BoxMesh.new()
    box.size=Vector3(1.85,.075,.42)
    stand.mesh=box
    var stand_material:=StandardMaterial3D.new()
    stand_material.albedo_color=Color("#303943")
    stand_material.roughness=.8
    stand.material_override=stand_material
    stand.position=Vector3(2.82,.035,-.23)
    add_child(stand)
    var camera:=Camera3D.new()
    add_child(camera)
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.39
    camera.position=Vector3(1.2,4,10)
    camera.look_at(Vector3(.22,1.11,0))
    camera.current=true
    var overlay:=CanvasLayer.new()
    add_child(overlay)
    caption=Label.new()
    caption.position=Vector2(12,12)
    overlay.add_child(caption)
    if not choose_collection("high","sage"):
        caption.text="FINISH COLLECTION | Prepare shared package"

func load_specimen(key:String, value:String) -> Node3D:
    var path:=ASSET_ROOT+key+"-"+value+".gltf"
    if not FileAccess.file_exists(path):
        return null
    var document:=GLTFDocument.new()
    var state:=GLTFState.new()
    if document.append_from_file(path,state)!=OK:
        return null
    return document.generate_scene(state) as Node3D

func stage_specimen(root:Node3D,model:Node3D,pos:Vector3,angle:float) -> void:
    var holder:=Node3D.new()
    root.add_child(holder)
    holder.add_child(model)
    holder.rotation.x=angle
    holder.position=pos
    var lower:=INF
    for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        var bounds:=mesh.global_transform*mesh.get_aabb()
        lower=minf(lower,bounds.position.y)
    if lower!=INF:
        holder.position.y+=pos.y-lower

# Scope texture reuse to this independent display transaction. The dictionary is
# local to choose_collection: current meshes own the only surviving references.
const TEXTURE_ROLES := {
    "albedo_texture":"color",
    "normal_texture":"normal",
    "roughness_texture":"linear",
    "metallic_texture":"linear",
}

func decoded_texture_key(texture:Texture2D, role:String, memo:Dictionary) -> String:
    # Restrict to ordinary decoded ImageTexture, not procedural/compressed resources.
    if not texture is ImageTexture:
        return ""
    var identity:="[%s,%s]" % [texture.get_instance_id(),role]
    if memo.has(identity):
        return memo[identity]
    var image:=texture.get_image()
    if image==null or image.is_empty():
        return ""
    var context:=HashingContext.new()
    var data:=image.get_data()
    if context.start(HashingContext.HASH_SHA256)!=OK or context.update(data)!=OK:
        return ""
    var key:="%s|%s|%s|%s|%s|%s|%s" % [
        role,texture.get_class(),image.get_width(),image.get_height(),
        image.get_format(),image.has_mipmaps(),context.finish().hex_encode()
    ]
    memo[identity]=key
    return key

func collect_textures(model:Node3D,pool:Dictionary,memo:Dictionary,assign:bool) -> void:
    for mesh:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        for index in mesh.mesh.get_surface_count():
            var material:=mesh.mesh.surface_get_material(index) as StandardMaterial3D
            if material==null:
                continue
            for property in TEXTURE_ROLES:
                var texture:=material.get(property) as Texture2D
                if texture==null:
                    continue
                var key:=decoded_texture_key(texture,TEXTURE_ROLES[property],memo)
                if key.is_empty():
                    continue
                if not pool.has(key):
                    pool[key]=texture
                elif assign and pool[key]!=texture:
                    # Only candidate materials are modified. Existing active art
                    # remains untouched, including if any candidate load fails.
                    material.set(property,pool[key])

func choose_collection(value:String,colorway:String,reuse_textures:bool=false) -> bool:
    if value not in ["high","low"] or colorway not in ["neutral","sage"]:
        return false
    var models:Array[Node3D]=[]
    for specimen in ["column","retail-counter","bench-"+colorway,"ceiling"]:
        var candidate:=load_specimen(specimen,value)
        if candidate==null:
            for created in models:created.free()
            return false
        models.append(candidate)
    if reuse_textures:
        var pool:Dictionary={}
        var memo:Dictionary={}
        if is_instance_valid(art):
            collect_textures(art,pool,memo,false)
        for model in models:
            collect_textures(model,pool,memo,true)
    var staging:=Node3D.new()
    staging.visible=false
    add_child(staging)
    stage_specimen(staging,models[0],Vector3(-2.85,0,-.12),0)
    stage_specimen(staging,models[1],Vector3(-1.28,0,-.06),0)
    stage_specimen(staging,models[2],Vector3(.83,0,.08),0)
    stage_specimen(staging,models[3],Vector3(2.82,.074,-.18),-PI/2)
    var previous:=art
    art=staging
    if is_instance_valid(previous):
        remove_child(previous)
        previous.free()
    art.visible=true
    quality=value
    palette=colorway
    sharing_enabled=reuse_textures
    caption.text="FINISH COLLECTION | %s | %s | texture reuse %s | F1 high  F2 low  F3 palette  F4 reuse" % [quality,palette,"on" if sharing_enabled else "off"]
    return true

func _unhandled_key_input(event:InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_F1:choose_collection("high",palette,sharing_enabled)
            KEY_F2:choose_collection("low",palette,sharing_enabled)
            KEY_F3:choose_collection(quality,"neutral" if palette=="sage" else "sage",sharing_enabled)
            KEY_F4:choose_collection(quality,palette,not sharing_enabled)

extends Node3D
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var s: Dictionary=load("res://scripts/world/villa_exterior_builder.gd").create(self)
    if not s.ok:push_error(str(s));get_tree().quit(1);return
    var stats: Dictionary={"rooms":s.definition.rooms.size(),"routes":s.definition.data.routes.size(),"doors":s.doors.size(),"visible_mesh_instances":0,"hidden_mesh_instances":0,"visible_instance_triangles":0,"unique_visible_mesh_resources":0,"collision_shapes":0,"omni_lights":0,"spot_lights":0,"shadow_light_sources":0,"garden_fit":s.garden_fit,"hardware_fps_certified":false}
    var cache: Dictionary={}
    for mesh in s.root.find_children("*","MeshInstance3D",true,false):
        if not mesh.is_visible_in_tree():stats.hidden_mesh_instances+=1;continue
        stats.visible_mesh_instances+=1
        var id: int=mesh.mesh.get_instance_id()
        if not cache.has(id):cache[id]=int(mesh.mesh.get_faces().size()/3)
        stats.visible_instance_triangles+=cache[id]
    stats.unique_visible_mesh_resources=cache.size()
    stats.collision_shapes=s.root.find_children("*","CollisionShape3D",true,false).size()
    for light in s.root.find_children("*","Light3D",true,false):
        if light is OmniLight3D:stats.omni_lights+=1
        if light is SpotLight3D:stats.spot_lights+=1
        if light.shadow_enabled:stats.shadow_light_sources+=1
    var file:=FileAccess.open("res://docs/qa/villa-exterior/runtime-inventory.json",FileAccess.WRITE)
    file.store_string(JSON.stringify(stats,"  ")+"\n")
    print("[FURNISHED-INVENTORY] ",JSON.stringify(stats))
    s.root.free()
    Effects.level_root=null
    AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit()

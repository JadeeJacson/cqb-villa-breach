extends Node3D
const Upper=preload("res://scripts/world/villa_upper_builder.gd")
func _ready() -> void:
    var s: Dictionary=Upper.create(self)
    if not s.ok:
        push_error(str(s));get_tree().quit(1);return
    var garden: Node3D=s.visual.get_node("garden")
    var before: Dictionary={}
    for m in garden.find_children("*","MeshInstance3D",true,false):
        before[str(m.get_path())]={"aabb":str(m.global_transform*m.get_aabb()),"triangles":m.mesh.get_faces().size()/3,"visible":m.is_visible_in_tree()}
    var fit: Dictionary=load("res://scripts/world/villa_garden_fit.gd").apply(s)
    print("[BOUNDARY-FIT] ",JSON.stringify(fit))
    for m in garden.find_children("*","MeshInstance3D",true,false):
        var old: Dictionary=before[str(m.get_path())]
        print("[GARDEN-MESH] ",JSON.stringify({"name":str(m.name),"before":old,"after_aabb":str(m.global_transform*m.get_aabb()),"after_triangles":m.mesh.get_faces().size()/3,"after_visible":m.is_visible_in_tree()}))
    print("[SKY] ",s.environment.sky.sky_material)
    if s.environment.sky.sky_material is ProceduralSkyMaterial:
        var mat: ProceduralSkyMaterial=s.environment.sky.sky_material
        print("[SKY-GROUND] ",mat.ground_bottom_color," horizon=",mat.ground_horizon_color)
    for room in s.definition.data.rooms:
        if room.id in ["b1.arrival","b1.lightwell","upper.closet","service.kitchen","west.storage"]:print("[ROOM] ",JSON.stringify(room))
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    get_tree().quit(0)

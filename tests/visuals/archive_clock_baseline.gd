extends SceneTree
## Run with --path pointing to the parent revision, not the updated clock.
const Props:=preload("res://scripts/props/props_lib.gd")
const B1:=preload("res://scripts/world/villa_basement_builder.gd")
const G:=preload("res://scripts/props/props_geo.gd")
func _initialize()->void:run.call_deferred()
func save(item: Node, path: String)->bool:
    var doc:=GLTFDocument.new();var state:=GLTFState.new();var err:=doc.append_from_scene(item,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    print("CLOCK_BASELINE ",item.name," tris=",G.tri_count(item)," result=",err)
    return err==OK
func run()->void:
    var args:=OS.get_cmdline_user_args()
    if args.size()!=1:push_error("Expected one existing absolute output directory");quit(1);return
    var out:=args[0]
    var cat:=Props.make("clock_wall",{"seed":181})
    root.add_child(cat)
    var old=cat.get_node("Visual/ClockFx");old.set_process(false);old._apply_time(36.30)
    var cat_ok:=save(cat,out.path_join("catalog.glb"))
    var h:=Node3D.new();root.add_child(h);var scene:=B1.create(h)
    if not scene.get("ok",false):print("BASELINE B1 ERROR ",scene.get("error"));quit(1);return
    var art:Node3D=scene.b1_visual.get_node("B1VisibleStage2")
    var at:=Vector3(-3.95,-1.17,-13.865)
    var prop:=Node3D.new();prop.name="ArchiveClock";root.add_child(prop)
    for id in ["ClockRim","ClockFace","ClockHour","ClockMinute"]:
        var original:MeshInstance3D=art.get_node(id)
        var copy:=MeshInstance3D.new();copy.name=id;copy.mesh=original.mesh;copy.material_override=original.material_override;copy.transform=original.transform;copy.position-=at
        prop.add_child(copy)
    var archive_ok:=save(prop,out.path_join("archive.glb"))
    prop.free();h.free();cat.free();quit(int(not (cat_ok and archive_ok)))

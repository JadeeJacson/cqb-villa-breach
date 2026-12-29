extends SceneTree
## Test public clock factory and native display meshes without changing the clock source.
const Maker:=preload("res://scripts/props/prop_clutter.gd")
const Display:=preload("res://scripts/props/radio_alarm_display.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok: failed+=1;print("DIGIT_CACHE_FAIL ",label)
func _initialize()->void:
    var live:Array[Node3D]=[]
    var mesh_a:Mesh
    var keep:Mesh
    for i in 16:
        var radio:=Maker.radio_alarm({"seed":681+i})
        live.append(radio);root.add_child(radio)
        var controller:=radio.get_node("AlarmDisplay") as Display
        controller.set_process(false)
        controller.apply_minute(123)
        var mesh:=controller.display.mesh
        if i==0:mesh_a=mesh
        ck(mesh==mesh_a,"same minute shares across factory instances "+str(i))
        ck(controller.visible_text()=="02:03","independent state")
        if i%2==1:
            controller.apply_minute(124)
            if keep==null:keep=controller.display.mesh
            ck(controller.display.mesh==keep and keep!=mesh_a,"second minute shares separately")
    var first:=live[0].get_node("AlarmDisplay") as Display
    var preserved:=mesh_a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
    var mat:=first.display.material_override
    for minute in range(125,183):first.apply_minute(minute)
    ck(mesh_a.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==preserved,"eviction does not modify live geometry")
    ck(first.display.material_override==mat,"display material belongs to instance")
    ck((live[2].get_node("Digits") as MeshInstance3D).mesh==mesh_a,"unchanged live clock retains evicted mesh")
    first.apply_minute(123)
    ck(first.display.mesh!=mesh_a and first.display.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==preserved,"evicted value rebuilt identically")
    var sampled:=first.display.mesh
    first.apply_minute(1563)
    ck(first.display.mesh==sampled,"modulo day reuses same minute")
    for radio in live:radio.free()
    print("[DIGIT-SHARING] checks=%d failed=%d" % [checks,failed]);quit(int(failed>0))

extends Node
## Isolated CPU construction of the real decorative cloth's shared mesh bank.
## No map, gameplay, display, FPS or driver profiling. No cache is retained.
const FX:=preload("res://scripts/world/curtain_breeze.gd")
const SRC:="res://assets/environment/villa_living/curtain.gltf"
func _ready()->void:run.call_deferred()
func run()->void:
    var panel:Node3D=(load(SRC) as PackedScene).instantiate()
    var stock:Mesh=panel.get_node("curtain__VL_Curtain").mesh
    var warm:=FX._build_shape_mesh(stock)
    if warm==null or warm.get_blend_shape_count()!=2:
        panel.free();get_tree().quit(1);return
    warm=null
    var times:Array[int]=[]
    var logical_bytes:=0
    for i in 7:
        var started:=Time.get_ticks_usec()
        var bank:=FX._build_shape_mesh(stock)
        times.append(Time.get_ticks_usec()-started)
        if bank==null or bank.get_blend_shape_count()!=2:
            panel.free();get_tree().quit(1);return
        var bytes:=0
        for target in bank.surface_get_blend_shape_arrays(0):
            var pos:PackedVector3Array=target[Mesh.ARRAY_VERTEX]
            var norm:PackedVector3Array=target[Mesh.ARRAY_NORMAL]
            var tangent:PackedFloat32Array=target[Mesh.ARRAY_TANGENT]
            bytes+=12*pos.size()+12*norm.size()+4*tangent.size()
        if logical_bytes>0 and logical_bytes!=bytes:
            panel.free();get_tree().quit(1);return
        logical_bytes=bytes
        bank=null
    times.sort()
    print("[CURTAIN-BANK-CPU] samples_usec=",times," median_usec=",times[3]," logical_target_bytes=",logical_bytes)
    panel.free()
    get_tree().quit(0 if logical_bytes==114000 else 1)

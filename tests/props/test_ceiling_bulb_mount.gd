extends SceneTree
const L=preload("res://scripts/props/prop_light.gd")
const G=preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func ck(ok:bool,msg:String):
    checks+=1
    if not ok:failed+=1;print("MOUNT_FAIL ",msg)
func bounds(m:MeshInstance3D)->AABB:
    return m.global_transform*m.get_aabb()
func consistent(m:MeshInstance3D)->bool:
    var a=m.mesh.surface_get_arrays(0)
    var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    for i in range(0,idx.size() if idx.size() else v.size(),3):
        var i0:=idx[i] if idx.size() else i;var i1:=idx[i+1] if idx.size() else i+1;var i2:=idx[i+2] if idx.size() else i+2
        if (v[i2]-v[i0]).cross(v[i1]-v[i0]).dot(n[i0]+n[i1]+n[i2])<=0.:return false
    return true
func _initialize():run.call_deferred()
func run():
    for pendant in [false,true]:
        for drop in [.34,.62,.89]:
            var opts={"drop":drop,"on":false}
            var lamp:=L.lamp_pendant(opts) if pendant else L.bulb_bare(opts)
            root.add_child(lamp)
            var bulb:=lamp.get_node("Bulb") as Node3D
            var fx=bulb.get_node("LampFx")
            var socket:=lamp.get_child(2 if pendant else 1) as MeshInstance3D
            var body:=bulb.get_child(0) as MeshInstance3D
            var glass:=bounds(fx.envelope)
            var wire:=bounds(fx.filament)
            var shell:=bounds(socket)
            var base:=bounds(body)
            ck(glass.end.y<=shell.position.y+.0001,"envelope hangs below socket")
            ck(shell.position.y<base.end.y and shell.position.y>base.position.y,"screw seated in socket mouth")
            ck(base.position.y<=glass.end.y+.0001,"glass neck meets base")
            ck(glass.encloses(wire),"wire stays inside envelope bounds")
            ck(glass.has_point(fx.light.global_position),"light center inside glass")
            ck(absf(shell.end.y+drop)<.0001,"cord meets top of socket")
            ck(consistent(body) and consistent(fx.envelope) and consistent(socket),"outward geometry and normals")
            ck(not fx.light.shadow_enabled and fx.light.light_energy==0.,"cold state, no extra shadow")
            ck(G.tri_count(lamp)<=(1240 if pendant else 900),"catalog budget")
            if pendant:
                var canopy:=bounds(lamp.get_child(0))
                ck(absf(canopy.end.y)<.0001 and canopy.position.y<-.02,"canopy hangs from ceiling plane")
                ck(consistent(lamp.get_child(0)),"canopy surface orientation")
                ck(bounds(lamp.get_child(-1)).encloses(glass),"bulb within globe bounds")
            print("CEILING_TRI ",pendant," ",G.tri_count(lamp));lamp.free()
    print("[CEILING-MOUNT] checks=",checks," failed=",failed);quit(int(failed>0))

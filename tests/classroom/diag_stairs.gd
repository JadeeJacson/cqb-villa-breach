extends Node3D
## 楼层直连验收：1F→2F→3F→4F 双向（楼梯细节由 NavigationLink3D 拓扑兜底）。
const Builder=preload("res://scripts/classroom/mission_builder.gd")
func _ready() -> void:
    var initialized:Dictionary=await Builder.initialize(self)
    print("[DIAG] initialized.ok=",initialized.get("ok"),initialized.get("error",""))
    if not initialized.ok:
        get_tree().quit(1);return
    await get_tree().physics_frame
    var navmap:=get_world_3d().navigation_map
    var s:Dictionary=Builder.state(self)
    print("[DIAG] stair links=",s.slopes.size())
    # A 翼走廊每层中线 + 双向
    var floors:Array=[
        {"y":0.05,"z":-4.5},{"y":4.85,"z":-9.0},
        {"y":8.45,"z":-18.0},{"y":12.05,"z":-13.5},
        {"y":12.05,"z":-25.0,"wing":"B","x":37.96},
    ]
    var all_ok:=true
    for i in floors.size():
        for j in floors.size():
            if j==i:continue
            var a:Vector3=Vector3(9.12,float(floors[i].y),float(floors[i].z))
            if floors[i].has("wing"):a=Vector3(float(floors[i].x),float(floors[i].y),float(floors[i].z))
            var b:Vector3=Vector3(9.12,float(floors[j].y),float(floors[j].z))
            if floors[j].has("wing"):b=Vector3(float(floors[j].x),float(floors[j].y),float(floors[j].z))
            var path:=NavigationServer3D.map_get_path(navmap,a,b,true)
            var snap:=NavigationServer3D.map_get_closest_point(navmap,b)
            var ok:=not path.is_empty() and Vector2(path[-1].x-snap.x,path[-1].z-snap.z).length()<0.3 and absf(path[-1].y-snap.y)<0.3
            if not ok:all_ok=false
            print("[DIAG] %dF%s -> %dF%s : %s (%d pts)"%[i+1,"B" if floors[i].has("wing") else "",j+1,"B" if floors[j].has("wing") else "","OK" if ok else "BROKEN",path.size()])
    print("[DIAG] ALL_CONNECTED=",all_ok)
    get_tree().quit(0)

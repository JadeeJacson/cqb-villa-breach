extends Node3D
## par 路程实测：出生点依次走完全部敌人/人质/物证锚点的导航路程合计。
const Builder=preload("res://scripts/classroom/mission_builder.gd")
func _ready() -> void:
    var initialized:Dictionary=await Builder.initialize(self)
    print("[ROUTE] ok=",initialized.get("ok"))
    if not initialized.ok:
        get_tree().quit(1);return
    await get_tree().physics_frame
    var s:Dictionary=Builder.state(self)
    var spec:Dictionary=s.spec
    var navmap:=get_world_3d().navigation_map
    var ids:Array=[]
    for row in spec.enemies:ids.append(row.anchor)
    for id in spec.hostages:ids.append(id)
    for row in spec.evidence:ids.append(row.approach)
    var cur:Vector3=Builder.point(self,spec.entry)
    var total:=0.0
    var worst:=0.0
    var worst_id:=""
    for id in ids:
        var at:=Builder.point(self,id)
        var path:=NavigationServer3D.map_get_path(navmap,cur,at,true)
        var seg:=0.0
        for i in range(1,path.size()):seg+=path[i].distance_to(path[i-1])
        total+=seg
        if seg>worst:worst=seg;worst_id=id
        cur=at
    # 撤离回程
    var back:=NavigationServer3D.map_get_path(navmap,cur,Builder.point(self,spec.exit),true)
    var backlen:=0.0
    for i in range(1,back.size()):backlen+=back[i].distance_to(back[i-1])
    total+=backlen
    print("[ROUTE] targets=",ids.size()," total=",total,"m worst=",worst,"m (",worst_id,") return=",backlen,"m")
    print("[ROUTE] villa-calibrated par: S=",total*0.394," A=",total*0.533," B=",total*0.695)
    get_tree().quit(0)

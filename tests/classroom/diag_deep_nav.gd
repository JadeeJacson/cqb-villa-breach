extends Node3D
## 教室深处导航诊断（只读）：量化每间教室的 navmesh 覆盖与走廊→教室深处可达性。
## 跑法：Godot_console --headless --path . res://tests/classroom/diag_deep_nav.tscn
## 不改任何数据；只打印与写 user://classroom-deep-nav.json。
const Builder=preload("res://scripts/classroom/mission_builder.gd")
const CAMPUS="res://data/levels/classroom/classroom.campus.json"

func _ready() -> void:
    seed(20261031)
    var init:Dictionary=await Builder.initialize(self)
    print("[DEEPNAV] init=",init.get("ok")," err=",init.get("error",""))
    if not init.ok:
        get_tree().quit(1);return
    for i in 4:await get_tree().physics_frame
    var s:Dictionary=Builder.state(self)
    var navmap:=get_world_3d().navigation_map
    var campus:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(CAMPUS))
    var origin:=Builder.point(self,s.spec.entry)
    var rows:Array=[]
    var total_pts:=0
    var on_nav:=0
    for r in campus["rooms"]:
        var pos:Array=r["position"]
        var yaw:=deg_to_rad(float(r["yaw_deg"]))
        var b:=Basis(Vector3.UP,yaw)
        var base:=Vector3(pos[0],pos[1],pos[2])
        var size:Array=r["shell_size"]
        var w:=float(size[0]);var dpt:=float(size[2])
        var pts:=0;var hit:=0;var worst:=0.0
        var x:=0.6
        while x<=w-0.6:
            var z:=-0.6
            while z>=-(dpt-0.6):
                var local:=Vector3(x,0.05,z)
                var world:Vector3=base+b*local
                total_pts+=1;pts+=1
                var snap:=NavigationServer3D.map_get_closest_point(navmap,world)
                var gap:=Vector2(world.x-snap.x,world.z-snap.z).length()
                var dy:=absf(world.y-snap.y)
                if gap<=0.10 and dy<=0.25:
                    hit+=1;on_nav+=1
                worst=maxf(worst,gap)
                z-=0.6
            x+=0.6
        # 走廊锚点 -> 教室前门内侧 / 教室中心（局部 3.9,-4.5）
        var cand:Array=[
            {"label":"front_inner","local":Vector3(float(w)-0.9,0.05,-1.4)},
            {"label":"center","local":Vector3(w*0.5,0.05,-dpt*0.5)},
            {"label":"deep_back","local":Vector3(1.75,0.05,-(dpt-1.4))},
        ]
        var probe:Array=[]
        for c in cand:
            var at:Vector3=base+b*c.local
            var path:=NavigationServer3D.map_get_path(navmap,origin,at,true)
            var last:=Vector3.INF if path.is_empty() else path[-1]
            var last_gap:=999.0 if path.is_empty() else Vector2(last.x-at.x,last.z-at.z).length()
            var snap2:=NavigationServer3D.map_get_closest_point(navmap,at)
            var ok:=last_gap<=0.10
            var reach:=last_gap<=1.00
            probe.append({"label":c.label,"ok":ok,"reach1m":reach,"points":path.size(),
                "last_gap":last_gap,"snap_gap":Vector2(at.x-snap2.x,at.z-snap2.z).length()})
        rows.append({"room":r["id"],"variant":r["variant"],"samples":pts,"on_nav":hit,
            "ratio":float(hit)/maxf(1.0,float(pts)),"worst_gap":worst,"probe":probe})
        print("[DEEPNAV] ",r["id"]," ",r["variant"]," on_nav=",hit,"/",pts,
            " (",int(100.0*float(hit)/maxf(1.0,float(pts))),"%)",
            " center reach1m=",probe[1]["reach1m"]," gap=",String.num(probe[1]["last_gap"],2),
            " | front reach1m=",probe[0]["reach1m"]," gap=",String.num(probe[0]["last_gap"],2),
            " | back reach1m=",probe[2]["reach1m"]," gap=",String.num(probe[2]["last_gap"],2))
    var room_ok:int=0
    var room_reach:int=0
    for row in rows:
        var p:Array=row["probe"]
        if bool(p[1]["ok"]) and bool(p[0]["ok"]) and bool(p[2]["ok"]):room_ok+=1
        if bool(p[1]["reach1m"]) and bool(p[0]["reach1m"]) and bool(p[2]["reach1m"]):room_reach+=1
    var report:Dictionary={"scope":"classroom deep nav","points":total_pts,"on_nav":on_nav,
        "coverage":float(on_nav)/maxf(1.0,float(total_pts)),"rooms_fully_reachable":room_ok,
        "rooms_reachable_within_1m":room_reach,
        "rooms":rows}
    FileAccess.open("user://classroom-deep-nav.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
    print("[DEEPNAV-COMPLETE] points=",total_pts," on_nav=",on_nav,
        " coverage=",int(100.0*float(on_nav)/maxf(1.0,float(total_pts))),
        "% rooms_exact_10cm=",room_ok," rooms_within_1m=",room_reach,"/",rows.size())
    if is_instance_valid(Effects.level_root):Effects.level_root=null
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0)

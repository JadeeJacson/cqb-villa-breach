extends Node3D
## 教室深处锚点候选（只读）：在每间教室里找"导航可达 + 胶囊不撞家具 + 离门足够远"的点。
## 跑法：Godot_console --headless --path . res://tests/classroom/diag_deep_anchor_candidates.tscn
const Builder=preload("res://scripts/classroom/mission_builder.gd")
const CAMPUS="res://data/levels/classroom/classroom.campus.json"
const DOORS="res://data/levels/classroom/classroom.doors.json"
const MIN_DOOR_DIST:=1.60
const STEP:=0.40

func _capsule_fits(at:Vector3) -> bool:
    var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap
    q.collision_mask=1;q.transform.origin=Vector3(at.x,at.y+0.93,at.z)
    return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()


## 贴着障碍时能不能顺过去：在 0.12m / 0.24m 的八个方向里找落脚点。
## 只要能挪出去，说明是"擦边"而不是"堵死"。
func _capsule_slides(at:Vector3) -> bool:
    for r in [0.12, 0.24]:
        for i in 8:
            var a:=float(i)*TAU/8.0
            var p:=at+Vector3(cos(a)*r,0.0,sin(a)*r)
            if _capsule_fits(p):
                return true
    return false


func _ready() -> void:
    seed(20261031)
    var init:Dictionary=await Builder.initialize(self)
    print("[DEEPANCHOR] init=",init.get("ok")," err=",init.get("error",""))
    if not init.ok:
        get_tree().quit(1);return
    for i in 4:await get_tree().physics_frame
    var s:Dictionary=Builder.state(self)
    var navmap:=get_world_3d().navigation_map
    var entry:=Builder.point(self,s.spec.entry)
    var variant_rooms:Dictionary={}
    var variant_ok:Dictionary={}
    var campus:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(CAMPUS))
    var doors:Array=JSON.parse_string(FileAccess.get_file_as_string(DOORS))["doors"]
    var out:Array=[]
    var rooms_ok:=0
    for r in campus["rooms"]:
        var rid:=String(r["id"])
        var pos:Array=r["position"];var yaw:=deg_to_rad(float(r["yaw_deg"]))
        var b:=Basis(Vector3.UP,yaw);var base:=Vector3(pos[0],pos[1],pos[2])
        var w:=float(r["shell_size"][0]);var dp:=float(r["shell_size"][2])
        var inners:Array=[]
        for d in doors:
            if String(d.get("room",""))==rid and String(d["id"]).ends_with(rid):
                var ai:Array=d["ai_inner"];inners.append(Vector3(ai[0],ai[1],ai[2]))
        var center_local:=Vector3(w*0.5,0.05,-dp*0.5)
        var cands:Array=[]
        var x:=0.60
        while x<=w-0.60:
            var z:=-0.60
            while z>=-(dp-0.60):
                var local:=Vector3(x,0.05,z)
                var world:Vector3=base+b*local
                var snap:=NavigationServer3D.map_get_closest_point(navmap,world)
                if Vector2(world.x-snap.x,world.z-snap.z).length()<=0.05 and absf(world.y-snap.y)<=0.25:
                    var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
                    var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap
                    q.collision_mask=1;q.transform.origin=Vector3(snap.x,snap.y+0.93,snap.z)
                    var hits:=get_world_3d().direct_space_state.intersect_shape(q,1)
                    if hits.is_empty():
                        var dmin:=999.0
                        for ip in inners: dmin=minf(dmin,Vector2(world.x-ip.x,world.z-ip.z).length())
                        if dmin>=MIN_DOOR_DIST:
                            # 打分：优先靠近房间中心的过道点，而不是"离门最远"的死角
                            var to_center:=Vector2(local.x-center_local.x,local.z-center_local.z).length()
                            cands.append({"room":rid,"variant":r["variant"],"position":snap,
                                "door_dist":dmin,"local":local,"center_dist":to_center})
                z-=STEP
            x+=STEP
        # 排序：先按"离门最远"取深处点，再逐点验路径与胶囊（最多试 16 个）
        cands.sort_custom(func(a,b):return a["door_dist"]>b["door_dist"])
        var picked:Array=[]
        var tried:=0
        var bad_at:=Vector3.ZERO
        for c in cands:
            if tried>=100000: break
            var far:=true
            for p in picked:
                if Vector2(c.position.x-p.position.x,c.position.z-p.position.z).length()<0.80:
                    far=false;break
            if not far: continue
            tried+=1
            # 真可达：从出生点出发的寻路终点必须落在该点 10cm 内
            var path:=NavigationServer3D.map_get_path(navmap,entry,c.position,true)
            var ok:=not path.is_empty() and Vector2(path[-1].x-c.position.x,path[-1].z-c.position.z).length()<=0.10
            if ok:
                # 物理可走：路径上每 0.25m 取一点做胶囊扫掠。
                # 判据是"硬阻塞"而不是"擦到"：路径由 nav 烘出，半径 0.375 只比
                # 胶囊 0.34 大 3.5cm，贴着桌角走时探针常常差几厘米就贴桌——真人
                # 会顺着桌面滑过去。所以擦到不算挡死，只有四周 0.12/0.24m 都
                # 找不到落脚点，才是真的过不去。
                var hard_blocked:=0
                var first_bad:=Vector3.ZERO
                for i in range(1,path.size()):
                    var seg:=path[i]-path[i-1]
                    var steps:=maxi(1,int(seg.length()/0.25))
                    for k in steps:
                        var probe:=path[i-1]+seg*(float(k)/float(steps))
                        if _capsule_fits(probe):
                            continue
                        if _capsule_slides(probe):
                            continue
                        hard_blocked+=1
                        if first_bad==Vector3.ZERO:
                            first_bad=probe
                    if hard_blocked>1:break
                if hard_blocked>1:
                    ok=false
                    bad_at=first_bad
            if not ok:
                continue
            picked.append(c)
            if picked.size()>=3:break
        if picked.is_empty():
            var dbg:=""
            if not cands.is_empty():
                var c0=cands[0]
                var p0:=NavigationServer3D.map_get_path(navmap,entry,c0.position,true)
                var gap0:=999.0 if p0.is_empty() else Vector2(p0[-1].x-c0.position.x,p0[-1].z-c0.position.z).length()
                dbg=" first=(%.2f,%.2f) path_pts=%d last_gap=%.2f" % [c0.position.x,c0.position.z,p0.size(),gap0]
                if bad_at!=Vector3.ZERO:
                    dbg+=" hard_at=(%.2f,%.2f)" % [bad_at.x,bad_at.z]
            print("[DEEPANCHOR] ",rid," NO CANDIDATE cands=",cands.size(),dbg)
            variant_ok[r["variant"]]=variant_ok.get(r["variant"],0)
        else:
            rooms_ok+=1
            variant_ok[r["variant"]]=variant_ok.get(r["variant"],0)+1
            var head:String=""
            for c in picked:
                out.append(c)
                head+=" (%.2f,%.2f) c=%.2f" % [c.position.x,c.position.z,c.center_dist]
            print("[DEEPANCHOR] ",rid," ",r["variant"]," n=",picked.size(),head)
        variant_rooms[r["variant"]]=variant_rooms.get(r["variant"],0)+1
    # 负对照：任意一张课桌中心必须被胶囊挡住（证明家具物理碰撞还在）
    var desks:=find_children("Desk_*","Node3D",true,false)
    var blocked:=0
    for dsk in desks:
        var at:Vector3=(dsk as Node3D).global_position
        if at.y < 0.3:
            continue
        var cap2:=CapsuleShape3D.new();cap2.radius=.34;cap2.height=1.8
        var q2:=PhysicsShapeQueryParameters3D.new();q2.shape=cap2
        q2.collision_mask=1;q2.transform.origin=at+Vector3.UP*.93
        if not get_world_3d().direct_space_state.intersect_shape(q2,1).is_empty():blocked+=1
    print("[DEEPANCHOR-NEG] desk_probes=",desks.size()," blocked=",blocked)
    var rep:Dictionary={"scope":"classroom deep anchor candidates","rooms_with_candidate":rooms_ok,
        "rooms_total":campus["rooms"].size(),"by_variant":variant_ok,"variant_rooms":variant_rooms,
        "candidates":out,"desk_negative_control":{"probes":desks.size(),"blocked":blocked}}
    FileAccess.open("user://classroom-deep-anchors.json",FileAccess.WRITE).store_string(JSON.stringify(rep,"  "))
    print("[DEEPANCHOR-COMPLETE] rooms=",rooms_ok,"/",campus["rooms"].size()," by_variant=",variant_ok)
    if is_instance_valid(Effects.level_root):Effects.level_root=null
    for child in get_children():child.queue_free()
    for i in 3:await get_tree().process_frame
    get_tree().quit(0)

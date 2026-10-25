extends "res://scripts/fps/ak/fps_ak_view.gd"
## Stage 03 isolated FPS view: refined hands + AK tactical reload.
## Ownership/rounds live only in fps_reload_rules.gd; this view animates and requests events.
## Not wired to production Player / ammo / Enemy / Buddy / Hitboxes.
const Rules=preload("res://scripts/fps/ak/fps_reload_rules.gd")
const Timeline=preload("res://scripts/fps/ak/fps_reload_timeline.gd")
const ReloadMotion=preload("res://scripts/fps/ak/fps_ak_reload_motion.gd")
const Presentation=preload("res://scripts/fps/ak/fps_ak_presentation.gd")
const SUPPORT_PATH:="res://assets/fps/ak/hands_v3/support_grip.json"
const HandPose=preload("res://scripts/fps/ak/fps_hand_pose.gd")
const HandAction=preload("res://scripts/fps/ak/fps_hand_action.gd")
const SHAPES_PATH:="res://assets/fps/ak/hands_v3/grip_shapes.json"
## Pouch slots (view space, below/left of the frame like a belt/chest pouch row).
## Magazines ride top-down (floor plate up, front toward the body) so the hand comes from above.
const POUCH_ORIGIN:=Vector3(-0.13,-0.40,-0.26)
const POUCH_STEP:=Vector3(0.050,0.0,0.004)
const POUCH_BASIS_EULER:=Vector3(PI+0.25,0.20,0.0)
const CONVERGE_SECONDS:=0.10
## Palm-centre offset from the magazine centreline (left face at x=-0.0185); solved against the
## shell so the glove does not sink into the held magazine (stage-3 surface audit).
const PALM_OUT_X:=-0.046
## 0 disables the preview, 0.55 is restrained, 1.0 is the stronger review preset.
@export_range(0.0,2.0,0.05) var motion_strength:=1.0
var motion_clock:=0.0
var rules:=Rules.new()
var shapes:Dictionary={}
var support_profile:Dictionary={}
var support_reference_pose:Dictionary={} # authored closed grip, independent of ADS transition
var standoff:={"R":Vector3.ZERO,"L":Vector3.ZERO}
var refine_hands:=true
var distribute:=true
var mags:Dictionary={}           # id -> Node3D
var pouch_slots:Array[Node3D]=[]
var hand_socket:Node3D
var hold:Transform3D              # wrist goal expressed in the magazine frame
var palm_local:Vector3
var reload_t:=0.0
const TRIGGER_CURL_DEG:=[12.0,18.0,12.0]   # 【实验】扳机手指满扣时三节的卷曲角（度）
var trigger_pull:=0.0                  # 【实验】0..1，导演每帧写入；0 = 不介入
var rate:=0.0                     # 1 forward, -CANCEL_RATE reverse, 0 idle
var paused:=false
var pending_begin:=false
var attempt:={}
var event_log:Array[Dictionary]=[]
var request_failures:Array[String]=[]
var reparent_log:Array[Dictionary]=[]
var settle:Dictionary={}         # id -> {from:Transform3D, to:Transform3D, left:float}
var twist_center_override:Dictionary={} # Empty preserves legacy V3 palm-up branch.
var twist_report:={"R":{},"L":{}}
var support_goal_error:=0.0
var last_phase:="ready"
var magazine_node:Node3D      # held magazine (surface-audit hook)
## 手部动作叠加（投掷/互动/检视）：导演每帧写入 {"a":动作枚举,"p":进度0..1}；空字典=不介入。
var hand_action:Dictionary={}
var prop_kind:="frag"             # 手雷道具外观："frag" / "flash"
var hand_prop:MeshInstance3D
## 肘部极向量（视图空间）：决定肘往哪边撑。左手握护木时肘要下沉，前臂才会从画面左下斜着伸向护木
var pole_offset:={"R":Vector3(0.48,-0.47,-0.20),"L":Vector3(-0.48,-0.47,-0.20)}

func _get_arms_asset() -> String:
    return "res://assets/fps/ak/hands_v3/arms_ads.gltf"

func _ready() -> void:
    super._ready()
    if not failure.is_empty():return
    # Manual ADS sampling plus custom grip layers must start from a clean authored
    # reference, not the previously modified bone pose. Only off-gun blend releases it.
    animation.seek(ADS_SECONDS,true)
    for i in skeleton.get_bone_count():
        var bone:=skeleton.get_bone_name(i)
        if bone.ends_with(".L") and (bone.begins_with("finger") or bone.begins_with("metacarpal")):
            support_reference_pose[i]=skeleton.get_bone_pose_rotation(i)
    animation.seek(amount*ADS_SECONDS,true)
    shapes=HandPose.load_shapes(SHAPES_PATH)
    for side in ["R","L"]:
        var key="grip_"+side
        var s:Array=shapes.get("standoff_wrist_local_m",{}).get(key,[0,0,0])
        standoff[side]=Vector3(s[0],s[1],s[2])
    if FileAccess.file_exists(SUPPORT_PATH):support_profile=JSON.parse_string(FileAccess.get_file_as_string(SUPPORT_PATH))
    _build_hold()
    _build_magazines()
    rules.ownership_changed.connect(_on_ownership)
    rules.reset()
    sample(amount)

func _build_hold() -> void:
    # Palm centre and palm normal in wrist space, measured on the real skeleton.
    var w:=skeleton.find_bone("wrist.L")
    var wrist:=IK.world(skeleton,w)
    var c:=Vector3.ZERO
    for k in range(1,5):c+=IK.world(skeleton,skeleton.find_bone("metacarpal%d.L"%k)).origin
    c/=4.0
    var tip:=IK.world(skeleton,skeleton.find_bone("finger3-1.L")).origin
    var side:=IK.world(skeleton,skeleton.find_bone("finger2-1.L")).origin-IK.world(skeleton,skeleton.find_bone("finger5-1.L")).origin
    var fwd:=(tip-wrist.origin).normalized()
    var normal:=side.cross(fwd).normalized()
    # Sign: at the authored support grip the palm faces the handguard.
    var hg:=weapon.to_global(Vector3(0,0.04,-0.23))
    if normal.dot(hg-c)<0:normal=-normal
    palm_local=wrist.affine_inverse()*c
    var f_l:=(wrist.basis.inverse()*fwd).normalized()
    var n_l:=(wrist.basis.inverse()*normal).normalized()
    # Desired in magazine frame: palm on the left face (facing +X), fingers up/forward along the
    # front edge toward the hook, wrist below -> forearm stays under the magazine in view.
    var want_n:=Vector3(1,0,0)
    var want_f:=Vector3(0,0.75,-0.65).normalized()
    want_f=(want_f-want_n*want_f.dot(want_n)).normalized()
    var src:=Basis(n_l,f_l,n_l.cross(f_l).normalized()).orthonormalized()
    var dst:=Basis(want_n,want_f,want_n.cross(want_f).normalized()).orthonormalized()
    var b:=dst*src.inverse()
    var palm_target:=Vector3(PALM_OUT_X,-0.050,-0.030)
    hold=Transform3D(b,palm_target-b*palm_local)

func _build_magazines() -> void:
    var a:=Asset.find_named(weapon,"WPN_Magazine")
    mags["A"]=a
    for id in ["B","C"]:
        var m:Node3D=a.duplicate()
        m.name="WPN_Magazine_"+id
        mags[id]=m
        add_child(m)
    a.set_meta("demo_id","A")
    for i in 3:
        var slot:=Node3D.new();slot.name="PouchSlot%d"%i
        slot.transform=Transform3D(Basis.from_euler(POUCH_BASIS_EULER),POUCH_ORIGIN+POUCH_STEP*i)
        add_child(slot);pouch_slots.append(slot)
        var pouch:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(0.048,0.090,0.080);pouch.mesh=box
        var mat:=StandardMaterial3D.new();mat.albedo_color=Color("3d4436");mat.roughness=0.95;pouch.material_override=mat
        pouch.position=Vector3(0,-0.040,0.0);pouch.name="LabPouchPlaceholder";slot.add_child(pouch)
    hand_socket=Node3D.new();hand_socket.name="LeftHandSocket";add_child(hand_socket)
    _set_layer(self,1<<9)

func pouch_transform(slot:int) -> Transform3D:
    # Magazine-in-pouch pose (view space): only the upper body stands proud of the pouch.
    return pouch_slots[slot].global_transform

func _parent_for(where:String) -> Node3D:
    if where=="weapon":return weapon
    if where=="hand":return hand_socket
    if where.begins_with("pouch:"):return pouch_slots[int(where.substr(6))]
    return null

func _local_for(where:String) -> Transform3D:
    if where=="weapon":return Timeline.seated()
    if where=="hand":return hold.affine_inverse()
    return Transform3D.IDENTITY

func _on_ownership(id:String, where:String, reason:String) -> void:
    var node:Node3D=mags.get(id)
    var parent:=_parent_for(where)
    if node==null or parent==null:return
    var before:=node.global_transform
    if node.get_parent()!=parent:
        if node.get_parent()!=null:node.reparent(parent,true)
        else:parent.add_child(node)
    var after:=node.global_transform
    var goal:=_local_for(where)
    if reason=="reset":
        node.transform=goal;settle.erase(id)
    else:
        var residual:=node.transform.origin.distance_to(goal.origin)
        var angle:=rad_to_deg((node.transform.basis.get_rotation_quaternion().inverse()*goal.basis.get_rotation_quaternion()).get_angle())
        reparent_log.append({"id":id,"to":where,"reason":reason,"t":reload_t,"world_jump_m":before.origin.distance_to(after.origin),"world_jump_deg":rad_to_deg((before.basis.get_rotation_quaternion().inverse()*after.basis.get_rotation_quaternion()).get_angle()),"residual_m":residual,"residual_deg":angle})
        settle[id]={"from":node.transform,"to":goal,"left":CONVERGE_SECONDS}

## Public lab API --------------------------------------------------------------------------
func request_reload() -> Dictionary:
    if rate!=0.0 or pending_begin:return {"ok":false,"reason":"busy"}
    if rules.weapon_magazine()=="":return {"ok":false,"reason":"from_empty_not_animated_stage03"}
    pending_begin=true
    return {"ok":true,"pending":amount>0.0}

func cancel_reload() -> Dictionary:
    if pending_begin and rate==0.0:pending_begin=false;return {"ok":true,"reason":"pending_dropped"}
    if rate<=0.0:return {"ok":false,"reason":"not_reloading"}
    var r:=rules.cancel(attempt.get("token",-1),reload_t>=Timeline.T_HOOK)
    if r.ok:rate=-Timeline.CANCEL_RATE
    return r

func reset_demo() -> void:
    motion_clock=0.0
    rate=0.0;reload_t=0.0;paused=false;pending_begin=false;attempt={};settle.clear()
    rules.reset()
    sample(amount)

func reloading() -> bool:
    return rate!=0.0

func advance(delta:float) -> void:
    if delta<0 or not failure.is_empty():return
    if paused:sample(amount);return
    if pending_begin and rate==0.0:
        if amount>0.0:
            motion_clock+=delta
            sample(move_toward(amount,0.0,delta/ADS_SECONDS));return
        var b:=rules.begin()
        pending_begin=false
        if b.ok:attempt=b;rate=1.0;reload_t=0.0
    if rate==0.0:
        motion_clock+=delta
        sample(move_toward(amount,1.0 if wants_ads else 0.0,delta/ADS_SECONDS));return
    _step_timeline(delta)

func _step_timeline(delta:float) -> void:
    var clock_start:=motion_clock
    var time_start:=reload_t
    var target:=reload_t+delta*rate
    if rate>0:target=minf(target,Timeline.T_END)
    else:target=maxf(target,0.0)
    # Fire every crossed marker in order; pose exactly at each marker first so ownership
    # transfers happen at the authored pose regardless of frame rate.
    for m in Timeline.crossed(reload_t,target):
        _settle_tick(maxf(0.0,absf(float(m[1])-reload_t)/maxf(absf(rate),0.0001)))
        motion_clock=clock_start+absf(float(m[1])-time_start)/maxf(absf(rate),0.0001)
        reload_t=m[1];_pose(0.0,reload_t)
        var event:String=m[0] if rate>0 else Rules.INVERSE.get(m[0],"")
        if event!="":_request(event)
    _settle_tick(absf(target-reload_t)/maxf(absf(rate),0.0001))
    reload_t=target
    motion_clock=clock_start+delta
    if rate<0 and reload_t<=0.0:
        _request("reload_abort");rate=0.0;reload_t=0.0
    elif rate>0 and reload_t>=Timeline.T_END:
        rate=0.0;reload_t=0.0
    _pose(0.0,reload_t if rate!=0.0 else 0.0)

func _request(event:String) -> void:
    var r:=rules.request(attempt.get("token",-1),event)
    event_log.append({"event":event,"t":reload_t,"motion_clock":motion_clock,"ok":r.ok,"reason":r.get("reason","")})
    if not r.ok:request_failures.append("%s@%.3f:%s"%[event,reload_t,r.reason])

func _settle_tick(dt:float) -> void:
    for id in settle.keys():
        var s:Dictionary=settle[id]
        s.left=maxf(0.0,float(s.left)-dt)
        var k:=1.0-float(s.left)/CONVERGE_SECONDS
        var node:Node3D=mags[id]
        node.transform=Transform3D((s.from as Transform3D).basis.slerp((s.to as Transform3D).basis,k),(s.from as Transform3D).origin.lerp((s.to as Transform3D).origin,k))
        if s.left<=0.0:settle.erase(id)

## Base API: ADS sampling keeps working (no reload active).
func sample(value:float) -> void:
    if not failure.is_empty():return
    amount=clampf(value,0,1)
    _pose(amount,reload_t if rate!=0.0 else 0.0)

func support_shape_weights(t:float) -> Dictionary:
    var held:=rules.held_magazine()!="" or (t>Timeline.T_REACH*0.75 and t<Timeline.T_END-0.2 and rate!=0.0)
    var on_gun:=1.0-_support_off_weight(t)
    return {"grip_L":on_gun,"mag_L":(1.0-on_gun) if held else 0.0}

func _support_off_weight(t:float) -> float:
    if rate==0.0 and t<=0.0:return 0.0
    return Timeline.sease(0.0,Timeline.T_REACH,t)*(1.0-Timeline.sease(Timeline.T_SEAT,Timeline.T_END-0.05,t))

func _presentation_pose(ads:float) -> Transform3D:
    return Presentation.pose(ads)

func _pose(ads:float,t:float) -> void:
    amount=ads
    animation.seek(amount*ADS_SECONDS,true)
    skeleton.force_update_all_bone_transforms()
    var ho:=HandAction.sample(hand_action) if rate==0.0 else {}
    var open_l:float=float((ho.get("L",{}) as Dictionary).get("open",0.0))
    var open_r:float=float((ho.get("R",{}) as Dictionary).get("open",0.0))
    if refine_hands:
        var on_gun:=1.0-_support_off_weight(t)
        for i in support_reference_pose:
            skeleton.set_bone_pose_rotation(i,skeleton.get_bone_pose_rotation(i).slerp(support_reference_pose[i],on_gun))
        skeleton.force_update_all_bone_transforms()
        var weights:={"grip_R":1.0}
        weights.merge(support_shape_weights(t))
        HandPose.apply_shapes(skeleton,shapes.get("shapes",{}),weights)
        HandPose.open_hand(skeleton,"R",open_r)   # 手部动作叠加：松手/平手（0 = 不介入）
        HandPose.open_hand(skeleton,"L",open_l)
        if trigger_pull>0.0001 and open_r<=0.0:HandPose.curl(skeleton,["finger2-1.R","finger2-2.R","finger2-3.R"],TRIGGER_CURL_DEG,trigger_pull)   # 【实验】扳机手指
    weapon.transform=_presentation_pose(amount)*Timeline.weapon_offset(t)*ReloadMotion.sample(t,motion_strength)*ReloadMotion.hold(motion_clock,ads,t,motion_strength)
    for side in ["R","L"]:
        var target=Asset.find_named(weapon,"WPN_Grip_R" if side=="R" else "WPN_Support_L").global_position
        # basis 保留缩放（v4 整套 ×0.90 缩放壳，手腕骨架同带 0.9，掌心偏移按 0.9 算才自洽）
        var basis: Basis=weapon.global_basis*reference[side]
        var c:Vector3=contact[side]-(standoff[side] if refine_hands else Vector3.ZERO)
        if side=="L" and refine_hands and not support_profile.is_empty():
            var q:Array=support_profile.wrist_weapon_quaternion_xyzw
            basis=weapon.global_basis*Basis(Quaternion(q[0],q[1],q[2],q[3]))
            var p:Array=support_profile.wrist_weapon_origin_m
            var local_wrist:=Vector3(p[0],p[1],p[2])
            c=basis.inverse()*(target-weapon.to_global(local_wrist))
        var goal=Transform3D(basis,target-basis*c)
        if side=="L":goal=_support_goal(goal,t)
        if ho.has(side):goal=HandAction.apply_goal(self,goal,ho[side])
        var pole=to_global(pole_offset[side])
        var result=IK.solve(skeleton,side,goal,pole)
        if not result.ok:
            var label="%s at %.4f/t%.3f: %s"%[side,amount,t,str(result)]
            if not solver_failures.has(label):solver_failures.append(label)
        if distribute and refine_hands:twist_report[side]=HandPose.distribute_twist(skeleton,side,goal.basis,twist_center_override.get(side,null))
        var wrist_xf:=IK.world(skeleton,skeleton.find_bone("wrist."+side))
        if side=="L":support_goal_error=wrist_xf.origin.distance_to(goal.origin)
        contact_error[side]=(wrist_xf*c).distance_to(target) if ((side=="R" or _support_off_weight(t)<=0.0) and not ho.has(side)) else 0.0
    if hand_socket!=null:hand_socket.global_transform=IK.world(skeleton,skeleton.find_bone("wrist.L"))
    _update_hand_prop(bool(ho.get("prop",false)))
    magazine_node=mags.get(rules.held_magazine())
    last_phase=Timeline.phase(t) if rate!=0.0 else ("ready" if amount<1 else "ads")
    update_optic()

## 投掷时右手里的手雷（占位几何：圆柱 + 保险环），只在“摸到雷 → 出手”之间可见。
func _update_hand_prop(show:bool) -> void:
    if hand_prop==null:
        if not show:return
        hand_prop=MeshInstance3D.new();hand_prop.name="HandGrenadeProp"
        var cyl:=CylinderMesh.new();cyl.top_radius=0.026;cyl.bottom_radius=0.026;cyl.height=0.085;hand_prop.mesh=cyl
        hand_prop.layers=1<<9
        add_child(hand_prop)
    if hand_prop.get_meta("kind","")!=prop_kind:
        var mat:=StandardMaterial3D.new()
        mat.albedo_color=Color("4a5a3a") if prop_kind=="frag" else Color("8d9199")
        mat.roughness=0.7
        hand_prop.material_override=mat
        hand_prop.set_meta("kind",prop_kind)
    hand_prop.visible=show
    if show:
        # 握在右手掌心：腕骨局部 +Y=指向、-X=掌心朝向（沙箱实测：指尖卷向 -X），轴线横跨手掌（Z）
        hand_prop.global_transform=IK.world(skeleton,skeleton.find_bone("wrist.R"))*Transform3D(Basis.from_euler(Vector3(PI*0.5,0,0)),Vector3(-0.045,0.085,0.0))

func _mag_world_on_path(t:float) -> Dictionary:
    var p:=Timeline.mag_weapon_path(t)
    if p.valid:return {"valid":true,"xf":weapon.global_transform*(p.xf as Transform3D)}
    return {"valid":false}

## Left-hand goal along the reload: derived from where the magazine has to be.
func _support_goal(on_gun:Transform3D,t:float) -> Transform3D:
    if rate==0.0 and t<=0.0:return on_gun
    var st:=int(attempt.get("stow_slot",0)) if attempt.has("stow_slot") else rules.stow_slot
    var dr:=rules.draw_slot
    var stow_xf:=pouch_transform(maxi(st,0))*hold
    var draw_xf:=pouch_transform(maxi(dr,0))*hold
    var seated_grip:=weapon.global_transform*Timeline.seated()*hold
    var clear_grip:=weapon.global_transform*Timeline.rocked(Timeline.ROCK,Timeline.CLEAR_DROP)*hold
    if t<Timeline.T_REACH:
        return _blend(on_gun,seated_grip,Timeline.sease(0.0,Timeline.T_REACH,t))
    var path:=_mag_world_on_path(t)
    if path.valid and t<Timeline.T_SEAT:return path.xf*hold
    if t<Timeline.T_STOW:return _arc(clear_grip,stow_xf,Timeline.sease(Timeline.T_CLEAR,Timeline.T_STOW,t))
    if t<Timeline.T_DRAW:return _arc(stow_xf,draw_xf,Timeline.sease(Timeline.T_STOW,Timeline.T_DRAW,t),0.015)
    if t<Timeline.T_APPROACH:return _arc(draw_xf,clear_grip,Timeline.sease(Timeline.T_DRAW,Timeline.T_APPROACH,t))
    if t<Timeline.T_SEAT:return path.xf*hold
    return _blend(seated_grip,on_gun,Timeline.sease(Timeline.T_SEAT,Timeline.T_END-0.05,t))

static func _blend(a:Transform3D,b:Transform3D,k:float) -> Transform3D:
    return Transform3D(a.basis.orthonormalized().slerp(b.basis.orthonormalized(),k),a.origin.lerp(b.origin,k))

## Quadratic arc in view space dipping outward/down so the carry reads as a hand path, not a slide.
func _arc(a:Transform3D,b:Transform3D,k:float,lift:=0.04) -> Transform3D:
    var la:=global_transform.affine_inverse()*a
    var lb:=global_transform.affine_inverse()*b
    var mid:=(la.origin+lb.origin)*0.5+Vector3(-0.03,-lift,0.02)
    var p:=la.origin.lerp(mid,k).lerp(mid.lerp(lb.origin,k),k)
    return global_transform*Transform3D(la.basis.orthonormalized().slerp(lb.basis.orthonormalized(),k),p)

## Surface-audit hooks (tools/fps/dump_hand_surface.gd) ------------------------------------
func surface_samples(mode:String) -> Array:
    if mode=="reload_hold":return [["rest",0.0],["reload_0.64",0.64]]
    if mode=="reload":
        var out:=[["rest",0.0]]
        for t in [0.20,0.34,0.50,0.64,0.80,1.00,1.30,1.46,1.70,1.96,2.12,2.30,2.42,2.60]:out.append(["reload_%.2f"%t,t])
        return out
    return [["rest",0.0],["hip",0.0],["mid",0.5],["ads",1.0]]

func apply_surface_sample(s:Array) -> void:
    if str(s[0]).begins_with("reload_"):
        _drive_to(float(s[1]))
    else:
        sample(float(s[1]))

## Deterministic forward drive used by probes/capture: from ready, start, then step at 60 Hz.
func _drive_to(t:float) -> void:
    if rate==0.0:
        reset_demo();sample(0.0);request_reload();advance(0.0)
    var steps:=int(ceil(maxf(0.0,t-reload_t)*60.0))
    for i in steps:advance(minf(1.0/60.0,t-reload_t))

func surface_group(mi:Node) -> String:
    for id in mags:
        if (mags[id] as Node).is_ancestor_of(mi):return "magazine_held" if rules.location.get(id,"")=="hand" else ("magazine" if rules.location.get(id,"")=="weapon" else "magazine_pouch")
    return "weapon"

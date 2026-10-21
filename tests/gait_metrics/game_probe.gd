extends Node3D
## Game-order probe: mirrors Enemy._physics_process order (rig.update first, then
## velocity/yaw are written and move_and_slide runs), velocity is set directly
## like Enemy._move (no acceleration), with nav-like heading changes and noise.
## Records what the player sees: sole points after move_and_slide.
const SEQ=[ # [t_end, speed, mode, crouch, label]
	[1.0,0.0,"still",0,"idle"],
	[6.0,1.15,"wiggle",0,"patrol_1.15"],
	[10.0,1.9,"wiggle",0,"suspicious_1.9"],
	[14.0,2.33,"wiggle",0,"combat_2.33"],
	[18.0,3.1,"wiggle",0,"combat_3.1"],
	[22.0,4.1,"wiggle",0,"rush_4.1"],
	[27.0,1.15,"stopgo",0,"stop_go"],
	[32.0,1.55,"strafe",0,"strafe_face_1.55"],
	[36.0,.5,"wiggle",1,"crouch_0.5"],
	[37.0,0.0,"still",0,"end"]]
var args:={}
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv:=a.trim_prefix("--").split("=",true,1)
		args[kv[0]]=kv[1] if kv.size()>1 else "1"
	run.call_deferred()
func run() -> void:
	seed(7);Effects.level_root=self
	var rng:=RandomNumberGenerator.new();rng.seed=20261022
	var out_dir:String=args.get("out","/data/vb/g2")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
	var fs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(400,.2,400);fs.shape=box;fs.position.y=-.1;floor_body.add_child(fs);add_child(floor_body)
	var body:=Enemy.new();add_child(body);body.set_process(false);body.set_physics_process(false)
	var rig=body._rig
	var sk:Skeleton3D=rig.actor.skeleton
	var sole:={}
	for side in ["L","R"]:
		var ft:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
		var ball:=sk.get_bone_global_pose(sk.find_bone("toe2-1."+side)).origin
		sole["heel."+side]=ft.affine_inverse()*Vector3(ft.origin.x,0,ft.origin.z-.06)
		sole["ball."+side]=ft.affine_inverse()*Vector3(ball.x,0,ball.z)
	var legs:=[]
	for b in ["upperleg01.L","lowerleg01.L","foot.L","upperleg01.R","lowerleg01.R","foot.R","pelvis"]:legs.append(sk.find_bone(b))
	var dt:=1.0/60.0;var t:=0.0;var seg:=0
	var heading:=0.0;var next_turn:=0.0;var face_point:=Vector3(0,0,-30)
	var frames:=[]
	while seg<SEQ.size():
		var row:Array=SEQ[seg]
		var t0:float=0.0 if seg==0 else SEQ[seg-1][0]
		# --- Enemy order: rig first (sees last frame's slid velocity) ---
		rig.crouch=float(row[3]);rig.set_pose_named("relaxed")
		rig.update(dt,Vector2(body.velocity.x,body.velocity.z).length())
		var pre:=[]
		for key in ["heel.L","ball.L","heel.R","ball.R"]:
			var q0:Vector3=sk.global_transform*(sk.get_bone_global_pose(sk.find_bone("foot."+key.get_slice(".",1)))*sole[key])
			pre.append([q0.x,q0.y,q0.z])
		# --- then AI writes velocity + yaw and slides ---
		var speed:float=row[1]
		var want:=Vector3.ZERO
		match String(row[2]):
			"wiggle":
				if t>=next_turn:heading+=rng.randf_range(-.45,.45);next_turn=t+rng.randf_range(.4,1.0)
				want=Vector3(-sin(heading),0,-cos(heading))*speed
			"stopgo":
				var on:=fmod(t-t0,1.0)<.55
				want=Vector3(-sin(heading),0,-cos(heading))*(speed if on else 0.0)
			"strafe":
				var to:=face_point-body.global_position;to.y=0
				var side:=Vector3(-to.z,0,to.x).normalized()*(1.0 if fmod(t-t0,2.5)<1.25 else -1.0)
				want=side*speed
		if want.length()>.01:want+=Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1))*.04*speed
		body.velocity=Vector3(want.x,-1.0,want.z)
		if String(row[2])=="strafe":
			var to2:=face_point-body.global_position
			body.rotation.y=lerp_angle(body.rotation.y,atan2(to2.x,to2.z)+PI,dt*10.0)
		elif want.length()>.01:
			body.rotation.y=lerp_angle(body.rotation.y,atan2(want.x,want.z)+PI,dt*8.0)
		body.move_and_slide()
		# --- what is rendered this frame (render-time hooks run first) ---
		if rig.has_method("_process"):rig._process(dt)
		var xf:=sk.global_transform
		var pts:=[]
		for key in ["heel.L","ball.L","heel.R","ball.R"]:
			var q:Vector3=xf*(sk.get_bone_global_pose(sk.find_bone("foot."+key.get_slice(".",1)))*sole[key])
			pts.append([q.x,q.y,q.z])
		var rots:=[]
		for b in legs:
			var r:Quaternion=(xf.basis*sk.get_bone_global_pose(b).basis).get_rotation_quaternion();rots.append([r.x,r.y,r.z,r.w])
		var extra:={}
		if "blend_weights" in rig:
			extra={"w":rig.blend_weights.duplicate(),"lock":rig._lock_mix,"ph":rig.visual_phase,"st":[rig._stance.get("L",{}).get("locked",false),rig._stance.get("R",{}).get("locked",false)],"off":[(rig._stance.get("L",{}).get("offset",Vector3.ZERO) as Vector3).length(),(rig._stance.get("R",{}).get("offset",Vector3.ZERO) as Vector3).length()],"turn":rig.turn.active}
		frames.append({"t":t,"seg":row[4],"pts":pts,"pre":pre,"rot":rots,"x":extra,"yaw":body.rotation.y})
		await get_tree().physics_frame
		t+=dt
		if t>=row[0]-1e-6:seg+=1
	var fa:=FileAccess.open(out_dir+"/game.json",FileAccess.WRITE);fa.store_string(JSON.stringify(frames));fa.close()
	print("GAME_PROBE_DONE frames=",frames.size())
	body.free();Effects.level_root=null
	get_tree().quit(0)

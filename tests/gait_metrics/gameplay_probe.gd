extends Node3D
## In-game locomotion probe: drives a real Enemy body (collision, move_and_slide,
## production GameplayRig) through starts, run, continuous bearing change, stop,
## idle turn and crouch. Records world sole points + bone rotations per frame.
const SEQ=[ # [t_end, bearing_deg_start, bearing_deg_end, speed, crouch, yaw_rate_deg, label]
	[1.0,0,0,0.0,0,0,"idle"],
	[2.5,0,0,1.1,0,0,"start_walk"],
	[4.0,0,0,2.55,0,0,"run"],
	[5.0,0,0,1.1,0,0,"slow_walk"],
	[8.0,0,90,1.0,0,0,"bearing_0_90"],
	[9.0,90,180,.75,0,0,"bearing_90_180"],
	[10.0,180,180,0.0,0,0,"stop"],
	[12.0,0,0,0.0,0,60,"idle_turn"],
	[13.0,0,0,0.0,0,0,"idle_settle"],
	[14.5,-45,-45,.5,1,0,"crouch_move"],
	[15.5,-45,-45,0.0,1,0,"crouch_stop"]]
const ACCEL:=4.0
var args:={}
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv:=a.trim_prefix("--").split("=",true,1)
		args[kv[0]]=kv[1] if kv.size()>1 else "1"
	run.call_deferred()
func run() -> void:
	seed(20261021);Effects.level_root=self
	var out_dir:String=args.get("out","/data/vb/gp")
	var render:=args.has("render")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var floor_body:=StaticBody3D.new();floor_body.collision_layer=1
	var fs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(80,.2,80);fs.shape=box;fs.position.y=-.1;floor_body.add_child(fs);add_child(floor_body)
	var cam:Camera3D
	if render:
		var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.055,.07,.09);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.7,.78,.88);e.ambient_light_energy=.7;env.environment=e;add_child(env)
		var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-150,0);sun.light_energy=1.5;add_child(sun)
		var fm:=MeshInstance3D.new();var pm:=PlaneMesh.new();pm.size=Vector2(80,80);fm.mesh=pm;var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.22,.27,.31);fm.material_override=mat;add_child(fm)
		for k in range(-40,41):
			for axis in 2:
				var line:=MeshInstance3D.new();var bm:=BoxMesh.new();bm.size=Vector3(.01,.002,80) if axis==0 else Vector3(80,.002,.01);line.mesh=bm
				var lm:=StandardMaterial3D.new();lm.albedo_color=Color(.32,.38,.43);line.material_override=lm
				line.position=Vector3(k*.5,.001,0) if axis==0 else Vector3(0,.001,k*.5);fm.add_child(line)
		cam=Camera3D.new();cam.fov=45;add_child(cam);cam.make_current()
	var body:=Enemy.new();add_child(body);body.set_process(false);body.set_physics_process(false)
	var rig=body._rig
	var sk:Skeleton3D=rig.actor.skeleton
	var sole:={}
	for side in ["L","R"]:
		var ft:=sk.get_bone_global_pose(sk.find_bone("foot."+side))
		var ball:=sk.get_bone_global_pose(sk.find_bone("toe2-1."+side)).origin
		sole["heel."+side]=ft.affine_inverse()*Vector3(ft.origin.x,0,ft.origin.z-.06)
		sole["ball."+side]=ft.affine_inverse()*Vector3(ball.x,0,ball.z)
	var dt:=1.0/60.0
	var t:=0.0
	var vel:=Vector3.ZERO
	var frames:=[]
	var seg:=0
	var f:=0
	while seg<SEQ.size():
		var row:Array=SEQ[seg]
		var t0:float=0.0 if seg==0 else SEQ[seg-1][0]
		var u:=clampf((t-t0)/(row[0]-t0),0.0,1.0)
		var bearing:=deg_to_rad(lerpf(row[1],row[2],u))
		body.rotation.y+=deg_to_rad(row[5])*dt
		var goal:=body.global_basis*(Vector3(sin(bearing),0,-cos(bearing))*float(row[3]))
		vel=vel.move_toward(goal,ACCEL*dt)
		body.velocity=Vector3(vel.x,-1.0,vel.z)
		body.move_and_slide()
		rig.crouch=float(row[4]);rig.set_pose_named("relaxed")
		var planar:=Vector2(body.velocity.x,body.velocity.z)
		rig.update(dt,planar.length())
		sk.force_update_all_bone_transforms()
		var pts:=[]
		for key in ["heel.L","ball.L","heel.R","ball.R"]:
			var q:Vector3=sk.global_transform*(sk.get_bone_global_pose(sk.find_bone("foot."+key.get_slice(".",1)))*sole[key])
			pts.append([q.x,q.y,q.z])
		var rots:=[]
		for i in sk.get_bone_count():
			var r:Quaternion=sk.get_bone_pose_rotation(i);rots.append([r.x,r.y,r.z,r.w])
		var pel:Vector3=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("pelvis")).origin
		frames.append({"t":t,"seg":row[6],"pts":pts,"rot":rots,"pelvis":[pel.x,pel.y,pel.z],"body":[body.global_position.x,body.global_position.z],"move":rig.movement,"steps":rig.step_serial,"w":rig.blend_weights.duplicate() if "blend_weights" in rig else {},"lock":rig._lock_mix if "_lock_mix" in rig else 0.0,"st":(str(rig._stance) if "_stance" in rig else "")})
		if render and f%2==0:
			var c:=body.global_position+Vector3(0,.9,0)
			cam.position=c+Vector3(3.2,.6,1.4);cam.look_at(c)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/f_%04d.png"%[out_dir,f/2])
		else:
			await get_tree().physics_frame
		t+=dt;f+=1
		if t>=row[0]-1e-6:seg+=1
	var fa:=FileAccess.open(out_dir+"/gameplay.json",FileAccess.WRITE);fa.store_string(JSON.stringify(frames));fa.close()
	print("GAMEPLAY_PROBE_DONE frames=",frames.size())
	body.free();Effects.level_root=null
	get_tree().quit(0)

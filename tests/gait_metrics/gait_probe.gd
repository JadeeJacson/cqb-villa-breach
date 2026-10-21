extends Node3D
## Gait metrics probe: samples world-space joints of the real V2 actor while it
## translates at the clip's native speed. Optional PNG capture for skinned GIFs.
const PoseSolver=preload("res://scripts/characters/hold/pose_solver.gd")
const ActorScript=preload("res://scripts/characters/locomotion/locomotion_study.gd")
const BONES=["root","pelvis","upperleg01.L","upperleg01.R","lowerleg01.L","lowerleg01.R","foot.L","foot.R","toe2-1.L","toe2-1.R","toe2-3.L","toe2-3.R","spine05","spine03","spine02","neck01","head","wrist.L","wrist.R","clavicle.L","clavicle.R","upperarm01.L","upperarm01.R","lowerarm01.L","lowerarm01.R"]
var args:={}
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv:=a.trim_prefix("--").split("=",true,1)
		args[kv[0]]=kv[1] if kv.size()>1 else "1"
	var motions:PackedStringArray=args.get("motions","walk_forward,run_forward,strafe_left,walk_backward,crouch_forward,walk_forward_left").split(",")
	var render:bool=args.has("render")
	var out_dir:String=args.get("out","/data/vb/out/baseline")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var cam:Camera3D
	if render:
		var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(.055,.07,.09);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_color=Color(.7,.78,.88);e.ambient_light_energy=.7;env.environment=e;add_child(env)
		var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-150,0);sun.light_energy=1.5;add_child(sun)
		cam=Camera3D.new();cam.fov=40;add_child(cam);cam.make_current()
	var result:={}
	for m in motions:
		var actor:Node3D=ActorScript.new();add_child(actor)
		if not actor.movement_ready:push_error("actor not ready");get_tree().quit(2);return
		var floor:MeshInstance3D
		if render:
			floor=MeshInstance3D.new();var pm:=PlaneMesh.new();pm.size=Vector2(80,80);floor.mesh=pm
			var mat:=StandardMaterial3D.new();mat.albedo_color=Color(.22,.27,.31);floor.material_override=mat;add_child(floor)
			# grid lines make sliding visible
			for k in range(-40,41):
				for axis in 2:
					var line:=MeshInstance3D.new();var bm:=BoxMesh.new();bm.size=Vector3(.01,.002,80) if axis==0 else Vector3(80,.002,.01);line.mesh=bm
					var lm:=StandardMaterial3D.new();lm.albedo_color=Color(.32,.38,.43);line.material_override=lm
					line.position=Vector3(k*.5,.001,0) if axis==0 else Vector3(0,.001,k*.5);floor.add_child(line)
		actor.set_movement(m,0.0)
		var ap:AnimationPlayer=actor.animation_player
		var sk:Skeleton3D=actor.skeleton
		var cycle:float=ap.current_animation_length
		var vel:Vector3=actor.motion_velocity(m)
		var dt:=1.0/60.0
		var ids:=[]
		for b in BONES:ids.append(sk.find_bone(b))
		# Virtual sole points (heel / ball on the floor plane) in foot-local space.
		var sole:={}
		var src:Array=actor.pose_cache["crouch_ready" if m.begins_with("crouch") else "ready_idle"]
		var scratch:Skeleton3D=PoseSolver.clone_skeleton(sk);add_child(scratch);PoseSolver.apply(scratch,src)
		for side in ["L","R"]:
			var ft:=scratch.get_bone_global_pose(scratch.find_bone("foot."+side))
			var ball:=scratch.get_bone_global_pose(scratch.find_bone("toe2-1."+side)).origin
			sole["heel."+side]=ft.affine_inverse()*Vector3(ft.origin.x,0,ft.origin.z-.06)
			sole["ball."+side]=ft.affine_inverse()*Vector3(ball.x,0,ball.z)
		scratch.free()
		var frames:=[]
		var n:=int(round(cycle*2.0/dt))
		ap.advance(cycle) # warm-up one cycle
		actor.position=Vector3.ZERO
		for f in n+1:
			var t:=f*dt
			actor.position=vel*t
			if f>0:ap.advance(dt)
			sk.force_update_all_bone_transforms()
			var row:=[]
			for i in ids.size():
				var p:Vector3=(sk.global_transform*sk.get_bone_global_pose(ids[i])).origin if ids[i]>=0 else Vector3.ZERO
				row.append([p.x,p.y,p.z])
			for key in ["heel.L","ball.L","heel.R","ball.R"]:
				var fb:=sk.find_bone("foot."+key.get_slice(".",1))
				var q:Vector3=sk.global_transform*(sk.get_bone_global_pose(fb)*sole[key])
				row.append([q.x,q.y,q.z])
			frames.append(row)
			if render and f%2==0 and t<=cycle*2.0:
				var c:=actor.position+Vector3(0,.95,0)
				for view in ["side","front"]:
					if view=="side":cam.position=c+Vector3(3.6,.35,0)
					else:cam.position=c+Vector3(0,.35,-3.6)+Vector3(-vel.normalized().x*0.0,0,0)
					cam.look_at(c)
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png("%s/%s_%s_%04d.png"%[out_dir,m,view,f/2])
		result[m]={"cycle":cycle,"dt":dt,"velocity":[vel.x,vel.y,vel.z],"bones":BONES+["heel.L","ball.L","heel.R","ball.R"],"frames":frames}
		actor.queue_free()
		if floor:floor.queue_free()
		await get_tree().process_frame
	var fa:=FileAccess.open(out_dir+"/samples.json",FileAccess.WRITE);fa.store_string(JSON.stringify(result));fa.close()
	print("GAIT_PROBE_DONE motions=",motions.size()," out=",out_dir)
	get_tree().quit(0)

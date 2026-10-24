extends Node3D
const Character = preload("res://scripts/characters/v2/character_v2.gd")
const Ragdoll = preload("res://scripts/characters/ragdoll/character_ragdoll.gd")
const Budget = preload("res://scripts/characters/ragdoll/ragdoll_budget.gd")
var checks := 0
var failures := 0
var gate: Dictionary
var wall_fixture:StaticBody3D
func check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ", label)
func box(at: Vector3, size: Vector3) -> StaticBody3D:
    var node := StaticBody3D.new()
    node.position = at
    var c := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    c.shape = shape
    node.add_child(c)
    add_child(node)
    return node
func actor_at(at: Vector3, clip: String):
    var actor = Character.new()
    actor.position = at
    actor.initial_clip = clip
    add_child(actor)
    await get_tree().process_frame
    actor.animation_player.pause()
    actor.animation_player.seek(0.37, true)
    actor.skeleton.force_update_all_bone_transforms()
    return actor
func adapter(actor):
    var rag = Ragdoll.new()
    actor.add_child(rag)
    check(rag.configure(actor.skeleton, actor.animation_player) == "", "configure")
    return rag
func angle(a: Basis, b: Basis) -> float:
    return rad_to_deg(a.orthonormalized().get_rotation_quaternion().angle_to(b.orthonormalized().get_rotation_quaternion()))
func globals(rig: Skeleton3D) -> Array[Transform3D]:
    var result: Array[Transform3D] = []
    for i in rig.get_bone_count():
        result.append(rig.get_bone_global_pose(i))
    return result
func compare(a: Array[Transform3D], b: Array[Transform3D], label: String) -> void:
    var pos := 0.0
    var rotation := 0.0
    for i in a.size():
        pos = maxf(pos, a[i].origin.distance_to(b[i].origin))
        rotation = maxf(rotation, angle(a[i].basis,b[i].basis))
    check(pos <= float(gate.handoff_position_m), label + " position " + str(pos))
    check(rotation <= float(gate.handoff_angle_deg), label + " rotation " + str(rotation))
func _ready() -> void:
    call_deferred("run")
func run() -> void:
    gate = JSON.parse_string(FileAccess.get_file_as_string("res://docs/qa/character-ragdoll/gates.json"))
    print("RAGDOLL engine=", Engine.get_version_info().string, " physics_setting=", ProjectSettings.get_setting("physics/3d/physics_engine")," server=",PhysicsServer3D.get_class())
    box(Vector3(0,-0.15,0),Vector3(80,.3,80))
    await get_tree().physics_frame
    var fixture = await actor_at(Vector3(0,.015,0), "ready_idle")
    var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ragdoll.PROFILE_PATH))
    check(Ragdoll.validate_profile(fixture.skeleton,config)=="", "valid profile")
    for kind in ["missing", "duplicate", "mass", "radius", "version", "end", "tip", "angle", "zero_length", "total_nan", "damping_negative", "damping_nan", "damping_string", "box_invalid"]:
        var bad := config.duplicate(true)
        match kind:
            "missing": bad.segments[0].bone = "absent_bone"
            "duplicate": bad.segments[1].bone = bad.segments[0].bone
            "mass": bad.segments[0].mass = -1
            "radius": bad.segments[0].radius = 0
            "version": bad.schema_version = 999
            "end": bad.segments[0].end_bone = "absent_end"
            "tip": bad.segments[3].tip = [0]
            "angle": bad.segments[1].swing_deg = INF
            "zero_length": bad.segments[0].end_bone = bad.segments[0].bone
            "total_nan": bad.total_mass = NAN
            "damping_negative": bad.segments[1].joint_damping = -1
            "damping_nan": bad.segments[1].joint_damping = NAN
            "damping_string": bad.segments[1].joint_damping = "high"
            "box_invalid": bad.segments[1].box_size = [-1,1,1]
        check(not Ragdoll.validate_profile(fixture.skeleton,bad).is_empty(), "negative profile " + kind)
        var rejected := Ragdoll.new()
        fixture.add_child(rejected)
        check(not rejected.configure(fixture.skeleton,fixture.animation_player,bad).is_empty(), "configure rejects " + kind)
        check(rejected.state=="unconfigured" and rejected.simulator==null and rejected.bodies.is_empty(), "bad profile transactional " + kind)
        rejected.free()
    var rig = adapter(fixture)
    check(rig.bodies.size()==int(gate.physical_bones),"16 physical segments")
    var total := 0.0
    for b: PhysicalBone3D in rig.bodies.values():
        total += b.mass
        check(b.get_bone_id()>=0,"actual bone binding "+String(b.name))
        check(b.collision_layer==0 and b.collision_mask==(5 | Ragdoll.ARM_SELF_LAYER),"legacy world/door mask plus isolated arm self layer "+String(b.name))
    check(absf(total-float(gate.mass_kg))<.001,"80kg")
    check(rig.configure(fixture.skeleton,fixture.animation_player)=="already_configured","reject double configure")
    check(rig.begin_death(Vector3.ZERO,"missing",Vector3.ZERO,Vector3.ZERO)=="invalid_impact","invalid impact leaves animation")
    check(rig.state=="animated" and fixture.animation_player.active,"invalid impact no state mutation")
    fixture.free()
    await get_tree().process_frame
    # Each sample is a fresh actual skinned character; no success-by-retry.
    var samples := [
        {"id":"standing_front","clip":"ready_idle","at":Vector3(0,.015,0),"part":"chest","impulse":Vector3(0,0,-18),"velocity":Vector3.ZERO},
        {"id":"crouched_side","clip":"crouch_ready","at":Vector3(5,.015,0),"part":"head","impulse":Vector3(-9,0,0),"velocity":Vector3.ZERO},
        {"id":"walking","clip":"walk_ready","at":Vector3(10,.015,0),"part":"pelvis","impulse":Vector3(0,0,-8),"velocity":Vector3(1.4,0,0)},
        {"id":"wall","clip":"ready_idle","at":Vector3(15,.015,0),"part":"chest","impulse":Vector3(0,0,18),"velocity":Vector3.ZERO},
        {"id":"stairs","clip":"ready_idle","at":Vector3(20,.765,0),"part":"chest","impulse":Vector3(0,0,-18),"velocity":Vector3.ZERO}
    ]
    wall_fixture=box(Vector3(15,1,.5),Vector3(3,2,.2))
    for step in 5:
        box(Vector3(20,.075*(step+1),-.3*float(4-step)),Vector3(3,.15*(step+1),.3))
    for sample in samples:
        await run_sample(sample)
    await run_budget()
    print("RAGDOLL_DONE checks=%d failures=%d" % [checks,failures])
    get_tree().quit(1 if failures else 0)
func run_sample(sample: Dictionary) -> void:
    var actor = await actor_at(sample.at, sample.clip)
    var rag = adapter(actor)
    var puppet = await actor_at(sample.at+Vector3(0,0,5),sample.clip)
    puppet.animation_player.active = false
    var initial_penetration:=0.0
    for body:PhysicalBone3D in rag.bodies.values():
        var collision:CollisionShape3D=body.get_child(0)
        var q:=PhysicsShapeQueryParameters3D.new();q.shape=collision.shape;q.transform=collision.global_transform;q.collision_mask=5
        var points:=get_world_3d().direct_space_state.collide_shape(q,32)
        for i in range(0,points.size(),2):initial_penetration=maxf(initial_penetration,points[i].distance_to(points[i+1]))
        if sample.id=="wall":PhysicsServer3D.body_set_max_contacts_reported(body.get_rid(),8)
    print("FIXTURE_START ",sample.id," penetration=",initial_penetration)
    check(initial_penetration<=.002,sample.id+" fixture must start without >2mm overlap")
    var diag_frames:=[]
    for monitored:PhysicalBone3D in rag.bodies.values():PhysicsServer3D.body_set_max_contacts_reported(monitored.get_rid(),32)
    var wall_contact_seen:=false
    var before := globals(actor.skeleton)
    check(rag.begin_death(sample.velocity,sample.part,sample.impulse,rag.bodies[sample.part].global_position+Vector3(.03,.02,0))=="", sample.id+" begins")
    for b: PhysicalBone3D in rag.bodies.values():
        check(b.linear_velocity.is_equal_approx(sample.velocity),sample.id+" initial velocity "+String(b.name))
    var immediate: Array[Transform3D] = []
    # Resolve from actual physical bodies, not just unmodified base-animation cache.
    var snap: Dictionary = rag.capture_pose()
    check(Ragdoll.apply_pose(puppet.skeleton,snap)=="",sample.id+" handoff snapshot")
    immediate = globals(puppet.skeleton)
    compare(before,immediate,sample.id+" handoff")
    check(not actor.animation_player.active and rag.simulator.is_simulating_physics(),sample.id+" single bone writer")
    # Capture parent-side joint anchors independently from the implementation.
    var anchors := []
    for b: PhysicalBone3D in rag.bodies.values():
        var parent_id: int = actor.skeleton.get_bone_parent(b.get_bone_id())
        var parent_body: PhysicalBone3D
        while parent_id>=0:
            for other: PhysicalBone3D in rag.bodies.values():
                if other.get_bone_id()==parent_id: parent_body=other
            if parent_body!=null: break
            parent_id=actor.skeleton.get_bone_parent(parent_id)
        if parent_body:
            anchors.append([b,parent_body,parent_body.global_transform.affine_inverse()*(b.global_transform*b.joint_offset.origin),parent_body.global_basis.inverse()*b.global_basis*b.joint_offset.basis])
    var max_gap := 0.0
    var max_penetration := 0.0
    var max_floor_depth := 0.0
    var max_body := ""
    var max_frame := -1
    var finite := true
    var moving := false
    for frame in 250:
        await get_tree().physics_frame
        if rag.state!="simulating": break
        for b: PhysicalBone3D in rag.bodies.values():
            if sample.id=="wall":
                var direct:=PhysicsServer3D.body_get_direct_state(b.get_rid())
                for i in direct.get_contact_count():
                    if direct.get_contact_collider(i)==wall_fixture.get_rid():wall_contact_seen=true
            finite = finite and b.global_transform.is_finite() and b.linear_velocity.is_finite()
            moving = moving or b.global_position.distance_to(sample.at)>0.1 and b.linear_velocity.length()>.1
            var c: CollisionShape3D = b.get_child(0)
            var query := PhysicsShapeQueryParameters3D.new()
            query.shape = c.shape
            query.transform = c.global_transform
            query.collision_mask = 1 | 4
            var min_y := c.global_position.y
            if c.shape is CapsuleShape3D:
                var cap: CapsuleShape3D = c.shape
                var half := maxf(cap.height * 0.5 - cap.radius, 0.0)
                min_y = minf((c.global_position+c.global_basis.y*half).y,(c.global_position-c.global_basis.y*half).y)-cap.radius
            elif c.shape is BoxShape3D:
                var half: Vector3 = c.shape.size * 0.5
                min_y -= absf(c.global_basis.x.y)*half.x+absf(c.global_basis.y.y)*half.y+absf(c.global_basis.z.y)*half.z
            max_floor_depth = maxf(max_floor_depth, -min_y)
            var points := get_world_3d().direct_space_state.collide_shape(query,32)
            for i in range(0,points.size(),2):
                var depth: float = points[i].distance_to(points[i+1])
                if depth > max_penetration:
                    max_penetration = depth
                    max_body = String(b.name)
                    max_frame = frame
        if frame % 20 == 0 and rag.state=="simulating":diag_frames.append(diagnose(rag,anchors,frame))
        for link in anchors:
            max_gap=maxf(max_gap,(link[0].global_transform*link[0].joint_offset.origin).distance_to(link[1].global_transform*link[2]))
    print("ENERGY_TRACE ",sample.id," ",JSON.stringify(diag_frames))
    print("SAMPLE ",sample.id," state=",rag.state," reason=",rag.stop_reason," elapsed=",rag.elapsed," gap=",max_gap," penetration=",max_penetration," floor_depth=",max_floor_depth," max_body=",max_body," frame=",max_frame)
    if sample.id=="wall":
        print("WALL_CONTACT observed=",wall_contact_seen)
        check(wall_contact_seen,"wall sample must actually contact wall after death")
    check(finite,sample.id+" finite transforms")
    check(moving,sample.id+" actual physics moves")
    check(max_gap<=float(gate.joint_gap_m),sample.id+" joint anchor gap "+str(max_gap))
    check(max_penetration<=float(gate.plane_penetration_m),sample.id+" shape penetration "+str(max_penetration))
    check(rag.state=="frozen",sample.id+" bounded stop")
    check(rag.stop_reason=="natural",sample.id+" natural settle (forced is NOT accepted)")
    var final_pose: Dictionary = rag.capture_pose()
    check(Ragdoll.apply_pose(puppet.skeleton,final_pose)=="",sample.id+" replay pose")
    compare(globals(actor.skeleton),globals(puppet.skeleton),sample.id+" replay roundtrip")
    var bad := final_pose.duplicate(true)
    bad.version = 55
    check(Ragdoll.apply_pose(puppet.skeleton,bad)=="snapshot_version",sample.id+" reject version")
    bad=final_pose.duplicate(true)
    bad.poses[0][0]=INF
    var unchanged := globals(puppet.skeleton)
    check(Ragdoll.apply_pose(puppet.skeleton,bad)=="snapshot_nonfinite",sample.id+" reject nonfinite")
    compare(unchanged,globals(puppet.skeleton),sample.id+" invalid snapshot transactional")
    var held := globals(actor.skeleton)
    for i in 10: await get_tree().physics_frame
    compare(held,globals(actor.skeleton),sample.id+" frozen persistence")
    for b: PhysicalBone3D in rag.bodies.values():
        check(not b.is_simulating_physics() and b.linear_velocity==Vector3.ZERO and b.angular_velocity==Vector3.ZERO,sample.id+" frozen body "+String(b.name))
    actor.free()
    puppet.free()
    await get_tree().process_frame
func run_budget() -> void:
    var budget := Budget.new()
    var actors := []
    var first
    for i in 7:
        var actor = await actor_at(Vector3(-20+3*i,10,10),"ready_idle")
        actors.append(actor)
        var rag = adapter(actor)
        if i==0: first=rag
        check(rag.begin_death(Vector3.ZERO,"chest",Vector3.ZERO,actor.global_position)=="","budget begin")
        check(budget.admit(rag),"budget admit")
        check(not budget.admit(rag),"reject duplicate admission")
        check(budget.active_count()<=int(gate.active_budget),"budget bound")
    check(first.state=="frozen" and first.stop_reason=="budget_forced","seventh freezes oldest, explicit reason")
    for actor in actors: actor.free()
    await get_tree().process_frame
    check(budget.active_count()==0,"no budget retained live nodes")

func diagnose(rag,anchors:Array,frame:int)->Dictionary:
    var out:Dictionary={"frame":frame,"elapsed":rag.elapsed,"bodies":[],"joints":[]}
    for part in rag.bodies:
        var body:PhysicalBone3D=rag.bodies[part]
        var ds:=PhysicsServer3D.body_get_direct_state(body.get_rid())
        var lin:float=.5*body.mass*ds.linear_velocity.length_squared()
        var rot:float=.5*ds.angular_velocity.dot(ds.inverse_inertia_tensor.inverse()*ds.angular_velocity)
        var contacts:Array=[]
        for i in ds.get_contact_count():
            contacts.append({"collider":str(ds.get_contact_collider_object(i)),"impulse":str(ds.get_contact_impulse(i)),"normal":str(ds.get_contact_local_normal(i))})
        out.bodies.append({"part":part,"linear":ds.linear_velocity.length(),"angular":ds.angular_velocity.length(),"linear_energy":lin,"angular_energy":rot,"sleeping":ds.sleeping,"contacts":contacts})
    for link in anchors:
        var relative:Basis=(link[0].global_basis*link[0].joint_offset.basis).inverse()*link[1].global_basis*link[3]
        var euler:Vector3=relative.get_euler(EULER_ORDER_XYZ)
        var err:=Vector3.ZERO
        for axis in 3:
            var prefix:String="joint_constraints/"+["x","y","z"][axis]+"/"
            var lo:float=deg_to_rad(float(link[0].get(prefix+"angular_limit_lower")))
            var hi:float=deg_to_rad(float(link[0].get(prefix+"angular_limit_upper")))
            err[axis]=maxf(lo-euler[axis],maxf(euler[axis]-hi,0.))
        out.joints.append({"part":String(link[0].name),"gap":(link[0].global_transform*link[0].joint_offset.origin).distance_to(link[1].global_transform*link[2]),"angular_limit_violation":str(err)})
    return out

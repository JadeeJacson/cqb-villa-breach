extends RefCounted
## Optional, unarmed art-preview animation. Build a separate library for the
## existing neutral V2 rig without changing its original baked animations or
## writing bone poses outside AnimationPlayer.
const LIBRARY := &"neutral"
const CLIP := &"neutral/rest_breath"
const LENGTH := 4.2
const INTERVALS := 42

static func _arm_directions() -> Dictionary:
    var directions := {}
    for side: String in ["L", "R"]:
        var sign_x := 1.0 if side == "L" else -1.0
        for name in ["upperarm01","upperarm02"]:
            directions[name+"."+side] = Vector3(sign_x*.25,-.968,-.05).normalized()
        for name in ["lowerarm01","lowerarm02"]:
            directions[name+"."+side] = Vector3(sign_x*.18,-.982,-.04).normalized()
        directions["wrist."+side] = Vector3(sign_x*.13,-.987,-.06).normalized()
    return directions

# A relaxed hand is not the straight splayed authoring pose. Add a small
# bend towards the palm in each finger's own rest coordinate system; keep
# thumbs, wrist alignment, lengths and the original skinning untouched.
# Only this optional neutral art clip uses the added rotations.
static func _relaxed_digits(sk: Skeleton3D) -> Dictionary:
    var bends := [[4.0,11.0,6.0], [5.0,15.0,7.0], [7.0,17.0,9.0], [9.0,19.0,11.0]]
    var result := {}
    for side: String in ["L","R"]:
        var wrist:=sk.find_bone("wrist."+side)
        var index:=sk.find_bone("finger2-1."+side)
        var middle:=sk.find_bone("finger3-1."+side)
        var little:=sk.find_bone("finger5-1."+side)
        if mini(mini(wrist,index),mini(middle,little))<0:return {}
        var center:=sk.get_bone_global_rest(middle).origin
        var long_axis:=(center-sk.get_bone_global_rest(wrist).origin).normalized()
        var across:=sk.get_bone_global_rest(index).origin-sk.get_bone_global_rest(little).origin
        across=(across-long_axis*long_axis.dot(across)).normalized()
        # Left and right imported finger chains are mirrored. The palmar
        # normal, not a guessed global X axis, gives a consistent soft curl.
        var palm:Vector3=across.cross(long_axis).normalized()*(1.0 if side=="R" else -1.0)
        if palm.length_squared()<.99:return {}
        for digit in range(2,6):
            for segment in range(1,4):
                var name:="finger%d-%d.%s"%[digit,segment,side]
                var i:=sk.find_bone(name)
                if i<0:return {}
                var global_rest:=sk.get_bone_global_rest(i)
                var original:=global_rest.basis.orthonormalized()
                var direction:=original.y.normalized()
                if segment<3:
                    var child:=sk.find_bone("finger%d-%d.%s"%[digit,segment+1,side])
                    if child<0:return {}
                    direction=(sk.get_bone_global_rest(child).origin-global_rest.origin).normalized()
                var bend_axis:=direction.cross(palm).normalized()
                if bend_axis.length_squared()<.99:return {}
                var local_axis:=(original.inverse()*bend_axis).normalized()
                result[name]=Quaternion(local_axis,deg_to_rad(bends[digit-2][segment-1]))
    return result

static func make_animation(sk: Skeleton3D, root_path: NodePath) -> Animation:
    if sk == null or sk.get_bone_count() != 164:
        return null
    var directions := _arm_directions()
    var digits := _relaxed_digits(sk)
    if digits.size()!=24:return null
    for name: String in directions:
        if sk.find_bone(name) < 0:
            return null
    for name in ["spine01","spine02","neck01","clavicle.L","clavicle.R"]:
        if sk.find_bone(name) < 0:
            return null

    var rotations: Array[Quaternion] = []
    var world_bases: Array[Basis] = []
    for i in sk.get_bone_count():
        var parent := sk.get_bone_parent(i)
        if parent >= i:
            return null
        var parent_basis := Basis.IDENTITY if parent < 0 else world_bases[parent]
        var local := sk.get_bone_rest(i).basis
        var name := sk.get_bone_name(i)
        if directions.has(name):
            # Lower the arms alongside the body. Align each existing bone axis
            # with a gentle downward vector; keep its authored axial twist.
            var original := sk.get_bone_global_rest(i).basis.orthonormalized()
            var aim := Quaternion(original.y.normalized(), directions[name] as Vector3)
            var wanted := Basis(aim) * original
            local = parent_basis.inverse() * wanted
        elif digits.has(name):
            local = local * Basis(digits[name] as Quaternion)
        var q := local.orthonormalized().get_rotation_quaternion().normalized()
        rotations.append(q)
        world_bases.append(parent_basis * Basis(q))

    var animation := Animation.new()
    animation.resource_name = "Neutral rest and breathing"
    animation.length = LENGTH
    animation.loop_mode = Animation.LOOP_LINEAR
    animation.step = 1.0/30.0
    for i in sk.get_bone_count():
        var name := sk.get_bone_name(i)
        var path := NodePath(str(root_path)+":"+name)
        var rest := sk.get_bone_rest(i)
        var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
        var rotation_track := animation.add_track(Animation.TYPE_ROTATION_3D)
        var scale_track := animation.add_track(Animation.TYPE_SCALE_3D)
        for t in [position_track,rotation_track,scale_track]:
            animation.track_set_path(t,path)
        var parent := sk.get_bone_parent(i)
        var parent_basis := Basis.IDENTITY if parent < 0 else sk.get_bone_global_rest(parent).basis
        var lift := Vector3.ZERO
        var pitch := 0.0
        match name:
            "spine01":
                lift = parent_basis.inverse()*Vector3(0,.0045,0)
            "spine02":
                pitch = deg_to_rad(-.65)
            "neck01":
                pitch = deg_to_rad(.28)
            "clavicle.L", "clavicle.R":
                lift = parent_basis.inverse()*Vector3(0,.001,0)
        if lift.length_squared()>0.0 or pitch!=0.0:
            for step_index in INTERVALS+1:
                var phase := float(step_index)/float(INTERVALS)
                var breath := (1.0-cos(TAU*phase))*.5
                var time := LENGTH*phase
                animation.position_track_insert_key(position_track,time,rest.origin+lift*breath)
                animation.rotation_track_insert_key(rotation_track,time,
                    (rotations[i]*Quaternion(Vector3.RIGHT,pitch*breath)).normalized())
        else:
            for time in [0.0,LENGTH]:
                animation.position_track_insert_key(position_track,time,rest.origin)
                animation.rotation_track_insert_key(rotation_track,time,rotations[i])
        for time in [0.0,LENGTH]:
            animation.scale_track_insert_key(scale_track,time,rest.basis.get_scale())
    return animation

static func install(sk: Skeleton3D, player: AnimationPlayer) -> bool:
    if sk == null or player == null or player.has_animation_library(LIBRARY):
        return false
    var anchor := player.get_node_or_null(player.root_node)
    if anchor == null:
        return false
    var animation := make_animation(sk,anchor.get_path_to(sk))
    if animation == null:
        return false
    var library := AnimationLibrary.new()
    if library.add_animation(&"rest_breath",animation)!=OK:
        return false
    return player.add_animation_library(LIBRARY,library)==OK

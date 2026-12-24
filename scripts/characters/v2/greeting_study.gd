extends RefCounted
## A single friendly hand wave for the optional art viewer. All directions
## below are in the imported skeleton's own frame, never camera/world axes.
const Idle := preload("res://scripts/characters/v2/neutral_idle_study.gd")
const CLIP := &"neutral/hello_once"
const LENGTH := 3.20
const STEPS := 64
const SPREAD := [.68, .22, .03, -.10, -.23]

static func _point(sk: Skeleton3D, name: String) -> Vector3:
    return sk.get_bone_global_rest(sk.find_bone(name)).origin

static func _aim(original: Basis, direction: Vector3) -> Basis:
    return Basis(Quaternion(original.y.normalized(), direction.normalized())) * original

static func install(sk: Skeleton3D, player: AnimationPlayer) -> bool:
    if sk == null or player == null or not player.has_animation(Idle.CLIP):
        return false
    var library := player.get_animation_library(Idle.LIBRARY)
    if library.has_animation(&"hello_once"): return false
    var n := sk.get_bone_count()
    var prefix := str(player.get_node(player.root_node).get_path_to(sk)) + ":"
    var source := player.get_animation(Idle.CLIP)
    var animation := Animation.new()
    animation.resource_name = "Say hello / return to rest"
    animation.length = LENGTH
    animation.loop_mode = Animation.LOOP_NONE
    animation.step = .025
    var neutral: Array[Quaternion] = []
    var tracks := PackedInt32Array()
    var moving: Dictionary[int, String] = {}
    var original: Array[Basis] = []
    for i in n:
        var name := str(sk.get_bone_name(i))
        var path := NodePath(prefix + name)
        var rot := source.find_track(path, Animation.TYPE_ROTATION_3D)
        if rot < 0 or sk.get_bone_parent(i) >= i: return false
        neutral.append(source.rotation_track_interpolate(rot, 0))
        original.append(sk.get_bone_global_rest(i).basis.orthonormalized())
        var is_moving := name.ends_with(".R") and (
            name.begins_with("upperarm") or name.begins_with("lowerarm") or name == "wrist.R" or name.begins_with("finger"))
        if is_moving: moving[i] = name
        for kind in [Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D, Animation.TYPE_ROTATION_3D]:
            var t := animation.add_track(kind)
            animation.track_set_path(t, path)
            if kind == Animation.TYPE_ROTATION_3D:
                tracks.append(t)
                if is_moving: continue
            var reference := source.find_track(path, kind)
            if reference < 0: return false
            var value: Variant = source.track_get_key_value(reference, 0)
            animation.track_insert_key(t, 0.0, value)
            animation.track_insert_key(t, LENGTH, value)
    if moving.size() != 20: return false

    # Derive the palm from actual knuckle positions. Assuming wrist.basis.y
    # points along the fingers makes this character show a curled hand edge.
    var long_axis := (_point(sk,"finger3-1.R")-_point(sk,"wrist.R")).normalized()
    var across := _point(sk,"finger2-1.R")-_point(sk,"finger5-1.R")
    across = (across - long_axis * long_axis.dot(across)).normalized()
    var palm_inverse := Basis(across, long_axis, across.cross(long_axis)).inverse()
    # Solve only ancestors that can affect a moving joint. The library still
    # carries the complete 164-bone pose, including the unchanged left side.
    # Include fixed metacarpal links between the animated wrist and fingers.
    var needed := PackedByteArray()
    needed.resize(n)
    for joint: int in moving:
        var ancestor_index := joint
        while ancestor_index >= 0 and needed[ancestor_index] == 0:
            needed[ancestor_index] = 1
            ancestor_index = sk.get_bone_parent(ancestor_index)
    var chain := PackedInt32Array()
    var parents := PackedInt32Array()
    parents.resize(n)
    var world: Array[Basis] = []
    world.resize(n)
    for i in n:
        if needed[i]:
            chain.append(i)
            parents[i] = sk.get_bone_parent(i)
    for step_index in STEPS+1:
        var time := LENGTH * step_index / STEPS
        var lift := smoothstep(0, .84, time) * (1.0-smoothstep(2.24,LENGTH,time))
        var beat := cos(TAU*(time-1.16)/.74)*smoothstep(.80,1.05,time)*(1.0-smoothstep(2.0,2.26,time))
        var sway := Basis(Vector3.BACK, deg_to_rad(3.0+beat*15.0))
        var hand_map := sway * palm_inverse
        for i in chain:
            var parent := parents[i]
            var ancestor := Basis.IDENTITY if parent < 0 else world[parent]
            var local := neutral[i]
            if moving.has(i):
                var name := moving[i]
                var target: Basis
                if name.begins_with("upperarm"):
                    target = _aim(original[i], Vector3(-.86,-.45,.23))
                elif name.begins_with("lowerarm"):
                    var lean := Basis(Vector3.BACK, deg_to_rad(beat*4.8))
                    target = _aim(original[i], lean*Vector3(-.05,.97,.21))
                elif name == "wrist.R":
                    target = hand_map * original[i]
                else:
                    var digit := int(name.substr(6,1))-1
                    var tip := Vector3(SPREAD[digit], .76 if digit==0 else 1.0,-.10 if digit==0 else .015)
                    target = _aim(hand_map*original[i], sway*tip)
                # Solve FULLY raised local rotations against fully raised
                # parents, then blend once; blending during the chain solve
                # would compound offsets at the wrist.
                local = (ancestor.inverse()*target).orthonormalized().get_rotation_quaternion().normalized()
                animation.rotation_track_insert_key(tracks[i],time,neutral[i].slerp(local,lift).normalized())
            world[i] = ancestor * Basis(local)
    return library.add_animation(&"hello_once",animation) == OK

extends SceneTree
## Executes the real production serializer, not a fake actor/replay implementation.
## Synthetic native Skeleton3D/Node3D fixture. NOT mission or rendered acceptance.
const Track = preload("res://scripts/replay/live_visual_track.gd")
const Baseline = preload("res://tests/replay_live/fixtures/live_visual_track_b573cf5.gd")
var checks := 0
var failures := 0

func check(value: bool, text: String) -> void:
    checks += 1
    if not value:
        failures += 1
        print("[VISUAL-FAIL] ", text)

func _initialize() -> void:
    run.call_deferred()

# Frozen b573cf5 v1 packing algorithm. Independent small reference encoder;
# no clone/apply/production code is substituted by this compatibility oracle.
func reference_capture(track: RefCounted) -> PackedByteArray:
    var values := PackedFloat32Array()
    for n in track.nodes:
        var t: Transform3D = n.transform if n != track.source else Transform3D.IDENTITY
        values.append_array(PackedFloat32Array([t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z,t.origin.x,t.origin.y,t.origin.z,1.0 if n.visible else 0.0]))
    for sk in track.skeletons:
        for i in sk.get_bone_count():
            var p: Vector3 = sk.get_bone_pose_position(i)
            var q: Quaternion = sk.get_bone_pose_rotation(i)
            var s: Vector3 = sk.get_bone_pose_scale(i)
            values.append_array(PackedFloat32Array([p.x,p.y,p.z,q.x,q.y,q.z,q.w,s.x,s.y,s.z]))
    var quantized := PackedInt32Array()
    for value in values:
        quantized.append(roundi(value * 10000.0))
    return pack(quantized)

func pack(values: PackedInt32Array) -> PackedByteArray:
    var raw := values.to_byte_array()
    var result := PackedByteArray()
    result.resize(4)
    result.encode_u32(0, raw.size())
    result.append_array(raw.compress(FileAccess.COMPRESSION_GZIP))
    return result

func mutate(payload: PackedByteArray, index: int, value: int) -> PackedByteArray:
    var values := payload.slice(4).decompress(payload.decode_u32(0),FileAccess.COMPRESSION_GZIP).to_int32_array()
    values[index] = value
    return pack(values)

func fixture(bones: int, meshes: int) -> Node3D:
    var actor := Node3D.new()
    root.add_child(actor)
    var sk := Skeleton3D.new()
    actor.add_child(sk)
    for i in bones:
        sk.add_bone("bone_%d" % i)
        sk.set_bone_parent(i, i-1)
        sk.set_bone_pose_position(i,Vector3(0,float(i%7)*0.002,0))
    for i in meshes:
        var mesh := MeshInstance3D.new()
        mesh.mesh = BoxMesh.new()
        mesh.position = Vector3(float(i)*0.01,0,0)
        actor.add_child(mesh)
    return actor

func contracts() -> void:
    var actor := fixture(3,2)
    actor.position = Vector3(120,4,-80)
    var visual := actor.get_child(1) as Node3D
    visual.position = Vector3(0.12345,-0.12345,1.23455)
    visual.scale = Vector3(1.25,0.75,1.0)
    visual.rotation = Vector3(0.1,0.2,-0.3)
    var track = Track.new()
    track.build(actor)
    var count: int = track.float_count
    var payload: PackedByteArray = track.capture()
    check(not payload.is_empty(),"capture actual native hierarchy")
    check(payload == reference_capture(track),"Float32 half-step/basis wire compatibility")
    check(payload.size() <= 8192,"actor compressed budget unchanged")
    check(payload.decode_u32(0) == count*4,"exact layout header")
    check(track.apply(payload),"valid payload accepted")
    check(track.puppet.transform == Transform3D.IDENTITY,"root world pose remains outside local payload")
    var copy := track.copies[2] as Node3D
    check(copy.position.distance_to(visual.position)<0.00012,"position precision remains 0.1mm")
    check(copy.basis.x.distance_to(visual.basis.x)<0.00012,"basis preserved under quantization")
    visual.visible = false
    var hidden: PackedByteArray = track.capture()
    check(track.apply(hidden) and not copy.visible,"hidden state restored")
    check(track.apply(payload) and copy.visible,"seek back restores visible state")
    # A bad field late in the frame must not partially mutate earlier transforms.
    copy.position = Vector3(91,92,93)
    var sentinel: Transform3D = copy.transform
    check(not track.apply(mutate(payload,track.nodes.size()*13+6,0)),"invalid bone quaternion rejected")
    check(copy.transform == sentinel,"quaternion rejection is atomic")
    check(not track.apply(mutate(payload,track.nodes.size()*13-1,5000)),"non-boolean visibility rejected")
    check(copy.transform == sentinel,"visibility rejection is atomic")
    var short := payload.slice(0,4)
    check(not track.apply(short),"short payload rejected before inflate")
    var header := payload.duplicate()
    header.encode_u32(0, count*4+4)
    check(not track.apply(header),"wrong layout rejected before inflate")
    var oversized := PackedByteArray()
    oversized.resize(8193)
    check(not track.apply(oversized),"compressed budget rejection")
    check(copy.transform == sentinel,"size rejection leaves scene untouched")
    visual.position.x = 214749.0
    check(track.capture().is_empty() and track.last_error == "nonfinite/out-of-range visual pose","out-of-range input rejected")
    visual.position.x = 0.12345
    check(not track.capture().is_empty() and track.last_error.is_empty(),"valid input recovers after rejection")
    var sk := actor.get_child(0) as Skeleton3D
    sk.add_bone("late_bone")
    check(track.capture().is_empty(),"growing skeleton rejected instead of recording mismatched layout")
    check(track.last_error == "skeleton topology changed","topology rejection has explicit reason")
    # Building a track again must release its previous prototype, not append it.
    var prior: WeakRef = weakref(track.puppet)
    var second := fixture(1,0)
    track.build(second)
    check(prior.get_ref() == null,"rebuild frees obsolete prototype")
    check(track.nodes.size() == 2 and track.skeletons.size() == 1,"rebuild resets node/skeleton layout")
    check(track.float_count == 36,"rebuild recalculates exact float count")
    check(track.apply(track.capture()),"rebuilt layout round-trip")
    var fresh_skeleton := second.get_child(0) as Skeleton3D
    fresh_skeleton.clear_bones()
    check(track.capture().is_empty(),"shrinking skeleton rejected")
    fresh_skeleton.free()
    check(track.capture().is_empty(),"removed tracked node rejected")
    track.dispose()
    check(not is_instance_valid(track.puppet),"dispose releases prototype")
    track.dispose()
    check(track.nodes.is_empty() and track.copies.is_empty(),"dispose idempotent")
    actor.free()
    second.free()

func paired_benchmark() -> void:
    var actors: Array[Node3D] = []
    var tracks: Array = []
    var baseline_tracks: Array = []
    for a in 12:
        var actor := fixture(164,20)
        actors.append(actor)
        var track = Track.new()
        track.build(actor)
        tracks.append(track)
        var before = Baseline.new()
        before.build(actor)
        baseline_tracks.append(before)
    var reference_us: Array[int] = []
    var current_us: Array[int] = []
    for frame in 90:
        for a in 12:
            var sk := actors[a].get_child(0) as Skeleton3D
            for i in 164:
                sk.set_bone_pose_rotation(i,Quaternion(Vector3.UP,sin(float(frame+i+a)*0.013)*0.03))
        var reference_rows: Array = []
        var current_rows: Array = []
        var reference_elapsed := 0
        var current_elapsed := 0
        # Alternating order, 10 warmup + 80 measured paired complete 12-actor batches.
        for order in 2:
            var use_reference := (frame+order)%2 == 0
            var began := Time.get_ticks_usec()
            for track in (baseline_tracks if use_reference else tracks):
                if use_reference: reference_rows.append(track.capture())
                else: current_rows.append(track.capture())
            if use_reference: reference_elapsed = Time.get_ticks_usec()-began
            else: current_elapsed = Time.get_ticks_usec()-began
        if frame >= 10:
            reference_us.append(reference_elapsed)
            current_us.append(current_elapsed)
        for a in 12:
            check(not current_rows[a].is_empty(),"nonempty 164-bone capture")
            check(current_rows[a] == reference_rows[a],"byte-identical v1 complete payload")
            check(tracks[a].apply(reference_rows[a]),"v1 reference payload accepted")
            check(baseline_tracks[a].apply(current_rows[a]),"new payload accepted by old production decoder")
    print("VISUAL-METRICS ",JSON.stringify({"scope":"isolated production serializer; synthetic 12x164 bones +20 meshes each; NOT mission/render/4060","warmup":10,"samples":80,"reference_us":reference_us,"current_us":current_us}))
    for track in baseline_tracks:track.dispose()
    for track in tracks:track.dispose()
    for actor in actors:actor.free()

func run() -> void:
    contracts()
    paired_benchmark()
    print("VISUAL-TRACK checks=%d failed=%d" % [checks,failures])
    quit(mini(failures,255))

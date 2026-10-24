extends "res://tests/replay_live/verify_visual_track.gd"
## Real native objects with deliberately invalidated playback layouts.
## No mission, dynamic topology support, rendering or performance acceptance.

func run() -> void:
    lifecycle()
    print("VISUAL-TRACK checks=%d failed=%d" % [checks, failures])
    quit(mini(failures, 255))

func lifecycle() -> void:
    var actor := fixture(3, 2)
    var track = Track.new()
    track.build(actor)
    var payload: PackedByteArray = track.capture()
    check(not payload.is_empty(), "valid native source capture")
    check(track.apply(payload), "valid native playback")
    var copy := track.copies[2] as Node3D
    copy.position = Vector3(91, 92, 93)
    var sentinel: Transform3D = copy.transform
    var sk := track.skeleton_copies[0] as Skeleton3D
    sk.clear_bones()
    check(not track.apply(payload), "shrunk playback skeleton rejected")
    check(copy.transform == sentinel, "shrunk skeleton rejection is atomic")
    track.build(actor)
    copy = track.copies[2]
    copy.position = Vector3(91, 92, 93)
    sentinel = copy.transform
    sk = track.skeleton_copies[0]
    sk.add_bone("late")
    check(not track.apply(payload), "grown playback skeleton rejected")
    check(copy.transform == sentinel, "grown skeleton rejection is atomic")
    track.build(actor)
    copy = track.copies[2]
    copy.position = Vector3(91, 92, 93)
    sentinel = copy.transform
    sk = track.skeleton_copies[0]
    sk.set_bone_name(1, "renamed")
    check(not track.apply(payload), "same-count playback bone rename rejected")
    check(copy.transform == sentinel, "same-count rejection is atomic")
    track.build(actor)
    copy = track.copies[2]
    copy.position = Vector3(91, 92, 93)
    sentinel = copy.transform
    track.copies[3].free()
    check(not track.apply(payload), "freed playback child rejected before access")
    check(copy.transform == sentinel, "freed late child rejection is atomic")
    track.build(actor)
    track.puppet.free()
    check(not track.apply(payload), "freed playback root rejected before access")
    track.build(actor)
    check(track.apply(payload), "rebuild recovers after invalid playback")
    var source_sk := actor.get_child(0) as Skeleton3D
    source_sk.set_bone_name(1, "renamed")
    check(track.capture().is_empty(), "same-count source bone rename rejected")
    check(track.last_error == "skeleton topology changed", "source rejection is explicit")
    source_sk.set_bone_name(1, "bone_1")
    check(track.capture().is_empty(), "restoring names still requires explicit rebuild")
    track.build(actor)
    var recovered: PackedByteArray = track.capture()
    check(not recovered.is_empty(), "rebuild accepts current source layout")
    check(recovered == payload, "identical valid pose keeps v1 wire bytes")
    check(track.apply(recovered), "recovered layout round-trip")
    actor.free()
    check(track.apply(recovered), "playback does not depend on live source lifetime")
    track.dispose()
    check(not track.apply(payload), "disposed track rejects old payload")
    check(not track.apply(pack(PackedInt32Array())), "disposed track rejects empty gzip layout")
    track.dispose()
    check(not track.apply(pack(PackedInt32Array())), "double dispose remains closed")
    var next := fixture(1, 1)
    track.build(next)
    check(track.apply(track.capture()), "rebuild after dispose remains usable")
    track.dispose()
    next.free()

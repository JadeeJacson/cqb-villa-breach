extends RefCounted
## Independent inspection choreography. Only contact poses are calibrated from
## CQB's own rig; the body trajectory, timing and contact-space transitions below
## are authored here. No imported inspection curve is played during the action.
## All transforms are local to the viewmodel or to the named contact object.

# time, rig calibration sample, working body position, body Euler (degrees).
# Null body fields mean the rig's exact idle pose. The same beats serve both
# magazine lengths; long hardware receives a slightly calmer display angle.
const FULL := [
    [0.00, 0.00, null, null],
    [0.19, 0.22, Vector3(0.035,-0.150,-0.520), Vector3(10,2,17)],
    [0.50, 0.50, Vector3(0.088,-0.107,-0.525), Vector3(16,27,-12)],
    [0.83, 0.82, Vector3(0.116,-0.074,-0.530), Vector3(11,39,-34)],
    [1.12, 1.30, Vector3(0.139,-0.061,-0.520), Vector3(37,59,-10)],
    [1.48, 1.30, Vector3(0.143,-0.051,-0.520), Vector3(46,62,2)],
    [1.65, 1.30, Vector3(0.140,-0.055,-0.522), Vector3(42,60,-3)],
    [1.94, 1.85, Vector3(0.130,-0.057,-0.532), Vector3(-5,48,-50)],
    [2.10, 2.05, Vector3(0.122,-0.063,-0.530), Vector3(3,43,-41)],
    [2.22, 2.22, Vector3(0.114,-0.074,-0.524), Vector3(16,38,-22)],
    [2.40, 2.45, Vector3(0.092,-0.080,-0.520), Vector3(28,29,7)],
    [2.65, 2.60, Vector3(0.075,-0.073,-0.516), Vector3(39,15,24)],
    [2.86, 2.86, Vector3(0.050,-0.078,-0.512), Vector3(46,-9,39)],
    [3.12, 3.30, Vector3(0.047,-0.075,-0.510), Vector3(52,-8,43)],
    [3.43, 3.30, Vector3(0.050,-0.078,-0.512), Vector3(49,-4,40)],
    [3.71, 3.30, Vector3(0.051,-0.080,-0.514), Vector3(48,-5,39)],
    [3.88, 3.90, Vector3(0.060,-0.082,-0.518), Vector3(43,-2,31)],
    [4.17, 4.20, Vector3(0.049,-0.121,-0.520), Vector3(22,4,19)],
    [4.60, 4.60, null, null],
]
const SHORT := [
    [0.00, 0.00, null, null],
    [0.16, 0.20, Vector3(0.030,-0.132,-0.520), Vector3(13,-1,13)],
    [0.32, 0.32, Vector3(0.027,-0.109,-0.520), Vector3(23,-2,9)],
    [0.58, 0.80, Vector3(0.008,-0.073,-0.515), Vector3(56,8,3)],
    [0.94, 0.80, Vector3(0.005,-0.069,-0.515), Vector3(61,11,1)],
    [1.22, 0.80, Vector3(0.010,-0.077,-0.518), Vector3(57,9,1)],
    [1.40, 0.80, Vector3(0.014,-0.089,-0.518), Vector3(52,7,3)],
    [1.57, 1.53, Vector3(0.024,-0.117,-0.520), Vector3(28,4,8)],
    [1.79, 1.72, Vector3(0.032,-0.139,-0.520), Vector3(13,2,13)],
    [1.95, 1.95, null, null],
]
var _tracks := {}

func _body(row: Array, original: Transform3D, long_take: bool, full: bool) -> Transform3D:
    if row[2] == null:
        return original
    var pos: Vector3 = row[2]
    var e: Vector3 = row[3]
    if long_take and full and row[0] >= 1.12 and row[0] <= 1.65:
        e.x -= 7.0
        pos.x -= 0.013
    e *= PI / 180.0
    var rot := Basis(Vector3.BACK,e.z) * Basis(Vector3.UP,e.y) * Basis(Vector3.RIGHT,e.x)
    return Transform3D(rot, pos)

func _capture(view, label: String, at: float) -> Dictionary:
    view._seek(label,at)
    var body: Transform3D = view.weapon.transform
    var hand: Transform3D = view._support.transform
    var mag: Transform3D = view.magazine.transform
    var slide: Transform3D = view.slide.transform
    var joints: Array[Transform3D] = []
    for node in view._reload_nodes:
        joints.append(node.transform)
    return {"body":body, "mag":mag, "slide":slide, "barrel":view.barrel.transform,
        "hand_body":body.affine_inverse()*hand,
        "hand_mag":(body*mag).affine_inverse()*hand,
        "hand_slide":(body*slide).affine_inverse()*hand,
        "left":hand.basis.inverse()*view._left.basis,
        "right":body.basis.inverse()*view._right.basis, "joints":joints}

func build(view) -> void:
    var was_extended: bool = view.extended
    var was_suppressed: bool = view.suppressed
    for long_take in [false,true]:
        view.extended = long_take
        view.suppressed = long_take
        for label in ["Inspect","ChamberCheck","CheckLocked"]:
            var full: bool = label == "Inspect"
            var rows: Array = FULL if full else SHORT
            var track: Array[Dictionary] = []
            for row in rows:
                var pose := _capture(view,label,row[1])
                pose["at"] = row[0]
                pose["body"] = _body(row,pose.body,long_take,full)
                if full:
                    # Display the detached prop closer to the body/eye plane
                    # together with its palm, not as independently sliding parts.
                    if row[0] >= 1.12 and row[0] <= 1.65:
                        var mag: Transform3D = pose.mag
                        var body: Transform3D = pose.body
                        mag.origin += body.basis.inverse()*Vector3(0.027,0.013,-0.056 if not long_take else -0.068)
                        pose.mag = mag
                    if row[0] <= 0.50 or row[0] >= 2.22:
                        pose.mag = view.seated_transform
                else:
                    pose.mag = view.seated_transform
                track.append(pose)
            # At contact boundaries both spaces describe the same pose. During
            # the carried beat, use the grasp relative to the prop. At the upper
            # assembly, keep the palm relative to the moving visual part.
            for i in track.size():
                var pose: Dictionary = track[i]
                if full and pose.at >= 0.50 and pose.at <= 2.22:
                    pose.hand_body = pose.mag * pose.hand_mag
                if (full and pose.at >= 2.86 and pose.at <= 3.71) or (not full and pose.at >= 0.32 and pose.at <= 1.40):
                    pose.hand_body = pose.slide * pose.hand_slide
            _tracks[("SD_" if long_take else "")+label] = track
    view.extended = was_extended
    view.suppressed = was_suppressed

func _joint_weight(u: float, name_key: String, free: bool) -> float:
    if not free:
        return smoothstep(0.0,1.0,u)
    # Slightly stagger joints during open/release and approach. The proximal
    # joints lead; the free fingertips settle a beat later. The delay vanishes
    # at every contact key, so a held prop does not swim through the palm.
    var lag := 0.0
    if name_key.begins_with("Finger_L"):
        var digit := int(name_key.substr(8,1))
        var joint := int(name_key.get_slice("_",2))
        lag = 0.035*digit + 0.045*(joint-1)
    elif name_key == "Thumb_L":
        lag = 0.07
    return smoothstep(0.0,1.0,clampf(u-lag*sin(PI*u),0.0,1.0))

func sample(view, key: String, at: float) -> void:
    var track: Array = _tracks[key]
    var i := 0
    while i < track.size()-2 and at > float(track[i+1].at):
        i += 1
    var a: Dictionary = track[i]
    var b: Dictionary = track[i+1]
    var u := clampf((at-float(a.at))/(float(b.at)-float(a.at)),0.0,1.0)
    var k := smoothstep(0.0,1.0,u)
    var full := key.ends_with("Inspect")
    var carrying: bool = full and a.at >= 0.50 and b.at <= 2.22
    var upper: bool = (full and a.at >= 2.86 and b.at <= 3.71) or (not full and a.at >= 0.32 and b.at <= 1.40)
    var body := (a.body as Transform3D).interpolate_with(b.body,k)
    var mag := (a.mag as Transform3D).interpolate_with(b.mag,k)
    var slide := (a.slide as Transform3D).interpolate_with(b.slide,k)
    var hand_local := (a.hand_body as Transform3D).interpolate_with(b.hand_body,k)
    if carrying:
        hand_local = mag*(a.hand_mag as Transform3D).interpolate_with(b.hand_mag,k)
    elif upper:
        hand_local = slide*(a.hand_slide as Transform3D).interpolate_with(b.hand_slide,k)
    view.weapon.transform = body
    view.magazine.transform = mag
    view.slide.transform = slide
    view.barrel.transform = (a.barrel as Transform3D).interpolate_with(b.barrel,k)
    view._support.transform = body*hand_local
    view._left.basis = view._support.basis*(a.left as Basis).orthonormalized().slerp((b.left as Basis).orthonormalized(),k)
    view._right.basis = body.basis*(a.right as Basis).orthonormalized().slerp((b.right as Basis).orthonormalized(),k)
    for j in range(8,view._reload_nodes.size()):
        var node: Node3D = view._reload_nodes[j]
        var w := _joint_weight(u,str(node.name),not carrying and not upper)
        node.transform = (a.joints[j] as Transform3D).interpolate_with(b.joints[j],w)
    view._trigger.transform = (a.joints[4] as Transform3D).interpolate_with(b.joints[4],k)

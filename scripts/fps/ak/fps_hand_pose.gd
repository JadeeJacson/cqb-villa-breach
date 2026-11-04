extends RefCounted
## Stage-03 hand refinement layer (rotation-only, isolated FPS lab).
## * finger shapes: per-bone local-rotation deltas on top of the baked fps_ads pose, solved
##   offline against the real weapon triangles (tools/fps/solve_hand_grip.py) and stored in
##   assets/fps/ak/hands_v2/grip_shapes.json; blended by weight, never changing bone origins.
## * forearm twist distribution: after the wrist IK writer, a share of the wrist's twist about
##   the forearm axis is moved to lowerarm01/lowerarm02 (colinear chain -> wrist position is
##   unchanged), then the wrist world basis is restored exactly. Fixes the cuff "candy wrapper".
const TWIST_SHARE:=[0.38,0.55] # lowerarm01, lowerarm02; wrist keeps the remainder (7%)
## 换弹手指层的骨名表（骨骼是全家共用 V4 手，骨名即事实、只此一份）：
## 左手 2-5 指三节、左手拇指三节、右手食指三节（扳机指）。
const FINGERS_L:=["finger2-1.L","finger2-2.L","finger2-3.L","finger3-1.L","finger3-2.L","finger3-3.L","finger4-1.L","finger4-2.L","finger4-3.L","finger5-1.L","finger5-2.L","finger5-3.L"]
const THUMB_L:=["finger1-1.L","finger1-2.L","finger1-3.L"]
const INDEX_R:=["finger2-1.R","finger2-2.R","finger2-3.R"]
## 左手托护木是掌心朝上的旋后握法（W3c），腕部相对前臂的扭转常年在 -2.3~-3.0 rad；
## 测量值以 TWIST_CENTER 为中心展开到 ±π，避免在 ±π 附近一帧正一帧负、前臂整圈翻转。
## 腕部只留 7%：留多了，手套腕口（圆截面）会从压扁的袖口（椭圆截面）里戳出来。
const TWIST_CENTER:={"L":-1.6,"R":0.0}

static func load_shapes(path:String) -> Dictionary:
    var data=JSON.parse_string(FileAccess.get_file_as_string(path))
    return data if data is Dictionary else {}

## shapes[name][bone] = [x,y,z,w] delta quaternion (local, post-multiplied).
static func apply_shapes(skeleton:Skeleton3D, shapes:Dictionary, weights:Dictionary) -> void:
    var acc:={}
    for name in weights:
        var w:float=weights[name]
        if w<=0.0001 or not shapes.has(name):continue
        for bone in shapes[name]:
            var q:Array=shapes[name][bone]
            var d:=Quaternion.IDENTITY.slerp(Quaternion(q[0],q[1],q[2],q[3]).normalized(),clampf(w,0,1))
            acc[bone]=(acc.get(bone,Quaternion.IDENTITY) as Quaternion)*d
    for bone in acc:
        var i:=skeleton.find_bone(bone)
        if i<0:continue
        skeleton.set_bone_pose_rotation(i,(skeleton.get_bone_pose_rotation(i)*acc[bone]).normalized())
    skeleton.force_update_all_bone_transforms()

## 把一只手的手指各骨骼朝“骨架 rest 姿态”（五指伸直的平手）混合 amount：松手 / 推门 / 抛雷时用。
## 只写手指骨的局部旋转，不动骨头位置；amount=0 不改动。
static func open_hand(skeleton:Skeleton3D, side:String, amount:float) -> void:
    if amount<=0.0001:return
    var a:=clampf(amount,0.0,1.0)
    for i in skeleton.get_bone_count():
        var nm:=skeleton.get_bone_name(i)
        if not (nm.begins_with("finger") and nm.ends_with("."+side)):continue
        var rest:=skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
        skeleton.set_bone_pose_rotation(i,skeleton.get_bone_pose_rotation(i).slerp(rest,a).normalized())
    skeleton.force_update_all_bone_transforms()

## 【实验】把若干指节绕本地 +X（实测：-X 会让食指向外伸直，+X 才是向掌心扣）再卷 degs[i]*w 度。
## 只写局部旋转，不动骨头位置；w=0 不改动。扳机手指扣一下用它（食指 finger2-*，grip_R 里没有它，所以不会和握法形状冲突）。
static func curl(skeleton:Skeleton3D, bones:Array, degs:Array, w:float) -> void:
    if w<=0.0001:return
    for k in bones.size():
        var i:=skeleton.find_bone(bones[k])
        if i<0:continue
        skeleton.set_bone_pose_rotation(i,(skeleton.get_bone_pose_rotation(i)*Quaternion(Vector3(1,0,0),deg_to_rad(float(degs[k])*clampf(w,0.0,1.0)))).normalized())
    skeleton.force_update_all_bone_transforms()

static func twist_angle(skeleton:Skeleton3D, side:String) -> float:
    var wrist:=skeleton.find_bone("wrist."+side)
    var rest:=skeleton.get_bone_rest(wrist)
    var axis:=rest.origin.normalized()
    var delta:=(skeleton.get_bone_pose_rotation(wrist)*rest.basis.get_rotation_quaternion().inverse()).normalized()
    var v:=Vector3(delta.x,delta.y,delta.z)
    var p:=axis*v.dot(axis)
    return 2.0*atan2(p.dot(axis),delta.w)

static func distribute_twist(skeleton:Skeleton3D, side:String, wrist_world:Basis, center_override:Variant=null) -> Dictionary:
    var wrist:=skeleton.find_bone("wrist."+side)
    var l2:=skeleton.find_bone("lowerarm02."+side)
    var l1:=skeleton.find_bone("lowerarm01."+side)
    # Legacy V3 uses its palm-up branch. Lower-elbow V4 uses the principal branch;
    # q and -q must not introduce a full turn into the skinned forearm.
    var c:float=TWIST_CENTER.get(side,0.0) if center_override==null else float(center_override)
    var before:=wrapf(twist_angle(skeleton,side),c-PI,c+PI)
    var pos:=(skeleton.global_transform*skeleton.get_bone_global_pose(wrist)).origin
    var a1:=skeleton.get_bone_rest(l2).origin.normalized()
    var a2:=skeleton.get_bone_rest(wrist).origin.normalized()
    skeleton.set_bone_pose_rotation(l1,(skeleton.get_bone_pose_rotation(l1)*Quaternion(a1,before*TWIST_SHARE[0])).normalized())
    skeleton.force_update_all_bone_transforms()
    skeleton.set_bone_pose_rotation(l2,(skeleton.get_bone_pose_rotation(l2)*Quaternion(a2,before*TWIST_SHARE[1])).normalized())
    skeleton.force_update_all_bone_transforms()
    var parent_basis:=skeleton.global_basis*skeleton.get_bone_global_pose(l2).basis
    skeleton.set_bone_pose_rotation(wrist,(parent_basis.inverse()*wrist_world).orthonormalized().get_rotation_quaternion())
    skeleton.force_update_all_bone_transforms()
    var after_pos:=(skeleton.global_transform*skeleton.get_bone_global_pose(wrist)).origin
    return {"before_rad":before,"after_rad":wrapf(twist_angle(skeleton,side),c-PI,c+PI),"wrist_shift_m":pos.distance_to(after_pos)}

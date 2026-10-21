extends RefCounted
## 手部动作叠加（P2.5 W4）：投掷 / 互动 / 检视时，手不再只是“跟着枪动”。
## 数据驱动：每个动作一条“手”的关键帧（相对于该手本来在枪上的目标，视图空间的位移 + 旋转 + 松手程度）。
## 视图 `_pose()` 在算完 IK 目标后调用 apply_goal() 改目标、用 open 缩放握形权重；
## 视图没有 hand_action 时（空字典）完全不介入 —— 换弹/ADS 的接触关系不受影响。
## 视图空间：+x 右、+y 上、-z 前。时间用动作进度 p = 0..1（状态机 snapshot 的 action_p）。
## 手感：COD 式 —— 出手快、回握快；曲线用 Hermite（过关键帧不停顿）。
## 与 FpsStateMachine.Action 同值（tests/verify_fps_hand_action.gd 断言一致）
const A_THROW := 7
const A_INTERACT := 8
const A_INSPECT := 9

## 关键帧：[p, 位移xyz(米), 旋转xyz(度), open(0=握枪 1=完全松开)]
## 投掷（AK：dur 0.85s，release 标记 0.30s ≈ p 0.353）：右手离开握把 → 摸向胸前取雷 → 抬到耳侧 → 前抛 → 回握
const THROW_R := [
    [0.00, [0.000, 0.000, 0.000], [0, 0, 0], 0.0],
    [0.10, [-0.050, -0.055, 0.090], [10, 0, 0], 0.7],
    [0.18, [-0.070, -0.045, 0.100], [20, 0, 0], 0.5],
    [0.28, [-0.020, 0.050, 0.030], [-35, 0, 0], 0.5],
    [0.353, [0.030, 0.075, -0.180], [30, 0, 0], 0.65],
    [0.50, [0.040, 0.040, -0.170], [20, 0, 0], 0.9],
    [0.72, [0.000, -0.020, -0.040], [5, 0, 0], 0.4],
    [1.00, [0.000, 0.000, 0.000], [0, 0, 0], 0.0],
]
## 投掷时左手托枪不动，仅在出手瞬间微微后拉（枪被抛出动作带得一沉）
const THROW_L := [
    [0.00, [0, 0, 0], [0, 0, 0], 0.0],
    [0.353, [0.0, -0.008, 0.012], [0, 0, 0], 0.0],
    [1.00, [0, 0, 0], [0, 0, 0], 0.0],
]
## 互动（dur 0.5s，use 标记 0.25s ≈ p 0.5）：左手离开护木、手掌张开立起（掌心朝前、四指朝上略向内），
## 向前推一下再收回 —— 像推门/拍按钮。旋转由 tools/fps/solve_interact_push.gd 从当前握持朝向求出
## （握持时四指朝前右、掌心朝上 → 掌心 -z、四指 +y 内倾 12°；YXZ 欧拉）。
const PUSH_ROT := [30.9, -89.5, 75.2]
const INTERACT_L := [
    [0.00, [0, 0, 0], [0, 0, 0], 0.0],
    [0.20, [-0.129, 0.035, 0.015], PUSH_ROT, 1.0],
    [0.42, [-0.114, 0.055, -0.070], PUSH_ROT, 1.0],
    [0.54, [-0.116, 0.052, -0.058], PUSH_ROT, 1.0],
    [0.78, [-0.050, 0.018, -0.010], [12.0, -36.0, 30.0], 0.5],
    [1.00, [0, 0, 0], [0, 0, 0], 0.0],
]
## 检视（dur 3.2s）：左手松开一点、前探托住枪身，右手保持
const INSPECT_L := [
    [0.00, [0, 0, 0], [0, 0, 0], 0.0],
    [0.12, [0.000, -0.015, -0.020], [0, 0, 6], 0.35],
    [0.50, [0.010, -0.020, -0.030], [0, 0, -8], 0.35],
    [0.88, [0.000, -0.015, -0.020], [0, 0, 4], 0.35],
    [1.00, [0, 0, 0], [0, 0, 0], 0.0],
]
## 手雷道具可见区间（p）：摸到雷之后 → release 标记前一刻
const PROP_FROM := 0.20
const PROP_TO := 0.353


static func clips(action: int) -> Dictionary:
    match action:
        A_THROW:
            return {"R": THROW_R, "L": THROW_L}
        A_INTERACT:
            return {"L": INTERACT_L}
        A_INSPECT:
            return {"L": INSPECT_L}
    return {}


## 返回 {"R": {pos, rot(度), open}, "L": {...}, "prop": bool}；没有对应动作时返回空字典
static func sample(ha: Dictionary) -> Dictionary:
    if ha.is_empty():
        return {}
    var a := int(ha.get("a", 0))
    var p := clampf(float(ha.get("p", 0.0)), 0.0, 1.0)
    var cl := clips(a)
    if cl.is_empty():
        return {}
    var out := {"prop": a == A_THROW and p >= PROP_FROM and p < PROP_TO}
    for side in cl:
        out[side] = _eval(cl[side], p)
    return out


static func _eval(keys: Array, p: float) -> Dictionary:
    var n := keys.size()
    var i := 0
    while i < n - 2 and p > float(keys[i + 1][0]):
        i += 1
    var k0: Array = keys[i]
    var k1: Array = keys[i + 1]
    var span := maxf(float(k1[0]) - float(k0[0]), 1e-6)
    var u := clampf((p - float(k0[0])) / span, 0.0, 1.0)
    var v0 := _vec(k0)
    var v1 := _vec(k1)
    var m0 := _tangent(keys, i, span)
    var m1 := _tangent(keys, i + 1, span)
    var u2 := u * u
    var u3 := u2 * u
    var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
    var h10 := u3 - 2.0 * u2 + u
    var h01 := -2.0 * u3 + 3.0 * u2
    var h11 := u3 - u2
    var r: Array = []
    for c in 7:
        r.append(h00 * v0[c] + h10 * m0[c] + h01 * v1[c] + h11 * m1[c])
    return {"pos": Vector3(r[0], r[1], r[2]), "rot": Vector3(r[3], r[4], r[5]), "open": clampf(r[6], 0.0, 1.0)}


## 7 维：pos3 + rot3 + open
static func _vec(k: Array) -> Array:
    var pp: Array = k[1]
    var rr: Array = k[2]
    return [float(pp[0]), float(pp[1]), float(pp[2]), float(rr[0]), float(rr[1]), float(rr[2]), float(k[3])]


## Catmull-Rom 切线（按本段 span 缩放）；首尾为零切线（动作起止静止，且起止值必须为 0 偏移）
static func _tangent(keys: Array, idx: int, span: float) -> Array:
    var n := keys.size()
    if idx <= 0 or idx >= n - 1:
        return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
    var a := _vec(keys[idx - 1])
    var b := _vec(keys[idx + 1])
    var dt := maxf(float(keys[idx + 1][0]) - float(keys[idx - 1][0]), 1e-6)
    var t: Array = []
    for c in 7:
        t.append((b[c] - a[c]) / dt * span)
    return t


## 把叠加施加到该手的 IK 目标上（goal 为世界空间；view 为视图节点）
static func apply_goal(view: Node3D, goal: Transform3D, h: Dictionary) -> Transform3D:
    var gl := view.global_transform.affine_inverse() * goal
    var rot: Vector3 = h["rot"]
    gl.origin += h["pos"] as Vector3
    gl.basis = Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))) * gl.basis
    return view.global_transform * gl

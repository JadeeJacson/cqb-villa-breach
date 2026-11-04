extends RefCounted
## FPS 共用袖子径向加粗（材质精修推广，源自 AR 家族样板 fps_ar_arm_shape）：沿臂链把截面平均半径
## 抬到成年男性着衣量级目标曲线——上臂中段 Ø10.5cm、前臂最粗 Ø9.5cm、近腕 Ø6.0cm。
## 只升不降（k 钳在 [1.0, 1.12]），肩部（upperarm01 之前）与袖口末端淡出到 k=1；
## 骨长、骨骼、手（手套网格）一律不动。审计基线（改前 rest 实测）：
## 上臂中段平均 Ø11.3cm（已达标）、前臂最粗 Ø9.9cm（已达标）、前臂中段 Ø9.1→8.4cm
## （低于平滑目标曲线，本通道在此生效）、近腕 Ø6.7cm（已达标）。
## 注意：一切几何都在绑定（bind）空间里做——本资产的绑定空间与骨骼空间之间
## 隔着场景根的 (x,z) 取反变换，链点必须取 Skin 绑定姿态的逆原点（与
## ak/fps_v4_refiner 的 _bind_heads 同口径），不能用骨骼 global rest。
const CHAIN := ["shoulder01", "upperarm01", "upperarm02", "lowerarm01", "lowerarm02", "wrist"]
const TARGET_UPPER_R := 0.0525
const TARGET_FORE_R := 0.0475
const TARGET_WRIST_R := 0.0300
const MAX_GAIN := 1.12
const NB := 28

static func _bind_heads(skin: Skin) -> Dictionary:
    var heads := {}
    for i in skin.get_bind_count():
        heads[String(skin.get_bind_name(i))] = skin.get_bind_pose(i).affine_inverse().origin
    return heads

static func thicken(mi: MeshInstance3D) -> Dictionary:
    if mi == null or mi.skin == null or mi.has_meta("arm_shape"): return {}
    var skin := mi.skin
    var heads := _bind_heads(skin)
    var arrays := (mi.mesh as ArrayMesh).surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
    var per := bones.size() / verts.size()
    if per <= 0: return {}
    var chains := {}
    var cums := {}
    for side in ["L", "R"]:
        var pts: Array[Vector3] = []
        for n in CHAIN: pts.append(heads.get(n + "." + side, Vector3.ZERO))
        chains[side] = pts
        var cum := [0.0]
        for k in pts.size() - 1: cum.append(cum[k] + (pts[k + 1] - pts[k]).length())
        cums[side] = cum
    # 第一遍：逐顶点投影 + 逐侧分箱平均半径。
    var proj := []
    proj.resize(verts.size())
    var bin_sum := {"L": [], "R": []}
    var bin_cnt := {"L": [], "R": []}
    for side in ["L", "R"]:
        (bin_sum[side] as Array).resize(NB); (bin_cnt[side] as Array).resize(NB)
        for i in NB: bin_sum[side][i] = 0.0; bin_cnt[side][i] = 0
    for i in verts.size():
        var side := "L"
        var dw := -1.0
        for k in per:
            if weights[i * per + k] > dw:
                dw = weights[i * per + k]
                side = "R" if String(skin.get_bind_name(bones[i * per + k])).ends_with(".R") else "L"
        var pts: Array = chains[side]
        var cum: Array = cums[side]
        var total: float = cum[cum.size() - 1]
        var best := 1e18; var s_at := 0.0; var c := Vector3.ZERO; var ax := Vector3.DOWN
        for k in pts.size() - 1:
            var ab: Vector3 = pts[k + 1] - pts[k]
            var t := clampf((verts[i] - pts[k]).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
            var cc: Vector3 = pts[k] + ab * t
            var d := (verts[i] - cc).length()
            if d < best: best = d; s_at = cum[k] + t * ab.length(); c = cc; ax = ab.normalized()
        proj[i] = [side, s_at, c, ax]
        var bi := clampi(int(s_at / total * NB), 0, NB - 1)
        bin_sum[side][bi] += best; bin_cnt[side][bi] += 1
    var bin_mean := {"L": [], "R": []}
    for side in ["L", "R"]:
        (bin_mean[side] as Array).resize(NB)
        for i in NB:
            bin_mean[side][i] = bin_sum[side][i] / bin_cnt[side][i] if bin_cnt[side][i] > 0 else -1.0
        for i in NB:
            if bin_mean[side][i] < 0.0:
                var v := -1.0
                for d in range(1, NB):
                    if i - d >= 0 and bin_mean[side][i - d] > 0.0: v = bin_mean[side][i - d]; break
                    if i + d < NB and bin_mean[side][i + d] > 0.0: v = bin_mean[side][i + d]; break
                bin_mean[side][i] = v if v > 0.0 else 0.045
    # 第二遍：目标曲线 vs 现状 → 增益，径向移动 + 法线解析修正。
    var out := verts.duplicate()
    var out_n := normals.duplicate()
    var max_k := 1.0; var sum_k := 0.0; var moved := 0
    for i in verts.size():
        var p: Array = proj[i]
        var side: String = p[0]; var s: float = p[1]; var c: Vector3 = p[2]; var ax: Vector3 = p[3]
        var cum: Array = cums[side]
        var total: float = cum[cum.size() - 1]
        var rcur := _interp(bin_mean[side], s / total)
        var rtgt := _target(s, cum)
        var k := clampf(rtgt / maxf(rcur, 1e-4), 1.0, MAX_GAIN)
        k = 1.0 + (k - 1.0) * smoothstep(cum[1], cum[2], s) * (1.0 - smoothstep(cum[5] - 0.03, cum[5] - 0.005, s))
        if k <= 1.0005: continue
        var rv: Vector3 = verts[i] - c
        if rv.length() < 1e-5: continue
        out[i] = c + rv * k
        var n := normals[i]
        var na := ax * n.dot(ax)
        var nr := n - na
        out_n[i] = (na + nr / k).normalized()
        max_k = maxf(max_k, k); sum_k += k; moved += 1
    var arrays2 := arrays.duplicate(true)
    arrays2[Mesh.ARRAY_VERTEX] = out
    arrays2[Mesh.ARRAY_NORMAL] = out_n
    var derived := ArrayMesh.new()
    derived.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays2)
    derived.surface_set_material(0, (mi.mesh as ArrayMesh).surface_get_material(0))
    mi.mesh = derived
    mi.set_meta("arm_shape", true)
    # 报告：三站位改前/改后平均直径（L 侧口径）。
    var rep := {"moved_verts": moved, "max_k": max_k, "mean_k": sum_k / moved if moved > 0 else 1.0}
    var cum_l: Array = cums["L"]
    var total_l: float = cum_l[cum_l.size() - 1]
    var spots := {"upper_mid": (cum_l[1] + cum_l[3]) * 0.5, "fore_wide": cum_l[3] + 0.25 * (cum_l[5] - cum_l[3]), "near_wrist": cum_l[5] - 0.03}
    for key in spots:
        var s: float = spots[key]
        var rb := _interp(bin_mean["L"], s / total_l)
        var rt := _target(s, cum_l)
        var kk := clampf(rt / maxf(rb, 1e-4), 1.0, MAX_GAIN)
        kk = 1.0 + (kk - 1.0) * smoothstep(cum_l[1], cum_l[2], s) * (1.0 - smoothstep(cum_l[5] - 0.03, cum_l[5] - 0.005, s))
        rep[key] = {"dia_before_mm": rb * 2000.0, "dia_after_mm": rb * kk * 2000.0, "k": kk}
    return rep

static func _target(s: float, cum: Array) -> float:
    var sa: float = (cum[1] + cum[3]) * 0.5
    var sb: float = cum[3] + 0.25 * (cum[5] - cum[3])
    var sc: float = cum[5] - 0.03
    if s <= sa: return TARGET_UPPER_R
    if s <= sb: return lerpf(TARGET_UPPER_R, TARGET_FORE_R, (s - sa) / (sb - sa))
    if s <= sc: return lerpf(TARGET_FORE_R, TARGET_WRIST_R, (s - sb) / (sc - sb))
    return TARGET_WRIST_R

static func _interp(bin_mean: Array, frac: float) -> float:
    var x := clampf(frac, 0.0, 1.0) * NB - 0.5
    var i0 := clampi(int(floor(x)), 0, NB - 1)
    var i1 := clampi(i0 + 1, 0, NB - 1)
    return lerpf(bin_mean[i0], bin_mean[i1], clampf(x - floor(x), 0.0, 1.0))

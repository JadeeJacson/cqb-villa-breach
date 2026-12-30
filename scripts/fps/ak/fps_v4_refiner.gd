extends RefCounted
## V4 手套/袖子的运行时修形（P2.5 W3b/W3d）。
## 仓库只收文本，所以不改大体积 glTF：在载入时把蒙皮网格的顶点按“骨骼轴向 + 径向”重新塑形，
## 顶点数、索引、UV、顶点色、切线、蒙皮权重一律不动 —— 动画/IK/手指形状（grip_shapes.json）完全不受影响。
##   手套：手指整体加粗（战术手套的手指不是裸指那么细）+ 指节微隆；根部按权重平滑过渡，不会在指根处出台阶。
##   袖子：前臂截面压成椭圆（腕部更扁）、肘外侧垫起、袖口外翻成一圈“收口带”、袖口前的细小褶皱。
## 全部形变都写在下面的常量里，tests/verify_fps_refiner.gd 逐项断言（顶点数不变、无 NaN、位移上界、法线不翻）。
const GLOVE_NODE := "FPS_Gloves"
const SLEEVE_NODE := "FPS_Sleeves"
const META := "v4_refined"
static var enabled := true       # A/B 对比用
## 包三子项3 样板开关（默认关）：手指增密 + 袖管布褶的精修项，关时逐字走原
## 路径（套件与各家族基线零影响）。2026-11-05 用户裁决「加大布褶幅度后推广
## 到全家」：推广家族一律走 refine_with_sample() 入口（开→refine→立即复位，
## 静态开关不外泄）；未点名的家族（ak/m870 冻结）永远走默认关路径。
static var sample_refine := false
# ---- 样板：手指 ----
const SAMPLE_TAPER_MID := 0.95    # 中节径向收细（乘在指径向放大上）
const SAMPLE_TAPER_DISTAL := 0.87 # 远节径向收细
const SAMPLE_KNUCKLE_NECK := 0.05 # 指节隆起之后的收颈深度（径向比例）
const SAMPLE_KNUCKLE_NECK_T := 0.34
const SAMPLE_KNUCKLE_NECK_W := 0.10
const SAMPLE_KNUCKLE_DORSAL := 0.4  # 指节隆起的背侧加权幅度（腹侧只剩 0.6）
# ---- 样板：袖管布褶 ----
const SAMPLE_WRINKLE_AMP := 0.0030  # 2026-11-05 推广定档：1.3→3.0mm（2.5/3.0 两档试图后取 3.0，结账 pkg3_rollout）
const SAMPLE_WRINKLE_PERIOD := 0.044
const SAMPLE_WRINKLE_WOBBLE := 1.5
const SAMPLE_WRINKLE_INNER := 0.8   # 肘内侧压缩区的额外权重

# ---- 手套 ----
const FINGER_K := 1.30          # 手指径向放大（相对骨骼轴）
const THUMB_K := 1.22
const KNUCKLE_BUMP := 0.12      # 每节近端内额外隆起（指关节）
const KNUCKLE_SPAN := 0.18
const PALM_THICK := 1.06        # 掌/腕沿掌法线方向加厚
## 手套腕口“塞进袖子”（W3c）：手套的腕部体积沿前臂往回伸了 ~6cm，截面是圆的（半径 ~29mm），
## 而袖子在腕部被压成椭圆（掌法线方向只剩 ~26mm），手一转/一弯手套就从袖口里戳出来（画面里的黑斑）。
## 腕关节之后的手套顶点按距离渐进收进去：掌法线方向 ×0.78、另一方向 ×0.90，始终留在袖子里面。
const GLOVE_TUCK_F := 0.78
const GLOVE_TUCK_G := 0.90
const GLOVE_TUCK_SPAN := 0.012  # 从腕关节往回多远收到位（袖口在腕后 ~5mm）

# ---- 袖子 ----
const FOREARM_FLAT := 0.96      # 只轻微压扁，避免前臂像细带（肘部 1.0）
const FOREARM_WIDE := 1.12      # 与掌法线垂直方向放宽，恢复布料截面
const SLEEVE_BODY_GAIN := 1.10 # Cloth radial volume only; unchanged bone scale/length and cuff opening.
const ELBOW_PAD := 0.007        # 肘外侧垫起（米）
const ELBOW_SPAN := 0.075
const CUFF_FLARE := 0.14        # 袖口外翻放大比例
const CUFF_START := 0.050       # 距袖端多远开始外翻
const CUFF_BAND := 0.016        # 最末一圈“收口带”长度（更厚）
const CUFF_BAND_BULGE := 0.0035
const WRINKLE_AMP := 0.0012
const WRINKLE_PERIOD := 0.019
const WRINKLE_SPAN := 0.11

## 掌法线（绑定姿态坐标，取自 build_manifest.json 的手套 frame；绑定姿态里 R 臂在 +x）
const PALM_NORMAL := {"L": Vector3(0.7611316, -0.6485456, 0.0081954), "R": Vector3(-0.7611319, -0.6485454, 0.0081954)}
const CHAIN := ["upperarm01", "upperarm02", "lowerarm01", "lowerarm02", "wrist"]


static func refine(arms: Node, skeleton: Skeleton3D) -> Dictionary:
    var report := {"gloves": {}, "sleeves": {}}
    if not enabled:
        return report
    var g := _find_named(arms, GLOVE_NODE)
    var s := _find_named(arms, SLEEVE_NODE)
    if g is MeshInstance3D and not g.has_meta(META):
        report["gloves"] = refine_gloves(g, skeleton)
    if s is MeshInstance3D and not s.has_meta(META):
        report["sleeves"] = refine_sleeves(s, skeleton)
    return report


## 推广家族入口：样板精修只在本次 refine 内生效，返回后开关复位为关。
static func refine_with_sample(arms: Node, skeleton: Skeleton3D) -> Dictionary:
    sample_refine = true
    var report := refine(arms, skeleton)
    sample_refine = false
    return report


# ============================ 手套 ============================
static func refine_gloves(mi: MeshInstance3D, skeleton: Skeleton3D) -> Dictionary:
    var skin := mi.skin
    var arrays := (mi.mesh as ArrayMesh).surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
    var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
    var per := bones.size() / verts.size()
    var names := _bind_names(skin, skeleton)
    var heads := _bind_heads(skin)
    var seg := {}   # bind index -> [a, b]
    for q in names.size():
        var nm: String = names[q]
        if not nm.begins_with("finger"):
            continue
        var a: Vector3 = heads[q]
        var b: Vector3
        var qn := names.find(_step_phalanx(nm, 1))
        if qn >= 0:
            b = heads[qn]
        else:
            var prev := names.find(_step_phalanx(nm, -1))
            var dir := Vector3.DOWN
            var plen := 0.025
            if prev >= 0:
                dir = (a - heads[prev]).normalized()
                plen = (a - heads[prev]).length()
            b = a + dir * plen * 0.8
        seg[q] = [a, b]
    var out := verts.duplicate()
    var max_move := 0.0
    var moved := 0
    var tucked := 0
    var wrist_q := {"L": names.find("wrist.L"), "R": names.find("wrist.R")}
    var fore_q := {"L": names.find("lowerarm02.L"), "R": names.find("lowerarm02.R")}
    for i in verts.size():
        var fw := 0.0
        var best := -1
        var bw := -1.0
        var kk := 0.0
        for k in per:
            var q := bones[i * per + k]
            var w := weights[i * per + k]
            if w <= 0.0 or not seg.has(q):
                continue
            fw += w
            kk += w * (THUMB_K if (names[q] as String).begins_with("finger1") else FINGER_K)
            if w > bw:
                bw = w
                best = q
        if best >= 0 and fw > 0.0:
            var blend := smoothstep(0.45, 0.95, fw)
            var a: Vector3 = seg[best][0]
            var ab: Vector3 = (seg[best][1] as Vector3) - a
            var t := clampf((verts[i] - a).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
            var c := a + ab * t
            var prox := 1.0 if _is_proximal(names[best]) else 0.5
            var bump := 1.0 + KNUCKLE_BUMP * (1.0 - smoothstep(0.0, KNUCKLE_SPAN, t)) * prox
            var k_src := kk / fw
            if sample_refine:
                # 指节隆起只长手背侧（腹侧收弱）+ 隆起后收颈 + 逐节收细去香肠感
                var bnm: String = names[best]
                var pn: Vector3 = PALM_NORMAL[bnm.substr(bnm.length() - 1)]
                var axn := ab.normalized()
                var dorsal := (-pn + axn * pn.dot(axn)).normalized()
                var rv := verts[i] - c
                var dfac := 1.0 - SAMPLE_KNUCKLE_DORSAL * (1.0 - clampf(rv.normalized().dot(dorsal), 0.0, 1.0)) if rv.length() > 1e-6 else 1.0
                var neck := SAMPLE_KNUCKLE_NECK * exp(-pow((t - SAMPLE_KNUCKLE_NECK_T) / SAMPLE_KNUCKLE_NECK_W, 2.0)) * prox
                bump = 1.0 + KNUCKLE_BUMP * (1.0 - smoothstep(0.0, KNUCKLE_SPAN, t)) * prox * dfac - neck
                k_src *= _sample_taper(bnm)
            var k_eff := 1.0 + (k_src * bump - 1.0) * blend
            out[i] = c + (verts[i] - c) * k_eff
        else:
            var side := "R" if verts[i].x > 0.0 else "L"
            var wq: int = wrist_q[side]
            if wq >= 0:
                var base: Vector3 = heads[wq]
                var n: Vector3 = PALM_NORMAL[side]
                var palm_w := 1.0 - smoothstep(0.03, 0.10, (verts[i] - base).length())
                out[i] = verts[i] + n * (verts[i] - base).dot(n) * (PALM_THICK - 1.0) * palm_w
                var fq: int = fore_q[side]
                if fq >= 0:
                    var ax: Vector3 = (base - (heads[fq] as Vector3)).normalized()
                    var back := (base - out[i]).dot(ax)          # >0：在腕关节之后（朝肘）
                    var tw := smoothstep(0.0, GLOVE_TUCK_SPAN, back)
                    if tw > 0.0:
                        var f := (n - ax * n.dot(ax)).normalized()
                        var g := ax.cross(f)
                        var rv := out[i] - (base - ax * back)
                        out[i] = (base - ax * back) + f * rv.dot(f) * lerpf(1.0, GLOVE_TUCK_F, tw) + g * rv.dot(g) * lerpf(1.0, GLOVE_TUCK_G, tw) + ax * rv.dot(ax)
                        tucked += 1
        var mv := (out[i] - verts[i]).length()
        if mv > 1e-6:
            moved += 1
        max_move = maxf(max_move, mv)
    _commit(mi, arrays, out)
    return {"verts": verts.size(), "moved": moved, "tucked": tucked, "max_move_mm": max_move * 1000.0}


static func _is_proximal(nm: String) -> bool:
    return nm.contains("-1.") or nm.contains("-2.")


## 样板：按指节序号取收细系数（finger2-3.R 的 “3”）；近节不收、中节/远节递减。
static func _sample_taper(nm: String) -> float:
    var dot := nm.rfind(".")
    var base := nm.substr(0, dot)
    var dash := base.rfind("-")
    var idx := int(base.substr(dash + 1))
    if idx >= 3: return SAMPLE_TAPER_DISTAL
    if idx == 2: return SAMPLE_TAPER_MID
    return 1.0


## "finger2-1.R" + 1 -> "finger2-2.R"
static func _step_phalanx(nm: String, d: int) -> String:
    var dot := nm.rfind(".")
    var base := nm.substr(0, dot)
    var dash := base.rfind("-")
    return base.substr(0, dash + 1) + str(int(base.substr(dash + 1)) + d) + nm.substr(dot)


# ============================ 袖子 ============================
static func refine_sleeves(mi: MeshInstance3D, skeleton: Skeleton3D) -> Dictionary:
    var skin := mi.skin
    var arrays := (mi.mesh as ArrayMesh).surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var names := _bind_names(skin, skeleton)
    var heads := _bind_heads(skin)
    var chains := {}
    for side in ["L", "R"]:
        var pts: Array[Vector3] = []
        for n in CHAIN:
            var q := names.find(n + "." + side)
            pts.append(heads[q] if q >= 0 else Vector3.ZERO)
        chains[side] = pts
    var out := verts.duplicate()
    var max_move := 0.0
    for i in verts.size():
        var side := "R" if verts[i].x > 0.0 else "L"
        out[i] = _sleeve_vertex(verts[i], chains[side], PALM_NORMAL[side])
        max_move = maxf(max_move, (out[i] - verts[i]).length())
    _commit(mi, arrays, out)
    return {"verts": verts.size(), "max_move_mm": max_move * 1000.0}


static func _sleeve_vertex(v: Vector3, pts: Array[Vector3], palm_n: Vector3) -> Vector3:
    var best := 1e9
    var s_at := 0.0
    var c := Vector3.ZERO
    var axis := Vector3.DOWN
    var acc := 0.0
    var total := 0.0
    for k in pts.size() - 1:
        total += (pts[k + 1] - pts[k]).length()
    for k in pts.size() - 1:
        var ab := pts[k + 1] - pts[k]
        var t := clampf((v - pts[k]).dot(ab) / maxf(ab.length_squared(), 1e-8), 0.0, 1.0)
        var cc := pts[k] + ab * t
        var d := (v - cc).length()
        if d < best:
            best = d
            s_at = acc + t * ab.length()
            c = cc
            axis = ab.normalized()
        acc += ab.length()
    var rv := v - c
    if rv.length() < 1e-5:
        return v
    var s_elbow := (pts[1] - pts[0]).length() + (pts[2] - pts[1]).length()
    var to_end := total - s_at
    # 1) 椭圆截面：沿掌法线压扁，垂直方向放宽
    var f := (palm_n - axis * palm_n.dot(axis)).normalized()
    var g := axis.cross(f).normalized()
    var along_f := rv.dot(f)
    var along_g := rv.dot(g)
    var fore := smoothstep(s_elbow - 0.02, total - 0.02, s_at)
    var rv2 := f * along_f * lerpf(1.0, FOREARM_FLAT, fore) + g * along_g * lerpf(1.0, FOREARM_WIDE, fore) + (rv - f * along_f - g * along_g)
    # Restore sleeve body volume, fading to the existing cuff over the last 70mm.
    rv2 *= lerpf(1.0,SLEEVE_BODY_GAIN,smoothstep(0.025,0.070,to_end))
    # 2) 肘外侧垫起
    var inner := ((pts[0] + pts[3]) * 0.5 - pts[2]).normalized()
    var outward := (-inner - axis * (-inner).dot(axis)).normalized()
    var elbow_w := exp(-pow((s_at - s_elbow) / ELBOW_SPAN, 2.0))
    var facing := maxf(0.0, rv2.normalized().dot(outward))
    rv2 += rv2.normalized() * ELBOW_PAD * elbow_w * facing * facing
    # 3) 袖口外翻 + 收口带
    rv2 *= 1.0 + CUFF_FLARE * (1.0 - smoothstep(CUFF_BAND, CUFF_START, to_end))
    rv2 += rv2.normalized() * CUFF_BAND_BULGE * (1.0 - smoothstep(CUFF_BAND * 0.5, CUFF_BAND, to_end))
    # 4) 袖口前的细褶
    var wr_w := 1.0 - smoothstep(CUFF_BAND, WRINKLE_SPAN, to_end)
    var theta := atan2(along_g, along_f)
    rv2 += rv2.normalized() * sin(TAU * to_end / WRINKLE_PERIOD + 2.0 * theta) * WRINKLE_AMP * wr_w * smoothstep(0.004, CUFF_BAND, to_end)
    # 5) 样板：全袖低幅布褶（环向软褶，相位随 θ 摆动打破同心环；肘内侧压缩区
    # 略强；两端淡出并避开袖口既有褶区）
    if sample_refine:
        var env := smoothstep(0.02, 0.06, s_at) * (1.0 - smoothstep(total - 0.20, total - 0.12, s_at))
        if env > 0.0:
            var inner_boost := 1.0 + SAMPLE_WRINKLE_INNER * elbow_w * maxf(0.0, rv2.normalized().dot(-outward))
            rv2 += rv2.normalized() * (sin(TAU * s_at / SAMPLE_WRINKLE_PERIOD + SAMPLE_WRINKLE_WOBBLE * theta) * SAMPLE_WRINKLE_AMP * env * inner_boost)
    return c + rv2


# ============================ 公共 ============================
static func _bind_names(skin: Skin, skeleton: Skeleton3D) -> Array[String]:
    var names: Array[String] = []
    for q in skin.get_bind_count():
        var nm := skin.get_bind_name(q)
        if nm.is_empty():
            var b := skin.get_bind_bone(q)
            nm = skeleton.get_bone_name(b) if b >= 0 else ""
        names.append(nm)
    return names


static func _bind_heads(skin: Skin) -> Array[Vector3]:
    var heads: Array[Vector3] = []
    for q in skin.get_bind_count():
        heads.append(skin.get_bind_pose(q).affine_inverse().origin)
    return heads


## 用新顶点替换第 0 面：按位置焊接重算法线（避免 UV 缝处着色断裂），其它数组原样保留。
## 焊接按方向聚类：同一位置的面法线只有方向夹角 ≤ NORMAL_CLUSTER_DEG 才并入同一
## 累加簇；每个顶点最终取与自身原作者法线最接近的簇。若某位置出现近反向的簇
## （夹角 > NORMAL_CREASE_DEG），说明该处是源素材自带的硬折痕——肘弯内侧有一道
## 近 174° 折痕即是，无条件焊接会把两侧近反向法线平均成垃圾法线（bind 即有
## 18 面翻转、姿态下放大为肘弯黑裂带）；这类顶点直接保留原作者法线（资产就是
## 按它着色的），其余顶点照常取重算簇。UV 缝两侧同向，照常焊接。
const NORMAL_CLUSTER_DEG := 75.0
const NORMAL_CREASE_DEG := 120.0

static func _commit(mi: MeshInstance3D, arrays: Array, new_verts: PackedVector3Array) -> void:
    var old: ArrayMesh = mi.mesh
    var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var authored: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var has_authored := authored.size() == new_verts.size()
    var cos_limit := cos(deg_to_rad(NORMAL_CLUSTER_DEG))
    var acc := {}   # key -> Array[Vector3] 各簇的面积加权法线和
    for t in range(0, idx.size(), 3):
        var a := new_verts[idx[t]]
        var fn := (new_verts[idx[t + 2]] - a).cross(new_verts[idx[t + 1]] - a)   # Godot 正面为顺时针：外法线 = (c-a)×(b-a)
        if fn.length() < 1e-12: continue
        var fn_n := fn.normalized()
        for k in 3:
            var key := _qkey(new_verts[idx[t + k]])
            var clusters: Array = acc.get(key, [])
            var best_ci := -1
            var best_dot := cos_limit
            for ci in clusters.size():
                var cs: Vector3 = clusters[ci]
                if cs.length() < 1e-12: continue
                var d := fn_n.dot(cs.normalized())
                if d > best_dot: best_dot = d; best_ci = ci
            if best_ci < 0:
                clusters.append(fn)
            else:
                clusters[best_ci] = (clusters[best_ci] as Vector3) + fn
            acc[key] = clusters
    var cos_crease := cos(deg_to_rad(NORMAL_CREASE_DEG))
    var normals := PackedVector3Array()
    normals.resize(new_verts.size())
    for i in new_verts.size():
        var clusters: Array = acc.get(_qkey(new_verts[i]), [])
        var nn := Vector3.UP
        var crease := false
        if clusters.size() > 1:
            for ai in clusters.size():
                var ca: Vector3 = clusters[ai]
                if ca.length() < 1e-12: continue
                for bi in range(ai + 1, clusters.size()):
                    var cb: Vector3 = clusters[bi]
                    if cb.length() < 1e-12: continue
                    if ca.normalized().dot(cb.normalized()) < cos_crease: crease = true
        if crease and has_authored and authored[i].length() > 1e-6:
            nn = authored[i]
        elif not clusters.is_empty():
            var pick: Vector3 = clusters[0]
            if has_authored and authored[i].length() > 1e-6:
                var an := authored[i].normalized()
                var bd := -2.0
                for ci in clusters.size():
                    var cs: Vector3 = clusters[ci]
                    if cs.length() < 1e-12: continue
                    var d := an.dot(cs.normalized())
                    if d > bd: bd = d; pick = cs
            elif clusters.size() > 1:
                var bl := -1.0
                for ci in clusters.size():
                    var cs: Vector3 = clusters[ci]
                    if cs.length() > bl: bl = cs.length(); pick = cs
            nn = pick
        normals[i] = nn.normalized() if nn.length() > 1e-12 else Vector3.UP
    var out_arrays := arrays.duplicate()
    out_arrays[Mesh.ARRAY_VERTEX] = new_verts
    out_arrays[Mesh.ARRAY_NORMAL] = normals
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
    mesh.surface_set_material(0, old.surface_get_material(0))
    # 不设 custom_aabb：自定义 AABB 会覆盖“骨骼感知”的包围盒，绑定姿态位置与实际渲染位置不一致 → 被视锥裁掉
    mi.mesh = mesh
    mi.set_meta(META, true)


static func _qkey(p: Vector3) -> Vector3i:
    return Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))


static func _find_named(n: Node, nm: String) -> Node:
    if n.name == nm:
        return n
    for c in n.get_children():
        var f := _find_named(c, nm)
        if f != null:
            return f
    return null

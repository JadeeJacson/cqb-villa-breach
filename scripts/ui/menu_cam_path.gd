extends RefCounted
## 菜单背景机位表：一串「室内慢推」镜头，每一条都过一遍物理体检。
##
## 为什么不是一条环绕轨迹：外圈环绕只会拍到屋顶和院子（制作人 2026-12-07 的原话是
## 「主要展示室内情况」），而一条穿房过厅的连续轨迹必然穿过门框与隔墙 —— 穿墙不是
## 「看着怪」，是镜头真的从墙里钻过去。
## 所以这里按**镜头**组织：每个镜头只在一间屋里直线慢推，两端用压黑转场接下一个镜头。
## 轨迹永远不出这间屋，物理上就不可能穿墙。
##
## 体检三条（任何一条不过，这个镜头就被丢掉）：
##   ① 身体不占地：沿途每个采样点放一个半径 BODY_R 的球，撞到墙体/家具就算废；
##   ② 看得见东西：从机位朝视线方向打一条射线，1.2 m 内就撞上东西 = 贴着墙脸拍；
##   ③ 人在屋里：别墅有房间定义时，采样点必须落在某个房间里（楼梯井/院子不算室内）。
##
## 人工镜头只给别墅（data/qa/villa_round1_audit_solved_views.json 那 448 个已解机位里挑的，
## 起点、视线、房间包围盒都是量出来的）；其余的图从导航网自动生成 —— 导航顶点必然在
## 可走地面上，不会落在墙里，生成完照样过一遍上面三条。

const SOLID := 1 | 4            # 与 villa_mission_builder.fit_error 同一套碰撞层
const BODY_R := 0.22            # 镜头自己的"身体"半径：离墙、离家具至少这么远
const STEP := 0.20              # 轨迹采样步长（米）
const MIN_SIGHT := 1.2          # 视线方向这么近就有东西 = 贴着墙脸拍
const EYE := 1.62               # 眼高（与审计机位同高）
## 主体偏右：主菜单左半边被压暗，把视线往左拧一点，房间主体就落到画面右半边。
const SIDE_SHIFT := 0.26

## 别墅镜头。from/to 是推镜起止点，look 是视线落点（推镜过程中视线不动 = 镜头朝主体压过去）。
## 坐标逐字取自审计机位表，房间包围盒一并记在 note 里便于对照。
const VILLA := [
    {"name": "客厅", "backdrop": true, "from": Vector3(-7.3, 1.62, 4.3), "to": Vector3(-5.5, 1.62, 2.5),
        "look": Vector3(-4.0, 0.85, 1.0), "note": "villa.living [-8,0]x[-3,5]"},
    {"name": "餐厅", "backdrop": true, "from": Vector3(0.7, 1.62, 3.3), "to": Vector3(2.0, 1.62, 1.7),
        "look": Vector3(3.0, 0.85, 0.5), "note": "villa.dining [0,6]x[-3,4]"},
    {"name": "厨房", "from": Vector3(5.2, 1.62, -5.8), "to": Vector3(4.0, 1.62, -5.5),
        "look": Vector3(1.5, 0.9, -4.6), "note": "service.kitchen [0,6]x[-7,-3] 横看整间"},
    {"name": "二层主卧", "from": Vector3(-7.3, 5.02, 1.5), "to": Vector3(-5.5, 5.02, 0.5),
        "look": Vector3(-4.0, 4.25, -0.3), "note": "upper.master [-8,0]x[-2.8,2.2]"},
    {"name": "二层起居", "from": Vector3(5.2, 5.02, -1.6), "to": Vector3(3.9, 5.02, -0.3),
        "look": Vector3(3.0, 4.25, 0.6), "note": "upper.lounge [0,6]x[-2.8,4]"},
    {"name": "书房", "from": Vector3(-7.2, 1.62, -8.6), "to": Vector3(-5.6, 1.62, -8.5),
        "look": Vector3(-5.1, 0.85, -8.5), "note": "west.study [-8,-2.2]x[-11,-6]"},
    {"name": "酒窖", "from": Vector3(-1.4, -1.58, -2.6), "to": Vector3(-1.5, -1.58, -4.8),
        "look": Vector3(-1.5, -2.35, -5.5), "note": "b1.wine [-3,0]x[-9,-2]"},
    {"name": "门廊", "backdrop": true, "from": Vector3(0.7, 1.62, 7.3), "to": Vector3(2.4, 1.62, 6.3),
        "look": Vector3(3.0, 0.85, 6.0), "note": "villa.gallery [0,6]x[4,8]"},
]


## 当前这张图能用的镜头（已体检）。一张都挑不出来就返回空数组，调用方退回外圈环绕。
static func shots(root: Node3D, map_key: String) -> Array:
    var pool: Array = []
    if map_key == "villa_living":
        # 轻量菜单仅装配客餐厅一翼，不能把镜头推到不存在的楼层。
        for shot in VILLA:
            if shot.get("backdrop", false):
                pool.append(shot)
    elif map_key == "villa":
        pool = VILLA.duplicate(true)
    if pool.is_empty():
        pool = generated(root)
    var out: Array = []
    for shot in pool:
        if problem(root, shot) == "":
            out.append(shot)
    return out


## 镜头某一刻的机位与视线落点。t ∈ [0,1] 由调用方做缓入缓出。
static func pose(shot: Dictionary, t: float) -> Array:
    var a: Vector3 = shot["from"]
    var b: Vector3 = shot["to"]
    var p := a.lerp(b, t)
    var look: Vector3 = shot["look"]
    var look2: Vector3 = shot.get("look_to", look)
    var tgt := look.lerp(look2, t)
    var fwd := (tgt - p).normalized()
    var right := fwd.cross(Vector3.UP).normalized()
    tgt -= right * p.distance_to(tgt) * SIDE_SHIFT
    return [p, tgt]


## 这个镜头废在哪；空串 = 能用。
static func problem(root: Node3D, shot: Dictionary) -> String:
    var space := root.get_world_3d().direct_space_state
    var a: Vector3 = shot["from"]
    var b: Vector3 = shot["to"]
    var look: Vector3 = shot["look"]
    var look2: Vector3 = shot.get("look_to", look)
    var length := a.distance_to(b)
    var n := maxi(int(ceil(length / STEP)), 1)
    var ball := SphereShape3D.new()
    ball.radius = BODY_R
    for i in n + 1:
        var t := float(i) / float(n)
        var p := a.lerp(b, t)
        var q := PhysicsShapeQueryParameters3D.new()
        q.shape = ball
        q.collision_mask = SOLID
        q.transform = Transform3D(Basis.IDENTITY, p)
        if not space.intersect_shape(q, 1).is_empty():
            return "occupied@%.2f %s" % [t, str(p)]
        var tgt := look.lerp(look2, t)
        var dir := tgt - p
        var dist := dir.length()
        if dist < 0.5:
            return "look_too_close@%.2f" % t
        var rq := PhysicsRayQueryParameters3D.create(p, p + dir.normalized() * maxf(dist, MIN_SIGHT + 0.1), SOLID)
        var hit := space.intersect_ray(rq)
        if not hit.is_empty() and p.distance_to(hit["position"]) < MIN_SIGHT:
            return "sight_blocked@%.2f %s" % [t, str(hit["position"])]
        var room := room_of(root, p)
        if room == "outside":
            return "outside@%.2f %s" % [t, str(p)]
    return ""


## 机位脚下那一点属于哪间屋（没有房间定义的图一律算 "unknown"，不因为这条丢镜头）。
static func room_of(root: Node3D, p: Vector3) -> String:
    # get_meta 的第二个参数传 null 等于没传：查不到照样刷一条 ERROR（实测进一次菜单 443 条）。
    if not root.has_meta("villa_mission"):
        return "unknown"
    var sample: Variant = root.get_meta("villa_mission")
    var def = (sample as Dictionary).get("definition", null)
    if def == null or not def.has_method("locate"):
        return "unknown"
    var at: Dictionary = def.locate(p - Vector3.UP * EYE)
    var status := String(at.get("status", "outside"))
    if status == "room":
        return String(at.get("room_id", ""))
    return status


## 没有人工镜头的图：从导航网顶点里挑机位。
## 导航顶点必然在可走地面上，所以机位不会落在墙里；能不能拍到东西交给 problem() 判 ——
## 而且是**边挑边判**：随机挑的十条里往往只有三条真的拍得到东西，
## 挑完再统一过滤的话，别人的图进菜单就只剩两三个镜头在循环。
## 固定种子 —— 同一张图每次进菜单都是同一串镜头，不会这次好看下次难看。
static func generated(root: Node3D) -> Array:
    var pts := PackedVector3Array()
    for node in root.find_children("*", "NavigationRegion3D", true, false):
        var region := node as NavigationRegion3D
        if region == null or region.navigation_mesh == null:
            continue
        for v in region.navigation_mesh.get_vertices():
            pts.append(region.global_transform * v)
    if pts.size() < 8:
        return []
    var rng := RandomNumberGenerator.new()
    rng.seed = 20261207
    var out: Array = []
    var tries := 0
    while out.size() < 6 and tries < 600:
        tries += 1
        var p := pts[rng.randi_range(0, pts.size() - 1)] + Vector3.UP * EYE
        var q := pts[rng.randi_range(0, pts.size() - 1)] + Vector3.UP * 0.9
        var flat := Vector2(q.x - p.x, q.z - p.z)
        if flat.length() < 3.0 or flat.length() > 9.0:
            continue
        if absf(q.y - p.y) > 0.8:
            continue
        var push := Vector3(flat.x, 0.0, flat.y).normalized() * 1.6
        var shot := {"name": "自动%d" % out.size(), "from": p, "to": p + push, "look": q}
        if problem(root, shot) != "":
            continue
        out.append(shot)
    return out

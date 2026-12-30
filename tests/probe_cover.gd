extends Node3D
## 一次性探针：把两件事**量出来**，不是验出来。
##
##   A. 四张图每一格掩体点：现场贴着哪件 cover 家具、那件东西相对这点地面有多高（`block_h`）。
##   B. 敌人的视线起点改走 Head 关节之后，站立与跪姿各在什么高度、和写死的 1.55m 差多少。
##
## 【为什么先探针再写断言】
## `cover_survey.gd` 的分档阈值（矮掩体下限 0.70、站姿挡不住 1.35）是按人形尺寸定的。
## 定的数一旦落进四张图实测分布**中间**，表现就是"一半掩体被判成不是掩体"，
## 而这种错写进回归只会绿（断言用同一个阈值算，等于自证）。所以先量分布再定判据 ——
## 同 V5.1 那条「阈值必须落在实测带之外」。
##
## 【为什么探针而不是整轮回归】
## 整轮 3~6 分钟，而此刻 `verify.gd` 在别人手里是红的（17:05 实测 508 项 / 6 失败 / 1 条 SCRIPT ERROR，
## 报错在 `game_manager.gd:258` 读 `GameState.op`，是"行动表"那路正在写的东西）。
## 量尺类产出是数字，一次性场景 40 秒拿到四张图全部结果（照 `probe_anchors` 的用法）。
## 用完即删，不进回归套件；判据搬进 `verify.gd`。
##
## 用法：godot --headless --path . res://tests/probe_cover.tscn

const Missions = preload("res://scripts/world/missions.gd")
const Cover = preload("res://scripts/ai/cover_survey.gd")
const Kit = preload("res://scripts/world/furniture_kit.gd")

var _pass := 0
var _fail := 0
var _maps_done := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
    if ok:
        _pass += 1
        print("  [ok] %s %s" % [label, detail])
    else:
        _fail += 1
        print("  [FAIL] %s %s" % [label, detail])


func _ready() -> void:
    await get_tree().process_frame
    await _eyes()
    for i in Missions.count():
        await _map(i)
    _quit()


# ============================================================
#  B. 视线起点
# ============================================================

func _eyes() -> void:
    print("=== 视线起点：跟着 Head 关节 vs 写死 1.55m ===")
    _floor()
    var e := Enemy.new()
    e.name = "ProbeEnemy"
    add_child(e)
    await get_tree().physics_frame
    await _settle(0.8)
    var rig: HumanoidRig = e.get("_rig")
    if rig == null:
        _check("敌人带上了关节树", false)
        return
    var stand: Vector3 = e.call("_eye_pos")
    var head_joint := rig.point_of("Head")
    var hb := Hitboxes.point_at(e, "head")
    var span: Vector2 = HumanoidRig.head_span_local()
    var old_y := e.global_position.y + 1.55
    print("      站立  _eye_pos y=%.3f｜Head 关节 y=%.3f｜头判定框中心 y=%.3f｜旧写死 y=%.3f"
        % [stand.y, head_joint.y, hb.y, old_y])
    print("      头颅方块在头关节局部的 y 区间＝%.2f~%.2f（`head_span_local`）" % [span.x, span.y])
    print("      与身体的水平偏移 dx=%.3f dz=%.3f（该接近 0：起点不许跑到身体前面去）"
        % [absf(stand.x - e.global_position.x), absf(stand.z - e.global_position.z)])
    _check("站立时新起点接近旧高度（±0.15m）", absf(stand.y - old_y) < 0.15,
        "差 %.3fm" % absf(stand.y - old_y))
    _check("起点水平落在身体轴线上（没被推到脸前 18.5cm）",
        absf(stand.x - e.global_position.x) < 0.05 and absf(stand.z - e.global_position.z) < 0.05)
    # 注意：Hitboxes.point_at 走 rig 时返回的是**关节原点**（hitboxes.gd:58），不是框中心，
    # 所以眼睛比它高一个 EYE_LOCAL_Y 是对的。真正该断的是"眼睛落在那块头颅方块的区间里"。
    var above_joint := stand.y - head_joint.y
    _check("眼睛落在头颅方块区间内（不是浮在脖子下、也不是飘出头顶）",
        above_joint >= span.x - 0.06 and above_joint <= span.y + 0.06,
        "高于头关节 %.3fm，方块区间 %.2f~%.2f" % [above_joint, span.x, span.y])

    # 跪姿要让**状态机自己**去切，不能直接 poke 姿势：
    # `Enemy._sync_pose()` 每帧按 state 把姿势抢回 "relaxed"，手动 set_pose_named 会在下一帧被覆盖。
    # 探针第一次就是这么错的（量到"跪着头不降"），而这条坑对 S2 直接有效 ——
    # 蹲下必须做成叠加层（走 rig 的 update 通道），做成命名姿势就会被 _sync_pose 打回去。
    e.state = Enemy.State.SURRENDER
    await _settle(1.6)
    var kneel: Vector3 = e.call("_eye_pos")
    print("      跪姿(举手态驱动)  _eye_pos y=%.3f｜头关节 y=%.3f｜旧写死仍停在 y=%.3f｜姿势名=%s"
        % [kneel.y, rig.point_of("Head").y, old_y, String(rig.pose_name())])
    _check("跪姿起点真的降下来了（≥0.35m）", stand.y - kneel.y >= 0.35,
        "降了 %.3fm" % (stand.y - kneel.y))
    _check("旧写法跪着仍悬在半空（这就是它错在哪）", old_y - kneel.y > 0.30,
        "悬高 %.3fm" % (old_y - kneel.y))
    remove_child(e)
    e.free()


# ============================================================
#  A. 四张图的掩体高度分布
# ============================================================

func _map(i: int) -> void:
    print("")
    print("=== %s（任务 %d）===" % [Missions.name_of(i), i])
    var b := Missions.builder(i)
    if b == null:
        _check("任务表给出构建器", false, "第 %d 号 load 不出脚本" % i)
        return
    var root := Node3D.new()
    root.name = "Level%d" % i
    add_child(root)
    b.build(root)
    await get_tree().physics_frame
    await get_tree().physics_frame

    var st: Dictionary = Cover.survey(root)
    print("      调查：%d 格掩体点｜usable %d｜A 站着就藏 %d｜B 蹲下藏头 %d｜C 只藏躯干 %d｜矮到不算掩体 %d｜贴不住家具 %d｜cover 家具 %d 件"
        % [st["points"], st["usable"], st["a"], st["b"], st["c"], st["short"], st["orphan"], st["covers"]])

    var holder := root.get_node_or_null("CoverPoints")
    if holder == null:
        _check("CoverPoints holder 在关卡根下", false)
        remove_child(root)
        root.free()
        return
    var hs: Array = []
    var low_list: Array = []
    var short_list: Array = []
    var orphans: Array = []
    var key_count := {}
    var usable_pts: Array = []      # Vector3：真能被选中的格子
    var rejected: Array = []        # {"at":Vector3,"h":float}：贴住了但矮到不算掩体
    for ch in holder.get_children():
        var cp := ch as Node3D
        var h := float(cp.get_meta(Cover.M_BLOCK_H, -99.0))
        var key := String(cp.get_meta(Cover.M_BLOCK_KEY, ""))
        var at: Vector3 = cp.global_position
        hs.append(h)
        if key != "":
            key_count[key] = int(key_count.get(key, 0)) + 1
        if bool(cp.get_meta(Cover.M_USABLE, false)):
            usable_pts.append(at)
        elif key == "":
            orphans.append("%s→无" % str(at))
        elif h < Cover.COVER_MIN:
            short_list.append("%s %s %.2fm（%s）" % [str(at), key, h, Cover.tier(h)])
            rejected.append({"at": at, "h": h, "key": key})
        else:
            low_list.append("%s %s %.2fm（%s）" % [str(at), key, h, Cover.tier(h)])
    if hs.is_empty():
        _check("这张图有掩体点", false)
        remove_child(root)
        root.free()
        await get_tree().process_frame
        return
    hs.sort()
    print("      block_h 分布：min %.2f｜中位 %.2f｜max %.2f（分档线：不算掩体 %.2f／蹲着藏头 %.2f／站着就藏 %.2f）"
        % [hs.front(), hs[int(hs.size() / 2)], hs.back(),
            Cover.COVER_MIN, Cover.HIDE_CROUCH_H, Cover.HIDE_STAND_H])
    var top_keys: Array = []
    for k in key_count.keys():
        top_keys.append("%s×%d" % [k, key_count[k]])
    print("      贴到的家具：%s" % ", ".join(top_keys))
    if not low_list.is_empty():
        print("      可用格子（按档位）：%s" % "; ".join(low_list.slice(0, 8)))
    if not short_list.is_empty():
        print("      矮到不算掩体（%d）：%s" % [short_list.size(), "; ".join(short_list.slice(0, 6))])
    if not orphans.is_empty():
        print("      同层贴不住 cover 家具（%d）：%s" % [orphans.size(), "; ".join(orphans.slice(0, 6))])

    _check("%s：每格都被调查过（写了 block_h）" % Missions.name_of(i), not hs.has(-99.0),
        "%d 格" % hs.size())
    _check("%s：usable 判据自洽（usable = A + B + C 三档）" % Missions.name_of(i),
        int(st["usable"]) == int(st["a"]) + int(st["b"]) + int(st["c"]),
        "usable %d vs %d+%d+%d" % [int(st["usable"]), int(st["a"]), int(st["b"]), int(st["c"])])
    _check("%s：这张图不是空转（点数与 cover 家具数都够）" % Missions.name_of(i),
        int(st["points"]) >= 10 and int(st["covers"]) >= 10,
        "%d 格 / %d 件" % [int(st["points"]), int(st["covers"])])
    _check("%s：贴不住家具的格子数为 0（与回归那条零豁免同一件事）" % Missions.name_of(i),
        int(st["orphan"]) == 0, String(st["worst"]))

    # 【两种收集口径各数一遍】运行时是**子树扫**（不认容器名），回归只认 NavRegion/Furniture
    # 与 NavRegion/Props。两个数不等 = 场上有 cover 家具长在审计容器外面，
    # 那回归那条"逐格贴合"量的就不是敌人真正能蹲的那批东西。
    var in_containers := 0
    var container_ids := {}
    for cname in ["Furniture", "Props"]:
        var cont := root.get_node_or_null(NodePath("NavRegion/" + cname))
        if cont == null:
            continue
        for sub in (cont as Node).get_children():
            var k2 := String((sub as Node).get_meta("kit", ""))
            if k2 == "" or not Kit.has(k2):
                continue
            if Kit.is_cover(Kit.spec(k2)) and sub is StaticBody3D:
                in_containers += 1
                container_ids[int((sub as Node).get_instance_id())] = true
    print("      cover 家具两种口径：子树扫 %d 件｜审计容器内 %d 件" % [st["covers"], in_containers])
    var extras: Array = []
    for c_all in Cover.cover_furniture(root):
        var cid := int((c_all["n"] as Node).get_instance_id())
        if not container_ids.has(cid):
            extras.append("%s @%s" % [String(c_all["key"]), str((c_all["n"] as Node3D).global_position)])
    if not extras.is_empty():
        print("      长在审计容器外的 cover 家具（%d 件）：%s" % [extras.size(), "; ".join(extras)])
    _check("%s：两种口径数一致（没有长在审计容器外的 cover 家具）" % Missions.name_of(i),
        int(st["covers"]) == in_containers, "子树 %d vs 容器 %d" % [int(st["covers"]), in_containers])

    # 逐层各数一遍可用格。商场那层全被拒时"整图还有 24 格可用"这种总数会把它盖住 ——
    # 掩体是按层打仗的东西，总数不是事实。
    var floors := {}
    for u in usable_pts:
        var fy := str(roundf((u as Vector3).y * 10.0) / 10.0)
        floors[fy] = int(floors.get(fy, 0)) + 1
    var all_ys: Array = []
    for cp2 in holder.get_children():
        all_ys.append(str(roundf(((cp2 as Node3D).global_position.y) * 10.0) / 10.0))
    var floor_labels: Array = []
    for fy2 in all_ys:
        if not floor_labels.has(fy2):
            floor_labels.append(fy2)
    floor_labels.sort()
    var per_floor: Array = []
    for fl in floor_labels:
        per_floor.append("地面%s：可用 %d 格" % [fl, int(floors.get(fl, 0))])
    print("      分层可用数：%s" % ", ".join(per_floor))

    # 【家具是不是半埋在地板里】`_kit_at` 的坐标是**中心**（level_builder.gd:775 注释写明），
    # 所以规格高度 0.85 的货垛如果哪一行把 y 写成 0.0，它就有 0.425m 沉在板面以下。
    # 回归的贴账只问"这格旁边有没有 cover 家具"，从来没问过"那件家具露出地面多少"——
    # 于是半埋的家具照样算掩体，而它的顶面其实只到人的膝盖。
    var furn := {}
    for c_all2 in Cover.cover_furniture(root):
        furn[int((c_all2["n"] as Node).get_instance_id())] = c_all2
    var sunken := {}
    for cp3 in holder.get_children():
        var bid := int((cp3 as Node3D).get_meta(Cover.M_BLOCKER, 0))
        if bid == 0 or not furn.has(bid):
            continue
        var blk: Dictionary = furn[bid]
        var at3: Vector3 = (cp3 as Node3D).global_position
        if float(blk["bot"]) < at3.y - 0.05:
            sunken[bid] = "%s@%s 底边 %.2f（沉进板面 %.2fm，露出只有 %.2fm）" % [String(blk["key"]),
                str(blk["p"]), float(blk["bot"]), at3.y - float(blk["bot"]),
                float(blk["top"]) - at3.y]
    if not sunken.is_empty():
        var sun_list: Array = []
        for sv in sunken.values():
            sun_list.append(String(sv))
        print("      半埋在板面以下的 cover 家具（%d 件）：%s" % [sunken.size(), "; ".join(sun_list)])
    _check("%s：没有半埋在地板里的 cover 家具" % Missions.name_of(i), sunken.size() == 0,
        "%d 件" % sunken.size())

    # 【拒掉矮东西之后，交火区还剩没有掩体】拿 `_find_cover()` 自己的 9m 搜索半径当尺：
    # 被拒的格子若在同层 8m 内还有可用格，站附近的人照样找得到掩体；超出就是留了空洞。
    # 必须带同层判据 —— 别墅三层，水平距离单独不构成事实（V4.9 那条"脚下 2.2m 的工作台"）。
    var worst_d := 0.0
    var worst_label := ""
    for r in rejected:
        var rpt: Vector3 = r["at"]
        var nd := 1e9
        for u in usable_pts:
            var up: Vector3 = u
            if absf(up.y - rpt.y) > Cover.COVER_FLOOR:
                continue
            nd = minf(nd, Vector2(up.x - rpt.x, up.z - rpt.z).length())
        if nd > worst_d:
            worst_d = nd
            worst_label = "%s（%.2fm 的 %s）同层最近的可用格在 %.1fm 外" % [str(rpt), float(r["h"]), String(r["key"]), nd]
    print("      被拒 %d 格里最孤的一处：%s" % [rejected.size(), worst_label])
    _check("%s：拒掉矮掩体之后没留出超过 9m 搜索半径的空洞" % Missions.name_of(i),
        worst_d <= 9.0, "最孤 %.1fm" % worst_d)

    # 幂等：同一局再查一次必须直接返回"已查过"，且不许改任何一格的读数
    var first := holder.get_children()[0] as Node3D
    var before := float(first.get_meta(Cover.M_BLOCK_H, -1.0))
    var again: Dictionary = Cover.survey(root)
    var after := float(first.get_meta(Cover.M_BLOCK_H, -1.0))
    _check("%s：调查幂等（第二次直接返回、不重洗读数）" % Missions.name_of(i),
        int(again["reruns"]) == 1 and is_equal_approx(before, after),
        "reruns %d｜%.2f → %.2f" % [int(again["reruns"]), before, after])

    # 这张图真的走完了整段检查（放在最后一条之后）
    _maps_done += 1
    remove_child(root)
    root.free()
    await get_tree().process_frame


func _floor() -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    var cs := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(40, 1, 40)
    cs.shape = box
    cs.position.y = -0.5
    body.add_child(cs)
    add_child(body)


func _settle(seconds: float) -> void:
    for i in int(seconds * 60.0):
        await get_tree().physics_frame


func _quit() -> void:
    # 样本数守卫。这一轮就踩过：survey() 里一个运行期报错中断了每张图的检查，
    # 末行照样打 PASS 5 / FAIL 0 —— 绿灯只证明了"循环没崩"，什么都没量到。
    # 凡遍历账，必须有一条"该跑到的都跑到了"。
    _check("四张图全部量完（中途报错会跳过整段检查而末行照样绿）",
        _maps_done == Missions.count(), "%d/%d 张" % [_maps_done, Missions.count()])
    print("")
    print("=========================================")
    print("PASS %d   FAIL %d" % [_pass, _fail])
    print("=========================================")
    get_tree().quit(0 if _fail == 0 else 1)

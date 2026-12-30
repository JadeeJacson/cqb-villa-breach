extends Node3D
## 一次性探针（V5.4 新枪片 2）：三把新枪进关卡之前，先把**结构账**扫一遍。
## 问的四件事：
##   ① 视图模型几何站不站得住（枪口节点贴不贴在枪管末端、镜筒是不是唯一的空心圆柱、
##      有没有实心件压在视轴上、网格有没有漏出视图模型渲染层）
##   ② 机瞄姿态反推（`ads_pose()`）是不是真把瞄具送回了视轴
##   ③ 穿透阶梯落进 `MATERIAL_PEN` 的哪一格——"VK-9 连门板都穿不过"这句话有没有兑现
##   ④ 声半径 / 弹匣账 / 期望伤害，运行时读到的数与我以为的是不是同一份
## 用法：godot --headless --path . res://tests/probe_guns.tscn
## 用完即删（判据搬进回归之后不留它）。它只打数，不判绿——数值对不对由制作人拍。

const W = preload("res://scripts/weapons/weapon.gd")
const WD = preload("res://scripts/weapons/weapon_data.gd")
const VMR = preload("res://scripts/weapons/viewmodel_rig.gd")
const GK = preload("res://scripts/weapons/gun_kit.gd")

## 躯干水平半宽（`Hitboxes.TORSO 0.46 × 0.62`）：散布换算成"这发打不打得中人"靠它
const TORSO_HALF := 0.23
const HP_STD := 100.0             # 标准档嫌犯血量
const WALK := 3.6
const SPRINT := 5.6


func _ready() -> void:
    print("=== V5.4 新枪结构账 ===")
    _contract_check()
    for e in WD.CATALOG:
        _one(String((e as Dictionary)["id"]))
    _penetration_table()
    _loudness_table()
    _pattern_table()
    _accessory_geometry()
    print("\n[提醒] IR-40 的 less_lethal 现在只是数据，运行期还没有执行者（片 4 接 enemy.gd）。")
    get_tree().quit(0)


## 配件几何（片 B1）：抑制器以前只是一句文案。这里量三件事——
## ① 装上了到底多出一个件没有；② 枪口锚点跟着前移了多少；
## ③ 前移之后枪口还贴不贴得住"看得见的那截前端"（回归阈值 0.03m，火光不能在抑制器肚子里炸）。
## 判据要能证伪：不给装抑制器的那几把必须**一个件都不多**，否则等于硬塞。
func _accessory_geometry() -> void:
    print("\n[配件几何] 抑制器装上之后（sup_avail=false 的枪必须装不上、也不多出一个件）")
    for e in WD.CATALOG:
        var bare: Resource = WD.make(String((e as Dictionary)["id"]))
        var w0: Node3D = W.new()
        add_child(w0)
        w0.data = bare
        w0.call("_build_model")
        var n0 := _part_count(w0)
        var mz0: float = (w0.get("_muzzle") as Node3D).position.z

        var sup: Resource = WD.make(String((e as Dictionary)["id"]))
        WeaponData.apply_loadout(sup, true, WeaponData.OPTIC_DOT)
        var w1: Node3D = W.new()
        add_child(w1)
        w1.data = sup
        w1.call("_build_model")
        var n1 := _part_count(w1)
        var mz1: float = (w1.get("_muzzle") as Node3D).position.z
        var front := _front_z(w1)
        w0.queue_free()
        w1.queue_free()

        var verdict := "没给装抑制器 → 件数不变（%d）" % n1
        if bool(sup.suppressed):
            verdict = "件数 %d→%d · 枪口前移 %.3fm · 抑制器前端离枪口 %.4fm（阈值 0.03）" % [
                n0, n1, mz0 - mz1, absf(mz1 - front)]
        print("  %-14s %s" % [String(bare.display_name), verdict])


## 契约：加了枪表之后，默认那三把一个数都不能变
func _contract_check() -> void:
    print("\n[契约] 默认三把（制作人两轮实机验过的那版）")
    var expect := {
        "ar15": [27.0, 780.0, 34.0, 30, 90, 55.0, 0.72],
        "m870": [13.0, 68.0, 6.0, 6, 24, 62.0, 0.72],
        "p17": [34.0, 420.0, 16.0, 17, 68, 60.0, 0.72],
    }
    for id in expect:
        var d: Resource = WD.make(String(id))
        var got: Array = [float(d.damage), float(d.rpm), float(d.penetration), int(d.mag_size),
                          int(d.reserve), float(d.ads_fov), float(d.ads_speed_factor)]
        var want: Array = expect[id]
        var diff := ""
        for i in got.size():
            if not is_equal_approx(float(got[i]), float(want[i])):
                diff += " 第%d项 %s≠%s" % [i + 1, got[i], want[i]]
        if diff == "":
            diff = " OK"
        print("  %s%s" % [String(d.display_name), diff])


func _one(id: String) -> void:
    var d: Resource = WD.make(id)
    var w: Node3D = W.new()
    add_child(w)
    w.data = d
    w.call("_build_model")            # 不带 Player/相机：这一轮只问几何
    w.call("_build_mags", d)

    var model: Node3D = w.get("_model")
    var sight: Node3D = w.get("_sight")
    var muzzle: Node3D = w.get("_muzzle")
    var port: Node3D = w.get("_port")

    var front := 0.0
    var blockers := 0
    var hollow := 0
    var solid_cyl := 0
    var stray := 0
    var mesh_n := 0
    for m in model.get_children():
        if not (m is MeshInstance3D):
            continue
        mesh_n += 1
        if (m as MeshInstance3D).layers != VMR.VM_LAYER:
            stray += 1
        var mesh := (m as MeshInstance3D).mesh
        if mesh is CylinderMesh:
            var cyl := mesh as CylinderMesh
            if not cyl.cap_top and not cyl.cap_bottom and cyl.height > 0.04:
                hollow += 1
            else:
                solid_cyl += 1
        elif mesh is BoxMesh:
            var box := mesh as BoxMesh
            var lo: Vector3 = (m as Node3D).position
            front = minf(front, lo.z - box.size.z * 0.5)
            # 比瞄具更靠前、又几乎同轴同高的实心块 = 开镜时糊住屏幕中心的东西
            if lo.z < sight.position.z - 0.01 and absf(lo.x - sight.position.x) < 0.02 \
                    and absf(lo.y - sight.position.y) < 0.02:
                blockers += 1

    # ads_pose 的反推恒等式：x/y 必须恰好抵掉瞄具的局部偏移，否则红点不在屏幕正中
    var ads: Vector3 = w.call("ads_pose")
    var cancel := maxf(absf(ads.x + sight.position.x), absf(ads.y + sight.position.y))

    print("\n[%s] %s  slot=%d  model=%s" % [id, String(d.display_name), int(d.slot), String(d.model_kind)])
    print("  网格 %d（空心镜筒 %d / 实心圆柱 %d）· 漏出视图模型层 %d · 压视轴的实心件 %d"
            % [mesh_n, hollow, solid_cyl, stray, blockers])
    print("  枪管最前端 z=%.3f · 枪口节点 z=%.3f · 偏差 %.3fm（<0.03 才叫「火光贴在枪口」）"
            % [front, muzzle.position.z, absf(muzzle.position.z - front)])
    print("  瞄具局部 %s → ads_pose %s → 与瞄具偏移的抵偿残差 %.5f · z 用 %.2f"
            % [sight.position, ads, cancel, float(d.ads_pos.z)])
    var big := "是" if GK.big_casing(String(d.model_kind)) else "否"
    print("  抛壳口 %s · 甩大壳=%s · sound_key=%s（loudness %.2f）· less_lethal=%s"
            % [port.position, big, String(d.sound_key), float(d.loudness), bool(d.less_lethal)])
    var sup := "可装" if bool(d.sup_avail) else "不给装"
    var spd := float(d.ads_speed_factor)
    print("  换弹 %.2fs（抑制器%s）· 机瞄 FOV %.0f · ADS 机动 %.2f → 走 %.2f / 跑 %.2f m/s"
            % [d.reload_time, sup, d.ads_fov, spd, WALK * spd, SPRINT * spd])

    var mags: Array = w.get("mags")
    var sum := int(d.mag_size)
    for m in mags:
        sum += int(m)
    print("  弹匣账：上膛 %d ＋ 池内 %d 匣 %s ＝ %d 发 · 规格应为 匣%d ＋ 备弹%d ＝ %d 发 · %s"
            % [int(d.mag_size), mags.size(), mags, sum, int(d.mag_size), int(d.reserve),
               int(d.mag_size) + int(d.reserve),
               "守恒" if sum == int(d.mag_size) + int(d.reserve) else "对不上"])
    var q := _sound_bank_check(d)
    var bank := ""
    if not bool(q[2]):
        bank = "　← 库里没这条！"
    print("  音效库：近版=%s · 远版（≥16m 用的闷版）=%s%s" % [q[0], q[1], bank])

    w.queue_free()


## 直接问 AudioManager 要那条流，验证 `_put_shot` 真的把新枪的两版都合成进去了
func _sound_bank_check(d: Resource) -> Array:
    var key := String(d.sound_key)
    var near_ok := AudioManager.has_key(key)
    var far_ok := AudioManager.has_key(key + "_far")
    return [near_ok, far_ok, near_ok and far_ok]


## 视图模型上有多少个可见件（不含三个锚点节点）
func _part_count(w: Node3D) -> int:
    var n := 0
    for m in (w.get("_model") as Node3D).get_children():
        if m is MeshInstance3D:
            n += 1
    return n


## 「看得见的最前端」：所有方盒子件里 z 最小的那个面。装了抑制器之后它就该是抑制器口。
func _front_z(w: Node3D) -> float:
    var front := 0.0
    for m in (w.get("_model") as Node3D).get_children():
        if not (m is MeshInstance3D):
            continue
        var mesh := (m as MeshInstance3D).mesh
        if mesh is BoxMesh:
            var lo: Vector3 = (m as Node3D).position
            front = minf(front, lo.z - (mesh as BoxMesh).size.z * 0.5)
    return front


func _penetration_table() -> void:
    print("\n[穿透阶梯] 用运行时那份 MATERIAL_PEN 问，不在探针里另抄一张表")
    var mats: Array[String] = ["glass", "wood_door", "wood", "drywall"]
    var head := "  需要 →"
    for m in mats:
        head += "%8.0f" % float(W.MATERIAL_PEN.get(m, 999.0))
    head += "   砖/混凝土=拦死"
    print(head)
    for e in WD.CATALOG:
        var d: Resource = WD.make(String((e as Dictionary)["id"]))
        var row := "  %-14s%4.0f" % [String(d.display_name), float(d.penetration)]
        for m in mats:
            var need := float(W.MATERIAL_PEN.get(m, 999.0))
            var mark := "—"
            if float(d.penetration) >= need:
                mark = "✓"
            row += "%8s" % mark
        print(row)


func _loudness_table() -> void:
    print("\n[声半径] SoundBus 现算（AI 主动过来查的门限 18m）")
    var g := SoundBus.radius_of(SoundBus.GUNSHOT)
    var s := SoundBus.radius_of(SoundBus.GUNSHOT_SUPPRESSED)
    var rows: Array = []
    for e in WD.CATALOG:
        var d: Resource = WD.make(String((e as Dictionary)["id"]))
        var bare: float = g * float(d.loudness)
        var supp: float = -1.0
        if bool(d.sup_avail):
            supp = s * float(d.loudness)
        rows.append([String(d.display_name), bare, supp])
    rows.sort_custom(func(a, b) -> bool: return float(a[1]) > float(b[1]))
    for r in rows:
        var tail := "不给装抑制器"
        if float(r[2]) >= 0.0:
            tail = "抑制后 %.1fm" % float(r[2])
        print("  %-14s 裸 %.1fm ／ %s" % [r[0], float(r[1]), tail])


## 弹丸在躯干上的期望覆盖：θ = 散布角，目标半张角 = atan(躯干半宽 / 距离)，
## 锥内均匀 → 命中比例 = min(1, 目标半张角 / θ)
func _pattern_table() -> void:
    print("\n[腰射弹丸期望伤害] 躯干半宽 %.2fm · 标准档 100 血" % TORSO_HALF)
    for e in WD.CATALOG:
        var d: Resource = WD.make(String((e as Dictionary)["id"]))
        var line := "  %-14s" % String(d.display_name)
        for dist in [2.0, 3.0, 5.0, 8.0, 15.0]:
            var theta := rad_to_deg(atan2(TORSO_HALF, float(dist)))
            var frac := minf(1.0, theta / maxf(float(d.spread_hip_deg), 0.01))
            var per_shot := frac * float(d.pellets) * float(d.damage)
            line += " %2dm:%3.0f" % [int(dist), per_shot]
        var need_shots := int(ceilf(HP_STD / maxf(float(d.damage) * float(d.pellets), 0.01)))
        var interval := 60.0 / float(d.rpm)
        print(line)
        print("      理想全中 %d 发/人（全弹丸命中上限 %d 伤）· 两发间隔 %.3fs → 躯干 TTK ≈ %.2fs"
                % [need_shots, int(round(float(d.damage) * float(d.pellets))), interval,
                   float(need_shots - 1) * interval])

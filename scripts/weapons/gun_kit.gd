extends RefCounted
## 枪械零件表（片 A）：视图模型上的每一个零件都在这里登记，一把枪只剩
## 「零件名 + 局部挂点」——与 V4.9 的 `furniture_kit.gd` 同一个做法。
##
## 为什么要这张表：以前 `_build_model()` 是"每把枪各写六行 `_box()`"，加一把枪要同时动
## 一段 match 分支 + 三张会腐烂的表（`PORT_POS` / `SIGHT_POS` / `muzzle_z`），
## 而这三张表里的数必须和几何手工对齐（枪口节点要贴在看得见的那截枪管末端，
## 差 3cm 玩家就觉得火光是贴上去的）。登记到一张表之后，锚点与零件的对应关系至少集中在一处可查。
##
## 不注册 `class_name`：headless 跑回归时全局类表可能没更新，引用方一律 `preload`（同 missions.gd）。

# ============================================================
#  材质：三样就够，全部走 Effects.mat 的缓存（同一组参数拿到的是同一个材质对象）
# ============================================================

const MATS := {
    "steel":   {"color": Color(0.16, 0.16, 0.18), "emission": Color.BLACK, "rough": 0.45, "metal": 0.6},
    "polymer": {"color": Color(0.1, 0.1, 0.11), "emission": Color.BLACK, "rough": 0.5, "metal": 0.5},
    "wood":    {"color": Color(0.35, 0.22, 0.12), "emission": Color.BLACK, "rough": 0.8, "metal": 0.0},
    # 镜筒壳：走 Effects.mat 的缓存（与零件同一套取材质路径）
    "optic_shell": {"color": Color(0.13, 0.13, 0.15), "emission": Color.BLACK, "rough": 0.5, "metal": 0.55},
}

# ============================================================
#  瞄具（片 B 收尾）：红点与三倍镜以前是 `weapon.gd` 里写死的三段尺寸，
#  换 GLB 时它换不掉，"另做新瞄具"（制作人的口径）也无从登记。
#  现在一个瞄具就是一行表：筒半径/长度、前后挡环、镜片倍率与镀膜透明度。
#  `hollow` 那条回归判据数的是「两端开口 + 高度 > 0.04 的圆柱」——
#  所以只有主镜筒用 `tube`，两个挡环虽然也是 tube，高度 0.007 进不了那个账。
# ============================================================

const OPTICS := {
    "dot":   {"tube_r": 0.019, "tube_len": 0.055, "back_off": 0.02, "ring_r_add": 0.005,
              "ring_len": 0.007, "lens_mul": 1.7, "alpha": 0.14},
    "scope": {"tube_r": 0.024, "tube_len": 0.12, "back_off": 0.02, "ring_r_add": 0.005,
              "ring_len": 0.007, "lens_mul": 1.7, "alpha": 0.22},
}

# ============================================================
#  零件登记。`shape` 目前只有两种：box（白膜主力）与 drum（实心圆柱，弹巢）。
#  要加新形状就加一条分支并在这里登记——外部 GLB 件（片 C）会是第三种 shape。
# ============================================================

const PARTS := {
    # 机匣：所有枪共用的一截主身（六把枪的"手持感"靠它统一）
    "receiver":      {"shape": "box", "size": Vector3(0.05, 0.07, 0.34), "mat": "steel"},

    # --- 手枪 P-17 ---
    "slide_p17":     {"shape": "box", "size": Vector3(0.04, 0.05, 0.16), "mat": "polymer"},
    "grip_p17":      {"shape": "box", "size": Vector3(0.036, 0.1, 0.05), "mat": "steel"},

    # --- 步枪 AR-15 ---
    "handguard_ar":  {"shape": "box", "size": Vector3(0.05, 0.055, 0.2), "mat": "steel"},
    "grip_ar":       {"shape": "box", "size": Vector3(0.038, 0.12, 0.06), "mat": "polymer"},
    "mag_ar":        {"shape": "box", "size": Vector3(0.035, 0.13, 0.05), "mat": "polymer", "rot_x_deg": -14.0},
    "stock_ar":      {"shape": "box", "size": Vector3(0.045, 0.08, 0.14), "mat": "steel"},

    # --- 泵动霰弹 M870 ---
    "barrel_m870":   {"shape": "box", "size": Vector3(0.045, 0.05, 0.4), "mat": "steel"},
    "pump_m870":     {"shape": "box", "size": Vector3(0.05, 0.06, 0.18), "mat": "wood"},
    "stock_m870":    {"shape": "box", "size": Vector3(0.045, 0.09, 0.16), "mat": "wood"},

    # --- 冲锋枪 VK-9 ---
    "handguard_vk9": {"shape": "box", "size": Vector3(0.042, 0.045, 0.16), "mat": "steel"},
    "barrel_vk9":    {"shape": "box", "size": Vector3(0.024, 0.024, 0.08), "mat": "polymer"},
    "mag_vk9":       {"shape": "box", "size": Vector3(0.03, 0.14, 0.05), "mat": "polymer"},
    "grip_vk9":      {"shape": "box", "size": Vector3(0.036, 0.095, 0.05), "mat": "polymer"},
    "brace_vk9":     {"shape": "box", "size": Vector3(0.038, 0.06, 0.12), "mat": "steel"},

    # --- 短管双管 M490 ---
    "hinge_m490":    {"shape": "box", "size": Vector3(0.048, 0.05, 0.06), "mat": "polymer"},
    "forewood_m490": {"shape": "box", "size": Vector3(0.05, 0.045, 0.1), "mat": "wood"},
    "tube_m490_l":   {"shape": "box", "size": Vector3(0.024, 0.024, 0.18), "mat": "steel"},
    "tube_m490_r":   {"shape": "box", "size": Vector3(0.024, 0.024, 0.18), "mat": "steel"},
    "grip_m490":     {"shape": "box", "size": Vector3(0.038, 0.09, 0.05), "mat": "wood"},

    # --- 40mm 发射器 IR-40 ---
    "drum_ir40":     {"shape": "drum", "radius": 0.032, "len": 0.075, "mat": "polymer"},
    "barrel_ir40":   {"shape": "box", "size": Vector3(0.034, 0.034, 0.14), "mat": "steel"},
    "muzzle_ir40":   {"shape": "box", "size": Vector3(0.04, 0.04, 0.03), "mat": "polymer"},
    "grip_ir40":     {"shape": "box", "size": Vector3(0.038, 0.11, 0.055), "mat": "polymer"},
    "brace_ir40":    {"shape": "box", "size": Vector3(0.036, 0.05, 0.14), "mat": "wood"},

    # --- 配件：装了才出现（片 B1）---
    # 抑制器以前只是一句文案：`apply_loadout` 改了散布与换弹时间、HUD 打上 ·SUP，
    # 屏幕上一点动静没有。"枪管变长所以腰射更飘"这句既有取舍，从此在画面上也成立。
    # 六把枪里只有 AR / P-17 / VK-9 装得上（`sup_avail`），两把霰弹与发射器不给装——
    # 所以这里只有一支通用尺寸就够，不必按口径分三支。
    "suppressor":    {"shape": "box", "size": Vector3(0.032, 0.032, 0.14), "mat": "steel"},
    "flash_mount":   {"shape": "box", "size": Vector3(0.026, 0.03, 0.075), "mat": "polymer"},
}

## 抑制器长度（米）：件挂在枪口螺纹上、往前伸，锚点跟着一起前移
const SUPPRESSOR_LEN := 0.14

# ============================================================
#  组装：model_kind → [[零件名, 相对 _model 的局部位置], ...]
#  比的是多重集（回归与快照都不看顺序），但可读性上按"从机匣往前/往后"排
#  注：「shotgun」行（BUILDS 与 ANCHORS）生产不可达——两把 M870 在 weapon.gd
#  按 id 分流到专属模型类，根本不经 GunKit 组装；此行只供实验室/表自审使用，
#  不要照它估 M870 的在产形态（2026-11-03 P4-2 S2 记账）。
# ============================================================

const BUILDS := {
    "pistol": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["slide_p17", Vector3(0, 0.015, -0.24)],
        ["grip_p17", Vector3(0, -0.075, -0.02)],
    ],
    "rifle": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["handguard_ar", Vector3(0, -0.01, -0.36)],
        ["grip_ar", Vector3(0, -0.1, -0.22)],
        ["mag_ar", Vector3(0, -0.1, 0.02)],
        ["stock_ar", Vector3(0, -0.01, 0.1)],
    ],
    "shotgun": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["barrel_m870", Vector3(0, 0.01, -0.32)],
        ["pump_m870", Vector3(0, -0.015, -0.28)],
        ["stock_m870", Vector3(0, -0.02, 0.08)],
    ],
    "smg": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["handguard_vk9", Vector3(0, -0.005, -0.36)],
        ["barrel_vk9", Vector3(0, 0.0, -0.48)],
        ["mag_vk9", Vector3(0, -0.105, -0.2)],
        ["grip_vk9", Vector3(0, -0.085, -0.02)],
        ["brace_vk9", Vector3(0, -0.015, 0.1)],
    ],
    "sawed": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["hinge_m490", Vector3(0, -0.005, -0.3)],
        ["forewood_m490", Vector3(0, -0.012, -0.34)],
        ["tube_m490_l", Vector3(-0.014, 0.012, -0.42)],
        ["tube_m490_r", Vector3(0.014, 0.012, -0.42)],
        ["grip_m490", Vector3(0, -0.085, -0.02)],
    ],
    "launcher": [
        ["receiver", Vector3(0, 0, -0.12)],
        ["drum_ir40", Vector3(0, -0.012, -0.2)],
        ["barrel_ir40", Vector3(0, 0.0, -0.32)],
        ["muzzle_ir40", Vector3(0, 0.0, -0.4)],
        ["grip_ir40", Vector3(0, -0.09, -0.02)],
        ["brace_ir40", Vector3(0, -0.03, 0.08)],
    ],
}

# ============================================================
#  锚点：枪口 / 瞄具基座 / 抛壳口——视图模型上三个"不是外观"的节点。
#  muzzle 的 y 恒为 0.01（白膜件挂在枪身中轴上方一点，火光要落在看得见的管口上）。
# ============================================================

const ANCHORS := {
    "pistol":   {"muzzle": Vector3(0, 0.01, -0.33), "sight": Vector3(0, 0.045, -0.1),
                 "port": Vector3(0.028, 0.045, -0.11)},
    "rifle":    {"muzzle": Vector3(0, 0.01, -0.47), "sight": Vector3(0, 0.052, 0.02),
                 "port": Vector3(0.03, 0.04, -0.18)},
    "shotgun":  {"muzzle": Vector3(0, 0.01, -0.53), "sight": Vector3(0, 0.05, -0.5),
                 "port": Vector3(0.03, 0.0, -0.26)},
    "smg":      {"muzzle": Vector3(0, 0.01, -0.53), "sight": Vector3(0, 0.062, -0.16),
                 "port": Vector3(0.03, 0.03, -0.22)},
    "sawed":    {"muzzle": Vector3(0, 0.01, -0.52), "sight": Vector3(0, 0.055, -0.14),
                 "port": Vector3(0.03, 0.005, -0.26)},
    "launcher": {"muzzle": Vector3(0, 0.01, -0.42), "sight": Vector3(0, 0.062, -0.13),
                 "port": Vector3(0.04, -0.01, -0.17)},
}

## 甩大壳的枪型（12 号弹与 40mm 弹是"一根管子"而不是一枚黄铜壳）
const BIG_CASING := ["shotgun", "sawed", "launcher"]


static func anchor(kind: String, which: String) -> Vector3:
    var a: Dictionary = ANCHORS.get(kind, {})
    if not a.has(which):
        # 表里缺一个锚点等于运行时枪口/瞄具/抛壳口全叠在原点 —— 直接喊出来，别悄悄给个零向量
        push_warning("GunKit: 枪型 '%s' 缺锚点 '%s'" % [kind, which])
        return Vector3.ZERO
    return a[which] as Vector3


## 枪口锚点：装了抑制器就必须跟着前移到抑制器口。
## 火光留在抑制器肚子里，玩家会看见"抑制器后面在炸"——那比没有抑制器更假。
static func muzzle_anchor(kind: String, suppressed: bool) -> Vector3:
    var a := anchor(kind, "muzzle")
    if suppressed:
        a.z -= SUPPRESSOR_LEN
    return a


static func big_casing(kind: String) -> bool:
    return BIG_CASING.has(kind)


static func material_for(key: String) -> StandardMaterial3D:
    var m: Dictionary = MATS[key]
    return Effects.mat(m["color"] as Color, m["emission"] as Color,
                       float(m["rough"]), float(m["metal"]))


static func build(kind: String, model: Node3D) -> void:
    for row in BUILDS.get(kind, []):
        var name := String((row as Array)[0])
        var at: Vector3 = (row as Array)[1] as Vector3
        var spec: Dictionary = PARTS.get(name, {})
        if spec.is_empty():
            push_warning("GunKit: 零件 '%s' 没登记（枪型 %s）" % [name, kind])
            continue
        var node := attach(spec, at, model, name)
        # 前倾弹匣那类固定倾角：沿用改造前的构造路径（先 deg_to_rad 再写 rotation.x），
        # 不是直接写 rotation_degrees —— 反算出来的浮点尾数会让「几何一字未变」的比对报出假改动。
        if node != null and spec.has("rot_x_deg"):
            node.rotation.x = deg_to_rad(float(spec["rot_x_deg"]))


## 挂一个零件。两种来源走同一条出口：
## · 没写 `path` → 用表里的形状现场拼（白膜，永远可用）；
## · 写了 `path` → 载入外部模型（片 C 的 GLB 件）。**载入失败就退回 `fallback` 那个程序化件**，
##   并且把原因喊出来。这条退路是故意的：素材没到位、忘跑 `--import`、别人刚 clone 下来
##   清了缓存——这些情况下游戏必须照常跑得动，回归照常绿，而不是"看不见枪"。
static func attach(spec: Dictionary, at: Vector3, model: Node3D, label := "") -> Node3D:
    var path := String(spec.get("path", ""))
    if path == "":
        var node := _part(spec, material_for(String(spec["mat"])))
        model.add_child(node)
        node.position = at
        if label != "":
            node.name = label
        return node
    var why := ""
    if not ResourceLoader.exists(path):
        why = "不存在或未导入（跑一次 --headless --import）"
    else:
        var res := load(path)
        if res is PackedScene:
            var inst := (res as PackedScene).instantiate()
            model.add_child(inst)
            inst.position = at
            var walked := adopt(inst)
            if walked == 0:
                # 「load 成功」不等于「有东西可画」：空场景照样返回 PackedScene，
                # 不数一下网格就退回程序化件，否则玩家看到的是一把缺了件的枪
                push_warning("GunKit: 外部件 '%s' 里一个网格都没有 → 退回程序化件" % path)
                inst.free()
                return _fallback(spec, at, model, label)
            if label != "":
                # 素材包自带的根名（`Object#1234` 或作者随手起的）不能指望它可点名——
                # 覆盖成表里的 key，快照与回归才按「件」说话，而不是按节点序号说话
                inst.name = label
            return inst
        why = "载入回来不是 PackedScene"
    push_warning("GunKit: 外部件 '%s' %s → 退回程序化件" % [path, why])
    return _fallback(spec, at, model, label)


static func _fallback(spec: Dictionary, at: Vector3, model: Node3D, label := "") -> Node3D:
    var fb := String(spec.get("fallback", ""))
    var fbs: Dictionary = PARTS.get(fb, {})
    if fbs.is_empty():
        # 没有回落件就什么都不画：宁可缺一件，也不要拿默认参数糊一块黑盒子在枪上
        push_warning("GunKit: 外部件没有可用的回落件（fallback='%s'）→ 这一件不画" % fb)
        return null
    var node := _part(fbs, material_for(String(fbs["mat"])))
    model.add_child(node)
    node.position = at
    if label != "":
        node.name = label
    return node


## 把一棵子树里的所有网格收进视图模型渲染层并关掉投影。
## 必须**深度**遍历：导入件是嵌套结构（`Node3D > MeshInstance3D > 子节点`），
## 只看一层的话主相机就会在房间里画出一把悬浮的枪，而子视口里反而没有——
## 同时回归里"漏网网格 == 0"那条判据也只看了直接子节点，两层都要改成深度才互相指得到。
static func adopt(root: Node) -> int:
    var n := 0
    var stack: Array[Node] = [root]
    while not stack.is_empty():
        var cur: Node = stack.pop_back()
        if cur is MeshInstance3D:
            var mi := cur as MeshInstance3D
            mi.layers = ViewModelRig.VM_LAYER
            mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            n += 1
        for c in cur.get_children():
            stack.append(c)
    return n


## 配件件：只有真装上才出现。抑制器挂在枪口螺纹锚点上、中心往前让半个身长，
## 于是它的前端面正好落在 `muzzle_anchor(kind, true)` ——枪口节点与可见管口永远对齐。
static func build_accessories(suppressed: bool, model: Node3D, kind: String) -> void:
    if not suppressed:
        return
    var at := anchor(kind, "muzzle")
    var node := _part(PARTS["suppressor"], material_for(String(PARTS["suppressor"]["mat"])))
    model.add_child(node)
    node.position = Vector3(at.x, at.y, at.z - SUPPRESSOR_LEN * 0.5)


## D3 战术侧挂（手电）座：管下的聚合盒，挂在枪口锚点后方一点。
## 只管几何；光体由 weapon.gd 挂在 _muzzle 下（光束跟枪走），阴影关（影子预算纪律）。
static func build_flash_mount(model: Node3D, kind: String) -> void:
    var at := anchor(kind, "muzzle")
    var node := _part(PARTS["flash_mount"], material_for(String(PARTS["flash_mount"]["mat"])))
    model.add_child(node)
    node.position = Vector3(at.x, at.y - 0.032, at.z - 0.055)


## 瞄具组装：主镜筒 + 前后挡环 + 镜片。返回运行时那两件要用的东西（镜片与其材质），
## 因为「镜片只在举起瞄具时显形」是 `weapon.gd` 每帧在做的淡入，材质必须是**这一把枪自己的实例**，
## 不能走 Effects.mat 的共享缓存——共享的话一把枪淡入会把别的枪一起点亮。
static func build_optic(scope: bool, model: Node3D, sight: Vector3) -> Dictionary:
    var key := "dot"
    if scope:
        key = "scope"
    var cfg: Dictionary = OPTICS[key]
    var shell := material_for("optic_shell")
    var r := float(cfg["tube_r"])
    var ln := float(cfg["tube_len"])
    var back: Vector3 = sight + Vector3(0, 0, -float(cfg["back_off"]))
    _tube(model, shell, r, ln, back + Vector3(0, 0, -ln * 0.5), "optic_tube")
    # 前后挡环：粗那么一圈，玩家余光里就能定位瞄具，镜筒也不像一根吸管
    _tube(model, shell, r + float(cfg["ring_r_add"]), float(cfg["ring_len"]), back, "optic_ring_a")
    _tube(model, shell, r + float(cfg["ring_r_add"]), float(cfg["ring_len"]),
          back + Vector3(0, 0, -ln), "optic_ring_b")
    var lens := MeshInstance3D.new()
    lens.name = "optic_lens"
    var q := QuadMesh.new()
    q.size = Vector2(r * float(cfg["lens_mul"]), r * float(cfg["lens_mul"]))
    lens.mesh = q
    var lm := StandardMaterial3D.new()
    lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    lm.cull_mode = BaseMaterial3D.CULL_DISABLED
    lm.albedo_color = Color(0.55, 0.7, 1.0, float(cfg["alpha"]))
    lens.material_override = lm
    lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    lens.layers = ViewModelRig.VM_LAYER
    lens.position = back + Vector3(0, 0, -ln * 0.5)
    model.add_child(lens)
    return {"lens": lens, "mat": lm, "alpha": float(cfg["alpha"])}


## 两端开口的镜筒。材质由调用方传进来（几支筒共享一个 `optic_shell` 实例，
## 走 Effects.mat 的缓存），所以这里不复用 `_part`——`_part` 是按零件规格自己取材质的。
static func _tube(model: Node3D, mat: Material, radius: float, length: float,
                  pos: Vector3, label: String) -> void:
    var m := MeshInstance3D.new()
    m.name = label
    var cyl := CylinderMesh.new()
    cyl.top_radius = radius
    cyl.bottom_radius = radius
    cyl.height = length
    cyl.cap_top = false           # 不封顶才透：开镜时看得穿才谈得上瞄准
    cyl.cap_bottom = false
    m.mesh = cyl
    m.material_override = mat
    m.rotation_degrees.x = 90.0   # 圆柱默认沿 Y，转到沿枪身 -Z
    m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    m.layers = ViewModelRig.VM_LAYER
    m.position = pos
    model.add_child(m)


static func _part(spec: Dictionary, mat: StandardMaterial3D) -> MeshInstance3D:
    var m := MeshInstance3D.new()
    var shape := String(spec["shape"])
    if shape == "drum":
        # 实心圆柱（带端帽）：刻意不复用镜筒那条，因为回归里「每把枪一根两端开口的镜筒」
        # 数的就是「caps 关掉 + 高度 > 0.04 的圆柱」，弹巢要是也算进去，那条判据就指不到瞄具身上了
        var d := CylinderMesh.new()
        d.top_radius = float(spec["radius"])
        d.bottom_radius = float(spec["radius"])
        d.height = float(spec["len"])
        m.mesh = d
        m.rotation_degrees.x = 90.0
    else:
        var b := BoxMesh.new()
        b.size = spec["size"] as Vector3
        m.mesh = b
    m.material_override = mat
    m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 只让视图模型相机看得见：主相机不画这一层，所以脸贴墙、贴门框永远不会穿模
    m.layers = ViewModelRig.VM_LAYER
    return m

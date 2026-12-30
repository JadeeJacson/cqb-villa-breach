extends Node3D
## 一次性管线探针（片 C 的前半）：证明「零件表能吃外部模型，而且素材没到位时不会塌」。
## 五条路各走一遍，全部用运行时真实调用，不是读代码猜：
##   ① 程序化件（今天的全部六把枪走这条）
##   ② 外部件在位 → 深度收层（导入件是嵌套结构，只看一层必然漏）
##   ③ 外部件文件不存在（没跑 --import / 别人刚清缓存）→ 自动回落成程序化件，件数不许少
##   ④ 外部件是个空场景（load 成功但一个网格都没有）→ 同样回落，且不许留空节点
##   ⑤ 深度遍历 vs 只看直接子节点的差量——这就是回归那条「漏网网格 == 0」必须改深度的原因
## 用法：godot --headless --path . res://tests/probe_glb_plumb.tscn
## 用完即删：判据搬进回归后不留它（外部 .tscn 夹具一起删）。

const GK = preload("res://scripts/weapons/gun_kit.gd")
const VMR = preload("res://scripts/weapons/viewmodel_rig.gd")


func _ready() -> void:
    print("=== 外部件装配管线探针 ===")
    _proc_part()
    _external_part_ok()
    _external_part_missing()
    _external_part_empty()
    _shallow_vs_deep()
    _named_by_build()
    _optic_table_vs_old()
    get_tree().quit(0)


func _model_host() -> Node3D:
    var m := Node3D.new()
    add_child(m)
    return m


func _count_mesh(n: Node) -> int:
    var c := 0
    if n is MeshInstance3D:
        c += 1
    for k in n.get_children():
        c += _count_mesh(k)
    return c


## 只看直接子节点会数到几个（旧回归判据的口径）
func _count_shallow(n: Node) -> int:
    var c := 0
    for k in n.get_children():
        if k is MeshInstance3D:
            c += 1
    return c


func _proc_part() -> void:
    var m := _model_host()
    var n := GK.attach({"shape": "box", "size": Vector3(0.03, 0.03, 0.1), "mat": "steel"},
                       Vector3(0, 0, -0.3), m)
    print("① 程序化件：挂上 %s · 层=%d · 位置=%s"
          % [n != null, (n as MeshInstance3D).layers, (n as MeshInstance3D).position])
    print("   视图模型层是 %d，两者必须一致：%s" % [VMR.VM_LAYER, (n as MeshInstance3D).layers == VMR.VM_LAYER])


func _external_part_ok() -> void:
    var m := _model_host()
    var spec := {"path": "res://tests/probe_part_nested.tscn", "fallback": "barrel_vk9", "mat": "steel"}
    var n := GK.attach(spec, Vector3(0, 0.01, -0.4), m, "barrel_ext")
    print("② 外部件在位：根节点被改名为 %s（表里的 label，不是素材自带的 @Node@ 那种） · 里面网格 %d 个（深度）/ %d 个（只看一层）"
          % [n.get_name(), _count_mesh(n), _count_shallow(n)])
    var bad := 0
    for k in _all_mesh(n):
        if (k as MeshInstance3D).layers != VMR.VM_LAYER:
            bad += 1
    print("   adopt() 之后不在视图模型层的网格：%d 个 —— 深度遍历才收得住嵌套件" % bad)


func _external_part_missing() -> void:
    var m := _model_host()
    var spec := {"path": "res://assets/models/weapons/nope/barrel.glb",
                 "fallback": "barrel_vk9", "mat": "steel"}
    var n := GK.attach(spec, Vector3(0, 0, -0.48), m, "barrel_ext")
    # `.mesh.size` 在 Mesh 类型上不存在（只有 BoxMesh 才有），先判类再取，别指望运行时宽容
    var size := Vector3.ZERO
    if n != null and (n as MeshInstance3D).mesh is BoxMesh:
        size = (n as MeshInstance3D).mesh.size
    var want: Vector3 = GK.PARTS["barrel_vk9"]["size"]
    print("③ 文件不存在（没跑 --import 就是这个形态）：回落成 %s · 件没丢=%s"
          % [n.get_name() if n != null else "null", n != null])
    print("   回落件尺寸 %s vs 表里 barrel_vk9 的 %s → 一致=%s"
          % [size, want, size == want])


func _external_part_empty() -> void:
    var m := _model_host()
    var spec := {"path": "res://tests/probe_part_empty.tscn", "fallback": "grip_vk9", "mat": "steel"}
    var n := GK.attach(spec, Vector3(0, 0, -0.02), m, "grip_ext")
    var size := Vector3.ZERO
    if n != null and (n as MeshInstance3D).mesh is BoxMesh:
        size = (n as MeshInstance3D).mesh.size
    var want: Vector3 = GK.PARTS["grip_vk9"]["size"]
    print("④ 空场景（load 成功但没网格）：回落=%s · 挂在树上的子节点数=%d（不许留着那个空根）"
          % [n != null, m.get_child_count()])
    print("   回落件尺寸 %s vs 表里 grip_vk9 的 %s → 一致=%s"
          % [size, want, size == want])


func _shallow_vs_deep() -> void:
    var m := _model_host()
    var spec := {"path": "res://tests/probe_part_nested.tscn", "fallback": "barrel_vk9", "mat": "steel"}
    var n := GK.attach(spec, Vector3.ZERO, m, "barrel_ext")
    var deep := _count_mesh(n)
    var shallow := _count_shallow(n)
    print("⑤ 同一件外部模型：深度数到 %d 个网格，只看直接子节点只数到 %d 个 → 漏 %d 个"
          % [deep, shallow, deep - shallow])
    print("   所以回归那条「漏网网格 == 0」如果只遍历 _model 的直接子节点，"
          + "换成导入件后会永远绿——它压根没在看里面那层")


func _all_mesh(n: Node) -> Array:
    var out: Array = []
    if n is MeshInstance3D:
        out.append(n)
    for k in n.get_children():
        out.append_array(_all_mesh(k))
    return out


## ⑥ 走 build() 的正式组装路径：每一件事先都应当用表里的 key 命名。
## 这是给片 1 的回归判据铺路——「按件点名」要能写成「receiver 在不在、suppressor 有没有多出来」，
## 而不是「第 3 个孩子的尺寸是多少」（素材包一改导出顺序，那种写法全线错位）。
func _named_by_build() -> void:
    var m := _model_host()
    GK.build("pistol", m)
    var names: Array[String] = []
    for c in m.get_children():
        names.append(c.get_name())
    print("⑤ 走 build(\"pistol\") 的件名：%s" % [names])
    var keyed := 0
    for nm in names:
        if GK.PARTS.has(nm):
            keyed += 1
    print("   其中能在 PARTS 里查到的：%d/%d —— 查不到的那几个是锚点节点（枪口/瞄具/抛壳口），不是件" % [keyed, names.size()])


## ⑦ 瞄具件化前后的数字对照。"旧侧"是 9daacba 那版 `weapon.gd::_build_optic()` 里的字面量
## （0.019/0.055、0.024/0.12、挡环 +0.005/0.007、镜片 ×1.7、alpha 0.14/0.22、后移 0.02）——
## 从 git 抄过来，不是我自己写的目标值，所以这条比对才有意义。
func _optic_table_vs_old() -> void:
    # 顺序就是「半径, 筒长, 镀膜透明度」，与下面 got 的取法一一对应
    var old := {"dot": [0.019, 0.055, 0.14], "scope": [0.024, 0.12, 0.22]}
    for key in ["dot", "scope"]:
        var m := _model_host()
        var sight := Vector3(0, 0.05, 0.0)
        var built: Dictionary = GK.build_optic(key == "scope", m, sight)
        var tube: MeshInstance3D = m.get_node("optic_tube")
        var cyl := tube.mesh as CylinderMesh
        var lens := built["lens"] as MeshInstance3D
        var want: Array = old[key]
        var got := [cyl.top_radius, cyl.height, (built["mat"] as StandardMaterial3D).albedo_color.a]
        var ok := true
        for i in 3:
            if absf(float(got[i]) - float(want[i])) > 1e-6:
                ok = false
                print("      第%d项对不上：旧 %s 新 %s" % [i + 1, want[i], got[i]])
        # 镜片尺寸必须跟着筒半径走（×1.7），挡环比筒粗 0.005
        var lens_side: float = (lens.mesh as QuadMesh).size.x
        var ring: MeshInstance3D = m.get_node("optic_ring_a")
        var ring_cyl := ring.mesh as CylinderMesh
        var derived := absf(lens_side - cyl.top_radius * 1.7) < 1e-6             and absf(ring_cyl.top_radius - (cyl.top_radius + 0.005)) < 1e-6
        print("⑦ 瞄具 %s：筒长 %.3f 半径 %.3f 镀膜 %.2f · 与 9daacba 字面量一致=%s · 派生关系一致=%s"
              % [key, cyl.height, cyl.top_radius, got[2], ok, derived])

class_name InteractiveProp
extends StaticBody3D
## 可交互家具（素材库 residential 包的箱体件：床头柜/五斗柜/衣柜/厨柜/冰箱）。
##
## 别墅原生家具是早期导入的整场景，没有 catalog 底子——这件家具是**附加物**：
## 碰撞层 1（玩家/弹道/近战都当真家具），但在导航烘焙**之后**才进树（烘焙快照
## 不含它，nav/动线/巡逻契约零改动）；贴墙放置，避开门框线与出生锚点。
##
## 交互语义（玩家 F 键，点按切换）：
##   抽屉按顺序开——每按一次开出下一只（六斗柜就是六下，不是六只一起飞出来），
##   全开后下一次 = 全部关回。柜门同理。
##   抽屉里有 stash（placement 数据决定哪只藏了什么）时：开出来的那只先给看，
##   再按一次 F = 拿走（弹药 → 当前武器补一匣备用），拿完这只抽屉就只剩杂物。
##
## meta "interactive_prop" 是 player.gd 交互级联的识别标记（与 door/breaker 同款）。

const Kit = preload("res://scripts/props/catalog_kit.gd")

const SLIDE_TIME := 0.28
const SWING_TIME := 0.32
const MAX_STASH_TAKEN := true     # 占位：stash 只取一次（结构体语义留档）

var prop_id := ""
var entry: Dictionary = {}
var _drawers: Array = []          # {node, base: Vector3, slide: Vector3, open: bool, stash: Dictionary, claimed: bool}
var _doors: Array = []            # {pivot, degrees, open: bool}
var _door_stashes: Array = []     # {stash, node, claimed}——挂在家具本体的柜内藏物
var _open_count := 0              # 已开运动件数（顺序开合的游标）
var _total := 0

static func create(parent: Node3D, kind_entry: Dictionary, at: Vector3, yaw_deg: float, prop_name: String, stashes: Array) -> InteractiveProp:
    var p := InteractiveProp.new()
    p.prop_id = prop_name
    p.entry = kind_entry
    p.name = "Interactive_" + prop_name
    p.collision_layer = 1                  # 真家具：玩家撞得上、弹道打得着
    p.collision_mask = 0
    var size := Kit.collision_size(kind_entry)
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    shape.position.y = size.y * 0.5
    p.add_child(shape)
    var visual := Kit.build_visual(kind_entry)
    p.add_child(visual)
    p.set_meta("interactive_prop", true)
    parent.add_child(p)
    p.global_position = at
    p.rotation.y = deg_to_rad(yaw_deg)
    p._build_drawers(stashes)
    p._build_doors(stashes)
    return p


func _build_drawers(stashes: Array) -> void:
    var i := 0
    for spec: Dictionary in entry.get("drawers", []):
        var holder := Node3D.new()
        holder.name = "Drawer_%d" % i
        add_child(holder)
        var size: Array = spec["size"]
        var pos: Array = spec["pos"]
        var panel := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(maxf(float(size[0]), 0.001) - 0.03, maxf(float(size[1]), 0.001) - 0.03, maxf(float(size[2]), 0.001))
        panel.mesh = mesh
        panel.material_override = Kit.material(str(spec.get("mat", "wood_dark")))
        holder.add_child(panel)
        var base := Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
        holder.position = base
        var slide_v: Array = spec.get("slide", [0, 0, 0.3])
        var stash: Dictionary = _stash_for(stashes, "drawer", i)
        if not stash.is_empty() and str(stash.get("kind", "none")) != "none":
            var stash_node := _make_stash_visual(stash)
            holder.add_child(stash_node)
            # 槽位在抽屉局部坐标里给（catalog slots 语义：相对抽屉中心）
            var slot: Array = stash.get("slot", [0, 0, 0])
            stash_node.position = Vector3(float(slot[0]), float(size[1]) * 0.5, float(slot[2]))
        _drawers.append({
            "node": holder, "base": base,
            "slide": Vector3(float(slide_v[0]), float(slide_v[1]), float(slide_v[2])),
            "open": false, "stash": stash, "claimed": false,
        })
        i += 1
    _total += _drawers.size()


func _build_doors(stashes: Array = []) -> void:
    var i := 0
    for spec: Dictionary in entry.get("doors", []):
        var hinge: Array = spec["hinge"]
        var dsize: Array = spec["size"]
        var pivot := Node3D.new()
        pivot.name = "Door_%d" % i
        add_child(pivot)
        pivot.position = Vector3(float(hinge[0]), float(hinge[1]), float(hinge[2]))
        var panel := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(maxf(float(dsize[0]), 0.001), maxf(float(dsize[1]), 0.001), maxf(float(dsize[2]), 0.001))
        panel.mesh = mesh
        panel.material_override = Kit.material(str(spec.get("mat", "wood")))
        pivot.add_child(panel)
        # 门板从铰链伸向家具中线（素材库约定：铰链在门侧沿，open_degrees 带摆向符号）
        var toward := -signf(float(hinge[0])) if absf(float(hinge[0])) > 0.001 else 1.0
        panel.position = Vector3(toward * float(dsize[0]) * 0.5, float(dsize[1]) * 0.5, 0.0)
        _doors.append({"pivot": pivot, "degrees": float(spec.get("open_degrees", 100.0)), "open": false})
        i += 1
    _total += _doors.size()
    # 柜门内的 stash（冰箱/衣柜藏物）：挂在家具本体上，对应门开了才露出来
    for s: Dictionary in stashes:
        if str(s.get("motion", "drawer")) != "door":
            continue
        var node := _make_stash_visual(s)
        var slot: Array = s.get("slot", [0, 0.4, 0])
        node.position = Vector3(float(slot[0]), float(slot[1]), float(slot[2]))
        add_child(node)
        _door_stashes.append({"stash": s, "node": node, "claimed": false})


func _stash_for(stashes: Array, motion: String, index: int) -> Dictionary:
    for s: Dictionary in stashes:
        if str(s.get("motion", "drawer")) == motion and int(s.get("index", 0)) == index:
            return s
    return {}


## 小 stash 的可见物：弹药 = 深色弹匣盒；杂物 = 一叠纸
func _make_stash_visual(stash: Dictionary) -> Node3D:
    var node := Node3D.new()
    node.name = "Stash"
    var mesh := BoxMesh.new()
    var tint := Color(0.16, 0.15, 0.13)
    if str(stash.get("kind", "none")) == "ammo":
        mesh.size = Vector3(0.14, 0.055, 0.09)
    else:
        mesh.size = Vector3(0.15, 0.03, 0.11)
        tint = Color(0.9, 0.88, 0.8)
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    var m := StandardMaterial3D.new()
    m.albedo_color = tint
    m.roughness = 0.7
    mi.material_override = m
    node.add_child(mi)
    node.visible = false                    # 开了才露出来
    return node


## HUD 提示（player.gd 交互级联读）
func prompt() -> String:
    if _open_count >= _total:
        return "按 F 收好"
    var next_stash: Dictionary = _next_stash()
    if not next_stash.is_empty() and not bool(next_stash.get("claimed", false)):
        return "按 F 拿走 %s" % str(next_stash.get("label", "东西"))
    return "按 F 打开（%d/%d）" % [_open_count + 1, _total]


func _next_stash() -> Dictionary:
    for d: Dictionary in _drawers:
        if bool(d.open) and not d.stash.is_empty():
            return d.stash
    # 柜门里的 stash：对应门开着且未拿走才算「可取」
    for s: Dictionary in _door_stashes:
        var idx := int(s.stash.get("index", 0))
        if idx < _doors.size() and bool(_doors[idx].open) and not bool(s.claimed):
            return s.stash
    return {}


## 玩家 F 键。player 走鸭子型（生产=Player，测试=带 grant_stash_ammo 的替身）。
## 返回本步做了什么（测试与提示层用）：open/take/close
func interact(player) -> String:
    # 已开的抽屉里还有没拿的 stash：先拿，不推进开合游标
    for d: Dictionary in _drawers:
        if bool(d.open) and not d.stash.is_empty() and not bool(d.claimed):
            d.claimed = true
            var stash_node: Node3D = d.node.get_node_or_null("Stash")
            if stash_node != null:
                stash_node.visible = false
            AudioManager.play_2d("reload_click", -10.0, 1.2)
            var kind := str(d.stash.get("kind", "none"))
            if kind == "ammo" and player != null and player.has_method("grant_stash_ammo"):
                player.grant_stash_ammo(int(d.stash.get("amount", 1)))
            return "take"
    # 柜门里的 stash 同理
    for s: Dictionary in _door_stashes:
        var idx := int(s.stash.get("index", 0))
        if idx < _doors.size() and bool(_doors[idx].open) and not bool(s.claimed):
            s.claimed = true
            var node: Node3D = s.node
            if node != null and is_instance_valid(node):
                node.visible = false
            AudioManager.play_2d("reload_click", -10.0, 1.2)
            if str(s.stash.get("kind", "none")) == "ammo" and player != null and player.has_method("grant_stash_ammo"):
                player.grant_stash_ammo(int(s.stash.get("amount", 1)))
            return "take"
    if _open_count >= _total:
        # 全开 → 全关
        for d: Dictionary in _drawers:
            _slide(d, false)
        for dd: Dictionary in _doors:
            _swing(dd, false)
        _open_count = 0
        return "close"
    # 顺序开下一只
    for d: Dictionary in _drawers:
        if not bool(d.open):
            _slide(d, true)
            _open_count += 1
            var stash_node: Node3D = d.node.get_node_or_null("Stash")
            if stash_node != null and not bool(d.claimed):
                stash_node.visible = true
            return "open"
    var door_i := 0
    for dd: Dictionary in _doors:
        if not bool(dd.open):
            _swing(dd, true)
            _open_count += 1
            for s: Dictionary in _door_stashes:
                if int(s.stash.get("index", -1)) == door_i and not bool(s.claimed):
                    var node: Node3D = s.node
                    if node != null and is_instance_valid(node):
                        node.visible = true
            return "open"
        door_i += 1
    return "none"


func _slide(d: Dictionary, opening: bool) -> void:
    d.open = opening
    var node: Node3D = d.node
    var tw := node.create_tween()
    tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
    var target: Vector3 = d.base + (d.slide if opening else Vector3.ZERO)
    tw.tween_property(node, "position", target, SLIDE_TIME)
    AudioManager.play_3d("drawer_slide", node.global_position, -12.0, randf_range(0.95, 1.08), 10.0)


func _swing(dd: Dictionary, opening: bool) -> void:
    dd.open = opening
    var pivot: Node3D = dd.pivot
    var tw := pivot.create_tween()
    tw.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
    var target: float = (float(dd.degrees) if opening else 0.0)
    tw.tween_property(pivot, "rotation:y", deg_to_rad(target), SWING_TIME)
    AudioManager.play_3d("door_creak", pivot.global_position, -16.0, randf_range(0.85, 0.95), 8.0)

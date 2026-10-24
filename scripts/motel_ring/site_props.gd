class_name MotelRingSiteProps
extends Node3D
## 读取 sitegen.py 导出的 <map_key>.props.json，用摆件库（PropCatalog）实例化全部摆件。
## 与 SiteBuilder 分开：结构不依赖摆件库；游戏仓库要换摆件库 / 加行为，只需替换 factory。
## 摆件的世界位置 / 朝向由 props.json 直接给出（桌面上的小物件也是世界坐标），这里不再做任何布局运算。

signal prop_created(node: Node3D, record: Dictionary)

@export_file("*.json") var props_path := ""
@export var materials: Dictionary = {}  # 为空 = 摆件库默认灰盒材质；风格层传入同名键字典整体替换
@export var build_on_ready := true
## (kind: String, params: Dictionary, materials: Dictionary) -> Node3D。默认走 MotelRingPropFactory.create。
var factory: Callable = Callable()
var by_id: Dictionary = {}  # props.json 的 id → 节点

func _ready() -> void:
	if build_on_ready and not props_path.is_empty():
		build()

func build() -> Dictionary:
	for c in get_children():
		c.free()
	by_id.clear()
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(props_path)) != OK:
		push_error("SiteProps: 无法解析 %s" % props_path)
		return {}
	var counts := {"total": 0, "failed": 0}
	for rec in parser.data.get("props", []):
		var node: Node3D = factory.call(rec.kind, rec.get("params", {}), materials) if factory.is_valid() \
			else MotelRingPropFactory.create(rec.kind, rec.get("params", {}), materials)
		if node == null:
			counts.failed += 1
			continue
		node.name = String(rec.id).replace(".", "_")
		node.position = Vector3(rec.position[0], rec.position[1], rec.position[2])
		node.rotation.y = deg_to_rad(float(rec.yaw_deg))
		node.set_meta(&"site_prop_id", rec.id)
		node.set_meta(&"site_room", rec.room)
		add_child(node)
		by_id[rec.id] = node
		counts.total += 1
		counts[rec.tier] = counts.get(rec.tier, 0) + 1
		prop_created.emit(node, rec)
	return counts

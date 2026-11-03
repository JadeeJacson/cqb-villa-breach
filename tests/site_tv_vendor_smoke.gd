extends SceneTree
## 电视台 vendor 子集冒烟：props.json 用到的每个 kind 都必须在目录中且能实例化。
## 跑法：godot --headless --path . --script res://tests/site_tv_vendor_smoke.gd

func _init() -> void:
	var text := FileAccess.get_file_as_string("res://data/levels/tv_station/tv_station.props.json")
	var data: Dictionary = JSON.parse_string(text)
	var kinds := {}
	for p in data.get("props", []):
		kinds[p["kind"]] = true
	var fails: Array = []
	for kind in kinds.keys():
		if not PropCatalog.has(kind):
			fails.append("%s 不在目录" % kind)
			continue
		var node := PropCatalog.create(kind)
		if node == null:
			fails.append("%s 创建失败" % kind)
		else:
			node.free()
	print("site_tv_vendor_smoke: kinds=%d fails=%d" % [kinds.size(), fails.size()])
	for f in fails:
		push_error(f)
	quit(1 if fails.size() > 0 else 0)

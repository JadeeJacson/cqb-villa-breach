extends SceneTree
## 素材库自建 parse + 几何冒烟探针（一次性，十几秒）。不碰共享的 compile_probe.gd。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_props_parse.gd

const Geo = preload("res://scripts/props/props_geo.gd")
const Mall = preload("res://scripts/props/prop_mall.gd")
const Mat = preload("res://scripts/props/props_mat.gd")

var _err := 0


func _initialize() -> void:
	for cls in ["TorusMesh", "PrismMesh", "CapsuleMesh", "QuadMesh", "SurfaceTool"]:
		print("类 ", cls, " -> ", ClassDB.class_exists(cls))
	var tor := TorusMesh.new()
	var names: Array = []
	for p in tor.get_property_list():
		names.append(String(p["name"]))
	print("TorusMesh 属性 -> ", names.slice(names.find("TorusMesh") + 1))

	print("--- 几何件 ---")
	_geo("box", Geo.node(Geo.mesh_box(Vector3(0.4, 0.2, 0.3)), null))
	_geo("cyl", Geo.node(Geo.mesh_cyl(0.1, 0.5), null))
	_geo("sphere", Geo.node(Geo.mesh_sphere(0.2), null))
	_geo("capsule", Geo.node(Geo.mesh_capsule(0.1, 0.4), null))
	_geo("quad", Geo.node(Geo.mesh_quad(0.5, 0.4), null))
	var prof := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.09, 0.0),
		Vector2(0.085, 0.05), Vector2(0.05, 0.12), Vector2(0.045, 0.20),
		Vector2(0.075, 0.24), Vector2(0.0, 0.26)])
	_geo("lathe 灯座", Geo.lathe(prof, 18))
	_geo("rounded_box p=4", Geo.rounded_box(Vector3(0.6, 0.2, 0.6), 4.0, null, Vector3.ZERO, 12))
	_geo("rounded_box p=8", Geo.rounded_box(Vector3(0.6, 0.2, 0.6), 8.0, null, Vector3.ZERO, 12))
	var path := PackedVector3Array([Vector3(-0.4, 0, 0), Vector3(0.4, 0, 0), Vector3(0.4, 0.6, 0)])
	_geo("sweep 线缆", Geo.sweep(path, 0.02, null, Vector3.ZERO, false, 6))
	var fp := Geo.frame_path(0.8, 0.6)
	_geo("画框线脚", Geo.sweep_profile(fp, Geo.moulding_profile(0.06, 0.04), null, Vector3.ZERO, true))
	_geo("窗帘", Geo.node(Geo.curtain_mesh(1.2, 1.8, 6, 0.06), null))
	_geo("叶片", Geo.node(Geo.leaf_mesh(0.3, 0.16, 0.18), null))
	_geo("frame_bars", Geo.frame_bars(0.8, 0.6, 0.06, 0.05, null))
	_geo("slats", Geo.slats(7, Vector3(0.9, 0.4, 0.05), 0.03, null))
	_geo("door_panel", Geo.door_panel(0.5, 0.7, 0.04, null))

	print("--- 材质 ---")
	for k in [["wood", {"tone": Color(0.48, 0.34, 0.22), "seed": 1, "size": 64}],
			["fabric", {"color": Color(0.2, 0.28, 0.24), "seed": 2, "size": 64}],
			["plaster", {"color": Color(0.6, 0.6, 0.55), "seed": 3, "size": 64}],
			["tile", {"seed": 4, "size": 64}],
			["metal", {"seed": 5, "size": 64}],
			["ceramic", {"seed": 6}],
			["leaf", {"kind": "monstera", "seed": 7, "size": 64}],
			["art", {"style": "landscape", "seed": 8, "size": 64}],
			["screen", {"channel": "news", "phase": 1, "size": 64}],
			["bulb", {"on": true}],
			["filament", {"energy": 5.0}],
			["shade", {"seed": 9, "size": 64}],
			["glass", {}],
			["cracked_glass", {"seed": 10, "size": 64}],
			["solid", {"color": Color(0.5, 0.5, 0.5)}]]:
		var m: Material = Mat.surface(k[0], k[1])
		var ok := m != null
		if not ok:
			_err += 1
		var extra := ""
		if m is StandardMaterial3D:
			var sm := m as StandardMaterial3D
			extra = " rough=%.2f metal=%.2f transp=%d shade=%d emis=%d albedo_tex=%s" % [
				sm.roughness, sm.metallic, sm.transparency, sm.shading_mode,
				1 if sm.emission_enabled else 0, sm.albedo_texture != null]
		print("%s surface %-16s ->%s" % ["OK  " if ok else "[FAIL]", k[0], extra])
	print("材质缓存 ", Mat.mat_count(), " 条；同参数二次取到同一对象 -> ",
		Mat.surface("solid", {"color": Color(0.5, 0.5, 0.5)}) == Mat.surface("solid", {"color": Color(0.5, 0.5, 0.5)}))
	print("探针结束 _err=", _err)
	quit(1 if _err > 0 else 0)


func _geo(label: String, n: Node3D) -> void:
	if n != null:
		root.add_child(n)          # bounds() 用 global_transform，不进树量到的是单位阵
	if n == null:
		_err += 1
		print("[FAIL] %-18s 返回 null" % label)
		return
	var b := Geo.bounds(n)
	var t := Geo.tri_count(n)
	if n != null:
		root.remove_child(n)
	var bad := t <= 0
	if bad:
		_err += 1
	print("%s %-18s 三角=%d 尺寸=%s" % ["[FAIL]" if bad else "OK  ", label, t, b.size])

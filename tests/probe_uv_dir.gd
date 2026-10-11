extends SceneTree
## 竖直面的贴图 v 方向：直接问引擎，不靠"应该是上吧"。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_uv_dir.gd

const G = preload("res://scripts/props/props_geo.gd")


func _initialize() -> void:
	var q: PlaneMesh = G.mesh_quad(1.0, 1.0, true)
	var arr := q.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	print("PlaneMesh FACE_Z（G.mesh_quad(w,h,true)）全部顶点：")
	var seen := {}
	for i in verts.size():
		print("   v=(%+.2f,%+.2f)  uv=(%.2f, %.2f)" % [
			verts[i].x, verts[i].y, uvs[i].x, uvs[i].y])
	var top_uv := 1.0
	var bot_uv := 1.0
	var left_u := -1.0
	var right_u := -1.0
	for i in verts.size():
		if verts[i].y > 0.4:
			top_uv = uvs[i].y
		if verts[i].y < -0.4:
			bot_uv = uvs[i].y
		if verts[i].x < -0.4:
			left_u = uvs[i].x
		if verts[i].x > 0.4:
			right_u = uvs[i].x
	print("结论：网格顶边 uv.y=%.2f，底边 uv.y=%.2f -> 贴图第 0 行在%s" % [
		top_uv, bot_uv, "顶" if bot_uv > 0.9 else "底"])
	print("左右：x=-0.5 处 uv.x=%.2f，x=+0.5 处 uv.x=%.2f -> 贴图 u=0 在%s（%s）" % [
		left_u, right_u, "左" if left_u < 0.1 else "右",
		"文字正常" if left_u < 0.1 else "文字会左右反"])

	# BoxMesh 的正面（+Z 那面）只作参考：盒子每面是独立 0..1 UV，
	# 但顶点里还有相邻面的，粗采样会把两边混在一起（下面逐点打印，别把结论当判据）。
	# 书脊图铺的是 quad，所以真正要定方向的是上面那条 PlaneMesh 结论。
	var b: BoxMesh = G.mesh_box(Vector3(1.0, 1.0, 1.0))
	var barr := b.surface_get_arrays(0)
	var bv: PackedVector3Array = barr[Mesh.ARRAY_VERTEX]
	var bu: PackedVector2Array = barr[Mesh.ARRAY_TEX_UV]
	print("BoxMesh 各顶点（前 24 个，6 面 ×4）：")
	for i in mini(24, bv.size()):
		print("   v=(%+.1f,%+.1f,%+.1f) uv=(%.2f,%.2f)" % [
			bv[i].x, bv[i].y, bv[i].z, bu[i].x, bu[i].y])
	quit(0)

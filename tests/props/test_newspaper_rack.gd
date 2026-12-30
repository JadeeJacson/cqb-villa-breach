extends SceneTree
## Verify the actual library art factory. Dummy renderer cannot read individual
## GPU-backed MultiMesh transforms; use the factory's exact recorded merged
## bounds plus the authored poses passed to that MultiMesh.
const Library := preload("res://scripts/props/prop_library.gd")
const G := preload("res://scripts/props/props_geo.gd")
var checks := 0
var failed := 0
func _initialize() -> void:
	_run.call_deferred()
func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("NEWSPAPER_FAIL ", label)
func _run() -> void:
	var library_instance = Library.new()
	for w in [0.82, 0.60, 1.14]:
		var rack := Library.newspaper_rack({"w":w, "seed":1781})
		root.add_child(rack)
		var stacks := rack.find_children("*", "MultiMeshInstance3D", true, false)
		ck(stacks.size() == 1, "single newspaper draw group at width " + str(w))
		var batch := stacks[0] as MultiMeshInstance3D
		var mm := batch.multimesh
		var bounds: AABB = batch.get_meta("mm_aabb")
		ck(mm.instance_count == 6, "six folded papers on three shelves")
		var paper := batch.material_override as StandardMaterial3D
		ck(paper != null and paper.albedo_texture != null and not paper.emission_enabled, "existing matte paper material")
		var shelf_width: float = w - .04
		var expected := AABB()
		var count := 0
		var all_poses: Array[Transform3D] = []
		var everything := true
		for i in 3:
			var tier := rack.get_child(2 + i) as Node3D
			var poses: Array = []
			if library_instance.has_method("_newspaper_poses"):
				poses = library_instance.call("_newspaper_poses",w,1781,i,tier.transform)
			ck(poses.size() == 2, "two authored full poses for tier %d" % i)
			var occupied := []
			for t: Transform3D in poses:
				all_poses.append(t)
				var local: Transform3D = tier.transform.affine_inverse() * t
				var thick := 0.018 + float(absi(hash(1781+i*17+(count%2)*5))%12)/1000.0
				var b := local.basis
				ck(absf(b.x.y) < .00001 and absf(b.x.z) < .00001 and absf(b.y.x) < .00001 and absf(b.y.z) < .00001 and absf(b.z.x) < .00001 and absf(b.z.y) < .00001 and b.determinant() > .0005, "nondegenerate orthogonal scale and positive orientation")
				ck(absf(b.y.y - thick) < .00001 and absf(b.z.z-.24)<.00001, "authored actual thickness and depth")
				var local_box := local * mm.mesh.get_aabb()
				ck(absf(local_box.position.y - .008) < .00001 and absf(local_box.end.y - .008-thick) < .00001, "each stack touches shelf top without floating or penetrating")
				ck(local_box.position.x >= -shelf_width/2.0-.00001 and local_box.end.x <= shelf_width/2.0+.00001 and local_box.position.z >= -.18-.00001 and local_box.end.z <= .18+.00001, "paper lies within shelf footprint")
				occupied.append(local_box)
				var box := t * mm.mesh.get_aabb()
				expected = box if count == 0 else expected.merge(box)
				count += 1
			if occupied.size() == 2:
				var a:AABB=occupied[0];var b:AABB=occupied[1]
				everything = everything and a.end.x <= b.position.x - 0.005
		ck(count == 6 and everything, "all six correctly separated full-volume poses")
		ck(count == 6 and bounds.is_equal_approx(expected), "actual batch merged bounds match exact authored full transforms")
		ck(bounds.position.x > -w*.5 and bounds.end.x < w*.5, "batch does not protrude past rack")
		ck(bounds.size.z > .20 and bounds.size.z < .35, "paper stack depth is no longer collapsed")
		var back := rack.get_node_or_null("NewspaperSignBacking") as MeshInstance3D
		var bracket := rack.get_node_or_null("NewspaperSignBracket") as MeshInstance3D
		var sign := rack.get_child(-1) as MeshInstance3D
		var rail := rack.get_child(6) as MeshInstance3D
		ck(back != null and bracket != null and rail != null, "printed sign has physical mount")
		if back != null and bracket != null and rail != null:
			var post_bounds := bracket.transform * bracket.mesh.get_aabb()
			var back_bounds := back.transform * back.mesh.get_aabb()
			var rail_bounds := rail.transform * rail.mesh.get_aabb()
			ck(post_bounds.intersects(rail_bounds) and post_bounds.intersects(back_bounds), "bracket overlaps rail and sign backing")
			ck((sign.transform.affine_inverse()*back.transform).origin.is_equal_approx(Vector3(0,0,-.007)), "backing stays behind unchanged print plane")
			var rear := sign.transform.affine_inverse() * back.transform * back.mesh.get_aabb()
			ck(rear.end.z < 0 and rear.end.z >= -.00101, "metal board supports but does not cover print")
			ck(sign.position.is_equal_approx(Vector3(0,1.30,-.14)) and is_equal_approx(sign.rotation.x,-.16), "original sign position and inclination")
		ck(G.tri_count(rack) <= 180, "original 180-triangle budget")
		print("NEWSPAPER_BATCH width=",w," count=",mm.instance_count," bounds=",bounds," triangles=",G.tri_count(rack))
		var args := OS.get_cmdline_user_args()
		if is_equal_approx(w,.82) and args.size() == 1 and all_poses.size() == 6:
			# CPU visual evidence: flatten the exact batch's six authored poses
			# to ordinary MeshInstance3D for the GLB exporter. In the headless
			# dummy renderer the GPU MultiMesh transform readback is unavailable.
			var preview := Node3D.new()
			preview.name = "LibraryNewspaperRack"
			root.add_child(preview)
			for source: MeshInstance3D in rack.find_children("*", "MeshInstance3D", true, false):
				var part := MeshInstance3D.new()
				part.mesh = source.mesh
				part.material_override = source.material_override
				preview.add_child(part)
				part.transform = rack.global_transform.affine_inverse() * source.global_transform
			for transform: Transform3D in all_poses:
				var sheet := MeshInstance3D.new()
				sheet.name = "FoldedPaper"
				sheet.mesh = mm.mesh
				sheet.material_override = batch.material_override
				preview.add_child(sheet)
				sheet.transform = transform
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var err := doc.append_from_scene(preview, state)
			if err == OK:
				err = doc.write_to_filesystem(state, args[0])
			ck(err == OK, "native art preview with six authored paper transforms")
			preview.free()
		rack.free()
	print("[NEWSPAPER-RACK] checks=%d failed=%d" % [checks,failed])
	quit(int(failed>0))

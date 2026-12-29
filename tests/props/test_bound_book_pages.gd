extends SceneTree
## Native ray checks on the real catalogue book meshes, in both orientations.
const C := preload("res://scripts/props/prop_clutter.gd")
const M := preload("res://scripts/props/props_mat.gd")
const G := preload("res://scripts/props/props_geo.gd")
const Furniture := preload("res://scripts/props/prop_furniture.gd")
const Wall := preload("res://scripts/props/prop_wall.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("BOUND_BOOK_FAIL ", label)

func hitting_material(book: Node3D, origin: Vector3, direction: Vector3) -> Material:
	var best := INF
	var closest: Material
	for mesh: MeshInstance3D in book.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var data := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if indices.is_empty():
				for i in vertices.size():
					indices.append(i)
			for i in range(0,indices.size(),3):
				var a := mesh.transform * vertices[indices[i]]
				var b := mesh.transform * vertices[indices[i+1]]
				var c := mesh.transform * vertices[indices[i+2]]
				var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction, a, b, c)
				if hit == null:
					continue
				var d := origin.distance_to(hit as Vector3)
				if d < best - .0000001:
					best = d
					closest = mesh.get_active_material(surface)
	return closest

func inspect(book:Node3D, thickness:float, height:float, depth:float, flat:bool, seed:int) -> void:
	var dims := Vector3(height, thickness, depth) if flat else Vector3(thickness, height, depth)
	var name_ := ("flat" if flat else "upright") + " / " + str(thickness)
	var paper := M.surface("paper", {"color": Color(.86,.83,.72),"seed":seed+3,"size":64})
	var cover := M.surface("solid", {"color": C.SPINE_COLORS[seed % C.SPINE_COLORS.size()], "rough": .62})
	var orientation := Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD) if flat else Basis.IDENTITY
	ck(book.get_meta("book_size") == dims and is_equal_approx(float(book.get_meta("half_h")),dims.y/2),name_+" unchanged placement contract")
	var bounds := AABB()
	var first := true
	var glow := 0
	var poses := 0
	for mesh: MeshInstance3D in book.find_children("*", "MeshInstance3D", true, false):
		var b := mesh.transform * mesh.mesh.get_aabb()
		bounds = b if first else bounds.merge(b)
		first = false
		var mat: Material = mesh.get_active_material(0)
		if mat is StandardMaterial3D and mat.emission_enabled: glow+=1
		poses+=1
	ck(bounds.position.is_equal_approx(-dims/2) and bounds.size.is_equal_approx(dims),name_+" actual exterior bound unchanged")
	ck(poses == 3 and G.tri_count(book)==36,name_+" same three draw modules and original 36 triangles")
	ck(glow==0,name_+" printed rule is not self-emissive")
	var rule := book.find_child("BoundBookSpineRule",true,false) as MeshInstance3D
	var rule_mat := rule.get_active_material(0) as StandardMaterial3D if rule!=null else null
	ck(rule_mat!=null and not rule_mat.emission_enabled and rule_mat.metallic>.5 and rule_mat.roughness>.3 and G.tri_count(rule)==2,name_+" reflective gold rule within original two-face allowance")
	# Canonical upright book opens on -Z; spine is held toward +Z on a shelf.
	for y in [-height*.22,0.0,height*.22]:
		ck(hitting_material(book,orientation*Vector3(0,y,-1),orientation*Vector3.BACK)==paper,name_+" visible paper fore-edge " + str(y))
	for sign_ in [-1.0,1.0]:
		ck(hitting_material(book,orientation*Vector3(0,sign_,0),orientation*Vector3(0,-sign_,0))==paper,name_+" visible page cut at each end")
		ck(hitting_material(book,orientation*Vector3(sign_,0,0),orientation*Vector3(-sign_,0,0))==cover,name_+" solid front/back cover")
	ck(hitting_material(book,orientation*Vector3(thickness*.25,0,1),orientation*Vector3.FORWARD)==cover,name_+" opaque original color spine")
	var page_faces := book.find_child("BoundBookPages",true,false) as MeshInstance3D
	ck(page_faces != null and G.tri_count(page_faces)==6,name_+" only the three exposed cuts remain")
	var front := book.find_child("BoundBookCover",true,false) as MeshInstance3D
	ck(front!=null,name_+" connected U-section cover shell")
	if front!=null:
		var ar:=front.mesh.surface_get_arrays(0)
		var v: PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
		var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		var normals_ok:=true
		var outward:=true
		var edges:={}
		var key_by_i:={}
		for i in v.size():
			key_by_i[i]=Vector3i((v[i]*100000.0).round())
		for i in range(0,ids.size(),3):
			var a:=ids[i];var b:=ids[i+1];var c:=ids[i+2]
			var d:=(v[c]-v[a]).cross(v[b]-v[a])
			normals_ok=normals_ok and d.length_squared()>1e-14 and d.normalized().dot((n[a]+n[b]+n[c]).normalized())>.99
			var center: Vector3=(v[a]+v[b]+v[c])/3.0
			if absf(absf(center.x)-thickness*.5)<.00001:
				outward=outward and d.normalized().dot(Vector3(signf(center.x),0,0))>.99
			if absf(absf(center.y)-height*.5)<.00001:
				outward=outward and d.normalized().dot(Vector3(0,signf(center.y),0))>.99
			for e in [[a,b],[b,c],[c,a]]:
				var pair: Array=[str(key_by_i[e[0]]),str(key_by_i[e[1]])]
				pair.sort()
				var k: String="|".join(pair)
				edges[k]=int(edges.get(k,0))+1
		ck(normals_ok and ids.size()==84,name_+" all 28 cover faces outward, orthogonal hard normals")
		ck(edges.values().all(func(v):return v==2),name_+" cover shell closes as watertight U-section")
		ck(outward,name_+" outer boards and caps face outward")

func _run() -> void:
	for flat in [false,true]:
		for dims in [Vector3(.022,.19,.14),Vector3(.044,.24,.17),Vector3(.056,.28,.21)]:
			var book:=C.book_standalone({"seed":12,"t":dims.x,"ln":dims.y,"dp":dims.z,"flat":flat})
			root.add_child(book)
			inspect(book,dims.x,dims.y,dims.z,flat,12)
			book.free()
	var stack:=C.books_stack({})
	root.add_child(stack)
	ck(stack.get_child_count()==4 and G.tri_count(stack)<=170,"catalogue four-book stack remains within 170 tris")
	var top:=0.0
	for bk:Node3D in stack.get_children():
		ck(absf(bk.position.y-bk.get_meta("half_h")-top)<.0001,"unchanged stack support and spacing")
		top=bk.position.y+bk.get_meta("half_h")+.002
	print("BOUND_BOOK_SOURCE stack_triangles=",G.tri_count(stack))
	var factories := [Furniture.table_coffee, Furniture.bookshelf, Wall.shelf_board]
	for i in factories.size():
		var model:Node3D=factories[i].call({})
		root.add_child(model)
		print("BOUND_BOOK_FURNITURE triangles=",G.tri_count(model))
		ck(G.tri_count(model)==[396,3636,232][i],"existing furniture total triangle count exactly unchanged")
		var set:=model.find_children("BoundBookCover","MeshInstance3D",true,false)
		ck(set.size()>0,"existing furniture constructor inherits corrected books")
		model.free()
	var args:=OS.get_cmdline_user_args()
	if args.size()==1:
		var preview:=Node3D.new();root.add_child(preview)
		var upright:=C.book_standalone({"seed":1,"t":.038,"ln":.24,"dp":.17})
		upright.position=Vector3(-.26,.12,0);upright.rotation.y=-.5;preview.add_child(upright)
		var turned:=C.book_standalone({"seed":3,"t":.047,"ln":.22,"dp":.16})
		turned.position=Vector3(-.12,.11,.015);turned.rotation.y=PI+.32;preview.add_child(turned)
		stack.reparent(preview);stack.position.x=.16
		var doc:=GLTFDocument.new();var state:=GLTFState.new()
		var err:=doc.append_from_scene(preview,state)
		if err==OK:err=doc.write_to_filesystem(state,args[0])
		ck(err==OK,"native book preview")
		preview.free()
	else:stack.free()
	print("[BOUND-BOOK-PAGES] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

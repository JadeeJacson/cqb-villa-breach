extends SceneTree
## Inspect the actual source art factory and the existing shelf version.
const C:=preload("res://scripts/props/prop_clutter.gd")
const G:=preload("res://scripts/props/props_geo.gd")
const M:=preload("res://scripts/props/props_mat.gd")
const W:=preload("res://scripts/props/prop_wall.gd")
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1;print("FRAME_SUPPORT_FAIL ",label)
func real_bounds(item:Node3D,mi:MeshInstance3D)->AABB:
	var b:=AABB();var first:=true
	var xf:=item.global_transform.affine_inverse()*mi.global_transform
	for surface in mi.mesh.get_surface_count():
		var a:=mi.mesh.surface_get_arrays(surface);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		for p in v:
			var q:=xf*p
			if first:b=AABB(q,Vector3.ZERO);first=false
			else:b=b.expand(q)
	return b
func actual_count(mesh:Mesh)->int:
	var count:=0
	for i in mesh.get_surface_count():
		var a:=mesh.surface_get_arrays(i)
		count+=(a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX]!=null else a[Mesh.ARRAY_VERTEX].size())/3
	return count
func normals_ok(mesh:Mesh)->bool:
	var a:=mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	for i in range(0,ids.size(),3):
		var p:=ids[i];var q:=ids[i+1];var r:=ids[i+2]
		var face:=(v[r]-v[p]).cross(v[q]-v[p])
		if face.length_squared()<1e-15 or face.normalized().dot((n[p]+n[q]+n[r]).normalized())<.95:return false
	return true
func same_corners(actual:Mesh, old:Mesh)->bool:
	var aa:=actual.surface_get_arrays(0);var bb:=old.surface_get_arrays(0)
	var av:PackedVector3Array=aa[Mesh.ARRAY_VERTEX];var au:PackedVector2Array=aa[Mesh.ARRAY_TEX_UV]
	var bv:PackedVector3Array=bb[Mesh.ARRAY_VERTEX];var bu:PackedVector2Array=bb[Mesh.ARRAY_TEX_UV]
	var old_bounds:=old.get_aabb()
	var checked:=0
	for i in bv.size():
		if absf(absf(bv[i].x)-old_bounds.size.x*.5)>.000001 or absf(absf(bv[i].y)-old_bounds.size.y*.5)>.000001:continue
		var match_:bool=false
		for j in av.size():
			if bv[i].distance_to(av[j])<.000001 and bu[i].distance_to(au[j])<.000001:
				match_=true;break
		if not match_:return false
		checked+=1
	return checked>=4

func inspect(frame:Node3D,w:float,h:float,seed:int)->void:
	var holder:=frame.get_child(0) as Node3D
	var back:=holder.get_child(0) as MeshInstance3D
	var photo:=holder.get_child(1) as MeshInstance3D
	var glass:=holder.get_child(2) as MeshInstance3D
	var kick:=holder.get_node_or_null("FrameKickstand") as MeshInstance3D
	if kick==null:kick=holder.get_child(3) as MeshInstance3D
	ck(absf(holder.rotation.x+.20)<.00001,"original slight backward tilt")
	ck(absf(real_bounds(frame,back).position.y)<.00002,"metal frame bottom edge rests on the actual surface")
	var b:=real_bounds(frame,kick)
	ck(absf(b.position.y)<.00002,"actual kick-board foot has surface contact without penetration")
	ck(b.position.z<-.045 and b.position.z>-.10,"stable decorative support behind the frame within shelf envelope")
	# Transform real upper end and all actual upper vertices to holder space.
	var kick_mesh:=kick.mesh.get_aabb()
	var hinge:=kick.transform*Vector3(0,kick_mesh.end.y,0)
	var highest_z:=-INF;var front_z:=-INF
	for surface in kick.mesh.get_surface_count():
		var v:PackedVector3Array=kick.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for p in v:
			var q:=kick.transform*p;front_z=maxf(front_z,q.z)
			if absf(p.y-kick_mesh.end.y)<.00001:highest_z=maxf(highest_z,q.z)
	ck(hinge.y>h*.60 and hinge.y<h*.74 and hinge.z<-.004 and hinge.z>-.009,"top of real rear support reaches the backing")
	ck(highest_z>-.0051 and front_z<.0049,"rear hinge intersects metal backing, never penetrates photo face")
	ck(photo.position.is_equal_approx(Vector3(0,h*.5,.0065)) and glass.position.is_equal_approx(Vector3(0,h*.5,.0078)),"original image and glass plane positions")
	ck(Vector2(photo.mesh.get_aabb().size.x,photo.mesh.get_aabb().size.y).is_equal_approx(Vector2(w-.026,h-.026)) and
		Vector2(glass.mesh.get_aabb().size.x,glass.mesh.get_aabb().size.y).is_equal_approx(Vector2(w-.024,h-.024)),"unchanged photo and glass aperture dimensions")
	ck(photo.get_active_material(0)==M.surface("art",{"style":"photo","seed":seed+2,"size":128}) and
		glass.get_active_material(0)==M.surface("glass",{"tint":Color(.8,.86,.9),"clarity":.10}),"original actual photo and glass materials")
	ck(same_corners(photo.mesh,G.mesh_quad(w-.026,h-.026,true)) and same_corners(glass.mesh,G.mesh_quad(w-.024,h-.024,true)),"original print and glass corner UVs and orientation")
	ck(normals_ok(kick.mesh),"actual support sides have proper exterior normals and nonzero face areas")
	var rim:=holder.get_node_or_null("FrameRaisedRim") as MeshInstance3D
	ck(rim!=null,"physical beveled metal surround")
	if rim!=null:
		var a:=rim.mesh.get_aabb()
		ck(absf(a.size.x-w)<.00002 and absf(a.size.y-h)<.00002 and absf(a.end.z-.011)<.00001 and
			a.end.z-glass.position.z>.003,"raised actual aperture above glass")
		ck(actual_count(rim.mesh)==16 and normals_ok(rim.mesh),"beveled rim and four inner walls, all outward normals")
		ck(actual_count(photo.mesh)==2 and actual_count(glass.mesh)==2 and actual_count(kick.mesh)==8,"no redundant planar subdivisions or hidden stand end caps")
	ck(G.tri_count(frame)==40,"original total 40 triangles and no hidden increase")
	print("FRAME_SUPPORT_SOURCE w=",w," h=",h," back_foot_y_mm=",1000*real_bounds(frame,back).position.y," kick_foot_y_mm=",1000*b.position.y," support_hinge=",hinge," tris=",G.tri_count(frame))
func _run()->void:
	for row in [[.16,.21,671],[.11,.14,792]]:
		var w:float=row[0];var h:float=row[1];var seed:int=row[2]
		var frame:=C.picture_small({"w":w,"h":h,"seed":seed})
		root.add_child(frame)
		inspect(frame,w,h,seed)
		var args:=OS.get_cmdline_user_args()
		if w==.16 and args.size()==1:
			var doc:=GLTFDocument.new();var st:=GLTFState.new()
			var err:=doc.append_from_scene(frame,st)
			if err==OK:err=doc.write_to_filesystem(st,args[0])
			ck(err==OK,"native real frame export")
		frame.free()
	var shelf:=W.shelf_board({})
	root.add_child(shelf)
	ck(G.tri_count(shelf)==232,"real shelf retains exact preceding book-and-frame triangle count")
	ck(shelf.find_child("FrameKickstand",true,false)!=null,"existing shelf receives corrected small frame")
	shelf.free()
	print("[PICTURE-FRAME-SUPPORT] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

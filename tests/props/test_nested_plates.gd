extends SceneTree
## Native catalogue ceramic dinnerware geometry and contact check.
const C:=preload("res://scripts/props/prop_clutter.gd")
const G:=preload("res://scripts/props/props_geo.gd")
const M:=preload("res://scripts/props/props_mat.gd")
var checks:=0
var failed:=0
func _initialize()->void:
	_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("NESTED_PLATE_FAIL ",label)

func sample(mesh:MeshInstance3D,p:Vector3)->PackedFloat32Array:
	var ar:=mesh.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	var found:PackedFloat32Array=[]
	for i in range(0,ids.size(),3):
		var a:=mesh.transform*v[ids[i]]
		var b:=mesh.transform*v[ids[i+1]]
		var c:=mesh.transform*v[ids[i+2]]
		var hit:Variant=Geometry3D.ray_intersects_triangle(p,Vector3.UP,a,b,c)
		if hit!=null:found.append((hit as Vector3).y)
	found.sort()
	var merged:PackedFloat32Array=[]
	for y:float in found:
		if merged.is_empty() or absf(y-merged[-1])>.00002:merged.append(y)
	return merged

func _run()->void:
	for seed:int in [641,790,2012]:
		var stack:=C.plate_stack({"seed":seed})
		root.add_child(stack)
		var plates:=stack.get_children()
		ck(plates.size()==4,"four actual authored dishes")
		var material:=M.surface("ceramic",{"color":Color(.88,.89,.90),"seed":seed+1})
		var all_same:=true
		var outward:=true
		var watertight:=true
		var chart:=true
		var metric:=true
		var meridian_edges:=0
		var spans:=true
		var faces:=0
		var zero:=0
		var reversed:=0
		for i in plates.size():
			var dish:=plates[i] as MeshInstance3D
			all_same=all_same and dish.mesh==plates[0].mesh and dish.get_active_material(0)==material
			var ar:=dish.mesh.surface_get_arrays(0)
			var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
			var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
			var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
			if ids.is_empty():
				for j in v.size():ids.append(j)
			var edges:={}
			var key_by_id:={}
			var radius:=0.0;var lo:=INF;var hi:=-INF
			for j in v.size():
				key_by_id[j]=Vector3i((v[j]*100000.0).round())
				radius=maxf(radius,Vector2(v[j].x,v[j].z).length())
				lo=minf(lo,v[j].y);hi=maxf(hi,v[j].y)
			spans=spans and absf(radius-.122)<.00001 and absf(lo)<.00001 and absf(hi-.020)<.00001
			for j in range(0,ids.size(),3):
				var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
				var d:=(v[c]-v[a]).cross(v[b]-v[a])
				faces+=1
				if d.length_squared()<1e-14:zero+=1
				elif d.normalized().dot((n[a]+n[b]+n[c]).normalized())<=.05:reversed+=1
				chart=chart and absf((uv[b]-uv[a]).cross(uv[c]-uv[a]))>1e-9
				for k in [a,b,c]:
					chart=chart and uv[k].is_finite() and uv[k].x>=-.00001 and uv[k].x<=1.00001
				for e in [[a,b],[b,c],[c,a]]:
					var ia:int=e[0];var ib:int=e[1]
					if absf(uv[ia].x-uv[ib].x)<.00001 and absf(uv[ia].y-uv[ib].y)>.000001:
						var physical:=v[ia].distance_to(v[ib])
						var chart_length:=absf(uv[ia].y-uv[ib].y)*TAU*.122
						metric=metric and absf(physical-chart_length)<.000015
						meridian_edges+=1
					var ks:=[str(key_by_id[e[0]]),str(key_by_id[e[1]])];ks.sort()
					var key:="|".join(ks)
					edges[key]=int(edges.get(key,0))+1
			watertight=watertight and edges.values().all(func(k):return k==2)
		ck(zero==0 and reversed==0,"all dishes have clockwise faces, no collapsed triangle")
		ck(watertight,"every plate is a closed ceramic shell")
		ck(chart,"single UV revolution with nonzero triangle charts")
		ck(metric and meridian_edges>350,"glaze V measures the real surface distance along dish meridians")
		ck(spans,"same 24.4cm diameter and 2cm height per plate")
		ck(all_same,"one shared actual mesh and original glaze material within each stack")
		ck(G.tri_count(stack)<=670 and G.tri_count(stack)==faces,"original 670 triangle budget")
		var no_overlap:=true;var good_shell:=true;var tested:=0;var contact_good:=true
		var max_gap:=0.0
		for i in 16:
			# Sample inside each polygon sector, not exactly on a radial
			# triangle seam. Scale a nominal lathe radius to the polygon's
			# apothem. Bracket the support crease from both nearby sides.
			var theta:float=-plates[0].rotation.y+TAU*(i+.5)/16.0
			for rad in [.012,.031,.0519,.0521,.071,.088,.105,.113,.117]:
				var r:float=rad*cos(PI/16.0)
				var at:=Vector3(cos(theta)*r,-.1,sin(theta)*r)
				for j in plates.size():
					var hits:=sample(plates[j],at)
					if hits.size()!=2 or hits[1]-hits[0]<.001:
						good_shell=false
						continue
					if j<plates.size()-1:
						var next:=sample(plates[j+1],at)
						if next.size()!=2:good_shell=false;continue
						var gap:float=next[0]-hits[1]
						no_overlap=no_overlap and gap>-.000025
						if absf(rad-.052)<.0002:
							contact_good=contact_good and absf(gap)<.00015
							max_gap=maxf(max_gap,absf(gap))
						tested+=1
		ck(good_shell and tested==432,"vertical rays find two separated shell surfaces all the way through each layer")
		ck(no_overlap,"neighboring nested shells do not intersect on sampled dish sections")
		ck(contact_good and tested==432,"support ring of each plate sits on underlying ceramic")
		var high:float=plates[-1].position.y+plates[-1].mesh.get_aabb().end.y
		ck(absf(plates[0].position.y)<.00001 and high<.12,"stock rests at original table anchor and within original height envelope")
		print("NESTED_PLATE_SOURCE seed=",seed," triangles=",faces," reversed=",reversed," zero=",zero," sampled_pairs=",tested," support_max_gap_mm=",1000.0*max_gap," stack_height=",high)
		var args:=OS.get_cmdline_user_args()
		if seed==641 and args.size()==1:
			var doc:=GLTFDocument.new();var state:=GLTFState.new()
			var err:=doc.append_from_scene(stack,state)
			if err==OK:err=doc.write_to_filesystem(state,args[0])
			ck(err==OK,"native catalogue stack export")
		stack.free()
	print("[NESTED-PLATES] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

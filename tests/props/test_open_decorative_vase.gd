extends SceneTree
## Check the actual blue-gray ceramic vase, including the smaller kitchen art.
const C:=preload("res://scripts/props/prop_clutter.gd")
const Furniture:=preload("res://scripts/props/prop_furniture.gd")
const G:=preload("res://scripts/props/props_geo.gd")
const M:=preload("res://scripts/props/props_mat.gd")
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1;print("VASE_FAIL ",label)
func hits(mesh:MeshInstance3D,o:Vector3,d:Vector3)->PackedFloat32Array:
	var a:=mesh.mesh.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():idx.append(i)
	var result:PackedFloat32Array=[]
	for i in range(0,idx.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(o*1000,d,(mesh.transform*v[idx[i]])*1000,(mesh.transform*v[idx[i+1]])*1000,(mesh.transform*v[idx[i+2]])*1000)
		if hit!=null:result.append((hit as Vector3).distance_to(o*1000)/1000.0)
	result.sort()
	var merged:PackedFloat32Array=[]
	for h:float in result:
		if merged.is_empty() or absf(merged[-1]-h)>.000015:merged.append(h)
	return merged
func inspect(vase:Node3D,k:float,seed:int)->void:
	var shell:=vase.get_child(0) as MeshInstance3D
	var ring:=vase.get_child(1) as MeshInstance3D
	var a:=shell.mesh.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	var edges:={};var keys:={};var outer:=0.0;var low:=INF;var high:=-INF
	for i in v.size():
		keys[i]=str(Vector3i((v[i]*1000000).round()))
		outer=maxf(outer,Vector2(v[i].x,v[i].z).length());low=minf(low,v[i].y);high=maxf(high,v[i].y)
	var zero:=0;var wrong:=0;var charts:=true;var metrics:=true;var chart_edges:=0
	for j in range(0,ids.size(),3):
		var p:=ids[j];var q:=ids[j+1];var r:=ids[j+2]
		var d:=(v[r]-v[p]).cross(v[q]-v[p])
		if d.length_squared()<1e-15:zero+=1
		elif d.normalized().dot((n[p]+n[q]+n[r]).normalized())<=.05:wrong+=1
		charts=charts and absf((uv[q]-uv[p]).cross(uv[r]-uv[p]))>1e-9
		for ix in [p,q,r]:charts=charts and uv[ix].is_finite() and uv[ix].x>=-.00001 and uv[ix].x<=1.00001
		for e in [[p,q],[q,r],[r,p]]:
			var key:=[keys[e[0]],keys[e[1]]];key.sort();var label:="|".join(key)
			edges[label]=int(edges.get(label,0))+1
			if absf(uv[e[0]].x-uv[e[1]].x)<.00001 and absf(uv[e[0]].y-uv[e[1]].y)>.000001:
				var length:float=v[e[0]].distance_to(v[e[1]])
				var metric:float=absf(uv[e[0]].y-uv[e[1]].y)*TAU*.09*k
				metrics=metrics and absf(length-metric)<.00002;chart_edges+=1
	ck(zero==0 and wrong==0,"vase clay surface clockwise, all triangles have area")
	ck(edges.values().all(func(x):return x==2),"closed solid ceramic around a real hollow cavity")
	ck(charts and metrics and chart_edges>200,"one complete UV circumference and physical meridian mapping")
	ck(absf(outer-.09*k)<.00002 and absf(low)<.00002 and absf(high-.29*k)<.00002,"original body height, foot and maximum radius")
	var full_profile:=true
	for stock in [Vector2(.048,0),Vector2(.052,.008),Vector2(.080,.070),Vector2(.090,.120),Vector2(.062,.190),Vector2(.040,.240),Vector2(.046,.285),Vector2(.040,.290)]:
		var found:=false
		for p:Vector3 in v:
			if Vector2(Vector2(p.x,p.z).length(),p.y).distance_to(stock*k)<.00002:found=true;break
		full_profile=full_profile and found
	ck(full_profile,"every original exterior authored profile ring remains")
	var center_hits:=hits(shell,Vector3(.003*k,.40*k,0),Vector3.DOWN)
	ck(center_hits.size()==2 and center_hits[0]>(.36*k) and center_hits[1]>center_hits[0],"look into actual open mouth and deep interior floor, not a sealed cover")
	var walls:=true;var min_wall:=INF
	for y:float in [.045,.12,.23,.282]:
		var ray:=hits(shell,Vector3(0,y*k,0),Vector3(cos(.07),0,sin(.07)))
		if ray.size()!=2:walls=false;continue
		min_wall=minf(min_wall,(ray[1]-ray[0])/k)
		walls=walls and ray[0]>.02*k and ray[1]-ray[0]>=.003*k
	ck(walls,"actual radial sections contain positive inside/outside wall thickness")
	ck(shell.get_active_material(0)==M.surface("ceramic",{"color":Color(.28,.38,.46),"seed":seed+1}) and ring.get_active_material(0)==M.surface("metal",{"color":Color(.58,.46,.22),"seed":seed+2}),"same original blue-gray glaze and gold metal")
	var rim_ok:=true
	for az:float in [.06,1.15,2.15,3.55,4.7]:
		var d:=Vector3(cos(az),0,sin(az))
		var o:=Vector3(0,.288*k,0)
		var clay:=hits(shell,o,d);var gold:=hits(ring,o,d)
		rim_ok=rim_ok and clay.size()==2 and gold.size()==2 and gold[0]<clay[1] and gold[1]>clay[1]
	ck(rim_ok,"gilded ring physically overlaps clay lip and is visible outside it")
	ck(G.tri_count(vase)<=800 and vase.find_children("*","CollisionObject3D",true,false).is_empty(),"original 800 triangle budget and decorative no-physics contract")
	print("VASE_SOURCE scale=",k," triangles=",G.tri_count(vase)," reversed=",wrong," degenerate=",zero," min_wall_mm=",min_wall*k*1000," clay_ray=",center_hits)

func _run()->void:
	for h:float in [.30,.22]:
		var vase:=C.vase_ceramic({"h":h,"seed":651})
		root.add_child(vase)
		inspect(vase,h/.30,651)
		var args:=OS.get_cmdline_user_args()
		if is_equal_approx(h,.30) and args.size()==1:
			var d:=GLTFDocument.new();var st:=GLTFState.new()
			var err:=d.append_from_scene(vase,st);if err==OK:err=d.write_to_filesystem(st,args[0])
			ck(err==OK,"native full-size vase export")
		vase.free()
	var kitchen:=Furniture.kitchen_island({})
	root.add_child(kitchen)
	var part:=kitchen.find_child("OpenCeramicVase",true,false) as MeshInstance3D
	ck(part!=null,"existing kitchen island's actual decoration inherits the open vase")
	if part!=null:ck(absf(part.mesh.get_aabb().size.y-.29*.22/.30)<.00002,"small vase retains authored scale")
	kitchen.free()
	print("[OPEN-DECORATIVE-VASE] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

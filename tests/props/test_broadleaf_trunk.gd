extends SceneTree
## Recover actual decorative trunk/stem ring centers from the native meshes.
const Plants:=preload("res://scripts/props/prop_plant.gd")
const G:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1;print("BROADLEAF_FAIL ",label)
func centers(mesh:MeshInstance3D,sides:int)->PackedVector3Array:
	var a:=mesh.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for k in v.size():ids.append(k)
	var closed:=mesh.has_meta("broadleaf_radial_sides")
	if closed:sides=int(mesh.get_meta("broadleaf_radial_sides"))
	var loop:=sides if closed else sides-1
	var capped:=bool(mesh.get_meta("broadleaf_tip_cap",false))
	var stride:=6*loop
	var out:=PackedVector3Array()
	for i in range(0,ids.size()-(3*sides if capped else 0),stride):
		var start:=Vector3.ZERO;var end:=Vector3.ZERO
		for j in loop:
			start+=v[ids[i+j*6]];end+=v[ids[i+j*6+1]]
		if not closed:
			start+=v[ids[i+stride-1]]
			end+=v[ids[i+stride-4]]
		if i==0:out.append(mesh.transform*(start/sides))
		out.append(mesh.transform*(end/sides))
	return out

func solid_tube(mesh:MeshInstance3D)->bool:
	if not mesh.has_meta("broadleaf_radial_sides"):return false
	var a:=mesh.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var e:={}
	var keys:={}
	for i in v.size():keys[i]=str(Vector3i((v[i]*1000000).round()))
	var good:=true
	for i in range(0,v.size(),3):
		var d:=(v[i+2]-v[i]).cross(v[i+1]-v[i])
		good=good and d.length_squared()>1e-15 and d.normalized().dot((n[i]+n[i+1]+n[i+2]).normalized())>.05
		for edge in [[i,i+1],[i+1,i+2],[i+2,i]]:
			var k:=[keys[edge[0]],keys[edge[1]]];k.sort()
			var key:="|".join(k);e[key]=int(e.get(key,0))+1
	var boundary:=0
	for f:int in e.values():
		if f==1:boundary+=1
		else:good=good and f==2
	var sides:=int(mesh.get_meta("broadleaf_radial_sides"))
	return good and boundary==sides*(1 if bool(mesh.get_meta("broadleaf_tip_cap")) else 2)

func measured_radii(mesh:MeshInstance3D,path:PackedVector3Array,sides:int)->PackedFloat32Array:
	var a:=mesh.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	var closed:=mesh.has_meta("broadleaf_radial_sides")
	var stride:=6*(sides if closed else sides-1)
	var out:=PackedFloat32Array()
	for i in path.size():
		var index:=ids[i*stride] if i<path.size()-1 else ids[(i-1)*stride+1]
		out.append((mesh.transform*v[index]).distance_to(path[i]))
	return out

func radius_at_y(path:PackedVector3Array,radii:PackedFloat32Array,y:float)->float:
	for i in range(1,path.size()):
		if y<=path[i].y:return lerpf(radii[i-1],radii[i],clampf((y-path[i-1].y)/(path[i].y-path[i-1].y),0,1))
	return radii[-1]

func distance(path:PackedVector3Array,p:Vector3)->float:
	var best:=INF
	for i in range(1,path.size()):
		best=minf(best,Geometry3D.get_closest_point_to_segment(p,path[i-1],path[i]).distance_to(p))
	return best

func visible_base(pivot:Node3D)->Vector3:
	var mi:=pivot.get_child(0) as MeshInstance3D
	var a:=mi.mesh.surface_get_arrays(0);var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var left:=Vector3.ZERO;var right:=Vector3.ZERO;var lu:=-1.0;var ru:=2.0
	for i in uv.size():
		if absf(uv[i].y)>.00001:continue
		if uv[i].x<=.5 and uv[i].x>lu:lu=uv[i].x;left=v[i]
		if uv[i].x>=.5 and uv[i].x<ru:ru=uv[i].x;right=v[i]
	var p:=left.lerp(right,(.5-lu)/(ru-lu)) if ru>lu else left
	return pivot.transform*mi.transform*p

func _run()->void:
	for cfg in [[231,13],[917,7]]:
		var seed:int=cfg[0];var count:int=cfg[1]
		var plant:=Plants.plant_broadleaf({"seed":seed,"leaves":count})
		root.add_child(plant)
		var fx:=plant.get_node("PlantFx");fx.set_process(false)
		ck(fx.pivots.size()==count,"same number of animated leaf pivots")
		var pot:=plant.get_child(0) as Node3D
		var soil:=pot.get_child(1) as MeshInstance3D
		var trunk_mesh:=plant.get_child(1) as MeshInstance3D
		var trunk:=centers(trunk_mesh,8)
		var radii:=measured_radii(trunk_mesh,trunk,8)
		ck(absf(radii[0]-.024)<.00005 and radii[-1]<.010,"actual wooden stem tapers from original foot size to smaller tip")
		var soil_box:=soil.transform*soil.mesh.get_aabb()
		ck(soil_box.has_point(trunk[0]),"main stem begins inside original real soil")
		var joined:=true;var upper:=true;var tips:=true;var hinge:=true;var solid:=solid_tube(trunk_mesh)
		var max_root_gap:=0.0;var max_hinge_gap:=0.0
		var paths:Array=[]
		for i in count:
			var branch:=plant.get_child(2+2*i) as MeshInstance3D
			solid=solid and solid_tube(branch)
			var p:Node3D=fx.pivots[i]
			var path:=centers(branch,5);paths.append(path)
			var dist:=distance(trunk,path[0])
			max_root_gap=maxf(max_root_gap,dist)
			joined=joined and dist+.006<=radius_at_y(trunk,radii,path[0].y)*cos(PI/8)+.0002
			upper=upper and trunk[-1].y>path[0].y+.012
			var t:=float(i)/count
			var a:=float(i)*2.399+float(seed%9)*.3
			var y:=.30+t*.62
			var authored_tip:=Vector3(cos(a)*(.16+.12*t),y+.10-.14*t,sin(a)*(.16+.12*t))
			tips=tips and path[-1].distance_to(authored_tip)<.00005 and p.position.distance_to(authored_tip)<.00005
			var h:=visible_base(p).distance_to(path[-1])
			hinge=hinge and h<.006
			max_hinge_gap=maxf(max_hinge_gap,h)
		ck(solid,"full closed trunk circumference and twig sides, cap at visible trunk tip")
		ck(joined,"every branch starts embedded in the emitted main trunk rather than floating")
		ck(upper,"main trunk extends above its highest leaf attachment")
		ck(tips,"all original authored leaf positions and canopy center positions preserved")
		ck(hinge,"all visible petioles join their actual branch tips")
		var rest:Array[Basis]=[]
		for p:Node3D in fx.pivots:rest.append(p.basis)
		var camera:=Camera3D.new();root.add_child(camera);camera.current=true;camera.position=Vector3(0,.4,2)
		fx._process(.7);fx._process(.6)
		var moves:=false
		for i in fx.pivots.size():moves=moves or not fx.pivots[i].basis.is_equal_approx(rest[i])
		ck(moves,"nearby real plant's wind animation still runs")
		var wind_ok:=true
		for i in count:
			var gap:=visible_base(fx.pivots[i]).distance_to(paths[i][-1])
			wind_ok=wind_ok and gap<.006
		ck(wind_ok,"existing wind motion keeps all petioles joined")
		camera.position=Vector3(0,.4,20)
		fx._process(.1);fx._process(.1)
		var far_ok:=true
		for i in count:
			far_ok=far_ok and (fx.pivots[i].basis.is_equal_approx(rest[i]) and
				visible_base(fx.pivots[i]).distance_to(paths[i][-1])<.006)
		ck(far_ok,"existing distance settling restores the attached rest pose")
		camera.free()
		ck(G.tri_count(plant)<=1140,"catalogue 1140 triangle ceiling")
		print("BROADLEAF_SOURCE seed=",seed," branch_count=",count," triangles=",G.tri_count(plant)," max_branch_root_distance_mm=",1000*max_root_gap," max_petiole_gap_mm=",1000*max_hinge_gap," trunk_tip_y=",trunk[-1].y)
		var args:=OS.get_cmdline_user_args()
		if seed==231 and args.size()==1:
			fx.amp=0;fx._process(10.0)
			var d:=GLTFDocument.new();var st:=GLTFState.new()
			var err:=d.append_from_scene(plant,st)
			if err==OK:err=d.write_to_filesystem(st,args[0])
			ck(err==OK,"native production plant export")
		plant.free()
	print("[BROADLEAF-TRUNK] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

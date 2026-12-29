extends SceneTree
## Reconstruct sweep ring centers from the emitted mesh, not a substitute curve.
const Plants:=preload("res://scripts/props/prop_plant.gd")
const G:=preload("res://scripts/props/props_geo.gd")
var checks:=0
var failed:=0
func _initialize()->void:
	_run.call_deferred()
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failed+=1;print("HANGING_FAIL ",label)

func centers(mesh:MeshInstance3D,sides:int)->PackedVector3Array:
	var a:=mesh.mesh.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if idx.is_empty():
		for k in v.size():idx.append(k)
	# Legacy uses an open profile with sides-1 edges. The new local tube
	# closes the profile and records its authored side count. All rings are
	# recovered by averaging actual triangle vertices, not source paths.
	var closed:=mesh.has_meta("hanging_radial_sides")
	if closed:sides=int(mesh.get_meta("hanging_radial_sides"))
	var loop:=sides if closed else sides-1
	var cap_count:=3*sides if bool(mesh.get_meta("hanging_tip_cap",false)) else 0
	var stride:=6*loop
	var out:=PackedVector3Array()
	for i in range(0,idx.size()-cap_count,stride):
		var start:=Vector3.ZERO;var end:=Vector3.ZERO
		for j in loop:
			# The two triangles share the first corner; UV distinguishes the
			# upper/lower rings even when outward correction changes ordering.
			start+=v[idx[i+j*6]]
			end+=v[idx[i+j*6+1]]
		if not closed:
			start+=v[idx[i+stride-1]]
			end+=v[idx[i+stride-4]]
		if i==0:out.append(mesh.transform*(start/sides))
		out.append(mesh.transform*(end/sides))
	return out

func closed_tube(mesh:MeshInstance3D)->bool:
	if not mesh.has_meta("hanging_radial_sides"):return false
	var ar:=mesh.mesh.surface_get_arrays(0)
	var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var n:PackedVector3Array=ar[Mesh.ARRAY_NORMAL]
	var e:={}
	var keys:={}
	for i in v.size():keys[i]=str(Vector3i((v[i]*1000000.0).round()))
	var good:=true
	for i in range(0,v.size(),3):
		var d:=(v[i+2]-v[i]).cross(v[i+1]-v[i])
		good=good and d.length_squared()>1e-15 and d.normalized().dot((n[i]+n[i+1]+n[i+2]).normalized())>.05
		for edge in [[i,i+1],[i+1,i+2],[i+2,i]]:
			var k:=[keys[edge[0]],keys[edge[1]]];k.sort()
			var key:="|".join(k);e[key]=int(e.get(key,0))+1
	var boundary:=0
	for count:int in e.values():
		if count==1:boundary+=1
		else:good=good and count==2
	var sides:=int(mesh.get_meta("hanging_radial_sides"))
	return good and boundary==sides*(1 if bool(mesh.get_meta("hanging_tip_cap",false)) else 2)

func closest(path:PackedVector3Array,p:Vector3)->float:
	var best:=INF
	for i in range(1,path.size()):
		best=minf(best,Geometry3D.get_closest_point_to_segment(p,path[i-1],path[i]).distance_to(p))
	return best

func shell_radii(shell:MeshInstance3D, pot:Node3D, y:float, theta:float)->PackedFloat32Array:
	var ar:=shell.mesh.surface_get_arrays(0);var v:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
	var ids:PackedInt32Array=ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if ids.is_empty():
		for i in v.size():ids.append(i)
	var o:=Vector3(0,y,0)*1000
	var direction:=Vector3(cos(theta),0,sin(theta))
	var sorted:PackedFloat32Array=[]
	for i in range(0,ids.size(),3):
		var a:Vector3=(pot.transform*shell.transform*v[ids[i]])*1000
		var b:Vector3=(pot.transform*shell.transform*v[ids[i+1]])*1000
		var c:Vector3=(pot.transform*shell.transform*v[ids[i+2]])*1000
		var h:Variant=Geometry3D.ray_intersects_triangle(o,direction,a,b,c)
		if h!=null:sorted.append((h as Vector3).distance_to(o)/1000.0)
	sorted.sort()
	var out:PackedFloat32Array=[]
	for r:float in sorted:
		if out.is_empty() or absf(out[-1]-r)>.00001:out.append(r)
	return out

func actual_leaf_hinge(pivot:Node3D)->Vector3:
	var mesh:=pivot.get_child(0) as MeshInstance3D
	var a:=mesh.mesh.surface_get_arrays(0);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	# The narrow actual visible petiole starts at UV (.5,0). Interpolate the
	# two adjacent width columns (the strip uses 3 subdivisions).
	var left:=Vector3.ZERO;var right:=Vector3.ZERO
	var lu:=-1.0;var ru:=2.0
	for i in v.size():
		if absf(uv[i].y)>.00001:continue
		if uv[i].x<=.5 and uv[i].x>lu:lu=uv[i].x;left=v[i]
		if uv[i].x>=.5 and uv[i].x<ru:ru=uv[i].x;right=v[i]
	var base:=left.lerp(right,(.5-lu)/(ru-lu)) if ru>lu else left
	return pivot.transform*mesh.transform*base

func _run()->void:
	for cfg in [[241,.20,6],[731,.27,5]]:
		var seed:int=cfg[0];var drop:float=cfg[1];var count:int=cfg[2]
		var model:=Plants.plant_hanging({"seed":seed,"drop":drop,"vines":count})
		root.add_child(model)
		var fx:=model.get_node("PlantFx");fx.set_process(false)
		ck(fx.pivots.size()==count*4,"four original wind-driven leaves per vine")
		ck(model.find_children("*","CollisionObject3D",true,false).is_empty(),"no added physics")
		var pot:=model.get_child(3) as Node3D
		var shell:=pot.get_child(0) as MeshInstance3D
		var soil:=pot.get_child(1) as MeshInstance3D
		var rim_ok:=true;var gap:=0.0;var embed:=INF;var round_rope:=true;var round_vine:=true
		for i in 3:
			round_rope=round_rope and closed_tube(model.get_child(i))
			var path:=centers(model.get_child(i),5);var end:=path[-1]
			var r:=Vector2(end.x,end.z).length()
			var theta:=atan2(end.z,end.x)+.001
			var radii:=shell_radii(shell,pot,end.y,theta)
			if radii.size()!=2:rim_ok=false
			else:
				rim_ok=rim_ok and r>radii[0]+.0002 and r<radii[-1]-.0002
				gap=maxf(gap,maxf(radii[0]-r,r-radii[-1]))
				embed=minf(embed,minf(r-radii[0],radii[-1]-r))
		ck(rim_ok,"three rope ends actually enter the solid glazed lip, not empty air")
		var rooted:=true;var aligned:=true;var visible:=true;var above:=true;var outside:=true;var mask_root:=true
		var max_pivot_gap:=0.0;var max_visible_gap:=0.0
		var paths:=[];
		var sv:=pot.transform*soil.transform*soil.mesh.get_aabb()
		for i in count:
			var vine:=model.get_child(4+i*5) as MeshInstance3D
			round_vine=round_vine and closed_tube(vine)
			var path:=centers(vine,4)
			paths.append(path)
			rooted=rooted and sv.has_point(path[0]) and Vector2(path[0].x,path[0].z).length()<sv.size.x*.5-.002
			above=above and path.size()>=5 and path[1].y>pot.position.y+shell.mesh.get_aabb().end.y+.006
			if path.size()>=5:
				for k in range(1,10):
					var pnt:=path[1].lerp(path[2],float(k)/10.0)
					var r:=Vector2(pnt.x,pnt.z).length()
					var theta:=atan2(pnt.z,pnt.x)+.001
					var hits:=shell_radii(shell,pot,pnt.y,theta)
					if hits.size()==2:outside=outside and r>hits[-1]-.0001
			else:outside=false
			for k in 4:
				var p:=fx.pivots[i*4+k] as Node3D
				var g:=closest(path,p.position)
				var h:=closest(path,actual_leaf_hinge(p))
				var mat:StandardMaterial3D=p.get_child(0).get_active_material(0)
				var im:=mat.albedo_texture.get_image()
				mask_root=mask_root and im.get_pixel(im.get_width()/2,0).a>=mat.alpha_scissor_threshold
				aligned=aligned and g<.00005
				visible=visible and h<.0033
				max_pivot_gap=maxf(max_pivot_gap,g);max_visible_gap=maxf(max_visible_gap,h)
		ck(round_rope and round_vine,"closed-sided ropes and vines have outward faces and capped visible tips")
		ck(rooted,"every hanging vine begins inside the actual soil disk")
		ck(above,"every vine arcs above the pot's real rim on its way down")
		ck(outside,"outgoing vine center follows the outside of the actual glazed pot")
		ck(mask_root,"alpha-scissor leaf center is visible at the tested real petiole")
		ck(aligned,"all leaf pivots are attached to actual emitted stem centers")
		ck(visible,"actual visible petiole center is within the stem radius")
		var rest:Array[Basis]=[]
		for p:Node3D in fx.pivots:rest.append(p.basis)
		var camera:=Camera3D.new();root.add_child(camera);camera.current=true;camera.position=Vector3(0,0,2)
		fx._process(.6);fx._process(.4)
		var moves:=false
		for i in fx.pivots.size():
			moves=moves or not fx.pivots[i].basis.is_equal_approx(rest[i])
		ck(moves,"real nearby foliage motion still runs")
		var moving_ok:=true;var moving_gap:=0.0
		for i in count:
			for k in 4:
				var h:=closest(paths[i],actual_leaf_hinge(fx.pivots[i*4+k]))
				moving_gap=maxf(moving_gap,h)
				moving_ok=moving_ok and h<.0033
		ck(moving_ok,"animated leaves remain connected when they sway")
		camera.position=Vector3(0,0,20)
		fx._process(.1);fx._process(.1)
		var distant_ok:=true
		for i in fx.pivots.size():
			var pp:Node3D=fx.pivots[i]
			distant_ok=distant_ok and (pp.basis.is_equal_approx(rest[i]) and
				closest(paths[floori(float(i)/4)],actual_leaf_hinge(pp))<.0033)
		ck(distant_ok,"existing camera-distance rest preserves the connected hinges")
		camera.free()
		ck(G.tri_count(model)<=1350,"whole decorative plant remains within original 1350 triangle budget")
		print("HANGING_SOURCE seed=",seed," triangles=",G.tri_count(model)," rope_gap_mm=",gap*1000," min_rope_embed_mm=",embed*1000," largest_pivot_gap_mm=",max_pivot_gap*1000," largest_petiole_gap_mm=",max_visible_gap*1000," windy_gap_mm=",moving_gap*1000)
		var args:=OS.get_cmdline_user_args()
		if seed==241 and args.size()==1:
			fx.amp=0;fx._process(10.0)
			var doc:=GLTFDocument.new();var st:=GLTFState.new()
			var err:=doc.append_from_scene(model,st)
			if err==OK:err=doc.write_to_filesystem(st,args[0])
			ck(err==OK,"native hanging plant export")
		model.free()
	print("[HANGING-ATTACHMENTS] checks=%d failed=%d"%[checks,failed]);quit(int(failed>0))

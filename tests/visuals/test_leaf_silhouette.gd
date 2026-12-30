extends SceneTree
## Inspect real production leaf material pixels at its actual alpha cutoff and UVs.
const Mat=preload("res://scripts/props/props_mat.gd")
const Tex=preload("res://scripts/props/props_tex.gd")
const Plant=preload("res://scripts/props/prop_plant.gd")
var checks:=0
var failed:=0
func _ok(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed+=1;print("LEAF_FAIL ",label)
func _initialize()->void:_run.call_deferred()
func _width(im:Image,y:int,cut:float)->int:
	var total:=0
	for x in im.get_width():
		if im.get_pixel(x,y).a>=cut:total+=1
	return total
func _internal_slits(im:Image,x:int,cut:float)->Array[float]:
	var start:=-1
	var out:Array[float]=[]
	for y in im.get_height():
		if im.get_pixel(x,y).a<cut:
			if start<0:start=y
		elif start>=0:
			if start>0 and y-start>=2:out.append((start+y-1)/2.)
			start=-1
	return out
func _enclosed_windows(im:Image,cut:float)->int:
	var n:=im.get_width();var h:=im.get_height();var seen:=PackedByteArray();seen.resize(n*h)
	var holes:=0
	for y in h:
		for x in n:
			var first:=y*n+x
			if seen[first] or im.get_pixel(x,y).a>=cut:continue
			var queue:Array[int]=[first];seen[first]=1;var touches:=false;var head:=0
			while head<queue.size():
				var at:=queue[head];head+=1
				var col:=at%n;var row:=floori(float(at)/n)
				if col==0 or col==n-1 or row==0 or row==h-1:touches=true
				for off in [Vector2i(-1,0),Vector2i(1,0),Vector2i(0,-1),Vector2i(0,1)]:
					var q:=Vector2i(col,row)+(off as Vector2i)
					if q.x<0 or q.x>=n or q.y<0 or q.y>=h:continue
					var j:=q.y*n+q.x
					if seen[j] or im.get_pixel(q.x,q.y).a>=cut:continue
					seen[j]=1;queue.append(j)
			if not touches and queue.size()>=6:holes+=1
	return holes
func _run()->void:
	for kind in ["broad","monstera"]:
		var params:={"kind":kind,"color":Color(.12,.34,.14),"seed":235,"size":128}
		var mat:=Mat.surface("leaf",params) as StandardMaterial3D
		_ok(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and mat.cull_mode==BaseMaterial3D.CULL_DISABLED,"original double-sided cutout "+kind)
		var im:=mat.albedo_texture.get_image()
		var nm:=mat.normal_texture.get_image()
		_ok(im!=null and nm!=null and im.has_mipmaps() and nm.has_mipmaps(),"both texture mip chains "+kind)
		var cut:=mat.alpha_scissor_threshold
		var mid:=0
		for y in range(32,90):mid=maxi(mid,_width(im,y,cut))
		_ok(mid>=86,"leaf blade retains its broad body "+kind)
		_ok(_width(im,0,cut)<=12 and _width(im,4,cut)<mid*.5,"petiole joins a narrow basal edge, not a rectangular face "+kind)
		_ok(_width(im,127,cut)<=9,"apical end pinches to a tip "+kind)
		var connected:=true
		for y in range(5,121):
			if im.get_pixel(64,y).a<cut:connected=false
		_ok(connected,"midrib stays visibly continuous "+kind)
		_ok(_enclosed_windows(im,cut)==(2 if kind=="monstera" else 0),"enclosed leaf windows are species-specific "+kind)
		var image2:=Mat.surface("leaf",params) as StandardMaterial3D
		_ok(image2==mat and image2.albedo_texture==mat.albedo_texture,"shared cache still reusable "+kind)
		var key:="leaf|%s|%s|235|128"%[kind,(params.color as Color).to_html()]
		_ok(not Tex._path(key,"albedo").ends_with(key.md5_text()+".albedo.res") and not Tex._path(key,"normal").ends_with(key.md5_text()+".normal-height2.res"),"old silhouette and old normals cannot mask the correction "+kind)
		if kind=="monstera":
			var inner:=_internal_slits(im,95,cut)
			var outer:=_internal_slits(im,107,cut)
			var shifted:=0
			for c in inner:
				var best:=200.
				for d in outer:best=minf(best,absf(c-d))
				if best>=2.0 and best<=13.0:shifted+=1
			_ok(inner.size()>=2 and outer.size()>=2,"at least two edge splits both reach the interior")
			_ok(shifted>=2,"at least two split centres travel obliquely instead of forming horizontal steps")
			var different:=0
			for y in range(12,119):
				for x in range(1,63):
					if (im.get_pixel(x,y).a>=cut)!=(im.get_pixel(128-x,y).a>=cut):different+=1
			_ok(different>=110,"left and right cutouts are not a mirrored comb")
			print("[LEAF-SLITS] inner=",inner," outer=",outer," shifted=",shifted," distinct=",different)
	var narrow:="leaf|blade|597312ff|235|128"
	_ok(Tex._path(narrow,"albedo").ends_with(narrow.md5_text()+".albedo.res") and Tex._path(narrow,"normal").ends_with(narrow.md5_text()+".normal-height2.res"),"unmodified sword-leaf cache remains reusable")
	var actual:=Plant.plant_broadleaf({"amp":0.0,"seed":231});root.add_child(actual)
	var coherent:=0
	for node in actual.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D;var mat:=mi.get_active_material(0) as StandardMaterial3D
		if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:continue
		var a:=mi.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
		var base_max:=-INF;var tip_min:=INF
		for i in v.size():
			if uv[i].y<=.001:base_max=maxf(base_max,v[i].y)
			if uv[i].y>=.999:tip_min=minf(tip_min,v[i].y)
		if is_finite(base_max) and is_finite(tip_min) and tip_min>base_max+.05:coherent+=1
	_ok(coherent==13,"all real potted leaves attach at V=0 and extend toward V=1")
	actual.free()
	print("[LEAF-SILHOUETTE] checks=%d failed=%d"%[checks,failed])
	quit(1 if failed else 0)

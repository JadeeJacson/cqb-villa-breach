extends RefCounted
## Static, wall-mounted cloth appearance for the existing decor curtain.
## Only replaces its visual mesh after the wall connection is established.
## No collision, animation/physics updates, or changes to source transforms.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const WIDTH := 3.2
const HEIGHT := 3.0
const X_STEPS := 64
const Y_STEPS := 8
const FOLDS := 8
const MAX_BRACKET_DEPTH := 0.16
const VERSION := "site-folded-curtain-v1"

static func enabled() -> bool:
	return OS.get_environment("CQB_SITE_FOLDED_CURTAINS") != "0"

## Wall support is computed in the source site's coordinate system, not
## guessed from the room label. The original mount faces +Z into its room.
## Limit to cardinal yaw 0/180 and one continuous solid wall behind it.
static func support_depth(record: Dictionary, geometry: Dictionary) -> float:
	var pos: Array = record.get("position",[])
	if pos.size() != 3:
		return -1.0
	var yaw := fposmod(float(record.get("yaw_deg",0)),360.0)
	if not (is_zero_approx(yaw) or is_equal_approx(yaw,180.0)):
		return -1.0
	var direction := 1.0 if is_zero_approx(yaw) else -1.0
	var gaps: Array[float] = []
	for wall: Dictionary in geometry.get("walls",[]):
		if wall.get("part","") != "wall":
			continue
		var mn: Array = wall.min
		var mx: Array = wall.max
		if mn[0] > pos[0]-WIDTH*.5 or mx[0] < pos[0]+WIDTH*.5:
			continue
		if mn[1] > pos[1]+HEIGHT-.10 or mx[1] < pos[1]+HEIGHT:
			continue
		var face: float = mx[2] if direction>0 else mn[2]
		var gap: float = (pos[2]-face)*direction
		if gap >= .085 and gap <= MAX_BRACKET_DEPTH:
			gaps.append(gap)
	# Ambiguous overlapping wall connections or no wall: keep authored boxes.
	if gaps.size() != 1:
		return -1.0
	return snappedf(gaps[0],.001)

static func _point(u: float, v: float) -> Vector3:
	# v=1 is the fixed top; bottom has a short irregular hem above floor.
	# Small variation across height avoids the look of identical rigid bars.
	var x := (u-.5)*WIDTH
	var hem := .016+.007*(1.0+cos(TAU*FOLDS*u))
	var y := lerpf(hem,HEIGHT,v)
	var phase := TAU*FOLDS*u+.12*sin(PI*v)*sin(TAU*u)
	var amplitude := .040+.012*(1.0-v)
	var z := .022+amplitude*cos(phase)
	return Vector3(x,y,z)

static func _add_vertex(tool: SurfaceTool,u: float,v: float) -> void:
	# UV coordinates in metres, so the shared scan's metre scale controls
	# weave size. They remain attached to the cloth, not world coordinates.
	tool.set_uv(Vector2(u*WIDTH,v*HEIGHT))
	tool.add_vertex(_point(u,v))

static func make_mesh(depth: float, cloth: Material, mount: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if depth < .085 or depth > MAX_BRACKET_DEPTH:
		return mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for ix in X_STEPS:
		var u0 := float(ix)/X_STEPS
		var u1 := float(ix+1)/X_STEPS
		for iy in Y_STEPS:
			var v0 := float(iy)/Y_STEPS
			var v1 := float(iy+1)/Y_STEPS
			# Godot clockwise front winding, view from the room (+Z).
			for uv: Vector2 in [Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v0),Vector2(u1,v0),Vector2(u0,v1),Vector2(u1,v1)]:
				_add_vertex(tool,uv.x,uv.y)
	tool.index()
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(cloth)
	tool.commit(mesh)
	# Concealed wall fixings, not a floating crossbar or invented ceiling
	# rod. Each 45mm bracket starts 2mm inside the measured solid wall,
	# reaches the top pleat near y=2.96m, and never extends past the old
	# visual envelope on the room-facing side.
	var supports := SurfaceTool.new()
	supports.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rear := -depth-.002
	var front := .063
	for x in [-1.2,0.0,1.2]:
		var box := BoxMesh.new()
		box.size = Vector3(.045,.055,front-rear)
		supports.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(x,HEIGHT-.04,(rear+front)*.5)))
	supports.set_material(mount)
	supports.commit(mesh)
	return mesh

static func _old_visual(node: Node3D) -> MeshInstance3D:
	# Fail closed if a future asset turns into a physical, composite, or
	# custom imported model. Only the known legacy decor Visual is eligible.
	if node.get_class() != "Node3D" or node.get_meta("prop_kind","") != "curtain_black" or node.get_child_count()!=1:
		return null
	var visual := node.get_node_or_null("Visual") as MeshInstance3D
	if visual == null or not visual.transform.is_equal_approx(Transform3D.IDENTITY) or visual.mesh == null:
		return null
	var box: AABB = visual.mesh.get_aabb()
	if not box.position.is_equal_approx(Vector3(-1.6,0,-.035)) or not box.size.is_equal_approx(Vector3(3.2,3.0,.115)):
		return null
	return visual

static func install(by_id: Dictionary, records: Array, geometry: Dictionary) -> Dictionary:
	var result := {"profile":VERSION,"matched":0,"replaced":0,"fallback":0,"unique_meshes":0,"triangles":0}
	if not enabled():
		return {}
	var meshes := {}
	var cloth: StandardMaterial3D
	var mount: StandardMaterial3D
	for rec: Dictionary in records:
		if rec.get("kind","") != "curtain_black" or rec.get("tier","") != "decor":
			continue
		result.matched += 1
		var node := by_id.get(rec.id) as Node3D
		var depth := support_depth(rec,geometry)
		var visual := _old_visual(node) if node != null else null
		if visual == null or depth < 0:
			result.fallback += 1
			continue
		if cloth == null:
			cloth = StandardMaterial3D.new()
			Surfaces.finish(cloth,"fabric",.38,Color("#3d4049"),.96,0.0,false)
			cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
			cloth.normal_scale = .42
			mount = StandardMaterial3D.new()
			mount.albedo_color = Color("#34383b")
			mount.roughness = .91
		if not meshes.has(depth):
			meshes[depth] = make_mesh(depth,cloth,mount)
		var mesh: ArrayMesh = meshes[depth]
		visual.mesh = mesh
		result.replaced += 1
		result.triangles += mesh.get_faces().size()/3
	result.unique_meshes = meshes.size()
	return result

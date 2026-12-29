extends RefCounted
## Visual-only material and reflection budget. No geometry, collision, navigation,
## actor or persistence changes. The branch defaults to this candidate; the
## original materials remain available via CQB_MALL_LEGACY_LOOK=1.
const Surfaces := preload("res://scripts/world/materials/realistic_surfaces.gd")
const MAX_PROBES := 4
const VERSION := "mall-pbr-v1"
const FINISH_V2 := "mall-pbr-v2"

static func enabled() -> bool:
	return OS.get_environment("CQB_MALL_LEGACY_LOOK") != "1"

static func finish_v2_enabled() -> bool:
	return OS.get_environment("CQB_MALL_FINISH_V2") != "0"

static func install_structure(materials: Dictionary, finish_v2 := false) -> void:
	var wall := Surfaces.architecture(0)
	var slab := Surfaces.architecture(1,finish_v2)
	materials["wall_ext"] = wall
	materials["wall_int"] = wall
	materials["slab"] = slab
	materials["stair"] = slab
	materials["roof"] = Surfaces.architecture(2)
	var metal := Surfaces.solid("steel", 0.75, Color("#a1a9ad"), 0.72, 1.0)
	materials["rail"] = metal
	materials["frame"] = metal
	# Existing glass, door builders, penetration metadata and colliders untouched.

## Painted metal is a dielectric coating, not bare reflective steel. Reuse
## the existing fine plaster scan as a micro-surface approximation, not a new
## painted-metal scan. Use a uniform roughness, avoiding unnecessary ORM
## samples on the broadly uniform coating. Colour and normal remain textured.
static func _painted_finish(material: StandardMaterial3D, tint: Color, roughness: float) -> void:
	Surfaces.finish(material,"plaster",0.8,tint,roughness,0.0)
	material.normal_scale = 0.22
	material.roughness_texture = null
	material.ao_enabled = false
	material.ao_texture = null

static func dress_material(material: StandardMaterial3D, key: String, finish_v2 := false) -> void:
	if finish_v2:
		if key == "metal_dark":
			_painted_finish(material,Color("#74828a"),0.84)
			return
		if key == "ceiling_panel":
			# Separate a large matte suspended panel from shelf/casing metal.
			_painted_finish(material,Color("#a3aaa9"),0.92)
			return
	match key:
		"metal":
			Surfaces.finish(material, "steel", 0.65, Color("#c7cbce"), 0.82, 1.0)
		"metal_dark":
			Surfaces.finish(material, "steel", 0.65, Color("#56616a"), 0.92, 1.0)
		"black":
			Surfaces.finish(material, "plaster", 0.4, Color("#262a30"), 0.90, 0.0)
		"white":
			Surfaces.finish(material, "plaster", 0.55, Color("#e5dfd4"), 0.82, 0.0)
		"beige":
			Surfaces.finish(material, "plaster", 0.55, Color("#c9bba5"), 0.86, 0.0)
		"wood_light":
			Surfaces.finish(material, "wood", 0.82, Color("#fff0d6"), 0.72, 0.0)
		"wood_dark":
			Surfaces.finish(material, "wood", 0.82, Color("#9d8872"), 0.79, 0.0)
		"fabric_dark":
			Surfaces.finish(material, "fabric", 0.36, Color("#566c77"), 1.0, 0.0)
		"cardboard":
			Surfaces.finish(material, "cardboard", 0.55, Color("#c1a789"), 1.0, 0.0)
		"red":
			Surfaces.finish(material, "plaster", 0.45, Color("#b75a48"), 0.82, 0.0)
		"glass":
			# Preserve this legacy fixture's opacity/visibility. Structural windows
			# have their own transparent material and are not altered here.
			material.roughness = 0.19
		"screen_blue":
			material.roughness = 0.31
			material.emission_enabled = true
			material.emission = Color("#244d66")
			material.emission_energy_multiplier = 0.12
		_:
			# Intentional emissive signage, foliage, and floor identity tint remain
			# their author-defined colors. Imported glTF PBR assets remain untouched.
			pass

static func tune_environment(environment: Environment) -> void:
	# More restrained tone and contact shading; the existing graphics settings
	# layer owns quality overrides. Do not enable SSR, GI, or fog behind its back.
	environment.ssao_radius = 0.68
	environment.ssao_intensity = 1.20
	environment.glow_intensity = 0.32
	environment.glow_bloom = 0.025

static func install_probes(world: Node3D, level: Dictionary) -> int:
	# One bounded, static, box-projected probe per floor, centered in the gallery
	# rather than a new camera/viewport per reflective surface. No realtime updates,
	# no extra shadow-casting lights. Real GPU cost still needs local profiling.
	var existing := world.get_node_or_null("MallPbrProbes")
	if existing != null:
		return existing.get_child_count()
	var holder := Node3D.new()
	holder.name = "MallPbrProbes"
	world.add_child(holder)
	var floors: Array = level.get("floors", [])
	for index in mini(floors.size(), MAX_PROBES):
		var floor: Dictionary = floors[index]
		var elevation: float = float(floor["elevation"])
		var probe := ReflectionProbe.new()
		probe.name = "GalleryReflection_" + String(floor["id"])
		probe.position = Vector3(0, elevation + 1.75, 0)
		probe.size = Vector3(25.0, 3.4, 19.0)
		probe.max_distance = 32.0
		probe.box_projection = true
		probe.interior = true
		probe.enable_shadows = false
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		holder.add_child(probe)
	return holder.get_child_count()

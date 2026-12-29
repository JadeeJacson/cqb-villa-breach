extends RefCounted
## Architectural set dressing for the isolated visual laboratory. No gameplay dependencies.

static func emission(color: Color, strength: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.32
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = strength
	return material

static func box(lab: Node3D, label: String, pos: Vector3, size: Vector3, mat: Material, collision := false) -> MeshInstance3D:
	return lab._box(label, pos, size, mat, collision)

static func cylinder(lab: Node3D, label: String, pos: Vector3, top: float, bottom: float, height: float, mat: Material, collision := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 48
	var sample := MeshInstance3D.new()
	sample.name = label
	sample.mesh = mesh
	sample.material_override = mat
	if collision:
		var body := StaticBody3D.new()
		body.name = label + "Body"
		body.position = pos
		lab.add_child(body)
		var shape := CylinderShape3D.new()
		shape.radius = maxf(top, bottom)
		shape.height = height
		var col := CollisionShape3D.new()
		col.shape = shape
		body.add_child(col)
		body.add_child(sample)
	else:
		sample.position = pos
		lab.add_child(sample)
	return sample

static func label3d(lab: Node3D, label: String, text: String, pos: Vector3, size: int, scale_px: float, tint: Color, angle := 0.0) -> Label3D:
	var node := Label3D.new()
	node.name = label
	node.text = text
	node.font_size = size
	node.pixel_size = scale_px
	node.modulate = tint
	node.outline_size = 0
	node.position = pos
	node.rotation.y = angle
	node.no_depth_test = false
	lab.add_child(node)
	return node

static func shell(lab: Node3D) -> void:
	var shell_mat: StandardMaterial3D = lab._material(Color("#626a70"), 0.88)
	var charcoal: StandardMaterial3D = lab._material(Color("#263039"), 0.57, 0.18)
	var black_metal: StandardMaterial3D = lab._material(Color("#252e34"), 0.35, 0.8)
	var brushed: StandardMaterial3D = lab._material(Color("#8b9295"), 0.36, 0.9)
	var brass: StandardMaterial3D = lab._material(Color("#ba9a66"), 0.32, 0.8)
	var ceiling: StandardMaterial3D = lab._material(Color("#343d44"), 0.86)
	var lane: StandardMaterial3D = lab._material(Color("#303b42"), 0.30, 0.25)
	# Physical scan maps even on the small surfaces that otherwise read as a white model.
	lab.register_shared_finish(shell_mat,"plaster",1.0,Color("#abb2b6"),0.90,0.0)
	lab.register_shared_finish(charcoal,"plaster",0.5,Color("#3c474d"),0.88,0.0)
	lab.register_shared_finish(black_metal,"steel",0.6,Color("#65717a"),0.85,1.0)
	lab.register_shared_finish(brushed,"steel",0.6,Color("#d4d8da"),0.70,1.0)
	lab.register_shared_finish(brass,"steel",0.45,Color("#d9b77a"),0.70,1.0)
	lab.register_shared_finish(ceiling,"plaster",0.65,Color("#777e83"),0.94,0.0)
	lab.register_shared_finish(lane,"tile",0.9,Color("#626d74"),0.78,0.0)
	var light_warm := emission(Color("#fff0d7"), 3.0)
	var light_edge := emission(Color("#ffba66"), 1.3)
	var light_cool := emission(Color("#a1d7e9"), 1.2)
	box(lab,"Floor",Vector3(0,-0.1,0),Vector3(10,0.2,14),lab.floor_material,true)
	box(lab,"BackShell",Vector3(0,1.9,-7),Vector3(10,3.8,0.2),shell_mat,true)
	box(lab,"FrontShell",Vector3(0,1.9,7),Vector3(10,3.8,0.2),shell_mat,true)
	box(lab,"Ceiling",Vector3(0,3.85,0),Vector3(10,0.2,14),ceiling,true)
	# Signals and trim are flush, deliberately non-colliding.
	box(lab,"InspectionLane",Vector3(0,0.006,1.2),Vector3(1.8,0.012,10.8),lane)
	for side in [-1,1]:
		box(lab,"SideShell",Vector3(side*5,1.9,0),Vector3(0.2,3.8,14),shell_mat,true)
		box(lab,"FloorInlay",Vector3(side*0.92,0.014,1.2),Vector3(0.025,0.01,10.8),brass)
		box(lab,"Dado",Vector3(side*4.86,0.30,0),Vector3(0.13,0.60,13.8),charcoal)
		box(lab,"DadoCap",Vector3(side*4.78,0.62,0),Vector3(0.10,0.035,13.8),brushed)
		box(lab,"CoveHousing",Vector3(side*4.52,3.52,0),Vector3(0.72,0.27,13.6),black_metal)
		box(lab,"CoveStrip",Vector3(side*4.23,3.37,0),Vector3(0.07,0.025,13.4),light_warm)
		# Separate inset wood veneer modules and black reveal joints instead of one giant wall texture.
		for panel_index in 5:
			var z := -5.4 + float(panel_index)*2.7
			box(lab,"PanelReveal",Vector3(side*4.86,1.92,z),Vector3(0.13,2.57,2.68),black_metal)
			box(lab,"WoodPanel",Vector3(side*4.76,1.92,z),Vector3(0.10,2.44,2.53),lab.wall_material)
			box(lab,"PanelChannel",Vector3(side*4.68,1.92,z-1.28),Vector3(0.055,2.52,0.045),brushed)
		# Low-frequency architectural accent, no extra shadow-casting sources.
		box(lab,"BaseAccent",Vector3(side*4.77,0.12,-2.2),Vector3(0.025,0.03,2.1),light_edge)
		# Ribbed steel service panel at the entry; scan maps applied by the lab when present.
		box(lab,"ServicePanel",Vector3(side*4.65,1.78,4.7),Vector3(0.12,2.0,1.65),lab.metal_material)
		for grille_index in 6:
			box(lab,"VentSlat",Vector3(side*4.57,1.23+float(grille_index)*0.13,4.7),Vector3(0.04,0.035,1.21),black_metal)
		# Back wall side niches surround the mirror.
		box(lab,"RearInset",Vector3(side*3.80,1.93,-6.82),Vector3(1.90,3.48,0.16),black_metal)
		box(lab,"RearVeneer",Vector3(side*3.80,1.93,-6.70),Vector3(1.70,3.23,0.09),lab.wall_material)
		box(lab,"RearAccent",Vector3(side*2.93,1.86,-6.62),Vector3(0.045,2.64,0.045),light_cool)
		label3d(lab,"RearMark", "0%d" % (1 if side < 0 else 2),Vector3(side*3.8,2.92,-6.63),56,0.005,Color("#dae2e5"))
	# Ceiling fixture bodies, screen-quality highlights and broad diffusers.
	for z in [-4.5,0.0,4.5]:
		box(lab,"CeilingBeam",Vector3(0,3.66,z),Vector3(8.6,0.25,0.48),black_metal)
		box(lab,"DiffuserFrame",Vector3(0,3.49,z),Vector3(4.05,0.12,0.24),brushed)
		box(lab,"Diffuser",Vector3(0,3.415,z),Vector3(3.90,0.035,0.16),light_warm)
		lab._light(Vector3(0,3.13,z),Color("#fff0db"),3.7,7.0)
	# Long ceiling ventilation ribs provide small-scale depth.
	for side in [-1,1]:
		for longitudinal in [-2.2,2.2]:
			box(lab,"CeilingDuct",Vector3(side*2.85,3.66,longitudinal),Vector3(0.48,0.18,3.60),charcoal)
			for rib_index in 12:
				box(lab,"DuctRib",Vector3(side*2.85,3.55,longitudinal-1.55+float(rib_index)*0.28),Vector3(0.51,0.04,0.055),brushed)
	lab._light(Vector3(-4,2.45,-4.6),Color("#a6d9ff"),1.3,4.5)
	lab._light(Vector3(4,2.45,-4.6),Color("#d0e6ff"),1.1,4.5)
	lab._light(Vector3(-3.7,2.8,3),Color("#ffd1a0"),0.75,4.0,false)
	lab._light(Vector3(3.7,2.8,3),Color("#ffd1a0"),0.75,4.0,false)
	# Mirror header, frame and data plates. Mirror itself is the upstream viewport.
	box(lab,"RearHeader",Vector3(0,3.43,-6.80),Vector3(5.15,0.46,0.18),charcoal)
	label3d(lab,"GalleryTitle","VILLA BREACH  /  SURFACE LAB",Vector3(0,3.43,-6.69),42,0.0038,Color("#e1e7e9"))
	box(lab,"MirrorBacking",Vector3(0,1.92,-6.81),Vector3(5.04,2.64,0.14),black_metal,true)
	for side in [-1,1]:
		box(lab,"MirrorVerticalBezel",Vector3(side*2.48,1.92,-6.68),Vector3(0.08,2.62,0.10),brushed)
		box(lab,"MirrorHorizontalBezel",Vector3(0,1.92+side*1.30,-6.68),Vector3(5.0,0.065,0.11),brushed)
	box(lab,"MirrorLowerShelf",Vector3(0,0.54,-6.48),Vector3(5.06,0.12,0.38),black_metal)
	label3d(lab,"MirrorPlate","PLANAR  /  SCREEN SPACE  /  PROBE",Vector3(0,0.47,-6.275),32,0.003,Color("#c9d4d8"))
	# Floor strip labels are physically in the scene, not painted onto a screenshot.
	box(lab,"PhysicsSignPanel",Vector3(3.50,1.94,2.73),Vector3(1.78,0.24,0.05),black_metal)
	label3d(lab,"BayLabel","PHYSICS  /  03",Vector3(3.50,1.94,2.76),38,0.004,Color("#dbe3e4"))
	for support in [-1,1]:
		box(lab,"BenchSignPost",Vector3(3.5+float(support)*0.79,1.40,2.72),Vector3(0.04,1.0,0.04),brushed)
	box(lab,"FabricSignPanel",Vector3(-3.50,2.63,2.11),Vector3(1.78,0.25,0.04),black_metal)
	label3d(lab,"ClothLabel","SOFT BODY  /  04",Vector3(-3.50,2.63,2.14),38,0.004,Color("#dbe3e4"))

static func displays(lab: Node3D) -> void:
	var base: StandardMaterial3D = lab._material(Color("#34444b"),0.42,0.35)
	var rim: StandardMaterial3D = lab._material(Color("#a5a7a7"),0.24,0.95)
	var matte: StandardMaterial3D = lab._material(Color("#252c32"),0.62)
	lab.register_shared_finish(base,"steel",0.65,Color("#6c858e"),0.84,1.0)
	lab.register_shared_finish(rim,"steel",0.52,Color("#bfc6c9"),0.70,1.0)
	lab.register_shared_finish(matte,"plaster",0.48,Color("#41484d"),0.88,0.0)
	var edge := emission(Color("#eeb36f"),0.7)
	var samples := [
		{"title":"01  POLISHED", "color":Color("#c3cbd0"),"metal":1.0,"rough":0.06},
		{"title":"02  BRUSHED", "color":Color("#b6b5aa"),"metal":1.0,"rough":0.32},
		{"title":"03  CERAMIC", "color":Color("#e6dfd3"),"metal":0.0,"rough":0.20},
		{"title":"04  MATTE", "color":Color("#c19a70"),"metal":0.0,"rough":0.78},
	]
	for index in samples.size():
		var sample: Dictionary = samples[index]
		var x := -3.54+float(index)*2.36
		var pos := Vector3(x,0,-3.5)
		# Tapered rings give the pedestal real beveled highlights.
		cylinder(lab,"PedestalFoot",pos+Vector3(0,0.055,0),0.51,0.55,0.11,matte,true)
		cylinder(lab,"Pedestal",pos+Vector3(0,0.45,0),0.46,0.49,0.72,base,true)
		cylinder(lab,"EdgeBand",pos+Vector3(0,0.83,0),0.50,0.49,0.045,rim)
		cylinder(lab,"PlinthCap",pos+Vector3(0,0.875,0),0.45,0.49,0.06,matte)
		cylinder(lab,"AccentRing",pos+Vector3(0,0.10,0),0.515,0.515,0.015,edge)
		lab._sphere(pos+Vector3(0,1.28,0),lab._material(sample.color,sample.rough,sample.metal),0.36)
		box(lab,"NamePlate",pos+Vector3(0,0.52,0.51),Vector3(0.80,0.18,0.04),matte)
		label3d(lab,"SampleLabel",sample.title,pos+Vector3(0,0.52,0.537),34,0.0025,Color("#eddfc9"))
	# An asymmetric central sample moves through the reflection.
	lab.moving_sample=lab._sphere(Vector3(1.4,1.62,-5.45),lab._material(Color("#c17c46"),0.17,0.86),0.23)
	# Real table surface with an underframe instead of a full block placeholder.
	box(lab,"WorkbenchTop",Vector3(3.5,0.86,2.2),Vector3(2.0,0.13,1.15),rim,true)
	box(lab,"WorkbenchMat",Vector3(3.5,0.939,2.2),Vector3(1.84,0.025,0.98),matte,true)
	for dx in [-0.82,0.82]:
		for dz in [-0.41,0.41]:
			box(lab,"BenchLeg",Vector3(3.5+dx,0.40,2.2+dz),Vector3(0.085,0.80,0.085),base,true)
	box(lab,"BenchShelf",Vector3(3.5,0.21,2.2),Vector3(1.76,0.065,0.94),base)
	# An open frame for the pinned fabric experiment.
	for dx in [-0.88,0.88]:
		box(lab,"FabricStand",Vector3(-3.50+dx,1.36,2.15),Vector3(0.075,2.70,0.10),base,true)
		box(lab,"FabricFoot",Vector3(-3.50+dx,0.065,2.15),Vector3(0.42,0.13,0.64),matte,true)
	box(lab,"FabricRail",Vector3(-3.50,2.42,2.15),Vector3(1.84,0.07,0.10),rim)

extends RefCounted
## Distant estate landscape, not new walkable terrain. Near ground stays below
## the entire B1 foundation; no collision/navigation/lights, scene fog or GI edits.
const HALF_EXTENT:=180.0
const STEP:=8.0
static func _height(x: float,z: float) -> float:
    var distance:=Vector2(x,z).length()
    var rise:=smoothstep(28.0,105.0,distance)
    var ridge:=3.8+3.2*sin(x*.037+z*.011)+2.1*cos(z*.041-x*.017)
    return -6.5+rise*ridge+smoothstep(95.0,180.0,distance)*4.0
static func _vertex(x: float,z: float) -> Vector3:
    return Vector3(x,_height(x,z),z)
static func apply(sample: Dictionary) -> Dictionary:
    var root:=Node3D.new()
    root.name="DistantEstateContext"
    root.set_meta("non_playable_context",true)
    sample.root.add_child(root)
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var triangles:=0
    for ix in 45:
        for iz in 45:
            var x: float=-HALF_EXTENT+ix*STEP
            var z: float=-HALF_EXTENT+iz*STEP
            # A continuous valley below B1, not a disconnected ring/black void.
            var a:=_vertex(x,z)
            var b:=_vertex(x+STEP,z)
            var c:=_vertex(x+STEP,z+STEP)
            var d:=_vertex(x,z+STEP)
            for point in [a,b,c,a,c,d]:
                surface.set_uv(Vector2(point.x,point.z)*.04)
                surface.add_vertex(point)
            triangles+=2
    surface.generate_normals()
    var mesh:=MeshInstance3D.new()
    mesh.name="EstateTerrain"
    mesh.mesh=surface.commit()
    var material:=StandardMaterial3D.new()
    material.resource_name="Villa_Distant_Estate_Ground"
    material.albedo_color=Color("7b897a")
    material.roughness=1.0
    material.cull_mode=BaseMaterial3D.CULL_BACK
    var noise:=FastNoiseLite.new()
    noise.seed=20261018
    noise.frequency=.1
    var texture:=NoiseTexture2D.new()
    texture.width=128
    texture.height=128
    texture.noise=noise
    var ramp:=Gradient.new()
    ramp.colors=PackedColorArray([Color(.72,.76,.70),Color(.95,.97,.92)])
    texture.color_ramp=ramp
    material.albedo_texture=texture
    mesh.material_override=material
    # Proper upward-facing PBR terrain receives the unchanged night ambient.
    # No unshaded/emission workaround, inspection light or artificial indoor fill.
    mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(mesh)
    # Break up the horizon with sparsely grouped original low-poly vegetation.
    var foliage:=StandardMaterial3D.new()
    foliage.resource_name="Villa_Distant_Canopy"
    foliage.albedo_color=Color("364b42")
    foliage.roughness=1.0
    var trunk:=StandardMaterial3D.new()
    trunk.albedo_color=Color("45483d")
    var random:=RandomNumberGenerator.new()
    random.seed=20261018
    for index in 32:
        var angle: float=TAU*index/32.0+random.randf_range(-.025,.025)
        var radius:=random.randf_range(45.0,100.0)
        var x:=cos(angle)*radius
        var z:=sin(angle)*radius
        var tree:=Node3D.new()
        tree.name="HorizonTree_%02d"%index
        tree.position=_vertex(x,z)
        var height:=random.randf_range(4.0,7.0)
        var stem:=MeshInstance3D.new()
        var cylinder:=CylinderMesh.new()
        cylinder.top_radius=.12
        cylinder.bottom_radius=.23
        cylinder.height=height*.7
        cylinder.radial_segments=6
        cylinder.rings=0
        stem.mesh=cylinder
        stem.position.y=height*.35
        stem.material_override=trunk
        stem.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        tree.add_child(stem)
        for tier in 3:
            var crown:=MeshInstance3D.new()
            var cone:=CylinderMesh.new()
            cone.top_radius=.15
            cone.bottom_radius=height*(.30-tier*.045)
            cone.height=height*.5
            cone.radial_segments=9
            cone.rings=0
            crown.mesh=cone
            crown.position.y=height*(.44+tier*.19)
            crown.material_override=foliage
            crown.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            tree.add_child(crown)
        root.add_child(tree)
    var total_triangles:=triangles
    for part in root.find_children("*","MeshInstance3D",true,false):
        if part==mesh:continue
        var arrays: Array=part.mesh.get_mesh_arrays()
        var count: int=arrays[Mesh.ARRAY_INDEX].size()
        if count==0:count=arrays[Mesh.ARRAY_VERTEX].size()
        total_triangles+=count/3
    return {"root":root,"terrain_triangles":triangles,"triangles":total_triangles,"trees":32,"new_collision":0,"new_navigation":0,"new_lights":0,"playable_area_delta":0.0}

extends RefCounted
## Descending handrails derived from the two original B1 stair specs.
## Original treads, collision ramps, guards, footprint and topology are untouched.
const D=preload("res://scripts/world/level_definition.gd")
static func _solid(root: Node3D,nav: Node3D,id: String,a: Vector3,b: Vector3,radius: float,mat: Material) -> void:
    var vector:=b-a
    var transform:=Transform3D(Basis(Quaternion(Vector3.UP,vector.normalized())),(a+b)*.5)
    var mesh:=MeshInstance3D.new()
    mesh.name=id
    mesh.transform=transform
    var cylinder:=CylinderMesh.new()
    cylinder.top_radius=radius
    cylinder.bottom_radius=radius
    cylinder.height=vector.length()
    cylinder.radial_segments=24
    mesh.mesh=cylinder
    mesh.material_override=mat
    root.add_child(mesh)
    var body:=StaticBody3D.new()
    body.name=id+"_Collision"
    body.transform=transform
    body.collision_layer=1
    body.collision_mask=0
    body.set_meta("surf","metal")
    body.set_meta("source_id",id)
    body.set_meta("b1_stair_finish",true)
    var shape:=CylinderShape3D.new()
    shape.radius=radius
    shape.height=vector.length()
    var cs:=CollisionShape3D.new()
    cs.shape=shape
    body.add_child(cs)
    nav.add_child(body)
static func apply(s: Dictionary) -> Dictionary:
    var root:=Node3D.new()
    root.name="B1DescendingHandrails"
    s.visual.add_child(root)
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color("353d40")
    mat.metallic=.65
    mat.roughness=.36
    # Each original step is a tall box. Default box UVs stretch the same slab
    # image independently over every different-height side. Share one world-space
    # stone material across all 19 segments, retaining geometry and source PBR.
    var stone: StandardMaterial3D=s.materials.shared.VL_Stone.duplicate()
    stone.uv1_triplanar=true
    stone.uv1_world_triplanar=true
    stone.uv1_scale=Vector3.ONE*.7
    stone.resource_name="B1StairMetricStone"
    for flight in s.b1_spec.stairs:
        for i in int(flight.steps):
            var step: MeshInstance3D=s.b1_visual.get_node(String(flight.id)+"_Step%d"%i)
            step.material_override=stone
    var rails:=0
    var posts:=0
    for flight in s.b1_spec.stairs:
        var top:=D.vec3(flight.start)
        var bottom:=D.vec3(flight.end)
        var direction:=Vector3(bottom.x-top.x,0,bottom.z-top.z).normalized()
        var side:=Vector3(-direction.z,0,direction.x)
        var steps: int=flight.steps
        # The +side upper door sweeps cross the stair void on both flights.
        # Keep full-length handrails on the opposite side; do not disable solids or trim door arcs.
        for sign in [-1]:
            var offset: Vector3=side*(float(flight.width)*.5-.035)*sign
            var id: String=flight.id+"_Handrail_"+str(sign)
            var a: Vector3=top.lerp(bottom,.5/steps)+offset+Vector3.UP*.95
            var b: Vector3=top.lerp(bottom,(steps-.5)/steps)+offset+Vector3.UP*.95
            _solid(root,s.nav_region,id,a,b,.025,mat)
            rails+=1
            for i in [0,4,8,12,16,18]:
                var t: float=(i+.5)/steps
                var foot: Vector3=top.lerp(bottom,t)+offset
                # Visible treads are stepped; collision is the original continuous ramp.
                # Start the post at the exact visible tread surface, not the lower ramp.
                foot.y=lerpf(top.y,bottom.y,float(i)/steps)
                var cap: Vector3=top.lerp(bottom,t)+offset+Vector3.UP*.95
                _solid(root,s.nav_region,id+"_Post_"+str(i),foot,cap,.018,mat)
                posts+=1
    return {"root":root,"rails":rails,"posts":posts,"new_colliders":rails+posts,"original_geometry_unchanged":true}

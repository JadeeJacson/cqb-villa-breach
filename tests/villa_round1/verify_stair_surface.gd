extends Node3D
const Builder=preload("res://scripts/world/villa_exterior_builder.gd")
var checks:=0
var failed:=0
func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:failed+=1
    print("  OK   " if ok else "[FAIL] ",label)
func _ready() -> void:
    var s: Dictionary=Builder.create(self)
    check(s.ok,"full villa constructs")
    if not s.ok:get_tree().quit(1);return
    for flight in s.b1_spec.stairs:
        var top:=Builder.D.vec3(flight.start)
        var bottom:=Builder.D.vec3(flight.end)
        var n: int=flight.steps
        var run:=Vector2(bottom.x-top.x,bottom.z-top.z).length()
        var material: StandardMaterial3D=null
        var same:=true
        for i in n:
            var mesh: MeshInstance3D=s.b1_visual.get_node(String(flight.id)+"_Step%d"%i)
            var h:=lerpf(top.y,bottom.y,float(i)/n)-(bottom.y-.18)
            var at:=top.lerp(bottom,(i+.5)/n)
            at.y=bottom.y-.18+h*.5
            check(mesh.position.is_equal_approx(at) and mesh.mesh.get_aabb().size.is_equal_approx(Vector3(flight.width,h,run/n)),"original visible tread size and position retained: "+mesh.name)
            if material==null:material=mesh.material_override
            same=same and mesh.material_override==material
        check(same,"all19 step segments share one continuous material: "+flight.id)
        check(material.uv1_triplanar and material.uv1_world_triplanar,"world-triplanar mapping eliminates per-box side stretching: "+flight.id)
        check(material.uv1_scale.is_equal_approx(Vector3.ONE*.7),"metric stone scale consistent across varying riser sides: "+flight.id)
        check(material.albedo_texture!=null and material.normal_texture!=null and material.roughness_texture!=null,"retains full source stone PBR textures: "+flight.id)
        var shape: CollisionShape3D=s.nav_region.get_node(String(flight.id)+"_Collision").get_child(0)
        check(shape.shape is ConvexPolygonShape3D and shape.shape.points.size()==8,"original eight-point continuous collision ramp retained: "+flight.id)
    s.root.free();Effects.level_root=null;AudioManager.stop_all()
    await get_tree().process_frame
    print("[STAIR-SURFACE] checks=%d failed=%d"%[checks,failed])
    get_tree().quit(1 if failed else 0)

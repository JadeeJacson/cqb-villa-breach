extends "res://scripts/ai/villa_mission_enemy.gd"
## New-map-only muzzle clearance. Keep native LOS/weapon alignment/fire rules.
## Pick a short same-floor physical route, never teleport or widen aim tolerance.
func _decide_combat_move()->void:
    var t:=_tgt()
    if state==State.COMBAT and is_instance_valid(t) and not is_dead and global_position.distance_to(t.global_position)<1.65 and _rig!=null and not _rig.weapon_aligned(_tgt_eye()):
        var map:=get_world_3d().navigation_map
        var best:=Vector3.INF;var best_cost:=INF
        for i in 16:
            var angle:=TAU*i/16.0
            var wanted:=t.global_position+Vector3(cos(angle)*2.7,0,sin(angle)*2.7)
            wanted.y=global_position.y
            var at:=NavigationServer3D.map_get_closest_point(map,wanted)
            if Vector2(at.x-wanted.x,at.z-wanted.z).length()>.05 or absf(at.y-wanted.y)>.3:continue
            var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
            var shape:=PhysicsShapeQueryParameters3D.new();shape.shape=cap;shape.collision_mask=7
            shape.exclude=[get_rid()];shape.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.93)
            if not get_world_3d().direct_space_state.intersect_shape(shape,1).is_empty():continue
            var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.55,_tgt_eye(),1,[get_rid()])
            if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
            var path:=NavigationServer3D.map_get_path(map,global_position,at,true)
            if path.is_empty() or path[-1].distance_to(at)>.05:continue
            var cost:=0.0
            for j in range(1,path.size()):cost+=path[j].distance_to(path[j-1])
            if cost<.3 or cost>8.0:continue
            if cost<best_cost:best_cost=cost;best=at
        if best!=Vector3.INF:
            _nav_to(best)
            return
    super._decide_combat_move()

extends RefCounted
## Conservative idle-foot probe cache. Only a live, horizontal BoxShape floor.
## Animation IK still runs on evaluation frames; cache never stores solved bone poses.
var _slots:Dictionary={}
var hits:=0
var misses:=0
func clear() -> void:_slots.clear()
func read(side:String,foot:Vector3,body_frame:Transform3D,now:float,stationary:bool) -> Dictionary:
    if not stationary or not _slots.has(side):misses+=1;return {}
    var item:Dictionary=_slots[side]
    var collider=item.collider.get_ref()
    var shape_node=item.shape_node.get_ref()
    if not is_instance_valid(collider) or not is_instance_valid(shape_node):
        _slots.erase(side);misses+=1;return {}
    # Shape/resource edits, disabled collisions and moving supports invalidate immediately.
    if not collider.is_inside_tree() or not shape_node.is_inside_tree() or shape_node.disabled \
            or not (shape_node.shape is BoxShape3D) or shape_node.shape.get_instance_id()!=item.shape_id \
            or shape_node.shape.size!=item.size or shape_node.global_transform!=item.support_frame \
            or (collider.collision_layer&1)==0 or body_frame!=item.body_frame \
            or now>item.expires or Vector2(foot.x-item.foot.x,foot.z-item.foot.z).length()>.0001 \
            or absf(foot.y-item.foot.y)>.02:
        _slots.erase(side);misses+=1;return {}
    hits+=1
    return item.hit
func store(side:String,hit:Dictionary,foot:Vector3,body_frame:Transform3D,now:float,ttl:float) -> void:
    _slots.erase(side)
    if hit.is_empty() or not hit.get("collider") is StaticBody3D or not hit.get("normal") is Vector3:return
    if hit.normal.dot(Vector3.UP)<.99999:return
    if not hit.has("shape") or int(hit.shape)<0:return
    var collider:StaticBody3D=hit.collider
    var owner_id:=collider.shape_find_owner(int(hit.get("shape",-1)))
    var node:=collider.shape_owner_get_owner(owner_id) as CollisionShape3D
    if node==null or node.disabled or not node.shape is BoxShape3D:return
    # Do not retain the physics hit's strong collider reference beyond one call.
    var result:Dictionary=hit.duplicate()
    result.erase("collider")
    _slots[side]={"collider":weakref(collider),"shape_node":weakref(node),"shape_id":node.shape.get_instance_id(),
        "size":node.shape.size,"support_frame":node.global_transform,"body_frame":body_frame,
        "foot":foot,"expires":now+clampf(ttl,.01,.25),"hit":result}

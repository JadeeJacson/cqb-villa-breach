extends RefCounted
## A baked NavigationMesh resource is not necessarily a committed server graph.
## Keep map iteration asynchronous; prove only this region's query ownership.
const Sample=preload("res://scripts/world/level_sample_builder.gd")
static func wait_queryable(nav:NavigationRegion3D,budget_ms:int=6000) -> Dictionary:
    if not is_instance_valid(nav) or not nav.is_inside_tree() or budget_ms<=0:
        return {"ready":false,"reason":"invalid_region_or_budget"}
    var tree:=nav.get_tree()
    # Resource/region setters queued by bake_finished must reach the server
    # before forcing the map; forcing earlier can commit the old empty graph.
    await tree.physics_frame
    if not is_instance_valid(nav):return {"ready":false,"reason":"cancelled"}
    NavigationServer3D.map_force_update(nav.get_navigation_map())
    var began:=Time.get_ticks_msec()
    var state:Dictionary={}
    while Time.get_ticks_msec()-began<budget_ms:
        if not is_instance_valid(nav) or not nav.is_inside_tree():return {"ready":false,"reason":"cancelled"}
        state=Sample.navigation_status(nav)
        if state.queryable:return {"ready":true,"reason":"queryable","diagnostics":state}
        await tree.physics_frame
    return {"ready":false,"reason":"navigation_query_timeout","diagnostics":state}

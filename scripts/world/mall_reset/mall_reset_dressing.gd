extends RefCounted
## Runtime-only dressing. Structural coordinates stay in procedural-city's export.
## Props hug walls and leave door pockets, room centres and crossing lanes clear:
## encounter slots sit in every corner-shop centre, evidence in 3f.security and
## b1.shop_ws, and both must stay reachable for real navigation.
const CafeMenu := preload("res://scripts/world/mall_reset/cafe_menu_card.gd")
const ROOT := "res://assets/environment/mall_reset/reused/"
const VisualProfile := preload("res://scripts/world/mall_reset/mall_visual_profile.gd")
const FixtureLighting := preload("res://scripts/world/mall_reset/mall_fixture_lighting.gd")
const Foliage := preload("res://scripts/world/mall_reset/mall_planter_foliage.gd")
var use_realistic_materials := false
var use_local_fixtures := false
var use_finish_v2 := false
var use_rooted_foliage := false
var use_unit_box_batches := false
var unit_box_batch_stats: Dictionary = {}
var planter_sources: Array[Dictionary] = []
var planter_bounds_rejected := 0
var materials: Dictionary = {}
var scenes: Dictionary = {}
var instances := 0
var bodies := 0
var meshes := 0
var real_instances := 0
var catalog: Dictionary = {}
var compound_savings := 0

func material(key: String) -> StandardMaterial3D:
    if materials.has(key): return materials[key]
    var palette := {"metal":Color("7d8589"),"metal_dark":Color("343b40"),"black":Color("171c22"),"white":Color("dfddd4"),"wood_light":Color("a48a65"),"beige":Color("c4bba5"),"fabric_dark":Color("38474e"),"cardboard":Color("99754e"),"red":Color("a64636"),"glass":Color("83a7ab"),"screen_blue":Color("204a64"),"led_warm":Color("f0dab0"),"wood_dark":Color("5d4a33"),"green":Color("5c7a52")}
    var m := StandardMaterial3D.new()
    m.albedo_color = palette.get(key, Color("86928e"))
    m.roughness = .78
    if key == "led_warm":
        m.emission_enabled = true
        m.emission = Color("ffe2ab")
        m.emission_energy_multiplier = 1.2
    if key in ["metal", "metal_dark"]: m.metallic = .65
    if use_realistic_materials: VisualProfile.dress_material(m, key, use_finish_v2)
    materials[key] = m
    return m

func box(parent: Node3D, size: Vector3, at: Vector3, key: String, solid: bool = true) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    mi.set_meta("mall_primitive",true)
    mi.material_override = material(key)
    parent.add_child(mi)
    mi.position = at
    meshes += 1
    if solid:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        body.set_meta("pen_mat", "wood" if key in ["wood_light", "cardboard", "wood_dark"] else "metal")
        mi.add_child(body)
        if size.y >= .72 and size.x >= .8 and size.z >= .5:
            body.set_meta("mall_cover_box",size)
        var collider := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collider.shape = shape
        body.add_child(collider)
        bodies += 1
    return mi

func retail(parent: Node3D, kind: String, at: Vector3, yaw: float = 0.0) -> Node3D:
    var item := Node3D.new()
    item.name = kind
    parent.add_child(item)
    item.position = at
    item.rotation.y = yaw
    for p: Dictionary in catalog[kind].parts:
        var pos := Vector3(p.pos[0], p.pos[1], p.pos[2])
        if p.has("box"):
            box(item, Vector3(p.box[0], p.box[1], p.box[2]), pos, p.mat)
        elif p.has("cyl"):
            var mi := MeshInstance3D.new()
            var mesh := CylinderMesh.new()
            mesh.top_radius = p.cyl[0]
            mesh.bottom_radius = p.cyl[0]
            mesh.height = p.cyl[1]
            mi.mesh = mesh
            mi.material_override = material(p.mat)
            item.add_child(mi)
            mi.position = pos
            meshes += 1
    compound_savings += _compound(item)
    instances += 1
    return item

func model(parent: Node3D, key: String, at: Vector3, yaw: float = 0.0, solid: bool = false) -> Node3D:
    if not scenes.has(key): scenes[key] = load(ROOT + key + ".gltf") as PackedScene
    if scenes[key] == null:
        push_error("Mall missing source model: " + key)
        return null
    var instance: Node3D = scenes[key].instantiate()
    parent.add_child(instance)
    instance.position = at
    instance.rotation.y = yaw
    if solid: _mesh_collisions(instance)
    if use_rooted_foliage and key in Foliage.KEYS:
        var planter := Foliage.source(instance,key)
        if not planter.is_empty(): planter_sources.append(planter)
        else: planter_bounds_rejected += 1
    instances += 1
    real_instances += 1
    return instance

## One centered body per solid instance. The body sits on the instance AABB
## centre so cover sampling (which assumes a centered body) keeps working, and
## every collider keeps its exact world transform: no inflated proxy boxes.
func _mesh_collisions(instance: Node3D) -> void:
    var stack: Array = [instance]
    var collected: Array = []
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        if node is StaticBody3D: continue
        for child in node.get_children(): stack.append(child)
        if node is MeshInstance3D and node.mesh != null: collected.append(node)
    if collected.is_empty(): return
    var lo := Vector3(INF,INF,INF)
    var hi := -lo
    var frames: Array = []
    for node in collected:
        var t: Transform3D = instance.global_transform.affine_inverse()*node.global_transform
        var aabb: AABB = t*node.mesh.get_aabb()
        lo = lo.min(aabb.position); hi = hi.max(aabb.end)
        frames.append([t.origin,node.mesh])
    var size := hi-lo
    var center := (hi+lo)*.5
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.set_meta("pen_mat","wood")
    instance.add_child(body)
    body.position = center
    if size.y >= .72 and size.x >= .8 and size.z >= .5:
        body.set_meta("mall_cover_box",size)
    for row in frames:
        var collider := CollisionShape3D.new()
        collider.shape = row[1].create_trimesh_shape()
        collider.position = row[0]-center
        body.add_child(collider)
    bodies += 1

func sign_at(parent: Node3D, text: String, at: Vector3, yaw: float = 0.0) -> Label3D:
    var label := Label3D.new()
    label.text = text
    label.font = load("res://fonts/NotoSansSC-Regular.ttf")
    label.font_size = 48
    label.pixel_size = .008
    label.outline_size = 8
    label.modulate = Color("e0cf9a")
    label.no_depth_test = false
    parent.add_child(label)
    label.position = at
    label.rotation.y = yaw
    return label

func build(root: Node3D, level: Dictionary) -> Dictionary:
    catalog = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "retail.json")).kinds
    var elevations: Dictionary = {}
    var colors := {"b1":"metal_dark", "1f":"wood_light", "2f":"beige", "3f":"red"}
    for floor: Dictionary in level.floors: elevations[floor.id] = floor.elevation
    for room: Dictionary in level.rooms:
        var y: float = elevations[room.floor]
        var b: Array = room.bounds
        var center := Vector3((b[0]+b[1])*.5,y,(b[2]+b[3])*.5)
        var local_id: String = room.id.get_slice(".",1)
        var props := Node3D.new()
        props.name = room.id.replace(".", "_")
        root.add_child(props)
        match local_id:
            "atrium":
                # Only B1/1F have real slabs here; upper atrium floors are voids.
                if room.floor in ["b1","1f"]: _atrium(props,center,room.floor,y)
            "lobby": _lobby(props,center,y,room.floor)
            "south_w": _cafe(props,center,y,room.floor)
            "south_e": _south_shop(props,center,y,room.floor)
            "gallery_n","gallery_s": _gallery(props,center,y,room.floor,local_id=="gallery_n")
            "service_w","service_e": _service_aisle(props,center,y,local_id=="service_w")
            "core_w","core_e": _core(props,center,y,local_id=="core_w")
            "service_nw","service_ne": _service_back(props,center,y,local_id=="service_ne")
            "service_turn": _service_hall(props,center,y)
            "security": _security_office(props,center,y)
            "wc": _wc(props,center,y)
            "janitor": _janitor(props,center,y)
            "electrical": _electrical(props,center,y)
            "freight": _freight(props,center,y)
            "staff": _staff(props,center,y)
            "plaza": _plaza(props,center,y)
            "shop_wn","shop_ws","shop_en","shop_es":
                _shop(props,room,local_id,room.floor,center,y,b)
            # gallery_w/e are short open connectors and stay clear.
        if room.purpose not in ["stairwell", "courtyard", "atrium"] and not (use_local_fixtures and FixtureLighting.has_fixture(room)):
            box(props,Vector3(minf(3.0,(b[1]-b[0])*.5),.04,.18),center+Vector3(0,3.05,0),"led_warm",false)

    _identity(root,level,elevations)
    _finish_interiors(root,level,elevations)
    var batches := batch_primitives(root)
    var counts := {"compound_body_savings":compound_savings,"collision_shapes_preserved":true,"primitive_batches":batches,"instances":instances,"real_model_instances":real_instances,"collision_bodies":bodies-compound_savings,"primitive_meshes":meshes}
    if use_unit_box_batches:
        counts.unit_box_batches = unit_box_batch_stats
    if use_rooted_foliage:
        counts.rooted_foliage = Foliage.install(root,planter_sources)
        counts.rooted_foliage.rejected_bounds = planter_bounds_rejected
    return counts

# --- Corner shops -----------------------------------------------------------
# Outer wall (x edge) carries the single service/core door at dz=-0.7; the
# storefront is the whole gallery-facing edge and stays walkable.
func _shop(props: Node3D, room: Dictionary, local_id: String, floor_id: String, center: Vector3, y: float, b: Array) -> void:
    var west: bool = local_id in ["shop_wn","shop_ws"]
    var s_out := -1.0 if west else 1.0
    var yaw_in := PI*.5 if west else -PI*.5
    var wall_x: float = b[0]+1.15 if west else b[1]-1.15
    var at := func(dx: float, dz: float, dy: float = 0.0) -> Vector3:
        return center+Vector3(s_out*dx,dy,dz)
    # Shared base per floor. dx>0 leans toward the outer wall, dx<0 toward the
    # storefront; the outer door pocket at dz -0.7 stays clear.
    if floor_id == "b1":
        for dz in [-2.4,2.4]:
            model(props,"warehouse_pallet_real",at.call(4.15,dz),yaw_in,true)
            model(props,"carton_open_real",at.call(4.15,dz,.15))
            model(props,"storage_tote_empty_real",at.call(2.75,dz))
        model(props,"warehouse_handtruck_real",center+Vector3(2,0,2.7))
        model(props,"warehouse_shelf_real",at.call(1.6,4.5),PI,true)
        model(props,"warehouse_shelf_real",at.call(-0.4,4.5),PI,true)
        model(props,"pallet_rack_bay_fixed_real",at.call(0.6,3.4),0,true)
        model(props,"roll_cage_trolley_real",at.call(2.6,-3.5),s_out*.4,true)
        model(props,"warehouse_safety_cone_real",at.call(3.3,.9))
        model(props,"utility_cart_two_shelf_real",at.call(1.0,-3.9),s_out*.5,true)
        model(props,"flat_shipping_box_real",at.call(1.6,4.5,1.92))
        model(props,"flat_shipping_box_real",at.call(-0.4,4.5,1.92))
        model(props,"storage_tote_empty_real",at.call(-2.2,4.4),0,true)
        model(props,"pallet_rack_bay_fixed_real",at.call(0.6,-3.4),0,true)
        model(props,"storage_tote_empty_real",at.call(-2.6,-4.0),.3,true)
        model(props,"carton_open_real",at.call(-2.6,-3.55,.3))
    elif floor_id == "3f":
        for dz in [-2.4,2.4]:
            retail(props,"fridge_display",Vector3(wall_x,y,center.z+dz),yaw_in)
        model(props,"shop_counter_real",center+Vector3(-s_out*2.0,0,2.7),0,true)
        model(props,"checkout_terminal_real",center+Vector3(-s_out*2.0,1,2.7))
        _dining_set(props,at.call(-2.5,-2.6),2)
        _dining_set(props,at.call(-2.5,2.6),2)
        _dining_set(props,at.call(0.4,-2.6),2)
        _dining_set(props,at.call(0.4,2.6),2)
        match local_id:
            "shop_wn":
                model(props,"bakery_display_riser_real",at.call(-s_out*1.6,2.7,.98))
                model(props,"bread_basket_real",at.call(-s_out*2.4,2.55,.98))
                model(props,"bread_basket_real",at.call(-s_out*2.4,2.85,.98))
                model(props,"menu_clip_stand_real",at.call(-s_out*1.2,2.85,.98))
            "shop_ws":
                model(props,"water_pitcher_enamel_real",at.call(-2.5,-2.6,.77))
                model(props,"water_pitcher_enamel_real",at.call(0.4,2.6,.77))
                model(props,"napkin_dispenser_counter_real",at.call(-2.3,2.75,.77))
            "shop_en":
                model(props,"dish_return_trolley_real",at.call(4.2,-3.9),s_out*PI*.5,true)
                model(props,"drink_dispenser_closed_real",at.call(-s_out*2.6,2.6,.98))
                model(props,"drink_dispenser_closed_real",at.call(-s_out*1.4,2.6,.98))
            "shop_es":
                model(props,"fruit_bowl_real",at.call(-2.5,2.6,.77))
                model(props,"retail_paper_cup_stack_real",at.call(-s_out*1.5,2.6,.98))
                model(props,"retail_paper_cup_stack_real",at.call(-s_out*1.5,2.8,.98))
    else:
        for dz in [-2.4,2.4]:
            retail(props,"shop_shelf_wall",Vector3(wall_x,y,center.z+dz),yaw_in)
        for dz in [-2.3,2.3]:
            retail(props,"gondola_shelf" if floor_id=="1f" else "display_case",center+Vector3(0,0,dz))
        model(props,"shop_counter_real",center+Vector3(-s_out*2.0,0,2.7),0,true)
        model(props,"checkout_terminal_real",center+Vector3(-s_out*2.0,1,2.7))
        model(props,"shopping_basket_real",center+Vector3(-s_out*2.6,0,2.0))
        model(props,"medicine_bottle_real" if local_id=="shop_en" else "storage_tote_empty_real",Vector3(wall_x,y+.15,center.z-2.4))
        # Themed layer: one distinct retail story per shop.
        if floor_id == "1f" and local_id == "shop_wn":
            model(props,"mobile_garment_rail_real",at.call(4.0,1.4),PI*.5,true)
            model(props,"mobile_garment_rail_real",at.call(4.0,3.2),PI*.5,true)
            box(props,Vector3(.9,.75,.6),at.call(2.9,-3.9),"wood_light")
            model(props,"folded_shirt_real",at.call(2.75,-4.0,.78))
            model(props,"folded_shirt_real",at.call(3.05,-3.8,.78))
            model(props,"folded_denim_jeans_real",at.call(2.9,-3.9,.78))
            box(props,Vector3(.35,.9,.35),at.call(1.4,3.9),"white")
            model(props,"hat_fedora_real",at.call(1.4,3.9,.92))
            retail(props,"mannequin",at.call(2.9,3.6),yaw_in+.4)
            model(props,"price_stand_real",at.call(3.6,2.0))
        elif floor_id == "1f" and local_id == "shop_ws":
            retail(props,"cooler_box",at.call(3.5,1.0))
            retail(props,"cooler_box",at.call(3.5,1.9))
            retail(props,"snack_box",at.call(3.4,3.6))
            retail(props,"box_stack_shop",at.call(-1.0,3.9))
            retail(props,"drink_bottles",at.call(2.3,2.7,.99))
            model(props,"retail_hand_basket_real",at.call(1.7,2.55,.99))
            model(props,"floor_mat_ribbed_entry_real",at.call(3.9,-0.7,.011))
            model(props,"waste_bin_real",at.call(4.4,4.4),0,true)
        elif floor_id == "1f" and local_id == "shop_en":
            model(props,"mobile_display_stand_real",at.call(2.6,1.6),yaw_in,true)
            model(props,"flat_panel_monitor_real",at.call(-s_out*1.8,2.7,.98))
            model(props,"laptop_open_real",at.call(-s_out*2.2,2.55,.98),s_out*1.2)
            model(props,"price_stand_real",at.call(.9,-3.9))
            model(props,"price_stand_real",at.call(-1.1,-3.9))
            model(props,"paper_stack_real",at.call(-s_out*1.3,2.85,.98))
        elif floor_id == "1f" and local_id == "shop_es":
            model(props,"rug_woven_real",at.call(-2.5,2.6,.012))
            model(props,"sofa_two_seat_real",at.call(-3.4,2.6),yaw_in,true)
            model(props,"coffee_table_oak_real",at.call(-1.6,2.6),0,true)
            model(props,"table_lamp_compact_real",at.call(-1.6,2.6,.43))
            model(props,"floor_lamp_real",at.call(-4.2,4.2),0,true)
            model(props,"bookcase_low_real",at.call(-1.2,4.62),PI,true)
            model(props,"planter_ceramic_real",at.call(3.7,4.4),0,true)
        elif floor_id == "2f" and local_id in ["shop_wn","shop_ws"]:
            for i in 4:
                model(props,"bookcase_low_real",at.call(2.4,-1.6+1.2*i),PI*.5,true)
                model(props,"book_clothbound_real",at.call(2.4,-1.6+1.2*i,1.06))
            model(props,"floor_magazine_rack_real",at.call(1.2,4.6),0,true)
            model(props,"floor_magazine_rack_real",at.call(2.6,4.6),0,true)
            model(props,"office_visitor_bench_real",at.call(2.4,-4.5),0,true)
            model(props,"side_table_round_real",at.call(1.0,-4.5),0,true)
            model(props,"magazine_stack_real",at.call(1.0,-4.5,.56))
            model(props,"table_lamp_compact_real",at.call(1.0,-4.62,.57))
            if local_id == "shop_ws":
                model(props,"sofa_two_seat_real",at.call(-2.9,-3.4),yaw_in,true)
                model(props,"coffee_table_oak_real",at.call(-1.5,-3.4),0,true)
        elif floor_id == "2f" and local_id == "shop_en":
            for i in 3:
                model(props,"shoe_rack_wood_real",at.call(4.3,1.2+1.3*i),PI*.5,true)
                model(props,"shoe_pair_real",at.call(4.3,1.2+1.3*i,.15))
                model(props,"ankle_boot_pair_real",at.call(4.3,1.2+1.3*i,.45))
            model(props,"retail_hook_panel_real",at.call(-0.5,-4.86,1.2),0)
            model(props,"office_visitor_bench_real",at.call(-2.6,-4.5),0,true)
            model(props,"backpack_canvas_real",at.call(-2.6,-4.5,.47))
            model(props,"backpack_canvas_real",at.call(-3.4,-4.3),.7,true)
        elif floor_id == "2f" and local_id == "shop_es":
            for dz in [-1.5,1.5]:
                box(props,Vector3(.35,.9,.35),at.call(-3.3,dz),"white")
                model(props,"display_jewelry_bust_real",at.call(-3.3,dz,.92))
                model(props,"picture_frame_standing_real",at.call(-3.3,dz-.35,.92),s_out*1.4)
            model(props,"paper_bag_real",at.call(-s_out*1.6,2.6,.98))
            model(props,"paper_bag_real",at.call(-s_out*2.4,2.6,.98))
            model(props,"suggestion_box_locked_real",at.call(-s_out*1.4,2.85,.98))
    if not use_finish_v2:
        var back_sign := sign_at(props,"员工通道",Vector3(b[0]+.15 if west else b[1]-.15,y+2.72,center.z),yaw_in)
        back_sign.font_size = 28
        back_sign.pixel_size = .006
    var fascia: String = {"b1":"metal_dark","1f":"wood_light","2f":"beige","3f":"red"}[floor_id]
    box(props,Vector3((b[1]-b[0])-.4,.25,.12),Vector3(center.x,y+2.6,b[3]-.15),fascia,false)
    if not use_finish_v2:
        sign_at(props,room.label,Vector3(center.x,y+2.8,b[3]-.3))

func _dining_set(props: Node3D, at: Vector3, chairs: int = 2) -> void:
    model(props,"dining_table_oak_real",at,0,true)
    if chairs >= 1:
        model(props,"dining_chair_padded_real",at+Vector3(0,0,.62),PI,true)
    if chairs >= 2:
        model(props,"dining_chair_padded_real",at+Vector3(0,0,-.62),0,true)

# --- Public rooms ------------------------------------------------------------
func _lobby(props: Node3D, center: Vector3, y: float, floor_id: String) -> void:
    # x -8..8, z 10..18. Entry lane x -2.5..2.5 z 12..18 stays clear.
    model(props,"shop_counter_real",center+Vector3(-4.2,0,-1.4),PI,true)
    model(props,"checkout_terminal_real",center+Vector3(-4.2,1,-1.4))
    for i in 3:
        model(props,"queue_belt_stanchion_real",center+Vector3(-2.6+ .0,0,-.2+1.1*i),0,true)
    model(props,"floor_mat_ribbed_entry_real",center+Vector3(0,.011,3.3))
    model(props,"umbrella_stand_real",center+Vector3(-7.3,0,3.3),0,true)
    model(props,"public_waste_sorting_station_real",center+Vector3(6.8,0,3.4),PI*.5,true)
    model(props,"planter_ceramic_real",center+Vector3(-3.0,0,3.4),0,true)
    model(props,"planter_ceramic_real",center+Vector3(3.0,0,3.4),0,true)
    model(props,"office_visitor_bench_real",center+Vector3(5.2,0,-3.4),PI,true)
    model(props,"waste_bin_real",center+Vector3(7.3,0,-3.5),0,true)
    model(props,"folding_information_easel_real",center+Vector3(2.9,0,-1.1),-.4,true)
    model(props,"public_notice_frame_wall_real",center+Vector3(-5,1.5,-3.92))
    model(props,"public_notice_frame_wall_real",center+Vector3(5,1.5,-3.92))
    model(props,"wall_clock_real",center+Vector3(0,2.5,-3.92))

func _cafe(props: Node3D, center: Vector3, y: float, floor_id: String) -> void:
    # x -22..-8, z 10..18; service door pocket at (-22, 13.3).
    model(props,"shop_counter_real",center+Vector3(-3,0,-2),0,true)
    # The imported counter's flat worktop is 0.96 m high; keep the full bases on it.
    model(props,"checkout_terminal_real",center+Vector3(-3,.96,-2))
    retail(props,"fridge_display",center+Vector3(4,0,-2))
    var stand := model(props,"menu_clip_stand_real",center+Vector3(-3.26,.96,-1.79))
    CafeMenu.attach(stand, floor_id)
    model(props,"retail_paper_cup_stack_real",center+Vector3(-2.7,.96,-1.77))
    _dining_set(props,center+Vector3(3,-0.0,1.5))
    _dining_set(props,center+Vector3(-3,0,1.5))
    model(props,"water_pitcher_enamel_real",center+Vector3(3,.77,1.5))
    model(props,"napkin_dispenser_counter_real",center+Vector3(-3,.77,1.35))
    model(props,"waste_bin_real",center+Vector3(6.4,0,3.2),0,true)
    model(props,"planter_ceramic_real",center+Vector3(6.0,0,-3.2),0,true)

func _south_shop(props: Node3D, center: Vector3, y: float, floor_id: String) -> void:
    # x 8..22, z 10..18; service door pocket at (22, 13.3).
    model(props,"shop_counter_real",center+Vector3(-3,0,-2),0,true)
    model(props,"checkout_terminal_real",center+Vector3(-3,1,-2))
    match floor_id:
        "1f":
            retail(props,"fridge_display",center+Vector3(4,0,-2))
            model(props,"market_shelf_real",center+Vector3(-3.8,0,-3.1),0,true)
            model(props,"market_shelf_real",center+Vector3(-2.0,0,-3.1),0,true)
            model(props,"price_stand_real",center+Vector3(-0.4,0,-3.1))
            model(props,"retail_hand_basket_real",center+Vector3(-3.4,.98,-2.0))
            retail(props,"box_stack_shop",center+Vector3(4.8,0,-3.1))
            model(props,"waste_bin_real",center+Vector3(6.3,0,2.5),0,true)
        "2f":
            model(props,"rug_woven_real",center+Vector3(-4.4,.012,.5))
            model(props,"sofa_two_seat_real",center+Vector3(-4.4,0,-1.1),0,true)
            model(props,"coffee_table_oak_real",center+Vector3(-4.4,0,.2),0,true)
            model(props,"table_lamp_compact_real",center+Vector3(-4.4,.43,.2))
            model(props,"bookcase_low_real",center+Vector3(1.2,0,-3.25),0,true)
            model(props,"bookcase_low_real",center+Vector3(3.2,0,-3.25),0,true)
            model(props,"book_clothbound_real",center+Vector3(1.2,1.06,-3.25))
            model(props,"floor_magazine_rack_real",center+Vector3(5.7,0,2.3),0,true)
            model(props,"side_table_round_real",center+Vector3(-0.6,0,-3.0),0,true)
        "3f":
            _dining_set(props,center+Vector3(-3,0,1.5))
            _dining_set(props,center+Vector3(3,0,1.5))
            model(props,"retail_paper_cup_stack_real",center+Vector3(-3.3,.98,-1.9))
            model(props,"waste_bin_real",center+Vector3(6.3,0,2.5),0,true)
        "b1":
            model(props,"market_shelf_real",center+Vector3(-3.8,0,-3.1),0,true)
            for i in 3:
                model(props,"flat_shipping_box_real",center+Vector3(2.4+.5*i,0,2.8+.2*i))
            model(props,"packing_paper_roll_real",center+Vector3(1.4,0,2.6))
            model(props,"utility_cart_two_shelf_real",center+Vector3(5.0,0,-3.2),.3,true)
            model(props,"storage_tote_empty_real",center+Vector3(-3.4,.98,-2.0))

func _gallery(props: Node3D, center: Vector3, y: float, floor_id: String, north: bool) -> void:
    # 24x6 corridors. gallery_n has a wall at dz=-5 with the service_turn door
    # pocket x -2.2..0.6; the atrium edge is open, so props lean on the far wall
    # and stay out of the door pocket and the central crossing lanes.
    var edge := -2.45 if north else 2.45
    var mid := -1.7 if north else 1.7
    model(props,"entry_bench_wood_real",center+Vector3(-7.5,0,mid),0 if north else PI,true)
    model(props,"planter_ceramic_real",center+Vector3(-8.3,0,mid+.05),0,true)
    model(props,"entry_bench_wood_real",center+Vector3(7.5,0,mid),PI if north else 0,true)
    model(props,"planter_ceramic_real",center+Vector3(8.3,0,mid-.05),0,true)
    if north:
        model(props,"entry_bench_wood_real",center+Vector3(10.2,0,-0.9),0,true)
        model(props,"rectangular_planter_trough_real",center+Vector3(-10.5,0,edge),0,true)
        model(props,"rectangular_planter_trough_real",center+Vector3(10.5,0,edge),0,true)
        model(props,"entry_bench_wood_real",center+Vector3(-6,0,edge+.05),0,true)
        model(props,"entry_bench_wood_real",center+Vector3(6,0,edge+.05),0,true)
        model(props,"waste_bin_real",center+Vector3(-3.0,0,edge+.1),0,true)
        model(props,"public_notice_frame_wall_real",center+Vector3(-6,-.02,edge-.47))
        model(props,"public_notice_frame_wall_real",center+Vector3(6,-.02,edge-.47))
        if floor_id == "1f":
            for dx in [-10.2,10.2]:
                _kiosk(props,center+Vector3(dx,0,-2.0))
    else:
        model(props,"waste_bin_real",center+Vector3(11.3,0,edge-.1),0,true)
        model(props,"rectangular_planter_trough_real",center+Vector3(-11.6,0,edge),0,true)
        model(props,"rectangular_planter_trough_real",center+Vector3(11.6,0,edge),0,true)
        if floor_id == "1f":
            # Kiosks clear the x=+-10 cafe thresholds and the z=9.45 troughs.
            for dx in [-11.6,11.6]:
                _kiosk(props,center+Vector3(dx,0,1.4))

func _kiosk(props: Node3D, at: Vector3) -> void:
    box(props,Vector3(2.0,1.05,.9),at+Vector3(0,.525,0),"wood_dark")
    box(props,Vector3(2.3,.1,1.2),at+Vector3(0,2.35,0),"red",false)
    for dx in [-.9,.9]:
        box(props,Vector3(.09,1.3,.09),at+Vector3(dx,1.7,.5),"metal_dark",false)
    retail(props,"snack_box",at+Vector3(-.45,1.05,.2))
    retail(props,"drink_bottles",at+Vector3(.3,1.05,.15))
    model(props,"price_stand_real",at+Vector3(.75,1.05,.25))
    if not use_finish_v2:
        sign_at(props,"限时精选",at+Vector3(0,1.95,.62))

func _atrium(props: Node3D, center: Vector3, floor_id: String, y: float) -> void:
    # 12x8 hall with open edges to the galleries; keep the N-S crossing clear.
    if floor_id == "1f":
        for side in [-1.0,1.0]:
            var island := center+Vector3(3.4*side,0,0)
            box(props,Vector3(1.8,1.05,1.1),island+Vector3(0,.525,0),"wood_dark")
            box(props,Vector3(2.2,.1,1.5),island+Vector3(0,2.45,0),"red",false)
            for dx in [-.8,.8]:
                box(props,Vector3(.09,1.35,.09),island+Vector3(dx,1.75,.6),"metal_dark",false)
            retail(props,"snack_box",island+Vector3(-.4,1.05,.2))
            retail(props,"drink_bottles",island+Vector3(.35,1.05,.15))
            if not use_finish_v2:
                sign_at(props,"服务岛",island+Vector3(0,1.95,.8))
        model(props,"rectangular_planter_trough_real",center+Vector3(-3.9,0,-3.4),0,true)
        model(props,"rectangular_planter_trough_real",center+Vector3(3.9,0,-3.4),0,true)
        model(props,"planter_ceramic_real",center+Vector3(-3.9,0,3.4),0,true)
        model(props,"planter_ceramic_real",center+Vector3(3.9,0,3.4),0,true)
        model(props,"entry_bench_wood_real",center+Vector3(-3.6,0,3.3),PI,true)
        model(props,"entry_bench_wood_real",center+Vector3(3.6,0,3.3),PI,true)
    else:
        model(props,"warehouse_safety_cone_real",center+Vector3(-2.8,0,-2.6))
        model(props,"warehouse_safety_cone_real",center+Vector3(2.8,0,2.6))
        model(props,"waste_bin_real",center+Vector3(2.8,0,-2.8),0,true)

func _plaza(props: Node3D, center: Vector3, y: float) -> void:
    # Outdoor strip z 18..26. Entry lane x -3..3 and exit x 4..6.5 stay clear.
    for x in [-20.0,-16.0,-12.0,-8.0,12.0,16.0,20.0,24.0]:
        model(props,"floor_safety_bollard_real",center+Vector3(x,0,7.4),0,true)
    for x in [-18.0,-12.0,14.0,20.0]:
        model(props,"rectangular_planter_trough_real",center+Vector3(x,0,.8),0,true)
    model(props,"entry_bench_wood_real",center+Vector3(-14,0,1.6),PI,true)
    model(props,"entry_bench_wood_real",center+Vector3(14,0,1.6),PI,true)
    model(props,"umbrella_stand_real",center+Vector3(-2.9,0,2.7),0,true)
    model(props,"public_waste_sorting_station_real",center+Vector3(23,0,2.7),PI,true)
    model(props,"waste_bin_real",center+Vector3(-6.9,0,7.0),0,true)
    model(props,"planter_ceramic_real",center+Vector3(7.6,0,2.4),0,true)
    model(props,"floor_mat_ribbed_entry_real",center+Vector3(0,.011,5.4))
    model(props,"floor_safety_bollard_real",center+Vector3(-8,0,5.5),0,true)
    model(props,"floor_safety_bollard_real",center+Vector3(8,0,5.5),0,true)
    model(props,"rectangular_planter_trough_real",center+Vector3(-5,0,2.2),0,true)
    model(props,"rectangular_planter_trough_real",center+Vector3(5,0,2.2),0,true)

# --- Back of house -----------------------------------------------------------
func _service_aisle(props: Node3D, center: Vector3, y: float, west: bool) -> void:
    # 6x18 aisles; doors sit on the inner (x) wall and the z=18 end.
    var s := -1.0 if west else 1.0
    var wx := 2.75*s
    model(props,"wall_hose_reel_real",center+Vector3(wx,1.4,-3.0),-s*PI*.5)
    model(props,"wall_first_response_box_real",center+Vector3(wx,1.4,-.5),-s*PI*.5)
    model(props,"wall_tool_shadowboard_real",center+Vector3(wx,1.5,1.5),-s*PI*.5)
    model(props,"fire_extinguisher_real",center+Vector3(wx,.92,3.2),-s*PI*.5)
    model(props,"wall_conduit_vertical_real",center+Vector3(wx,0,-5.5))
    model(props,"wall_conduit_vertical_real",center+Vector3(wx,0,5.5))
    model(props,"utility_cart_two_shelf_real",center+Vector3(1.5*s,0,5.5),s*.5,true)
    model(props,"wet_floor_bucket_wringer_real",center+Vector3(1.6*s,0,-6.0),s*.4,true)
    model(props,"warehouse_safety_cone_real",center+Vector3(.6*s,0,6.6))
    model(props,"utility_bucket_real",center+Vector3(1.7*s,0,-4.9))

func _core(props: Node3D, center: Vector3, y: float, west: bool) -> void:
    # Stairwells: the stair run occupies |x| 3.3..4.9, z -8..-1; wall dressing only.
    var s := -1.0 if west else 1.0
    var wx := 2.6*s
    model(props,"wall_conduit_vertical_real",center+Vector3(wx,0,-6.5))
    model(props,"wall_conduit_vertical_real",center+Vector3(wx,0,-3.0))
    model(props,"wall_conduit_vertical_real",center+Vector3(wx,0,7.5))
    model(props,"fire_extinguisher_real",center+Vector3(wx,.92,-7.6),-s*PI*.5)
    model(props,"public_notice_frame_wall_real",center+Vector3(wx,-.02,5.5),-s*PI*.5)
    model(props,"wall_hand_sanitizer_station_real",center+Vector3(wx,1.3,6.4),-s*PI*.5)

func _service_back(props: Node3D, center: Vector3, y: float, north_east: bool) -> void:
    # 18x4 corridors behind the north service rooms; room doors sit on the
    # z=-14 edge, so props lean on the opposite wall and avoid the end pockets.
    if north_east:
        model(props,"warehouse_shelf_real",center+Vector3(3.0,0,-1.55),0,true)
        model(props,"flat_shipping_box_real",center+Vector3(3.0,-1.55,1.92))
        model(props,"floor_scrubber_parked_real",center+Vector3(11.0,0,-1.2),.3,true)
        model(props,"maintenance_a_frame_ladder_open_real",center+Vector3(14.6,0,-1.0),.2,true)
        model(props,"hvac_pleated_filter_real",center+Vector3(6.5,0,-1.55))
        model(props,"hvac_pleated_filter_real",center+Vector3(6.5,.06,-1.55))
        model(props,"warehouse_safety_cone_real",center+Vector3(-7.2,0,1.3))
        model(props,"wall_conduit_vertical_real",center+Vector3(-2.6,0,-1.9))
    else:
        model(props,"utility_cart_two_shelf_real",center+Vector3(-6.0,0,1.3),.2,true)
        model(props,"warehouse_shelf_real",center+Vector3(7.0,0,1.55),0,true)
        model(props,"packing_paper_roll_real",center+Vector3(9.2,0,1.5))
        model(props,"flat_shipping_box_real",center+Vector3(10.0,0,1.7))
        model(props,"hvac_pleated_filter_real",center+Vector3(-13.0,0,1.55))
        model(props,"hvac_pleated_filter_real",center+Vector3(-13.0,.06,1.55))
        model(props,"wall_conduit_vertical_real",center+Vector3(3.0,0,-1.9))

func _service_hall(props: Node3D, center: Vector3, y: float) -> void:
    model(props,"wall_tool_shadowboard_real",center+Vector3(1.5,-.02,3.92))
    model(props,"wet_floor_bucket_wringer_real",center+Vector3(-2.8,0,-2.8),.4,true)
    model(props,"warehouse_safety_cone_real",center+Vector3(2.9,0,-3.0))
    model(props,"waste_bin_real",center+Vector3(-2.3,0,3.3),0,true)

func _security_office(props: Node3D, center: Vector3, y: float) -> void:
    # 8x4 management office; the 3F instance holds the office-record objective at
    # room centre, so the centre stays open.
    model(props,"desk_veneer_real",center+Vector3(-2.6,0,-.9),PI,true)
    model(props,"chair_task_olive_real",center+Vector3(-2.6,0,.1),PI,true)
    model(props,"flat_panel_monitor_real",center+Vector3(-2.6,.77,-1.05),PI)
    model(props,"paper_stack_real",center+Vector3(-2.2,.77,-.75))
    model(props,"desk_telephone_real",center+Vector3(-3.0,.77,-.8),.5)
    model(props,"office_pedestal_fixed_real",center+Vector3(-1.2,0,-1.55),0,true)
    model(props,"notice_board_real",center+Vector3(-0.2,-.02,-1.92))
    model(props,"first_aid_case_real",center+Vector3(1.8,1.4,-1.92))
    model(props,"office_visitor_bench_real",center+Vector3(2.7,0,1.2),PI*.5,true)
    model(props,"waste_bin_real",center+Vector3(3.4,0,-1.5),0,true)
    model(props,"paper_stack_real",center+Vector3(-1.2,.6,-1.55))

func _wc(props: Node3D, center: Vector3, y: float) -> void:
    model(props,"toilet_body_real",center+Vector3(-1.1,0,-1.5),PI,true)
    model(props,"toilet_body_real",center+Vector3(.4,0,-1.5),PI,true)
    model(props,"pedestal_basin_real",center+Vector3(2.0,0,-1.55),PI,true)
    model(props,"mirror_frame_real",center+Vector3(2.0,1.55,-1.93))
    model(props,"wall_hand_sanitizer_station_real",center+Vector3(-2.6,1.3,-1.92))
    model(props,"floor_drain_grate_real",center+Vector3(2.0,.012,-.5))
    model(props,"waste_bin_real",center+Vector3(2.7,0,-.9),0,true)

func _janitor(props: Node3D, center: Vector3, y: float) -> void:
    model(props,"janitorial_wringing_cart_real",center+Vector3(-1.4,0,-1.3),.3,true)
    model(props,"wet_floor_bucket_wringer_real",center+Vector3(1.0,0,-1.4),0,true)
    model(props,"folding_caution_floor_sign_real",center+Vector3(1.1,0,.4),.5,true)
    model(props,"utility_bucket_real",center+Vector3(-1.5,0,.8))

func _electrical(props: Node3D, center: Vector3, y: float) -> void:
    model(props,"distribution_box_real",center+Vector3(.5,1.4,-1.92))
    model(props,"distribution_box_real",center+Vector3(1.4,1.4,-1.92))
    model(props,"wall_conduit_vertical_real",center+Vector3(-2.4,.5,-1.9))
    model(props,"wall_conduit_vertical_real",center+Vector3(2.6,.5,-1.9))
    model(props,"utility_cart_two_shelf_real",center+Vector3(1.9,0,.7),.2,true)
    model(props,"fire_extinguisher_real",center+Vector3(-2.5,.92,-1.8))
    model(props,"warehouse_safety_cone_real",center+Vector3(-2.0,0,.6))

func _freight(props: Node3D, center: Vector3, y: float) -> void:
    model(props,"warehouse_pallet_real",center+Vector3(-.7,0,-.65),0,true)
    model(props,"carton_open_real",center+Vector3(-.7,.15,-.65))
    model(props,"warehouse_handtruck_real",center+Vector3(.7,0,-.65))
    model(props,"warehouse_shelf_real",center+Vector3(2.2,0,-1.55),PI,true)
    model(props,"flat_shipping_box_real",center+Vector3(2.5,.0,1.3))
    model(props,"flat_shipping_box_real",center+Vector3(2.9,.0,1.5),.4)
    model(props,"packing_paper_roll_real",center+Vector3(2.0,1.92,-1.55))
    model(props,"utility_bucket_real",center+Vector3(-2.4,0,1.2))

func _staff(props: Node3D, center: Vector3, y: float) -> void:
    box(props,Vector3(1.8,.78,.8),center+Vector3(1.8,.39,.8),"wood_light")
    model(props,"office_visitor_bench_real",center+Vector3(1.6,0,1.55),PI,true)
    model(props,"notice_board_real",center+Vector3(-2.2,-.02,1.92))
    model(props,"waste_bin_real",center+Vector3(2.4,0,-1.6),0,true)
    model(props,"suggestion_box_locked_real",center+Vector3(-2.5,0,-1.6))

## Candidate uses the same spatial cells and only stock, static, opaque boxes.
## Keep the historical exact-size groups for rollback and for materials that
## depend on local UVs, texture channels outside our world-space PBR contract,
## or nondefault mesh/instance state.
static func unit_box_batches_enabled() -> bool:
    return OS.get_environment("CQB_MALL_UNIT_BOX_BATCHES") != "0"

static func unit_box_eligible(mi: MeshInstance3D) -> bool:
    var mesh := mi.mesh as BoxMesh
    var mat := mi.material_override as StandardMaterial3D
    if mesh == null or mat == null or mesh.size.x <= 0 or mesh.size.y <= 0 or mesh.size.z <= 0 or not mesh.size.is_finite():
        return false
    # Forward+ MultiMesh uses its model basis for normals. Axis-aligned
    # box face normals keep their direction under positive size scaling;
    # do not normalize shear, negative scale, or already-scaled transforms.
    var basis := mi.global_transform.basis
    if basis.determinant() <= 0 or not basis.is_equal_approx(basis.orthonormalized()):
        return false
    if mesh.subdivide_width != 0 or mesh.subdivide_height != 0 or mesh.subdivide_depth != 0 or mesh.flip_faces or mesh.add_uv2 or mesh.material != null:
        return false
    if mi.get_surface_override_material(0) != null or mi.material_overlay != null or mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON or mi.layers != 1 or not mi.is_visible_in_tree():
        return false
    if mi.visibility_range_begin != 0 or mi.visibility_range_end != 0 or mi.extra_cull_margin != 0 or mi.custom_aabb != AABB():
        return false
    if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.anisotropy_enabled or mat.heightmap_enabled or mat.uv2_triplanar or mat.detail_enabled or mat.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
        return false
    # Restrict textured variants to the existing world-space scan channels.
    # New/custom local-UV materials fall back rather than assuming equivalence.
    for property in mat.get_property_list():
        var field: String = property.name
        if field.ends_with("_texture") and mat.get(field) is Texture2D:
            if field not in ["albedo_texture","normal_texture","roughness_texture","metallic_texture","ao_texture"] or not (mat.uv1_triplanar and mat.uv1_world_triplanar):
                return false
    return not mat.ao_on_uv2

static func _cell(mi: MeshInstance3D) -> Vector3i:
    var p: Vector3 = mi.global_position
    return Vector3i(floori(p.x/16),floori((p.y+3.6)/4.2),floori(p.z/16))

static func _unit_transform(root: Node3D, mi: MeshInstance3D) -> Transform3D:
    return root.global_transform.affine_inverse()*mi.global_transform*Transform3D(Basis.from_scale(mi.mesh.size),Vector3.ZERO)

func batch_primitives(root: Node3D) -> int:
    var groups: Dictionary = {}
    _collect_batches(root,groups,use_unit_box_batches)
    var unit: BoxMesh
    var baseline: Dictionary = {}
    var unit_groups := 0
    var unit_instances := 0
    if use_unit_box_batches:
        unit = BoxMesh.new()
        unit.size = Vector3.ONE
        _collect_batches(root,baseline,false)
    for key: String in groups:
        var rows: Array = groups[key]
        var normalized := key.begins_with("unit:")
        var batch := MultiMeshInstance3D.new()
        var multi := MultiMesh.new()
        multi.transform_format = MultiMesh.TRANSFORM_3D
        multi.mesh = unit if normalized else rows[0].mesh
        multi.instance_count = rows.size()
        batch.multimesh = multi
        batch.material_override = rows[0].material_override
        root.add_child(batch)
        if normalized:
            unit_groups += 1
            unit_instances += rows.size()
        for i in rows.size():
            var mi: MeshInstance3D = rows[i]
            # Only the render-instance transform is scaled. Reparent exact
            # original child/collider transforms before freeing the old mesh.
            multi.set_instance_transform(i,_unit_transform(root,mi) if normalized else root.global_transform.affine_inverse()*mi.global_transform)
            for child in mi.get_children(): child.reparent(root,true)
            mi.free()
    if use_unit_box_batches:
        unit_box_batch_stats = {"profile":"mall-unit-box-batches-v1","exact_size_groups":baseline.size(),"groups":groups.size(),"unit_groups":unit_groups,"unit_instances":unit_instances}
    return groups.size()

func _collect_batches(node: Node, groups: Dictionary, normalize := false) -> void:
    if node is MeshInstance3D and node.get_meta("mall_primitive",false) and node.mesh is BoxMesh and node.material_override != null:
        # Same cells as the historical batching; no cross-floor merging.
        var cell := _cell(node)
        var key := str(cell)+str(node.mesh.size)+str(node.material_override.get_instance_id())
        if normalize and unit_box_eligible(node):
            key = "unit:"+str(cell)+str(node.material_override.get_instance_id())
        if not groups.has(key): groups[key] = []
        groups[key].append(node)
    for child in node.get_children(): _collect_batches(child,groups,normalize)

## Group only non-cover bodies within one fixture and penetration material.
## Every CollisionShape3D/world transform is preserved: not an inflated AABB proxy.
func _compound(item: Node3D) -> int:
    var groups: Dictionary = {}
    var removed := 0
    for node in item.find_children("*","StaticBody3D",true,false):
        var body := node as StaticBody3D
        if body.has_meta("mall_cover_box"):continue
        var key: String = body.get_meta("pen_mat","metal")
        if not groups.has(key):
            var merged := StaticBody3D.new()
            merged.collision_layer = 1
            merged.collision_mask = 0
            merged.set_meta("pen_mat",key)
            merged.name = "FixtureCollision_"+key
            item.add_child(merged)
            groups[key] = merged
        for shape in body.get_children():shape.reparent(groups[key],true)
        body.free()
        removed += 1
    return removed-groups.size()

func _identity(root: Node3D, level: Dictionary, elevations: Dictionary) -> void:
    var names := {"b1":"B1  后勤 / 收货", "1f":"1F  零售 / 服务", "2f":"2F  阅读 / 生活", "3f":"3F  餐饮 / 管理"}
    var tones := {"b1":Color("5b7981"),"1f":Color("8b704b"),"2f":Color("536c68"),"3f":Color("975c48")}
    for id: String in tones:
        var m := StandardMaterial3D.new()
        m.albedo_color = tones[id]
        m.roughness = .8
        materials["identity_"+id] = m
    for room: Dictionary in level.rooms:
        var b: Array = room.bounds
        var y: float = elevations[room.floor]
        var x: float = (b[0]+b[1])*.5
        var z: float = (b[2]+b[3])*.5
        var id: String = room.id.get_slice(".",1)
        if id.begins_with("shop_"):
            var west: bool = id in ["shop_wn","shop_ws"]
            var edge: float = b[1]+.14 if west else b[0]-.14
            var facing := PI*.5 if west else -PI*.5
            # Above eye-line, wholly above the exported door lintel: never changes portal clearance.
            box(root,Vector3(.10,.55,(b[3]-b[2])-.45),Vector3(edge,y+2.9,z),"identity_"+room.floor,false)
            box(root,Vector3(.12,.045,(b[3]-b[2])-.45),Vector3(edge,y+2.59,z),"led_warm",false)
            sign_at(root,room.floor.to_upper()+"   "+room.label,Vector3(edge+(.08 if west else -.08),y+2.9,z),facing)
        if id in ["gallery_n","gallery_s"]:
            # Low profile terrazzo border, no collision lip. Keep the center path legible.
            for side in [-1.0,1.0]:
                box(root,Vector3(b[1]-b[0]-.3,.006,.11),Vector3(x,y+.005,z+side*2.65),"identity_"+room.floor,false)
        if id=="lobby":
            box(root,Vector3(5.8,.85,.10),Vector3(x,y+2.7,b[2]+.1),"metal_dark",false)
            var board := sign_at(root,names[room.floor]+"\n← 西梯  /  东梯 →    北侧：后勤通道",Vector3(x,y+2.7,b[2]+.18))
            board.font_size = 36
            board.pixel_size = .006
            board.modulate = Color("f0eee1")
        if not use_finish_v2 and id in ["service_w","service_e"]:
            sign_at(root,"疏散梯 ↑   "+room.floor.to_upper()+"\n后勤区域 · 非营业通道",Vector3(x,y+2.3,b[2]+.15))

## Final visual layer is deliberately collision-free and above/against existing fixtures.
## Room/door geometry and the navigation source remain owned by the city export.
func _finish_interiors(root: Node3D, level: Dictionary, elevations: Dictionary) -> void:
    var brands := {
        "1f.shop_wn":["衣 序 / THREAD","服饰 · 新季陈列","red"],
        "1f.shop_ws":["日 常 / DAILY","便利零售 · 食品饮料","identity_1f"],
        "1f.shop_en":["像 素 / PIXEL","数码体验 · 移动设备","screen_blue"],
        "1f.shop_es":["栖 居 / NEST","家居陈设 · 日用生活","wood_light"],
        "2f.shop_wn":["纸 间 / PAPER","阅读空间 · 文学艺术","identity_2f"],
        "2f.shop_ws":["字 里 / READ","书店阅读区 · 安静阅览","identity_2f"],
        "2f.shop_en":["步 履 / STRIDE","运动装备 · 城市户外","red"],
        "2f.shop_es":["光 年 / LUMEN","文创礼品 · 设计收藏","screen_blue"],
        "3f.shop_wn":["焙 时 / BAKE","面包烘焙 · 现制饮品","wood_light"],
        "3f.shop_ws":["茶 叙 / TEA","茶饮 · 休憩空间","identity_2f"],
        "3f.shop_en":["食 集 / TABLE","简餐 · 开放厨房","red"],
        "3f.shop_es":["午 后 / NOON","咖啡 · 轻食","identity_1f"]}
    var ads := {"gallery_n":["季末特惠 · 满 300 减 80","会员日 · 双倍积分"],"gallery_s":["新店开业 · 二层文创","周末市集 · 南广场"]}
    for room: Dictionary in level.rooms:
        var b: Array = room.bounds
        var y: float = elevations[room.floor]
        var x: float = (b[0]+b[1])*.5
        var z: float = (b[2]+b[3])*.5
        var id: String = room.id.get_slice(".",1)
        var detail := Node3D.new()
        detail.name = "Finish_"+room.id.replace(".","_")
        detail.set_meta("mall_finish",true)
        root.add_child(detail)
        if id.begins_with("shop_"):
            var west: bool = id in ["shop_wn","shop_ws"]
            var wall_x: float = b[0]+.16 if west else b[1]-.16
            var yaw: float = PI*.5 if west else -PI*.5
            var inward: float = 1.0 if west else -1.0
            var brand: Array = brands.get(room.id,[room.label,"仓储物流 · 内部作业","identity_b1"])
            # Wall-mounted feature panels avoid the rear-door centreline.
            for dz in [-3.6,3.6]:
                box(detail,Vector3(.07,1.85,1.6),Vector3(wall_x,y+1.45,z+dz),brand[2],false)
                var poster := sign_at(detail,brand[0]+"\n"+brand[1],Vector3(wall_x+inward*.055,y+1.5,z+dz),yaw)
                poster.font_size = 30
                poster.pixel_size = .004
                poster.modulate = Color("f0eee1")
            # Individual ceiling rafts and recessed-looking track lights, above 2.6m.
            box(detail,Vector3(5.8,.12,6.6),Vector3(x,y+3.17,z),"ceiling_panel" if use_finish_v2 else "metal_dark",false)
            for dx in [-2.1,2.1]:
                box(detail,Vector3(.11,.08,5.4),Vector3(x+dx,y+3.06,z),"black",false)
                if not (use_local_fixtures and FixtureLighting.has_fixture(room)):
                    for dz in [-2.0,0.0,2.0]:
                        box(detail,Vector3(.3,.12,.38),Vector3(x+dx,y+2.97,z+dz),"led_warm",false)
            # Merchandise on existing wall fixtures, never a new floor obstruction.
            if room.floor in ["1f","2f"]:
                for dz in [-2.4,2.4]:
                    for row in 3:
                        for column in 4:
                            var pos := Vector3(wall_x+inward*.46,y+.52+row*.4,z+dz-.6+column*.4)
                            if room.id in ["1f.shop_en","2f.shop_es"]:
                                box(detail,Vector3(.06,.22,.26),pos,"screen_blue",false)
                            elif room.id in ["1f.shop_wn","2f.shop_en"]:
                                box(detail,Vector3(.10,.28,.25),pos,"red" if column%2==0 else "beige",false)
                            else:
                                box(detail,Vector3(.12,.26,.19),pos,"wood_light" if column%2==0 else "white",false)
        if id in ["gallery_n","gallery_s"]:
            # M4: remove the floating decorative ribs seen in the native review.
            # They are not structural members or actual lamp supports.
            if not use_finish_v2:
                for dx in [-9.0,-6.0,-3.0,0.0,3.0,6.0,9.0]:
                    box(detail,Vector3(.10,.20,4.8),Vector3(x+dx,y+3.10,z),"wood_light",false)
            if not use_rooted_foliage:
                for dx in [-8.0,8.0]:
                    for leaf in 5:
                        var foliage := MeshInstance3D.new()
                        var mesh := SphereMesh.new()
                        mesh.radius = .29
                        mesh.height = .75
                        mesh.radial_segments = 6
                        mesh.rings = 3
                        foliage.mesh = mesh
                        foliage.material_override = material("identity_2f")
                        detail.add_child(foliage)
                        foliage.position = Vector3(x+dx+(leaf-2)*.24,y+1.64,z+1.65)
                        foliage.rotation.z = (leaf-2)*.17
                        meshes += 1
            if not use_finish_v2:
                for i in 2:
                    var ad := sign_at(detail,ads[id][i],Vector3(x+(6.0 if i==1 else -6.0),y+1.9,z-4.93 if id=="gallery_n" else z+4.93))
                    ad.font_size = 26
                    ad.pixel_size = .005
                    ad.modulate = Color("e8d9b0")
        if id in ["lobby","south_w","south_e","gallery_w","gallery_e"] or (id=="atrium" and room.floor in ["b1","1f"]):
            box(detail,Vector3(minf(7.0,b[1]-b[0]-1.0),.12,minf(5.0,b[3]-b[2]-1.0)),Vector3(x,y+3.17,z),"ceiling_panel" if use_finish_v2 else "metal_dark",false)
            # These two rails do not carry fixtures. Keep the actual shop
            # tracks above, but remove unused public-area rails in M4.
            if not use_finish_v2:
                for dx in [-1.8,1.8]:
                    box(detail,Vector3(.11,.08,minf(4.0,b[3]-b[2]-1.4)),Vector3(x+dx,y+3.06,z),"black",false)
        if id=="lobby" and not use_finish_v2:
            # This second directory has no backing board; keep only the mounted one in _identity.
            var board := sign_at(detail,"南 门 / SOUTH GATE    "+room.floor.to_upper()+"\n3F 餐饮 · 管理室    2F 阅读 · 生活\n1F 零售 · 服务    B1 仓储 · 收货",Vector3(x,y+2.75,b[3]-.18),PI)
            board.font_size = 28
            board.pixel_size = .005
        if not use_finish_v2 and (id in ["service_w","service_e","service_turn"] or room.purpose=="stairwell"):
            var sign := sign_at(detail,"安 全 出 口 / EXIT  →\n"+room.floor.to_upper()+"  疏散楼梯 · 保持畅通",Vector3(x,y+2.4,b[2]+.18))
            sign.font_size = 28
            sign.pixel_size = .005
            sign.modulate = Color("8bd8ab")
        if not use_finish_v2 and room.id in ["3f.security","b1.shop_ws"]:
            var task := sign_at(detail,"管理办公室 · 行动目标" if room.floor=="3f" else "收货仓储 · 行动目标",Vector3(x,y+2.6,b[3]-.2))
            task.font_size = 32
            task.pixel_size = .005

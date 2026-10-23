extends RefCounted
## Runtime-only dressing. Structural coordinates stay in procedural-city's export.
const ROOT := "res://assets/environment/mall_reset/reused/"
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
    var palette := {"metal":Color("7d8589"),"metal_dark":Color("343b40"),"black":Color("171c22"),"white":Color("dfddd4"),"wood_light":Color("a48a65"),"beige":Color("c4bba5"),"fabric_dark":Color("38474e"),"cardboard":Color("99754e"),"red":Color("a64636"),"glass":Color("83a7ab"),"screen_blue":Color("204a64"),"led_warm":Color("f0dab0")}
    var m := StandardMaterial3D.new()
    m.albedo_color = palette.get(key, Color("86928e"))
    m.roughness = .78
    if key == "led_warm":
        m.emission_enabled = true
        m.emission = Color("ffe2ab")
        m.emission_energy_multiplier = 1.2
    if key in ["metal", "metal_dark"]: m.metallic = .65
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
        body.set_meta("pen_mat", "wood" if key in ["wood_light", "cardboard"] else "metal")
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
    instances += 1
    real_instances += 1
    return instance

func _mesh_collisions(node: Node) -> void:
    if node is MeshInstance3D and node.mesh != null:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        body.set_meta("pen_mat", "wood")
        node.add_child(body)
        var collider := CollisionShape3D.new()
        collider.shape = node.mesh.create_trimesh_shape()
        body.add_child(collider)
        bodies += 1
    for child in node.get_children():
        if not child is StaticBody3D: _mesh_collisions(child)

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
        # Keep central room anchors, portal approaches, cores and service lanes clear.
        if local_id.begins_with("shop_"):
            var west: bool = local_id in ["shop_wn","shop_ws"]
            var wall_x: float = b[0]+1.15 if west else b[1]-1.15
            var yaw: float = PI*.5 if west else -PI*.5
            if room.floor == "b1":
                for dz in [-2.4,2.4]:
                    model(props,"warehouse_pallet_real",Vector3(wall_x,y,center.z+dz),yaw,true)
                    model(props,"carton_open_real",Vector3(wall_x,y+.15,center.z+dz))
                    model(props,"storage_tote_empty_real",Vector3(wall_x+(1.4 if west else -1.4),y,center.z+dz))
                model(props,"warehouse_handtruck_real",center+Vector3(2,0,2.7))
            elif room.floor == "3f":
                if local_id.ends_with("n"):
                    for dz in [-2.0,2.0]:
                        retail(props,"fridge_display",Vector3(wall_x,y,center.z+dz),yaw)
                    model(props,"shop_counter_real",center+Vector3(0,0,2.7),0,true)
                    model(props,"checkout_terminal_real",center+Vector3(0,1,2.7))
                else:
                    for dx in [-2.3,2.3]:
                        for dz in [-2.3,2.3]:
                            box(props,Vector3(1.2,.78,.8),center+Vector3(dx,.39,dz),"wood_light")
                            box(props,Vector3(1.2,.45,.5),center+Vector3(dx,.225,dz+.9),"fabric_dark")
            else:
                for dz in [-2.4,2.4]:
                    retail(props,"shop_shelf_wall",Vector3(wall_x,y,center.z+dz),yaw)
                for dz in [-2.3,2.3]:
                    retail(props,"gondola_shelf" if room.floor=="1f" else "display_case",center+Vector3(0,0,dz))
                model(props,"shop_counter_real",center+Vector3(2.0 if west else -2.0,0,2.7),0,true)
                model(props,"checkout_terminal_real",center+Vector3(2.0 if west else -2.0,1.0,2.7))
                model(props,"shopping_basket_real",center+Vector3(2.6 if west else -2.6,0,2.0))
                model(props,"medicine_bottle_real" if local_id=="shop_en" else "storage_tote_empty_real",Vector3(wall_x,y+.15,center.z-2.4))
            var back_sign := sign_at(props,"员工通道",Vector3(b[0]+.15 if west else b[1]-.15,y+2.72,center.z),yaw)
            back_sign.font_size = 28
            back_sign.pixel_size = .006
            box(props,Vector3((b[1]-b[0])-.4,.25,.12),Vector3(center.x,y+2.6,b[3]-.15),colors[room.floor],false)
            sign_at(props,room.label,Vector3(center.x,y+2.8,b[3]-.3))
        elif local_id in ["south_w","south_e"]:
            model(props,"shop_counter_real",center+Vector3(-3,0,-2),0,true)
            model(props,"checkout_terminal_real",center+Vector3(-3,1,-2))
            retail(props,"fridge_display",center+Vector3(4,0,-2))
            for dx in [-3.0,3.0]:
                # Low seating / tables break open floor without blocking the central passage.
                box(props,Vector3(1.5,.78,.8),center+Vector3(dx,.39,1.5),"wood_light")
                box(props,Vector3(1.5,.45,.55),center+Vector3(dx,.225,2.6),colors[room.floor])
            sign_at(props,room.label,Vector3(center.x,y+2.8,b[3]-.3))
        elif local_id == "security":
            box(props,Vector3(2,.78,.8),center+Vector3(0,.39,-.9),"wood_light")
            retail(props,"cash_register",center+Vector3(0,.78,-.9))
            box(props,Vector3(.9,1.65,.45),center+Vector3(2.4,.825,0),"metal_dark")
        elif local_id in ["freight","janitor","electrical"]:
            model(props,"warehouse_pallet_real",center+Vector3(-.7,0,-.65),0,true)
            model(props,"carton_open_real",center+Vector3(-.7,.15,-.65))
            model(props,"warehouse_handtruck_real",center+Vector3(.7,0,-.65))
        elif local_id == "wc":
            # Placeholder sanitary fixtures, not a claim of building-code compliance.
            for dx in [-1.6,0.0,1.6]:
                box(props,Vector3(.6,.8,.5),center+Vector3(dx,.4,-1),"white")
                box(props,Vector3(.06,2,1.3),center+Vector3(dx+.55,1,-.7),"beige")
        elif local_id == "staff":
            box(props,Vector3(1.8,.78,.8),center+Vector3(1.8,.39,.8),"wood_light")
        elif local_id in ["gallery_n", "gallery_s"]:
            # Two offset tall planters: bounded public sightline, no central choke.
            for dx in [-8.0,8.0]:
                box(props,Vector3(1.6,1.2,.7),center+Vector3(dx,.6,1.65),"beige")
                box(props,Vector3(1.35,.4,.5),center+Vector3(dx,1.4,1.65),"fabric_dark",false)
        if room.purpose not in ["stairwell", "courtyard", "atrium"]:
            box(props,Vector3(minf(3.0,(b[1]-b[0])*.5),.04,.18),center+Vector3(0,3.05,0),"led_warm",false)

    _identity(root,level,elevations)
    _finish_interiors(root,level,elevations)
    var batches := batch_primitives(root)
    return {"compound_body_savings":compound_savings,"collision_shapes_preserved":true,"primitive_batches":batches,"instances":instances,"real_model_instances":real_instances,"collision_bodies":bodies-compound_savings,"primitive_meshes":meshes}

func batch_primitives(root: Node3D) -> int:
    var groups: Dictionary = {}
    _collect_batches(root,groups)
    for key: String in groups:
        var rows: Array = groups[key]
        var batch := MultiMeshInstance3D.new()
        var multi := MultiMesh.new()
        multi.transform_format = MultiMesh.TRANSFORM_3D
        multi.mesh = rows[0].mesh
        multi.instance_count = rows.size()
        batch.multimesh = multi
        batch.material_override = rows[0].material_override
        root.add_child(batch)
        for i in rows.size():
            var mi: MeshInstance3D = rows[i]
            multi.set_instance_transform(i,root.global_transform.affine_inverse()*mi.global_transform)
            for child in mi.get_children(): child.reparent(root,true)
            mi.free()
    return groups.size()

func _collect_batches(node: Node, groups: Dictionary) -> void:
    if node is MeshInstance3D and node.get_meta("mall_primitive",false):
        var size: Vector3 = node.mesh.size
        # Spatially bounded batches: avoid one store drawing every identical shelf on all floors.
        var p: Vector3 = node.global_position
        var cell := Vector3i(floori(p.x/16),floori((p.y+3.6)/4.2),floori(p.z/16))
        var key := str(cell)+str(size)+str(node.material_override.get_instance_id())
        if not groups.has(key): groups[key] = []
        groups[key].append(node)
    for child in node.get_children(): _collect_batches(child,groups)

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
        if id in ["service_w","service_e"]:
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
            box(detail,Vector3(5.8,.12,6.6),Vector3(x,y+3.17,z),"metal_dark",false)
            for dx in [-2.1,2.1]:
                box(detail,Vector3(.11,.08,5.4),Vector3(x+dx,y+3.06,z),"black",false)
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
            # A suspended architectural rhythm frames, rather than fills, the atrium.
            for dx in [-9.0,-6.0,-3.0,0.0,3.0,6.0,9.0]:
                box(detail,Vector3(.10,.20,4.8),Vector3(x+dx,y+3.10,z),"wood_light",false)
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
        if id=="lobby":
            # Directory high on the north fascia, leaving every doorway untouched.
            var board := sign_at(detail,"南 门 / SOUTH GATE    "+room.floor.to_upper()+"\n3F 餐饮 · 管理室    2F 阅读 · 生活\n1F 零售 · 服务    B1 仓储 · 收货",Vector3(x,y+2.75,b[3]-.18),PI)
            board.font_size = 28
            board.pixel_size = .005
        if id in ["service_w","service_e","service_turn"] or room.purpose=="stairwell":
            var sign := sign_at(detail,"安 全 出 口 / EXIT  →\n"+room.floor.to_upper()+"  疏散楼梯 · 保持畅通",Vector3(x,y+2.4,b[2]+.18))
            sign.font_size = 28
            sign.pixel_size = .005
            sign.modulate = Color("8bd8ab")
        if room.id in ["3f.security","b1.shop_ws"]:
            var task := sign_at(detail,"管理办公室 · 行动目标" if room.floor=="3f" else "收货仓储 · 行动目标",Vector3(x,y+2.6,b[3]-.2))
            task.font_size = 32
            task.pixel_size = .005

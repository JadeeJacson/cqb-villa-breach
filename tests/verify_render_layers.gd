extends Node3D
## Structural witnesses for actual camera/lamp layer semantics. Rendered image
## brightness is checked separately; headless can never certify the picture.
var checks := 0
var failed := 0
func _ok(value: bool,label: String) -> void:
    checks += 1
    if not value:
        failed += 1
    print("  OK   " if value else "[FAIL] ",label)
func _ready() -> void:
    _run.call_deferred()
func _run() -> void:
    var old := OmniLight3D.new()
    old.light_energy = .6
    old.visible = false
    var initial_energy := old.light_energy
    add_child(old)
    var masked := OmniLight3D.new()
    masked.light_cull_mask = 1
    add_child(masked)
    var actor := Player.new()
    add_child(actor)
    actor.set_physics_process(false)
    actor.set_process(false)
    var rig: ViewModelRig = actor.weapon_mgr.vm
    _ok(actor.cam.cull_mask & ViewModelRig.VM_LAYER == 0,"main camera still excludes overlay geometry")
    _ok(rig.vm_cam.cull_mask == ViewModelRig.VM_LAYER,"VM camera remains isolated, not rendering the world twice")
    _ok(rig.vm_viewport.world_3d == actor.get_world_3d(),"overlay shares the real world")
    _ok(old.layers == 1 | ViewModelRig.VM_LAYER,"existing default-layer room lamp visible to both cameras")
    _ok(old.light_energy == initial_energy and not old.visible,"bridge never turns hidden room lamps back on or changes energy")
    _ok(masked.layers == 1 and masked.light_cull_mask == 1,"explicit affected-geometry restriction is preserved")
    var fills := 0
    for child in rig.get_children():
        if child is Light3D:
            fills += 1
    _ok(fills == 0,"no permanent readability fill lamp remains")
    var late := SpotLight3D.new()
    late.layers = 4
    add_child(late)
    _ok(late.layers == 4 | ViewModelRig.VM_LAYER,"late room/flash light preserves original bits and receives VM bit")
    var other_world := SubViewport.new()
    other_world.own_world_3d = true
    add_child(other_world)
    var foreign := OmniLight3D.new()
    other_world.add_child(foreign)
    _ok(foreign.layers == 1,"different-world lights are untouched")
    Effects.level_root = self
    Effects.muzzle_flash(Vector3(0,1,0))
    var shared := false
    for light in get_tree().get_nodes_in_group("flash_lights"):
        if is_ancestor_of(light) and light.layers & ViewModelRig.VM_LAYER:
            shared = true
    _ok(shared,"late pooled world muzzle pulse illuminates both render passes")
    _ok(not actor.weapon_mgr.weapons[0].has_method("_vm_muzzle_light"),"redundant second muzzle-light path removed")
    print("[RENDER-LAYERS] checks=%d failed=%d" % [checks,failed])
    get_tree().quit(failed)

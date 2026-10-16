extends Node
## Actual scene + dispatched input. Enemy AI remains active; not a mission playthrough.
var checks := 0
var failures := 0
func _ok(value: bool, label: String) -> void:
    checks+=1
    failures+=0 if value else 1
    print("  OK   " if value else "[FAIL] ",label)
func _ready() -> void:
    _run.call_deferred()
func _key(code: Key) -> void:
    var event := InputEventKey.new()
    event.keycode=code
    event.physical_keycode=code
    event.pressed=true
    Input.parse_input_event(event)
    await get_tree().process_frame
    event=InputEventKey.new()
    event.keycode=code
    event.physical_keycode=code
    Input.parse_input_event(event)
    await get_tree().process_frame
func _settle(view: Node) -> bool:
    var deadline := Time.get_ticks_msec()+45000
    while (view.busy or not is_instance_valid(view.session) or not view.session.ready_for_play) and Time.get_ticks_msec()<deadline:
        await get_tree().process_frame
    return not view.busy and is_instance_valid(view.session) and view.session.ready_for_play
func _run() -> void:
    var view: Node = load("res://scenes/dev/villa_basement_cqb_slice.tscn").instantiate()
    add_child(view)
    _ok(await _settle(view),"actual slice ready within budget")
    if not is_instance_valid(view.session) or not view.session.ready_for_play:
        _finish(view)
        return
    for draw in 3:
        await get_tree().process_frame
    var overlay := view.get_node_or_null("CombatOverlay")
    _ok(overlay is CanvasLayer and overlay.layer>5,"slice combat HUD renders above production gun viewport")
    _ok(overlay!=null and overlay.get_node_or_null("Reticle")!=null,"slice provides a center aiming reference")
    var ammo := overlay.get_node_or_null("Ammo") if overlay!=null else null
    _ok(ammo is Label and ammo.text.contains("%d / %d" % [view.session.actor.weapon_mgr.current().ammo_in_mag,view.session.actor.weapon_mgr.current().reserve_rounds()]),"slice shows actual current weapon ammo")
    var ident: int = view.session.get_instance_id()
    var weapon: Weapon = view.session.actor.weapon_mgr.current()
    weapon.ammo_in_mag-=1  # Fixture: one expended round, not forced reload state.
    await _key(KEY_R)
    _ok(is_instance_valid(view.session) and view.session.get_instance_id()==ident and not view.busy,"R reload never destroys/rebuilds the mission")
    if is_instance_valid(weapon):
        _ok(weapon.is_reloading,"R reaches real Weapon.start_reload")
    else:
        _ok(false,"original weapon survives R")
    await _settle(view)
    ident=view.session.get_instance_id()
    await _key(KEY_2)
    for frame in 40:
        await get_tree().physics_frame
    _ok(not view.busy and view.session.get_instance_id()==ident,"2 switches weapon without restarting outside")
    _ok(not view.busy and view.session.actor.weapon_mgr.current_index==1,"2 reaches production second weapon slot")
    await _settle(view)
    ident=view.session.get_instance_id()
    await _key(KEY_1)
    for frame in 40:
        await get_tree().physics_frame
    _ok(not view.busy and view.session.get_instance_id()==ident,"1 switches weapon without restarting inside")
    for row in [[KEY_F2,"outside"],[KEY_F1,"inside"],[KEY_F4,"inside"]]:
        await _settle(view)
        ident=view.session.get_instance_id()
        await _key(row[0])
        _ok(await _settle(view),"restart completes within budget: "+str(row[0]))
        _ok(view.session.get_instance_id()!=ident and view.entry==row[1],"dedicated function key restarts entire requested entry")
        _ok(view.session.manager._handled.is_empty() and view.session.manager.evidence_taken==0,"new mission has fresh objective counters")
        var anchor: Array = view.session.sample.definition.anchors[view.session.spec.entries[row[1]]].position
        _ok(view.session.actor.global_position.distance_to(Vector3(anchor[0],anchor[1],anchor[2]))<.15,"new mission starts on upper landing, not mid-run teleport")
    if DisplayServer.get_name()!="headless":
        await _key(KEY_ESCAPE)
        _ok(Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Esc releases cursor")
        await _key(KEY_ESCAPE)
        _ok(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"Esc recaptures cursor")
    else:
        print("[NOT-ASSESSED] headless display cannot validate captured cursor; use graphical run")
    _finish(view)
func _finish(view: Node) -> void:
    view.free()
    AudioManager.stop_all()
    await get_tree().process_frame
    print("[B1-SLICE-INPUT] checks=%d failed=%d" % [checks,failures])
    get_tree().quit(failures)

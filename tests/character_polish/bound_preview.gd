extends "res://tests/character_gameplay/weapon_pickup_preview.gd"
var civilian:Hostage
var rescued:=false
func _ready() -> void:
    super._ready()
    enemy.free();enemy=null
    civilian=Hostage.new();civilian.name="BoundSubject";add_child(civilian);civilian.set_process(false);civilian.set_physics_process(false)
    camera.position=Vector3(3.1,1.65,-3.8);camera.look_at(Vector3(0,.8,0))
    for node:Node in get_children():
        if node is CanvasLayer:
            for child:Node in node.get_children():
                if child is Label and child.text.begins_with("PHASE 02"):child.text="CHARACTER POLISH / BOUND TRANSITIONS"
                elif child is Label and child.text.begins_with("Real Enemy"):child.text="Real Hostage + capsule motor / controlled inputs, cuffs never removed"
func _physics_process(delta:float) -> void:
    if civilian==null or finished:return
    elapsed+=delta
    if elapsed>12:
        finished=true
        print("[BOUND-PREVIEW] complete bound=",civilian._rig.restraint.bound," mode=",civilian._rig.restraint.mode)
        Effects.level_root=null;AudioManager.request_quit(0);return
    if not rescued and elapsed>1:
        civilian.rescue()
        # Production director follows rescue with this real escort order. It
        # restores world/door collision; rescue alone deliberately has mask0.
        civilian.order_evac(Vector3(0,0,-4))
        rescued=true
    var moving:bool=(elapsed>3.7 and elapsed<5.0) or (elapsed>7.0 and elapsed<8.3)
    var sign_dir:float=-1.0 if elapsed<6.0 else 1.0
    civilian.velocity=Vector3(0,civilian.velocity.y-18*delta,sign_dir*1.15 if moving else 0.0)
    civilian.move_and_slide()
    civilian._rig.update(delta,1.15 if moving else 0.0);civilian._sync_blindfold()
    stage.text=("BOUND WALK / native locomotion" if moving else "BOUND IDLE / continuous stop") if civilian._rig.restraint.mode=="standing_bound" else civilian._rig.restraint.phase().to_upper()
    camera.position=civilian.global_position+Vector3(3.1,1.65,-3.8);camera.look_at(civilian.global_position+Vector3.UP*.8)

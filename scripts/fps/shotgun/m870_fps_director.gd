extends Node
## Production bridge: same Player/Weapon/ballistics; tube-feed commits happen in Weapon.
const Machine=preload("res://scripts/fps/shotgun/m870_action_machine.gd")
const View=preload("res://scripts/fps/shotgun/m870_fps_view.gd")
const Fx=preload("res://scripts/fps/fx/fps_muzzle_fx.gd")
const GdqLayers=preload("res://scripts/fps/exp/fps_gdq_layers.gd")
var wm
var player
var rig
var weapon
var view
var sm=Machine.new()
var slot:=-1
var active:=false
var input_source:=Callable()
var _throw_kind:="flash"
var _throw_notified:=false
var _session:=0
var _fire_latch:=false
var fx
var event_log:Array[Dictionary]=[]
var gdq=GdqLayers.new()
var _look_yaw:=0.0
var _look_pitch:=0.0
var _look_init:=false
var _was_on_floor:=true
var _fall_speed:=0.0
var _seen_feel:=-1

func setup(manager,actor,vm) -> bool:
    wm=manager;player=actor;rig=vm
    for i in wm.weapons.size():
        if wm.weapons[i].data.id in ["m870", "m870_realism"]:slot=i;break
    if slot<0:return false
    weapon=wm.weapons[slot]
    view=View.new();view.name="M870_FPS_Arms";rig.holder.add_child(view)
    view.pipe.gdq=gdq
    view.pipe.handling=view.pipe.HANDLING[String(weapon.data.id)]
    if not view.setup(weapon._model,weapon._m870,rig.vm_cam):
        push_error(view.failure);return false
    weapon.m870_managed=true
    weapon.m870_reload_request=func():sm.request("reload")
    view.visible=false
    sm.action_speed_query=_action_speed
    sm.ammo_query=func():return weapon.ammo_in_mag
    sm.reserve_query=func():return weapon.reserve_rounds()
    sm.ready_query=func():return not weapon.m870_needs_pump
    sm.event_emitted.connect(_event)
    fx=Fx.new();weapon._muzzle.add_child(fx);fx.setup(1<<9)
    return true

func is_managed() -> bool:return active and not sm.dead
func on_weapon_changed() -> void:
    var next:bool=wm.current_index==slot and not player.is_dead
    if next==active:return
    active=next
    sm.cancel(player.is_dead)
    view.cancel();view.visible=active;weapon.visible=false
    if active:
        _session+=1
        rig.vm_cam.fov=float(view.profile.view_fov_deg)
        sm._begin("draw")
        view.begin_draw()
        view.sample(0.0,sm.snapshot())
    else:
        weapon.is_reloading=false
        rig.vm_cam.fov=50.0
        fx.reset()
        weapon._m870.reset_motion()

func set_dead(value:bool) -> void:
    if value and not sm.dead:
        sm.cancel(true);weapon.is_reloading=false;view.cancel();view.visible=false;active=false;fx.reset()
    elif not value and sm.dead:
        sm.dead=false;on_weapon_changed()

func _pressed(action:String) -> bool:
    if input_source.is_valid():return bool(input_source.call(action)) # Test-only injection.
    if action=="aim":return player.aim_requested()
    return Input.is_action_pressed(action)
func _action_speed(phase:String) -> float:
    var scale:=1.0
    if phase in ["load_begin","shell","load_end","pump"] and "reload_time_scale" in weapon:
        scale=float(weapon.reload_time_scale)
    elif phase in ["draw","holster"] and "swap_time_scale" in wm:
        scale=float(wm.swap_time_scale)
    return 1.0/maxf(scale,0.01) if is_finite(scale) else 1.0
func dispose() -> void:
    set_dead(true)
    weapon.m870_managed=false
    weapon.m870_reload_request=Callable()
    if sm.event_emitted.is_connected(_event):sm.event_emitted.disconnect(_event)
    sm.action_speed_query=Callable()
    sm.ammo_query=Callable();sm.reserve_query=Callable();sm.ready_query=Callable()
    if is_instance_valid(view):view.queue_free()
    _fire_latch=false
func handle_input(event:InputEvent) -> bool:
    if not is_managed():return false
    if event.is_action_pressed("fire"):_fire_latch=true;return true
    if event.is_action_pressed("reload"):sm.request("reload");return true
    for kind in ["flash","frag"]:
        if event.is_action_pressed("throw_"+kind):
            var count:int=wm.flash_count if kind=="flash" else wm.frag_count
            if count<=0:wm.throw_changed.emit(kind,"rejected","no_ammo")
            elif not is_instance_valid(Effects.root()):wm.throw_changed.emit(kind,"rejected","scene_not_ready")
            elif sm.request("throw"):
                _throw_kind=kind;view.prop_kind=kind;_throw_notified=true
                AudioManager.play_2d("throw_pin",-12.0)
                wm.throw_changed.emit(kind,"prepare","")
            else:wm.throw_changed.emit(kind,"rejected","weapon_busy")
            return true
    # 检视走统一 inspect_weapon 动作（原先硬编码 KEY_J，玩家改键对它无效——P4-2 F2）
    if InputMap.has_action("inspect_weapon") and event.is_action_pressed("inspect_weapon"):
        sm.request("inspect");return true
    return false
func try_switch(index:int) -> bool:
    if not is_managed():return false
    if index>=0 and index<wm.weapons.size() and index!=slot:sm.request("switch",index)
    return true
func on_interact() -> bool:
    return is_managed() and sm.request("interact")
func on_melee() -> bool:
    if not is_managed():return false
    return sm.request("melee")
func tick(dt:float) -> void:
    if not is_managed():return
    var velocity:Vector3=player.velocity
    var grounded:bool=player.is_on_floor()
    if not grounded and _was_on_floor and velocity.y>0.1:view.pipe.on_jump()
    if grounded and not _was_on_floor:view.pipe.on_land(clampf(absf(_fall_speed)/8.0,0.0,1.0))
    _was_on_floor=grounded
    _fall_speed=velocity.y
    var inp:={"ads":_pressed("aim"),"fire":_pressed("fire") or _fire_latch,
        "ads_speed_scale":wm.ads_speed_scale if "ads_speed_scale" in wm else 1.0,
        "sprint":bool(player.get("_sprinting")),"on_floor":grounded,
        "crouch":player.is_crouched()}
    _fire_latch=false
    sm.step(dt,inp)
    if not active:return
    weapon.is_reloading=sm.phase in ["load_begin","shell","load_end"]
    var snap:Dictionary=sm.snapshot()
    snap["speed"]=Vector2(velocity.x,velocity.z).length()
    snap["vy"]=velocity.y
    if "long_gun_clearance" in player:snap["clearance"]=player.long_gun_clearance
    if "_yaw" in player and "_pitch" in player and dt>1.0e-5:
        var yaw:=rad_to_deg(float(player._yaw))
        var pitch:=rad_to_deg(float(player._pitch))
        if _look_init:
            snap["yaw_rate"]=clampf(wrapf(yaw-_look_yaw,-180.0,180.0)/dt,-900.0,900.0)
            snap["pitch_rate"]=clampf((pitch-_look_pitch)/dt,-900.0,900.0)
        _look_yaw=yaw;_look_pitch=pitch;_look_init=true
    if GameState.fps_feel!=_seen_feel:
        _seen_feel=GameState.fps_feel
        view.pipe.gdq=gdq if _seen_feel>0 else null
        view.pipe.gdq_gain=float([0.0,0.5,1.0][_seen_feel])
        view.pipe.feel=view.pipe.gdq_gain
    view.sample(dt,snap)
    fx.tick(dt)
    weapon._update_optic(sm.ads)
    wm.ads_amount=sm.ads;rig.ads_t=sm.ads

func _event(kind:String,payload:Dictionary) -> void:
    event_log.append({"event":kind,"phase":sm.phase,"serial":sm.serial})
    if event_log.size()>512:event_log.pop_front()
    match kind:
        "shot":
            var spread:float=lerpf(weapon.data.spread_hip_deg,weapon.data.spread_ads_deg,sm.ads)
            spread+=clampf(player.velocity.length()*0.25,0,2.2)
            if not player.is_on_floor():spread+=2.5
            if weapon.try_fire(spread):
                fx.fire(Vector2.ZERO,sm.ads)
                view.pipe.on_shot(Vector2.ZERO,sm.ads)
        "load_started":
            if weapon.ammo_in_mag==0:weapon.m870_needs_pump=true
        "shell_insert":
            if weapon.m870_insert_shell("%d:%d"%[_session,int(payload.serial)]):AudioManager.play_2d("reload_click",-14.0)
        "eject":
            weapon.m870_eject_once()
            AudioManager.play_2d("reload_slide",-15.0)
        "lock":weapon.m870_finish_pump()
        "hit":
            if is_managed():player._commit_melee_hit()
        "swap":wm._commit_switch(int(payload.slot))
        "release":
            var released:bool=wm._release_throw(_throw_kind)
            if _throw_notified:
                wm.throw_changed.emit(_throw_kind,"release" if released else "failed","" if released else wm.throw_failure)
                if not released:_throw_notified=false
        "dry":AudioManager.play_2d("dry_fire",-10.0)
        "begin":
            if _throw_notified and sm.phase!="throw":
                wm.throw_changed.emit(_throw_kind,"completed","");_throw_notified=false
            weapon.is_reloading=sm.phase in ["load_begin","shell","load_end"]
            if sm.phase not in ["shell","load_end"]:view.cancel()
        "cancel":
            if _throw_notified:
                wm.throw_changed.emit(_throw_kind,"cancelled","player_dead" if sm.dead else "")
                _throw_notified=false
            view.cancel()

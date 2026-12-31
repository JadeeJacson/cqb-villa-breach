extends Node3D
## Production FPS view. Only the director owns time, inventory and shot events.
const Gun = preload("res://scripts/fps/m4a1/carbine.gd")
const Glove = preload("res://scripts/fps/m4a1/hands.gd")
const M = preload("res://scripts/fps/m4a1/motion.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
var camera: Camera3D
var automatic := false
var failure := ""
var profile := {}
var hand_action := {}
var prop_kind := ""
var trigger_pull := 0.0
var weapon: Node3D
var gun := Gun.new()
var magazine: Node3D
var left := Glove.new()
var right := Glove.new()
var ammo := 30
var spare := 30
var locked := false
var shot_age := 10.0
var _was_inspecting := false
var _return_left := 0.0
var _from: Transform3D
var _mag_from: Transform3D
var _left_from: Transform3D
var _right_from: Transform3D
var _curl_from: Vector2

func _ready() -> void:
    weapon = gun.build(self)
    failure = gun.validate()
    if not failure.is_empty():
        return
    magazine = gun.magazine
    left.build(self,true)
    right.build(self,false)
    sample(0.0)

func enter(rounds: int) -> void:
    ammo = rounds
    locked = ammo == 0
    reset_demo()

func reset_demo() -> void:
    _was_inspecting = false
    _return_left = 0.0
    trigger_pull = 0.0
    shot_age = 10.0
    sample(0.0)

func sample(ads: float) -> void:
    sync_fps_snapshot({"action":A.NONE,"action_p":0.0,"ads":ads},0.0)

func on_fire_event() -> void:
    shot_age = 0.0

static func _hold(t: float, a: float, b: float, c: float, d: float) -> float:
    return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

static func _shift(x: float, y: float, z: float) -> Transform3D:
    return Transform3D(Basis.IDENTITY,Vector3(x,y,z)*0.001)

## A straight extraction until clear of the well. Only then does the magazine
## become camera-relative, so the visible cartridge can face the eye.
func _inspect_mag(t: float, empty: bool, home: Transform3D) -> Transform3D:
    var out := 1.38 if empty else .53
    var seat := 4.08 if empty else 2.32
    var pull := _hold(t,out,out+.13,seat-.18,seat)
    var free := _hold(t,out+.10,out+.30,seat-.46,seat-.18)
    var clear := home * _shift(0,-98*pull,0)
    return clear.interpolate_with(M.sample(M.SHOW_EMPTY if empty else M.SHOW_MAG,t),free)

func _reload_mag(t: float, empty: bool, home: Transform3D, ads: float) -> Transform3D:
    var out := .23 if empty else M.RELEASE
    var stow := .54 if empty else M.STOW
    var draw := .70 if empty else M.DRAW_MAG
    var seat := M.EMPTY_SEAT if empty else M.SEAT
    var pull := _hold(t,out,out+.16,seat-.22,seat)
    var clear := home * _shift(0,-96*pull,0)
    var away := _hold(t,out+.10,stow,draw,seat-.22)
    var pocket := M.pose([0,-126,-258,-199,0,26,-24])
    var lift := _hold(t,draw,draw+.31,seat-.45,seat-.2)
    var raised := M.pose([0,-32,-62-ads*167,-278,24,34,-61])
    var trajectory := clear.interpolate_with(pocket,away)
    return trajectory.interpolate_with(raised,lift)

func sync_fps_snapshot(snap: Dictionary, delta: float) -> void:
    var a := int(snap.action)
    var p := float(snap.action_p)
    var ads := smoothstep(0,1,float(snap.ads))
    shot_age += delta
    var hip := M.pose(M.HIP)
    var aim := M.pose(M.ADS)
    var check := a==A.INSPECT
    var reload := a==A.RELOAD_TAC or a==A.RELOAD_EMPTY
    var charge_only := reload and bool(snap.get("charge_only",false))
    var empty := a==A.RELOAD_EMPTY or (check and ammo==0)
    var t := 0.0
    var hold_mag := 0.0
    var hook := 0.0
    var tug := 0.0
    var slap := 0.0
    var take_spare := false
    var reach := Vector3.ZERO
    var sweep := Vector3.ZERO
    if a==A.DRAW:
        t = p*M.DRAW_TIME
        hip = M.sample(M.DRAW,t)
        hold_mag = 1.0-smoothstep(.67,1.03,t)
        hook = _hold(t,.12,.40,.76,1.0)
        tug = _hold(t,.43,.53,.71,.775)
        sweep = Vector3(87,34,-10)*sin(hook*PI)
    elif check:
        t = p*(M.EMPTY_CHECK_TIME if empty else M.CHECK_TIME)
        hip = M.sample(M.CHECK_EMPTY if empty else M.CHECK,t)
        hold_mag = _hold(t,.93,1.32,5.48,5.79) if empty else _hold(t,.10,.46,4.04,4.55)
        hook = _hold(t,4.49,4.85,5.45,5.78) if empty else _hold(t,2.86,3.24,3.94,4.43)
        tug = _hold(t,4.83,5.01,5.44,5.53) if empty else _hold(t,3.24,3.48,3.87,3.97)
        sweep = Vector3(72,52,-49)*sin(hook*PI)
        if empty:
            # The free right hand stays on the receiver while the left hand
            # lowers the removed magazine. Guide the wrist clear of the cover.
            reach += Vector3(-22,0,0)*_hold(t,2.16,2.41,3.18,3.49)
    elif charge_only:
        t = p*M.CHARGE_TIME
        hip = M.sample(M.CHARGE,t)
        slap = _hold(t,.03,.34,.49,.80)
    elif reload:
        t = p*(M.EMPTY_TIME if empty else M.TAC_TIME)
        hip = M.sample(M.EMPTY if empty else M.TACTICAL,t)
        aim = M.sample(M.ADS_EMPTY if empty else M.ADS_TAC,t)
        hold_mag = _hold(t,.01,.22,1.58,2.29) if empty else _hold(t,.02,.36,1.92,2.30)
        take_spare = t>=(.70 if empty else M.DRAW_MAG) and t<(M.EMPTY_SEAT if empty else M.SEAT)
        if empty:
            slap = _hold(t,1.58,1.86,1.98,2.31)
            reach += Vector3(-43,-5,0)*_hold(t,1.57,1.67,1.72,1.88)
    elif a==A.THROW or a==A.INTERACT:
        reach = Vector3(-100,21,-140)*_hold(p,0,.25,.68,1)
    # Preserve the last world-space pose on an interrupted inspection, then
    # rejoin the new action without re-emitting a magazine or bolt event.
    if _was_inspecting and not check:
        _from = weapon.transform
        _mag_from = gun.magazine.transform
        _left_from = left.hand.transform
        _right_from = right.hand.transform
        _curl_from = Vector2(left.hand.get_blend_shape_value(0),right.hand.get_blend_shape_value(0))
        _return_left = .15
    _was_inspecting = check
    _return_left = maxf(0,_return_left-delta)
    var residual := smoothstep(0,.15,_return_left)
    var pose := hip.interpolate_with(aim,ads)
    weapon.transform = pose.interpolate_with(_from,residual) if residual>0 else pose
    var home := weapon.transform * Transform3D(Basis.IDENTITY,Gun.SEAT*.001)
    var mag := home
    if check:
        mag = _inspect_mag(t,empty,home)
    elif reload and not charge_only:
        mag = _reload_mag(t,empty,home,ads)
    var local_mag := weapon.transform.affine_inverse()*mag
    gun.magazine.transform = local_mag.interpolate_with(_mag_from,residual) if residual>0 else local_mag
    var rounds := spare if take_spare else ammo
    gun.top.visible = rounds>0
    gun.next.visible = rounds>1
    gun.chamber.visible = ammo>0 and not locked and tug>.24
    gun.handle.position = Gun.HANDLE*.001+Vector3.BACK*.032*tug
    var cycle := _hold(shot_age,0,.015,.024,.067)
    gun.bolt.position.z = -.122+.071*maxf(cycle,1.0 if locked else tug*.69)
    gun.trigger.rotation.x = -.24*maxf(trigger_pull,1-smoothstep(0,.09,shot_age))
    var support: Transform3D = weapon.transform * weapon.get_node("WPN_Support_L").transform
    var grip: Transform3D = weapon.transform * weapon.get_node("WPN_Grip_R").transform
    var lh := support.interpolate_with(mag * gun.magazine.get_node("WPN_MagazineGrip").transform,hold_mag)
    lh.origin += reach*.001 + Vector3(-.044,-.032,0)*sin(hold_mag*PI)
    lh = lh.interpolate_with(weapon.transform*_shift(-14,-34,-94),slap)
    var rh := grip.interpolate_with(weapon.transform*gun.handle.transform*_shift(5,2,-15),hook)
    rh.origin += sweep*.001
    var curl := Vector2(maxf(hold_mag,slap),hook)
    if residual>0:
        lh = lh.interpolate_with(_left_from,residual)
        rh = rh.interpolate_with(_right_from,residual)
        curl = curl.lerp(_curl_from,residual)
    left.pose(lh,curl.x)
    right.pose(rh,curl.y)

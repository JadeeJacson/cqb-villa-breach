extends Node3D
## Camera-local, deterministic pose evaluation. Only Weapon owns ammunition.
const Gun = preload("res://scripts/fps/mp5/model.gd")
const Glove = preload("res://scripts/fps/m4a1/hands.gd")
const M = preload("res://scripts/fps/mp5/motion.gd")
const Track = M.Track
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
var left := Glove.new()
var right := Glove.new()
var ammo := 30
var spare := 30
var locked := false
var shot_age := 10.0
var _aim: Transform3D
var _support: Transform3D
var _grip: Transform3D
var _mag_grip: Transform3D
var _last_action := A.NONE
var _return := 0.0
var _from: Transform3D
var _mag_from: Transform3D
var _hand_from: Transform3D
var _curl_from := 0.0
var _handle_from: Transform3D
var _bolt_from: Vector3

func _ready() -> void:
    weapon = gun.build(self)
    failure = gun.validate()
    if not failure.is_empty():
        return
    _support = weapon.get_node("WPN_Support_L").transform
    # Keep the M4 glove topology but roll the wrist under the narrower fore-end.
    _support.basis = Basis(Vector3.BACK,deg_to_rad(42))
    _grip = weapon.get_node("WPN_Grip_R").transform
    _mag_grip = gun.magazine.get_node("WPN_MagazineGrip").transform
    _aim = Transform3D(Basis.IDENTITY,Vector3.FORWARD*M.RELIEF-weapon.get_node("WPN_SightRear").position)
    left.build(self,true)
    right.build(self,false)
    sample(0)

func enter(rounds: int) -> void:
    ammo = rounds
    locked = rounds == 0
    _last_action = A.NONE
    _return = 0
    reset_demo()

func reset_demo() -> void:
    trigger_pull = 0
    shot_age = 10
    sample(0)

func sample(ads: float) -> void:
    sync_fps_snapshot({"action":A.NONE,"action_p":0.0,"ads":ads},0)

func on_fire_event() -> void:
    shot_age = 0

static func _hold(t: float, a: float, b: float, c: float, d: float) -> float:
    return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

# The mag stays on the well axis until clear. In free space the wrist moves
# to a camera-relative pocket, keeping the swap itself below the screen.
func _mag_path(t: float, checking: bool) -> Transform3D:
    var start := 1.36 if checking else M.RELEASE
    var seat := 2.36 if checking else M.SEAT
    var pull := _hold(t,start,start+.15,seat-.16,seat)
    var at := Gun.SEAT.lerp(Gun.ANCHORS.WPN_MagazineOut,pull)
    var clear := weapon.transform.translated_local(at*.001)
    if checking:
        var show := _hold(t,1.51,1.76,2.06,2.20)
        return clear.interpolate_with(Track.sample(M.SHOW,t),show)
    var away := _hold(t,start+.15,M.STOW,M.DRAW_MAG,seat-.16)
    var pocket := Track.pose([0,-145,-273,-199,5,31,-21])
    var lift := _hold(t,M.DRAW_MAG,1.02,1.04,1.23)
    return clear.interpolate_with(pocket,away).interpolate_with(Track.pose([0,-57,-81,-267,34,15,-46]),lift)

func _begin_return() -> void:
    _from = weapon.transform
    _mag_from = gun.magazine.transform
    _handle_from = gun.handle.transform
    _bolt_from = gun.bolt.position
    _hand_from = left.hand.transform.orthonormalized()
    _curl_from = left.hand.get_blend_shape_value(0)
    _return = .145

func sync_fps_snapshot(snap: Dictionary, delta: float) -> void:
    var a := int(snap.action)
    var p := float(snap.action_p)
    var checking := a == A.INSPECT
    var empty := a == A.RELOAD_EMPTY
    var resume := empty and bool(snap.get("charge_only",false))
    var reload := empty or a == A.RELOAD_TAC
    if a != _last_action and _last_action in [A.INSPECT,A.RELOAD_TAC,A.RELOAD_EMPTY]:
        _begin_return()
    _last_action = a
    _return = maxf(0,_return-delta)
    var residual := smoothstep(0,.145,_return)
    shot_age += delta
    var pose := Track.pose(M.HIP)
    var t := 0.0
    var mag_time := 0.0
    var hold_mag := 0.0
    var reach := 0.0
    var palm := 0.0
    var lift := 0.0
    # No automatic lock-back on the last shot. A seated, interrupted empty
    # reload leaves the handle parked until the director clears the flag.
    var pull := 1.0 if locked and ammo>0 else 0.0
    var notch := pull
    if a == A.DRAW:
        t = p*M.DRAW_TIME
        pose = Track.sample(M.DRAW,t)
        lift = 1.0-smoothstep(.06,.37,t)
    elif checking:
        t = p*M.CHECK_TIME
        pose = Track.sample(M.INSPECT,t)
        mag_time = t
        hold_mag = _hold(t,.93,1.34,2.40,2.83)
        reach = _hold(t,2.82,3.13,3.69,4.06)
        pull = maxf(pull,_hold(t,3.13,3.31,3.65,3.74)*(.57 if ammo>0 else .94))
    elif reload:
        if resume:
            t = p*M.CHARGE_TIME
            pose = Track.sample(M.CHARGE,t)
            t += M.SLAP-.32
        elif empty:
            t = p*M.EMPTY_TIME
            pose = Track.sample(M.EMPTY,t)
            reach = _hold(t,0,.20,.49,.68)
        else:
            t = p*M.TAC_TIME
            pose = Track.sample(M.TACTICAL,t)
        mag_time = t-(M.EMPTY_OFFSET if empty else 0.0)
        if not resume:
            hold_mag = _hold(mag_time,.01,.29,1.43,1.68 if empty else 1.83)
        if empty:
            pull = _hold(t,.20,.40,M.SLAP,M.SLAP+.063)
            notch = _hold(t,.38,.46,M.SLAP-.038,M.SLAP)
            palm = _hold(t,M.SLAP-.26,M.SLAP-.05,M.SLAP+.02,M.SLAP+.30)
    pose = pose.interpolate_with(_aim,smoothstep(0,1,float(snap.ads)))
    weapon.transform = pose.interpolate_with(_from,residual) if residual>0 else pose
    var mag := Transform3D(Basis.IDENTITY,Gun.SEAT*.001)
    if checking or (reload and not resume):
        mag = weapon.transform.affine_inverse()*_mag_path(mag_time,checking)
    gun.magazine.transform = mag.interpolate_with(_mag_from,residual) if residual>0 else mag
    var rounds := spare if reload and not resume and mag_time>=M.DRAW_MAG and mag_time<M.SEAT else ammo
    gun.top.visible = rounds>0
    gun.next.visible = rounds>1
    gun.handle.position = Gun.HANDLE*.001 + Vector3(0,.006*notch,.096*pull)
    gun.handle.rotation.z = -.49*notch
    var cycle := _hold(shot_age,0,.014,.023,.061)
    gun.bolt.position = Gun.BOLT*.001 + Vector3.BACK*.052*maxf(cycle,pull)
    gun.trigger.rotation.x = -.23*maxf(trigger_pull,1-smoothstep(.025,.078,shot_age))
    if residual>0:
        gun.handle.transform = gun.handle.transform.interpolate_with(_handle_from,residual)
        gun.bolt.position = gun.bolt.position.lerp(_bolt_from,residual)
    var lh := _support.interpolate_with(gun.magazine.transform*_mag_grip,hold_mag)
    lh.origin += Vector3(-.053,-.034,0)*sin(PI*hold_mag)
    var hook := gun.handle.transform.translated_local(Vector3(-.022,-.009,.009))
    lh = lh.interpolate_with(hook,reach)
    lh.origin += Vector3(-.045,.008,.005)*sin(PI*reach)
    if palm>0:
        var strike := Vector3(-.025,.061-.060*smoothstep(M.SLAP-.055,M.SLAP+.04,t),-.18)
        lh = lh.interpolate_with(Transform3D(Basis(Vector3.FORWARD,.47),strike),palm)
        lh.origin.x -= .053*sin(PI*palm)
    lh.origin += Vector3(-.094,-.112,.10)*lift
    if a in [A.THROW,A.INTERACT]:
        lh.origin += Vector3(-.108,.016,-.12)*_hold(p,0,.25,.68,1)
    var curl := maxf(hold_mag,reach*.81)
    var target := weapon.transform*lh
    if residual>0:
        target = target.interpolate_with(_hand_from,residual)
        curl = lerpf(curl,_curl_from,residual)
    left.pose(target,curl)
    right.pose(weapon.transform*_grip,0)

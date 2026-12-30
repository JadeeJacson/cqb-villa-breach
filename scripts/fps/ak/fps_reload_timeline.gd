extends RefCounted
## Authored Stage-03 tactical-reload timeline (isolated lab). Pure data + pure functions:
## it never touches inventory. Event markers are *requests* that the view forwards to
## fps_reload_rules.gd with the attempt token. All poses are relative to the weapon root
## (magazine path) or the view (weapon offset / pouch), so targets follow the real slots.
const Motion=preload("res://scripts/fps/motion/fps_action_motion.gd")
## Per-AK timing character; marker seconds and hook/inventory semantics stay unchanged.
const ROCK_OUT_DRIVE:=1.35
const CLEAR_DRIVE:=0.80
const HOOK_DRIVE:=0.85
const SEAT_DRIVE:=1.65
const MARKERS:=[["mag_release",0.34],["mag_stow",1.30],["mag_draw",1.46],["mag_seat",2.42],["reload_end",2.80]]
const T_REACH:=0.34      # support hand leaves the handguard and closes on the seated magazine
const T_ROCKED:=0.64     # magazine rocked forward about its front hook
const T_CLEAR:=0.82      # pulled down/forward, free of the magwell
const T_STOW:=1.30       # old magazine dropped into its pouch slot
const T_DRAW:=1.46       # hand closes on the replacement magazine
const T_APPROACH:=1.96   # replacement tilted under the magwell
const T_HOOK:=2.12       # front hook engaged -> commit point (cancel refused from here)
const T_SEAT:=2.42       # rocked back and latched
const T_END:=2.80        # support hand back on the handguard, weapon back to ready
const DURATION:=T_END
const ROCK:=deg_to_rad(18.0)
const CLEAR_DROP:=0.060
const MAG_INSTALLED:=Vector3(0,-0.04,-0.108)
## Front-hook pivot of the curved AK magazine, measured from the shell (top-front lip at
## magazine-local (0,0.077,-0.029)); expressed in weapon space.
const HOOK_PIVOT:=Vector3(0,0.030,-0.137)
const WELL_PIVOT:=Vector3(0,0.02,-0.108)
const CANCEL_RATE:=1.0 # reverse at authored speed so R7 continuity also holds while unwinding
# P2.5 W1: keep the rifle low-right during the reload so the centre of the screen stays open AND both hands
# stay in frame (was ROLL 0.40 / YAW 0.50 / LIFT(-0.06,0.09,-0.12): ~44% of the central 40%x40% window
# occluded; first attempt LIFT z -0.04 cleared the centre but pushed both wrists out of the bottom edge).
# Now ~22% centre occlusion (hip idle ~18%), wrist screen-v <= 0.84 in the key windows. Markers/contacts unchanged.
static var ROLL:=0.40
static var PITCH:=0.0
static var YAW:=0.35
static var LIFT:=Vector3(-0.04,0.04,-0.08)

static func seated() -> Transform3D:
    return Transform3D(Basis.IDENTITY,MAG_INSTALLED)

## Magazine about the front hook: rotate forward (bottom moves toward the muzzle, +X rotation)
## then translate along its own rotated -Y by `drop`.
static func rocked(angle:float, drop:float) -> Transform3D:
    var r:=Basis(Vector3.RIGHT,angle)
    var about:=Transform3D(r,HOOK_PIVOT-r*HOOK_PIVOT)
    var t:=about*seated()
    t.origin+=r*Vector3(0,-drop,0)
    return t

static func sease(a:float,b:float,t:float) -> float:
    return smoothstep(a,b,t)

static func stroke(a:float,b:float,t:float,drive:float) -> float:
    return Motion.progress((t-a)/(b-a),drive)

## Weapon presentation weight (cant/lift toward the support hand) during the reload.
static func present_weight(t:float) -> float:
    if t<=0.0 or t>=T_END:return 0.0
    return sease(0.0,0.42,t) * (1.0-sease(T_SEAT,T_END-0.04,t))

static func weapon_offset(t:float) -> Transform3D:
    var w:=present_weight(t)
    # Present the magwell to the support hand and to the camera: lift/centre, muzzle up,
    # roll the bottom of the receiver toward the support side.
    var r:=Basis(Vector3.FORWARD,ROLL*w)*Basis(Vector3.RIGHT,PITCH*w)*Basis(Vector3.UP,YAW*w)
    var o:=Transform3D(r,WELL_PIVOT-r*WELL_PIVOT)
    o.origin+=LIFT*w
    return o

## Magazine pose relative to the weapon while it is in the rock/insert window, else null-like flag.
static func mag_weapon_path(t:float) -> Dictionary:
    if t<T_REACH:return {"valid":true,"xf":seated(),"phase":"seated"}
    if t<T_ROCKED:return {"valid":true,"xf":rocked(ROCK*stroke(T_REACH,T_ROCKED,t,ROCK_OUT_DRIVE),0),"phase":"rock_out"}
    if t<T_CLEAR:return {"valid":true,"xf":rocked(ROCK,CLEAR_DROP*stroke(T_ROCKED,T_CLEAR,t,CLEAR_DRIVE)),"phase":"clear"}
    if t>=T_APPROACH and t<T_HOOK:return {"valid":true,"xf":rocked(ROCK,CLEAR_DROP*(1.0-stroke(T_APPROACH,T_HOOK,t,HOOK_DRIVE))),"phase":"hook_in"}
    if t>=T_HOOK and t<T_SEAT:return {"valid":true,"xf":rocked(ROCK*(1.0-stroke(T_HOOK,T_SEAT,t,SEAT_DRIVE)),0),"phase":"rock_in"}
    if t>=T_SEAT:return {"valid":true,"xf":seated(),"phase":"seated"}
    return {"valid":false,"phase":"carry"}

static func phase(t:float) -> String:
    if t<=0.0:return "ready"
    if t<T_REACH:return "reach_magazine"
    if t<T_ROCKED:return "rock_out"
    if t<T_CLEAR:return "clear_well"
    if t<T_STOW:return "stow_old"
    if t<T_DRAW:return "reach_pouch"
    if t<T_APPROACH:return "bring_new"
    if t<T_HOOK:return "hook_in"
    if t<T_SEAT:return "rock_in"
    if t<T_END:return "return_support"
    return "ready"

## Markers crossed going forward over (a,b] or backward over (b,a] (b<a).
static func crossed(a:float,b:float) -> Array:
    var out:=[]
    if b>a:
        for m in MARKERS:
            if m[1]>a and m[1]<=b:out.append(m)
    elif b<a:
        for i in range(MARKERS.size()-1,-1,-1):
            var m=MARKERS[i]
            if m[1]<=a and m[1]>b:out.append(m)
    return out

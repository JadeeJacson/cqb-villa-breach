extends RefCounted
## Authored against the 16:9 picture area, excluding phone padding. Each row is
## seconds, position in mm, then pitch, yaw and roll in degrees. The state
## machine's normalized phase drives every channel, including accelerated reloads.
const AR = preload("res://scripts/fps/ar/fps_ar_profile.gd")
const A = preload("res://scripts/fps/core/fps_state_machine.gd").Action
const DRAW_TIME := 1.18
const CHECK_TIME := 4.74
const EMPTY_CHECK_TIME := 5.86
const TAC_TIME := 2.42
const EMPTY_TIME := 2.54
const RELEASE := 0.40
const STOW := 0.83
const DRAW_MAG := 1.01
const SEAT := 1.81
const EMPTY_SEAT := 1.48
const RELEASE_BOLT := 1.94
const CHARGE_TIME := 0.86
const HIP := [0,88,-80,-196,-1,-2,0]
const ADS := [0,0,-66,-120,0,0,0]
const DRAW := [
    [0,136,-316,-152,-24,22,76],[0.14,112,-181,-189,0,23,70],
    [0.32,53,-103,-228,18,14,72],[0.50,47,-83,-195,25,14,83],
    [0.68,42,-79,-186,25,13,82],[0.79,51,-89,-194,20,13,67],
    [0.96,86,-85,-207,2,1,8],[1.05,90,-78,-194,-1,-2,-2],[DRAW_TIME,88,-80,-196,-1,-2,0]]
# Loaded magazine inspection and right-side chamber check, 03.16–07.90.
const CHECK := [
    HIP,[0.16,86,-88,-204,-2,0,4],[0.37,84,-87,-205,5,3,1],
    [0.58,100,-81,-207,16,4,-21],[0.74,132,-67,-189,27,5,-46],
    [1.07,135,-62,-189,30,6,-49],[1.27,129,-61,-191,29,6,-48],
    [1.60,124,-69,-181,30,6,-52],[1.84,124,-82,-178,34,10,-69],
    [2.13,122,-80,-172,35,11,-71],[2.29,120,-79,-174,34,12,-69],
    [2.36,131,-69,-171,36,10,-72],[2.53,119,-85,-177,33,10,-63],
    [2.74,80,-100,-206,10,6,0],[2.97,63,-100,-223,12,6,33],
    [3.19,44,-94,-201,22,11,69],[3.48,12,-101,-173,32,18,87],
    [3.72,11,-99,-171,32,17,87],[3.88,20,-93,-181,29,17,81],
    [4.02,55,-98,-207,20,10,56],[4.21,77,-116,-212,6,8,17],
    [4.45,81,-91,-202,2,0,5],[4.59,90,-77,-193,-2,-3,-2],[CHECK_TIME,88,-80,-196,-1,-2,0]]
const SHOW_MAG := [
    [0.64,20,-67,-315,11,5,-50],[0.81,-105,-34,-237,42,-12,-37],
    [0.97,-124,-22,-215,57,-18,-26],[1.18,-119,-20,-212,56,-18,-24],
    [1.35,-95,-16,-218,26,39,-11],[1.53,-79,-26,-238,10,72,-15],
    [1.72,-46,-36,-274,8,66,-30],[1.93,20,-41,-300,29,29,-59]]
# Empty sequence, 08.58–14.44. One magazine stays out of frame during the
# second look into the chamber and returns along the same well axis.
const CHECK_EMPTY := [
    HIP,[0.19,63,-96,-198,11,8,42],[0.42,48,-90,-185,24,13,70],
    [0.76,51,-87,-182,23,13,68],[1.01,80,-94,-207,6,4,4],
    [1.23,91,-90,-201,10,3,-10],[1.51,122,-71,-180,31,6,-56],
    [1.78,123,-65,-181,33,6,-60],[2.04,122,-70,-184,33,7,-61],
    [2.26,67,-103,-222,15,6,17],[2.55,23,-89,-199,30,14,76],
    [2.94,21,-80,-181,32,14,86],[3.25,44,-94,-194,29,13,69],
    [3.50,84,-100,-211,9,6,1],[3.75,121,-79,-177,34,9,-66],
    [3.99,122,-78,-175,34,11,-68],[4.11,133,-67,-176,36,10,-70],
    [4.32,110,-86,-188,28,10,-55],[4.54,66,-111,-214,13,12,38],
    [4.79,34,-92,-190,27,14,73],[5.13,31,-88,-177,29,15,77],
    [5.42,37,-94,-182,26,14,73],[5.58,64,-105,-209,13,7,39],
    [5.76,91,-77,-194,-2,-2,-2],[EMPTY_CHECK_TIME,88,-80,-196,-1,-2,0]]
const SHOW_EMPTY := [
    [1.51,35,-69,-296,26,13,-62],[1.77,-104,-27,-244,29,34,-39],
    [1.98,-115,-18,-219,40,46,-24],[2.20,-120,-95,-248,5,26,-37],
    [2.41,-157,-217,-193,-12,32,-31],[3.24,-149,-221,-199,-9,21,-36],
    [3.56,-73,-101,-255,13,34,-44],[3.79,23,-42,-289,26,20,-63]]
# Reload records share the early reach but have different extraction and seat beats.
const TACTICAL := [
    HIP,[0.19,94,-86,-200,0,-2,2],[0.39,89,-86,-204,7,3,-9],
    [0.59,100,-94,-206,16,7,-26],[0.88,115,-85,-197,23,9,-38],
    [1.14,120,-79,-183,31,10,-62],[1.41,121,-78,-175,35,11,-69],
    [1.67,122,-80,-177,34,10,-68],[1.81,132,-71,-175,36,9,-71],
    [1.94,116,-84,-185,31,10,-63],[2.16,88,-91,-208,5,4,-6],
    [2.31,86,-77,-193,-1,-2,2],[TAC_TIME,88,-80,-196,-1,-2,0]]
const EMPTY := [
    HIP,[0.20,76,-95,-206,10,9,35],[0.35,73,-103,-212,13,8,22],
    [0.57,98,-91,-201,18,5,-25],[0.85,117,-76,-187,30,9,-60],
    [1.10,122,-76,-179,34,10,-66],[1.38,122,-81,-177,34,11,-68],
    [1.49,132,-70,-175,36,10,-72],[1.68,110,-88,-191,28,9,-51],
    [1.86,94,-87,-201,19,7,-27],[1.96,94,-81,-198,18,5,-23],
    [2.15,93,-89,-208,12,5,-16],[2.39,87,-78,-194,-1,-2,1],[EMPTY_TIME,88,-80,-196,-1,-2,0]]
const CHARGE := [HIP,[0.24,97,-87,-198,19,8,-34],[0.39,103,-78,-190,23,7,-42],
    [0.47,107,-73,-185,25,6,-43],[0.67,91,-86,-206,7,4,-9],[CHARGE_TIME,88,-80,-196,-1,-2,0]]
const ADS_TAC := [ADS,[0.32,0,-67,-121,0,0,0],[0.59,2,-69,-123,0,0,2],
    [1.07,0,-66,-120,0,0,0],[1.76,0,-67,-122,0,0,1],[1.82,0,-63,-118,1,0,-1],[2.04,0,-66,-120,0,0,0]]
const ADS_EMPTY := [ADS,[0.24,-1,-77,-132,1,1,28],[0.42,-2,-72,-129,1,1,19],
    [0.76,0,-66,-121,0,0,0],[1.4,0,-67,-122,0,0,1],[1.51,0,-64,-119,1,0,-2],
    [1.77,0,-66,-120,0,0,0],[1.94,1,-64,-119,0,0,-1],[2.22,0,-66,-120,0,0,0]]

static func make(data, feel_mult: float) -> Dictionary:
    var p := AR.make(data, feel_mult)
    p.id = "m4a1"
    p.frame = {"hip_origin":Vector3(.088,-.080,-.196),"relief":.120}
    p.eye_relief_m = .120
    p.ads_time = 0.21
    p.draw = {"dur":DRAW_TIME,"markers":{"latch":0.49,"release":0.74}}
    p.inspect = {"dur":CHECK_TIME,"markers":{"out":0.53,"in":2.32,"latch":3.34,"release":3.95}}
    p.inspect_empty = {"dur":EMPTY_CHECK_TIME,"markers":{"out":1.38,"in":4.08,"latch":4.77,"release":5.51}}
    p.reload_ads = true
    p.reload_tac = {"dur":TAC_TIME,"markers":{"mag_release":RELEASE,"mag_stow":STOW,
        "mag_draw":DRAW_MAG,"mag_seat":SEAT},"commit":"mag_seat"}
    p.reload_empty = {"dur":EMPTY_TIME,"markers":{"mag_release":0.23,"mag_stow":0.54,
        "mag_draw":0.70,"mag_seat":EMPTY_SEAT,"charge_handle":RELEASE_BOLT},"commit":"mag_seat"}
    p.reload_charge = {"dur":CHARGE_TIME,"markers":{"charge_handle":0.46}}
    # Recording matches the normal enhanced-motion preset. Keep attachment
    # multipliers, reduced feel, and per-player action speed independent.
    var factor := 1.10 * float(data.reload_time) / AR.BASE_RELOAD / maxf(feel_mult,0.1)
    for key in ["reload_tac","reload_empty","reload_charge"]:
        p[key].dur *= factor
        for marker in p[key].markers:
            p[key].markers[marker] *= factor
    return p

static func pose(key: Array) -> Transform3D:
    return Transform3D(Basis.from_euler(Vector3(key[4],key[5],key[6])*PI/180),
        Vector3(key[1],key[2],key[3])*0.001)

static func sample(keys: Array, t: float) -> Transform3D:
    if t<=keys[0][0]:
        return pose(keys[0])
    for i in range(1,keys.size()):
        var b: Array = keys[i]
        if t>b[0]:
            continue
        var a: Array = keys[i-1]
        var pre: Array = keys[maxi(0,i-2)]
        var post: Array = keys[mini(keys.size()-1,i+1)]
        var dt := float(b[0])-float(a[0])
        var u := (t-float(a[0]))/dt
        var key := [t]
        for j in range(1,7):
            var d := (float(b[j])-float(a[j]))/dt
            var l := (float(a[j])-float(pre[j]))/maxf(a[0]-pre[0],.001)
            var r := (float(post[j])-float(b[j]))/maxf(post[0]-b[0],.001)
            # Monotone Hermite tangents avoid overshoot into the eye or magazine well.
            var v0 := 2*d*l/(d+l) if d*l>0 else 0.0
            var v1 := 2*d*r/(d+r) if d*r>0 else 0.0
            key.append(lerpf(a[j],b[j],u*u*(3-2*u)) + dt*u*(1-u)*((1-u)*v0-u*v1))
        return pose(key)
    return pose(keys[-1])

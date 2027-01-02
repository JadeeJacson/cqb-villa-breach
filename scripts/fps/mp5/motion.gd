extends RefCounted
## Key rows are seconds, local XYZ in mm and pitch/yaw/roll in degrees.
## Reuse only the monotone interpolation math, not the rifle's tracks.
const Track = preload("res://scripts/fps/m4a1/motion.gd")
const Base = preload("res://scripts/fps/core/fps_weapon_profile.gd")
const Frame = preload("res://scripts/fps/core/fps_view_frame.gd")
const HIP := [0,104,-89,-174,-1,-2,0]
const RELIEF := .103
const DRAW_TIME := .72
const CHECK_TIME := 4.36
const TAC_TIME := 1.92
const EMPTY_TIME := 2.76
const CHARGE_TIME := .69
const RELEASE := .30
const STOW := .65
const DRAW_MAG := .79
const SEAT := 1.39
const EMPTY_OFFSET := .50
const SLAP := 2.32
const DRAW := [
    [0,135,-320,-168,-35,24,-41],[.14,130,-171,-193,-14,19,-34],
    [.29,111,-92,-207,11,12,-25],[.45,105,-89,-188,6,5,-11],
    [.60,101,-86,-172,-2,-3,2],[DRAW_TIME,104,-89,-174,-1,-2,0]]
const INSPECT := [
    HIP,[.22,112,-102,-197,1,5,-6],[.54,127,-68,-205,14,34,-27],
    [.85,128,-46,-199,15,49,-33],[1.24,127,-43,-196,15,51,-32],
    [1.54,130,-55,-193,19,39,-48],[1.78,130,-61,-187,23,27,-59],
    [2.15,129,-60,-188,23,26,-58],[2.36,134,-54,-185,25,28,-61],
    [2.62,95,-98,-210,4,15,0],[2.99,46,-85,-191,14,21,54],
    [3.26,27,-72,-170,20,30,78],[3.63,30,-74,-173,19,28,76],
    [3.83,50,-89,-193,12,16,52],[4.11,97,-95,-185,2,1,6],
    [4.23,106,-87,-172,-2,-3,-2],[CHECK_TIME,104,-89,-174,-1,-2,0]]
const SHOW := [
    [1.56,5,-94,-281,16,19,-47],[1.76,-85,-34,-235,42,0,-36],
    [1.94,-94,-26,-219,48,-9,-26],[2.08,-76,-41,-232,40,37,-32],
    [2.22,8,-86,-277,24,21,-51]]
const TACTICAL := [
    HIP,[.23,105,-92,-187,3,4,-9],[.48,118,-78,-198,18,9,-35],
    [.75,124,-65,-188,22,12,-49],[1.02,127,-63,-184,24,14,-54],
    [1.30,124,-67,-187,23,12,-53],[SEAT,132,-59,-182,25,13,-56],
    [1.52,117,-77,-194,17,10,-39],[1.74,106,-93,-185,1,0,-3],
    [1.83,103,-87,-172,-2,-3,1],[TAC_TIME,104,-89,-174,-1,-2,0]]
const EMPTY := [
    HIP,[.18,97,-81,-199,9,8,8],[.37,103,-64,-186,16,15,-12],
    [.49,109,-60,-183,17,18,-19],[.69,110,-87,-199,9,10,-16],
    [.94,118,-72,-195,17,8,-39],[1.28,128,-60,-185,23,14,-57],
    [1.71,125,-64,-184,22,13,-55],[1.89,133,-56,-181,24,12,-59],
    [2.07,110,-80,-202,13,9,-25],[2.25,96,-83,-200,11,7,3],
    [SLAP,94,-86,-201,9,6,5],[2.39,99,-96,-199,5,5,-4],
    [2.64,105,-87,-173,-2,-3,1],[EMPTY_TIME,104,-89,-174,-1,-2,0]]
const CHARGE := [
    HIP,[.22,97,-80,-199,11,8,3],[.32,94,-86,-201,9,6,5],
    [.39,99,-96,-199,5,5,-4],[.58,105,-87,-173,-2,-3,1],[CHARGE_TIME,104,-89,-174,-1,-2,0]]

static func make(data, feel_mult: float) -> Dictionary:
    var p := Base.smg()
    p.id = "mp5"
    p.capacity = int(data.mag_size)
    p.fire_interval = 60.0 / maxf(float(data.rpm),1)
    p.auto = bool(data.auto_fire)
    p.view_fov = Frame.VM_FOV
    p.eye_relief_m = RELIEF
    p.frame = {"hip_origin":Track.pose(HIP).origin,"relief":RELIEF}
    p.ads_time = .175
    p.draw = {"dur":DRAW_TIME,"markers":{"grip":.36}}
    p.inspect = {"dur":CHECK_TIME,"markers":{"out":1.36,"in":2.36,"latch":3.18,"release":3.69}}
    p.reload_tac = {"dur":TAC_TIME,"markers":{"mag_release":RELEASE,"mag_stow":STOW,
        "mag_draw":DRAW_MAG,"mag_seat":SEAT},"commit":"mag_seat"}
    p.reload_empty = {"dur":EMPTY_TIME,"markers":{"lock":.46,"mag_release":RELEASE+EMPTY_OFFSET,
        "mag_stow":STOW+EMPTY_OFFSET,"mag_draw":DRAW_MAG+EMPTY_OFFSET,
        "mag_seat":SEAT+EMPTY_OFFSET,"charge_handle":SLAP},"commit":"mag_seat"}
    p.reload_charge = {"dur":CHARGE_TIME,"markers":{"charge_handle":.32}}
    var scale_time := 1.10*float(data.reload_time)/TAC_TIME/maxf(feel_mult,.1)
    for key in ["reload_tac","reload_empty","reload_charge"]:
        p[key].dur *= scale_time
        for marker in p[key].markers:
            p[key].markers[marker] *= scale_time
    return p

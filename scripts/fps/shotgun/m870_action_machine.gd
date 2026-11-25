extends RefCounted
## Dedicated 120 Hz tube-feed action clock. Weapon owns inventory/readiness.
signal event_emitted(kind: String, payload: Dictionary)
const STEP := 1.0/120.0
const DUR := {"draw":0.46,"holster":0.25,"fire":0.8833333333,"pump":0.70,
    "load_begin":0.36,"shell":0.62,"load_end":0.36,"melee":0.64,
    "throw":0.85,"interact":0.50,"inspect":3.40}
var phase := "idle"
var ticks := 0.0
var action_speed_query: Callable
var action_rate := 1.0
var _reload_rate := 1.0
var serial := 0
var acc := 0.0
var ads := 0.0
var sprint_w := 0.0
var crouch_w := 0.0
var air_w := 0.0
var dead := false
var stop_load := false
var target_slot := -1
var ammo_query: Callable
var reserve_query: Callable
var ready_query: Callable
var prev_fire := false
var _sent: Dictionary = {}
var inputs: Dictionary = {}

func request(kind: String, arg := -1) -> bool:
    if dead: return false
    if kind == "switch":
        if phase == "throw": return false
        target_slot=arg
        _begin("holster")
        return true
    if kind == "fire":
        if phase in ["load_begin","shell","load_end"]:
            stop_load=true
            # Finish the current insert; don't teleport a held shell into inventory.
            if phase=="load_begin": _begin("load_end")
            return true
        if phase not in ["idle","inspect"] or sprint_w>0.1: return false
        if int(ammo_query.call())<=0:
            event_emitted.emit("dry",{})
            return false
        if not bool(ready_query.call()):
            _begin("pump")
            return true
        _begin("fire")
        event_emitted.emit("shot",{})
        return true
    if kind == "reload":
        if phase not in ["idle","inspect"] or int(ammo_query.call())>=6 or int(reserve_query.call())<=0: return false
        stop_load=false
        event_emitted.emit("load_started",{})
        _begin("load_begin")
        return true
    if kind in ["melee","throw","interact","inspect"]:
        if phase not in ["idle","inspect","load_begin","shell","load_end"]: return false
        if kind=="inspect" and phase!="idle":return false
        _begin(kind)
        return true
    return false

func _begin(next: String) -> void:
    # One canonical action clock feeds both markers and the hand/gun snapshot.
    # Keep the same rate through the whole tube reload, including its final pump.
    var speed:=float(action_speed_query.call(next)) if action_speed_query.is_valid() else 1.0
    if not is_finite(speed) or speed<=0.0:speed=1.0
    if next=="load_begin":_reload_rate=speed
    action_rate=_reload_rate if next in ["load_begin","shell","load_end"] or (next=="pump" and phase=="load_end") else speed
    phase=next;ticks=0.0;serial+=1;_sent.clear()
    event_emitted.emit("begin",{"phase":phase,"serial":serial})

func cancel(is_dead := false) -> void:
    dead=is_dead;phase="idle";ticks=0;acc=0;ads=0;stop_load=false;prev_fire=false
    _sent.clear()
    event_emitted.emit("cancel",{})

func step(dt: float, inp: Dictionary) -> void:
    if dead or not is_finite(dt) or dt<0:return
    inputs=inp
    var fire:=bool(inp.get("fire",false))
    if fire and not prev_fire:request("fire")
    prev_fire=fire
    acc+=dt
    while acc+1e-9>=STEP:
        acc-=STEP
        _tick()
        if dead: break

func _tick() -> void:
    var sprint:=bool(inputs.get("sprint",false)) and not bool(inputs.get("ads",false))
    sprint_w=move_toward(sprint_w,1.0 if sprint and phase=="idle" else 0.0,STEP*8)
    ads=move_toward(ads,1.0 if phase in ["idle","fire","pump"] and bool(inputs.get("ads",false)) and not sprint else 0.0,STEP*maxf(float(inputs.get("ads_speed_scale",1.0)),0.01)/0.19)
    crouch_w=move_toward(crouch_w,1.0 if inputs.get("crouch",false) else 0.0,STEP*8)
    air_w=move_toward(air_w,0.0 if inputs.get("on_floor",true) else 1.0,STEP*8)
    if phase=="idle":return
    ticks+=action_rate
    var t:=ticks*STEP
    # Marker signals are synchronous: death, switching, or another action may
    # cancel/replace this generation while a listener is handling the marker.
    var action_serial:=serial
    var action_phase:=phase
    match phase:
        "fire","pump":
            _marker("eject",0.34,t)
            if dead or serial!=action_serial or phase!=action_phase:return
            _marker("lock",0.70,t)
        "shell":_marker("shell_insert",0.48,t)
        "melee":_marker("hit",0.30,t)
        "throw":_marker("release",0.30,t)
        "interact":_marker("use",0.25,t)
    if dead or serial!=action_serial or phase!=action_phase:return
    # Retiming uses the existing 120Hz marker/end boundaries, not an unquantized
    # duration (otherwise fractional rates accumulate a different tube-load length).
    if ticks+1e-9<ceilf(float(DUR[phase])/STEP-1e-9):return
    match phase:
        "load_begin":_begin("load_end" if stop_load else "shell")
        "shell":
            if stop_load or int(ammo_query.call())>=6 or int(reserve_query.call())<=0:_begin("load_end")
            else:_begin("shell")
        "load_end":_begin("pump" if not bool(ready_query.call()) and int(ammo_query.call())>0 else "idle")
        "holster":
            var target:=target_slot
            _begin("idle")
            event_emitted.emit("swap",{"slot":target})
        "draw":_begin("pump" if not bool(ready_query.call()) and int(ammo_query.call())>0 else "idle")
        _:_begin("idle")

func _marker(label: String, at: float, t: float) -> void:
    if t+1e-9<ceilf(at/STEP-1e-9)*STEP or _sent.has(label):return
    _sent[label]=true
    event_emitted.emit(label,{"serial":serial,"phase":phase})

func snapshot() -> Dictionary:
    var action:=int({"draw":1,"holster":2,"fire":3,"load_begin":4,"shell":4,"load_end":4,
        "pump":3,"melee":6,"throw":7,"interact":8,"inspect":9}.get(phase,0))
    var duration:=float(DUR.get(phase,1.0))
    return {"action":action,"action_t":ticks*STEP,"action_p":clampf(ticks*STEP/duration,0,1),
        "phase":phase,"action_rate":action_rate,"ads":ads,"sprint":sprint_w,"crouch":crouch_w,
        "air":air_w,"land":0.0,"hit":0.0}

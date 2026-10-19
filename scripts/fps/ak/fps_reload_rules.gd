extends RefCounted
## Single owner of the isolated reload-demo inventory (Stage 03 lab only).
## Animation never writes rounds or ownership: it may only *request* the next expected
## one-shot semantic event with the token it was given. Anything else is rejected and logged.
## Not connected to production Player / ammo / Enemy / Buddy / Hitboxes.
const CAPACITY:=30
const FORWARD:=["mag_release","mag_stow","mag_draw","mag_seat","reload_end"]
const INVERSE:={"mag_release":"mag_return","mag_stow":"mag_unstow","mag_draw":"mag_undraw"}
const STATE_IDLE:="idle"
const STATE_ACTIVE:="active"
const STATE_CANCELLING:="cancelling"
var chamber:=1
var rounds:Dictionary={}        # magazine id -> rounds
var location:Dictionary={}      # magazine id -> "weapon" | "hand" | "pouch:<slot>"
var slots:=["","",""]           # pouch slot -> magazine id or ""
var state:=STATE_IDLE
var token:=0
var plan:Array[String]=[]       # remaining expected event names, in order
var done:Array[String]=[]       # forward events applied in the current attempt
var old_id:=""
var new_id:=""
var stow_slot:=-1
var draw_slot:=-1
var from_empty:=false
var history:Array[Dictionary]=[]
var rejected:=0
signal ownership_changed(id:String, where:String, reason:String)
signal finished(result:String)

func _init() -> void:
    reset()

## Deterministic demo inventory: chamber 1, A(12) in weapon, B(30) pouch:1, C(30) pouch:2, pouch:0 empty.
func reset() -> void:
    chamber=1
    rounds={"A":12,"B":30,"C":30}
    location={"A":"weapon","B":"pouch:1","C":"pouch:2"}
    slots=["","B","C"]
    state=STATE_IDLE;plan=[];done=[];old_id="";new_id="";stow_slot=-1;draw_slot=-1;from_empty=false
    token+=1 # every outstanding token becomes stale
    _note("reset",true,"")
    for id in location:ownership_changed.emit(id,location[id],"reset")

func total_rounds() -> int:
    var total:=chamber
    for id in rounds:total+=int(rounds[id])
    return total

func weapon_magazine() -> String:
    for id in location:
        if location[id]=="weapon":return id
    return ""

func held_magazine() -> String:
    for id in location:
        if location[id]=="hand":return id
    return ""

## Returns {ok, token, plan} or {ok:false, reason}.
func begin() -> Dictionary:
    if state!=STATE_IDLE:return _reject("begin","busy")
    var current:=weapon_magazine()
    if current!="" and int(rounds[current])>=CAPACITY:return _reject("begin","magazine_full")
    var best:=-1
    for i in slots.size():
        var id:String=slots[i]
        if id=="" or int(rounds[id])<=0:continue
        if best<0 or int(rounds[id])>int(rounds[slots[best]]):best=i
    if best<0:return _reject("begin","no_loaded_spare")
    var free:=-1
    for i in slots.size():
        if slots[i]=="":free=i;break
    from_empty=current==""
    if not from_empty and free<0:return _reject("begin","no_free_pouch_slot")
    token+=1;state=STATE_ACTIVE;done=[]
    old_id=current;new_id=slots[best];draw_slot=best;stow_slot=free if not from_empty else -1
    plan=[]
    for e in FORWARD:
        if from_empty and e in ["mag_release","mag_stow"]:continue
        plan.append(e)
    _note("begin",true,"token=%d old=%s new=%s stow=%d draw=%d"%[token,old_id,new_id,stow_slot,draw_slot])
    return {"ok":true,"token":token,"plan":plan.duplicate(),"from_empty":from_empty}

func expected() -> String:
    return plan[0] if not plan.is_empty() else ""

## The only mutation entry point used by animation. One-shot: an event is consumed once.
func request(event_token:int, event:String) -> Dictionary:
    if event_token!=token:return _reject(event,"stale_token")
    if state==STATE_IDLE:return _reject(event,"not_active")
    if plan.is_empty() or event!=plan[0]:
        return _reject(event,"duplicate" if (event in done) else "out_of_order")
    plan.pop_front()
    match event:
        "mag_release":_move(old_id,"hand",event)
        "mag_stow":
            slots[stow_slot]=old_id;_move(old_id,"pouch:%d"%stow_slot,event)
        "mag_draw":
            slots[draw_slot]="";_move(new_id,"hand",event)
        "mag_seat":_move(new_id,"weapon",event)
        "mag_return":_move(old_id,"weapon",event)
        "mag_unstow":
            slots[stow_slot]="";_move(old_id,"hand",event)
        "mag_undraw":
            slots[draw_slot]=new_id;_move(new_id,"pouch:%d"%draw_slot,event)
        "reload_end":
            state=STATE_IDLE;_note(event,true,"");finished.emit("complete");return {"ok":true}
        "reload_abort":
            state=STATE_IDLE;_note(event,true,"");finished.emit("aborted");return {"ok":true}
    if state==STATE_ACTIVE:done.append(event)
    _note(event,true,"")
    return {"ok":true}

## Cancel is allowed until the new magazine is committed (mag_seat applied, or the timeline
## reports the front hook engaged). The remaining plan becomes the inverse of what happened.
func cancel(event_token:int, committed:bool) -> Dictionary:
    if event_token!=token or state!=STATE_ACTIVE:return _reject("cancel","stale_token" if event_token!=token else "not_active")
    if committed or "mag_seat" in done:return _reject("cancel","committed")
    state=STATE_CANCELLING
    plan=[]
    for i in range(done.size()-1,-1,-1):plan.append(INVERSE[done[i]])
    plan.append("reload_abort")
    _note("cancel",true,"inverse="+",".join(plan))
    return {"ok":true,"plan":plan.duplicate()}

## Lab-only: consume one round from the isolated counter so a second tactical reload can be shown.
func debug_consume_round() -> bool:
    if state!=STATE_IDLE:return false
    if chamber==0:return false
    var id:=weapon_magazine()
    if id!="" and int(rounds[id])>0:rounds[id]=int(rounds[id])-1
    else:chamber=0
    return true

func snapshot() -> Dictionary:
    return {"chamber":chamber,"rounds":rounds.duplicate(),"location":location.duplicate(),"slots":slots.duplicate(),"state":state,"token":token,"plan":plan.duplicate(),"total":total_rounds()}

func _move(id:String, where:String, reason:String) -> void:
    location[id]=where
    ownership_changed.emit(id,where,reason)

func _reject(event:String, reason:String) -> Dictionary:
    rejected+=1
    _note(event,false,reason)
    return {"ok":false,"reason":reason}

func _note(event:String, ok:bool, detail:String) -> void:
    history.append({"event":event,"ok":ok,"detail":detail,"token":token,"total":total_rounds()})

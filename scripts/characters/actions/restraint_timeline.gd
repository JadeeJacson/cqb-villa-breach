extends RefCounted
## Pure presentation timeline. Never owns gameplay state or spawns a weapon.
## A real drop must be acknowledged before hands rise: slow frames cannot
## jump past the release pose while the rifle is still attached.
const RELEASE_TIME:=.45
const HANDS_UP_TIME:=1.20
const ONE_KNEE_TIME:=2.40
const BOTH_KNEES_TIME:=3.80
const CUFF_HANDS_DOWN_TIME:=.55
const CUFF_COMPLETE_TIME:=1.50
const RISE_COMPLETE_TIME:=2.10
var mode:="none"
var clock:=0.0
var weapon_released:=true
var release_pending:=false
var bound:=false
var _decor_clock:=0.0
var _next_glance:=1.0
var _glance_began:=0.0
var _glance_from:=0.0
var _glance_to:=0.0
var _rng:=RandomNumberGenerator.new()
func _init(seed_value:int=20261020) -> void:
    _rng.seed=seed_value
    _next_glance=_rng.randf_range(1.1,2.3)
func begin_surrender(weapon_in_hand:bool) -> bool:
    if mode=="surrender":return false
    if bound:return false
    mode="surrender";clock=0.0;release_pending=false
    _decor_clock=0.0;_glance_from=0.0;_glance_to=0.0;_glance_began=0.0
    _next_glance=_rng.randf_range(1.1,2.3)
    weapon_released=not weapon_in_hand
    return true
func begin_cuff(weapon_in_hand:bool) -> bool:
    if mode in ["cuff","cuffed"]:return false
    mode="cuff";clock=0.0;bound=true
    weapon_released=not weapon_in_hand;release_pending=weapon_in_hand
    return true
func initialize_hostage() -> void:
    mode="tied";clock=0.0;bound=true
    weapon_released=true;release_pending=false
func initialize_hostage_standing() -> void:
    # 噩梦档看守的人质（人盾）：绑缚但站立。直接落在 standing_bound 的完成帧，
    # 不走 rise 时间轴 —— 开局就是这副样子，不是"正在站起来"。
    mode="standing_bound";clock=RISE_COMPLETE_TIME;bound=true
    weapon_released=true;release_pending=false
func rescue_hostage() -> bool:
    if mode!="tied":return false
    mode="rise";clock=0.0
    # Rescue authorizes standing; it does NOT remove cuffs or raise both hands.
    return true
func interrupt() -> void:
    mode="none";clock=0.0;release_pending=false;bound=false
func acknowledge_weapon_release() -> bool:
    if not release_pending:return false
    weapon_released=true;release_pending=false
    return true
func advance(delta:float) -> bool:
    if not is_finite(delta) or delta<0:return false
    if mode=="none":return true
    var old_clock:=clock
    clock+=delta
    if mode=="surrender" and not weapon_released and clock>=RELEASE_TIME:
        release_pending=true;clock=RELEASE_TIME
    if mode=="cuff" and not weapon_released:
        release_pending=true;clock=0.0
    if mode=="cuff" and clock>=CUFF_COMPLETE_TIME:mode="cuffed"
    if mode=="rise" and clock>=RISE_COMPLETE_TIME:mode="standing_bound"
    if mode=="surrender" and clock>=BOTH_KNEES_TIME:
        # Only hold time drives observation: arriving on both knees must not
        # inherit several seconds of pre-kneel glance time and snap the head.
        _decor_clock+=maxf(0.0,clock-BOTH_KNEES_TIME)-maxf(0.0,old_clock-BOTH_KNEES_TIME)
        var budget:=0
        while _decor_clock>=_next_glance and budget<8:
            _glance_from=glance_yaw();_glance_to=_rng.randf_range(-deg_to_rad(32),deg_to_rad(32))
            _glance_began=_next_glance;_next_glance+=_rng.randf_range(1.1,2.7);budget+=1
        if budget==8 and _decor_clock>=_next_glance:_next_glance=_decor_clock+1.1
    return true
func phase() -> String:
    match mode:
        "surrender":
            if release_pending:return "release_wait"
            if clock<RELEASE_TIME:return "lower_weapon"
            if clock<HANDS_UP_TIME:return "raise_hands"
            if clock<ONE_KNEE_TIME:return "one_knee"
            if clock<BOTH_KNEES_TIME:return "both_knees"
            return "surrender_hold"
        "cuff":return "hands_down" if clock<CUFF_HANDS_DOWN_TIME else "hands_behind"
        "cuffed":return "cuffed_hold"
        "tied":return "hostage_kneeling_bound"
        "rise":return "hostage_rising_bound"
        "standing_bound":return "hostage_standing_bound"
    return "none"
func progress(from_time:float,to_time:float) -> float:
    var t:=clampf((clock-from_time)/(to_time-from_time),0.0,1.0)
    return t*t*t*(t*(t*6.0-15.0)+10.0)
func glance_yaw() -> float:
    var t:=clampf((_decor_clock-_glance_began)/.50,0.0,1.0)
    return lerpf(_glance_from,_glance_to,t*t*(3.0-2.0*t))
func sample() -> Dictionary:
    return {
        "mode":mode,"phase":phase(),"bound":bound,
        "lower":progress(0,RELEASE_TIME) if mode=="surrender" else 0.0,
        "raise":progress(RELEASE_TIME,HANDS_UP_TIME) if mode=="surrender" else 0.0,
        "one_knee":progress(HANDS_UP_TIME,ONE_KNEE_TIME) if mode=="surrender" else 0.0,
        "both_knees":progress(ONE_KNEE_TIME,BOTH_KNEES_TIME) if mode=="surrender" else 0.0,
        "cuff_body":progress(0,CUFF_COMPLETE_TIME) if mode=="cuff" else 1.0,
        "hands_down":progress(0,CUFF_HANDS_DOWN_TIME) if mode=="cuff" else 0.0,
        "hands_behind":progress(CUFF_HANDS_DOWN_TIME,CUFF_COMPLETE_TIME) if mode in ["cuff","cuffed"] else 0.0,
        "stand_up":progress(0,RISE_COMPLETE_TIME) if mode in ["rise","standing_bound"] else 0.0,
        "glance_yaw":glance_yaw() if phase()=="surrender_hold" else 0.0,
        # Soft band-limited shiver, faded in only after both knees settle.
        "tremble_roll":deg_to_rad(.50)*smoothstep(0,.80,_decor_clock)*(.72*sin(_decor_clock*9.0)+.28*sin(_decor_clock*13.0)) if phase()=="surrender_hold" else 0.0}

extends RefCounted
## Only schedules stable presentation. Moving/combat/action actors always run full-rate.
## No camera visibility == no LOD. Event/root changes wake immediately, discarding old debt.
static var enabled:bool=not "--character-reference" in OS.get_cmdline_user_args()
static var lod_enabled:bool=not "--character-no-lod" in OS.get_cmdline_user_args()
## 远景档（tier 1：远离镜头 + 真的不动 + 不在画面里）的骨骼推进间隔，秒。
## 玩家可调（画质与性能设置层 → 敌人与骨骼 → 远景敌人刷新率）。
## 只管这一档：tier 2（被缚/被铐）恒定 4Hz —— 打断腿谈判术要准命中框，不给降。
static var far_interval:=1.0/15.0
var _signature:=0
var _transform:=Transform3D.IDENTITY
var _initialized:=false
var _stable:=0.0
var _elapsed:=0.0
var skipped:=0
var evaluated:=0
func reset() -> void:
    _initialized=false;_stable=0.0;_elapsed=0.0
func step(delta:float,signature:int,root_transform:Transform3D,eligible:bool,tier:int) -> float:
    if not is_finite(delta) or delta<=0.0:return 0.0
    if not enabled or not _initialized or signature!=_signature or root_transform!=_transform:
        _initialized=true;_signature=signature;_transform=root_transform
        _stable=0.0;_elapsed=0.0;evaluated+=1
        return delta
    _elapsed+=delta
    if not eligible or tier==0 or (tier==1 and not lod_enabled):
        _stable=0.0
        var full:=_elapsed;_elapsed=0.0;evaluated+=1
        return full
    _stable+=delta
    # Never freeze the initial settle/transition pose. Far stationary = far_interval;
    # stable cuffed/tied presentation = 4Hz (timelines still advance every tick).
    var interval:=.25 if tier==2 else far_interval
    if _stable<.5 or _elapsed+.000001>=interval:
        var full:=_elapsed;_elapsed=0.0;evaluated+=1
        return full
    skipped+=1
    return 0.0

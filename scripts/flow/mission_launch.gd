extends RefCounted
## Pure launch routing. Only fields consumed while building/spawning belong here;
## loadout, FOV, input and with_buddy are consumed when Player/Buddy are created.
## No RNG, autoload, persistence or scene-tree side effects.

const FIELDS := ["mission", "op", "difficulty", "variant", "seed"]
const REJECT := "reject"
const START := "start"
const REBUILD := "rebuild"


static func capture(mission: int, op: int, difficulty: int, variant: int, seed: int) -> Dictionary:
    return {"mission": mission, "op": op, "difficulty": difficulty, "variant": variant, "seed": seed}


static func valid(config: Dictionary) -> bool:
    for field in FIELDS:
        if not config.has(field) or typeof(config[field]) != TYPE_INT:
            return false
    return true


static func requires_rebuild(prepared: Dictionary, selected: Dictionary) -> bool:
    # Missing snapshots must never certify that the existing world matches.
    if not valid(prepared) or not valid(selected):
        return true
    for field in FIELDS:
        if prepared[field] != selected[field]:
            return true
    return false


static func decide(prepared: Dictionary, selected: Dictionary, ready: bool,
        in_menu: bool, pending: bool, daily: bool) -> String:
    if not ready or not in_menu or pending or not valid(selected):
        return REJECT
    # Daily must build with today's seed, even if it happens to equal the old one.
    if daily or requires_rebuild(prepared, selected):
        return REBUILD
    return START

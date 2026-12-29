extends RefCounted
## Only short decorative UI tweens belong here, never gameplay or scene-loading
## control flow. The final state is the same when animation is reduced.
const META := &"_decorative_ui_tweens"

static func track(owner: Node, tween: Tween) -> void:
    if GameState.ui_reduced_motion:
        # All registered timeline lengths are less than one second. Complete
        # their decorative properties/callbacks now, not in a future frame.
        if tween.is_valid():
            tween.custom_step(2.0)
        return
    var active: Array = owner.get_meta(META, [])
    for i in range(active.size() - 1, -1, -1):
        if not active[i].is_valid():
            active.remove_at(i)
    active.append(tween)
    owner.set_meta(META, active)

static func settle(owner: Node) -> void:
    if not owner.has_meta(META):
        return
    var active: Array = owner.get_meta(META)
    owner.remove_meta(META)
    for tween: Tween in active:
        if tween.is_valid():
            tween.custom_step(2.0)

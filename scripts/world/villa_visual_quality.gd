extends RefCounted
## Scene-owned shadow resources. Restore viewport/global defaults on last release;
## no permanent project setting or quality change to the four original maps.
class ShadowLease extends Node:
    static var views: Dictionary={}
    static var users:=0
    static var previous_filter:=2
    var viewport_id:=0
    func _enter_tree() -> void:
        var view:=get_viewport()
        viewport_id=view.get_instance_id()
        if not views.has(viewport_id):views[viewport_id]={"view":view,"atlas":view.positional_shadow_atlas_size,"refs":0}
        views[viewport_id].refs+=1
        view.positional_shadow_atlas_size=4096
        if users==0:previous_filter=int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",2))
        users+=1
        ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",4)
        RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
    func _exit_tree() -> void:
        if views.has(viewport_id):
            views[viewport_id].refs-=1
            if views[viewport_id].refs==0:
                var state: Dictionary=views[viewport_id]
                if is_instance_valid(state.view):state.view.positional_shadow_atlas_size=state.atlas
                views.erase(viewport_id)
        users-=1
        if users==0:
            ProjectSettings.set_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",previous_filter)
            RenderingServer.positional_soft_shadow_filter_set_quality(previous_filter)
static func apply(root: Node3D) -> Node:
    var lease:=ShadowLease.new()
    lease.name="M1ShadowQualityLease"
    root.add_child(lease)
    # 影子预算（2026-10-25）：灯照常亮，只让最近的几盏投影 —— 38566/40764 个
    # draw 是阴影 pass（--no-shadows 实测），这里是对它的常驻回应。
    var budget: Node = load("res://scripts/world/shadow_budget.gd").new()
    budget.name="ShadowBudget"
    root.add_child(budget)
    return lease

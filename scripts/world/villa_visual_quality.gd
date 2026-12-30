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
    enable_anisotropic_textures(root)
    return lease

## 掠射角纹理闪纹治理（2026-10-25 制作人报楼梯附近地面/墙壁闪烁）：
## 场景材质默认 LINEAR_WITH_MIPMAPS，掠射角 mip 采样无各向异性，走动时
## 地板/墙面高频纹理闪纹。只把仍在默认档、带贴图的材质升到各向异性档；
## 已显式选过 NEAREST/LINEAR 的（像素风/UI 语义）不动。角色材质
## character_materials.gd 已同款先例。上限由 project.godot
## anisotropic_filtering_level=8 提供；RTX4060 1080p 实测带宽余量充足。
static func enable_anisotropic_textures(root: Node) -> int:
    var upgraded := 0
    var stack: Array = [root]
    while not stack.is_empty():
        var node: Node = stack.pop_back()
        stack.append_array(node.get_children())
        if not node is MeshInstance3D or node.mesh == null:
            continue
        var mesh: Mesh = node.mesh
        var candidates: Array = []
        if node.material_override != null:
            candidates.append(node.material_override)
        for i in mesh.get_surface_count():
            var override: Material = node.get_surface_override_material(i)
            if override != null:
                candidates.append(override)
            var builtin: Material = mesh.surface_get_material(i)
            if builtin != null:
                candidates.append(builtin)
        for mat in candidates:
            if mat is StandardMaterial3D and mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS \
                    and (mat.albedo_texture != null or mat.normal_texture != null \
                        or mat.roughness_texture != null or mat.metallic_texture != null \
                        or mat.ao_texture != null or mat.emission_texture != null):
                mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
                upgraded += 1
    return upgraded

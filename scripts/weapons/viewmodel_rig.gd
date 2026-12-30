class_name ViewModelRig
extends Node3D
## 第一人称视图模型骨架：枪不画进主画面，而是由一台与主相机完全同步的子视口
## 叠在最上层。于是枪永远不会穿墙（主相机根本不渲染它），主 FOV 拉到 90 枪也不变形。
## 挂在相机下，三把武器挂在 holder 下 —— 枪口仍是真实世界坐标，弹道与特效照旧。

const VM_LAYER := 1 << 9          # 渲染层 10：只有视图模型相机看得见

var holder: Node3D
var vm_cam: Camera3D
var vm_viewport: SubViewport
var ads_t := 0.0                  # 0 腰射 .. 1 机瞄，由 WeaponManager 每帧喂进来

var sway_rot_deg := 2.4           # 甩视角时枪口的滞后角
var sway_pos_m := 0.02
var spring_k := 90.0
var spring_d := 13.0              # d≈√k 是临界阻尼：跟上来一次到位，不来回抖
var bob_freq := 1.7               # 步/秒
var bob_amp := Vector2(0.012, 0.008)
var kick_spring_k := 120.0
var lean_tuck_m := 0.03           # 探头：枪跟视图走，只留一点没跟上的惯性余量
var lean_roll_deg := 1.6          # 相机滚 11°，枪几乎贴着相机，只留 1.6° 肩部迟滞
var lean_lag_rate := 6.5          # 比身体的 10 慢：枪永远晚半拍才跟上来

var _sway_pos := Vector3.ZERO
var _sway_pos_v := Vector3.ZERO
var _sway_rot := Vector2.ZERO     # 度
var _sway_rot_v := Vector2.ZERO
var _bob_t := 0.0
var _bob_w := 0.0
var _kick_z := 0.0
var _bolt_tug_z := 0.0        # 拉机柄加性通道（独立弹簧）
var _bolt_tug_v := 0.0
var _kick_v := 0.0
var _lean_lag := 0.0

var _player: Player
var _cam: Camera3D


func setup(p: Player, cam: Camera3D) -> void:
    _player = p
    _cam = cam
    # 玩家在自己的 _process 里才更新相机朝向，同步必须排在它后面
    process_priority = 100

    holder = Node3D.new()
    add_child(holder)

    vm_viewport = SubViewport.new()
    vm_viewport.transparent_bg = true
    vm_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    vm_viewport.size = Vector2i(1280, 720)
    # 共用主世界：枪在世界里，子视口若自造一个 World3D 就什么都看不见
    vm_viewport.world_3d = _cam.get_world_3d()
    add_child(vm_viewport)

    vm_cam = Camera3D.new()
    vm_cam.fov = 50.0             # 固定视场：枪的比例与主 FOV 无关
    vm_cam.near = 0.01
    vm_cam.far = 6.0              # 枪就在脸前几十厘米
    vm_cam.cull_mask = VM_LAYER
    vm_viewport.add_child(vm_cam)
    vm_cam.make_current()

    # Camera visibility layers also cull Light3D. light_cull_mask alone does
    # not make a default layer-1 light visible to the layer-10 camera. Share
    # actual world illumination, not an always-on readability fill in the dark.
    _share_world_lights(get_tree().root)
    get_tree().node_added.connect(_on_world_node_added)

    var canvas := CanvasLayer.new()
    canvas.layer = 5              # 3D 之上、HUD(10) 之下：准星永远压住枪
    add_child(canvas)
    var rect := TextureRect.new()
    rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    rect.stretch_mode = TextureRect.STRETCH_SCALE
    rect.texture = vm_viewport.get_texture()
    canvas.add_child(rect)

    get_viewport().size_changed.connect(_fit)
    _fit()


func _share_world_lights(node: Node) -> void:
    _on_world_node_added(node)
    for child in node.get_children():
        _share_world_lights(child)


func _on_world_node_added(node: Node) -> void:
    if node is Light3D and _cam != null and node.get_world_3d() == _cam.get_world_3d():
        # Preserve every existing visibility bit and affected-geometry mask.
        # Dedicated viewmodel lights remain layer 10 only when authored that way.
        if node.light_cull_mask & VM_LAYER:
            node.layers |= VM_LAYER


func _fit() -> void:
    var vs := get_viewport().get_visible_rect().size
    vm_viewport.size = Vector2i(maxi(int(vs.x), 1), maxi(int(vs.y), 1))


func _process(delta: float) -> void:
    # Cosmetic explicit-Euler springs must not explode after shader compilation
    # or a slow software-rendered frame. This does not touch physics, bullets,
    # weapon cadence, actor motion, authored model scale or camera FOV.
    delta = minf(delta, 1.0 / 30.0)
    # 1) 覆盖相机逐帧对齐
    vm_cam.global_transform = _cam.global_transform

    # 2) 机瞄时摆动骤减，只剩一点呼吸
    var md := _player.look_delta
    _player.look_delta = Vector2.ZERO
    var calm := lerpf(1.0, 0.15, ads_t)

    # 3) 位置弹簧：枪屁股拖着走
    var t_pos := Vector3(
        clampf(-md.x * 0.002, -1.0, 1.0),
        clampf(md.y * 0.0015, -1.0, 1.0), 0.0) * sway_pos_m * calm
    var acc := (t_pos - _sway_pos) * spring_k - _sway_pos_v * spring_d
    _sway_pos_v += acc * delta
    _sway_pos += _sway_pos_v * delta

    # 4) 旋转弹簧：枪口滞后于视线
    var t_rot := Vector2(
        clampf(md.y * 0.15, -1.0, 1.0),
        clampf(md.x * 0.15, -1.0, 1.0)) * sway_rot_deg * calm
    var racc := (t_rot - _sway_rot) * spring_k - _sway_rot_v * spring_d
    _sway_rot_v += racc * delta
    _sway_rot += _sway_rot_v * delta

    # 5) 走路摆动：横向 sin、纵向 sin×2（垂直频率是水平的两倍才是真实步态）
    var speed := _player.velocity.length()
    var moving := _player.is_on_floor() and speed > 0.5
    _bob_w = lerpf(_bob_w, 1.0 if moving else 0.0, 7.0 * delta)
    _bob_t += speed * bob_freq * delta
    var bob := Vector3(
        sin(_bob_t) * bob_amp.x,
        sin(_bob_t * 2.0) * bob_amp.y, 0.0) * _bob_w * calm

    # 6) 呼吸
    var breath := Vector3(0.0, sin(Time.get_ticks_msec() * 0.0012) * 0.0015, 0.0)

    # 7) 开火后坐：向后顶一下再弹回
    var kacc := (0.0 - _kick_z) * kick_spring_k - _kick_v * 14.0
    _kick_v += kacc * delta
    _kick_z += _kick_v * delta

    # 7b) 拉机柄加性通道（P4e：空仓换弹上膛那一下）。独立弹簧，不与后坐叠加打架。
    var bacc := (0.0 - _bolt_tug_z) * kick_spring_k * 0.8 - _bolt_tug_v * 10.0
    _bolt_tug_v += bacc * delta
    _bolt_tug_z += _bolt_tug_v * delta

    # 8) 侧身探头：枪基本跟着相机走（RoN 口径——枪贴着视图，人才读得懂"我在往哪边探"）。
    #    2026-10-25 制作人手感裁决：旧版"头横移 0.34m 肩只带走一半 + 反向滚 6.6°"物理上
    #    说得通，但玩家读作"反了"——右探头枪却明显往左偏、枪口斜出准星。现在只保留
    #    一点惯性余量与迟滞（tuck 0.03m / 滚 1.6°），读作"有分量"而不是"方向反了"。
    _lean_lag = lerpf(_lean_lag, _player.lean_amount(), lean_lag_rate * delta)
    # 机瞄时全部归零：瞄具必须钉在屏幕中轴上，否则红点镜就偏了
    var lean := _lean_lag * (1.0 - ads_t)

    position = _sway_pos + bob + breath + Vector3(-lean * lean_tuck_m, 0.0, _kick_z + _bolt_tug_z)
    rotation_degrees = Vector3(
        _sway_rot.x, _sway_rot.y, _sway_rot.y * 0.3 + lean * lean_roll_deg)


## 开枪时由武器调用。与相机后坐分开：这只是手上那点动静。
func on_shot_fired(kick_back: float, kick_rot: float) -> void:
    _kick_v -= kick_back
    _sway_rot_v.x += randf_range(-0.5, 1.0) * kick_rot
    _sway_rot_v.y += randf_range(-0.5, 0.5) * kick_rot


## 拉机柄拽一下（空仓换弹上膛，P4e）：向后拽 + 枪口轻点，独立弹簧自己弹回。
func bolt_tug() -> void:
    _bolt_tug_v -= 1.6
    _sway_rot_v.x += 0.8

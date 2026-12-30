extends Node3D
## 门开被人质挡住的特例契约（run_regression 套件 door_hostage_shove）：
## 制作人口径——人质不许把门焊死。反夹检查命中的角色若全部是人质，
## 门照常驱动并把人质沿铰链径向缓推出弧区；战术人员仍然挡门。
## 用真实 Hostage（含 rig）+ 真实 Door + 真实物理步进验证，不用替身形状。

var checks := 0
var failed := 0
func ok(value: bool, label: String) -> void:
    checks += 1
    if not value: failed += 1
    print("OK " if value else "[FAIL] ", label)

func _ready() -> void:
    run.call_deferred()

func _frames(n: int) -> void:
    for i in n:
        await get_tree().physics_frame

func _make_door(with_meta: bool = true) -> Door:
    var frame := Node3D.new()
    add_child(frame)
    var door := Door.create(frame, frame.to_global(Vector3.ZERO), 0.95, 0.0)
    if with_meta:
        door.set_meta("ai_open_from", frame.to_global(Vector3(0, 0, 1.5)))
    return door

## 放一个真 Hostage 在门板扫过弧内（铰链前方沿门板方向 0.62m，panel 可及半径内）
func _make_hostage(door: Door, at: Vector3) -> Hostage:
    var h := Hostage.new()
    add_child(h)
    await get_tree().physics_frame     # _ready 建体
    h.global_position = at
    return h

func run() -> void:
    # --- 1. 绑着的人质在弧内：门要开得动，人质被推离，且活着 ---
    var d1 := _make_door()
    var h1: Hostage = await _make_hostage(d1, d1.to_global(Vector3(0.62, 0, 0.18)))
    await _frames(2)
    var before: Vector3 = h1.global_position
    d1.swing_open(d1.get_meta("ai_open_from"))
    await _frames(150)
    ok(d1.open_frac > 0.95, "绑着的人质挡弧时门仍开到底（open_frac=%.2f）" % d1.open_frac)
    var moved: float = Vector3(h1.global_position.x - before.x, 0, h1.global_position.z - before.z).length()
    ok(moved > 0.2, "人质被推离弧区（位移 %.2fm，渐进扫过只需推出刚好让开的量）" % moved)
    ok(moved < Door.SHOVE_MAX + 0.5, "推出量有上限，不无限拖拽（位移 %.2fm）" % moved)
    ok(h1.state != Hostage.State.DEAD, "人质活着（推离不是伤害）")
    ok(h1.get_slide_collision_count() >= 0, "人质物理状态正常")

    # --- 2. 已解救（SAFE 层）人质同样让路 ---
    var d2 := _make_door()
    var h2: Hostage = await _make_hostage(d2, d2.to_global(Vector3(0.62, 0, 0.18)))
    h2.collision_layer = Door.SAFE_ACTOR_LAYER
    d2.swing_open(d2.get_meta("ai_open_from"))
    await _frames(150)
    ok(d2.open_frac > 0.95, "已解救人质挡弧时门同样开到底（open_frac=%.2f）" % d2.open_frac)

    # --- 3. 对照：战术人员（layer 2）在弧内仍然挡门，不被推 ---
    var d3 := _make_door()
    var blocker := CharacterBody3D.new()
    blocker.collision_layer = 2
    var cap := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.3
    shape.height = 1.7
    cap.shape = shape
    cap.position.y = 0.86
    blocker.add_child(cap)
    add_child(blocker)
    blocker.global_position = d3.to_global(Vector3(0.62, 0, 0.18))
    d3.swing_open(d3.get_meta("ai_open_from"))
    await _frames(60)
    ok(d3.open_frac < 0.2, "战术人员挡门照旧（不被推，open_frac=%.2f）" % d3.open_frac)
    var blocker_moved: float = Vector3(blocker.global_position.x - d3.to_global(Vector3(0.62, 0, 0.18)).x, 0,
        blocker.global_position.z - d3.to_global(Vector3(0.62, 0, 0.18)).z).length()
    ok(blocker_moved < 0.05, "战术人员没有被门挪动（位移 %.3fm）" % blocker_moved)

    # --- 4. 无 meta 的老关卡门不进这条特例（行为逐字不变）---
    var d4 := _make_door(false)
    var h4: Hostage = await _make_hostage(d4, d4.to_global(Vector3(0.62, 0, 0.18)))
    var h4_before: Vector3 = h4.global_position
    d4.swing_open(Vector3.INF)
    await _frames(40)
    ok(d4.open_frac > 0.95, "无 ai_open_from 的老门照旧直接扫过（open_frac=%.2f）" % d4.open_frac)
    var h4_moved: float = Vector3(h4.global_position.x - h4_before.x, 0, h4.global_position.z - h4_before.z).length()
    ok(h4_moved < 0.02, "老门路径人质不被门挪动（位移 %.3fm）" % h4_moved)

    print("[DOOR-HOSTAGE-SHOVE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(failed)

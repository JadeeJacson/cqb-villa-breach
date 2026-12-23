extends SceneTree
## Exercise the five production plant factories. Compare basis columns directly:
## Euler angles wrap on hanging leaves and do not measure displacement reliably.
const Plant = preload("res://scripts/props/prop_plant.gd")

var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _ok(condition: bool, label: String) -> void:
    checks += 1
    if not condition:
        failed += 1
        print("PLANT_WIND_FAIL ", label)

func _snapshot(pivots: Array) -> Array[Basis]:
    var result: Array[Basis] = []
    for leaf: Node3D in pivots:
        result.append(leaf.basis)
    return result

func _distance(a: Array[Basis], b: Array[Basis]) -> float:
    var largest := 0.0
    for i in a.size():
        largest = maxf(largest, a[i].x.distance_to(b[i].x))
        largest = maxf(largest, a[i].y.distance_to(b[i].y))
        largest = maxf(largest, a[i].z.distance_to(b[i].z))
    return largest

func _advance(fx: Node, frames: int, delta: float) -> void:
    for i in frames:
        fx._process(delta)

func _run() -> void:
    var factories := [Plant.plant_monstera, Plant.plant_snake, Plant.plant_broadleaf,
        Plant.plant_hanging, Plant.plant_dead]
    for factory: Callable in factories:
        var name_tag := str(factory.get_method())
        var plant: Node3D = factory.call({"amp": 0.0})
        root.add_child(plant)
        var fx := Plant.plant_fx(plant)
        fx.set_process(false)
        # Identical phase when replaying prescribed frame intervals in a headless test.
        fx._seed = 222
        var leaves: Array = fx.pivots
        var authored := _snapshot(leaves)
        var plant_transform := plant.transform
        var positions: Array[Vector3] = []
        for leaf: Node3D in leaves: positions.append(leaf.position)
        _ok(not authored.is_empty(), name_tag + ": actual moving leaf pivots")
        _advance(fx, 12, 1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) == 0.0, name_tag + ": still at spawn")
        _ok(fx.sway_energy() == 0.0, name_tag + ": no synthetic idle motion")
        fx.amp = 0.05
        fx._process(1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) < 0.002, name_tag + ": no start pop")
        _advance(fx, 29, 1.0 / 60)
        var moving := _snapshot(leaves)
        var excursion := _distance(authored, moving)
        _ok(excursion > 0.007 and excursion < 0.07, name_tag + ": real, bounded wind")
        fx.amp = 0.0
        fx._process(1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) > 0.004, name_tag + ": not a hard stop")
        _ok(_distance(moving, _snapshot(leaves)) < 0.006, name_tag + ": continuous release")
        _advance(fx, 15, 1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) < excursion * 0.2, name_tag + ": wind recedes")
        _advance(fx, 16, 1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) < 0.000002, name_tag + ": back at authored rest")
        var rest := _snapshot(leaves)
        var quiet: float = fx.sway_energy()
        fx.amp = -1.0
        _advance(fx, 40, 1.0 / 30)
        _ok(_distance(rest, _snapshot(leaves)) == 0.0 and fx.sway_energy() == quiet,
            name_tag + ": zero drift and idle energy under negative amplitude")
        fx.amp = 0.04
        _advance(fx, 6, 1.0 / 60)
        var rising := _snapshot(leaves)
        fx.amp = 0.0
        fx._process(0.0)
        _ok(_distance(rising, _snapshot(leaves)) < 0.000002, name_tag + ": mid-blend release is continuous")
        fx.amp = 0.05
        _advance(fx, 90, 1.0 / 60)
        _ok(_distance(authored, _snapshot(leaves)) > 0.005, name_tag + ": can restart wind")
        fx.amp = 0.0
        fx._process(2.0)
        _ok(_distance(authored, _snapshot(leaves)) < 0.000002, name_tag + ": hitch settles safely")
        var anchors_unchanged := plant.transform == plant_transform
        for i in leaves.size():
            anchors_unchanged = anchors_unchanged and positions[i] == (leaves[i] as Node3D).position
        _ok(anchors_unchanged, name_tag + ": pot and leaf anchors untouched")
        plant.free()

    # Two real instances, equal elapsed time and phase, sampled during the ramps.
    var a := Plant.plant_snake({"amp": 0.05})
    var b := Plant.plant_snake({"amp": 0.05})
    root.add_child(a)
    root.add_child(b)
    var slow := Plant.plant_fx(a)
    var fast := Plant.plant_fx(b)
    slow.set_process(false)
    fast.set_process(false)
    slow._seed = 333
    fast._seed = 333
    _advance(slow, 5, 1.0 / 30)
    _advance(fast, 24, 1.0 / 144)
    _ok(_distance(_snapshot(slow.pivots), _snapshot(fast.pivots)) < 0.000002,
        "attack: same physical time at 30 and 144 Hz")
    slow.amp = 0.0
    fast.amp = 0.0
    _advance(slow, 5, 1.0 / 30)
    _advance(fast, 24, 1.0 / 144)
    _ok(_distance(_snapshot(slow.pivots), _snapshot(fast.pivots)) < 0.000002,
        "release: same physical time at 30 and 144 Hz")
    a.free()
    b.free()
    print("[PLANT-WIND-SETTLE] checks=%d failed=%d" % [checks, failed])
    quit(1 if failed else 0)

extends Node3D
## Smoke the game's real four-floor mall builder in its no-actor presentation mode.
const Mall := preload("res://scripts/world/mall_reset/mall_reset_runtime.gd")
var checks := 0
var failed := 0
func _ready() -> void: _run.call_deferred()
func _ok(good: bool, label: String) -> void:
    checks += 1
    if not good:
        failed += 1
        print("CAFE_MAP_FAIL ",label)

func _run() -> void:
    var mall := Mall.new()
    mall.spawn_actors = false
    mall.spawn_hostiles = false
    mall.dress_map = true
    add_child(mall)
    var deadline := Time.get_ticks_msec()+35000
    while not mall.nav_ready and Time.get_ticks_msec() < deadline:
        await get_tree().physics_frame
    var cards := mall.find_children("SeasonalMenuCard","MeshInstance3D",true,false)
    var rooms: PackedStringArray = []
    for card in cards: rooms.append(card.get_parent().get_parent().name)
    rooms.sort()
    _ok(mall.nav_ready,"production mall map initialized")
    _ok(mall.player == null,"art check ran in actor-free mode")
    _ok(cards.size() == 4,"four physical menu cards in the assembled world")
    _ok(rooms == PackedStringArray(["1f_south_w","2f_south_w","3f_south_w","b1_south_w"]),"each card mounted to the existing café stand on its own floor")
    print("[MALL-CAFE-MAP] checks=%d failed=%d" % [checks,failed])
    AudioManager.request_quit(mini(failed,1))

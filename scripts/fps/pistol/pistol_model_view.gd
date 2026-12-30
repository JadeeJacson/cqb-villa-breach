extends Node3D
## A component-only presentation adapter, NOT the production V4 hand view.
const Asset := preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
const Shared := preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
const Motion := preload("res://scripts/fps/pistol/pistol_component_motion.gd")
var weapon: Node3D
var motion := Motion.new()
var failure := ""
var _slide: Node3D
var _barrel: Node3D
var _magazine: Node3D
var _mag_seated := Vector3.ZERO

func _ready() -> void:
    var result := Asset.load_checked()
    if not result["failures"].is_empty():
        failure = str(result["failures"])
        return
    weapon = result["root"]
    add_child(weapon)
    _slide = Shared.find_named(weapon, "WPN_Slide")
    _barrel = Shared.find_named(weapon, "WPN_Barrel")
    _magazine = Shared.find_named(weapon, "WPN_Magazine")
    _mag_seated = _magazine.position

func confirmed_shot(ammo_after: int) -> bool:
    return motion.shot(ammo_after)

func advance(delta: float) -> void:
    motion.advance(delta)
    _apply()

func release_after_commit(ammo_now: int, committed: bool) -> bool:
    return motion.release_slide(ammo_now, committed)

func reset_from_weapon(ammo_now: int) -> void:
    motion.reset_from_weapon(ammo_now)
    if _magazine != null:
        _magazine.position = _mag_seated
    _apply()

func sample_magazine(p: float) -> void:
    # Driven by caller's authoritative timeline; not a second reload timer.
    if _magazine != null:
        _magazine.position = _mag_seated + Vector3(0,-0.15,0.057) * clampf(p,0,1)

func _apply() -> void:
    if _slide == null or _barrel == null:
        return
    var pose := motion.sample()
    _slide.position = pose["slide"]
    _barrel.position = pose["barrel"]

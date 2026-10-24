class_name Player
extends Node3D
## Explicit test seam, NOT production Player, collision, weapon or stance acceptance.
class Ammo:
    extends RefCounted
    var ammo_in_mag := 30
class Manager:
    extends RefCounted
    signal projectile_released(projectile: Node)
    var ads_amount := 0.0
    var weapons: Array = [Ammo.new()]
var weapon_mgr := Manager.new()
var crouched := false
var lean := 0.0
var night_vision_on := false
var flashlight_on := true
func is_crouched() -> bool: return crouched
func lean_amount() -> float: return lean

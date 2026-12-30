class_name PropBreakable
extends StaticBody3D
## 小摆件（花瓶、书、杯子、显示器）：中弹 / 被砸到 hp 归零后碎成一团雾并移除自身。
## 静态体，常态下零物理开销；碎裂用 PropDust 的共享粒子池，不生成碎片刚体。

signal hit_by(prop: PropBreakable, point: Vector3, damage: float)
signal broken(prop: PropBreakable, position: Vector3)

@export var kind := ""
@export var hp := 1.0
@export var dust_color := Color(0.85, 0.82, 0.76)
@export var dust_radius := 0.15
@export var height := 0.3  # 雾团中心取物件半高
var _broken := false

func _init() -> void:
	collision_layer = PropLayers.STATIC
	collision_mask = 0

func _ready() -> void:
	PropInteract.register(self, PropInteract.Tier.BREAKABLE, kind)

func on_hit(point: Vector3, normal: Vector3, damage: float) -> void:
	if _broken:
		return
	hit_by.emit(self, point, damage)
	hp -= damage
	if hp <= 0.0:
		shatter()

func shatter() -> void:
	if _broken:
		return
	_broken = true
	var pos := global_position + Vector3(0, height * 0.5, 0)
	broken.emit(self, pos)
	PropDust.burst(self, pos, dust_color, dust_radius)
	queue_free()

func prompt() -> String:
	return ""

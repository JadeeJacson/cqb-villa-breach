class_name PropPickup
extends StaticBody3D
## 可拾取物（钥匙、文件、母带）。交互后发 picked_up 并移除；放进背包 / 触发任务由游戏层处理。

signal picked_up(pickup: PropPickup, item_id: String, actor: Node)

@export var item_id := ""
@export var label := ""

func _init() -> void:
	collision_layer = PropLayers.PICKUP
	collision_mask = 0

func _ready() -> void:
	PropInteract.register(self, PropInteract.Tier.PICKUP, item_id)

func interact(actor: Node) -> bool:
	picked_up.emit(self, item_id, actor)
	queue_free()
	return true

func prompt() -> String:
	return "拾取 " + (label if not label.is_empty() else item_id)

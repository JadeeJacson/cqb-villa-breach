extends Node
signal stats_shot_fired
signal stats_shot_hit
signal player_died
signal shot_landed(pos: Vector3, normal: Vector3)   # 与生产 EventBus 同名同参（训练幽灵弹着层接入后 flow 会连它，夹具漏补曾让 adapter 套件超时变红）
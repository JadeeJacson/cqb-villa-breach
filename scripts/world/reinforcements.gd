extends Node
## 增援波次生成器 —— 「守点」这类玩法的压力来源。
##
## 三条硬规矩，都是从别的玩法踩过的坑里来的：
## ① **不当面刷人**。落点必须离玩家 ≥12m，且既不在他正前方的视野锥里、也真被他什么东西挡着
##    （一条从眼睛出发的射线）。当面变出来一个人，玩家只会觉得游戏在变戏法，不会觉得被包抄。
## ② **到顶就顺延**。场上活着的敌人到 `cap` 就不发这一波，下一 tick 再试 ——
##    波次表写的是"什么时候该来多少人"，不是"不管场上挤成什么样都塞进来"。
##    硬核 14 人 + 无上限增援会把别墅的门厅挤成保龄球道，V2.8 那套避让在这种情况下是没验过的。
## ③ **落点先贴回导航面**。入口坐标是探针量出来的好点，但增援这一刻那儿可能停着个尸体/被门板占着；
##    取最近导航点再放人，避免"生成在墙里一步不动"。寻路失败由 Enemy 自己的自救层兜。
##
## 判据（距离/视野锥/到点时刻）全在 objectives.gd 的纯函数里，回归与运行时问的是同一份代码。
## 不注册 class_name：导演 preload 它，headless 不依赖全局类表。

const Objectives = preload("res://scripts/world/objectives.gd")

## 入口候选（Vector3 数组）与波次表（[{"at":秒,"count":n,"kind":int}]），都来自行动表
var ingress: Array = []
var waves: Array = []
## 场上活人上限：到了就顺延，不叠加
var cap := 14
## 落点离玩家的最近距离 / 视野锥阈值（cos，越大越严）
var min_d := 12.0
var max_align := 0.30
## 增援进来该往哪儿走（守圈中心）；给一条巡逻线，它们才不会生成一尊雕像
var push_to := Vector3.ZERO

var clock := 0.0
var spawned := 0
var skipped_cap := 0
var skipped_view := 0
var retried := 0
## 真生出来的增援是谁、什么时候来的（回归要量的是"这批人到底进没进屋、有没有压上来"，
## 而不是体外手搓一个自认为等价的敌人 —— 等价判断从来测不到真那条路）
var spawned_ids: Array = []
var _fired := []
var _cursor := 0
var _host: Node3D = null
var _gm = null
var _map_script = null
var _running := false


func setup(host: Node3D, gm, map_script, entry: Array, rows: Array, max_live: int, center: Vector3) -> void:
    _host = host
    _gm = gm
    _map_script = map_script
    ingress = entry
    waves = rows
    cap = max_live
    push_to = center
    _fired.resize(rows.size())
    for i in rows.size():
        _fired[i] = 0


func start() -> void:
    clock = 0.0
    _running = true


func stop() -> void:
    _running = false


func _process(delta: float) -> void:
    if not _running or _host == null:
        return
    clock += delta
    for i in waves.size():
        var w: Dictionary = waves[i]
        if not Objectives.wave_due(clock, float(w["at"])):
            break                      # 波次表按时间升序，早到点的没打完就不会有后面的
        if _fired[i] >= int(w["count"]):
            continue
        if _live() >= cap:
            skipped_cap += 1
            return                     # 全场顺延：这一 tick 谁也别想进来
        if _spawn_one(int(w.get("kind", 0))):
            _fired[i] += 1
            spawned += 1
            if _gm != null:
                # 增援计入 enemy_total：清剿那条判据在这类局里被导演接管了（不会因此提前收工），
                # 而 HUD 的「需制服 X/Y」与「半数戴铐」这条 S 门槛要如实知道总共有多少人进来过
                _gm.enemy_total += 1
            EventBus.reinforcement_spawned.emit(_last_pos, i)
        else:
            retried += 1


var _last_pos := Vector3.ZERO


## 挨个试入口（上次成功的位置之后开始，别每波都从同一个口进）：
## 距离/朝向不合格 → 换下一个；玩家看得见 → 换下一个；全不合格 → 这一 tick 不发。
func _spawn_one(kind: int) -> bool:
    var player := get_tree().get_first_node_in_group("player") as Node3D
    if player == null or ingress.is_empty():
        return false
    var fwd := Vector3(0, 0, -1)
    var eye := player.global_position + Vector3.UP * 1.6
    var cam := player.get("cam") as Camera3D
    if cam != null:
        fwd = -cam.global_transform.basis.z
    for i in ingress.size():
        var idx := (_cursor + i) % ingress.size()
        var raw: Vector3 = ingress[idx]
        if not Objectives.ingress_ok(raw, player.global_position, fwd, min_d, max_align,
                GameState.mission):
            continue
        if not _hidden_from(eye, raw):
            skipped_view += 1
            continue
        var at := _snap(raw)
        if _map_script != null and _map_script.has_method("reinforcement_fits") and not _map_script.reinforcement_fits(_host,at):
            continue
        if not _spawn_fits(at):
            continue                     # 入口被活人占着就换口／顺延，不能把胶囊叠在一起
        var e:Enemy = _map_script.make_enemy() if _map_script != null and _map_script.has_method("make_enemy") else Enemy.new()
        e.kind = kind                 # Enemy.Kind 就是 int，别再 as 一遍绕自己
        # 增援就是"反应小组"，不是据守者：2026-10-11 据守改造之后 behavior 默认是 hold，
        # 而 `_may_leave_post()` 会拦住据守者的一切离岗 —— 不显式标 rush，这支援军会
        # 在门口被自己的闸门冻住（下面那句 `_enter_alert` 就走不动了）。
        e.behavior = "rush"
        e.position = at
        _host.add_child(e)
        # **巡逻线的第一个点就是这支队伍的"家"**：v3.6 那条"听觉按哨位归属"把每个人被声音引去的
        # 目标点夹在 `patrol_points[0]` 周围 HOME_R(7.5m) 内。上一版这里放的是入口坐标，
        # 于是增援一进场就被钉在屋外 7.5m 圈里 —— 实测五名里只有 2~4 名进得了屋、
        # 戒备过期后还退回大门口转圈（守点局的压力就这么漏光的）。
        # 现在第一个点是任务目标区：他们"家"就在客厅，引过去的、搜完退回的、戒备过期巡逻的，都在屋里。
        if push_to != Vector3.ZERO:
            e.patrol_points.append(push_to)
            # 走敌人自己那条"闻声戒备"的入口：设 ALERT、把目标点记成圈心、当场开始寻路
            e.call("_enter_alert", push_to)
        else:
            e.patrol_points.append(at)
        if _map_script != null and _map_script.has_method("_squad_of"):
            e.squad_id = _map_script.call("_squad_of", at)
        _last_pos = at
        spawned_ids.append(e.get_instance_id())
        _cursor = (idx + 1) % ingress.size()
        return true
    return false


## 玩家此刻看得见这个点吗：从眼睛打一条射线，中途撞到世界/门板才算"藏着"
func _hidden_from(eye: Vector3, at: Vector3) -> bool:
    var to := at + Vector3.UP * 1.2 - eye
    var d := to.length()
    if d < 0.4:
        return false
    var q := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * 1.2, 1 | 4)
    var hit := _host.get_world_3d().direct_space_state.intersect_ray(q)
    if hit.is_empty():
        return false                   # 一路通畅＝玩家看得见，换个口
    return (hit["position"] as Vector3).distance_to(eye) < d - 0.35


## 贴回导航面：入口附近最靠近的那个导航点；离得太远（>2.5m）说明这压根不在网上，放弃
func _snap(at: Vector3) -> Vector3:
    var nav_map := _host.get_world_3d().navigation_map
    # 导航面一次都没同步过时不能问最近点：引擎会刷 "query made before first map
    # synchronization" 并把垃圾值当结果返回（增援永远在开局之后才来，真局走不到这里，
    # 但夹具、以及"开局第一帧就有波次到点"的图会——2026-11-03 spawn 套件的引擎报错就是它）。
    # 未同步就按"不在网上"那条既有分支处理：原样用入口，行为与 >2.5m 完全一致。
    if NavigationServer3D.map_get_iteration_id(nav_map) == 0:
        return at
    var p := NavigationServer3D.map_get_closest_point(nav_map, at)
    if p.distance_to(at) > 2.5:
        return at
    return p


func _live() -> int:
    var n := 0
    for e in get_tree().get_nodes_in_group("enemies"):
        var en := e as Enemy
        if en != null and en.state != en.State.DEAD and en.state != en.State.ARRESTED:
            n += 1
    return n


## 与 Enemy 的实体胶囊同尺寸。物理查询挡住玩家/敌人；节点占位补本帧未同步的新生敌人。
func _spawn_fits(at: Vector3) -> bool:
    for id in spawned_ids:
        var en := instance_from_id(id) as Enemy
        if en == null or not is_instance_valid(en) or (en.collision_layer & 8) == 0:
            continue
        var flat := Vector2(en.global_position.x - at.x, en.global_position.z - at.z).length()
        if flat < 0.69 and absf(en.global_position.y - at.y) < 1.75:
            return false
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.32
    capsule.height = 1.75
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = capsule
    query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.875)
    query.collision_mask = 2 | 8
    query.margin = 0.025
    return _host.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

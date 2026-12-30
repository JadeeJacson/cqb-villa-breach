class_name Hostage
extends CharacterBody3D
## 被绑在屋里的平民。不走、不打，但和嫌犯一样有分部位判定体积 ——
## 一枪落在他身上就是误伤，这一局当场砸掉。靠近按住交互键才能扶起并带离。
## 他是"清房"和"救人"互相拉扯的地方：踹门冲进去最可能先打死他。
##
## 解救扶起之后他会走（解救玩法的基本单位）：只在你 8m 内才迈步，你走远了他就停在原地 ——
## 这样"护送"这件事是真的要你护，而不是解救后他自顾自跑出画面外。

const Ai = preload("res://scripts/ai/ai_common.gd")
## Bot 学习 P0 遥测（只记账不参与判定）
const Telemetry = preload("res://scripts/telemetry/telemetry_recorder.gd")
const Objectives = preload("res://scripts/world/objectives.gd")

enum State { TIED, RESCUED, DEAD }

const HP := 55.0
## 扶起带铐人质要按住的时间：比给嫌犯上铐宽松些，他不会反水，没必要惩罚手抖
const CUT_HOLD := 0.7

## 撤离速度：平民跑不动战术人员那档（嫌犯 3.1~4.1），他是一瘸一拐走的
const EVAC_SPEED := 1.55
## 离撤离点多近算「送到了」
const EVAC_ARRIVE := 2.2
## 牵引半径：你在这儿他就走，你走远了他停下等你
const LEASH_R := 8.0
const GRAVITY := ActorKit.GRAVITY   # 单一真值在 ActorKit（P4-3 S1）

var state := State.TIED
var hp := HP
## 噩梦档（vigilant）看守的人质：站立绑缚（人盾要站得住挡枪线）。
## 必须在 add_child 之前由布点方设置 —— 姿势在 _ready→_build_body 里定型。
var stand_bound := false
## 绑定的看守（shield_guard）。活着且人质仍 TIED = "人盾"状态：
## 玩家开门对视后 1.5s 内不解决看守，看守会执行处决（execute_by）。
## 看守死亡自动解绑（_on_enemy_died），人质变回普通站立人质照常可救。
var guard: Node = null
## 撤离：目标点 + 是否已被派出去 + 是否已到场
var exfil := Vector3.ZERO
var exfil_r := EVAC_ARRIVE
var evacuating := false
var evacuated := false
## 路上顶住东西的累计次数（回归用它证明"门/坎"这条兜底真的会触发，不是装饰）
var stuck_events := 0
var door_pushes := 0

var _visual: Node3D
var _rig: HumanoidRig
var _band: MeshInstance3D
var _nav: NavigationAgent3D = null
var _stall := 0.0
var _door_retry := 0.0
var _door_retreat_left := 0.0
var _door_retreat_dir := Vector3.ZERO


func _ready() -> void:
    # 只与墙面/地面碰撞：人质不推挤、不被嫌犯挤开，站位就是布点位置
    collision_layer = 8
    collision_mask = 1
    add_to_group("hostages")

    var shape := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.height = 1.72
    cap.radius = 0.30
    shape.shape = cap
    shape.position.y = 0.86
    add_child(shape)

    _build_body()
    # 判定框挂到关节上：和敌人、队友同一套，跟姿势走
    Hitboxes.attach(self, _rig)
    # 看守死了 → 人盾解除，变回普通站立人质（照常可救）。
    # 挂总线上而不是看守那边回调：看守的死法有很多种（玩家/队友/自己的雷），
    # 谁杀的不重要，死了就该松绑。
    EventBus.enemy_died.connect(_on_enemy_died)


func _on_enemy_died(enemy: Node) -> void:
    if enemy == guard:
        guard = null


## 看守处决（噩梦档）：一枪毙命，走 _die 同一条既有判负管线（hostage_died → 任务失败）。
## 只认绑定的看守 —— 处决是看守专属演出，别的敌人不许借这条入口顺手杀人质。
func execute_by(g: Node) -> void:
    if state != State.TIED or g != guard:
        return
    # 看守的枪顶着人质后脑开的：与敌人开火同一声（enemy_shot），近距满音量
    AudioManager.play_3d("enemy_shot", global_position, 0.0, 0.95, 55.0)
    _die(false, "executed", (g as Node3D).global_position if g is Node3D else global_position)




# ============================================================
#  撤离：扶起且保留背铐之后，他只在你身边才走
# ============================================================

## 导演在「解救」那一刻派他去撤离点。radius 是撤离圈半径，走进圈里就算送到。
func order_evac(to: Vector3, radius: float = EVAC_ARRIVE) -> void:
    if state != State.RESCUED or evacuated:
        return
    _door_retreat_left = 0.0
    exfil = to
    exfil_r = maxf(EVAC_ARRIVE, radius)
    evacuating = true
    # A moving civilian must meet real walls AND door leaves. Only the door
    # presence sensor bit remains enabled for others; weapon/AI masks omit it.
    collision_layer = Door.SAFE_ACTOR_LAYER
    collision_mask = 1 | 4
    if _rig != null:
        _rig.set_pose_named("relaxed")     # 站起来：跪着的姿势走不出画面可信度


func _physics_process(delta: float) -> void:
    if _rig != null:
        _rig.update(delta, Vector2(velocity.x, velocity.z).length())
        _sync_blindfold()
    if not evacuating or evacuated or state != State.RESCUED:
        return
    if _rig.restraint.mode == "rise":
        velocity = Vector3.ZERO
        return # finish supported rise before starting escort locomotion
    var player := get_tree().get_first_node_in_group("player") as Node3D
    if player == null:
        return
    velocity.y -= GRAVITY * delta
    var flat := Vector3(exfil.x, global_position.y, exfil.z)
    if Objectives.inside_zone(global_position, exfil, exfil_r, GameState.mission):
        _arrive()
        return
    # 牵引：你不在 8m 内他就停下等你 —— "护送"的护字就在这条 if 上。
    # 没有这条，解救后他自顾自跑出画面，玩家学到的是"不用管他"
    if not Objectives.leash_ok(global_position, player.global_position, LEASH_R):
        _decelerate()
        return
    _ensure_nav()
    _nav.target_position = exfil
    var want := _desired_step()
    _door_retry = maxf(0.0, _door_retry - delta)
    var retreating := _door_retreat_left > 0.0
    if retreating:
        _door_retreat_left -= delta
        want = _door_retreat_dir * EVAC_SPEED
    elif _door_retry <= 0.0 and want.length_squared() > .01:
        _door_retry = .4
        _push_a_door(want) # proactive handle use; no walking through a closed leaf
    if want.length_squared() < 0.01:
        _decelerate()
        return
    velocity.x = want.x
    velocity.z = want.z
    if not retreating:
        rotation.y = lerp_angle(rotation.y, atan2(want.x, want.z) + PI, minf(1.0,delta*8.0))
    var before := global_position
    move_and_slide()
    var got := Vector3(global_position.x - before.x, 0.0, global_position.z - before.z)
    # 顶住了：想走 1.55×delta 米却只挪进去三成不到
    if got.length() < EVAC_SPEED * delta * 0.30:
        _stall += delta
        if _stall > 1.2:
            stuck_events += 1
            _stall = 0.0
            if not _push_a_door():
                _sidestep()
    else:
        _stall = maxf(0.0, _stall - delta)


## 期望方向：导航给的下一个路径点；路径尽头在脚下（快到了）就直接朝目标点
func _desired_step() -> Vector3:
    var next := _nav.get_next_path_position()
    var to := Vector3(next.x, 0.0, next.z) - Vector3(global_position.x, 0.0, global_position.z)
    # A nearby waypoint may still be an essential door/corner. Only steer
    # directly to exfil after the path is finished; never cut a live corner.
    if _nav.is_navigation_finished():
        to = Vector3(exfil.x, 0.0, exfil.z) - Vector3(global_position.x, 0.0, global_position.z)
    if to.length() < 0.05:
        return Vector3.ZERO
    return to.normalized() * EVAC_SPEED


func _decelerate() -> void:
    velocity.x = move_toward(velocity.x, 0.0, 6.0 * get_physics_process_delta_time())
    velocity.z = move_toward(velocity.z, 0.0, 6.0 * get_physics_process_delta_time())
    move_and_slide()
    # 与 buddy/enemy 同一条纪律：nav.velocity 是我们的期望速度字段，引擎不清，
    # 留着残值会让"站着等人"的人被观察账读成"想走却走不动"
    if _nav != null:
        _nav.velocity = Vector3.ZERO


## All bots share real-contact/travel-direction door handling. Bound rescued
## civilians can use handles, but never kick locked doors or shed their cuffs.
func _push_a_door(walk_dir: Vector3 = Vector3.ZERO) -> bool:
    if walk_dir.length_squared() < .01:
        walk_dir = Vector3(velocity.x,0,velocity.z)
        if walk_dir.length_squared() < .01 and _nav != null: walk_dir = _desired_step()
    var result := Ai.resolve_blocking_door(self, walk_dir, false)
    if result.door == null or result.action in [&"none", &"locked"]: return false
    if result.action in [&"open", &"close"]: door_pushes += 1
    var retreat: Vector3 = result.retreat
    if retreat.length_squared() > .01:
        _door_retreat_dir = retreat
        _door_retreat_left = .6
    return true


## 第二个解释才是"被家具/同伴挤住"：侧挪半步，别顶着磨（与 V2.9 敌人自救同一类兜底）
func _sidestep() -> void:
    var dir := _desired_step()
    if dir.length_squared() < 0.01:
        return
    var side := Vector3(-dir.z, 0.0, dir.x).normalized()
    velocity.x = side.x * EVAC_SPEED * 0.7
    velocity.z = side.z * EVAC_SPEED * 0.7
    move_and_slide()


func _arrive() -> void:
    evacuated = true
    evacuating = false
    velocity = Vector3.ZERO
    if _nav != null:
        _nav.velocity = Vector3.ZERO
        _nav.target_position = global_position
    if _rig != null:
        _rig.set_pose_named("relaxed")    # remain standing and back-cuffed at exfil
    # 借用队友那一声确认音：到场要有反馈，不给 audio_manager 的声音表添条目（并行 agent 正在改那张表）
    AudioManager.play_3d("buddy_ack", global_position, -14.0, 1.15)
    EventBus.hostage_evacuated.emit(self)


func _ensure_nav() -> void:
    if _nav != null:
        return
    _nav = NavigationAgent3D.new()
    _nav.radius = 0.34
    _nav.height = 1.7
    _nav.max_speed = EVAC_SPEED
    _nav.path_desired_distance = .2
    _nav.target_desired_distance = .2
    _nav.path_height_offset = NavigationServer3D.map_get_cell_height(get_world_3d().navigation_map) * 1.5
    # 人质不进避让图：他不该推开别人，也不该因为别人的安全速度而站住 ——
    # 避让那套阈值（V2.8）是在两个会主动让路的战术人员之间量出来的，平民不在那个模型里
    _nav.avoidance_enabled = false
    _nav.use_3d_avoidance = false
    add_child(_nav)


func _build_body() -> void:
    var cloth := CharacterMaterials.fabric(Color(0.44, 0.42, 0.38))
    var pants := CharacterMaterials.fabric(Color(0.22, 0.22, 0.27))
    var skin := Effects.mat(Color(0.58, 0.45, 0.36), Color.BLACK, 0.8)
    var tape := CharacterMaterials.fabric(Color(0.75, 0.72, 0.62))

    _visual = preload("res://scripts/characters/locomotion/gameplay_rig.gd").new()
    _visual.name = "Rig"
    add_child(_visual)
    _rig = _visual
    _rig.build({
        "cloth": cloth, "skin": skin, "pants": pants,
        "vest": cloth, "helmet": cloth, "boots": pants,
    })
    # 被绑着：双手绕到背后。这里用 cuffed 姿势（原来是把两条手臂各转 24°，
    # 人其实还是站着的，只是胳膊别在身后）
    _rig.set_pose_named("cuffed")
    # 跪绑（默认）或站立绑（噩梦档人盾）。蒙眼/束带/判定体积两条线完全一致，
    # 区别只有膝盖 —— 跪着的挡不住看守，站着的才是活的盾。
    if stand_bound:
        _rig.initialize_hostage_standing()
    else:
        _rig.initialize_hostage()

    var head := _rig.joint("Head")
    # 蒙眼布：一眼看出他不是持枪的人
    _band = MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(0.22, 0.045, 0.18)
    _band.mesh = bm
    _band.material_override = tape
    _band.name = "Blindfold"
    head.add_child(_band)
    # 蒙眼布必须真的在眼睛那条线上（嫌犯/队友/人质共用同一个挂点常量）——
    # 原来写 y=0.02，落在头颅方块的下沿，看着像嘴上贴了条布。
    _band.position = Vector3(0, HumanoidRig.EYE_LOCAL_Y, 0)

    # 背后的拘束：解救不移除手铐
    var strap := MeshInstance3D.new()
    var sm := BoxMesh.new()
    sm.size = Vector3(0.30, 0.06, 0.10)
    strap.mesh = sm
    strap.material_override = tape
    strap.name = "Strap"
    _rig.joint("Hand_R").add_child(strap)
    # 束带在**身后**腰窝，与嫌犯的手铐同一个常量 —— 玩法文案一直是「割开背后束带」，
    # 前一轮重构把它挪到了小腹上（z 的符号读反），现在两处一起回到身后。
    strap.position = Vector3.ZERO
    strap.scale = Vector3(.42,1,1)


func _die(is_head: bool = false, part: String = "", from_pos: Vector3 = Vector3.ZERO, impact: Dictionary = {}) -> void:
    if state==State.DEAD:return
    var hit_position:Vector3=impact.get("position",_rig.point_of("Head" if is_head else "Chest"))
    if not hit_position.is_finite():hit_position=_rig.point_of("Chest")
    var hit_direction:Vector3=impact.get("direction",global_position-from_pos)
    if not hit_direction.is_finite() or hit_direction.length_squared()<.000001:hit_direction=-global_basis.z
    var seed_value:=int(impact.get("shot_id",hash(str(get_path())+":"+str(part)+":"+str(is_head))))
    var presented:bool=_rig.present_death(hit_position,hit_direction,part,is_head,seed_value,from_pos if part=="grenade" else null)
    state = State.DEAD
    hp = 0.0
    collision_layer = 0
    collision_mask = 0
    Hitboxes.set_active(self, false)
    _rig.cancel_restraint()
    if not presented:
        _rig.set_pose_named("downed")
        var tw := create_tween()
        tw.set_parallel(true)
        tw.tween_property(_visual, "rotation:x", -deg_to_rad(78), 0.5)
        tw.tween_property(_visual, "position:y", -0.35, 0.5)
    EventBus.hostage_died.emit(self)


## 玩家扶起带铐人质。保留背铐，判定体积撤掉：
## 救回来的人不该再被下一梭子算成误伤
func rescue() -> void:
    if state != State.TIED:
        return
    state = State.RESCUED
    if _band != null:
        _band.visible = false
    Hitboxes.set_active(self, false)
    collision_layer = Door.SAFE_ACTOR_LAYER
    collision_mask = 0
    # Rescue authorizes a supported rise, not uncuffing. Hands stay behind
    # throughout standing/escort; gameplay protection already took effect above.
    _rig.rescue_hostage()
    _rig.set_pose_named("relaxed")
    AudioManager.play_3d("reload_click", global_position, -6.0, randf_range(0.9, 1.1))
    # 人质被安抚：被割开束带时的一句「别杀我……」（语音包 hostage_calm）。
    # 合成兜底仍是队友那声确认音 —— 到场/解救都得有个反馈。
    AudioManager.play_voice_3d("hostage_calm", global_position, -8.0, 12.0, "buddy_ack",
        {"priority": 1})
    EventBus.hostage_rescued.emit(self)


## 与 Enemy.take_damage 同一套入口：Weapon 不管打来的是嫌犯还是平民
## 人质的致死规则：血见底或爆头。抽成纯函数有两个用处——
## ① 低致命弹那条边界（"IR-40 打中人质不算误伤"）可以直接断言这个函数的对侧，
##    不必真往人质身上打一发把他打死：误伤人质是**当场任务失败**的硬约束，
##    夹具为一验规则砸掉后面一整串断言不划算（这条纪律见回归档案）；
## ② 普通弹的凶险仍然在这里，没有因为多了低致命弹就被改软。
static func would_die(hp_after: float, is_head: bool) -> bool:
    return hp_after <= 0.0 or is_head


func take_damage(amount: float, is_head: bool, _from: Vector3,
        _attacker: Node3D = null, _part: String = "", impact: Dictionary = {}) -> void:
    if state != State.TIED:
        return
    hp -= amount
    Telemetry.evt("hit", {"victim": Telemetry.actor_id(self), "victim_role": "hostage", "attacker": Telemetry.actor_id(_attacker), "attacker_role": Telemetry.role_of(_attacker), "amount": snappedf(amount, 0.1), "part": _part, "head": is_head, "hp_after": snappedf(hp, 0.1), "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(_from), "dist": snappedf(global_position.distance_to(_from), 0.01), "shot_id": int(impact.get("shot_id", -1))})
    # 人质被误伤：语音包 hostage_hurt（"啊——！""救命！有人打中我了！"）
    # 优先级 2：惨叫是"你打错人了"的即时反馈，不能被一串杂音埋掉。
    AudioManager.play_voice_3d("hostage_hurt", global_position, -3.0, 24.0, "voice_man_down",
        {"priority": 2})
    if would_die(hp, is_head):
        Telemetry.evt("kill", {"victim": Telemetry.actor_id(self), "victim_role": "hostage", "attacker": Telemetry.actor_id(_attacker), "attacker_role": Telemetry.role_of(_attacker), "part": _part, "head": is_head, "pos": Telemetry.v3(global_position), "from_pos": Telemetry.v3(_from), "dist": snappedf(global_position.distance_to(_from), 0.01), "shot_id": int(impact.get("shot_id", -1))})
        _die(is_head,_part,_from,impact)




func _sync_blindfold() -> void:
    if not is_instance_valid(_band) or not _band.is_visible_in_tree() or not is_instance_valid(_rig.actor):
        return
    var sk: Skeleton3D = _rig.actor.skeleton
    var left := sk.get_bone_global_pose(sk.find_bone("eye.L")).origin
    var right := sk.get_bone_global_pose(sk.find_bone("eye.R")).origin
    _band.global_position = sk.to_global((left + right) * .5)

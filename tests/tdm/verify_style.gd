extends Node3D

const Styles = preload("res://scripts/tdm/combat_style.gd")
const Settings = preload("res://scripts/tdm/tdm_settings.gd")
var checks := 0
var failed := 0


func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        print("[FAIL] " + label)


func _ready() -> void:
    run.call_deferred()


func frames(count: int) -> void:
    for i in count:
        await get_tree().physics_frame


func run() -> void:
    check(Settings.validated({}).style == Styles.MOBILE, "existing settings keep mobile behavior")
    check(Settings.validated({"style": "unknown"}).style == Styles.MOBILE, "invalid style cannot create hybrid")
    var classic := Settings.validated({"style": "classic", "perks": ["hardline", "fast_ads", "lightweight"]})
    check(classic.style == Styles.CLASSIC and classic.perks == ["", "", ""], "classic excludes stat perks at input boundary")
    var mobile := Settings.validated({"style": "mobile", "perks": ["hardline", "fast_ads", "lightweight"]})
    check(mobile.perks == ["hardline", "fast_ads", "lightweight"], "mobile retains requested perks")
    var ak := WeaponData.make("ak")
    check(Styles.classic_spread(ak, 0.0, false) < Styles.classic_spread(ak, 4.7, false), "classic stopping improves accuracy")
    check(Styles.classic_spread(ak, 4.7, false) < Styles.classic_spread(ak, 4.7, true), "jumping penalizes classic accuracy")
    check(Styles.movement_speed("knife", false) > Styles.movement_speed("rifle", false), "classic held weapon affects speed")
    for style: String in Styles.STYLES:
        await check_style(style)
    var legacy := Player.new()
    get_tree().root.add_child(legacy)
    Input.action_press("aim")
    Input.action_press("sprint")
    check(legacy.aim_requested() and legacy.sprint_requested(), "original CQB input remains available")
    check(not legacy.slide_enabled(), "original CQB never slides")
    check(is_equal_approx(legacy.movement_speed(false, true, false, 0.0, 0.72), Player.SPRINT_SPEED), "original CQB sprint speed unchanged")
    check(is_equal_approx(legacy.fire_spread(ak, 2.3), 2.3), "original CQB spread unchanged")
    Input.action_release("aim")
    Input.action_release("sprint")
    legacy.queue_free()
    await frames(2)
    print("[TDM-STYLE] checks=%d failed=%d" % [checks, failed])
    get_tree().quit(1 if failed else 0)


func check_style(style: String) -> void:
    var game: Node3D = load("res://scenes/tdm/match.tscn").instantiate()
    game.config = {"map": "cargo", "style": style, "mode": "tdm", "perks": ["hardline", "lightweight", "fast_ads"]}
    get_tree().root.add_child(game)
    get_tree().current_scene = game
    var began := Time.get_ticks_msec()
    while game.phase == "loading" and Time.get_ticks_msec() - began < 45000:
        await get_tree().process_frame
    check(game.phase == "running", style + " builds real arena")
    if game.phase != "running":
        game.queue_free()
        await frames(2)
        return
    var player: Player = game.player
    player.spawn_protection = 1000.0
    player.position = Vector3(0, 0.2, 24.0)
    for row in game.roster:
        if not row.player:
            row.actor.set_physics_process(false)
            row.actor._nav.avoidance_enabled = false
    await frames(15)
    check(player.is_on_floor(), style + " real player grounded")
    check(game.get_snapshot().style == style, style + " snapshot reports explicit style")
    var base_speed: float = player.movement_speed(false, false, false, 0.0, 0.72)
    Input.action_press("sprint")
    Input.action_press("aim")
    Input.action_press("move_forward")
    await frames(25)
    if style == Styles.CLASSIC:
        check(not player._sprinting, "held Shift does not enable classic sprint")
        check(not player.aim_requested(), "classic rejects polled aim input")
        check(player.weapon_mgr.ads_amount < 0.001, "managed rifle never enters classic ADS")
        check(Vector2(player.velocity.x, player.velocity.z).length() <= base_speed + 0.05, "classic movement obeys weapon walk speed")
        check(game.perks == ["", "", ""] and is_equal_approx(player.tdm_speed_scale, 1.0), "classic actual match excludes perks")
        game._player_streak = 7
        game._award_streak()
        check(game._streak_awards.is_empty() and game._uav_left == 0.0 and game._artillery_left == 0.0, "classic never grants COD support rewards")
        Input.action_press("lean_left")
        await frames(5)
        check(absf(player.lean_amount()) < 0.001, "classic has no tactical lean")
        Input.action_release("lean_left")
        check(not player.slide_enabled() and not player.is_sliding(), "classic never slides")
        # 经典 bot 同样不滑铲：同样的交战转换只换步速。
        var cla_bot: Node3D = null
        for row in game.roster:
            if not row.player and int(row.team) == 1:
                cla_bot = row.actor
                break
        cla_bot.set_physics_process(true)
        cla_bot._nav.avoidance_enabled = true   # 避关了 velocity_computed 不发，bot 不动
        cla_bot._scan_clock = 9999.0
        cla_bot._goal_clock = 9999.0
        cla_bot.target = null
        await frames(45)
        check(Vector2(cla_bot.velocity.x, cla_bot.velocity.z).length() > 3.0, "classic bot builds patrol speed")
        cla_bot.target = player
        await frames(3)
        check(cla_bot._slide_t <= 0.0, "classic bot never slides")
        cla_bot.set_physics_process(false)
        cla_bot.target = null
        check(not player.throw_allowed(), "classic player may not throw tacticals")
        check(cla_bot._flash_count == 0 and cla_bot._frag_count == 0, "classic bot carries no tacticals")
    else:
        check(player.sprint_requested(), "mobile still accepts sprint")
        Input.action_release("sprint")
        await frames(30)
        check(player.aim_requested(), "mobile still accepts aim")
        check(player.weapon_mgr.ads_amount > 0.05, "mobile managed rifle enters ADS")
        check(not game.perks.is_empty() and player.tdm_speed_scale > 1.0, "mobile applies perks")
        # 滑铲（S2a）：冲刺中按下蹲 → 真缩胶囊 + 速度突发 + 散布惩罚；自然衰减结束。
        # crouch 默认是切换模式（GameState.crouch_toggle=true）：按一次锁存，
        # 所以这里的按/放都成对做，长按模式与切换模式都能跑通。
        # 站位：出生点在舱室内，直线前滑会撞内墙（速度被 move_and_slide 清零），
        # 先传送到 capture 同款开阔甲板位再测。
        Input.action_release("aim")
        player.position = Vector3(-4.8, 0.3, 14.0)
        player._yaw = 0.0
        await frames(5)
        Input.action_press("sprint")
        await frames(30)
        check(player._sprinting, "mobile sprint re-engaged before slide trigger")
        var pre_capsule: float = player._capsule_shape.height
        Input.action_press("crouch")
        await frames(2)
        check(player.is_sliding(), "mobile sprint+crouch triggers slide")
        var slide_speed := Vector2(player.velocity.x, player.velocity.z).length()
        check(slide_speed > 5.5, "slide bursts beyond walk speed")
        check(player.fire_spread(WeaponData.make("ak"), 2.0) > 3.5, "sliding penalizes spread")
        await frames(3)
        check(player._capsule_shape.height < pre_capsule - 0.2, "slide really shrinks the collision capsule")
        await frames(50)
        check(not player.is_sliding(), "slide ends by itself after its duration")
        var end_speed := Vector2(player.velocity.x, player.velocity.z).length()
        check(end_speed < slide_speed * 0.6, "slide velocity decays toward crouch speed")
        # 跳跃取消：保留水平动量起跳。切换模式解锁存必须"先松键再按"——
        # 键还被按住时 action_press 是 no-op，锁存根本动不了（实测踩坑）。
        Input.action_release("crouch")
        await frames(2)
        Input.action_press("crouch")
        await frames(2)
        Input.action_release("crouch")
        Input.action_release("sprint")
        await frames(20)
        Input.action_press("sprint")
        await frames(30)
        Input.action_press("crouch")
        await frames(2)
        check(player.is_sliding(), "slide retriggers on a fresh sprint")
        Input.action_press("jump")
        await frames(2)
        check(not player.is_sliding() and player.velocity.y > 1.0, "jump cancels slide into a real takeoff")
        Input.action_release("jump")
        Input.action_release("crouch")
        await frames(2)
        Input.action_press("crouch")
        await frames(2)
        Input.action_release("crouch")
        Input.action_release("sprint")
        # Bot 滑铲（S2b）：机动 bot 交战转换瞬间沿导航方向短促爆发 + 真蹲姿。
        # 冻结时关掉了避让；避让关闭时 NavigationAgent 不发 velocity_computed，
        # 角色根本不动——解冻必须把避让一起还原。
        var mob_bot: Node3D = null
        for row in game.roster:
            if not row.player and int(row.team) == 1:
                mob_bot = row.actor
                break
        mob_bot.set_physics_process(true)
        mob_bot._nav.avoidance_enabled = true
        mob_bot._scan_clock = 9999.0   # 关扫描：交战转换由测试显式给目标，保证确定性
        mob_bot._goal_clock = 9999.0
        mob_bot.target = null
        await frames(45)
        var bot_speed := Vector2(mob_bot.velocity.x, mob_bot.velocity.z).length()
        check(bot_speed > 3.0, "mobile bot builds patrol speed before engage flip")
        mob_bot.target = player
        await frames(3)
        check(mob_bot._slide_t > 0.0, "mobile bot slides on engage transition")
        check(float(mob_bot._visual.crouch) > 0.5, "bot slide drives the real crouch pose weight")
        await frames(50)
        check(mob_bot._slide_t <= 0.0, "bot slide ends by itself")
        mob_bot.set_physics_process(false)
        mob_bot.target = null
        # 战术道具（S2c）：玩家门禁 + bot 携带 + 真实引信/伤害/致盲/白屏全链。
        # 站位统一挪到开阔甲板（z=-2 一带在 (-6,0,-3.5) 集装箱footprint里，
        # 遮蔽采样会把曝光判成 0，实测踩坑）；松掉前进键定身——
        # 白屏测试靠 1.7s 引信期玩家仍在必盲半径内，走动会偶发漂出去。
        Input.action_release("move_forward")
        player.position = Vector3(-4.8, 0.3, 8.0)
        player._yaw = 0.0
        await frames(5)
        check(player.throw_allowed(), "mobile player may throw tacticals")
        var flash_before: int = player.weapon_mgr.flash_count
        player.weapon_mgr._throw("flash")
        print("[TDM-STYLE] DBG throw phase=", player.weapon_mgr.throw_phase,
            " allowed=", player.throw_allowed(), " switching=", player.weapon_mgr.switching,
            " swap=", player.weapon_mgr._swap_target, " reloading=", player.weapon_mgr.current().is_reloading,
            " effects_root=", is_instance_valid(Effects.root()),
            " dead=", player.is_dead, " flash_count=", player.weapon_mgr.flash_count)
        check(player.weapon_mgr.throwing, "mobile flash enters prepare")
        check(player.weapon_mgr._release_throw("flash"), "mobile flash releases as real Throwable")
        check(player.weapon_mgr.flash_count == flash_before - 1, "mobile flash stock decrements")
        var first_blue: Node3D = null
        var first_orange: Node3D = null
        for row in game.roster:
            if row.player:
                continue
            if int(row.team) == 0 and first_blue == null:
                first_blue = row.actor
            if int(row.team) == 1 and first_orange == null:
                first_orange = row.actor
        check(first_orange._flash_count == 1 and first_orange._frag_count == 1,
            "mobile bot carries one flash and one frag per life")
        # 真实引信破片：定点落地起爆，伤害经 ExplosionDamage → damage_actor（机动 bot 伤蓝队 bot）。
        first_blue.global_position = Vector3(-4.8, 0.3, 4.0)
        first_blue.spawn_protection = 0.0   # 冻结的 bot 物理帧不走，保护永不衰减，会拒伤
        var blue_hp: float = float(first_blue.hp)
        var frag := Throwable.new()
        frag.kind = "frag"
        frag.instigator = first_orange
        frag.launch_dir = Vector3.ZERO
        Effects.root().add_child(frag)
        frag.global_position = Vector3(-4.8, 0.8, 5.2)
        await frames(150)
        var frag_gone := not is_instance_valid(frag) or frag.is_queued_for_deletion()
        var blue_now: float = float(first_blue.hp) if is_instance_valid(first_blue) else -1.0
        print("[TDM-STYLE] DBG frag hp ", blue_hp, "->", blue_now,
            " detonated=", frag_gone)
        check(blue_now < blue_hp or first_blue.is_dead,
            "real frag fuse damages a tdm combatant through match rules")
        # 闪光致盲 bot：近距（<blind_close 3m）必盲，锁存目标当场脱锁。
        var flash_1 := Throwable.new()
        flash_1.kind = "flash"
        flash_1.instigator = player
        flash_1.launch_dir = Vector3.ZERO
        Effects.root().add_child(flash_1)
        flash_1.global_position = first_orange.global_position + Vector3(0, 1.2, 1.5)
        await frames(130)
        check(float(first_orange._blind_t) > 0.0, "flash blinds a mobile bot")
        check(first_orange.target == null, "blinded bot loses target lock")
        # 闪光白屏玩家：近距必盲（<player_close 3m），HUD 白层抬峰。
        var flash_2 := Throwable.new()
        flash_2.kind = "flash"
        flash_2.instigator = first_orange
        flash_2.launch_dir = Vector3.ZERO
        Effects.root().add_child(flash_2)
        flash_2.global_position = player.global_position + Vector3(0, 1.2, -2.0)
        await frames(100)
        # 白层峰值 0.72、衰减 0.9/s：起爆后必须趁峰检查，轮询等到抬峰为止。
        var waited := 0
        while game.hud._flash_white.modulate.a <= 0.5 and waited < 200:
            await get_tree().physics_frame
            waited += 1
        check(game.hud._flash_white.modulate.a > 0.5, "flash whitens the tdm player screen")
    Input.action_release("move_forward")
    Input.action_release("sprint")
    Input.action_release("aim")
    await frames(12)
    check(Vector2(player.velocity.x, player.velocity.z).length() < 0.4, style + " stopping settles movement")
    if style == Styles.CLASSIC:
        check(player.fire_spread(WeaponData.make("ak"), 5.0) < 0.5, "classic returns accurate standing spread")
        for slot in [1, 2]:
            player.weapon_mgr._switch_to(slot)
            await frames(70)
            Input.action_press("aim")
            await frames(20)
            check(player.weapon_mgr.current_index == slot, "classic weapon slot switches " + str(slot))
            check(player.weapon_mgr.ads_amount < 0.001, "classic aim blocked for weapon slot " + str(slot))
            Input.action_release("aim")
    game.queue_free()
    await frames(3)

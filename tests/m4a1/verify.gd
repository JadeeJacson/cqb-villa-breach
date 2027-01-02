extends Node3D
## Exercise the shipping Player → WeaponManager → FpsDirector path. Inputs are
## injected at the director boundary, not by assigning poses or simulating ammo.
const Machine = preload("res://scripts/fps/core/fps_state_machine.gd")
const A = Machine.Action
const M = preload("res://scripts/fps/m4a1/motion.gd")
const Gun = preload("res://scripts/fps/m4a1/carbine.gd")
var checks := 0
var failed := 0
var player: Player
var w: Weapon
var d
var view
var aim := false
var fire := false
var commits := 0

func _ready() -> void:
    run.call_deferred()

func check(value: bool, label: String) -> void:
    checks += 1
    if not value:
        failed += 1
        if failed<16:
            print("[M4A1] FAIL ",label)

func advance(seconds: float, hz := 60) -> void:
    for i in roundi(seconds*hz):
        d.tick(1.0/hz)

func inspect_key() -> void:
    var key := InputEventKey.new()
    key.keycode = KEY_K
    key.pressed = true
    player.weapon_mgr._unhandled_input(key)
    check(d.sm.action==A.INSPECT,"K reaches the production input handler")

func run() -> void:
    var old: String = GameState.loadout_guns[0]
    GameState.loadout_guns[0] = "m4a1"
    GameState.fps_feel = 2
    # Floor contact is required by the inspection and sprint rules.
    var floor_node := StaticBody3D.new()
    var collider := CollisionShape3D.new()
    collider.shape = BoxShape3D.new()
    collider.position.y = -0.5
    floor_node.add_child(collider)
    add_child(floor_node)
    player = Player.new()
    add_child(player)
    player.set_physics_process(false)
    player.set_process(false)
    player.weapon_mgr.process_mode = Node.PROCESS_MODE_DISABLED
    GameState.loadout_guns[0] = old
    await get_tree().physics_frame
    player.velocity = Vector3.DOWN
    player.move_and_slide()
    player.velocity = Vector3.ZERO
    w = player.weapon_mgr.current()
    d = player.weapon_mgr.director
    view = d.view
    d.input_source = func(key): return aim if key=="aim" else fire
    d.sm.event_emitted.connect(func(kind, _data):
        if kind==&"reload_commit":
            commits += 1)
    check(w.data.id=="m4a1" and d.is_managed() and w.fps_managed,"managed primary")
    check(view.failure.is_empty(),"rest-pose interface validated before sampling")
    check(w._muzzle.get_parent().name=="WPN_Muzzle" and w._port.name=="WPN_EjectionPort","effects anchors")
    for key in Gun.ANCHORS:
        check(view.weapon.get_node(key).position.is_equal_approx(Gun.ANCHORS[key]*.001),key)
    check(d.sm.action==A.DRAW,"equip")
    check(view.weapon.position.y<-.26,"no ready-pose flash on equip")
    advance(.57)
    check(view.gun.handle.position.z>.065,"draw latch extends")
    advance(.83)
    check(d.sm.action==A.NONE and not w.is_reloading,"ready")
    inspect_key()
    advance(1.0)
    check(view.gun.top.visible and view.gun.next.visible and view.gun.magazine.position.length()>.16,"loaded inspection")
    advance(2.58)
    check(view.gun.chamber.visible and view.gun.bolt.position.z>-.09,"brass exposed during check")
    advance(1.4)
    check(w.ammo_in_mag==30 and commits==0 and w.reserve_rounds()==90,"inspection conserves ammo")
    inspect_key()
    advance(.94)
    aim = true
    advance(.35)
    check(d.sm.action==A.NONE and d.sm.ads>.999,"ADS cancels inspection")
    for key in ["WPN_SightRear","WPN_SightFront"]:
        var point: Vector3 = view.weapon.transform*view.weapon.get_node(key).position
        check(Vector2(point.x,point.y).length()<.00001 and point.z<-.01,"sight alignment "+key)
    check(view.gun.magazine.position.is_equal_approx(Gun.SEAT*.001),"interrupted mag reattached")
    fire = true
    advance(.033)
    fire = false
    check(w.ammo_in_mag==29 and view.gun.bolt.position.z>-.112,"confirmed fire moves bolt")
    check(view.gun.handle.position.is_equal_approx(Gun.HANDLE*.001),"non-reciprocating handle")
    advance(.3)
    check(d.sm.request(&"reload"),"tactical reload")
    advance(1.6)
    check(commits==0 and w.ammo_in_mag==29 and d.sm.ads>.99,"retain ADS before seat")
    check(d.sm.request(&"melee"),"cancel before seat")
    advance(1.0)
    check(commits==0 and not w.is_reloading and w.ammo_in_mag==29,"no early grant")
    check(d.sm.request(&"reload"),"aimed tactical retry")
    advance(1.90)
    check(commits==1 and w.ammo_in_mag==30 and w.reserve_rounds()==89 and d.sm.ads>.99,"seat once")
    advance(.8)
    aim = false
    fire = true
    for frame in 360:
        d.tick(1.0/120.0)
        if w.ammo_in_mag == 0:
            break
    fire = false
    advance(.3)
    check(w.ammo_in_mag==0 and view.locked and not view.gun.top.visible,"last round locks carrier")
    inspect_key()
    advance(1.90)
    check(not view.gun.top.visible and not view.gun.next.visible,"empty follower")
    advance(1.0)
    check(view.gun.magazine.global_position.y<view.weapon.global_position.y and not view.gun.chamber.visible,"empty mag lowered")
    advance(2.3)
    check(view.gun.handle.position.z>.065 and not view.gun.chamber.visible,"empty chamber check")
    advance(.9)
    check(w.ammo_in_mag==0 and commits==1 and d.sm.action==A.NONE,"no reload side effects")
    check(d.sm.request(&"reload"),"open bolt reload")
    advance(1.60)
    check(commits==2 and view.locked and w.ammo_in_mag==30,"seated, bolt still locked")
    check(d.sm.request(&"melee"),"cancel after seat")
    advance(1.0)
    check(d.sm.request(&"reload") and d.sm.snapshot().charge_only,"resume release only")
    advance(1.0)
    check(not view.locked and commits==2 and w.reserve_rounds()==59,"no second seat")
    # Sample the entire action set at the simulation tick rate, without any
    # external timer. This also exercises variable-frame-rate phase jumps.
    sweep()
    verify_markers()
    d.set_dead(true)
    check(not view.visible and not w.is_reloading,"leave releases presentation")
    print("M4A1_DONE checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(0 if failed==0 else 1)

func sweep() -> void:
    for clip in [[A.DRAW,M.DRAW_TIME,30],[A.INSPECT,M.CHECK_TIME,1],[A.INSPECT,M.EMPTY_CHECK_TIME,0],
            [A.RELOAD_TAC,M.TAC_TIME,5],[A.RELOAD_EMPTY,M.EMPTY_TIME,0]]:
        for ads in ([0.0,1.0] if clip[0] in [A.RELOAD_TAC,A.RELOAD_EMPTY] else [0.0]):
            view.ammo = clip[2]
            view.locked = view.ammo==0
            view.reset_demo()
            var n := roundi(clip[1]*120.0)
            var prev: Vector3 = view.weapon.position
            for i in n+1:
                view.sync_fps_snapshot({"action":clip[0],"ads":ads,"action_p":float(i)/n},1.0/120)
                var valid: bool = view.weapon.transform.is_finite() and view.gun.magazine.transform.is_finite()
                valid = valid and view.left.arm.transform.is_finite() and view.right.arm.transform.is_finite()
                check(valid and (i==0 or prev.distance_to(view.weapon.position)<.026),"pose continuity")
                prev = view.weapon.position
            check(view.gun.magazine.position.distance_to(Gun.SEAT*.001)<.0001,"final seat")
            check(view.weapon.transform.is_equal_approx(M.pose(M.ADS if ads>0 else M.HIP)),"return to ready")

func verify_markers() -> void:
    for hz in [24,30,60,120,144]:
        for rounds in [0,9]:
            var data := WeaponData.make("m4a1")
            data.reload_time *= .8
            var profile := M.make(data,1.1)
            var machine := Machine.new(profile)
            machine.mag_query = func(): return rounds
            machine.reserve_query = func(): return 30
            check(machine.request(&"reload"),"fast reload accepted")
            var marks := []
            var commit_count := 0
            var seat_time := 0.0
            var elapsed := 0.0
            while machine.action!=A.NONE and elapsed<3.0:
                elapsed += 1.0/hz
                for event in machine.step(1.0/hz,{"on_floor":true,"ads":true}):
                    if event.name==&"marker":
                        marks.append(String(event.data.marker))
                    if event.name==&"reload_commit":
                        seat_time = elapsed
                        commit_count += 1
            var expected := ["mag_release","mag_stow","mag_draw","mag_seat"]
            if rounds==0:
                expected.append("charge_handle")
            check(marks==expected and commit_count==1,"marker order at %d Hz"%hz)
            var seat := M.EMPTY_SEAT if rounds==0 else M.SEAT
            check(absf(seat_time-.8*seat)<1.0/hz+.009,"fast mag seat timing")
            check(machine.ads>.999 and machine.action==A.NONE,"reload retains held ADS")

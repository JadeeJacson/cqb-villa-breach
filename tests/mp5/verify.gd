extends Node3D
## Exercise the shipping Player → WeaponManager → FpsDirector path. Inputs are
## injected at the director boundary, not by assigning poses or simulating ammo.
const Machine = preload("res://scripts/fps/core/fps_state_machine.gd")
const A = Machine.Action
const M = preload("res://scripts/fps/mp5/motion.gd")
const Gun = preload("res://scripts/fps/mp5/model.gd")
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
            print("[MP5] FAIL ",label)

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
    GameState.loadout_guns[0] = "mp5"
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
    check(w.data.id=="mp5" and d.is_managed() and w.fps_managed,"managed primary")
    check(view.failure.is_empty(),"rest-pose interface validated before sampling")
    check(w._muzzle.get_parent().name=="WPN_Muzzle" and w._port.name=="WPN_EjectionPort","effects anchors")
    check(d.sm.action==A.DRAW,"equip")
    check(view.weapon.position.y<-.26,"no ready-pose flash on equip")
    advance(.88)
    check(d.sm.action==A.NONE and w.data.optic==WeaponData.OPTIC_IRON,"ready on irons")
    check(view.left.hand.get_blend_shape_count()==1 and view.left.arm.has_node("Watch"),"M4 glove set")
    check(view.left.hand.position.distance_to(view.weapon.transform*(Gun.ANCHORS.WPN_Support_L*.001))<.0001,"support")
    inspect_key()
    advance(1.9)
    check(view.gun.top.visible and view.gun.next.visible,"rounds shown")
    check(view.gun.magazine.position.distance_to(Gun.SEAT*.001)>.1,"detached check")
    check(view.left.hand.position.distance_to(view.weapon.transform*view.gun.magazine.transform*
        view.gun.magazine.get_node("WPN_MagazineGrip").position)<.0001,"hand follows the loose magazine")
    var before: Vector3 = view.left.hand.position
    aim = true
    advance(1.0/60)
    check(view.left.hand.position.distance_to(before)<.045,"interrupted inspection blends back")
    advance(.36)
    check(w.ammo_in_mag==30 and commits==0 and d.sm.ads>.999,"inspection conserves ammo")
    check(view.gun.magazine.position.is_equal_approx(Gun.SEAT*.001),"rejoined magazine")
    for key in ["WPN_SightRear","WPN_SightFront"]:
        var point: Vector3 = view.weapon.transform*view.weapon.get_node(key).position
        check(Vector2(point.x,point.y).length()<.00001 and point.z<-.01,"sight alignment "+key)
    # Keep the M4 thumb out of the front post, including its lower half.
    var min_clearance := INF
    for v in view.left.hand.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
        var point: Vector3 = view.left.hand.transform*v
        if point.z<-.02 and absf(point.x/point.z)<.009:
            min_clearance = minf(min_clearance,point.y/point.z)
    check(min_clearance>.032,"glove clear of sight picture")
    fire = true
    advance(.033)
    fire = false
    check(w.ammo_in_mag==29 and view.gun.bolt.position.z>-.08,"shot cycles carrier")
    check(view.gun.handle.position.is_equal_approx(Gun.HANDLE*.001),"handle stays parked during burst")
    aim = false
    advance(.38)
    check(d.sm.request(&"reload"),"tactical reload")
    advance(.92)
    check(commits==0 and w.ammo_in_mag==29 and view.gun.magazine.position.y<-.1,"before seat")
    check(d.sm.request(&"melee"),"cancel before seat")
    advance(.85)
    check(commits==0 and not w.is_reloading and w.ammo_in_mag==29,"no early grant")
    check(d.sm.request(&"reload"),"retry tactical")
    advance(1.56)
    check(commits==1 and w.ammo_in_mag==30 and w.reserve_rounds()==89,"seat once")
    check(view.gun.handle.position.is_equal_approx(Gun.HANDLE*.001),"no slap on tactical")
    advance(.6)
    fire = true
    # Release on the final shot. Holding through the next dry tick requests auto reload.
    for frame in 360:
        d.tick(1.0/120)
        if w.ammo_in_mag==0:
            break
    fire = false
    advance(.35)
    check(w.ammo_in_mag==0 and not view.gun.top.visible,"last round hides cartridge")
    check(view.gun.bolt.position.is_equal_approx(Gun.BOLT*.001),"no automatic lock back")
    inspect_key()
    advance(1.89)
    check(not view.gun.top.visible and not view.gun.next.visible,"empty inspection")
    advance(1.52)
    check(view.gun.handle.position.z>-.20,"empty chamber check")
    advance(1.18)
    check(commits==1 and w.ammo_in_mag==0,"inspection never reloads")
    check(d.sm.request(&"reload"),"start empty")
    advance(.51)
    check(view.gun.handle.rotation.z<-.4 and view.gun.handle.position.z>-.19,"hook in notch")
    advance(1.06)
    check(w.ammo_in_mag==0 and view.gun.top.visible,"spare visible before seat")
    advance(.47)
    check(commits==2 and w.ammo_in_mag==30 and view.locked,"seated before slap")
    check(d.sm.request(&"melee"),"cancel after seat")
    advance(.83)
    check(view.gun.handle.rotation.z<-.4 and view.locked,"lock survives cancellation")
    check(d.sm.request(&"reload") and d.sm.snapshot().charge_only,"resume slap only")
    advance(.44)
    check(not view.locked and view.gun.handle.position.is_equal_approx(Gun.HANDLE*.001),"release")
    advance(.45)
    check(commits==2 and w.reserve_rounds()==59,"no double debit")
    fire = true
    advance(2.55,120)
    fire = false
    check(w.ammo_in_mag==0 and d.sm.action==A.RELOAD_EMPTY,"held trigger starts auto reload")
    advance(1.76)
    check(commits==3 and view.locked and view.gun.handle.rotation.z<-.4,"auto reload seats before slap")
    advance(.56)
    check(not view.locked and view.gun.handle.position.is_equal_approx(Gun.HANDLE*.001),"full empty reload releases")
    advance(.52)
    check(commits==3 and w.ammo_in_mag==30 and w.reserve_rounds()==29,"auto reload debits once")
    sweep()
    verify_markers()
    d.set_dead(true)
    check(not view.visible and not w.is_reloading,"leave")
    print("MP5_DONE checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(0 if failed==0 else 1)

func sweep() -> void:
    for clip in [[A.DRAW,M.DRAW_TIME,30],[A.INSPECT,M.CHECK_TIME,1],[A.INSPECT,M.CHECK_TIME,0],
            [A.RELOAD_TAC,M.TAC_TIME,5],[A.RELOAD_EMPTY,M.EMPTY_TIME,0]]:
        view.enter(clip[2])
        var n := roundi(clip[1]*120.0)
        var hand: Vector3 = view.left.hand.position
        var mag: Vector3 = view.gun.magazine.global_position
        for i in n+1:
            view.sync_fps_snapshot({"action":clip[0],"ads":0.0,"action_p":float(i)/n},1.0/120)
            var valid: bool = view.weapon.transform.is_finite() and view.gun.magazine.transform.is_finite()
            valid = valid and view.left.arm.transform.is_finite() and view.right.arm.transform.is_finite()
            check(valid and (i==0 or hand.distance_to(view.left.hand.position)<.055),"hand continuity %s %s"%[clip[0],i])
            check(i==0 or mag.distance_to(view.gun.magazine.global_position)<.055,"mag continuity")
            hand = view.left.hand.position
            mag = view.gun.magazine.global_position
        check(view.gun.magazine.position.distance_to(Gun.SEAT*.001)<.0001,"final seat")
        check(view.weapon.transform.is_equal_approx(M.Track.pose(M.HIP)),"return to ready")

func verify_markers() -> void:
    for hz in [24,30,60,120,144]:
        for rounds in [0,9]:
            var data := WeaponData.make("mp5")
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
                expected.push_front("lock")
                expected.append("charge_handle")
            check(marks==expected and commit_count==1,"marker order at %d Hz"%hz)
            var seat := M.SEAT + (M.EMPTY_OFFSET if rounds==0 else 0.0)
            check(absf(seat_time-.8*seat)<1.0/hz+.009,"fast mag seat timing")
            check(machine.action==A.NONE,"reload completes")

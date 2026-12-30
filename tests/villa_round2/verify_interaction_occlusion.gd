extends Node3D
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[INTERACT-OK] " if v else "[INTERACT-FAIL] ",label)
func _ready() -> void:_run.call_deferred()
func _run() -> void:
    var player:=Player.new();player.position=Vector3(0,0,.2);add_child(player)
    player.set_physics_process(false);player.set_process(false)
    var enemy:=Enemy.new();enemy.position=Vector3(0,0,-1);add_child(enemy)
    enemy.set_physics_process(false);enemy._surrender()
    var door:=Door.create(self,Vector3(-.7,0,-1.8),1.4,0)
    var gm:=GameManager.new();add_child(gm);gm.begin(1);gm.set_process(false)
    player.cam.look_at(Vector3(0,1,-1))
    for frame in 3:await get_tree().physics_frame
    check(player._suspect_aimed()==enemy,"foreground surrendered suspect is physically in F range")
    check(player._door_aimed()==null,"door behind suspect cannot steal F")
    player._on_interact_pressed()
    check(player._cuff_target==enemy,"F chooses foreground suspect")
    # 2026-11-03：原来这行读 player._hold_door —— 该属性已在 20794cb1 的抓门重做里删了，
    # 读不存在的属性会 SCRIPT ERROR 后按 null 短路，于是这条**永远为真**（假绿了两个月）。
    # 现在的抓门状态是 _push_door（+ _door_pushed 记有没有驱动过），改成问真在的那个。
    check(player._push_door==null,"F does not grab the background door")
    if player._cuff_target!=null:
        for frame in 60:
            if player._cuff_target==null:break
            player._tick_cuff(1.0/60)
    check(enemy.state==Enemy.State.ARRESTED and gm.arrests==1,"hold F really arrests and counts once")
    player._on_interact_released()
    enemy.free()
    for frame in 2:await get_tree().physics_frame
    check(player._door_aimed()==door,"unoccluded door still interactable")
    var wall:=StaticBody3D.new();wall.collision_layer=1
    var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(1,2,.1)
    shape.shape=box;wall.add_child(shape);wall.position=Vector3(0,1,-.6);add_child(wall)
    for frame in 2:await get_tree().physics_frame
    check(player._door_aimed()==null,"solid wall blocks background door interaction")
    print("[INTERACT-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)

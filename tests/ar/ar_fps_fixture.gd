extends Node
const Fixtures = preload("res://tests/verify_fps_director.gd")
const Director = preload("res://scripts/fps/fps_director.gd")
const View = preload("res://scripts/fps/ar/fps_ar_view.gd")
func check(ok:bool,text:String)->void:
    assert(ok,text)
func make(v4 := true, iron := false) -> Dictionary:
    var r := {"wm":Fixtures.FakeWm.new(),"player":Fixtures.FakePlayer.new(),"rig":Fixtures.FakeRig.new(),"input":{}}
    add_child(r.wm);add_child(r.player);add_child(r.rig)
    for i in 3:
        var w = Fixtures.FakeWeapon.new()
        w.data.id = "ar_longrail" if i == 0 else "p17"
        w.data.model_kind = "rifle" if i == 0 else "pistol"
        w.data.rpm = 780.0;w.data.reload_time = 2.15
        r.wm.add_child(w);r.wm.weapons.append(w)
    r.weapon = r.wm.weapons[0]
    r.d = Director.new();r.wm.add_child(r.d)
    r.d.input_source = func(key:String)->bool:return bool(r.input.get(key,false))
    var factory := func():
        var v = View.new();v.use_v4=v4;v.optic_id="none" if iron else "sq01_frameless";return v
    check(r.d.setup(r.wm,r.player,r.rig,factory),"setup real view")
    r.d.set_gdq(false);r.d.set_process(false)
    r.wm.director=r.d;r.d.on_weapon_changed();r.view=r.d.view
    return r
func step(r:Dictionary,seconds:float,dt:=1.0/120.0) -> void:
    for i in int(round(seconds/dt)):
        r.d.tick(dt)
        for w in r.wm.weapons:w._fire_cd=maxf(0,w._fire_cd-dt)
func dispose(r:Dictionary) -> void:
    r.wm.free();r.player.free();r.rig.free()

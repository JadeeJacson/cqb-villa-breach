extends Node3D
## Interactive review harness. Real FPS director/view; fixture inventory, no ballistics.
const Fixture = preload("res://tests/ar/ar_fps_fixture.gd")
var helper
var r: Dictionary
var text: Label
func _ready() -> void:
    helper=Fixture.new();add_child(helper);r=helper.make()
    r.rig.vm_cam.current=true;r.rig.vm_cam.cull_mask=1<<9;r.rig.vm_cam.near=0.01
    var env:=WorldEnvironment.new();var e:=Environment.new();e.background_mode=Environment.BG_COLOR;e.background_color=Color(0.13,0.16,0.20);e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;e.ambient_light_energy=0.7;env.environment=e;add_child(env)
    for pos in [Vector3(-0.5,0.6,0.5),Vector3(0.5,0.3,-0.4)]:
        var light:=OmniLight3D.new();light.position=pos;light.light_energy=2.3;light.omni_range=3;light.layers=1<<9;light.light_cull_mask=1<<9;add_child(light)
    var canvas:=CanvasLayer.new();add_child(canvas);text=Label.new();text.position=Vector2(24,20);text.add_theme_font_size_override("font_size",18);canvas.add_child(text)
func _process(delta:float)->void:
    if r.is_empty():return
    r.input.fire=Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
    r.input.aim=Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
    r.player._sprinting=Input.is_key_pressed(KEY_SHIFT)
    r.player.velocity=Vector3(0,0,-4) if r.player._sprinting else Vector3.ZERO
    helper.step(r,delta,delta)
    text.text="AR / FPS REVIEW — fixture ammo: %d\nLMB fire | RMB ADS | R reload | E empty | Shift sprint\nO optic | 1 AR | 2 holster | F9 feel toggle\nNot a mission / ballistic acceptance build"%r.weapon.ammo_in_mag
func _unhandled_key_input(event:InputEvent)->void:
    if not event is InputEventKey or not event.pressed or event.echo:return
    match event.keycode:
        KEY_O:
            var ids:=["none","sq01_frameless","sq02_thinframe"]
            r.view.select_optic(ids[(ids.find(r.view.optic_id)+1)%ids.size()])
        KEY_R:
            r.d.sm.request(&"reload")
        KEY_E:
            r.weapon.ammo_in_mag=0
            r.weapon.mags=[30,30,30]
            r.d.sm.request(&"reload")
        KEY_2:r.d.try_switch(1)
        KEY_1:r.wm._commit_switch(0)
        KEY_F9:r.d.set_gdq(not r.d.gdq_on)

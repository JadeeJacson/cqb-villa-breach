extends Node3D
var checks:=0
var failures:=0
func check(v: bool,label: String) -> void:
    checks+=1
    if not v:failures+=1
    print("[FLASH-OK] " if v else "[FLASH-FAIL] ",label)
func _ready() -> void:
    var hud:=HUD.new();add_child(hud);hud.set_process(false)
    var fx:=PostFX.new();fx.hud=hud;add_child(fx);fx.set_process(false)
    check(hud.flash_amount()==0.0,"new mission does not start flash-blinded")
    fx._process(0)
    check(float(fx._mat.get_shader_parameter("blind"))==0.0,"first actual post-process uniform has no fake overexposure")
    hud.set_flash(.72);fx._process(0)
    check(is_equal_approx(float(fx._mat.get_shader_parameter("blind")),.72),"real flash effect still propagates")
    hud.set_flash(0);fx._process(0)
    check(float(fx._mat.get_shader_parameter("blind"))==0.0,"cleared flash restores normal render")
    print("[FLASH-DONE] checks=%d failures=%d"%[checks,failures])
    AudioManager.request_quit(0 if failures==0 else 1)

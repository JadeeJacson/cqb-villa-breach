extends SceneTree

## A scene-time hitch must skip expired frames, not keep paying them back. These
## assertions use the production visual screen, standby LED and OmniLight3D.
const Screen=preload("res://scripts/props/prop_screen.gd")
var checks:=0
var failed:=0

func _ok(ok:bool, label:String)->void:
	checks+=1
	if not ok:
		failed+=1
		print("TV_FAIL ",label)

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var tv:Node3D=Screen.tv_flat({"channel":"news"})
	root.add_child(tv)
	var fx=Screen.tv_fx(tv)
	var first:Material=fx.screen_mi.material_override
	var count:int=fx.frames
	_ok(count>=4 and is_equal_approx(fx.fps,6.0), "factory supplies expected animation rate and frames")
	var frames:Array=[]
	for i in count:
		frames.append(fx.screen_mi.material_override)
		fx._process(1.0/fx.fps+.000000001)
	_ok(frames[1]!=first and frames[3]!=first and frames[1]!=frames[3], "real registered news frame materials are distinct")
	_ok(fx.screen_mi.material_override==first,"one complete normal-rate loop returns to first frame")
	fx._process(.586)
	_ok(fx.screen_mi.material_override==frames[3],"586 ms hitch advances three frames with correct remainder")
	fx._process(.020)
	_ok(fx.screen_mi.material_override==frames[3],"next frame does not replay stale post-hitch frames")
	fx._process(.067)
	_ok(fx.screen_mi.material_override==frames[4],"remaining fraction is preserved until next frame")
	fx._process(60.0)
	_ok(fx.screen_mi.material_override==frames[4],"whole-minute stall wraps exactly; no iterative catch-up")
	fx._process(2.5)
	_ok(fx.screen_mi.material_override==frames[1],"15 expired frames advance modulo six")
	_ok(fx.light.light_energy>0.0 and not fx.standby.visible,"online screen still lights the scene")
	fx.set_channel("off")
	_ok(fx.standby.visible and is_zero_approx(fx.light.light_energy),"off immediately darkens light and leaves standby LED")
	_ok(not fx.is_processing(),"no idle engine callbacks in standby")
	_ok(fx._mats.size()==1 and fx._lum.size()==1,"standby prepares just the single static panel it displays")
	var standby_mat:Material=fx.screen_mi.material_override
	fx._process(10.0) # Deliberate synthetic tick; even external/manual clocks cannot wake a standby screen.
	_ok(fx.screen_mi.material_override==standby_mat and is_zero_approx(fx.light.light_energy),"manual standby tick remains dark")
	fx.set_channel("news")
	_ok(fx.is_processing() and not fx.standby.visible and fx.light.light_energy>0.0, "changing channel wakes active playback immediately")
	fx._process(.5)
	_ok(fx.screen_mi.material_override in frames,"re-enabled TV uses existing shared news material")
	var other:Node3D=Screen.tv_wall({"channel":"off"})
	root.add_child(other)
	var other_fx=Screen.tv_fx(other)
	_ok(not other_fx.is_processing() and other_fx.standby.visible and is_zero_approx(other_fx.light.light_energy),"factory-created off wall TV also sleeps from first ready")
	other_fx.fps=0.5
	other_fx._seed=1 # Select a nonzero static preview frame deterministically.
	other_fx.set_channel("news")
	_ok(other_fx.screen_mi.material_override==frames[1],"channel transition begins with its static preview")
	other_fx._process(.23)
	_ok(other_fx.screen_mi.material_override==frames[0],"short channel transition ends without waiting two seconds for a slow frame")
	_ok(fx.is_processing() and not fx.standby.visible,"another television keeps its own playback")
	tv.free();other.free()
	print("[TV-TIMELINE] checks=%d failed=%d" % [checks,failed])
	quit(1 if failed else 0)

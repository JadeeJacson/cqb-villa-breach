extends SceneTree
## 整库 parse 快检（十几秒）：把素材库每个脚本 load 一遍 + 实验场脚本，
## 有语法错会在这里先暴露，不用等 4 分钟的回归。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_props_load.gd
func _initialize() -> void:
	for f in ["props_tex", "props_mat", "props_geo", "prop_lamp_fx", "prop_light", "prop_tv_fx",
			"prop_screen", "prop_clock_fx", "prop_clutter", "prop_wall", "prop_plant_fx",
			"prop_plant", "prop_glass_fx", "prop_glass", "prop_furniture", "prop_mall",
			"prop_hotel", "props_lib"]:
		var s = load("res://scripts/props/" + f + ".gd")
		if s == null:
			print("FAILLOAD ", f)
	var lab = load("res://scripts/lab/prop_lab.gd")
	print("LAB -> ", "OK" if lab != null else "FAIL")
	quit(0)

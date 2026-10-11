extends SceneTree
## 电视各通道的平均画面亮度（一次性快检）：屏幕光要"跟着画面走"，
## 但先要量清楚六个通道各自有多亮，才知道判据该挑哪一对。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_tv_luma.gd

const M = preload("res://scripts/props/props_mat.gd")

var Tv = preload("res://scripts/props/prop_tv_fx.gd")


func _initialize() -> void:
	var chans := ["off", "slate", "static", "news", "cartoon", "ad"]
	var means := {}
	for ch in chans:
		var vals: Array = []
		for i in 6:
			var m: StandardMaterial3D = M.surface("screen", {"channel": ch, "phase": i, "size": 128})
			vals.append(Tv._avg_luma(m))
		var mn := 0.0
		for v in vals:
			mn += float(v)
		mn /= float(vals.size())
		means[ch] = mn
		var lo := float(vals[0])
		var hi := float(vals[0])
		for v in vals:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		print("%-8s 均值=%.3f 帧间 %.3f~%.3f" % [ch, mn, lo, hi])
	print("--- 两两差值（绝对）---")
	var best := ""
	var best_d := 0.0
	for i in chans.size():
		for j in range(i + 1, chans.size()):
			var d: float = absf(float(means[chans[i]]) - float(means[chans[j]]))
			if chans[i] == "off" or chans[j] == "off":
				continue
			if d > best_d:
				best_d = d
				best = "%s vs %s" % [chans[i], chans[j]]
			if d > 0.015:
				print("  %-8s vs %-8s %.3f" % [chans[i], chans[j], d])
	print("最大非关机差值 -> ", best, " ", "%.3f" % best_d)
	quit(0)

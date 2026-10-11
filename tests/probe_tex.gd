extends SceneTree
## 贴图工厂快检（一次性，十几秒）：每张图跑一遍、报耗时与噪声统计，确认没有运行期报错。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_tex.gd

const Tex = preload("res://scripts/props/props_tex.gd")

var _t0 := 0


func _initialize() -> void:
	_t0 = Time.get_ticks_msec()
	# --wipe 先清磁盘缓存（量冷启动），不带参数就是热缓存
	if OS.get_cmdline_user_args().has("--wipe"):
		Tex.wipe_disk_cache()
		print("已清空磁盘缓存")
	# 噪声先自证不是常数（分布不对的话所有贴图都会变成一块死色）
	var lo := 1e9
	var hi := -1e9
	var sum := 0.0
	var n := 0
	for i in 400:
		for j in 400:
			var v: float = Tex.vnoise(float(i) / 400.0, float(j) / 400.0, 8, 7)
			lo = minf(lo, v)
			hi = maxf(hi, v)
			sum += v
			n += 1
	print("vnoise  min=%.3f max=%.3f mean=%.3f  -> %s" % [lo, hi, sum / n,
		"OK" if lo < 0.12 and hi > 0.88 else "分布不对"])
	var f_lo := 1e9
	var f_hi := -1e9
	var f_sum := 0.0
	for i in 300:
		var v2: float = Tex.fbm(float(i) / 300.0, 0.37, 6, 4, 3)
		f_lo = minf(f_lo, v2)
		f_hi = maxf(f_hi, v2)
		f_sum += v2
	print("fbm     min=%.3f max=%.3f mean=%.3f  -> %s" % [f_lo, f_hi, f_sum / 300.0,
		"OK" if f_lo >= 0.0 and f_hi <= 1.0 else "溢出 0..1"])
	# 平铺接缝：x=0 与 x=1 的噪声必须相等
	var e := absf(Tex.vnoise(0.0, 0.31, 8, 5) - Tex.vnoise(1.0, 0.31, 8, 5))
	print("平铺接缝  |v(0)-v(1)| = %.6f -> %s" % [e, "OK" if e < 0.0001 else "有缝"])

	print("色温：", "2700K=%s 3000K=%s 4100K=%s 5600K=%s" % [
		Tex.kelvin_to_rgb(2700.0), Tex.kelvin_to_rgb(3000.0),
		Tex.kelvin_to_rgb(4100.0), Tex.kelvin_to_rgb(5600.0)])

	_gen_all()
	quit(0)


func _gen_all() -> void:
	var wood_tone := Color(0.48, 0.34, 0.22)
	_time("wood 地板", func(): return Tex.wood(wood_tone, 11, 4, Tex.S_STD))
	_time("veneer 细木", func(): return Tex.veneer(wood_tone, 12, Tex.S_PETITE))
	_time("crate 木箱", func(): return Tex.crate(wood_tone, 13, Tex.S_PETITE))
	_time("fabric 布", func(): return Tex.fabric(Color(0.2, 0.28, 0.24), 21, 24, Tex.S_PETITE))
	_time("leather 皮", func(): return Tex.leather(Color(0.3, 0.18, 0.12), 22, Tex.S_PETITE))
	_time("carpet 地毯", func(): return Tex.carpet(Color(0.36, 0.27, 0.22), 23, Tex.S_PETITE))
	_time("rug 图案毯", func(): return Tex.rug(Color(0.36, 0.2, 0.18), Color(0.72, 0.58, 0.3), 24, Tex.S_PETITE))
	_time("plaster 灰泥", func(): return Tex.plaster(Color(0.62, 0.6, 0.55), 31, Tex.S_PETITE))
	_time("wall_paint 乳胶漆", func(): return Tex.wall_paint(Color(0.7, 0.68, 0.62), 32, Tex.S_PETITE))
	_time("tile 瓷砖", func(): return Tex.tile(Color(0.78, 0.8, 0.8), Color(0.5, 0.5, 0.48), 33, 6, Tex.S_PETITE))
	_time("marble 大理石", func(): return Tex.marble(Color(0.82, 0.82, 0.8), Color(0.4, 0.42, 0.45), 34, Tex.S_PETITE))
	_time("concrete 水泥", func(): return Tex.concrete(Color(0.42, 0.42, 0.43), 35, Tex.S_PETITE))
	_time("brushed 拉丝金属", func(): return Tex.brushed_metal(Color(0.62, 0.63, 0.66), 36, Tex.S_PETITE))
	_time("rusty 锈金属", func(): return Tex.rusty_metal(Color(0.4, 0.42, 0.45), Color(0.36, 0.2, 0.1), 37, Tex.S_PETITE))
	_time("ceramic 陶瓷", func(): return Tex.ceramic(Color(0.86, 0.87, 0.88), 38))
	_time("paper 纸", func(): return Tex.paper(Color(0.86, 0.84, 0.78), 39))
	_time("soil 土", func(): return Tex.soil(41, Tex.S_PETITE))
	for k in ["broad", "monstera", "blade", "pine", "dead"]:
		_time("leaf " + k, func(): return Tex.leaf(k, Color(0.12, 0.34, 0.14), 42, Tex.S_PETITE))
	for s in ["landscape", "portrait", "abstract", "still", "photo"]:
		_time("artwork " + s, func(): return Tex.artwork(s, 51, Tex.S_PETITE))
	for kind in ["off", "slate", "static", "ad", "cartoon", "news"]:
		_time("tv " + kind, func(): return Tex.tv_frame(kind, 3, Tex.S_PETITE))
	_time("crack 裂纹", func(): return Tex.crack_pattern(61))

	# 缓存：同 key 二次调用应返回同一个对象，且不重新生成
	var a: Dictionary = Tex.plaster(Color(0.62, 0.6, 0.55), 31, Tex.S_PETITE)
	var b: Dictionary = Tex.plaster(Color(0.62, 0.6, 0.55), 31, Tex.S_PETITE)
	print("缓存命中 -> ", a == b, " 贴图条目=", Tex.cached_count())
	var leaf_a: Texture2D = Tex.leaf("monstera", Color(0.12, 0.34, 0.14), 42, Tex.S_PETITE)["albedo"]
	print("alpha 通道有内容(叶形剪影) -> ", _alpha_coverage(leaf_a))
	var st := Tex.cache_stats()
	print("总耗时 %d ms ｜ 内存 %d ｜ 磁盘命中 %d ｜ 落盘 %d ｜ 目录 %s" % [
		Time.get_ticks_msec() - _t0, st["mem"], st["disk_hits"], st["disk_saves"], st["dir"]])


func _time(label: String, f: Callable) -> void:
	var t := Time.get_ticks_msec()
	var res = f.call()
	var dt := Time.get_ticks_msec() - t
	if res == null:
		print("[FAIL] %-20s 返回 null (%dms)" % [label, dt])
		return
	var t2: Texture2D = res.get("albedo", res.get("alpha", null))
	var ok := t2 != null
	var extra := ""
	if t2 != null:
		var im := t2.get_image()
		extra = " %dx%d" % [im.get_width(), im.get_height()]
	print("%s %-20s %4dms%s" % ["OK  " if ok else "[FAIL]", label, dt, extra])


func _alpha_coverage(t: Texture2D) -> String:
	var im := t.get_image()
	var n := 0
	var tot := im.get_width() * im.get_height()
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x, y).a > 0.5:
				n += 1
	return "%d/%d (%.1f%%)" % [n, tot, float(n) / float(tot) * 100.0]

extends SceneTree
## 第二批表面快检（一次性）：新表面能不能出图、号牌点阵是不是真的画出了字。
## 跑法：../engines/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/probe_tex2.gd

const Tex = preload("res://scripts/props/props_tex.gd")
const M = preload("res://scripts/props/props_mat.gd")

var _fails := 0


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	_gen("checker_tile 商场地砖", func(): return Tex.checker_tile(
		Color(0.72, 0.72, 0.70), Color(0.24, 0.25, 0.27), Color(0.42, 0.42, 0.40), 6, 41, 128))
	_gen("parquet 拼花", func(): return Tex.parquet(Color(0.40, 0.27, 0.17), 42, 128, 6))
	_gen("brick 砖墙", func(): return Tex.brick(Color(0.42, 0.24, 0.19), Color(0.62, 0.60, 0.55), 43, 8, 128))
	_gen("flagstone 铺路石", func(): return Tex.flagstone(Color(0.52, 0.51, 0.48),
		Color(0.44, 0.43, 0.40), Color(0.30, 0.29, 0.26), 5, 44, 128))
	_gen("concrete_panel 预制板", func(): return Tex.concrete_panel(Color(0.52, 0.52, 0.50), 45, 3, 128))
	_gen("roof_tile 中式瓦", func(): return Tex.roof_tile(Color(0.26, 0.28, 0.31), 46, 9, 128))
	_gen("pattern_carpet 花纹毯", func(): return Tex.pattern_carpet(Color(0.30, 0.14, 0.13),
		Color(0.62, 0.50, 0.30), 47, 128))
	_gen("plate 号牌", func(): return Tex.plate("312", Color(0.14, 0.24, 0.44),
		Color(0.92, 0.92, 0.90), 128))
	print("--- 材质入口 ---")
	for k in ["checker", "parquet", "brick", "flagstone", "conpanel", "roof_tile",
			"pattern_carpet", "plate", "globe"]:
		var m: Material = M.surface(k, {"size": 64, "text": "A-12"})
		if m == null:
			_fails += 1
			print("[FAIL] surface ", k)
		else:
			print("OK   surface ", k, " albedo=", m.albedo_texture != null)
	# 号牌要真画出字。判据不用"前景占比应在 X~Y"（第一版那么写，把 5×7 点阵的笔画密度
	# 估错了，"312" 实测 0.343 直接假红）—— 改成三条自校准的相对判据：
	# 空白牌几乎无墨、笔画少的字比笔画多的字淡、同宽三字明显重于空白。
	var ink_blank := _ink("   ")
	var ink_111 := _ink("111")
	var ink_888 := _ink("888")
	var ink_312 := _ink("312")
	print("墨量 空白=%.3f 111=%.3f 888=%.3f 312=%.3f" % [ink_blank, ink_111, ink_888, ink_312])
	var ok_blank := ink_blank < 0.02
	var ok_order := ink_111 < ink_888
	var ok_ink := ink_312 > 0.20 and ink_312 < 0.50
	if not (ok_blank and ok_order and ok_ink):
		_fails += 1
	print("%s 空白牌无墨 / 111 比 888 淡 / 312 有字（%.3f∈0.20~0.50）" % [
		"OK  " if (ok_blank and ok_order and ok_ink) else "[FAIL]", ink_312])


	# ---- 世界地图（地球仪/挂图用）：三个"像不像地图"的硬判据 ----
	_gen("globe_map 世界地图", func(): return Tex.globe_map(
		Color(0.13, 0.26, 0.40), Color(0.40, 0.42, 0.26), 51, 256))
	var gim: Image = (Tex.globe_map(Color(0.13, 0.26, 0.40), Color(0.40, 0.42, 0.26), 51, 256)
		["albedo"] as Texture2D).get_image()
	var land := 0
	var grid := 0
	for y in gim.get_height():
		for x in gim.get_width():
			var px := gim.get_pixel(x, y)
			# 海是蓝底的（b>r），陆地/沙色是 r>=b；网格线叠在海上也还留着蓝底，不会被误判成陆
			if px.r > px.b + 0.02:
				land += 1
			if px.r > 0.70 and px.g > 0.66 and px.b > 0.55:
				grid += 1
	var lr := float(land) / float(gim.get_width() * gim.get_height())
	var gr := float(grid) / float(gim.get_width() * gim.get_height())
	var seam := absf(Tex.fbm(0.0, 0.4, 4, 5, 51) - Tex.fbm(1.0, 0.4, 4, 5, 51)) \
		+ absf(Tex.fbm(0.0, 0.72, 32, 3, 142) - Tex.fbm(1.0, 0.72, 32, 3, 142))
	var ok_land := lr > 0.14 and lr < 0.56
	# 12 竖 6 横、线宽约 1.5px：网格占比应在 2%~14%（0 就是"根本没画网格"，太大就是糊成一片白）
	var ok_grid := gr > 0.02 and gr < 0.14
	var ok_seam := seam < 0.002
	var same := _sig(Tex.globe_map(Color(0.13, 0.26, 0.40), Color(0.40, 0.42, 0.26), 51, 256)["albedo"]) \
		== _sig(Tex.globe_map(Color(0.13, 0.26, 0.40), Color(0.40, 0.42, 0.26), 51, 256)["albedo"])
	if not (ok_land and ok_grid and ok_seam and same):
		_fails += 1
	var all_ok := ok_land and ok_grid and ok_seam and same
	# 括号是必需的：`"a" + "b" % [x]` 里 % 比 + 先结合，格式参数只会喂给后半段，
	# 前半段的 %.2f 就直接报"参数不够"。
	var msg := ("%s 地图：陆地 %.2f（要 0.14~0.56，真实地球 0.29）｜网格 %.3f（要 0.02~0.14）｜"
		+ "接缝 %.5f（要 <0.002）｜同种子一致 %s") % [
		"OK  " if all_ok else "[FAIL]", lr, gr, seam, same]
	print(msg)

	# 点阵的**左右**方向：截图里发现 plate 的字是反的（"NEWS 24" 读成 "4Z SWEN"）。
	# 判据要能一票定方向：把同一个字放到最左与最右，比墨的重心 —— 与字形密度无关。
	var cx_left := _ink_centroid("1   ")
	var cx_right := _ink_centroid("   1")
	var ok_dir := cx_left < cx_right - 0.2
	if not ok_dir:
		_fails += 1
	print("%s 点阵左右方向：'1' 放最左重心 %.3f / 放最右重心 %.3f（前者要明显偏左）" % [
		"OK  " if ok_dir else "[FAIL]", cx_left, cx_right])

	# 点阵的**上下**方向：'T' 的墨在上半、'L' 的墨在下半，重心 y 必须分得开。
	# （这一条才是抓出 (1.0 - ly) 那个翻转的判据 —— 左右重心与墨量都对，字照样是倒的。）
	var cy_t := _ink_centroid_y("T")
	var cy_l := _ink_centroid_y("L")
	var ok_v := cy_t < cy_l - 0.1
	if not ok_v:
		_fails += 1
	print("%s 点阵上下方向：'T' 墨重心 y=%.3f / 'L' y=%.3f（T 要在上面）" % [
		"OK  " if ok_v else "[FAIL]", cy_t, cy_l])

	# 同一串字两次必须一模一样（点阵不靠随机）
	var a := _sig(Tex.plate("A-12", Color(0.1, 0.1, 0.1), Color(1, 1, 1), 64)["albedo"])
	var b := _sig(Tex.plate("A-12", Color(0.1, 0.1, 0.1), Color(1, 1, 1), 64)["albedo"])
	print("同一串字两次一致 -> ", a == b)
	# 不同字必须不同图（否则点阵根本没生效）
	var c := _sig(Tex.plate("B-13", Color(0.1, 0.1, 0.1), Color(1, 1, 1), 64)["albedo"])
	print("不同字图不同 -> ", a != c)
	print("耗时 ", Time.get_ticks_msec() - t0, "ms 失败=", _fails)
	quit(_fails)


func _gen(label: String, f: Callable) -> void:
	var t := Time.get_ticks_msec()
	var res = f.call()
	var dt := Time.get_ticks_msec() - t
	var alb: Texture2D = null
	if res is Dictionary:
		alb = res.get("albedo", null)
	if alb == null:
		_fails += 1
		print("[FAIL] ", label, " 没出图")
		return
	var im := alb.get_image()
	var n := 0
	for y in im.get_height():
		for x in im.get_width():
			var px := im.get_pixel(x, y)
			if px.r > 0.02 or px.g > 0.02 or px.b > 0.02:
				n += 1
	var frac := float(n) / float(im.get_width() * im.get_height())
	if frac < 0.5:
		_fails += 1
	print("%s %-22s %4dms 尺寸=%d 有内容像素占比=%.2f" % [
		"OK  " if frac >= 0.5 else "[FAIL]", label, dt, im.get_width(), frac])


## 白字黑底号牌的前景占比
func _ink(text: String) -> float:
	var im: Image = (Tex.plate(text, Color(0.06, 0.06, 0.06), Color(1, 1, 1), 128)["albedo"]
		as Texture2D).get_image()
	var n := 0
	for y in im.get_height():
		for x in im.get_width():
			var px := im.get_pixel(x, y)
			if px.r > 0.6:
				n += 1
	return float(n) / float(im.get_width() * im.get_height())


## 白字黑底号牌上"墨"的重心 x（0..1）。用来判左右方向，不判密度。
func _ink_centroid(text: String) -> float:
	var im: Image = (Tex.plate(text, Color(0.02, 0.02, 0.02), Color(1, 1, 1), 128)
		["albedo"] as Texture2D).get_image()
	var sx := 0.0
	var n := 0
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x, y).r > 0.6:
				sx += float(x) / float(im.get_width())
				n += 1
	return sx / maxf(float(n), 1.0)


## 白字黑底号牌上"墨"的重心 y（0..1，0 = 贴图第 0 行 = 竖 quad 的顶部）
func _ink_centroid_y(text: String) -> float:
	var im: Image = (Tex.plate(text, Color(0.02, 0.02, 0.02), Color(1, 1, 1), 128)
		["albedo"] as Texture2D).get_image()
	var sy := 0.0
	var n := 0
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x, y).r > 0.6:
				sy += float(y) / float(im.get_height())
				n += 1
	return sy / maxf(float(n), 1.0)


func _sig(t: Texture2D) -> int:
	var im := t.get_image()
	var h := 0
	for y in range(0, im.get_height(), 3):
		for x in range(0, im.get_width(), 3):
			var px := im.get_pixel(x, y)
			h = h * 31 + int(px.r * 255.0) * 7 + int(px.g * 255.0) * 3 + int(px.b * 255.0)
	return h

class_name CollapseDustFx
extends Node3D

## 表现层 · 尘土（第十七轮新增；collapse 家族里唯一的表现层
## 模块）。单向依赖：只消费 tower5 在既有事件出口递来的事
## 实（碎片转换体积、大件触地冲击、爆点、坐塌沉降速率），
## 不读结构账、不回写任何物理状态；粒子无碰撞、不进物理
## 步，成本只有发射脚本与 GPU 绘制。
##
## 通道口径：
## - 转换尘：逐片转换按 2.5m 空间格 + 颜色聚合、每物理 tick
##   统一冲刷成少量爆发（避免逐片发射的调用风暴）；
## - 冲击尘：大件触地即时爆发，量 ∝ √(质量t × 速度)；
## - 爆点尘：即时爆发，量 ∝ 强度；
## - 沉降尘（坐塌）：按沉降体积速率在基座周界持续涌尘。
## 池化：每实例 N 个 GPUParticles3D 发射器轮转复用；全局存
## 活粒子数以静态账估算（爆发量在寿命终点整批注销），实例
## 与全局双上限——超限时先按剩余预算缩量、预算耗尽则丢弃，
## 缩量/丢弃计数入 stats（降级策略如实记账，不静默）。
## 随机数用本模块私有 RNG（固定种子），不消费场景的物理
## RNG，物理账逐值不受本模块开关影响。

static var _s_alive := 0

var _cfg: Dictionary = {}
var _on := false
var _pool: Array = []            # [{node, pm}]
var _pool_i := 0
var _rng := RandomNumberGenerator.new()
var _now := 0.0
var _records: Array = []         # [{die, amount}]
var _alive := 0
var _conv_acc: Dictionary = {}   # cell_key -> {vol, pos_sum, col_sum, n}
var _settle_acc := 0.0           # 待冲刷的沉降体积（m^3）
var _settle_center := Vector3.ZERO
var _settle_radius := 3.0
var _stats := {"bursts": 0, "emitted": 0, "dropped": 0, "scaled": 0,
	"peak_alive": 0, "conv_cells": 0, "settle_bursts": 0,
	"impact_bursts": 0, "blast_bursts": 0}

func setup(cfg: Dictionary) -> void:
	_cfg = cfg
	_on = bool(cfg.get("enabled", false))
	_rng.seed = 90210
	if not _on:
		return
	var tex := _make_soft_texture()
	var ramp := _make_alpha_ramp()
	var scale_curve := _make_scale_curve()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.albedo_texture = tex
	quad.material = qm
	var n := int(cfg.get("pool_emitters", 20))
	for i in n:
		var p := GPUParticles3D.new()
		p.amount = 8
		p.lifetime = 3.0
		p.one_shot = true
		p.explosiveness = 0.88
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-70, -15, -70),
			Vector3(140, 100, 140))
		var pm := ParticleProcessMaterial.new()
		pm.particle_flag_disable_z = false
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 1.0
		pm.direction = Vector3(0, 1, 0)
		pm.color_ramp = ramp
		pm.scale_curve = scale_curve
		p.process_material = pm
		p.draw_pass_1 = quad
		add_child(p)
		_pool.append({"node": p, "pm": pm})
	print("DUST17 setup emitters=", n,
		" global_cap=", int(cfg.get("global_cap", 6000)),
		" per_instance_cap=", int(cfg.get("per_instance_cap", 2500)))

func _make_soft_texture() -> Texture2D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz, sz) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(x, y).distance_to(c) / (sz * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a * 0.85))
	return ImageTexture.create_from_image(img)

func _make_alpha_ramp() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.12, Color(1, 1, 1, 0.8))
	g.add_point(0.55, Color(1, 1, 1, 0.45))
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 128
	return t

func _make_scale_curve() -> Texture2D:
	var c := Curve.new()
	c.clear_points()
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(0.3, 1.0))
	c.add_point(Vector2(1.0, 2.1))
	var t := CurveTexture.new()
	t.curve = c
	t.width = 128
	return t

# ---------- 事件入口（tower5 在既有事件出口调用） ----------

## 碎片转换（压碎/撕裂/连带/坐塌堆积/研磨）：只记账聚合，
## 本 tick 冲刷时按格统一爆发。pos 为塔根局部系（与本节点
## 同系：本节点挂在塔根下、变换恒等）。
func note_conversion(pos: Vector3, volume_m3: float, color: Color) -> void:
	if not _on or volume_m3 <= 0.0:
		return
	var cell_m := float(_cfg.get("cell_m", 2.5))
	var key := "%d,%d,%d,%d" % [floori(pos.x / cell_m),
		floori(pos.y / cell_m), floori(pos.z / cell_m),
		int(color.r * 5.0) * 25 + int(color.g * 5.0) * 5
			+ int(color.b * 5.0)]
	var e: Dictionary = _conv_acc.get(key, {"vol": 0.0,
		"pos": Vector3.ZERO, "col": Vector3.ZERO, "n": 0})
	e["vol"] = float(e["vol"]) + volume_m3
	e["pos"] = (e["pos"] as Vector3) + pos
	e["col"] = (e["col"] as Vector3) \
		+ Vector3(color.r, color.g, color.b) * volume_m3
	e["n"] = int(e["n"]) + 1
	_conv_acc[key] = e

## 大件/连通体触地冲击：即时爆发。
func emit_impact(pos: Vector3, mass_kg: float, speed: float) -> void:
	if not _on:
		return
	var want := int(round(float(_cfg.get("impact_k", 6.0)) \
		* sqrt(maxf(mass_kg / 1000.0, 0.0) * maxf(speed, 0.0))))
	want = clampi(want, int(_cfg.get("impact_min", 10)),
		int(_cfg.get("impact_cap", 260)))
	var life := _rng.randf_range(3.0, 6.0)
	var vf := clampf(speed / 8.0, 0.6, 1.6)
	_burst(pos, want, Color(0.79, 0.76, 0.71), life,
		1.2 * vf, 3.4 * vf, 80.0, 1.0, 0.7, 1.8, "impact")

## 爆点尘爆：即时爆发，strength 为相对强度（1.0 = 单塔基线）。
func emit_blast(pos: Vector3, strength: float) -> void:
	if not _on:
		return
	var want := clampi(int(round(float(_cfg.get("blast_base", 150.0))
		* strength)), 40, 420)
	var life := _rng.randf_range(2.0, 3.5)
	_burst(pos, want, Color(0.80, 0.75, 0.66), life,
		2.5, 6.0, 65.0, 1.6, 0.6, 1.5, "blast")

## 坐塌沉降：按本 tick 沉降体积（基座面积 × 沉降距离）记
## 账，冲刷时折算成基座周界的持续涌尘。
func note_settle(center: Vector3, radius: float, volume_m3: float) -> void:
	if not _on or volume_m3 <= 0.0:
		return
	_settle_acc += volume_m3
	_settle_center = center
	_settle_radius = radius

# ---------- 冲刷与发射 ----------

func _physics_process(delta: float) -> void:
	if not _on:
		return
	_now += delta
	# 存活账注销（整批寿命终点口径）
	while not _records.is_empty() \
			and float((_records[0] as Dictionary)["die"]) <= _now:
		var r: Dictionary = _records.pop_front()
		_alive -= int(r["amount"])
		_s_alive -= int(r["amount"])
	_alive = maxi(_alive, 0)
	_s_alive = maxi(_s_alive, 0)
	_flush_conversions()
	_flush_settle()
	_stats["peak_alive"] = maxi(int(_stats["peak_alive"]), _alive)

func _flush_conversions() -> void:
	if _conv_acc.is_empty():
		return
	var per_m3 := float(_cfg.get("conversion_per_m3", 26.0))
	var cap := int(_cfg.get("burst_cap", 220))
	var min_n := int(_cfg.get("conversion_min", 3))
	var keys := _conv_acc.keys()
	keys.sort()
	for k in keys:
		var e: Dictionary = _conv_acc[k]
		var vol := float(e["vol"])
		var want := clampi(int(round(vol * per_m3)), 0, cap)
		if want < min_n:
			continue
		var n := maxi(int(e["n"]), 1)
		var pos := (e["pos"] as Vector3) / float(n)
		var cs := (e["col"] as Vector3) / maxf(vol, 0.001)
		var col := Color(cs.x, cs.y, cs.z)
		var life := _rng.randf_range(
			float(_cfg.get("lifetime_min", 2.0)),
			float(_cfg.get("lifetime_max", 6.0)))
		_burst(pos, want, col, life, 0.8, 2.4, 55.0, 1.2,
			0.5, 1.3, "conv")
		_stats["conv_cells"] = int(_stats["conv_cells"]) + 1
	_conv_acc.clear()

func _flush_settle() -> void:
	if _settle_acc <= 0.0:
		return
	var per_m3 := float(_cfg.get("conversion_per_m3", 26.0))
	var want := int(round(_settle_acc * per_m3
		* float(_cfg.get("settle_factor", 0.7))))
	_settle_acc = 0.0
	if want < 6:
		return
	want = mini(want, int(_cfg.get("burst_cap", 220)))
	var ang := _rng.randf_range(0.0, TAU)
	var pos := _settle_center + Vector3(cos(ang) * _settle_radius,
		0.6, sin(ang) * _settle_radius)
	var life := _rng.randf_range(3.0, 6.0)
	_burst(pos, want, Color(0.79, 0.76, 0.71), life,
		0.4, 1.1, 85.0, 0.8, 0.8, 2.0, "settle")

## 统一发射口：双上限（全局/实例）先缩量后丢弃，计数入账。
func _burst(pos: Vector3, want: int, color: Color, life: float,
		vmin: float, vmax: float, spread: float, emit_r: float,
		smin: float, smax: float, kind: String) -> void:
	if want <= 0 or _pool.is_empty():
		return
	var gcap := int(_cfg.get("global_cap", 6000))
	var icap := int(_cfg.get("per_instance_cap", 2500))
	var allowed := mini(want, mini(gcap - _s_alive,
		icap - _alive))
	if allowed < want:
		if allowed < maxi(4, want / 4):
			_stats["dropped"] = int(_stats["dropped"]) + want
			return
		_stats["scaled"] = int(_stats["scaled"]) + 1
		_stats["dropped"] = int(_stats["dropped"]) + (want - allowed)
	if allowed <= 0:
		_stats["dropped"] = int(_stats["dropped"]) + want
		return
	var e: Dictionary = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	var p := e["node"] as GPUParticles3D
	var pm := e["pm"] as ParticleProcessMaterial
	var wind: Array = _cfg.get("wind", [0.35, 0.0, 0.12])
	pm.color = Color(color.r, color.g, color.b, 0.5)
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.spread = spread
	pm.emission_sphere_radius = emit_r
	pm.gravity = Vector3(float(wind[0]), -0.5, float(wind[2]))
	pm.damping_min = 1.1
	pm.damping_max = 2.1
	pm.scale_min = smin
	pm.scale_max = smax
	p.position = pos
	p.amount = allowed
	p.lifetime = life
	p.restart()
	_alive += allowed
	_s_alive += allowed
	_records.append({"die": _now + life, "amount": allowed})
	_stats["bursts"] = int(_stats["bursts"]) + 1
	_stats["emitted"] = int(_stats["emitted"]) + allowed
	if kind == "settle":
		_stats["settle_bursts"] = int(_stats["settle_bursts"]) + 1
	elif kind == "impact":
		_stats["impact_bursts"] = int(_stats["impact_bursts"]) + 1
	elif kind == "blast":
		_stats["blast_bursts"] = int(_stats["blast_bursts"]) + 1

func stats() -> Dictionary:
	var s := _stats.duplicate()
	s["alive_now"] = _alive
	s["global_alive_now"] = _s_alive
	return s

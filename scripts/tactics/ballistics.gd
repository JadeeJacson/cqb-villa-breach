class_name Ballistics
extends RefCounted
## 弹道小工具（2026-11-03 P4-2 S1 收口）：锥形散布方向。
## 此前 weapon / enemy / buddy 各存一份 _cone_dir 私有副本且已开始漂移
## （只有 weapon 那份有 deg≈0 的直通守护），现统一为这一处实现。


## 在 base 方向上按 deg 度锥角随机偏转（均匀盘面采样，与三份旧副本同分布）。
static func cone_dir(base: Vector3, deg: float) -> Vector3:
	if deg <= 0.01:
		return base
	var rad := deg_to_rad(randf_range(0.0, deg))
	var ang := randf() * TAU
	var up := Vector3.UP if absf(base.y) < 0.9 else Vector3.RIGHT
	var right := base.cross(up).normalized()
	var true_up := right.cross(base).normalized()
	return (base + right * cos(ang) * tan(rad) + true_up * sin(ang) * tan(rad)).normalized()


## 压枪弹道表（P0）：每枪一条确定性弹道，首发绝对准、连发按表爬升。
## 纯函数：同 (id, i) 恒等——训练场弹道墙、回归、实机共用同一真值。
## 形状：前 2 发几乎不动（点射感），3-12 发沿各自相位摆开 + 上爬，之后贴峰微摆。
static func pattern_offset(id: String, index: int) -> Vector2:
	if index <= 0:
		return Vector2.ZERO
	var seed := int(hash(id))
	var climb := 1.0 - exp(-float(index) * 0.22)
	var phase := float(seed % 360) * 0.017453293
	var wave := sin(phase + float(index) * 0.55)
	var drift := cos(phase * 1.7 + float(index) * 0.31)
	var horizontal := wave * 1.35 * climb
	var vertical := (0.55 + 0.85 * climb) * (0.7 + 0.3 * absf(drift))
	return Vector2(horizontal, vertical)


## 把弹道表偏移（度：x=水平，y=正上）拧进方向。与 cone_dir 同一套基向量。
static func bias_dir(base: Vector3, offset: Vector2) -> Vector3:
	if offset == Vector2.ZERO:
		return base
	var up := Vector3.UP if absf(base.y) < 0.9 else Vector3.RIGHT
	var right := base.cross(up).normalized()
	var true_up := right.cross(base).normalized()
	return (base + right * tan(deg_to_rad(offset.x)) + true_up * tan(deg_to_rad(offset.y))).normalized()

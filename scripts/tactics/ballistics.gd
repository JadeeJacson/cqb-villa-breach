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

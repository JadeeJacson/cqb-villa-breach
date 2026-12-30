class_name PropCapabilityProfile
extends RefCounted
## All catalog kinds have an explicit derived profile; new physics is opt-in.
const CONFIG: JSON = preload("../catalog/capability_profiles.json")
static func resolve(kind: String, overrides: Dictionary = {}) -> Dictionary:
	if not PropCatalog.has(kind):
		return {}
	var sp := PropCatalog.spec(kind)
	var tier := PropCatalog.tier(kind)
	var p := {"dynamic": tier in ["pushable", "breakable", "pickup"],
		"push": tier in ["pushable", "breakable", "pickup"], "pickup": tier == "pickup",
		"breakable": tier == "breakable", "upright": tier == "pushable",
		"mass": float(sp.get("mass", 1.0)), "hp": float(sp.get("hp", 12.0)),
		"material": "generic", "impact_threshold": 4.5, "impact_damage_scale": 3.0,
		"max_impulse": 30.0, "max_speed": 15.0, "max_spin": 12.0}
	p.merge(CONFIG.data.overrides.get(kind, {}), true)
	for key in overrides:
		if key != "dynamic" and p.has(key):
			p[key] = overrides[key]
	for key in ["push", "pickup", "breakable", "upright"]:
		p[key] = p[key] if p[key] is bool else false
	for key in ["mass", "hp", "impact_threshold", "impact_damage_scale", "max_impulse", "max_speed", "max_spin"]:
		var v := float(p[key])
		p[key] = v if is_finite(v) else 1.0
	p.mass = clampf(p.mass, 0.05, 200.0)
	p.hp = clampf(p.hp, 0.1, 10000.0)
	p.max_impulse = clampf(p.max_impulse, 0.0, 100.0)
	p.max_speed = clampf(p.max_speed, 0.1, 30.0)
	p.max_spin = clampf(p.max_spin, 0.1, 30.0)
	p.impact_threshold = maxf(p.impact_threshold, 0.5)
	p.impact_damage_scale = clampf(p.impact_damage_scale, 0.0, 20.0)
	# Fixed cover, decorations and animated containers must not become free bodies.
	if tier in ["fixed", "decor"] or not sp.get("doors", []).is_empty() or not sp.get("drawers", []).is_empty():
		p.dynamic = false
		p.push = false
		p.pickup = false
		p.breakable = false
	return p

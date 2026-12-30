extends RefCounted
## S6-5 / S6-9：按表面材质的命中声、弹壳落地声（纯数据 + 纯函数，Effects 与回归共用）。
## 故意不注册 class_name（与 rooms.gd / light_budget.gd 同理：headless 回归不重建全局类表，preload 一定解析得到）。
##
## 材质键与碰撞体 meta "surf" 对齐（level_builder 打的标：wood / concrete / grass / metal / tile / stone，
## 外加门板 wood_door、玻璃 glass、地毯 fabric）；表里没有的一律按混凝土处理，与 Effects.surf_of 的兜底一致。
## 音色是 AudioManager 启动时程序合成的（零外部资产），键名在这里集中，回归逐个核对“键都合成了”。

const DEFAULT_SURF := "concrete"

## 弹着点命中声：[音效键, 音量 dB, 可听距离 m]
const IMPACT_SOUND := {
	"wood": ["impact_wood", -9.0, 32.0],
	"wood_door": ["impact_wood", -8.0, 32.0],
	"concrete": ["impact_concrete", -10.0, 34.0],
	"stone": ["impact_concrete", -10.0, 34.0],
	"metal": ["impact_metal", -9.0, 40.0],
	"tile": ["impact_tile", -9.0, 32.0],
	"glass": ["impact_glass", -8.0, 34.0],
	"fabric": ["impact_fabric", -13.0, 22.0],
	"grass": ["impact_soft", -14.0, 22.0],
}

## 弹壳第一次着地：[音效键, 音量 dB]。casing_drop 是原来唯一的那一声（硬地/混凝土沿用）。
const CASING_SOUND := {
	"wood": ["casing_wood", -29.0],
	"wood_door": ["casing_wood", -29.0],
	"concrete": ["casing_drop", -30.0],
	"stone": ["casing_drop", -30.0],
	"tile": ["casing_tile", -27.0],
	"glass": ["casing_tile", -28.0],
	"metal": ["casing_metal", -27.0],
	"fabric": ["casing_soft", -36.0],
	"grass": ["casing_soft", -38.0],
}

## 同一物理帧里最多响几声命中（霰弹一发 8 丸、AI 齐射时不叠成一团噪音，也不挤爆播放器）
const IMPACT_SOUND_PER_FRAME := 3

static var _frame := -1
static var _count := 0
static var _rng: RandomNumberGenerator = null


static func norm(surf: String) -> String:
	return surf if IMPACT_SOUND.has(surf) else DEFAULT_SURF


static func impact_sound(surf: String) -> Array:
	return IMPACT_SOUND[norm(surf)]


static func casing_sound(surf: String) -> Array:
	return CASING_SOUND[norm(surf)]


## 弹壳碰到的东西是什么面：地面板/家具有 surf 标；门板只有穿透用的 pen_mat；都没有按混凝土
static func surf_of_body(body: Object) -> String:
	if body == null:
		return DEFAULT_SURF
	if body.has_meta("surf"):
		return norm(String(body.get_meta("surf")))
	if body.has_meta("pen_mat"):
		return norm(String(body.get_meta("pen_mat")))
	return DEFAULT_SURF


## 限流：frame 传 Engine.get_physics_frames()（测试可传任意帧号）
static func allow_impact_sound(frame: int) -> bool:
	if frame != _frame:
		_frame = frame
		_count = 0
	if _count >= IMPACT_SOUND_PER_FRAME:
		return false
	_count += 1
	return true


## 表现用随机音高（明确种子，不碰全局 randf）
static func pitch(lo: float = 0.92, hi: float = 1.08) -> float:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.seed = 0x5EF6
	return _rng.randf_range(lo, hi)


## 回归用：所有会被请求的音效键
static func all_keys() -> Array:
	var out := []
	for t in [IMPACT_SOUND, CASING_SOUND]:
		for v in t.values():
			if not out.has(v[0]):
				out.append(v[0])
	return out

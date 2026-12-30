extends RefCounted
## 破坏技术正式集成 · 接线层（2026-11-11）。
##
## 对应 `destruction-spike/docs/destruction_game_design.md` §6.12.5 的三条产品化欠账：
##   ① 全部爆炸入口覆盖；② 开洞后 navmesh 动态开口；③ 声音传播随洞更新。
##
## 【出厂红线】`enabled` 静态初值为 false；真实开洞层通过 `claim()` 显式接管，
## `release()` 只释放自己的实例，避免并行地图互相关闭接线。
## 本层不做伤害结算；`ExplosionDamage` 仍是唯一爆炸伤害入口。
##
## 【边界】这里只提供"洞形成之后"的接线；面板几何在 `panel_wall.gd`，
## freight 负责实例生命周期、事件订阅与导航重烘焙。
##
## 不注册 class_name（仓库惯例）：消费方一律 preload。

const Hears = preload("res://scripts/core/hears.gd")

static var enabled := false
static var owner: Object

## ① 本局已受理的爆炸（只记帐、不结算）
static var blasts: Array = []
## ③ 已登记的破洞开口边
static var openings: Array = []
## ② 已发出的导航重烘焙请求数
static var rebakes := 0


static func reset() -> void:
	blasts.clear()
	openings.clear()
	rebakes = 0


static func claim(candidate: Object) -> bool:
	if owner == candidate:
		enabled = true
		return true
	if enabled or owner != null or candidate == null:
		return false
	owner = candidate
	enabled = true
	reset()
	return true


static func release(candidate: Object) -> void:
	if owner != candidate:
		return
	enabled = false
	owner = null
	reset()


## ① 全仓爆炸只走 `EventBus.explosion(pos, is_flash)` 一条广播
## （`throwable.gd` 手雷/闪光 + `door.gd` 门陷阱/破门炸药 + `match.gd` 爆破引信，共 5 个发射点，
## 由 `verify_breach_wiring` 静态扫描钉住，防止将来新增绕过路径）。
## 本函数按 is_flash 分流记账，闪光与破片不混。
static func note_blast(pos: Vector3, is_flash: bool) -> void:
	if not enabled:
		return
	blasts.append({"pos": pos, "is_flash": is_flash})


## ② 开洞后把所属 NavigationRegion3D 交进来，走仓库既有的异步烘焙口径
## （`site_level.gd:bake_nav` / `main.gd` 的 `await bake_finished`）。
## 只发请求，不替调用方等结果——等结果必须沿用调用方自己的
## `wait_nav_ready()` / `LegacyNavigationReady.wait_queryable()`，
## 否则会重蹈 2026-10-14「解析线程与生怪并发」的非确定性坑。
## 参数收 Object 而非 NavigationRegion3D：便于契约测试注入探针，
## 生产侧仍应传真实的 NavigationRegion3D。
static func request_rebake(nav: Object) -> bool:
	if not enabled or nav == null or not nav.has_method("bake_navigation_mesh"):
		return false
	nav.call("bake_navigation_mesh", true)
	rebakes += 1
	return true


## ③ `Rooms.edges()` 的边里 `door == null` 即「窗 / 开口，永远通」，
## 破洞按同一口径登记成开口边，`Hears.edge_atten` 会给出 `OPENING` 系数。
## 定不出房间、或两侧同一房间时不登记（与 `rooms.gd:edges` 的跳过规则一致）。
static func register_opening(room_a: String, room_b: String, pos: Vector3 = Vector3.ZERO) -> bool:
	if not enabled or room_a == "" or room_b == "" or room_a == room_b:
		return false
	openings.append({"a": room_a, "b": room_b, "door": null})
	# 墙体破坏丰富化（用途维度）：新开口边进房间图，听觉缓存须失效重算。
	Hears.invalidate()
	# P3 计划-突袭：破洞形成广播，守方按动静重新布防（enemy._on_breach_opened）。
	EventBus.breach_opened.emit(pos)
	return true


## 交给听觉层的边集：关闭时逐字返回原数组，开启时追加已登记开口。
static func hearing_edges(base_edges: Array) -> Array:
	if not enabled or openings.is_empty():
		return base_edges
	var out: Array = base_edges.duplicate()
	for e in openings:
		out.append(e)
	return out


## 供契约测试确认「开口边确实按开口衰减」，不另造系数。
static func opening_atten(edge: Dictionary) -> float:
	return Hears.edge_atten(edge)

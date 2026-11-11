extends RefCounted
## 破坏技术正式集成 · 接线层（2026-11-11）。
##
## 对应 `destruction-spike/docs/destruction_game_design.md` §6.12.5 的三条产品化欠账：
##   ① 全部爆炸入口覆盖；② 开洞后 navmesh 动态开口；③ 声音传播随洞更新。
##
## 【出厂红线】`enabled` 恒为 false。关着的时候本文件所有 API 都是空操作，
## 游戏行为与接入前逐字一致（`verify_breach_wiring` 第 1 组断言钉住）。
## 只有真正接入开洞几何的那一层才显式打开它；本层不自己订阅 EventBus，
## 也不做任何伤害结算——`ExplosionDamage` 仍是唯一爆炸伤害入口。
##
## 【边界】这里只提供"洞形成之后"的接线，**不含开洞几何本体**
## （R19 的 18 片面板墙 / 键账 / BFS 脱落规则在游戏仓试点分支，本机不存在）。
## 因此三条接口当前只能做契约级验证，不能宣称"开洞玩法已可玩"。
##
## 不注册 class_name（仓库惯例）：消费方一律 preload。

const Hears = preload("res://scripts/core/hears.gd")

static var enabled := false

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


## ① 全仓爆炸只走 `EventBus.explosion(pos, is_flash)` 一条广播
## （`throwable.gd` 手雷/闪光 + `door.gd` 门陷阱/破门炸药，共 4 个发射点，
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
static func register_opening(room_a: String, room_b: String) -> bool:
	if not enabled or room_a == "" or room_b == "" or room_a == room_b:
		return false
	openings.append({"a": room_a, "b": room_b, "door": null})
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

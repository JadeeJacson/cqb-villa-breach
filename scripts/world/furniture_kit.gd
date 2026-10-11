extends RefCounted
## 家具套件表（模块化关卡的第二步）：一件家具的体积、颜色、是否带碰撞、能不能当掩体，
## 全部写在这里；关卡只写「哪个规格、摆在哪儿」一行。
##
## 为什么要拆出来：
## - 素材替换期要把白膜盒换成真模型，换的应该是「规格 → 资源」这一层，而不是逐间房改坐标。
## - 掩体是手抄的第三份表（`_cover_points()`），抄错一处就没人知道 —— 现在规格自己写着
##   `cover`，回归能拿掩体点去问「旁边真有一件标了掩体的家具吗」。
## - 带碰撞的盒子最薄一边 ≤14cm 会被打上 `thin_wall`，等于让步枪穿得过衣柜。
##   这条陷阱写在表里、由回归盯住，不靠人记。
##
## 字段：s 尺寸(必填) / c 颜色(必填) / e 自发光 / r 粗糙(默认 0.9) / m 金属(默认 0)
##       shape 形状(默认 box，可选 cyl 圆柱体、sphere 球) / rad、h 是圆柱与球的尺寸
##       v true＝纯视觉无碰撞 / surf 地面材质标（踩上去的脚步音色）/ cover 能当掩体
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload。

const M_WOOD := Color(0.48, 0.34, 0.22)        # 木
const M_WOOD_D := Color(0.30, 0.20, 0.13)      # 深木
const M_SOFA := Color(0.20, 0.28, 0.24)        # 墨绿沙发
const M_WHITE := Color(0.75, 0.74, 0.7)        # 白色家电/洁具
const M_STONE := Color(0.35, 0.36, 0.37)       # 石材
const M_PATH := Color(0.29, 0.28, 0.27)        # 步道

## 带碰撞的家具最薄一边不能低于这个数：低于它 `_box_body` 会打上 thin_wall，
## 步枪弹就能把这大家伙当纸墙穿过去（回归里有一条专门盯这件事）。
const SOLID_MIN_EDGE := 0.14

const SPECS := {
    # ---- 客厅 ----
    "sofa_l": {"s": Vector3(2.6, 0.75, 0.95), "c": M_SOFA, "cover": true},
    "sofa_s": {"s": Vector3(0.95, 0.75, 1.8), "c": M_SOFA, "cover": true},
    "table_coffee": {"s": Vector3(1.2, 0.42, 0.7), "c": M_WOOD_D},
    "tv_stand": {"s": Vector3(2.4, 0.5, 0.45), "c": M_WOOD_D},
    "tv_screen": {"s": Vector3(1.9, 1.05, 0.06), "c": Color(0.05, 0.08, 0.12),
        "e": Color(0.08, 0.15, 0.28), "r": 0.2, "v": true},
    "rug": {"s": Vector3(3.4, 0.02, 2.6), "c": Color(0.36, 0.27, 0.22), "v": true},
    "dresser": {"s": Vector3(1.1, 0.9, 0.4), "c": M_WOOD},
    "stand_tall": {"s": Vector3(0.4, 1.7, 0.4), "c": M_WOOD},

    # ---- 厨房 ----
    "island": {"s": Vector3(2.2, 0.95, 0.9), "c": M_WHITE, "cover": true},
    "counter": {"s": Vector3(3.4, 0.9, 0.62), "c": M_WHITE, "cover": true},
    "fridge": {"s": Vector3(0.75, 1.85, 0.72), "c": Color(0.75, 0.76, 0.78), "cover": true},
    "cabinet_wall": {"s": Vector3(3.2, 0.7, 0.4), "c": M_WHITE, "v": true},

    # ---- 餐厅 ----
    "table_dining": {"s": Vector3(1.7, 0.78, 0.95), "c": M_WOOD, "cover": true},
    "stool": {"s": Vector3(0.42, 0.46, 0.42), "c": M_WOOD_D},

    # ---- 玄关 / 走廊 ----
    "shoe_cabinet": {"s": Vector3(1.5, 0.85, 0.4), "c": M_WOOD, "cover": true},
    "console": {"s": Vector3(1.2, 0.9, 0.35), "c": M_WOOD_D, "cover": true},
    "box_low": {"s": Vector3(0.8, 0.55, 0.8), "c": M_WOOD_D},
    "box_hi": {"s": Vector3(0.6, 0.4, 0.6), "c": M_WOOD_D},

    # ---- 主卧 ----
    "bed_double": {"s": Vector3(2.0, 0.35, 1.7), "c": M_WOOD_D, "cover": true},
    "mattress_double": {"s": Vector3(1.95, 0.22, 1.6), "c": M_WHITE, "v": true},
    "pillow": {"s": Vector3(0.7, 0.14, 0.45), "c": Color(0.8, 0.82, 0.85), "v": true},
    "nightstand": {"s": Vector3(0.45, 0.5, 0.45), "c": M_WOOD},
    "wardrobe": {"s": Vector3(1.9, 2.2, 0.55), "c": M_WOOD_D, "cover": true},
    "bureau": {"s": Vector3(1.2, 0.8, 0.42), "c": M_WOOD},

    # ---- 次卧A ----
    "bed_single": {"s": Vector3(1.0, 0.32, 2.1), "c": M_WOOD_D, "cover": true},
    "mattress_single": {"s": Vector3(0.95, 0.18, 1.95), "c": M_WHITE, "v": true},
    "desk": {"s": Vector3(1.4, 0.75, 0.65), "c": M_WOOD, "cover": true},
    "bookshelf": {"s": Vector3(0.9, 1.8, 0.32), "c": M_WOOD_D},

    # ---- 次卧B ----
    "bed_queen": {"s": Vector3(1.9, 0.35, 1.6), "c": M_WOOD_D, "cover": true},
    "mattress_queen": {"s": Vector3(1.85, 0.2, 1.5), "c": M_WHITE, "v": true},
    "chest": {"s": Vector3(1.1, 0.6, 0.8), "c": M_WOOD_D, "cover": true},
    "desk_small": {"s": Vector3(1.1, 0.75, 0.6), "c": M_WOOD},

    # ---- 卫生间 ----
    "vanity": {"s": Vector3(1.6, 0.55, 0.8), "c": M_WHITE},
    "toilet": {"s": Vector3(0.6, 0.85, 0.45), "c": M_WHITE},
    "washbowl": {"s": Vector3(0.42, 0.5, 0.6), "c": M_WHITE},

    # ---- 地下室 ----
    # 酒架三件底边都坐在地下室地板上，顶面齐平（-0.7）：越往里越矮。
    "rack_tall": {"s": Vector3(0.35, 1.9, 2.0), "c": M_WOOD_D, "cover": true},
    "rack_mid": {"s": Vector3(0.35, 1.4, 2.0), "c": M_WOOD_D, "cover": true},
    "rack_low": {"s": Vector3(0.35, 0.9, 2.0), "c": M_WOOD_D, "cover": true},
    "bottle": {"s": Vector3(0.1, 0.3, 0.1), "c": Color(0.1, 0.05, 0.12),
        "e": Color(0.15, 0.02, 0.05), "r": 0.3, "v": true},
    "crate_wood": {"s": Vector3(1.0, 0.8, 1.0), "c": M_WOOD_D, "cover": true},
    "crate_wood_s": {"s": Vector3(0.8, 0.6, 0.8), "c": M_WOOD_D},
    "boiler": {"s": Vector3(1.4, 1.7, 0.9), "c": Color(0.3, 0.32, 0.34),
        "r": 0.6, "m": 0.5, "surf": "metal", "cover": true},
    "workbench": {"s": Vector3(2.2, 0.85, 0.7), "c": M_WOOD, "cover": true},
    "box_mid": {"s": Vector3(0.7, 0.7, 0.7), "c": M_WOOD_D},

    # ---- 车库 ----
    "car_body": {"s": Vector3(4.4, 0.55, 1.9), "c": Color(0.16, 0.18, 0.22),
        "r": 0.35, "m": 0.7, "surf": "metal", "cover": true},
    "car_top": {"s": Vector3(2.3, 0.5, 1.7), "c": Color(0.16, 0.18, 0.22),
        "r": 0.35, "m": 0.7, "surf": "metal"},
    "tire": {"s": Vector3(0.66, 0.66, 0.24), "c": Color(0.05, 0.05, 0.06)},
    "rack_wide": {"s": Vector3(0.5, 1.8, 1.2), "c": M_WOOD_D, "cover": true},
    "drum": {"s": Vector3(0.45, 0.9, 0.45), "c": Color(0.2, 0.25, 0.12)},

    # ---- 院子 ----
    "hedge": {"s": Vector3(9.5, 1.15, 0.6), "c": Color(0.08, 0.14, 0.08), "cover": true},
    "patio": {"s": Vector3(6.5, 0.04, 4.2), "c": M_STONE, "v": true},
    "pool_rim": {"s": Vector3(5.2, 0.85, 3.2), "c": M_STONE, "cover": true},
    "pool_water": {"s": Vector3(4.4, 0.06, 2.4), "c": Color(0.05, 0.16, 0.22),
        "e": Color(0.05, 0.18, 0.24), "r": 0.1, "v": true},
    "post": {"s": Vector3(0.35, 1.0, 0.35), "c": M_WOOD_D},
    "mailbox": {"s": Vector3(0.5, 0.35, 0.4), "c": Color(0.4, 0.35, 0.3), "v": true},
    # 货箱阵：同一尺寸两种木色，深浅由摆的位置决定（原来就是这个棋盘交错）
    "crate_l": {"s": Vector3(1.1, 1.1, 1.1), "c": Color(0.3, 0.22, 0.13), "cover": true},
    "crate_l_d": {"s": Vector3(1.1, 1.1, 1.1), "c": Color(0.24, 0.18, 0.1), "cover": true},
    "crate_m": {"s": Vector3(1.0, 1.0, 1.0), "c": Color(0.3, 0.22, 0.13), "cover": true},
    "crate_xl": {"s": Vector3(2.2, 1.2, 1.3), "c": Color(0.3, 0.22, 0.13), "cover": true},
    "crate_s": {"s": Vector3(0.9, 1.0, 0.9), "c": Color(0.24, 0.18, 0.1), "cover": true},
    "container": {"s": Vector3(3.0, 2.5, 2.2), "c": Color(0.15, 0.26, 0.3), "cover": true},
    "pillar": {"s": Vector3(0.3, 2.4, 0.3), "c": M_STONE},
    "canopy": {"s": Vector3(6.5, 0.22, 2.2), "c": M_WOOD_D, "v": true},
    "path_slab": {"s": Vector3(5.2, 0.06, 1.6), "c": M_PATH, "v": true},
    # 树：干是会挡人的圆柱，冠只是远处的剪影。s 是它的外接方框（回归据此核对形状尺寸）
    "tree_trunk": {"shape": "cyl", "s": Vector3(0.44, 2.6, 0.44), "rad": 0.22, "h": 2.6, "c": M_WOOD_D},
    "tree_crown": {"shape": "sphere", "s": Vector3(3.2, 3.2, 3.2), "rad": 1.6,
        "c": Color(0.07, 0.13, 0.07), "v": true},

    # ---- 商场（TLOU 商场风）----
    # 长短货架
    "shelf_long": {"s": Vector3(2.6, 1.85, 0.55), "c": M_WOOD_D, "cover": true},
    "shelf_short": {"s": Vector3(1.0, 1.5, 0.45), "c": M_WOOD_D, "cover": true},
    "shelf_toppled": {"s": Vector3(2.6, 1.85, 0.55), "c": M_WOOD_D, "cover": true},
    # 玻璃展柜（thin_wall 让 verify 走"可穿透"分支）
    "display_case": {"s": Vector3(1.2, 1.0, 0.45), "c": M_WHITE, "cover": false},
    # 灯箱广告 / 地面互动屏（自发光 e=）
    "ad_panel": {"s": Vector3(3.0, 1.5, 0.12), "c": Color(0.95, 0.85, 0.55),
        "e": Color(0.95, 0.85, 0.55), "r": 0.4, "m": 0.0, "v": true},
    "screen_floor": {"s": Vector3(4.0, 0.04, 2.0), "c": Color(0.10, 0.55, 0.85),
        "e": Color(0.10, 0.55, 0.85), "r": 0.3, "m": 0.0, "v": true},
    # 扶梯踏面 / 扶手 / 坏踏面
    "escalator_step": {"s": Vector3(1.0, 0.18, 0.30), "c": Color(0.62, 0.62, 0.66), "cover": true},
    "escalator_railing": {"s": Vector3(0.06, 1.0, 0.06), "c": Color(0.42, 0.42, 0.46), "v": true},
    "escalator_step_broken": {"s": Vector3(1.0, 0.18, 0.30), "c": Color(0.50, 0.50, 0.54), "cover": true},
    # 中庭护栏
    "atrium_railing": {"s": Vector3(4.0, 1.1, 0.16), "c": Color(0.55, 0.32, 0.20), "cover": true},
    # 盆栽 / 失控盆栽（灌木状）
    "planter": {"s": Vector3(0.7, 0.5, 0.7), "c": Color(0.55, 0.55, 0.55), "cover": true},
    "overgrown_planter": {"shape": "sphere", "s": Vector3(1.5, 1.5, 1.5), "rad": 0.75,
        "c": Color(0.18, 0.34, 0.18), "cover": true},
    # 植被 / 潮湿残留（无碰撞视觉）
    "vine_clump": {"s": Vector3(0.05, 2.0, 0.05), "c": Color(0.18, 0.34, 0.18), "v": true},
    "moss_patch": {"s": Vector3(0.02, 0.5, 0.5), "c": Color(0.28, 0.36, 0.20), "v": true},
    "puddle": {"s": Vector3(0.005, 1.5, 1.0), "c": Color(0.06, 0.10, 0.16), "v": true},
    "spore_glow": {"shape": "sphere", "s": Vector3(0.16, 0.16, 0.16), "rad": 0.08,
        "c": Color(0.20, 0.42, 0.55), "e": Color(0.20, 0.42, 0.55), "r": 0.0, "m": 0.0, "v": true},
    # 模特 / 衣架 / 收银台
    "mannequin": {"s": Vector3(0.4, 1.7, 0.3), "c": M_WHITE, "v": true},
    "rack_clothes": {"s": Vector3(1.8, 1.5, 0.45), "c": M_WOOD_D, "cover": true},
    "cash_register": {"s": Vector3(1.0, 0.95, 0.65), "c": M_WHITE, "cover": true},
    # 餐饮桌椅
    "table_cafe_round": {"s": Vector3(1.0, 0.72, 1.0), "c": M_WOOD, "cover": true},
    "chair_cafe": {"s": Vector3(0.4, 0.85, 0.45), "c": M_WOOD_D, "v": true},
    "chair_cafe_toppled": {"s": Vector3(0.4, 0.85, 0.45), "c": M_WOOD_D, "v": true},
    # 影院座椅
    "theater_seat": {"s": Vector3(0.55, 1.05, 0.6), "c": M_WOOD_D, "cover": true},
    # 后仓栈板 / 服务台
    "pallet_stack": {"s": Vector3(1.2, 0.85, 1.2), "c": M_WOOD_D, "cover": true},
    "service_counter": {"s": Vector3(2.6, 0.95, 0.55), "c": M_WHITE, "cover": true},
    # 购物车
    "shopping_cart": {"s": Vector3(0.85, 0.95, 1.2), "c": Color(0.65, 0.65, 0.7), "cover": true},
    "shopping_cart_toppled": {"s": Vector3(0.85, 0.95, 1.2), "c": Color(0.65, 0.65, 0.7), "v": true},
    # 中央旋转木马（柱 + 顶 + 4 匹马）
    "carcass_carousel": {"shape": "cyl", "s": Vector3(5.0, 0.85, 5.0), "rad": 2.5, "h": 0.85,
        "c": M_WOOD, "cover": true},
    # 街机柜 / 霓虹灯条
    "arcade_cabinet": {"s": Vector3(0.8, 1.7, 0.9), "c": Color(0.85, 0.25, 0.45),
        "e": Color(0.85, 0.25, 0.45), "r": 0.4, "m": 0.0, "cover": true},
    "neon_strip": {"s": Vector3(3.5, 0.12, 0.06), "c": Color(1.0, 0.85, 0.25),
        "e": Color(1.0, 0.85, 0.25), "r": 0.0, "m": 0.0, "v": true},
    # 倒闭店招牌 / Closed 灯
    "shopfront_sign": {"s": Vector3(3.2, 0.7, 0.06), "c": Color(0.85, 0.18, 0.18),
        "e": Color(0.85, 0.18, 0.18), "r": 0.0, "m": 0.0, "v": true},
    "closed_sign": {"s": Vector3(0.6, 0.4, 0.03), "c": Color(0.95, 0.15, 0.15),
        "e": Color(0.95, 0.15, 0.15), "r": 0.0, "m": 0.0, "v": true},
    # 卷帘门（薄壁）
    "security_shutter": {"s": Vector3(3.6, 2.4, 0.05), "c": Color(0.55, 0.32, 0.20), "v": true},
    # 试衣间隔帘
    "curtain": {"s": Vector3(1.6, 1.95, 0.04), "c": Color(0.5, 0.35, 0.55), "v": true},
}


static func has(key: String) -> bool:
    return SPECS.has(key)


static func spec(key: String) -> Dictionary:
    return SPECS.get(key, {})


static func is_visual(sp: Dictionary) -> bool:
    return bool(sp.get("v", false))


static func size_of(sp: Dictionary) -> Vector3:
    return sp["s"]


## box（默认）之外还认 cyl（圆柱干）与 sphere（球冠）——院里的树也走同一张表，
## 这样"容器里的每件东西都来自套件"这条审计没有例外可钻。
static func shape_of(sp: Dictionary) -> String:
    return String(sp.get("shape", "box"))


static func radius_of(sp: Dictionary) -> float:
    return float(sp.get("rad", 0.0))


static func height_of(sp: Dictionary) -> float:
    return float(sp.get("h", 0.0))


## 最薄一边：带碰撞的家具拿它判断会不会被误标成薄墙
static func min_edge(sp: Dictionary) -> float:
    var s: Vector3 = sp["s"]
    return minf(s.x, minf(s.y, s.z))


static func surf_of(sp: Dictionary) -> String:
    return String(sp.get("surf", ""))


static func is_cover(sp: Dictionary) -> bool:
    return bool(sp.get("cover", false))


## 规格 → 材质（Effects.mat 自带缓存，同色的家具只有一份材质对象）
static func mat_of(sp: Dictionary) -> Material:
    return Effects.mat(sp["c"], sp.get("e", Color.BLACK),
        float(sp.get("r", 0.9)), float(sp.get("m", 0.0)))


## 套件表自检：带碰撞的规格里有没有哪个薄到会变成「步枪穿得过」。
## 返回违规的规格名 —— 视觉件（靠垫、酒瓶、地毯）本来就没碰撞，不在此列。
static func thin_bodies() -> Array:
    var out: Array = []
    for key in SPECS.keys():
        var sp: Dictionary = SPECS[key]
        if is_visual(sp):
            continue
        if min_edge(sp) <= SOLID_MIN_EDGE:
            out.append(key)
    return out

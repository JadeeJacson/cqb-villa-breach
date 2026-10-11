extends RefCounted
## 成品素材注册表：一件「能直接摆进关卡的成品」= 规格名 + 一句话参数。
##
## 与 furniture_kit 的分工（重要）：
## - `furniture_kit.gd` 是**白模期**的规格表：一件家具 = 一个带碰撞的盒子。
## - 这里是**素材期**的成品表：一件家具 = 多部件子树 + 程序化材质，**碰撞仍然只有一个外接盒**。
##   所以 AI 寻路、子弹穿透、掩体判定、遮挡剔除都不需要跟着改 —— 改的只是"看上去"。
## - 每条 DEFS 都写着 `replaces`：它顶掉白模表里的哪个规格。替换关卡时
##   只要把 `_kit_at(nav, "wardrobe", pos)` 换成 `Props.spawn(nav, "wardrobe_dbl", pos)`，
##   坐标与外接盒都对得上，不用重排房间。
##
## 字段：cn 中文名 / size 外接盒(米) / anchor 锚点 / body 是否挂碰撞 / cover 能否当掩体
##       surf 脚步材质标 / pen 穿透材质标（玻璃）/ replaces 顶掉的白模规格
##       light 会不会发光（进灯预算组）/ tris 三角面预算上限 / build 由哪个 builder 造
##
## 锚点约定（所有 builder 必须遵守，否则摆上去会穿地或浮空）：
##   floor    原点在地面中心，形体往 +Y 长
##   surface  原点在它站立的台面中心，形体往 +Y 长（桌面上的瓶罐）
##   hang     原点在墙面挂点，背面贴 -Z、正面朝 +Z（挂画、壁灯、镜）
##   ceiling  原点在天花板安装点，形体往 -Y 垂（吊灯）
##
## 不注册 class_name：headless 跑回归时全局类表可能没更新，引用方一律 preload。

const Tex = preload("res://scripts/props/props_tex.gd")
const M = preload("res://scripts/props/props_mat.gd")
const G = preload("res://scripts/props/props_geo.gd")
const Lighting = preload("res://scripts/props/prop_light.gd")
const Screens = preload("res://scripts/props/prop_screen.gd")
const WallArt = preload("res://scripts/props/prop_wall.gd")
const Plants = preload("res://scripts/props/prop_plant.gd")
const Glass = preload("res://scripts/props/prop_glass.gd")
const Furniture = preload("res://scripts/props/prop_furniture.gd")
const Clutter = preload("res://scripts/props/prop_clutter.gd")
const Mall = preload("res://scripts/props/prop_mall.gd")
const Hotel = preload("res://scripts/props/prop_hotel.gd")
const Prison = preload("res://scripts/props/prop_prison.gd")
const Library = preload("res://scripts/props/prop_library.gd")
const Museum = preload("res://scripts/props/prop_museum.gd")
const Broadcast = preload("res://scripts/props/prop_broadcast.gd")
const Court = preload("res://scripts/props/prop_courtyard.gd")

## 灯组名沿用运行时的既有组：限流那套（light_budget.gd）按组找人，新灯具不用另接
const LIGHT_GROUP := "villa_lights"

## 场景归属（venue）。默认 villa，只有做给别的场所用的件才要在这里登记 ——
## 48 件别墅期成品因此一个字没改，而实验场按 venue 自动分翼陈列（新加的件不用手改 BAYS）。
## 顺序就是实验场里翼的顺序。
const VENUE_ORDER := ["villa", "mall", "hotel", "museum", "library", "prison", "broadcast", "courtyard"]
const VENUE_CN := {
    "villa": "别墅 · 住宅件", "mall": "商场", "hotel": "旅馆", "museum": "博物馆",
    "library": "图书馆", "prison": "监狱", "broadcast": "电视台", "courtyard": "四合院",
}
const VENUE_OF := {
    "gondola_shelf": "mall", "gondola_end": "mall", "checkout_lane": "mall",
    "shopping_cart": "mall", "clothing_rail": "mall", "mannequin_full": "mall",
    "vending_machine": "mall", "neon_sign": "mall", "stanchion_rope": "mall",
    "bench_mall": "mall", "food_court_table": "mall", "trash_bin_public": "mall",
    "arcade_cabinet": "mall",
    "reception_desk": "hotel", "key_cabinet": "hotel", "luggage_cart": "hotel",
    "ice_machine": "hotel", "bathroom_sink": "hotel", "toilet_ceramic": "hotel",
    "bathtub": "hotel", "towel_rail": "hotel", "room_sign": "hotel",
    "room_service_tray": "hotel", "mini_bar": "hotel", "suitcase": "hotel",
    "door_mat": "hotel",
    "cell_bunk": "prison", "cell_sink_toilet": "prison", "barred_panel": "prison",
    "wall_locker": "prison", "control_panel": "prison", "searchlight_pole": "prison",
    "cctv_camera": "prison", "guard_desk": "prison", "interrogation_set": "prison",
    "floor_grate": "prison", "concrete_barrier": "prison", "prison_tray": "prison",
    "fire_extinguisher": "prison",
    "stacks_bay": "library", "library_table": "library", "reading_lamp": "library",
    "card_catalog": "library", "lending_desk": "library", "book_cart": "library",
    "rolling_ladder": "library", "study_carrel": "library", "globe_stand": "library",
    "newspaper_rack": "library", "archive_boxes": "library", "shelf_sign": "library",
    "microfiche_reader": "library",
    "display_vitrine": "museum", "pedestal_sculpt": "museum", "paint_gilt": "museum",
    "rope_barrier": "museum", "wall_label": "museum", "info_kiosk": "museum",
    "statue_bust": "museum", "spotlight_track": "museum", "bench_museum": "museum",
    "cloche_display": "museum", "amphora": "museum", "mosaic_panel": "museum",
    "gallery_partition": "museum",
    "news_desk": "broadcast", "studio_light_rig": "broadcast", "camera_studio": "broadcast",
    "teleprompter": "broadcast", "monitor_wall": "broadcast", "control_console": "broadcast",
    "green_screen": "broadcast", "boom_mic": "broadcast", "cable_spool": "broadcast",
    "floor_marks": "broadcast", "podium_broadcast": "broadcast", "studio_chair": "broadcast",
    "sign_on_air": "broadcast",
    "screen_wall": "courtyard", "stone_drum": "courtyard", "lantern_red": "courtyard",
    "moon_gate": "courtyard", "roof_eave": "courtyard", "stone_table_set": "courtyard",
    "lotus_jar": "courtyard", "lattice_door": "courtyard", "courtyard_pillar": "courtyard",
    "stone_lane": "courtyard", "well_ring": "courtyard", "bamboo_cluster": "courtyard",
    "incense_burner": "courtyard",
}


static func venue_of(key: String) -> String:
    return String(VENUE_OF.get(key, "villa"))


static func venues() -> Array:
    return VENUE_ORDER


static func of_venue(v: String) -> Array:
    var out: Array = []
    for k in keys():
        if venue_of(String(k)) == v:
            out.append(k)
    return out


const DEFS := {
    # ===================== 灯具：真实发光 =====================
    "bulb_bare": {"cn": "白炽灯泡（裸挂，会预热与微闪）", "size": Vector3(0.11, 0.56, 0.11),
        "anchor": "ceiling", "body": false, "light": true, "tris": 900, "build": "bulb_bare",
        "replaces": ""},
    "lamp_table": {"cn": "台灯（车削陶瓷座 + 布透光灯罩）", "size": Vector3(0.38, 0.55, 0.38),
        "anchor": "surface", "body": true, "light": true, "tris": 1980, "build": "lamp_table",
        "replaces": ""},
    "lamp_pendant": {"cn": "吊灯（编织线 + 黄铜灯座 + 玻璃罩）", "size": Vector3(0.34, 0.86, 0.34),
        "anchor": "ceiling", "body": false, "light": true, "tris": 1240, "build": "lamp_pendant",
        "replaces": ""},
    "lamp_sconce": {"cn": "壁灯（半罩 + 洗墙光）", "size": Vector3(0.24, 0.34, 0.20),
        "anchor": "hang", "body": false, "light": true, "tris": 900, "build": "lamp_sconce",
        "replaces": ""},
    "lamp_floor": {"cn": "落地灯（细杆 + 斜罩，阅读角）", "size": Vector3(0.44, 1.62, 0.44),
        "anchor": "floor", "body": true, "cover": false, "light": true, "tris": 1360,
        "build": "lamp_floor", "replaces": "stand_tall"},
    "tube_fluorescent": {"cn": "荧光灯管（冷白、启动闪、镇流器嗡）", "size": Vector3(1.22, 0.20, 0.20),
        "anchor": "ceiling", "body": false, "light": true, "tris": 490, "build": "tube_fluorescent",
        "replaces": ""},

    # ===================== 屏幕 =====================
    "tv_flat": {"cn": "平板电视（带底座，画面会跳、光会照到房间）", "size": Vector3(1.14, 0.72, 0.24),
        "anchor": "surface", "body": true, "light": true, "tris": 410, "build": "tv_flat",
        "replaces": "tv_screen"},
    "tv_wall": {"cn": "壁挂电视（无底座，贴墙）", "size": Vector3(1.24, 0.72, 0.09),
        "anchor": "hang", "body": false, "light": true, "tris": 350, "build": "tv_wall",
        "replaces": "tv_screen"},

    # ===================== 墙面件 =====================
    "paint_landscape": {"cn": "风景油画（线脚框 + 画布织纹 + 裂纹）", "size": Vector3(0.86, 0.64, 0.06),
        "anchor": "hang", "body": false, "tris": 170, "build": "paint_landscape", "replaces": ""},
    "paint_portrait": {"cn": "肖像画（暗底 + 体块人脸）", "size": Vector3(0.60, 0.78, 0.06),
        "anchor": "hang", "body": false, "tris": 170, "build": "paint_portrait", "replaces": ""},
    "paint_abstract": {"cn": "抽象画（色块 + 刮刀痕）", "size": Vector3(0.92, 0.70, 0.05),
        "anchor": "hang", "body": false, "tris": 170, "build": "paint_abstract", "replaces": ""},
    "mirror_wall": {"cn": "挂镜（木框 + 反射面 + 轻微畸变）", "size": Vector3(0.70, 0.94, 0.06),
        "anchor": "hang", "body": false, "tris": 80, "build": "mirror_wall", "replaces": ""},
    "clock_wall": {"cn": "挂钟（指针真走，秒针一跳一跳）", "size": Vector3(0.32, 0.32, 0.06),
        "anchor": "hang", "body": false, "tris": 970, "build": "clock_wall", "replaces": ""},
    "shelf_board": {"cn": "墙上搁板（托架 + 板缝 + 上面摆的小物）", "size": Vector3(0.90, 0.44, 0.24),
        "anchor": "hang", "body": false, "tris": 270, "build": "shelf_board", "replaces": ""},

    # ===================== 植物 =====================
    "plant_monstera": {"cn": "龟背竹（裂叶 + 叶柄 + 会随风摆）", "size": Vector3(1.10, 1.30, 1.10),
        "anchor": "floor", "body": true, "cover": true, "tris": 810, "build": "plant_monstera",
        "replaces": "overgrown_planter"},
    "plant_snake": {"cn": "虎皮兰（直立硬叶 + 斑纹）", "size": Vector3(0.60, 0.95, 0.60),
        "anchor": "floor", "body": true, "tris": 730, "build": "plant_snake", "replaces": "planter"},
    "plant_broadleaf": {"cn": "阔叶盆栽（橡皮树那种厚叶）", "size": Vector3(0.80, 1.05, 0.80),
        "anchor": "floor", "body": true, "tris": 1140, "build": "plant_broadleaf",
        "replaces": "planter"},
    "plant_hanging": {"cn": "垂吊绿植（吊盆 + 下垂藤）", "size": Vector3(0.40, 0.90, 0.40),
        "anchor": "ceiling", "body": false, "tris": 1350, "build": "plant_hanging", "replaces": ""},
    "plant_dead": {"cn": "枯死的盆栽（黄叶 + 空盆 + 掉落的叶子）", "size": Vector3(0.55, 0.70, 0.55),
        "anchor": "floor", "body": true, "tris": 710, "build": "plant_dead", "replaces": "planter"},

    # ===================== 玻璃（可碎） =====================
    "glass_pane": {"cn": "窗玻璃整块（可碎：命中后成碎片飞）", "size": Vector3(1.20, 1.10, 0.02),
        "anchor": "hang", "body": true, "pen": "glass", "tris": 320, "build": "glass_pane",
        "replaces": ""},
    "glass_pane_cracked": {"cn": "裂了但还立着的玻璃（放射裂纹）", "size": Vector3(1.20, 1.10, 0.02),
        "anchor": "hang", "body": true, "pen": "glass", "tris": 320, "build": "glass_pane_cracked",
        "replaces": ""},
    "glass_case": {"cn": "展示柜（四块玻璃 + 木座 + 里面的小物）", "size": Vector3(1.10, 1.05, 0.50),
        "anchor": "floor", "body": true, "pen": "glass", "cover": true, "tris": 570,
        "build": "glass_case", "replaces": "display_case"},
    "glass_tumbler": {"cn": "水杯（折射 + 里面有半杯水）", "size": Vector3(0.09, 0.12, 0.09),
        "anchor": "surface", "body": false, "tris": 510, "build": "glass_tumbler", "replaces": ""},
    "glass_wine": {"cn": "高脚杯（车削杯脚 + 杯肚折射）", "size": Vector3(0.09, 0.22, 0.09),
        "anchor": "surface", "body": false, "tris": 670, "build": "glass_wine", "replaces": ""},
    "glass_jar": {"cn": "玻璃罐（盖子 + 里面的存货）", "size": Vector3(0.12, 0.20, 0.12),
        "anchor": "surface", "body": false, "tris": 1030, "build": "glass_jar", "replaces": ""},

    # ===================== 家具 =====================
    "sofa_3seat": {"cn": "三人沙发（软包坐垫 + 靠背缝线 + 木脚）", "size": Vector3(2.60, 0.86, 0.98),
        "anchor": "floor", "body": true, "cover": true, "tris": 4150, "build": "sofa_3seat",
        "replaces": "sofa_l"},
    "armchair": {"cn": "单人扶手椅（皮面 + 卷扶手）", "size": Vector3(0.94, 0.88, 0.90),
        "anchor": "floor", "body": true, "cover": true, "tris": 2020, "build": "armchair",
        "replaces": "sofa_s"},
    "table_coffee": {"cn": "咖啡桌（面板 + 倒角边 + 抽屉）", "size": Vector3(1.24, 0.46, 0.72),
        "anchor": "floor", "body": true, "tris": 460, "build": "table_coffee",
        "replaces": "table_coffee"},
    "table_dining": {"cn": "餐桌（榫接桌腿 + 横撑）", "size": Vector3(1.74, 0.78, 1.00),
        "anchor": "floor", "body": true, "cover": true, "tris": 1440, "build": "table_dining",
        "replaces": "table_dining"},
    "chair_wood": {"cn": "木餐椅（竖条靠背 + 座垫）", "size": Vector3(0.46, 0.94, 0.50),
        "anchor": "floor", "body": true, "tris": 740, "build": "chair_wood", "replaces": "stool"},
    "bed_double": {"cn": "双人床（床头板 + 被褥褶皱 + 枕头）", "size": Vector3(2.00, 1.12, 2.10),
        "anchor": "floor", "body": true, "cover": true, "tris": 2190, "build": "bed_double",
        "replaces": "bed_double"},
    "nightstand": {"cn": "床头柜（抽屉 + 铜把手 + 顶板缝）", "size": Vector3(0.48, 0.62, 0.44),
        "anchor": "floor", "body": true, "tris": 360, "build": "nightstand", "replaces": "nightstand"},
    "bookshelf": {"cn": "书架（四层 + 随机书脊 + 几本歪着）", "size": Vector3(0.94, 1.86, 0.34),
        "anchor": "floor", "body": true, "cover": true, "tris": 3940, "build": "bookshelf",
        "replaces": "bookshelf"},
    "wardrobe": {"cn": "衣柜（两扇门 + 门缝 + 把手 + 顶线脚）", "size": Vector3(1.90, 2.20, 0.58),
        "anchor": "floor", "body": true, "cover": true, "tris": 280, "build": "wardrobe",
        "replaces": "wardrobe"},
    "desk_wood": {"cn": "书桌（抽屉柜 + 键盘位 + 桌面磨损）", "size": Vector3(1.40, 0.76, 0.68),
        "anchor": "floor", "body": true, "cover": true, "tris": 230, "build": "desk_wood",
        "replaces": "desk"},
    "dresser_4draw": {"cn": "四斗柜（四层抽屉缝 + 铜拉手）", "size": Vector3(1.12, 0.92, 0.44),
        "anchor": "floor", "body": true, "tris": 620, "build": "dresser_4draw", "replaces": "dresser"},
    "kitchen_island": {"cn": "厨房岛台（台面 + 挡板 + 底下储物）", "size": Vector3(2.20, 0.95, 0.92),
        "anchor": "floor", "body": true, "cover": true, "tris": 1710, "build": "kitchen_island",
        "replaces": "island"},
    "fridge_tall": {"cn": "冰箱（双门 + 把手 + 冷冻缝 + 指示灯）", "size": Vector3(0.78, 1.86, 0.74),
        "anchor": "floor", "body": true, "cover": true, "tris": 460, "build": "fridge_tall",
        "replaces": "fridge"},
    "tv_console": {"cn": "电视柜（台面 + 开放格 + 线材）", "size": Vector3(2.40, 0.52, 0.46),
        "anchor": "floor", "body": true, "tris": 450, "build": "tv_console", "replaces": "tv_stand"},
    "rug_oriental": {"cn": "手工地毯（边框 + 中心菱形 + 流苏）", "size": Vector3(3.40, 0.03, 2.60),
        "anchor": "floor", "body": false, "tris": 50, "build": "rug_oriental", "replaces": "rug"},


    # ===================== 商场 =====================
    "gondola_shelf": {"cn": "中岛货架（四层 + 洞洞背板 + 商品阵）",
        "size": Vector3(2.60, 1.85, 1.10), "anchor": "floor", "body": true, "cover": true,
        "tris": 1080, "build": "gondola_shelf", "replaces": "shelf_long"},
    "gondola_end": {"cn": "端架（四面可见的收尾架 + 顶广告牌）",
        "size": Vector3(1.00, 1.85, 1.00), "anchor": "floor", "body": true, "cover": true,
        "tris": 290, "build": "gondola_end", "replaces": "shelf_short"},
    "checkout_lane": {"cn": "收银台（传送带 + 滚轴 + 收银机 + 立杆屏 + 袋架）",
        "size": Vector3(1.75, 2.05, 0.70), "anchor": "floor", "body": true, "cover": true,
        "tris": 370, "build": "checkout_lane", "replaces": "cash_register"},
    "shopping_cart": {"cn": "购物车（钢丝篮 + 四轮 + 童座椅）",
        "size": Vector3(0.90, 1.00, 0.62), "anchor": "floor", "body": true,
        "tris": 1010, "build": "shopping_cart", "replaces": "shopping_cart"},
    "clothing_rail": {"cn": "衣架（挂杆 + 一排衣服，每件自己垂）",
        "size": Vector3(1.60, 1.50, 0.42), "anchor": "floor", "body": true, "cover": true,
        "tris": 1130, "build": "clothing_rail", "replaces": "rack_clothes"},
    "mannequin_full": {"cn": "服装模特（无脸头 + 躯干 + 立柱，肩上搭一件）",
        "size": Vector3(0.44, 1.66, 0.30), "anchor": "floor", "body": true,
        "tris": 1010, "build": "mannequin_full", "replaces": "mannequin"},
    "vending_machine": {"cn": "自动售货机（玻璃里一排排罐 + 冷光灯箱，自己就是光源）",
        "size": Vector3(0.92, 1.92, 0.80), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 2510, "build": "vending_machine", "replaces": ""},
    "neon_sign": {"cn": "霓虹招牌（管沿矩形一圈 + 点阵字面 + 洗光）",
        "size": Vector3(3.00, 0.70, 0.14), "anchor": "hang", "body": false, "light": true,
        "tris": 80, "build": "neon_sign", "replaces": "shopfront_sign"},
    "stanchion_rope": {"cn": "围栏立柱 + 绒绳（排队/限流/展区分隔）",
        "size": Vector3(4.00, 0.98, 0.34), "anchor": "floor", "body": false,
        "tris": 870, "build": "stanchion_rope", "replaces": ""},
    "bench_mall": {"cn": "公共长椅（木条坐面 + 靠背 + 两条金属腿）",
        "size": Vector3(1.80, 0.92, 0.48), "anchor": "floor", "body": true, "cover": true,
        "tris": 170, "build": "bench_mall", "replaces": ""},
    "food_court_table": {"cn": "快餐桌椅（圆桌 + 两把注塑椅 + 桌上托盘）",
        "size": Vector3(1.75, 0.78, 1.75), "anchor": "floor", "body": true, "cover": true,
        "tris": 1240, "build": "food_court_table", "replaces": "table_cafe_round"},
    "trash_bin_public": {"cn": "公共垃圾桶（金属环身 + 袋口 + 半开翻盖）",
        "size": Vector3(0.48, 0.58, 0.48), "anchor": "floor", "body": true,
        "tris": 720, "build": "trash_bin_public", "replaces": ""},
    "arcade_cabinet": {"cn": "街机柜（斜屏 + 摇杆按钮 + 顶灯箱 + 出光）",
        "size": Vector3(0.80, 1.72, 0.90), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 390, "build": "arcade_cabinet", "replaces": "arcade_cabinet"},


    # ===================== 旅馆 =====================
    "reception_desk": {"cn": "前台（弧面柜身 + 石材台面 + 背柜 + 号牌）",
        "size": Vector3(3.20, 1.98, 1.30), "anchor": "floor", "body": true, "cover": true,
        "tris": 250, "build": "reception_desk", "replaces": "service_counter"},
    "key_cabinet": {"cn": "钥匙柜（30 格抽屉阵 + 每格黄铜号牌）",
        "size": Vector3(1.06, 1.00, 0.24), "anchor": "hang", "body": false,
        "tris": 1140, "build": "key_cabinet", "replaces": ""},
    "luggage_cart": {"cn": "行李车（黄铜四柱 + 四轮 + 捆带 + 车上一只箱）",
        "size": Vector3(0.72, 1.62, 0.58), "anchor": "floor", "body": true,
        "tris": 1260, "build": "luggage_cart", "replaces": ""},
    "ice_machine": {"cn": "制冰机（取冰口翻门 + 指示牌 + 电源灯）",
        "size": Vector3(0.74, 1.42, 0.62), "anchor": "floor", "body": true, "cover": true,
        "tris": 170, "build": "ice_machine", "replaces": ""},
    "bathroom_sink": {"cn": "洗手台（瓷砖柜 + 大理石台面 + 瓷盆 + 龙头 + 挂巾）",
        "size": Vector3(0.96, 0.80, 0.52), "anchor": "floor", "body": true, "cover": true,
        "tris": 800, "build": "bathroom_sink", "replaces": "vanity"},
    "toilet_ceramic": {"cn": "马桶（水箱 + lathe 鼓肚 + 座圈 + 掀起的盖板）",
        "size": Vector3(0.42, 0.80, 0.70), "anchor": "floor", "body": true, "cover": true,
        "tris": 1130, "build": "toilet_ceramic", "replaces": "toilet"},
    "bathtub": {"cn": "浴缸（四壁 + 缸沿压边 + 龙头 + 手持花洒软管 + 搭巾）",
        "size": Vector3(1.60, 0.60, 0.80), "anchor": "floor", "body": true, "cover": true,
        "tris": 440, "build": "bathtub", "replaces": "washbowl"},
    "towel_rail": {"cn": "毛巾杆 + 两条挂巾", "size": Vector3(0.66, 1.16, 0.12),
        "anchor": "hang", "body": false, "tris": 350, "build": "towel_rail", "replaces": ""},
    "room_sign": {"cn": "客房门牌（点阵房号 + 门铃 + 上方门灯，真挂灯）",
        "size": Vector3(0.34, 0.20, 0.08), "anchor": "hang", "body": false, "light": true,
        "tris": 110, "build": "room_sign", "replaces": ""},
    "room_service_tray": {"cn": "送餐托盘（圆顶餐盖 + 杯 + 兜起的餐巾）",
        "size": Vector3(0.48, 0.14, 0.36), "anchor": "surface", "body": false,
        "tris": 1240, "build": "room_service_tray", "replaces": ""},
    "mini_bar": {"cn": "迷你吧柜（玻璃门 + 里面两排瓶子 + 铜把手）",
        "size": Vector3(0.72, 0.98, 0.48), "anchor": "floor", "body": true, "cover": true,
        "tris": 1490, "build": "mini_bar", "replaces": ""},
    "suitcase": {"cn": "行李箱（壳 + 中缝拉链 + 提把 + 拉杆 + 四轮）",
        "size": Vector3(0.48, 1.04, 0.26), "anchor": "floor", "body": true,
        "tris": 690, "build": "suitcase", "replaces": ""},
    "door_mat": {"cn": "地垫（绒边 + 印字 WELCOME）", "size": Vector3(0.74, 0.03, 0.46),
        "anchor": "floor", "body": false, "tris": 60, "build": "door_mat", "replaces": ""},


    # ===================== 监狱 =====================
    "cell_bunk": {"cn": "牢房双层床（钢架 + 薄褥 + 侧梯）",
        "size": Vector3(0.98, 1.80, 2.00), "anchor": "floor", "body": true, "cover": true,
        "tris": 1250, "build": "cell_bunk", "replaces": "bed_single"},
    "cell_sink_toilet": {"cn": "不锈钢盥洗一体件（池 + 便器 + 脚踏冲水）",
        "size": Vector3(0.92, 0.86, 0.44), "anchor": "floor", "body": true,
        "tris": 850, "build": "cell_sink_toilet", "replaces": ""},
    "barred_panel": {"cn": "栅栏窗（竖栅 + 上下横撑，只挡人不挡视线）",
        "size": Vector3(1.20, 1.10, 0.06), "anchor": "hang", "body": false,
        "tris": 560, "build": "barred_panel", "replaces": ""},
    "wall_locker": {"cn": "铁皮储物柜（一排门 + 通风槽 + 把手）",
        "size": Vector3(1.90, 1.81, 0.46), "anchor": "floor", "body": true, "cover": true,
        "tris": 380, "build": "wall_locker", "replaces": ""},
    "control_panel": {"cn": "控制柜（仪表 + 会闪的指示灯 + 开关）",
        "size": Vector3(1.20, 1.63, 0.36), "anchor": "floor", "body": true, "cover": true,
        "tris": 1100, "build": "control_panel", "replaces": ""},
    "searchlight_pole": {"cn": "探照灯杆（平台 + 来回扫的灯头，真挂聚光）",
        "size": Vector3(1.24, 4.30, 1.24), "anchor": "floor", "body": false, "light": true,
        "tris": 1200, "build": "searchlight_pole", "replaces": ""},
    "cctv_camera": {"cn": "监控云台（缓慢来回转 + 常亮红点）",
        "size": Vector3(0.20, 0.36, 0.16), "anchor": "ceiling", "body": false,
        "tris": 400, "build": "cctv_camera", "replaces": ""},
    "guard_desk": {"cn": "值班台（台面 + 两台监控小屏 + 对讲机 + 凉咖啡）",
        "size": Vector3(1.80, 1.12, 0.72), "anchor": "floor", "body": true, "cover": true,
        "tris": 340, "build": "guard_desk", "replaces": ""},
    "interrogation_set": {"cn": "审讯桌椅（钢桌 + 中央固定环 + 两椅 + 吊灯）",
        "size": Vector3(1.40, 2.35, 2.36), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 1210, "build": "interrogation_set", "replaces": ""},
    "floor_grate": {"cn": "地面排水格栅（框 + 一排条）",
        "size": Vector3(0.80, 0.03, 0.40), "anchor": "floor", "body": false,
        "tris": 210, "build": "floor_grate", "replaces": ""},
    "concrete_barrier": {"cn": "水泥隔离墩（斜台 + 吊装环 + 反光条）",
        "size": Vector3(1.60, 0.94, 0.52), "anchor": "floor", "body": true, "cover": true,
        "tris": 280, "build": "concrete_barrier", "replaces": ""},
    "prison_tray": {"cn": "牢饭餐盘（分格钢盘 + 一只杯）",
        "size": Vector3(0.46, 0.06, 0.32), "anchor": "surface", "body": false,
        "tris": 200, "build": "prison_tray", "replaces": ""},
    "fire_extinguisher": {"cn": "灭火器（红罐 + 顶阀 + 喷管 + 标识带）",
        "size": Vector3(0.20, 0.50, 0.16), "anchor": "hang", "body": false,
        "tris": 570, "build": "fire_extinguisher", "replaces": ""},


    # ===================== 图书馆 =====================
    "stacks_bay": {"cn": "双面书库架（钢柱 + 共享层板 + 四面书阵 + 两端分类牌）",
        "size": Vector3(2.60, 1.85, 0.60), "anchor": "floor", "body": true, "cover": true,
        "tris": 1150, "build": "stacks_bay", "replaces": "shelf_long"},
    "library_table": {"cn": "阅览桌（厚木面 + 中缝书挡 + 榫接腿 + 下层行李板）",
        "size": Vector3(1.76, 0.80, 1.02), "anchor": "floor", "body": true, "cover": true,
        "tris": 420, "build": "library_table", "replaces": "table_dining"},
    "reading_lamp": {"cn": "绿罩阅读灯（黄铜座 + 斜扣玻璃罩 + 真白炽光）",
        "size": Vector3(0.32, 0.24, 0.17), "anchor": "surface", "body": false, "light": true,
        "tris": 1300, "build": "reading_lamp", "replaces": ""},
    "card_catalog": {"cn": "目录卡片柜（4×3 抽屉面 + 铜拉环 + 拉开的一格 + 斜面标牌）",
        "size": Vector3(1.10, 0.96, 0.76), "anchor": "floor", "body": true, "cover": true,
        "tris": 1160, "build": "card_catalog", "replaces": ""},
    "lending_desk": {"cn": "借还书台（台面 + 前沿交易台 + 还书口 + 日期章 + 小显示器）",
        "size": Vector3(3.42, 0.95, 0.66), "anchor": "floor", "body": true, "cover": true,
        "tris": 230, "build": "lending_desk", "replaces": "counter"},
    "book_cart": {"cn": "还书推车（两层带围边 + 推手 + 四轮 + 车上一排乱书）",
        "size": Vector3(0.92, 0.98, 0.60), "anchor": "floor", "body": true,
        "tris": 980, "build": "book_cart", "replaces": ""},
    "rolling_ladder": {"cn": "移动爬梯（微微靠向书架 + 六级踏棍 + 小平台 + 扶手环 + 脚轮）",
        "size": Vector3(0.56, 2.58, 0.62), "anchor": "floor", "body": true,
        "tris": 650, "build": "rolling_ladder", "replaces": ""},
    "study_carrel": {"cn": "自习隔间（三面围板 + 搁书小板 + 一盏真发光的夹灯）",
        "size": Vector3(1.44, 1.42, 0.70), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 790, "build": "study_carrel", "replaces": "desk"},
    "globe_stand": {"cn": "落地地球仪（世界地图贴图 + 23.5° 斜轴 + 子午环，缓慢自转）",
        "size": Vector3(0.56, 1.14, 0.44), "anchor": "floor", "body": true,
        "tris": 1580, "build": "globe_stand", "replaces": ""},
    "newspaper_rack": {"cn": "报刊架（两侧框 + 三层斜板 + 每层一叠折报 + NEWS 牌）",
        "size": Vector3(0.86, 1.40, 0.50), "anchor": "floor", "body": true,
        "tris": 180, "build": "newspaper_rack", "replaces": ""},
    "archive_boxes": {"cn": "档案盒一排（牛皮纸盒各自宽高不同 + 白标签 + 斜靠的盖）",
        "size": Vector3(1.20, 0.40, 0.34), "anchor": "surface", "body": false,
        "tris": 200, "build": "archive_boxes", "replaces": "box_low"},
    "shelf_sign": {"cn": "书架分类牌（铜框 + 点阵数字 + 两只上墙夹片）",
        "size": Vector3(0.30, 0.15, 0.08), "anchor": "hang", "body": false,
        "tris": 110, "build": "shelf_sign", "replaces": ""},
    "microfiche_reader": {"cn": "缩微胶片阅读机（亮着的屏 + 斜控制台 + 18 键键盘阵）",
        "size": Vector3(0.62, 0.60, 0.56), "anchor": "surface", "body": false, "light": true,
        "tris": 350, "build": "microfiche_reader", "replaces": ""},

    # ===================== 博物馆 =====================
    # 这一整组 replaces 都留空：博物馆这张图还不存在，白模表里没有可对位的规格。
    # 等真做图的时候再按当时的 furniture_kit 逐条认，别提前指一个对不上外接盒的。
    "display_vitrine": {"cn": "落地玻璃展柜（石座 + 钢柱 + 前面那块玻璃真可碎）",
        "size": Vector3(1.26, 1.85, 0.86), "anchor": "floor", "body": true, "cover": true,
        "tris": 1550, "build": "display_vitrine", "replaces": ""},
    "pedestal_sculpt": {"cn": "展台抽象雕塑（方座 + 三块超椭球叠 + 铜铭牌）",
        "size": Vector3(0.80, 1.92, 0.80), "anchor": "floor", "body": true, "cover": true,
        "tris": 600, "build": "pedestal_sculpt", "replaces": ""},
    "paint_gilt": {"cn": "大厅鎏金大画（斜接线脚框 + 画布内凹一台阶）",
        "size": Vector3(1.52, 1.12, 0.13), "anchor": "hang", "body": false,
        "tris": 170, "build": "paint_gilt", "replaces": ""},
    "rope_barrier": {"cn": "围栏金链（三立柱 + 两段悬链 + 逐环交错的链环）",
        "size": Vector3(3.24, 0.95, 0.24), "anchor": "floor", "body": false,
        "tris": 1910, "build": "rope_barrier", "replaces": ""},
    "wall_label": {"cn": "展品说明牌（磨砂面 + 点阵编号 + 两颗铜钉）",
        "size": Vector3(0.36, 0.20, 0.03), "anchor": "hang", "body": false,
        "tris": 420, "build": "wall_label", "replaces": ""},
    "info_kiosk": {"cn": "触控导览台（斜屏真发光 + 立杆 + 石座 + 号牌）",
        "size": Vector3(0.58, 1.22, 0.44), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 60, "build": "info_kiosk", "replaces": ""},
    "statue_bust": {"cn": "大理石半身像（lathe 胸廓 + 压出侧脸 + 垂下来的披袍）",
        "size": Vector3(0.66, 1.55, 0.56), "anchor": "floor", "body": true, "cover": true,
        "tris": 780, "build": "statue_bust", "replaces": ""},
    "spotlight_track": {"cn": "展厅轨道射灯（三个灯头但只挂一盏光，见文件头那条账）",
        "size": Vector3(2.40, 0.30, 0.20), "anchor": "ceiling", "body": false, "light": true,
        "tris": 810, "build": "spotlight_track", "replaces": ""},
    "bench_museum": {"cn": "展厅长凳（软包坐面 + 垫板 + 两条木腿 + 横撑）",
        "size": Vector3(1.80, 0.50, 0.46), "anchor": "floor", "body": true, "cover": true,
        "tris": 250, "build": "bench_museum", "replaces": ""},
    "cloche_display": {"cn": "玻璃罩展台（木台 + lathe 钟罩 + 一碗三币）",
        "size": Vector3(0.62, 1.30, 0.62), "anchor": "floor", "body": true, "cover": true,
        "tris": 910, "build": "cloche_display", "replaces": ""},
    "amphora": {"cn": "双耳陶瓶（lathe 瓶身 + 两道纹带 + 两只扫掠耳）",
        "size": Vector3(0.42, 0.60, 0.34), "anchor": "surface", "body": false,
        "tris": 1170, "build": "amphora", "replaces": ""},
    "mosaic_panel": {"cn": "地面镶嵌展板（外圈石材 + 中间一块花心拼花）",
        "size": Vector3(1.60, 0.05, 1.60), "anchor": "floor", "body": false,
        "tris": 60, "build": "mosaic_panel", "replaces": ""},
    "gallery_partition": {"cn": "活动展墙（布面板 + 上下钢夹条 + 配重脚 + 墙上画与牌）",
        "size": Vector3(2.46, 2.32, 0.48), "anchor": "floor", "body": true, "cover": true,
        "tris": 690, "build": "gallery_partition", "replaces": ""},

    # ===================== 电视台 =====================
    # 与博物馆同理：这张图还不存在，replaces 全留空，等做图时按当时的白模表逐条认。
    "news_desk": {"cn": "主播台（弧面柜身 + 石材台面 + 发光台标 + 三张错开的稿子）",
        "size": Vector3(2.46, 0.94, 1.00), "anchor": "floor", "body": true, "cover": true,
        "tris": 260, "build": "news_desk", "replaces": ""},
    "studio_light_rig": {"cn": "演播室灯架（三脚 + 横臂 + 两盏菲涅尔聚光，真挂两盏光）",
        "size": Vector3(1.60, 2.88, 1.24), "anchor": "floor", "body": false, "light": true,
        "tris": 1660, "build": "studio_light_rig", "replaces": ""},
    "camera_studio": {"cn": "演播室摄像机（三脚云台 + 遮光斗 + 顶置取景器 + 会闪的 REC 灯）",
        "size": Vector3(0.70, 1.60, 0.95), "anchor": "floor", "body": false,
        "tris": 780, "build": "camera_studio", "replaces": ""},
    "teleprompter": {"cn": "提词器（朝上亮的屏 + 45° 分光玻璃 + 遮光罩）",
        "size": Vector3(0.46, 1.42, 0.46), "anchor": "floor", "body": false, "light": true,
        "tris": 160, "build": "teleprompter", "replaces": ""},
    "monitor_wall": {"cn": "监视墙（3×3 九块不同画面的屏，整面只挂一盏光 + 一排闪灯）",
        "size": Vector3(2.40, 1.55, 0.20), "anchor": "hang", "body": false, "light": true,
        "tris": 700, "build": "monitor_wall", "replaces": ""},
    "control_console": {"cn": "导播台（斜面 + 8 轨推子 + 两摇杆 + 一排会闪的按钮）",
        "size": Vector3(2.24, 0.95, 0.90), "anchor": "floor", "body": true, "cover": true,
        "light": true, "tris": 900, "build": "control_console", "replaces": ""},
    "green_screen": {"cn": "绿幕（绷起来的布面 curtain_mesh + 上下压条 + 钢管与布夹）",
        "size": Vector3(4.90, 2.90, 0.50), "anchor": "floor", "body": false,
        "tris": 860, "build": "green_screen", "replaces": ""},
    "boom_mic": {"cn": "吊杆话筒（立杆 + 斜吊臂 + 话筒 + 毛罩 + 垂下来的一根线）",
        "size": Vector3(1.84, 2.32, 0.40), "anchor": "floor", "body": false,
        "tris": 820, "build": "boom_mic", "replaces": ""},
    "cable_spool": {"cn": "电缆盘（木法兰 + 鼓芯 + 九圈缠线 + 拖出来的一段缆）",
        "size": Vector3(0.86, 0.68, 0.44), "anchor": "floor", "body": false,
        "tris": 970, "build": "cable_spool", "replaces": ""},
    "floor_marks": {"cn": "地面定位标记（深色地垫 + 黄胶带 T 字 + 四个角标 + CAM 号牌）",
        "size": Vector3(1.60, 0.36, 1.60), "anchor": "floor", "body": false,
        "tris": 150, "build": "floor_marks", "replaces": ""},
    "podium_broadcast": {"cn": "发言台（斜台 + 两支小话筒 + 前面 PRESS 号牌）",
        "size": Vector3(0.68, 1.40, 0.55), "anchor": "floor", "body": true, "cover": true,
        "tris": 910, "build": "podium_broadcast", "replaces": ""},
    "studio_chair": {"cn": "演播转椅（五星脚与轮全实例化 + 气压杆 + 软包坐背）",
        "size": Vector3(0.68, 1.02, 0.61), "anchor": "floor", "body": false,
        "tris": 740, "build": "studio_chair", "replaces": ""},
    "sign_on_air": {"cn": "ON AIR 灯箱（铝壳 + 点阵字面 + 一盏会频闪的光）",
        "size": Vector3(0.62, 0.28, 0.20), "anchor": "hang", "body": false, "light": true,
        "tris": 60, "build": "sign_on_air", "replaces": ""},

    # ===================== 类四合院 =====================
    "screen_wall": {"cn": "影壁（石基 + 砖壁 + 中心白石雕花 + 一道瓦檐与滴瓦）",
        "size": Vector3(2.96, 2.95, 0.70), "anchor": "floor", "body": true, "cover": true,
        "tris": 420, "build": "screen_wall", "replaces": ""},
    "stone_drum": {"cn": "抱鼓石（方座 + 枭线 + 一面立鼓 + 鼓顶小兽）",
        "size": Vector3(0.52, 0.78, 0.34), "anchor": "floor", "body": true,
        "tris": 1120, "build": "stone_drum", "replaces": ""},
    "lantern_red": {"cn": "红灯笼（红纱身 lathe + 金边 + 穗子 + 一盏暖光，会随风轻摆）",
        "size": Vector3(0.32, 0.76, 0.32), "anchor": "ceiling", "body": false, "light": true,
        "tris": 1970, "build": "lantern_red", "replaces": ""},
    "moon_gate": {"cn": "月亮门（两侧砖墩 + 一圈各自转身的砖 + 门槛；不挂碰撞）",
        "size": Vector3(2.84, 2.52, 0.52), "anchor": "floor", "body": false,
        "tris": 380, "build": "moon_gate", "replaces": ""},
    "roof_eave": {"cn": "一段屋檐（椽子一排实例化 + 望板 + 斜瓦面 + 檐口瓦当）",
        "size": Vector3(3.16, 0.60, 1.16), "anchor": "hang", "body": false,
        "tris": 1230, "build": "roof_eave", "replaces": ""},
    "stone_table_set": {"cn": "石桌与两只鼓凳（整块石头的分量靠厚与枭线）",
        "size": Vector3(2.30, 0.80, 1.24), "anchor": "floor", "body": true, "cover": true,
        "tris": 2030, "build": "stone_table_set", "replaces": ""},
    "lotus_jar": {"cn": "荷花缸（大瓷缸 + 水面 + 三片荷叶 + 一朵两层花瓣的荷花）",
        "size": Vector3(0.92, 1.00, 0.90), "anchor": "floor", "body": true, "cover": true,
        "tris": 1000, "build": "lotus_jar", "replaces": ""},
    "lattice_door": {"cn": "格栅门两扇（木框 + 直格 + 中心菱花 + 门环；不做开合）",
        "size": Vector3(1.30, 2.08, 0.12), "anchor": "floor", "body": false,
        "tris": 1430, "build": "lattice_door", "replaces": ""},
    "courtyard_pillar": {"cn": "红漆廊柱（石柱础 + 漆柱身 + 柱头 + 两侧雀替）",
        "size": Vector3(0.42, 3.00, 0.42), "anchor": "floor", "body": true, "cover": true,
        "tris": 490, "build": "courtyard_pillar", "replaces": ""},
    "stone_lane": {"cn": "石板路（五块各自转身的铺路石 + 缝里一撮撮草）",
        "size": Vector3(2.20, 0.06, 0.90), "anchor": "floor", "body": false,
        "tris": 170, "build": "stone_lane", "replaces": ""},
    "well_ring": {"cn": "水井（石圈 + 两柱顶梁 + 辘轳 + 一根绳一只木桶 + WELL 牌）",
        "size": Vector3(1.04, 1.50, 1.04), "anchor": "floor", "body": true,
        "tris": 1300, "build": "well_ring", "replaces": ""},
    "bamboo_cluster": {"cn": "一丛竹子（五根各自倾斜的竹竿 + 每根四道节 + 三层叶簇实例化）",
        "size": Vector3(1.06, 3.10, 1.06), "anchor": "floor", "body": false,
        "tris": 1730, "build": "bamboo_cluster", "replaces": ""},
    "incense_burner": {"cn": "香炉（三足 + 鼓腹 + 两耳 + 一炉灰 + 三炷带火头的香）",
        "size": Vector3(0.42, 0.60, 0.32), "anchor": "surface", "body": false,
        "tris": 1170, "build": "incense_burner", "replaces": ""},
    # ===================== 台面小物（CQB 里"搜"的对象都长在这上面） =====================
    "bottle_wine": {"cn": "酒瓶（深色玻璃 + 标签纸 + 瓶盖）", "size": Vector3(0.09, 0.31, 0.09),
        "anchor": "surface", "body": false, "tris": 660, "build": "bottle_wine", "replaces": "bottle"},
    "mug_ceramic": {"cn": "马克杯（把手 + 杯内阴影）", "size": Vector3(0.12, 0.10, 0.09),
        "anchor": "surface", "body": false, "tris": 520, "build": "mug_ceramic", "replaces": ""},
    "plate_stack": {"cn": "叠起来的盘子（瓷边高光）", "size": Vector3(0.26, 0.12, 0.26),
        "anchor": "surface", "body": false, "tris": 670, "build": "plate_stack", "replaces": ""},
    "books_stack": {"cn": "一摞书（书口纸页 + 封面磨损）", "size": Vector3(0.24, 0.17, 0.24),
        "anchor": "surface", "body": false, "tris": 170, "build": "books_stack", "replaces": ""},
    "vase_ceramic": {"cn": "陶瓷花瓶（车削 + 釉面）", "size": Vector3(0.18, 0.30, 0.18),
        "anchor": "surface", "body": false, "tris": 800, "build": "vase_ceramic", "replaces": ""},
    "trash_pile": {"cn": "垃圾堆（纸团 + 罐子 + 袋）", "size": Vector3(0.50, 0.34, 0.42),
        "anchor": "floor", "body": false, "tris": 900, "build": "trash_pile", "replaces": ""},
    "picture_small": {"cn": "小相框（桌面摆着，玻璃反光）", "size": Vector3(0.16, 0.24, 0.10),
        "anchor": "surface", "body": false, "tris": 50, "build": "picture_small", "replaces": ""},
    "radio_alarm": {"cn": "闹钟收音机（LED 时间在走 + 旋钮；它自己不发光照亮房间）", "size": Vector3(0.24, 0.26, 0.14),
        "anchor": "surface", "body": false, "tris": 790, "build": "radio_alarm",
        "replaces": ""},
}


static func has(key: String) -> bool:
    return DEFS.has(key)


static func info(key: String) -> Dictionary:
    return DEFS.get(key, {})


static func keys() -> Array:
    var out: Array = DEFS.keys()
    out.sort()
    return out


static func keys_by_tag(tag: String) -> Array:
    var out: Array = []
    for k in DEFS.keys():
        var d: Dictionary = DEFS[k]
        if tag == "light" and bool(d.get("light", false)):
            out.append(k)
        elif tag == "body" and bool(d.get("body", false)):
            out.append(k)
        elif tag == "cover" and bool(d.get("cover", false)):
            out.append(k)
        elif tag == "glass" and String(d.get("pen", "")) == "glass":
            out.append(k)
        elif tag == "cn" and d.has("cn"):
            out.append(k)
    out.sort()
    return out


static func size_of(d: Dictionary) -> Vector3:
    return d["size"]


## 规格名 → 中文名（实验场里的标签、以及替换清单都用这一句）
static func label(key: String) -> String:
    var d: Dictionary = DEFS[key]
    var rep := String(d.get("replaces", ""))
    if rep == "":
        return String(d["cn"])
    return "%s\n顶替白模：%s" % [d["cn"], rep]


## 造一件成品。opts 里除了各 builder 自己的参数，通用项：
##   seed  随机种子（决定木纹/书脊颜色/叶片朝向），默认按规格名哈希，不碰全局随机流
static func make(key: String, opts: Dictionary = {}) -> Node3D:
    if not DEFS.has(key):
        push_warning("Props: 未登记的规格 '%s'" % key)
        return null
    var d: Dictionary = DEFS[key]
    var root := Node3D.new()
    root.name = key
    if not opts.has("seed"):
        opts["seed"] = absi(hash(key)) % 9973
    var visual := _build(String(d["build"]), opts)
    if visual != null:
        visual.name = "Visual"
        root.add_child(visual)
    _attach_body(root, d, opts)
    root.set_meta("prop", key)
    root.set_meta("prop_size", d["size"])
    root.set_meta("prop_anchor", d["anchor"])
    return root


## 放进关卡：与 furniture_kit 的 _kit_at 同一种调用形状（父节点 + 规格名 + 坐标 + 绕 Y）
static func spawn(parent: Node3D, key: String, pos: Vector3, rot_y: float = 0.0,
        opts: Dictionary = {}) -> Node3D:
    var n := make(key, opts)
    if n == null:
        return null
    parent.add_child(n)
    n.position = pos
    n.rotation.y = rot_y
    return n


static func _build(fn: String, opts: Dictionary) -> Node3D:
    match fn:
        "bulb_bare": return Lighting.bulb_bare(opts)
        "lamp_table": return Lighting.lamp_table(opts)
        "lamp_pendant": return Lighting.lamp_pendant(opts)
        "lamp_sconce": return Lighting.lamp_sconce(opts)
        "lamp_floor": return Lighting.lamp_floor(opts)
        "tube_fluorescent": return Lighting.tube_fluorescent(opts)
        "tv_flat": return Screens.tv_flat(opts)
        "tv_wall": return Screens.tv_wall(opts)
        "paint_landscape": return WallArt.paint_landscape(opts)
        "paint_portrait": return WallArt.paint_portrait(opts)
        "paint_abstract": return WallArt.paint_abstract(opts)
        "mirror_wall": return WallArt.mirror_wall(opts)
        "clock_wall": return WallArt.clock_wall(opts)
        "shelf_board": return WallArt.shelf_board(opts)
        "plant_monstera": return Plants.plant_monstera(opts)
        "plant_snake": return Plants.plant_snake(opts)
        "plant_broadleaf": return Plants.plant_broadleaf(opts)
        "plant_hanging": return Plants.plant_hanging(opts)
        "plant_dead": return Plants.plant_dead(opts)
        "glass_pane": return Glass.glass_pane(opts)
        "glass_pane_cracked": return Glass.glass_pane_cracked(opts)
        "glass_case": return Glass.glass_case(opts)
        "glass_tumbler": return Glass.glass_tumbler(opts)
        "glass_wine": return Glass.glass_wine(opts)
        "glass_jar": return Glass.glass_jar(opts)
        "sofa_3seat": return Furniture.sofa_3seat(opts)
        "armchair": return Furniture.armchair(opts)
        "table_coffee": return Furniture.table_coffee(opts)
        "table_dining": return Furniture.table_dining(opts)
        "chair_wood": return Furniture.chair_wood(opts)
        "bed_double": return Furniture.bed_double(opts)
        "nightstand": return Furniture.nightstand(opts)
        "bookshelf": return Furniture.bookshelf(opts)
        "wardrobe": return Furniture.wardrobe(opts)
        "desk_wood": return Furniture.desk_wood(opts)
        "dresser_4draw": return Furniture.dresser_4draw(opts)
        "kitchen_island": return Furniture.kitchen_island(opts)
        "fridge_tall": return Furniture.fridge_tall(opts)
        "tv_console": return Furniture.tv_console(opts)
        "rug_oriental": return Furniture.rug_oriental(opts)
        "bottle_wine": return Clutter.bottle_wine(opts)
        "mug_ceramic": return Clutter.mug_ceramic(opts)
        "plate_stack": return Clutter.plate_stack(opts)
        "books_stack": return Clutter.books_stack(opts)
        "vase_ceramic": return Clutter.vase_ceramic(opts)
        "trash_pile": return Clutter.trash_pile(opts)
        "picture_small": return Clutter.picture_small(opts)
        "radio_alarm": return Clutter.radio_alarm(opts)
        "gondola_shelf": return Mall.gondola_shelf(opts)
        "gondola_end": return Mall.gondola_end(opts)
        "checkout_lane": return Mall.checkout_lane(opts)
        "shopping_cart": return Mall.shopping_cart(opts)
        "clothing_rail": return Mall.clothing_rail(opts)
        "mannequin_full": return Mall.mannequin(opts)
        "vending_machine": return Mall.vending_machine(opts)
        "neon_sign": return Mall.neon_sign(opts)
        "stanchion_rope": return Mall.stanchion_rope(opts)
        "bench_mall": return Mall.bench_mall(opts)
        "food_court_table": return Mall.food_court_table(opts)
        "trash_bin_public": return Mall.trash_bin_public(opts)
        "arcade_cabinet": return Mall.arcade_cabinet(opts)
        "reception_desk": return Hotel.reception_desk(opts)
        "key_cabinet": return Hotel.key_cabinet(opts)
        "luggage_cart": return Hotel.luggage_cart(opts)
        "ice_machine": return Hotel.ice_machine(opts)
        "bathroom_sink": return Hotel.bathroom_sink(opts)
        "toilet_ceramic": return Hotel.toilet_ceramic(opts)
        "bathtub": return Hotel.bathtub(opts)
        "towel_rail": return Hotel.towel_rail(opts)
        "room_sign": return Hotel.room_sign(opts)
        "room_service_tray": return Hotel.room_service_tray(opts)
        "mini_bar": return Hotel.mini_bar(opts)
        "suitcase": return Hotel.suitcase(opts)
        "door_mat": return Hotel.door_mat(opts)
        "cell_bunk": return Prison.cell_bunk(opts)
        "cell_sink_toilet": return Prison.cell_sink_toilet(opts)
        "barred_panel": return Prison.barred_panel(opts)
        "wall_locker": return Prison.wall_locker(opts)
        "control_panel": return Prison.control_panel(opts)
        "searchlight_pole": return Prison.searchlight_pole(opts)
        "cctv_camera": return Prison.cctv_camera(opts)
        "guard_desk": return Prison.guard_desk(opts)
        "interrogation_set": return Prison.interrogation_set(opts)
        "floor_grate": return Prison.floor_grate(opts)
        "concrete_barrier": return Prison.concrete_barrier(opts)
        "prison_tray": return Prison.prison_tray(opts)
        "fire_extinguisher": return Prison.fire_extinguisher(opts)
        "stacks_bay": return Library.stacks_bay(opts)
        "library_table": return Library.library_table(opts)
        "reading_lamp": return Library.reading_lamp(opts)
        "card_catalog": return Library.card_catalog(opts)
        "lending_desk": return Library.lending_desk(opts)
        "book_cart": return Library.book_cart(opts)
        "rolling_ladder": return Library.rolling_ladder(opts)
        "study_carrel": return Library.study_carrel(opts)
        "globe_stand": return Library.globe_stand(opts)
        "newspaper_rack": return Library.newspaper_rack(opts)
        "archive_boxes": return Library.archive_boxes(opts)
        "shelf_sign": return Library.shelf_sign(opts)
        "microfiche_reader": return Library.microfiche_reader(opts)
        "display_vitrine": return Museum.display_vitrine(opts)
        "pedestal_sculpt": return Museum.pedestal_sculpt(opts)
        "paint_gilt": return Museum.paint_gilt(opts)
        "rope_barrier": return Museum.rope_barrier(opts)
        "wall_label": return Museum.wall_label(opts)
        "info_kiosk": return Museum.info_kiosk(opts)
        "statue_bust": return Museum.statue_bust(opts)
        "spotlight_track": return Museum.spotlight_track(opts)
        "bench_museum": return Museum.bench_museum(opts)
        "cloche_display": return Museum.cloche_display(opts)
        "amphora": return Museum.amphora(opts)
        "mosaic_panel": return Museum.mosaic_panel(opts)
        "gallery_partition": return Museum.gallery_partition(opts)
        "news_desk": return Broadcast.news_desk(opts)
        "studio_light_rig": return Broadcast.studio_light_rig(opts)
        "camera_studio": return Broadcast.camera_studio(opts)
        "teleprompter": return Broadcast.teleprompter(opts)
        "monitor_wall": return Broadcast.monitor_wall(opts)
        "control_console": return Broadcast.control_console(opts)
        "green_screen": return Broadcast.green_screen(opts)
        "boom_mic": return Broadcast.boom_mic(opts)
        "cable_spool": return Broadcast.cable_spool(opts)
        "floor_marks": return Broadcast.floor_marks(opts)
        "podium_broadcast": return Broadcast.podium_broadcast(opts)
        "studio_chair": return Broadcast.studio_chair(opts)
        "sign_on_air": return Broadcast.sign_on_air(opts)
        "screen_wall": return Court.screen_wall(opts)
        "stone_drum": return Court.stone_drum(opts)
        "lantern_red": return Court.lantern_red(opts)
        "moon_gate": return Court.moon_gate(opts)
        "roof_eave": return Court.roof_eave(opts)
        "stone_table_set": return Court.stone_table_set(opts)
        "lotus_jar": return Court.lotus_jar(opts)
        "lattice_door": return Court.lattice_door(opts)
        "courtyard_pillar": return Court.courtyard_pillar(opts)
        "stone_lane": return Court.stone_lane(opts)
        "well_ring": return Court.well_ring(opts)
        "bamboo_cluster": return Court.bamboo_cluster(opts)
        "incense_burner": return Court.incense_burner(opts)
    push_warning("Props: 没有 builder '%s'" % fn)
    return null


## 外接碰撞盒：一件成品只有一个盒子（与白模期一致），所以寻路/穿透/掩体判定不用改。
## thin_wall 的算法与 furniture_kit 保持同一句：最薄一边 ≤0.14 会被标成薄墙、步枪穿得过。
const SOLID_MIN_EDGE := 0.14


static func _attach_body(root: Node3D, d: Dictionary, opts: Dictionary) -> void:
    if not bool(d.get("body", false)):
        return
    var size: Vector3 = d["size"]
    var thick := float(opts.get("body_thickness", 0.0))
    if thick > 0.0:
        size = Vector3(size.x, thick, size.z)
    var body := StaticBody3D.new()
    body.name = "Body"
    body.collision_layer = 1
    body.collision_mask = 0
    var cs := CollisionShape3D.new()
    # 运行时 new() 出来的节点自动名是 "@CollisionShape3D@1xx"，不写名字别人就找不到它
    # （这条在实验场回归里真红过 24 件）
    cs.name = "CollisionShape3D"
    var sh := BoxShape3D.new()
    sh.size = size
    cs.shape = sh
    body.add_child(cs)
    var anchor := String(d["anchor"])
    if anchor == "floor" or anchor == "surface":
        body.position = Vector3(0, size.y * 0.5, 0)
    elif anchor == "ceiling":
        body.position = Vector3(0, -size.y * 0.5, 0)
    else:
        body.position = Vector3.ZERO
    body.set_meta("thin_wall", minf(size.x, minf(size.y, size.z)) <= SOLID_MIN_EDGE)
    if d.has("pen"):
        body.set_meta("pen_mat", String(d["pen"]))
    if d.has("surf"):
        body.set_meta("surf", String(d["surf"]))
    body.set_meta("kit", String(d.get("replaces", "")))
    body.set_meta("prop_cover", bool(d.get("cover", false)))
    root.add_child(body)
    # 玻璃件要能把自己的碰撞体拿走（碎了之后要把这层关掉，洞口才算打开）
    var fx := _find_named(root, "GlassFx")
    if fx != null:
        fx.set("pane_body", body)


static func _find_named(n: Node, target: String) -> Node:
    if n.name == target:
        return n
    for c in n.get_children():
        var r := _find_named(c, target)
        if r != null:
            return r
    return null


## 灯具的灯（OmniLight3D/SpotLight3D）由 builder 自己建好并 add_to_group(LIGHT_GROUP)；
## 这里只做一件事：断言与统计（实验场/回归都读它）
static func lights_in(n: Node) -> Array:
    var out: Array = []
    for c in n.get_children():
        if c is Light3D:
            out.append(c)
        var sub := lights_in(c)
        for s in sub:
            out.append(s)
    return out


## 白模规格 → 成品名（关卡替换清单，一次性生成给制作人过目）
static func swap_table() -> Dictionary:
    var out := {}
    for k in DEFS.keys():
        var rep := String(DEFS[k].get("replaces", ""))
        if rep != "":
            out[rep] = k
    return out

extends RefCounted
## 程序化贴图工厂：不依赖任何外部图片文件，每种表面在运行时由像素算出来。
##
## 为什么要自己算贴图：
## - 白膜期只有纯色盒，暗房里所有表面在灯下一样平 —— 而 CQB 的氛围核心就是「灯下的表面」。
## - 素材下载受网络与授权限制（见 docs 素材渠道），程序化贴图 0 依赖、可复现、可回归断言（同种子同图）。
## - 每张图都同时输出 albedo + 高度→法线，墙面/木头在侧光下才有真正的起伏。
##
## 三条纪律：
## 1) **确定性**：噪声用自带的整数哈希（不用 randf），同 key 同尺寸必然同图 ——
##    整局随机流是布点/巡逻/物证共用的，这里抽一次 randf 就等于重洗关卡（见 README 那条纪律）。
## 2) **可平铺**：所有噪声按格点取模，边界无缝；装饰性图案（挂毯、画）允许不平铺，但只在整面用一次。
## 3) **缓存**：同 key 只生成一次，材质工厂拿到的永远是同一个 Texture2D 对象（回归按缓存条数断言）。
##
## 生成开销：256² 一张约几十毫秒，整套贴图首次生成 1~2 秒。运行时按用到的种类懒生成。

# ============================================================
#  尺寸档位（越大越清晰也越贵）
# ============================================================

const S_PETITE := 128      # 小件：书页、标签、裂纹
const S_STD := 256         # 常用：布、瓷砖、植物、画框内
const S_LARGE := 512       # 大面积：地板、墙、台面

static var _cache: Dictionary = {}

## 磁盘缓存：程序化贴图整套生成约 220 秒（实测 48 件全表），而制作人检查素材要反复开实验场。
## 所以每张图落一份到 user://propcache/<版本>/，第二次启动直接 load —— 不进仓库、不改 .gitignore。
## CACHE_VERSION：生成算法一改（参数、噪声、配色）就升一位，否则旧缓存会把"改过了"当成命中。
const CACHE_VERSION := "p1"
# Only the affected normal maps change identity; healthy albedo/roughness and
# the already-correct red-height normal families keep their existing files.
const NORMAL_V2_KEYS := [
    "wood", "crate", "fabric", "leather", "carpet", "rug", "plaster", "wall_paint",
    "tile", "marble", "concrete", "brushed", "rust", "ceramic", "paper", "soil",
    "leaf", "art", "checker", "parquet", "brick", "flag", "conpanel", "rooftile",
    "pcarpet", "peg",
]
const HEIGHT_RED := 0
const HEIGHT_ALPHA := 3
static var _disk_dir := ""
static var disk_hits := 0
static var disk_saves := 0
static var disk_enabled := true


static func _dir() -> String:
    if _disk_dir == "":
        _disk_dir = "user://propcache/" + CACHE_VERSION
        DirAccess.make_dir_recursive_absolute(_disk_dir)
    return _disk_dir


static func _path(key: String, role: String) -> String:
    var disk_role := role
    if role == "normal" and key.get_slice("|", 0) in NORMAL_V2_KEYS:
        disk_role = "normal-height2"
    # Only the two newly painted silhouettes need fresh albedo + relief files.
    if key.begins_with("leaf|broad|") or key.begins_with("leaf|monstera|"):
        disk_role += "-contour2"
    return _dir() + "/" + key.md5_text() + "." + disk_role + ".res"


## A material cache entry is a bundle, not any one of its files. An interrupted
## first-run bake must not freeze the material into a partially textured state.
static func _complete(out: Dictionary, roles: Array[String], size: int) -> bool:
    if out.size() != roles.size():
        return false
    for role in roles:
        var image := out.get(role) as Texture2D
        if image == null or image.get_width() != size or image.get_height() != size:
            return false
    return true


static func _cached(key: String, size: int, roles: Array[String] = ["albedo", "normal", "rough"]) -> Dictionary:
    # Read the memory dictionary directly; never recurse through this lookup.
    if _cache.has(key):
        var out: Dictionary = _cache[key]
        if _complete(out, roles, size):
            return out
        _cache.erase(key)
    if not disk_enabled:
        return {}
    # Check all required files first, before loading or exposing any partial data.
    var paths := {}
    for role in roles:
        var path := _path(key, role)
        if not FileAccess.file_exists(path):
            return {}
        paths[role] = path
    var out := {}
    for role in roles:
        # Bypass ResourceLoader's path cache: a repaired file at the same path
        # must be read from disk, not replaced by its previously invalid resource.
        var texture := ResourceLoader.load(paths[role], "", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
        if texture == null or texture.get_width() != size or texture.get_height() != size:
            return {}
        out[role] = texture
    # Old caches may contain exactly the right base pixels, but no mip chain.
    # Enrich those resources directly rather than rerunning procedural bakes.
    for role in roles:
        var texture: Texture2D = out[role]
        var upgraded := _ensure_mipmaps(texture, role == "normal")
        if upgraded != texture:
            out[role] = upgraded
            if ResourceSaver.save(upgraded, paths[role]) == OK:
                disk_saves += 1
    disk_hits += 1
    _cache[key] = out
    return out


static func _ensure_mipmaps(texture: Texture2D, normal_map: bool) -> Texture2D:
    var img := texture.get_image()
    if img == null or img.has_mipmaps() or (img.get_width() == 1 and img.get_height() == 1):
        return texture
    if img.generate_mipmaps(normal_map) != OK:
        return texture
    var upgraded := ImageTexture.create_from_image(img)
    for label in texture.get_meta_list():
        upgraded.set_meta(label, texture.get_meta(label))
    return upgraded


static func _store(key: String, out: Dictionary) -> void:
    _cache[key] = out
    if not disk_enabled:
        return
    for r in out.keys():
        var t: Texture2D = out[r]
        if t != null:
            var err := ResourceSaver.save(t, _path(key, String(r)))
            if err == OK:
                disk_saves += 1


static func cache_stats() -> Dictionary:
    return {"mem": _cache.size(), "disk_hits": disk_hits, "disk_saves": disk_saves,
        "dir": _dir()}


static func wipe_disk_cache() -> void:
    DirAccess.remove_absolute(_dir())
    DirAccess.make_dir_recursive_absolute(_dir())


## 已生成的贴图条数（回归用它断言「同 key 不重复产出」）
static func cached_count() -> int:
    return _cache.size()


static func has_tex(key: String) -> bool:
    return _cache.has(key)


## 只清内存映射；磁盘缓存留着（那是启动速度的来源）。要真清干净用 wipe_disk_cache()。
static func clear_cache() -> void:
    _cache.clear()
    _lattice.clear()
    _lattice_payload_bytes = 0


# ============================================================
#  噪声：自带整数哈希，可平铺，确定性
# ============================================================

## 格点哈希 → 0..1。同一个 (ix, iy, seed) 永远同一个数。
static func _hash2(ix: int, iy: int, seed: int) -> float:
    var h: int = ix * 73856093 ^ iy * 19349663 ^ seed * 83492791
    h = (h << 13) ^ h
    var n: int = 1 - (h * (h * h * 15731 + 789221) + 1376312589) & 0x7fffffff
    return 1.0 - float(n) / 1073741824.0 * 0.5


## 双线性值噪声，格点按 period 取模 → 无缝平铺。x/y 取 0..1。
## 格点表在热循环中复用 (period, seed)，每次采样是 4 个数组读 + 2 次插值。
## 有界保留跨材质的近期表；不同关卡/种子不能让查找表无限增长：
## 没这层表时整套贴图 21 秒、木纹一张 1.2 秒，哈希链是热循环里最贵的一项。
static var _lattice: Dictionary = {}
static var _lattice_payload_bytes := 0
const LATTICE_MAX_PERIOD := 160
# 两个上限分别约束 Float32 数据及小格点表的字典条目；纹理缓存不受影响。
const LATTICE_PAYLOAD_LIMIT := 2 * 1024 * 1024
const LATTICE_TABLE_LIMIT := 256


static func _lat(period: int, seed: int) -> PackedFloat32Array:
    var p := clampi(period, 1, LATTICE_MAX_PERIOD)
    # 整数键：每次采样都拼一次 "%d|%d" 字符串的话，格式化比省下的哈希还贵（实测反而慢 30%）
    var key := seed * 1024 + p
    if _lattice.has(key):
        return _lattice[key]
    var a := PackedFloat32Array()
    a.resize(p * p)
    for j in p:
        for i in p:
            a[j * p + i] = _hash2(i, j, seed)
    _lattice[key] = a
    _lattice_payload_bytes += a.size() * 4
    # Dictionary 保持插入顺序；仅在 miss 后淘汰最早的表，不在逐像素 hit 上维护次序。
    # 被淘汰的表仍可由同一确定性哈希重建。
    while _lattice_payload_bytes > LATTICE_PAYLOAD_LIMIT or _lattice.size() > LATTICE_TABLE_LIMIT:
        var oldest: int = _lattice.keys()[0]
        var old_table: PackedFloat32Array = _lattice[oldest]
        _lattice_payload_bytes -= old_table.size() * 4
        _lattice.erase(oldest)
    return a


static func vnoise(x: float, y: float, period: int, seed: int) -> float:
    var p := clampi(period, 1, LATTICE_MAX_PERIOD)
    var tab := _lat(p, seed)
    var fx := x * float(p)
    var fy := y * float(p)
    var x0 := int(floorf(fx))
    var y0 := int(floorf(fy))
    var sx := _fade(fx - float(x0))
    var sy := _fade(fy - float(y0))
    var x1 := posmod(x0 + 1, p)
    var y1 := posmod(y0 + 1, p)
    x0 = posmod(x0, p)
    y0 = posmod(y0, p)
    var a := tab[y0 * p + x0]
    var b := tab[y0 * p + x1]
    var c := tab[y1 * p + x0]
    var d := tab[y1 * p + x1]
    return lerp(lerp(a, b, sx), lerp(c, d, sx), sy)


## 分形叠加：oct 层，每层频率翻倍、权重减半。返回 0..1（按总权重归一）。
static func fbm(x: float, y: float, base_period: int, oct: int, seed: int) -> float:
    var sum := 0.0
    var norm := 0.0
    var per := maxi(base_period, 1)
    var w := 1.0
    for i in oct:
        sum += vnoise(x, y, per, seed + i * 977) * w
        norm += w
        w *= 0.5
        if per >= LATTICE_MAX_PERIOD:
            break                   # 到顶了就别再翻倍：只是多建一张没人看的表
        per = mini(per * 2, LATTICE_MAX_PERIOD)
    return sum / maxf(norm, 0.0001)


static func _fade(t: float) -> float:
    return t * t * (3.0 - 2.0 * t)


## 正弦：角度制，避免各生成器里到处写 PI（这台的内置函数名是 deg_to_rad，不是 degrees_to_rad）
static func _sin0(deg: float) -> float:
    return sin(deg * 0.0174532925199433)


static func _cos0(deg: float) -> float:
    return cos(deg * 0.0174532925199433)


# ============================================================
#  图像工具
# ============================================================

## 从字节建贴图。srgb=true 是颜色图（材质侧要开 albedo_texture_force_srgb 才不会发白），
## false 是法线/粗糙/高度这类数据图（按原始值采样）。
## 实测这台 4.7 的 Texture2D **没有 set_flag/Flags 枚举**（has_method("set_flag") = false），
## 所以过滤方式与平铺只能在材质侧设：BaseMaterial3D.texture_filter / uv1_scale。
static func make_tex(bytes: PackedByteArray, size: int, srgb: bool, normal_map: bool = false) -> ImageTexture:
    var img := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, bytes)
    if img == null:
        return null
    # The material already uses mip filtering, but ImageTexture needs actual levels.
    # Normal levels are vectors: specifically renormalize only those, never roughness or colour.
    if size > 1:
        img.generate_mipmaps(normal_map)
    var t := ImageTexture.create_from_image(img)
    t.set_meta("srgb", srgb)
    return t


## 颜色图是否该按 sRGB 解码（材质工厂据此开 force_srgb）
static func is_srgb(t: Texture2D) -> bool:
    if t == null or not t.has_meta("srgb"):
        return false
    return bool(t.get_meta("srgb"))


## 平滑阶跃（GDScript 没有 shader 里的 smoothstep）
static func _sstep(a: float, b: float, x: float) -> float:
    var t := clampf((x - a) / maxf(b - a, 0.000001), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


## 小数部分（GDScript 没有 fract）
static func _fr(x: float) -> float:
    return x - floorf(x)


## 字节缓冲写入助手（避免每次 new Color）
static func _put(px: PackedByteArray, size: int, x: int, y: int, r: float, g: float, b: float, a: float = 1.0) -> void:
    var i := (y * size + x) * 4
    px[i] = int(clampf(r, 0.0, 1.0) * 255.0)
    px[i + 1] = int(clampf(g, 0.0, 1.0) * 255.0)
    px[i + 2] = int(clampf(b, 0.0, 1.0) * 255.0)
    px[i + 3] = int(clampf(a, 0.0, 1.0) * 255.0)


static func _alloc(size: int, fill: float = 1.0, alpha: float = 1.0) -> PackedByteArray:
    var px := PackedByteArray()
    px.resize(size * size * 4)
    var v := int(fill * 255.0)
    var av := int(alpha * 255.0)
    for i in range(0, px.size(), 4):
        px[i] = v
        px[i + 1] = v
        px[i + 2] = v
        px[i + 3] = av
    return px


## Periodic central differences from the channel containing actual height.
## Some generators pack height in alpha, others use grayscale RGB; never confuse them.
static func normal_from_height(px: PackedByteArray, size: int, strength: float,
        height_channel: int = HEIGHT_RED) -> PackedByteArray:
    var out := _alloc(size, 0.5)
    for y in size:
        for x in size:
            var hl := _h(px, size, posmod(x - 1, size), y, height_channel)
            var hr := _h(px, size, posmod(x + 1, size), y, height_channel)
            var hd := _h(px, size, x, posmod(y - 1, size), height_channel)
            var hu := _h(px, size, x, posmod(y + 1, size), height_channel)
            var dx := (hl - hr) * strength
            var dy := (hd - hu) * strength
            var nz := 1.0
            var len := sqrt(dx * dx + dy * dy + nz * nz)
            _put(out, size, x, y, (dx / len) * 0.5 + 0.5, (dy / len) * 0.5 + 0.5, (nz / len) * 0.5 + 0.5)
    return out


static func _h(px: PackedByteArray, size: int, x: int, y: int, height_channel: int) -> float:
    return float(px[(y * size + x) * 4 + height_channel]) / 255.0


static func _flat_normal(size: int) -> PackedByteArray:
    var out := _alloc(size, 0.5)
    for i in range(2, out.size(), 4):
        out[i] = 255
    return out


## 亮度扰动（把同一张 albedo 用作粗糙图的省事写法：越暗越粗糙）
static func rough_from_albedo(px: PackedByteArray, size: int, base: float, span: float) -> PackedByteArray:
    var out := _alloc(size)
    for y in size:
        for x in size:
            var i := (y * size + x) * 4
            var lum := (float(px[i]) * 0.299 + float(px[i + 1]) * 0.587 + float(px[i + 2]) * 0.114) / 255.0
            _put(out, size, x, y, 1.0, 1.0, 1.0, clampf(base + (1.0 - lum) * span, 0.0, 1.0))
    return out


# ============================================================
#  一、木
# ============================================================

## 板材（地板／家具面）：年轮 + 细纹 + 结疤 + 板缝。tone 是基色。
static func wood(tone: Color, seed: int, planks: int = 4, size: int = S_LARGE,
        grain_gain: float = 1.0, seam_dark: float = 0.55) -> Dictionary:
    var key := "wood|%s|%d|%d|%d|%f|%f" % [tone.to_html(), seed, planks, size, grain_gain, seam_dark]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var plank_w := 1.0 / float(maxi(planks, 1))
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            # 落在第几块板：板沿 z 方向排，缝在 v 的整数分界
            var idx := int(u / plank_w)
            var in_plank := (u - float(idx) * plank_w) / plank_w
            var off := _hash2(idx, 7, seed)               # 每块板自己的相位与色偏
            var warp := fbm(in_plank * 0.6 + off, v, 6, 4, seed + idx * 31)
            # 年轮：沿板长方向拉长的同心带
            var rings := _sin0((in_plank * 3.2 + warp * 0.9 + off * 7.0) * 172.0)
            var fine := fbm(in_plank * 3.0 + off, v * 24.0, 40, 3, seed + 501)
            var grain := rings * 0.16 * grain_gain + (fine - 0.5) * 0.20 * grain_gain
            # 结疤：每块板 0~1 个，半径内做同心椭圆 + 深色
            var knot := _knot(in_plank, v, idx, off, seed)
            var shade := 1.0 + grain + (off - 0.5) * 0.16 - knot * 0.42
            # 板缝：in_plank 两端压暗 + 高度掉下去
            var seam := 1.0
            var edge := minf(in_plank, 1.0 - in_plank)
            if edge < 0.012:
                seam = seam_dark
            var seam_px := 0.0
            if edge < 0.012:
                seam_px = 1.0 - edge / 0.012
            _put(px, size, x, y,
                tone.r * shade * seam, tone.g * shade * seam, tone.b * shade * seam)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                0.5 + grain * 0.9 + knot * 0.3 - seam_px * 0.85)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.4, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.62, 0.22), size, false),
    }
    _store(key, out)
    return out


## 细木工／贴面：纹理更密更匀，缎面感
static func veneer(tone: Color, seed: int, size: int = S_STD) -> Dictionary:
    return wood(tone, seed, 1, size, 0.5, 1.0)


## 木箱板／胶合板：毛、有碎屑边、颜色发灰
static func crate(tone: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "crate|%s|%d|%d" % [tone.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var streak := fbm(u * 2.0, v * 9.0, 16, 4, seed)
            var fuzz := fbm(u * 30.0, v * 30.0, 64, 2, seed + 91)
            var ply := _sin0(v * 360.0 * 3.0) * 0.03
            var shade := 0.86 + streak * 0.30 + (fuzz - 0.5) * 0.22 + ply
            _put(px, size, x, y, tone.r * shade, tone.g * shade * 0.98, tone.b * shade * 0.94)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + (fuzz - 0.5) * 0.5 + streak * 0.25)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.8, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.72, 0.20), size, false),
    }
    _store(key, out)
    return out


## 结疤：返回 0..1 的暗度权重。疤沿板长方向（v）被拉长，位置由板号哈希决定 ——
## 同一种子永远同一块疤（确定性，不碰全局随机流）。
static func _knot(pu: float, v: float, idx: int, off: float, seed: int) -> float:
    if off < 0.34:
        return 0.0
    var ku := 0.18 + _hash2(idx, 21, seed) * 0.62
    var kv := 0.12 + _hash2(idx, 13, seed) * 0.76
    var du := (pu - ku) * 3.2
    var dv := (v - kv) * 1.15
    var d := sqrt(du * du + dv * dv)
    if d > 1.0:
        return 0.0
    var rings := 0.5 + 0.5 * _sin0(d * 560.0)
    return clampf((1.0 - d) * (0.6 + rings * 0.55), 0.0, 1.0)


# ============================================================
#  二、布／皮
# ============================================================

## 织物：经纬交织 + 绒毛 + 磨损色斑。用于沙发、靠垫、窗帘、床品。
static func fabric(base: Color, seed: int, thread: int = 40, size: int = S_STD,
        wear: float = 0.22) -> Dictionary:
    var key := "fabric|%s|%d|%d|%d|%f" % [base.to_html(), seed, thread, size, wear]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var tw := float(posmod(x, thread)) / float(thread)
            var tv := float(posmod(y, thread)) / float(thread)
            # 斜纹：上纬线在奇数行错半格
            var warp_up := _sin0((u * float(thread) + v * 0.5) * 360.0) > 0.0
            var bump := (0.5 + 0.5 * (1.0 if warp_up else -1.0))
            var rib := (0.5 + 0.5 * _sin0((u * float(thread)) * 720.0)) if warp_up else \
                (0.5 + 0.5 * _sin0((v * float(thread)) * 720.0))
            var fuzz := fbm(u * 3.0, v * 3.0, thread * 2, 3, seed)
            var patch := fbm(u, v, 4, 3, seed + 211)          # 大面积磨损/褪色
            var shade := 0.80 + bump * 0.14 + rib * 0.10 + (fuzz - 0.5) * 0.20 \
                + (patch - 0.5) * wear * 2.0
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, bump * 0.55 + rib * 0.25 + (fuzz - 0.5) * 0.35)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.5, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.92), size, false),
    }
    _store(key, out)
    return out


## 皮革：颗粒 + 裂纹沟 + 高光变化。用于沙发、皮椅、公文包。
static func leather(base: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "leather|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var cell := fbm(u * 1.6, v * 1.6, 9, 4, seed)
            var grain := fbm(u, v, 48, 3, seed + 63)
            var crack := 1.0 - _sstep(0.44, 0.52, absf(cell - 0.5) * 2.0)
            var shade := 0.80 + (grain - 0.5) * 0.26 + (cell - 0.5) * 0.30 - crack * 0.22
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade * 0.98)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.55 + (grain - 0.5) * 0.5 - crack * 0.5)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.9, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.45, 0.30), size, false),
    }
    _store(key, out)
    return out


## 地毯／长毛垫：颜色 + 强法线（绒毛方向感）
static func carpet(base: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "carpet|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var pile := fbm(u * 0.8, v * 3.4, 60, 3, seed)
            var blotch := fbm(u, v, 5, 3, seed + 33)
            var shade := 0.74 + pile * 0.42 + (blotch - 0.5) * 0.22
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, pile)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 3.2, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.95), size, false),
    }
    _store(key, out)
    return out


## 带图案的手工地毯（不平铺，整面用一次）：边框 + 中心菱形 + 流苏色带
static func rug(base: Color, accent: Color, seed: int, size: int = S_LARGE) -> Dictionary:
    var key := "rug|%s|%s|%d|%d" % [base.to_html(), accent.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var pile := fbm(u * 1.2, v * 1.2, 90, 3, seed)
            var border := 0.0
            if u < 0.06 or u > 0.94 or v < 0.06 or v > 0.94:
                border = 1.0
            elif u < 0.10 or u > 0.90 or v < 0.10 or v > 0.90:
                border = 0.55
            # 中心菱形（|du|+|dv| 等值线）
            var du := absf(u - 0.5) * 2.0
            var dv := absf(v - 0.5) * 2.0
            var dia := 1.0 - clampf(absf(du + dv - 0.95) * 7.0, 0.0, 1.0)
            var dia2 := 1.0 - clampf(absf(du + dv - 0.62) * 9.0, 0.0, 1.0)
            var col := base
            if border > 0.0:
                col = accent.lerp(base, 1.0 - border)
            if dia > 0.5:
                col = accent
            elif dia2 > 0.5:
                col = base.lerp(accent, 0.45)
            var shade := 0.80 + pile * 0.34
            _put(px, size, x, y, col.r * shade, col.g * shade, col.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, pile * 0.6 + border * 0.25 + dia * 0.2)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.6, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.94), size, false),
    }
    _store(key, out)
    return out


# ============================================================
#  三、墙／石／瓷砖
# ============================================================

## 灰泥墙：低频凹凸 + 针孔 + 批刀痕。侧光下墙面有真正的颗粒。
static func plaster(base: Color, seed: int, size: int = S_LARGE, bump: float = 1.0) -> Dictionary:
    var key := "plaster|%s|%d|%d|%f" % [base.to_html(), seed, size, bump]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var lump := fbm(u, v, 7, 4, seed)
            var trowel := 0.5 + 0.5 * _sin0((u * 2.2 + v * 0.8 + lump * 0.6) * 240.0)
            var pin := fbm(u, v, 110, 2, seed + 17)
            var hgt := lump * 0.62 + trowel * 0.20 + (pin - 0.5) * 0.30
            var shade := 0.90 + (hgt - 0.5) * 0.16
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, clampf(0.5 + (hgt - 0.5) * bump, 0.0, 1.0))
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.2 * bump, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.88), size, false),
    }
    _store(key, out)
    return out


## 乳胶漆墙面：比灰泥平，带滚涂微起伏与磕碰脏迹
static func wall_paint(base: Color, seed: int, size: int = S_LARGE) -> Dictionary:
    var key := "wall_paint|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var roller := fbm(u * 1.5, v * 1.5, 26, 3, seed)
            var scuff := fbm(u, v, 6, 4, seed + 55)
            var stain := _sstep(0.62, 0.98, scuff) * 0.12
            var shade := 0.93 + (roller - 0.5) * 0.11 - stain
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + (roller - 0.5) * 0.5)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 0.9, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.8), size, false),
    }
    _store(key, out)
    return out


## 瓷砖：格线 + 每片色差 + 釉面高光（粗糙图给低值）
static func tile(base: Color, grout: Color, seed: int, grid: int = 6, size: int = S_STD) -> Dictionary:
    var key := "tile|%s|%s|%d|%d|%d" % [base.to_html(), grout.to_html(), seed, grid, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var rpx := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var cx := int(u * float(grid))
            var cy := int(v * float(grid))
            var iu := u * float(grid) - float(cx)
            var iv := v * float(grid) - float(cy)
            var jit := _hash2(cx, cy, seed)
            var edge := minf(minf(iu, 1.0 - iu), minf(iv, 1.0 - iv))
            var in_grout := edge < 0.035
            var gloss := _hash2(cx, cy, seed + 3) * 0.12
            var shade := 0.9 + (jit - 0.5) * 0.14 + (fbm(iu, iv, 8, 2, seed + cx) - 0.5) * 0.06
            var col: Color = grout if in_grout else Color(base.r * shade, base.g * shade, base.b * shade)
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, 0.9 if in_grout else 0.18 + gloss)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.12 if in_grout else 0.62)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.4, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 大理石／石英台面：湍流纹 + 细晶粒
static func marble(base: Color, vein: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "marble|%s|%s|%d|%d" % [base.to_html(), vein.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var rpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var warp := fbm(u, v, 5, 4, seed)
            var band := _sin0((u * 2.4 + v * 1.1 + warp * 1.7) * 180.0)
            var thin := 1.0 - clampf(absf(band) * 9.0, 0.0, 1.0)
            var branch := 1.0 - clampf(absf(_sin0((u * 5.0 - v * 2.0 + warp * 3.0) * 200.0)) * 16.0, 0.0, 1.0)
            var crystal := fbm(u, v, 64, 3, seed + 71)
            var t := clampf(thin + branch * 0.6, 0.0, 1.0)
            var shade := 0.94 + (crystal - 0.5) * 0.10
            var col := Color(base.r * shade, base.g * shade, base.b * shade).lerp(vein, t * 0.85)
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, 0.14 + t * 0.12 + (crystal - 0.5) * 0.06)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(_flat_normal(size), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 世界地图（地球仪 / 挂图共用）：大陆是 fbm 阈值算出来的，不是画死的形状。
## 三件事让它"像地图而不是一张噪声图"：
## 1) 低频定大陆块 + 高频凿海岸线（海岸是不规则的，直线海岸一眼就假）；
## 2) 纬度越高越碎、越往白（北极是群岛与冰盖，不是又一块绿地）；
## 3) 经纬网按整格画细线 —— 有了网格，人眼才会把它读成"一张地图"。
## u 方向用整数周期，所以绕球一圈接缝无缝（与 vnoise 那条 x=0/x=1 一致性同源）。
static func globe_map(ocean: Color, land: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "globe|%s|%s|%d|%d" % [ocean.to_html(), land.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var rpx := _alloc(size)
    var grid_col := Color(0.88, 0.86, 0.78)
    for y in size:
        var v := float(y) / float(size)
        var lat := absf(v * 2.0 - 1.0)
        for x in size:
            var u := float(x) / float(size)
            var cont := fbm(u, v * 0.72, 4, 5, seed) - 0.455 - lat * 0.10
            var grit := (fbm(u, v * 2.2, 32, 3, seed + 91) - 0.5) * 0.055
            var above := cont + grit
            var is_land := above > 0.0
            var col := ocean.lerp(ocean.darkened(0.45), clampf(-above * 3.0, 0.0, 1.0))
            if is_land:
                var elev := clampf(above * 3.2, 0.0, 1.0)
                col = land.lerp(land.lightened(0.26), elev)
                if lat > 0.60:
                    col = col.lerp(Color(0.92, 0.93, 0.95), clampf((lat - 0.60) * 2.4, 0.0, 1.0))
            # 经纬网：12 竖 6 横，线宽约 1.5 像素
            var cell := float(size) / 12.0
            var su := _fr(u * 12.0)
            var du := minf(su, 1.0 - su) * cell
            var sv := _fr(v * 6.0)
            var dv := minf(sv, 1.0 - sv) * cell * 2.0
            var grid := 1.0 - clampf(minf(du, dv) * 0.85, 0.0, 1.0)
            col = col.lerp(grid_col, grid * 0.55)
            var h := 0.38 + (clampf(above * 2.6, 0.0, 1.0) * 0.5 if is_land else 0.0)
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(hpx, size, x, y, h, h, h)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, 0.30 if is_land else 0.20)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.8, HEIGHT_RED), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 一整排书脊：把"一面架的书"画进一张贴图，而不是逐本建模。
## 为什么：一面 60 本的架逐本建模是 60×12=720 面（实例化**不省三角形**，见 props_geo.tri_count
## 那条更正），这张图铺在一只盒/一片 quad 上是 2~12 面。夜战的实际读数距离上，
## 差别只在"书口参差"，那部分由 builder 在架口补十几本真书。
## 一张图要同时做四件事才不糊：每本宽度不同、每本**顶高**不同（一排等高书立刻假）、
## 书脊上两道烫金横线、相邻本之间一条压暗的槽（进法线，侧光下才立得起来）。
##
## **v 的方向**：竖直 quad（PlaneMesh FACE_Z）上贴图的**第 0 行在网格顶部**
## （跟电视画面同一套约定：tv_frame 里 v<0.26 的红条出现在屏幕上方，看截图核对过）。
## 所以下面 `v < top` 是"这本书头顶上的空档"，书站着的那一面是 v→1。
const SPINE_PALETTE := [
    Color(0.30, 0.12, 0.10), Color(0.11, 0.19, 0.28), Color(0.19, 0.23, 0.13),
    Color(0.40, 0.30, 0.13), Color(0.15, 0.15, 0.17), Color(0.28, 0.20, 0.26),
    Color(0.46, 0.38, 0.22), Color(0.18, 0.28, 0.32),
]


static func book_spines(seed: int, size: int = S_STD) -> Dictionary:
    var key := "spines|%d|%d" % [seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    # 先把这一排书排出来：宽度 3%~7.5%，颜色/顶高/烫金/是否歪，各由 hash 定
    var u0s: Array = []
    var u1s: Array = []
    var tops: Array = []
    var cols: Array = []
    var foils: Array = []
    var u := 0.0
    var i := 0
    while u < 0.999:
        var wd := 0.030 + _hash2(seed + i * 7, 11, 5171) * 0.045
        u0s.append(u)
        u1s.append(minf(u + wd, 1.0))
        tops.append(0.04 + _hash2(seed + i * 31, 5, 7717) * 0.24)
        var ci := int(_hash2(seed + i * 13, 3, 991) * float(SPINE_PALETTE.size() - 1))
        cols.append(SPINE_PALETTE[clampi(ci, 0, SPINE_PALETTE.size() - 1)])
        foils.append(_hash2(seed + i * 41, 7, 331) > 0.32)
        u += wd
        i += 1
    var n := u0s.size()
    var px := _alloc(size)
    var hpx := _alloc(size)
    var rpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var uu := float(x) / float(size)
            var bi := 0
            while bi < n and uu >= float(u1s[bi]):
                bi += 1
            var col := Color(0.05, 0.045, 0.04)
            var hgt := 0.30
            var rgh := 0.90
            if bi < n:
                var a := float(u0s[bi])
                var b := float(u1s[bi])
                var lt := (uu - a) / maxf(b - a, 0.0001)
                var top := float(tops[bi])
                if v < top:
                    col = Color(0.055, 0.05, 0.045)      # 这本头顶上露出的空隙
                    hgt = 0.26
                else:
                    var rnd := 0.80 + 0.20 * sin(PI * lt)
                    col = (cols[bi] as Color).lightened((rnd - 1.0) * 0.35)
                    hgt = 0.42 + rnd * 0.30
                    rgh = 0.74
                    # 相邻两本之间的槽：越靠边越暗，同时压进高度图
                    var edge := minf(lt, 1.0 - lt)
                    if edge < 0.075:
                        var k := 1.0 - edge / 0.075
                        col = col.darkened(0.45 * k)
                        hgt -= 0.24 * k
                        rgh += 0.14 * k
                    # 书顶那一线露纸色（v 从 top 往下就是这本的书身）
                    if v > top and v < top + 0.026:
                        col = col.lerp(Color(0.82, 0.79, 0.68), 0.62)
                        hgt += 0.05
                    if bool(foils[bi]):
                        # 两道烫金横线：靠顶那道粗、下面那道细
                        if absf(v - (top + 0.11)) < 0.010 or absf(v - (top + 0.175)) < 0.006:
                            col = Color(0.80, 0.70, 0.40)
                            rgh = 0.34
                            hgt += 0.03
                        if v > 0.88:
                            # 下半截一张浅色标签：图书馆的书几乎都有书脊标签
                            col = col.lerp(Color(0.84, 0.82, 0.74), 0.50)
                            rgh = 0.55
            # 上一层板压下来的阴影：贴图最上一格（= 网格顶部）整体压暗
            if v < 0.040:
                col = col.darkened(0.55)
                hgt = 0.22
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(hpx, size, x, y, hgt, hgt, hgt)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, rgh)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.4, HEIGHT_RED), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 水泥／地砖：砂感 + 麻面 + 边角磕碰
static func concrete(base: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "concrete|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var sand := fbm(u, v, 80, 3, seed)
            var blot := fbm(u, v, 6, 4, seed + 19)
            var pit := _sstep(0.72, 0.86, blot) * 0.25
            var shade := 0.86 + (sand - 0.5) * 0.28 + (blot - 0.5) * 0.18 - pit
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + (sand - 0.5) * 0.6 - pit)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.6, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.9), size, false),
    }
    _store(key, out)
    return out


# ============================================================
#  四、金属／塑料／陶瓷
# ============================================================

## 拉丝金属：各向异性条纹（粗糙图沿一个方向拉长）
static func brushed_metal(base: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "brushed|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var rpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        var line := fbm(0.5, v * 20.0, 64, 3, seed)
        for x in size:
            var u := float(x) / float(size)
            var streak := fbm(u * 0.2, v * 26.0, 96, 2, seed + 5)
            var shade := 0.92 + (streak - 0.5) * 0.16 + (line - 0.5) * 0.10
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, clampf(0.24 + (streak - 0.5) * 0.4, 0.05, 0.8))
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(rpx, size, 0.7, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 旧金属：锈斑 + 掉漆（给掩体、锅炉、车库件用）
static func rusty_metal(base: Color, rust: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "rust|%s|%s|%d|%d" % [base.to_html(), rust.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var patch := fbm(u * 1.3, v * 1.3, 7, 4, seed)
            var flake := _sstep(0.52, 0.74, patch)
            var grit := fbm(u, v, 70, 3, seed + 31)
            var col := Color(base.r, base.g, base.b).lerp(rust, flake)
            var shade := 0.86 + (grit - 0.5) * 0.3
            _put(px, size, x, y, col.r * shade, col.g * shade, col.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + (grit - 0.5) * 0.4 + flake * 0.28)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.2, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.5, 0.45), size, false),
    }
    _store(key, out)
    return out


## 陶瓷／珐琅：几乎平的白面 + 极轻微釉下色散
static func ceramic(base: Color, seed: int, size: int = S_PETITE) -> Dictionary:
    var key := "ceramic|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var glaze := fbm(u, v, 10, 3, seed)
            var shade := 0.97 + (glaze - 0.5) * 0.05
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(_flat_normal(size), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.14, 0.10), size, false),
    }
    _store(key, out)
    return out


## 纸张／标签：纤维 + 泛黄边
static func paper(base: Color, seed: int, size: int = S_PETITE) -> Dictionary:
    var key := "paper|%s|%d|%d" % [base.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var fib := fbm(u * 4.0, v * 0.6, 48, 3, seed)
            var age := fbm(u, v, 4, 3, seed + 9)
            var shade := 0.94 + (fib - 0.5) * 0.12 - (age - 0.5) * 0.10
            _put(px, size, x, y, base.r * shade, base.g * shade, base.b * shade * 0.97)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + (fib - 0.5) * 0.6)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 0.7, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.85), size, false),
    }
    _store(key, out)
    return out


# ============================================================
#  五、植物
# ============================================================

## 土壤：团粒 + 碎屑 + 少量小石
static func soil(seed: int, size: int = S_STD) -> Dictionary:
    var key := "soil|%d|%d" % [seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var clod := fbm(u * 1.4, v * 1.4, 12, 4, seed)
            var grit := fbm(u, v, 90, 2, seed + 3)
            var stone := _sstep(0.80, 0.90, fbm(u, v, 22, 3, seed + 41))
            var base := 0.10 + clod * 0.16 + (grit - 0.5) * 0.08
            var r := base * 1.15 + stone * 0.35
            var g := base + stone * 0.36
            var b := base * 0.85 + stone * 0.34
            _put(px, size, x, y, r, g, b)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, clod * 0.7 + grit * 0.3)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.6, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.95), size, false),
    }
    _store(key, out)
    return out


## 叶片贴图（RGBA：A 是叶形剪影）。kind: broad/monstera/blade/pine/dead
static func leaf(kind: String, tint: Color, seed: int, size: int = S_STD) -> Dictionary:
    var key := "leaf|%s|%s|%d|%d" % [kind, tint.to_html(), seed, size]
    var hit := _cached(key, size, ["albedo", "normal"])
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)          # curved_quad: V=0 接叶柄，V=1 到叶尖。
        for x in size:
            var u := float(x) / float(size)
            var shape := _leaf_shape(kind, u, v, seed)
            var vein := _leaf_vein(kind, u, v)
            var blot := fbm(u * 1.6, v * 1.6, 6, 3, seed)
            var tone := 0.78 + blot * 0.34 - vein * 0.20 + (1.0 - v) * 0.06
            var curl := absf(u - 0.5) * 2.0
            var r: float = tint.r * tone * (1.0 - curl * 0.14)
            var g: float = tint.g * tone
            var b: float = tint.b * tone * (1.0 - curl * 0.10)
            if kind == "dead":
                r = tint.r * tone * 1.1
                g = tint.g * tone * 0.9
                b = tint.b * tone * 0.7
            var a := clampf(shape * 14.0, 0.0, 1.0)
            _put(px, size, x, y, r, g, b, a)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + vein * 0.35 + curl * 0.22 - (1.0 - shape) * 0.4)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.4, HEIGHT_ALPHA), size, false, true),
    }
    _store(key, out)
    return out


## 叶形：返回值 = 该像素在叶内的深度（>0 才属于叶子）
static func _leaf_shape(kind: String, u: float, v: float, seed: int) -> float:
    var mid := absf(u - 0.5) * 2.0                # 0 中轴 → 1 边缘
    match kind:
        "broad":
            # The pivot lies at V=0. Bring the edge out progressively from a
            # narrow petiole; avoid the old full-width flat end at the hinge.
            var envelope := pow(maxf(sin(PI * pow(v, 0.8)), 0.0), 0.75)
            return 0.92 * envelope + 0.061 * pow(1.0 - v, 7.0) - mid
        "monstera":
            var envelope := pow(maxf(sin(PI * pow(v, 0.79)), 0.0), 0.62)
            var width := 0.96 * envelope + 0.06 * pow(1.0 - v, 7.0)
            var contour := width - mid
            if contour <= 0.0 or mid < 0.19:
                return contour
            # Each split tapers as it approaches the midrib, opening and
            # curving toward the outer margin. Offset alternate sides so
            # the leaf is not two identically cut sets of horizontal teeth.
            var side := 1.0 if u > 0.5 else -1.0
            var drift := float(posmod(seed, 13) - 6) * 0.0012
            for lobe in 4:
                var alternating := 1.0 if lobe % 2 == 0 else -1.0
                var stop := 0.21 + float(lobe) * 0.012 + 0.035 * side * alternating
                var outward := mid - stop
                if outward <= 0.0:
                    continue
                var root_v := 0.137 + float(lobe) * 0.164 + alternating * 0.009 + side * (0.021 + alternating * 0.009) + drift
                var center := root_v + (0.22 + 0.018 * alternating) * outward + 0.065 * outward * outward
                var gap := (0.005 + (0.051 + 0.010 * alternating + 0.006 * side) * outward) * _sstep(0.0, 0.10, outward)
                var boundary := 6.0 * (absf(v - center) - gap)
                contour = minf(contour, lerpf(0.20, boundary, _sstep(0.0, 0.12, outward)))
            # One small enclosed window on either side, away from the midrib.
            # The right and left windows do not share the same size or height.
            var hole_mid := 0.435 + 0.045 * side
            var along := mid - hole_mid
            var hole_v := 0.405 + 0.047 * side + drift + 0.23 * along
            var a := along / (0.106 + 0.015 * side)
            var b := (v - hole_v) / (0.017 - 0.002 * side)
            return minf(contour, (a * a + b * b - 1.0) * 0.14)
        "blade":
            var w := 0.34 * (1.0 - pow(clampf(v / 0.98, 0.0, 1.0), 2.6))
            return w - mid
        "pine":
            var w := 0.13 * (1.0 - pow(clampf(v / 0.95, 0.0, 1.0), 1.4))
            return w - mid
        "dead":
            var w := 0.86 * pow(maxf(1.0 - pow(maxf(v - 0.16, 0.0) / 0.84, 2.8), 0.0), 0.5)
            var torn := (fbm(u * 4.0, v * 4.0, 16, 2, seed) - 0.5) * 0.5
            return w - mid + torn
        _:
            return 0.9 - mid
    return 0.0


## 叶脉：主脉 + 侧脉，返回 0..1（越大越暗/越凸）
static func _leaf_vein(kind: String, u: float, v: float) -> float:
    var axis := 1.0 - clampf(absf(u - 0.5) / 0.016, 0.0, 1.0)
    if kind == "blade":
        return axis * 0.5
    var side := 1.0 - clampf(absf(_sin0((v * 7.0 + absf(u - 0.5) * 4.2) * 180.0)) / 0.07, 0.0, 1.0)
    return maxf(axis, side * 0.8)


# ============================================================
#  六、画／照片／屏幕
# ============================================================

## 画布内容。style: landscape/portrait/abstract/still/photo
static func artwork(style: String, seed: int, size: int = S_STD) -> Dictionary:
    var key := "art|%s|%d|%d" % [style, seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    match style:
        "portrait":
            _paint_portrait(px, hpx, size, seed)
        "abstract":
            _paint_abstract(px, hpx, size, seed)
        "still":
            _paint_still(px, hpx, size, seed)
        "photo":
            _paint_photo(px, hpx, size, seed)
        _:
            _paint_landscape(px, hpx, size, seed)
    _paint_craquelure(px, hpx, size, seed)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.1, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.55), size, false),
    }
    _store(key, out)
    return out


## 风景：天空渐变 + 太阳 + 远山（噪声等高线）+ 近景树影
static func _paint_landscape(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    var horizon := 0.42 + _hash2(seed, 1, seed) * 0.12
    var sky_top := Color(0.16, 0.26, 0.44)
    var sky_low := Color(0.86, 0.66, 0.42)
    var sun := Color(0.98, 0.86, 0.58)
    for y in size:
        var v := 1.0 - float(y) / float(size)     # v=1 在图上
        for x in size:
            var u := float(x) / float(size)
            var col: Color
            if v > horizon:
                var t := (v - horizon) / maxf(1.0 - horizon, 0.001)
                col = sky_low.lerp(sky_top, t)
                var d := sqrt(pow((u - 0.68) * 1.2, 2.0) + pow((v - (horizon + 0.30)) * 2.2, 2.0))
                if d < 0.08:
                    col = col.lerp(sun, 1.0 - d / 0.08)
                var cloud := fbm(u * 1.4, v * 2.6, 9, 4, seed)
                if cloud > 0.56:
                    col = col.lerp(Color(0.92, 0.86, 0.82), (cloud - 0.56) * 2.2)
                _put(px, size, x, y, col.r, col.g, col.b)
                _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5)
                continue
            # 地面：远山两层 + 田野
            var ridge := fbm(u, v * 3.0, 7, 4, seed + 11)
            var far := horizon - 0.16 + ridge * 0.20
            var near_ridge := horizon - 0.02 + fbm(u, v * 2.0, 5, 3, seed + 23) * 0.12
            if v > far:
                col = Color(0.30, 0.36, 0.46)
            elif v > near_ridge:
                col = Color(0.20, 0.26, 0.24)
            else:
                var field := fbm(u * 2.2, v * 2.2, 14, 4, seed + 37)
                col = Color(0.26, 0.30, 0.14).lerp(Color(0.42, 0.36, 0.18), field)
                var path := 1.0 - clampf(absf(u - (0.34 + v * 0.2)) * 12.0, 0.0, 1.0)
                col = col.lerp(Color(0.55, 0.48, 0.34), path * 0.7)
            var stroke := (fbm(u * 9.0, v * 9.0, 40, 2, seed + 51) - 0.5) * 0.1
            _put(px, size, x, y, col.r + stroke, col.g + stroke, col.b + stroke * 0.6)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + stroke * 3.0)


## 肖像：暗背景 + 头肩剪影 + 面部体块（远处读得通，近看是笔触）
static func _paint_portrait(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    var bg := Color(0.11, 0.10, 0.09)
    var skin := Color(0.74, 0.58, 0.46)
    var cloth := Color(0.20, 0.16, 0.18)
    var hair := Color(0.16, 0.12, 0.10)
    var cx := 0.5 + (_hash2(seed, 2, seed) - 0.5) * 0.06
    for y in size:
        var v := 1.0 - float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var col := bg
            var head := sqrt(pow((u - cx) * 2.6, 2.0) + pow((v - 0.66) * 1.7, 2.0))
            var body := sqrt(pow((u - cx) * 1.15, 2.0) + pow((v - 0.10) * 1.05, 2.0))
            var hgt := 0.5
            if body < 0.44:
                col = cloth
                hgt = 0.56
            if head < 0.30:
                var key := clampf((u - (cx - 0.12)) * 3.0, 0.0, 1.0)
                col = skin * (0.62 + key * 0.5)
                hgt = 0.72
                # 头发压在头顶
                if v > 0.72 or head > 0.24 and v > 0.66:
                    col = hair * (0.7 + key * 0.4)
                    hgt = 0.62
                # 眼睛与嘴：两小块暗色
                var eye := minf(
                    sqrt(pow((u - (cx - 0.055)) * 22.0, 2.0) + pow((v - 0.675) * 40.0, 2.0)),
                    sqrt(pow((u - (cx + 0.055)) * 22.0, 2.0) + pow((v - 0.675) * 40.0, 2.0)))
                if eye < 1.0:
                    col = col.lerp(Color(0.14, 0.11, 0.10), 1.0 - eye)
                    hgt = 0.44
                var mouth := 1.0 - clampf(absf((v - 0.585) * 130.0) + absf((u - cx) * 13.0), 0.0, 1.0)
                if mouth > 0.0:
                    col = col.lerp(Color(0.42, 0.22, 0.22), mouth * 0.8)
            elif body < 0.44:
                hgt = 0.58
            var br := (fbm(u * 7.0, v * 7.0, 34, 2, seed) - 0.5) * 0.09
            _put(px, size, x, y, col.r + br, col.g + br, col.b + br)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, hgt + br * 2.0)


## 抽象画：色块 + 刮刀痕
static func _paint_abstract(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    var pal: Array[Color] = [Color(0.82, 0.72, 0.52), Color(0.18, 0.26, 0.38),
        Color(0.66, 0.28, 0.22), Color(0.92, 0.90, 0.84), Color(0.24, 0.36, 0.30)]
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var cell := int(fbm(u, v, 4, 3, seed) * 4.99)
            var col := pal[clampi(cell, 0, pal.size() - 1)]
            var bar := _hash2(int(u * 8.0), int(v * 5.0), seed + 3)
            if bar > 0.74:
                col = pal[int(bar * 4.0) % pal.size()]
            var knife := (fbm(u * 5.0, v * 2.0, 44, 2, seed + 17) - 0.5) * 0.22
            _put(px, size, x, y, col.r + knife, col.g + knife, col.b + knife)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + knife * 2.4)


## 静物：桌布 + 果盘 + 瓶
static func _paint_still(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var col := Color(0.14, 0.12, 0.11)
            var hgt := 0.5
            if v > 0.58:
                var cloth := fbm(u * 3.0, v * 3.0, 12, 3, seed)
                col = Color(0.44, 0.30, 0.24).lerp(Color(0.62, 0.50, 0.40), cloth)
                hgt = 0.6 + cloth * 0.2
            var bowl := sqrt(pow((u - 0.52) * 2.2, 2.0) + pow((v - 0.50) * 3.4, 2.0))
            if bowl < 0.30:
                col = Color(0.78, 0.76, 0.70) * (0.7 + (0.3 - bowl))
                hgt = 0.8
            for f in 3:
                var fu := 0.38 + float(f) * 0.11 + _hash2(f, 5, seed) * 0.02
                var fv := 0.44 + _hash2(f, 9, seed) * 0.06
                var d := sqrt(pow((u - fu) * 3.6, 2.0) + pow((v - fv) * 4.6, 2.0))
                if d < 0.16:
                    var fruit: Color = Color(0.62, 0.18, 0.14) if f % 2 == 0 else Color(0.62, 0.52, 0.12)
                    col = fruit.lerp(fruit * 0.4, d / 0.16)
                    hgt = 0.86
            var bottle := absf(u - 0.16) < 0.05 and v > 0.30
            if bottle:
                col = Color(0.22, 0.32, 0.24) * (1.2 - absf(u - 0.16) * 4.0)
                hgt = 0.9
            var br := (fbm(u * 8.0, v * 8.0, 36, 2, seed + 7) - 0.5) * 0.08
            _put(px, size, x, y, col.r + br, col.g + br, col.b + br)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, hgt)


## 老照片：泛褐 + 一个模糊人影 + 边角磨损
static func _paint_photo(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var ground := 0.34 + fbm(u, v * 2.0, 8, 3, seed) * 0.22
            var col := Color(0.62, 0.56, 0.44) * (0.6 + ground)
            if v < 0.62:
                col = col * 1.14
            var fig := sqrt(pow((u - 0.44) * 3.0, 2.0) + pow((v - 0.42) * 1.6, 2.0))
            if fig < 0.30:
                col = col * (0.52 + fig * 0.7)
            var head := sqrt(pow((u - 0.44) * 4.6, 2.0) + pow((v - 0.60) * 5.2, 2.0))
            if head < 0.14:
                col = col * 0.62
            var vig := 1.0 - clampf(maxf(absf(u - 0.5), absf(v - 0.5)) * 1.5, 0.0, 1.0) * 0.45
            col = col * vig
            var grain := (fbm(u, v, 120, 2, seed + 3) - 0.5) * 0.10
            var wear := _sstep(0.68, 0.94, fbm(u, v, 5, 4, seed + 61)) * 0.3
            _put(px, size, x, y, col.r + grain + wear, col.g + grain + wear, col.b + grain * 0.8 + wear * 0.9)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.5 + grain * 2.0)


## 油画裂纹 + 画布织纹（所有风格共用最后一步）
static func _paint_craquelure(px: PackedByteArray, hpx: PackedByteArray, size: int, seed: int) -> void:
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var weave := (absf(_sin0(u * float(size) * 1.4)) + absf(_sin0(v * float(size) * 1.4))) * 0.03
            var crack := 1.0 - clampf(absf(fbm(u, v, 9, 4, seed + 301) - 0.5) * 26.0, 0.0, 1.0)
            var dark := weave - crack * 0.22
            var i := (y * size + x) * 4
            px[i] = int(clampf(float(px[i]) / 255.0 + dark, 0.0, 1.0) * 255.0)
            px[i + 1] = int(clampf(float(px[i + 1]) / 255.0 + dark, 0.0, 1.0) * 255.0)
            px[i + 2] = int(clampf(float(px[i + 2]) / 255.0 + dark, 0.0, 1.0) * 255.0)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                float(hpx[(y * size + x) * 4 + HEIGHT_ALPHA]) / 255.0 + weave * 2.0 - crack * 0.5)


# ============================================================
#  七、屏幕内容
# ============================================================

## 电视画面的一帧。kind: news/cartoon/ad/slate/static/off；phase 是动画帧号。
## 帧数很少（8 帧循环），因为内容是 CPU 算的；生成结果进缓存。
static func tv_frame(kind: String, phase: int, size: int = S_STD) -> Dictionary:
    var key := "tv|%s|%d|%d" % [kind, phase, size]
    var hit := _cached(key, size, ["albedo"])
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var s := float(phase)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var r := 0.0
            var g := 0.0
            var b := 0.0
            match kind:
                "off":
                    r = 0.02
                    g = 0.025
                    b = 0.03
                "slate":
                    var bar := float(int(u * 9.0)) / 9.0
                    r = 0.1 + bar * 0.7
                    g = r
                    b = r
                "static":
                    var n := _hash2(x + int(s) * 7, y + int(s) * 13, 4242)
                    r = n
                    g = n
                    b = n * 1.05
                "ad":
                    var glow := 0.5 + 0.5 * _sin0((v * 2.0 + s * 0.13) * 360.0)
                    r = 0.85 * glow
                    g = 0.32 * glow
                    b = 0.18 + 0.2 * glow
                    if v > 0.72:
                        r = 0.92
                        g = 0.88
                        b = 0.24
                "cartoon":
                    var sky := Color(0.34, 0.62, 0.92)
                    var hill := Color(0.28, 0.62, 0.30)
                    var col := sky
                    if v < 0.4:
                        col = hill
                    var blob := sqrt(pow((u - (0.3 + 0.4 * sin(s * 0.8))) * 3.0, 2.0)
                        + pow((v - 0.62) * 3.6, 2.0))
                    if blob < 0.18:
                        col = Color(0.94, 0.78, 0.24)
                    r = col.r
                    g = col.g
                    b = col.b
                _:
                    # news：演播室背景 + 台标条 + 字幕条 + 说话的人
                    var studio := Color(0.10, 0.20, 0.34).lerp(Color(0.16, 0.32, 0.50), v)
                    var col2 := studio
                    if v < 0.26:
                        col2 = Color(0.86, 0.20, 0.18)          # 顶部新闻条
                    var fig := sqrt(pow((u - 0.5) * 2.4, 2.0) + pow((v - 0.52) * 1.5, 2.0))
                    if fig < 0.30:
                        col2 = col2 * 0.45 + Color(0.42, 0.30, 0.22) * 0.4
                    var head := sqrt(pow((u - 0.5) * 4.4, 2.0) + pow((v - 0.70) * 4.8, 2.0))
                    if head < 0.13:
                        col2 = Color(0.72, 0.54, 0.42)
                    if v > 0.84:
                        col2 = Color(0.92, 0.92, 0.92)          # 底部字幕带
                    var tick := float(int(s) % 6) / 6.0
                    if v > 0.86 and u < tick:
                        col2 = Color(0.12, 0.52, 0.86)
                    r = col2.r
                    g = col2.g
                    b = col2.b
            # 扫描线 + 缓慢滚动的同步带（所有 kinds 共用）
            if kind != "off":
                var scan := 0.90 + 0.10 * _sin0(v * float(size) * 3.14159 * 2.0)
                var roll := 1.0 - clampf(1.0 - absf(v - _fr(s * 0.03)) * 9.0, 0.0, 1.0) * 0.35
                r *= scan * roll
                g *= scan * roll
                b *= scan * roll
            _put(px, size, x, y, r, g, b)
    var out := {"albedo": make_tex(px, size, true)}
    _store(key, out)
    return out


# ============================================================
#  八、玻璃裂纹／碎屑 overlay
# ============================================================

## 已裂但未掉的玻璃：放射裂纹 alpha（贴到整块面上）
static func crack_pattern(seed: int, size: int = S_PETITE) -> Dictionary:
    var key := "crack|%d|%d" % [seed, size]
    var hit := _cached(key, size, ["alpha"])
    if not hit.is_empty():
        return hit
    return _crack_out(key, _crack_bytes(seed, size), size)


## 裂纹字节（内存内复用，不落盘）
static func _crack_bytes(seed: int, size: int) -> PackedByteArray:
    var px := _alloc(size, 1.0, 0.0)
    var cx := 0.5 + (_hash2(seed, 1, 5) - 0.5) * 0.5
    var cy := 0.5 + (_hash2(seed, 2, 5) - 0.5) * 0.5
    var arms := 11 + int(_hash2(seed, 3, 7) * 6.0)
    # 每条放射裂纹的角度与摆动参数**在像素循环外**算好：原先每个像素都调一次 fbm，
    # 128² × 14 条 ≈ 23 万次，一张裂纹图吃掉 3.6 秒。
    var a_ang := PackedFloat32Array()
    var a_k := PackedFloat32Array()
    var a_p := PackedFloat32Array()
    var a_amp := PackedFloat32Array()
    a_ang.resize(arms)
    a_k.resize(arms)
    a_p.resize(arms)
    a_amp.resize(arms)
    for i in arms:
        a_ang[i] = float(i) / float(arms) * TAU + (_hash2(i, seed, 17) - 0.5) * 0.55
        a_k[i] = 7.0 + _hash2(i, seed, 19) * 11.0
        a_p[i] = _hash2(i, seed, 23) * TAU
        a_amp[i] = 0.05 + _hash2(i, seed, 29) * 0.07
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var du := u - cx
            var dv := v - cy
            var dist := sqrt(du * du + dv * dv)
            if dist > 0.72:
                continue
            var ang := atan2(dv, du)
            var fade := 1.0 - clampf(dist / 0.62, 0.0, 1.0)
            var a := 0.0
            for i in arms:
                var target := a_ang[i] + sin(dist * a_k[i] + a_p[i]) * a_amp[i]
                var d := ang - target
                d -= TAU * roundf(d / TAU)
                var w := 0.012 + dist * 0.011
                var ad := absf(d)
                if ad < w:
                    a = maxf(a, (1.0 - ad / w) * fade)
            # 同心环（撞击点周围的碎玻璃圈）
            var ring := 1.0 - clampf(absf(dist - 0.14) * 60.0, 0.0, 1.0)
            a = maxf(a, ring * 0.62 * fade)
            if dist < 0.10:
                var spider := fbm(u, v, 30, 2, seed)
                a = maxf(a, (0.10 - dist) * 4.0 * spider)
            _put(px, size, x, y, 1.0, 1.0, 1.0, clampf(a, 0.0, 1.0) * 0.9)
    return px


static func _crack_out(key: String, px: PackedByteArray, size: int) -> Dictionary:
    # 同一份裂纹字节留给 cracked_glass_map，别为同一个种子算第二遍
    _cache["crackbytes|%s" % key] = px
    var out := {"alpha": make_tex(px, size, false)}
    _store(key, out)
    return out


# ============================================================
#  九、色温（灯的物理色，不是随机取色）
# ============================================================

## 开尔文 → RGB（Tanner Helland 近似，0..1 归一）。白炽 2700K、卤素 3000K、
## 荧光灯管 4100K（偏绿靠 kelvin_to_rgb 之外的 green_tint 单独给）、日光 5600K。
static func kelvin_to_rgb(k: float) -> Color:
    var t := clampf(k, 1000.0, 40000.0) / 100.0
    var r := 0.0
    var g := 0.0
    var b := 0.0
    if t <= 66.0:
        r = 255.0
        g = 99.4708025861 * log(t) - 161.1195681661
    else:
        r = 329.698727446 * pow(clampf(t - 60.0, 0.0, 1e6), -0.1332047592)
        g = 288.1221695283 * pow(clampf(t - 60.0, 0.0, 1e6), -0.0755148492)
    if t >= 66.0:
        b = 255.0
    elif t <= 19.0:
        b = 0.0
    else:
        b = 138.5177312231 * log(t - 10.0) - 302.5320645842
    return Color(clampf(r / 255.0, 0.0, 1.0), clampf(g / 255.0, 0.0, 1.0),
        clampf(b / 255.0, 0.0, 1.0))


## 归一化亮度到 1（暖色在 Godot 里靠 light_energy 补回来，避免灯泡比日光灯暗一档）
static func kelvin_normalized(k: float) -> Color:
    var c := kelvin_to_rgb(k)
    var lum := maxf(c.r * 0.299 + c.g * 0.587 + c.b * 0.114, 0.0001)
    return Color(c.r / lum, c.g / lum, c.b / lum)


## 裂了但还立着的玻璃：裂纹处更白、更不透明（整面玻璃用一次，不平铺）。
## 复用 crack_pattern 已经算出的那份字节。
static func cracked_glass_map(tint: Color, clarity: float, seed: int, size: int = S_PETITE) -> Dictionary:
    var key := "crackglass|%s|%f|%d|%d" % [tint.to_html(), clarity, seed, size]
    var hit := _cached(key, size, ["albedo"])
    if not hit.is_empty():
        return hit
    var ck := "crackbytes|crack|%d|%d" % [seed, size]
    if not _cache.has(ck):
        _cache[ck] = _crack_bytes(seed, size)
    var src: PackedByteArray = _cache[ck]
    var px := _alloc(size, 1.0, 0.0)
    for y in size:
        for x in size:
            var i := (y * size + x) * 4
            var c := float(src[i + 3]) / 255.0
            var r := lerpf(tint.r, 0.96, c * 0.85)
            var g := lerpf(tint.g, 0.97, c * 0.85)
            var b := lerpf(tint.b, 0.99, c * 0.85)
            var a2 := clampf(clarity + c * (1.0 - clarity) * 0.92, 0.0, 1.0)
            _put(px, size, x, y, r, g, b, a2)
    var out := {"albedo": make_tex(px, size, true)}
    _store(key, out)
    return out
# ============================================================
#  十、场景专用表面（商场棋盘地砖 / 拼花 / 砖 / 铺路石 / 预制板 / 瓦 / 花纹毯 / 号牌）
# ============================================================

## 商场棋盘地砖：两色方砖交错 + 灰缝 + 每片釉面差异。
## 每片砖自己的色差与磨损必须留着：整面一样亮就露出"程序化"的马脚。
static func checker_tile(a: Color, b: Color, grout: Color, cells: int, seed: int,
        size: int = S_STD) -> Dictionary:
    var key := "checker|%s|%s|%s|%d|%d|%d" % [a.to_html(), b.to_html(), grout.to_html(),
        cells, seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var rpx := _alloc(size)
    var n := maxi(cells, 1)
    for y in size:
        var v := float(y) / float(size)
        var cy := int(v * float(n))
        for x in size:
            var u := float(x) / float(size)
            var cx := int(u * float(n))
            var iu := u * float(n) - float(cx)
            var iv := v * float(n) - float(cy)
            var edge := minf(minf(iu, 1.0 - iu), minf(iv, 1.0 - iv))
            var in_grout := edge < 0.030
            var jit := _hash2(cx, cy, seed)
            var wear := fbm(iu, iv, 6, 3, seed + cx * 3 + cy * 5)
            var col: Color = grout if in_grout else (a if (cx + cy) % 2 == 0 else b)
            var shade := 0.92 + (jit - 0.5) * 0.10 + (wear - 0.5) * 0.10
            _put(px, size, x, y, col.r * shade, col.g * shade, col.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.10 if in_grout else 0.62 + jit * 0.06)
            _put(rpx, size, x, y, 1.0, 1.0, 1.0, 0.85 if in_grout else 0.10 + wear * 0.12)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.2, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rpx, size, false),
    }
    _store(key, out)
    return out


## 拼花地板（酒店 / 博物馆）：人字纹，每块小板自己的色相与磨损
static func parquet(tone: Color, seed: int, size: int = S_STD, blocks: int = 6) -> Dictionary:
    var key := "parquet|%s|%d|%d|%d" % [tone.to_html(), seed, size, blocks]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var n := maxi(blocks, 2)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var du := u * float(n)
            var dv := v * float(n)
            var band := int(floor(du + dv)) + int(floor(du - dv)) * 2
            var along := fposmod(du + dv, 1.0)
            var across := absf(fposmod(du - dv + 0.5, 1.0) - 0.5) * 2.0
            var jit := _hash2(band, int(du + dv), seed)
            var grain := fbm(along * 3.0, across * 0.4, 24, 3, seed + band)
            var seam := 1.0
            if along < 0.035 or along > 0.965 or across > 0.93:
                seam = 0.62
            var shade := (0.86 + (grain - 0.5) * 0.26 + (jit - 0.5) * 0.16) * seam
            _put(px, size, x, y, tone.r * shade, tone.g * shade, tone.b * shade * 0.96)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                0.5 + (grain - 0.5) * 0.5 + (0.0 if seam > 0.9 else -0.5))
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.8, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(rough_from_albedo(px, size, 0.42, 0.24), size, false),
    }
    _store(key, out)
    return out


## 砖墙：顺砖错缝 + 每块色差 + 灰缝凹进去（法线给足，侧光下才读得出是一堵砖）
static func brick(tone: Color, mortar: Color, seed: int, rows: int = 8,
        size: int = S_STD) -> Dictionary:
    var key := "brick|%s|%s|%d|%d|%d" % [tone.to_html(), mortar.to_html(), seed, rows, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var r := maxi(rows, 2)
    var cols := r * 2
    for y in size:
        var v := float(y) / float(size)
        var ry := int(v * float(r))
        var iv := v * float(r) - float(ry)
        for x in size:
            var u := float(x) / float(size)
            var off := 0.5 if ry % 2 == 1 else 0.0
            var bx := int((u + off) * float(cols))
            var iu := (u + off) * float(cols) - float(bx)
            var jit := _hash2(bx, ry, seed)
            var in_mortar := iv < 0.10 or iu < 0.055 or iu > 0.945
            var grit := fbm(u * 2.0, v * 2.0, 40, 3, seed + 7)
            var col: Color = mortar if in_mortar else Color(
                tone.r * (0.84 + jit * 0.30), tone.g * (0.84 + jit * 0.26),
                tone.b * (0.84 + jit * 0.22)) * (0.92 + grit * 0.16)
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                0.12 if in_mortar else 0.62 + jit * 0.10 + (grit - 0.5) * 0.2)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.8, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.88), size, false),
    }
    _store(key, out)
    return out


## 铺路石／院中地面：不规则方石 + 宽缝里嵌砂。
## 格点抖动（wob）是重点：不抖就是一张刀切方格，立刻不像铺了很多年的院坪。
static func flagstone(a: Color, b: Color, joint: Color, cells: int, seed: int,
        size: int = S_STD) -> Dictionary:
    var key := "flag|%s|%s|%s|%d|%d|%d" % [a.to_html(), b.to_html(), joint.to_html(),
        cells, seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var n := maxi(cells, 2)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var gx := u * float(n)
            var gy := v * float(n)
            var cx := int(gx)
            var cy := int(gy)
            var wob := (_hash2(cx, cy, seed) - 0.5) * 0.34
            var wob2 := (_hash2(cx + 11, cy + 5, seed) - 0.5) * 0.34
            var iu := fposmod(gx + wob, 1.0)
            var iv := fposmod(gy + wob2, 1.0)
            var edge := minf(minf(iu, 1.0 - iu), minf(iv, 1.0 - iv))
            var in_joint := edge < 0.10
            var wear := fbm(u * 1.6, v * 1.6, 22, 4, seed + 3)
            var jit := _hash2(cx, cy, seed + 17)
            var base := a.lerp(b, jit)
            var col: Color = joint if in_joint else Color(
                base.r * (0.84 + wear * 0.30), base.g * (0.84 + wear * 0.30),
                base.b * (0.84 + wear * 0.28))
            _put(px, size, x, y, col.r, col.g, col.b)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                0.16 if in_joint else 0.66 + (wear - 0.5) * 0.4)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.6, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.86), size, false),
    }
    _store(key, out)
    return out


## 预制混凝土板（监狱／库房／地下通道）：板缝错排 + 对拉螺栓孔 + 麻面底
static func concrete_panel(base: Color, seed: int, cells_x: int = 3,
        size: int = S_STD) -> Dictionary:
    var key := "conpanel|%s|%d|%d|%d" % [base.to_html(), seed, cells_x, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var maps := concrete(base, seed, size)
    var al: Image = maps["albedo"].get_image()
    var px := _alloc(size)
    var hpx := _alloc(size)
    var nx := maxi(cells_x, 1)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var c := al.get_pixel(x, y)
            var seam_h := fposmod(v * 3.0, 1.0)
            var shift := 0.5 if int(v * 3.0) % 2 == 1 else 0.0
            var seam_v := fposmod((u + shift) * float(nx), 1.0)
            var in_seam := seam_h < 0.018 or seam_v < 0.010
            var hx := absf(seam_v - 0.5)
            var hy := absf(seam_h - 0.5)
            var bolt := 1.0 - clampf(sqrt(hx * hx * 6.0 + hy * hy * 26.0), 0.0, 1.0)
            var k := 0.62 if in_seam else 1.0
            bolt *= 0.9
            _put(px, size, x, y, c.r * k * (1.0 - bolt * 0.55),
                c.g * k * (1.0 - bolt * 0.55), c.b * k * (1.0 - bolt * 0.5))
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.10 if in_seam else 0.55 - bolt * 0.5)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.0, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.9), size, false),
    }
    _store(key, out)
    return out


## 中式瓦（屋顶）：一排排半筒瓦 + 瓦沟积灰。立体感几乎全靠法线（hump 给得很重）。
static func roof_tile(tone: Color, seed: int, cols: int = 9, size: int = S_STD) -> Dictionary:
    var key := "rooftile|%s|%d|%d|%d" % [tone.to_html(), seed, cols, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var n := maxi(cols, 2)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var cu := u * float(n)
            var ci := int(cu)
            var iu := cu - float(ci)
            var ridge := 1.0 - absf(iu - 0.5) * 2.0
            var hump := pow(maxf(ridge, 0.0), 0.65)
            var in_groove := ridge < 0.22
            var rows := fposmod(v * 7.0, 1.0)
            var lap := 1.0 - _sstep(0.0, 0.10, rows)
            var grit := fbm(u * 2.0, v * 2.0, 46, 3, seed + ci)
            var shade := 0.72 + hump * 0.30 + (grit - 0.5) * 0.20 - (0.34 if in_groove else 0.0)
            shade *= (1.0 - lap * 0.18)
            _put(px, size, x, y, tone.r * shade, tone.g * shade, tone.b * shade * 1.04)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0,
                hump * 0.8 + (0.0 if not in_groove else -0.5) - lap * 0.35
                + (grit - 0.5) * 0.2)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 3.4, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.78), size, false),
    }
    _store(key, out)
    return out


## 酒店走廊花纹地毯：大马士革式团花 + 回纹边框 + 绒面法线
static func pattern_carpet(base: Color, accent: Color, seed: int,
        size: int = S_STD) -> Dictionary:
    var key := "pcarpet|%s|%s|%d|%d" % [base.to_html(), accent.to_html(), seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            var pile := fbm(u * 1.4, v * 1.4, 84, 3, seed)
            var motif := _sin0(u * 720.0) * _sin0(v * 360.0)
            var petal := 1.0 - clampf(absf(motif) * 2.2, 0.0, 1.0)
            var stem := 1.0 - clampf(absf(_sin0((u * 2.0 + v) * 520.0)) * 7.0, 0.0, 1.0)
            var t := clampf(petal * 0.9 + stem * 0.35, 0.0, 1.0)
            var border := 0.0
            if u < 0.05 or u > 0.95 or v < 0.05 or v > 0.95:
                border = 1.0
            elif u < 0.08 or u > 0.92 or v < 0.08 or v > 0.92:
                border = 0.45
            var col := base.lerp(accent, maxf(t, border * 0.9))
            var shade := 0.80 + pile * 0.36
            _put(px, size, x, y, col.r * shade, col.g * shade, col.b * shade)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, pile * 0.6 + t * 0.25 + border * 0.2)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 2.8, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.95), size, false),
    }
    _store(key, out)
    return out


## 号牌点阵：5×7。房间号、牢房门牌、货架编号、展品说明牌、登机口共用这一个入口。
## 为什么不用 Label3D/TextMesh：那要字体资源，且贴在斜面上会糊；点阵直接进贴图，
## 而且"这块牌子上写着什么"能被回归逐像素断言（同一串字必得同一张图）。
## 没收录的字符按空格处理 —— 字库不全时宁可少画一笔，也别画出乱码。
const DIGIT_5X7 := {
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "10000", "11110", "00001", "00001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01110"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}


static func plate(text: String, bg: Color, fg: Color, size: int = S_PETITE,
        frame: bool = true, face_aspect: float = 0.0) -> Dictionary:
    # 只有号牌换缓存版本；带实体尺寸的牌各自保留正确字宽。
    var aspect := snappedf(maxf(0.0, face_aspect), 0.0001)
    var key := "plate3|%s|%s|%s|%d|%d" % [text, bg.to_html(), fg.to_html(), size,
        1 if frame else 0]
    if aspect > 0.0:
        key += "|%.4f" % aspect
    var hit := _cached(key, size, ["albedo"])
    if not hit.is_empty():
        return hit
    var px := _alloc(size, 1.0)
    var chars := text.to_upper()
    var cells := maxi(1, chars.length() * 6 - 1)
    # 一列字距；两端不带多余空列。按 texel 中心采样，不让边框吃掉笔画。
    var lines: Array[String] = ["", "", "", "", "", "", ""]
    for i in chars.length():
        var rows: Array = DIGIT_5X7.get(chars[i], DIGIT_5X7[" "])
        for r in 7:
            if i != 0:
                lines[r] += "0"
            lines[r] += String(rows[r])
    var dot_u := 0.84 / float(cells)
    var dot_v := 0.80 / 7.0
    if aspect > 0.0:
        # 贴图是正方形，实体标牌不是：点在世界空间应为正方形。
        dot_u = minf(dot_u, dot_v / aspect)
        dot_v = dot_u * aspect
    var left := (1.0 - dot_u * cells) * 0.5
    var top := (1.0 - dot_v * 7) * 0.5
    for y in size:
        var v := (float(y) + 0.5) / float(size)
        var gy := floori((v - top) / dot_v)
        # 竖 quad 的 UV 第 0 行在上；保持字形朝上。
        var row := lines[gy] if gy >= 0 and gy < 7 else ""
        for x in size:
            var u := (float(x) + 0.5) / float(size)
            var col := bg
            if frame:
                var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
                if edge < 0.035:
                    col = fg.darkened(0.55)
                elif edge < 0.055:
                    col = bg.lightened(0.18)
            var gx := floori((u - left) / dot_u)
            if gx >= 0 and gx < row.length() and row[gx] == "1":
                col = fg
            _put(px, size, x, y, col.r, col.g, col.b)
    var out := {"albedo": make_tex(px, size, true)}
    _store(key, out)
    return out

## 洞洞板／穿孔金属板：孔是**画出来的**，不是几千个小圆柱。
## 一面货架背板若按 0.1m 间距摆孔，实测 260 个实例 = 6240 三角面，
## 比整件货架其余部分加起来还贵；画进贴图是 12 个面。
static func pegplate(base: Color, hole: Color, pitch: float, seed: int,
        size: int = S_STD) -> Dictionary:
    var key := "peg|%s|%s|%f|%d|%d" % [base.to_html(), hole.to_html(), pitch, seed, size]
    var hit := _cached(key, size)
    if not hit.is_empty():
        return hit
    var px := _alloc(size)
    var hpx := _alloc(size)
    var n := maxf(1.0 / maxf(pitch, 0.02), 1.0)
    for y in size:
        var v := float(y) / float(size)
        for x in size:
            var u := float(x) / float(size)
            # 错排半格：洞洞板的孔是梅花位，正排会看出是网格
            var row := int(v * n)
            var gu := u * n + (0.5 if row % 2 == 1 else 0.0)
            var iu := fposmod(gu, 1.0) - 0.5
            var iv := fposmod(v * n, 1.0) - 0.5
            var d := sqrt(iu * iu + iv * iv)
            var in_hole := d < 0.16
            var grit := fbm(u * 2.0, v * 2.0, 30, 3, seed)
            var shade := 0.94 + (grit - 0.5) * 0.10
            var col := hole if in_hole else Color(base.r * shade, base.g * shade, base.b * shade)
            _put(px, size, x, y, col.r, col.g, col.b)
            # 孔口有一圈向内的倒角：法线在孔边缘给个环，侧光下孔才"有深度"
            var ring := 1.0 - clampf(absf(d - 0.17) * 22.0, 0.0, 1.0)
            _put(hpx, size, x, y, 1.0, 1.0, 1.0, 0.20 if in_hole else 0.55 + ring * 0.25)
    var out := {
        "albedo": make_tex(px, size, true),
        "normal": make_tex(normal_from_height(hpx, size, 1.6, HEIGHT_ALPHA), size, false, true),
        "rough": make_tex(_alloc(size, 0.72), size, false),
    }
    _store(key, out)
    return out


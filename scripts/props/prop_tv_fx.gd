extends Node
## 电视的行为件：画面在放（换帧），并且**把房间照亮**。
##
## 两件分开做的事：
## 1) 换帧：材质按 (频道, 帧号) 生成并缓存，运行时只是把 material_override 指到下一帧的材质，
##    所以多台电视共用同一批材质，谁也不会改到别人的画面。
## 2) 屏幕光：一盏 OmniLight 在屏幕前方，能量按**这一帧的平均亮度**走。
##    新闻台明、广告闪、雪花抖、关机只剩 standby 的红点 —— 玩家隔着走廊看见"屋里在放电视"
##    靠的就是这一层，而不是屏幕上那块亮面。
##
## 不抽全局 randf()：换台时机与雪花抖动都用 hash(实例 id) + 时间正弦（见 README 那条随机流纪律）。

const M = preload("res://scripts/props/props_mat.gd")

var screen_mi: MeshInstance3D = null
var light: OmniLight3D = null
var standby: MeshInstance3D = null
var channel := "news"
var frames := 6
var fps := 6.0
# Screen emission belongs to the program frames; the room's OmniLight uses
# base_energy independently. Keep the factory-specified optical setting.
var display_emission := 1.15
var base_energy := 0.62
var size := 128

var _phase := 0
var _t := 0.0
var _seed := 0
var _mats: Array = []
var _lum: Array = []
## 换台那一下的雪花：剩余秒数
var _switch := 0.0


func _ready() -> void:
    _seed = absi(hash(get_instance_id())) % 9973
    _build(channel)


func set_channel(ch: String) -> void:
    if ch == channel:
        return
    channel = ch
    _switch = 0.0 if ch == "off" else 0.22
    _build(ch)


func toggle_channel() -> String:
    var list := ["off", "slate", "static", "news", "cartoon", "ad"]
    var i := list.find(channel)
    var nxt: String = list[posmod(i + 1, list.size())]
    set_channel(nxt)
    return nxt


## 每帧的画面材质 + 平均亮度（亮度表决定屏幕光多强）
func _build(ch: String) -> void:
    _mats.clear()
    _lum.clear()
    # Standby is one static glass material: do not generate six identical pictures.
    var frame_count := 1 if ch == "off" else maxi(1, frames)
    for i in frame_count:
        var m: StandardMaterial3D = M.surface("screen", {"channel": ch, "phase": i, "size": size, "energy": display_emission})
        _mats.append(m)
        _lum.append(_shared_luma(m))
    _phase = posmod(_phase, _mats.size())
    _write()
    set_process(ch != "off")


## 平均亮度从贴图上直接读，而不是凭"新闻台应该多亮"写死 —— 换一张图，光就跟着变。
## 16×16 网格抽样（不是逐像素，也不指望 mipmap：get_region 读不到 mipmap 的级别）。
const FRAME_LUMA_META := &"_villa_tv_frame_luma_v1"

# Only used for production program textures. The scalar belongs to the
# texture, not to a TV or a light; two sets may use different emission without
# duplicating images or GPU readbacks. No global cache holds textures alive.
static func _shared_luma(m:StandardMaterial3D)->float:
    var texture:=m.albedo_texture
    if texture==null:return 0.5
    if texture.has_meta(FRAME_LUMA_META):return float(texture.get_meta(FRAME_LUMA_META))
    var image:=texture.get_image()
    if image==null or image.is_empty():return 0.5
    var value:=_sample_image(image)
    texture.set_meta(FRAME_LUMA_META,value)
    # Resource change invalidates even if a caller updates pixels in-place.
    # Bind a weak ref: a signal must not keep its own texture alive.
    texture.changed.connect(_invalidate_frame.bind(weakref(texture)),CONNECT_ONE_SHOT)
    return value

static func _invalidate_frame(reference:WeakRef)->void:
    var texture:=reference.get_ref() as Texture2D
    if texture!=null and texture.has_meta(FRAME_LUMA_META):texture.remove_meta(FRAME_LUMA_META)

# Kept as a fresh independent computation for diagnostics and arbitrary materials.
static func _avg_luma(m:StandardMaterial3D)->float:
    if m.albedo_texture==null:return 0.5
    var image:=m.albedo_texture.get_image()
    return _sample_image(image) if image!=null and not image.is_empty() else 0.5

static func _sample_image(im:Image)->float:
    var w := im.get_width()
    var h := im.get_height()
    var step := maxi(w / 16, 1)
    var sum := 0.0
    var n := 0
    var yy := 0
    while yy < h:
        var xx := 0
        while xx < w:
            var c := im.get_pixel(xx, yy)
            sum += c.r * 0.299 + c.g * 0.587 + c.b * 0.114
            n += 1
            xx += step
        yy += step
    return clampf(sum / maxf(float(n), 1.0), 0.0, 1.0)


func _process(delta: float) -> void:
    if channel == "off" or _mats.is_empty() or delta <= 0.0:
        return
    var was_switching := _switch > 0.0
    _switch = maxf(0.0, _switch - delta)
    var step := 1.0 / maxf(fps, 0.5)
    _t += delta
    var elapsed_frames := floori(_t / step)
    if elapsed_frames > 0:
        # Time controls the shown frame; a hitch skips past expired frames in
        # one update instead of replaying them over the next several renders.
        _t = fmod(_t, step)
        _phase = posmod(_phase + elapsed_frames, _mats.size())
    if elapsed_frames > 0 or (was_switching and _switch == 0.0):
        _write()


func _write() -> void:
    if channel == "off":
        if screen_mi != null:
            screen_mi.material_override = _mats[0]
        if light != null:
            light.light_energy = 0.0
        if standby != null:
            standby.visible = true
        return
    if standby != null:
        standby.visible = false
    var show_static := _switch > 0.0
    var idx := _phase
    if show_static:
        idx = posmod(idx * 3 + _seed, _mats.size())
    if screen_mi != null and idx < _mats.size():
        screen_mi.material_override = _mats[idx]
    if light != null and idx < _lum.size():
        var l := float(_lum[idx])
        var flick := 1.0 + 0.14 * sin(_t * 60.0 + float(_seed))
        if channel == "static":
            l = 0.30 + 0.35 * absf(sin(_t * 12.0 + float(_seed)))
        light.light_energy = base_energy * l * flick
    if light != null and not light.is_in_group("villa_lights"):
        light.add_to_group("villa_lights")


## 供实验场与回归读：此刻屏幕光的能量（0 表示关机）
func screen_energy() -> float:
    return light.light_energy if light != null else 0.0


## 当前这一帧的**画面平均亮度**（不含基础能量、也不含闪烁）。
## 为什么要把这个单独拿出来：screen_energy() 里乘了 ±14% 的 flick，
## 两个亮度只差 0.02~0.05 的通道用它比会被闪烁盖掉（回归里"广告 vs 灰板"就是
## 这么假红的：实测两通道内容亮度 0.339 / 0.338，本来就几乎一样亮）。
## 要证"光跟着画面走"，比的是这一层。
func frame_luma() -> float:
    if _lum.is_empty():
        return 0.0
    return float(_lum[posmod(_phase, _lum.size())])

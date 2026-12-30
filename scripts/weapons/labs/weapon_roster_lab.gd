extends "res://scripts/weapons/labs/realistic_weapon_lab.gd"
## Exterior browser; production FPS status belongs to the dedicated action labs.
const Ui := preload("res://scripts/ui/ui_kit.gd")
const CS01Asset := preload("res://scripts/weapons/labs/cs01_candidate_asset.gd")
var _roster_note: Label
var _roster_keys: Label
var _roster_more: Label

const ShotgunAsset := preload("res://scripts/weapons/labs/realistic_shotgun_asset.gd")
const FAMILY_TITLES := {
    "ar": "01  MODERN CARBINE",
    "ak": "02  WOOD-FURNITURE RIFLE",
    "smg": "03  COMPACT SMG",
    "shotgun": "04  PUMP SHOTGUN",
    "br01": "05  BR01 BATTLE RIFLE",
    "cs01": "06  CS01 COMPACT SMG",
    "qbz": "07  QBZ-191 RIFLE",
}


func _ready() -> void:
    RenderingServer.set_default_clear_color(Color(0.03, 0.04, 0.06))
    super._ready()
    get_viewport().size_changed.connect(_layout_studio)
    _layout_studio()


func build_ui() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    title = Ui.label(canvas, "", Ui.S_TITLE, Ui.INK, Vector2.ZERO, Vector2.ZERO)
    _roster_note = Ui.label(canvas, "外观与附件观察；不是第一人称动作验收。关闭窗口即可返回内容入口。", Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2.ZERO)
    status = Ui.label(canvas, "", Ui.S_BODY, Ui.GOLD, Vector2.ZERO, Vector2.ZERO)
    _roster_keys = Ui.label(canvas, "A AR · K AK · S SMG · G 管式霰弹枪 · B BR01 · C CS01 · Z QBZ", Ui.S_BODY, Ui.INK, Vector2.ZERO, Vector2.ZERO)
    _roster_more = Ui.label(canvas, "1–6 视角 · M 拆弹匣 · Space 运动 · R 复位 · Esc 关闭", Ui.S_TINY, Ui.MUTED, Vector2.ZERO, Vector2.ZERO)
    for label in [title, _roster_note, status, _roster_keys, _roster_more]:
        label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _layout_studio() -> void:
    if viewport == null:
        return
    var frame := get_viewport().get_visible_rect().size
    var panel := viewport.get_parent() as SubViewportContainer
    panel.position = Vector2(24, 104)
    panel.size = Vector2(maxf(1, frame.x - 48), maxf(1, frame.y - 250))
    var labels := [title, _roster_note, status, _roster_keys, _roster_more]
    var offsets := [20.0, 60.0, frame.y - 128, frame.y - 88, frame.y - 48]
    for i in labels.size():
        (labels[i] as Label).position = Vector2(32, offsets[i])
        (labels[i] as Label).size = Vector2(frame.x - 64, 36)


func load_family(value: String) -> bool:
    var result: Dictionary
    if value == "cs01":
        result = CS01Asset.instantiate_checked("cs01")
    elif value == "shotgun":
        result = ShotgunAsset.instantiate_checked()
    else:
        result = Asset.instantiate_checked(value)
    if result["root"] == null:
        push_error("WEAPON_ROSTER rejected %s: %s" % [value, str(result["failures"])])
        return false
    if model != null:
        model.free()
    family = value
    model = result["root"]
    studio.add_child(model)
    magazine = Asset.find_named(model, "WPN_Magazine")
    if magazine != null:
        seated = magazine.transform
    moving = false
    title.text = "EXTERIOR STUDY  /  " + String(FAMILY_TITLES.get(value, value.to_upper()))
    select_view(view_name)
    set_out(out and magazine != null)
    return true


func set_out(value: bool) -> void:
    out = value
    if magazine != null:
        magazine.transform = seated
        if out:
            magazine.position += Vector3.DOWN * .24
    select_view(view_name)


func update_status() -> void:
    var mag := "NO DETACHABLE MAGAZINE (TUBE-FED)"
    if magazine != null:
        mag = "MAGAZINE SEPARATED" if out else "MAGAZINE SEATED"
    status.text = "%s  /  %s     ·     MODEL REVIEW" % [view_name.to_upper(), mag]


func _process(delta: float) -> void:
    if not moving or magazine == null:
        return
    clock += delta
    var t := (1.0 - cos(clock * PI)) * .5
    magazine.transform = seated
    magazine.position += Vector3.DOWN * .24 * t


func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_S:
                load_family("smg")
                return
            KEY_B:
                load_family("br01")
                return
            KEY_C:
                load_family("cs01")
                return
            KEY_G:
                load_family("shotgun")
                return
            KEY_Z:
                load_family("qbz")
                return
            KEY_M, KEY_SPACE, KEY_R:
                if magazine == null:
                    return
    super._unhandled_key_input(event)

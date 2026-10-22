extends "res://scripts/weapons/labs/realistic_weapon_lab.gd"
## 武器候选陈列：在旧 realistic_weapon_lab 的基础上加 SMG（S）与霰弹枪（G）。
## 只重写切枪 / 拆弹匣相关的几处，旧实验室一行不动（它仍只认 AR / AK）。
## 霰弹枪是管式供弹，没有 WPN_Magazine：拆弹匣 / 运动演示对它自动失效，不造假弹匣。
## 状态：SMG / 霰弹枪外观与锚点已合入 main；第一人称（FpsDirector / V4 手臂 / 换弹）未接。

const ShotgunAsset := preload("res://scripts/weapons/labs/realistic_shotgun_asset.gd")
const FAMILY_TITLES := {
    "ar": "01  MODERN CARBINE",
    "ak": "02  WOOD-FURNITURE RIFLE",
    "smg": "03  COMPACT SMG",
    "shotgun": "04  PUMP SHOTGUN",
}


func build_ui() -> void:
    super.build_ui()
    var canvas := CanvasLayer.new()
    add_child(canvas)
    var hint := Label.new()
    hint.position = Vector2(32, 876)
    hint.text = "S SMG    G Shotgun（管式供弹，无弹匣）    A / K 回到 AR / AK"
    hint.add_theme_font_size_override("font_size", 16)
    hint.modulate = Color(.64, .72, .79)
    canvas.add_child(hint)


func load_family(value: String) -> bool:
    var result: Dictionary
    if value == "shotgun":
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
    status.text = "%s  /  %s     •     Exterior only — FPS arms / reload integration pending" % [view_name.to_upper(), mag]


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
            KEY_G:
                load_family("shotgun")
                return
            KEY_M, KEY_SPACE, KEY_R:
                if magazine == null:
                    return
    super._unhandled_key_input(event)

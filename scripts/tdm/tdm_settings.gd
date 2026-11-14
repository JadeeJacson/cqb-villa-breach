extends RefCounted
## TDM 对局配置：杀数上限 / 局时 / 地图 / 三槽装备。
## 独立存档 user://tdm_settings.json —— 不碰 GameState 与主游戏出击配置/生涯
## （与《零号频道》HorrorSave 同一口径：独立模式带自己的持久化）。
## 存档是明文可改的：读到非法值一律回落默认，不让一局起不来。

const PATH := "user://tdm_settings.json"

## 可选杀数 / 可选局时（秒）。菜单设置面板与 match 校验共用这一份真值。
const KILL_LIMITS: Array[int] = [50, 100]
const TIME_LIMITS: Array[int] = [300, 600]
const MAPS := ["cargo", "depot", "motel"]
const DEFAULT_MAP := "cargo"
const DEFAULT_KILL := 100
const DEFAULT_TIME := 600
const DEFAULT_LOADOUT := ["ak", "m870", "p17"]


static func read() -> Dictionary:
    var raw: Dictionary = {}
    if FileAccess.file_exists(PATH):
        var text := FileAccess.get_file_as_string(PATH)
        var parsed: Variant = JSON.parse_string(text)
        if parsed is Dictionary:
            raw = parsed
    return validated(raw)


static func validated(raw: Dictionary) -> Dictionary:
    var out := {
        "map": DEFAULT_MAP,
        "kill_limit": DEFAULT_KILL,
        "time_limit": DEFAULT_TIME,
        "loadout": DEFAULT_LOADOUT.duplicate(),
    }
    if String(raw.get("map", "")) in MAPS:
        out.map = String(raw["map"])
    if int(raw.get("kill_limit", 0)) in KILL_LIMITS:
        out.kill_limit = int(raw["kill_limit"])
    if int(raw.get("time_limit", 0)) in TIME_LIMITS:
        out.time_limit = int(raw["time_limit"])
    var guns: Variant = raw.get("loadout", [])
    if guns is Array and guns.size() == WeaponData.SLOT_COUNT:
        var ok := true
        var picked: Array[String] = []
        for slot in WeaponData.SLOT_COUNT:
            var id := String(guns[slot])
            if WeaponData.slot_of(id) != slot:
                ok = false
                break
            picked.append(id)
        if ok:
            out.loadout = picked
    return out


static func write(cfg: Dictionary) -> void:
    var clean := validated(cfg)
    var f := FileAccess.open(PATH, FileAccess.WRITE)
    if f == null:
        push_warning("TdmSettings: cannot write " + PATH)
        return
    f.store_string(JSON.stringify(clean, "  "))
    f.close()

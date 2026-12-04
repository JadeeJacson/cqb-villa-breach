extends RefCounted
## TDM 对局配置：杀数上限 / 局时 / 地图 / 三槽装备。
## 独立存档 user://tdm_settings.json —— 不碰 GameState 与主游戏出击配置/生涯
## （与《零号频道》HorrorSave 同一口径：独立模式带自己的持久化）。
## 存档是明文可改的：读到非法值一律回落默认，不让一局起不来。

const ModeRules = preload("res://scripts/tdm/mode_rules.gd")
const TdmPerks = preload("res://scripts/tdm/tdm_perks.gd")
const CombatStyle = preload("res://scripts/tdm/combat_style.gd")

const PATH := "user://tdm_settings.json"
static var training_requested := false

## 可选杀数 / 可选局时（秒）。菜单设置面板与 match 校验共用这一份真值。
const KILL_LIMITS: Array[int] = [50, 100]
const TIME_LIMITS: Array[int] = [300, 600]
const MAPS := ["cargo", "depot", "motel", "freight"]
## 自定义房（P1）：玩法/重生延迟/AI 强度/武器限制。
## 玩法/武器限制键集单源在 mode_rules，技能特长键集单源在 tdm_perks（避免清单漂移）。
const MODES := ModeRules.MODES
const LOCKS := ModeRules.LOCKS
const RESPAWN_CHOICES: Array[int] = [2, 3, 5]
const AI_LEVELS := ["rookie", "veteran", "elite"]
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
        "mode": "tdm",
        "style": CombatStyle.DEFAULT,
        "kill_limit": DEFAULT_KILL,
        "time_limit": DEFAULT_TIME,
        "respawn_delay": 3,
        "ai_level": "veteran",
        "weapon_lock": "all",
        "loadout": DEFAULT_LOADOUT.duplicate(),
        "perks": ["", "", ""],
    }
    if String(raw.get("map", "")) in MAPS:
        out.map = String(raw["map"])
    if String(raw.get("mode", "")) in MODES:
        out.mode = String(raw["mode"])
    if out.mode == "demolition":
        out.map = "freight"
    # 个人战（2026-12-04 试水）：先只在双环旅馆（motel 槽位新图）开，仿爆破绑定。
    if out.mode == "ffa":
        out.map = "motel"
    if int(raw.get("kill_limit", 0)) in KILL_LIMITS:
        out.kill_limit = int(raw["kill_limit"])
    if int(raw.get("time_limit", 0)) in TIME_LIMITS:
        out.time_limit = int(raw["time_limit"])
    if int(raw.get("respawn_delay", 0)) in RESPAWN_CHOICES:
        out.respawn_delay = int(raw["respawn_delay"])
    if String(raw.get("ai_level", "")) in AI_LEVELS:
        out.ai_level = String(raw["ai_level"])
    if String(raw.get("weapon_lock", "")) in LOCKS:
        out.weapon_lock = String(raw["weapon_lock"])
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
    out.style = CombatStyle.validated(raw.get("style", CombatStyle.DEFAULT))
    out.perks = TdmPerks.validated(raw.get("perks", []))
    if out.style == CombatStyle.CLASSIC:
        out.perks = ["", "", ""]
    return out


static func write(cfg: Dictionary) -> void:
    var clean := validated(cfg)
    var f := FileAccess.open(PATH, FileAccess.WRITE)
    if f == null:
        push_warning("TdmSettings: cannot write " + PATH)
        return
    f.store_string(JSON.stringify(clean, "  "))
    f.close()


static func request_training() -> void:
    training_requested = true


static func consume_training_request() -> bool:
    var requested := training_requested
    training_requested = false
    return requested


static func cancel_training_request() -> void:
    training_requested = false

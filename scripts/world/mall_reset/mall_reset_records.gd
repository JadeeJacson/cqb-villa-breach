extends RefCounted
## Deliberately versioned, separate from legacy career / mall / daily ranks.
const PATH := "user://mall_reset_v3.cfg"
const VERSION := "mall_reset_r3"

static func key_for(difficulty: int, buddy: bool, variant: int, daily: String) -> String:
    # 保留历史 d0..d2。旧 d2 是聚合记录，无法可靠拆分，进化从独立 d3 开始。
    var slot := clampi(difficulty, 0, GameState.DIFF_PLAN.size() - 1)
    return "%s/d%d/b%d/v%d/%s" % [VERSION, slot, int(buddy), clampi(variant, 0, 2),
        daily if not daily.is_empty() else "free"]

static func read_record(key: String, path: String = PATH) -> Dictionary:
    var cfg := ConfigFile.new()
    if cfg.load(path)!=OK:return {}
    var value: Variant = cfg.get_value("records",key,{})
    return value if value is Dictionary else {}

static func store(key: String, result: Dictionary, path: String = PATH) -> Error:
    var cfg := ConfigFile.new()
    var status := cfg.load(path)
    if status!=OK and status!=ERR_FILE_NOT_FOUND:return status
    var old: Variant = cfg.get_value("records",key,{})
    var row: Dictionary = old if old is Dictionary else {}
    row["runs"] = int(row.get("runs",0))+1
    row["wins"] = int(row.get("wins",0))+int(result.get("won",false))
    row["last"] = result.duplicate(true)
    if result.get("won",false):
        var best := float(row.get("best_seconds",INF))
        if float(result.elapsed)<best:row["best_seconds"] = result.elapsed
    cfg.set_value("records",key,row)
    # Same-directory rename: never truncate the only valid record on interrupted writes.
    var temp := path+".tmp"
    var error := cfg.save(temp)
    if error!=OK:return error
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))

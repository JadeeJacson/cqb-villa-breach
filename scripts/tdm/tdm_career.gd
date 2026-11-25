extends RefCounted
## TDM 独立生涯（user://tdm_career.json）：只记团队死斗自己的对局账，
## 与主游戏生涯（Achievements/results）互不相干——独立模式带独立生涯，
## 口径与《零号频道》独立存档一致。
## 明文存档可改：只累加合法的非负整数，坏字段当 0 处理，永不崩、不给负数。

const PATH := "user://tdm_career.json"
const TdmRank = preload("res://scripts/tdm/tdm_rank.gd")


static func read() -> Dictionary:
    var raw: Dictionary = {}
    if FileAccess.file_exists(PATH):
        var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
        if parsed is Dictionary:
            raw = parsed
    return validated(raw)


static func validated(raw: Dictionary) -> Dictionary:
    return {
        "matches": _nat(raw.get("matches", 0)),
        "wins": _nat(raw.get("wins", 0)),
        "losses": _nat(raw.get("losses", 0)),
        "draws": _nat(raw.get("draws", 0)),
        "kills": _nat(raw.get("kills", 0)),
        "deaths": _nat(raw.get("deaths", 0)),
        "best_streak": _nat(raw.get("best_streak", 0)),
        "rank_points": _nat(raw.get("rank_points", 0)),
        "map_matches": _nat_map(raw.get("map_matches", {})),
        "map_wins": _nat_map(raw.get("map_wins", {})),
        "mode_matches": _nat_map(raw.get("mode_matches", {})),
        "mode_wins": _nat_map(raw.get("mode_wins", {})),
        "bomb_plants": _nat(raw.get("bomb_plants", 0)),
        "bomb_defuses": _nat(raw.get("bomb_defuses", 0)),
    }


static func _nat(value: Variant) -> int:
    return maxi(0, int(value)) if value is int or value is float else 0


static func _nat_map(value: Variant) -> Dictionary:
    var out := {}
    if value is Dictionary:
        for key: Variant in value:
            var n := _nat(value[key])
            if n > 0:
                out[String(key)] = n
    return out


## 记一局：传入结算行（winner：-1 平 / 0 蓝 / 1 橙，player_team：玩家所在队，
## map_id、kills、deaths、streak）。返回更新后的生涯账（写盘后）。
static func record_match(result: Dictionary) -> Dictionary:
    var career := read()
    career.matches += 1
    career.kills += _nat(result.get("kills", 0))
    career.deaths += _nat(result.get("deaths", 0))
    career.bomb_plants += _nat(result.get("bomb_plants", 0))
    career.bomb_defuses += _nat(result.get("bomb_defuses", 0))
    career.best_streak = maxi(int(career.best_streak), _nat(result.get("streak", 0)))
    # 段位分：胜场/K-D/连杀结算，单局净分由 TdmRank 钳制；总分不为负。
    career.rank_points = maxi(0, int(career.rank_points) + TdmRank.points_for(result))
    var winner := int(result.get("winner", -1))
    var player_team := int(result.get("player_team", 0))
    if winner < 0:
        career.draws += 1
    elif winner == player_team:
        career.wins += 1
    else:
        career.losses += 1
    var map_id := String(result.get("map_id", ""))
    if map_id != "":
        var mm: Dictionary = career.map_matches
        var mw: Dictionary = career.map_wins
        mm[map_id] = int(mm.get(map_id, 0)) + 1
        if winner == player_team:
            mw[map_id] = int(mw.get(map_id, 0)) + 1
        career.map_matches = mm
        career.map_wins = mw
    var mode_id := String(result.get("mode", "tdm"))
    if mode_id != "":
        var mode_matches: Dictionary = career.mode_matches
        var mode_wins: Dictionary = career.mode_wins
        mode_matches[mode_id] = int(mode_matches.get(mode_id, 0)) + 1
        if winner == player_team:
            mode_wins[mode_id] = int(mode_wins.get(mode_id, 0)) + 1
        career.mode_matches = mode_matches
        career.mode_wins = mode_wins
    var f := FileAccess.open(PATH, FileAccess.WRITE)
    if f != null:
        f.store_string(JSON.stringify(career, "  "))
        f.close()
    else:
        push_warning("TdmCareer: cannot write " + PATH)
    return career


## 菜单/结算单行摘要：生涯 12 局 · 7 胜 · K/D 1.8 —— 空生涯返回空串（不占版面）。
static func summary_line(career: Dictionary) -> String:
    var matches := int(career.get("matches", 0))
    if matches <= 0:
        return ""
    var kills := int(career.get("kills", 0))
    var deaths := int(career.get("deaths", 0))
    var kd := float(kills) if deaths == 0 else float(kills) / float(deaths)
    var summary := "死斗生涯 · %d 局 · %d 胜 · K/D %.1f" % [matches, int(career.get("wins", 0)), kd]
    if int(career.get("bomb_plants", 0)) > 0 or int(career.get("bomb_defuses", 0)) > 0:
        summary += " · 安放 %d / 拆除 %d" % [int(career.get("bomb_plants", 0)), int(career.get("bomb_defuses", 0))]
    return summary

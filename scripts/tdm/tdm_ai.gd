extends RefCounted
## 5v5（含爆破/占点等 TDM 玩法）bot 强度档 —— 这张表就是唯一真值。
## 主线的 GameState.DIFF_PLAN 不参与 5v5，两边别互相抄数值。
##
## 每一列都对应一条能量出来的行为，不做「看起来更难」的装饰：
##   reaction_scale  首发反应延迟倍率（基数 0.24~0.46s，见 team_bot._scan）
##   spread_scale    随机散布锥倍率
##   spread_floor    散布锥加性下限（度）—— 拆掉「经典风格 bot 站定后基数塌到 0.18°、
##                   三档都是 100% 命中」这个乘性缩放失效区
##   lag_s           开火瞄点按目标速度回退的秒数：走位第一次真的有回报
##   error_deg       一轮点射的系统性瞄点偏差（度）：新兵「知道你在哪但打不散」
##   burst           一轮点射的发数区间
##
## 数值口径（2026-12-08 制作人拍板：新兵 2~3 人同射 ≈ 2 秒倒地）由
## tests/tdm/probe_tdm_difficulty.gd + probe_tdm_live_ai.gd 实测回抄，不靠推理。
const LEVELS := {
    "rookie": {"reaction_scale": 1.8, "spread_scale": 1.55, "spread_floor": 1.6,
        "lag_s": 0.26, "error_deg": 1.5, "burst": [2, 4]},
    "veteran": {"reaction_scale": 1.0, "spread_scale": 1.0, "spread_floor": 0.8,
        "lag_s": 0.14, "error_deg": 0.7, "burst": [3, 5]},
    "elite": {"reaction_scale": 0.62, "spread_scale": 0.72, "spread_floor": 0.0,
        "lag_s": 0.05, "error_deg": 0.15, "burst": [3, 6]},
}
const DEFAULT := "veteran"
const NAMES := {"rookie": "新兵", "veteran": "老兵", "elite": "精英"}


static func row(level: String) -> Dictionary:
    return LEVELS.get(level, LEVELS[DEFAULT])


static func display_name(level: String) -> String:
    return String(NAMES.get(level, level))

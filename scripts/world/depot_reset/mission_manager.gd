extends "res://scripts/core/game_manager.gd"
const DepotRules = preload("res://scripts/world/depot_reset/mission_rules.gd")

func rank(won: bool) -> String:
    return DepotRules.grade(won,elapsed,accuracy(),damage_taken,arrests,enemy_total,executed+roe_violations)

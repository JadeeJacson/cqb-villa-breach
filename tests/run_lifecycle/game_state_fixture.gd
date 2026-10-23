extends Node
signal slowmo_done
var mission := 0
var op := 0
var daily_mode := false
var difficulty := 0
var level_variant := 0
var with_buddy := true
var rank_records: Array[String] = []
func do_slowmo(_scale: float, _seconds: float) -> void:
    pass # Completion deliberately controlled by the test, including duplicates.
func record_rank(rank: String) -> void:
    rank_records.append(rank)

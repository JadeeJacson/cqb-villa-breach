extends Node
## Test-only profile dictionary, no disk writes or production unlock claims.
var career := {"wins":7,"marker":"unchanged"}
var auto_start := false
func bound_key_text(action: String) -> String: return "Custom-"+action

var mission := 0
var op := 0
func diff_name() -> String:return "Test difficulty"
func variant_name() -> String:return "Test variant"

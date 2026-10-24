extends Node
## Test-only profile dictionary, no disk writes or production unlock claims.
var career := {"wins":7,"marker":"unchanged"}
var auto_start := false
func bound_key_text(action: String) -> String: return "Custom-"+action

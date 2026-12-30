extends "res://tests/verify_villa_service.gd"
## QA applies new policy to the full imported fixture, then traverses in Low.
## It does not change the legacy production Base/preview or actor parameters.
const FullLightContract = preload("res://tests/villa_runtime_light_contract.gd")
func _configure_sample(sample: Dictionary) -> void:
    for result in FullLightContract.verify(sample, 15, 15):
        _ok(result[0], result[1])
    print("[GUARDED-LOW-TRAVERSAL] fixture=service quality=Low")

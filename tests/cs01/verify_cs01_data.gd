extends SceneTree
const Data=preload("res://scripts/weapons/weapon_data.gd")
func _initialize()->void:
    var gun=Data.make_cs01()
    assert(gun.id=="cs01" and gun.model_kind=="smg")
    assert(gun.mag_size==30 and gun.reserve==90 and gun.rpm==800)
    assert(Data.DEFAULT_LOADOUT==["ar15","m870","p17"])
    assert(not Data.ids_for_slot(0).has("cs01"))
    assert(Data.make_smg().id=="vk9")
    Data.apply_loadout(gun,true,Data.OPTIC_DOT)
    assert(gun.suppressed and is_equal_approx(gun.reload_time,1.97))
    print("[CS01-DATA] checks=6 failed=0");quit()

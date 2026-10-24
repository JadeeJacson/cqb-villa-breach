extends SceneTree
const Data=preload("res://scripts/weapons/weapon_data.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL ",label)
func _initialize()->void:
    var gun=Data.make_ar_longrail()
    check(gun.id=="ar_longrail" and gun.model_kind=="rifle","AR opt-in identity")
    check(gun.mag_size==30 and gun.rpm==780,"existing rifle gameplay balance retained")
    check(Data.DEFAULT_LOADOUT==["ar15","m870","p17"],"default loadout unchanged")
    check(not Data.ids_for_slot(0).has("ar_longrail"),"no catalog/save migration")
    check(Data.make_rifle().id=="ar15" and Data.make_cs01().id=="cs01","old rifle and CS01 identities unchanged")
    Data.apply_loadout(gun,true,Data.OPTIC_DOT)
    check(gun.suppressed and is_equal_approx(gun.reload_time,2.40),"shared suppressor penalty retained")
    print("[AR-DATA] checks=",checks," failed=",failures.size());quit(0 if failures.is_empty() else 1)

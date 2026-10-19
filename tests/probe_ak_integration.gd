extends Node
const Adapter=preload("res://scripts/characters/ak_integration/ak_character_adapter.gd")
func _ready():
    var rig=Adapter.new()
    rig.automatic=false
    add_child(rig)
    print("LOAD ",rig.failure)
    var samples=[]
    var transforms=[]
    rig.set_aim(true)
    for i in 61:
        rig.advance_action(1.0/60.0)
        samples.append({"time":-1.0+i/60.0,"r":rig.right_error,"l":rig.left_error})
    rig.begin_reload()
    for i in int(ceil(5.1/Adapter.PLAYBACK_RATE*60.0))+1:
        rig.advance_action(1.0/60.0)
        samples.append({"time":rig.action_time,"r":rig.right_error,"l":rig.left_error})
        for node in [rig.initial_magazine,rig.spare_magazine]:
            var t:Transform3D=rig.weapon.global_transform.affine_inverse()*node.global_transform
            transforms.append({"time":rig.action_time,"which":"old" if node==rig.initial_magazine else "new","origin":[t.origin.x,t.origin.y,t.origin.z],"columns":[[t.basis.x.x,t.basis.x.y,t.basis.x.z],[t.basis.y.x,t.basis.y.y,t.basis.y.z],[t.basis.z.x,t.basis.z.y,t.basis.z.z]]})
    var output={"samples":samples,"magazine_transforms":transforms,"solve_failures":rig.solver_failures,"events":rig.events,"reparents":rig.reparent_errors,"inventory":[rig.loaded_rounds,rig.spare_rounds,rig.stowed_rounds]}
    FileAccess.open(OS.get_environment("CQB_AK_MOTION_REPORT"),FileAccess.WRITE).store_string(JSON.stringify(output,"  "))
    print("AK_MOTION_EXPORT_DONE SOLVER_FAILURES ",rig.solver_failures.size()," hand errors ",rig.right_error," ",rig.left_error," inventory ",rig.inventory_total())
    get_tree().quit()

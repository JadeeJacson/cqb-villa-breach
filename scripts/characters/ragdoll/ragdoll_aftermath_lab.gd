extends 'res://scripts/characters/ragdoll/ragdoll_motion_lab.gd'
## Full opt-in death lifecycle preview, leaving prior motion/physics fixtures unchanged.
const Aftermath=preload('res://scripts/characters/ragdoll/death_aftermath.gd')
var aftermath:Node3D
func reset_sample(index:int)->void:
 await super.reset_sample(index)
 aftermath=Aftermath.new();fixtures.add_child(aftermath);aftermath.bind(rag)
 if not OS.get_environment("RAGDOLL_CAPTURE_DIR").is_empty():aftermath.set_process(false)
func _process(dt:float)->void:
 super._process(dt)
 if not is_instance_valid(rag) or not is_instance_valid(aftermath):return
 label.text='V2 COMPLETE DEATH | ISOLATED LAB | WIP\n[ / ] case   R: reset   Space: hit\n%s | move > hit > drop > settle > pool\n%s | stop=%s | %.2fs\nPool: %s | visual settle is NOT physical sleep'%[samples[sample_id].id,rag.state,rag.stop_reason,rag.elapsed,'grounded' if aftermath.pool_created else 'pending']

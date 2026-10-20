extends SceneTree
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print('FAIL ',label)
func _initialize()->void:call_deferred('run')
func run()->void:
 var Reaction=load('res://scripts/characters/ragdoll/supported_hit_reaction.gd')
 var Character=load('res://scripts/characters/v2/character_v2.gd')
 var Rag=load('res://scripts/characters/ragdoll/character_ragdoll.gd')
 var world:=Node3D.new();root.add_child(world);var actor=Character.new();world.add_child(actor);await process_frame
 actor.animation_player.pause();var rag=Rag.new();actor.add_child(rag)
 check(rag.configure(actor.skeleton,actor.animation_player)=='','actual rig')
 var reaction=Reaction.new();actor.skeleton.add_child(reaction)
 check(reaction.configure(rag)=='','modifier under new skeleton')
 reaction.active=false
 check(reaction.hit('leg',Vector3.BACK)=='unsupported_part','no leg collapse while living')
 check(reaction.hit('chest',Vector3.INF)=='invalid_hit','finite inputs')
 check(reaction.hit('chest',Vector3.BACK)=='','supported chest hit')
 var peak:=0.0
 for i in 240:
  reaction.advance_spring(1.0/120.0)
  for row in reaction.offsets.values():peak=maxf(peak,row.angle.length());check(row.angle.length()<=reaction.max_angle+.000001,'bounded response')
 check(peak>.02 and peak<.16,'visible small supported deflection')
 check(reaction.offsets.is_empty(),'spring returns to rest')
 for i in 100:reaction.hit('upperarm_L',Vector3.RIGHT,6.0)
 for row in reaction.offsets.values():check(row.speed.length()<=3.00001,'rapid hits capped')
 check(rag.state=='animated' and actor.weapon_meshes[0].visible,'nonlethal hit does not drop weapon or kill')
 # Exercise the actual modifier callback and verify it stops after death ownership changes.
 reaction.active=true
 for i in 3:await process_frame
 var before:Vector3=actor.global_position
 check(rag.begin_death(Vector3.ZERO,'chest',Vector3.ZERO,Vector3(0,1,0))=='','physical death takes over')
 reaction._process_modification()
 check(not reaction.active and reaction.offsets.is_empty(),'no modifier fights physical skeleton')
 check(actor.global_position==before,'no root/locomotion write')
 rag.freeze('manual');world.free()
 print('SUPPORTED_HIT_REACTION ',checks,' checks / ',failures,' failures');quit(1 if failures else 0)

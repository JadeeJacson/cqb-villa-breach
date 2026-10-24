extends Node
const Cache=preload("res://scripts/characters/ragdoll/rest_fingerprint.gd")
var checks:=0
var failed:=0
func ok(v:bool,label:String)->void:
    checks+=1
    if not v:failed+=1;push_error(label)
func oracle(sk:Skeleton3D)->String:
    var text:=""
    for i in sk.get_bone_count():
        text+="%s|%s|%s;"%[sk.get_bone_name(i),sk.get_bone_parent(i),sk.get_bone_rest(i)]
    return text.sha256_text()
func compare(sk:Skeleton3D,label:String)->void:
    ok(Cache.signature(sk)==oracle(sk),label+" exact original serialization")
func make()->Skeleton3D:
    var sk:=Skeleton3D.new();add_child(sk)
    sk.add_bone("root");sk.add_bone("child");sk.add_bone("tip")
    sk.set_bone_parent(1,0);sk.set_bone_parent(2,1)
    sk.set_bone_rest(1,Transform3D(Basis.IDENTITY,Vector3(0,1,0)))
    sk.set_bone_rest(2,Transform3D(Basis.IDENTITY,Vector3(.1,.4,.01)))
    return sk
func _ready()->void:run.call_deferred()
func run()->void:
    var sk:=make();compare(sk,"cold")
    var initial:=Cache.signature(sk)
    for i in 5:compare(sk,"repeat "+str(i))
    var twin:=make();compare(twin,"other skeleton identical layout")
    sk.set_bone_pose_position(1,Vector3(1,2,3));sk.set_bone_pose_rotation(1,Quaternion(Vector3.UP,.7))
    ok(Cache.signature(sk)==initial,"pose is not rest signature")
    sk.position=Vector3(2,3,4);sk.rotation=Vector3(.1,.4,.2)
    ok(Cache.signature(sk)==initial,"world transform does not alter local rest fingerprint")
    sk.set_bone_enabled(1,false);ok(Cache.signature(sk)==initial,"enabled flag not in old fingerprint")
    var original:=sk.get_bone_rest(1);var changed:=original;changed.origin.x=0.00000001
    sk.set_bone_rest(1,changed)
    # Must read the changed value immediately, before any process/physics frame.
    compare(sk,"same-call tiny rest mutation")
    ok(Cache._rests[1]==changed,"tiny exact value recaptured even when formatted string rounds")
    changed.origin=Vector3(.03,.8,.2);changed.basis=Basis(Vector3.RIGHT,.2);sk.set_bone_rest(1,changed)
    compare(sk,"same-call translated and rotated rest")
    ok(Cache.signature(sk)!=initial,"nontrivial rest changes signature")
    sk.set_bone_rest(1,original);compare(sk,"immediate restoration")
    sk.set_bone_name(1,"renamed");compare(sk,"immediate rename")
    sk.set_bone_name(1,"child");sk.set_bone_parent(2,0);compare(sk,"immediate reparent")
    sk.add_bone("extra");compare(sk,"bone addition")
    sk.clear_bones();compare(sk,"clear count")
    sk.add_bone("reordered");sk.add_bone("root");sk.set_bone_parent(1,0);compare(sk,"rebuilt layout")
    twin.free();sk.free()
    var replacement:=make();compare(replacement,"freed skeleton replaced without object ownership")
    # Deterministic exact-value changes stress miss/hit/restoration transitions.
    var rng:=RandomNumberGenerator.new();rng.seed=20261023
    for i in 100:
        var rest:=Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)),Vector3(rng.randf(),rng.randf(),rng.randf()))
        replacement.set_bone_rest(1,rest);compare(replacement,"mutation "+str(i));compare(replacement,"hot "+str(i))
    replacement.free()
    var world:=Node3D.new();add_child(world);Effects.level_root=world
    for role in 3:
        var actor:CharacterBody3D=Enemy.new() if role==0 else (Hostage.new() if role==1 else Buddy.new())
        world.add_child(actor);actor.set_process(false);actor.set_physics_process(false)
        var rig:Skeleton3D=actor._rig.actor.skeleton
        compare(rig,"production role "+str(role))
        var expected:=oracle(rig)
        if actor is Buddy:actor._die()
        else:actor._die(false)
        ok(actor._rig.death_ragdoll._rest_signature==expected,"adapter keeps exact original signature role "+str(role))
        ok(actor._rig.death_ragdoll._bone_names.size()==rig.get_bone_count(),"adapter bone name order retained")
    world.free();Effects.level_root=null
    print("[REST-FINGERPRINT-CACHE] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(failed)

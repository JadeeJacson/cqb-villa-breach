extends SceneTree
const Asset=preload("res://scripts/weapons/labs/realistic_weapon_asset.gd")
var checks:=0
var failures:Array[String]=[]
func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:failures.append(label);print("FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
    var loaded:=Asset.instantiate_checked("ar")
    check(loaded.root!=null and loaded.failures.is_empty(),"real modules assemble under runtime loader")
    if loaded.root==null:quit(1);return
    var gun:Node3D=loaded.root;root.add_child(gun)
    check(Asset.validate(gun,loaded.contract).is_empty(),"all authored anchor transforms, ownership and metre scale")
    var expected:={"WPN_Bolt":Vector3(.022,.071,-.076),"WPN_ChargeHandle":Vector3(0,.092,.070),"WPN_Selector":Vector3(0,.029,.014)}
    for name in expected:
        var node:=Asset.find_named(gun,name)
        check(node!=null and node.position.distance_to(expected[name])<.000001,name+" calibrated motion origin")
        check(node!=null and node.get_child_count()>0,name+" owns actual moving geometry")
    var rigid:={}
    for mesh in gun.find_children("*","MeshInstance3D",true,false):
        if String(mesh.name).begins_with("ReceiverRail") or String(mesh.name).begins_with("HandguardTop") or String(mesh.name).begins_with("FrontSight") or String(mesh.name).begins_with("RearSight"):
            rigid[mesh]=mesh.global_transform
    check(rigid.size()>20,"independent rail and iron sight geometry exists")
    for id in ["none","sq01_frameless","sq02_thinframe","embedded","sq02_thinframe","none"]:
        var result:=Asset.set_optic(gun,id)
        check(result.failures.is_empty(),id+" mounts without fallback")
        check(Asset.find_named(gun,"WPN_OpticAttachment")==result.node,id+" single attachment ownership")
        for mesh in rigid:check(mesh.is_visible_in_tree() and mesh.global_transform.is_equal_approx(rigid[mesh]),id+" keeps rail/iron "+mesh.name)
        if id.begins_with("sq"):
            var aperture:=Asset.find_named(result.node,"OPTIC_Aperture")
            check(aperture!=null,id+" actual optical aperture")
            check(result.node.transform.is_equal_approx(Transform3D.IDENTITY),id+" no extra mount transform")
    var attached:Node3D=Asset.set_optic(gun,"sq01_frameless").node
    var before:Transform3D=attached.transform
    check(not Asset.set_optic(gun,"invalid_optic").failures.is_empty(),"unknown optic rejected")
    check(is_instance_valid(attached) and attached.transform==before,"unknown selection preserves current optic")
    var socket:=Asset.find_named(gun,"WPN_OpticSocket");socket.name="MissingSocket"
    check(not Asset.set_optic(gun,"sq02_thinframe").failures.is_empty(),"missing socket rejected")
    check(is_instance_valid(attached) and Asset.find_named(gun,"WPN_OpticAttachment")==attached,"failed replacement atomic")
    socket.name="WPN_OpticSocket"
    var mag:=Asset.find_named(gun,"WPN_Magazine");var body:=Asset.find_named(gun,"WPN_Body")
    var muzzle:=Asset.find_named(gun,"WPN_Muzzle");var muzzle_rest:=muzzle.global_transform
    mag.position+=Vector3(0,-.24,0)
    check(muzzle.global_transform.is_equal_approx(muzzle_rest) and body.transform==Transform3D.IDENTITY,"mag removal never moves body/muzzle")
    check(not Asset.validate(gun,loaded.contract).is_empty(),"incorrect seated magazine transform rejected")
    check(Asset.instantiate_checked("../ar").root==null,"invalid family rejected before path access")
    gun.free()
    print("AR_ASSET_DONE ",JSON.stringify({"checks":checks,"failures":failures}))
    quit(0 if failures.is_empty() else 1)

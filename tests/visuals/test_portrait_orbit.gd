extends Node3D
const Exhibit:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Writer:=preload("res://tests/visuals/neutral_rest_review_export.gd")
var checks:=0
var failed:=0
var samples:=0
var blocked:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("PORTRAIT_ORBIT_FAIL ",label)
func _ready()->void:run.call_deferred()
func key(k:Key)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false;get_viewport().push_input(up)
func targets(view:Node3D)->Array[Vector3]:
    var sk:Skeleton3D=view.actor.skeleton
    var result:Array[Vector3]=[]
    for name in ["head","spine02","pelvis","wrist.L","wrist.R","foot.L","foot.R"]:
        var i:=sk.find_bone(name)
        if i>=0:result.append(sk.to_global(sk.get_bone_global_pose(i).origin))
    return result
func sweep(view:Node3D)->MeshInstance3D:
    for actual in view.get_children():
        if actual is MeshInstance3D and actual.visible and actual.mesh is ArrayMesh and actual.material_override!=null:return actual
    return null
func hits(view:Node3D,deck:MeshInstance3D,points:Array[Vector3])->int:
    var a:=deck.mesh.surface_get_arrays(0)
    var positions:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
    var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
    var count:=0
    var from:=deck.to_local(view.camera.global_position)
    for point in points:
        var to:=deck.to_local(point)
        var obstructed:=false
        for i in range(0,indices.size(),3):
            if Geometry3D.segment_intersects_triangle(from,to,positions[indices[i]],positions[indices[i+1]],positions[indices[i+2]])!=null:
                obstructed=true;break
        if obstructed:count+=1
    samples+=points.size();blocked+=count
    return count

func export_rig(view:Node3D,deck:MeshInstance3D,path:String)->Error:
    var group:=Node3D.new();group.name="NativePortraitOrbit"
    add_child(group)
    var backdrop:=MeshInstance3D.new()
    backdrop.name="PortraitBackdrop";backdrop.mesh=deck.mesh;backdrop.material_override=deck.material_override
    group.add_child(backdrop);backdrop.global_transform=deck.global_transform
    var ix:=0
    for light:Light3D in view.find_children("*","Light3D",true,false):
        var copy:=light.duplicate(0) as Light3D
        copy.name=["PortraitKey","PortraitFill","PortraitRim"][ix]
        ix+=1;group.add_child(copy);copy.global_transform=light.global_transform
    var cam:=view.camera.duplicate(0) as Camera3D
    cam.name="PortraitLens";cam.current=false;group.add_child(cam);cam.global_transform=view.camera.global_transform
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    var err:=doc.append_from_scene(group,state)
    if err==OK:err=doc.write_to_filesystem(state,path)
    group.free()
    return err
func run()->void:
    var original_motion:bool=GameState.ui_reduced_motion
    GameState.ui_reduced_motion=true
    var view:=Exhibit.instantiate();add_child(view)
    for i in 3:await get_tree().process_frame
    ck(view.actor.skeleton!=null and view.paused,"real neutral figure in a frozen rest pose")
    var deck:=sweep(view)
    ck(deck!=null and deck.mesh.get_surface_count()==1,"real production studio backdrop")
    if deck==null:
        finish(view,original_motion);return
    var points:=targets(view)
    ck(points.size()>=5,"real head, torso, pelvis and limb bone points")
    var base_cam:Transform3D=view.camera.global_transform
    var base_basis:Basis=deck.global_transform.basis
    ck(hits(view,deck,points)==0,"default view already clear")
    var args:=OS.get_cmdline_user_args()
    var out:=""
    if args.size()==1:
        out=args[0]
        ck(Writer.save_visible_pose(self,view.actor,out.path_join("figure.glb")).ok,"native neutral mesh export")
    var env:Environment=(view.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    # Reproduce a genuine visitor interaction, not an invented camera state.
    for i in 12:key(KEY_MINUS)
    ck(is_equal_approx(view.distance,7.0),"keyboard reached public maximum zoom-out")
    for i in 12:key(KEY_D)
    ck(absf(wrapf(view.yaw-(.45+PI),-PI,PI))<.001,"keyboard reached rear orbit")
    ck(hits(view,deck,points)==0,"rear zoom-out retains a clear view of the actual figure")
    if not out.is_empty():
        ck(export_rig(view,deck,out.path_join("rear.glb"))==OK,"native rear camera, lamps, studio mesh export")
    var failures_by_angle:=0
    for distance:float in [2.0,4.0,7.0]:
        for elevation:float in [-.05,.24,.60]:
            for step in 24:
                view.distance=distance;view.elevation=elevation;view.yaw=TAU*step/24.0
                view._place_camera()
                if hits(view,deck,points)>0:failures_by_angle+=1
    ck(failures_by_angle==0,"all 216 tested full-body orbit states leave actor unobstructed")
    # Check camera framing through face mode and restore the exact body view.
    view._exhibit_recenter()
    ck(view.camera.global_transform.is_equal_approx(base_cam),"R restores original body camera")
    ck(deck.global_transform.basis.is_equal_approx(base_basis),"R restores studio orientation")
    key(KEY_F)
    ck(view.portrait_view,"real keyboard selects face mode")
    var clear_face:=true
    for step in 24:
        view.yaw=TAU*step/24.0;view.distance=.95;view._place_camera()
        # Behind the face is allowed; only check the backdrop, not self-occlusion.
        clear_face=clear_face and hits(view,deck,[points[0]])==0
    ck(clear_face,"24 face orbit poses avoid studio wall")
    key(KEY_F)
    ck(view.camera.global_transform.is_equal_approx(base_cam),"return restores full-body camera without jumping")
    ck(deck.global_transform.basis.is_equal_approx(base_basis),"return restores full-body sweep direction")
    ck(deck.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"moving studio never casts a rotating wall shadow")
    if not out.is_empty():
        ck(export_rig(view,deck,out.path_join("front.glb"))==OK,"native front camera, lamps, studio mesh export")
        var f:=FileAccess.open(out.path_join("orbit.json"),FileAccess.WRITE)
        var c:=env.ambient_light_color;var b:=env.background_color
        f.store_string(JSON.stringify({"ambient":[c.r,c.g,c.b],"ambient_energy":env.ambient_light_energy,"background":[b.r,b.g,b.b],"sweep_casts":deck.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"rays":samples,"blocked":blocked,"blocked_states":failures_by_angle},"  "))
        f.close()
    print("PORTRAIT_ORBIT_RAYS samples=",samples," blocked=",blocked," states=",failures_by_angle)
    finish(view,original_motion)
func finish(view:Node3D,previous:bool)->void:
    view.free()
    GameState.ui_reduced_motion=previous
    print("[PORTRAIT-ORBIT] checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(int(failed>0))

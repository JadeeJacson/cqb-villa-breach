extends Node
## The actual shipped neutral viewer and its two skinned face surfaces.
const Lab:=preload("res://scenes/labs/character_v2_lab.tscn")
const Study:=preload("res://scripts/characters/v2/portrait_smile_study.gd")
var checks:=0
var failed:=0
func ck(pass_:bool,title:String)->void:
    checks+=1
    if not pass_:failed+=1;print("SMILE_FAIL ",title)
func _ready()->void:run.call_deferred()
func input_key(k:Key,echo:=false)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true;e.echo=echo
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false;up.echo=false;get_viewport().push_input(up)
func poses(sk:Skeleton3D)->Array[Transform3D]:
    var result:Array[Transform3D]=[]
    for i in sk.get_bone_count():result.append(sk.get_bone_pose(i))
    return result
func write_head(head:MeshInstance3D,dest:String)->bool:
    # Export the real active face geometry in its bind coordinates. Deliberately
    # do not claim this static review GLB is a character animation or body rig.
    var tmp:=Node3D.new();var piece:=MeshInstance3D.new();add_child(tmp);tmp.add_child(piece)
    tmp.name="OriginalPortrait";piece.name="SkinnedHeadInBindSpace"
    piece.mesh=head.mesh
    for i in head.get_surface_override_material_count():piece.set_surface_override_material(i,head.get_surface_override_material(i))
    for i in head.get_blend_shape_count():piece.set_blend_shape_value(i,head.get_blend_shape_value(i))
    var doc:=GLTFDocument.new();var st:=GLTFState.new();var e:=doc.append_from_scene(tmp,st)
    if e==OK:e=doc.write_to_filesystem(st,dest)
    tmp.free();return e==OK
func run()->void:
    var lab=Lab.instantiate();add_child(lab);await get_tree().process_frame;lab.set_process(false)
    var a=lab.actor;var sk:Skeleton3D=a.skeleton;var pl:AnimationPlayer=a.animation_player
    ck(a.load_failure.is_empty() and sk.get_bone_count()==164,"actual fully loaded character")
    var btn:=lab.find_child("SmileOnce",true,false) as Button
    var head:MeshInstance3D=lab._blink_head;var src:=head.mesh as ArrayMesh
    ck(btn!=null and not btn.visible and btn.disabled,"new control initially hidden and disabled")
    ck(src.get_blend_shape_count()==1 and lab._smile.expressive==null,"no extra mesh at startup")
    ck(not Study.new().attach(head,"different artist"),"fingerprint mismatch rejected without work")
    input_key(KEY_M);await get_tree().process_frame
    ck(head.mesh==src and lab._smile.time<0,"full figure M is a no-op")
    input_key(KEY_N);input_key(KEY_SPACE);await get_tree().process_frame
    var bones:=poses(sk);var clip:String=a.current_clip;var playtime:=pl.current_animation_position;var skin:=head.skin
    ck(lab.paused and not pl.is_playing() and clip=="neutral/rest_breath","paused unarmed study fixture")
    input_key(KEY_F);await get_tree().process_frame
    ck(not btn.disabled and btn.is_visible_in_tree() and btn.focus_mode==Control.FOCUS_ALL,"actual portrait opens an accessible button")
    input_key(KEY_M,true)
    ck(lab._smile.time<0,"keyboard auto-repeat cannot start expression")
    var twin=Lab.instantiate();add_child(twin);twin.set_process(false)
    var other:MeshInstance3D=twin._blink_head
    ck(other.mesh==src,"another real instance begins with shared ordinary mesh")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:ck(write_head(head,args[0].path_join("neutral.glb")),"actual source head export")
    input_key(KEY_M);await get_tree().process_frame
    var copy:=head.mesh as ArrayMesh
    ck(copy!=src and head.get_blend_shape_count()==2 and head.find_blend_shape_by_name("PortraitSmile")==1,"fresh native expression on real head only")
    if copy==src:lab.free();twin.free();finish();return
    ck(src.get_blend_shape_count()==1 and other.mesh==src and other.get_blend_shape_count()==1,"no writes to rest or second actor")
    ck(head.skin==skin and head.get_node(head.skeleton)==sk,"all original skin binds and skeleton remain attached")
    var unmodified:=true;var blink_ok:=true;var norm_ok:=true;var outside:=0;var moved:=[0,0]
    var skin_by_q:={};var seam:=0;var split:=0;var top_motion:=0.0;var smallest:=0.0
    for i in 2:
        var base:=src.surface_get_arrays(i);var after:=copy.surface_get_arrays(i)
        unmodified=unmodified and copy.surface_get_name(i)==src.surface_get_name(i) and copy.surface_get_material(i)==src.surface_get_material(i)
        for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
            unmodified=unmodified and base[attr]==after[attr]
        var b0:Array=src.surface_get_blend_shape_arrays(i)[0]
        var b1:Array=copy.surface_get_blend_shape_arrays(i)[0];var target:Array=copy.surface_get_blend_shape_arrays(i)[1]
        var v:PackedVector3Array=base[Mesh.ARRAY_VERTEX];var pos:PackedVector3Array=target[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=target[Mesh.ARRAY_NORMAL];var t:PackedFloat32Array=target[Mesh.ARRAY_TANGENT]
        for j in v.size():
            blink_ok=blink_ok and (b0[0][j] as Vector3).distance_to(b1[0][j])<.000001 and (b0[1][j] as Vector3).dot(b1[1][j])>.9999
            var old_t:=Vector3(b0[2][4*j],b0[2][4*j+1],b0[2][4*j+2])
            var new_t:=Vector3(b1[2][4*j],b1[2][4*j+1],b1[2][4*j+2])
            blink_ok=blink_ok and old_t.dot(new_t)>.99999 and b0[2][4*j+3]==b1[2][4*j+3]
            unmodified=unmodified and (base[Mesh.ARRAY_NORMAL][j] as Vector3).dot(after[Mesh.ARRAY_NORMAL][j])>.9999
            var d:=pos[j]-v[j]
            if d.length()>.00002:
                moved[i]+=1
                if absf(v[j].x)>.0761 or v[j].z>-.089 or v[j].y>1.66 or v[j].y<1.565:outside+=1
                top_motion=maxf(top_motion,d.length());smallest=minf(smallest,d.y)
            var tangent:=Vector3(t[4*j],t[4*j+1],t[4*j+2])
            norm_ok=norm_ok and normals[j].is_finite() and tangent.is_finite() and absf(normals[j].dot(tangent))<.004 and absf(normals[j].length()-1.0)<.002
            var q:=Vector3i(roundi(v[j].x*1000000),roundi(v[j].y*1000000),roundi(v[j].z*1000000))
            if i==0:skin_by_q[q]=d
            elif skin_by_q.has(q):
                seam+=1
                if d.distance_to(skin_by_q[q])>.00001:split+=1
    print("SMILE_GEOMETRY moved=",moved," seam=",seam," split=",split," peak_m=",top_motion," build_usec=",lab._smile.last_build_usec)
    ck(unmodified,"same base positions/indices/binds/UV/materials and normals within re-encoding tolerance")
    ck(blink_ok,"existing native eyelid positions, normals and tangent frame preserved")
    ck(norm_ok,"deformed tangents and normals finite, orthogonal and normalized")
    ck(moved[0]>400 and moved[1]>250 and outside==0 and smallest>=-.00002 and top_motion>.007 and top_motion<.011,"localized upward mouth and cheek motion on both material surfaces")
    ck(seam>=20 and split==0,"skin/lip shared vertices remain joined throughout the expression")
    lab._process(Study.RISE/2.0)
    ck(absf(head.get_blend_shape_value(1)-.5)<.01,"half raised at midpoint of onset")
    var t0:float=lab._smile.time;btn.pressed.emit()
    ck(lab._smile.time==t0,"a second click does not restart the moving face")
    lab._process(Study.RISE/2.0+.05)
    ck(is_equal_approx(head.get_blend_shape_value(1),1.),"soft plateau at full expression")
    if args.size()==1:ck(write_head(head,args[0].path_join("smile.glb")),"actual expressive head export")
    input_key(KEY_V);lab._process(.11)
    ck(is_equal_approx(head.get_blend_shape_value(0),1.) and is_equal_approx(head.get_blend_shape_value(1),1.),"blink and smile have separately addressable channels")
    var same_pose:=true;var now:=poses(sk)
    for i in bones.size():same_pose=same_pose and bones[i].is_equal_approx(now[i])
    ck(same_pose and a.current_clip==clip and is_equal_approx(pl.current_animation_position,playtime),"paused clip time and every bone pose unchanged")
    input_key(KEY_F);await get_tree().process_frame
    ck(head.mesh==src and not btn.visible and btn.disabled and is_zero_approx(head.get_blend_shape_value(0)),"leaving portrait restores exact source instance and opens eyes")
    input_key(KEY_F);btn.pressed.emit();lab._process(Study.RISE+Study.HOLD+Study.FALL*.5)
    ck(head.mesh==copy and absf(head.get_blend_shape_value(1)-.5)<.01,"cached mesh reused; easing back to neutral")
    lab._process(2.0)
    ck(head.mesh==src and lab._smile.time<0 and other.mesh==src,"long frame settles with no residual expression, second actor remains unchanged")
    # A blink starting just before a smile ends must survive the mesh swap.
    btn.grab_focus();input_key(KEY_ENTER);await get_tree().process_frame
    ck(head.mesh==copy,"focused button activates with a real Enter key")
    lab._process(Study.RISE+Study.HOLD+Study.FALL-.055);input_key(KEY_V);lab._process(.065)
    ck(head.mesh==src and head.get_blend_shape_value(0)>.75,"a partial blink survives expression completion on the original head")
    lab._process(.5)
    ck(is_zero_approx(head.get_blend_shape_value(0)),"overlapping blink settles normally")
    lab.free();twin.free();finish()
func finish()->void:
    print("[PORTRAIT-SMILE] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))

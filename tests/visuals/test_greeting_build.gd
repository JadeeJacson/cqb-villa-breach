extends SceneTree
## Exercise the unarmed character's actual imported skeleton and native animation libraries.
const Idle:=preload("res://scripts/characters/v2/neutral_idle_study.gd")
const Wave:=preload("res://scripts/characters/v2/greeting_study.gd")
const HEAD:="res://assets/characters/v2/parts/00_Skin_HeadNeck.gltf"
var errors:=0
var checks:=0
func ck(ok:bool,msg:String):
    checks+=1
    if not ok:errors+=1;print("GREETING_FAIL ",msg)
func _initialize(): run.call_deferred()
func run():
    var doc:=GLTFDocument.new();var state:=GLTFState.new()
    if doc.append_from_file(HEAD,state)!=OK:quit(1);return
    var fig:=doc.generate_scene(state);root.add_child(fig)
    var sk:=fig.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
    var player:=AnimationPlayer.new();fig.add_child(player)
    ck(sk.get_bone_count()==164 and Idle.install(sk,player),"original neutral skeleton and rest install")
    var us:=[]
    for i in 13:
        var start:=Time.get_ticks_usec()
        var ok:=Wave.install(sk,player)
        us.append(Time.get_ticks_usec()-start)
        if not ok:ck(false,"install failed");fig.free();quit(1);return
        if i<12:player.get_animation_library(Idle.LIBRARY).remove_animation(&"hello_once")
    us.sort();print("GREETING_BUILD_MEDIAN_US ",us[6])
    var clip:=player.get_animation(Wave.CLIP)
    ck(clip.get_track_count()==492 and clip.length==Wave.LENGTH and clip.loop_mode==Animation.LOOP_NONE,"native duration and track layout")
    ck(not Wave.install(sk,player),"duplicate install rejected")
    var stream:=StreamPeerBuffer.new()
    var moving:=0;var total:=0;var finite:=true;var looped:=true
    for t in clip.get_track_count():
        var num:=clip.track_get_key_count(t)
        total+=num
        if num==65:moving+=1
        stream.put_utf8_string(str(clip.track_get_path(t)));stream.put_32(clip.track_get_type(t))
        for k in num:
            var val:Variant=clip.track_get_key_value(t,k)
            stream.put_double(clip.track_get_key_time(t,k))
            var bytes:=var_to_bytes(val)
            stream.put_32(bytes.size());stream.put_data(bytes)
            finite=finite and val.is_finite()
        if clip.track_get_type(t)==Animation.TYPE_ROTATION_3D:
            looped=looped and clip.rotation_track_interpolate(t,0).is_equal_approx(clip.rotation_track_interpolate(t,clip.length))
    ck(moving==20 and total==2244,"20 moving tracks plus original constant keys")
    ck(finite and looped,"finite keys starting and ending at rest")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var f:=FileAccess.open(args[0],FileAccess.WRITE);f.store_buffer(stream.data_array);f.close()
    for t:float in [.0,1.3,3.2]:
        player.play(Wave.CLIP,0);player.seek(t,true);player.advance(0);sk.force_update_all_bone_transforms()
        var wrist:=sk.get_bone_global_pose(sk.find_bone("wrist.R")).origin
        var shoulder:=sk.get_bone_global_pose(sk.find_bone("upperarm01.R")).origin
        ck(wrist.y>shoulder.y+.075 if t==1.3 else wrist.y<shoulder.y,"real wrist at "+str(t))
    print("GREETING_BUILD checks=",checks," errors=",errors," keys=",total)
    fig.free();quit(int(errors>0))

extends Node
const Hub:=preload("res://scripts/lab/lab_hub.gd")
const Menu:=preload("res://scripts/ui/main_menu.gd")
const Routes:=preload("res://scripts/flow/menu_routes.gd")
const Registry:=preload("res://scripts/lab/lab_registry.gd")
const Launcher:=preload("res://scripts/lab/lab_launcher.gd")
const Ui:=preload("res://scripts/ui/ui_kit.gd")
const Gallery:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Writer:=preload("res://tests/visuals/neutral_rest_review_export.gd")
const REST:="neutral/rest_breath"
const HELLO:="neutral/hello_once"

class TestHub extends Hub:
    var child_pid:=-1
    var launched:Dictionary
    func _spawn_entry(entry:Dictionary)->int:
        launched=entry.duplicate(true)
        var child:=entry.duplicate(true)
        # The chosen production scene and actual process launcher are unchanged;
        # only replace the physical display with a short headless child for CI.
        child["engine_args"]=["--headless","--audio-driver","Dummy","--quit-after","8"]
        child_pid=Launcher.spawn(child)
        return child_pid

var checks:=0
var failed:=0
var menu_opens:=0
var close_count:=0
func ck(value:bool,label:String)->void:
    checks+=1
    if not value:failed+=1;print("EXHIBIT_FAIL ",label)
func _ready()->void:run.call_deferred()
func key(k:Key,shift:=false)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true;e.shift_pressed=shift
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false;get_viewport().push_input(up)
    await get_tree().process_frame
func frame_wait()->void:
    for step in 4:await get_tree().process_frame
func capture(ui:CanvasLayer,cam:Camera3D,sk:Skeleton3D)->Dictionary:
    var controls:={}
    for node:Control in ui.find_children("*","Control",true,false):
        if not node.is_visible_in_tree() or not (node is Button or node is PanelContainer or node is Label):continue
        var r:=node.get_global_rect()
        var data:={"rect":[r.position.x,r.position.y,r.size.x,r.size.y],"type":node.get_class()}
        if node is Button or node is Label:
            data["text"]=node.text
            data["font_px"]=node.get_theme_font_size("font_size")
        controls[String(node.name)]=data
    var x:Transform3D=cam.global_transform
    var hips:=cam.unproject_position(sk.to_global(sk.get_bone_global_pose(sk.find_bone("pelvis")).origin))
    var eye:=cam.unproject_position(sk.to_global(sk.get_bone_global_pose(sk.find_bone("eye.L")).origin))
    return {"controls":controls,"camera":{"position":[x.origin.x,x.origin.y,x.origin.z],"basis":[[x.basis.x.x,x.basis.x.y,x.basis.x.z],[x.basis.y.x,x.basis.y.y,x.basis.y.z],[x.basis.z.x,x.basis.z.y,x.basis.z.z]],"fov":cam.fov,"eyes_screen":[eye.x,eye.y],"pelvis_screen":[hips.x,hips.y]}}
func snap_ui(ui:CanvasLayer)->bool:
    var occupied:Array[Rect2]=[]
    var canvas:=get_viewport().get_visible_rect()
    for btn:Button in ui.find_children("*","Button",true,false):
        if not btn.is_visible_in_tree():continue
        var r:=btn.get_global_rect();var measured:=btn.get_theme_font("font").get_string_size(btn.text,HORIZONTAL_ALIGNMENT_LEFT,-1,btn.get_theme_font_size("font_size")).x
        if not canvas.encloses(r) or r.size.y<40 or measured>r.size.x-10:return false
        for b in occupied:
            if b.intersects(r):return false
        occupied.append(r)
    return true
func run()->void:
    var state:Dictionary=GameState.career.duplicate(true)
    var previous_motion:bool=GameState.ui_reduced_motion
    GameState.ui_reduced_motion=false
    var menu:=Menu.new();add_child(menu);await frame_wait()
    var link=menu.find_child("实验室入口",true,false).get_child(0)
    menu.labs_requested.connect(func()->void:menu_opens+=1)
    var start:=get_viewport().gui_get_focus_owner()
    if start:start.release_focus()
    await key(KEY_TAB);ck(menu._graphics_entry.has_focus(),"original main-menu first Tab retained")
    await key(KEY_TAB);ck(menu._mute_entry.has_focus(),"audio switch remains the second stop")
    await key(KEY_TAB);ck(link.has_focus(),"third Tab reaches actual content hub link")
    await key(KEY_ENTER);ck(menu_opens==1 and Routes.LINKS[&"labs_requested"][0]=="res://scenes/labs/lab_hub.tscn","real activation emits the configured hub route")
    menu.free()
    var hub:=TestHub.new();add_child(hub);await frame_wait()
    ck(hub._tabs.featured.has_focus(),"content hub starts with usable focus")
    for t in 8:
        if hub._tabs.character.has_focus():break
        await key(KEY_TAB)
    ck(hub._tabs.character.has_focus(),"real Tab reaches character category")
    await key(KEY_ENTER);await frame_wait()
    var matches:=Registry.browse("character","人物小像")
    ck(hub._category=="character" and matches.size()==1 and Registry.browse("featured","人物小像").size()==1,"current category and non-archive search find the new exhibition")
    var entry:Dictionary=matches[0];ck(Launcher.unavailable_reason(entry).is_empty() and not entry.get("source_only",false) and not entry.has("environment"),"ordinary desktop content entry; no special flags")
    ck(Registry.browse("archive","neutral_portrait_exhibit").is_empty() and Registry.browse("archive","character_v2_lab").size()==1,"historic technical viewer still exists separately")
    hub._search.text="人物小像";hub._search.text_changed.emit(hub._search.text);await frame_wait()
    var card=hub._list.get_node("neutral_portrait_exhibit").find_children("*","Button",true,false)[0]
    hub._search.grab_focus();await key(KEY_TAB)
    ck(card.has_focus() and not card.disabled and hub._scroll.follow_focus,"search then Tab focuses the actual visible launch card")
    await key(KEY_ENTER)
    ck(hub.child_pid>0 and hub.launched.get("scene")==Gallery.resource_path and hub._status.text.contains("已打开"),"actual launch callback started exactly the selected child scene")
    if hub.child_pid>0:
        var deadline:=Time.get_ticks_msec()+25000
        while OS.is_process_running(hub.child_pid) and Time.get_ticks_msec()<deadline:await get_tree().process_frame
        ck(not OS.is_process_running(hub.child_pid) and OS.get_process_exit_code(hub.child_pid)==0 and hub.is_inside_tree(),"real short headless gallery exited cleanly, parent content hub survived")
    hub.free()
    var gallery=Gallery.instantiate();add_child(gallery);await frame_wait()
    var ui=gallery._exhibit_ui;var actor=gallery.actor;var pl:AnimationPlayer=actor.animation_player
    ck(gallery.portrait_exhibit and actor.current_clip==REST and pl.current_animation==REST and ui.rest.has_focus(),"gallery starts in neutral breathing with first button focused")
    ck(not actor.weapon_meshes.any(func(n):return n.visible) and not actor.cuff_meshes.any(func(n):return n.visible) and not gallery.overlay.visible,"only neutral clothed figure is on display")
    var layout:={};layout["figure"]=capture(ui,gallery.camera,actor.skeleton)
    ck(snap_ui(ui) and not ui.blink.is_visible_in_tree() and not ui.smile.is_visible_in_tree(),"full figure panel fits canvas; face-only controls hidden")
    var initial:Transform3D=gallery.camera.global_transform
    await key(KEY_A);ck(not initial.is_equal_approx(gallery.camera.global_transform),"keyboard orbit works without mouse")
    var dist:float=gallery.distance;await key(KEY_EQUAL);ck(gallery.distance<dist,"keyboard zoom works")
    await key(KEY_R);ck(initial.is_equal_approx(gallery.camera.global_transform),"recenter restores original active composition")
    for code in [KEY_1,KEY_2,KEY_7,KEY_B]:await key(code)
    gallery._select("look_scan")
    ck(actor.current_clip==REST and not gallery.overlay.visible,"historic debug bindings cannot switch gallery into unrelated clips")
    await key(KEY_F);await frame_wait()
    ck(gallery.portrait_view and ui.frame.text.contains("全身") and ui.smile.is_visible_in_tree() and ui.blink.is_visible_in_tree() and snap_ui(ui),"Chinese face options are visible and fit")
    layout["portrait"]=capture(ui,gallery.camera,actor.skeleton)
    await key(KEY_M);gallery._process(.43)
    ck(gallery._blink_head.get_blend_shape_value(1)>.9,"actual gallery control animates the native smile")
    await key(KEY_V);gallery._process(.10)
    ck(gallery._blink_head.get_blend_shape_value(0)>.9,"native blink stays independent")
    await key(KEY_P);ck(gallery.paused and not pl.is_playing() and ui.status.text.contains("已暂停") and ui.freeze.text.contains("继续"),"pause and Chinese status agree with actual player")
    await key(KEY_P);ck(not gallery.paused and pl.is_playing(),"resume preserved animation")
    await key(KEY_H);await frame_wait()
    ck(not gallery.portrait_view and actor.current_clip==HELLO and gallery._blink_head.mesh==gallery._smile.original,"wave reveals full figure and clears temporary face morph")
    # A seek changes the clip clock but does not finish an in-flight blend:
    # advance the visitor's real transition before taking the pose evidence.
    pl.advance(.35);pl.seek(1.16,true);pl.advance(0);actor.skeleton.force_update_all_bone_transforms()
    var sk:Skeleton3D=actor.skeleton
    var wrist:=sk.get_bone_global_pose(sk.find_bone("wrist.R")).origin
    var shoulder:=sk.get_bone_global_pose(sk.find_bone("upperarm01.R")).origin
    ck(wrist.y>shoulder.y+.075,"the exhibit pose really has an open raised hand, not a partially blended stance")
    layout["greeting"]=capture(ui,gallery.camera,actor.skeleton)
    var head_screen:float=layout["greeting"]["camera"]["eyes_screen"][0]
    var sidebar:Array=layout["greeting"]["controls"]["Guide"]["rect"]
    ck(head_screen>float(sidebar[0])+float(sidebar[2])+35 and head_screen<get_viewport().get_visible_rect().size.x-30,"actual projected face remains clear of guide panel")
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        var proof:=Writer.save_visible_pose(self,actor,args[0].path_join("gallery-wave.glb"))
        ck(proof.get("ok",false) and proof.get("count",0)==9,"genuine visible gallery pose with native skinned geometry")
        var f:=FileAccess.open(args[0].path_join("ui.json"),FileAccess.WRITE)
        ck(f!=null,"layout proof writable");if f:f.store_string(JSON.stringify(layout,"  "));f.close()
    pl.seek(pl.current_animation_length-.025,true);pl.advance(.05);await get_tree().process_frame
    ck(actor.current_clip==REST and ui.status.text.contains("自然站姿"),"one-shot ends at neutral and UI agrees")
    var seen:={};ui.rest.grab_focus()
    for i in 12:
        var focused:=get_viewport().gui_get_focus_owner()
        if focused:seen[focused.name]=true
        await key(KEY_TAB)
    ck(seen.has("GalleryClose") and seen.has("GalleryRecenter") and not seen.has("GallerySmile"),"Tab reaches lens controls and exit while skipping hidden features")
    gallery.exhibit_close_requested.connect(func()->void:close_count+=1)
    await key(KEY_ESCAPE);ui.leave.grab_focus();await key(KEY_ENTER)
    ck(close_count==2 and gallery.is_inside_tree(),"Escape and focused Close both request exit of this gallery only")
    ck(GameState.career==state,"no career or mission progression written")
    gallery.free()
    GameState.ui_reduced_motion=true
    var still=Gallery.instantiate();add_child(still);await frame_wait()
    ck(still.paused and not still.actor.animation_player.is_playing() and still.actor.current_clip==REST and still._exhibit_ui.status.text.contains("已暂停"),"reduced-motion preference opens on a genuinely still neutral pose")
    await key(KEY_H)
    ck(not still.paused and still.actor.animation_player.is_playing() and still.actor.current_clip==HELLO,"explicit greeting still works after reduced-motion startup")
    var sp:AnimationPlayer=still.actor.animation_player
    sp.seek(sp.current_animation_length-.02,true);sp.advance(.05);await get_tree().process_frame
    ck(still.paused and not sp.is_playing() and still.actor.current_clip==REST,"one requested wave returns to held neutral when the visitor started paused")
    GameState.ui_reduced_motion=previous_motion;still.free()
    print("[PORTRAIT-EXHIBIT] checks=%d failed=%d"%[checks,failed]);get_tree().quit(int(failed>0))

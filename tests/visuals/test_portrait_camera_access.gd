extends Node3D
const Exhibit:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Writer:=preload("res://tests/visuals/neutral_rest_review_export.gd")
const IDs:=["OrbitLeft","OrbitRight","OrbitUp","OrbitDown","OrbitNear","OrbitFar"]
const KEYS:=[KEY_A,KEY_D,KEY_W,KEY_S,KEY_EQUAL,KEY_MINUS]
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("PORTRAIT_CAMERA_ACCESS_FAIL ",label)
func _ready()->void:run.call_deferred()
func key(k:Key)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true
    get_viewport().push_input(e)
    var up:=e.duplicate() as InputEventKey;up.pressed=false;get_viewport().push_input(up)
func pose(sk:Skeleton3D)->Array[Transform3D]:
    sk.force_update_all_bone_transforms()
    var result:Array[Transform3D]=[]
    for i in sk.get_bone_count():result.append(sk.get_bone_global_pose(i))
    return result
func same(a:Array[Transform3D],b:Array[Transform3D])->bool:
    for i in a.size():
        if not a[i].is_equal_approx(b[i]):return false
    return true
func rect_data(c:Control)->Array:
    var r:=c.get_global_rect()
    return [r.position.x,r.position.y,r.size.x,r.size.y]
func export_rig(view:Node3D,path:String)->Error:
    var group:=Node3D.new();group.name="NativePortraitCameraAccess";add_child(group)
    for actual in view.get_children():
        if actual is MeshInstance3D and actual.visible and actual.mesh is ArrayMesh and actual.material_override!=null:
            var deck:=MeshInstance3D.new();deck.name="PortraitBackdrop";deck.mesh=actual.mesh;deck.material_override=actual.material_override
            group.add_child(deck);deck.global_transform=actual.global_transform;break
    var i:=0
    for light:Light3D in view.find_children("*","Light3D",true,false):
        var copy:=light.duplicate(0) as Light3D;copy.name=["PortraitKey","PortraitFill","PortraitRim"][i]
        i+=1;group.add_child(copy);copy.global_transform=light.global_transform
    var camera:=view.camera.duplicate(0) as Camera3D
    camera.name="PortraitLens";camera.current=false;group.add_child(camera);camera.global_transform=view.camera.global_transform
    var document:=GLTFDocument.new();var state:=GLTFState.new()
    var err:=document.append_from_scene(group,state)
    if err==OK:err=document.write_to_filesystem(state,path)
    group.free()
    return err
func run()->void:
    var old:=GameState.ui_reduced_motion;GameState.ui_reduced_motion=true
    var view:=Exhibit.instantiate();add_child(view)
    for i in 4:await get_tree().process_frame
    var ui:CanvasLayer=view._exhibit_ui
    var sk:Skeleton3D=view.actor.skeleton
    ck(view.paused and view.actor.current_clip=="neutral/rest_breath" and ui.rest.has_focus(),"actual neutral gallery startup and original first focus")
    var initial:Transform3D=view.camera.global_transform
    var initial_elev:float=view.elevation
    var original:=pose(sk)
    var readout:=ui.find_child("OrbitReadout",true,false) as Label
    var first_text:=readout.text if readout else ""
    var args:=OS.get_cmdline_user_args()
    if args.size()==1:
        ck(Writer.save_visible_pose(self,view.actor,args[0].path_join("figure.glb")).ok,"actual neutral pose export")
        ck(export_rig(view,args[0].path_join("front.glb"))==OK,"actual default camera rig")
    key(KEY_W)
    await get_tree().process_frame
    ck(is_equal_approx(view.elevation,initial_elev+.10),"W reaches the same elevation available to a mouse drag")
    ck(readout!=null and readout.text!=first_text,"camera readout changes immediately after a keyboard elevation")
    var keyboard_view:Transform3D=view.camera.global_transform
    key(KEY_R)
    var move:=InputEventMouseMotion.new()
    move.position=Vector2(640,360);move.global_position=move.position;move.relative=Vector2(0,25);move.button_mask=MOUSE_BUTTON_MASK_LEFT
    get_viewport().push_input(move,true)
    print("PORTRAIT_CAMERA_MOUSE_COMPARE tilt=",view.elevation," keyboard=",initial_elev+.10)
    ck(view.camera.global_transform.is_equal_approx(keyboard_view),"equal keyboard and mouse vertical view on the actual camera")
    await get_tree().process_frame
    ck(readout!=null and readout.text!=first_text,"drag changes the same camera status")
    key(KEY_R)
    for i in 4:key(KEY_W)
    ck(absf(view.elevation-.60)<.001,"repeated W respects previous mouse elevation limit")
    if args.size()==1:ck(export_rig(view,args[0].path_join("rear.glb"))==OK,"actual keyboard-raised camera rig")
    for i in 12:key(KEY_S)
    ck(absf(view.elevation+.05)<.001,"S reaches the original lower bound")
    key(KEY_R)
    ck(view.camera.global_transform.is_equal_approx(initial),"original R resets actual camera")
    var panel:=ui.find_child("OrbitControls",true,false) as PanelContainer
    ck(panel!=null and get_viewport().get_visible_rect().encloses(panel.get_global_rect()),"dedicated camera action panel fits actual viewport")
    var status:=ui.find_child("OrbitReadout",true,false) as Label
    var rows:Dictionary={}
    var seen:Dictionary={}
    ui.rest.grab_focus()
    for step in 24:
        var focus:=get_viewport().gui_get_focus_owner()
        if focus:seen[String(focus.name)]=true
        key(KEY_TAB)
    ck(IDs.all(func(id):return seen.has(id)),"all six camera actions actually reachable via Tab")
    for i in IDs.size():
        var btn:=ui.find_child(IDs[i],true,false) as Button
        if btn!=null:
            rows[IDs[i]]={"text":btn.text,"font":btn.get_theme_font_size("font_size"),"rect":rect_data(btn),"accessibility":btn.accessibility_name}
        ck(btn!=null and btn.focus_mode==Control.FOCUS_ALL and not btn.accessibility_name.is_empty() and not btn.tooltip_text.is_empty(),IDs[i]+" labeled focusable control")
        if btn:
            var style:=btn.get_theme_stylebox("focus") as StyleBoxFlat
            var size:=btn.get_global_rect().size
            var width:=btn.get_theme_font("font").get_string_size(btn.text,HORIZONTAL_ALIGNMENT_LEFT,-1,btn.get_theme_font_size("font_size")).x
            ck(size.y>=40 and size.x>=96 and width<=size.x-10 and style!=null and style.border_width_top>=2 and not style.draw_center,IDs[i]+" big legible target and visible focus ring")
        else:ck(false,IDs[i]+" button geometry")
        key(KEY_R)
        key(KEYS[i])
        var via_key:Transform3D=view.camera.global_transform
        key(KEY_R)
        if btn!=null:
            btn.grab_focus();key(KEY_ENTER)
        ck(btn!=null and via_key.is_equal_approx(view.camera.global_transform) and not via_key.is_equal_approx(initial),IDs[i]+" real Enter matches keyboard shortcut")
    key(KEY_R)
    ck(status!=null and status.text==first_text,"readout restored to original camera after reset")
    key(KEY_W)
    var elevated:Transform3D=view.camera.global_transform
    key(KEY_F)
    ck(view.portrait_view,"face mode remains reachable")
    var face_elev:float=view.elevation
    key(KEY_W)
    ck(is_equal_approx(view.elevation,face_elev+.10),"keyboard elevation also available in close portrait")
    var face_status:=status.text if status else ""
    ck(status!=null and "0.62" in face_status,"readout reflects actual face camera radius")
    key(KEY_F)
    ck(not view.portrait_view and view.camera.global_transform.is_equal_approx(elevated),"return restores exact independently adjusted body orbit")
    ck(same(original,pose(sk)) and view.paused and view.actor.current_clip=="neutral/rest_breath","camera controls never change paused original neutral pose or clip")
    if args.size()==1:
        var env:Environment=(view.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
        var deck:MeshInstance3D
        for child in view.get_children():
            if child is MeshInstance3D and child.visible and child.mesh is ArrayMesh:deck=child;break
        var data:Dictionary={"panel":rect_data(panel) if panel else [],"buttons":rows,"status":first_text,"status_rect":rect_data(status) if status else [],"ambient":[env.ambient_light_color.r,env.ambient_light_color.g,env.ambient_light_color.b],"ambient_energy":env.ambient_light_energy,"background":[env.background_color.r,env.background_color.g,env.background_color.b],"sweep_casts":deck.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF}
        var file:=FileAccess.open(args[0].path_join("orbit.json"),FileAccess.WRITE)
        ck(file!=null,"actual camera control layout and lamp environment ledger")
        if file:file.store_string(JSON.stringify(data,"  "));file.close()
    view.free();GameState.ui_reduced_motion=old
    print("[PORTRAIT-CAMERA-ACCESS] checks=%d failed=%d"%[checks,failed])
    AudioManager.request_quit(int(failed>0))

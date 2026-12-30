extends Node
const Exhibit:=preload("res://scenes/labs/neutral_portrait_exhibit.tscn")
const Writer:=preload("res://tests/visuals/neutral_rest_review_export.gd")
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->void:
    checks+=1
    if not ok:failed+=1;print("STUDIO_LIGHT_FAIL ",label)
func _ready()->void:run.call_deferred()
func stop()->void:print("[PORTRAIT-LIGHT] checks=%d failed=%d"%[checks,failed]);AudioManager.request_quit(int(failed>0))
func vec(p:Vector3)->Array:return [p.x,p.y,p.z]
func rgb(c:Color)->Array:return [c.r,c.g,c.b]
func lamps(view:Node3D)->Dictionary:
    var env:Environment=(view.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    var k:=view.find_children("*","DirectionalLight3D",true,false)[0] as DirectionalLight3D
    var omni:=view.find_children("*","OmniLight3D",true,false)
    var rows:Array[Dictionary]=[]
    for item:Light3D in [k,omni[0],omni[1]]:
        rows.append({"origin":vec(item.global_position),"forward":vec(-item.global_basis.z),"color":rgb(item.light_color),"energy":item.light_energy,"shadows":item.shadow_enabled,"range":(item as OmniLight3D).omni_range if item is OmniLight3D else k.directional_shadow_max_distance})
    return {"lights":rows,"ambient":rgb(env.ambient_light_color),"ambient_energy":env.ambient_light_energy,"background":rgb(env.background_color),"exposure":env.tonemap_exposure}
func write_json(path:String,data:Dictionary)->bool:
    var f:=FileAccess.open(path,FileAccess.WRITE)
    if f==null:return false
    f.store_string(JSON.stringify(data,"  "));f.close();return true
func rig_glb(view:Node3D,path:String)->bool:
    var group:=Node3D.new();group.name="ActualExhibitionStudio";add_child(group)
    for actual in view.get_children():
        if actual is MeshInstance3D and actual.visible and actual.mesh is ArrayMesh and actual.material_override!=null:
            var deck:=MeshInstance3D.new();deck.name="PortraitBackdrop";deck.mesh=actual.mesh;deck.material_override=actual.material_override
            group.add_child(deck);deck.global_transform=actual.global_transform
            break
    var index:=0
    for item:Light3D in view.find_children("*","Light3D",true,false):
        var obj:=item.duplicate(0) as Light3D;obj.name=["PortraitKey","PortraitFill","PortraitRim"][index]
        group.add_child(obj);obj.global_transform=item.global_transform;index+=1
    var source:Camera3D=view.camera;var cam:=source.duplicate(0) as Camera3D
    cam.name="PortraitLens";cam.current=false;group.add_child(cam);cam.global_transform=source.global_transform
    var g:=GLTFDocument.new();var state:=GLTFState.new();var code:=g.append_from_scene(group,state)
    if code==OK:code=g.write_to_filesystem(state,path)
    group.free();return code==OK
func key(k:Key,echo:=false)->void:
    var e:=InputEventKey.new();e.keycode=k;e.physical_keycode=k;e.pressed=true;e.echo=echo;get_viewport().push_input(e)
    var release:=e.duplicate() as InputEventKey;release.pressed=false;release.echo=false;get_viewport().push_input(release)
func run()->void:
    var old:=GameState.ui_reduced_motion;GameState.ui_reduced_motion=true
    var view:=Exhibit.instantiate();add_child(view)
    for i in 3:await get_tree().process_frame
    ck(view.actor!=null and view.actor.skeleton.get_bone_count()==164,"real noncombat neutral gallery")
    var state:=lamps(view);var args:=OS.get_cmdline_user_args()
    ck(state.lights.size()==3 and view.paused,"original three lamps and paused reduced-motion body")
    var button:=view.find_child("GalleryLight",true,false) as Button
    ck(button!=null,"visitor can choose a different light")
    if button==null:GameState.ui_reduced_motion=old;view.free();stop();return
    var ui=view._exhibit_ui;var env:Environment=(view.find_children("*","WorldEnvironment",true,false)[0] as WorldEnvironment).environment
    var refs:=view.find_children("*","Light3D",true,false);var panel:=ui.get_node("Overlay/Studio") as PanelContainer
    ck(refs.size()==3 and button.focus_mode==Control.FOCUS_ALL and button.is_visible_in_tree(),"one reusable rig, labeled reachable control")
    ck(ui.rest.has_focus() and ui.light_caption.text.contains("1 / 3") and ui.light_caption.text.contains("原始柔光"),"original look and first focus preserved")
    var cut:=panel.get_global_rect();var vis:=view.get_viewport().get_visible_rect()
    ck(vis.encloses(cut) and cut.position.x>vis.size.x*.70 and not cut.intersects(ui.get_node("Overlay/Guide").get_global_rect()) and not cut.intersects(ui.get_node("Overlay/Navigation").get_global_rect()),"right-hand panel avoids left action guides")
    var ledger:={};var frame:Transform3D=view.camera.global_transform
    if args.size()==1:
        var proof:=Writer.save_visible_pose(self,view.actor,args[0].path_join("figure.glb"))
        ck(proof.ok and proof.count==9,"bake nine original visible noncombat exhibition character pieces once")
        ck(rig_glb(view,args[0].path_join("full-camera.glb")),"production full camera and default lamps")
    key(KEY_F);await get_tree().process_frame
    ck(view.portrait_view and view.paused,"manual head framing without moving figure")
    var face_camera:Transform3D=view.camera.global_transform;var clip_at:float=view.actor.animation_player.current_animation_position
    var initial_pose:Array[Transform3D]=[]
    for i in 164:initial_pose.append(view.actor.skeleton.get_bone_global_pose(i))
    var samples:Array[Dictionary]=[]
    for id in 3:
        var current:=lamps(view);samples.append(current)
        ck(view._exhibit_lamps.current==id and ui.light_caption.text.contains(view._exhibit_lamps.LABELS[id]),"mode and visible label agree")
        ck(ui.lighting.accessibility_name.contains(view._exhibit_lamps.LABELS[(id+1)%3]) and not ui.lighting.tooltip_text.is_empty(),"current and next mode named, not color-only")
        ck(view.camera.global_transform.is_equal_approx(face_camera) and view.paused and is_equal_approx(view.actor.animation_player.current_animation_position,clip_at),"same real lens, pose and paused timeline")
        ck(view.find_children("*","Light3D",true,false)==refs and state.exposure==current.exposure and state.background==current.background,"same three objects, exposure and backdrop")
        ck(current.lights[0].shadows and not current.lights[1].shadows and not current.lights[2].shadows,"only the preexisting directional shadow stays enabled")
        var unchanged:=true
        for i in 164:unchanged=unchanged and view.actor.skeleton.get_bone_global_pose(i).is_equal_approx(initial_pose[i])
        ck(unchanged,"no change to any of the 164 joint matrices")
        if args.size()==1:ck(rig_glb(view,args[0].path_join(["original","window","side"][id]+".glb")),"actual camera plus native punctual lights")
        if id==0:
            button.grab_focus();await get_tree().process_frame;key(KEY_ENTER);await get_tree().process_frame
            ck(button.has_focus(),"actual focused Enter button can select")
        else:
            key(KEY_L,true);ck(view._exhibit_lamps.current==id,"held hotkey does not cycle uncontrollably")
            key(KEY_L);await get_tree().process_frame
    ck(lamps(view)==state and view._exhibit_lamps.current==0,"third selection exactly restores all original lamp values")
    ck(samples[1].ambient_energy>samples[0].ambient_energy and samples[2].ambient_energy<samples[0].ambient_energy,"window favors fill; side mode has distinct modeling")
    var d0:=Vector3(state.lights[0].forward[0],state.lights[0].forward[1],state.lights[0].forward[2])
    var d1=Vector3(samples[1].lights[0].forward[0],samples[1].lights[0].forward[1],samples[1].lights[0].forward[2])
    var d2=Vector3(samples[2].lights[0].forward[0],samples[2].lights[0].forward[1],samples[2].lights[0].forward[2])
    ck(rad_to_deg(d0.angle_to(d1))>28 and rad_to_deg(d0.angle_to(d2))>30 and d1.dot(d2)<.5,"real differently aimed studio keys")
    key(KEY_F);await get_tree().process_frame
    ck(not view.portrait_view and view.camera.global_transform.is_equal_approx(frame),"round trip to full figure remains exact")
    if args.size()==1:
        ledger={"modes":samples,"framing":"unmodified production gallery camera; true head view for each mode","size":vec(Vector3(vis.size.x,vis.size.y,0))}
        ck(write_json(args[0].path_join("studio.json"),ledger),"actual environment and lamp ledger")
    key(KEY_H);await get_tree().process_frame
    var hello_clip:String=view.actor.current_clip
    var hello_time:float=view.actor.animation_player.current_animation_position
    key(KEY_L);await get_tree().process_frame
    ck(hello_clip=="neutral/hello_once" and view.actor.current_clip==hello_clip and view.actor.animation_player.current_animation_position>=hello_time and view._exhibit_lamps.current==1,"changing light mid-wave neither cancels nor restarts the gesture")
    var source_view=(load("res://scenes/labs/character_v2_lab.tscn") as PackedScene).instantiate()
    ck(not source_view.portrait_exhibit and source_view._exhibit_lamps==null,"historical viewer has no selected exhibition lighting mode")
    source_view.free()
    GameState.ui_reduced_motion=old;view.free();stop()

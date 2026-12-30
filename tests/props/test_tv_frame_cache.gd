extends SceneTree
## A real flat and wall set, and a warm channel-switch benchmark. Engine CPU
## timings are not GPU frame times; no synthetic animation clock is benchmarked.
const Screen=preload("res://scripts/props/prop_screen.gd")
const Materials=preload("res://scripts/props/props_mat.gd")
const Tex=preload("res://scripts/props/props_tex.gd")
const Fx=preload("res://scripts/props/prop_tv_fx.gd")
var checks:=0
var failed:=0

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failed+=1
        print("TV_FRAME_CACHE_FAIL ",label)

func _initialize()->void:run.call_deferred()

func run()->void:
    var old_disk:=Tex.disk_enabled
    Tex.disk_enabled=false
    var flat:=Screen.tv_flat({"channel":"news","screen_energy":1.74,"screen_light":0.39})
    var wall:=Screen.tv_wall({"channel":"news","screen_energy":0.52,"screen_light":0.81})
    root.add_child(flat);root.add_child(wall)
    var a=Screen.tv_fx(flat);var b=Screen.tv_fx(wall)
    check(is_equal_approx(a.base_energy,0.39) and is_equal_approx(b.base_energy,0.81),"existing independent room-light controls")
    var reference:={}
    var seen:={}
    for channel in ["news","cartoon","slate","ad","static","off"]:
        a.set_channel(channel);b.set_channel(channel)
        var correct_a:=true;var correct_b:=true;var agreeing:=true;var shared:=true
        var different_materials:=true
        var lumas:=[]
        for j in a._mats.size():
            var ma:StandardMaterial3D=a._mats[j]
            var mb:StandardMaterial3D=b._mats[j]
            correct_a=correct_a and is_equal_approx(ma.emission_energy_multiplier,1.74)
            correct_b=correct_b and is_equal_approx(mb.emission_energy_multiplier,0.52)
            var truth:=Fx._avg_luma(ma)
            agreeing=agreeing and is_equal_approx(a._lum[j],truth) and is_equal_approx(b._lum[j],truth)
            different_materials=different_materials and ma!=mb
            shared=shared and ma.albedo_texture==mb.albedo_texture and ma.emission_texture==ma.albedo_texture
            lumas.append(truth)
            seen[ma.albedo_texture.get_instance_id()]=true
        reference[channel]=lumas
        check(correct_a and correct_b,channel+": separate authored screen emission survives ready and switching")
        check(different_materials and shared,channel+": distinct emission settings share actual pixel textures")
        check(agreeing,channel+": every stored sample equals a fresh independent readback")
    check(seen.size()==31,"exactly six frames for five channels and one standby, not two copies")
    check(not a.is_processing() and not b.is_processing() and is_zero_approx(a.screen_energy()),"both sets still enter dark standby")
    var original_materials:=Materials.mat_count()
    # Both sets now have all the graphics they need; don't time cold generation.
    var times:=PackedInt64Array()
    for repeat_index in 9:
        var t:=Time.get_ticks_usec()
        for i in 80:
            a.set_channel("cartoon" if i%2==0 else "news")
        times.append(Time.get_ticks_usec()-t)
    times.sort()
    check(Materials.mat_count()==original_materials,"repeated channel changes generate no more materials")
    check(a._lum==reference.news and b._lum==reference.off,"channel switches preserve independent per-TV output")
    print("TV_FRAME_CACHE_TIMING 80_warm_switches_us median=%d min=%d max=%d textures=%d"%[times[4],times[0],times[8],seen.size()])
    var default_tv:=Screen.tv_flat({"channel":"news"})
    root.add_child(default_tv);var defaultfx=Screen.tv_fx(default_tv)
    check(is_equal_approx(defaultfx.screen_mi.material_override.emission_energy_multiplier,1.15),"default factory value survives ready")
    # Verify object-local cached values and invalidation on a genuine
    # ImageTexture.update, not just a synthetic changed signal.
    var scalar_meta:=&"_villa_tv_frame_luma_v1"
    var complete:=true
    for id:int in seen:
        var t:=instance_from_id(id) as Texture2D
        complete=complete and t.has_meta(scalar_meta)
    check(complete,"all 31 shared actual textures own their ready-to-use samples")
    var fresh:=Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
    fresh.fill(Color(0.08,0.16,0.24))
    var isolated:=ImageTexture.create_from_image(fresh)
    var weak:WeakRef=weakref(isolated)
    var material:=StandardMaterial3D.new()
    material.albedo_texture=isolated
    var initial:=Fx._shared_luma(material)
    check(initial>0.10 and initial<0.20 and is_equal_approx(initial,Fx._avg_luma(material)),"first miss samples original actual texture data")
    var callbacks:=isolated.changed.get_connections().size()
    for i in 12:Fx._shared_luma(material)
    check(isolated.changed.get_connections().size()==callbacks and callbacks>=1,"hot reuse adds no new invalidation observers")
    fresh.fill(Color(0.90,0.80,0.70))
    isolated.update(fresh)
    check(not isolated.has_meta(scalar_meta),"Godot pixel replacement invalidates the cached value")
    # Dummy RenderingServer emits changed on update but does not replace its
    # backing pixels. Compare each resample to the real read, then replace
    # the material texture with a different real pixel resource as well.
    check(is_equal_approx(Fx._shared_luma(material),Fx._avg_luma(material)),"resampling uses actual renderer data after update")
    isolated.set_image(fresh)
    check(not isolated.has_meta(scalar_meta),"replacement storage also invalidates the scalar")
    check(is_equal_approx(Fx._shared_luma(material),Fx._avg_luma(material)),"after set_image sampling again agrees with renderer readback")
    var replacement:=ImageTexture.create_from_image(fresh)
    material.albedo_texture=replacement
    var next:=Fx._shared_luma(material)
    print("TV_FRAME_CACHE_UPDATE initial=%.6f next=%.6f actual=%.6f"%[initial,next,Fx._avg_luma(material)])
    check(next>0.75 and is_equal_approx(next,Fx._avg_luma(material)) and next>initial,"changing actual material texture measures the new real pixels")
    var fallback:=StandardMaterial3D.new()
    check(is_equal_approx(Fx._shared_luma(fallback),0.5),"absent texture retains neutral fallback")
    material.albedo_texture=null
    isolated=null
    material=null
    for i in 2:await process_frame
    check(weak.get_ref()==null,"scalar and invalidation connection cannot keep released texture alive")
    flat.free();wall.free();default_tv.free();Tex.disk_enabled=old_disk
    print("[TV-FRAME-CACHE] checks=%d failed=%d"%[checks,failed])
    quit(int(failed>0))

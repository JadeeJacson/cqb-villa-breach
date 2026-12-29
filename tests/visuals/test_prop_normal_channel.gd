extends SceneTree
## Normal-map contract for real environmental material presets and historical cache compatibility.
const Mats:=preload("res://scripts/props/props_mat.gd")
const Tex:=preload("res://scripts/props/props_tex.gd")
const RELIEF:=["wood","veneer","crate","fabric","leather","carpet","rug","plaster","wall","tile",
    "concrete","metal","rust","paper","soil","leaf","art","shade","checker","parquet","brick",
    "flagstone","conpanel","roof_tile","pattern_carpet","peg"]
const SIZE:=64
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func _ok(v:bool,label:String)->void:
    checks+=1
    if not v:
        failed+=1
        print("NORMAL_FAIL ",label)

func _unique(im:Image)->int:
    var seen:Dictionary={}
    for y in im.get_height():
        for x in im.get_width():
            var c:=im.get_pixel(x,y)
            seen[Vector2i(roundi(c.r*255),roundi(c.g*255))]=true
    return seen.size()

func _normal_valid(im:Image)->bool:
    for y in im.get_height():
        for x in im.get_width():
            var c:=im.get_pixel(x,y)
            var n:=Vector3(c.r*2-1,c.g*2-1,c.b*2-1)
            if absf(n.length()-1.0)>.03 or n.z<0.0 or c.a<.999:return false
    return true

func _run()->void:
    Tex.disk_enabled=false
    for kind in RELIEF:
        var m:=Mats.surface(kind,{"size":SIZE,"seed":547})
        var im:=m.normal_texture.get_image()
        _ok(m.normal_enabled and _unique(im)>2,kind+" real relief is not a flat normal map")
        _ok(_normal_valid(im),kind+" encodes unit positive-Z tangent normals")
    for kind in ["marble","ceramic"]:
        var m:=Mats.surface(kind,{"size":SIZE})
        var im:=m.normal_texture.get_image()
        _ok(_unique(im)==1 and im.get_pixel(0,0).b>.999 and _normal_valid(im),kind+" intentionally smooth finish still has a valid neutral tangent normal")
    for kind in ["globe","spines"]:
        var m:=Mats.surface(kind,{"size":SIZE,"seed":547})
        _ok(_unique(m.normal_texture.get_image())>2,kind+" retains authored red-component relief")
    # Controlled four-column ramp: the same height field in R or A must yield
    # identical normals, including the wrapped edge of the repeating texture.
    var red:=Tex._alloc(4)
    var alpha:=Tex._alloc(4)
    for y in 4:
        for x in 4:
            var i:=(y*4+x)*4
            red[i]=x*64
            alpha[i+3]=x*64
    var red_result:=Tex.normal_from_height(red,4,2.0,Tex.HEIGHT_RED)
    var alpha_result:=Tex.normal_from_height(alpha,4,2.0,Tex.HEIGHT_ALPHA)
    _ok(red_result==alpha_result,"identical height fields in different channels produce byte-identical normals")
    _ok(alpha_result[4]<127 and alpha_result[0]>127 and alpha_result[5]==127,"interior gradient and wrapped seam have correct opposite directions")
    # Cache migration: a healthy-looking legacy bundle may include the old flat
    # map. Preserve it on disk for rollback, while generating a corrected normal.
    var color:=Color(.48,.39,.29)
    var seed:=58201
    var threads:=12
    var key:="fabric|%s|%d|%d|%d|%f"%[color.to_html(),seed,threads,SIZE,.22]
    var expected:=Tex.fabric(color,seed,threads,SIZE,.22)
    var legacy:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    legacy.fill(Color(127.0/255.0,127.0/255.0,1,1))
    Tex.clear_cache()
    Tex.disk_enabled=true
    Tex._disk_dir="user://normal-channel-contract-"+str(Time.get_ticks_usec())
    DirAccess.make_dir_recursive_absolute(Tex._disk_dir)
    var old_path:=Tex._disk_dir+"/"+key.md5_text()+".normal.res"
    ResourceSaver.save(expected.albedo,Tex._path(key,"albedo"))
    ResourceSaver.save(expected.rough,Tex._path(key,"rough"))
    ResourceSaver.save(ImageTexture.create_from_image(legacy),old_path)
    var hits:=Tex.disk_hits
    var result:=Tex.fabric(color,seed,threads,SIZE,.22)
    _ok(_unique(result.normal.get_image())>2,"existing legacy-flat bundle is upgraded on first use")
    _ok(Tex.disk_hits==hits,"legacy flat normal not accepted as current")
    _ok(result.albedo.get_image().get_data()==expected.albedo.get_image().get_data() and result.rough.get_image().get_data()==expected.rough.get_image().get_data(),"migration keeps albedo and roughness bytes")
    _ok(Tex._path(key,"normal")!=old_path and FileAccess.file_exists(old_path) and FileAccess.file_exists(Tex._path(key,"normal")),"old resource remains; corrected normal has its own cache identity")
    Tex.clear_cache()
    hits=Tex.disk_hits
    var next:=Tex.fabric(color,seed,threads,SIZE,.22)
    _ok(Tex.disk_hits==hits+1 and next.normal.get_image().get_data()==result.normal.get_image().get_data(),"second read uses the corrected disk bundle")
    _ok(Tex._path("globe|unchanged","normal").ends_with(".normal.res") and Tex._path("spines|unchanged","normal").ends_with(".normal.res"),"known red-height normal families keep their original cache identity")
    print("[PROP-NORMAL-CHANNEL] checks=%d failed=%d" % [checks,failed])
    quit(mini(failed,1))

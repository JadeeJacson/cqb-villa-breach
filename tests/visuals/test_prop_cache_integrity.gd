extends SceneTree
## Disposable user:// fixture modeling interrupted writes and bad individual resources.
const Tex:=preload("res://scripts/props/props_tex.gd")
const Mat:=preload("res://scripts/props/props_mat.gd")
const TONE:=Color(.42,.36,.27)
const SIZE:=32
const SEED:=33429
const FABRIC_ROLES:=["albedo","normal","rough"]
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func _ok(v:bool,label:String)->void:
    checks+=1
    if not v:
        failed+=1
        print("CACHE_FAIL ",label)

func _fabric(seed:int)->Dictionary:
    return Tex.fabric(TONE,seed,12,SIZE,.22)

func _key(seed:int)->String:
    return "fabric|%s|%d|12|%d|%f" % [TONE.to_html(),seed,SIZE,.22]

func _valid(t:Variant,w:int)->bool:
    return t is Texture2D and t.get_width()==w and t.get_height()==w

func _same(a:Dictionary,b:Dictionary,roles:Array,w:int)->bool:
    if a.size()!=roles.size() or b.size()!=roles.size():return false
    for r in roles:
        if not _valid(a.get(r),w) or not _valid(b.get(r),w):return false
        if a[r].get_image().get_data()!=b[r].get_image().get_data():return false
    return true

func _run()->void:
    Tex.disk_enabled=false
    var ref1:=_fabric(SEED)
    var ref2:=_fabric(SEED+1)
    var ref3:=_fabric(SEED+2)
    var leaf:=Tex.leaf("broad",TONE,SEED,SIZE)
    var channel:=Tex.tv_frame("news",1,SIZE)
    var plate:=Tex.plate("CAFE",Color.WHITE,TONE,SIZE,true)
    var alpha:=Tex.crack_pattern(SEED,SIZE) # static texture only; no physical system
    Tex.clear_cache()
    Tex.disk_enabled=true
    Tex._disk_dir="user://prop-cache-integrity-"+str(Time.get_ticks_usec())
    DirAccess.make_dir_recursive_absolute(Tex._disk_dir)
    # File writes mimic a prior interrupted run; never modify actual player cache.
    var k:=_key(SEED)
    _ok(ResourceSaver.save(ref1.albedo,Tex._path(k,"albedo"))==OK,"incomplete RGB-only bundle fixture")
    var hits:=Tex.disk_hits
    var saves:=Tex.disk_saves
    var result:=_fabric(SEED)
    _ok(_same(result,ref1,FABRIC_ROLES,SIZE),"missing normal and roughness are regenerated deterministically")
    _ok(Tex.disk_hits==hits and Tex.disk_saves==saves+3,"missing roles are not counted as a disk hit")
    Mat.clear()
    var mat:=Mat.surface("fabric",{"color":TONE,"seed":SEED,"size":SIZE,"thread":12,"wear":.22})
    _ok(_valid(mat.albedo_texture,SIZE) and _valid(mat.normal_texture,SIZE) and _valid(mat.roughness_texture,SIZE),"factory material not left flat or incomplete")
    Tex.clear_cache()
    hits=Tex.disk_hits;saves=Tex.disk_saves
    result=_fabric(SEED)
    _ok(_same(result,ref1,FABRIC_ROLES,SIZE) and Tex.disk_hits==hits+1 and Tex.disk_saves==saves,"repaired bundle is a genuine unchanged hit on next read")
    _ok(is_same(result,_fabric(SEED)) or result.albedo==_fabric(SEED).albedo,"memory cache preserves resource identity")

    # A complete filename set can contain a valid resource of the wrong size or type.
    k=_key(SEED+1)
    var image:=Image.create(8,8,false,Image.FORMAT_RGBA8)
    image.fill(Color.GRAY)
    ResourceSaver.save(ref2.albedo,Tex._path(k,"albedo"))
    ResourceSaver.save(ImageTexture.create_from_image(image),Tex._path(k,"normal"))
    ResourceSaver.save(ref2.rough,Tex._path(k,"rough"))
    hits=Tex.disk_hits
    result=_fabric(SEED+1)
    _ok(_same(result,ref2,FABRIC_ROLES,SIZE),"mismatched resolution cannot poison a material")
    _ok(Tex.disk_hits==hits,"wrong-sized resource is a miss")

    k=_key(SEED+2)
    ResourceSaver.save(ref3.albedo,Tex._path(k,"albedo"))
    ResourceSaver.save(StandardMaterial3D.new(),Tex._path(k,"normal"))
    ResourceSaver.save(ref3.rough,Tex._path(k,"rough"))
    hits=Tex.disk_hits
    result=_fabric(SEED+2)
    _ok(_same(result,ref3,FABRIC_ROLES,SIZE),"non-texture resource rejected and replaced")
    _ok(Tex.disk_hits==hits,"wrong resource type is a miss")

    # Generators with genuinely different role sets must remain valid, reusable hits.
    var leaf_key:="leaf|broad|%s|%d|%d"%[TONE.to_html(),SEED,SIZE]
    ResourceSaver.save(leaf.albedo,Tex._path(leaf_key,"albedo"))
    result=Tex.leaf("broad",TONE,SEED,SIZE)
    _ok(_same(result,leaf,["albedo","normal"],SIZE),"leaf requires its second role but never a roughness map")
    Tex.clear_cache()
    hits=Tex.disk_hits;saves=Tex.disk_saves
    result=Tex.leaf("broad",TONE,SEED,SIZE)
    _ok(_same(result,leaf,["albedo","normal"],SIZE) and Tex.disk_hits==hits+1 and Tex.disk_saves==saves,"valid two-role foliage bundle is reused")
    for pair in [["tv|news|1|%d"%SIZE,channel],["plate3|CAFE|%s|%s|%d|1"%[Color.WHITE.to_html(),TONE.to_html(),SIZE],plate]]:
        ResourceSaver.save(pair[1].albedo,Tex._path(pair[0],"albedo"))
    hits=Tex.disk_hits;saves=Tex.disk_saves
    _ok(_same(Tex.tv_frame("news",1,SIZE),channel,["albedo"],SIZE),"single-role screen frame unchanged")
    _ok(_same(Tex.plate("CAFE",Color.WHITE,TONE,SIZE,true),plate,["albedo"],SIZE),"single-role label unchanged")
    _ok(Tex.disk_hits==hits+2 and Tex.disk_saves==saves,"complete single-role bundles don't regenerate")
    var alpha_key:="crack|%d|%d"%[SEED,SIZE]
    ResourceSaver.save(alpha.alpha,Tex._path(alpha_key,"alpha"))
    hits=Tex.disk_hits;saves=Tex.disk_saves
    _ok(_same(Tex.crack_pattern(SEED,SIZE),alpha,["alpha"],SIZE),"alpha-only visual overlay still uses its correct role")
    _ok(Tex.disk_hits==hits+1 and Tex.disk_saves==saves,"complete alpha-only cache is reused")
    # Read disabled: must not silently pick a stale partial entry.
    Tex.clear_cache()
    Tex.disk_enabled=false
    hits=Tex.disk_hits;saves=Tex.disk_saves
    _ok(_same(_fabric(SEED),ref1,FABRIC_ROLES,SIZE) and Tex.disk_hits==hits and Tex.disk_saves==saves,"disabled cache reads/writes nothing")
    print("[PROP-CACHE] checks=%d failed=%d" % [checks,failed])
    quit(mini(failed,1))

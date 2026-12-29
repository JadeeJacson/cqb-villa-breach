extends SceneTree
## Real procedural texture families, unit-length minified normals, and lossless
## upgrade of historical base-level-only caches in a disposable user directory.
const Tex:=preload("res://scripts/props/props_tex.gd")
const Mat:=preload("res://scripts/props/props_mat.gd")
const SIZE:=64
var checks:=0
var failed:=0
func _initialize()->void:_run.call_deferred()
func _ok(v:bool,label:String)->void:
    checks+=1
    if not v:
        failed+=1
        print("MIP_FAIL ",label)

func _chain(t:Texture2D,size:int)->bool:
    if t==null:return false
    var im:=t.get_image()
    if im==null or im.get_width()!=size or im.get_height()!=size:return false
    var count:=0
    var bytes:=0
    var side:=size
    while side>1:
        bytes+=side*side*4
        side=maxi(side/2,1)
        count+=1
    bytes+=4
    return im.has_mipmaps() and im.get_mipmap_count()==count and im.get_data().size()==bytes

func _base(t:Texture2D)->PackedByteArray:
    var im:=t.get_image()
    return im.get_data().slice(0,im.get_width()*im.get_height()*4)

func _normal_levels(t:Texture2D)->bool:
    if not _chain(t,SIZE):return false
    var im:=t.get_image()
    var bytes:=im.get_data()
    for level in range(1,im.get_mipmap_count()+1):
        var offset:=im.get_mipmap_offset(level)
        var next:=im.get_mipmap_offset(level+1) if level<im.get_mipmap_count() else bytes.size()
        for i in range(offset,next,4):
            var n:=Vector3(bytes[i]/127.5-1.0,bytes[i+1]/127.5-1.0,bytes[i+2]/127.5-1.0)
            if not n.is_finite() or absf(n.length()-1.0)>.035 or n.z<0.0:return false
    return true

func _run()->void:
    Tex.disk_enabled=false
    var targets:=["wood","fabric","art","metal","tile","ceramic","leaf","screen","plate","shade"]
    for name in targets:
        var m:=Mat.surface(name,{"size":SIZE,"seed":1973})
        _ok(_chain(m.albedo_texture,SIZE),name+" actual base-colour texture contains every required mip")
        if m.normal_texture!=null:
            _ok(_chain(m.normal_texture,SIZE),name+" normal map contains every required mip")
            _ok(_normal_levels(m.normal_texture),name+" minified normals stay on the unit hemisphere")
        if m.roughness_texture!=null:
            _ok(_chain(m.roughness_texture,SIZE),name+" roughness data has full mip chain")
    var ramp:=Tex._alloc(31,0.32)
    var odd:=Tex.make_tex(ramp,31,true)
    _ok(_chain(odd,31) and _base(odd)==ramp,"non-power-of-two texture gets a complete chain and keeps exact base bytes")
    var color:=Color(.45,.38,.28)
    var key:="fabric|%s|34193|14|%d|%f"%[color.to_html(),SIZE,.22]
    var fresh:=Tex.fabric(color,34193,14,SIZE,.22)
    Tex.clear_cache();Tex.disk_enabled=true
    Tex._disk_dir="user://mip-upgrade-contract-"+str(Time.get_ticks_usec())
    DirAccess.make_dir_recursive_absolute(Tex._disk_dir)
    for role in ["albedo","normal","rough"]:
        var src:=Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_RGBA8,_base(fresh[role]))
        var old:=ImageTexture.create_from_image(src)
        old.set_meta("srgb",role=="albedo")
        ResourceSaver.save(old,Tex._path(key,role))
    var hits:=Tex.disk_hits
    var saves:=Tex.disk_saves
    var upgraded:=Tex.fabric(color,34193,14,SIZE,.22)
    _ok(Tex.disk_hits==hits+1,"valid old files are reused instead of recalculating noise")
    for role in ["albedo","normal","rough"]:
        _ok(_chain(upgraded[role],SIZE) and _base(upgraded[role])==_base(fresh[role]),role+" adds only lower levels; original pixels unchanged")
        _ok(Tex.is_srgb(upgraded[role])==(role=="albedo"),role+" preserves colour-space marker")
        var persisted:=ResourceLoader.load(Tex._path(key,role),"",ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
        _ok(_chain(persisted,SIZE),"upgraded "+role+" persisted for next launch")
    _ok(Tex.disk_saves==saves+3,"one-time upgrade writes three existing cached textures")
    Tex.clear_cache()
    saves=Tex.disk_saves
    hits=Tex.disk_hits
    var restored:=Tex.fabric(color,34193,14,SIZE,.22)
    _ok(Tex.disk_hits==hits+1 and Tex.disk_saves==saves,"second launch reads a full chain without rewriting")
    _ok(_normal_levels(restored.normal),"restored normal pyramid remains normalized")
    # Explicit memory cost, not an FPS claim.
    var im:Image=restored.normal.get_image()
    print("[PROP-MIP-SAMPLE] base=%d bytes full=%d bytes levels=%d"%[SIZE*SIZE*4,im.get_data().size(),im.get_mipmap_count()])
    print("[PROP-MIPMAPS] checks=%d failed=%d"%[checks,failed])
    quit(mini(failed,1))

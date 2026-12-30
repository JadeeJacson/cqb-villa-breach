extends Node
## Tiny, presentation-only bending of the two real outdoor Villa tree canopies.
## Four fixed bases encode +/-X and +/-Z wind. The running game updates only
## four scalar weights on each of the two leaf batches, not per-leaf geometry.
const SURFACES:={"garden_tree__VL_Leaf":130,"garden_tree__VL_LeafLight":66}
const BANKS:={"garden_tree__VL_Leaf":"res://assets/environment/villa_garden_breeze/dark.res",
    "garden_tree__VL_LeafLight":"res://assets/environment/villa_garden_breeze/light.res"}
const PERIOD:=6.8
const LIMIT:=.88
const FADE_START:=9.0
const RETURN_TO_SOURCE:=13.0
static var _cache:Dictionary={}
var foliage:Array[MeshInstance3D]=[]
var _original:Array[Mesh]=[]
var _animated:Array[ArrayMesh]=[]
var _paints:Array[Material]=[]
var _dynamic:=false
var _unsupported:=false
var _menu:=false
var _settings:Node
var _clock:=0.0
var _phase:=0.0
var _yaw:=0.0

static func attach(tree:Node3D,menu:bool)->void:
    if tree.get_meta("instance_id","") not in ["garden.tree_a","garden.tree_b"] or tree.has_node("GardenCanopyBreeze"):return
    var items:Array[MeshInstance3D]=[]
    for name_:String in SURFACES:
        var leaf:=tree.get_node_or_null(name_) as MeshInstance3D
        if leaf==null or leaf.mesh==null or leaf.get_blend_shape_count()!=0:return
        items.append(leaf)
    var controller:=new();controller.name="GardenCanopyBreeze";controller._menu=menu
    controller._phase=0.32 if tree.get_meta("instance_id")=="garden.tree_a" else 1.17
    controller._yaw=tree.rotation.y
    for i in items.size():
        controller._original.append(items[i].mesh)
        controller._paints.append(items[i].get_surface_override_material(0))
        controller.foliage.append(items[i])
    tree.add_child(controller)

func _ready()->void:
    if _menu:
        _settings=get_node_or_null("/root/GameState")
        if _settings!=null:
            _settings.connect("menu_motion_changed",set_process)
            var enabled:=bool(_settings.call("menu_motion_enabled"))
            if not enabled:_set_dynamic(false)
            set_process(enabled)

func _set_dynamic(enabled:bool)->void:
    if _dynamic==enabled or _unsupported:return
    if enabled and _animated.is_empty():
        # A distant or still backdrop never opens the two cooked shape banks.
        var meshes:Array[ArrayMesh]=[]
        for i in foliage.size():
            var source:=_original[i]
            var mesh:ArrayMesh=_cache.get(source)
            if mesh==null:
                var key:=String(foliage[i].name)
                mesh=load(BANKS[key]) as ArrayMesh
                if mesh!=null and (mesh.get_surface_count()!=1 or mesh.get_blend_shape_count()!=4 \
                        or mesh.surface_get_array_len(0)!=source.surface_get_array_len(0) \
                        or mesh.surface_get_array_index_len(0)!=source.surface_get_array_index_len(0)):
                    mesh=null
                if mesh==null:
                    _unsupported=true
                    set_process(false)
                    return
                mesh.surface_set_material(0,source.surface_get_material(0))
                _cache[source]=mesh
            meshes.append(mesh)
        _animated=meshes
    _dynamic=enabled
    for i in foliage.size():
        foliage[i].mesh=_animated[i] if enabled else _original[i]
        if _paints[i]!=null:foliage[i].set_surface_override_material(0,_paints[i])

func _process(delta:float)->void:
    if _unsupported or not is_processing() or not is_finite(delta) or delta<=0:return
    if _menu and _settings!=null and not bool(_settings.call("menu_motion_enabled")):return
    _clock+=delta
    var camera:=get_viewport().get_camera_3d()
    if camera==null:
        _set_dynamic(false)
        return
    var stand:=get_parent() as Node3D
    var dist:=camera.global_position.distance_to(stand.to_global(Vector3(0,1.8,0)))
    if dist>=RETURN_TO_SOURCE:
        # At distance the invisible flutter is not worth skinning: restore
        # the exact source, including its optimized position-only shadow mesh.
        _set_dynamic(false)
        return
    var fade:=1.0-smoothstep(FADE_START,RETURN_TO_SOURCE,dist)
    _set_dynamic(true)
    if not _dynamic:return
    var t:=_clock*TAU/PERIOD
    # A broad, slow gust with a smaller cross-draft, still at load-in. Both
    # tree yaws convert the common outdoor wind into their own blade frames.
    var w:=Vector3(.60*sin(t+_phase)+.16*sin(t*1.83+_phase*.7),0,
        .20*sin(.74*t+_phase-.4)+.095*sin(1.56*t+.8))
    w*=fade*smoothstep(0.0,1.4,_clock)
    w=Basis(Vector3.UP,-_yaw)*w
    var amount:=absf(w.x)+absf(w.z)
    if amount>LIMIT:w*=LIMIT/amount
    for leaf:MeshInstance3D in foliage:
        leaf.set_blend_shape_value(0,maxf(w.x,0.0))
        leaf.set_blend_shape_value(1,maxf(-w.x,0.0))
        leaf.set_blend_shape_value(2,maxf(w.z,0.0))
        leaf.set_blend_shape_value(3,maxf(-w.z,0.0))

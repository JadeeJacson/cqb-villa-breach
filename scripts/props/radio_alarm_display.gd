extends Node
## A decoration, not a mission timer: same monotonic starting time as the
## wall clock, four real seven-segment digits and a steady two-dot colon.
## Build once per changed minute, rather than adding a node per segment.
const START_MINUTES := 609
const MASKS := [0x3f,0x06,0x5b,0x4f,0x66,0x6d,0x7d,0x07,0x7f,0x6f]
const CENTERS := [Vector2(0,.014),Vector2(.006,.007),Vector2(.006,-.007),
    Vector2(0,-.014),Vector2(-.006,-.007),Vector2(-.006,.007),Vector2.ZERO]
const DIGIT_X := [-.035,-.014,.014,.035]

# Identical immutable digit geometry is shared, not the material or clock state.
# Keyed by normalized minute; a bounded FIFO also handles arbitrary QA times.
const MAX_CACHED_MINUTES := 16
static var _meshes: Dictionary[int, ArrayMesh] = {}
var display: MeshInstance3D
var displayed_minute := -1

func _enter_tree() -> void:
    sample_seconds(float(Time.get_ticks_msec()) / 1000.0)

func _process(_delta: float) -> void:
    sample_seconds(float(Time.get_ticks_msec()) / 1000.0)

func sample_seconds(seconds: float) -> void:
    apply_minute(START_MINUTES + floori(seconds / 60.0))

func visible_text() -> String:
    if displayed_minute < 0: return ""
    return "%02d:%02d" % [floori(float(displayed_minute)/60.0),displayed_minute%60]

func apply_minute(minute: int) -> void:
    var value := posmod(minute,1440)
    if not is_instance_valid(display):return
    if value==displayed_minute and display.mesh!=null:return
    displayed_minute=value
    if _meshes.has(value):
        display.mesh = _meshes[value]
        return
    var geometry := _make_digits(value)
    if _meshes.size() >= MAX_CACHED_MINUTES:
        _meshes.erase(_meshes.keys()[0])
    _meshes[value] = geometry
    display.mesh = geometry

static func _make_digits(value: int) -> ArrayMesh:
    var hour := floori(float(value)/60.0)
    var mins := value%60
    var digits := [floori(float(hour)/10.0),hour%10,floori(float(mins)/10.0),mins%10]
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in digits.size():
        var mask:int=MASKS[digits[i]]
        for segment in 7:
            if (mask & (1<<segment))==0:continue
            var center:Vector2=Vector2(DIGIT_X[i],0)+CENTERS[segment]
            var vertical:bool=segment in [1,2,4,5]
            _segment(st, center, vertical)
    for y in [-.0045,.0045]:
        _dot(st, Vector2(0,y))
    st.index()
    return st.commit()

static func _segment(st: SurfaceTool, center: Vector2, vertical: bool) -> void:
    var length := .0055 if not vertical else .0048
    var width := .00115
    var bevel := .0008
    var outline:=PackedVector2Array([Vector2(-length,0),Vector2(-length+bevel,width),
        Vector2(length-bevel,width),Vector2(length,0),Vector2(length-bevel,-width),
        Vector2(-length+bevel,-width)])
    for i in outline.size():
        var v:=outline[i]
        if vertical:v=Vector2(-v.y,v.x)
        outline[i]=center+v
    for i in range(1,outline.size()-1):
        _tri(st,outline[0],outline[i],outline[i+1])

static func _dot(st: SurfaceTool, at: Vector2) -> void:
    var d:=.0011
    var a:=at+Vector2(-d,-d)
    var b:=at+Vector2(-d,d)
    var c:=at+Vector2(d,d)
    var e:=at+Vector2(d,-d)
    _tri(st,a,b,c);_tri(st,a,c,e)

static func _tri(st: SurfaceTool, a: Vector2,b: Vector2,c: Vector2)->void:
    for p in [a,b,c]:
        st.set_normal(Vector3.BACK)
        st.set_uv(Vector2((p.x+.0475)/.095,(.021-p.y)/.042))
        st.add_vertex(Vector3(p.x,p.y,0))

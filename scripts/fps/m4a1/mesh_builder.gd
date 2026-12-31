extends RefCounted
## Author in millimetres. One indexed mesh per independently moving part and
## finish, no CSG, per-fastener instances, or mesh work during playback.
const Finish = preload("res://scripts/fps/m4a1/finish.gdshader")
static var _grain: ImageTexture

static func grain() -> ImageTexture:
    if _grain == null:
        var image := Image.create(128,128,false,Image.FORMAT_RGB8)
        var rng := RandomNumberGenerator.new()
        rng.seed = 413
        for y in 128:
            for x in 128:
                var wear := .5+.22*sin(.09817*x+.19635*y)+.14*cos(.34361*x-.29452*y)
                var weave := .5+.36*sin(PI*.5*(x+y))+.12*cos(PI*.5*(x-y))
                image.set_pixel(x,y,Color(rng.randf(),wear,weave))
        image.generate_mipmaps()
        _grain = ImageTexture.create_from_image(image)
    return _grain

var points := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()

func _vertex(p: Vector3, n: Vector3, c: Color) -> void:
    points.push_back(p * 0.001)
    normals.push_back(n)
    colors.push_back(c)

func _quad(a: int, b: int, c: int, d: int) -> void:
    indices.append_array(PackedInt32Array([a,c,b, a,d,c]))

func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
    var n := (b-a).cross(c-a).normalized()
    var i := points.size()
    for p in [a,b,c,d]:
        _vertex(p, n, color)
    _quad(i,i+1,i+2,i+3)

## A milled part with a narrow 45 degree edge break on all faces.
func box(p: Vector3, size: Vector3, color: Color, edge := 0.55, rot := Vector3.ZERO) -> void:
    var axes := Basis.from_euler(rot * PI / 180.0)
    var h := size * 0.5
    edge = minf(edge, 0.95 * h[h.min_axis_index()])
    var inner := h - Vector3.ONE * edge
    for i in 3:
        var j := (i+1)%3
        var k := (i+2)%3
        var x := axes[i]
        var y := axes[j]
        var z := axes[k]
        var v := y*inner[j]
        var w := z*inner[k]
        for s in [-1.0,1.0]:
            var q: Vector3 = p + x*h[i]*s
            var u: Vector3 = v*s
            panel(q-u-w,q+u-w,q+u+w,q-u+w,color)
            if edge <= 0.0:
                continue
            for t in [-1.0,1.0]:
                var a: Vector3 = q + t*v
                var b: Vector3 = a + (t*y - s*x)*edge
                var l: Vector3 = w*s*t
                panel(a-l,b-l,b+l,a+l,color.lightened(0.032))
                var corner: Vector3 = p+x*inner[i]*s+t*v+w
                if i == 0:
                    for f in [-1.0,1.0]:
                        var base: Vector3 = corner+(f-1.0)*w
                        var n: Vector3 = (x*s+y*t+z*f).normalized()
                        var m := points.size()
                        for offset in [x*s,y*t,z*f]:
                            _vertex(base+offset*edge,n,color)
                        indices.append_array(PackedInt32Array([m,m+2,m+1] if s*t*f>0 else [m,m+1,m+2]))

## Elliptical sections along local +Z. Vector3 = (radius X, radius Y, Z).
func lathe(p: Vector3, rings: Array, color: Color, sides := 24, axes := Basis.IDENTITY, caps := true) -> void:
    var base := points.size()
    for j in sides:
        var angle := TAU*j/sides
        var x := cos(angle)
        var y := sin(angle)
        for i in rings.size():
            var r: Vector3 = rings[i]
            var v: Vector3 = rings[mini(rings.size()-1,i+1)] - rings[maxi(0,i-1)]
            var n := Vector3(x*r.y*v.z,y*r.x*v.z,-x*x*r.y*v.x-y*y*r.x*v.y).normalized()
            _vertex(p+axes*Vector3(x*r.x,y*r.y,r.z),axes*n,color)
            if i>0:
                var a := base + j*rings.size()+i
                var b := base + ((j+1)%sides)*rings.size()+i
                _quad(a-1,b-1,b,a)
    if caps:
        for end in [0,1]:
            var r: Vector3 = rings[0 if end==0 else -1]
            var normal := axes.z * (-1 if end==0 else 1)
            var start := points.size()
            for j in sides:
                var a := TAU*j/sides
                _vertex(p+axes*Vector3(r.x*cos(a),r.y*sin(a),r.z),normal,color)
                if j>=2:
                    indices.append_array(PackedInt32Array([start,start+j-1,start+j] if end==0 else [start,start+j,start+j-1]))

func rod(a: Vector3, b: Vector3, radius: float, color: Color, sides := 16) -> void:
    var z := (b-a).normalized()
    var x := (Vector3.UP if absf(z.y)<0.9 else Vector3.BACK).cross(z).normalized()
    var length := a.distance_to(b)
    var e := minf(0.48,minf(radius * 0.15,length*0.22))
    lathe(a,[Vector3(radius-e,radius-e,0),Vector3(radius,radius,e),
        Vector3(radius,radius,length-e),Vector3(radius-e,radius-e,length)],color,sides,Basis(x,z.cross(x),z))

## Continuous tube with a transported frame, used for the aperture, guards and fingers.
func sweep(path: Array, radii: Array, color: Color, sides := 12) -> void:
    var base := points.size()
    var x := Vector3.BACK
    for i in path.size():
        var v: Vector3 = path[mini(path.size()-1,i+1)] - path[maxi(0,i-1)]
        var z := v.normalized()
        if absf(z.dot(x))>0.97:
            x = Vector3.RIGHT if absf(z.x)<0.9 else Vector3.UP
        var y := z.cross(x).normalized()
        x = y.cross(z)
        for j in sides:
            var a := TAU*j/sides
            var n := x*cos(a)+y*sin(a)
            var slope := (float(radii[mini(path.size()-1,i+1)])-float(radii[maxi(0,i-1)]))/v.length()
            _vertex(path[i]+n*radii[i],(n-z*slope).normalized(),color)
            if i>0:
                var k := base+i*sides+j
                var l := base+i*sides+(j+1)%sides
                _quad(k-sides,l-sides,l,k)

func finish(parent: Node3D, label: String, metal := 0.0, rough := 0.66) -> MeshInstance3D:
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = points
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_INDEX] = indices
    var geometry := ArrayMesh.new()
    geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var material := ShaderMaterial.new()
    material.shader = Finish
    material.set_shader_parameter("grain",grain())
    material.set_shader_parameter("metal",metal)
    material.set_shader_parameter("rough",rough)
    var finish := 1 if label=="Forearm" else (2 if label.ends_with("Glove") or label=="Cuff" else 0)
    material.set_shader_parameter("surface",finish)
    geometry.surface_set_material(0,material)
    var part := MeshInstance3D.new()
    part.name = label
    part.mesh = geometry
    part.layers = 1 << 9
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(part)
    points.clear()
    normals.clear()
    indices.clear()
    colors.clear()
    return part

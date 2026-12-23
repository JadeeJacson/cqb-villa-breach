extends RefCounted
## Three small gallery lighting studies. Reuse the actual studio's three lamps;
## leave the actor, scene camera, exposure and historical technical lab alone.
const LABELS:=["原始柔光","北窗冷光","暖侧光"]
const NOTES:=["暖主灯与微冷补光，查看原本的脸与衣料。","偏冷的主光和更亮的环境补光，观察眉眼与肤色。","让暖主光从侧面掠过，观察鼻梁与布料起伏。"]
var current:=0
var _env:Environment
var _key:DirectionalLight3D
var _fill:OmniLight3D
var _rim:OmniLight3D
var _neutral:Dictionary
func configure(env:Environment,key:DirectionalLight3D,fill:OmniLight3D,rim:OmniLight3D)->void:
    _env=env;_key=key;_fill=fill;_rim=rim
    _neutral={"ambient":env.ambient_light_color,"ambient_energy":env.ambient_light_energy,
        "key_transform":key.transform,"key":key.light_color,"key_energy":key.light_energy,
        "fill_pos":fill.position,"fill":fill.light_color,"fill_energy":fill.light_energy,
        "rim_pos":rim.position,"rim":rim.light_color,"rim_energy":rim.light_energy}
func next()->void:set_mode((current+1)%LABELS.size())
func set_mode(id:int)->void:
    if id<0 or id>=LABELS.size() or _neutral.is_empty():return
    current=id
    if id==0:
        _env.ambient_light_color=_neutral.ambient;_env.ambient_light_energy=_neutral.ambient_energy
        _key.transform=_neutral.key_transform;_key.light_color=_neutral.key;_key.light_energy=_neutral.key_energy
        _fill.position=_neutral.fill_pos;_fill.light_color=_neutral.fill;_fill.light_energy=_neutral.fill_energy
        _rim.position=_neutral.rim_pos;_rim.light_color=_neutral.rim;_rim.light_energy=_neutral.rim_energy
    elif id==1:
        # More diffuse cool ambient, broad near-frontal illumination. Keep a
        # small warm fill for separation rather than tinting all surfaces blue.
        _env.ambient_light_color=Color(.78,.86,.98);_env.ambient_light_energy=.96
        _key.rotation_degrees=Vector3(-40,205,0);_key.light_color=Color(.84,.91,1);_key.light_energy=1.02
        _fill.position=Vector3(1.85,2.2,-2.0);_fill.light_color=Color(1,.89,.78);_fill.light_energy=1.55
        _rim.position=Vector3(-1.35,2.70,1.7);_rim.light_color=Color(.82,.91,1);_rim.light_energy=1.09
    else:
        # Lower and farther to camera-right. The cool opposing bounce keeps
        # the far eye readable; no screen tint, extra light or exposure trick.
        _env.ambient_light_color=Color(.75,.80,.89);_env.ambient_light_energy=.70
        _key.rotation_degrees=Vector3(-29,112,0);_key.light_color=Color(1,.78,.59);_key.light_energy=1.29
        _fill.position=Vector3(-1.8,2.15,-2.2);_fill.light_color=Color(.72,.83,1);_fill.light_energy=1.62
        _rim.position=Vector3(-.95,2.75,1.6);_rim.light_color=Color(1,.83,.66);_rim.light_energy=1.17

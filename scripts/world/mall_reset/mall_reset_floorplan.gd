extends Control
## Schematic from exported room/portal data; not a second hand-drawn map.
var runtime: Node3D
var floor_index := 1
const SCALE := 9.0
const ORIGIN := Vector2(450,196)
const ORDER := ["b1","1f","2f","3f"]
const ACCENT := [Color("7ba2ad"),Color("d6b67b"),Color("83b8a8"),Color("d99276")]
var font: Font = preload("res://fonts/NotoSansSC-Regular.ttf")
func point(x: float,z: float) -> Vector2:
    return ORIGIN+Vector2(x,z)*SCALE
func _draw() -> void:
    if runtime==null or runtime.level.is_empty():return
    var floor_id: String = ORDER[floor_index]
    for room: Dictionary in runtime.level.rooms:
        if room.floor!=floor_id:continue
        var b: Array = room.bounds
        var rect := Rect2(point(b[0],b[2]),Vector2((b[1]-b[0])*SCALE,(b[3]-b[2])*SCALE))
        var tone := Color("25333f")
        if room.purpose=="shop":tone = ACCENT[floor_index].darkened(.7)
        elif room.purpose=="stairwell":tone=Color("355466")
        elif room.purpose=="courtyard":tone=Color("283d37")
        draw_rect(rect,tone)
        draw_rect(rect,Color("8f9a9f"),false,1)
        var label: String = room.label
        if room.id=="b1.security":label="消防设备"
        if room.purpose in ["shop","stairwell","office","lobby"]:
            var center := rect.get_center()
            if room.id in ["b1.shop_ws","3f.security"]:label=""
            draw_string(font,center+Vector2(-font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*.5,4),label,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("e5e9df"))
    for portal: Dictionary in runtime.level.portals:
        if portal.kind=="stairs":continue
        var a: Vector3 = runtime.vec(portal.start)
        var b: Vector3 = runtime.vec(portal.end)
        var elevations: Array = runtime.level.floors
        var height: float = elevations[floor_index].elevation
        if absf(a.y-height)>.5:continue
        draw_line(point(a.x,a.z),point(b.x,b.z),Color("87c6ba"),3)
    draw_string(font,Vector2(725,105),"行动清单",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("dbe2df"))
    var line := 140
    for objective: Dictionary in objectives():
        var at: Vector3 = runtime.anchor(objective.id)
        var target_floor: int = runtime.Guide.floor_for(at.y)
        var tint := Color("83b8a8") if objective.done else Color("efd18b")
        draw_string(font,Vector2(725,line),ORDER[target_floor].to_upper()+"  "+objective.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,tint)
        line += 28
        var y: float = runtime.level.floors[floor_index].elevation
        if absf(at.y-y)>.5:continue
        var pos := point(at.x,at.z)
        var tone := Color("83b8a8") if objective.done else Color("efd18b")
        draw_circle(pos,6,tone)
        draw_arc(pos,10,0,TAU,24,tone,1.5)
        draw_string(font,Vector2(12,60),objective.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,16,tone)
    if runtime.player!=null:
        var p: Vector3 = runtime.player.position
        var height: float = runtime.level.floors[floor_index].elevation
        if absf(p.y-height)<1.8:
            var pos := point(p.x,p.z)
            draw_circle(pos,6,Color("e6f5ff"))
            var forward := Vector2(-sin(runtime.player.rotation.y),-cos(runtime.player.rotation.y))
            draw_line(pos,pos+forward*18,Color.WHITE,3)
    draw_string(font,Vector2(22,20),ORDER[floor_index].to_upper()+"  南门商场",HORIZONTAL_ALIGNMENT_LEFT,-1,20,ACCENT[floor_index])
    draw_string(font,Vector2(22,460),"白点：你的位置   金点：待办 / 绿点：已完成   青线：连接口   蓝区：东西疏散梯",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("dbe2df"))

## Shared by rendering and regression: collected evidence must not look outstanding.
func objectives() -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for id in ["mall.a.office","mall.a.evidence","mall.a.exit"]:
        var exit: bool = id=="mall.a.exit"
        var done: bool = runtime.collected==2 and runtime.hostiles_remaining()==0 if exit else runtime._taken.has(id)
        var caption: String = "南广场撤离" if exit else ("管理室记录" if id=="mall.a.office" else "仓储账本")
        caption += (" · 可撤离" if done else " · 尚未解锁") if exit else (" · 已收集" if done else " · 待收集")
        result.append({"id":id,"done":done,"caption":caption})
    return result

extends RefCounted
## A passive, powered-off display and one mipmapped deck; no screen capture,
## labels, scripts attached to instances, extra lights or input handling.
const G := preload("res://scripts/props/props_geo.gd")
static var _deck:StandardMaterial3D
static var _screen:StandardMaterial3D

static func _key(im:Image,x:int,y:int,w:int)->void:
    im.fill_rect(Rect2i(x,y,w,10),Color("#202429"))
    im.fill_rect(Rect2i(x+1,y+1,w-2,7),Color("#40474e"))
    # Thin bevel catches the light without pretending to be backlit lettering.
    im.fill_rect(Rect2i(x+2,y+1,w-4,1),Color("#586066"))

static func deck_material()->StandardMaterial3D:
    if _deck!=null:return _deck
    var im:=Image.create_empty(256,176,false,Image.FORMAT_RGB8)
    im.fill(Color("#71767a"))
    im.fill_rect(Rect2i(4,9,248,75),Color("#555b60"))
    for row in 5:
        var inset: int=[9,10,12,14,10][row]
        var x:=inset
        for col in (10 if row==4 else 15):
            var w:=13
            if row==4: w=72 if col==3 else 16
            if (row==1 or row==2 or row==3) and col==0:w=17
            _key(im,x,13+row*14,w)
            x+=w+3
    # Outline and lower button line on the otherwise unprinted palm rest.
    im.fill_rect(Rect2i(80,99,96,58),Color("#4a5055"))
    im.fill_rect(Rect2i(82,101,92,54),Color("#787e82"))
    im.fill_rect(Rect2i(83,147,90,1),Color("#60666b"))
    im.generate_mipmaps()
    _deck=StandardMaterial3D.new()
    _deck.albedo_texture=ImageTexture.create_from_image(im)
    _deck.roughness=.58
    _deck.metallic=.22
    _deck.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    return _deck

static func install(base:MeshInstance3D,lid:MeshInstance3D)->void:
    # Node origins are the centers of the two original shells. Place the
    # lid by its hinge, in base-local space, so yaw never separates the two.
    lid.rotation=Vector3(-.18,0,0)
    lid.position=Vector3(0,.006,-.112)+lid.basis*Vector3(0,.110,0)
    base.add_child(lid)
    var plane:=PlaneMesh.new();plane.size=Vector2(.324,.220)
    var deck:=G.node(plane,deck_material(),Vector3(0,.0063,0))
    deck.name="KeyboardAndTrackpad"
    base.add_child(deck)
    if _screen==null:
        _screen=StandardMaterial3D.new()
        _screen.albedo_color=Color("#17202a")
        _screen.roughness=.24
        _screen.metallic=.08
    var lcd:=QuadMesh.new();lcd.size=Vector2(.319,.192)
    var screen:=G.node(lcd,_screen,Vector3(0,.003,.0053))
    screen.name="UnlitDisplay"
    lid.add_child(screen)

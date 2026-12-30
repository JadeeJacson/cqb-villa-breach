extends Node3D
## 扫描 B12 教室内部：找通过胶囊 shape 查询的站位（壳内 0.25m 网格）。
const Builder=preload("res://scripts/classroom/mission_builder.gd")
func _ready() -> void:
    var initialized:Dictionary=await Builder.initialize(self)
    print("[SCAN] initialized.ok=",initialized.get("ok"),initialized.get("error",""))
    # initialize 可能 fail-closed，但 world/物理已在树上——直接扫描
    await get_tree().physics_frame
    var pos:=Vector3(47.08,0.0,-29.8)   # B12 holder
    var yaw:=180.0
    var sp:=get_world_3d().direct_space_state
    var free_rows:Dictionary={}
    for iz in range(2,36):        # 壳内 z -0.5 ~ -8.75 step 0.25
        var lz:float=-0.5-iz*0.25
        var row:=""
        for ix in range(2,30):    # 壳内 x 0.5 ~ 7.25 step 0.25
            var lx:float=0.5+ix*0.25
            var r:float=deg_to_rad(yaw)
            var w:=pos+Vector3(lx*cos(r)+lz*sin(r), 0.05, -lx*sin(r)+lz*cos(r))
            var cap:=CapsuleShape3D.new();cap.radius=.34;cap.height=1.8
            var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=1
            q.transform=Transform3D(Basis.IDENTITY,w+Vector3.UP*.93)
            var blocked:=not sp.intersect_shape(q,1).is_empty()
            row+="X" if blocked else "."
        var zkey:="%.2f"%lz
        free_rows[zkey]=row
        print("[SCAN] z=%s %s"%[zkey,row])
    print("[SCAN] x 0.5→7.25 step 0.25（每行 28 格；X=占用 .=空）")
    get_tree().quit(0)

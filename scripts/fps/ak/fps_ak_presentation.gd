extends RefCounted
## Stage-03-only viewmodel composition. No camera/world-FOV changes, no weapon mesh scaling.
## Calibrate the base contact frame first; only the rendered pose uses this profile.
const Base=preload("res://scripts/fps/ak/fps_ak_view.gd")
static func pose(ads:float) -> Transform3D:
    var k:=smoothstep(0.0,1.0,clampf(ads,0.0,1.0))
    var hip:=Transform3D(Basis(Vector3.UP,0.046586296)*Basis(Vector3.RIGHT,-0.02),Vector3(0.068161580,-0.150658212,-0.12))
    var aim:=Base.weapon_pose(1.0)
    return Transform3D(hip.basis.slerp(aim.basis,k),hip.origin.lerp(aim.origin,k))

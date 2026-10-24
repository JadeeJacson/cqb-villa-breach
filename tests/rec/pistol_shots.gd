extends SceneTree
## Actual Godot images of the imported asset; no hands or production gameplay.
const Lab := preload("res://scripts/weapons/labs/pistol_model_lab.gd")
const Asset := preload("res://scripts/weapons/labs/pistol_weapon_asset.gd")
var lab
func _initialize() -> void:
    call_deferred("run")
func frame(path: String) -> void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var error := root.get_texture().get_image().save_png(path)
    if error != OK:
        push_error("capture failed " + path)
        quit(1)
func run() -> void:
    var output := OS.get_environment("PISTOL_CAPTURE_DIR")
    if output.is_empty():
        push_error("PISTOL_CAPTURE_DIR must be outside the repository")
        quit(1)
        return
    DirAccess.make_dir_recursive_absolute(output)
    lab = Lab.new()
    root.add_child(lab)
    lab.set_process(false)
    lab.label.visible = false
    for id in ["left","right","top","threequarter","fps_iron","fps_optic"]:
        Asset.set_optic(lab.view.weapon,"none")
        lab.view.reset_from_weapon(3)
        lab.set_view(id)
        await frame(output.path_join(id+".png"))
    Asset.set_optic(lab.view.weapon,"none")
    lab.view.reset_from_weapon(0)
    lab.set_view("threequarter")
    await frame(output.path_join("locked.png"))
    lab.view.sample_magazine(1)
    lab.camera.size = 0.48
    lab.camera.look_at(Vector3(0,-0.10,-0.01))
    await frame(output.path_join("mag_out.png"))
    lab.view.reset_from_weapon(3)
    lab.set_view("right")
    lab.view.confirmed_shot(2)
    for i in range(10):
        lab.view.advance(0.105/9 if i>0 else 0.0)
        await frame(output.path_join("cycle_%02d.png" % i))
    print("[PISTOL-CAPTURE] images=18 failed=0")
    lab.free()
    quit()

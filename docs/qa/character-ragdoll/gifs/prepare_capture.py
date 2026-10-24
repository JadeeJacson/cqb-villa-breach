from pathlib import Path
import sys
root=Path(sys.argv[1]).resolve()
p=root/'scripts/characters/ragdoll/ragdoll_lab.gd'
s=p.read_text(encoding="utf-8").split('func capture_suite()',1)[0]+'func capture_suite()' + ' -> void:\n    var out:=OS.get_environment("RAGDOLL_CAPTURE_DIR")\n    DirAccess.make_dir_recursive_absolute(out)\n    var index:=int(OS.get_environment("RAGDOLL_GIF_SAMPLE"))\n    await reset_sample(index)\n    for frame in 333:\n        await get_tree().physics_frame\n        if frame==30:hit()\n        if frame%4==0:\n            RenderingServer.force_draw(false)\n            var image:=get_viewport().get_texture().get_image()\n            var result:=image.save_png(out+"/frame-%04d.png"%frame)\n            if result!=OK:push_error("GIF_CAPTURE_SAVE "+str(result))\n            print("GIF_FRAME ",frame," state=",rag.state," reason=",rag.stop_reason," time=",rag.elapsed)\n    print("GIF_CAPTURE_DONE sample=",index)\n    get_tree().quit()\n'
(root/'scripts/characters/ragdoll/ragdoll_gif_capture.gd').write_text(s)
(root/'scenes/labs/ragdoll_gif_capture.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://scripts/characters/ragdoll/ragdoll_gif_capture.gd" id="1"]\n[node name="RagdollGifCapture" type="Node3D"]\nscript = ExtResource("1")\n')

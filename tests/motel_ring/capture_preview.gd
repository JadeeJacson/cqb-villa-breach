extends SceneTree
var scene: Node3D
func _initialize() -> void:call_deferred("run")
func run() -> void:
	root.size = Vector2i(1440,1000)
	root.content_scale_size = Vector2i(1440,1000)
	scene = load("res://scenes/dev/motel_ring_preview.tscn").instantiate()
	root.add_child(scene)
	for i in 8:await process_frame
	var output := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output = arg.substr(6)
	for mode in [1,2,3]:
		scene.update_view(mode)
		for i in 5:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output+"/motel-native-"+str(mode)+".png")
	# Actual furnished guest room, not a staged replacement scene.
	scene.update_view(0)
	scene.explorer.position = Vector3(-5.75,0,-7.95)
	scene.explorer.rotation.y = 0
	scene.camera.rotation.x = -.12
	scene.camera.look_at(Vector3(-8,1,-9.8))
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output+"/motel-native-room.png")
	quit()

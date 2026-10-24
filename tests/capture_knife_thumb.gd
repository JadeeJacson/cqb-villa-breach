extends SceneTree
## Close-up presentation fixture. Not a full-game or surface-clearance acceptance test.
const V=preload('res://scripts/fps/knife/fps_knife_view.gd')
func _initialize():call_deferred('run')
func run():
 var output=OS.get_environment('CQB_THUMB_CAPTURE_DIR')
 if output.is_empty() or DisplayServer.get_name()=='headless':quit(1);return
 DirAccess.make_dir_recursive_absolute(output)
 var world=Node3D.new();root.add_child(world)
 var v=V.new();world.add_child(v)
 var camera=Camera3D.new();world.add_child(camera);camera.current=true;camera.near=.005;camera.fov=44;camera.cull_mask=1<<9
 var env=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color('2b343b');env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color(.8,.84,.9);env.environment.ambient_light_energy=.8;world.add_child(env)
 var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,-30,0);sun.light_energy=1.8;sun.light_cull_mask=1<<9;sun.layers=1<<9;world.add_child(sun)
 var fill=OmniLight3D.new();fill.omni_range=5;fill.light_energy=1.8;fill.light_cull_mask=1<<9;fill.layers=1<<9;world.add_child(fill)
 var title=Label.new();title.position=Vector2(20,16);title.add_theme_font_size_override('font_size',24);root.add_child(title)
 var angles=[Vector3(.07,.055,.31),Vector3(.27,.04,.16),Vector3(-.23,.04,.17)]
 for i in angles.size():
  v.enter(0)
  camera.position=v.weapon.to_global(angles[i]);camera.look_at(v.weapon.to_global(Vector3(0,-.012,0)),v.weapon.global_basis.y)
  fill.position=camera.position
  title.text='DAGGER / RIGHT THUMB / CLOSE-UP %d / software fixture'%(i+1)
  for warm in 4:await process_frame;await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(output+'/thumb-%d.png'%i)
 print('THUMB_CAPTURE=',angles.size(),' IK_FAILURES=',v.solver_failures)
 var ok=v.failure.is_empty() and v.solver_failures.is_empty()
 world.queue_free();await process_frame;quit(0 if ok else 1)

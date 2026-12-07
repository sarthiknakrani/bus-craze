extends SceneTree
const PassengerScene = preload("res://scenes/characters/passenger_3d.tscn")
func _init():
    var subvp = SubViewport.new()
    subvp.size = Vector2i(192, 192)
    subvp.transparent_bg = true
    subvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(subvp)

    var env_node = WorldEnvironment.new()
    var env = Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0, 0, 0, 0)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("e2e8f0")
    env.ambient_light_energy = 0.65
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env_node.environment = env
    subvp.add_child(env_node)

    var sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-65.0, 35.0, 0.0)
    sun.light_color = Color("fffaf0")
    sun.light_energy = 1.35
    subvp.add_child(sun)

    var cam = Camera3D.new()
    cam.projection = Camera3D.PROJECTION_ORTHOGONAL
    cam.size = 1.6
    cam.position = Vector3(0.0, 0.6, 1.0)
    cam.rotation_degrees = Vector3(-65.0, 0.0, 0.0)
    subvp.add_child(cam)

    var p = PassengerScene.instantiate()
    subvp.add_child(p)
    p.call("set_passenger_color", "red")
    p.call("play_run")
    var ap: AnimationPlayer = p.get_node_or_null("AnimationPlayer")
    if ap: ap.seek(0.12)

    for f in 4:
        await process_frame

    var img = subvp.get_texture().get_image()
    img.save_png("test_calib.png")
    quit(0)

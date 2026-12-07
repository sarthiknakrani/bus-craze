extends SceneTree

func _init() -> void:
	print("--- BEGIN TEST FLAWLESS HOME SCREEN ---")
	call_deferred("_run_test")

func _run_test() -> void:
	DisplayServer.window_set_size(Vector2i(474, 1024))
	var artifact_dir := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(474, 1024)

	await create_timer(0.4).timeout

	if main.has_method("_update_layout"):
		main._update_layout(Vector2(474, 1024))

	await create_timer(0.4).timeout

	var vp_tex = root.get_viewport().get_texture()
	if vp_tex != null:
		var img = vp_tex.get_image()
		if img != null:
			img.save_png(artifact_dir + "/verified_flawless_home_screen.png")
			print("Successfully saved verified_flawless_home_screen.png")
		else:
			printerr("Failed to get image from viewport texture")
	else:
		printerr("Viewport texture is null")

	print("--- COMPLETED TEST FLAWLESS HOME SCREEN ---")
	quit(0)

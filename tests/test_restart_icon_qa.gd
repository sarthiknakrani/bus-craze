extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	print("--- BEGIN TEST RESTART ICON QA ---")
	call_deferred("_run_qa")

func _run_qa() -> void:
	DisplayServer.window_set_size(Vector2i(474, 1024))
	var artifact_dir := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

	var scene: Node2D = CarJamLevelScene.instantiate()
	root.add_child(scene)
	root.size = Vector2i(474, 1024)

	await create_timer(0.6).timeout

	# Find BtnRestart
	var btn_restart = scene.find_child("BtnRestart", true, false)
	print("BtnRestart found:", btn_restart != null)
	assert(btn_restart != null, "BtnRestart must exist in level HUD!")

	if btn_restart is TextureButton:
		var tex = btn_restart.texture_normal
		print("BtnRestart texture:", tex.resource_path if tex else "null")
		assert(tex != null, "BtnRestart texture must not be null!")

	var vp_tex = root.get_viewport().get_texture()
	if vp_tex != null:
		var img = vp_tex.get_image()
		if img != null:
			img.save_png(artifact_dir + "/gameplay_top_bar_new_restart_icon.png")
			print("Saved gameplay_top_bar_new_restart_icon.png")

	print("--- RESTART ICON QA PASSED ---")
	quit(0)

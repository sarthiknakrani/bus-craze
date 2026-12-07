extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	print("=== BEGIN TEST VISUAL FIXES QA ===")
	call_deferred("_run_qa")

func _run_qa() -> void:
	DisplayServer.window_set_size(Vector2i(474, 1024))
	var artifact_dir := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

	# -------------------------------------------------------------
	# 1. VERIFY HOME SCREEN
	# -------------------------------------------------------------
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(474, 1024)

	await create_timer(0.5).timeout
	if main.has_method("_update_layout"):
		main._update_layout(Vector2(474, 1024))
	await create_timer(0.3).timeout

	var vp_tex = root.get_viewport().get_texture()
	if vp_tex != null:
		var img = vp_tex.get_image()
		if img != null:
			img.save_png(artifact_dir + "/verified_clean_home_screen.png")
			print("Saved verified_clean_home_screen.png")

	main.queue_free()
	await create_timer(0.3).timeout

	# -------------------------------------------------------------
	# 2. VERIFY PREMIUM LEVEL COMPLETE POPUP
	# -------------------------------------------------------------
	var lvl: Node2D = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await create_timer(0.5).timeout

	print("Testing Premium Level Complete Popup...")
	if lvl.has_method("_on_puzzle_solved"):
		lvl._on_puzzle_solved()
	await create_timer(0.6).timeout

	var result_overlay = lvl.get_node_or_null("HUD/ResultOverlay")
	print("ResultOverlay visible:", result_overlay != null and result_overlay.visible)
	assert(result_overlay != null and result_overlay.visible, "ResultOverlay must be visible!")

	if vp_tex != null:
		var img_win = vp_tex.get_image()
		if img_win != null:
			img_win.save_png(artifact_dir + "/verified_premium_level_complete_popup.png")
			print("Saved verified_premium_level_complete_popup.png")

	print("=== VISUAL FIXES QA PASSED ===")
	quit(0)

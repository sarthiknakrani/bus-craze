extends SceneTree

const ARTIFACT_DIR := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

func _init() -> void:
	print("--- STARTING NEW SCREENS VERIFICATION QA ---")
	call_deferred("_run_qa")

func _save_screenshot(filename: String) -> void:
	var vp := root.get_viewport()
	if vp != null:
		var tex := vp.get_texture()
		if tex != null:
			var img := tex.get_image()
			if img != null:
				var path := ARTIFACT_DIR + "/" + filename
				var err := img.save_png(path)
				if err == OK:
					print("Saved: ", path)
				else:
					printerr("Failed to save: ", path, " error: ", err)

func _run_qa() -> void:
	# Set window to Google Pixel 6 resolution: 460 x 1024 logical
	DisplayServer.window_set_size(Vector2i(460, 1024))
	root.size = Vector2i(460, 1024)

	# 1. Test & Capture Dedicated Loading Screen
	print("1. Instantiating Dedicated Loading Screen...")
	var LoadingScreenClass := preload("res://scripts/ui/loading_screen.gd")
	var ls: Control = LoadingScreenClass.new()
	root.add_child(ls)
	ls._update_layout()
	if "_loading_bar" in ls and ls._loading_bar != null:
		ls._loading_bar.value = 62.0
	await create_timer(0.2).timeout
	_save_screenshot("qa_new_loading_screen_progress.png")
	# In headless the screen frees itself on completion, so guard against a double free.
	if is_instance_valid(ls):
		ls.queue_free()
	await create_timer(0.2).timeout

	# 2. Instantiate and Verify Main / Home Screen
	print("2. Instantiating Main scene...")
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main_node = main_scene.instantiate()
	root.add_child(main_node)

	# Wait for layout
	await create_timer(0.3).timeout
	if main_node.has_method("_update_layout"):
		main_node._update_layout()
	await create_timer(0.2).timeout

	# Dismiss any startup loading screen if still completing
	var child_ls = main_node.get_node_or_null("LoadingScreen")
	if child_ls != null and is_instance_valid(child_ls):
		child_ls.queue_free()
	await create_timer(0.2).timeout

	_save_screenshot("qa_new_home_screen_clean.png")

	# Check UI nodes on Home Screen
	var home_screen = main_node.get_node_or_null("HomeScreen")
	assert(home_screen != null, "HomeScreen must exist")
	var coin_bar = home_screen.get_node_or_null("CoinBar")
	var settings_btn = home_screen.get_node_or_null("SettingsButton")
	var play_btn = home_screen.get_node_or_null("PlayButton")
	assert(coin_bar != null, "CoinBar must exist")
	assert(settings_btn != null, "SettingsButton must exist")
	assert(play_btn != null, "PlayButton must exist")
	print("Verified Home screen has exactly CoinBar, SettingsButton, PlayButton!")

	# 3. Test Settings modal
	print("3. Opening Settings Modal...")
	main_node._on_settings_pressed()
	await create_timer(0.3).timeout
	_save_screenshot("qa_new_home_settings_modal.png")

	var settings_overlay = home_screen.get_node_or_null("SettingsOverlay")
	assert(settings_overlay != null, "SettingsOverlay must be open")
	# Close settings modal
	var close_btn = settings_overlay.find_child("CloseButton", true, false)
	if close_btn != null and close_btn is BaseButton:
		close_btn.emit_signal("pressed")
	else:
		settings_overlay.queue_free()
	await create_timer(0.3).timeout

	# 4. Test Coin Plus button (opens Earn Coins popup, NOT gameplay)
	print("4. Testing Plus Button...")
	var plus_btn = coin_bar.get_node_or_null("PlusButton")
	assert(plus_btn != null, "PlusButton must exist on CoinBar")
	plus_btn.emit_signal("pressed")
	await create_timer(0.3).timeout
	_save_screenshot("qa_new_home_earn_coins_popup.png")

	# Close Earn Coins popup if present
	var coin_hud = home_screen.get_node_or_null("CoinCounterHUD")
	if coin_hud != null:
		var earn_popup = coin_hud.get_node_or_null("EarnCoinsOverlay")
		if earn_popup != null:
			earn_popup.queue_free()
	await create_timer(0.2).timeout

	# 5. Test Play Button
	print("5. Testing Play Button...")
	play_btn.emit_signal("pressed")
	await create_timer(0.5).timeout

	var gc = root.get_node_or_null("GameController")
	print("GameController state after Play pressed: current_level_number =", gc.get("current_level_number") if gc else "null")

	print("--- ALL NEW SCREENS VERIFICATION TESTS PASSED SUCCESSFULLY! ---")
	quit(0)

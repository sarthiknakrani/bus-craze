extends SceneTree

func _init() -> void:
	print("--- BEGIN TEST UI REVISIONS QA ---")
	call_deferred("_run_qa")

func _run_qa() -> void:
	DisplayServer.window_set_size(Vector2i(474, 1024))
	var artifact_dir := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

	# 1. Instantiate Main scene
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(474, 1024)

	await create_timer(0.4).timeout

	# Force layout update for 474x1024
	if main.has_method("_update_layout"):
		main._update_layout(Vector2(474, 1024))

	await create_timer(0.3).timeout

	# Check home screen buttons
	var coin_bar = main.get_node_or_null("HomeScreen/CoinBar")
	var settings_btn = main.get_node_or_null("HomeScreen/SettingsButton")
	var play_btn = main.get_node_or_null("HomeScreen/PlayButton")

	print("CoinBar exists:", coin_bar != null, "size:", coin_bar.size if coin_bar else Vector2.ZERO)
	print("SettingsButton exists:", settings_btn != null, "size:", settings_btn.size if settings_btn else Vector2.ZERO)
	print("PlayButton exists:", play_btn != null, "size:", play_btn.size if play_btn else Vector2.ZERO, "modulate.a:", play_btn.modulate.a if play_btn else 0.0)

	assert(coin_bar != null and abs(coin_bar.size.x - 175.5) < 1.0, "CoinBar must be 75% size (175.5)")
	assert(settings_btn != null and abs(settings_btn.size.x - 64.5) < 1.0, "SettingsButton must be 75% size (64.5)")
	assert(play_btn != null and abs(play_btn.size.x - 218.25) < 1.0, "PlayButton must be 75% size (218.25)")
	assert(play_btn.modulate.a > 0.99, "PlayButton must be fully visible!")

	if DisplayServer.get_name() != "headless":
		var vp_tex = root.get_viewport().get_texture()
		if vp_tex != null:
			var img = vp_tex.get_image()
			if img != null:
				img.save_png(artifact_dir + "/home_screen_75pct_scaled.png")
				print("Saved home_screen_75pct_scaled.png")

	# 2. Test Settings Modal & Toggle
	if main.has_method("_show_settings_overlay"):
		main._show_settings_overlay()
	await create_timer(0.5).timeout

	var settings_overlay = main.get_node_or_null("HomeScreen/SettingsOverlay")
	print("SettingsOverlay exists:", settings_overlay != null)
	assert(settings_overlay != null, "SettingsOverlay must exist!")

	var version_footer = settings_overlay.find_child("VersionFooter", true, false)
	print("VersionFooter exists (MUST BE FALSE):", version_footer != null)
	assert(version_footer == null, "VersionFooter must be removed!")

	# Check smooth toggle components
	var toggles_vbox = settings_overlay.find_child("TogglesVBox", true, false)
	if toggles_vbox != null:
		for row in toggles_vbox.get_children():
			var toggle_ctrl = row.find_child("TrackOff", true, false)
			print("Found toggle track_off:", toggle_ctrl != null)
			assert(toggle_ctrl != null, "Toggle must have track_off!")

	if DisplayServer.get_name() != "headless":
		var vp_tex2 = root.get_viewport().get_texture()
		if vp_tex2 != null:
			var img2 = vp_tex2.get_image()
			if img2 != null:
				img2.save_png(artifact_dir + "/settings_modal_no_version_smooth_toggle.png")
				print("Saved settings_modal_no_version_smooth_toggle.png")

	# Dismiss settings overlay
	var scrim = settings_overlay.get_node_or_null("Scrim")
	if scrim != null:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		scrim.gui_input.emit(ev)
	await create_timer(0.4).timeout

	# 3. Test Earn Coins Popup
	var coin_hud = main.get_node_or_null("HomeScreen/CoinCounterHUD")
	if coin_hud != null and coin_hud.has_method("show_earn_coins_popup"):
		coin_hud.show_earn_coins_popup()
	await create_timer(0.5).timeout

	# Verify Earn Coins Popup
	var earn_popup = root.find_child("EarnCoinsPopup", true, false)
	print("EarnCoinsPopup exists:", earn_popup != null)
	assert(earn_popup != null, "EarnCoinsPopup must exist!")

	var card = earn_popup.find_child("Card", true, false)
	var act_btn = earn_popup.find_child("ActionButton", true, false)
	print("Card exists:", card != null)
	print("ActionButton exists:", act_btn != null)
	assert(card != null, "Popup Card must exist!")
	assert(act_btn != null, "Popup ActionButton must exist!")
	assert(act_btn is TextureButton, "ActionButton must be a clay TextureButton!")

	var card_gloss = earn_popup.find_child("GlossPanel", true, false)
	print("Card gloss exists (MUST BE FALSE):", card_gloss != null)
	assert(card_gloss == null, "Harsh card gloss must be removed!")

	if DisplayServer.get_name() != "headless":
		var vp_tex3 = root.get_viewport().get_texture()
		if vp_tex3 != null:
			var img3 = vp_tex3.get_image()
			if img3 != null:
				img3.save_png(artifact_dir + "/earn_coins_smooth_clay_popup.png")
				print("Saved earn_coins_smooth_clay_popup.png")

	print("--- ALL UI REVISIONS VERIFIED SUCCESSFULLY ---")
	quit(0)

extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("--- TESTING UNLOCK SLOT DIALOG ---")
	var dlg = UnlockSlotDialog.new(5, 3, 100)
	root.add_child(dlg)
	
	await create_timer(0.35).timeout
	
	# Verify node properties
	assert(dlg._panel != null, "Panel must exist")
	assert(dlg._panel.scale.is_equal_approx(Vector2.ONE), "Panel scaled to 1.0 via pop animation")
	assert(dlg._panel.modulate.a > 0.95, "Panel opacity faded in")
	assert(dlg._backdrop.modulate.a > 0.95, "Backdrop opacity faded in")
	
	# Verify clean coin texture
	var icon = dlg._panel.find_child("icon_coin_gold", true, false)
	# Find TextureRect inside price_hbox
	var price_hbox = dlg._panel.find_children("", "HBoxContainer", true, false)
	var found_coin: TextureRect = null
	for h in price_hbox:
		for c in h.get_children():
			if c is TextureRect:
				found_coin = c
				break
	assert(found_coin != null, "Coin TextureRect found")
	assert(found_coin.texture != null, "Coin texture loaded")
	print("Coin texture path: ", found_coin.texture.resource_path)
	assert(found_coin.texture.resource_path.ends_with("icon_coin_gold.png") or found_coin.texture.resource_path.ends_with("gold_coin_only.png"), "Clean coin texture used")
	
	print("[PASS] UnlockSlotDialog visual & animation checks passed successfully!")
	quit(0)

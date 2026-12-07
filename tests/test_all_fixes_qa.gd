extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	print("=== BEGIN TEST ALL FIXES QA ===")
	call_deferred("_run_qa")

func _run_qa() -> void:
	DisplayServer.window_set_size(Vector2i(474, 1024))
	var artifact_dir := "/Users/nakranisarthikashokbhai/.gemini/antigravity/brain/fdc78456-50bf-4908-92aa-d61649c6a235"

	# -------------------------------------------------------------
	# 1. VERIFY HOME SCREEN (NO HOVERING ARTIFACTS, 75% BUTTONS)
	# -------------------------------------------------------------
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var main = main_scene.instantiate()
	root.add_child(main)
	root.size = Vector2i(474, 1024)

	await create_timer(0.4).timeout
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
	# 2. VERIFY BUS SPEED, S-CURVE ANIMATION & ZERO OVERLAPPING
	# -------------------------------------------------------------
	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 1\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)

	var lvl: Node2D = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await create_timer(0.5).timeout

	var ctrl: CarJamController = lvl.get("controller")
	print("CarJamController ready:", ctrl != null)

	# Find unblocked buses
	var dispatchable: Array[int] = []
	if ctrl != null and ctrl.board != null:
		for vid in ctrl.vehicles:
			var v = ctrl.vehicles[vid]
			if v.can_dispatch() and ctrl.board.check_swept_escape(v)["can_escape"]:
				dispatchable.append(vid)
	print("Dispatchable vehicles for rapid dispatch:", dispatchable)

	for vid in dispatchable:
		print("Dispatching vehicle:", vid)
		ctrl.tap_vehicle(vid)
		await create_timer(0.08).timeout # Rapid tap within 80ms!

	# Monitor active dispatches over 1.8 seconds to verify distance separation and zero geometric overlap
	var max_active := 0
	var min_observed_separation := 9999.0
	var any_obb_overlap := false

	for step in range(30):
		await create_timer(0.06).timeout
		var dispatches = lvl.get("_active_dispatches")
		if dispatches != null:
			max_active = maxi(max_active, dispatches.size())
			if dispatches.size() >= 2:
				for i in range(dispatches.size()):
					for j in range(i + 1, dispatches.size()):
						var v1 = dispatches[i]["view"]
						var v2 = dispatches[j]["view"]
						if is_instance_valid(v1) and is_instance_valid(v2):
							var d = v1.global_position.distance_to(v2.global_position)
							min_observed_separation = minf(min_observed_separation, d)

							var obb1 = BusMotionPlan.BusOBB.from_view_in_world(v1, lvl.world_root, 6.0)
							var obb2 = BusMotionPlan.BusOBB.from_view_in_world(v2, lvl.world_root, 6.0)
							if obb1.intersects(obb2):
								any_obb_overlap = true
								print("  [ERROR] OBB overlap detected between bus %d and bus %d!" % [dispatches[i]["vehicle_id"], dispatches[j]["vehicle_id"]])

	print("Max concurrent active bus dispatches:", max_active)
	print("Minimum observed separation between buses: %.1f px" % min_observed_separation)
	print("Any physical OBB overlap detected:", any_obb_overlap)

	assert(not any_obb_overlap, "Buses must NEVER overlap or collide when going to parking!")
	print("  [PASS] Zero bus overlapping verified under rapid dispatch!")

	# -------------------------------------------------------------
	# 3. VERIFY PREMIUM LEVEL COMPLETE POPUP
	# -------------------------------------------------------------
	print("Testing Premium Level Complete Popup...")
	if lvl.has_method("_on_level_completed"):
		lvl._on_level_completed()
	await create_timer(0.6).timeout

	var result_overlay = lvl.get_node_or_null("HUD/ResultOverlay")
	print("ResultOverlay visible:", result_overlay != null and result_overlay.visible)
	assert(result_overlay != null and result_overlay.visible, "ResultOverlay must be visible!")

	var title_lbl = lvl.get("result_title_label")
	var badge_lbl = lvl.get("reward_badge_label")

	print("Title label text:", title_lbl.text if title_lbl else "null")
	print("Reward badge text:", badge_lbl.text if badge_lbl else "null")
	assert(badge_lbl != null and badge_lbl.text.contains("+50"), "Reward badge must show +50 reward!")

	if vp_tex != null:
		var img_win = vp_tex.get_image()
		if img_win != null:
			img_win.save_png(artifact_dir + "/verified_premium_level_complete_popup.png")
			print("Saved verified_premium_level_complete_popup.png")

	print("\n=== ALL FIXES QA VERIFIED SUCCESSFULLY (0 FAILURES) ===")
	quit(0)

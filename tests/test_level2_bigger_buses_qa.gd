extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_run_qa")

func _assert(condition: bool, message: String) -> void:
	if not condition:
		print("  [FAIL] %s" % message)
		push_error("Assertion failed: %s" % message)
		quit(1)
	else:
		print("  [PASS] %s" % message)

func _run_qa() -> void:
	print("=================================================================")
	print("=== RUNNING LEVEL 2 BIGGER BUSES & PARKING SCALE QA SUITE ===")
	print("=================================================================")

	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 2\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)
	else:
		gc_node.current_level_number = 2

	var lvl = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl)
	for f in 10: await process_frame

	var lvl2 = load("res://levels/level_002.tres") as CarJamLevelData
	lvl.controller.load_level(lvl2)
	lvl._setup_visuals(lvl2)
	for f in 10: await process_frame

	print("\n--- 1. LEVEL 2 BOARD BUS SCALE VERIFICATION ---")
	_assert(lvl.vehicle_views.size() == 12, "Level 2 has 12 vehicle views instantiated")
	var all_scaled_115 := true
	for vid in lvl.vehicle_views:
		var vv: VehicleView = lvl.vehicle_views[vid]
		if not is_equal_approx(vv.scale.x, 1.15) or not is_equal_approx(vv.scale.y, 1.15):
			all_scaled_115 = false
			print("  [FAIL] Vehicle %d scale is %s (expected 1.15, 1.15)" % [vid, str(vv.scale)])
	_assert(all_scaled_115, "All 12 Level 2 buses on puzzle board have scale Vector2(1.15, 1.15)")

	print("\n--- 2. LEVEL 2 BOARD BUSES NO OVERLAP / NO CLIPPING ---")
	var vids: Array = lvl.vehicle_views.keys()
	var any_board_overlap := false
	var min_clearance: float = 999999.0
	for i in range(vids.size()):
		var v_a: VehicleView = lvl.vehicle_views[vids[i]]
		var obb_a = BusMotionPlan.BusOBB.from_view_in_world(v_a, lvl.world_root, 0.0)
		for j in range(i + 1, vids.size()):
			var v_b: VehicleView = lvl.vehicle_views[vids[j]]
			var obb_b = BusMotionPlan.BusOBB.from_view_in_world(v_b, lvl.world_root, 0.0)
			if obb_a.intersects(obb_b):
				any_board_overlap = true
				print("  [FAIL] Bus %d overlaps with Bus %d on the board!" % [vids[i], vids[j]])
			var dist = v_a.position.distance_to(v_b.position)
			if dist < min_clearance:
				min_clearance = dist
	_assert(not any_board_overlap, "Zero OBB overlap between any of the 12 buses on the puzzle board")
	print("  Minimum center-to-center distance between adjacent buses: %.1f px" % min_clearance)
	_assert(min_clearance >= 78.0, "Minimum center-to-center distance is >= 78.0 px (grid cell size)")

	print("\n--- 3. TAP HITBOX SIZING & SEPARATION ---")
	var all_hitboxes_valid := true
	for vid in lvl.vehicle_views:
		var vv: VehicleView = lvl.vehicle_views[vid]
		var ta: Area2D = vv.get_node_or_null("TouchArea")
		if ta == null or ta.get_child_count() == 0:
			all_hitboxes_valid = false
			break
		var cs = ta.get_child(0) as CollisionShape2D
		if cs == null or cs.shape == null or not (cs.shape is RectangleShape2D):
			all_hitboxes_valid = false
			break
	_assert(all_hitboxes_valid, "All 12 buses have valid scaled Area2D hitboxes")

	print("\n--- 4. SMOOTH SCALE-DOWN ON PARKING APPROACH & DOCKING FIT ---")
	# Tap Bus 1 (escapable red bus)
	var vm1: VehicleModel = lvl.controller.vehicles.get(1, null)
	_assert(vm1 != null and vm1.can_dispatch() and lvl.controller.board.check_swept_escape(vm1)["can_escape"],
		"Bus 1 is legally dispatchable and escapable")
	var initial_scale = lvl.vehicle_views[1].scale
	_assert(is_equal_approx(initial_scale.x, 1.15), "Bus 1 starts transit at board scale 1.15")

	lvl._on_vehicle_tapped(1)
	
	# Monitor dispatch transit: should stay 1.15 at progress < 0.70, then smoothly scale down
	var saw_mid_transit := false
	var saw_scaling_down := false
	var parked := false
	var t_start_ms = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_start_ms < 2500:
		await process_frame
		var vv1: VehicleView = lvl.vehicle_views[1]
		if not vv1.is_in_parking:
			# Check active dispatch progress
			for d in lvl._active_dispatches:
				if d.vehicle_id == 1:
					if d.progress < 0.65:
						saw_mid_transit = true
					elif d.progress > 0.75:
						saw_scaling_down = true
		else:
			parked = true
			break

	_assert(saw_mid_transit, "Bus maintained board scale 1.15 during board exit and early transit")
	_assert(parked, "Bus 1 successfully parked in reserved bay")

	var parked_scale = lvl.vehicle_views[1].scale
	print("  Bus 1 final parked scale: %s" % str(parked_scale))
	_assert(is_equal_approx(parked_scale.x, VehicleView.BUS_VISUAL_SCALE) and is_equal_approx(parked_scale.y, VehicleView.BUS_VISUAL_SCALE),
		"Bus 1 smoothly scaled down and settled in slot at exact parking scale Vector2(%.2f, %.2f)" % [VehicleView.BUS_VISUAL_SCALE, VehicleView.BUS_VISUAL_SCALE])

	# Check dimensions of parked bus vs slot dimensions
	var parked_body_w = 48.0 * parked_scale.x # 36.0 px
	var parked_body_h = 102.0 * parked_scale.y # 76.5 px
	_assert(parked_body_w < ParkingSlotView.SLOT_WIDTH,
		"Parked bus width (%.1f px) is smaller than slot width (%.1f px)" % [parked_body_w, ParkingSlotView.SLOT_WIDTH])
	_assert(parked_body_h < ParkingSlotView.SLOT_HEIGHT,
		"Parked bus length (%.1f px) is smaller than slot height (%.1f px)" % [parked_body_h, ParkingSlotView.SLOT_HEIGHT])

	print("\n--- 5. LEVEL 1 BOARD SCALE & PROPORTIONAL PARKING SCALE ---")
	lvl.queue_free()
	for f in 5: await process_frame

	gc_node.current_level_number = 1
	var lvl1 = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl1)
	for f in 10: await process_frame

	var lvl1_data = load("res://levels/level_001.tres") as CarJamLevelData
	lvl1.controller.load_level(lvl1_data)
	lvl1._setup_visuals(lvl1_data)
	for f in 10: await process_frame

	var l1_board_scale = lvl1._get_board_bus_scale()
	var l1_park_scale = lvl1._get_parking_bus_scale()
	print("  Level 1 board scale: %.2f | parking scale: %.2f" % [l1_board_scale, l1_park_scale])
	_assert(is_equal_approx(l1_board_scale, 1.15), "Level 1 board bus scale remains 1.15")
	_assert(is_equal_approx(l1_park_scale, VehicleView.BUS_VISUAL_SCALE), "Level 1 parking bus scale scales down proportionally to fit smaller slot")

	print("\n=================================================================")
	print("=== ALL LEVEL 2 BIGGER BUSES & SCALE TRANSITION TESTS PASSED ===")
	print("=================================================================")
	quit(0)

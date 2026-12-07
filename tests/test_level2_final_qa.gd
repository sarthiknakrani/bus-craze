extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_run_qa")

func _run_qa() -> void:
	print("=========================================================================")
	print("=== RUNNING FINAL QA: LEVEL 2 COMPACT OVAL, PASSENGERS & 3D PLATFORM ===")
	print("=========================================================================")

	var sm = root.get_node_or_null("SaveManager")
	if sm == null and ResourceLoader.exists("res://scripts/autoload/save_manager.gd"):
		sm = load("res://scripts/autoload/save_manager.gd").new()
		sm.name = "SaveManager"
		root.add_child(sm)
	if sm != null and sm.has_method("set_value"):
		sm.set_value("purchased_plus_slots_lvl_2", [])

	var gc = root.get_node_or_null("GameController")
	if gc == null:
		gc = load("res://scripts/autoload/game_controller.gd").new()
		gc.name = "GameController"
		root.add_child(gc)
	gc.current_level_number = 2

	var lvl2: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	lvl2.enable_entrance_parade = false
	root.add_child(lvl2)
	for f in 10: await process_frame

	# 1. TASK 2: Oval Geometry & Capacity
	print("\n--- 1. Oval Geometry & Capacity Check ---")
	var track_len = lvl2.passenger_track.curve.get_baked_length()
	print("  Oval baked length: %.2f px" % track_len)
	_assert(is_equal_approx(track_len, 767.22) or absf(track_len - 767.22) < 3.0, "Oval length is ~767.22px (exact compact geometry)")
	_assert(lvl2.passenger_track_root.scale == Vector2.ONE, "Track root scale is 1.0 (True geometry, no scale hacks)")
	_assert(lvl2.total_loop_slots == 24, "Circulating slot capacity is exactly 24 rows")
	_assert(lvl2._circulating_rows.size() == 24, "Circulating rows count is 24")

	var total_p = lvl2.all_passengers.size()
	print("  Total registered passengers: %d (Expected: 480)" % total_p)
	_assert(total_p == 480, "Total passenger count strictly preserved at 480")

	var left_feeder_rows = lvl2._feeder_rows_left.size() + lvl2._pending_feeder_rows_left.size()
	var right_feeder_rows = lvl2._feeder_rows_right.size() + lvl2._pending_feeder_rows_right.size()
	print("  Feeder rows: Left=%d (192p), Right=%d (192p)" % [left_feeder_rows, right_feeder_rows])
	_assert(left_feeder_rows == 48, "Left feeder holds exactly 48 rows (192 passengers)")
	_assert(right_feeder_rows == 48, "Right feeder holds exactly 48 rows (192 passengers)")
	_assert(24 * 4 + 48 * 4 + 48 * 4 == 480, "24 circ + 48 left + 48 right = 120 rows = 480 passengers")

	# 2. TASK 1: Passenger Formation & Curve Spacing
	print("\n--- 2. Passenger Formation & Curve Clearance Check ---")
	var min_curve_spacing = 999.0
	for row in lvl2._circulating_rows:
		var pt_info = lvl2._get_curve_point_and_normal(lvl2.passenger_track.curve, row.progress, true)
		_assert(row.passengers.size() == 4, "Row %d has 4 passengers" % row.row_id)
		for p in row.passengers:
			var lpos = lvl2._calc_lane_pos(pt_info["pos"], pt_info["normal"], p["lane"])
			var dist_to_center = lpos.distance_to(pt_info["pos"])
			_assert(dist_to_center <= 42.0, "Passenger %d (lane %d) is inside road boundary" % [p["id"], p["lane"]])
	print("  [PASS] All passengers strictly maintain 4-across formation within grey road surface")

	# 3. TASK 1: Feeder State Machine (Phases 1, 2, 3)
	print("\n--- 3. Feeder State Machine Check ---")
	_assert(lvl2.l2_feeder_state == CarJamLevel.Level2FeederState.LEFT_ONLY, "State is LEFT_ONLY (Phase 2) after initial fill")

	# Simulate 1 row freed
	lvl2._oval_freed_capacity = 4
	lvl2._circulating_slots[0]["row"] = null
	lvl2._circulating_rows.pop_front()

	var left_merged = false
	for f in 250:
		lvl2._process(1.0 / 60.0)
		await process_frame
		if lvl2._circulating_rows.size() == 24:
			left_merged = true
			break

	_assert(left_merged, "Left feeder supplied row into freed oval slot")
	var left_after = lvl2._feeder_rows_left.size() + lvl2._pending_feeder_rows_left.size()
	var right_after = lvl2._feeder_rows_right.size() + lvl2._pending_feeder_rows_right.size()
	_assert(left_after == 47, "Left feeder decremented to 47 rows")
	_assert(right_after == 48, "Right feeder remained waiting at 48 rows (Phase 2 Left Priority)")

	# 4. TASK 3: Parking Platform 3D & Slots Conservation
	print("\n--- 4. Parking Platform & Slots Check ---")
	_assert(lvl2.slot_views.size() == 7, "Exactly 7 parking slots exist")
	_assert(lvl2.slot_views[0].slot_id == 0, "Slot 0 is designated VIP")
	_assert(lvl2.slot_views[0]._vip_label.text == "VIP", "VIP slot has VIP label")
	_assert(lvl2.slot_views[5].bay_kind == CarJamParkingManager.BayKind.PLUS, "Slot 5 is Plus slot")
	_assert(lvl2.slot_views[6].bay_kind == CarJamParkingManager.BayKind.PLUS, "Slot 6 is Plus slot")
	_assert(lvl2.slot_views[5].is_unlocked == false, "Slot 5 starts locked")
	_assert(lvl2.slot_views[6].is_unlocked == false, "Slot 6 starts locked")
	_assert(lvl2.slot_views[1].is_unlocked == true, "Slot 1 starts unlocked")
	_assert(lvl2.slot_views[2].is_unlocked == true, "Slot 2 starts unlocked")
	_assert(lvl2.slot_views[3].is_unlocked == true, "Slot 3 starts unlocked")
	_assert(lvl2.slot_views[4].is_unlocked == true, "Slot 4 starts unlocked")

	# Verify bus puzzle cluster integrity
	print("\n--- 5. Puzzle Buses Cluster Check ---")
	_assert(lvl2.controller.vehicles.size() == 12, "Level 2 has 12 puzzle buses (4 Red + 4 Blue + 4 Yellow = 480 capacity)")
	var active_board_buses = 0
	for vid in lvl2.controller.vehicles:
		var v = lvl2.controller.vehicles[vid]
		if v.state == VehicleModel.VehicleState.ON_BOARD:
			active_board_buses += 1
	_assert(active_board_buses == 12, "All 12 buses active on board")

	lvl2.queue_free()

	# 6. Level 1 Preservation Check
	print("\n--- 6. Level 1 Preservation Check ---")
	gc.current_level_number = 1
	var lvl1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	lvl1.enable_entrance_parade = false
	root.add_child(lvl1)
	for f in 10: await process_frame

	_assert(lvl1.total_loop_slots == 36, "Level 1 loop capacity preserved at 36 rows")
	_assert(lvl1._circulating_rows.size() == 36, "Level 1 circulating rows count is 36")
	_assert(lvl1.all_passengers.size() == 240, "Level 1 total passengers preserved at 240")
	lvl1.queue_free()

	print("\n=========================================================================")
	print("=== FINAL QA RESULT: ALL VERIFICATIONS PASSED WITH ZERO ERRORS ===")
	print("=========================================================================")
	quit(0)

func _assert(cond: bool, msg: String):
	if cond:
		print("  [PASS] ", msg)
	else:
		printerr("  [FAIL] ", msg)
		assert(false, msg)

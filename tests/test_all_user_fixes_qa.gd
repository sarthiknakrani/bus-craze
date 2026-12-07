extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

var total_passed: int = 0
var total_failed: int = 0

func _assert(cond: bool, test_name: String, details: String = "") -> void:
	if cond:
		total_passed += 1
		print("  [PASS] %s %s" % [test_name, ("(%s)" % details) if details != "" else ""])
	else:
		total_failed += 1
		printerr("  [FAIL] %s -> %s" % [test_name, details])

func _init() -> void:
	call_deferred("_run_qa")

func _run_qa() -> void:
	print("=========================================================================")
	print("=== RUNNING QA FOR POPUP, REMOVED TRANSITIONS, & BUS SPACING/MOVEMENT ===")
	print("=========================================================================\n")

	# -----------------------------------------------------------------
	# 1. VERIFY TRANSACTION/TRANSITION SCREENS REMOVED FROM ENTIRE GAME
	# -----------------------------------------------------------------
	print("--- 1. Transaction / Transition Screens Removal Check ---")
	var gc = root.get_node_or_null("GameController")
	_assert(gc != null, "1a. GameController autoload exists")
	_assert(not ("_is_transitioning" in gc), "1b. GameController has no _is_transitioning lock")
	var has_trans_file = FileAccess.file_exists("res://scripts/ui/clay_transition_screen.gd")
	_assert(not has_trans_file, "1c. clay_transition_screen.gd successfully removed")

	# -----------------------------------------------------------------
	# 2. VERIFY LEVEL 2 BUS SPACING (TIGHT CLUSTER, GAPS ~7-9px, NO OVERLAPS)
	# -----------------------------------------------------------------
	print("\n--- 2. Level 2 Bus Arrangement & Tighter Spaces Check ---")
	if gc != null: gc.current_level_number = 2
	var lvl2: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl2)
	for f in 10: await process_frame

	var l2_cell_sz: float = lvl2._get_current_cell_size()
	_assert(l2_cell_sz >= 61.0 and l2_cell_sz <= 63.0, "2a. Level 2 cell size tightened to ~62px", "Actual=%.1f" % l2_cell_sz)

	var l2_boxes := []
	for vd in lvl2.controller.level_data.vehicles:
		var vv = lvl2.vehicle_views[vd.id]
		var is_v: bool = (vd.direction == CarJamVehicleData.Direction.UP or vd.direction == CarJamVehicleData.Direction.DOWN)
		var bus_w: float = (48.0 if is_v else 102.0) * vv.scale.x
		var bus_h: float = (102.0 if is_v else 46.0) * vv.scale.y
		var r = Rect2(vv.position - Vector2(bus_w, bus_h) * 0.5, Vector2(bus_w, bus_h))
		l2_boxes.append({"id": vd.id, "rect": r, "pos": vv.position})

	var l2_min_gap: float = 999.0
	var l2_overlaps: int = 0
	for i in range(l2_boxes.size()):
		for j in range(i + 1, l2_boxes.size()):
			var r1: Rect2 = l2_boxes[i]["rect"]
			var r2: Rect2 = l2_boxes[j]["rect"]
			if r1.intersects(r2):
				l2_overlaps += 1
			else:
				var dx = maxf(0.0, maxf(r1.position.x - r2.end.x, r2.position.x - r1.end.x))
				var dy = maxf(0.0, maxf(r1.position.y - r2.end.y, r2.position.y - r1.end.y))
				var gap = sqrt(dx*dx + dy*dy)
				if gap < l2_min_gap: l2_min_gap = gap

	_assert(l2_overlaps == 0, "2b. Zero bus overlaps in Level 2 tight cluster", "Overlaps=%d" % l2_overlaps)
	_assert(l2_min_gap >= 6.0 and l2_min_gap <= 10.0, "2c. Visually snug, consistent ~7-9px gaps between nearby buses", "MinGap=%.2f px" % l2_min_gap)

	# -----------------------------------------------------------------
	# 3. VERIFY BLUE BUSES (UP & LEFT) TRANSIT & PARKING ANIMATION
	# -----------------------------------------------------------------
	print("\n--- 3. Blue Buses Transit & Parking Animation Check ---")
	# In Level 2, Blue Bus 9 exits UP towards parking
	var tap_bus9 = lvl2.controller.tap_vehicle(9)
	_assert(tap_bus9, "3a. Blue Bus 9 tapped and dispatched in Level 2")

	var bus9_dispatch = null
	for d in lvl2._active_dispatches:
		if d.vehicle_id == 9:
			bus9_dispatch = d
			break
	_assert(bus9_dispatch != null, "3b. Bus 9 active dispatch registered")

	# Check waypoints: pt 1 must not overshoot the road into the slots
	var pts9: Array = bus9_dispatch.plan.transit_waypoints
	_assert(pts9[1].y >= bus9_dispatch.plan.approach_corridor_pos.y, "3c. Bus 9 board clear point does not overshoot road into parking", "ClearPt.y=%.1f vs Corridor.y=%.1f" % [pts9[1].y, bus9_dispatch.plan.approach_corridor_pos.y])

	# Advance 90 frames to verify smooth arrival into reserved slot
	for step in 90:
		lvl2._process(1.0 / 60.0)

	var vm9 = lvl2.controller.vehicles[9]
	_assert(vm9.state == VehicleModel.VehicleState.PARKED, "3d. Blue Bus 9 smoothly reached parking bay and docked as PARKED", "State=%d" % vm9.state)

	lvl2.queue_free()

	# -----------------------------------------------------------------
	# 4. VERIFY LEVEL 1 BLUE BUS (LEFT EXIT) MOTION PLAN & PARKING
	# -----------------------------------------------------------------
	print("\n--- 4. Level 1 Blue Bus (Left Exit) Motion Plan Check ---")
	if gc != null: gc.current_level_number = 1
	var lvl1: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl1)
	for f in 10: await process_frame

	# In Level 1 winning move order is [3, 4, 1, 2, 5, 6]
	# Dispatch Bus 3, Bus 4, Bus 1 to free Bus 2 (Blue, LEFT)
	var tap_bus3 = lvl1.controller.tap_vehicle(3)
	_assert(tap_bus3, "4a. Movable bus 3 dispatched")
	for step in 60: lvl1._process(1.0 / 60.0)

	var tap_bus4 = lvl1.controller.tap_vehicle(4)
	_assert(tap_bus4, "4b. Bus 4 dispatched")
	for step in 60: lvl1._process(1.0 / 60.0)

	var tap_bus1 = lvl1.controller.tap_vehicle(1)
	_assert(tap_bus1, "4c. Bus 1 dispatched (clears exit for Bus 2)")
	for step in 60: lvl1._process(1.0 / 60.0)

	# Now Bus 2 (Blue, LEFT) is 100% unblocked and dispatches to Slot 4
	var tap_bus2 = lvl1.controller.tap_vehicle(2)
	_assert(tap_bus2, "4d. Blue Bus 2 (Left Exit) tapped and dispatched to reserved slot")

	var bus2_dispatch = null
	for d in lvl1._active_dispatches:
		if d.vehicle_id == 2:
			bus2_dispatch = d
			break
	_assert(bus2_dispatch != null, "4e. Bus 2 active dispatch registered")

	# Check transit waypoints for Bus 2: follows left highway up
	var pts2: Array = bus2_dispatch.plan.transit_waypoints
	_assert(pts2.size() >= 5, "4f. Bus 2 correctly routes via perimeter highway (has >= 5 waypoints)", "Count=%d" % pts2.size())

	# Advance frames until Bus 2 docks safely in its slot
	for step in 100:
		lvl1._process(1.0 / 60.0)

	var vm2 = lvl1.controller.vehicles[2]
	var ok_state: bool = (vm2.state in [
		VehicleModel.VehicleState.PARKED,
		VehicleModel.VehicleState.BOARDING,
		VehicleModel.VehicleState.DEPARTING,
		VehicleModel.VehicleState.COMPLETED
	])
	_assert(ok_state, "4g. Blue Bus 2 safely reached slot without getting stuck", "State=%d" % vm2.state)

	# -----------------------------------------------------------------
	# 5. VERIFY OUT OF SPACE / FAILURE POPUP STYLING
	# -----------------------------------------------------------------
	print("\n--- 5. Out Of Space Popup Styling Check ---")
	lvl1._on_puzzle_failed()
	for f in 3: await process_frame

	_assert(lvl1.result_overlay != null and lvl1.result_overlay.visible, "5a. Result overlay is visible on failure")
	_assert(lvl1._result_panel != null, "5b. Result panel card is instantiated")
	
	var sb: StyleBoxFlat = lvl1._result_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert(sb != null, "5c. Panel has StyleBoxFlat")
	_assert(sb.bg_color.r > 0.9 and sb.bg_color.g > 0.9, "5d. Card background is clean cream/white (not dark navy/black)", "Color=%s" % str(sb.bg_color))
	_assert(sb.shadow_color.a < 0.35, "5e. Clean subtle shadow without neon red glow", "ShadowColor=%s" % str(sb.shadow_color))

	_assert(lvl1.result_title_label.text == "OUT OF SPACE!", "5f. Title is OUT OF SPACE!")
	_assert(lvl1.result_subtitle_label.visible and lvl1.result_subtitle_label.text == "No parking spaces left!", "5g. Subtitle is No parking spaces left!")
	_assert(lvl1.result_retry_btn.visible, "5h. RETRY button is visible")
	_assert(lvl1.result_home_btn.visible, "5i. HOME button is visible")

	lvl1.queue_free()

	print("\n=========================================================================")
	print("=== QA COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")

	quit(total_failed)

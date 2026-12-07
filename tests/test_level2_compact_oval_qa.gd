extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

var total_passed := 0
var total_failed := 0

func _init() -> void:
	call_deferred("_run_qa")

func _assert(cond: bool, test_name: String, details: String = "") -> void:
	if cond:
		total_passed += 1
		print("  [PASS] %s %s" % [test_name, ("(%s)" % details) if details != "" else ""])
	else:
		total_failed += 1
		printerr("  [FAIL] %s -> %s" % [test_name, details])

func _run_qa() -> void:
	print("=========================================================================")
	print("=== LEVEL 2 COMPACT OVAL & REDUCED ROWS QA ===")
	print("=========================================================================\n")

	var gc_node = root.get_node_or_null("GameController")
	if gc_node == null:
		var gc_script = GDScript.new()
		gc_script.source_code = "extends Node\nvar current_level_number: int = 2\nfunc has_level(n: int) -> bool: return n <= 2\n"
		gc_script.reload()
		gc_node = Node.new()
		gc_node.set_script(gc_script)
		gc_node.name = "GameController"
		root.add_child(gc_node)
	gc_node.current_level_number = 2

	var lvl: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	root.add_child(lvl)

	for f in 15:
		await process_frame

	# 1. Oval Dimensions & Compact Size
	print("--- CHECK 1: Level 2 Oval Size is Smaller & Compact ---")
	var track_len = lvl.passenger_track.curve.get_baked_length()
	_assert(is_equal_approx(track_len, 955.27) or absf(track_len - 955.27) < 2.0, "Check 1a: Oval track circumference is compact (~955.27 px vs Level 1 1142.66 px)", "Actual=%.2f px" % track_len)
	_assert(lvl.total_loop_slots == 28, "Check 1b: Level 2 circulating slot capacity reduced to 28 rows", "Slots=%d" % lvl.total_loop_slots)

	# 2. Passenger Rows Accounting & Conservation
	print("\n--- CHECK 2: Passenger Rows Reduced to Match Oval & 480 Conserved ---")
	var total_p = lvl.all_passengers.size()
	_assert(total_p == 480, "Check 2a: Exactly 480 passengers initialized", "Total=%d" % total_p)

	var circ_rows_count = lvl._circulating_rows.size()
	_assert(circ_rows_count == 28, "Check 2b: Exactly 28 rows (112 passengers) circulating on the compact oval", "CircRows=%d" % circ_rows_count)

	var feeder_l_count = lvl._feeder_rows_left.size() + lvl._pending_feeder_rows_left.size()
	var feeder_r_count = lvl._feeder_rows_right.size() + lvl._pending_feeder_rows_right.size()
	_assert(feeder_l_count == 46, "Check 2c: Left feeder safely holds exactly 46 waiting rows (184 passengers)", "LeftFeeder=%d" % feeder_l_count)
	_assert(feeder_r_count == 46, "Check 2d: Right feeder safely holds exactly 46 waiting rows (184 passengers)", "RightFeeder=%d" % feeder_r_count)
	_assert(circ_rows_count + feeder_l_count + feeder_r_count == 120, "Check 2e: Sum of all rows equals 120 (480 passengers)", "Sum=%d" % (circ_rows_count + feeder_l_count + feeder_r_count))

	# 3. Row Spacing on Track
	print("\n--- CHECK 3: Uniform Row Spacing on Compact Oval ---")
	var row_spacing = track_len / float(lvl.total_loop_slots)
	_assert(row_spacing >= 33.0 and row_spacing <= 35.0, "Check 3a: Row spacing maintained at snug ~34.1 px", "Spacing=%.2f px" % row_spacing)

	# 4. Physical Clearance & No Overlap
	print("\n--- CHECK 4: Zero Passenger Overlaps During Simulation ---")
	var min_dist := 999.0
	var overlap_events := 0

	for step in range(180):
		lvl._process(1.0 / 60.0)

		# Gather all visible passenger positions
		var vis := []
		for r in lvl._circulating_rows:
			for p in r.passengers:
				if is_instance_valid(p.get("view")):
					vis.append({"row": r.row_id, "pos": p["view"].position})
		for r in lvl._feeder_rows_left:
			for p in r.passengers:
				if is_instance_valid(p.get("view")):
					vis.append({"row": r.row_id, "pos": p["view"].position})
		for r in lvl._feeder_rows_right:
			for p in r.passengers:
				if is_instance_valid(p.get("view")):
					vis.append({"row": r.row_id, "pos": p["view"].position})

		for i in range(vis.size()):
			for j in range(i + 1, vis.size()):
				if vis[i]["row"] == vis[j]["row"]: continue
				var d = vis[i]["pos"].distance_to(vis[j]["pos"])
				if d < min_dist: min_dist = d
				if d < 15.0:
					overlap_events += 1

	_assert(overlap_events == 0, "Check 4: Zero overlap events (< 15 px) across 180 frames of circulation", "Overlaps=%d, MinDist=%.2f px" % [overlap_events, min_dist])

	# 5. Bus Boarding & Feeder Refill
	print("\n--- CHECK 5: Bus Boarding & Feeder Refill ---")
	var unblocked_vid: int = -1
	for v in lvl.controller.level_data.vehicles:
		var can_esc = lvl.controller.board.check_swept_escape(lvl.controller.vehicles[v.id])
		if can_esc.can_escape:
			unblocked_vid = v.id
			break

	_assert(unblocked_vid != -1, "Check 5a: Found movable bus on Level 2 board", "BusID=%d" % unblocked_vid)
	var tapped = lvl.controller.tap_vehicle(unblocked_vid)
	_assert(tapped, "Check 5b: Movable bus tapped and dispatched", "BusID=%d" % unblocked_vid)

	var target_vm = lvl.controller.vehicles[unblocked_vid]
	for f in 90:
		lvl._process(1.0 / 60.0)
		await process_frame
		if target_vm.state == VehicleModel.VehicleState.PARKED:
			break
	_assert(target_vm.state == VehicleModel.VehicleState.PARKED, "Check 5c: Bus safely docked in slot and PARKED", "Slot=%d" % target_vm.reserved_slot)

	# Simulate circulation frames until matching passengers board
	for f in 300:
		lvl._process(1.0 / 60.0)
		await process_frame
		if target_vm.passenger_occupancy > 0:
			break

	_assert(target_vm.passenger_occupancy > 0, "Check 5d: Matching circulating passengers boarded the bus", "Boarded=%d" % target_vm.passenger_occupancy)

	lvl.queue_free()

	# 6. Solvability of Level 2 with new capacity
	print("\n--- CHECK 6: Level 2 Solvability Preserved ---")
	var lvl2_res = ResourceLoader.load("res://levels/level_002.tres") as CarJamLevelData
	_assert(lvl2_res != null, "Check 6a: level_002.tres loaded successfully")
	var solve_res = CarJamPuzzleSolver.solve(lvl2_res)
	_assert(solve_res.get("solvable", false), "Check 6b: Level 2 fully solvable with compact 112 oval capacity", "Solvable=%s, Moves=%d" % [solve_res.get("solvable", false), solve_res.get("moves", []).size()])

	print("\n=========================================================================")
	print("=== LEVEL 2 COMPACT OVAL QA SUMMARY: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")

	quit(total_failed)

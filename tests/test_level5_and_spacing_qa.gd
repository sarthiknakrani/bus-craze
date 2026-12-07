extends SceneTree

const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const TrackShapeDefinitionClass := preload("res://scripts/gameplay/track_shape_definition.gd")

var total_passed := 0
var total_failed := 0

func _assert(cond: bool, test_name: String, details: String = "") -> void:
	if cond:
		total_passed += 1
		print("  [PASS] %s %s" % [test_name, ("(%s)" % details) if details != "" else ""])
	else:
		total_failed += 1
		printerr("  [FAIL] %s -> %s" % [test_name, details])

func _init() -> void:
	print("=========================================================================")
	print("=== LEVEL 5 TRACK, BUS SPACING & TRANSIT QA VERIFICATION ===")
	print("=========================================================================\n")

	# -------------------------------------------------------------------------
	# 1. VERIFY LEVEL 5 TRACK GEOMETRY: NO UNWANTED CENTER TRACK
	# -------------------------------------------------------------------------
	print("--- 1. VERIFY LEVEL 5 TRACK GEOMETRY (NO CENTER TRACK) ---")
	var l5_shape = TrackShapeDefinitionClass.create_for_level(5)
	_assert(l5_shape != null, "Level 5 shape definition created")
	_assert(l5_shape.feeder_mode == "DUAL_CURVED_TOP", "Feeder mode is DUAL_CURVED_TOP (not TRIPLE)", l5_shape.feeder_mode)
	_assert(not l5_shape.feeder_curves.has("center"), "Center feeder curve completely removed from feeder_curves")
	_assert(not l5_shape.merge_progs.has("center"), "Center merge prog completely removed")
	_assert(l5_shape.feeder_curves.has("left") and l5_shape.feeder_curves.has("right"), "Dual left and right chutes exist")

	var level_scene: PackedScene = load("res://scenes/gameplay/car_jam_level.tscn")
	_assert(level_scene != null, "car_jam_level.tscn loaded successfully")
	var level = level_scene.instantiate()
	root.add_child(level)
	await process_frame

	var l5_res: CarJamLevelData = load("res://levels/level_005.tres")
	level.controller.load_level(l5_res)
	level._setup_visuals(l5_res)
	await process_frame

	var track_rend = null
	for c in level.passenger_track_bg.get_children():
		if c.has_method("queue_redraw"):
			track_rend = c
			break
	_assert(track_rend != null, "TrackRenderer instantiated in Level 5")
	if track_rend != null:
		_assert(track_rend.track_feeder_mode == "DUAL_CURVED", "TrackRenderer mode is DUAL_CURVED (not TRIPLE)", track_rend.track_feeder_mode)
		_assert(track_rend.feeder_curve_center == null, "TrackRenderer feeder_curve_center is null")
		_assert(track_rend.feeder_curve_left != null, "TrackRenderer has feeder_curve_left")
		_assert(track_rend.feeder_curve != null, "TrackRenderer has feeder_curve_right")

	# -------------------------------------------------------------------------
	# 2. VERIFY COMPACT BUS SPACING (NO INCREASE IN BUS SIZE, TIGHT GAP)
	# -------------------------------------------------------------------------
	print("\n--- 2. VERIFY COMPACT BUS SPACING ACROSS LEVELS ---")
	# Level 5
	var l5_cell_sz = level._get_current_cell_size()
	var l5_scale = level._get_board_bus_scale()
	_assert(l5_cell_sz == 48.0, "Level 5 cell size is compact 48.0px (down from 58.0)", str(l5_cell_sz))
	_assert(l5_scale == 0.90, "Level 5 bus scale remains exactly 0.90 (unchanged size)", str(l5_scale))
	var l5_bus_w = 48.0 * l5_scale
	var l5_bus_l = 102.0 * l5_scale
	var l5_gap_lat = l5_cell_sz - l5_bus_w
	var l5_gap_long = (2.0 * l5_cell_sz) - l5_bus_l
	_assert(l5_gap_lat >= 3.0 and l5_gap_lat <= 6.0, "Level 5 parallel gap is tight 4.8px", "%.1fpx" % l5_gap_lat)
	_assert(l5_gap_long >= 3.0 and l5_gap_long <= 6.0, "Level 5 longitudinal gap is tight 4.2px", "%.1fpx" % l5_gap_long)

	# Level 1
	var l1_res: CarJamLevelData = load("res://levels/level_001.tres")
	level.controller.load_level(l1_res)
	level._setup_visuals(l1_res)
	await process_frame
	var l1_cell_sz = level._get_current_cell_size()
	var l1_scale = level._get_board_bus_scale()
	_assert(l1_cell_sz == 58.0, "Level 1 cell size is compact 58.0px (down from 61.0)", str(l1_cell_sz))
	_assert(l1_scale == 1.10, "Level 1 bus scale is compact 1.10", str(l1_scale))
	var l1_bus_w = 48.0 * l1_scale
	var l1_bus_l = 102.0 * l1_scale
	var l1_gap_lat = l1_cell_sz - l1_bus_w
	var l1_gap_long = (2.0 * l1_cell_sz) - l1_bus_l
	_assert(l1_gap_lat >= 3.0 and l1_gap_lat <= 6.0, "Level 1 parallel gap is tight 5.2px", "%.1fpx" % l1_gap_lat)
	_assert(l1_gap_long >= 3.0 and l1_gap_long <= 6.0, "Level 1 longitudinal gap is tight 3.8px", "%.1fpx" % l1_gap_long)

	# Verify no touch collisions or sprite overlaps on board
	var board_views: Array = []
	for vid in level.vehicle_views:
		board_views.append(level.vehicle_views[vid])
	for i in range(board_views.size()):
		var vA: VehicleView = board_views[i]
		for j in range(i + 1, board_views.size()):
			var vB: VehicleView = board_views[j]
			var dist = vA.position.distance_to(vB.position)
			_assert(dist >= 45.0, "Bus %s and %s centers maintain safe non-overlapping separation" % [vA.vehicle_code, vB.vehicle_code], "dist=%.1fpx" % dist)

	# -------------------------------------------------------------------------
	# 3. VERIFY LEVEL 5 RIGHT QUEUE MOVEMENT & SIMULTANEOUS REFILL
	# -------------------------------------------------------------------------
	print("\n--- 3. VERIFY LEVEL 5 RIGHT QUEUE MOVEMENT & DUAL REFILL ---")
	level.controller.load_level(l5_res)
	level._setup_visuals(l5_res)
	await process_frame

	_assert(level.is_l2_dual_feeder_mode, "Level 5 runs in dual feeder mode")
	_assert(level._feeder_rows_left.size() + level._pending_feeder_rows_left.size() > 0, "Level 5 has rows in left queue")
	_assert(level._feeder_rows_right.size() + level._pending_feeder_rows_right.size() > 0, "Level 5 has rows in right queue")

	var initial_right_total = level._feeder_rows_right.size() + level._pending_feeder_rows_right.size()
	print("Initial right queue rows: ", initial_right_total)

	# Free 6 circulating slots on the loop
	for k in range(6):
		var s = level._circulating_slots[k]
		if s["row"] != null:
			level._circulating_rows.erase(s["row"])
			s["row"] = null

	# Run simulation ticks
	var right_merged := 0
	var sim_t := 0.0
	while sim_t < 6.0:
		level._tick_passenger_simulation(0.05)
		sim_t += 0.05
		var cur_right_total = level._feeder_rows_right.size() + level._pending_feeder_rows_right.size()
		if cur_right_total < initial_right_total:
			right_merged = initial_right_total - cur_right_total

	print("After %.2fs simulation: Right queue rows merged into track = %d" % [sim_t, right_merged])
	_assert(right_merged > 0, "Right-side feeder passengers successfully merged into main track!", "%d rows merged" % right_merged)
	_assert(level.l2_feeder_state != level.Level2FeederState.LEFT_ONLY, "Feeder state is NOT locked in LEFT_ONLY")

	# -------------------------------------------------------------------------
	# 4. VERIFY BUS TRANSIT WITHOUT STALLING OR TELEPORTING
	# -------------------------------------------------------------------------
	print("\n--- 4. VERIFY SMOOTH BUS PARKING TRANSIT (NO FREEZING) ---")
	# Dispatch vehicle 16 (solvable move 1)
	var v_id = 16
	var vv: VehicleView = level.vehicle_views.get(v_id, null)
	_assert(vv != null, "Candidate vehicle 16 exists")

	# Tap vehicle 16 to dispatch
	level._on_vehicle_tapped(v_id)
	await process_frame

	_assert(level._active_dispatches.size() == 1, "Vehicle 16 successfully began dispatch transit")
	var dispatch_d: Dictionary = level._active_dispatches[0]
	var transit_t := 0.0
	var positions_sampled: Array[Vector2] = []
	var max_wait_recorded: float = 0.0
	var force_arrived := false

	while not dispatch_d.get("completed", false) and transit_t < 3.0:
		level._process(0.016)
		transit_t += 0.016
		var cur_wait = dispatch_d.get("wait_time", 0.0)
		if cur_wait > max_wait_recorded:
			max_wait_recorded = cur_wait
		if is_instance_valid(vv):
			positions_sampled.append(vv.position)
		await process_frame

	print("Transit time for Vehicle 16: %.3fs (Max yield wait: %.3fs)" % [transit_t, max_wait_recorded])
	_assert(dispatch_d.get("completed", false), "Vehicle 16 completed dispatch transit")
	_assert(transit_t < 1.8, "Vehicle 16 reached parking bay smoothly in < 1.8s without stalling", "%.2fs" % transit_t)
	_assert(max_wait_recorded < 0.20, "Vehicle 16 never froze or yielded excessively during transit", "max_wait=%.3fs" % max_wait_recorded)

	# Dispatch next vehicle 17 into second parking slot
	var v_id2 = 17
	level._on_vehicle_tapped(v_id2)
	await process_frame
	_assert(level._active_dispatches.size() == 1, "Vehicle 17 began dispatch into adjacent slot")
	var dispatch_d2: Dictionary = level._active_dispatches[0]
	var transit_t2 := 0.0
	var max_wait2 := 0.0
	while not dispatch_d2.get("completed", false) and transit_t2 < 3.0:
		level._process(0.016)
		transit_t2 += 0.016
		var cur_wait2 = dispatch_d2.get("wait_time", 0.0)
		if cur_wait2 > max_wait2:
			max_wait2 = cur_wait2
		await process_frame

	print("Transit time for Vehicle 17 (adjacent to occupied bay): %.3fs (Max yield wait: %.3fs)" % [transit_t2, max_wait2])
	_assert(dispatch_d2.get("completed", false), "Vehicle 17 docked into adjacent slot successfully")
	_assert(transit_t2 < 1.8, "Vehicle 17 parked smoothly without false-positive collision stall against neighbor parked bus", "%.2fs" % transit_t2)

	print("\n=========================================================================")
	print("=== ALL CHECKS COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")
	quit(total_failed)

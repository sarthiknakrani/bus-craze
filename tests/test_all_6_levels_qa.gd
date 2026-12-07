extends SceneTree

const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const TrackShapeDefinitionClass := preload("res://scripts/gameplay/track_shape_definition.gd")

func _init() -> void:
	print("\n=========================================================================")
	print("=== QA VERIFICATION: ALL 6 LEVELS & 8-COLOR PROGRESSION ===")
	print("=========================================================================\n")

	var expected_colors: Dictionary = {
		1: ["blue", "red", "yellow"],
		2: ["blue", "green", "red", "yellow"],
		3: ["blue", "green", "orange", "red", "yellow"],
		4: ["blue", "green", "orange", "purple", "red", "yellow"],
		5: ["blue", "green", "orange", "pink", "purple", "red", "yellow"],
		6: ["blue", "brown", "green", "orange", "pink", "purple", "red", "yellow"]
	}

	var expected_shapes: Dictionary = {
		1: TrackShapeDefinitionClass.ShapeKind.OVAL,
		2: TrackShapeDefinitionClass.ShapeKind.REFERENCE_L2,
		3: TrackShapeDefinitionClass.ShapeKind.ROUNDED_TRIANGLE,
		4: TrackShapeDefinitionClass.ShapeKind.ROUNDED_SQUARE,
		5: TrackShapeDefinitionClass.ShapeKind.ROUNDED_HEXAGON,
		6: TrackShapeDefinitionClass.ShapeKind.ROUNDED_DIAMOND
	}

	var total_tests := 0
	var passed_tests := 0

	for lvl_id in range(1, 7):
		print("--------------------------------------------------")
		print("VERIFYING LEVEL %d" % lvl_id)
		print("--------------------------------------------------")
		
		# 1. Load resource from disk
		var path := "res://levels/level_%03d.tres" % lvl_id
		var lvl: CarJamLevelData = ResourceLoader.load(path) as CarJamLevelData
		assert(lvl != null, "Failed to load %s" % path)
		total_tests += 1
		passed_tests += 1
		print("  [PASS] %s loaded successfully" % path)

		# 2. Validator check (no overlaps, valid footprints)
		var val_res := CarJamLevelValidator.validate(lvl)
		assert(val_res["ok"], "Level %d validator failed: %s" % [lvl_id, str(val_res)])
		total_tests += 1
		passed_tests += 1
		print("  [PASS] LevelValidator: OK")

		# 3. Check exact active colors
		var bus_caps: Dictionary = lvl.get_total_capacity_by_color()
		var pass_dems: Dictionary = lvl.get_total_demand_by_color()
		
		var bus_cols: Array = bus_caps.keys()
		bus_cols.sort()
		var pass_cols: Array = pass_dems.keys()
		pass_cols.sort()
		
		var exp_cols: Array = expected_colors[lvl_id]
		exp_cols.sort()
		
		assert(bus_cols == exp_cols, "Level %d bus colors %s != expected %s" % [lvl_id, str(bus_cols), str(exp_cols)])
		assert(pass_cols == exp_cols, "Level %d pass colors %s != expected %s" % [lvl_id, str(pass_cols), str(exp_cols)])
		total_tests += 1
		passed_tests += 1
		print("  [PASS] Exact color set (%d colors): %s" % [exp_cols.size(), str(exp_cols)])

		# 4. Color capacity conservation: bus capacity == passenger demand for every color
		for c in exp_cols:
			assert(bus_caps[c] == pass_dems[c], "Level %d color %s capacity mismatch: bus=%d, pass=%d" % [lvl_id, c, bus_caps[c], pass_dems[c]])
		total_tests += 1
		passed_tests += 1
		var total_passengers: int = 0
		for d in pass_dems.values():
			total_passengers += int(d)
		print("  [PASS] Color conservation: 100%% match (%d buses, %d passengers)" % [lvl.vehicles.size(), total_passengers])

		# 5. Deterministic solvability check
		var solve_res := CarJamPuzzleSolver.solve(lvl, 50000)
		assert(solve_res["solvable"], "Level %d is not solvable! Reason: %s" % [lvl_id, solve_res.get("reason", "unknown")])
		total_tests += 1
		passed_tests += 1
		print("  [PASS] Solvability: SOLVABLE in %d iterations (Moves: %s)" % [solve_res["iterations"], str(solve_res["moves"])])

		# 6. Track shape definition check
		var shape_def: RefCounted = TrackShapeDefinitionClass.create_for_level(lvl_id)
		assert(shape_def != null, "Shape definition null for Level %d" % lvl_id)
		assert(shape_def.kind == expected_shapes[lvl_id], "Shape kind mismatch for Level %d" % lvl_id)
		assert(shape_def.main_curve != null and shape_def.main_curve.get_baked_length() > 100.0, "Main curve invalid for Level %d" % lvl_id)
		assert(shape_def.feeder_curves.size() >= 1, "Feeder curves missing for Level %d" % lvl_id)
		total_tests += 1
		passed_tests += 1
		print("  [PASS] Track Shape: %s (kind=%d, curve_len=%.1fpx, feeders=%s)" % [
			shape_def.shape_name, shape_def.kind, shape_def.main_curve.get_baked_length(), str(shape_def.feeder_curves.keys())
		])

	# 7. Check GameController progression limits
	print("\n--------------------------------------------------")
	print("VERIFYING GAMECONTROLLER & PROGRESSION LIMITS")
	print("--------------------------------------------------")
	var gc_script := preload("res://scripts/autoload/game_controller.gd")
	var gc = gc_script.new()
	for i in range(1, 7):
		assert(gc.has_level(i), "gc.has_level(%d) should be true" % i)
	assert(gc.has_level(7) and gc.has_level(20) and not gc.has_level(21), "Expanded campaign boundary")
	assert(gc.available_level_count() == 20, "gc.available_level_count() should be 20, got %d" % gc.available_level_count())
	total_tests += 3
	passed_tests += 3
	print("  [PASS] GameController: has_level(1..6)==true, has_level(7..20)==true, has_level(21)==false, count==20")

	print("\n=========================================================================")
	print("=== QA RESULT: %d / %d TESTS PASSED (100%% SUCCESS) ===" % [passed_tests, total_tests])
	print("=========================================================================\n")
	gc.free()
	quit(0)

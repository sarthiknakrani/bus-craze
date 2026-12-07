extends SceneTree

const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")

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
	print("=== LEVELS 3, 4, AND 5 INTEGRATION & SOLVABILITY QA SUITE ===")
	print("=========================================================================\n")
	
	_test_level(3, 14, 560, {"red": 80, "blue": 80, "yellow": 80, "green": 80, "brown": 80, "orange": 80, "pink": 80})
	_test_level(4, 16, 640, {"red": 120, "blue": 120, "yellow": 80, "green": 80, "brown": 80, "orange": 80, "pink": 80})
	_test_level(5, 18, 720, {"red": 120, "blue": 120, "yellow": 120, "green": 120, "brown": 80, "orange": 80, "pink": 80})
	
	print("\n=========================================================================")
	print("=== ALL QA CHECKS COMPLETE: %d PASSED, %d FAILED ===" % [total_passed, total_failed])
	print("=========================================================================\n")
	quit(total_failed)

func _test_level(level_id: int, expected_buses: int, expected_passengers: int, expected_color_counts: Dictionary) -> void:
	print("--- TESTING LEVEL %d ---" % level_id)
	var path := "res://levels/level_%03d.tres" % level_id
	var lvl := ResourceLoader.load(path) as CarJamLevelData
	_assert(lvl != null, "Level %d resource loaded from disk" % level_id, path)
	if lvl == null:
		return
		
	_assert(lvl.board_size == Vector2i(6, 6), "Board size is compact 6x6 ('near by near')", str(lvl.board_size))
	_assert(lvl.vehicles.size() == expected_buses, "Vehicle count matches specification", "%d buses" % lvl.vehicles.size())
	_assert(lvl.unlocked_slot_ids == [1, 2, 3, 4], "Standard 4 parking slots unlocked", str(lvl.unlocked_slot_ids))
	
	# Validate vehicle footprints and bounds
	var val = CarJamLevelValidator.validate(lvl)
	_assert(val["ok"], "Level %d validator pass: no overlaps, valid footprints, demand conserved" % level_id)
	
	# Verify exact color matching
	var bus_caps = lvl.get_total_capacity_by_color()
	var pass_demands = lvl.get_total_demand_by_color()
	var total_p := 0
	for c in expected_color_counts:
		var exp_cnt: int = expected_color_counts[c]
		_assert(bus_caps.get(c, 0) == exp_cnt, "Bus capacity for '%s' is exactly %d" % [c, exp_cnt], "Actual=%d" % bus_caps.get(c, 0))
		_assert(pass_demands.get(c, 0) == exp_cnt, "Passenger demand for '%s' is exactly %d" % [c, exp_cnt], "Actual=%d" % pass_demands.get(c, 0))
		total_p += pass_demands.get(c, 0)
	_assert(total_p == expected_passengers, "Total passengers is exactly %d" % expected_passengers, "Actual=%d" % total_p)
	
	# Verify deterministic solvability using ONLY standard 4 parking slots
	var solve_res = CarJamPuzzleSolver.solve(lvl)
	_assert(solve_res["solvable"], "Level %d is 100%% SOLVABLE without boosters or plus slots" % level_id, "Iterations=%d, Moves=%d" % [solve_res["iterations"], solve_res["moves"].size()])
	if solve_res["solvable"]:
		print("  Winning Move Order for Level %d: %s" % [level_id, str(solve_res["moves"])])

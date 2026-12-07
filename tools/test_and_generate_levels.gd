extends SceneTree

const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const LevelFactoryClass := preload("res://scripts/gameplay/level_factory.gd")

func _init() -> void:
	print("=========================================================================")
	print("=== LEVEL GENERATION & DETERMINISTIC SOLVABILITY VERIFICATION ===")
	print("=========================================================================\n")

	# Test Level 1
	var l1 = LevelFactoryClass.create_level_1()
	_verify_and_save(1, l1, "res://levels/level_001.tres")

	# Test Level 2 (Red, Blue, Yellow, Green)
	var l2 = LevelFactoryClass.create_level_2()
	_verify_and_save(2, l2, "res://levels/level_002.tres")

	# Test Level 3 (Red, Blue, Yellow, Green, Orange)
	var l3 = LevelFactoryClass.create_level_3()
	_verify_and_save(3, l3, "res://levels/level_003.tres")

	# Test Level 4 (Red, Blue, Yellow, Green, Orange, Purple)
	var l4 = LevelFactoryClass.create_level_4()
	_verify_and_save(4, l4, "res://levels/level_004.tres")

	# Test Level 5 (Red, Blue, Yellow, Green, Orange, Purple, Pink)
	var l5 = LevelFactoryClass.create_level_5()
	_verify_and_save(5, l5, "res://levels/level_005.tres")

	# Test Level 6 (Red, Blue, Yellow, Green, Orange, Purple, Pink, Brown)
	var l6 = LevelFactoryClass.create_level_6()
	_verify_and_save(6, l6, "res://levels/level_006.tres")

	print("\n=========================================================================")
	print("=== ALL 6 LEVELS FULLY VERIFIED & GENERATED! ===")
	print("=========================================================================\n")
	quit(0)

func _verify_and_save(lvl_id: int, lvl: CarJamLevelData, path: String) -> void:
	print("--- VERIFYING LEVEL %d ---" % lvl_id)
	assert(lvl != null, "Level %d must not be null" % lvl_id)
	
	# 1. Validation check
	var val = CarJamLevelValidator.validate(lvl)
	assert(val["ok"], "Level %d validator failed: %s" % [lvl_id, str(val)])
	print("  Validator: OK (No overlaps, valid footprints, demand conserved)")

	# 2. Check Color Conservation
	var bus_caps = lvl.get_total_capacity_by_color()
	var pass_demands = lvl.get_total_demand_by_color()
	assert(bus_caps == pass_demands, "Level %d bus capacity != passenger demand!\nBuses: %s\nPass: %s" % [lvl_id, str(bus_caps), str(pass_demands)])
	var total_pass: int = 0
	for d in pass_demands.values():
		total_pass += int(d)
	print("  Colors: %s (Total Buses: %d, Total Pass: %d)" % [str(bus_caps.keys()), lvl.vehicles.size(), total_pass])

	# 3. Solvability check using CarJamPuzzleSolver
	var solve_res = CarJamPuzzleSolver.solve(lvl, 50000)
	assert(solve_res["solvable"], "Level %d is NOT solvable without boosters! Reason: %s" % [lvl_id, solve_res.get("reason", "unknown")])
	print("  Solvability: 100%% SOLVABLE! (Iterations: %d, Moves: %s)" % [solve_res["iterations"], str(solve_res["moves"])])
	lvl.ideal_moves = solve_res["moves"].size()

	# 4. Save to disk
	var err = ResourceSaver.save(lvl, path)
	assert(err == OK, "Failed to save level to %s (error %d)" % [path, err])
	print("  Saved: %s\n" % path)

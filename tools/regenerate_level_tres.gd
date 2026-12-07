extends SceneTree

## Regenerates the shipped level resources from the current factory settings.
##
## Every level is validated and proved solvable by the BFS solver before it is
## written, and `ideal_moves` is re-derived from the solver's solution length so
## the 3-star target always matches the actual board.
##
## Run with:
##   godot --headless --path . --script res://tools/regenerate_level_tres.gd
##
## (The old CarJamLevelFactory.save_level_N_tres() helpers no longer exist -
## they were removed when level_factory.gd was rewritten. This tool now uses the
## same validate -> solve -> ResourceSaver.save pipeline as
## tools/test_and_generate_levels.gd.)

const LevelFactoryClass := preload("res://scripts/gameplay/level_factory.gd")
const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=========================================================================")
	print("=== REGENERATING LEVEL RESOURCES ===")
	print("=========================================================================\n")
	var all_ok := true
	all_ok = _regen(1) and all_ok
	all_ok = _regen(2) and all_ok
	all_ok = _regen(3) and all_ok
	all_ok = _regen(4) and all_ok
	all_ok = _regen(5) and all_ok
	all_ok = _regen(6) and all_ok
	print("\n=== %s ===" % ("ALL LEVELS SAVED" if all_ok else "SOME LEVELS FAILED"))
	quit(0 if all_ok else 1)


func _regen(lvl_id: int) -> bool:
	var path := "res://levels/level_%03d.tres" % lvl_id
	var lvl: CarJamLevelData = null
	match lvl_id:
		1: lvl = LevelFactoryClass.create_level_1()
		2: lvl = LevelFactoryClass.create_level_2()
		3: lvl = LevelFactoryClass.create_level_3()
		4: lvl = LevelFactoryClass.create_level_4()
		5: lvl = LevelFactoryClass.create_level_5()
		6: lvl = LevelFactoryClass.create_level_6()
	if lvl == null:
		push_error("[Regen] Level %d could not be created" % lvl_id)
		return false

	var val: Dictionary = CarJamLevelValidator.validate(lvl)
	if not bool(val.get("ok", false)):
		push_error("[Regen] Level %d failed validation: %s" % [lvl_id, str(val.get("errors", []))])
		return false

	var caps: Dictionary = lvl.get_total_capacity_by_color()
	var demand: Dictionary = lvl.get_total_demand_by_color()
	if caps != demand:
		push_error("[Regen] Level %d colour conservation broken: %s vs %s" % [lvl_id, str(caps), str(demand)])
		return false

	var solve_res: Dictionary = CarJamPuzzleSolver.solve(lvl, 50000)
	if not bool(solve_res.get("solvable", false)):
		push_error("[Regen] Level %d is NOT solvable: %s" % [lvl_id, str(solve_res.get("reason", "unknown"))])
		return false
	lvl.ideal_moves = solve_res["moves"].size()

	var err: int = ResourceSaver.save(lvl, path)
	if err != OK:
		push_error("[Regen] Failed to save %s (error %d)" % [path, err])
		return false
	print("[Regen] Level %d -> %s  (%d buses, %d groups, ideal %d moves)" % [
		lvl_id, path, lvl.vehicles.size(), lvl.passenger_groups.size(), lvl.ideal_moves
	])
	return true

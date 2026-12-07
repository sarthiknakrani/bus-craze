extends SceneTree

## Validates every shipped level resource: structure, colour conservation and
## solvability.
##
## The previous version of this test walked a `LevelRegistry` in `resources/`
## and used the pre-rewrite `scripts/core/` validators. Both are gone - the
## shipping levels are `levels/level_00N.tres` validated by
## `CarJamLevelValidator` and proved solvable by the BFS `CarJamPuzzleSolver`.

const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")

const MAX_ACTIVE_LEVEL := preload("res://scripts/autoload/game_controller.gd").MAX_ACTIVE_LEVEL

func _init() -> void:
	print("=== Validating all shipped level resources ===")
	var any_failed := false
	for i in range(1, MAX_ACTIVE_LEVEL + 1):
		var path := "res://levels/level_%03d.tres" % i
		if not ResourceLoader.exists(path):
			print("  [FAIL] Level %d resource missing at %s" % [i, path])
			any_failed = true
			continue

		var lvl := ResourceLoader.load(path) as CarJamLevelData
		if lvl == null:
			print("  [FAIL] Level %d failed to load as CarJamLevelData" % i)
			any_failed = true
			continue

		var val: Dictionary = CarJamLevelValidator.validate(lvl)
		if not bool(val.get("ok", false)):
			print("  [FAIL] Level %d failed validation: %s" % [i, str(val.get("errors", []))])
			any_failed = true
			continue

		# Capacity must exactly match demand for every colour, otherwise the
		# level can never be finished.
		var caps: Dictionary = lvl.get_total_capacity_by_color()
		var demand: Dictionary = lvl.get_total_demand_by_color()
		if caps != demand:
			print("  [FAIL] Level %d colour conservation broken: capacity %s vs demand %s" % [i, str(caps), str(demand)])
			any_failed = true
			continue

		var solve_res: Dictionary = CarJamPuzzleSolver.solve(lvl, 50000)
		if not bool(solve_res.get("solvable", false)):
			print("  [FAIL] Level %d is NOT solvable: %s" % [i, str(solve_res.get("reason", "unknown"))])
			any_failed = true
			continue

		print("  [PASS] Level %d ('%s') validated OK (%d buses, %d groups, solvable in %d moves)" % [
			i, lvl.title, lvl.vehicles.size(), lvl.passenger_groups.size(), solve_res["moves"].size()
		])

	if any_failed:
		print("FAILED level validation.")
		quit(1)
	else:
		print("ALL LEVELS VALIDATED!")
		quit(0)

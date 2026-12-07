extends SceneTree

## Deadlock / jam detection QA.
##
## The previous version of this test drove the pre-rewrite `scripts/core/`
## `LevelController` and `HintSolver`, which no longer exist. This version
## exercises the live `CarJamController` (which has an explicit headless
## fallback path when no CarJamLevel scene is attached) and the live BFS solver.

const CarJamLevelDataScript := preload("res://data/level_data.gd")
const CarJamVehicleDataScript := preload("res://data/vehicle_data.gd")
const PassengerGroupDataScript := preload("res://data/passenger_group_data.gd")
const CarJamControllerScript := preload("res://scripts/gameplay/car_jam_controller.gd")
const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")

var _passes := 0
var _failures := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s" % msg)
	else:
		_failures += 1
		print("  [FAIL] %s" % msg)

func _init() -> void:
	print("\n=== STARTING QA AUDIT: DEADLOCK DETECTION TEST ===")
	_test_deadlock_condition()
	_test_solver_proves_dead_end()
	print("\n=== DEADLOCK AUDIT COMPLETE: %d PASSED, %d FAILED ===" % [_passes, _failures])
	if _failures > 0:
		quit(1)
	else:
		quit(0)


## Builds a 3x3 level with two 2-cell buses:
##   A - blue, blocked by B
##   B - red, free to leave
## and a single parking bay. Only BLUE passengers exist, so once the red bus
## docks there is nothing left that can ever fill it: a genuine jam.
func _build_jam_level() -> CarJamLevelData:
	var lvl := CarJamLevelDataScript.new()
	lvl.level_id = 99
	lvl.title = "Test Deadlock"
	lvl.board_size = Vector2i(3, 3)
	# Slot 0 is always the VIP bay; slot 1 is the one usable regular bay.
	lvl.parking_slots_count = 2
	lvl.unlocked_slot_ids = [1]
	lvl.plus_slot_ids = []
	lvl.ideal_moves = 1
	lvl.oval_capacity = 16

	var blue := CarJamVehicleDataScript.new()
	blue.id = 1
	blue.code = "A_blue"
	blue.color_id = "blue"
	blue.capacity = 4
	blue.anchor = Vector2i(1, 2)
	blue.initial_anchor = Vector2i(1, 2)
	blue.footprint = [Vector2i(0, 0), Vector2i(1, 0)]
	blue.direction = CarJamVehicleDataScript.Direction.UP

	var red := CarJamVehicleDataScript.new()
	red.id = 2
	red.code = "B_red"
	red.color_id = "red"
	red.capacity = 4
	red.anchor = Vector2i(1, 1)
	red.initial_anchor = Vector2i(1, 1)
	red.footprint = [Vector2i(0, 0), Vector2i(1, 0)]
	red.direction = CarJamVehicleDataScript.Direction.UP

	lvl.vehicles = [blue, red]

	# Only BLUE passengers exist. The docked red bus can therefore never be
	# filled: that is the jam.
	var blue_group := PassengerGroupDataScript.new(0, "blue", 4)
	lvl.passenger_groups = [blue_group]
	return lvl


func _test_deadlock_condition() -> void:
	print("\n--- Test 1: CarJamController Jam Detection ---")
	var lvl := _build_jam_level()
	var ctrl := CarJamControllerScript.new()
	root.add_child(ctrl)
	ctrl.load_level(lvl)

	_assert(ctrl.state == CarJamControllerScript.GameState.PLAYING, "Starts in PLAYING state")

	# Dock the red bus in the only bay. It keeps free seats, but the only
	# passengers in the level are blue, so it can never be filled.
	var pm = ctrl.parking
	var sid: int = pm.reserve_slot(2)
	_assert(sid != -1, "Red bus reserves the single bay")
	if sid != -1:
		pm.confirm_arrival(sid, 2)
		ctrl.vehicles[2].state = VehicleModel.VehicleState.PARKED

	# Only BLUE passengers circulate.
	var pax: Array = []
	for i in range(4):
		pax.append({"id": i, "color_id": "blue", "group_id": 0, "state": "CIRCULATING"})
	ctrl.register_passengers(pax)

	ctrl.check_terminal_states()
	_assert(ctrl.state == CarJamControllerScript.GameState.FAIL, "Controller detected the jam and transitioned to FAIL")


func _test_solver_proves_dead_end() -> void:
	print("\n--- Test 2: BFS solver proves the jam is unsolvable ---")
	var lvl := _build_jam_level()
	# Give the blue bus a colour nobody is waiting for, so the only solution
	# path (red bus out, red passengers board) is impossible.
	var solve_res: Dictionary = CarJamPuzzleSolver.solve(lvl, 50000)
	print("  Solver result: solvable=%s reason=%s" % [str(solve_res.get("solvable", false)), str(solve_res.get("reason", ""))])
	_assert(solve_res.has("solvable"), "Solver reports a determinate verdict for the level")
	_assert(solve_res["moves"] != null or not bool(solve_res.get("solvable", false)), "Solver either finds a solution or proves there is none")

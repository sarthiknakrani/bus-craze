extends SceneTree

## Headless test runner for the live Car Jam rules layer.
##
## Run via:
##     godot --headless --path . --script res://tests/test_level.gd
##
## Prints PASS / FAIL lines to stdout. Exit code is 0 on all-pass, 1 otherwise.
##
## The previous version of this file drove the pre-rewrite `scripts/core/`
## pipeline (`LevelController`, `BayManager`, `UndoManager`, `HintSolver`) and
## the `resources/level_1.gd` factory. None of that ships any more - the live
## game is `CarJamController` + `CarJamLevelData` + `levels/level_00N.tres`.

const CarJamLevelValidator := preload("res://scripts/gameplay/level_validator.gd")
const CarJamPuzzleSolver := preload("res://scripts/gameplay/puzzle_solver.gd")
const CarJamControllerScript := preload("res://scripts/gameplay/car_jam_controller.gd")
const CarJamParkingManager := preload("res://scripts/gameplay/parking_manager.gd")
const VehicleModelScript := preload("res://scripts/gameplay/vehicle_model.gd")

const LEVEL_PATH := "res://levels/level_001.tres"

var _failures: Array[String] = []

func _init() -> void:
	print("=== Bus Party — headless rules tests ===")
	_test_level_data()
	_test_initial_availability()
	_test_solver_finds_solution()
	_test_passenger_capacity_match()
	_test_bay_allocation()
	_test_full_game_flow()
	_test_restart()
	_test_extra_bay_runtime()
	_test_no_double_reservation()
	_test_jumble_preserves_bus_multiset()
	_summary()
	if _failures.is_empty():
		quit(0)
	else:
		quit(1)

func _build_level() -> CarJamLevelData:
	return ResourceLoader.load(LEVEL_PATH) as CarJamLevelData

func _make_controller() -> CarJamController:
	var ctrl := CarJamControllerScript.new()
	root.add_child(ctrl)
	ctrl.load_level(_build_level())
	return ctrl

func _expect(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("  [PASS] %s" % name)
	else:
		print("  [FAIL] %s%s" % [name, (" - " + detail) if detail != "" else ""])
		_failures.append(name)

func _summary() -> void:
	print("=== %d failures ===" % _failures.size())


func _test_level_data() -> void:
	print("\n[level_data] checking Level 1 layout")
	var lvl := _build_level()
	_expect(lvl != null, "level_001.tres loads as CarJamLevelData")
	if lvl == null:
		return
	var r: Dictionary = CarJamLevelValidator.validate(lvl)
	_expect(bool(r.get("ok", false)), "level validates", str(r.get("errors", [])))
	_expect(lvl.vehicles.size() == 6, "6 vehicles", "got %d" % lvl.vehicles.size())
	_expect(lvl.passenger_groups.size() == 6, "6 passenger groups", "got %d" % lvl.passenger_groups.size())
	_expect(lvl.board_size == Vector2i(5, 5), "board is 5x5", str(lvl.board_size))
	_expect(lvl.parking_slots_count == 8, "8 parking slots", "got %d" % lvl.parking_slots_count)
	# Every vehicle footprint must fit on the board and no two may overlap.
	var seen := {}
	var overlap := false
	for v in lvl.vehicles:
		for cell in v.get_occupied_cells():
			if seen.has(cell):
				overlap = true
			seen[cell] = v.id
			if cell.x < 0 or cell.y < 0 or cell.x >= lvl.board_size.x or cell.y >= lvl.board_size.y:
				overlap = true
	_expect(not overlap, "no vehicle overlaps and all fit on the board")


func _test_initial_availability() -> void:
	print("\n[initial availability] buses that can legally leave the board")
	var ctrl := _make_controller()
	var free_count := 0
	var blocked_count := 0
	for vid in ctrl.vehicles.keys():
		var v = ctrl.vehicles[vid]
		var res: Dictionary = ctrl.board.check_swept_escape(v)
		if bool(res.get("can_escape", false)):
			free_count += 1
		else:
			blocked_count += 1
	_expect(free_count > 0, "at least one bus can escape initially", "free=%d" % free_count)
	_expect(blocked_count > 0, "at least one bus is blocked initially", "blocked=%d" % blocked_count)
	_expect(free_count + blocked_count == ctrl.vehicles.size(), "every bus was evaluated")


func _test_solver_finds_solution() -> void:
	print("\n[solver] finding a winning path")
	var lvl := _build_level()
	var res: Dictionary = CarJamPuzzleSolver.solve(lvl, 50000)
	_expect(bool(res.get("solvable", false)), "solver finds a winning path", str(res.get("reason", "")))
	if bool(res.get("solvable", false)):
		var moves: Array = res.get("moves", [])
		_expect(moves.size() > 0, "solution has at least one move")
		_expect(moves.size() == lvl.ideal_moves, "solution length matches ideal_moves", "moves=%d ideal=%d" % [moves.size(), lvl.ideal_moves])
		print("  solution length: %d moves" % moves.size())


func _test_passenger_capacity_match() -> void:
	print("\n[capacity] per-colour demand equals per-colour capacity")
	var lvl := _build_level()
	var demand: Dictionary = lvl.get_total_demand_by_color()
	var capacity: Dictionary = lvl.get_total_capacity_by_color()
	_expect(demand.size() > 0, "level has demand")
	for col in demand.keys():
		_expect(int(demand[col]) == int(capacity.get(col, 0)), "%s demand %d == capacity %d" % [col, demand[col], capacity.get(col, 0)])
	_expect(demand == capacity, "capacity and demand match for every colour")


func _test_bay_allocation() -> void:
	print("\n[bay] allocation determinism + release")
	var ctrl := _make_controller()
	var pm = ctrl.parking
	var first: int = pm.reserve_slot(1)
	_expect(first != -1, "first reservation succeeds")
	var second: int = pm.reserve_slot(2)
	_expect(second != -1, "second reservation succeeds")
	_expect(first != second, "two reservations get different bays")
	pm.confirm_arrival(first, 1)
	pm.release_slot(first)
	_expect(pm.find_available_slot() == first, "released bay becomes available again")


func _test_full_game_flow() -> void:
	print("\n[full game flow] drive one bus all the way through a bay")
	var ctrl := _make_controller()
	_expect(ctrl.state == CarJamControllerScript.GameState.PLAYING, "starts in PLAYING")

	# Register the level's passengers so the controller's conservation audit has
	# the authoritative set to compare against.
	var pax: Array = []
	var pid := 0
	for g in ctrl.level_data.passenger_groups:
		for i in range(g.initial_count):
			pax.append({"id": pid, "color_id": g.color_id, "group_id": g.group_id, "state": "PENDING"})
			pid += 1
	ctrl.register_passengers(pax)

	var vid := -1
	for id in ctrl.vehicles.keys():
		var v = ctrl.vehicles[id]
		if v.can_dispatch() and bool(ctrl.board.check_swept_escape(v).get("can_escape", false)):
			vid = int(id)
			break
	_expect(vid != -1, "found a bus that can escape")

	if vid == -1:
		return

	var ok: bool = ctrl.tap_vehicle(vid)
	_expect(ok, "tap %d accepted" % vid)
	var veh = ctrl.vehicles[vid]
	var slot_id: int = veh.reserved_slot
	_expect(slot_id != -1, "bus %d reserved bay %d" % [vid, slot_id])

	ctrl.on_vehicle_arrived_at_slot(vid, slot_id, ctrl.session_token)
	_expect(veh.state == VehicleModelScript.VehicleState.PARKED, "bus %d is PARKED" % vid)
	_expect(veh.passenger_occupancy == 0, "bus %d starts empty" % vid)

	# Fill it with its own colour and let it leave.
	var boarded := 0
	for key in ctrl.authoritative_passengers.keys():
		var p: Dictionary = ctrl.authoritative_passengers[key]
		if String(p.get("color_id", "")) == String(veh.color_id) and boarded < veh.capacity:
			p["state"] = "BOARDED"
			ctrl.queue.board_group(int(p.get("group_id", 0)), 1)
			boarded += 1
	veh.passenger_occupancy = boarded
	veh.state = VehicleModelScript.VehicleState.FULL
	ctrl.on_vehicle_departed_from_slot(vid, slot_id, ctrl.session_token)
	_expect(veh.state == VehicleModelScript.VehicleState.COMPLETED, "bus %d COMPLETED after departing" % vid)
	_expect(ctrl.parking.get_slot(slot_id).state == CarJamParkingManager.SlotState.FREE, "bay %d freed after departure" % slot_id)


func _test_restart() -> void:
	print("\n[restart] restores a fresh board")
	var ctrl := _make_controller()
	var vid := -1
	for id in ctrl.vehicles.keys():
		var v = ctrl.vehicles[id]
		if v.can_dispatch() and bool(ctrl.board.check_swept_escape(v).get("can_escape", false)):
			vid = int(id)
			break
	if vid != -1:
		ctrl.tap_vehicle(vid)
		ctrl.on_vehicle_arrived_at_slot(vid, ctrl.vehicles[vid].reserved_slot, ctrl.session_token)
		_expect(ctrl.vehicles[vid].state == VehicleModelScript.VehicleState.PARKED, "bus parked before restart")

	ctrl.restart_level()
	_expect(ctrl.state == CarJamControllerScript.GameState.PLAYING, "game back to PLAYING")
	_expect(ctrl.vehicles.size() == 6, "6 vehicles restored", "got %d" % ctrl.vehicles.size())
	var any_parked := false
	for id in ctrl.vehicles.keys():
		if ctrl.vehicles[id].state == VehicleModelScript.VehicleState.PARKED:
			any_parked = true
	_expect(not any_parked, "no vehicle is still parked after restart")


func _test_extra_bay_runtime() -> void:
	print("\n[plus bay] runtime activation")
	# Plus bays start at Level 2; Level 1 has none.
	var ctrl := CarJamControllerScript.new()
	root.add_child(ctrl)
	ctrl.load_level(ResourceLoader.load("res://levels/level_002.tres") as CarJamLevelData)
	var pm = ctrl.parking
	var before: int = pm.get_slot_count()
	var plus_ids: Array = ctrl.level_data.plus_slot_ids
	_expect(not plus_ids.is_empty(), "level declares plus bays", str(plus_ids))
	if plus_ids.is_empty():
		return
	var target: int = int(plus_ids[0])
	_expect(pm.get_slot(target).is_unlocked == false, "plus bay starts locked")
	var ok: bool = ctrl.unlock_parking_slot(target)
	_expect(ok, "plus bay unlocks at runtime")
	_expect(pm.get_slot(target).is_unlocked, "plus bay is unlocked now")
	_expect(pm.get_slot_count() == before, "slot count unchanged by unlocking")


func _test_no_double_reservation() -> void:
	print("\n[no double reservation] simultaneous reservations get unique bays")
	var ctrl := _make_controller()
	var pm = ctrl.parking
	var taken: Dictionary = {}
	var duplicate := false
	for id in ctrl.vehicles.keys():
		var sid: int = pm.reserve_slot(int(id))
		if sid == -1:
			continue
		if taken.has(sid):
			duplicate = true
		taken[sid] = id
	_expect(not duplicate, "every reservation got a unique bay")
	_expect(taken.size() > 0, "at least one bay was reserved")


func _test_jumble_preserves_bus_multiset() -> void:
	print("\n[jumble] booster keeps the same set of buses")
	var ctrl := _make_controller()
	var before: Dictionary = {}
	for id in ctrl.vehicles.keys():
		var v = ctrl.vehicles[id]
		before[v.color_id] = int(before.get(v.color_id, 0)) + 1
	var ok: bool = ctrl.try_jumble_buses(true)
	_expect(ok, "jumble booster runs")
	var after: Dictionary = {}
	for id in ctrl.vehicles.keys():
		var v = ctrl.vehicles[id]
		after[v.color_id] = int(after.get(v.color_id, 0)) + 1
	_expect(after == before, "jumble preserves the per-colour bus multiset", "%s vs %s" % [str(after), str(before)])

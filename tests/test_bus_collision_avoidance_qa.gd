extends SceneTree

const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

## Frames a released bus needs to pull clear of the cell it was parked in.


var failures: int = 0
var passes: int = 0

func _init() -> void:
	call_deferred("_run_qa")

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("  [PASS] %s" % msg)
	else:
		failures += 1
		print("  [FAIL] %s" % msg)

func _run_qa() -> void:
	print("\n=================================================================")
	print("=== RUNNING BUS MOVEMENT COLLISION AVOIDANCE & SMOKE QA SUITE ===")
	print("=================================================================\n")

	await test_rapid_multiple_dispatches_no_collision()
	await test_exhaust_smoke_lifecycle()
	await test_single_bus_smooth_arrival()
	await test_level_2_rapid_dispatches_no_collision()

	print("\n=================================================================")
	print("QA Test Results: %d Passed, %d Failed" % [passes, failures])
	print("=================================================================\n")
	quit(0 if failures == 0 else 1)

## Loads an explicit level into the scene.
## The gameplay scene otherwise picks its level from GameController/SaveManager,
## which means the level this test runs against changes with the player's save
## file - the assertions below (bus ids 3/4/5, 240 passengers) are only
## meaningful on Level 1.
func _load_level(lvl: CarJamLevel, level_num: int) -> void:
	var res := ResourceLoader.load("res://levels/level_%03d.tres" % level_num) as CarJamLevelData
	if res == null:
		push_error("[QA] Failed to load level_%03d.tres" % level_num)
		return
	lvl.controller.load_level(res)
	lvl._setup_visuals(res)
	for f in 10: await process_frame

## The rotation the motion plan docks a bus at: the bay angle plus the offset
## that maps the bus's travel direction into the bay frame. A DOWN bus reverses
## into its bay, a LEFT/RIGHT bus swings in side-on.
static func _planned_dock_rotation(direction: int, slot_rot: float) -> float:
	match direction:
		CarJamVehicleData.Direction.DOWN: return PI + slot_rot
		CarJamVehicleData.Direction.UP: return slot_rot
		CarJamVehicleData.Direction.LEFT: return PI / 2.0 + slot_rot
		CarJamVehicleData.Direction.RIGHT: return -PI / 2.0 + slot_rot
	return slot_rot

func test_rapid_multiple_dispatches_no_collision() -> void:
	await _verify_rapid_releases(1)


func _verify_rapid_releases(level_num: int) -> void:
	var lvl = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await _load_level(lvl, level_num)
	lvl.set_process(false)
	var ctrl: CarJamController = lvl.controller
	var accepted: Array[int] = []
	var rejected: Dictionary = {}
	var escapes: Array[int] = []
	for v in ctrl.vehicles.values():
		if v.can_dispatch() and ctrl.board.check_swept_escape(v).get("can_escape",false):
			escapes.append(v.id)
	_assert(escapes.size()>=2,"Multiple legal escape directions exist")
	for vid in escapes:
		var vv: VehicleView = lvl.vehicle_views[vid]
		var original := vv.global_position
		var free_count := ctrl.parking.get_available_slot_count()
		var moves := ctrl.move_count
		if ctrl.tap_vehicle(vid):
			accepted.append(vid)
			_assert(not ctrl.tap_vehicle(vid),"Duplicate tap rejected")
		else:
			rejected[vid]=original
			_assert(ctrl.parking.get_available_slot_count()==free_count and ctrl.move_count==moves,"Rejected tap cannot consume bay or move")
			_assert(vv.global_position.is_equal_approx(original) and vv._arrow_visible,"Rejected vehicle stays at origin with arrow")
	var overlap := false
	for f in 180:
		lvl._tick_bus_transit_simulation(1.0/60.0)
		for d in lvl._active_dispatches:
			var pose: Dictionary=lvl._traffic_view_pose(d.view)
			var hull=lvl._traffic_hull(d.view,pose.pos,pose.rot,pose.scale)
			if lvl._traffic_static_conflict([hull],lvl._traffic_static_hulls(d.vehicle_id,true))!=-1:
				overlap=true
		if lvl._active_dispatches.is_empty():
			break
	_assert(not accepted.is_empty(),"At least one accepted route")
	_assert(not overlap,"Zero vehicle hull intersections from first motion through parking apron")
	_assert(lvl._active_dispatches.is_empty() and ctrl.route_reservations.size()==0,"Accepted trips completed and released route")
	for vid in accepted:
		_assert(ctrl.vehicles[vid].state==VehicleModel.VehicleState.PARKED,"Accepted trip docked")
	for vid in rejected:
		_assert(ctrl.vehicles[vid].state==VehicleModel.VehicleState.ON_BOARD and lvl.vehicle_views[vid].global_position.is_equal_approx(rejected[vid]),"Rejected trip never auto-dispatched")
	lvl.queue_free()
	await process_frame


func test_exhaust_smoke_lifecycle() -> void:
	print("\n--- TEST 2: Exhaust Smoke Lifecycle (Moving vs Parked vs Departing) ---")
	var lvl = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await _load_level(lvl, 1)

	var ctrl: CarJamController = lvl.controller
	# The smoke emitter is created lazily on the first movement so a parked board
	# of 18 buses does not allocate 18 particle systems up front.
	var escapable: Array[int] = []
	for vid in ctrl.vehicles.keys():
		var vm: VehicleModel = ctrl.vehicles[vid]
		if vm.can_dispatch() and ctrl.board.check_swept_escape(vm).get("can_escape", false):
			escapable.append(int(vid))
		if escapable.size() >= 1:
			break
	_assert(escapable.size() >= 1, "Level 1 has at least 1 escapable bus")
	if escapable.is_empty():
		lvl.queue_free()
		return

	var vv: VehicleView = lvl.vehicle_views[escapable[0]]
	_assert(vv._exhaust_smoke == null, "Smoke emitter is not allocated until the bus first moves")

	lvl._on_vehicle_tapped(escapable[0])
	for f in 3: await process_frame
	_assert(vv._exhaust_smoke != null, "Smoke emitter is allocated once the bus starts moving")
	_assert(vv._exhaust_smoke != null and vv._exhaust_smoke.emitting, "Smoke starts emitting while bus is in transit")

	# Wait until bus parks
	var t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await process_frame
		if vv.is_in_parking:
			break

	_assert(vv.is_in_parking, "Bus reached parking slot")
	_assert(vv._exhaust_smoke != null and not vv._exhaust_smoke.emitting, "Smoke stops emitting once bus is parked")

	lvl.queue_free()
	for f in 5: await process_frame

func test_single_bus_smooth_arrival() -> void:
	print("\n--- TEST 3: Single Bus Smooth Arrival Duration & Precision ---")
	var lvl = CarJamLevelScene.instantiate()
	root.add_child(lvl)
	await _load_level(lvl, 1)

	var vv3: VehicleView = lvl.vehicle_views[3]
	var t_start = Time.get_ticks_msec() / 1000.0
	lvl._on_vehicle_tapped(3)

	while Time.get_ticks_msec() / 1000.0 - t_start < 2.0:
		await process_frame
		if vv3.is_in_parking:
			break

	var elapsed = (Time.get_ticks_msec() / 1000.0) - t_start
	print("  Single bus arrival elapsed: %.3fs" % elapsed)
	_assert(elapsed <= 1.2, "Single bus arrival took approximately 0.8s - 1.0s (measured %.2fs)" % elapsed)

	# The bus must dock at exactly the orientation the motion plan computed.
	# Comparing against the bay's "up" axis directly is wrong: the bus keeps its
	# own travel direction in the bay frame, so a DOWN bus reverses in and a
	# LEFT/RIGHT bus swings in side-on.
	var veh = lvl.controller.vehicles[3]
	var slot_id: int = veh.reserved_slot if veh != null else -1
	_assert(slot_id >= 0, "Bus 3 reserved a parking slot")
	if slot_id >= 0:
		var slot_rot: float = lvl.slot_views[slot_id].rotation
		var expected_rot: float = _planned_dock_rotation(veh.direction, slot_rot)
		var ang_err: float = absf(rad_to_deg(angle_difference(vv3.rotation, expected_rot)))
		print("  Docked rotation %.2f deg vs planned %.2f deg" % [rad_to_deg(vv3.rotation), rad_to_deg(expected_rot)])
		_assert(ang_err < 1.0, "Bus docked precisely at its planned bay orientation (angular error %.2f deg < 1.0 deg)" % ang_err)

	lvl.queue_free()
	for f in 5: await process_frame

func test_level_2_rapid_dispatches_no_collision() -> void:
	await _verify_rapid_releases(2)

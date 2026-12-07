extends SceneTree

const CarJamLevelScene = preload("res://scenes/gameplay/car_jam_level.tscn")

func _init() -> void:
	call_deferred("_run_qa")

func _assert(cond: bool, msg: String) -> void:
	if not cond:
		printerr("[FAIL] %s" % msg)
		quit(1)
	else:
		print("  [PASS] %s" % msg)

func _run_qa() -> void:
	print("\n=================================================================")
	print("=== QA VERIFICATION: SERIALIZED BUS DEPARTURE QUEUE ===")
	print("=================================================================\n")

	var vp := SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)

	var lvl: CarJamLevel = CarJamLevelScene.instantiate() as CarJamLevel
	vp.add_child(lvl)
	if not lvl.is_node_ready():
		lvl._ready()

	lvl._update_layout(Vector2(720, 1280))
	await process_frame
	lvl.set_process(false)

	var ctrl = lvl.controller
	_assert(ctrl != null, "Controller initialized")

	# Select two clear buses with distinct colors that can be fully served
	# by the actual starting loop, without additional feeder refills.
	var counts: Dictionary={}
	for row in lvl._circulating_rows:
		for person in row.passengers:
			counts[person["color_id"]]=int(counts.get(person["color_id"],0))+1
	var dispatchable: Array[int] = []
	var selected_colors: Array[String]=[]
	for vid in ctrl.vehicles:
		var v = ctrl.vehicles[vid]
		if v.can_dispatch() and ctrl.board.check_swept_escape(v)["can_escape"] and not selected_colors.has(v.color_id) and counts.get(v.color_id,0)>=v.capacity:
			dispatchable.append(vid)
			selected_colors.append(v.color_id)
			if dispatchable.size()>=2:break

	_assert(dispatchable.size() >= 2, "Found at least 2 dispatchable buses for test")

	var vid_a = dispatchable[0]
	var vid_b = dispatchable[1]

	print("[QA] Dispatching Bus A (%d)..." % vid_a)
	_assert(ctrl.tap_vehicle(vid_a), "First dispatch accepted")
	for frame in 180:
		lvl._tick_bus_transit_simulation(1.0/60.0)
		if ctrl.vehicles[vid_a].state==VehicleModel.VehicleState.PARKED:
			break

	print("[QA] Dispatching Bus B (%d)..." % vid_b)
	_assert(ctrl.tap_vehicle(vid_b), "Second dispatch accepted")
	for frame in 180:
		lvl._tick_bus_transit_simulation(1.0/60.0)
		if ctrl.vehicles[vid_b].state==VehicleModel.VehicleState.PARKED:
			break

	var vm_a = ctrl.vehicles[vid_a]
	var vm_b = ctrl.vehicles[vid_b]
	var slot_a = vm_a.reserved_slot
	var slot_b = vm_b.reserved_slot
	var vv_a: VehicleView = lvl.vehicle_views[vid_a]
	var vv_b: VehicleView = lvl.vehicle_views[vid_b]

	_assert(slot_a != -1 and slot_b != -1 and slot_a != slot_b, "Buses parked in separate bays")

	print("[QA] Bus A in slot %d, Bus B in slot %d" % [slot_a, slot_b])

	# Trigger departure of Bus A
	print("[QA] Filling Bus A (%d)..." % vid_a)
	_fill_vehicle(lvl, vid_a)
	_assert(lvl._is_bus_departing, "Bus A departure started immediately (_is_bus_departing == true)")
	_assert(lvl._departure_queue.is_empty(), "Departure queue is initially empty")

	# Immediately trigger departure of Bus B while Bus A is departing
	print("[QA] Immediately filling Bus B (%d) while Bus A is in transit..." % vid_b)
	_fill_vehicle(lvl, vid_b)
	_assert(lvl._departure_queue.size() == 1, "Bus B departure successfully queued (_departure_queue.size() == 1)")
	_assert(lvl._departure_queue[0]["vehicle_id"] == vid_b, "Bus B is front of departure queue")

	# Sample frames to verify that Bus B remains parked while Bus A departs
	var road_y = lvl.departure_road_y
	var overlap_count := 0
	var bus_b_moved_prematurely := false
	var initial_b_pos = vv_b.position

	for frame in 300:
		var departing_a: bool = lvl._departing_vehicle_id==vid_a
		if departing_a and is_instance_valid(vv_b) and vv_b.position.distance_to(initial_b_pos)>0.01:
			bus_b_moved_prematurely=true
		var buses_on_road:=0
		if is_instance_valid(vv_a) and vv_a.visible and vv_a.get_parent()==lvl.transit_layer and absf(vv_a.position.y-road_y)<25.0:
			buses_on_road+=1
		if is_instance_valid(vv_b) and vv_b.visible and vv_b.get_parent()==lvl.transit_layer and absf(vv_b.position.y-road_y)<25.0:
			buses_on_road+=1
		if buses_on_road>1:overlap_count+=1
		lvl._tick_bus_transit_simulation(1.0/60.0)
		if ctrl.vehicles[vid_a].state==VehicleModel.VehicleState.COMPLETED and ctrl.vehicles[vid_b].state==VehicleModel.VehicleState.COMPLETED:
			break
		await process_frame

	_assert(not bus_b_moved_prematurely, "Bus B remained safely stationary in its bay while Bus A departed")
	_assert(overlap_count == 0, "Zero simultaneous buses on departure roadway (100% collision prevention)")
	_assert(lvl._departure_queue.is_empty(), "Bus B successfully dequeued and finished its departure")

	# Check both slots freed
	var state_a = ctrl.parking.get_slot(slot_a).state
	var state_b = ctrl.parking.get_slot(slot_b).state
	_assert(state_a == CarJamParkingManager.SlotState.FREE, "Slot A freed after departure")
	_assert(state_b == CarJamParkingManager.SlotState.FREE, "Slot B freed after departure")

	_assert(ctrl.verify_passenger_conservation().ok,"Real passenger accounting remains balanced")
	_assert(ctrl.route_reservations.size()==0,"All departure reservations released")
	print("\n=================================================================")
	print("=== ALL DEPARTURE QUEUE SERIALIZATION TESTS PASSED ===")
	print("=================================================================\n")
	quit(0)


# Complete real passenger transactions while pausing only the presentation
# simulation. This isolates departure timing without fabricating occupancy.
func _fill_vehicle(lvl: CarJamLevel, vid: int) -> void:
	var v: VehicleModel=lvl.controller.vehicles[vid]
	for slot in lvl._circulating_slots:
		var row=slot["row"]
		if row==null:continue
		for p in row.passengers.duplicate():
			if v.is_full():break
			if p["color_id"]!=v.color_id:continue
			assert(lvl.controller.try_reserve_boarding(p["id"],vid,v.color_id,p["group_id"]))
			row.passengers.erase(p)
			lvl.circulating_ids.erase(p["id"])
			if row.passengers.is_empty():
				slot["row"]=null
				lvl._circulating_rows.erase(row)
			lvl._on_individual_boarded(p["id"],vid,v.color_id,lvl.controller.session_token)
		if v.is_full():break
	assert(v.is_full() and v.state in [VehicleModel.VehicleState.FULL,VehicleModel.VehicleState.DEPARTING])

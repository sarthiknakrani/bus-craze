extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _rect(x: float, y: float, w: float, h: float) -> VehicleRouteReservation.SweptHull:
	return VehicleRouteReservation.SweptHull.new(PackedVector2Array([Vector2(x,y),Vector2(x+w,y),Vector2(x+w,y+h),Vector2(x,y+h)]))

func _run() -> void:
	var registry := VehicleRouteReservation.new()
	assert(registry.reserve(1,1,[_rect(0,0,5,1)],5,1))
	assert(not registry.reserve(2,2,[_rect(2,-2,1,5)],5,1),"Crossing route rejected regardless of timing")
	assert(registry.reserve(3,3,[_rect(0,3,5,1)],5,1),"Disjoint route allowed")
	assert(not registry.reserve(4,3,[_rect(0,6,5,1)],5,1),"Destination cannot be shared")
	registry.release(1)
	assert(registry.reserve(2,2,[_rect(2,-2,1,4)],5,1),"Released route reusable")
	registry.clear()
	assert(registry.size()==0)
	print("[PASS] Crossing/disjoint routes, destination exclusivity and release")
	var gc=root.get_node("GameController")
	gc.current_level_number=1
	var l:=CarJamLevel.new()
	root.add_child(l)
	await process_frame
	l.set_process(false)
	var ctrl:=l.controller
	var id: int=-1
	for v in ctrl.vehicles.values():
		if v.can_dispatch() and ctrl.board.check_swept_escape(v).get("can_escape",false):
			id=v.id
			break
	assert(id!=-1)
	var v:VehicleModel=ctrl.vehicles[id]
	var original:Vector2=l.vehicle_views[id].global_position
	var free_count:=ctrl.parking.get_available_slot_count()
	var moves:=ctrl.move_count
	assert(ctrl.tap_vehicle(id))
	assert(ctrl.route_reservations.has(id))
	var slot:=v.reserved_slot
	for f in 15:
		l._tick_bus_transit_simulation(1.0/60)
	assert(l.cancel_active_dispatch(id))
	for f in 100:
		l._tick_bus_transit_simulation(1.0/60)
		if l._active_dispatches.is_empty(): break
	assert(v.state==VehicleModel.VehicleState.ON_BOARD)
	assert(l.vehicle_views[id].global_position.distance_to(original)<0.1)
	assert(ctrl.route_reservations.size()==0 and not ctrl.board.is_in_flight(id))
	assert(ctrl.move_count==moves and ctrl.parking.get_available_slot_count()==free_count)
	assert(l.vehicle_views[id]._arrow_visible)
	ctrl.on_vehicle_arrived_at_slot(id,slot,ctrl.session_token)
	assert(v.state==VehicleModel.VehicleState.ON_BOARD)
	print("[PASS] Mid-route cancellation returns to original board cells, releases bay, rejects stale arrival")
	assert(ctrl.tap_vehicle(id))
	for f in 8:
		l._tick_bus_transit_simulation(1.0/60)
	l.vehicle_views[id].free()
	l._tick_bus_transit_simulation(1.0/60)
	assert(v.state==VehicleModel.VehicleState.ON_BOARD and is_instance_valid(l.vehicle_views[id]))
	assert(ctrl.route_reservations.size()==0 and ctrl.parking.get_available_slot_count()==free_count)
	assert(l.vehicle_views[id].global_position.distance_to(original)<0.1)
	print("[PASS] Missing visual restored without losing slot or duplicating model")
	assert(ctrl.tap_vehicle(id))
	for f in 180:
		l._tick_bus_transit_simulation(1.0/60)
		if l._active_dispatches.is_empty(): break
	assert(v.state==VehicleModel.VehicleState.PARKED)
	assert(ctrl.route_reservations.size()==0 and not ctrl.board.is_in_flight(id))
	l.queue_free()
	await process_frame
	print("[PASS] Cancelled vehicle can be explicitly dispatched and dock normally")
	quit()

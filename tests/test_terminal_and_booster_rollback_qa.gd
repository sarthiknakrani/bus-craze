extends SceneTree
func _init():call_deferred("_run")
func _run():
	var gc=root.get_node("GameController")
	gc.current_level_number=1
	var level:=CarJamLevel.new()
	root.add_child(level)
	await process_frame
	level.set_process(false)
	var ctrl:=level.controller
	var snap:=level.get_runtime_track_snapshot()
	assert(snap.vacant_loop_slots==0)
	var sm=root.get_node("SaveManager")
	sm.wipe()
	sm.set_coins(200)
	var vid:int=ctrl.vehicles.keys()[0]
	var original_grid:=ctrl.board.snapshot()
	sm.add_booster("extra_bay",1)
	var old_path:String=sm._path
	sm._path=old_path.path_join("invalid/save.cfg")
	ctrl._vip_used_this_level=true
	level._fly_bus_to_vip_slot(vid)
	assert(ctrl.vehicles[vid].state==VehicleModel.VehicleState.ON_BOARD)
	assert(ctrl.board.snapshot()==original_grid and sm.get_booster_count("extra_bay")==1)
	assert(ctrl.parking.get_slot(0).state==CarJamParkingManager.SlotState.FREE)
	sm._path=old_path
	# Direct invalid departure cannot discard the remaining passengers.
	var slot:=ctrl.parking.reserve_slot(vid)
	assert(slot>=0)
	assert(ctrl.parking.confirm_arrival(slot,vid))
	ctrl.vehicles[vid].state=VehicleModel.VehicleState.PARKED
	ctrl.vehicles[vid].reserved_slot=slot
	ctrl.on_vehicle_cleared_slot(vid,slot,ctrl.session_token)
	ctrl.on_vehicle_departed_from_slot(vid,slot,ctrl.session_token)
	assert(ctrl.vehicles[vid].state==VehicleModel.VehicleState.PARKED)
	assert(ctrl.parking.get_slot(slot).vehicle_id==vid)
	print("[PASS] Failed paid VIP and premature departure leave ownership and passengers intact")
	level.free()
	quit()

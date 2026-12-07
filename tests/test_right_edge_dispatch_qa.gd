extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gc = root.get_node("GameController")
	for window_size in [Vector2i(390,844), Vector2i(810,1753), Vector2i(320,568)]:
		root.size = window_size
		gc.current_level_number = 1
		var level := CarJamLevel.new()
		root.add_child(level)
		await process_frame
		level.set_process(false)
		var bus: VehicleView = level.vehicle_views[3]
		assert(is_equal_approx(bus.scale.x, level._get_board_bus_scale() * 0.90))
		assert(level.controller.tap_vehicle(4))
		for frame in 65:
			level._tick_bus_transit_simulation(1.0/60.0)
		assert(level.vehicle_views[4].is_in_parking)
		bus.play_blocked_shake()
		assert(bus._is_shaking)
		assert(level.controller.tap_vehicle(3))
		assert(not bus._is_shaking and not bus._shake_tween.is_valid())
		var plan: BusMotionPlan = level._active_dispatches[0].plan
		# The first flank waypoint must not be behind the straight exit.
		assert(plan.transit_waypoints[2].x >= plan.board_clear_point.x - 0.01 or plan.transit_waypoints.size() == 4)
		var yellow_started := false
		for frame in 240:
			if not yellow_started and level.controller.board.check_swept_escape(level.controller.vehicles[1]).get("can_escape",false):
				yellow_started = level.controller.tap_vehicle(1)
			level._tick_bus_transit_simulation(1.0/60.0)
			for d in level._active_dispatches:
				assert(not d.get("settling", false), "No forced recovery")
			if level._active_dispatches.is_empty() and yellow_started:
				break
		assert(yellow_started)
		assert(level._active_dispatches.is_empty())
		assert(level.controller.vehicles[3].state == VehicleModel.VehicleState.PARKED)
		assert(level.controller.vehicles[1].state == VehicleModel.VehicleState.PARKED)
		assert(bus.is_in_parking)
		print("[PASS] Right-edge red bus and yellow follow-up at ", window_size)
		level.queue_free()
		await process_frame
	quit(0)

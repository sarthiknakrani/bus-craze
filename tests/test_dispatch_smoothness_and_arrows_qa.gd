extends SceneTree

# Automated QA test:
# 1. Bus Arrow Removal on Board vs Parked
# 2. Smooth C1 Transit Curvature
# 3. Rapid Legal Multi-Bus Dispatch and Docking

const CarJamVehicleData := preload("res://data/vehicle_data.gd")
const VehicleMovement := preload("res://scripts/gameplay/vehicle_movement.gd")
const BusMotionPlanClass := preload("res://scripts/gameplay/bus_motion_plan.gd")
const CarJamLevel := preload("res://scripts/gameplay/car_jam_level.gd")
const VehicleViewClass := preload("res://scripts/gameplay/vehicle_view.gd")

func _init() -> void:
	call_deferred("_run")

# Regression: sample the real movement function, not just the end pose.
# Cover every authored vehicle and regular/paid bay at 30, 60 and 120 FPS.
func _verify_all_parking_approaches() -> bool:
	var gc = root.get_node("GameController")
	var probe := Node2D.new()
	var route_count := 0
	var failure_count := 0
	var worst_dock_error := 0.0
	var worst_turn_error := 0.0
	var min_dock_frames := 999
	for level_id in range(1, 7):
		gc.current_level_number = level_id
		var level: CarJamLevel = CarJamLevel.new()
		root.add_child(level)
		await process_frame
		var data := level.controller.level_data
		var cell := level._get_current_cell_size()
		var xf := level.transit_layer.get_global_transform_with_canvas().affine_inverse()
		var vp_size := level.get_viewport().get_visible_rect().size
		var bounds := Rect2(xf * Vector2(3.0, 40.0), (xf * (vp_size - Vector2(3.0, 40.0))) - (xf * Vector2(3.0, 40.0)))
		for vd in data.vehicles:
			var view: VehicleView = level.vehicle_views[vd.id]
			var start := level.board_root.transform * view.position
			for slot_id in range(1, level.slot_views.size()):
				var slot := level.slot_views[slot_id]
				var target := level._get_slot_world_pos(slot_id)
				var corridor: Array[Vector2i] = []
				var park_scale := level._get_parking_bus_scale(view) * level.parking_root.scale.x
				var plan := BusMotionPlanClass.compute_motion_plan(vd.id, 1, slot_id, start, view.rotation, view.scale, vd.direction, vd.anchor, vd.footprint, data.board_size, cell, level.board_root.transform, corridor, target, slot.rotation, Vector2.ONE * park_scale, bounds)
				var length := plan.total_curve_length
				var entry_length := plan.approach_corridor_pos.distance_to(target)
				var bay_front := Vector2.UP.rotated(slot.rotation)
				route_count += 1
				var route_failed := false
				for fps in [30, 60, 120]:
					var dt := 1.0 / float(fps)
					var previous_t := -1.0
					var dock_frames := 0
					probe.rotation = view.rotation
					var steps := ceili(plan.duration * fps)
					for frame in range(steps + 1):
						var clock := minf(1.0, float(frame) * dt / plan.duration)
						var t := VehicleMovement.dispatch_path_progress(clock, plan.curve)
						if t < previous_t:
							route_failed = true
						previous_t = t
						VehicleMovement.update_dispatch_transform(t, plan.curve, probe, plan.final_scale, plan.start_scale, true, plan.front_native, true, plan.final_rot_target, plan.clear_t, null, -1, 0, [], dt)
						if not is_zero_approx(float(probe.get_meta("drift_bank_rad", 1.0))) or not is_zero_approx(float(probe.get_meta("drift_intensity", 1.0))):
							route_failed = true
						var tail := (1.0 - t) * length
						var nose := plan.front_native.rotated(probe.rotation)
						if tail <= entry_length + 45.0 and tail > 3.0:
							var offset := t * length
							var actual := (plan.curve.sample_baked(minf(length, offset + 1.0)) - plan.curve.sample_baked(maxf(0.0, offset - 1.0))).normalized()
							if actual.length_squared() > 0.5:
								var turn_err := absf(rad_to_deg(nose.angle_to(actual)))
								worst_turn_error = maxf(worst_turn_error, turn_err)
								if turn_err > 15.0:
									route_failed = true
						if tail <= entry_length - 4.0:
							dock_frames += 1
							var dock_err := absf(rad_to_deg(nose.angle_to(bay_front)))
							worst_dock_error = maxf(worst_dock_error, dock_err)
							if dock_err > 2.0:
								route_failed = true
					min_dock_frames = mini(min_dock_frames, dock_frames)
					if dock_frames < 3 or probe.position.distance_to(target) > 0.01 or absf(angle_difference(probe.rotation, plan.final_rot_target)) > 0.001:
						route_failed = true
				if route_failed:
					failure_count += 1
					if failure_count <= 12:
						printerr("  [FAIL] Parking approach: L%d bus %d dir %d slot %d" % [level_id, vd.id, vd.direction, slot_id])
		level.queue_free()
		await process_frame
	probe.free()
	print("  Parking regression: %d routes x 3 frame rates; worst dock heading %.2f deg; worst turn heading %.2f deg; min dock frames %d; %d failures" % [route_count, worst_dock_error, worst_turn_error, min_dock_frames, failure_count])
	return failure_count == 0

func _run() -> void:
	print("\n=========================================================================")
	print("=== QA: BUS ANIMATION SMOOTHNESS & 3D ARROW LIFECYCLE ===")
	print("=========================================================================\n")

	var tests_passed := 0
	var total_tests := 0

	# Exercise live 3D visuals rather than the retired 2D sprite proxy.
	var gc = root.get_node("GameController")
	gc.current_level_number = 1
	var cjl: CarJamLevel = CarJamLevel.new()
	root.add_child(cjl)
	await process_frame
	var ctrl = cjl.controller
	assert(ctrl != null and cjl.vehicle_views.size() >= 2)
	for vv: VehicleView in cjl.vehicle_views.values():
		var bus = vv.get_meta("bus_3d", null)
		assert(is_instance_valid(bus), "Every board vehicle must have a 3D visual")
		assert(vv._arrow_visible and bus.arrow_visible)
		assert(is_instance_valid(bus._roof_arrow_node) and bus._roof_arrow_node.visible)
		vv.set_arrow_visible(false)
		assert(not bus.arrow_visible and not bus._roof_arrow_node.visible)
		vv.set_arrow_visible(true)
		assert(bus.arrow_visible and bus._roof_arrow_node.visible)
	tests_passed += 1
	total_tests += 1
	print("  [PASS] All board buses use live 3D arrows and toggle correctly.")

	# Test 3: C1 Tangent Continuity at Parking Approach (p_app)
	print("TEST 3: Verifying C1 Tangent Continuity into Parking Slot")
	var start_pos := Vector2(0, 300)
	var slot_pos := Vector2(100, -80)
	var slot_rot := deg_to_rad(-22.0)
	var target_scale := Vector2(0.6375, 0.6375)

	var corridor: Array[Vector2i] = []
	var footprint: Array[Vector2i] = [Vector2i.ZERO]
	var plan = BusMotionPlanClass.compute_motion_plan(
		1, 100, 5,
		start_pos, 0.0, Vector2.ONE,
		CarJamVehicleData.Direction.UP,
		Vector2i(2, 3), footprint,
		Vector2i(6, 6), 78.0,
		Transform2D(0.0, Vector2.ZERO),
		corridor,
		slot_pos, slot_rot, target_scale,
		Rect2(-200, -300, 400, 800)
	)

	var curve: Curve2D = plan.curve
	assert(curve != null, "Motion plan curve must exist")
	var baked_len: float = curve.get_baked_length()
	assert(baked_len > 100.0, "Curve baked length must be positive")

	print("  Curve points count: ", curve.point_count)
	for p_idx in range(curve.point_count):
		print("    Point %d: pos=%s, in=%s, out=%s" % [p_idx, str(curve.get_point_position(p_idx)), str(curve.get_point_in(p_idx)), str(curve.get_point_out(p_idx))])

	# Sample angular velocity across the entire curve to check for sharp kinks
	var max_angular_step: float = 0.0
	var max_step_t: float = 0.0
	var samples := 200
	var prev_dir := Vector2.ZERO
	for i in range(samples):
		var t := float(i) / float(samples - 1)
		var offset := t * baked_len
		var p0 := curve.sample_baked(maxf(0.0, offset - 1.5))
		var p1 := curve.sample_baked(minf(baked_len, offset + 1.5))
		if p0.distance_to(p1) > 0.01:
			var dir := (p1 - p0).normalized()
			if t >= 0.82 and t <= 0.86:
				print("    t=%.3f, offset=%.1f, p0=%s, p1=%s, dir=%s, deg=%.1f" % [t, offset, str(p0), str(p1), str(dir), rad_to_deg(dir.angle())])
			if i > 0 and prev_dir.length_squared() > 0.5:
				var angle_step := absf(dir.angle_to(prev_dir))
				if angle_step > max_angular_step:
					max_angular_step = angle_step
					max_step_t = t
			prev_dir = dir

	print("  Max angular step between adjacent curve samples (3px step): %.4f rad (%.2f deg) at t=%.3f" % [max_angular_step, rad_to_deg(max_angular_step), max_step_t])
	# Maximum step across 3px should be well under 35 degrees (continuous smooth curvature with zero kinks)
	assert(max_angular_step < deg_to_rad(35.0), "Curve must not have sharp kinks (C1 continuous)")
	tests_passed += 1
	total_tests += 1
	print("  [PASS] Parking approach curve has smooth continuous curvature.\n")

	# Road collision clearance is independently tested by test_bus_collision_avoidance_qa.gd.
	var ids: Array[int] = []
	for k in ctrl.vehicles.keys():
		var vm: VehicleModel = ctrl.vehicles[k]
		if vm.can_dispatch() and ctrl.board.check_swept_escape(vm).get("can_escape", false):
			ids.append(k)
	assert(ids.size() >= 2, "Level 1 needs two legal dispatches")
	ids.resize(2)
	cjl.set_process(false)
	var accepted: Array[int] = []
	var rejected: Array[int] = []
	for k in ids:
		var vv: VehicleView = cjl.vehicle_views[k]
		var original := vv.global_position
		if ctrl.tap_vehicle(k):
			accepted.append(k)
			assert(vv.is_dispatched and not vv._arrow_visible)
		else:
			rejected.append(k)
			assert(vv.global_position.is_equal_approx(original))
			assert(not vv.is_dispatched and vv._arrow_visible)
			assert(ctrl.vehicles[k].state == VehicleModel.VehicleState.ON_BOARD)
	assert(not accepted.is_empty())
	for f in 180:
		cjl._tick_bus_transit_simulation(1.0/60.0)
		if cjl._active_dispatches.is_empty():
			break
	for k in accepted:
		var vv: VehicleView = cjl.vehicle_views[k]
		assert(vv.is_in_parking and not vv._arrow_visible and not vv.get_meta("bus_3d").arrow_visible)
		assert(not vv.get_meta("bus_3d")._roof_arrow_node.visible)
	for k in rejected:
		assert(ctrl.vehicles[k].state == VehicleModel.VehicleState.ON_BOARD, "Rejected tap must not auto-dispatch")
	assert(cjl._active_dispatches.is_empty() and ctrl.route_reservations.size()==0)
	tests_passed += 1
	total_tests += 1
	print("  [PASS] Accepted dispatches docked; rejected taps retained their arrows and never auto-dispatched.")
	cjl.queue_free()
	await process_frame
	total_tests += 1
	if not await _verify_all_parking_approaches():
		quit(1)
		return
	tests_passed += 1
	print("=== ALL %d / %d TESTS PASSED ===" % [tests_passed, total_tests])
	quit(0)

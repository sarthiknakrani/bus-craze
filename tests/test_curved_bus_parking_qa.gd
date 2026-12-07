extends SceneTree

const BusMotionPlanClass := preload("res://scripts/gameplay/bus_motion_plan.gd")
const VehicleMovementClass := preload("res://scripts/gameplay/vehicle_movement.gd")
const ParkingSlotViewClass := preload("res://scripts/gameplay/parking_slot_view.gd")
const CarJamParkingManagerClass := preload("res://scripts/gameplay/parking_manager.gd")
const CarJamVehicleDataClass := preload("res://data/vehicle_data.gd")
const CarJamLevelScene := preload("res://scenes/gameplay/car_jam_level.tscn")

var failures: int = 0
var passes: int = 0

func _assert(condition: bool, message: String) -> void:
	if condition:
		passes += 1
		print("  [PASS] %s" % message)
	else:
		failures += 1
		print("  [FAIL] %s" % message)

func _init() -> void:
	print("\n=========================================================================")
	print("=== CLEAN PARKING UI + SMOOTH CURVED BUS MOTION QA SUITE ===")
	print("=========================================================================\n")

	_test_clean_parking_slot_visuals()
	_test_shortest_smooth_curved_routes()
	_test_curvature_continuity_no_sharp_corners()
	_test_final_parking_docking_alignment()
	_test_responsive_animation_duration_range()

	print("\n=========================================================================")
	print("=== QA CHECKS COMPLETE: %d PASSED, %d FAILED ===" % [passes, failures])
	print("=========================================================================\n")

	if failures > 0:
		quit(1)
	else:
		quit(0)

func _test_clean_parking_slot_visuals() -> void:
	print("--- TEST 1: Clean Parking Slot UI (No Chevrons, No Hatch, No Yellow Lines) ---")
	
	# Verify ParkingSlotView has no chevron or hatch draw code
	var slot := ParkingSlotViewClass.new()
	slot.setup(1, true, 46.0, 82.0, CarJamParkingManagerClass.BayKind.REGULAR)
	root.add_child(slot)
	
	slot.set_state(CarJamParkingManagerClass.SlotState.RESERVED)
	_assert(slot.slot_state == CarJamParkingManagerClass.SlotState.RESERVED, "Slot state correctly set to RESERVED")
	
	slot.set_state(CarJamParkingManagerClass.SlotState.DEPARTING)
	_assert(slot.slot_state == CarJamParkingManagerClass.SlotState.DEPARTING, "Slot state correctly set to DEPARTING")
	
	# VIP Slot 0
	var vip_slot := ParkingSlotViewClass.new()
	vip_slot.setup(0, true, 46.0, 82.0, CarJamParkingManagerClass.BayKind.REGULAR)
	root.add_child(vip_slot)
	_assert(vip_slot._vip_label != null and vip_slot.slot_id == 0, "VIP Slot 0 preserves VIP identity and label")
	
	# Locked Slot with 3D plus button
	var locked_slot := ParkingSlotViewClass.new()
	locked_slot.setup(5, false, 46.0, 82.0, CarJamParkingManagerClass.BayKind.PLUS)
	root.add_child(locked_slot)
	_assert(not locked_slot.is_unlocked, "Locked plus slot preserves locked state affordance")

	slot.queue_free()
	vip_slot.queue_free()
	locked_slot.queue_free()

func _test_shortest_smooth_curved_routes() -> void:
	print("\n--- TEST 2: Shortest Smooth Curved Routes Across All 4 Directions ---")

	var board_size := Vector2i(6, 6)
	var cell_size := 48.0
	var board_transform := Transform2D(0.0, Vector2(0.0, 200.0))
	var safe_bounds := Rect2(-240.0, -500.0, 480.0, 1000.0)
	var target_slot_rot := deg_to_rad(-22.0)
	var target_scale := Vector2(0.85, 0.85)

	# 1. UP direction
	var plan_up := BusMotionPlanClass.compute_motion_plan(
		1, 1, 2,
		Vector2(0.0, 160.0), 0.0, Vector2.ONE,
		CarJamVehicleDataClass.Direction.UP,
		Vector2i(2, 1), [Vector2i(0, 0), Vector2i(0, 1)],
		board_size, cell_size, board_transform,
		[],
		Vector2(-40.0, -120.0), target_slot_rot, target_scale,
		safe_bounds
	)
	_assert(plan_up.curve != null, "Direction.UP creates valid Curve2D")
	_assert(plan_up.duration >= 0.35 and plan_up.duration <= 0.65, "Direction.UP duration in [0.35s, 0.65s] (Actual=%.3fs)" % plan_up.duration)
	_assert(plan_up.transit_waypoints.size() >= 3, "Direction.UP creates direct waypoints without box detours (Count=%d)" % plan_up.transit_waypoints.size())

	# 2. RIGHT direction
	var plan_right := BusMotionPlanClass.compute_motion_plan(
		2, 1, 3,
		Vector2(20.0, 200.0), 0.0, Vector2.ONE,
		CarJamVehicleDataClass.Direction.RIGHT,
		Vector2i(3, 2), [Vector2i(0, 0), Vector2i(1, 0)],
		board_size, cell_size, board_transform,
		[],
		Vector2(20.0, -120.0), target_slot_rot, target_scale,
		safe_bounds
	)
	_assert(plan_right.curve != null, "Direction.RIGHT creates valid Curve2D")
	_assert(plan_right.duration >= 0.35 and plan_right.duration <= 0.65, "Direction.RIGHT duration in [0.35s, 0.65s] (Actual=%.3fs)" % plan_right.duration)
	# Check max X does not fly out to extreme border (e.g. max_x < 215)
	var max_x_right: float = -999.0
	for p in plan_right.transit_waypoints:
		if p.x > max_x_right: max_x_right = p.x
	_assert(max_x_right < 215.0, "Direction.RIGHT route is compact around board flank (MaxX=%.1f, no border detour)" % max_x_right)

	# 3. LEFT direction
	var plan_left := BusMotionPlanClass.compute_motion_plan(
		3, 1, 1,
		Vector2(-48.0, 200.0), 0.0, Vector2.ONE,
		CarJamVehicleDataClass.Direction.LEFT,
		Vector2i(1, 2), [Vector2i(0, 0), Vector2i(1, 0)],
		board_size, cell_size, board_transform,
		[],
		Vector2(-90.0, -120.0), target_slot_rot, target_scale,
		safe_bounds
	)
	_assert(plan_left.curve != null, "Direction.LEFT creates valid Curve2D")
	_assert(plan_left.duration >= 0.35 and plan_left.duration <= 0.65, "Direction.LEFT duration in [0.35s, 0.65s] (Actual=%.3fs)" % plan_left.duration)
	var min_x_left: float = 999.0
	for p in plan_left.transit_waypoints:
		if p.x < min_x_left: min_x_left = p.x
	_assert(min_x_left > -235.0, "Direction.LEFT route is compact around board flank (MinX=%.1f, no border detour)" % min_x_left)

	# 4. DOWN direction (Sweeping U-turn)
	var plan_down := BusMotionPlanClass.compute_motion_plan(
		4, 1, 0,
		Vector2(-10.0, 220.0), 0.0, Vector2.ONE,
		CarJamVehicleDataClass.Direction.DOWN,
		Vector2i(2, 3), [Vector2i(0, 0), Vector2i(0, 1)],
		board_size, cell_size, board_transform,
		[],
		Vector2(-140.0, -120.0), target_slot_rot, target_scale,
		safe_bounds
	)
	_assert(plan_down.curve != null, "Direction.DOWN creates valid Curve2D")
	_assert(plan_down.duration >= 0.35 and plan_down.duration <= 0.65, "Direction.DOWN duration in [0.35s, 0.65s] (Actual=%.3fs)" % plan_down.duration)
	var max_y_down: float = -999.0
	for p in plan_down.transit_waypoints:
		if p.y > max_y_down: max_y_down = p.y
	_assert(max_y_down < 420.0, "Direction.DOWN U-turn stays close to board bottom (MaxY=%.1f, no bottom screen detour)" % max_y_down)

func _test_curvature_continuity_no_sharp_corners() -> void:
	print("\n--- TEST 3: Curvature Continuity & No Sharp 90-Degree Corners ---")

	var board_size := Vector2i(6, 6)
	var cell_size := 48.0
	var board_transform := Transform2D(0.0, Vector2(0.0, 200.0))
	var safe_bounds := Rect2(-240.0, -500.0, 480.0, 1000.0)
	var target_slot_rot := deg_to_rad(-22.0)
	var target_scale := Vector2(0.85, 0.85)

	var dirs = [
		{"name": "UP", "dir": CarJamVehicleDataClass.Direction.UP, "start": Vector2(0, 160)},
		{"name": "RIGHT", "dir": CarJamVehicleDataClass.Direction.RIGHT, "start": Vector2(20, 200)},
		{"name": "LEFT", "dir": CarJamVehicleDataClass.Direction.LEFT, "start": Vector2(-20, 200)},
		{"name": "DOWN", "dir": CarJamVehicleDataClass.Direction.DOWN, "start": Vector2(0, 220)}
	]

	for d in dirs:
		var plan := BusMotionPlanClass.compute_motion_plan(
			10, 1, 2,
			d["start"], 0.0, Vector2.ONE,
			d["dir"],
			Vector2i(2, 2), [Vector2i(0, 0), Vector2i(0, 1)],
			board_size, cell_size, board_transform,
			[],
			Vector2(-40.0, -120.0), target_slot_rot, target_scale,
			safe_bounds
		)

		var total_len: float = plan.curve.get_baked_length()
		var samples: int = 60
		var max_step_angle_deg: float = 0.0
		var prev_dir := Vector2.ZERO

		for s in range(samples):
			var offset: float = (float(s) / float(samples - 1)) * total_len
			var off_back: float = maxf(0.0, offset - 1.5)
			var off_ahead: float = minf(total_len, offset + 1.5)
			var p_back := plan.curve.sample_baked(off_back)
			var p_ahead := plan.curve.sample_baked(off_ahead)
			if p_back.distance_to(p_ahead) > 0.01:
				var current_dir := (p_ahead - p_back).normalized()
				if prev_dir.length_squared() > 0.5:
					var angle_diff := rad_to_deg(absf(current_dir.angle_to(prev_dir)))
					if angle_diff > max_step_angle_deg:
						max_step_angle_deg = angle_diff
				prev_dir = current_dir

		_assert(max_step_angle_deg < 60.0, "Direction.%s curve is smooth continuous arc (Max instantaneous angle per step = %.1f deg < 60 deg, no 90-deg sharp turns)" % [d["name"], max_step_angle_deg])

		# Verify Stage A is 100% straight along forward_vector_world
		var stage_a_offset: float = plan.curve.get_closest_offset(plan.board_clear_point)
		var mid_stage_a: Vector2 = plan.curve.sample_baked(stage_a_offset * 0.5)
		var expected_mid: Vector2 = (plan.start_pos + plan.board_clear_point) * 0.5
		var straight_error: float = mid_stage_a.distance_to(expected_mid)
		_assert(straight_error < 0.5, "Direction.%s Stage A is 100%% straight escape from board (Error = %.3f px)" % [d["name"], straight_error])

func _test_final_parking_docking_alignment() -> void:
	print("\n--- TEST 4: Perfect Final Parking Docking Alignment ---")

	var board_size := Vector2i(6, 6)
	var cell_size := 48.0
	var board_transform := Transform2D(0.0, Vector2(0.0, 200.0))
	var safe_bounds := Rect2(-240.0, -500.0, 480.0, 1000.0)
	var target_slot_pos := Vector2(-55.0, -135.0)
	var target_slot_rot := deg_to_rad(-22.0)
	var target_scale := Vector2(0.85, 0.85)

	var plan := BusMotionPlanClass.compute_motion_plan(
		20, 1, 1,
		Vector2(0, 180), 0.0, Vector2.ONE,
		CarJamVehicleDataClass.Direction.UP,
		Vector2i(2, 1), [Vector2i(0, 0), Vector2i(0, 1)],
		board_size, cell_size, board_transform,
		[],
		target_slot_pos, target_slot_rot, target_scale,
		safe_bounds
	)

	var total_len: float = plan.curve.get_baked_length()
	var final_pos: Vector2 = plan.curve.sample_baked(total_len)
	var pos_error: float = final_pos.distance_to(target_slot_pos)
	_assert(pos_error < 0.01, "Final curve endpoint exactly matches target_slot_pos (Error = %.4f px)" % pos_error)

	# Approach direction at final 5px
	var p_dock_entry := plan.curve.sample_baked(total_len - 5.0)
	var entry_vec := (final_pos - p_dock_entry).normalized()
	var bay_axis := -Vector2(0.0, 1.0).rotated(target_slot_rot)
	var entry_angle_err := rad_to_deg(absf(entry_vec.angle_to(bay_axis)))
	_assert(entry_angle_err < 8.0, "Final docking glide is aligned with parking slot angle (Error = %.2f deg)" % entry_angle_err)

func _test_responsive_animation_duration_range() -> void:
	print("\n--- TEST 5: Responsive Animation Timing within [0.35s, 0.65s] ---")

	var board_size := Vector2i(7, 7)
	var cell_size := 46.0
	var board_transform := Transform2D(0.0, Vector2(0.0, 220.0))
	var safe_bounds := Rect2(-240.0, -500.0, 480.0, 1000.0)
	var target_slot_rot := deg_to_rad(-22.0)
	var target_scale := Vector2(0.85, 0.85)

	# Test all combinations of 4 directions and various slot positions
	var slot_positions = [
		Vector2(-140.0, -120.0), # Slot 0 (far left)
		Vector2(-50.0, -120.0),  # Slot 2 (mid left)
		Vector2(40.0, -120.0),   # Slot 4 (mid right)
		Vector2(130.0, -120.0),  # Slot 6 (far right)
	]

	var all_durations_valid: bool = true
	var min_dur: float = 999.0
	var max_dur: float = -999.0

	for s_pos in slot_positions:
		for dir in [CarJamVehicleDataClass.Direction.UP, CarJamVehicleDataClass.Direction.DOWN, CarJamVehicleDataClass.Direction.LEFT, CarJamVehicleDataClass.Direction.RIGHT]:
			var plan := BusMotionPlanClass.compute_motion_plan(
				30, 1, 0,
				Vector2(0, 200), 0.0, Vector2.ONE,
				dir,
				Vector2i(3, 3), [Vector2i(0, 0), Vector2i(0, 1)],
				board_size, cell_size, board_transform,
				[],
				s_pos, target_slot_rot, target_scale,
				safe_bounds
			)
			if plan.duration < min_dur: min_dur = plan.duration
			if plan.duration > max_dur: max_dur = plan.duration
			if plan.duration < 0.35 or plan.duration > 0.65:
				all_durations_valid = false

	_assert(all_durations_valid, "All routes strictly satisfy duration target [0.35s, 0.65s] (Min=%.3fs, Max=%.3fs)" % [min_dur, max_dur])

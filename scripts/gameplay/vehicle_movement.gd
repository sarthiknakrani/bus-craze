extends RefCounted
class_name VehicleMovement

const VIPAirLiftClass := preload("res://scripts/gameplay/vip_airlift.gd")
const VIPFlyingRigClass := preload("res://scripts/gameplay/vip_flying_rig.gd")

## Centrally defined animation timing constants (seconds)
## The 0.80 s arrival/departure figures are the documented design targets (see
## AGENTS.md and docs/UNIVERSAL_PASSENGER_SYSTEM.md). The live arrival is driven
## by BusMotionPlan's per-route duration, which is clamped to the same window.
const BUS_ARRIVAL_DURATION: float = 0.80
const BUS_DEPARTURE_DURATION: float = 0.80
const TARGET_PASSENGER_BOARDING_RATE: float = 30.0

## Scale follows path distance; rotation follows the real curve tangent.
const DISPATCH_SCALE_BLEND_START: float = 0.56

## Handles smooth 2D visual tweening for vehicle dispatch and departure.
## Separated from authoritative simulation logic for clean restart safety and testability.

static func animate_dispatch_plan(
	vehicle_node: Node2D,
	plan: BusMotionPlan,
	controller: Node,
	duration_mult: float = 1.0
) -> void:
	if vehicle_node == null or not is_instance_valid(vehicle_node) or plan == null:
		return
	animate_dispatch(
		vehicle_node,
		plan.start_pos,
		plan.board_clear_point,
		plan.approach_corridor_pos,
		plan.final_slot_pos,
		plan.session_token,
		controller,
		plan.vehicle_id,
		plan.slot_id,
		plan.final_scale,
		duration_mult,
		plan.final_slot_rot,
		plan
	)

static func animate_dispatch(
	vehicle_node: Node2D,
	start_pos: Vector2,
	_legacy_exit_pos: Vector2,
	corridor_pos: Vector2,
	slot_pos: Vector2,
	token: int,
	controller: Node,
	vehicle_id: int,
	slot_id: int,
	target_scale: Vector2,
	duration_mult: float = 1.0,
	slot_rotation: float = 0.0,
	motion_plan: BusMotionPlan = null
) -> void:
	if vehicle_node == null or not is_instance_valid(vehicle_node):
		return

	vehicle_node.z_index = 100 + slot_id

	var tw := vehicle_node.create_tween()

	var curve: Curve2D = null
	var clear_t: float = 0.3
	var front_native := Vector2(0, -1)
	var final_rot_target := slot_rotation
	var v_dir: int = vehicle_node.get("vehicle_dir") if vehicle_node.get("vehicle_dir") != null else CarJamVehicleData.Direction.UP
	var board_cleared_ref: Array[bool] = [false]

	if motion_plan != null:
		curve = motion_plan.curve
		clear_t = motion_plan.clear_t
		front_native = motion_plan.front_native
		final_rot_target = motion_plan.final_rot_target
	else:
		# Fallback / legacy curve generation
		var forward_world: Vector2 = (_legacy_exit_pos - start_pos)
		if forward_world.length_squared() < 0.0001:
			forward_world = Vector2(0, -1)
		forward_world = forward_world.normalized()

		var exit_dist: float = start_pos.distance_to(_legacy_exit_pos)
		var exit_point: Vector2 = _legacy_exit_pos if exit_dist >= 40.0 else start_pos + forward_world * 140.0

		var parent_node = vehicle_node.get_parent()
		var safe_min_x: float = -200.0
		var safe_max_x: float = 200.0
		var safe_min_y: float = -600.0
		var safe_max_y: float = 600.0
		if parent_node != null and vehicle_node.is_inside_tree() and vehicle_node.get_viewport() != null:
			var vp = vehicle_node.get_viewport()
			var v_rect = vp.get_visible_rect()
			var vp_xf = parent_node.get_viewport_transform()
			var top_left_local: Vector2 = parent_node.to_local(vp_xf.affine_inverse() * Vector2(40.0, 40.0))
			var btm_right_local: Vector2 = parent_node.to_local(vp_xf.affine_inverse() * (v_rect.size - Vector2(40.0, 40.0)))
			safe_min_x = minf(top_left_local.x, btm_right_local.x)
			safe_max_x = maxf(top_left_local.x, btm_right_local.x)
			safe_min_y = minf(top_left_local.y, btm_right_local.y)
			safe_max_y = maxf(top_left_local.y, btm_right_local.y)

		var pts: Array[Vector2] = []
		pts.append(start_pos)

		var clamped_exit = Vector2(
			clampf(exit_point.x, safe_min_x, safe_max_x),
			clampf(exit_point.y, safe_min_y, safe_max_y)
		)
		pts.append(clamped_exit)

		if forward_world.y > 0.2:
			var bottom_y = clampf(exit_point.y + 40.0, exit_point.y, safe_max_y - 20.0)
			var side_x = (safe_min_x + 38.0) if slot_pos.x <= 0.0 else (safe_max_x - 38.0)
			pts.append(Vector2(clamped_exit.x, bottom_y))
			pts.append(Vector2(side_x, bottom_y))
			pts.append(Vector2(side_x, corridor_pos.y))
		elif forward_world.x < -0.2:
			var side_x = clampf(minf(clamped_exit.x - 20.0, -180.0), safe_min_x + 38.0, -80.0)
			pts.append(Vector2(side_x, clamped_exit.y))
			pts.append(Vector2(side_x, corridor_pos.y))
		elif forward_world.x > 0.2:
			var side_x = clampf(maxf(clamped_exit.x + 20.0, 180.0), 80.0, safe_max_x - 38.0)
			pts.append(Vector2(side_x, clamped_exit.y))
			pts.append(Vector2(side_x, corridor_pos.y))

		pts.append(corridor_pos)
		pts.append(slot_pos)

		var in_tangent := Vector2(0.0, 32.0).rotated(slot_rotation)
		curve = Curve2D.new()
		var exit_seg_len: float = start_pos.distance_to(clamped_exit)
		for i in range(pts.size()):
			var p = pts[i]
			var in_tan = Vector2.ZERO
			var out_tan = Vector2.ZERO
			if i == 0:
				out_tan = forward_world * (exit_seg_len * 0.4)
			elif i == 1:
				in_tan = -forward_world * (exit_seg_len * 0.4)
				if pts.size() > 2:
					var next_d = (pts[2] - pts[1]).normalized()
					out_tan = next_d * minf(50.0, pts[1].distance_to(pts[2]) * 0.35)
			elif i == pts.size() - 1:
				in_tan = in_tangent
			else:
				var prev_p = pts[i - 1]
				var next_p = pts[i + 1]
				var seg_d = (next_p - prev_p).normalized() * minf(50.0, prev_p.distance_to(p) * 0.35)
				in_tan = -seg_d
				out_tan = seg_d
			curve.add_point(p, in_tan, out_tan)

		var total_curve_len: float = curve.get_baked_length()
		var stage_a_offset: float = curve.get_closest_offset(clamped_exit)
		clear_t = clampf(stage_a_offset / total_curve_len, 0.1, 0.7) if total_curve_len > 0.0 else 0.3

		match v_dir:
			CarJamVehicleData.Direction.DOWN:
				front_native = Vector2(0, 1)
				final_rot_target = PI + slot_rotation
			CarJamVehicleData.Direction.UP:
				front_native = Vector2(0, -1)
				final_rot_target = 0.0 + slot_rotation
			CarJamVehicleData.Direction.LEFT:
				front_native = Vector2(-1, 0)
				final_rot_target = PI / 2.0 + slot_rotation
			CarJamVehicleData.Direction.RIGHT:
				front_native = Vector2(1, 0)
				final_rot_target = -PI / 2.0 + slot_rotation

	var start_scale: Vector2 = vehicle_node.scale
	var duration: float = BUS_ARRIVAL_DURATION * duration_mult
	var t_dispatch_start: float = Time.get_ticks_msec() / 1000.0
	print("[QA] Bus %d ARRIVAL START at %.3f (Target: %.2fs)" % [vehicle_id, t_dispatch_start, duration])

	if vehicle_node.has_method("set_exhaust_smoke_active"):
		vehicle_node.set_exhaust_smoke_active(true, 1.0)

	var curve_callable := Callable(
		VehicleMovement, "_update_curve"
	).bind(
		curve,
		vehicle_node,
		target_scale,
		start_scale,
		true,            # drive_forward
		front_native,
		true,            # force_final_rot
		final_rot_target,
		clear_t,
		controller,
		vehicle_id,
		token,
		board_cleared_ref
	)
	tw.tween_method(curve_callable, 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Smoothly transition _base_sprite from board anchor offset & board scale to centered parking
	if vehicle_node.get("_base_sprite") != null and vehicle_node._base_sprite != null:
		var spr: Sprite2D = vehicle_node._base_sprite
		var tw_spr := vehicle_node.create_tween()
		tw_spr.set_parallel(true)
		tw_spr.tween_property(spr, "position", Vector2.ZERO, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw_spr.tween_property(spr, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


	var lambda_func := func(v_node, t_scale, ctrl, v_id, s_id, tok, t_start_sec, b_cleared_ref):
		if not b_cleared_ref.is_empty() and not b_cleared_ref[0]:
			b_cleared_ref[0] = true
			if is_instance_valid(ctrl) and ctrl.has_method("on_vehicle_cleared_board"):
				ctrl.on_vehicle_cleared_board(v_id, tok)

		var t_arrival_end: float = Time.get_ticks_msec() / 1000.0
		print("[QA] Bus %d ARRIVAL COMPLETE at %.3f (Actual: %.3fs | Target: %.2fs)" % [
			v_id, t_arrival_end, t_arrival_end - t_start_sec, BUS_ARRIVAL_DURATION * duration_mult
		])
		if is_instance_valid(v_node):
			if v_node.has_method("set_exhaust_smoke_active"):
				v_node.set_exhaust_smoke_active(false)
			v_node.set_meta("drift_bank_rad", 0.0)
			v_node.set_meta("drift_intensity", 0.0)
			v_node.z_index = 10
			v_node.rotation = final_rot_target
			v_node.position = slot_pos
			v_node.scale = t_scale
			if v_node.get("_base_sprite") != null and v_node._base_sprite != null:
				v_node._base_sprite.position = Vector2.ZERO
				v_node._base_sprite.scale = Vector2.ONE
			if v_node.has_method("set_parking_mode"):
				v_node.set_parking_mode(true)

			# QA arrival check
			var dir_str: String = CarJamVehicleData.dir_to_string(v_dir)
			var front_vec: Vector2 = front_native.rotated(v_node.rotation)
			var bay_axis: Vector2 = Vector2(0, -1).rotated(slot_rotation)
			var ang_diff: float = rad_to_deg(front_vec.angle_to(bay_axis))
			var center_err: float = v_node.position.distance_to(slot_pos)

			print("[QA] ARRIVAL | Bus %d (Orig Dir: %s) -> Slot %d" %
				[v_id, dir_str, s_id])
			print("      | Front: (%.2f, %.2f) | BayAxis: (%.2f, %.2f)" %
				[front_vec.x, front_vec.y, bay_axis.x, bay_axis.y])
			print("      | Angular err: %.1f deg | Center err: %.1f px" %
				[ang_diff, center_err])
		ctrl.on_vehicle_arrived_at_slot(v_id, s_id, tok)

	tw.tween_callback(lambda_func.bind(
		vehicle_node, target_scale, controller, vehicle_id, slot_id, token, t_dispatch_start, board_cleared_ref
	))


## The reverse path has a straight clearance segment and a tangent-matched
## cubic turn. Its final tangent is left, so the reversing vehicle faces right.
static func build_departure_reverse_curve(start: Vector2, slot_rotation: float, road_y: float, straight_fraction: float = 0.60) -> Curve2D:
	var back := Vector2.DOWN.rotated(slot_rotation)
	var distance := maxf(1.0, (road_y - start.y) / maxf(0.1, back.y))
	var straight_end := start + back * distance * clampf(straight_fraction,0.60,0.94)
	var remaining_y := maxf(0.1, road_y - straight_end.y)
	var end := Vector2(straight_end.x - remaining_y * 0.95, road_y)
	var curve := Curve2D.new()
	curve.bake_interval = 0.5
	curve.add_point(start)
	curve.add_point(straight_end, Vector2.ZERO, back * remaining_y * 0.64)
	curve.add_point(end, Vector2.RIGHT * remaining_y * 0.60)
	return curve


static func animate_departure(
	vehicle_node: Node2D,
	slot_pos: Vector2,
	token: int,
	controller: Node,
	vehicle_id: int,
	slot_id: int,
	duration_mult: float = 1.0,
	slot_rotation: float = 0.0,
	target_road_y: float = 0.0
) -> void:
	if vehicle_node == null or not is_instance_valid(vehicle_node):
		return

	if vehicle_node.has_method("set_parking_mode"):
		vehicle_node.set_parking_mode(false)
	if vehicle_node.has_method("set_exhaust_smoke_active"):
		vehicle_node.set_exhaust_smoke_active(true, 1.0)
	vehicle_node.z_index = 200 # Ensure it renders above parking slots and grey platform apron

	var t_dep_start: float = Time.get_ticks_msec() / 1000.0
	var total_duration: float = BUS_DEPARTURE_DURATION * duration_mult
	print("[QA] Bus %d DEPARTURE START at %.3f (Target: %.2fs)" % [vehicle_id, t_dep_start, total_duration])

	# 1. Native orientation
	var v_dir: int = vehicle_node.get("vehicle_dir") if vehicle_node.get("vehicle_dir") != null else CarJamVehicleData.Direction.UP
	var front_native := Vector2(0, -1)
	match v_dir:
		CarJamVehicleData.Direction.DOWN: front_native = Vector2(0, 1)
		CarJamVehicleData.Direction.UP: front_native = Vector2(0, -1)
		CarJamVehicleData.Direction.LEFT: front_native = Vector2(-1, 0)
		CarJamVehicleData.Direction.RIGHT: front_native = Vector2(1, 0)

	var start_pos: Vector2 = vehicle_node.position
	# Fallback if slot_pos is provided and vehicle was not yet positioned
	if start_pos.distance_squared_to(Vector2.ZERO) < 1.0 and slot_pos.length_squared() > 1.0:
		start_pos = slot_pos
		vehicle_node.position = slot_pos

	var parked_rot: float = vehicle_node.rotation
	# When driving forward along the grey road towards screen-right (+X):
	var rot_target: float = Vector2(1.0, 0.0).angle() - front_native.angle()

	var bay_reverse: Vector2 = Vector2(0.0, 1.0).rotated(slot_rotation)

	# Determine grey road centerline Y
	var road_y: float = target_road_y
	if is_zero_approx(road_y):
		road_y = start_pos.y + 110.0

	# Reverse position: bus moves straight backward along the bay's longitudinal axis
	# until its center sits cleanly on the grey roadway centerline
	var dy: float = road_y - start_pos.y
	var cos_rot: float = cos(slot_rotation)
	var reverse_dist: float = (dy / cos_rot) if absf(cos_rot) > 0.01 else dy
	var reverse_pos: Vector2 = start_pos + bay_reverse * reverse_dist
	reverse_pos.y = road_y

	# Calculate offscreen exit target X past the right border of viewport
	var vp_width: float = 720.0
	if vehicle_node.is_inside_tree() and vehicle_node.get_viewport() != null:
		var vp_rect = vehicle_node.get_viewport().get_visible_rect()
		if vp_rect.size.x > 0.0:
			vp_width = vp_rect.size.x

	var parent_node = vehicle_node.get_parent()
	var global_right_x: float = (vp_width / 2.0) + 400.0
	var exit_global := Vector2(global_right_x, 0.0)
	var exit_local: Vector2 = parent_node.get_global_transform().affine_inverse() * exit_global if parent_node != null else exit_global
	var exit_x: float = maxf(exit_local.x, reverse_pos.x + 350.0)
	var exit_pos := Vector2(exit_x, road_y)

	# Reverse along the bay axis, then steer onto the road while still
	# reversing. A true curved trajectory eliminates sideways translation.
	var reverse_curve := build_departure_reverse_curve(start_pos, slot_rotation, road_y)
	var reverse_length := reverse_curve.get_baked_length()
	var turn_end_pos := reverse_curve.sample_baked(reverse_length)
	var t_reverse: float = total_duration * 0.60
	var t_drive: float = total_duration - t_reverse

	var tw := vehicle_node.create_tween()
	var reverse_method := func(p: float):
		if not is_instance_valid(vehicle_node):
			return
		var offset := p * reverse_length
		vehicle_node.position = reverse_curve.sample_baked(offset)
		vehicle_node.rotation = dispatch_path_rotation(reverse_curve, offset, front_native, false, true, rot_target, parked_rot)
		vehicle_node.set_meta("drift_bank_rad", 0.0)
		vehicle_node.set_meta("drift_intensity", 0.0)
	# Match the recovered normalized cubic easing for this curved maneuver.
	# Preserve the existing duration and exact bay-clearance callback.
	var reverse_eased := func(p: float):
		reverse_method.call(p * p * (3.0 - 2.0 * p))
	tw.tween_method(reverse_eased, 0.0, 1.0, t_reverse).set_trans(Tween.TRANS_LINEAR)

	# The full reverse maneuver is clear before releasing the bay.
	tw.tween_callback(func():
		if is_instance_valid(controller):
			var t_c := Time.get_ticks_msec() / 1000.0
			print("[QA] Bus %d BAY CLEARED at %.3f (After: %.3fs)" % [vehicle_id, t_c, t_c - t_dep_start])
			controller.on_vehicle_cleared_slot(vehicle_id, slot_id, token)
	)

	var drive_method := func(p: float):
		if not is_instance_valid(vehicle_node):
			return
		vehicle_node.position = turn_end_pos.lerp(exit_pos, p)
		vehicle_node.rotation = rot_target

	tw.tween_method(drive_method, 0.0, 1.0, t_drive) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# Phase 4: Final exit completed off-screen
	tw.tween_callback(func():
		var t_dep_end: float = Time.get_ticks_msec() / 1000.0
		print("[QA] Bus %d DEPARTURE COMPLETE at %.3f (Actual: %.3fs | Target: %.2fs)" % [
			vehicle_id, t_dep_end, t_dep_end - t_dep_start, total_duration
		])
		if is_instance_valid(vehicle_node):
			if vehicle_node.has_method("set_exhaust_smoke_active"):
				vehicle_node.set_exhaust_smoke_active(false)
			vehicle_node.visible = false
			if vehicle_node.get_parent() != null:
				vehicle_node.get_parent().remove_child(vehicle_node)
			vehicle_node.queue_free()
		if is_instance_valid(controller):
			controller.on_vehicle_departed_from_slot(vehicle_id, slot_id, token)
	)

## Keep the approach readable even on long perimeter routes. Reserve at least
## 30% of the transit time for the final turn + longitudinal bay entry.
## Piecewise Hermite mapping preserves continuous forward velocity at the join.
static func dispatch_path_progress(progress: float, curve: Curve2D) -> float:
	var p := clampf(progress, 0.0, 1.0)
	var length := curve.get_baked_length()
	if curve.point_count < 3 or length <= 0.01:
		return p
	var last := curve.point_count - 1
	var entry_length := curve.get_point_position(last).distance_to(curve.get_point_position(last - 1))
	var tail := clampf((entry_length + 45.0) / length, 0.18, 0.55)
	var distance_join := 1.0 - tail
	var time_join := 1.0 - maxf(0.30, tail)
	var road_slope := distance_join / time_join
	var dock_slope := tail / (1.0 - time_join)
	var join_slope := 2.0 * road_slope * dock_slope / (road_slope + dock_slope)
	if p <= time_join:
		return _hermite_progress(p / time_join, 0.0, distance_join, road_slope * 0.5 * time_join, join_slope * time_join)
	var tail_time := 1.0 - time_join
	return _hermite_progress((p - time_join) / tail_time, distance_join, 1.0, join_slope * tail_time, dock_slope * 0.25 * tail_time)

static func _hermite_progress(t: float, a: float, b: float, m0: float, m1: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return clampf((2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * b + (t3 - t2) * m1, a, b)

## A single, distance-based heading for both rendering and collision prediction.
## Never interpolate from the previous frame: that causes lateral sliding at
## high speeds, after traffic yields, and at low frame rates.
static func dispatch_path_direction(curve: Curve2D, offset: float) -> Vector2:
	var length := curve.get_baked_length()
	var chord := minf(2.0, length * 0.015)
	var before := curve.sample_baked(maxf(0.0, offset - chord))
	var after := curve.sample_baked(minf(length, offset + chord))
	return (after - before).normalized()

static func dispatch_path_rotation(curve: Curve2D, offset: float, front_native: Vector2, drive_forward: bool, force_final_rot: bool, final_rot: float, fallback_rot: float = 0.0) -> float:
	var length := curve.get_baked_length()
	if force_final_rot and offset >= length - 0.001:
		return final_rot
	var dir := dispatch_path_direction(curve, offset)
	if dir.length_squared() < 0.5:
		return fallback_rot
	if not drive_forward:
		dir = -dir
	return dir.angle() - front_native.angle()

static func dispatch_path_scale(t: float, start_scale: Vector2, target_scale: Vector2) -> Vector2:
	var blend := clampf((t - DISPATCH_SCALE_BLEND_START) / (1.0 - DISPATCH_SCALE_BLEND_START), 0.0, 1.0)
	return start_scale.lerp(target_scale, blend * blend * (3.0 - 2.0 * blend))

static func update_dispatch_transform(
	t: float,
	curve: Curve2D,
	v_node: Node2D,
	target_scale: Vector2,
	start_scale: Vector2,
	drive_forward: bool,
	front_native: Vector2,
	force_final_rot: bool = false,
	final_rot_target: float = 0.0,
	clear_t: float = 1.0,
	controller: Node = null,
	vehicle_id: int = -1,
	token: int = 0,
	board_cleared_ref: Array = [],
	dt: float = 0.016
) -> void:
	_update_curve(
		t,
		curve,
		v_node,
		target_scale,
		start_scale,
		drive_forward,
		front_native,
		force_final_rot,
		final_rot_target,
		clear_t,
		controller,
		vehicle_id,
		token,
		board_cleared_ref,
		dt
	)

static func _update_curve(
	t: float,
	curve: Curve2D,
	v_node: Node2D,
	target_scale: Vector2,
	start_scale: Vector2,
	drive_forward: bool,
	front_native: Vector2,
	force_final_rot: bool = false,
	final_rot_target: float = 0.0,
	clear_t: float = 1.0,
	controller: Node = null,
	vehicle_id: int = -1,
	token: int = 0,
	board_cleared_ref: Array = [],
	_dt: float = 0.016
) -> void:
	if not is_instance_valid(v_node): return

	# When bus passes the board exit threshold, release its in-flight corridor reservation
	if not board_cleared_ref.is_empty() and not board_cleared_ref[0] and t >= clear_t:
		board_cleared_ref[0] = true
		if is_instance_valid(controller) and controller.has_method("on_vehicle_cleared_board"):
			controller.on_vehicle_cleared_board(vehicle_id, token)

	var total_len: float = curve.get_baked_length()
	var offset: float = t * total_len
	var pos: Vector2 = curve.sample_baked(offset)
	v_node.position = pos

	# Match the nose to the actual direction of travel every frame. The final
	# curve segment is already longitudinally aligned with the reserved bay.
	# A separate rotation blend would make the bus translate sideways.
	v_node.rotation = dispatch_path_rotation(curve, offset, front_native, drive_forward, force_final_rot, final_rot_target, v_node.rotation)

	# Road vehicles stay upright and follow the path tangent. Keep the
	# legacy metadata at zero so existing visual consumers never add drift.
	v_node.set_meta("drift_bank_rad", 0.0)
	v_node.set_meta("drift_intensity", 0.0)
	v_node.scale = dispatch_path_scale(t, start_scale, target_scale)

## Feature C: VIP Flight Dispatch Animation.
## Lifts any selected bus into the air from its board position, carries it smoothly
## via the VIPAirLift Sky-Crane rescue system, and touches down in VIP Slot 0.
static func animate_vip_flight(
	vehicle_node: Node2D,
	start_pos: Vector2,
	slot_pos: Vector2,
	token: int,
	controller: Node,
	vehicle_id: int,
	target_scale: Vector2,
	duration_mult: float = 1.0,
	slot_rotation: float = 0.0,
	on_land_callback: Callable = Callable()
) -> void:
	if vehicle_node == null or not is_instance_valid(vehicle_node):
		return

	var parent_node = vehicle_node.get_parent()
	if parent_node != null:
		var rig = VIPFlyingRigClass.new()
		rig.name = "VIPFlyingRig_%d" % vehicle_id
		parent_node.add_child(rig)
		rig.start_flight(
			vehicle_node,
			start_pos,
			slot_pos,
			target_scale,
			slot_rotation,
			token,
			controller,
			vehicle_id,
			on_land_callback
		)

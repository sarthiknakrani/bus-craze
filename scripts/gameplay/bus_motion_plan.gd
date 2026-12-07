class_name BusMotionPlan
extends RefCounted

## Deterministic Bus Motion Plan for Reference-Accurate Bus Release to Parking Flow.
## Computes exact geometric puzzle clearance from the trailing footprint extent along
## the authoritative forward direction, ensures 100% straight Stage A escape, and
## provides smooth outer perimeter routing to the reserved parking bay.

var vehicle_id: int = -1
var session_token: int = 0
var slot_id: int = -1

# Transforms and headings
var start_pos: Vector2 = Vector2.ZERO
var start_rot: float = 0.0
var start_scale: Vector2 = Vector2.ONE
var forward_direction: int = 0 # CarJamVehicleData.Direction
var forward_vector_board: Vector2 = Vector2.ZERO
var forward_vector_world: Vector2 = Vector2.ZERO
var front_native: Vector2 = Vector2(0, -1)

# Footprint and occupied geometry
var anchor: Vector2i = Vector2i.ZERO
var footprint: Array[Vector2i] = []
var occupied_cells: Array[Vector2i] = []
var swept_corridor: Array[Vector2i] = []

# Geometric clearance calculations
var trailing_extent_cells: float = 0.0
var clear_distance_cells: float = 0.0
var clear_distance_world: float = 0.0
var board_clear_point: Vector2 = Vector2.ZERO
var clear_t: float = 0.3

# Transit waypoints & parking approach
var transit_waypoints: Array[Vector2] = []
var approach_corridor_pos: Vector2 = Vector2.ZERO
var final_slot_pos: Vector2 = Vector2.ZERO
var final_slot_rot: float = 0.0
var final_rot_target: float = 0.0
var final_scale: Vector2 = Vector2.ONE

# Baked Bezier Spline
var curve: Curve2D = null
var total_curve_length: float = 0.0
var duration: float = 0.80

## Computes a deterministic, shortest obstacle-free motion plan to parking slot.
static func compute_motion_plan(
	v_id: int,
	v_token: int,
	s_id: int,
	v_start_pos: Vector2,
	v_start_rot: float,
	v_start_scale: Vector2,
	v_direction: int,
	v_anchor: Vector2i,
	v_footprint: Array[Vector2i],
	board_size: Vector2i,
	cell_size: float,
	board_transform: Transform2D,
	corridor_cells: Array[Vector2i],
	target_slot_pos: Vector2,
	target_slot_rot: float,
	target_scale: Vector2,
	viewport_safe_bounds: Rect2 = Rect2(-200.0, -600.0, 400.0, 1200.0),
	safety_margin_cells: float = 0.22,
	duration_mult: float = 1.0,
	obstacle_rects: Array[Rect2] = [],
	perimeter_mode: int = 0,
	perimeter_half_width: float = 0.0,
	incoming_lane_y: float = INF
) -> BusMotionPlan:
	var plan := BusMotionPlan.new()
	plan.vehicle_id = v_id
	plan.session_token = v_token
	plan.slot_id = s_id
	plan.start_pos = v_start_pos
	plan.start_rot = v_start_rot
	plan.start_scale = v_start_scale
	plan.forward_direction = v_direction
	plan.anchor = v_anchor
	plan.footprint = v_footprint
	plan.swept_corridor = corridor_cells
	plan.final_slot_pos = target_slot_pos
	plan.final_slot_rot = target_slot_rot
	plan.final_scale = target_scale
	plan.duration = 0.90 * duration_mult # Base fallback, recalculated below via curve length

	# 1. Native front vector and final rotation target
	match v_direction:
		CarJamVehicleData.Direction.DOWN:
			plan.front_native = Vector2(0, 1)
			plan.final_rot_target = PI + target_slot_rot
		CarJamVehicleData.Direction.UP:
			plan.front_native = Vector2(0, -1)
			plan.final_rot_target = 0.0 + target_slot_rot
		CarJamVehicleData.Direction.LEFT:
			plan.front_native = Vector2(-1, 0)
			plan.final_rot_target = PI / 2.0 + target_slot_rot
		CarJamVehicleData.Direction.RIGHT:
			plan.front_native = Vector2(1, 0)
			plan.final_rot_target = -PI / 2.0 + target_slot_rot

	# 2. Derive occupied cells
	plan.occupied_cells.clear()
	for offset in v_footprint:
		plan.occupied_cells.append(v_anchor + offset)
	if plan.occupied_cells.is_empty():
		plan.occupied_cells.append(v_anchor)

	# 3. Authoritative directional unit vectors
	var dir_grid: Vector2i = CarJamVehicleData.dir_to_vector(v_direction)
	plan.forward_vector_board = Vector2(dir_grid)
	var world_disp_unit: Vector2 = board_transform.basis_xform(Vector2(dir_grid))
	if world_disp_unit.length_squared() < 0.0001:
		world_disp_unit = Vector2(0, -1)
	plan.forward_vector_world = world_disp_unit.normalized()

	# Clear the actual rear of the visual vehicle, rather than counting
	# whole cells from its trailing cell and then adding them to its center.
	# The latter double-counts half the footprint and pushes side exits too far.
	var avg_cell := Vector2.ZERO
	for c in plan.occupied_cells:
		avg_cell += Vector2(c)
	avg_cell /= float(plan.occupied_cells.size())
	var board_edge_cells := 0.0
	match v_direction:
		CarJamVehicleData.Direction.UP: board_edge_cells = avg_cell.y + 0.5
		CarJamVehicleData.Direction.DOWN: board_edge_cells = float(board_size.y) - avg_cell.y - 0.5
		CarJamVehicleData.Direction.LEFT: board_edge_cells = avg_cell.x + 0.5
		CarJamVehicleData.Direction.RIGHT: board_edge_cells = float(board_size.x) - avg_cell.x - 0.5
	var visual_length := CarJamStage3D.CANONICAL_2D_BUS_LENGTH
	var rear_half := visual_length * BusVisual3D.BUS_LENGTH_SCALE * v_start_scale.y * 0.5
	if v_footprint.size() <= 1:
		rear_half *= 0.72
	var axis_scale := maxf(0.01, world_disp_unit.length())
	plan.trailing_extent_cells = board_edge_cells
	plan.clear_distance_world = board_edge_cells * cell_size * axis_scale + rear_half + cell_size * safety_margin_cells * 0.35
	plan.clear_distance_cells = plan.clear_distance_world / (cell_size * axis_scale)
	plan.board_clear_point = v_start_pos + plan.forward_vector_world * plan.clear_distance_world

	# 6. Bay entry vectors and approach corridor waypoint
	# Longitudinal entry direction into the parking bay (pointing inward into the slot)
	var bay_entry_dir: Vector2 = -Vector2(0.0, 1.0).rotated(target_slot_rot)
	var bay_outward_dir: Vector2 = -bay_entry_dir # pointing outward toward roadway

	var eff_bay_h: float = maxf(ParkingSlotView.SLOT_HEIGHT, 102.0 * BusVisual3D.BUS_LENGTH_SCALE * target_scale.y * 1.00)
	var bay_app_dist: float = (eff_bay_h * 0.5) + 20.0
	# Dedicated incoming approach runs below the departing traffic lane.
	# The bay connection itself remains aligned with the real parking slot.
	if incoming_lane_y != INF:
		bay_app_dist=maxf(bay_app_dist,(incoming_lane_y-target_slot_pos.y)/maxf(0.1,bay_outward_dir.y))
	plan.approach_corridor_pos = target_slot_pos + bay_outward_dir * bay_app_dist

	# 7. Construct transit waypoints and baked Bezier Curve2D using shortest smooth curved routes
	var curve := Curve2D.new()
	# Finer arc-length sampling avoids coarse tangent jumps at the bay turn.
	curve.bake_interval = 1.5
	var exit_seg_len: float = v_start_pos.distance_to(plan.board_clear_point)

	# P0: v_start_pos
	curve.add_point(v_start_pos, Vector2.ZERO, plan.forward_vector_world * (exit_seg_len * 0.35))

	# Keep the *whole body* inside the screen at the curved side exit.
	# Derive the board center from the true vehicle origin, including the
	# authored Level 1 cluster offset.
	# At the flank the vehicle is turning upward, so reserve its
	# projected side clearance without collapsing the turn to a 90-degree kink.
	var body_radius := rear_half * 0.90 + 3.0
	var safe_min_x: float = viewport_safe_bounds.position.x + body_radius
	var safe_max_x: float = viewport_safe_bounds.end.x - body_radius
	var safe_min_y: float = viewport_safe_bounds.position.y + 12.0
	var safe_max_y: float = viewport_safe_bounds.end.y - 16.0
	var local_from_center := (avg_cell - Vector2(board_size - Vector2i.ONE) * 0.5) * cell_size
	var board_center := v_start_pos - board_transform.basis_xform(local_from_center)

	var half_bw: float = float(board_size.x) * cell_size * 0.5
	var half_bh: float = float(board_size.y) * cell_size * 0.5
	var board_min_x: float = board_center.x - half_bw
	var board_max_x: float = board_center.x + half_bw
	var board_min_y: float = board_center.y - half_bh
	var board_max_y: float = board_center.y + half_bh

	var pts: Array[Vector2] = [v_start_pos]
	var p_clear: Vector2 = plan.board_clear_point
	var p_app: Vector2 = plan.approach_corridor_pos
	var p_slot: Vector2 = target_slot_pos
	var road_apron_y: float = clampf(minf(p_app.y + 10.0, board_min_y - 40.0), p_app.y - 4.0, board_min_y - 34.0)
	if incoming_lane_y != INF:
		road_apron_y=minf(incoming_lane_y,board_min_y-26.0)

	match plan.forward_direction:
		CarJamVehicleData.Direction.UP:
			# Exiting upward already opens onto the top apron roadway — take direct sweeping curve into slot
			p_clear.y = clampf(p_clear.y, p_app.y + 16.0, board_min_y - 8.0)
			plan.board_clear_point = p_clear
			pts.append(p_clear)

			var in_tan_clear := -plan.forward_vector_world * (exit_seg_len * 0.34)
			var clear_to_app_dist: float = p_clear.distance_to(p_app)
			var h_curve: float = clampf(clear_to_app_dist * 0.38, 18.0, 52.0)

			curve.add_point(p_clear, in_tan_clear, plan.forward_vector_world * h_curve)

			pts.append(p_app)
			var bay_h: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
			curve.add_point(p_app, -bay_entry_dir * minf(clear_to_app_dist * 0.36, 44.0), bay_entry_dir * bay_h)

		CarJamVehicleData.Direction.RIGHT:
			pts.append(p_clear)
			var in_tan_clear := -plan.forward_vector_world * (exit_seg_len * 0.36)
			var flank_x_r: float = maxf(p_clear.x, minf(maxf(p_clear.x + 12.0, board_max_x + 30.0), safe_max_x))
			var can_direct_r: bool = (p_clear.y <= road_apron_y + 12.0) or _is_chord_clear(p_clear, p_app, obstacle_rects, 42.0)

			if can_direct_r and p_clear.x >= board_max_x + 8.0:
				var app_dist_r_s: float = p_clear.distance_to(p_app)
				curve.add_point(p_clear, in_tan_clear, Vector2(1, 0) * minf(app_dist_r_s * 0.36, maxf(0.0, safe_max_x - p_clear.x)))
				pts.append(p_app)
				var bay_h_r_s: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
				curve.add_point(p_app, -bay_entry_dir * minf(app_dist_r_s * 0.38, 42.0), bay_entry_dir * bay_h_r_s)
			else:
				# Smooth sweeping turn up visible right corridor and wide apron curve into bay
				var sh_y_r: float = minf(p_clear.y - 20.0, road_apron_y)
				var p_sh_r := Vector2(flank_x_r, sh_y_r)
				if not _is_polyline_clear([p_clear, Vector2(flank_x_r, p_clear.y), p_sh_r, p_app], obstacle_rects, 36.0):
					p_sh_r.x = maxf(p_clear.x, minf(safe_max_x, flank_x_r + 12.0))
				var p_corner_r := Vector2(p_sh_r.x, lerpf(p_clear.y, p_sh_r.y, 0.24))
				pts.append(p_corner_r)
				pts.append(p_sh_r)
				var dx_r: float = maxf(0.0, p_corner_r.x - p_clear.x)
				var dy_r: float = maxf(14.0, p_corner_r.y - p_sh_r.y)
				curve.add_point(p_clear, in_tan_clear, Vector2(1, 0) * minf(dx_r * 0.72, 34.0))
				curve.add_point(p_corner_r, Vector2(0, 1) * minf(dy_r * 0.42, 26.0), Vector2(0, -1) * minf(dy_r * 0.48, 32.0))
				var app_dist_r: float = p_sh_r.distance_to(p_app)
				var to_app_r := (p_app - p_sh_r).normalized()
				var sh_tan_r := (Vector2(0, -1) * 0.25 + to_app_r * 0.75).normalized()
				curve.add_point(p_sh_r, Vector2(0, 1) * minf(dy_r * 0.50, 36.0), sh_tan_r * minf(app_dist_r * 0.38, 46.0))
				pts.append(p_app)
				var bay_h_r: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
				curve.add_point(p_app, -bay_entry_dir * minf(app_dist_r * 0.36, 42.0), bay_entry_dir * bay_h_r)

		CarJamVehicleData.Direction.LEFT:
			pts.append(p_clear)
			var in_tan_clear := -plan.forward_vector_world * (exit_seg_len * 0.36)
			var flank_x_l: float = minf(p_clear.x, maxf(minf(p_clear.x - 12.0, board_min_x - 30.0), safe_min_x))
			var can_direct_l: bool = (p_clear.y <= road_apron_y + 12.0) or _is_chord_clear(p_clear, p_app, obstacle_rects, 42.0)

			if can_direct_l and p_clear.x <= board_min_x - 8.0:
				var app_dist_l_s: float = p_clear.distance_to(p_app)
				curve.add_point(p_clear, in_tan_clear, Vector2(-1, 0) * minf(app_dist_l_s * 0.36, maxf(0.0, p_clear.x - safe_min_x)))
				pts.append(p_app)
				var bay_h_l_s: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
				curve.add_point(p_app, -bay_entry_dir * minf(app_dist_l_s * 0.38, 42.0), bay_entry_dir * bay_h_l_s)
			else:
				# Smooth sweeping turn up visible left corridor and wide apron curve into bay
				var sh_y_l: float = minf(p_clear.y - 20.0, road_apron_y)
				var p_sh_l := Vector2(flank_x_l, sh_y_l)
				if not _is_polyline_clear([p_clear, Vector2(flank_x_l, p_clear.y), p_sh_l, p_app], obstacle_rects, 36.0):
					p_sh_l.x = minf(p_clear.x, maxf(safe_min_x, flank_x_l - 12.0))
				var p_corner_l := Vector2(p_sh_l.x, lerpf(p_clear.y, p_sh_l.y, 0.24))
				pts.append(p_corner_l)
				pts.append(p_sh_l)
				var dx_l: float = maxf(0.0, p_clear.x - p_corner_l.x)
				var dy_l: float = maxf(14.0, p_corner_l.y - p_sh_l.y)
				curve.add_point(p_clear, in_tan_clear, Vector2(-1, 0) * minf(dx_l * 0.72, 34.0))
				curve.add_point(p_corner_l, Vector2(0, 1) * minf(dy_l * 0.42, 26.0), Vector2(0, -1) * minf(dy_l * 0.48, 32.0))
				var app_dist_l: float = p_sh_l.distance_to(p_app)
				var to_app_l := (p_app - p_sh_l).normalized()
				var sh_tan_l := (Vector2(0, -1) * 0.25 + to_app_l * 0.75).normalized()
				curve.add_point(p_sh_l, Vector2(0, 1) * minf(dy_l * 0.50, 36.0), sh_tan_l * minf(app_dist_l * 0.38, 46.0))
				pts.append(p_app)
				var bay_h_l: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
				curve.add_point(p_app, -bay_entry_dir * minf(app_dist_l * 0.36, 42.0), bay_entry_dir * bay_h_l)

		CarJamVehicleData.Direction.DOWN:
			pts.append(p_clear)
			var in_tan_clear := -plan.forward_vector_world * (exit_seg_len * 0.36)

			# Always evaluate exact shortest unobstructed side route strictly inside visible viewport bounds
			var left_flank_x: float = clampf(board_min_x - 30.0, safe_min_x + 6.0, board_min_x - 16.0)
			var right_flank_x: float = clampf(board_max_x + 30.0, board_max_x + 16.0, safe_max_x - 6.0)
			var cost_left: float = absf(p_clear.x - left_flank_x) + absf(p_app.x - left_flank_x)
			var cost_right: float = absf(p_clear.x - right_flank_x) + absf(p_app.x - right_flank_x)
			var choose_left: bool = (cost_left <= cost_right)
			if perimeter_mode!=0:
				# An upright flank trip needs lateral width, not rear-half
				# length. Reserve that actual lateral envelope and move
				# farther outside the occupied board columns.
				var lateral_half := CarJamStage3D.CANONICAL_2D_BUS_LENGTH * BusVisual3D.GLB_FULL_WIDTH / BusVisual3D.GLB_LENGTH * BusVisual3D.BUS_WIDTH_SCALE * v_start_scale.x * 0.5 + 1.5
				if perimeter_half_width>0.0:
					lateral_half=perimeter_half_width
				# Leave additional turning clearance inside the screen edge.
				# The actual swept hull validator rejects any corridor too
				# narrow against the existing board.
				var turn_margin := (12.0 if absi(perimeter_mode)==1 else 8.0)
				left_flank_x=viewport_safe_bounds.position.x+lateral_half+turn_margin
				right_flank_x=viewport_safe_bounds.end.x-lateral_half-turn_margin
				choose_left=perimeter_mode<0

			var flank_x: float = left_flank_x if choose_left else right_flank_x
			var lat_sign: float = -1.0 if choose_left else 1.0
			var sh_top := Vector2(flank_x, road_apron_y)
			if perimeter_mode==0 and not _is_polyline_clear([p_clear, Vector2(flank_x, p_clear.y), sh_top, p_app], obstacle_rects, 34.0):
				var alt_x: float = right_flank_x if choose_left else left_flank_x
				var alt_top := Vector2(alt_x, road_apron_y)
				if _is_polyline_clear([p_clear, Vector2(alt_x, p_clear.y), alt_top, p_app], obstacle_rects, 34.0):
					flank_x = alt_x
					lat_sign = 1.0 if choose_left else -1.0
					sh_top = alt_top
				else:
					flank_x = clampf(flank_x + lat_sign * 12.0, safe_min_x + 4.0, safe_max_x - 4.0)
					sh_top.x = flank_x

			var delta_x: float = absf(flank_x - p_clear.x)
			var delta_y: float = clampf(delta_x * 0.32, 16.0, 30.0)
			var y_bottom: float = minf(p_clear.y + delta_y, safe_max_y - 12.0)

			var bottom_mix := 0.55
			var flank_low_y := p_clear.y-12.0
			if perimeter_mode!=0:
				bottom_mix=clampf(1.0-(42.0 if absi(perimeter_mode)==1 else 34.0)/maxf(delta_x,1.0),0.10,0.85)
				y_bottom=minf(p_clear.y+clampf(delta_x*0.20,20.0,29.0),safe_max_y-12.0)
				flank_low_y=p_clear.y-16.0
			var p_bottom := Vector2(lerpf(p_clear.x, flank_x, bottom_mix), y_bottom)
			var p_flank_low := Vector2(flank_x, flank_low_y)
			pts.append(p_bottom)
			pts.append(p_flank_low)
			pts.append(sh_top)

			curve.add_point(p_clear, in_tan_clear, Vector2(0, 1) * (delta_y * 0.62))

			var lat_dir := Vector2(lat_sign, 0.0)
			var lat_h: float = minf((delta_x * 0.48) * 0.48, 32.0) if perimeter_mode==0 else minf(14.0,delta_x*0.20)
			curve.add_point(p_bottom, -lat_dir * lat_h, lat_dir * lat_h)

			var low_handle := minf(32.0,maxf(12.0,(p_bottom.y-p_flank_low.y)*0.65)) if perimeter_mode!=0 else 26.0
			curve.add_point(p_flank_low, Vector2(0, 1) * low_handle, Vector2(0, -1) * 32.0)

			var flank_dist_d: float = sh_top.distance_to(p_app)
			var to_app_d := (p_app - sh_top).normalized()
			var sh_tan_d := (Vector2(0, -1) * 0.25 + to_app_d * 0.75).normalized()
			if perimeter_mode!=0:
				# Keep the tangent vertical on the flank. Bend inward only
				# after clearing the top row; avoids a horizontal body swing
				# while its center is still near the screen edge.
				sh_tan_d=Vector2(0,-1)
			curve.add_point(sh_top, Vector2(0, 1) * 32.0, sh_tan_d * minf(flank_dist_d * 0.38, 44.0))

			pts.append(p_app)
			var bay_h_d: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
			var app_h_in_d: float = minf(flank_dist_d * 0.36, 42.0)
			curve.add_point(p_app, -bay_entry_dir * app_h_in_d, bay_entry_dir * bay_h_d)

		_:
			pts.append(p_clear)
			curve.add_point(p_clear, -plan.forward_vector_world * (exit_seg_len * 0.35), plan.forward_vector_world * 28.0)
			pts.append(p_app)
			var bay_h: float = minf(p_app.distance_to(p_slot) * 0.42, 34.0)
			var app_h_in: float = minf(p_clear.distance_to(p_app) * 0.34, 38.0)
			curve.add_point(p_app, -bay_entry_dir * app_h_in, bay_entry_dir * bay_h)

	# Final parking bay dock point
	pts.append(p_slot)
	var final_dock_h: float = minf(p_app.distance_to(p_slot) * 0.42, 32.0)
	curve.add_point(p_slot, -bay_entry_dir * final_dock_h, Vector2.ZERO)

	plan.transit_waypoints = pts
	plan.curve = curve

	# 9. Compute baked length and clearance progress fraction clear_t
	plan.total_curve_length = plan.curve.get_baked_length()
	var stage_a_offset: float = plan.curve.get_closest_offset(plan.board_clear_point)
	if plan.total_curve_length > 0.0:
		plan.clear_t = clampf(stage_a_offset / plan.total_curve_length, 0.05, 0.85)
	else:
		plan.clear_t = 0.3

	# Smooth readable cruising speed across every corner and bay approach.
	# The window is the documented 0.80 s arrival target (AGENTS.md and
	# docs/UNIVERSAL_PASSENGER_SYSTEM.md), +/- 0.08 s. Keeping every route inside
	# that window is also what stops two buses on screen at once from travelling
	# at visibly different speeds.
	# The upper bound is part of the gameplay contract: the departure queue and
	# the right-of-way window both assume a bus is parked within ~0.9 s of being
	# tapped, so do not widen this without re-timing those systems.
	var nominal_speed: float = 880.0 if plan.forward_direction == CarJamVehicleData.Direction.DOWN else 680.0
	var calculated_dur: float = plan.total_curve_length / nominal_speed
	plan.duration = clampf(calculated_dur, 0.72, 0.88) * duration_mult

	return plan


static func _is_chord_clear(a: Vector2, b: Vector2, obstacles: Array[Rect2], pad: float) -> bool:
	if obstacles.is_empty():
		return true
	const STEPS := 8
	for i in range(STEPS + 1):
		var pt := a.lerp(b, float(i) / float(STEPS))
		for r in obstacles:
			if r.grow(pad).has_point(pt):
				return false
	return true


static func _is_polyline_clear(poly: Array[Vector2], obstacles: Array[Rect2], pad: float) -> bool:
	if obstacles.is_empty() or poly.size() < 2:
		return true
	for i in range(poly.size() - 1):
		if not _is_chord_clear(poly[i], poly[i + 1], obstacles, pad):
			return false
	return true

## Oriented Bounding Box for exact 2D continuous collision checking (SAT theorem).
class BusOBB extends RefCounted:
	var center: Vector2 = Vector2.ZERO
	var axis_fwd: Vector2 = Vector2(0, -1)
	var axis_lat: Vector2 = Vector2(1, 0)
	var half_length: float = 43.5
	var half_width: float = 20.5

	static func create(pos: Vector2, rot: float, front_native: Vector2, hl: float, hw: float, margin: float = 0.0) -> BusOBB:
		var obb := BusOBB.new()
		obb.center = pos
		obb.half_length = hl + margin
		obb.half_width = hw + margin
		obb.axis_fwd = front_native.rotated(rot).normalized()
		obb.axis_lat = Vector2(-obb.axis_fwd.y, obb.axis_fwd.x)
		return obb

	static func from_view_in_world(v: Node2D, world_node: Node2D, margin: float = 0.0) -> BusOBB:
		var obb := BusOBB.new()
		obb.center = world_node.to_local(v.global_position) if world_node != null else v.position
		var rot: float = v.global_rotation - (world_node.global_rotation if world_node != null else 0.0)
		var s: Vector2 = v.scale
		var canon_len: float = 88.0
		var body_w_base: float = canon_len * (BusVisual3D.GLB_BODY_WIDTH / BusVisual3D.GLB_LENGTH)
		obb.half_length = (canon_len * BusVisual3D.BUS_LENGTH_SCALE * s.y * 0.5) + margin
		obb.half_width = (body_w_base * BusVisual3D.BUS_WIDTH_SCALE * s.x * 0.5) + margin
		# The vehicle sprite is drawn nose-UP, so its body axis is the sprite's
		# local Y rotated by the node rotation. Using the vehicle's board
		# direction here instead would rotate the box by up to 90 degrees and
		# report overlaps that do not exist.
		obb.axis_fwd = Vector2(0, -1).rotated(rot).normalized()
		obb.axis_lat = Vector2(-obb.axis_fwd.y, obb.axis_fwd.x)
		return obb

	static func from_node(v: Node2D, margin: float = 0.0) -> BusOBB:
		var obb := BusOBB.new()
		obb.center = v.position
		var rot: float = v.rotation
		var s: Vector2 = v.scale
		var canon_len: float = 88.0
		var body_w_base: float = canon_len * (BusVisual3D.GLB_BODY_WIDTH / BusVisual3D.GLB_LENGTH)
		obb.half_length = (canon_len * BusVisual3D.BUS_LENGTH_SCALE * s.y * 0.5) + margin
		obb.half_width = (body_w_base * BusVisual3D.BUS_WIDTH_SCALE * s.x * 0.5) + margin
		obb.axis_fwd = Vector2(0, -1).rotated(rot).normalized()
		obb.axis_lat = Vector2(-obb.axis_fwd.y, obb.axis_fwd.x)
		return obb

	func intersects(other: BusOBB) -> bool:
		var d := other.center - center
		var axes := [axis_fwd, axis_lat, other.axis_fwd, other.axis_lat]
		for a in axes:
			var r_a := half_length * absf(axis_fwd.dot(a)) + half_width * absf(axis_lat.dot(a))
			var r_b := other.half_length * absf(other.axis_fwd.dot(a)) + other.half_width * absf(other.axis_lat.dot(a))
			if absf(d.dot(a)) > (r_a + r_b):
				return false
		return true

	func distance_to_center(other: BusOBB) -> float:
		return center.distance_to(other.center)


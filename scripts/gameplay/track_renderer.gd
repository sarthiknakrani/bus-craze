extends Node2D
class_name CarJamTrackRenderer

## Authoritative Reference 2.5D Grey Track Renderer
## Recreates the exact 3D track geometry, snug passenger fit with zero blank space,
## prominent thick 3D extruded curbs, 2.5D gateway bollards, and 4-lane guide markings.

var curve: Curve2D
var feeder_curve: Curve2D
var feeder_curve_left: Curve2D
var feeder_curve_center: Curve2D
var track_feeder_mode: String = "AUTO"
var plat_top_local: float = 245.0
var straight_x: float = 105.0
var r_center: float = 115.0
var road_half_width: float = ROAD_HALF_WIDTH
var gateway_half_width: float = GATEWAY_HALF_WIDTH
var is_dual_track: bool = false
var dual_track_configs: Array = []
var track_shape_def: RefCounted = null

var inner_meet_idx: int = -1
var inner_meet_pt := Vector2.ZERO
var outer_meet_idx: int = -1
var outer_meet_pt := Vector2.ZERO
var inner_meet_ang: float = -0.65
var outer_meet_ang: float = 0.09

# Snug geometry constants: tight fit to 4-across 2x passengers
const ROAD_HALF_WIDTH: float = 41.0
const GATEWAY_HALF_WIDTH: float = 56.0 # Spacious crosswalk path

const COLOR_ROAD := Color("5E6070")
const COLOR_ROAD_SHADOW := Color("505262")
const COLOR_CURB_FACE := Color("626576") # Vertical 3D curb wall face
const COLOR_CURB_BEVEL := Color("AFB5C6")
const COLOR_CURB_HIGHLIGHT := Color("D4DAE8")
const COLOR_SHADOW := Color(0.04, 0.10, 0.04, 0.22) # Soft contact shadow onto lawn
const COLOR_LANE_MARKING := Color(1.0, 1.0, 1.0, 0.12) # Faint 4-lane guide dashes

func _ready() -> void:
	queue_redraw()

func compute_intersections(f_outer: Array[Vector2] = [], f_inner: Array[Vector2] = []) -> void:
	if curve == null or feeder_curve == null:
		return
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_right := Vector2(straight_x, 0.0)
	var r_outer: float = r_center + self.road_half_width
	var w: float = self.road_half_width

	if f_outer.is_empty() or f_inner.is_empty():
		f_outer.clear()
		f_inner.clear()
		var f_pts = feeder_curve.get_baked_points()
		for i in range(f_pts.size()):
			var pt = f_pts[i]
			var t: Vector2
			if i < f_pts.size() - 1:
				t = (f_pts[i + 1] - pt).normalized()
			else:
				t = (pt - f_pts[i - 1]).normalized()
			var n = Vector2(-t.y, t.x)
			f_outer.append(pt - n * w)
			f_inner.append(pt + n * w)

	inner_meet_idx = -1
	inner_meet_pt = Vector2.ZERO
	for i in range(1, f_inner.size()):
		var d_prev = f_inner[i - 1].distance_to(c_right)
		var d_curr = f_inner[i].distance_to(c_right)
		if (d_prev > r_outer and d_curr <= r_outer) or (d_prev <= r_outer and d_curr > r_outer):
			inner_meet_idx = i
			var pA = f_inner[i - 1]
			var pB = f_inner[i]
			var dAB = pB - pA
			var vA = pA - c_right
			var a_quad = dAB.dot(dAB)
			var b_quad = 2.0 * vA.dot(dAB)
			var c_quad = vA.dot(vA) - r_outer * r_outer
			var disc = b_quad * b_quad - 4.0 * a_quad * c_quad
			if disc >= 0.0 and a_quad > 0.0001:
				var t_val = (-b_quad - sqrt(disc)) / (2.0 * a_quad)
				if t_val < 0.0 or t_val > 1.0:
					t_val = (-b_quad + sqrt(disc)) / (2.0 * a_quad)
				inner_meet_pt = pA + dAB * clampf(t_val, 0.0, 1.0)
			else:
				inner_meet_pt = pB
			break

	outer_meet_idx = -1
	outer_meet_pt = Vector2.ZERO
	for i in range(1, f_outer.size()):
		var d_prev = f_outer[i - 1].distance_to(c_right)
		var d_curr = f_outer[i].distance_to(c_right)
		if (d_prev > r_outer and d_curr <= r_outer) or (d_prev <= r_outer and d_curr > r_outer):
			outer_meet_idx = i
			var pA = f_outer[i - 1]
			var pB = f_outer[i]
			var dAB = pB - pA
			var vA = pA - c_right
			var a_quad = dAB.dot(dAB)
			var b_quad = 2.0 * vA.dot(dAB)
			var c_quad = vA.dot(vA) - r_outer * r_outer
			var disc = b_quad * b_quad - 4.0 * a_quad * c_quad
			if disc >= 0.0 and a_quad > 0.0001:
				var t_val = (-b_quad - sqrt(disc)) / (2.0 * a_quad)
				if t_val < 0.0 or t_val > 1.0:
					t_val = (-b_quad + sqrt(disc)) / (2.0 * a_quad)
				outer_meet_pt = pA + dAB * clampf(t_val, 0.0, 1.0)
			else:
				outer_meet_pt = pB
			break

	inner_meet_ang = (inner_meet_pt - c_right).angle() if inner_meet_idx >= 0 else -0.65
	outer_meet_ang = (outer_meet_pt - c_right).angle() if outer_meet_idx >= 0 else 0.09

func find_circle_meet(polyline: PackedVector2Array, circle_center: Vector2, radius: float) -> Dictionary:
	var res := {"idx": -1, "pt": Vector2.ZERO, "ang": 0.0}
	for i in range(1, polyline.size()):
		var d_prev = polyline[i - 1].distance_to(circle_center)
		var d_curr = polyline[i].distance_to(circle_center)
		if (d_prev > radius and d_curr <= radius) or (d_prev <= radius and d_curr > radius):
			res.idx = i
			var pA = polyline[i - 1]
			var pB = polyline[i]
			var dAB = pB - pA
			var vA = pA - circle_center
			var a_quad = dAB.dot(dAB)
			var b_quad = 2.0 * vA.dot(dAB)
			var c_quad = vA.dot(vA) - radius * radius
			var disc = b_quad * b_quad - 4.0 * a_quad * c_quad
			if disc >= 0.0 and a_quad > 0.0001:
				var t_val = (-b_quad - sqrt(disc)) / (2.0 * a_quad)
				if t_val < 0.0 or t_val > 1.0:
					t_val = (-b_quad + sqrt(disc)) / (2.0 * a_quad)
				res.pt = pA + dAB * clampf(t_val, 0.0, 1.0)
			else:
				res.pt = pB
			res.ang = (res.pt - circle_center).angle()
			return res
	return res

func _draw() -> void:
	if is_dual_track:
		_draw_dual_tracks()
		return
	if track_shape_def != null and "kind" in track_shape_def and track_shape_def.main_curve != null:
		_draw_universal_shaped_track(track_shape_def)
		return
	if track_feeder_mode == "TRIPLE" or (feeder_curve_left != null and feeder_curve != null and feeder_curve_center != null):
		_draw_triple_track()
		return
	if track_feeder_mode == "DUAL_HORIZONTAL":
		_draw_dual_horizontal_track()
		return
	if track_feeder_mode == "SINGLE_LEFT" or (feeder_curve_left != null and feeder_curve == null):
		_draw_single_left_track()
		return
	if feeder_curve_left != null and feeder_curve != null:
		_draw_dual_curved_track()
		return
	if curve == null:
		return

	# Snug 4-across track geometry
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_left := Vector2(-straight_x, 0.0)
	var c_right := Vector2(straight_x, 0.0)
	var r_outer: float = r_center + self.road_half_width
	var r_inner: float = r_center - self.road_half_width
	var w: float = self.road_half_width
	var x_gate: float = self.gateway_half_width
	var plat_y: float = r_outer + 36.0 # Connects seamlessly to platform apron at W2 waypoint (196.0 for L1, 176.0 for L2)
	
	var straight_x_inner: float = straight_x
	var r_inner_scaled: float = r_inner
	var c_left_inner := c_left
	var c_right_inner := c_right

	var n_arc: int = 48

	# -----------------------------------------------------------------
	# 1. FEEDER ROAD BOUNDARIES & INTERSECTIONS
	# -----------------------------------------------------------------
	var f_outer: Array[Vector2] = []
	var f_inner: Array[Vector2] = []

	if feeder_curve != null:
		var f_pts = feeder_curve.get_baked_points()
		for i in range(f_pts.size()):
			var pt = f_pts[i]
			var t: Vector2
			if i < f_pts.size() - 1:
				t = (f_pts[i + 1] - pt).normalized()
			else:
				t = (pt - f_pts[i - 1]).normalized()
			var n = Vector2(-t.y, t.x)
			f_outer.append(pt - n * w)
			f_inner.append(pt + n * w)
		compute_intersections(f_outer, f_inner)

	var f_left_outer := PackedVector2Array()
	var f_left_inner := PackedVector2Array()
	var fl_pts := PackedVector2Array()

	if feeder_curve_left != null:
		fl_pts = feeder_curve_left.get_baked_points()
		for i in range(fl_pts.size()):
			var pt = fl_pts[i]
			var t: Vector2
			if i < fl_pts.size() - 1:
				t = (fl_pts[i + 1] - pt).normalized()
			else:
				t = (pt - fl_pts[i - 1]).normalized()
			var n = Vector2(-t.y, t.x)
			f_left_outer.append(pt - n * w)
			f_left_inner.append(pt + n * w)

	# -----------------------------------------------------------------
	# 2. INNER HOLE RACETRACK CURB (Exposes inner 3D garden island)
	# -----------------------------------------------------------------
	var curb_inner = PackedVector2Array()
	curb_inner.append(Vector2(straight_x_inner, -r_inner_scaled))
	curb_inner.append(Vector2(-straight_x_inner, -r_inner_scaled))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_left_inner + Vector2(cos(ang), sin(ang)) * r_inner_scaled)
	curb_inner.append(Vector2(-straight_x_inner, r_inner_scaled))
	curb_inner.append(Vector2(straight_x_inner, r_inner_scaled))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_right_inner + Vector2(cos(ang), sin(ang)) * r_inner_scaled)
	curb_inner.append(Vector2(straight_x_inner, -r_inner_scaled))

	# -----------------------------------------------------------------
	# 3. OUTER CURBS (Left side & Right side, with Gateway throat opening)
	# -----------------------------------------------------------------
	var steps_to_inner = max(1, int(abs(inner_meet_ang - (-PI / 2.0)) / (PI / float(n_arc))))

	# Left outer curb
	var curb_left = PackedVector2Array()
	var curb_left_top = PackedVector2Array()

	if feeder_curve_left == null:
		curb_left.append(Vector2(-x_gate, plat_y + 1.0))
		curb_left.append(Vector2(-x_gate, r_outer))
		curb_left.append(Vector2(-straight_x, r_outer))
		for i in range(1, n_arc):
			var ang = PI / 2.0 + (float(i) / float(n_arc)) * PI
			curb_left.append(c_left + Vector2(cos(ang), sin(ang)) * r_outer)
		curb_left.append(Vector2(-straight_x, -r_outer))
		curb_left.append(Vector2(straight_x, -r_outer))
		for i in range(1, steps_to_inner):
			var ang = -PI / 2.0 + (float(i) / float(steps_to_inner)) * (inner_meet_ang - (-PI / 2.0))
			curb_left.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)

		if inner_meet_idx >= 0:
			curb_left.append(inner_meet_pt)
			for i in range(inner_meet_idx - 1, -1, -1):
				curb_left.append(f_inner[i])
	else:
		# Lower-left outer curb (gateway to left feeder mouth)
		curb_left.append(Vector2(-x_gate, plat_y + 1.0))
		curb_left.append(Vector2(-x_gate, r_outer))
		curb_left.append(Vector2(-straight_x, r_outer))
		var l_steps_in = max(1, int(abs(PI - PI / 2.0) / (PI / float(n_arc))))
		for i in range(1, l_steps_in + 1):
			var ang = PI / 2.0 + (float(i) / float(l_steps_in)) * (PI / 2.0)
			curb_left.append(c_left + Vector2(cos(ang), sin(ang)) * r_outer)

		# Upper-left outer curb (left feeder mouth to top straight and right feeder mouth)
		var ang_l_out: float = -2.43
		var l_steps_out = max(1, int(abs(-PI / 2.0 - ang_l_out) / (PI / float(n_arc))))
		for i in range(0, l_steps_out + 1):
			var ang = ang_l_out + (float(i) / float(l_steps_out)) * (-PI / 2.0 - ang_l_out)
			curb_left_top.append(c_left + Vector2(cos(ang), sin(ang)) * r_outer)
		curb_left_top.append(Vector2(-straight_x, -r_outer))
		curb_left_top.append(Vector2(straight_x, -r_outer))
		for i in range(1, steps_to_inner):
			var ang = -PI / 2.0 + (float(i) / float(steps_to_inner)) * (inner_meet_ang - (-PI / 2.0))
			curb_left_top.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)

		if inner_meet_idx >= 0:
			curb_left_top.append(inner_meet_pt)
			for i in range(inner_meet_idx - 1, -1, -1):
				curb_left_top.append(f_inner[i])

	# Right outer curb
	var steps_from_outer = max(1, int(abs(PI / 2.0 - outer_meet_ang) / (PI / float(n_arc))))
	var curb_right = PackedVector2Array()

	if outer_meet_idx >= 0:
		for i in range(outer_meet_idx):
			curb_right.append(f_outer[i])
		curb_right.append(outer_meet_pt)

	for i in range(1, steps_from_outer):
		var ang = outer_meet_ang + (float(i) / float(steps_from_outer)) * (PI / 2.0 - outer_meet_ang)
		curb_right.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)
	curb_right.append(Vector2(straight_x, r_outer))
	curb_right.append(Vector2(x_gate, r_outer))
	curb_right.append(Vector2(x_gate, plat_y + 1.0))

	# -----------------------------------------------------------------
	# 4. ROAD SURFACE POLYGONS (100% UNIFIED, SEAMLESS, ZERO GAPS)
	# -----------------------------------------------------------------
	# Build complete seamless outer boundary tracing both oval and feeder
	var outer_road := PackedVector2Array()
	# Start at gateway left
	outer_road.append(Vector2(-x_gate, plat_y + 1.0))
	outer_road.append(Vector2(-x_gate, r_outer))
	outer_road.append(Vector2(-straight_x, r_outer))
	# Left arc
	for i in range(1, n_arc):
		var ang = PI / 2.0 + (float(i) / float(n_arc)) * PI
		outer_road.append(c_left + Vector2(cos(ang), sin(ang)) * r_outer)
	# Top straight
	outer_road.append(Vector2(-straight_x, -r_outer))
	outer_road.append(Vector2(straight_x, -r_outer))
	# Top right arc to inner meet
	for i in range(1, steps_to_inner):
		var ang = -PI / 2.0 + (float(i) / float(steps_to_inner)) * (inner_meet_ang - (-PI / 2.0))
		outer_road.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)
	if inner_meet_idx >= 0:
		outer_road.append(inner_meet_pt)
		for i in range(inner_meet_idx - 1, -1, -1):
			outer_road.append(f_inner[i])
	if not f_outer.is_empty():
		outer_road.append(f_outer[0])
	if outer_meet_idx >= 0:
		for i in range(1, outer_meet_idx):
			outer_road.append(f_outer[i])
		outer_road.append(outer_meet_pt)
	for i in range(1, steps_from_outer):
		var ang = outer_meet_ang + (float(i) / float(steps_from_outer)) * (PI / 2.0 - outer_meet_ang)
		outer_road.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)
	outer_road.append(Vector2(straight_x, r_outer))
	outer_road.append(Vector2(x_gate, r_outer))
	outer_road.append(Vector2(x_gate, plat_y + 1.0))

	# -----------------------------------------------------------------
	# 5. DRAWING PIPELINE (TRUE 3D DEPTH, VERTICAL RETAINING WALLS, ROAD CAMBER, 3D CURBS)
	# -----------------------------------------------------------------
	# Step A: Dual-layer 2.5D Drop shadows onto surrounding garden lawn
	var shadow_offset_deep := Vector2(0, 14.0)
	var shadow_offset_near := Vector2(0, 7.0)
	var s_left_deep = PackedVector2Array()
	var s_left_near = PackedVector2Array()
	for pt in curb_left:
		s_left_deep.append(pt + shadow_offset_deep)
		s_left_near.append(pt + shadow_offset_near)
	var s_right_deep = PackedVector2Array()
	var s_right_near = PackedVector2Array()
	for pt in curb_right:
		s_right_deep.append(pt + shadow_offset_deep)
		s_right_near.append(pt + shadow_offset_near)

	# Deep volumetric ambient shadow + crisp contact shadow onto lawn
	draw_polyline(s_left_deep, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
	draw_polyline(s_right_deep, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
	draw_polyline(s_left_near, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)
	draw_polyline(s_right_near, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	if not curb_left_top.is_empty():
		var slt_deep = PackedVector2Array()
		var slt_near = PackedVector2Array()
		for pt in curb_left_top:
			slt_deep.append(pt + shadow_offset_deep)
			slt_near.append(pt + shadow_offset_near)
		draw_polyline(slt_deep, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
		draw_polyline(slt_near, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	if not f_left_outer.is_empty():
		var sl_out_deep := PackedVector2Array()
		var sl_in_deep := PackedVector2Array()
		var sl_out_near := PackedVector2Array()
		var sl_in_near := PackedVector2Array()
		for pt in f_left_outer:
			sl_out_deep.append(pt + shadow_offset_deep)
			sl_out_near.append(pt + shadow_offset_near)
		draw_polyline(sl_out_deep, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
		draw_polyline(sl_out_near, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	# Step B: Solid 3D Vertical Concrete Retaining Walls (Deck Extrusion H = 12.0px)
	# These physical vertical quads connect the top road deck to the ground on south-facing edges
	const WALL_H: float = 12.0
	const COLOR_WALL_LEFT := Color("343746") # South-west facing concrete wall (receives glancing light)
	const COLOR_WALL_RIGHT := Color("292b36") # South-east facing concrete wall (in directional shade)
	const COLOR_WALL_INNER := Color("1c1e26") # Inner courtyard retaining wall (deep pit shadow)
	const COLOR_WALL_SHADOW := Color(0.01, 0.05, 0.01, 0.45)

	# Left outer wall: visible where y >= -10.0 with smooth height taper towards apex
	_draw_wall_quad_strip_tapered(curb_left, WALL_H, COLOR_WALL_LEFT, true, -10.0, 25.0)

	# Right outer wall: visible from outer meet pt down to gateway throat
	_draw_wall_quad_strip_tapered(curb_right, WALL_H, COLOR_WALL_RIGHT, true, -5.0, 25.0)

	# Crisp ground contact shadow at the base of the outer vertical walls
	_draw_wall_base_shadow_tapered(curb_left, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -10.0, 25.0)
	_draw_wall_base_shadow_tapered(curb_right, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -5.0, 25.0)

	# Step C: 100% Solid, seamless grey road surface with true empty inner lagoon hole
	# Split into left and right seamless simple ribbons meeting at x=0 so the center hole is TRULY EMPTY!
	# This lets the real, continuous 3D Caribbean ocean background show right through seamlessly.
	var road_left := PackedVector2Array()
	road_left.append(Vector2(0.0, -r_outer))
	road_left.append(Vector2(-straight_x, -r_outer))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		road_left.append(c_left + Vector2(cos(ang), sin(ang)) * r_outer)
	road_left.append(Vector2(-straight_x, r_outer))
	road_left.append(Vector2(-x_gate, r_outer))
	road_left.append(Vector2(-x_gate, plat_y + 1.0))
	road_left.append(Vector2(0.0, plat_y + 1.0))
	road_left.append(Vector2(0.0, r_inner))
	road_left.append(Vector2(-straight_x, r_inner))
	for i in range(1, n_arc):
		var ang = PI / 2.0 + (float(i) / float(n_arc)) * PI
		road_left.append(c_left + Vector2(cos(ang), sin(ang)) * r_inner)
	road_left.append(Vector2(-straight_x, -r_inner))
	road_left.append(Vector2(0.0, -r_inner))

	var road_right := PackedVector2Array()
	road_right.append(Vector2(0.0, -r_outer))
	road_right.append(Vector2(straight_x, -r_outer))
	for i in range(1, steps_to_inner):
		var ang = -PI / 2.0 + (float(i) / float(steps_to_inner)) * (inner_meet_ang - (-PI / 2.0))
		road_right.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)
	if inner_meet_idx >= 0:
		road_right.append(inner_meet_pt)
		for i in range(inner_meet_idx - 1, -1, -1):
			road_right.append(f_inner[i])
	if not f_outer.is_empty():
		road_right.append(f_outer[0])
	if outer_meet_idx >= 0:
		for i in range(1, outer_meet_idx):
			road_right.append(f_outer[i])
		road_right.append(outer_meet_pt)
	for i in range(1, steps_from_outer):
		var ang = outer_meet_ang + (float(i) / float(steps_from_outer)) * (PI / 2.0 - outer_meet_ang)
		road_right.append(c_right + Vector2(cos(ang), sin(ang)) * r_outer)
	road_right.append(Vector2(straight_x, r_outer))
	road_right.append(Vector2(x_gate, r_outer))
	road_right.append(Vector2(x_gate, plat_y + 1.0))
	road_right.append(Vector2(0.0, plat_y + 1.0))
	road_right.append(Vector2(0.0, r_inner))
	road_right.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		road_right.append(c_right + Vector2(cos(ang), sin(ang)) * r_inner)
	road_right.append(Vector2(straight_x, -r_inner))
	road_right.append(Vector2(0.0, -r_inner))

	var l_polys = Geometry2D.decompose_polygon_in_convex(road_left)
	if l_polys.is_empty():
		draw_colored_polygon(road_left, COLOR_ROAD)
	else:
		for p in l_polys:
			draw_colored_polygon(p, COLOR_ROAD)

	var r_polys = Geometry2D.decompose_polygon_in_convex(road_right)
	if r_polys.is_empty():
		draw_colored_polygon(road_right, COLOR_ROAD)
	else:
		for p in r_polys:
			draw_colored_polygon(p, COLOR_ROAD)

	if not f_left_outer.is_empty() and f_left_outer.size() >= 2:
		for i in range(mini(f_left_outer.size() - 1, f_left_inner.size() - 1)):
			var pA1 = f_left_outer[i]
			var pA2 = f_left_outer[i + 1]
			var pB1 = f_left_inner[i]
			var pB2 = f_left_inner[i + 1]
			var t1 := PackedVector2Array([pA1, pA2, pB1])
			var t2 := PackedVector2Array([pB1, pA2, pB2])
			if not Geometry2D.triangulate_polygon(t1).is_empty():
				draw_colored_polygon(t1, COLOR_ROAD)
			if not Geometry2D.triangulate_polygon(t2).is_empty():
				draw_colored_polygon(t2, COLOR_ROAD)

		# Left Feeder Retaining wall on south-facing inner edge
		_draw_wall_quad_strip_tapered(f_left_inner, WALL_H, COLOR_WALL_LEFT, true, -110.0, 25.0)
		_draw_wall_base_shadow_tapered(f_left_inner, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -110.0, 25.0)

		# Left Feeder Camber
		draw_polyline(fl_pts, Color(1.0, 1.0, 1.0, 0.09), 32.0, true)
		draw_polyline(fl_pts, Color(1.0, 1.0, 1.0, 0.07), 16.0, true)
		draw_polyline(fl_pts, Color(1.0, 1.0, 1.0, 0.05), 6.0, true)

		# Left Feeder Ambient Gutters
		draw_polyline(f_left_outer, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)
		draw_polyline(f_left_inner, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)

		# Left Feeder 3D Curbs
		_draw_3d_curb(f_left_outer)
		_draw_3d_curb(f_left_inner)

		# Left Feeder 4-Lane Guidelines
		var lane_divs = [-w * 0.5, 0.0, w * 0.5]
		for l_off in lane_divs:
			var fl_div_pts := PackedVector2Array()
			for i in range(fl_pts.size()):
				var pt = fl_pts[i]
				var t: Vector2
				if i < fl_pts.size() - 1:
					t = (fl_pts[i + 1] - pt).normalized()
				else:
					t = (pt - fl_pts[i - 1]).normalized()
				var n = Vector2(-t.y, t.x)
				var p_lane = pt + n * l_off
				fl_div_pts.append(p_lane)
			_draw_dashed_path(fl_div_pts, COLOR_LANE_MARKING, 1.8, 9.0, 11.0)

	# Step D: 3D Road Camber & Lighting (Crowned asphalt center ribbon + gutter ambient occlusion)
	_draw_road_camber(straight_x, r_center, c_left, c_right, n_arc)
	# Ambient occlusion gutter shadows where road meets inner and outer curbs
	draw_polyline(curb_left, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)
	if not curb_left_top.is_empty():
		draw_polyline(curb_left_top, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)
	draw_polyline(curb_right, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)
	draw_polyline(curb_inner, Color(0.08, 0.09, 0.12, 0.38), 6.0, true)

	# Step E: Faint 4-lane guide markings (subtle dashed guidelines)
	_draw_lane_guidelines(straight_x, r_center, c_left, c_right)

	# Step G: 3D Zebra Crosswalk at Gateway Throat (Connecting loop to parking apron across 1.5X width)
	_draw_gateway_crosswalk(x_gate, r_outer, plat_y)

	# Step I: PROMINENT THICK 3D WHITE & BEVELED METALLIC/CONCRETE CURBS
	# Multi-tier beveled curb: dark crease base, stone bevel chamfer, pure white crown, specular glint
	_draw_3d_curb(curb_left)
	if not curb_left_top.is_empty():
		_draw_3d_curb(curb_left_top)
	_draw_3d_curb(curb_right)
	_draw_3d_curb(curb_inner)

	# Step J: 3D Gateway Endcap Bollards at (-x_gate, plat_y) and (x_gate, plat_y)
	_draw_gateway_bollard(Vector2(-x_gate, plat_y))
	_draw_gateway_bollard(Vector2(x_gate, plat_y))

func _draw_wall_quad_strip_tapered(pts: PackedVector2Array, max_h: float, col: Color, south_facing: bool, y_min: float, y_ramp: float) -> void:
	if pts.size() < 2:
		return
	for i in range(pts.size() - 1):
		var p1 = pts[i]
		var p2 = pts[i + 1]
		if p1.distance_to(p2) < 0.1:
			continue
		var h1 = _calc_taper_h(p1.y, max_h, south_facing, y_min, y_ramp)
		var h2 = _calc_taper_h(p2.y, max_h, south_facing, y_min, y_ramp)
		if h1 <= 0.01 and h2 <= 0.01:
			continue
		var poly := PackedVector2Array()
		poly.append(p1)
		poly.append(p2)
		if h2 > 0.01:
			poly.append(p2 + Vector2(0.0, h2))
		if h1 > 0.01:
			poly.append(p1 + Vector2(0.0, h1))
		if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
			draw_colored_polygon(poly, col)

func _draw_wall_base_shadow_tapered(pts: PackedVector2Array, max_h: float, col: Color, width: float, south_facing: bool, y_min: float, y_ramp: float) -> void:
	if pts.size() < 2:
		return
	for i in range(pts.size() - 1):
		var p1 = pts[i]
		var p2 = pts[i + 1]
		var h1 = _calc_taper_h(p1.y, max_h, south_facing, y_min, y_ramp)
		var h2 = _calc_taper_h(p2.y, max_h, south_facing, y_min, y_ramp)
		if h1 <= 0.5 and h2 <= 0.5:
			continue
		draw_line(p1 + Vector2(0.0, h1), p2 + Vector2(0.0, h2), col, width)

func _calc_taper_h(y: float, max_h: float, south_facing: bool, y_min: float, y_ramp: float) -> float:
	if south_facing:
		# Visible on southern side (y >= y_min)
		if y <= y_min:
			return 0.0
		var ramp_end = y_min + y_ramp
		if y >= ramp_end:
			return max_h
		return max_h * ((y - y_min) / y_ramp)
	else:
		# Inner hole wall: visible on northern side (y <= y_min + y_ramp)
		if y <= y_min:
			return max_h
		var ramp_end = y_min + y_ramp
		if y >= ramp_end:
			return 0.0
		return max_h * (1.0 - ((y - y_min) / y_ramp))

func _draw_road_camber(straight_x: float, r_center: float, c_l: Vector2, c_r: Vector2, n_arc: int) -> void:
	var c_pts := PackedVector2Array()
	c_pts.append(Vector2(straight_x, -r_center))
	c_pts.append(Vector2(-straight_x, -r_center))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		c_pts.append(c_l + Vector2(cos(ang), sin(ang)) * r_center)
	c_pts.append(Vector2(-straight_x, r_center))
	c_pts.append(Vector2(straight_x, r_center))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		c_pts.append(c_r + Vector2(cos(ang), sin(ang)) * r_center)
	c_pts.append(Vector2(straight_x, -r_center))

	# Road camber crown highlight (broad soft glow + narrow sheen)
	draw_polyline(c_pts, Color(1.0, 1.0, 1.0, 0.09), 32.0, true)
	draw_polyline(c_pts, Color(1.0, 1.0, 1.0, 0.07), 16.0, true)
	draw_polyline(c_pts, Color(1.0, 1.0, 1.0, 0.05), 6.0, true)

	# Feeder road camber crown highlight matching the oval
	if feeder_curve != null:
		var f_pts = feeder_curve.get_baked_points()
		if f_pts.size() >= 2:
			var f_camber_pts := PackedVector2Array()
			for pt in f_pts:
				if pt.distance_to(c_r) <= (r_center + self.road_half_width - 2.0):
					break
				f_camber_pts.append(pt)
			if f_camber_pts.size() >= 2:
				draw_polyline(f_camber_pts, Color(1.0, 1.0, 1.0, 0.09), 32.0, true)
				draw_polyline(f_camber_pts, Color(1.0, 1.0, 1.0, 0.07), 16.0, true)
				draw_polyline(f_camber_pts, Color(1.0, 1.0, 1.0, 0.05), 6.0, true)

func _draw_gateway_crosswalk(x_gate: float, r_outer: float, plat_y: float) -> void:
	# 7 white 3D zebra crosswalk bars spanning across 1.5X gateway width (135px)
	var num_bars := 7
	var bar_w := 9.0
	var bar_top_y := r_outer - 4.0
	var bar_bot_y := minf(plat_y - 2.0, r_outer + 16.0)
	var bar_h := maxf(4.0, bar_bot_y - bar_top_y)
	var span := (x_gate - 14.0) * 2.0
	var step := span / float(num_bars - 1)
	var start_x := -x_gate + 14.0

	for i in range(num_bars):
		var bx = start_x + float(i) * step
		var bar_rect := Rect2(bx - bar_w / 2.0, bar_top_y, bar_w, bar_h)
		# 3D drop shadow
		draw_rect(Rect2(bx - bar_w / 2.0, bar_top_y + 2.5, bar_w, bar_h), Color(0.10, 0.11, 0.14, 0.35))
		# Main white paint bar
		draw_rect(bar_rect, Color(0.96, 0.97, 1.0, 0.90))
		# Top edge sunlit glint
		draw_rect(Rect2(bx - bar_w / 2.0 + 1.0, bar_top_y, bar_w - 2.0, 3.0), Color(1.0, 1.0, 1.0, 0.95))

func _draw_3d_curb(pts: PackedVector2Array) -> void:
	if pts.size() < 2:
		return
	# Layer 1: Dark outer crease / bottom lip
	draw_polyline(pts, Color("454858"), 3.0, true)
	# Layer 2: Stone bevel chamfer
	draw_polyline(pts, Color("9ea4bc"), 1.9, true)
	# Layer 3: Subtle concrete highlight (soft light-grey specular, no harsh white lines!)
	draw_polyline(pts, Color("b4b8cb"), 0.8, true)

func _draw_lane_guidelines(straight_x: float, r_center: float, c_l: Vector2, c_r: Vector2) -> void:
	# Offsets for 3 lane divider boundaries between the 4 lanes
	var lane_divs = [-self.road_half_width * 0.5, 0.0, self.road_half_width * 0.5]
	for l_off in lane_divs:
		var r_div: float = r_center + l_off
		var pts = PackedVector2Array()
		pts.append(Vector2(straight_x, -r_div))
		pts.append(Vector2(-straight_x, -r_div))
		for i in range(1, 24):
			var ang = -PI / 2.0 - (float(i) / 24.0) * PI
			pts.append(c_l + Vector2(cos(ang), sin(ang)) * r_div)
		pts.append(Vector2(-straight_x, r_div))
		pts.append(Vector2(straight_x, r_div))
		for i in range(1, 16):
			var ang = PI / 2.0 - (float(i) / 24.0) * PI
			pts.append(c_r + Vector2(cos(ang), sin(ang)) * r_div)
		_draw_dashed_path(pts, COLOR_LANE_MARKING, 1.8, 9.0, 11.0)

	# Feeder 3 dashed lane divider guidelines matching the oval
	if feeder_curve != null:
		var f_pts = feeder_curve.get_baked_points()
		if f_pts.size() >= 2:
			for l_off in lane_divs:
				var f_div_pts := PackedVector2Array()
				for i in range(f_pts.size()):
					var pt = f_pts[i]
					var t: Vector2
					if i < f_pts.size() - 1:
						t = (f_pts[i + 1] - pt).normalized()
					else:
						t = (pt - f_pts[i - 1]).normalized()
					var n = Vector2(-t.y, t.x)
					var p_lane = pt + n * l_off
					if p_lane.distance_to(c_r) <= (r_center + self.road_half_width - 2.0):
						break
					f_div_pts.append(p_lane)
				_draw_dashed_path(f_div_pts, COLOR_LANE_MARKING, 1.8, 9.0, 11.0)

func _draw_dashed_path(pts: PackedVector2Array, col: Color, width: float, dash_len: float, gap_len: float) -> void:
	if pts.size() < 2: return
	var is_drawing := true
	var curr_rem := dash_len
	
	for i in range(pts.size() - 1):
		var p1 = pts[i]
		var p2 = pts[i + 1]
		var seg_len = p1.distance_to(p2)
		if seg_len < 0.01: continue
		var seg_dir = (p2 - p1) / seg_len
		var walked: float = 0.0
		
		while walked < seg_len:
			var step = minf(curr_rem, seg_len - walked)
			var start_pt = p1 + seg_dir * walked
			var end_pt = p1 + seg_dir * (walked + step)
			if is_drawing:
				draw_line(start_pt, end_pt, col, width)
			walked += step
			curr_rem -= step
			if curr_rem <= 0.001:
				is_drawing = not is_drawing
				curr_rem = dash_len if is_drawing else gap_len

func _draw_gateway_bollard(pos: Vector2) -> void:
	# 3D cylindrical white stone post with soft contact shadow and bright specular cap
	_draw_custom_ellipse(pos + Vector2(0, 3.0), Vector2(7.0, 3.5), Color(0.01, 0.06, 0.16, 0.35))
	# Post pillar body (crisp white stone)
	draw_rect(Rect2(pos.x - 4.5, pos.y - 10.0, 9.0, 11.0), Color("949bb2"))
	draw_rect(Rect2(pos.x - 3.5, pos.y - 10.0, 7.5, 11.0), Color("dce1ed"))
	draw_rect(Rect2(pos.x - 2.0, pos.y - 10.0, 4.0, 11.0), Color("ffffff"))
	# Post cap (rounded white dome)
	_draw_custom_ellipse(pos + Vector2(0, -10.0), Vector2(5.5, 3.0), Color("c4c9d8"))
	_draw_custom_ellipse(pos + Vector2(0, -10.5), Vector2(4.2, 2.2), Color("ffffff"))

func _draw_gateway_dashed_line(gw: float, y_pos: float) -> void:
	var num_dashes := 7
	var span := (gw - 10.0) * 2.0
	var step := span / float(num_dashes)
	var dash_w := step * 0.60
	var start_x := -gw + 10.0 + (step - dash_w) * 0.5
	for i in range(num_dashes):
		var bx = start_x + float(i) * step
		draw_line(Vector2(bx, y_pos + 1.0), Vector2(bx + dash_w, y_pos + 1.0), Color(0.10, 0.12, 0.18, 0.40), 2.5)
		draw_line(Vector2(bx, y_pos), Vector2(bx + dash_w, y_pos), Color(0.98, 0.99, 1.0, 0.92), 2.5)

## Shortest distance from `p` to the polyline `pts`.
## Returns a large number for an empty polyline.
static func _dist_to_polyline(p: Vector2, pts: PackedVector2Array) -> float:
	var best := 1.0e9
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := 0.0
		if l2 > 0.0001:
			t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func _draw_custom_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a = float(i) / 16.0 * TAU
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, color)

func _draw_dual_curved_track() -> void:
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_left := Vector2(-straight_x, 0.0)
	var c_right := Vector2(straight_x, 0.0)
	var w: float = road_half_width
	var r_outer: float = r_center + w
	var r_inner: float = r_center - w
	var x_gate: float = gateway_half_width
	var plat_y: float = plat_top_local
	var n_arc: int = 36

	if feeder_curve == null or feeder_curve_left == null:
		return

	# 1. Sample right feeder ribbons from curve (enters upper-right, sweeps down-left)
	var fr_pts := feeder_curve.get_baked_points()
	if fr_pts.size() < 2:
		return

	var f_outer_r := PackedVector2Array() # lower/outer side facing platform
	var f_inner_r := PackedVector2Array() # upper/cradle side facing sky
	for i in range(fr_pts.size()):
		var pt = fr_pts[i]
		var t = (fr_pts[i + 1] - pt).normalized() if i < fr_pts.size() - 1 else (pt - fr_pts[i - 1]).normalized()
		var n = Vector2(-t.y, t.x)
		f_outer_r.append(pt - n * w)
		f_inner_r.append(pt + n * w)

	var r_inner_meet = find_circle_meet(f_inner_r, c_right, r_outer)
	var r_outer_meet = find_circle_meet(f_outer_r, c_right, r_outer)
	if r_inner_meet.idx == -1 or r_outer_meet.idx == -1:
		return

	var idx_ro: int = r_outer_meet.idx
	var pt_ro: Vector2 = r_outer_meet.pt
	var ang_ro: float = r_outer_meet.ang

	var idx_ri: int = r_inner_meet.idx
	var pt_ri: Vector2 = r_inner_meet.pt
	var ang_ri: float = r_inner_meet.ang

	# 2. Sample left feeder ribbons from curve (comes horizontally from left boundary, bends upward)
	var fl_pts := feeder_curve_left.get_baked_points()
	if fl_pts.size() < 2:
		return

	var f_inner_l := PackedVector2Array() # upper/cradle side facing sky (pt - n*w)
	var f_outer_l := PackedVector2Array() # lower/outer side facing platform (pt + n*w)
	for i in range(fl_pts.size()):
		var pt = fl_pts[i]
		var t = (fl_pts[i + 1] - pt).normalized() if i < fl_pts.size() - 1 else (pt - fl_pts[i - 1]).normalized()
		var n = Vector2(-t.y, t.x)
		f_inner_l.append(pt - n * w)
		f_outer_l.append(pt + n * w)

	var l_inner_meet = find_circle_meet(f_inner_l, c_left, r_outer)
	var l_outer_meet = find_circle_meet(f_outer_l, c_left, r_outer)
	if l_inner_meet.idx == -1 or l_outer_meet.idx == -1:
		return

	var idx_li: int = l_inner_meet.idx
	var pt_li: Vector2 = l_inner_meet.pt
	var ang_li: float = l_inner_meet.ang

	var idx_lo: int = l_outer_meet.idx
	var pt_lo: Vector2 = l_outer_meet.pt
	var ang_lo: float = l_outer_meet.ang
	if ang_lo < 0.0:
		ang_lo += 2.0 * PI

	# 3. Inner Island Curb (Long horizontal opening)
	var curb_inner := PackedVector2Array()
	curb_inner.append(Vector2(straight_x, -r_inner))
	curb_inner.append(Vector2(-straight_x, -r_inner))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_left + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(-straight_x, r_inner))
	curb_inner.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_right + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(straight_x, -r_inner))

	# 4. Top Cradle Curb (between incoming feeders across top of oval)
	var cradle_curb := PackedVector2Array()
	for i in range(idx_li):
		cradle_curb.append(f_inner_l[i])
	cradle_curb.append(pt_li)
	var steps := 16
	for i in range(1, steps):
		var a = ang_li + (float(i) / float(steps)) * (-PI / 2.0 - ang_li)
		cradle_curb.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	cradle_curb.append(Vector2(-straight_x, -r_outer))
	cradle_curb.append(Vector2(straight_x, -r_outer))
	for i in range(1, steps):
		var a = -PI / 2.0 + (float(i) / float(steps)) * (ang_ri - (-PI / 2.0))
		cradle_curb.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	cradle_curb.append(pt_ri)
	for i in range(idx_ri - 1, -1, -1):
		cradle_curb.append(f_inner_r[i])

	# 5. Right Outer Curb (from right feeder lower ribbon, around right circle to connector)
	var right_outer_curb := PackedVector2Array()
	for i in range(idx_ro):
		right_outer_curb.append(f_outer_r[i])
	right_outer_curb.append(pt_ro)
	for i in range(1, steps):
		var a = ang_ro + (float(i) / float(steps)) * (PI / 2.0 - ang_ro)
		right_outer_curb.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	right_outer_curb.append(Vector2(straight_x, r_outer))
	right_outer_curb.append(Vector2(x_gate, r_outer))
	right_outer_curb.append(Vector2(x_gate, plat_y + 1.0))

	# 6. Left Outer Curb (from left feeder lower ribbon, around left circle to connector)
	var left_outer_curb := PackedVector2Array()
	for i in range(idx_lo):
		left_outer_curb.append(f_outer_l[i])
	left_outer_curb.append(pt_lo)
	for i in range(1, steps):
		var a = ang_lo + (float(i) / float(steps)) * (PI / 2.0 - ang_lo)
		left_outer_curb.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	left_outer_curb.append(Vector2(-straight_x, r_outer))
	left_outer_curb.append(Vector2(-x_gate, r_outer))
	left_outer_curb.append(Vector2(-x_gate, plat_y + 1.0))

	# 7. Dual Ribbon Road Surfaces (meeting at x=0)
	var road_left := PackedVector2Array()
	road_left.append(Vector2(0.0, -r_outer))
	road_left.append(Vector2(-straight_x, -r_outer))
	for i in range(1, steps):
		var a = -PI / 2.0 + (float(i) / float(steps)) * (ang_li - (-PI / 2.0))
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	road_left.append(pt_li)
	for i in range(idx_li - 1, -1, -1):
		road_left.append(f_inner_l[i])
	road_left.append(f_outer_l[0])
	for i in range(1, idx_lo):
		road_left.append(f_outer_l[i])
	road_left.append(pt_lo)
	for i in range(1, steps):
		var a = ang_lo + (float(i) / float(steps)) * (PI / 2.0 - ang_lo)
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	road_left.append(Vector2(-straight_x, r_outer))
	road_left.append(Vector2(-x_gate, r_outer))
	road_left.append(Vector2(-x_gate, plat_y + 1.0))
	road_left.append(Vector2(0.0, plat_y + 1.0))
	road_left.append(Vector2(0.0, r_inner))
	road_left.append(Vector2(-straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 + float(i) / float(n_arc) * PI
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_inner)
	road_left.append(Vector2(-straight_x, -r_inner))
	road_left.append(Vector2(0.0, -r_inner))

	var road_right := PackedVector2Array()
	road_right.append(Vector2(0.0, -r_outer))
	road_right.append(Vector2(straight_x, -r_outer))
	for i in range(1, steps):
		var a = -PI / 2.0 + (float(i) / float(steps)) * (ang_ri - (-PI / 2.0))
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	road_right.append(pt_ri)
	for i in range(idx_ri - 1, -1, -1):
		road_right.append(f_inner_r[i])
	road_right.append(f_outer_r[0])
	for i in range(1, idx_ro):
		road_right.append(f_outer_r[i])
	road_right.append(pt_ro)
	for i in range(1, steps):
		var a = ang_ro + (float(i) / float(steps)) * (PI / 2.0 - ang_ro)
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	road_right.append(Vector2(straight_x, r_outer))
	road_right.append(Vector2(x_gate, r_outer))
	road_right.append(Vector2(x_gate, plat_y + 1.0))
	road_right.append(Vector2(0.0, plat_y + 1.0))
	road_right.append(Vector2(0.0, r_inner))
	road_right.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 - float(i) / float(n_arc) * PI
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_inner)
	road_right.append(Vector2(straight_x, -r_inner))
	road_right.append(Vector2(0.0, -r_inner))

	# 8. Soft Drop Shadows onto Lawn
	var s_deep := Vector2(0.0, 14.0)
	var s_near := Vector2(0.0, 7.0)
	for curb in [left_outer_curb, right_outer_curb, cradle_curb]:
		var s1 := PackedVector2Array()
		var s2 := PackedVector2Array()
		for pt in curb:
			s1.append(pt + s_deep)
			s2.append(pt + s_near)
		draw_polyline(s1, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
		draw_polyline(s2, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	# 9. 3D Vertical Retaining Walls
	const WALL_H: float = 12.0
	const COLOR_WALL_LEFT := Color("343746")
	const COLOR_WALL_RIGHT := Color("292b36")
	const COLOR_WALL_SHADOW := Color(0.01, 0.05, 0.01, 0.45)
	_draw_wall_quad_strip_tapered(left_outer_curb, WALL_H, COLOR_WALL_LEFT, true, -10.0, 25.0)
	_draw_wall_quad_strip_tapered(right_outer_curb, WALL_H, COLOR_WALL_RIGHT, true, -5.0, 25.0)
	_draw_wall_base_shadow_tapered(left_outer_curb, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -10.0, 25.0)
	_draw_wall_base_shadow_tapered(right_outer_curb, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -5.0, 25.0)

	# 10. Road Surface (Plain solid grey, NO markings, NO asphalt texture)
	draw_colored_polygon(road_left, COLOR_ROAD)
	draw_colored_polygon(road_right, COLOR_ROAD)

	# 11. Subtle 3D Camber Sheen
	_draw_road_camber(straight_x, r_center, c_left, c_right, n_arc)
	draw_polyline(fl_pts, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)
	draw_polyline(fr_pts, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)

	# 12. Gateway Bollards
	_draw_gateway_bollard(Vector2(-x_gate, plat_y))
	_draw_gateway_bollard(Vector2(x_gate, plat_y))

	# 13. PROMINENT 3D BEVELED WHITE CURBS
	_draw_3d_curb(left_outer_curb)
	_draw_3d_curb(right_outer_curb)
	_draw_3d_curb(cradle_curb)
	_draw_3d_curb(curb_inner)

func _draw_single_left_track() -> void:
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_left := Vector2(-straight_x, 0.0)
	var c_right := Vector2(straight_x, 0.0)
	var w: float = road_half_width
	var r_outer: float = r_center + w
	var r_inner: float = r_center - w
	var x_gate: float = gateway_half_width
	var plat_y: float = plat_top_local
	var n_arc: int = 36
	var steps: int = 16

	if feeder_curve_left == null:
		return

	var fl_pts := feeder_curve_left.get_baked_points()
	if fl_pts.size() < 2:
		return

	var f_inner_l := PackedVector2Array()
	var f_outer_l := PackedVector2Array()
	for i in range(fl_pts.size()):
		var pt = fl_pts[i]
		var t = (fl_pts[i + 1] - pt).normalized() if i < fl_pts.size() - 1 else (pt - fl_pts[i - 1]).normalized()
		var n = Vector2(-t.y, t.x)
		f_inner_l.append(pt - n * w)
		f_outer_l.append(pt + n * w)

	var l_inner_meet = find_circle_meet(f_inner_l, c_left, r_outer)
	var l_outer_meet = find_circle_meet(f_outer_l, c_left, r_outer)
	if l_inner_meet.idx == -1 or l_outer_meet.idx == -1:
		return

	var idx_li: int = l_inner_meet.idx
	var pt_li: Vector2 = l_inner_meet.pt
	var ang_li: float = l_inner_meet.ang

	var idx_lo: int = l_outer_meet.idx
	var pt_lo: Vector2 = l_outer_meet.pt
	var ang_lo: float = l_outer_meet.ang
	if ang_lo < 0.0:
		ang_lo += 2.0 * PI

	# 1. Inner Island Curb
	var curb_inner := PackedVector2Array()
	curb_inner.append(Vector2(straight_x, -r_inner))
	curb_inner.append(Vector2(-straight_x, -r_inner))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_left + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(-straight_x, r_inner))
	curb_inner.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_right + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(straight_x, -r_inner))

	# 2. Cradle / Top & Right Outer Curb
	var top_right_curb := PackedVector2Array()
	for i in range(idx_li):
		top_right_curb.append(f_inner_l[i])
	top_right_curb.append(pt_li)
	for i in range(1, steps):
		var a = ang_li + (float(i) / float(steps)) * (-PI / 2.0 - ang_li)
		top_right_curb.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	top_right_curb.append(Vector2(-straight_x, -r_outer))
	top_right_curb.append(Vector2(straight_x, -r_outer))
	for i in range(1, n_arc):
		var a = -PI / 2.0 + (float(i) / float(n_arc)) * PI
		top_right_curb.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	top_right_curb.append(Vector2(straight_x, r_outer))
	top_right_curb.append(Vector2(x_gate, r_outer))
	top_right_curb.append(Vector2(x_gate, plat_y + 1.0))

	# 3. Left Outer Curb
	var left_outer_curb := PackedVector2Array()
	for i in range(idx_lo):
		left_outer_curb.append(f_outer_l[i])
	left_outer_curb.append(pt_lo)
	for i in range(1, steps):
		var a = ang_lo + (float(i) / float(steps)) * (PI / 2.0 - ang_lo)
		left_outer_curb.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	left_outer_curb.append(Vector2(-straight_x, r_outer))
	left_outer_curb.append(Vector2(-x_gate, r_outer))
	left_outer_curb.append(Vector2(-x_gate, plat_y + 1.0))

	# 4. Road Surfaces (split at x=0)
	var road_left := PackedVector2Array()
	road_left.append(Vector2(0.0, -r_outer))
	road_left.append(Vector2(-straight_x, -r_outer))
	for i in range(1, steps):
		var a = -PI / 2.0 + (float(i) / float(steps)) * (ang_li - (-PI / 2.0))
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	road_left.append(pt_li)
	for i in range(idx_li - 1, -1, -1):
		road_left.append(f_inner_l[i])
	road_left.append(f_outer_l[0])
	for i in range(1, idx_lo):
		road_left.append(f_outer_l[i])
	road_left.append(pt_lo)
	for i in range(1, steps):
		var a = ang_lo + (float(i) / float(steps)) * (PI / 2.0 - ang_lo)
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	road_left.append(Vector2(-straight_x, r_outer))
	road_left.append(Vector2(-x_gate, r_outer))
	road_left.append(Vector2(-x_gate, plat_y + 1.0))
	road_left.append(Vector2(0.0, plat_y + 1.0))
	road_left.append(Vector2(0.0, r_inner))
	road_left.append(Vector2(-straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 + float(i) / float(n_arc) * PI
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_inner)
	road_left.append(Vector2(-straight_x, -r_inner))
	road_left.append(Vector2(0.0, -r_inner))

	var road_right := PackedVector2Array()
	road_right.append(Vector2(0.0, -r_outer))
	road_right.append(Vector2(straight_x, -r_outer))
	for i in range(1, n_arc):
		var a = -PI / 2.0 + (float(i) / float(n_arc)) * PI
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	road_right.append(Vector2(straight_x, r_outer))
	road_right.append(Vector2(x_gate, r_outer))
	road_right.append(Vector2(x_gate, plat_y + 1.0))
	road_right.append(Vector2(0.0, plat_y + 1.0))
	road_right.append(Vector2(0.0, r_inner))
	road_right.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 - float(i) / float(n_arc) * PI
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_inner)
	road_right.append(Vector2(straight_x, -r_inner))
	road_right.append(Vector2(0.0, -r_inner))

	# 5. Drop Shadows
	var s_deep := Vector2(0.0, 14.0)
	var s_near := Vector2(0.0, 7.0)
	for curb in [left_outer_curb, top_right_curb]:
		var s1 := PackedVector2Array()
		var s2 := PackedVector2Array()
		for pt in curb:
			s1.append(pt + s_deep)
			s2.append(pt + s_near)
		draw_polyline(s1, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
		draw_polyline(s2, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	# 6. Retaining Walls
	const WALL_H: float = 12.0
	const COLOR_WALL_LEFT := Color("343746")
	const COLOR_WALL_RIGHT := Color("292b36")
	const COLOR_WALL_SHADOW := Color(0.01, 0.05, 0.01, 0.45)
	_draw_wall_quad_strip_tapered(left_outer_curb, WALL_H, COLOR_WALL_LEFT, true, -10.0, 25.0)
	_draw_wall_quad_strip_tapered(top_right_curb, WALL_H, COLOR_WALL_RIGHT, true, -5.0, 25.0)
	_draw_wall_base_shadow_tapered(left_outer_curb, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -10.0, 25.0)
	_draw_wall_base_shadow_tapered(top_right_curb, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -5.0, 25.0)

	# 7. Road Surfaces
	draw_colored_polygon(road_left, COLOR_ROAD)
	draw_colored_polygon(road_right, COLOR_ROAD)

	# 8. Subtle Camber Sheen
	_draw_road_camber(straight_x, r_center, c_left, c_right, n_arc)
	draw_polyline(fl_pts, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)

	# 9. Gateway Bollards
	_draw_gateway_bollard(Vector2(-x_gate, plat_y))
	_draw_gateway_bollard(Vector2(x_gate, plat_y))

	# 10. Curbs
	_draw_3d_curb(left_outer_curb)
	_draw_3d_curb(top_right_curb)
	_draw_3d_curb(curb_inner)

func _draw_dual_horizontal_track() -> void:
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_left := Vector2(-straight_x, 0.0)
	var c_right := Vector2(straight_x, 0.0)
	var w: float = road_half_width
	var r_outer: float = r_center + w
	var r_inner: float = r_center - w
	var x_gate: float = gateway_half_width
	var plat_y: float = plat_top_local
	var n_arc: int = 36

	# 1. Inner Island Curb (Long horizontal opening exposing garden lawn)
	var curb_inner := PackedVector2Array()
	curb_inner.append(Vector2(straight_x, -r_inner))
	curb_inner.append(Vector2(-straight_x, -r_inner))
	for i in range(1, n_arc):
		var ang = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_left + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(-straight_x, r_inner))
	curb_inner.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var ang = PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_inner.append(c_right + Vector2(cos(ang), sin(ang)) * r_inner)
	curb_inner.append(Vector2(straight_x, -r_inner))

	# 2. Main Oval Road Surface (Left & Right halves)
	var road_left := PackedVector2Array()
	road_left.append(Vector2(0.0, -r_outer))
	road_left.append(Vector2(-straight_x, -r_outer))
	for i in range(1, n_arc):
		var a = -PI / 2.0 - (float(i) / float(n_arc)) * PI
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	road_left.append(Vector2(-straight_x, r_outer))
	road_left.append(Vector2(-x_gate, r_outer))
	road_left.append(Vector2(-x_gate, plat_y + 1.0))
	road_left.append(Vector2(0.0, plat_y + 1.0))
	road_left.append(Vector2(0.0, r_inner))
	road_left.append(Vector2(-straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 + float(i) / float(n_arc) * PI
		road_left.append(c_left + Vector2(cos(a), sin(a)) * r_inner)
	road_left.append(Vector2(-straight_x, -r_inner))
	road_left.append(Vector2(0.0, -r_inner))

	var road_right := PackedVector2Array()
	road_right.append(Vector2(0.0, -r_outer))
	road_right.append(Vector2(straight_x, -r_outer))
	for i in range(1, n_arc):
		var a = -PI / 2.0 + (float(i) / float(n_arc)) * PI
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	road_right.append(Vector2(straight_x, r_outer))
	road_right.append(Vector2(x_gate, r_outer))
	road_right.append(Vector2(x_gate, plat_y + 1.0))
	road_right.append(Vector2(0.0, plat_y + 1.0))
	road_right.append(Vector2(0.0, r_inner))
	road_right.append(Vector2(straight_x, r_inner))
	for i in range(1, n_arc):
		var a = PI / 2.0 - float(i) / float(n_arc) * PI
		road_right.append(c_right + Vector2(cos(a), sin(a)) * r_inner)
	road_right.append(Vector2(straight_x, -r_inner))
	road_right.append(Vector2(0.0, -r_inner))

	# 3. Left & Right Horizontal Highway Quads (at y = -42.0)
	var left_feeder_quad := PackedVector2Array([
		Vector2(-350.0, -42.0 - w),
		Vector2(-straight_x, -42.0 - w),
		Vector2(-straight_x, -42.0 + w),
		Vector2(-350.0, -42.0 + w)
	])

	var right_feeder_quad := PackedVector2Array([
		Vector2(straight_x, -42.0 - w),
		Vector2(350.0, -42.0 - w),
		Vector2(350.0, -42.0 + w),
		Vector2(straight_x, -42.0 + w)
	])

	# 4. Horizontal Feeder Curbs
	var curb_hl_top := PackedVector2Array([Vector2(-350.0, -42.0 - w), Vector2(-straight_x, -42.0 - w)])
	var curb_hl_bot := PackedVector2Array([Vector2(-350.0, -42.0 + w), Vector2(-straight_x, -42.0 + w)])
	var curb_hr_top := PackedVector2Array([Vector2(straight_x, -42.0 - w), Vector2(350.0, -42.0 - w)])
	var curb_hr_bot := PackedVector2Array([Vector2(straight_x, -42.0 + w), Vector2(350.0, -42.0 + w)])

	# 5. Oval Outer Curbs
	var curb_left_outer := PackedVector2Array()
	curb_left_outer.append(Vector2(-x_gate, plat_y + 1.0))
	curb_left_outer.append(Vector2(-x_gate, r_outer))
	curb_left_outer.append(Vector2(-straight_x, r_outer))
	for i in range(1, n_arc):
		var a = PI / 2.0 + (float(i) / float(n_arc)) * PI
		curb_left_outer.append(c_left + Vector2(cos(a), sin(a)) * r_outer)
	curb_left_outer.append(Vector2(-straight_x, -r_outer))

	var curb_right_outer := PackedVector2Array()
	curb_right_outer.append(Vector2(x_gate, plat_y + 1.0))
	curb_right_outer.append(Vector2(x_gate, r_outer))
	curb_right_outer.append(Vector2(straight_x, r_outer))
	for i in range(1, n_arc):
		var a = PI / 2.0 - (float(i) / float(n_arc)) * PI
		curb_right_outer.append(c_right + Vector2(cos(a), sin(a)) * r_outer)
	curb_right_outer.append(Vector2(straight_x, -r_outer))

	var curb_top_straight := PackedVector2Array([Vector2(-straight_x, -r_outer), Vector2(straight_x, -r_outer)])

	# 6. Soft Drop Shadows onto Lawn
	var s_deep := Vector2(0.0, 14.0)
	var s_near := Vector2(0.0, 7.0)
	for curb in [curb_left_outer, curb_right_outer, curb_top_straight, curb_hl_bot, curb_hr_bot]:
		var s1 := PackedVector2Array()
		var s2 := PackedVector2Array()
		for pt in curb:
			s1.append(pt + s_deep)
			s2.append(pt + s_near)
		draw_polyline(s1, Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
		draw_polyline(s2, Color(0.01, 0.04, 0.01, 0.55), 12.0, true)

	# 7. Retaining Walls
	const WALL_H: float = 12.0
	const COLOR_WALL_LEFT := Color("343746")
	const COLOR_WALL_RIGHT := Color("292b36")
	const COLOR_WALL_SHADOW := Color(0.01, 0.05, 0.01, 0.45)
	_draw_wall_quad_strip_tapered(curb_left_outer, WALL_H, COLOR_WALL_LEFT, true, -10.0, 25.0)
	_draw_wall_quad_strip_tapered(curb_right_outer, WALL_H, COLOR_WALL_RIGHT, true, -5.0, 25.0)
	_draw_wall_base_shadow_tapered(curb_left_outer, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -10.0, 25.0)
	_draw_wall_base_shadow_tapered(curb_right_outer, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -5.0, 25.0)

	# 8. Road Surfaces (100% Solid Grey, zero gap, zero triangulation failure)
	draw_colored_polygon(road_left, COLOR_ROAD)
	draw_colored_polygon(road_right, COLOR_ROAD)
	draw_colored_polygon(left_feeder_quad, COLOR_ROAD)
	draw_colored_polygon(right_feeder_quad, COLOR_ROAD)

	# 9. Camber & Lane Dashes
	_draw_road_camber(straight_x, r_center, c_left, c_right, n_arc)
	draw_polyline(PackedVector2Array([Vector2(-350.0, -42.0), Vector2(-straight_x, -42.0)]), Color(1.0, 1.0, 1.0, 0.08), 28.0, true)
	draw_polyline(PackedVector2Array([Vector2(straight_x, -42.0), Vector2(350.0, -42.0)]), Color(1.0, 1.0, 1.0, 0.08), 28.0, true)

	# 10. Gateway Bollards
	_draw_gateway_bollard(Vector2(-x_gate, plat_y))
	_draw_gateway_bollard(Vector2(x_gate, plat_y))

	# 11. Prominent 3D Curbs
	_draw_3d_curb(curb_left_outer)
	_draw_3d_curb(curb_right_outer)
	_draw_3d_curb(curb_top_straight)
	_draw_3d_curb(curb_hl_top)
	_draw_3d_curb(curb_hl_bot)
	_draw_3d_curb(curb_hr_top)
	_draw_3d_curb(curb_hr_bot)
	_draw_3d_curb(curb_inner)

func _draw_triple_track() -> void:
	var straight_x: float = self.straight_x
	var r_center: float = self.r_center
	var c_left := Vector2(-straight_x, 0.0)
	var c_right := Vector2(straight_x, 0.0)
	var w: float = road_half_width
	var r_outer: float = r_center + w
	var r_inner: float = r_center - w
	var x_gate: float = gateway_half_width
	var plat_y: float = plat_top_local
	var n_arc: int = 36
	var steps: int = 16

	# First draw dual curved track geometry
	_draw_dual_curved_track()

	# Center Vertical Grand Avenue (from y = -240.0 down to top straight at y = -r_outer = -145.0)
	var c_top_y := -240.0
	var c_bot_y := -r_outer
	var road_center := PackedVector2Array([
		Vector2(-w, c_top_y),
		Vector2(w, c_top_y),
		Vector2(w, c_bot_y + 2.0),
		Vector2(-w, c_bot_y + 2.0)
	])

	# Center vertical curbs
	var curb_c_left := PackedVector2Array([
		Vector2(-w, c_top_y),
		Vector2(-w, c_bot_y)
	])
	var curb_c_right := PackedVector2Array([
		Vector2(w, c_top_y),
		Vector2(w, c_bot_y)
	])

	# Shadows for center avenue
	var s_deep := Vector2(0.0, 14.0)
	var s_near := Vector2(0.0, 7.0)
	draw_polyline(PackedVector2Array([curb_c_left[0] + s_deep, curb_c_left[1] + s_deep]), Color(0.01, 0.05, 0.01, 0.35), 24.0, true)
	draw_polyline(PackedVector2Array([curb_c_right[0] + s_deep, curb_c_right[1] + s_deep]), Color(0.01, 0.05, 0.01, 0.35), 24.0, true)

	# Center road surface
	draw_colored_polygon(road_center, COLOR_ROAD)

	# Center road camber & lane dashes
	draw_polyline(PackedVector2Array([Vector2(0, c_top_y), Vector2(0, c_bot_y)]), Color(1.0, 1.0, 1.0, 0.12), 28.0, true)

	# 3D curbs for center avenue
	_draw_3d_curb(curb_c_left)
	_draw_3d_curb(curb_c_right)


func _draw_dual_tracks() -> void:
	var configs: Array = dual_track_configs
	if configs.is_empty():
		configs = [
			{"cx": -160.0, "is_left": true},
			{"cx": 160.0, "is_left": false}
		]

	var sx := 45.0
	var rc := 60.0
	var rw := 40.0
	var r_out := rc + rw # 100.0
	var r_in := rc - rw  # 20.0
	var n_arc := 32
	var f_top_y := -950.0

	for t_info in configs:
		var cx: float = t_info.get("cx", -160.0)
		var is_left: bool = t_info.get("is_left", cx < 0.0)
		var cl := Vector2(cx - sx, 0.0)
		var cr := Vector2(cx + sx, 0.0)

		var outer_pts := PackedVector2Array()
		var inner_pts := PackedVector2Array()

		# Inner hole
		inner_pts.append(Vector2(cr.x, -r_in))
		inner_pts.append(Vector2(cl.x, -r_in))
		for i in range(1, n_arc):
			var a = -PI / 2.0 - (float(i) / float(n_arc)) * PI
			inner_pts.append(cl + Vector2(cos(a), sin(a)) * r_in)
		inner_pts.append(Vector2(cl.x, r_in))
		inner_pts.append(Vector2(cr.x, r_in))
		for i in range(1, n_arc):
			var a = PI / 2.0 - (float(i) / float(n_arc)) * PI
			inner_pts.append(cr + Vector2(cos(a), sin(a)) * r_in)
		inner_pts.append(Vector2(cr.x, -r_in))

		if is_left:
			var f_inner_x := cx - sx - rw
			var f_outer_x := cx - sx - 2.0 * rw
			var meet_y := -sqrt(r_out * r_out - (f_inner_x - cl.x) * (f_inner_x - cl.x))
			var ang_meet = atan2(meet_y, f_inner_x - cl.x)

			outer_pts.append(Vector2(f_inner_x, f_top_y))
			outer_pts.append(Vector2(f_inner_x, meet_y))
			var steps_top = 8
			for i in range(1, steps_top):
				var a = lerpf(ang_meet, -PI / 2.0, float(i) / float(steps_top))
				outer_pts.append(cl + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(cr.x, -r_out))
			for i in range(0, n_arc + 1):
				var a = -PI / 2.0 + (float(i) / float(n_arc)) * PI
				outer_pts.append(cr + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(cl.x, r_out))
			for i in range(0, n_arc / 2 + 1):
				var a = PI / 2.0 + (float(i) / float(n_arc / 2)) * (PI / 2.0)
				outer_pts.append(cl + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(f_outer_x, 0.0))
			outer_pts.append(Vector2(f_outer_x, f_top_y))
		else:
			var f_inner_x := cx + sx + rw
			var f_outer_x := cx + sx + 2.0 * rw
			var meet_y := -sqrt(r_out * r_out - (f_inner_x - cr.x) * (f_inner_x - cr.x))
			var ang_meet = atan2(meet_y, f_inner_x - cr.x)

			outer_pts.append(Vector2(f_outer_x, f_top_y))
			outer_pts.append(Vector2(f_outer_x, 0.0))
			for i in range(0, n_arc / 2 + 1):
				var a = 0.0 + (float(i) / float(n_arc / 2)) * (PI / 2.0)
				outer_pts.append(cr + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(cl.x, r_out))
			for i in range(0, n_arc + 1):
				var a = PI / 2.0 + (float(i) / float(n_arc)) * PI
				outer_pts.append(cl + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(cr.x, -r_out))
			var steps_top = 8
			for i in range(1, steps_top):
				var a = lerpf(-PI / 2.0, ang_meet, float(i) / float(steps_top))
				outer_pts.append(cr + Vector2(cos(a), sin(a)) * r_out)
			outer_pts.append(Vector2(f_inner_x, meet_y))
			outer_pts.append(Vector2(f_inner_x, f_top_y))

		# 1. Drop shadow onto lawn
		var shadow_pts := PackedVector2Array()
		for pt in outer_pts:
			shadow_pts.append(pt + Vector2(0, 10.0))
		draw_polyline(shadow_pts, COLOR_SHADOW, 16.0, true)

		# 2. 3D Retaining wall face along bottom
		var wall_pts := PackedVector2Array()
		for pt in outer_pts:
			if pt.y > 10.0:
				wall_pts.append(pt)
		if wall_pts.size() >= 2:
			for i in range(wall_pts.size() - 1):
				var pA = wall_pts[i]
				var pB = wall_pts[i + 1]
				var quad := PackedVector2Array([pA, pB, pB + Vector2(0, 10.0), pA + Vector2(0, 10.0)])
				draw_colored_polygon(quad, COLOR_CURB_FACE)

		# 3. Road surface polygon (plain smooth grey, no asphalt textures!)
		var clipped = Geometry2D.clip_polygons(outer_pts, inner_pts)
		for p in clipped:
			draw_colored_polygon(p, COLOR_ROAD)

		# 4. 3D Curbs (subtle concrete bevel highlight, no harsh white line)
		draw_polyline(outer_pts, Color("b4b8cb"), 0.9, false)
		draw_polyline(inner_pts, Color("b4b8cb"), 0.9, true)

		# 5. Faint 4-lane markings (3 dashed lines)
		for lane_line in [-18.0, 0.0, 18.0]:
			var r_lane = rc + lane_line
			var lane_pts := PackedVector2Array()
			lane_pts.append(Vector2(cr.x, -r_lane))
			lane_pts.append(Vector2(cl.x, -r_lane))
			for i in range(1, n_arc):
				var a = -PI / 2.0 - (float(i) / float(n_arc)) * PI
				lane_pts.append(cl + Vector2(cos(a), sin(a)) * r_lane)
			lane_pts.append(Vector2(cl.x, r_lane))
			lane_pts.append(Vector2(cr.x, r_lane))
			for i in range(1, n_arc):
				var a = PI / 2.0 - (float(i) / float(n_arc)) * PI
				lane_pts.append(cr + Vector2(cos(a), sin(a)) * r_lane)
			lane_pts.append(Vector2(cr.x, -r_lane))
			_draw_dashed_path(lane_pts, COLOR_LANE_MARKING, 1.5, 12.0, 10.0)

		# 6. Gateway crosswalk at the bottom connecting towards parking apron
		var gw_x = cx
		var bar_w = 4.5
		var bar_h = 16.0
		for b in 5:
			var bx = gw_x - 18.0 + float(b) * 9.0
			draw_rect(Rect2(bx, r_out - 6.0, bar_w, bar_h), Color(1.0, 1.0, 1.0, 0.40))


## -----------------------------------------------------------------------------
## UNIVERSAL SHAPED TRACK RENDERER
## Data-driven presentation for arbitrary closed circuits (Triangle, Square, Hexagon, Diamond)
## Renders 2.5D grey road, open central island, 3D retaining walls, curbs, bevels, and gateway crosswalk.
## -----------------------------------------------------------------------------
func _draw_universal_shaped_track(def: RefCounted) -> void:
	if def == null or def.main_curve == null:
		return

	var M: int = def.cached_baked_points.size()
	if M < 4:
		return

	var out_pts: PackedVector2Array = def.cached_outer_ribbon
	var in_pts: PackedVector2Array = def.cached_inner_ribbon
	var pts: PackedVector2Array = def.cached_baked_points
	var normals: PackedVector2Array = def.cached_normals
	var w: float = def.road_half_width
	var gw: float = def.gateway_half_width
	var plat_y: float = plat_top_local

	# Calculate exact gateway mouth Y position where outer curb meets gateway vertical line
	var y_gw: float = def.gateway_center_y + w
	if def.kind == 1:
		var Rx_out: float = 126.0 + w
		var Ry_out: float = 80.0 + w
		var Yc: float = -26.0
		y_gw = Yc + Ry_out * sqrt(maxf(0.0, 1.0 - (gw * gw) / (Rx_out * Rx_out)))

	# 1. Identify valid outer curb segments (skip gateway mouth & feeder mouths)
	var is_valid_curb: Array[bool] = []
	is_valid_curb.resize(M)
	for i in range(M):
		var p = out_pts[i]
		var skip := false
		if p.y >= (y_gw - 6.0) and absf(p.x) < (gw - 0.5):
			skip = true
		if not skip:
			for f_key in def.feeder_curves.keys():
				var fc: Curve2D = def.feeder_curves[f_key]
				if fc != null:
					var flen = fc.get_baked_length()
					var f_off = fc.get_closest_offset(p)
					if f_off > flen - 110.0:
						var dist_to_fc = p.distance_to(fc.sample_baked(f_off))
						if dist_to_fc < w * 0.90:
							skip = true
							break
		is_valid_curb[i] = not skip

	var start_i := -1
	for i in range(M):
		if not is_valid_curb[i]:
			start_i = i
			break

	var outer_chains: Array[PackedVector2Array] = []
	var curr_chain := PackedVector2Array()
	for step in range(M):
		var idx = (start_i + 1 + step) % M
		if is_valid_curb[idx]:
			curr_chain.append(out_pts[idx])
		else:
			if curr_chain.size() >= 2:
				outer_chains.append(curr_chain)
			curr_chain = PackedVector2Array()
	if curr_chain.size() >= 2:
		outer_chains.append(curr_chain)

	# Cleanly clamp the gateway entrance points by geometric proximity so no sharp wedges exist
	for c in outer_chains:
		if c.is_empty(): continue
		if c[0].distance_to(Vector2(-gw, y_gw)) < 28.0:
			c.insert(0, Vector2(-gw, y_gw))
		if c[-1].distance_to(Vector2(-gw, y_gw)) < 28.0:
			c.append(Vector2(-gw, y_gw))
		if c[0].distance_to(Vector2(gw, y_gw)) < 28.0:
			c.insert(0, Vector2(gw, y_gw))
		if c[-1].distance_to(Vector2(gw, y_gw)) < 28.0:
			c.append(Vector2(gw, y_gw))

	# Compute and seamlessly merge feeder curbs into outer_chains
	var unmerged_feeder_curbs: Array[PackedVector2Array] = []
	for f_key in def.feeder_curves.keys():
		var fc: Curve2D = def.feeder_curves[f_key]
		if fc != null:
			var fb = fc.get_baked_points()
			if fb.size() >= 2:
				var f_curb_l := PackedVector2Array()
				var f_curb_r := PackedVector2Array()
				var stop_l := false
				var stop_r := false
				for j in range(fb.size()):
					var pt = fb[j]
					var t = (fb[j + 1] - pt).normalized() if j < fb.size() - 1 else (pt - fb[j - 1]).normalized()
					var n = Vector2(-t.y, t.x)
					var p_l = pt - n * w
					var p_r = pt + n * w
					var d_l = p_l.distance_to(def.main_curve.get_closest_point(p_l))
					var d_r = p_r.distance_to(def.main_curve.get_closest_point(p_r))
					if not stop_l:
						if d_l < w - 0.5 and f_curb_l.size() > 5:
							stop_l = true
						else:
							f_curb_l.append(p_l)
					if not stop_r:
						if d_r < w - 0.5 and f_curb_r.size() > 5:
							stop_r = true
						else:
							f_curb_r.append(p_r)
					if stop_l and stop_r:
						break

				# Snap & merge f_curb_l with nearest outer_chains endpoint
				if f_curb_l.size() >= 2:
					var p_end = f_curb_l[-1]
					var best_dist = 999.0
					var best_c_idx = -1
					var is_start = false
					for c_i in range(outer_chains.size()):
						var d_s = p_end.distance_to(outer_chains[c_i][0])
						if d_s < best_dist:
							best_dist = d_s
							best_c_idx = c_i
							is_start = true
						var d_e = p_end.distance_to(outer_chains[c_i][-1])
						if d_e < best_dist:
							best_dist = d_e
							best_c_idx = c_i
							is_start = false
					if best_dist < 30.0 and best_c_idx >= 0:
						if is_start:
							f_curb_l[-1] = outer_chains[best_c_idx][0]
							var merged = f_curb_l.duplicate()
							merged.append_array(outer_chains[best_c_idx])
							outer_chains[best_c_idx] = merged
						else:
							f_curb_l[-1] = outer_chains[best_c_idx][-1]
							for k in range(f_curb_l.size() - 2, -1, -1):
								outer_chains[best_c_idx].append(f_curb_l[k])
					else:
						unmerged_feeder_curbs.append(f_curb_l)

				# Snap & merge f_curb_r with nearest outer_chains endpoint
				if f_curb_r.size() >= 2:
					var p_end = f_curb_r[-1]
					var best_dist = 999.0
					var best_c_idx = -1
					var is_start = false
					for c_i in range(outer_chains.size()):
						var d_s = p_end.distance_to(outer_chains[c_i][0])
						if d_s < best_dist:
							best_dist = d_s
							best_c_idx = c_i
							is_start = true
						var d_e = p_end.distance_to(outer_chains[c_i][-1])
						if d_e < best_dist:
							best_dist = d_e
							best_c_idx = c_i
							is_start = false
					if best_dist < 30.0 and best_c_idx >= 0:
						if is_start:
							f_curb_r[-1] = outer_chains[best_c_idx][0]
							var merged = f_curb_r.duplicate()
							merged.append_array(outer_chains[best_c_idx])
							outer_chains[best_c_idx] = merged
						else:
							f_curb_r[-1] = outer_chains[best_c_idx][-1]
							for k in range(f_curb_r.size() - 2, -1, -1):
								outer_chains[best_c_idx].append(f_curb_r[k])
					else:
						unmerged_feeder_curbs.append(f_curb_r)

	# 2. Soft Drop Shadows onto Lawn (strictly following outer chains & feeder curves, NEVER across gateway)
	var s_deep := Vector2(0.0, 14.0)
	var s_near := Vector2(0.0, 7.0)
	for c in outer_chains:
		var s1 := PackedVector2Array()
		var s2 := PackedVector2Array()
		for p in c:
			s1.append(p + s_deep)
			s2.append(p + s_near)
		if s1.size() >= 2:
			draw_polyline(s1, Color(0.01, 0.05, 0.01, 0.25), 22.0, true)
			draw_polyline(s2, Color(0.01, 0.04, 0.01, 0.45), 10.0, true)

	for f_key in def.feeder_curves.keys():
		var fc: Curve2D = def.feeder_curves[f_key]
		if fc != null:
			var fb = fc.get_baked_points()
			if fb.size() >= 2:
				var fs1 := PackedVector2Array()
				for fp in fb:
					if fp.distance_to(def.main_curve.get_closest_point(fp)) >= w - 6.0:
						fs1.append(fp + s_deep)
					else:
						break
				if fs1.size() >= 2:
					draw_polyline(fs1, Color(0.01, 0.05, 0.01, 0.25), 22.0, true)

	# 3. 3D Retaining Walls (Tapered southern-facing walls, strictly along outer chains — NEVER across gateway)
	const WALL_H: float = 12.0
	const COLOR_WALL_LEFT := Color("343746")
	const COLOR_WALL_SHADOW := Color(0.01, 0.05, 0.01, 0.45)

	for c in outer_chains:
		_draw_wall_quad_strip_tapered(c, WALL_H, COLOR_WALL_LEFT, true, -10.0, 25.0)
		_draw_wall_base_shadow_tapered(c, WALL_H, COLOR_WALL_SHADOW, 5.0, true, -10.0, 25.0)

	# 4. Road Surface (Triangulated between outer and inner ribbons)
	for i in range(M):
		var next_i = (i + 1) % M
		var p1 = out_pts[i]
		var p2 = out_pts[next_i]
		var p3 = in_pts[next_i]
		var p4 = in_pts[i]
		draw_colored_polygon(PackedVector2Array([p1, p2, p3]), COLOR_ROAD)
		draw_colored_polygon(PackedVector2Array([p1, p3, p4]), COLOR_ROAD)

	# Gateway apron road surface (seamless connector chute from track to platform)
	var gp1 := Vector2(-gw, y_gw - 2.0)
	var gp2 := Vector2(gw, y_gw - 2.0)
	var gp3 := Vector2(gw, plat_y + 1.0)
	var gp4 := Vector2(-gw, plat_y + 1.0)
	draw_colored_polygon(PackedVector2Array([gp1, gp2, gp3, gp4]), COLOR_ROAD)

	# Feeder road surfaces (merge into the main track's OUTER edge, never over it)
	for f_key in def.feeder_curves.keys():
		var fc: Curve2D = def.feeder_curves[f_key]
		if fc != null:
			var fb = fc.get_baked_points()
			if fb.size() >= 2:
				for j in range(fb.size() - 1):
					var pA = fb[j]
					var pB = fb[j + 1]
					# Stop the feeder once its centreline reaches the main track's outer
					# ribbon. Drawing it any further lays a second quad on top of the
					# main road and the two camber ribbons double up, which shows up as a
					# hard seam where the feeder meets the loop.
					if _dist_to_polyline(pB, out_pts) <= 0.5:
						break
					var t = (pB - pA).normalized()
					var n = Vector2(-t.y, t.x)
					var fp1 = pA + n * w
					var fp2 = pB + n * w
					var fp3 = pB - n * w
					var fp4 = pA - n * w
					draw_colored_polygon(PackedVector2Array([fp1, fp2, fp3]), COLOR_ROAD)
					draw_colored_polygon(PackedVector2Array([fp1, fp3, fp4]), COLOR_ROAD)

	# 5. Subtle Road Camber Sheen (skipping gateway opening)
	var sheen_pts := PackedVector2Array()
	for p in pts:
		if p.y > (y_gw - 25.0) and absf(p.x) < gw:
			if sheen_pts.size() >= 2:
				draw_polyline(sheen_pts, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)
				draw_polyline(sheen_pts, Color(1.0, 1.0, 1.0, 0.05), 14.0, true)
			sheen_pts = PackedVector2Array()
		else:
			sheen_pts.append(p)
	if sheen_pts.size() >= 2:
		draw_polyline(sheen_pts, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)
		draw_polyline(sheen_pts, Color(1.0, 1.0, 1.0, 0.05), 14.0, true)

	for f_key in def.feeder_curves.keys():
		var fc: Curve2D = def.feeder_curves[f_key]
		if fc != null:
			var fb = fc.get_baked_points()
			if fb.size() >= 2:
				var fb_sheen := PackedVector2Array()
				for pt in fb:
					# Run the feeder camber all the way into the main centreline so it
					# meets the loop's own camber ribbon. Stopping it early (as this
					# used to, at w - 4) left an unlit band across the junction, which
					# read as a hard partition between the two tracks.
					if pt.distance_to(def.main_curve.get_closest_point(pt)) >= 0.0:
						fb_sheen.append(pt)
					else:
						break
				if fb_sheen.size() >= 2:
					# Exactly the same two-pass camber the main loop gets, so the
					# feeder and the loop share one continuous road surface.
					draw_polyline(fb_sheen, Color(1.0, 1.0, 1.0, 0.08), 28.0, true)
					draw_polyline(fb_sheen, Color(1.0, 1.0, 1.0, 0.05), 14.0, true)

	# 6. Lane Guidelines (3 divider lines for 4 lanes, skipping gateway)
	var sp: float = def.lane_spacing
	for div in [-1.0, 0.0, 1.0]:
		var d_pts := PackedVector2Array()
		for i in range(0, M, 2):
			var lp = pts[i] + normals[i] * (div * sp)
			if lp.y > (y_gw - 20.0) and absf(lp.x) < gw + 4.0:
				if d_pts.size() >= 2:
					_draw_dashed_path(d_pts, COLOR_LANE_MARKING, 1.5, 9.0, 11.0)
				d_pts = PackedVector2Array()
			else:
				d_pts.append(lp)
		if d_pts.size() >= 2:
			_draw_dashed_path(d_pts, COLOR_LANE_MARKING, 1.5, 9.0, 11.0)

	# 7. Inner 3D Curb (Central Opening Exposes Beach/Garden!)
	var in_closed = in_pts.duplicate()
	in_closed.append(in_pts[0])
	for i in range(M):
		var next_i = (i + 1) % M
		var p1 = in_pts[i]
		var p2 = in_pts[next_i]
		var p3 = p2 + Vector2(0, 2.5)
		var p4 = p1 + Vector2(0, 2.5)
		if absf(p1.x - p2.x) > 0.1 and p1.distance_squared_to(p2) > 0.1:
			draw_colored_polygon(PackedVector2Array([p1, p2, p3]), COLOR_CURB_FACE)
			draw_colored_polygon(PackedVector2Array([p1, p3, p4]), COLOR_CURB_FACE)
	draw_polyline(in_closed, COLOR_CURB_BEVEL, 1.25, true)
	draw_polyline(in_closed, COLOR_CURB_HIGHLIGHT, 0.6, true)

	# 8. Outer 3D Curbs (cleanly terminated at gateway and feeder entrance mouths)
	for c in outer_chains:
		draw_polyline(c, COLOR_CURB_FACE, 1.75, true)
		draw_polyline(c, COLOR_CURB_HIGHLIGHT, 0.6, true)

	# Draw any unmerged feeder outer curbs
	for u_curb in unmerged_feeder_curbs:
		if u_curb.size() >= 2:
			draw_polyline(u_curb, COLOR_CURB_FACE, 1.75, true)
			draw_polyline(u_curb, COLOR_CURB_HIGHLIGHT, 0.6, true)

	# Vertical connector chute curbs (single authoritative 3D curbs meeting platform at plat_y)
	var chute_l := PackedVector2Array([Vector2(-gw, y_gw), Vector2(-gw, plat_y + 1.0)])
	var chute_r := PackedVector2Array([Vector2(gw, y_gw), Vector2(gw, plat_y + 1.0)])
	_draw_3d_curb(chute_l)
	_draw_3d_curb(chute_r)

	# 9. Gateway Dashed Line across entrance between bollards
	_draw_gateway_dashed_line(gw, y_gw)

	# 10. Gateway 3D White Bollards at corner intersections
	_draw_gateway_bollard(Vector2(-gw, y_gw))
	_draw_gateway_bollard(Vector2(gw, y_gw))


extends RefCounted
class_name TrackShapeDefinition

## Authoritative Level-Specific Passenger Track Geometry & Shape Definition
## Generates mathematically exact geometric tracks with controlled corner radii,
## straight sides, uniform road widths, 4-lane passenger offsets, and smooth feeder merges.

enum ShapeKind {
	OVAL = 1,
	REFERENCE_L2 = 2,
	ROUNDED_TRIANGLE = 3,
	ROUNDED_SQUARE = 4,
	ROUNDED_HEXAGON = 5,
	ROUNDED_DIAMOND = 6,
	PENTAGON = 7,
	OCTAGON = 8,
	TRAPEZOID = 9,
	VERTICAL_CAPSULE = 10,
	SHIELD = 11,
	SLANTED_PARALLELOGRAM = 12,
	D_SHAPE = 13,
	EGG = 14,
	PEAR = 15,
	KIDNEY = 16,
	PEANUT = 17,
	HEART = 18,
	CLOVER = 19,
	CRESCENT = 20
}

var level_id: int = 1
var shape_name: String = "oval"
var kind: int = ShapeKind.OVAL

# Authoritative Curve2D loop
var main_curve: Curve2D = null

# Feeder chute curves: id -> Curve2D ("main", "left", "right", "center")
var feeder_curves: Dictionary = {}
var feeder_mode: String = "SINGLE_RIGHT"

# Physical road geometry (calibrated for 2x passengers in 4 lanes)
var road_half_width: float = 41.0
var gateway_half_width: float = 56.0
var gateway_center_y: float = 54.0
var plat_top_local: float = 197.0

# Lane spacing across road (4 lanes calibrated cleanly inside curbs)
var lane_spacing: float = 13.6

# Simulation metrics
var total_loop_slots: int = 39
var reference_span: Vector3 = Vector3.ZERO
var gate_prog: float = 0.0
var merge_progs: Dictionary = {} # chute_id -> float (offset on main_curve)
var feeder_stop_positions: Dictionary = {} # chute_id -> float

# Cached baked ribbons for road and curb drawing
var cached_baked_points: PackedVector2Array
var cached_outer_ribbon: PackedVector2Array
var cached_inner_ribbon: PackedVector2Array
var cached_tangents: PackedVector2Array
var cached_normals: PackedVector2Array


## Factory method: constructs the authoritative track shape for the requested level
static func create_for_level(lvl: int) -> RefCounted:
	var def = load("res://scripts/gameplay/track_shape_definition.gd").new()
	def.level_id = lvl
	match lvl:
		1:
			def._setup_level1_ellipse()
		2:
			def._setup_level2_reference()
		3:
			def._setup_level3_triangle()
		4:
			def._setup_level4_square()
		5:
			def._setup_level5_hexagon()
		6:
			def._setup_level6_diamond()
		_:
			def._setup_extended_shape(lvl)
	
	if lvl >= 2:
		def._curve_feeder_junctions()
	# Prefab-number proxy is an explicit reconstruction, not a recovered level assignment.
	var file := FileAccess.open("res://data/rea_level_reference.json", FileAccess.READ)
	if file != null:
		var records = JSON.parse_string(file.get_as_text())
		if records is Array and lvl >= 1 and lvl <= records.size():
			var record: Dictionary = records[lvl - 1]
			def.total_loop_slots = int(record["loop_capacity"])
			def.reference_span = Vector3(float(record.proxy_span[0]), float(record.proxy_span[1]), float(record.proxy_span[2]))
	def._bake_ribbons()
	return def


## Mathematical generator: builds a tangent-continuous Curve2D with exact straight edges
## and circular arc rounded corners of radius `radius` for any regular/arbitrary polygon.
static func build_rounded_polygon_curve(vertices: Array[Vector2], radius: float, num_arc_pts: int = 16) -> Curve2D:
	var c := Curve2D.new()
	c.bake_interval = 1.0
	var N := vertices.size()
	if N < 3:
		return c

	for i in range(N):
		var prev_v := vertices[(i - 1 + N) % N]
		var curr_v := vertices[i]
		var next_v := vertices[(i + 1) % N]

		var v_in := curr_v - prev_v
		var d_in := v_in.normalized()
		var v_out := next_v - curr_v
		var d_out := v_out.normalized()

		var dot := clampf(d_in.dot(d_out), -1.0, 1.0)
		var turn_angle := acos(dot)
		var half_turn := turn_angle / 2.0
		var tan_half := tan(half_turn)
		var T := radius * tan_half

		# Prevent corners from overtaking straight edges
		var max_T := minf(v_in.length(), v_out.length()) * 0.48
		var actual_T := minf(T, max_T)
		var actual_R := actual_T / tan_half if tan_half > 0.0001 else radius

		var p_start := curr_v - d_in * actual_T
		var p_end := curr_v + d_out * actual_T

		# Inward normal for clockwise polygon
		var n_in := Vector2(-d_in.y, d_in.x)
		var center := p_start + n_in * actual_R

		var ang_start := (p_start - center).angle()
		var ang_end := (p_end - center).angle()
		var diff := ang_end - ang_start
		while diff < 0.0: diff += TAU
		while diff > TAU: diff -= TAU

		# Add tangent start point (start of circular arc)
		c.add_point(p_start)
		for k in range(1, num_arc_pts):
			var a: float = ang_start + diff * (float(k) / float(num_arc_pts))
			c.add_point(center + Vector2(cos(a), sin(a)) * actual_R)
		# Add tangent end point (end of circular arc)
		c.add_point(p_end)

	# Close loop seamlessly at the first point
	if c.get_point_count() > 0:
		c.add_point(c.get_point_position(0))

	return c


# ------------------------------------------------------------------------------
# LEVEL 1 — HORIZONTAL ELLIPSE / OVAL TRACK (Top-Right Outer Feeder)
# ------------------------------------------------------------------------------
func _setup_level1_ellipse() -> void:
	shape_name = "oval"
	kind = ShapeKind.OVAL
	feeder_mode = "SINGLE_RIGHT"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 54.0
	plat_top_local = 114.0 # Shortened bottom connector
	total_loop_slots = 34

	var Rx := 126.0
	var Ry := 80.0
	var Yc := 54.0 - Ry # = -26.0 px
	const NUM_PTS := 32
	var d_theta: float = TAU / float(NUM_PTS)
	var factor: float = (4.0 / 3.0) * tan(d_theta / 4.0)

	main_curve = Curve2D.new()
	main_curve.bake_interval = 1.0

	# Construct clockwise ellipse starting at bottom gateway (theta = PI/2)
	for i in range(NUM_PTS):
		var theta: float = (PI / 2.0) + float(i) * d_theta
		var pt := Vector2(Rx * cos(theta), Yc + Ry * sin(theta))
		var out_h := Vector2(-Rx * sin(theta) * factor, Ry * cos(theta) * factor)
		var in_h := -out_h
		main_curve.add_point(pt, in_h, out_h)

	# Close ellipse seamlessly at first point
	var p0 := main_curve.get_point_position(0)
	var out0 := Vector2(-Rx * sin(PI / 2.0) * factor, Ry * cos(PI / 2.0) * factor)
	main_curve.add_point(p0, -out0, Vector2.ZERO)

	# Feeder curve: approaches from top-right (~38 deg clockwise from top)
	# and merges smoothly into ellipse outer rim tangent to clockwise flow
	var merge_ang_deg := -38.0
	var merge_rad := deg_to_rad(merge_ang_deg)
	var merge_pt := Vector2(Rx * cos(merge_rad), Yc + Ry * sin(merge_rad))
	var merge_t := Vector2(-Rx * sin(merge_rad), Ry * cos(merge_rad)).normalized()

	var f_curve := Curve2D.new()
	f_curve.bake_interval = 1.0
	var p_start := Vector2(950.0, -650.0)
	var h_out := Vector2(-280.0, 185.0)
	var h_in := -merge_t * 50.0
	f_curve.add_point(p_start, Vector2.ZERO, h_out)
	f_curve.add_point(merge_pt, h_in, Vector2.ZERO)

	feeder_curves["main"] = f_curve
	merge_progs["main"] = main_curve.get_closest_offset(merge_pt)
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, 54.0))
	# Stop position calibrated so the waiting queue is held completely outside the road curb (zero overlap)
	feeder_stop_positions["main"] = f_curve.get_baked_length() - 34.0


# ------------------------------------------------------------------------------
# LEVEL 2 — REFERENCE DUAL-FEEDER LOOP (Streamlined Compact Geometry)
# ------------------------------------------------------------------------------
func _setup_level2_reference() -> void:
	shape_name = "reference_dual_feeder"
	kind = ShapeKind.REFERENCE_L2
	feeder_mode = "DUAL_CURVED_TOP"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 56.0
	total_loop_slots = 38

	var sx := 52.0
	var rc := 56.0
	var h := rc * 0.55228475

	main_curve = Curve2D.new()
	main_curve.bake_interval = 1.0
	main_curve.add_point(Vector2(sx + rc, 0), Vector2(0, -h), Vector2(0, h))
	main_curve.add_point(Vector2(sx, rc), Vector2(h, 0), Vector2.ZERO)
	main_curve.add_point(Vector2(-sx, rc), Vector2.ZERO, Vector2(-h, 0))
	main_curve.add_point(Vector2(-(sx + rc), 0), Vector2(0, h), Vector2(0, -h))
	main_curve.add_point(Vector2(-sx, -rc), Vector2(-h, 0), Vector2.ZERO)
	main_curve.add_point(Vector2(sx, -rc), Vector2.ZERO, Vector2(h, 0))
	main_curve.add_point(Vector2(sx + rc, 0), Vector2(0, -h), Vector2(0, h))

	var ang_m_l: float = deg_to_rad(-140.0)
	var pt_l := Vector2(-sx, 0.0) + Vector2(cos(ang_m_l), sin(ang_m_l)) * rc
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-950.0, -340.0), Vector2.ZERO, Vector2(260.0, 95.0))
	curve_l.add_point(pt_l, Vector2(-34.0, 18.0), Vector2.ZERO)

	var ang_m_r: float = deg_to_rad(-48.0)
	var pt_r := Vector2(sx, 0.0) + Vector2(cos(ang_m_r), sin(ang_m_r)) * rc
	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(950.0, -340.0), Vector2.ZERO, Vector2(-260.0, 95.0))
	curve_r.add_point(pt_r, Vector2(34.0, -18.0), Vector2.ZERO)

	feeder_curves["left"] = curve_l
	feeder_curves["right"] = curve_r
	feeder_curves["main"] = curve_r
	merge_progs["left"] = main_curve.get_closest_offset(pt_l)
	merge_progs["right"] = main_curve.get_closest_offset(pt_r)
	merge_progs["main"] = merge_progs["right"]
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, rc))
	feeder_stop_positions["left"] = curve_l.get_baked_length() - 31.0
	feeder_stop_positions["right"] = curve_r.get_baked_length() - 31.0


# ------------------------------------------------------------------------------
# LEVEL 3 — PERFECT ROUNDED TRIANGLE
# Exactly 3 clearly defined sides, 3 matching circular corners, symmetrical silhouette
# ------------------------------------------------------------------------------
func _setup_level3_triangle() -> void:
	shape_name = "rounded_triangle"
	kind = ShapeKind.ROUNDED_TRIANGLE
	feeder_mode = "SINGLE_LEFT"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 48.0
	total_loop_slots = 29

	# Symmetrical triangle: Base at y = 48.0, Apex at (0, -162.0)
	var tri_verts: Array[Vector2] = [
		Vector2(0.0, -162.0),    # Top apex
		Vector2(140.0, 48.0),    # Bottom-right
		Vector2(-140.0, 48.0)    # Bottom-left
	]
	main_curve = build_rounded_polygon_curve(tri_verts, 58.0, 16)

	# Feeder Chute: curves smoothly from side-left offscreen below TopBar into the left diagonal side
	var pt_merge := main_curve.sample_baked(main_curve.get_closest_offset(Vector2(-64.0, -62.0)))
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-950.0, -350.0), Vector2.ZERO, Vector2(260.0, 95.0))
	curve_l.add_point(pt_merge, Vector2(-36.0, 22.0), Vector2.ZERO)

	feeder_curves["left"] = curve_l
	feeder_curves["main"] = curve_l
	merge_progs["left"] = main_curve.get_closest_offset(pt_merge)
	merge_progs["main"] = merge_progs["left"]
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, 48.0))
	feeder_stop_positions["left"] = curve_l.get_baked_length() - 31.0
	feeder_stop_positions["main"] = feeder_stop_positions["left"]


# ------------------------------------------------------------------------------
# LEVEL 4 — PERFECT ROUNDED SQUARE
# Exactly 4 equal sides, 4 matching corners, compact proportions
# ------------------------------------------------------------------------------
func _setup_level4_square() -> void:
	shape_name = "rounded_square"
	kind = ShapeKind.ROUNDED_SQUARE
	feeder_mode = "DUAL_HORIZONTAL"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 48.0
	total_loop_slots = 31

	var half_s := 90.0 # 180.0 x 180.0 square
	var y_bot := 48.0
	var y_top := y_bot - 180.0 # -132.0

	var sq_verts: Array[Vector2] = [
		Vector2(-half_s, y_top), # Top-left
		Vector2(half_s, y_top),  # Top-right
		Vector2(half_s, y_bot),  # Bottom-right
		Vector2(-half_s, y_bot)  # Bottom-left
	]
	main_curve = build_rounded_polygon_curve(sq_verts, 52.0, 16)

	# Dual Horizontal Feeder Chutes
	var pt_l := Vector2(-half_s, -42.0)
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-950.0, -42.0), Vector2.ZERO, Vector2.ZERO)
	curve_l.add_point(pt_l, Vector2.ZERO, Vector2.ZERO)

	var pt_r := Vector2(half_s, -42.0)
	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(950.0, -42.0), Vector2.ZERO, Vector2.ZERO)
	curve_r.add_point(pt_r, Vector2.ZERO, Vector2.ZERO)

	feeder_curves["left"] = curve_l
	feeder_curves["right"] = curve_r
	feeder_curves["main"] = curve_r
	merge_progs["left"] = main_curve.get_closest_offset(pt_l)
	merge_progs["right"] = main_curve.get_closest_offset(pt_r)
	merge_progs["main"] = merge_progs["right"]
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, 48.0))
	feeder_stop_positions["left"] = curve_l.get_baked_length() - 31.0
	feeder_stop_positions["right"] = curve_r.get_baked_length() - 31.0


# ------------------------------------------------------------------------------
# LEVEL 5 — PERFECT ROUNDED HEXAGON
# Regular hexagon with 6 equal sides, 6 identical rounded corners
# ------------------------------------------------------------------------------
func _setup_level5_hexagon() -> void:
	shape_name = "rounded_hexagon"
	kind = ShapeKind.ROUNDED_HEXAGON
	feeder_mode = "DUAL_CURVED_TOP"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 48.0
	total_loop_slots = 29

	var L_hex := 100.0
	var H_hex := L_hex * sqrt(3.0) # ~173.2
	var Y_c := 48.0 - H_hex / 2.0  # -38.6
	var Y_top := 48.0 - H_hex      # -125.2

	var hex_verts: Array[Vector2] = [
		Vector2(-L_hex * 0.5, Y_top), # Top-left
		Vector2(L_hex * 0.5, Y_top),  # Top-right
		Vector2(L_hex, Y_c),          # Right apex
		Vector2(L_hex * 0.5, 48.0),   # Bottom-right
		Vector2(-L_hex * 0.5, 48.0),  # Bottom-left
		Vector2(-L_hex, Y_c)          # Left apex
	]
	main_curve = build_rounded_polygon_curve(hex_verts, 54.0, 16)

	var pt_l := main_curve.sample_baked(main_curve.get_closest_offset(Vector2(-75.0, -82.0)))
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-950.0, -320.0), Vector2.ZERO, Vector2(270.0, 90.0))
	curve_l.add_point(pt_l, Vector2(-34.0, 14.0), Vector2.ZERO)

	var pt_r := main_curve.sample_baked(main_curve.get_closest_offset(Vector2(75.0, -82.0)))
	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(950.0, -320.0), Vector2.ZERO, Vector2(-270.0, 90.0))
	curve_r.add_point(pt_r, Vector2(34.0, -14.0), Vector2.ZERO)

	feeder_curves["left"] = curve_l
	feeder_curves["right"] = curve_r
	feeder_curves["main"] = curve_r
	merge_progs["left"] = main_curve.get_closest_offset(pt_l)
	merge_progs["right"] = main_curve.get_closest_offset(pt_r)
	merge_progs["main"] = merge_progs["right"]
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, 48.0))
	feeder_stop_positions["left"] = curve_l.get_baked_length() - 31.0
	feeder_stop_positions["right"] = curve_r.get_baked_length() - 31.0


# ------------------------------------------------------------------------------
# LEVEL 6+ — ROUNDED DIAMOND
# ------------------------------------------------------------------------------
func _setup_level6_diamond() -> void:
	shape_name = "rounded_diamond"
	kind = ShapeKind.ROUNDED_DIAMOND
	feeder_mode = "DUAL_CURVED_TOP"
	road_half_width = 41.0
	gateway_half_width = 56.0
	gateway_center_y = 48.0
	total_loop_slots = 30

	var dia_verts: Array[Vector2] = [
		Vector2(0.0, -126.0),
		Vector2(130.0, -39.0),
		Vector2(0.0, 48.0),
		Vector2(-130.0, -39.0)
	]
	main_curve = build_rounded_polygon_curve(dia_verts, 54.0, 16)
	gate_prog = main_curve.get_closest_offset(Vector2(0.0, 48.0))

	# Dual Symmetrical Curved Feeder Chutes clearing TopBar HUD
	var pt_l := main_curve.sample_baked(main_curve.get_closest_offset(Vector2(-65.0, -82.0)))
	var curve_l := Curve2D.new()
	curve_l.bake_interval = 1.0
	curve_l.add_point(Vector2(-950.0, -330.0), Vector2.ZERO, Vector2(265.0, 90.0))
	curve_l.add_point(pt_l, Vector2(-34.0, 18.0), Vector2.ZERO)

	var pt_r := main_curve.sample_baked(main_curve.get_closest_offset(Vector2(65.0, -82.0)))
	var curve_r := Curve2D.new()
	curve_r.bake_interval = 1.0
	curve_r.add_point(Vector2(950.0, -330.0), Vector2.ZERO, Vector2(-265.0, 90.0))
	curve_r.add_point(pt_r, Vector2(34.0, -18.0), Vector2.ZERO)

	feeder_curves["left"] = curve_l
	feeder_curves["right"] = curve_r
	feeder_curves["main"] = curve_r
	merge_progs["left"] = main_curve.get_closest_offset(pt_l)
	merge_progs["right"] = main_curve.get_closest_offset(pt_r)
	merge_progs["main"] = merge_progs["right"]
	feeder_stop_positions["left"] = curve_l.get_baked_length() - 31.0
	feeder_stop_positions["right"] = curve_r.get_baked_length() - 31.0


# ------------------------------------------------------------------------------
# LEVELS 7–20 — UNIQUE SMOOTH SILHOUETTES
# ------------------------------------------------------------------------------
## Closed uniform cubic B-spline expressed exactly as cubic Bezier segments.
## Unlike corner-by-corner filleting, this supports concave silhouettes and
## gives a continuous tangent and curvature through the entire walking loop.
static func _smooth_profile(controls: Array[Vector2]) -> Curve2D:
	var c := Curve2D.new()
	c.bake_interval = 0.5
	for i in controls.size() + 1:
		var k := i % controls.size()
		var prev := controls[posmod(k - 1, controls.size())]
		var pt := controls[k]
		var next := controls[(k + 1) % controls.size()]
		var tangent := (next - prev) / 6.0
		c.add_point((prev + pt * 4.0 + next) / 6.0, -tangent, tangent)
	return c


## Campaign-wide maximum of two feeder roads. Preserve single-feeder layouts.
static func feeder_count_for_level(lvl: int) -> int:
	if lvl > 20:
		lvl = 7 + posmod(lvl - 7, 14)
	if lvl in [1, 3, 7, 11, 15, 19]:
		return 1
	return 2


func _setup_extended_shape(lvl: int) -> void:
	kind = lvl if lvl <= 20 else 7 + posmod(lvl - 7, 14)
	feeder_mode = "DUAL_CURVED_TOP"
	total_loop_slots = 29 if lvl % 2 == 1 else 30
	var controls: Array[Vector2] = []
	match kind:
		7:
			shape_name = "rounded_pentagon"
			controls.assign([Vector2(0,-3.4),Vector2(3.6,-0.8),Vector2(3.6,2.4),Vector2(-3.6,2.4),Vector2(-3.6,-0.8)])
		8:
			shape_name = "rounded_octagon"
			controls.assign([Vector2(-2.6,-2.6),Vector2(2.6,-2.6),Vector2(4,-1.2),Vector2(4,1.2),Vector2(2.6,2.6),Vector2(-2.6,2.6),Vector2(-4,1.2),Vector2(-4,-1.2)])
		9:
			shape_name = "rounded_trapezoid"
			controls.assign([Vector2(-2.2,-2.7),Vector2(2.2,-2.7),Vector2(4,2.7),Vector2(-4,2.7)])
		10:
			shape_name = "vertical_capsule"
			controls.assign([Vector2(-2.55,-2.2),Vector2(0,-3.4),Vector2(2.55,-2.2),Vector2(2.55,0),Vector2(2.55,2.2),Vector2(0,3.4),Vector2(-2.55,2.2),Vector2(-2.55,0)])
		11:
			shape_name = "shield"
			controls.assign([Vector2(-3.6,-2.5),Vector2(0,-2.8),Vector2(3.6,-2.5),Vector2(3.5,0.2),Vector2(1.5,1.8),Vector2(0,2.5),Vector2(-1.5,1.8),Vector2(-3.5,0.2)])
		12:
			shape_name = "slanted_parallelogram"
			controls.assign([Vector2(-1.8,-2.6),Vector2(4,-2.6),Vector2(1.8,2.6),Vector2(-4,2.6)])
		13:
			shape_name = "d_shape"
			controls.assign([Vector2(-3,-2.4),Vector2(-1,-2.7),Vector2(2,-2.3),Vector2(4,-0.4),Vector2(3.6,1.4),Vector2(1.6,2.4),Vector2(-3,2.4),Vector2(-3.2,0.2)])
		14:
			shape_name = "egg"
			controls.assign([Vector2(0,-3.3),Vector2(2,-2.3),Vector2(3.1,-0.4),Vector2(2.9,1.8),Vector2(1.4,2.5),Vector2(-1.4,2.5),Vector2(-2.9,1.8),Vector2(-3.1,-0.4),Vector2(-2,-2.3)])
		15:
			shape_name = "pear"
			controls.assign([Vector2(0,-3.2),Vector2(1.3,-2.9),Vector2(2,-1.4),Vector2(3.7,0.2),Vector2(3.5,1.9),Vector2(1.7,2.5),Vector2(-1.7,2.5),Vector2(-3.5,1.9),Vector2(-3.7,0.2),Vector2(-2,-1.4),Vector2(-1.3,-2.9)])
		16:
			shape_name = "kidney"
			controls.assign([Vector2(-3.8,-1.5),Vector2(-2.8,-2.8),Vector2(-1.2,-2.6),Vector2(0,-1.9),Vector2(1.2,-2.6),Vector2(2.8,-2.8),Vector2(3.8,-1.5),Vector2(3.9,0.5),Vector2(2.5,2.3),Vector2(0,2.5),Vector2(-2.5,2.3),Vector2(-3.9,0.5)])
		17:
			shape_name = "peanut"
			controls.assign([Vector2(-3.9,-1.5),Vector2(-2.4,-2.7),Vector2(0,-1.5),Vector2(2.4,-2.7),Vector2(3.9,-1.5),Vector2(3.9,1.3),Vector2(2.4,2.5),Vector2(0,2.25),Vector2(-2.4,2.5),Vector2(-3.9,1.3)])
		18:
			shape_name = "heart"
			controls.assign([Vector2(0,-1.7),Vector2(1.7,-3),Vector2(3.7,-2.6),Vector2(4,-0.6),Vector2(2.6,1.1),Vector2(0,2.6),Vector2(-2.6,1.1),Vector2(-4,-0.6),Vector2(-3.7,-2.6),Vector2(-1.7,-3)])
		19:
			shape_name = "four_lobed_clover"
			controls.assign([Vector2(-4,-1.3),Vector2(-2.8,-2.7),Vector2(0,-1.9),Vector2(2.8,-2.7),Vector2(4,-1.3),Vector2(3.3,0),Vector2(4,1.3),Vector2(2.8,2.7),Vector2(0,2.2),Vector2(-2.8,2.7),Vector2(-4,1.3),Vector2(-3.3,0)])
		20:
			shape_name = "crescent"
			controls.assign([Vector2(-4,-2.3),Vector2(-2.4,-2.7),Vector2(-1,-1),Vector2(1,-1),Vector2(2.4,-2.7),Vector2(4,-2.3),Vector2(4.2,-0.2),Vector2(3.2,1.8),Vector2(0,2.5),Vector2(-3.2,1.8),Vector2(-4.2,-0.2)])

	# Fit the same existing stage envelope, preserving its physical road
	# width, parking apron and bottom gateway rather than resizing the board.
	for i in controls.size():
		controls[i] *= 40.0
	var polygon := kind in [7,8,9,12]
	main_curve = build_rounded_polygon_curve(controls,48.0,24) if polygon else _smooth_profile(controls)
	var bounds := Rect2(main_curve.get_point_position(0), Vector2.ZERO)
	for p in main_curve.get_baked_points():
		bounds = bounds.expand(p)
	var factor := minf(309.6 / bounds.size.x, 187.2 / bounds.size.y)
	var center_x := bounds.get_center().x
	var bottom_y := bounds.end.y
	for i in controls.size():
		controls[i] = (controls[i] - Vector2(center_x, bottom_y)) * factor + Vector2(0, 48)
	main_curve = build_rounded_polygon_curve(controls,48.0*factor,24) if polygon else _smooth_profile(controls)
	road_half_width = 35.28
	gateway_half_width = 56.0
	gateway_center_y = 48.0
	gate_prog = main_curve.get_closest_offset(Vector2(0,48))
	# Merge on the upper-left and upper-right shoulders, approaching from
	# outside the island. The exact sampled curve drives both road and walkers.
	var len := main_curve.get_baked_length()
	for side in [-1, 1]:
		var key := "left" if side == -1 else "right"
		var target := Vector2(float(side) * bounds.size.x * factor * 0.40, 48.0 - bounds.size.y * factor * 0.75)
		var offset := main_curve.get_closest_offset(target)
		var endpoint := main_curve.sample_baked(offset)
		var tangent := (main_curve.sample_baked(fposmod(offset+2.0,len))-main_curve.sample_baked(fposmod(offset-2.0,len))).normalized()
		var outer := Vector2(tangent.y,-tangent.x)
		# The final cubic approaches the perimeter from the exterior with
		# a broad elbow; it never shortcuts across the interior island.
		var start := Vector2(side * 950.0,-340.0)
		var approach := endpoint + outer * 100.0
		var curve := Curve2D.new()
		curve.bake_interval = 1.0
		curve.add_point(start,Vector2.ZERO,Vector2(-side*280.0,75.0))
		curve.add_point(approach, (start-approach).normalized()*45.0, -outer*38.0)
		curve.add_point(endpoint, outer*34.0, Vector2.ZERO)
		feeder_curves[key] = curve
		merge_progs[key] = offset
		feeder_stop_positions[key] = curve.get_baked_length()-31.0
	var count := feeder_count_for_level(lvl)
	if count == 1:
		feeder_mode = "SINGLE_LEFT"
		feeder_curves.erase("right")
		merge_progs.erase("right")
		feeder_stop_positions.erase("right")
		feeder_curves["main"] = feeder_curves["left"]
		merge_progs["main"] = merge_progs["left"]
		feeder_stop_positions["main"] = feeder_stop_positions["left"]
	else:
		feeder_curves["main"] = feeder_curves["right"]
		merge_progs["main"] = merge_progs["right"]
		feeder_stop_positions["main"] = feeder_stop_positions["right"]

## Keep the authored loop, but provide distinct exterior approaches and
## a smooth tangent at the merge. Triple feeders use separate shoulders
## rather than three paths squeezing into the same upper corner.
func _curve_feeder_junctions() -> void:
	var length := main_curve.get_baked_length()
	var keys: Array[String] = []
	for key in ["left","right","center"]:
		if feeder_curves.has(key):
			keys.append(key)
	var triple := keys.size()==3
	for key in keys:
		var merge:=float(merge_progs[key])
		if triple:
			var best:=-INF
			for i in range(ceili(length)):
				var point:=main_curve.sample_baked(float(i))
				var score:= -point.x if key=="left" else (point.x if key=="right" else -point.y)
				if score>best:
					best=score
					merge=float(i)
		var end:=main_curve.sample_baked(merge)
		var tangent:Vector2=(main_curve.sample_baked(fposmod(merge+2.0,length))-main_curve.sample_baked(fposmod(merge-2.0,length))).normalized()
		var outward:=Vector2(tangent.y,-tangent.x)
		# Broad, tangent-continuous approach, including the visible entry.
		# Build the shoulder backwards along the incoming tangent so the
		# bend cannot bunch four rows into a tight S-shaped elbow.
		var approach:=end+outward*104.0-tangent*46.0
		var approach_dir:Vector2=(-outward*0.85+tangent*0.53).normalized()
		var outer:Vector2=Vector2.LEFT if key=="left" else (Vector2.RIGHT if key=="right" else Vector2.UP)
		var shoulder:=approach-approach_dir*74.0+outer*42.0
		var bow:=Vector2.UP if key!="center" else Vector2(-1 if approach.x<0 else 1,0)
		var entry:=shoulder+outer*240.0+bow*40.0
		var shoulder_dir:Vector2=(-outer+approach_dir).normalized()
		var entry_dir:Vector2=(-outer*0.96-bow*0.28).normalized()
		var curve:=Curve2D.new()
		curve.bake_interval=0.5
		curve.add_point(entry,Vector2.ZERO,entry_dir*88.0)
		curve.add_point(shoulder,-shoulder_dir*70.0,shoulder_dir*38.0)
		curve.add_point(approach,-approach_dir*38.0,approach_dir*43.0)
		curve.add_point(end,-tangent*34.0,Vector2.ZERO)
		feeder_curves[key]=curve
		merge_progs[key]=merge
		feeder_stop_positions[key]=curve.get_baked_length()-42.0
	# Preserve the legacy main alias and actual single-feeder mode.
	var primary:="left" if feeder_mode=="SINGLE_LEFT" else "right"
	if feeder_curves.has(primary):
		feeder_curves["main"]=feeder_curves[primary]
		merge_progs["main"]=merge_progs[primary]
		feeder_stop_positions["main"]=feeder_stop_positions[primary]


# ------------------------------------------------------------------------------
# Authoritative Ribbon & Lane Geometry Caching
# ------------------------------------------------------------------------------
func _bake_ribbons() -> void:
	if main_curve == null:
		return

	var curve_len := main_curve.get_baked_length()
	# Uniform sampling at ~4px increments
	var num_samples := maxi(64, int(round(curve_len / 4.0)))
	var step := curve_len / float(num_samples)

	cached_baked_points.clear()
	cached_outer_ribbon.clear()
	cached_inner_ribbon.clear()
	cached_tangents.clear()
	cached_normals.clear()

	for i in range(num_samples):
		var s := float(i) * step
		var pt := main_curve.sample_baked(s)
		var s_next := fposmod(s + 2.0, curve_len)
		var s_prev := fposmod(s - 2.0, curve_len)
		var pt_next := main_curve.sample_baked(s_next)
		var pt_prev := main_curve.sample_baked(s_prev)
		var t := (pt_next - pt_prev).normalized()
		# Inward normal for clockwise traversal: (-t.y, t.x)
		var n_in := Vector2(-t.y, t.x)

		cached_baked_points.append(pt)
		cached_tangents.append(t)
		cached_normals.append(n_in)
		# Outer ribbon is outward (away from center: - n_in)
		cached_outer_ribbon.append(pt - n_in * road_half_width)
		# Inner ribbon is inward (toward center: + n_in)
		cached_inner_ribbon.append(pt + n_in * road_half_width)


## Returns the calculated lane position at a specific curve distance offset
func get_lane_point(offset: float, lane: int) -> Vector2:
	if main_curve == null:
		return Vector2.ZERO
	var curve_len := main_curve.get_baked_length()
	var s := fposmod(offset, curve_len)
	var pt := main_curve.sample_baked(s)
	var s_next := fposmod(s + 1.0, curve_len)
	var s_prev := fposmod(s - 1.0, curve_len)
	var t := (main_curve.sample_baked(s_next) - main_curve.sample_baked(s_prev)).normalized()
	var n_in := Vector2(-t.y, t.x)
	var lane_off := float(lane) * lane_spacing
	return pt + n_in * lane_off

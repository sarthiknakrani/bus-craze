extends Node2D
class_name PlatformView

var p_top: float = -500.0
var p_bottom: float = 2000.0
var p_width: float = 2000.0
var p_partition_y: float = 0.0
var p_separator_y: float = -9999.0
var p_deck_w: float = 580.0
var p_visible_w: float = 0.0

var p_track_bottom_y: float = -9999.0
var p_parking_y: float = -9999.0
var p_parking_h: float = 96.0
var p_straight_x: float = 105.0
var gateway_hw: float = 46.0 # matches track_renderer gateway (46.0)

# Authoritative source-of-truth track grey matching passenger track & connector
const COLOR_TRACK_GREY := Color("77788A")
const COLOR_ROAD := Color("77788A")
const COLOR_CURB_FACE := Color("626576") # Vertical 3D curb wall face
const COLOR_CURB_HIGHLIGHT := Color("D4DAE8")
const COLOR_CURB_BEVEL := Color("AFB5C6")
const COLOR_CURB_BEVEL_OUTER := Color("949AAE")
const COLOR_SHADOW := Color(0.06, 0.08, 0.14, 0.20)
const COLOR_PLAYFIELD := Color("D2D8EC")

func setup_full(
	top_y: float,
	bottom_y: float,
	w: float,
	partition_y: float,
	separator_y: float = -9999.0,
	deck_w: float = 580.0,
	visible_w: float = 0.0,
	track_bottom_y: float = -9999.0,
	parking_y: float = -9999.0,
	parking_h: float = 94.0
) -> void:
	p_top = top_y
	p_bottom = bottom_y
	p_width = w
	p_partition_y = partition_y
	p_separator_y = separator_y
	p_deck_w = deck_w
	p_visible_w = visible_w if visible_w > 0.0 else (w - 200.0 if w > 200.0 else w)
	p_track_bottom_y = track_bottom_y
	p_parking_y = parking_y
	p_parking_h = parking_h
	queue_redraw()

func setup_station(
	track_bottom_y: float,
	parking_y: float,
	parking_h: float,
	separator_y: float,
	viewport_w: float,
	bottom_y: float,
	partition_y: float = 0.0,
	straight_x: float = 155.0
) -> void:
	p_track_bottom_y = track_bottom_y
	p_parking_y = parking_y
	p_parking_h = parking_h
	p_separator_y = separator_y
	p_partition_y = partition_y
	p_visible_w = viewport_w
	p_width = viewport_w + 200.0
	p_bottom = bottom_y
	p_top = track_bottom_y
	p_straight_x = straight_x
	queue_redraw()

func get_original_band_height() -> float:
	if p_separator_y > -9000.0:
		return maxf(0.0, p_separator_y - p_partition_y)
	return 0.0

func get_band_bottom_y() -> float:
	if p_separator_y > -9000.0:
		return maxf(p_separator_y, p_partition_y)
	return p_partition_y

func get_current_band_height() -> float:
	return get_band_bottom_y() - p_partition_y

func _draw() -> void:
	var color_track_grey := COLOR_ROAD
	var color_playfield := COLOR_PLAYFIELD
	var curb_highlight := COLOR_CURB_HIGHLIGHT
	var curb_bevel := COLOR_CURB_BEVEL
	var curb_bevel_outer := COLOR_CURB_BEVEL_OUTER
	var color_shadow := COLOR_SHADOW

	var plat_btm: float = get_band_bottom_y()
	var hw: float = (p_visible_w / 2.0) if p_visible_w > 0.0 else (p_width / 2.0)
	var fill_hw: float = hw + 10.0 # slight extra margin to guarantee full edge coverage

	# 1. Lower bus-playfield polygon in Swatch 1 light lavender (#D2D5E4) below divider
	if p_bottom > plat_btm:
		var playfield_poly := PackedVector2Array([
			Vector2(-fill_hw, plat_btm),
			Vector2(fill_hw, plat_btm),
			Vector2(fill_hw, p_bottom),
			Vector2(-fill_hw, p_bottom)
		])
		draw_colored_polygon(playfield_poly, color_playfield)

	# 2. Full-Width Parking Platform Base (from top_y downward to plat_btm)
	var top_y: float = p_top
	var gateway_hw: float = self.gateway_hw

	# Full-width parking platform base (from top_y downward to plat_btm)
	var parking_plat_poly := PackedVector2Array([
		Vector2(-fill_hw, top_y),
		Vector2(fill_hw, top_y),
		Vector2(fill_hw, plat_btm),
		Vector2(-fill_hw, plat_btm),
	])
	draw_colored_polygon(parking_plat_poly, color_track_grey)

	# -----------------------------------------------------------------
	# 3. CONVINCING 3D RAISED EDGES & RETAINING CURBS (Task 3)
	# -----------------------------------------------------------------
	const PLAT_WALL_H: float = 10.0
	const PLAT_WALL_LEFT := Color("343746") # South-west facing concrete wall
	const PLAT_WALL_RIGHT := Color("242630") # South-east facing concrete wall (shade)
	const PLAT_WALL_TOP := Color("1e2028") # North-facing top retaining face (deep shade)
	const PLAT_WALL_SHADOW := Color(0.01, 0.06, 0.18, 0.38)

	# Continuous Left Perimeter Curb (Top-Left Edge -> Left Flank)
	var left_perimeter := PackedVector2Array([
		Vector2(-gateway_hw, top_y),
		Vector2(-fill_hw, top_y),
		Vector2(-fill_hw, plat_btm)
	])

	# Continuous Right Perimeter Curb (Top-Right Edge -> Right Flank)
	var right_perimeter := PackedVector2Array([
		Vector2(gateway_hw, top_y),
		Vector2(fill_hw, top_y),
		Vector2(fill_hw, plat_btm)
	])

	# A. 2.5D Drop Shadows onto lawn / water
	var s_left_deep := PackedVector2Array()
	var s_right_deep := PackedVector2Array()
	var s_left_near := PackedVector2Array()
	var s_right_near := PackedVector2Array()
	for pt in left_perimeter:
		s_left_deep.append(pt + Vector2(-4.0, 8.0))
		s_left_near.append(pt + Vector2(-2.0, 4.0))
	for pt in right_perimeter:
		s_right_deep.append(pt + Vector2(4.0, 8.0))
		s_right_near.append(pt + Vector2(2.0, 4.0))

	draw_polyline(s_left_deep, color_shadow, 16.0, true)
	draw_polyline(s_right_deep, color_shadow, 16.0, true)
	draw_polyline(s_left_near, Color(0.01, 0.04, 0.14, 0.50), 8.0, true)
	draw_polyline(s_right_near, Color(0.01, 0.04, 0.14, 0.50), 8.0, true)

	# B. Solid 3D Concrete Wall Thickness Faces (Extruded vertical faces on flanks)
	# Left flank face
	_draw_wall_strip([Vector2(-fill_hw, top_y), Vector2(-fill_hw, plat_btm)], PLAT_WALL_H, PLAT_WALL_LEFT)
	# Right flank face
	_draw_wall_strip([Vector2(fill_hw, top_y), Vector2(fill_hw, plat_btm)], PLAT_WALL_H, PLAT_WALL_RIGHT)

	# C. Multi-Tier Beveled 3D Curbs (Crease + Chamfer + Specular Crown)
	_draw_3d_platform_curb(left_perimeter)
	_draw_3d_platform_curb(right_perimeter)

	# -----------------------------------------------------------------
	# 4. BOTTOM DIVIDER STEP & APRON CURB (plat_btm)
	# -----------------------------------------------------------------
	var btm_left := Vector2(-fill_hw, plat_btm)
	var btm_right := Vector2(fill_hw, plat_btm)

	# Deep 2.5D drop shadow onto lower lavender playfield (4 px subtle height)
	draw_line(btm_left + Vector2(0.0, 2.5), btm_right + Vector2(0.0, 2.5), color_shadow, 5.0)
	draw_line(btm_left + Vector2(0.0, 1.25), btm_right + Vector2(0.0, 1.25), Color(0.0, 0.0, 0.0, 0.35), 2.5)
	# Vertical step face
	draw_line(btm_left + Vector2(0.0, 1.0), btm_right + Vector2(0.0, 1.0), COLOR_CURB_FACE, 2.8)
	# Curb bevel & subtle highlight crown (2x thinner)
	draw_line(btm_left, btm_right, curb_bevel, 2.0)
	draw_line(btm_left, btm_right, curb_highlight, 0.9)

func _draw_wall_strip(pts: Array, wall_h: float, col: Color) -> void:
	if pts.size() < 2: return
	for i in range(pts.size() - 1):
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var quad := PackedVector2Array([
			p1,
			p2,
			p2 + Vector2(0.0, wall_h),
			p1 + Vector2(0.0, wall_h)
		])
		draw_colored_polygon(quad, col)

func _draw_3d_platform_curb(pts: PackedVector2Array) -> void:
	if pts.size() < 2:
		return
	draw_polyline(pts, Color("454858"), 6.0, true)
	draw_polyline(pts, Color("9ea4bc"), 3.8, true)
	draw_polyline(pts, Color("b4b8cb"), 1.6, true)

func draw_parking_strip(_top_y: float, _bottom_y: float, _w: float) -> void:
	pass

extends Control
class_name GardenBackgroundView

## Production-Quality Stylized Garden Environment
## Renders a polished mobile-game park/garden surface with soft grass tonal variation,
## 45-degree diagonal manicured lawn stripes, and clean vector cartoon bushes/planted borders.
## 100% procedural/vector — zero photo collages, zero stickers, zero clutter, zero seams.

const COLOR_LAWN_LIGHT := Color("A3C878")
const COLOR_LAWN_DARK := Color("9AC170")
const COLOR_PATH_LIGHT := Color("E0D7A5")
const COLOR_PATH_EDGE := Color("CFC797")
const COLOR_BUSH_SHADOW := Color("487B3D")
const COLOR_BUSH_BODY := Color("5C914C")
const COLOR_BUSH_LIGHT := Color("72A85E")
const COLOR_FLOWER_WHITE := Color("F6F7EE")
const COLOR_FLOWER_PINK := Color("F77AC8")
const COLOR_FLOWER_CORAL := Color("FB4346")
const COLOR_FLOWER_CENTER := Color("FCC925")
const COLOR_PLAYFIELD := Color("D2D8EC")

var vp_size := Vector2.ZERO
var track_screen_y: float = -1.0
var scale_factor: float = 1.0
var divider_screen_y: float = -1.0
var lawn_tex: Texture2D = null

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	# Try loading baked seamless lawn texture if present in assets
	var tex_paths := [
		"res://assets/sprites/environment/lawn_tile.png",
		"res://assets/environment/grass_pattern.png"
	]
	for p in tex_paths:
		if ResourceLoader.exists(p):
			lawn_tex = load(p)
			break
	queue_redraw()

func update_layout(p_vp_size: Vector2, p_track_screen_y: float, p_scale_factor: float, p_divider_screen_y: float) -> void:
	vp_size = p_vp_size
	track_screen_y = p_track_screen_y
	scale_factor = p_scale_factor
	divider_screen_y = p_divider_screen_y
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()

func _draw() -> void:
	var w = size.x if size.x > 0.0 else (vp_size.x if vp_size.x > 0.0 else 720.0)
	var h = size.y if size.y > 0.0 else (vp_size.y if vp_size.y > 0.0 else 1280.0)
	if w <= 0.0 or h <= 0.0:
		return

	var div_y = divider_screen_y if divider_screen_y > 0.0 else (0.44 * h)

	# 1. Base 45-Degree Diagonal Striped Manicured Lawn across the entire upper garden zone
	if lawn_tex != null:
		draw_texture_rect(lawn_tex, Rect2(0, 0, w, div_y), true)
	else:
		# Procedural 45-degree diagonal lawn stripes matching reference (#6CBF4B and #63B544)
		draw_rect(Rect2(0, 0, w, div_y), COLOR_LAWN_DARK)
		var stripe_w: float = 56.5 # Horizontal stripe span for 40px perpendicular width at 45 deg
		var num_stripes: int = int((w + div_y) / stripe_w) + 4
		for i in range(-2, num_stripes, 2):
			var x0 = float(i) * stripe_w
			var pts = PackedVector2Array([
				Vector2(x0, 0),
				Vector2(x0 + stripe_w, 0),
				Vector2(x0 + stripe_w + div_y, div_y),
				Vector2(x0 + div_y, div_y)
			])
			draw_colored_polygon(pts, COLOR_LAWN_LIGHT)

	# 2. Subtle Sunlit Ambient Light Overlay (warm sun on top edge, soft depth towards divider)
	var light_pts = PackedVector2Array([
		Vector2(0, 0), Vector2(w, 0),
		Vector2(w, div_y), Vector2(0, div_y)
	])
	var light_cols = PackedColorArray([
		Color(1.0, 0.98, 0.88, 0.05), Color(1.0, 0.98, 0.88, 0.05),
		Color(0.2, 0.45, 0.1, 0.03), Color(0.2, 0.45, 0.1, 0.03)
	])
	draw_polygon(light_pts, light_cols)

	# 2.5 Clean Light Beige Garden Pathways flanking the park edges
	var path_w: float = clampf(w * 0.048, 22.0, 42.0)
	var path_inset: float = maxf(18.0, w * 0.045)
	for side_x in [path_inset, w - path_inset - path_w]:
		draw_rect(Rect2(side_x - 2.5, 0.0, path_w + 5.0, div_y), COLOR_PATH_EDGE)
		draw_rect(Rect2(side_x, 0.0, path_w, div_y), COLOR_PATH_LIGHT)

	# 3. Stylized Cartoon Hedge & Bush Clusters
	var tr_y = track_screen_y if track_screen_y > 0.0 else (h * 0.20)
	var sc = scale_factor if scale_factor > 0.0 else 1.0
	var track_left_x = (w / 2.0) - (282.0 * sc) # Left apex outer edge
	var track_top_y = tr_y - (177.0 * sc)

	# Group A: Upper-Left Garden Bed (nestled outside track left curve, below restart button)
	var bush_l1_pos = Vector2(maxf(36.0, track_left_x * 0.45), clampf(tr_y - 30.0 * sc, 85.0, div_y - 50.0))
	var bush_l2_pos = Vector2(maxf(24.0, track_left_x * 0.25), clampf(tr_y + 40.0 * sc, 110.0, div_y - 40.0))
	var bush_l3_pos = Vector2(maxf(42.0, track_left_x * 0.65), clampf(tr_y + 90.0 * sc, 130.0, div_y - 35.0))
	_draw_cartoon_bush_cluster(bush_l1_pos, clampf(34.0 * sc, 22.0, 46.0), 5)
	_draw_cartoon_bush_cluster(bush_l2_pos, clampf(28.0 * sc, 18.0, 38.0), 4)
	_draw_cartoon_bush_cluster(bush_l3_pos, clampf(24.0 * sc, 16.0, 32.0), 3)

	# Group B: Top Framing Hedges (behind top bar, safely framed away from center title)
	if track_top_y > 75.0:
		var top_l_x = (w / 2.0) - (120.0 * sc)
		if top_l_x > 90.0:
			_draw_cartoon_bush_cluster(Vector2(top_l_x, track_top_y - 14.0 * sc), clampf(18.0 * sc, 14.0, 26.0), 3)

	# Group C: Upper-Right Corner Accent (far upper-right, safely clear of pause button & feeder)
	var bush_r_pos = Vector2(w - 30.0, minf(40.0, tr_y - 120.0 * sc))
	_draw_cartoon_bush_cluster(bush_r_pos, clampf(22.0 * sc, 16.0, 30.0), 3)

	# Group D: Natural Colorful Small Flowers scattered cleanly on the lawn
	_draw_tiny_flower(Vector2(bush_l1_pos.x + 22.0, bush_l1_pos.y - 16.0), 3.2, COLOR_FLOWER_WHITE)
	_draw_tiny_flower(Vector2(bush_l2_pos.x + 18.0, bush_l2_pos.y + 12.0), 2.9, COLOR_FLOWER_PINK)
	_draw_tiny_flower(Vector2(w * 0.08, div_y - 16.0), 2.7, COLOR_FLOWER_CORAL)
	_draw_tiny_flower(Vector2(w * 0.90, div_y - 22.0), 2.8, COLOR_FLOWER_PINK)

	# 4. Solid Playfield Grounding below the Divider line
	if h > div_y:
		draw_rect(Rect2(0, div_y, w, h - div_y), COLOR_PLAYFIELD)

## Draws a clean, stylized cartoon bush with 3-tone shading and tiny flower accents
func _draw_cartoon_bush_cluster(center: Vector2, radius: float, count: int) -> void:
	var offsets = [
		Vector2(-radius * 0.35, radius * 0.1),
		Vector2(radius * 0.35, radius * 0.15),
		Vector2(0, -radius * 0.25),
		Vector2(-radius * 0.2, -radius * 0.15),
		Vector2(radius * 0.2, -radius * 0.1)
	]

	# Phase A: Soft ground shadow
	draw_circle(center + Vector2(0, radius * 0.42), radius * 0.85, Color(0, 0, 0, 0.12))

	# Phase B: Darker base lobes
	for k in range(mini(count, offsets.size())):
		draw_circle(center + offsets[k], radius * 0.55, COLOR_BUSH_SHADOW)

	# Phase C: Main body lobes
	for k in range(mini(count, offsets.size())):
		var p = center + offsets[k] + Vector2(0, -radius * 0.08)
		draw_circle(p, radius * 0.48, COLOR_BUSH_BODY)

	# Phase D: Sunlit top highlights
	for k in range(mini(count, offsets.size())):
		var p = center + offsets[k] + Vector2(0, -radius * 0.18)
		draw_circle(p, radius * 0.38, COLOR_BUSH_LIGHT)

	# Phase E: Tiny stylized flower accents
	if count >= 4:
		var f_pos1 = center + Vector2(-radius * 0.2, radius * 0.05)
		var f_pos2 = center + Vector2(radius * 0.25, -radius * 0.1)
		_draw_tiny_flower(f_pos1, 2.5, COLOR_FLOWER_WHITE)
		_draw_tiny_flower(f_pos2, 2.1, COLOR_FLOWER_PINK)

## Draws a miniature 5-petal colorful park flower
func _draw_tiny_flower(pos: Vector2, petal_radius: float, petal_col: Color = COLOR_FLOWER_WHITE) -> void:
	for i in range(5):
		var angle = float(i) * (TAU / 5.0)
		var offset = Vector2(cos(angle), sin(angle)) * (petal_radius * 0.8)
		draw_circle(pos + offset, petal_radius * 0.55, petal_col)
	draw_circle(pos, petal_radius * 0.4, COLOR_FLOWER_CENTER)

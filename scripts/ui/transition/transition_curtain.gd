class_name TransitionCurtain
extends Control

## Seamless Loading-Screen Diorama Transition Curtain.
## Renders a bright daytime azure sky with drifting clouds, emerald hills, and a smooth
## diagonal-curved asphalt boulevard with scrolling lane dashes.

enum CurtainTheme { PLANE, BOAT }
enum Direction { UP, DOWN }
enum CurtainPhase { COVER, REVEAL }

var current_theme: int = CurtainTheme.PLANE
var current_direction: int = Direction.UP
var current_phase: int = CurtainPhase.COVER

## Progress ratio: 0.0 (phase start) to 1.0 (phase complete)
var progress: float = 0.0:
	set(val):
		progress = clampf(val, 0.0, 1.0)
		_update_clip_rect()
		queue_redraw()

## Backward compatibility alias
var coverage: float:
	get:
		return progress
	set(val):
		progress = val

var road_scroll: float = 0.0
var cloud_drift: float = 0.0

const SKY_TOP := Color("0D92F4")
const SKY_BOTTOM := Color("6AD6FF")
const MEADOW_BRIGHT := Color("7FD426")
const MEADOW_DEEP := Color("62B818")
const OCEAN_TEAL := Color("118FE8")
const ROAD_ASPHALT := Color("636D80")
const ROAD_SHADE := Color("4E5768")
const STONE_CREAM := Color("F5EAD3")
const STONE_SHADOW := Color("C7B693")
const CoastalSceneArtClass := preload("res://scripts/ui/coastal_scene_art.gd")
const BG_DIORAMA_PATH := "res://assets/ui/premium_3d/transition_diorama_bg.png"
const BG_DIORAMA_SIZE := Vector2(768.0, 1376.0)

## Road width calibrated to the painted boulevard.
const ROAD_HALF_WIDTH := 48.0

var _bg_tex: Texture2D = null
var _clip_host: Control = null
var _world_canvas: Control = null
var _hero_bus: Node2D = null
var _hero_vp_size: Vector2 = Vector2.ZERO
var _hero_driving:=false
var _drive_time:=0.0

var _cached_vp_size: Vector2 = Vector2.ZERO
var _cached_sky_pts := PackedVector2Array()
var _cached_sky_cols := PackedColorArray([SKY_TOP, SKY_TOP, SKY_BOTTOM, SKY_BOTTOM])
var _cached_hill_pts := PackedVector2Array()
var _cached_rim_pts := PackedVector2Array()
var _cached_road_pts := PackedVector2Array()
var _cached_upper_curb := PackedVector2Array()
var _cached_lower_curb := PackedVector2Array()
var _cached_bushes: Array = []
var _cached_bay_c: Vector2 = Vector2.ZERO
var _cached_sailboats: Array = []
var _cached_ocean_pts := PackedVector2Array()
var _cached_ocean_cols := PackedColorArray()
var _cached_cove_water_pts := PackedVector2Array()
var _cached_cove_sand_pts := PackedVector2Array()
var _cached_coast_cliff_pts := PackedVector2Array()
var _cached_coast_rim_pts := PackedVector2Array()
const WAVE_LUT_STEPS := 16


func _rebuild_static_cache(W: float, H: float) -> void:
	_cached_vp_size = Vector2(W, H)
	_cached_sky_pts = PackedVector2Array([Vector2.ZERO, Vector2(W, 0), Vector2(W, H), Vector2(0, H)])

	_cached_hill_pts.clear()
	_cached_rim_pts.clear()
	for i in range(29):
		var t := float(i) / 28.0
		var px := lerpf(-20.0, W + 20.0, t)
		var road_pt := eval_road_point(1.0 - t, W, H)
		var hy := road_pt.y - 78.0 - sin(t * PI) * 44.0 + sin(t * TAU * 1.2) * 14.0
		_cached_hill_pts.append(Vector2(px, hy))
		_cached_rim_pts.append(Vector2(px, hy))
	_cached_hill_pts.append(Vector2(W + 20.0, H + 20.0))
	_cached_hill_pts.append(Vector2(-20.0, H + 20.0))

	# Home-Screen-matched bottom ocean horizon (~78% height) + turquoise coastal lagoon cove on right
	var sea_y_base := H * 0.77
	_cached_ocean_pts = PackedVector2Array([
		Vector2(-20.0, sea_y_base - 60.0), Vector2(W + 20.0, sea_y_base - 60.0),
		Vector2(W + 20.0, H + 20.0), Vector2(-20.0, H + 20.0)
	])
	_cached_ocean_cols = PackedColorArray([
		Color("15A8DA"), Color("15A8DA"),
		Color("0962BE"), Color("0962BE")
	])

	# Smooth S-curved sandy coastal bay carving cleanly into the emerald island's right side
	_cached_coast_cliff_pts.clear()
	_cached_coast_rim_pts.clear()
	_cached_cove_sand_pts.clear()
	_cached_cove_water_pts.clear()
	var coast_pts: Array[Vector2] = []
	for i in range(33):
		var t := float(i) / 32.0
		var px := lerpf(-20.0, W + 20.0, t)
		# Gentle grassy headland on left (H*0.79) scooping smoothly into sandy lagoon cove on right (H*0.64 -> H*0.75)
		var cove_scoop := clampf((t - 0.36) / 0.64, 0.0, 1.0)
		var cove_arch := sin(cove_scoop * PI) * H * 0.115
		var py := H * 0.79 - sin(t * PI * 0.85) * 18.0 - cove_arch
		coast_pts.append(Vector2(px, py))
		_cached_coast_rim_pts.append(Vector2(px, py))
		_cached_cove_sand_pts.append(Vector2(px, py + 7.0))
		_cached_cove_water_pts.append(Vector2(px, py + 15.0 + cove_scoop * 4.0))
	_cached_cove_sand_pts.append(Vector2(W + 20.0, H + 20.0))
	_cached_cove_sand_pts.append(Vector2(-20.0, H + 20.0))
	_cached_cove_water_pts.append(Vector2(W + 20.0, H + 20.0))
	_cached_cove_water_pts.append(Vector2(-20.0, H + 20.0))

	# Cliff thickness ribbon below green meadow rim
	for p in coast_pts:
		_cached_coast_cliff_pts.append(p)
	for i in range(coast_pts.size() - 1, -1, -1):
		_cached_coast_cliff_pts.append(coast_pts[i] + Vector2(0.0, 14.0))

	const SEGMENTS := 32
	_cached_road_pts.clear()
	_cached_upper_curb.clear()
	_cached_lower_curb.clear()
	var road_half_w := ROAD_HALF_WIDTH
	for i in range(SEGMENTS + 1):
		var u := float(i) / float(SEGMENTS)
		var pt := eval_road_point(u, W, H)
		var p_next := eval_road_point(minf(1.0, u + 0.01), W, H)
		var p_prev := eval_road_point(maxf(0.0, u - 0.01), W, H)
		var tang := (p_next - p_prev).normalized()
		var nrm := Vector2(-tang.y, tang.x)
		_cached_road_pts.append(pt)
		_cached_upper_curb.append(pt - nrm * (road_half_w + 4.0))
		_cached_lower_curb.append(pt + nrm * (road_half_w + 4.0))

	_cached_bushes.clear()
	for tr in [
		[0.74, -84.0, 0.95],
		[0.54, -88.0, 0.82],
		[0.32, 92.0, 0.92],
		[0.64, 90.0, 0.80],
	]:
		var u_t: float = float(tr[0])
		var n_off: float = float(tr[1])
		var tsc: float = float(tr[2])
		var rp := eval_road_point(u_t, W, H)
		var tg := (eval_road_point(minf(1.0, u_t + 0.02), W, H) - eval_road_point(maxf(0.0, u_t - 0.02), W, H)).normalized()
		var nrm := Vector2(-tg.y, tg.x)
		_cached_bushes.append({"tp": rp + nrm * n_off, "sc": tsc})

	_cached_bay_c = Vector2(W * 0.72, H * 0.77)
	_cached_sailboats = [
		{"pos": Vector2(W * 0.62, H * 0.755), "sc": 1.15, "hull": Color("D48036")},
		{"pos": Vector2(W * 0.80, H * 0.775), "sc": 0.95, "hull": Color("3D7EE6")},
	]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(BG_DIORAMA_PATH):
		_bg_tex = ResourceLoader.load(BG_DIORAMA_PATH) as Texture2D
	_clip_host = Control.new()
	_clip_host.name = "WipeClip"
	_clip_host.clip_contents = true
	_clip_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip_host)

	_world_canvas = Control.new()
	_world_canvas.name = "DioramaCanvas"
	_world_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_world_canvas.draw.connect(_draw_diorama)
	_clip_host.add_child(_world_canvas)
	_build_hero_bus()
	_update_clip_rect()


## Creates the static 2D hero party coach matching the Loading Screen bus.
func _build_hero_bus() -> void:
	if _hero_bus != null or _world_canvas == null:
		return
	if _bg_tex == null:
		return
	_hero_bus = Node2D.new()
	_world_canvas.add_child(_hero_bus)
	var live:=HomeHeroCoach3D.new()
	_hero_bus.add_child(live)
	live.build()
	_setup_hero_bus()


## Positions the static simple bus cleanly centered on the painted transition road.
func _setup_hero_bus() -> void:
	if _hero_bus == null:
		return
	var vp := _world_canvas.size if (_world_canvas != null and _world_canvas.size.x > 0.0 and _world_canvas.size.y > 0.0) else get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(390, 844)
	if vp == _hero_vp_size and not _hero_driving:
		return
	_hero_vp_size = vp
	var covered := _calc_covered_rect(vp.x, vp.y, BG_DIORAMA_SIZE.x, BG_DIORAMA_SIZE.y)
	var diorama_scale := covered.size.x / maxf(BG_DIORAMA_SIZE.x, 1.0)
	var bus_scale := diorama_scale * 0.72
	var road_u:=0.48+0.065*(1.0-cos(minf(_drive_time*1.8,PI)))*0.5
	var road_pt := eval_road_point(road_u, vp.x, vp.y)
	_hero_bus.scale = Vector2(bus_scale, bus_scale)
	var live:=_hero_bus.get_child(0) as HomeHeroCoach3D
	if is_instance_valid(live) and live.ready_3d:
		var tangent:=eval_road_point(road_u+0.01,vp.x,vp.y)-eval_road_point(road_u-0.01,vp.x,vp.y)
		live.align_to_road(road_pt,tangent,bus_scale)


## Kept for API compatibility; the transition bus stays cleanly static.
func set_hero_driving(on: bool) -> void:
	_hero_driving=on
	if on:
		_drive_time=0.0
		_hero_vp_size=Vector2.ZERO
		_setup_hero_bus()

func set_coach_rendering(on:bool,warm_once:bool=false)->void:
	if not is_instance_valid(_hero_bus) or _hero_bus.get_child_count()==0:return
	var live:=_hero_bus.get_child(0) as HomeHeroCoach3D
	if is_instance_valid(live) and is_instance_valid(live.stage):
		live.stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE if on else (SubViewport.UPDATE_ONCE if warm_once else SubViewport.UPDATE_DISABLED)
	set_process(on)



func get_world_canvas() -> Control:
	return _world_canvas


func _process(delta: float) -> void:
	if not _hero_driving and _bg_tex != null and (progress <= 0.001 or progress >= 0.999):
		return
	var dt := minf(delta, 1.0/30.0)
	_drive_time+=dt
	cloud_drift += dt * 15.0
	road_scroll = fmod(road_scroll + dt * 1.05, 1.0)
	if is_instance_valid(_hero_bus) and _hero_bus.get_child_count()>0:
		var live:=_hero_bus.get_child(0) as HomeHeroCoach3D
		if is_instance_valid(live):
			live.pose(_drive_time,_drive_time*4.4,0.12*sin(_drive_time*1.8),0.4,1.0)
			_setup_hero_bus()
	if _world_canvas != null and _bg_tex==null:
		_world_canvas.queue_redraw()


static var _arc_lut_size := Vector2.ZERO
static var _arc_lut_s := PackedFloat32Array()
static var _arc_lut_u := PackedFloat32Array()


static func _ensure_arc_lut(W: float, H: float) -> void:
	var key := Vector2(round(W), round(H))
	if _arc_lut_size == key and not _arc_lut_s.is_empty():
		return
	_arc_lut_size = key
	const N := 64
	_arc_lut_s.resize(N + 1)
	_arc_lut_u.resize(N + 1)
	var cum: float = 0.0
	var prev_p := eval_road_point(0.0, W, H)
	_arc_lut_s[0] = 0.0
	_arc_lut_u[0] = 0.0
	for i in range(1, N + 1):
		var ui := float(i) / float(N)
		var p := eval_road_point(ui, W, H)
		cum += p.distance_to(prev_p)
		_arc_lut_s[i] = cum
		_arc_lut_u[i] = ui
		prev_p = p
	if cum > 0.001:
		for i in range(N + 1):
			_arc_lut_s[i] /= cum


## Evaluates the curved road centerline parameterized by uniform screen arc-length s in [0, 1].
static func eval_road_point_arc(s: float, W: float, H: float) -> Vector2:
	var sc := clampf(s, 0.0, 1.0)
	_ensure_arc_lut(W, H)
	var n := _arc_lut_s.size() - 1
	if n < 1:
		return eval_road_point(sc, W, H)
	for i in range(1, n + 1):
		if _arc_lut_s[i] >= sc:
			var s0 := _arc_lut_s[i - 1]
			var s1 := _arc_lut_s[i]
			var frac := (sc - s0) / maxf(1e-5, s1 - s0)
			var u := lerpf(_arc_lut_u[i - 1], _arc_lut_u[i], frac)
			return eval_road_point(u, W, H)
	return eval_road_point(sc, W, H)


static func _calc_covered_rect(W: float, H: float, tw: float, th: float) -> Rect2:
	var sc := maxf(W / maxf(tw, 1.0), H / maxf(th, 1.0))
	var dw := tw * sc
	var dh := th * sc
	return Rect2((W - dw) * 0.5, (H - dh) * 0.5, dw, dh)


## Evaluates the curved avenue centerline used by the diorama
## and the aspect-covered sculpted clay diorama highway.
static func eval_road_point(u: float, W: float, H: float) -> Vector2:
	var covered := _calc_covered_rect(W, H, BG_DIORAMA_SIZE.x, BG_DIORAMA_SIZE.y)
	var sx := lerpf(W + 145.0, -145.0, u)
	var xf := (sx - covered.position.x) / maxf(covered.size.x, 1.0)
	var xf_c := clampf(xf, 0.02, 0.98)
	var y_norm := ((0.29226 * xf_c - 0.56756) * xf_c + 0.07701) * xf_c + 0.58892
	if xf < 0.02:
		var slope_l := (3.0 * 0.29226 * 0.02 - 2.0 * 0.56756) * 0.02 + 0.07701
		y_norm += (xf - 0.02) * slope_l
	elif xf > 0.98:
		var slope_r := (3.0 * 0.29226 * 0.98 - 2.0 * 0.56756) * 0.98 + 0.07701
		y_norm += (xf - 0.98) * slope_r
	return Vector2(sx, covered.position.y + y_norm * covered.size.y)


func _update_clip_rect() -> void:
	if _clip_host == null or _world_canvas == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(390, 844)
	var W := vp.x
	var H := vp.y

	var clip_y: float = 0.0
	var clip_h: float = 0.0
	if current_phase == CurtainPhase.COVER:
		if current_direction == Direction.UP:
			clip_y = H * (1.0 - progress)
			clip_h = H - clip_y
		else:
			clip_y = 0.0
			clip_h = H * progress
	else:
		if current_direction == Direction.UP:
			clip_y = 0.0
			clip_h = H * (1.0 - progress)
		else:
			clip_y = H * progress
			clip_h = H - clip_y

	_clip_host.position = Vector2(0.0, clip_y)
	_clip_host.size = Vector2(W, maxf(0.0, clip_h))
	# Keep world locked in full-screen coordinates so road & hills never slide weirdly!
	_world_canvas.position = Vector2(0.0, -clip_y)
	_world_canvas.size = Vector2(W, H)
	_setup_hero_bus()


func _draw() -> void:
	# Soft cream-and-meadow leading trim right along the moving wipe horizon
	if progress <= 0.005 or progress >= 0.995:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(390, 844)
	var W := vp.x
	var H := vp.y
	var edge_y: float = 0.0
	if current_phase == CurtainPhase.COVER:
		edge_y = H * (1.0 - progress) if current_direction == Direction.UP else H * progress
	else:
		edge_y = H * (1.0 - progress) if current_direction == Direction.UP else H * progress

	var pts := PackedVector2Array()
	var sh_pts := PackedVector2Array()
	var dir_s := -1.0 if current_direction == Direction.UP else 1.0
	for i in range(25):
		var t := float(i) / 24.0
		var x := t * W
		var arch := sin(t * PI) * 16.0 * dir_s
		var cy := edge_y + arch
		pts.append(Vector2(x, cy))
		sh_pts.append(Vector2(x, cy + dir_s * 5.0))
	draw_polyline(sh_pts, Color(0.03, 0.16, 0.38, 0.22), 10.0, true)
	draw_polyline(pts, STONE_SHADOW, 10.0, true)
	draw_polyline(pts, STONE_CREAM, 6.5, true)


func _draw_diorama() -> void:
	if _world_canvas == null:
		return
	var sz := _world_canvas.size
	var W := sz.x
	var H := sz.y
	if W <= 0.0 or H <= 0.0:
		return
	if _bg_tex != null:
		var t_sz := _bg_tex.get_size()
		var covered := _calc_covered_rect(W, H, t_sz.x, t_sz.y)
		_world_canvas.draw_texture_rect(_bg_tex, covered, false)
		return
	if sz != _cached_vp_size:
		_rebuild_static_cache(W, H)

	# 1. Vibrant Sunny Azure Sky Backdrop
	_world_canvas.draw_polygon(_cached_sky_pts, _cached_sky_cols)

	# 2. Drifting 3D Sculpted Toy Clouds
	for c_spec in [
		[W * 0.22, H * 0.16, 0.92],
		[W * 0.78, H * 0.11, 1.06],
		[W * 0.50, H * 0.24, 0.74],
	]:
		var sc: float = float(c_spec[2])
		var origin := Vector2(fposmod(float(c_spec[0]) + cloud_drift * sc, W + 140.0) - 70.0, float(c_spec[1]))
		for pf in [
			[Vector2(-26, 6), 16.0], [Vector2(26, 6), 16.0],
			[Vector2(-10, -5), 21.0], [Vector2(13, -3), 18.5], [Vector2(0, 8), 20.0]
		]:
			_world_canvas.draw_circle(origin + (pf[0] as Vector2) * sc, float(pf[1]) * sc, Color(0.80, 0.92, 1.0, 0.65))
			_world_canvas.draw_circle(origin + ((pf[0] as Vector2) + Vector2(0, -3)) * sc, float(pf[1]) * sc, Color(1.0, 1.0, 1.0, 0.96))

	# 3. Pre-baked Rolling Emerald Meadow Hills
	_world_canvas.draw_polygon(_cached_hill_pts, PackedColorArray([MEADOW_BRIGHT]))
	_world_canvas.draw_polyline(_cached_rim_pts, Color("93E836"), 8.0, true)

	# Home-Screen-matched coastal shoreline, golden beach strip, turquoise bay & full serene blue ocean sea
	if _cached_cove_sand_pts.size() >= 3:
		_world_canvas.draw_polygon(_cached_cove_sand_pts, PackedColorArray([Color("EAD094")]))
	if _cached_cove_water_pts.size() >= 3:
		_world_canvas.draw_polygon(_cached_cove_water_pts, PackedColorArray([Color("18C5BA")]))
	if _cached_ocean_pts.size() == 4:
		var sea_alpha_cols := PackedColorArray([
			Color(0.08, 0.65, 0.86, 0.0), Color(0.08, 0.65, 0.86, 0.0),
			Color("0960BD"), Color("0960BD")
		])
		_world_canvas.draw_polygon(_cached_ocean_pts, sea_alpha_cols)
	if _cached_coast_cliff_pts.size() >= 3:
		_world_canvas.draw_polygon(_cached_coast_cliff_pts, PackedColorArray([Color("4B9B18")]))
	if _cached_coast_rim_pts.size() >= 2:
		_world_canvas.draw_polyline(_cached_coast_rim_pts, Color("8EE636"), 5.0, true)

	# Delicate lapping surf foam line hugging the sandy shore smoothly
	if _cached_coast_rim_pts.size() >= 2:
		var foam_shift := 2.0 + sin(cloud_drift * 0.16) * 2.5
		var foam_pts := PackedVector2Array()
		foam_pts.resize(_cached_coast_rim_pts.size())
		for fi in _cached_coast_rim_pts.size():
			foam_pts[fi] = _cached_coast_rim_pts[fi] + Vector2(0.0, 14.0 + foam_shift)
		_world_canvas.draw_polyline(foam_pts, Color(0.84, 0.99, 1.0, 0.62), 3.2, true)

	# Crisp sunlit water sparkles across ocean sea
	for sp_i in range(6):
		var sp_x := lerpf(W * 0.14, W * 0.88, float(sp_i) / 5.0)
		var sp_y := H * (0.78 + float(sp_i % 3) * 0.025)
		var tw_a := 0.25 + 0.55 * absf(sin(cloud_drift * 0.15 + float(sp_i) * 1.9))
		_world_canvas.draw_circle(Vector2(sp_x, sp_y), 2.4, Color(1.0, 1.0, 1.0, tw_a))

	for sb in _cached_sailboats:
		var bsc: float = float(sb["sc"])
		var bp: Vector2 = (sb["pos"] as Vector2) + Vector2(0.0, sin(cloud_drift * 0.12 + bsc * 4.0) * 2.2)
		_world_canvas.draw_line(bp + Vector2(-12 * bsc, 5 * bsc), bp + Vector2(12 * bsc, 5 * bsc), Color(0.95, 0.99, 1.0, 0.55), 2.5, true)
		_world_canvas.draw_circle(bp + Vector2(0, 6.0 * bsc), 9.0 * bsc, Color(0.04, 0.34, 0.56, 0.28))
		_world_canvas.draw_polygon(
			PackedVector2Array([bp + Vector2(-9 * bsc, 2 * bsc), bp + Vector2(9 * bsc, 2 * bsc), bp + Vector2(6 * bsc, 6 * bsc), bp + Vector2(-6 * bsc, 6 * bsc)]),
			PackedColorArray([sb["hull"]])
		)
		_world_canvas.draw_polygon(
			PackedVector2Array([bp + Vector2(-1 * bsc, 1 * bsc), bp + Vector2(-1 * bsc, -15 * bsc), bp + Vector2(7 * bsc, 0)]),
			PackedColorArray([Color.WHITE])
		)
		_world_canvas.draw_polygon(
			PackedVector2Array([bp + Vector2(-2 * bsc, 1 * bsc), bp + Vector2(-2 * bsc, -11 * bsc), bp + Vector2(-7 * bsc, 0)]),
			PackedColorArray([Color("E6F3FF")])
		)

	# Pre-baked sculpted 3D clay trees (visible cedar trunk + upright puffy emerald canopies matching Home Island)
	for b in _cached_bushes:
		var tp: Vector2 = b["tp"]
		var tsc: float = float(b["sc"])
		_world_canvas.draw_line(tp + Vector2(0, 16 * tsc), tp + Vector2(0, -4 * tsc), Color("8C542B"), 6.0 * tsc, true)
		_world_canvas.draw_circle(tp + Vector2(0, -10) * tsc, 14.5 * tsc, Color("2D8A24"))
		_world_canvas.draw_circle(tp + Vector2(-9, -14) * tsc, 11.5 * tsc, Color("46B634"))
		_world_canvas.draw_circle(tp + Vector2(9, -13) * tsc, 11.0 * tsc, Color("46B634"))
		_world_canvas.draw_circle(tp + Vector2(0, -21) * tsc, 12.0 * tsc, Color("6EE044"))

	# 4. Pre-baked Scenic Curved Cobblestone-Rimmed Asphalt Boulevard
	var road_half_w := ROAD_HALF_WIDTH
	_world_canvas.draw_polyline(_cached_lower_curb, Color(0.05, 0.22, 0.08, 0.24), 20.0, true)
	_world_canvas.draw_polyline(_cached_upper_curb, STONE_SHADOW, 14.0, true)
	_world_canvas.draw_polyline(_cached_upper_curb, STONE_CREAM, 9.0, true)
	_world_canvas.draw_polyline(_cached_lower_curb, STONE_SHADOW, 14.0, true)
	_world_canvas.draw_polyline(_cached_lower_curb, STONE_CREAM, 9.0, true)

	_world_canvas.draw_polyline(_cached_road_pts, ROAD_SHADE, road_half_w * 2.0 + 4.0, true)
	_world_canvas.draw_polyline(_cached_road_pts, ROAD_ASPHALT, road_half_w * 2.0 - 4.0, true)

	# 5. Animated scrolling dashed center stripes
	const NUM_DASHES := 14
	for d_idx in range(NUM_DASHES):
		var u0 := fmod(float(d_idx) / float(NUM_DASHES) - road_scroll + 1.0, 1.0)
		var u1 := u0 + 0.036
		if u1 > 1.0:
			continue
		var a := eval_road_point(u0, W, H)
		var b := eval_road_point(u1, W, H)
		_world_canvas.draw_line(a, b, Color(0.96, 0.97, 0.99, 0.88), 5.0, true)

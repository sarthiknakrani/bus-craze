extends Control
## One-second cold-start overlay. Only the original wordmark and brand blue.
signal finished
const DURATION := 1.0
const LOGO := preload("res://assets/loading/splash_logo_badge_buscraze.png")
const BG := Color(0.039216, 0.564706, 0.937255, 1.0)
var _back: ColorRect
var _wordmark: Node2D
var _intact: Sprite2D
var _pieces: Array[Polygon2D] = []
var _directions: Array[Vector2] = []
var _centers: Array[Vector2] = []
var _elapsed := 0.0
var _start_us := 0
var _done := false
var _armed := false

func _ready() -> void:
	name = "TextCrackSplash"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	_back = ColorRect.new()
	_back.color = BG
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wordmark = Node2D.new()
	add_child(_wordmark)
	_intact = Sprite2D.new()
	_intact.texture = LOGO
	_intact.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_wordmark.add_child(_intact)
	_build_fracture()
	resized.connect(_fit)
	_fit()
	set_preview_time(0.0)
	_arm_clock.call_deferred()

func _arm_clock() -> void:
	if not is_inside_tree() or _done: return
	# Start timing from the first presented frame, rather than startup construction.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if not is_inside_tree() or _done: return
	_start_us = Time.get_ticks_usec()
	_armed = true

func _fit() -> void:
	if not is_instance_valid(_wordmark): return
	var viewport_size := size
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		viewport_size = get_viewport_rect().size
	_wordmark.position = viewport_size * 0.5
	var fit := minf(minf(viewport_size.x * 0.79 / 620.0, viewport_size.y * 0.34 / 348.0), 0.90)
	_wordmark.scale = Vector2.ONE * fit

# Voronoi cells split the actual original texture into twelve irregular fragments.
# No crack lines or polygons are visible outside the logo's original alpha.
func _clip(poly: PackedVector2Array, point: Vector2, normal: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.is_empty(): return result
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var da := (a-point).dot(normal)
		var db := (b-point).dot(normal)
		if da <= 0.0: result.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			result.append(a.lerp(b,da/(da-db)))
	return result

func _build_fracture() -> void:
	var tex_size := Vector2(LOGO.get_size())
	var seeds := [Vector2(.19,.23),Vector2(.41,.17),Vector2(.67,.23),Vector2(.86,.33),
		Vector2(.12,.53),Vector2(.36,.44),Vector2(.57,.48),Vector2(.77,.57),
		Vector2(.22,.79),Vector2(.44,.75),Vector2(.64,.82),Vector2(.88,.81)]
	for i in seeds.size():
		var seed: Vector2 = seeds[i]*tex_size
		var poly := PackedVector2Array([Vector2.ZERO,Vector2(tex_size.x,0),tex_size,Vector2(0,tex_size.y)])
		for j in seeds.size():
			if i == j: continue
			var other: Vector2 = seeds[j]*tex_size
			poly = _clip(poly,(seed+other)*0.5,other-seed)
		if poly.size()<3: continue
		var center := Vector2.ZERO
		for v in poly: center += v
		center /= float(poly.size())
		var local := PackedVector2Array()
		for v in poly: local.append(v-center)
		var shard := Polygon2D.new()
		shard.texture = LOGO
		shard.polygon = local
		shard.uv = poly
		shard.position = center-tex_size*0.5
		shard.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		shard.visible = false
		_wordmark.add_child(shard)
		_pieces.append(shard)
		_centers.append(shard.position)
		var direction := (seed-tex_size*0.5).normalized()
		_directions.append(direction)

func set_preview_time(t: float) -> void:
	_elapsed = clampf(t,0.0,DURATION)
	if not is_instance_valid(_wordmark): return
	_fit()
	# Quick anticipation then hold the intact wordmark; tiny crack gaps open,
	# then pieces separate with a controlled acceleration and disappear.
	var pop := 0.94 + 0.06*smoothstep(0.0,0.16,_elapsed)
	_wordmark.scale *= pop
	var fractured := _elapsed >= 0.36
	_intact.visible = not fractured
	var crack := smoothstep(0.36,0.53,_elapsed)
	var burst := smoothstep(0.53,0.93,_elapsed)
	var fade := 1.0-smoothstep(0.66,0.94,_elapsed)
	for i in _pieces.size():
		var shard := _pieces[i]
		shard.visible = fractured
		var dir := _directions[i]
		shard.position = _centers[i] + dir*(4.0*crack+110.0*burst) + Vector2(0,36.0*burst*burst)
		shard.rotation = (0.11 if i%2==0 else -0.11)*burst
		shard.modulate.a = fade
	_back.modulate.a = 1.0-smoothstep(0.80,1.0,_elapsed)

func _process(_delta: float) -> void:
	if not _armed or _done: return
	set_preview_time(float(Time.get_ticks_usec()-_start_us)/1000000.0)
	if _elapsed >= DURATION:
		_done = true
		hide()
		finished.emit()
		queue_free()

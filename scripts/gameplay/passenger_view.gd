extends Node2D
class_name PassengerView

## 3D Plastic Toy-Person Passenger View (Texture-Baked High-FPS Pipeline)
## Renders smooth, glossy 3D-shaded mini toy figures matching the reference style.
## Pre-bakes crisp 2x RGBA8 textures once per color in a static cache and animates
## lightweight Sprite2D children with zero per-frame polygon drawing or queue_redraw().

# ─── Colour palette ────────────────────────────────────────────────────────────
static var COLOR_MAP: Dictionary = {
	"red":    Color("FF4655"),
	"blue":   Color("3499FA"),
	"yellow": Color("FFD428"),
	"green":  Color("22BD52"),
	"orange": Color("FF801C"),
	"purple": Color("A642F8"),
	"pink":   Color("FF58BD"),
	"brown":  Color("A65040"),
	"cyan":   Color("20DCFA"),
	"white":  Color("F4F7FC"),
}

# ─── Geometry constants (logical px) ───────────────────────────────────────────
const HEAD_R:    float = 13.0
const HEAD_CY:   float = -13.5
const BODY_RX:   float = 8.4
const BODY_RY:   float = 10.2
const BODY_CY:   float = 3.0
const ARM_LEN:   float = 8.8
const ARM_R:     float = 3.1
const LEG_R:     float = 3.3
const LEG_X:     float = 3.5
const LEG_Y:     float = 14.5
const SHADOW_RX: float = 10.8
const SHADOW_RY: float = 5.0
const SHADOW_Y:  float = 19.2
const BASE_SCALE: float = 0.5

# ─── Animation ────────────────────────────────────────────────────────────────
const WALK_FREQ:  float = 1.0 / 0.60 # REA reference base cycle
const BOUNCE_AMP: float = 3.0  # px vertical travel
const STRIDE_AMP: float = 2.8  # px vertical alternating leg stride
const SQUASH_AMP: float = 0.055
const IDLE_FREQ:  float = 1.0 / 2.0 # REA reference idle cycle
const IDLE_AMP:   float = 1.0

# Shared baked texture caches across all PassengerView instances
static var _body_tex_cache: Dictionary = {} # String color_id -> ImageTexture
static var _foot_tex_cache: Dictionary = {} # String color_id -> ImageTexture
static var _shadow_tex: ImageTexture = null
static var _emoji_tex_cache: Dictionary = {} # String mood -> ImageTexture
static var _emoji_last_spawn_msec: int = 0
static var _emoji_last_done_msec: int = 0
static var _emoji_cooldown_until_msec: int = 0
static var _emoji_active_count: int = 0
static var _queue_has_waiting_passengers: bool = true
const EMOJI_MOODS: Array[String] = ["sad", "frustrated", "annoyed", "impatient", "sweat"]
static var default_render_2d: bool = true

# ─── State ────────────────────────────────────────────────────────────────────
var _color_id:     String  = "blue"
var _passenger_id: int     = 0
var _lane:         int     = 0
var _base_color:   Color   = Color("129fea")
var _phase_offset: float   = 0.0
var _anim_time:    float   = 0.0
var _idle_anim_time: float = 0.0
var _is_waiting:   bool    = false
var _is_boarding:  bool    = false
var _last_pos:     Vector2 = Vector2.ZERO
var _moved_dist:   float   = 0.0
var _facing_right: bool    = true
var _facing_dir:   Vector2 = Vector2.DOWN

var _track_center_pos: Vector2 = Vector2.ZERO
var _has_track_center: bool = false
var _board_jump_px:    float = 0.0
var _board_scale:      float = 1.0
var _board_ground_t:   float = 1.0
var _merge_blend_timer: float = 0.0
var _render_2d:        bool  = true

var _bounce_y:     float = 0.0
var _stride_phase: float = 0.0
var _scale_x:      float = 1.0
var _scale_y:      float = 1.0
var _board_dy:     float = 0.0

# Stage 3D pose state & settled-cache (eliminates per-frame Dictionary & Transform overhead)
var _3d_stage_epoch: int = 0
var _3d_init: bool = false
var _3d_prev_pos: Vector3 = Vector3.ZERO
var _3d_yaw: float = 0.0
var _3d_target_yaw: float = 0.0
var _3d_phase: float = 0.0
var _3d_walk_weight: float = 0.0
var _3d_rate: float = 1.0
var _3d_blend_offset: Vector3 = Vector3.ZERO
var _3d_last_mb_timer: float = 0.0
var _3d_settled: bool = false
var _3d_culled: bool = false
var _3d_cached_proj_sig: int = 0
var _3d_cached_tc: Vector2 = Vector2.ZERO
var _3d_cached_fd: Vector2 = Vector2.ZERO
var _3d_cached_lane: int = -1
var _3d_pose_hash: int = 0
var _3d_cached_xf: Transform3D = Transform3D.IDENTITY
var _3d_cached_shadow_xf: Transform3D = Transform3D.IDENTITY

var _shadow_sprite: Sprite2D
var _visual_node: Node2D
var _char_sprite: Sprite2D
var _foot_l_sprite: Sprite2D
var _foot_r_sprite: Sprite2D
var _emoji_sprite: Sprite2D = null
var _emoji_tween: Tween = null
var _emoji_showing: bool = false
var _is_in_feeder_queue: bool = false
var _next_emoji_msec: int = 0


func _ensure_nodes() -> void:
	if _visual_node != null:
		return

	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.name = "Shadow"
	_shadow_sprite.position = Vector2(0.4, SHADOW_Y)
	_shadow_sprite.scale = Vector2(0.5, 0.5)
	_shadow_sprite.visible = _render_2d
	add_child(_shadow_sprite)

	_visual_node = Node2D.new()
	_visual_node.name = "VisualNode"
	_visual_node.visible = _render_2d
	add_child(_visual_node)

	_char_sprite = Sprite2D.new()
	_char_sprite.name = "CharacterSprite"
	_char_sprite.position = Vector2.ZERO
	_char_sprite.scale = Vector2(0.5, 0.5)
	_visual_node.add_child(_char_sprite)

	_foot_l_sprite = Sprite2D.new()
	_foot_l_sprite.name = "FootL"
	_foot_l_sprite.show_behind_parent = true
	_foot_l_sprite.position = Vector2(-LEG_X * 2.0, (BODY_CY + 10.2) * 2.0)
	_char_sprite.add_child(_foot_l_sprite)

	_foot_r_sprite = Sprite2D.new()
	_foot_r_sprite.name = "FootR"
	_foot_r_sprite.show_behind_parent = true
	_foot_r_sprite.position = Vector2(LEG_X * 2.0, (BODY_CY + 10.2) * 2.0)
	_char_sprite.add_child(_foot_r_sprite)


func setup(p_col_id: String, p_id: int = 0, p_lane: int = 0, p_render_2d = null) -> void:
	_color_id = p_col_id.to_lower()
	_passenger_id = p_id
	_lane = p_lane
	_render_2d = bool(p_render_2d) if p_render_2d != null else default_render_2d
	_base_color = COLOR_MAP.get(_color_id, COLOR_MAP["blue"])
	var seed_v: int = p_id * 17 + p_lane * 23
	_phase_offset = float(seed_v % 100) / 100.0
	_anim_time = float((p_id * 31 + p_lane * 13) % 100) / 100.0 * 2.0

	set_process(_render_2d)
	if _render_2d:
		_ensure_nodes()
		_shadow_sprite.texture = _get_shadow_texture()
		_char_sprite.texture = _get_body_texture(_color_id, _base_color)
		# Center (0, 0) lies at (36, 62) in the 72x104 baked body texture
		_char_sprite.offset = Vector2(0.0, -10.0)
		var foot_tex := _get_foot_texture(_color_id, _base_color)
		_foot_l_sprite.texture = foot_tex
		_foot_r_sprite.texture = foot_tex


func _ready() -> void:
	set_process(_render_2d)


func set_render_2d(enabled: bool) -> void:
	_render_2d = enabled
	set_process(enabled)
	if enabled:
		if _visual_node == null:
			_ensure_nodes()
			if _shadow_sprite != null:
				_shadow_sprite.texture = _get_shadow_texture()
			if _char_sprite != null:
				_char_sprite.texture = _get_body_texture(_color_id, _base_color)
				_char_sprite.offset = Vector2(0.0, -10.0)
			var foot_tex := _get_foot_texture(_color_id, _base_color)
			if _foot_l_sprite != null:
				_foot_l_sprite.texture = foot_tex
			if _foot_r_sprite != null:
				_foot_r_sprite.texture = foot_tex
	if _shadow_sprite != null:
		_shadow_sprite.visible = enabled
	if _visual_node != null:
		_visual_node.visible = enabled


static func reset_emoji_cadence() -> void:
	_emoji_active_count = 0
	_emoji_last_spawn_msec = 0
	_emoji_last_done_msec = 0
	_emoji_cooldown_until_msec = Time.get_ticks_msec() + randi_range(4000, 5000)
	_queue_has_waiting_passengers = true


static func set_queue_has_waiting_passengers(has_waiting: bool) -> void:
	_queue_has_waiting_passengers = has_waiting


func set_in_feeder_queue(in_queue: bool) -> void:
	_is_in_feeder_queue = in_queue
	if not in_queue:
		if _emoji_showing:
			_hide_queue_emoji()
		_next_emoji_msec = 0


func set_waiting(waiting: bool) -> void:
	var was_waiting := _is_waiting
	_is_waiting = waiting
	if _is_boarding or not _is_in_feeder_queue or not _queue_has_waiting_passengers:
		if _emoji_showing:
			_hide_queue_emoji()
		_next_emoji_msec = 0
		return
	if not waiting:
		_next_emoji_msec = 0
		return
	if not is_inside_tree():
		return
	var now_ms := Time.get_ticks_msec()
	if _emoji_cooldown_until_msec == 0:
		_emoji_cooldown_until_msec = now_ms + randi_range(4000, 5000)
	if not was_waiting or _next_emoji_msec == 0:
		_next_emoji_msec = maxi(now_ms + randi_range(600, 1500), _emoji_cooldown_until_msec)
		return
	if _emoji_showing or now_ms < _next_emoji_msec:
		return
	if _emoji_active_count >= 1 or now_ms < _emoji_cooldown_until_msec:
		_next_emoji_msec = maxi(now_ms + randi_range(600, 1400), _emoji_cooldown_until_msec)
		return
	var canvas_y: float = get_global_transform_with_canvas().origin.y
	if canvas_y < 120.0 or canvas_y > 410.0:
		_next_emoji_msec = now_ms + randi_range(800, 1500)
		return
	_emoji_last_spawn_msec = now_ms
	_next_emoji_msec = now_ms + randi_range(4200, 5200)
	_trigger_queue_emoji()


func _exit_tree() -> void:
	if _emoji_showing:
		_emoji_showing = false
		_emoji_active_count = maxi(0, _emoji_active_count - 1)
		_emoji_last_done_msec = Time.get_ticks_msec()


func _trigger_queue_emoji() -> void:
	if _emoji_sprite == null:
		_emoji_sprite = Sprite2D.new()
		_emoji_sprite.name = "QueueEmojiPopup"
		_emoji_sprite.z_index = 26
		_emoji_sprite.centered = true
		_emoji_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_emoji_sprite.visible = false
		add_child(_emoji_sprite)
	var mood: String = EMOJI_MOODS[(_passenger_id * 3 + _lane + randi() % EMOJI_MOODS.size()) % EMOJI_MOODS.size()]
	_emoji_sprite.texture = _get_emoji_texture(mood)
	_emoji_sprite.position = Vector2(0.0, -28.0)
	_emoji_sprite.rotation_degrees = 0.0
	_emoji_sprite.scale = Vector2(0.14, 0.14)
	_emoji_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_emoji_sprite.visible = true
	_emoji_sprite.z_index = 26
	_emoji_showing = true
	_emoji_active_count += 1

	if _emoji_tween != null and _emoji_tween.is_valid():
		_emoji_tween.kill()
	_emoji_tween = create_tween()
	var base_sc := Vector2(0.58, 0.58)
	# Step 1: Pop-in (~0.22s)
	_emoji_tween.tween_property(_emoji_sprite, "scale", base_sc, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_emoji_tween.parallel().tween_property(_emoji_sprite, "modulate:a", 1.0, 0.18)
	_emoji_tween.parallel().tween_property(_emoji_sprite, "position:y", -41.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	# Step 2: Expressive mood animation (~2.0s hold -> ~2.45s total visible duration)
	match mood:
		"frustrated", "annoyed":
			for rep in range(4):
				_emoji_tween.tween_property(_emoji_sprite, "position:x", -3.5, 0.09).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "rotation_degrees", -9.0, 0.09)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.64, 0.54), 0.09)
				_emoji_tween.tween_property(_emoji_sprite, "position:x", 3.5, 0.09).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "rotation_degrees", 9.0, 0.09)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.55, 0.63), 0.09)
				_emoji_tween.tween_property(_emoji_sprite, "position:x", 0.0, 0.14).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "rotation_degrees", 0.0, 0.14)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", base_sc, 0.14)
				_emoji_tween.tween_interval(0.18)
		"impatient":
			for rep in range(4):
				_emoji_tween.tween_property(_emoji_sprite, "position:y", -48.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.53, 0.65), 0.18)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "rotation_degrees", 6.0 if rep % 2 == 0 else -6.0, 0.18)
				_emoji_tween.tween_property(_emoji_sprite, "position:y", -41.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.63, 0.53), 0.18)
				_emoji_tween.tween_property(_emoji_sprite, "scale", base_sc, 0.14)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "rotation_degrees", 0.0, 0.14)
		_:
			# "sad" / "sweat": expressive droop, sigh, and worried sway (~2.0s)
			for rep in range(2):
				_emoji_tween.tween_property(_emoji_sprite, "rotation_degrees", -9.0, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "position:y", -39.0, 0.36).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.61, 0.55), 0.36)
				_emoji_tween.tween_property(_emoji_sprite, "rotation_degrees", 9.0, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "position:y", -44.0, 0.36).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.55, 0.61), 0.36)
				_emoji_tween.tween_property(_emoji_sprite, "rotation_degrees", 0.0, 0.28).set_trans(Tween.TRANS_SINE)
				_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", base_sc, 0.28)

	# Step 3: Fade out (~0.25s)
	_emoji_tween.tween_property(_emoji_sprite, "position:y", -50.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_emoji_tween.parallel().tween_property(_emoji_sprite, "modulate:a", 0.0, 0.24)
	_emoji_tween.parallel().tween_property(_emoji_sprite, "scale", Vector2(0.28, 0.28), 0.25)
	_emoji_tween.tween_callback(func() -> void:
		if is_instance_valid(_emoji_sprite):
			_emoji_sprite.visible = false
		if _emoji_showing:
			_emoji_showing = false
			_emoji_active_count = maxi(0, _emoji_active_count - 1)
			var done_ms := Time.get_ticks_msec()
			_emoji_last_done_msec = done_ms
			_emoji_cooldown_until_msec = done_ms + randi_range(4000, 5000)
	)


func _hide_queue_emoji() -> void:
	if _emoji_tween != null and _emoji_tween.is_valid():
		_emoji_tween.kill()
		_emoji_tween = null
	if _emoji_sprite != null and is_instance_valid(_emoji_sprite):
		_emoji_sprite.visible = false
	if _emoji_showing:
		_emoji_showing = false
		_emoji_active_count = maxi(0, _emoji_active_count - 1)
		var done_ms := Time.get_ticks_msec()
		_emoji_last_done_msec = done_ms
		_emoji_cooldown_until_msec = done_ms + randi_range(4000, 5000)


static func prewarm_emoji_texture(index: int) -> void:
	if index >= 0 and index < EMOJI_MOODS.size():
		_get_emoji_texture(EMOJI_MOODS[index])


static func _get_emoji_texture(mood: String) -> ImageTexture:
	if _emoji_tex_cache.has(mood):
		return _emoji_tex_cache[mood]
	var w := 58
	var h := 58
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var light_dir := Vector2(-0.5, -0.75)

	# Pure expressive emoji face ONLY (zero white bubble, zero border, zero pointer tail)
	var face_col := Color("FFD43B")
	match mood:
		"frustrated": face_col = Color("FF7A3D")
		"annoyed": face_col = Color("FF5C43")
		"impatient": face_col = Color("FFC83D")
		"sweat": face_col = Color("FFDE4A")
	var fr := 23.0
	_raster_ellipse(img, cx, cy + 1.2, fr, fr, Color(0.0, 0.0, 0.0, 0.20))
	# Soft sphere-like shading with antialiased silhouette and warm rim.
	for iy in h:
		for ix in w:
			var n := Vector2((float(ix) + 0.5 - cx) / fr, (float(iy) + 0.5 - cy) / fr)
			var rr := n.length()
			if rr > 1.035:
				continue
			var depth := sqrt(maxf(0.0, 1.0 - rr * rr))
			var lit := clampf(0.45 + depth * 0.40 + n.dot(light_dir) * 0.32, 0.0, 1.0)
			var shade := face_col.darkened(0.25).lerp(face_col.lightened(0.32), lit)
			shade.a = clampf((1.02 - rr) * fr, 0.0, 1.0)
			_blend_pixel(img, ix, iy, shade)

	var dark := Color("2A1B14")
	var cheek := Color(0.98, 0.34, 0.30, 0.45)
	_raster_ellipse(img, cx - 11.5, cy + 3.8, 4.2, 2.8, cheek)
	_raster_ellipse(img, cx + 11.5, cy + 3.8, 4.2, 2.8, cheek)

	match mood:
		"sad":
			_raster_capsule(img, Vector2(cx - 13.0, cy - 6.5), Vector2(cx - 6.0, cy - 10.0), 1.7, dark)
			_raster_capsule(img, Vector2(cx + 6.0, cy - 10.0), Vector2(cx + 13.0, cy - 6.5), 1.7, dark)
			_raster_ellipse(img, cx - 8.2, cy - 2.0, 2.8, 3.2, dark)
			_raster_ellipse(img, cx + 8.2, cy - 2.0, 2.8, 3.2, dark)
			_raster_capsule(img, Vector2(cx - 7.0, cy + 11.0), Vector2(cx, cy + 7.0), 1.8, dark)
			_raster_capsule(img, Vector2(cx, cy + 7.0), Vector2(cx + 7.0, cy + 11.0), 1.8, dark)
			_raster_ellipse(img, cx - 11.2, cy + 6.8, 3.4, 4.9, Color("29B6F6"))
			_raster_ellipse(img, cx - 12.0, cy + 5.4, 1.3, 1.9, Color("E1F5FE"))
		"frustrated":
			_raster_capsule(img, Vector2(cx - 13.0, cy - 10.0), Vector2(cx - 4.2, cy - 5.2), 2.0, dark)
			_raster_capsule(img, Vector2(cx + 4.2, cy - 5.2), Vector2(cx + 13.0, cy - 10.0), 2.0, dark)
			_raster_capsule(img, Vector2(cx - 11.5, cy - 1.5), Vector2(cx - 4.8, cy - 2.6), 1.9, dark)
			_raster_capsule(img, Vector2(cx + 4.8, cy - 2.6), Vector2(cx + 11.5, cy - 1.5), 1.9, dark)
			_raster_capsule(img, Vector2(cx - 6.8, cy + 9.5), Vector2(cx + 6.8, cy + 9.5), 2.2, dark)
		"annoyed":
			_raster_capsule(img, Vector2(cx - 13.5, cy - 9.2), Vector2(cx - 4.2, cy - 4.8), 2.1, dark)
			_raster_capsule(img, Vector2(cx + 4.2, cy - 4.8), Vector2(cx + 13.5, cy - 9.2), 2.1, dark)
			_raster_ellipse(img, cx - 8.2, cy - 1.0, 3.0, 3.0, dark)
			_raster_ellipse(img, cx + 8.2, cy - 1.0, 3.0, 3.0, dark)
			_raster_capsule(img, Vector2(cx - 7.0, cy + 11.5), Vector2(cx, cy + 7.6), 2.1, dark)
			_raster_capsule(img, Vector2(cx, cy + 7.6), Vector2(cx + 7.0, cy + 11.5), 2.1, dark)
		"impatient":
			_raster_capsule(img, Vector2(cx - 13.0, cy - 7.0), Vector2(cx - 5.4, cy - 10.5), 1.7, dark)
			_raster_capsule(img, Vector2(cx + 5.4, cy - 10.5), Vector2(cx + 13.0, cy - 7.0), 1.7, dark)
			_raster_ellipse(img, cx - 8.2, cy - 2.0, 3.0, 3.4, dark)
			_raster_ellipse(img, cx + 8.2, cy - 2.0, 3.0, 3.4, dark)
			_raster_ellipse(img, cx, cy + 9.2, 6.0, 4.6, dark)
			_raster_ellipse(img, cx, cy + 10.4, 3.6, 2.4, Color("E53935"))
		_:
			_raster_capsule(img, Vector2(cx - 13.0, cy - 7.0), Vector2(cx - 6.0, cy - 9.8), 1.6, dark)
			_raster_capsule(img, Vector2(cx + 6.0, cy - 9.8), Vector2(cx + 13.0, cy - 7.0), 1.6, dark)
			_raster_ellipse(img, cx - 8.2, cy - 2.0, 2.8, 3.2, dark)
			_raster_ellipse(img, cx + 8.2, cy - 2.0, 2.8, 3.2, dark)
			_raster_capsule(img, Vector2(cx - 7.2, cy + 10.2), Vector2(cx - 2.2, cy + 7.8), 1.7, dark)
			_raster_capsule(img, Vector2(cx - 2.2, cy + 7.8), Vector2(cx + 2.2, cy + 10.0), 1.7, dark)
			_raster_capsule(img, Vector2(cx + 2.2, cy + 10.0), Vector2(cx + 7.2, cy + 7.8), 1.7, dark)
			_raster_ellipse(img, cx + 13.5, cy - 6.0, 3.5, 5.1, Color("29B6F6"))
			_raster_ellipse(img, cx + 12.8, cy - 7.4, 1.3, 1.9, Color("E1F5FE"))

	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_emoji_tex_cache[mood] = tex
	return tex


func set_movement_direction(tangent: Vector2) -> void:
	if tangent.length_squared() > 0.0001:
		_facing_dir = tangent.normalized()
	if absf(tangent.x) > 0.15:
		_facing_right = (tangent.x > 0.0)


func set_track_center(center_pos: Vector2) -> void:
	_track_center_pos = center_pos
	_has_track_center = true


func trigger_merge_blend(duration: float = 0.22) -> void:
	_merge_blend_timer = maxf(_merge_blend_timer, duration)


func set_boarding_pose(jump_px: float, scale_factor: float, boarding: bool = true) -> void:
	_is_boarding = boarding
	if boarding:
		_has_track_center = false
	_board_jump_px = jump_px
	_board_scale = scale_factor


func animate_jump(delay: float) -> void:
	if not is_inside_tree():
		return
	_is_boarding = true
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(_set_bdy, 0.0, -30.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(_set_bdy, -30.0, 3.0,  0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(_set_bdy, 3.0,  0.0,   0.04)
	tw.tween_method(_set_balpha, 1.0, 0.0, 0.10).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(queue_free)


func _set_bdy(v: float) -> void:
	_board_dy = v
	_board_jump_px = maxf(0.0, -v)
	if _visual_node != null and _render_2d:
		_visual_node.position.y = _bounce_y + _board_dy


func _set_balpha(v: float) -> void:
	modulate.a = v
	_board_scale = lerpf(0.35, 1.0, clampf(v, 0.0, 1.0))


func _process(delta: float) -> void:
	if _visual_node == null or not _render_2d:
		return
	# The walk cycle keeps running while the passenger walks to the bus. Bailing out
	# here used to freeze the stride/bounce/squash for the whole boarding walk, so 2D
	# passengers slid along the apron with a static pose (only the 3D stage played
	# the walk clip). The boarding jump is applied to _char_sprite and the entry
	# scale to this node, so the two compose without fighting each other.

	# Skip offscreen queued rows cleanly to avoid unnecessary CPU work
	if position.y < -850.0:
		return

	var cur := position
	_moved_dist = 0.0
	if _last_pos != Vector2.ZERO:
		_moved_dist = cur.distance_to(_last_pos)
	_last_pos = cur

	var is_moving: bool = (_moved_dist > 0.10) and not _is_waiting
	if is_moving:
		_anim_time += delta * WALK_FREQ
		var t: float = fmod(_anim_time + _phase_offset, 1.0) * TAU
		_bounce_y = -absf(sin(t)) * BOUNCE_AMP
		_stride_phase = sin(t)
		_scale_x = 1.0 - _stride_phase * SQUASH_AMP
		_scale_y = 1.0 + _stride_phase * SQUASH_AMP
	else:
		_idle_anim_time = fposmod(_idle_anim_time + delta * IDLE_FREQ, 1.0)
		_bounce_y = sin(_idle_anim_time * TAU + _phase_offset * TAU) * IDLE_AMP
		_stride_phase = 0.0
		_scale_x = 1.0
		_scale_y = 1.0

	_visual_node.position.y = _bounce_y
	_visual_node.scale = Vector2(_scale_x, _scale_y)
	var base_foot_y: float = (BODY_CY + 10.2) * 2.0
	_foot_l_sprite.position.y = base_foot_y + _stride_phase * STRIDE_AMP * 2.0
	_foot_r_sprite.position.y = base_foot_y - _stride_phase * STRIDE_AMP * 2.0


# ─────────────────────────────────────────────────────────────────────────────
# ONE-TIME SOFTWARE 2x SDF RASTERIZER (CACHED PER COLOR)
# ─────────────────────────────────────────────────────────────────────────────

static func _get_shadow_texture() -> ImageTexture:
	if _shadow_tex != null:
		return _shadow_tex
	var w := 56
	var h := 28
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	_raster_ellipse(img, cx + 1.0, cy + 1.0, SHADOW_RX * 2.3, SHADOW_RY * 2.3, Color(0.0, 0.0, 0.0, 0.16))
	_raster_ellipse(img, cx + 0.6, cy, SHADOW_RX * 1.64, SHADOW_RY * 1.60, Color(0.0, 0.0, 0.0, 0.24))
	_shadow_tex = ImageTexture.create_from_image(img)
	return _shadow_tex


static func _get_foot_texture(col_key: String, col: Color) -> ImageTexture:
	if _foot_tex_cache.has(col_key):
		return _foot_tex_cache[col_key]
	var w := 20
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	var light_dir := Vector2(-0.55, -0.75)
	_raster_limb(img, Vector2(cx, 7.0), Vector2(cx, 22.0), LEG_R * 2.0, col.darkened(0.08), light_dir)
	var tex := ImageTexture.create_from_image(img)
	_foot_tex_cache[col_key] = tex
	return tex


static func _get_body_texture(col_key: String, c: Color) -> ImageTexture:
	if _body_tex_cache.has(col_key):
		return _body_tex_cache[col_key]
	# 2x resolution sprite: 72 x 104, anchor (36, 62) corresponds to character (0, 0) shifted +10px for offset
	var w := 72
	var h := 104
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var origin := Vector2(36.0, 62.0)
	var light_dir := Vector2(-0.55, -0.75)
	var s := 2.0

	# Tucked arms
	_raster_limb(img,
		origin + Vector2(-BODY_RX * 0.85, BODY_CY - 4.4) * s,
		origin + Vector2(-BODY_RX * 1.18, BODY_CY - 4.4 + ARM_LEN) * s,
		ARM_R * s, c, light_dir)
	_raster_limb(img,
		origin + Vector2(BODY_RX * 0.85, BODY_CY - 4.4) * s,
		origin + Vector2(BODY_RX * 1.18, BODY_CY - 4.4 + ARM_LEN) * s,
		ARM_R * s, c.darkened(0.06), light_dir)

	# Matte 3D rounded torso (soft diffuse light only, no white specular highlight)
	var body_c := origin + Vector2(0.0, BODY_CY * s)
	var b_rx: float = BODY_RX * s
	var b_ry: float = BODY_RY * s
	_raster_ellipse(img, body_c.x, body_c.y, b_rx, b_ry, c.darkened(0.28))
	_raster_ellipse(img, body_c.x + light_dir.x * 1.05 * s, body_c.y + light_dir.y * 1.05 * s, b_rx * 0.90, b_ry * 0.88, c)
	var body_lit := c.lightened(0.08)
	body_lit.a = 0.65
	_raster_ellipse(img, body_c.x + light_dir.x * 2.2 * s, body_c.y + light_dir.y * 2.2 * s, b_rx * 0.65, b_ry * 0.62, body_lit)
	var chin_ao := c.darkened(0.36)
	chin_ao.a = 0.52
	_raster_ellipse(img, origin.x, origin.y + (BODY_CY - BODY_RY * 0.58) * s, b_rx * 0.68, 3.8 * s, chin_ao)

	# Matte 3D spherical head (gentle diffuse shading only, zero plastic highlight)
	var head_c := origin + Vector2(0.0, HEAD_CY * s)
	var hr: float = HEAD_R * s
	_raster_ellipse(img, head_c.x, head_c.y, hr, hr, c.darkened(0.30))
	_raster_ellipse(img, head_c.x + light_dir.x * 1.05 * s, head_c.y + light_dir.y * 1.05 * s, hr * 0.93, hr * 0.93, c)
	var head_lit := c.lightened(0.10)
	head_lit.a = 0.72
	_raster_ellipse(img, head_c.x + light_dir.x * 2.8 * s, head_c.y + light_dir.y * 2.8 * s, hr * 0.72, hr * 0.72, head_lit)

	var tex := ImageTexture.create_from_image(img)
	_body_tex_cache[col_key] = tex
	return tex


static func _blend_pixel(img: Image, x: int, y: int, src: Color) -> void:
	if src.a <= 0.001:
		return
	var dst := img.get_pixel(x, y)
	var sa := src.a
	var out_a := sa + dst.a * (1.0 - sa)
	if out_a <= 0.0001:
		return
	var r := (src.r * sa + dst.r * dst.a * (1.0 - sa)) / out_a
	var g := (src.g * sa + dst.g * dst.a * (1.0 - sa)) / out_a
	var b := (src.b * sa + dst.b * dst.a * (1.0 - sa)) / out_a
	img.set_pixel(x, y, Color(r, g, b, out_a))


static func _raster_ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := maxi(0, int(floor(cx - rx - 1.5)))
	var x1 := mini(w - 1, int(ceil(cx + rx + 1.5)))
	var y0 := maxi(0, int(floor(cy - ry - 1.5)))
	var y1 := mini(h - 1, int(ceil(cy + ry + 1.5)))
	var inv_rx := 1.0 / maxf(0.1, rx)
	var inv_ry := 1.0 / maxf(0.1, ry)
	var min_r := minf(rx, ry)
	for y in range(y0, y1 + 1):
		var dy := (float(y) + 0.5 - cy) * inv_ry
		for x in range(x0, x1 + 1):
			var dx := (float(x) + 0.5 - cx) * inv_rx
			var d := sqrt(dx * dx + dy * dy)
			var px_dist := (d - 1.0) * min_r
			if px_dist < 0.75:
				var aa := clampf(0.75 - px_dist, 0.0, 1.0)
				_blend_pixel(img, x, y, Color(col.r, col.g, col.b, col.a * aa))


static func _raster_capsule(img: Image, p0: Vector2, p1: Vector2, r: float, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := maxi(0, int(floor(minf(p0.x, p1.x) - r - 1.5)))
	var x1 := mini(w - 1, int(ceil(maxf(p0.x, p1.x) + r + 1.5)))
	var y0 := maxi(0, int(floor(minf(p0.y, p1.y) - r - 1.5)))
	var y1 := mini(h - 1, int(ceil(maxf(p0.y, p1.y) + r + 1.5)))
	var ab := p1 - p0
	var ab_sq := maxf(0.0001, ab.length_squared())
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var t := clampf((p - p0).dot(ab) / ab_sq, 0.0, 1.0)
			var dist := p.distance_to(p0 + ab * t) - r
			if dist < 0.75:
				var aa := clampf(0.75 - dist, 0.0, 1.0)
				_blend_pixel(img, x, y, Color(col.r, col.g, col.b, col.a * aa))


static func _raster_limb(img: Image, p0: Vector2, p1: Vector2, radius: float, col: Color, light_dir: Vector2) -> void:
	_raster_capsule(img, p0, p1, radius, col.darkened(0.28))
	_raster_capsule(img, p0 + light_dir * 0.9, p1 + light_dir * 0.9, radius * 0.82, col)
	var lit := col.lightened(0.16)
	lit.a = 0.65
	_raster_capsule(img, p0 + light_dir * 1.7, p1 + light_dir * 1.7, radius * 0.46, lit)

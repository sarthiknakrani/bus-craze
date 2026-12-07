class_name HomeBackgroundView
extends Control

## Static 3D Clay Island Diorama Backdrop for Bus Party Home Screen.
## Matches the Loading Screen backdrop (globe_loading_bg.png + azure sky gradient)
## with a matching GPU water-wave ripple effect restricted to the bottom water mask.

const BG_TEX_PATH := "res://assets/loading/globe_loading_bg.png"
const WATER_MASK_PATH := "res://assets/home/loading_water_mask.png"
const HeroRoadBusRigClass := preload("res://scripts/ui/hero_road_bus_rig.gd")
## Visual bottom shoreline UV on globe_loading_bg.png (island cliff meets ocean around 0.885).
const WATER_VISUAL_TOP_UV_Y := 0.885

const WATER_WAVE_SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D water_mask : filter_linear;
uniform float wave_progress = 0.0;
uniform float wave_strength = 0.0;
uniform vec2 wave_origin_uv = vec2(0.5, 0.88);
uniform vec2 wave_half_size = vec2(0.131, 0.056);
uniform float tex_aspect = 0.55814;

float pill_sdf(vec2 delta, vec2 half_sz) {
	float r_pill = min(half_sz.x, half_sz.y) * 0.96;
	vec2 b_in = max(half_sz - vec2(r_pill), vec2(0.0));
	vec2 q = abs(delta) - b_in;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r_pill;
}

float soft_ring(float d, float center, float half_w) {
	float t = clamp(1.0 - abs(d - center) / max(half_w, 0.001), 0.0, 1.0);
	return t * t * (3.0 - 2.0 * t);
}

void fragment() {
	vec4 base_col = texture(TEXTURE, UV, -0.60);
	float active = clamp(wave_strength, 0.0, 1.0);
	if (active <= 0.001) {
		COLOR = base_col;
	} else {
		float mask_raw = texture(water_mask, UV).r;
		// Strict bottom-water guard for globe_loading_bg.png: never touch island grass above shoreline
		float bottom_guard = smoothstep(0.835, 0.870, UV.y);
		float is_water = smoothstep(0.08, 0.88, mask_raw) * bottom_guard;
		if (is_water <= 0.001) {
			COLOR = base_col;
		} else {
			// Exact isotropic screen-space distance so waves expand parallel to the Play capsule contour
			vec2 delta = (UV - wave_origin_uv) * vec2(tex_aspect, 1.0);
			float d = pill_sdf(delta, wave_half_size);

			float wp = clamp(wave_progress, 0.0, 1.05);
			float onset = smoothstep(0.0, 0.08, wp);
			float outside_btn = smoothstep(-0.004, 0.008, d);
			float front_r = mix(0.002, 0.36, wp);
			vec2 grad_n = normalize(delta + vec2(0.0001));

			// Silky sculpted concentric capsule ripple bands matching Play button geometry
			float r1_center = front_r;
			float r1_band = soft_ring(d, r1_center, 0.025) * smoothstep(-0.006, 0.025, front_r);
			float r1_core = soft_ring(d, r1_center, 0.011) * smoothstep(-0.006, 0.025, front_r);

			float r2_center = front_r - 0.058;
			float r2_vis = smoothstep(0.03, 0.14, front_r);
			float r2_band = soft_ring(d, r2_center, 0.022) * r2_vis;
			float r2_core = soft_ring(d, r2_center, 0.009) * r2_vis;

			float r3_center = front_r - 0.112;
			float r3_vis = smoothstep(0.08, 0.22, front_r) * 0.68;
			float r3_band = soft_ring(d, r3_center, 0.019) * r3_vis;
			float r3_core = soft_ring(d, r3_center, 0.008) * r3_vis;

			float lip_shadow = (
				soft_ring(d, r1_center - 0.014, 0.018) * 0.55 +
				soft_ring(d, r2_center - 0.012, 0.015) * r2_vis * 0.40
			);
			float wake_glow = soft_ring(d, front_r * 0.58, 0.042) * (1.0 - smoothstep(0.02, 0.28, front_r)) * 0.18;

			float shore_soft = smoothstep(0.10, 0.76, mask_raw);
			float outer_fade = (1.0 - smoothstep(0.11, 0.34, max(d, 0.0))) * is_water * shore_soft * active * onset * outside_btn;
			float clay_rim = clamp(0.68 - 0.36 * grad_n.y, 0.38, 1.0);

			float ring_sum = clamp(r1_band + r2_band * 0.78 + r3_band * 0.55, 0.0, 1.0);
			float core_sum = clamp(r1_core + r2_core * 0.72 + r3_core * 0.45, 0.0, 1.0);
			vec2 bounce_uv = clamp(UV - vec2(0.0, 0.0034 * ring_sum * outer_fade), vec2(0.001), vec2(0.999));
			vec3 water_col = texture(TEXTURE, bounce_uv, -0.60).rgb;

			water_col = mix(water_col, vec3(0.05, 0.39, 0.80), clamp(lip_shadow * 0.40 * outer_fade, 0.0, 0.40));
			water_col = mix(water_col, vec3(0.28, 0.86, 1.00), clamp((ring_sum * 0.70 + wake_glow) * outer_fade, 0.0, 0.75));
			water_col = mix(water_col, vec3(0.92, 0.99, 1.00), clamp(core_sum * 0.76 * clay_rim * outer_fade, 0.0, 0.78));

			COLOR = vec4(mix(base_col.rgb, water_col, outer_fade), base_col.a);
		}
	}
}
"""

const IDLE_CRISP_SHADER_CODE := """
shader_type canvas_item;

uniform float edge_fade_x = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV, -0.60);
	if (edge_fade_x > 0.001) {
		float side = min(UV.x, 1.0 - UV.x);
		c.a *= smoothstep(0.0, edge_fade_x, side);
	}
	COLOR = c;
}
"""

var _sky_fade: TextureRect
var _bg_rect: TextureRect
var _hero_road_bus: HeroRoadBusRigClass = null
var defer_hero_build := false
var _wave_mat: ShaderMaterial = null
var _idle_crisp_mat: ShaderMaterial = null
var _wave_tween: Tween = null


func _init() -> void:
	name = "CoastalBuildings"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_process(true)
	_sky_fade = TextureRect.new()
	_sky_fade.name = "SkyBaseFallback"
	_sky_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sky_fade.stretch_mode = TextureRect.STRETCH_SCALE
	_sky_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.50, 0.72, 0.85, 1.0])
	grad.colors = PackedColorArray([
		Color("139EFF"), Color("42C7FF"), Color("DABFE5"),
		Color("F3E3CB"), Color("16A4C4"), Color("006FBD")
	])
	var gtex := GradientTexture2D.new()
	gtex.width = 4
	gtex.height = 128
	gtex.fill_from = Vector2(0.0, 0.0)
	gtex.fill_to = Vector2(0.0, 1.0)
	gtex.gradient = grad
	_sky_fade.texture = gtex
	add_child(_sky_fade)

	_bg_rect = TextureRect.new()
	_bg_rect.name = "StaticHomeGlobeArt"
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_TEX_PATH):
		_bg_rect.texture = load(BG_TEX_PATH) as Texture2D
	add_child(_bg_rect)
	_setup_water_shader()

	if not defer_hero_build:
		_hero_road_bus = HeroRoadBusRigClass.new()
		_hero_road_bus.use_live_3d = true
		add_child(_hero_road_bus)
		_hero_road_bus.build()
		_hero_road_bus.set_preview_state(3.6, true)

	resized.connect(_on_resized)
	_on_resized()


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if _hero_road_bus != null and is_instance_valid(_hero_road_bus):
		_hero_road_bus.advance(dt, _hero_road_bus.bus_drive_time, 1.0, 1.0, true)


# Keep both island backgrounds below the same live coach. Blend the old
# art out rather than replacing the whole screen at the handoff.
func blend_loading_background(art:TextureRect)->void:
	if not is_instance_valid(art):return
	art.reparent(self,false)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art.name="LoadingToHomeBlend"
	art.modulate.a=1.0
	var tw:=create_tween()
	tw.tween_property(art,"modulate:a",0.0,0.66).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(art.queue_free)

func adopt_hero_bus(rig:HeroRoadBusRigClass)->void:
	if not is_instance_valid(rig): return
	if is_instance_valid(_hero_road_bus) and _hero_road_bus!=rig:
		_hero_road_bus.queue_free()
	rig.reparent(self,false)
	_hero_road_bus=rig
	rig.fit_to_host(size)
	rig.visible=true

func sync_hero_bus_from(other_rig: HeroRoadBusRigClass) -> void:
	if _hero_road_bus != null and is_instance_valid(_hero_road_bus) and other_rig != null and is_instance_valid(other_rig):
		_hero_road_bus.copy_state_from(other_rig)


func _on_resized() -> void:
	if _bg_rect == null:
		return
	var host_sz := size
	if (host_sz.x <= 0.0 or host_sz.y <= 0.0) and get_viewport() != null:
		host_sz = get_viewport().get_visible_rect().size
	var is_landscape := host_sz.x > host_sz.y * 1.05 and host_sz.y > 0.0
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if is_landscape else TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if _idle_crisp_mat != null:
		_idle_crisp_mat.set_shader_parameter("edge_fade_x", 0.14 if is_landscape else 0.0)
	if _hero_road_bus != null and is_instance_valid(_hero_road_bus):
		_hero_road_bus.fit_to_host(host_sz)


func _setup_water_shader() -> void:
	if _bg_rect == null:
		return
	var idle_sh := Shader.new()
	idle_sh.code = IDLE_CRISP_SHADER_CODE
	_idle_crisp_mat = ShaderMaterial.new()
	_idle_crisp_mat.shader = idle_sh
	_idle_crisp_mat.set_shader_parameter("edge_fade_x", 0.0)
	_bg_rect.material = _idle_crisp_mat

	if not ResourceLoader.exists(WATER_MASK_PATH):
		return
	var mask_tex := load(WATER_MASK_PATH) as Texture2D
	if mask_tex == null:
		return
	var sh := Shader.new()
	sh.code = WATER_WAVE_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("water_mask", mask_tex)
	mat.set_shader_parameter("wave_progress", 0.0)
	mat.set_shader_parameter("wave_strength", 0.0)
	mat.set_shader_parameter("wave_origin_uv", Vector2(0.5, 0.88))
	mat.set_shader_parameter("wave_half_size", Vector2(0.134, 0.058))
	var t_sz := _bg_rect.texture.get_size() if _bg_rect.texture != null else Vector2(768.0, 1376.0)
	mat.set_shader_parameter("tex_aspect", t_sz.x / maxf(t_sz.y, 1.0))
	_wave_mat = mat

	# Tiny 2x2 prewarm pixel so mobile GLES compiles WATER_WAVE_SHADER_CODE at setup (zero tap hitch)
	var prewarm := ColorRect.new()
	prewarm.name = "WaveShaderPrewarm"
	prewarm.size = Vector2(2.0, 2.0)
	prewarm.modulate.a = 0.01
	prewarm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prewarm.material = mat
	prewarm.tree_entered.connect(func():
		var st := get_tree()
		if st != null:
			st.create_timer(0.1).timeout.connect(func():
				if is_instance_valid(prewarm):
					prewarm.queue_free()
			)
	, CONNECT_ONE_SHOT)
	add_child(prewarm)


## Returns (water_top_y, water_bottom_y) in local screen coordinates for the
## bottom ocean region under the coastal island across STRETCH_KEEP_ASPECT_COVERED or CENTERED landscape.
func get_bottom_water_bounds(host_sz: Vector2) -> Vector2:
	if host_sz.x <= 0.0 or host_sz.y <= 0.0:
		return Vector2(0.0, 0.0)
	var tex_sz := Vector2(1536.0, 2752.0)
	if _bg_rect != null and _bg_rect.texture != null:
		var t := _bg_rect.texture.get_size()
		if t.x > 0.0 and t.y > 0.0:
			tex_sz = t
	var is_landscape := host_sz.x > host_sz.y * 1.05
	var cov_scale := minf(host_sz.x / tex_sz.x, host_sz.y / tex_sz.y) if is_landscape else maxf(host_sz.x / tex_sz.x, host_sz.y / tex_sz.y)
	var rendered_h := tex_sz.y * cov_scale
	var offset_y := (host_sz.y - rendered_h) * 0.5
	var water_top_y := clampf(offset_y + WATER_VISUAL_TOP_UV_Y * rendered_h, 0.0, host_sz.y)
	return Vector2(water_top_y, host_sz.y)


func play_water_wave(origin_local_pos: Vector2, duration: float = 0.58, origin_local_size: Vector2 = Vector2(225.0, 98.0)) -> void:
	if _wave_mat == null or _bg_rect == null:
		return
	_bg_rect.material = _wave_mat
	var host_sz := size
	var tex_sz := _bg_rect.texture.get_size() if _bg_rect.texture != null else Vector2(1536.0, 2752.0)
	if host_sz.x > 0.0 and host_sz.y > 0.0 and tex_sz.x > 0.0 and tex_sz.y > 0.0:
		var is_landscape := host_sz.x > host_sz.y * 1.05
		var cov_scale := minf(host_sz.x / tex_sz.x, host_sz.y / tex_sz.y) if is_landscape else maxf(host_sz.x / tex_sz.x, host_sz.y / tex_sz.y)
		var rendered := tex_sz * cov_scale
		var offset := (host_sz - rendered) * 0.5
		var uv := (origin_local_pos - offset) / rendered
		var tex_aspect := tex_sz.x / tex_sz.y
		var half_uv := (origin_local_size * 0.5) / rendered
		_wave_mat.set_shader_parameter("wave_origin_uv", uv.clamp(Vector2(0.05, 0.05), Vector2(0.95, 0.98)))
		_wave_mat.set_shader_parameter("wave_half_size", Vector2(clampf(half_uv.x * tex_aspect * 0.985, 0.04, 0.35), clampf(half_uv.y * 0.965, 0.02, 0.20)))
		_wave_mat.set_shader_parameter("tex_aspect", tex_aspect)

	if _wave_tween != null and _wave_tween.is_valid():
		_wave_tween.kill()

	_wave_mat.set_shader_parameter("wave_progress", 0.0)
	_wave_mat.set_shader_parameter("wave_strength", 1.0)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float):
		if _wave_mat != null:
			_wave_mat.set_shader_parameter("wave_progress", v)
	, 0.0, 1.02, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(s_val: float):
		if _wave_mat != null:
			_wave_mat.set_shader_parameter("wave_strength", s_val)
	, 1.0, 0.0, duration * 0.35).set_delay(duration * 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(func():
		if is_instance_valid(_bg_rect) and _idle_crisp_mat != null:
			_bg_rect.material = _idle_crisp_mat
	)
	_wave_tween = tw

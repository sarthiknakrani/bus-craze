shader_type canvas_item;

// The original bus, driver and glass are independent textures sampled
// in the same warped UV space, so the cabin never drifts during animation.
uniform sampler2D cabin_driver : source_color, filter_linear, repeat_disable;
uniform sampler2D cabin_glass : source_color, filter_linear, repeat_disable;
uniform sampler2D cabin_wheel_replacement : source_color, filter_linear, repeat_disable;
uniform vec4 cabin_rect = vec4(0.3564814815, 0.5054347826, 0.1481481481, 0.2065217391);
uniform float yaw_tilt = 0.0;
uniform float pitch_tilt = 0.0;
uniform float glint_phase = 0.0;
uniform float motion_mix = 0.0;

void fragment() {
	vec2 center = vec2(0.56, 0.84);
	vec2 d = UV - center;
	float persp_scale = 1.0 + d.y * (pitch_tilt * 0.016) + d.x * (yaw_tilt * 0.012);
	float top_lean = (center.y - UV.y) * (yaw_tilt * 0.008) * motion_mix;
	vec2 w_uv = vec2(center.x + d.x / max(0.94, persp_scale) + top_lean, center.y + d.y / max(0.94, persp_scale));

	vec4 tex = vec4(0.0);
	if (w_uv.x >= 0.001 && w_uv.x <= 0.999 && w_uv.y >= 0.001 && w_uv.y <= 0.999) {
		tex = texture(TEXTURE, w_uv);
	}

	vec3 col = tex.rgb;
	vec2 cabin_uv = (w_uv - cabin_rect.xy) / cabin_rect.zw;
	if (cabin_uv.x >= 0.0 && cabin_uv.x <= 1.0 && cabin_uv.y >= 0.0 && cabin_uv.y <= 1.0) {
		// Remove the old unoccupied steering wheel before drawing the
		// driver. His hands and steering rim are one coherent assembly.
		vec4 replacement = texture(cabin_wheel_replacement, cabin_uv);
		vec3 cabin_base = mix(tex.rgb, replacement.rgb, replacement.a);
		// A restrained steering gesture follows the same bus yaw signal.
		// Rotate only the lower arm/wheel region, with the upper body fixed.
		vec2 pivot = vec2(0.525, 0.779);
		vec2 pixel_offset = (cabin_uv - pivot) * vec2(160.0, 190.0);
		float steering = clamp(yaw_tilt * 0.065, -0.045, 0.045) * motion_mix;
		float influence = smoothstep(0.56, 0.72, cabin_uv.y);
		float a = steering * influence;
		vec2 rotated = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * pixel_offset;
		vec2 driver_uv = pivot + rotated / vec2(160.0, 190.0);
		vec4 driver = texture(cabin_driver, driver_uv);
		vec4 glass = texture(cabin_glass, cabin_uv);
		// The windshield and dash remain fixed in the bus coordinate system.
		col = mix(cabin_base, mix(driver.rgb, glass.rgb, glass.a), driver.a);
	}
	float max_c = max(max(col.r, col.g), col.b);
	float min_c = min(min(col.r, col.g), col.b);
	float sat = max_c - min_c;
	float lum = 0.299 * col.r + 0.587 * col.g + 0.114 * col.b;

	float is_glass = smoothstep(0.06, 0.16, col.b - col.r) * smoothstep(0.40, 0.65, lum)
		* smoothstep(0.18, 0.24, w_uv.x) * (1.0 - smoothstep(0.55, 0.62, w_uv.x))
		* smoothstep(0.40, 0.46, w_uv.y) * (1.0 - smoothstep(0.70, 0.76, w_uv.y));
	float is_chrome = (1.0 - smoothstep(0.12, 0.24, sat)) * smoothstep(0.45, 0.72, lum)
		* smoothstep(0.18, 0.24, w_uv.x) * (1.0 - smoothstep(0.62, 0.70, w_uv.x))
		* smoothstep(0.60, 0.72, w_uv.y);

	float sweep_coord = (w_uv.x * 1.15 + w_uv.y * 0.55) - glint_phase;
	float band = sweep_coord * 9.5;
	float glint = exp(-(band * band)) * motion_mix;
	col += vec3(0.22, 0.26, 0.30) * glint * is_glass;
	col += vec3(0.18, 0.19, 0.21) * glint * is_chrome;

	float sun_wrap = clamp(0.03 * yaw_tilt * (0.6 - w_uv.x), -0.04, 0.04) * motion_mix;
	col = clamp(col + vec3(sun_wrap, sun_wrap * 0.75, sun_wrap * 0.35), 0.0, 1.0);

	COLOR = vec4(col, tex.a * COLOR.a);
}

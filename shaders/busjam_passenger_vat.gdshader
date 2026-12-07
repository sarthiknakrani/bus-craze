shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, fog_disabled;
uniform sampler2D pose_positions : filter_nearest, repeat_disable;
uniform sampler2D pose_normals : filter_nearest, repeat_disable;
uniform int pose_width = 2048;
uniform int pose_frames = 24;
uniform vec4 albedo_color : source_color = vec4(1.0);
varying float local_height;
void vertex() {
	// Waiting passengers use the actual neutral pose without any VAT fetch.
	float blend = clamp(INSTANCE_CUSTOM.g,0.0,1.0);
	// The baked UV mask marks animated arms, legs and their soft joint transitions.
	// Locked torso and head vertices use their exact rest geometry, without VAT sampling.
	if (blend > 0.001 && UV.x > 0.001) {
		int x = VERTEX_ID % pose_width;
		int row = VERTEX_ID / pose_width;
		int rows = textureSize(pose_positions,0).y/(pose_frames+1);
		float phase = fract(INSTANCE_CUSTOM.r)*float(pose_frames);
		int f0 = int(floor(phase));
		int f1 = (f0+1)%pose_frames;
		ivec2 p0 = ivec2(x,(f0+1)*rows+row);
		ivec2 p1 = ivec2(x,(f1+1)*rows+row);
		vec3 moving = mix(texelFetch(pose_positions,p0,0).xyz,texelFetch(pose_positions,p1,0).xyz,fract(phase));
		vec3 n = mix(texelFetch(pose_normals,p0,0).xyz,texelFetch(pose_normals,p1,0).xyz,fract(phase));
		VERTEX=mix(VERTEX,moving,blend);
		NORMAL=normalize(mix(NORMAL,n,blend));
	}
	local_height=VERTEX.y;
}
void fragment() {
	float ao=mix(0.76,1.05,smoothstep(0.0,0.95,local_height));
	float rim=pow(1.0-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.0,1.0),2.0);
	ALBEDO=albedo_color.rgb*ao*(1.0-0.12*rim);
	ROUGHNESS=0.55;
	SPECULAR=0.27;
}

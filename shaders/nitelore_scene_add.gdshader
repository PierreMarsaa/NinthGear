shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform vec3 u_fog_color = vec3(0.10, 0.06, 0.18);
uniform float u_fog_start = 80.0;
uniform float u_fog_end = 760.0;
uniform vec3 u_tint = vec3(1.0, 1.0, 1.0);
uniform float u_alpha = 0.72;
uniform float u_emi_boost = 0.30;

varying float v_dist;
varying float v_emi;

vec3 srgb_to_linear_exact(vec3 c) {
	vec3 clamped = max(c, vec3(0.0));
	vec3 lo = clamped / 12.92;
	vec3 hi = pow((clamped + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), clamped));
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_dist = length(CAMERA_POSITION_WORLD - wp.xyz);
	v_emi = UV.x;
}

void fragment() {
	float emi = clamp(v_emi, 0.0, 1.0);
	float bloom_mask = smoothstep(0.45, 0.95, emi) * (0.85 + u_emi_boost * 0.4);

	vec3 base_col = COLOR.rgb * (1.12 + u_emi_boost) * u_tint;
	float fog_lin = clamp((v_dist - u_fog_start) / max(1.0, u_fog_end - u_fog_start), 0.0, 1.0);
	float fog_t = fog_lin * fog_lin * (3.0 - 2.0 * fog_lin);
	float dist_fade = 1.0 - fog_t * (0.78 - bloom_mask * 0.22);
	vec3 final_col = base_col * max(0.0, dist_fade);
	float final_bloom = bloom_mask * (1.0 - fog_t * 0.65);

	vec3 lin = srgb_to_linear_exact(clamp(final_col, vec3(0.0), vec3(1.6)));
	ALBEDO = lin * (1.0 + final_bloom * 1.10);
	ALPHA = u_alpha;
}

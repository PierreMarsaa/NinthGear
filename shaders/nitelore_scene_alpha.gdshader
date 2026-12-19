shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec3 u_fog_color = vec3(0.10, 0.06, 0.18);
uniform float u_fog_start = 80.0;
uniform float u_fog_end = 760.0;
uniform vec3 u_tint = vec3(1.0, 1.0, 1.0);
uniform float u_alpha = 0.26;

varying float v_dist;

vec3 web_aces(vec3 col) {
	return (col * (2.51 * col + 0.03)) / (col * (2.43 * col + 0.59) + 0.14);
}

vec3 srgb_to_linear_exact(vec3 c) {
	vec3 clamped = max(c, vec3(0.0));
	vec3 lo = clamped / 12.92;
	vec3 hi = pow((clamped + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), clamped));
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_dist = length(CAMERA_POSITION_WORLD - wp.xyz);
}

void fragment() {
	vec3 base_col = COLOR.rgb * u_tint;
	float fog_lin = clamp((v_dist - u_fog_start) / max(1.0, u_fog_end - u_fog_start), 0.0, 1.0);
	float fog_t = fog_lin * fog_lin * (3.0 - 2.0 * fog_lin);
	vec3 col = mix(base_col, u_fog_color, fog_t);
	ALBEDO = min(srgb_to_linear_exact(web_aces(col)), vec3(0.98));
	ALPHA = u_alpha;
}

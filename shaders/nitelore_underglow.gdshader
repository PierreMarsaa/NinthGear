shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform vec3 u_color = vec3(0.10, 0.95, 1.00);
uniform float u_intensity = 0.68;

vec3 srgb_to_linear_exact(vec3 c) {
	vec3 clamped = max(c, vec3(0.0));
	vec3 lo = clamped / 12.92;
	vec3 hi = pow((clamped + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), clamped));
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float falloff = pow(clamp(1.0 - d, 0.0, 1.0), 2.1);
	float core = exp(-d * d * 5.0) * 0.65;
	float a = clamp((falloff * 0.65 + core) * u_intensity, 0.0, 1.0);
	ALBEDO = srgb_to_linear_exact(u_color) * 1.15;
	ALPHA = a;
}

shader_type canvas_item;

uniform float u_opacity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 d = UV - vec2(0.5);
	float r = length(d) * 1.41421356;
	float t1 = clamp((r - 0.52) / 0.33, 0.0, 1.0);
	float t2 = clamp((r - 0.85) / 0.15, 0.0, 1.0);
	vec3 col = mix(vec3(0.098, 0.949, 1.0), vec3(1.0, 0.180, 0.780), t2);
	float alpha = mix(t1 * 0.24, 0.42, t2) * u_opacity;
	COLOR = vec4(col, alpha);
}

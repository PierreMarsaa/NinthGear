shader_type canvas_item;

uniform float u_height = 90.0;

varying float v_y;

void vertex() {
	v_y = VERTEX.y;
}

void fragment() {
	float t = clamp(v_y / max(1.0, u_height), 0.0, 1.0);
	vec3 c0 = vec3(1.0, 1.0, 1.0);
	vec3 c1 = vec3(0.498, 0.973, 1.0);
	vec3 c2 = vec3(1.0, 0.294, 0.831);
	vec3 grad = t < 0.60
		? mix(c0, c1, clamp((t - 0.10) / 0.50, 0.0, 1.0))
		: mix(c1, c2, clamp((t - 0.60) / 0.40, 0.0, 1.0));
	COLOR = vec4(grad, COLOR.a);
}

shader_type canvas_item;

uniform float u_boost = 0.0;

void fragment() {
	vec2 dc = UV - 0.5;
	float vig = clamp(1.0 - dot(dc, dc) * (0.48 + u_boost * 0.22), 0.55, 1.0);
	COLOR = vec4(0.0, 0.0, 0.0, 1.0 - vig);
}

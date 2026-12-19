shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform vec4 u_tint_a = vec4(0.043, 0.031, 0.110, 0.78);
uniform vec4 u_tint_b = vec4(0.043, 0.031, 0.110, 0.78);
uniform float u_grad_mix = 0.0;
uniform float u_blur_lod = 2.0;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * (1.5 + u_blur_lod * 1.4);
	vec3 bg = textureLod(SCREEN_TEXTURE, SCREEN_UV, u_blur_lod).rgb * 0.28;
	bg += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(px.x, 0.0), u_blur_lod).rgb * 0.18;
	bg += textureLod(SCREEN_TEXTURE, SCREEN_UV - vec2(px.x, 0.0), u_blur_lod).rgb * 0.18;
	bg += textureLod(SCREEN_TEXTURE, SCREEN_UV + vec2(0.0, px.y), u_blur_lod).rgb * 0.18;
	bg += textureLod(SCREEN_TEXTURE, SCREEN_UV - vec2(0.0, px.y), u_blur_lod).rgb * 0.18;

	float g_t = clamp((UV.x * 0.75 + UV.y * 0.25), 0.0, 1.0) * u_grad_mix;
	vec4 tint = mix(u_tint_a, u_tint_b, g_t);
	vec3 col = mix(bg, tint.rgb, tint.a);
	COLOR = vec4(col, 1.0);
}

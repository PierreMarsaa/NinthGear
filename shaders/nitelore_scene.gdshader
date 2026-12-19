shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 u_light_dir = vec3(0.35, 0.85, 0.38);
uniform vec3 u_fog_color = vec3(0.10, 0.06, 0.18);
uniform float u_fog_start = 80.0;
uniform float u_fog_end = 760.0;
uniform vec3 u_tint = vec3(1.0, 1.0, 1.0);
uniform float u_emi_boost = 0.0;
uniform vec3 u_win_a = vec3(0.25, 0.92, 1.00);
uniform vec3 u_win_b = vec3(1.00, 0.42, 0.82);
uniform vec3 u_win_c = vec3(1.00, 0.86, 0.48);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec3 v_view_dir;
varying float v_dist;
varying float v_emi;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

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
	v_world_pos = wp.xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - wp.xyz;
	v_dist = length(to_cam);
	v_view_dir = to_cam / max(0.001, v_dist);
	v_emi = UV.x;
}

void fragment() {
	vec3 n = normalize(v_world_norm);
	vec3 v = normalize(v_view_dir);
	vec3 light_dir = normalize(u_light_dir);
	vec3 v_col = COLOR.rgb;
	vec3 fog_col = u_fog_color;
	vec3 tint = u_tint;

	vec3 base_col = v_col;
	float emi = clamp(v_emi, 0.0, 1.0);
	float bloom_mask = 0.0;

	if (v_emi < -0.5) {
		// Architectural skyscraper facade with delicate lit window grid
		float ndl = max(dot(n, light_dir), 0.0);
		base_col = v_col * (0.48 + 0.42 * ndl + 0.16 * max(n.y, 0.0));
		if (abs(n.y) < 0.35) {
			float horiz = abs(n.x) > abs(n.z) ? v_world_pos.z : v_world_pos.x;
			vec2 grid = vec2(horiz * 0.54, v_world_pos.y * 0.44);
			vec2 cell = floor(grid);
			vec2 uv = fract(grid);
			float pane = step(0.24, uv.x) * step(uv.x, 0.76) * step(0.30, uv.y) * step(uv.y, 0.72);
			float h = hash21(cell + floor(v_world_pos.xz * 0.025));
			float lit_chance = step(0.71, h);
			float floor_band = step(0.91, hash21(vec2(cell.y, floor(v_world_pos.x * 0.04))));
			float is_lit = pane * max(lit_chance, floor_band * 0.75);
			if (is_lit > 0.1) {
				vec3 w_pick = h > 0.90 ? u_win_b : (h > 0.79 ? u_win_a : u_win_c);
				vec3 w_col = w_pick * 0.95;
				base_col = mix(base_col, w_col, is_lit);
				bloom_mask = is_lit * 0.42;
			}
		}
	} else {
		float ndl = max(dot(n, light_dir), 0.0);
		float back_l = max(dot(n, normalize(vec3(-light_dir.x, 0.4, -light_dir.z))), 0.0);
		vec3 half_v = normalize(light_dir + v);
		float spec = pow(max(dot(n, half_v), 0.0), 28.0) * (1.0 - emi) * 0.26;
		float rim = pow(max(0.0, 1.0 - abs(dot(n, v))), 3.0) * (1.0 - emi) * 0.22;
		float hemi = 0.36 + 0.28 * max(n.y, 0.0) + 0.52 * ndl + 0.18 * back_l;
		vec3 lit = v_col * hemi + vec3(0.45, 0.62, 0.95) * (spec + rim);
		vec3 glow = v_col * (1.12 + u_emi_boost);
		base_col = mix(lit, glow, emi) * tint;
		bloom_mask = smoothstep(0.45, 0.95, emi) * (0.85 + u_emi_boost * 0.4);
	}

	float fog_lin = clamp((v_dist - u_fog_start) / max(1.0, u_fog_end - u_fog_start), 0.0, 1.0);
	float fog_t = fog_lin * fog_lin * (3.0 - 2.0 * fog_lin);
	float emi_fog = fog_t * (1.0 - bloom_mask * 0.32);
	vec3 final_col = mix(base_col, fog_col, emi_fog);
	float final_bloom = bloom_mask * (1.0 - fog_t * 0.65);

	if (final_bloom <= 0.02) {
		ALBEDO = min(srgb_to_linear_exact(web_aces(final_col)), vec3(0.98));
	} else {
		vec3 core = final_col * (1.0 + final_bloom * 0.65);
		float lum = max(core.r, max(core.g, core.b));
		if (lum > 1.05) {
			core = mix(core, vec3(1.0), clamp((lum - 1.05) * 0.32, 0.0, 0.45));
		}
		ALBEDO = srgb_to_linear_exact(web_aces(core)) + srgb_to_linear_exact(clamp(final_col, vec3(0.0), vec3(1.5))) * final_bloom * 1.45;
	}
}

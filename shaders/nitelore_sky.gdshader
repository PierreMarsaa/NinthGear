shader_type sky;

uniform vec3 u_sky_top = vec3(0.015, 0.012, 0.055);
uniform vec3 u_horizon = vec3(0.14, 0.09, 0.24);
uniform vec3 u_mist = vec3(0.22, 0.14, 0.38);
uniform float u_yaw = 0.0;
uniform float u_pitch = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

void sky() {
	vec2 v_uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y);

	vec3 sky_top = u_sky_top;
	vec3 horizon = u_horizon;
	vec3 mist = u_mist;

	// Exact SKY_FS from js/renderer3d.js:43-74
	float h = clamp(v_uv.y - u_pitch * 0.35, 0.0, 1.0);
	float sky_t = pow(clamp((h - 0.34) / 0.66, 0.0, 1.0), 0.72);
	vec3 col = mix(horizon, sky_top, sky_t);

	// Soft misty atmospheric horizon glow band
	float haze_band = exp(-abs(h - 0.41) * 9.5);
	col += mist * haze_band * 0.32;

	// Subtle lower valley mist fade below horizon
	float below = smoothstep(0.42, 0.14, h);
	col = mix(col, horizon * 0.65 + mist * 0.25, below * 0.55);

	// Subtle distant twilight glow dome on one side of sky
	float glow_x = mod(u_yaw * 0.22 + 0.68, 1.0);
	float glow_d = length(vec2((v_uv.x - glow_x) * 1.4, (h - 0.45) * 1.8));
	col += mist * exp(-glow_d * 3.4) * 0.24;

	// Delicate pinpoint stars in upper twilight sky
	if (h > 0.45) {
		vec2 star_uv = vec2(v_uv.x * 135.0 + u_yaw * 36.0, v_uv.y * 78.0);
		vec2 cell = floor(star_uv);
		vec2 local = fract(star_uv) - 0.5;
		float rnd = hash21(cell);
		if (rnd > 0.972) {
			vec2 jit = vec2(hash21(cell + 19.1) - 0.5, hash21(cell + 73.7) - 0.5) * 0.52;
			float d = length(local - jit);
			float star = smoothstep(0.14, 0.02, d);
			float tw = 0.65 + 0.35 * sin(TIME * 2.4 + rnd * 120.0);
			float fade = smoothstep(0.45, 0.75, h);
			col += vec3(0.86, 0.91, 1.0) * star * tw * fade * 0.85;
		}
	}

	// Match WebGL ACES curve in sRGB space and keep sky strictly below HDR bloom threshold
	COLOR = min(srgb_to_linear_exact(web_aces(col)), vec3(0.96));
}

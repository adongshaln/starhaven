shader_type canvas_item;
render_mode blend_mix;

uniform float time_sec = 0.0;
uniform float pink_mix : hint_range(0.0, 1.0) = 0.0;
uniform float burst_amount : hint_range(0.0, 1.0) = 0.0;
uniform float speedlines : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = uv - vec2(0.5, 0.46);
	vec2 aspect_c = vec2(centered.x * 1.6, centered.y);
	float dist = length(aspect_c);
	float angle = atan(aspect_c.y, aspect_c.x);

	// Palette: Starhaven Azure-Gold (blue) vs Blue Archive Iridescent Sakura-Violet (pink)
	vec3 col_blue_a = vec3(0.32, 0.78, 1.00);
	vec3 col_blue_b = vec3(1.00, 0.94, 0.72);
	vec3 col_pink_a = vec3(1.00, 0.46, 0.80);
	vec3 col_pink_b = vec3(0.68, 0.54, 1.00);
	vec3 col_prism = vec3(0.56, 0.94, 1.00);

	vec3 primary = mix(col_blue_a, col_pink_a, pink_mix);
	vec3 secondary = mix(col_blue_b, col_pink_b, pink_mix);

	// 1) Rotating soft radial sunburst / aurora rays
	float ray_a = pow(0.5 + 0.5 * sin(angle * 10.0 + time_sec * 0.65), 4.0);
	float ray_b = pow(0.5 + 0.5 * cos(angle * 16.0 - time_sec * 0.90), 6.0);
	float radial_mask = smoothstep(0.06, 0.45, dist) * (1.0 - smoothstep(0.55, 1.15, dist));
	float ray_strength = (ray_a * 0.22 + ray_b * 0.16) * radial_mask * (0.55 + burst_amount * 1.45);
	vec3 ray_col = mix(primary, secondary, 0.5 + 0.5 * sin(angle * 3.0 - time_sec));
	if (pink_mix > 0.05) {
		float rainbow = 0.5 + 0.5 * sin(angle * 4.0 + time_sec * 1.8);
		ray_col = mix(ray_col, col_prism, rainbow * 0.35 * pink_mix);
	}

	// 2) Crisp diagonal Blue Archive anime light streaks
	float diag = uv.x * 0.78 + uv.y * 0.62;
	float streak1 = smoothstep(0.955, 0.995, sin(diag * 42.0 - time_sec * 2.4));
	float streak2 = smoothstep(0.975, 0.998, sin(diag * 76.0 - time_sec * 3.8 + 1.7));
	float streak_edge = smoothstep(0.18, 0.58, dist);
	float streak_v = (streak1 * 0.26 + streak2 * 0.20) * speedlines * streak_edge;

	// 3) Expanding concentric halo shockwave ring on sign burst / blue->pink flip
	float ring_r = burst_amount * 0.95;
	float ring_w = 0.035 + burst_amount * 0.04;
	float ring_main = exp(-pow((dist - ring_r) / ring_w, 2.0)) * sin(burst_amount * 3.14159);
	float ring_chroma_r = exp(-pow((dist - (ring_r + 0.018)) / ring_w, 2.0)) * sin(burst_amount * 3.14159);
	float ring_chroma_b = exp(-pow((dist - (ring_r - 0.018)) / ring_w, 2.0)) * sin(burst_amount * 3.14159);
	vec3 shock_col = vec3(ring_chroma_r, ring_main, ring_chroma_b) * mix(vec3(0.75, 0.95, 1.0), vec3(1.0, 0.78, 0.96), pink_mix);

	// 4) Soft center luminous bloom during burst
	float core_flash = exp(-dist * dist * 5.2) * pow(burst_amount, 1.35) * 0.85;

	vec3 final_rgb = ray_col * ray_strength
		+ mix(vec3(0.90, 0.98, 1.0), vec3(1.0, 0.88, 0.98), pink_mix) * streak_v
		+ shock_col * 0.95
		+ mix(vec3(0.88, 0.97, 1.0), vec3(1.0, 0.86, 0.97), pink_mix) * core_flash;

	float final_a = clamp((ray_strength * 0.85 + streak_v * 0.75 + ring_main * 0.92 + core_flash * 0.88) * opacity, 0.0, 0.95);
	COLOR = vec4(final_rgb, final_a);
}

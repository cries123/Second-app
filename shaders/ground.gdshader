shader_type spatial;
// Wet asphalt street surface: road markings, puddles and rain ripples, all
// derived from world position so one big plane covers the whole city.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform float half_extent = 176.0;
uniform float pitch = 68.0;
uniform float road_w = 12.0;
uniform float wetness : hint_range(0.0, 1.0) = 1.0;
uniform float rain : hint_range(0.0, 1.0) = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float band(float x, float center, float halfw, float aa) {
	return 1.0 - smoothstep(halfw - aa, halfw + aa, abs(x - center));
}

// a: across the road [0, road_w], l: along the segment [0, pitch - road_w].
// Returns (white paint, yellow paint).
vec2 road_marks(float a, float l, float seg, float aa) {
	float white = 0.0;
	float yellow = 0.0;
	float mid = step(6.2, l) * step(l, seg - 6.2);
	// Double yellow centre line.
	yellow += (band(a, road_w * 0.5 - 0.16, 0.06, aa) + band(a, road_w * 0.5 + 0.16, 0.06, aa)) * mid;
	// Parking lane lines and stall ticks.
	float park = band(a, 2.4, 0.05, aa) + band(a, road_w - 2.4, 0.05, aa);
	float tick_l = abs(fract(l / 6.0) - 0.5) * 6.0;
	float ticks = (1.0 - smoothstep(0.05 - aa, 0.05 + aa, 3.0 - tick_l)) * (step(a, 2.4) * step(0.25, a) + step(road_w - 2.4, a) * step(a, road_w - 0.25));
	white += (park + ticks) * step(9.0, l) * step(l, seg - 9.0);
	// Zebra crossings at both ends.
	float zebra_zone = (step(1.2, l) * step(l, 4.2) + step(seg - 4.2, l) * step(l, seg - 1.2)) * step(0.5, a) * step(a, road_w - 0.5);
	float zebra = 1.0 - smoothstep(0.3 - aa, 0.3 + aa, abs(fract(a / 1.2) - 0.5) * 1.2);
	white += zebra * zebra_zone;
	// Stop lines.
	white += (band(l, 5.4, 0.18, aa) * step(road_w * 0.5 + 0.3, a) + band(l, seg - 5.4, 0.18, aa) * step(a, road_w * 0.5 - 0.3)) * step(0.4, a) * step(a, road_w - 0.4);
	return vec2(clamp(white, 0.0, 1.0), clamp(yellow, 0.0, 1.0));
}

vec2 ripple(vec2 uv, float t) {
	vec2 cell = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float h = hash21(cell);
	float tt = fract(t * (0.7 + h * 0.5) + h * 7.0);
	vec2 c = (vec2(hash21(cell + 1.3), hash21(cell + 7.1)) - 0.5) * 0.5;
	vec2 d = f - c;
	float dist = length(d);
	float r = tt * 0.42;
	float ring = sin((dist - r) * 55.0) * smoothstep(0.07, 0.0, abs(dist - r)) * (1.0 - tt);
	return d / max(dist, 0.001) * ring;
}

void fragment() {
	vec2 p = wpos.xz;
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.75 + 0.002;
	float n1 = texture(noise_tex, p * 0.31).r;
	float n2 = texture(noise_tex, p * 0.043 + 0.37).r;
	float n3 = texture(noise_tex, p * 1.7).r;

	vec3 base = mix(vec3(0.022), vec3(0.055), n1) * (0.75 + 0.5 * n2);
	base += (n3 - 0.5) * 0.012;

	// Road markings.
	vec2 g = mod(p + half_extent, pitch);
	bool inside = abs(p.x) < half_extent && abs(p.y) < half_extent;
	bool rx = g.x < road_w;
	bool rz = g.y < road_w;
	vec2 marks = vec2(0.0);
	float seg = pitch - road_w;
	float edge = 1.0; // distance to nearest kerb, used to pool water in the gutter
	if (inside) {
		if (rx && !rz) {
			marks = road_marks(g.x, g.y - road_w, seg, aa);
			edge = min(g.x, road_w - g.x);
		} else if (rz && !rx) {
			marks = road_marks(road_w - g.y, g.x - road_w, seg, aa);
			edge = min(g.y, road_w - g.y);
		}
	}
	float wear = smoothstep(0.25, 0.6, n1 * 0.6 + n3 * 0.5);
	float paint = max(marks.x, marks.y) * (0.45 + 0.55 * wear);
	vec3 paint_col = mix(vec3(0.52, 0.52, 0.5), vec3(0.62, 0.43, 0.05), step(0.5, marks.y));
	vec3 albedo = mix(base, paint_col, paint * 0.85);

	// Puddles: low-frequency mask, biased toward the gutters.
	float pm = texture(puddle_tex, p * 0.017).r + (n2 - 0.5) * 0.25;
	pm += (1.0 - smoothstep(0.0, 1.6, edge)) * 0.16;
	float puddle = smoothstep(0.5, 0.6, pm) * wetness;
	float damp = wetness * (0.55 + 0.45 * smoothstep(0.3, 0.6, pm));

	albedo = mix(albedo, albedo * 0.55, damp * 0.6);
	albedo = mix(albedo, albedo * 0.5, puddle);
	ALBEDO = albedo;
	float rough = mix(0.82, 0.3 + 0.22 * n1, damp);
	rough = mix(rough, 0.035, puddle);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	METALLIC = 0.0;

	vec3 nm = texture(normal_tex, p * 0.45).rgb;
	vec3 flat_n = vec3(0.5, 0.5, 1.0);
	nm = mix(nm, flat_n, puddle * 0.97);
	vec2 rip = (ripple(p * 1.6, TIME) + ripple(p * 2.7 + 13.7, TIME * 1.2 + 0.4)) * rain;
	nm.xy += rip * 0.16 * (0.15 + 0.85 * puddle);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.9;
}

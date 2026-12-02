shader_type spatial;
// Procedural building facade. Window grid, lit rooms, wall weathering and
// roof are generated from world position, so plain boxes become buildings
// and adjoining boxes of the same building line up.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float base_y = 0.16;

instance uniform vec3 wall_color : source_color = vec3(0.2, 0.19, 0.18);
instance uniform float seed = 0.0;
instance uniform float lit = 0.3;       // fraction of windows with lights on
instance uniform float style = 0.0;     // 0 punched windows, 1 office ribbon, 2 glass curtain wall
instance uniform float ground_h = 4.2;  // blank plinth height (shopfront level)

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float n1 = texture(noise_tex, wpos.xz * 0.11 + wpos.y * 0.07).r;
	if (wnrm.y > 0.5) {
		// Roof: dark gravel/tar.
		float rn = texture(noise_tex, wpos.xz * 0.4).r;
		ALBEDO = mix(vec3(0.025), vec3(0.06), rn);
		ROUGHNESS = 0.9;
	} else {
		bool xface = abs(wnrm.x) > 0.5;
		float u = xface ? wpos.z : wpos.x;
		float v = wpos.y - base_y;
		float face_id = xface ? 1.7 : 0.0;

		float bay = style < 0.5 ? 3.1 : (style < 1.5 ? 2.6 : 2.2);
		float floor_h = style < 0.5 ? 3.3 : 3.7;
		vec2 gp = vec2(u / bay, (v - ground_h) / floor_h);
		vec2 cell = floor(gp);
		vec2 f = fract(gp);

		// Window rectangle within the bay.
		vec2 lo = style < 0.5 ? vec2(0.22, 0.2) : (style < 1.5 ? vec2(0.04, 0.24) : vec2(0.03, 0.05));
		vec2 hi = style < 0.5 ? vec2(0.78, 0.78) : (style < 1.5 ? vec2(0.96, 0.86) : vec2(0.97, 0.95));
		float aa = max(fwidth(gp.x), fwidth(gp.y)) + 0.002;
		float win = smoothstep(lo.x - aa, lo.x + aa, f.x) * (1.0 - smoothstep(hi.x - aa, hi.x + aa, f.x))
			* smoothstep(lo.y - aa, lo.y + aa, f.y) * (1.0 - smoothstep(hi.y - aa, hi.y + aa, f.y));
		win *= step(ground_h, v);
		// Fade the window pattern to an average tone far away to avoid shimmer.
		float lod = smoothstep(0.25, 0.7, aa);

		// Mullions.
		vec2 wf = (f - lo) / (hi - lo);
		float mull = 1.0 - smoothstep(0.02, 0.02 + aa * 2.0, abs(wf.x - 0.5));
		mull = max(mull, (1.0 - smoothstep(0.02, 0.02 + aa * 2.0, abs(wf.y - 0.62))) * step(style, 0.5));

		float h = hash21(cell + seed * 17.13 + face_id);
		float h2 = hash21(cell * 1.91 + seed * 3.7 + face_id + 4.2);
		float h3 = hash21(vec2(cell.y, seed + face_id) * 2.33 + 9.1); // per-floor: some whole floors lit
		float on = step(1.0 - lit, h);
		on = max(on, step(0.93, h3) * step(0.5, style) * step(0.35, h2));

		// Wall.
		float streak = texture(noise_tex, vec2(u * 0.35, v * 0.02) + seed).r;
		vec3 wall = wall_color * (0.72 + 0.5 * n1) * (0.78 + 0.35 * streak);
		float ledge = 1.0 - smoothstep(0.0, 0.05, f.y);
		wall *= 1.0 - 0.35 * ledge * step(ground_h, v);
		wall *= mix(1.0, 0.62, step(v, ground_h)); // darker plinth
		float wall_rough = 0.78 - 0.25 * streak;

		// Glass: dark and reflective when off, emissive room when on.
		vec3 warm = vec3(1.0, 0.72, 0.4);
		vec3 cool = vec3(0.72, 0.86, 1.0);
		vec3 tv = vec3(0.35, 0.5, 1.0);
		vec3 light_col = mix(warm, cool, step(0.62, h2));
		light_col = mix(light_col, cool, step(0.5, style) * 0.75);
		light_col = mix(light_col, tv, step(0.9, h2) * step(style, 0.5));
		// Blinds and a hint of interior so lit windows are not flat cards.
		float blind = step(wf.y, 0.35 + 0.6 * h2);
		float interior = 0.55 + 0.45 * texture(noise_tex, vec2(wf.x * 0.13 + h * 5.0, wf.y * 0.11 + h2 * 3.0)).r;
		float energy = (0.7 + 2.6 * h2 * h2) * mix(0.35, 1.0, blind) * interior;
		vec3 glass_albedo = vec3(0.012, 0.015, 0.02);

		vec3 albedo = mix(wall, glass_albedo, win);
		albedo = mix(albedo, wall * 0.3, win * mull);
		ALBEDO = albedo;
		ROUGHNESS = mix(wall_rough, 0.06, win * (1.0 - mull));
		SPECULAR = mix(0.4, 0.7, win);
		METALLIC = 0.0;
		float em = win * (1.0 - mull) * on;
		// Distant LOD: average emission so far towers still glow softly.
		em = mix(em, win * lit * 0.6, lod);
		EMISSION = light_col * energy * em;
		vec3 nm = texture(normal_tex, vec2(u, v) * 0.5).rgb;
		NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), win);
		NORMAL_MAP_DEPTH = 0.5;
	}
}

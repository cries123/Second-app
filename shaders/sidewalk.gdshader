shader_type spatial;
// City block slab: concrete pavement around the edge, worn asphalt in the
// alleys and back lots, granite kerb on the rim. World-position driven.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float half_extent = 176.0;
uniform float pitch = 68.0;
uniform float road_w = 12.0;
uniform float sidewalk_w = 3.5;
uniform float wetness : hint_range(0.0, 1.0) = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wpos.xz;
	float aa = max(fwidth(p.x), fwidth(p.y)) + 0.002;
	float n1 = texture(noise_tex, p * 0.27).r;
	float n2 = texture(noise_tex, p * 0.05 + 0.11).r;
	float n3 = texture(noise_tex, p * 1.9).r;

	float block = pitch - road_w;
	vec2 g = mod(p + half_extent, pitch) - road_w; // block-local [0, block)
	float rim = min(min(g.x, block - g.x), min(g.y, block - g.y));
	float is_walk = 1.0 - smoothstep(sidewalk_w - 0.05, sidewalk_w + 0.05, rim);
	float is_kerb = 1.0 - smoothstep(0.28, 0.32, rim);

	// Paving slabs with joints.
	vec2 slab = abs(fract(p / 1.75) - 0.5) * 1.75;
	float joint = 1.0 - smoothstep(0.012, 0.012 + aa, min(slab.x, slab.y));
	float slab_id = fract(sin(dot(floor(p / 1.75), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 walk = mix(vec3(0.12, 0.115, 0.11), vec3(0.2, 0.195, 0.185), n1) * (0.82 + 0.3 * slab_id) * (0.8 + 0.35 * n2);
	walk = mix(walk, walk * 0.35, joint);
	vec3 kerb = vec3(0.24, 0.235, 0.23) * (0.8 + 0.4 * n3);
	vec3 lot = mix(vec3(0.03), vec3(0.07), n1) * (0.7 + 0.6 * n2);

	vec3 albedo = mix(lot, walk, is_walk);
	albedo = mix(albedo, kerb, is_kerb);
	if (abs(wnrm.y) < 0.5) {
		albedo = kerb * 0.8; // vertical kerb face
	}
	float damp = wetness * (0.5 + 0.5 * smoothstep(0.35, 0.65, n2));
	albedo = mix(albedo, albedo * 0.6, damp * 0.7);
	float puddle = smoothstep(0.62, 0.7, n2 + (n1 - 0.5) * 0.2) * wetness * (1.0 - is_kerb);
	ALBEDO = mix(albedo, albedo * 0.6, puddle);
	ROUGHNESS = mix(mix(0.85, 0.34 + 0.25 * n1, damp), 0.05, puddle);
	SPECULAR = 0.5;
	vec3 nm = texture(normal_tex, p * 0.6).rgb;
	nm = mix(nm, vec3(0.5, 0.5, 1.0), puddle);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.7;
}

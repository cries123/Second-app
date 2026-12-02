shader_type spatial;
// World-mapped PBR surface for axis-aligned architecture (floors, walls,
// ceilings). Uses a scanned albedo / normal / ARM (AO, roughness, metal)
// texture set, with optional wet film and standing puddles.

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arm_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D puddle_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float uv_scale = 0.5;
uniform float rough_scale = 1.0;
uniform float metal_scale = 1.0;
uniform float normal_depth = 1.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float puddles : hint_range(0.0, 1.0) = 0.0;
uniform float grime : hint_range(0.0, 1.0) = 0.0;

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (abs(NORMAL.y) > 0.5) {
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 0.0, -1.0);
	} else if (abs(NORMAL.x) > 0.5) {
		TANGENT = vec3(0.0, 0.0, 1.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
	}
}

void fragment() {
	vec2 uv;
	if (abs(wn.y) > 0.5) {
		uv = wpos.xz;
	} else if (abs(wn.x) > 0.5) {
		uv = vec2(wpos.z, -wpos.y);
	} else {
		uv = vec2(wpos.x, -wpos.y);
	}
	uv *= uv_scale;
	vec3 a = texture(albedo_tex, uv).rgb * tint;
	vec3 arm = texture(arm_tex, uv).rgb;
	vec3 nm = texture(normal_tex, uv).rgb;

	float pud = 0.0;
	if (puddles > 0.0 && wn.y > 0.5) {
		float pm = texture(puddle_tex, wpos.xz * 0.09).r;
		pm += (texture(puddle_tex, wpos.xz * 0.31 + 0.37).r - 0.5) * 0.4;
		pm += (1.0 - arm.r) * 0.25; // water settles in the cracks
		float t = mix(0.8, 0.4, puddles);
		pud = smoothstep(t, t + 0.07, pm);
	}
	// Dirt builds up along the bottom of walls.
	if (grime > 0.0 && abs(wn.y) < 0.5) {
		float g = texture(puddle_tex, uv * 0.35).r;
		a *= mix(1.0, 0.45 + 0.4 * g, grime * smoothstep(1.4, 0.0, wpos.y));
		a *= mix(1.0, 0.7 + 0.5 * g, grime * 0.6);
	}

	float wet = wetness * (wn.y > 0.5 ? 1.0 : 0.6);
	a = mix(a, a * 0.6, wet * 0.7);
	a = mix(a, a * 0.42, pud);
	float r = clamp(arm.g * rough_scale, 0.04, 1.0);
	r = mix(r, r * 0.5, wet);
	r = mix(r, 0.02, pud);

	ALBEDO = a;
	ROUGHNESS = r;
	METALLIC = clamp(arm.b * metal_scale, 0.0, 1.0);
	SPECULAR = 0.5;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), pud);
	NORMAL_MAP_DEPTH = normal_depth;
}

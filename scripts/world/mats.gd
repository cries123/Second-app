class_name Mats
extends RefCounted
## Shared, cached procedural materials and textures. Everything is generated
## in code so the project ships without texture files.

static var _cache: Dictionary = {}


static func _noise(key: String, freq: float, seed_v: int, normal: bool, octaves: int = 5, cellular: bool = false, size: int = 512) -> NoiseTexture2D:
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = normal
	t.bump_strength = 6.0
	t.noise = n
	_cache[key] = t
	return t


static func noise_tex() -> NoiseTexture2D:
	return _noise("noise", 0.02, 11, false)


static func normal_tex() -> NoiseTexture2D:
	return _noise("normal", 0.045, 23, true, 4)


static func puddle_tex() -> NoiseTexture2D:
	return _noise("puddle", 0.012, 5, false, 3, false, 256)


static func _shader_mat(key: String, path: String, params: Dictionary = {}) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("noise_tex", noise_tex())
	m.set_shader_parameter("normal_tex", normal_tex())
	for k in params.keys():
		m.set_shader_parameter(k, params[k])
	_cache[key] = m
	return m


static func ground() -> ShaderMaterial:
	return _shader_mat("ground", "res://shaders/ground.gdshader", {"puddle_tex": puddle_tex()})


static func sidewalk() -> ShaderMaterial:
	return _shader_mat("sidewalk", "res://shaders/sidewalk.gdshader")


static func facade() -> ShaderMaterial:
	return _shader_mat("facade", "res://shaders/facade.gdshader")


## Plain PBR surface. Cached by its parameters.
static func solid(color: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var key := "solid_%s_%.2f_%.2f" % [color.to_html(), rough, metal]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_cache[key] = m
	return m


## Rough surface with noise detail (walls, concrete, painted metal).
static func rough(color: Color, roughness: float = 0.75, scale: float = 0.35) -> StandardMaterial3D:
	var key := "rough_%s_%.2f_%.2f" % [color.to_html(), roughness, scale]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = _detail_albedo()
	m.roughness = roughness
	m.normal_enabled = true
	m.normal_texture = normal_tex()
	m.normal_scale = 0.5
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	_cache[key] = m
	return m


static func _detail_albedo() -> NoiseTexture2D:
	if _cache.has("detail_albedo"):
		return _cache["detail_albedo"]
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.03
	n.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.55, 0.55))
	g.set_color(1, Color(1, 1, 1))
	t.color_ramp = g
	_cache["detail_albedo"] = t
	return t


static func emissive(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var key := "emis_%s_%.2f" % [color.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.4
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	_cache[key] = m
	return m


## Like emissive() but never shared, for lights that get animated.
static func emissive_unique(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.4
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m


static func glass(tint: Color = Color(0.6, 0.75, 0.8), alpha: float = 0.18) -> StandardMaterial3D:
	var key := "glass_%s_%.2f" % [tint.to_html(), alpha]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.04
	m.metallic = 0.0
	m.metallic_specular = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = m
	return m


static func tile_floor() -> StandardMaterial3D:
	if _cache.has("tile"):
		return _cache["tile"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var a := (int(x / 32) + int(y / 32)) % 2 == 0
			var c := Color(0.62, 0.62, 0.6) if a else Color(0.42, 0.43, 0.44)
			if x % 32 == 0 or y % 32 == 0:
				c = Color(0.2, 0.2, 0.2)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.8, 0.8, 0.8)
	m.roughness = 0.25
	_cache["tile"] = m
	return m


## Shelves full of colourful product boxes.
static func products(seed_v: int = 1) -> StandardMaterial3D:
	var key := "products_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 977 + 13
	var w := 128
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.08, 0.08, 0.09))
	var rows := 4
	var row_h := h / rows
	for r in rows:
		var x := 1
		while x < w - 2:
			var bw := rng.randi_range(3, 9)
			var bh := rng.randi_range(row_h - 8, row_h - 4)
			var col := Color.from_hsv(rng.randf(), rng.randf_range(0.35, 0.9), rng.randf_range(0.45, 0.95))
			var y0 := (r + 1) * row_h - 2 - bh
			img.fill_rect(Rect2i(x, y0, bw, bh), col)
			if bw > 4:
				img.fill_rect(Rect2i(x + 1, y0 + 2, bw - 2, 2), col.lightened(0.5))
			x += bw + 1
		img.fill_rect(Rect2i(0, (r + 1) * row_h - 2, w, 2), Color(0.5, 0.5, 0.52))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.5
	m.uv1_scale = Vector3(3, 2, 1)
	_cache[key] = m
	return m


## Bold abstract advert for lit panels and billboards.
static func advert(seed_v: int, energy: float = 2.2) -> StandardMaterial3D:
	var key := "advert_%d" % seed_v
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 131 + 7
	var w := 96
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var hue := rng.randf()
	var c1 := Color.from_hsv(hue, 0.85, 0.9)
	var c2 := Color.from_hsv(fmod(hue + rng.randf_range(0.3, 0.6), 1.0), 0.8, 1.0)
	var cx := rng.randf_range(0.25, 0.75) * w
	var cy := rng.randf_range(0.3, 0.7) * h
	var rad := rng.randf_range(12.0, 24.0)
	for y in h:
		for x in w:
			var t := float(y) / h
			var c := c1.lerp(c1.darkened(0.7), t)
			var d := Vector2(x - cx, y - cy).length()
			if d < rad:
				c = c2
			elif d < rad + 3.0:
				c = Color(1, 1, 1)
			if y > h - 14 and y < h - 6 and x > 8 and x < w - 8:
				c = Color(1, 1, 1) if (x / 6) % 5 != 4 else c
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	_cache[key] = m
	return m

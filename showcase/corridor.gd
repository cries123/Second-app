extends Node3D
## Graphics showcase: a neon-lit service corridor with a freight elevator,
## wet floor and fog. Built in code from CC0 Poly Haven scans and props.
##
## Run:  godot --path . res://showcase/corridor.tscn
## Screenshot mode (used for automated renders):
##   godot --path . res://showcase/corridor.tscn -- --shot=env --frames=40 --out=/abs/path.png
## Shots: env (empty corridor), tp (third-person with characters), close.

const TEX := "res://assets/polyhaven/textures/"
const MODELS := "res://assets/polyhaven/models/"

const HALF_W := 3.2
const HEIGHT := 3.8
const Z_FRONT := 9.0
const Z_END := -12.0

var rng := RandomNumberGenerator.new()
var unit_box := BoxMesh.new()
var world_mat_shader: Shader = preload("res://shaders/pbr_world.gdshader")
var _mat_cache := {}
var cam: Camera3D
var env: Environment
var flicker_light: OmniLight3D
var flicker_mat: StandardMaterial3D
var _t := 0.0

var shot := ""
var shot_frames := 40
var shot_out := ""
var _frame := 0


func _ready() -> void:
	rng.seed = 4242
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--frames="):
			shot_frames = int(a.substr(9))
		elif a.begins_with("--out="):
			shot_out = a.substr(6)
	_build_environment()
	_build_shell()
	_build_elevator()
	_build_left_side()
	_build_right_side()
	_build_ceiling_services()
	_build_lights()
	_build_props()
	_build_litter()
	_build_camera()
	if shot == "tp" or shot == "close" or shot == "":
		_build_characters()


func _process(delta: float) -> void:
	_t += delta
	# One tube is failing.
	if flicker_light:
		var f := 1.0
		var n := sin(_t * 37.0) * sin(_t * 13.3 + 1.7)
		if n > 0.55:
			f = 0.15
		flicker_light.light_energy = 1.9 * f
		flicker_mat.emission_energy_multiplier = 5.0 * f
	if shot != "":
		_frame += 1
		if _frame >= shot_frames:
			var img := get_viewport().get_texture().get_image()
			var out := shot_out if shot_out != "" else "user://showcase_%s.png" % shot
			img.save_png(out)
			print("saved ", out)
			get_tree().quit()
	elif cam:
		# Free look-around when run interactively: slow dolly.
		cam.position.z = 6.2 + sin(_t * 0.15) * 0.8


func _exit_tree() -> void:
	for k in _mat_cache.keys():
		if _mat_cache[k] is Node:
			(_mat_cache[k] as Node).free()
	_mat_cache.clear()


# ------------------------------------------------------------------ helpers

func surf(tex_name: String, opts: Dictionary = {}) -> ShaderMaterial:
	var key := tex_name + str(opts)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = world_mat_shader
	var base := TEX + tex_name + "/" + tex_name
	m.set_shader_parameter("albedo_tex", load(base + "_diff.jpg"))
	m.set_shader_parameter("normal_tex", load(base + "_nor.jpg"))
	m.set_shader_parameter("arm_tex", load(base + "_arm.jpg"))
	m.set_shader_parameter("puddle_tex", Mats.puddle_tex())
	for k in opts.keys():
		m.set_shader_parameter(k, opts[k])
	_mat_cache[key] = m
	return m


func box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = self, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = unit_box
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func cyl(radius: float, length: float, pos: Vector3, axis: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 16
	c.rings = 1
	mi.mesh = c
	mi.position = pos
	if absf(axis.x) > 0.5:
		mi.rotation_degrees = Vector3(0, 0, 90)
	elif absf(axis.z) > 0.5:
		mi.rotation_degrees = Vector3(90, 0, 0)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func prop(model: String, pos: Vector3, yaw_deg: float = 0.0, scl: float = 1.0, tilt: Vector3 = Vector3.ZERO) -> Node3D:
	var path := MODELS + model + "/" + model + ".gltf"
	var scene: PackedScene = load(path)
	var n := scene.instantiate() as Node3D
	n.position = pos
	n.rotation_degrees = Vector3(tilt.x, yaw_deg, tilt.z)
	n.scale = Vector3(scl, scl, scl)
	add_child(n)
	return n


## One named piece out of a modular kit, re-centred on its own origin.
func kit_part(model: String, part: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var key := "kit:" + model
	if not _mat_cache.has(key):
		_mat_cache[key] = (load(MODELS + model + "/" + model + ".gltf") as PackedScene).instantiate()
	var src: Node = _mat_cache[key]
	var found := src.find_child(part, true, false) as MeshInstance3D
	if found == null:
		push_warning("kit part not found: %s/%s" % [model, part])
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = found.mesh
	var c := found.get_aabb().get_center()
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg
	add_child(holder)
	mi.position = -c
	holder.add_child(mi)
	return mi


func metal(color: Color, rough: float = 0.45, metallic: float = 0.9) -> StandardMaterial3D:
	return Mats.solid(color, rough, metallic)


func neon_sign(text: String, pos: Vector3, yaw_deg: float, color: Color, size: float = 0.5, energy: float = 7.0) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = Vector3(0, yaw_deg, 0)
	add_child(holder)
	var tm := TextMesh.new()
	tm.text = text
	tm.font_size = int(size * 100.0)
	tm.pixel_size = 0.01
	tm.depth = 0.035
	tm.curve_step = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = Mats.emissive_unique(color, energy)
	mi.position = Vector3(0, 0, 0.06)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	# Backing board and mounting rails.
	var w: float = tm.get_aabb().size.x + 0.5
	var h: float = size + 0.35
	box(Vector3(w, h, 0.05), Vector3(0, 0, 0), metal(Color(0.03, 0.03, 0.035), 0.6, 0.6), holder)
	box(Vector3(w + 0.1, 0.04, 0.09), Vector3(0, h * 0.5, 0.01), metal(Color(0.08, 0.08, 0.09)), holder)
	box(Vector3(w + 0.1, 0.04, 0.09), Vector3(0, -h * 0.5, 0.01), metal(Color(0.08, 0.08, 0.09)), holder)
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 1.7
	l.omni_range = 9.0
	l.omni_attenuation = 1.4
	l.shadow_enabled = true
	l.shadow_bias = 0.05
	l.position = Vector3(0, 0, 0.7)
	l.light_volumetric_fog_energy = 0.3
	holder.add_child(l)


func stencil(text: String, pos: Vector3, rot_deg: Vector3, color: Color, size: int = 96, px: float = 0.004) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = color
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.position = pos
	l.rotation_degrees = rot_deg
	add_child(l)


func screen_material(seed_v: int, color: Color) -> StandardMaterial3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var w := 160
	var h := 100
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(color.darkened(0.88))
	var bright := color
	var mid := color.darkened(0.45)
	# Header bar, diagram box, text rows, bar graph.
	img.fill_rect(Rect2i(4, 4, w - 8, 9), mid)
	img.fill_rect(Rect2i(6, 6, 40, 5), bright)
	img.fill_rect(Rect2i(6, 18, 70, 46), mid.darkened(0.5))
	for i in 5:
		var bx := 12 + i * 13
		var bh := r.randi_range(8, 38)
		img.fill_rect(Rect2i(bx, 60 - bh, 8, bh), bright)
	for row in 9:
		var y := 18 + row * 6
		var len := r.randi_range(20, 68)
		img.fill_rect(Rect2i(84, y, len, 3), bright if row % 3 == 0 else mid)
	for i in 4:
		img.fill_rect(Rect2i(6 + i * 38, 72, 32, 20), mid.darkened(0.3))
		img.fill_rect(Rect2i(9 + i * 38, 75, r.randi_range(8, 26), 4), bright)
		img.fill_rect(Rect2i(9 + i * 38, 82, r.randi_range(8, 26), 3), mid)
	# Scanlines.
	for y in range(0, h, 2):
		for x in w:
			img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.25))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.02)
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = 3.2
	m.roughness = 0.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


func hazard_material() -> StandardMaterial3D:
	if _mat_cache.has("hazard"):
		return _mat_cache["hazard"]
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for y in s:
		for x in s:
			var on := ((x + y) / 16) % 2 == 0
			var c := Color(0.75, 0.55, 0.05) if on else Color(0.03, 0.03, 0.03)
			if r.randf() < 0.12:
				c = c.darkened(r.randf_range(0.2, 0.6))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(1.6, 1.6, 1.6)
	m.roughness = 0.55
	m.metallic = 0.3
	_mat_cache["hazard"] = m
	return m


func stain(pos: Vector3, size: Vector3, rot_deg: Vector3, darkness: float = 0.8) -> void:
	if not _mat_cache.has("stain_tex"):
		var s := 128
		var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
		var n := FastNoiseLite.new()
		n.seed = 31
		n.frequency = 0.035
		n.fractal_octaves = 4
		for y in s:
			for x in s:
				var d := Vector2(x - s * 0.5, y - s * 0.5).length() / (s * 0.5)
				var a := clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (0.55 + 0.9 * (n.get_noise_2d(x, y) * 0.5 + 0.5))
				img.set_pixel(x, y, Color(0.03, 0.025, 0.02, clampf(a * 1.3, 0.0, 1.0)))
		_mat_cache["stain_tex"] = ImageTexture.create_from_image(img)
	var d := Decal.new()
	d.texture_albedo = _mat_cache["stain_tex"]
	d.size = size
	d.position = pos
	d.rotation_degrees = rot_deg
	d.albedo_mix = darkness
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	add_child(d)


# ------------------------------------------------------------------ world

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.42, 0.55)
	env.ambient_light_energy = 0.13
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.4
	env.tonemap_white = 8.0
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 3.0
	env.ssao_power = 1.6
	env.ssil_enabled = true
	env.ssil_intensity = 1.2
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 3.0
	env.ssr_depth_tolerance = 0.25
	env.sdfgi_enabled = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.15
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 1.3
	env.sdfgi_bounce_feedback = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_strength = 1.05
	env.glow_bloom = 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.4
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.8)
	env.set_glow_level(5, 0.5)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.026
	env.volumetric_fog_albedo = Color(0.82, 0.88, 0.95)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 32.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_gi_inject = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _build_shell() -> void:
	var length := Z_FRONT - Z_END
	var zc := (Z_FRONT + Z_END) * 0.5
	var floor_mat := surf("concrete_floor_worn_001", {"uv_scale": 0.4, "tint": Color(0.72, 0.74, 0.78), "wetness": 0.8, "puddles": 0.55, "rough_scale": 0.9})
	var wall_mat := surf("metal_plate_02", {"uv_scale": 0.42, "tint": Color(0.62, 0.6, 0.66), "rough_scale": 0.85, "grime": 0.8, "wetness": 0.15, "normal_depth": 1.4})
	var dado_mat := surf("painted_concrete", {"uv_scale": 0.45, "tint": Color(0.38, 0.42, 0.46), "grime": 0.9, "wetness": 0.25})
	var conc_mat := surf("concrete_wall_008", {"uv_scale": 0.5, "tint": Color(0.5, 0.5, 0.52), "grime": 0.6})
	var ceil_mat := surf("dirty_concrete", {"uv_scale": 0.35, "tint": Color(0.3, 0.3, 0.32)})

	box(Vector3(HALF_W * 2.0 + 2.0, 0.4, length + 2.0), Vector3(0, -0.2, zc), floor_mat)
	box(Vector3(HALF_W * 2.0 + 2.0, 0.4, length + 2.0), Vector3(0, HEIGHT + 0.2, zc), ceil_mat)
	for side in [-1.0, 1.0]:
		var x: float = side * (HALF_W + 0.25)
		box(Vector3(0.5, HEIGHT, length + 2.0), Vector3(x, HEIGHT * 0.5, zc), wall_mat)
		# Painted concrete dado with a steel cap rail.
		box(Vector3(0.12, 1.15, length), Vector3(side * (HALF_W - 0.04), 0.575, zc), dado_mat)
		box(Vector3(0.16, 0.06, length), Vector3(side * (HALF_W - 0.05), 1.18, zc), metal(Color(0.09, 0.09, 0.1), 0.5))
		# Kick plate at the floor.
		box(Vector3(0.2, 0.14, length), Vector3(side * (HALF_W - 0.08), 0.07, zc), metal(Color(0.05, 0.05, 0.055), 0.6))
	# Structural bays: pilasters and ceiling beams.
	var z := Z_FRONT - 1.0
	while z > Z_END + 1.0:
		for side in [-1.0, 1.0]:
			box(Vector3(0.45, HEIGHT, 0.5), Vector3(side * (HALF_W - 0.2), HEIGHT * 0.5, z), conc_mat)
		box(Vector3(HALF_W * 2.0, 0.45, 0.5), Vector3(0, HEIGHT - 0.22, z), conc_mat)
		z -= 4.0
	# Back wall behind the camera.
	box(Vector3(HALF_W * 2.0 + 1.0, HEIGHT, 0.5), Vector3(0, HEIGHT * 0.5, Z_FRONT + 0.25), wall_mat)

	# Painted floor markings.
	stencil("KEEP CLEAR", Vector3(0.0, 0.006, -9.0), Vector3(-90, 0, 0), Color(0.72, 0.56, 0.08, 0.75), 150, 0.006)
	stencil("B2", Vector3(-1.5, 0.006, 3.4), Vector3(-90, 0, 0), Color(0.45, 0.45, 0.43, 0.4), 200, 0.006)
	box(Vector3(0.12, 0.004, 14.0), Vector3(-2.55, 0.003, -3.0), Mats.solid(Color(0.6, 0.47, 0.06), 0.5), self, false)
	box(Vector3(0.12, 0.004, 14.0), Vector3(2.55, 0.003, -3.0), Mats.solid(Color(0.6, 0.47, 0.06), 0.5), self, false)

	# Grime and leak stains.
	stain(Vector3(-1.2, 0.0, 0.5), Vector3(3.0, 0.5, 2.4), Vector3.ZERO, 0.7)
	stain(Vector3(1.6, 0.0, -5.5), Vector3(2.6, 0.5, 3.2), Vector3(0, 40, 0), 0.75)
	stain(Vector3(-0.4, 0.0, -10.2), Vector3(3.4, 0.5, 2.2), Vector3(0, -20, 0), 0.6)
	for i in 7:
		var sz := rng.randf_range(Z_END + 1.0, Z_FRONT - 2.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		stain(Vector3(side * HALF_W, rng.randf_range(1.6, 3.2), sz), Vector3(rng.randf_range(0.8, 1.6), 0.6, rng.randf_range(2.0, 3.4)), Vector3(0, 0, 90), 0.85)


func _build_elevator() -> void:
	var frame_mat := surf("green_metal_rust", {"uv_scale": 0.6, "tint": Color(0.5, 0.52, 0.55), "rough_scale": 0.8, "metal_scale": 1.0})
	var wall_mat := surf("metal_plate_02", {"uv_scale": 0.42, "tint": Color(0.62, 0.6, 0.66), "rough_scale": 0.85, "grime": 0.8, "wetness": 0.15, "normal_depth": 1.4})
	var cab_mat := surf("rusty_metal_02", {"uv_scale": 0.5, "tint": Color(0.5, 0.46, 0.42), "rough_scale": 0.75, "grime": 0.5})
	var cab_floor := surf("metal_plate", {"uv_scale": 1.0, "tint": Color(0.7, 0.7, 0.7), "rough_scale": 0.7, "wetness": 0.3})
	var ow := 1.35 # half opening width
	var oh := 2.7
	var z := Z_END
	# End wall around the opening.
	box(Vector3(HALF_W - ow, HEIGHT, 0.5), Vector3(-(HALF_W + ow) * 0.5, HEIGHT * 0.5, z - 0.25), wall_mat)
	box(Vector3(HALF_W - ow, HEIGHT, 0.5), Vector3((HALF_W + ow) * 0.5, HEIGHT * 0.5, z - 0.25), wall_mat)
	box(Vector3(ow * 2.0, HEIGHT - oh, 0.5), Vector3(0, (HEIGHT + oh) * 0.5, z - 0.25), wall_mat)
	# Heavy portal frame.
	box(Vector3(0.28, oh + 0.28, 0.62), Vector3(-ow - 0.14, (oh + 0.28) * 0.5, z - 0.2), frame_mat)
	box(Vector3(0.28, oh + 0.28, 0.62), Vector3(ow + 0.14, (oh + 0.28) * 0.5, z - 0.2), frame_mat)
	box(Vector3(ow * 2.0 + 0.56, 0.28, 0.62), Vector3(0, oh + 0.14, z - 0.2), frame_mat)
	# Hazard header and floor indicator.
	box(Vector3(ow * 2.0 + 0.56, 0.34, 0.06), Vector3(0, oh + 0.48, z + 0.03), hazard_material())
	box(Vector3(0.8, 0.26, 0.08), Vector3(0, oh + 0.86, z + 0.04), metal(Color(0.04, 0.04, 0.045), 0.4))
	box(Vector3(0.34, 0.12, 0.02), Vector3(0, oh + 0.86, z + 0.09), Mats.emissive(Color(1.0, 0.45, 0.1), 4.0), self, false)
	# Threshold plate.
	box(Vector3(ow * 2.0, 0.02, 0.7), Vector3(0, 0.01, z - 0.2), metal(Color(0.2, 0.2, 0.21), 0.35))

	# Cabin.
	var depth := 2.9
	var cz := z - 0.5 - depth * 0.5
	var ch := 2.75
	box(Vector3(ow * 2.0 + 0.3, 0.2, depth), Vector3(0, -0.1, cz), cab_floor)
	box(Vector3(ow * 2.0 + 0.3, 0.2, depth), Vector3(0, ch + 0.1, cz), metal(Color(0.06, 0.06, 0.065), 0.5))
	box(Vector3(0.2, ch, depth), Vector3(-ow - 0.1, ch * 0.5, cz), cab_mat)
	box(Vector3(0.2, ch, depth), Vector3(ow + 0.1, ch * 0.5, cz), cab_mat)
	box(Vector3(ow * 2.0 + 0.4, ch, 0.2), Vector3(0, ch * 0.5, cz - depth * 0.5 - 0.1), cab_mat)
	# Panel seams and kick rails so the cabin walls are not flat.
	for i in 3:
		var sx := -ow + (i + 0.5) * (ow * 2.0 / 3.0)
		box(Vector3(0.03, ch, 0.03), Vector3(sx - ow / 3.0, ch * 0.5, cz - depth * 0.5 + 0.01), metal(Color(0.1, 0.09, 0.08), 0.5))
	box(Vector3(ow * 2.0, 0.2, 0.04), Vector3(0, 0.1, cz - depth * 0.5 + 0.02), metal(Color(0.07, 0.07, 0.07), 0.5))
	# Hazard strip on the back wall and handrails.
	box(Vector3(ow * 2.0, 0.16, 0.02), Vector3(0, 0.55, cz - depth * 0.5 + 0.015), hazard_material())
	var rail := metal(Color(0.32, 0.3, 0.28), 0.3)
	for side in [-1.0, 1.0]:
		cyl(0.025, depth - 0.5, Vector3(side * (ow - 0.09), 1.0, cz), Vector3(0, 0, 1), rail)
		for o in [-1.0, 1.0]:
			box(Vector3(0.09, 0.03, 0.03), Vector3(side * (ow - 0.045), 1.0, cz + o * (depth * 0.5 - 0.4)), rail)
	cyl(0.025, ow * 2.0 - 0.5, Vector3(0, 1.0, cz - depth * 0.5 + 0.09), Vector3(1, 0, 0), rail)
	# Cabin lights: warm work lamp plus a bright tube at the front.
	box(Vector3(1.1, 0.05, 0.3), Vector3(0, ch - 0.03, cz - 0.3), Mats.emissive(Color(1.0, 0.62, 0.28), 5.0), self, false)
	box(Vector3(1.5, 0.04, 0.08), Vector3(0, ch - 0.04, z - 0.75), Mats.emissive(Color(1.0, 0.92, 0.8), 9.0), self, false)
	var warm := OmniLight3D.new()
	warm.light_color = Color(1.0, 0.6, 0.27)
	warm.light_energy = 3.2
	warm.omni_range = 11.0
	warm.omni_attenuation = 1.3
	warm.shadow_enabled = true
	warm.shadow_bias = 0.04
	warm.light_volumetric_fog_energy = 2.4
	warm.position = Vector3(0, ch - 0.45, cz - 0.2)
	add_child(warm)

	# Collapsible scissor gate, pulled most of the way across.
	var gate_mat := metal(Color(0.1, 0.1, 0.105), 0.42, 0.95)
	_gate_leaf(-ow + 0.03, -0.12, 0.03, oh - 0.05, z - 0.12, gate_mat)
	_gate_leaf(0.72, ow - 0.03, 0.03, oh - 0.05, z - 0.12, gate_mat)
	box(Vector3(ow * 2.0, 0.07, 0.07), Vector3(0, oh - 0.035, z - 0.12), gate_mat)
	box(Vector3(ow * 2.0, 0.03, 0.06), Vector3(0, 0.02, z - 0.12), gate_mat)

	# Call panel.
	box(Vector3(0.22, 0.42, 0.06), Vector3(ow + 0.62, 1.3, z + 0.03), metal(Color(0.16, 0.16, 0.17), 0.35))
	box(Vector3(0.07, 0.07, 0.02), Vector3(ow + 0.62, 1.4, z + 0.07), Mats.emissive(Color(1.0, 0.12, 0.05), 6.0), self, false)
	box(Vector3(0.07, 0.07, 0.02), Vector3(ow + 0.62, 1.24, z + 0.07), metal(Color(0.3, 0.3, 0.3), 0.3))
	var call := OmniLight3D.new()
	call.light_color = Color(1.0, 0.15, 0.06)
	call.light_energy = 0.5
	call.omni_range = 2.2
	call.position = Vector3(ow + 0.62, 1.4, z + 0.3)
	add_child(call)
	stencil("FREIGHT", Vector3(-ow - 1.1, 2.45, z + 0.012), Vector3.ZERO, Color(0.75, 0.72, 0.6, 0.6), 84, 0.004)
	stencil("MAX 2000 KG", Vector3(-ow - 1.1, 2.2, z + 0.012), Vector3.ZERO, Color(0.75, 0.72, 0.6, 0.45), 56, 0.004)


func _gate_leaf(x0: float, x1: float, y0: float, y1: float, z: float, mat: Material) -> void:
	var holder := Node3D.new()
	add_child(holder)
	var cells := maxi(2, int(round((x1 - x0) / 0.15)))
	var dx := (x1 - x0) / cells
	var h := y1 - y0
	for i in cells + 1:
		box(Vector3(0.022, h, 0.03), Vector3(x0 + i * dx, y0 + h * 0.5, z), mat, holder)
	var rows := 6
	var dy := h / rows
	var length := sqrt(dx * dx + dy * dy)
	var ang := atan2(dy, dx)
	for i in cells:
		for r in rows:
			var c := Vector3(x0 + (i + 0.5) * dx, y0 + (r + 0.5) * dy, z)
			var a := box(Vector3(length, 0.02, 0.01), c + Vector3(0, 0, 0.012), mat, holder)
			a.rotation.z = ang
			var b := box(Vector3(length, 0.02, 0.01), c - Vector3(0, 0, 0.012), mat, holder)
			b.rotation.z = -ang


func _build_left_side() -> void:
	var x := -HALF_W
	# Control station: console desk with two monitors glowing red.
	var zc := -7.0
	var desk := metal(Color(0.07, 0.07, 0.075), 0.5, 0.7)
	box(Vector3(0.75, 0.95, 1.5), Vector3(x + 0.5, 0.475, zc), desk)
	var top := box(Vector3(0.6, 0.05, 1.4), Vector3(x + 0.62, 1.0, zc), metal(Color(0.12, 0.12, 0.13), 0.35, 0.8))
	top.rotation_degrees.z = -14.0
	var keys := box(Vector3(0.3, 0.02, 0.7), Vector3(x + 0.66, 1.035, zc + 0.15), screen_material(3, Color(1.0, 0.2, 0.08)), self, false)
	keys.rotation_degrees.z = -14.0
	box(Vector3(0.1, 1.5, 1.7), Vector3(x + 0.12, 1.75, zc), desk)
	for i in 2:
		var sy := 1.52 + i * 0.72
		box(Vector3(0.09, 0.62, 1.0), Vector3(x + 0.22, sy, zc), metal(Color(0.04, 0.04, 0.045), 0.4))
		var scr := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.54)
		scr.mesh = q
		scr.material_override = screen_material(11 + i, Color(1.0, 0.16, 0.07))
		scr.position = Vector3(x + 0.27, sy, zc)
		scr.rotation_degrees = Vector3(0, 90, 0)
		scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(scr)
	var red := OmniLight3D.new()
	red.light_color = Color(1.0, 0.16, 0.07)
	red.light_energy = 1.6
	red.omni_range = 5.5
	red.omni_attenuation = 1.5
	red.shadow_enabled = true
	red.light_volumetric_fog_energy = 1.0
	red.position = Vector3(x + 0.85, 1.8, zc)
	add_child(red)
	prop("utility_box_01", Vector3(x + 0.33, 0, zc - 1.7), 90)
	prop("power_box_01", Vector3(x + 0.06, 1.7, zc + 1.75), 90)
	prop("fire_alarm", Vector3(x + 0.03, 1.5, zc + 2.6), 90, 1.6)

	# Pink neon over a recessed service door nearer the camera.
	neon_sign("NIGHT DEBT", Vector3(x + 0.1, 2.95, 2.0), 90, Color(1.0, 0.18, 0.55), 0.4, 4.2)
	var door_mat := surf("green_metal_rust", {"uv_scale": 0.6, "tint": Color(0.42, 0.4, 0.46), "rough_scale": 0.9})
	box(Vector3(0.1, 2.2, 1.1), Vector3(x + 0.04, 1.1, 2.0), door_mat)
	box(Vector3(0.14, 2.32, 0.1), Vector3(x + 0.05, 1.16, 1.4), metal(Color(0.07, 0.07, 0.08)))
	box(Vector3(0.14, 2.32, 0.1), Vector3(x + 0.05, 1.16, 2.6), metal(Color(0.07, 0.07, 0.08)))
	box(Vector3(0.14, 0.1, 1.3), Vector3(x + 0.05, 2.3, 2.0), metal(Color(0.07, 0.07, 0.08)))
	box(Vector3(0.05, 0.04, 0.16), Vector3(x + 0.13, 1.05, 2.4), metal(Color(0.4, 0.4, 0.4), 0.25))
	stencil("STAFF ONLY", Vector3(x + 0.1, 1.7, 2.0), Vector3(0, 90, 0), Color(0.8, 0.78, 0.7, 0.6), 44, 0.004)
	prop("korean_public_payphone_01", Vector3(x + 0.12, 1.15, -0.9), 90)
	prop("korean_fire_extinguisher_01", Vector3(x + 0.22, 0.0, -2.9), 70)
	# Pipe risers.
	kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe02", Vector3(x + 0.16, 1.0, -3.4), Vector3(0, 90, 0))
	kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe02", Vector3(x + 0.16, 2.9, -3.4), Vector3(0, 90, 0))
	kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe03", Vector3(x + 0.18, 0.7, -10.4), Vector3(0, 90, 0))


func _build_right_side() -> void:
	var x := HALF_W
	# Wide roller shutter in a recessed bay, with cyan neon above.
	var shutter := surf("painted_metal_shutter", {"uv_scale": 0.55, "tint": Color(0.5, 0.52, 0.56), "rough_scale": 0.7, "grime": 0.7})
	var zc := -2.0
	box(Vector3(0.1, 2.5, 3.0), Vector3(x - 0.03, 1.25, zc), shutter)
	var fr := metal(Color(0.06, 0.06, 0.065), 0.5)
	box(Vector3(0.2, 2.6, 0.16), Vector3(x - 0.06, 1.3, zc - 1.58), fr)
	box(Vector3(0.2, 2.6, 0.16), Vector3(x - 0.06, 1.3, zc + 1.58), fr)
	box(Vector3(0.26, 0.26, 3.32), Vector3(x - 0.09, 2.62, zc), fr)
	box(Vector3(0.12, 0.08, 2.9), Vector3(x - 0.1, 0.06, zc), metal(Color(0.2, 0.2, 0.2), 0.4))
	neon_sign("LOCKERS B2", Vector3(x - 0.1, 3.2, zc), -90, Color(0.1, 0.9, 1.0), 0.44, 3.6)
	var g := prop("rollershutter_door", Vector3(x - 0.02, 0, 2.3), -90)
	# Keep only the graffiti variant of the two doors in that file, centred.
	var plain := g.find_child("rollershutter_door", true, false)
	if plain:
		plain.visible = false
	g.position += Vector3(0, 0, -2.0)
	box(Vector3(0.14, 2.5, 0.1), Vector3(x - 0.05, 1.25, 1.7), fr)
	box(Vector3(0.14, 2.5, 0.1), Vector3(x - 0.05, 1.25, 2.95), fr)
	box(Vector3(0.14, 0.12, 1.35), Vector3(x - 0.05, 2.47, 2.32), fr)
	prop("utility_box_02", Vector3(x - 0.3, 0, -8.6), -90)
	prop("power_box_01", Vector3(x - 0.06, 1.75, -4.7), -90)
	prop("security_camera_01", Vector3(x - 0.3, 3.2, -11.2), 150, 1.2)
	stencil("NO LOITERING", Vector3(x - 0.012, 1.75, -9.9), Vector3(0, -90, 0), Color(0.78, 0.76, 0.68, 0.55), 52, 0.004)


func _build_ceiling_services() -> void:
	var length := Z_FRONT - Z_END
	var zc := (Z_FRONT + Z_END) * 0.5
	var pipe_a := surf("rusty_painted_metal", {"uv_scale": 0.8, "tint": Color(0.42, 0.36, 0.34)})
	var pipe_b := surf("green_metal_rust", {"uv_scale": 0.8, "tint": Color(0.45, 0.5, 0.48)})
	var steel := metal(Color(0.2, 0.2, 0.21), 0.4)
	# Pipe run along the left ceiling corner.
	cyl(0.11, length, Vector3(-HALF_W + 0.45, HEIGHT - 0.62, zc), Vector3(0, 0, 1), pipe_a)
	cyl(0.07, length, Vector3(-HALF_W + 0.72, HEIGHT - 0.58, zc), Vector3(0, 0, 1), pipe_b)
	cyl(0.045, length, Vector3(-HALF_W + 0.9, HEIGHT - 0.56, zc), Vector3(0, 0, 1), steel)
	var z := Z_FRONT - 2.0
	while z > Z_END:
		box(Vector3(0.8, 0.04, 0.06), Vector3(-HALF_W + 0.65, HEIGHT - 0.76, z), metal(Color(0.07, 0.07, 0.07), 0.6))
		box(Vector3(0.04, 0.3, 0.04), Vector3(-HALF_W + 1.02, HEIGHT - 0.6, z), metal(Color(0.07, 0.07, 0.07), 0.6))
		# Flange collars on the big pipe.
		cyl(0.135, 0.06, Vector3(-HALF_W + 0.45, HEIGHT - 0.62, z + 0.9), Vector3(0, 0, 1), steel)
		z -= 2.6
	# Rectangular air duct along the right side, built from kit sections.
	z = Z_FRONT - 1.4
	while z > Z_END + 1.0:
		kit_part("modular_airduct_rectangular_01", "modular_airduct_rectangular_01_tripple_01", Vector3(1.55, HEIGHT - 0.74, z))
		z -= 1.8
	# Cable tray down the middle-left with sagging cables.
	box(Vector3(0.3, 0.03, length), Vector3(-1.1, HEIGHT - 0.5, zc), metal(Color(0.09, 0.09, 0.095), 0.55))
	for i in 3:
		cyl(0.014, length, Vector3(-1.2 + i * 0.09, HEIGHT - 0.47, zc), Vector3(0, 0, 1), Mats.solid(Color(0.02, 0.02, 0.02), 0.6))


func _tube_fixture(pos: Vector3, energy: float, color: Color, along_x: bool = true) -> Array:
	var holder := Node3D.new()
	holder.position = pos
	if not along_x:
		holder.rotation_degrees.y = 90.0
	add_child(holder)
	box(Vector3(1.5, 0.07, 0.24), Vector3(0, 0, 0), metal(Color(0.12, 0.12, 0.125), 0.5), holder)
	var m := Mats.emissive_unique(color, 5.0 * clampf(energy, 0.3, 2.0))
	for o in [-0.06, 0.06]:
		var t := cyl(0.018, 1.36, Vector3(0, -0.055, o), Vector3(1, 0, 0), m, holder)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 9.5
	l.omni_attenuation = 1.35
	l.shadow_enabled = true
	l.shadow_bias = 0.05
	l.light_volumetric_fog_energy = 0.9
	l.position = Vector3(0, -0.28, 0)
	holder.add_child(l)
	return [l, m]


func _build_lights() -> void:
	var cool := Color(0.72, 0.93, 1.0)
	_tube_fixture(Vector3(0.1, HEIGHT - 0.5, 5.6), 2.6, cool)
	var f: Array = _tube_fixture(Vector3(0.0, HEIGHT - 0.5, -2.2), 1.9, cool)
	flicker_light = f[0]
	flicker_mat = f[1]
	_tube_fixture(Vector3(0.0, HEIGHT - 0.5, -9.4), 2.3, Color(0.8, 0.95, 1.0))
	# Reflection probe so metal and wet surfaces pick up the room.
	var probe := ReflectionProbe.new()
	probe.size = Vector3(HALF_W * 2.0 + 0.6, HEIGHT + 0.4, (Z_FRONT - Z_END) + 4.0)
	probe.position = Vector3(0, HEIGHT * 0.5, (Z_FRONT + Z_END) * 0.5 - 1.5)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.8
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func _build_props() -> void:
	# The "package": a hard case with a glowing seal, sitting mid-corridor.
	var hero := Node3D.new()
	hero.position = Vector3(0.95, 0, -3.6)
	hero.rotation_degrees.y = 24.0
	add_child(hero)
	var shell := surf("metal_plate_02", {"uv_scale": 1.6, "tint": Color(0.5, 0.52, 0.56), "rough_scale": 0.7})
	var dark := metal(Color(0.05, 0.05, 0.055), 0.45, 0.8)
	box(Vector3(0.95, 0.3, 0.6), Vector3(0, 0.17, 0), shell, hero)
	box(Vector3(0.95, 0.2, 0.6), Vector3(0, 0.47, 0), shell, hero)
	var seal := Mats.emissive_unique(Color(0.15, 0.95, 1.0), 7.0)
	box(Vector3(0.9, 0.035, 0.62), Vector3(0, 0.345, 0), seal, hero, false)
	box(Vector3(0.5, 0.012, 0.3), Vector3(0, 0.575, 0), seal, hero, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(0.12, 0.6, 0.12), Vector3(sx * 0.44, 0.3, sz * 0.265), dark, hero)
		box(Vector3(0.03, 0.05, 0.26), Vector3(sx * 0.49, 0.44, 0), dark, hero)
	box(Vector3(0.14, 0.1, 0.03), Vector3(-0.2, 0.36, 0.31), Mats.solid(Color(0.7, 0.3, 0.05), 0.5), hero)
	box(Vector3(0.14, 0.1, 0.03), Vector3(0.2, 0.36, 0.31), Mats.solid(Color(0.7, 0.3, 0.05), 0.5), hero)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.15, 0.95, 1.0)
	glow.light_energy = 0.9
	glow.omni_range = 3.0
	glow.position = Vector3(0, 0.75, 0)
	hero.add_child(glow)

	# Dressing along the walls.
	prop("trashbag", Vector3(-2.75, 0, 0.75), 20)
	prop("trashbag", Vector3(-2.4, 0, 0.6), 140, 0.9)
	prop("trashbag", Vector3(-2.8, 0, -0.45), 250, 1.1)
	prop("cardboard_box_01", Vector3(-2.7, 0, -1.2), 12, 1.25)
	prop("cardboard_box_01", Vector3(-2.72, 0.42, -1.15), -20, 1.0)
	prop("cardboard_box_01", Vector3(-2.3, 0, -1.7), 60, 1.1)
	prop("plastic_crate_01", Vector3(-2.75, 0, -2.4), 5, 1.2)
	prop("plastic_crate_01", Vector3(-2.75, 0.31, -2.4), -8, 1.2)
	prop("barrel_03", Vector3(2.65, 0, -4.7), 30)
	prop("barrel_03", Vector3(2.7, 0, -5.45), 110)
	prop("propane_tank", Vector3(2.3, 0, -5.0), 0)
	prop("hand_truck", Vector3(2.75, 0, 4.2), -100)
	prop("industrial_storage_cart", Vector3(2.3, 0, -7.2), -90, 0.9)
	prop("metal_jerrycan", Vector3(2.35, 0, -8.4), 40)
	prop("old_tyre", Vector3(2.85, 0.3, -9.3), 80, 1.0, Vector3(0, 0, 12))
	prop("cement_bag", Vector3(-2.6, 0, -9.3), 80)
	prop("cement_bag", Vector3(-2.55, 0.18, -9.35), 95)
	prop("portable_generator", Vector3(-2.55, 0, 4.6), 95)
	prop("WetFloorSign_01", Vector3(-0.9, 0, -1.4), 35)
	prop("concrete_road_barrier", Vector3(-2.0, 0, -11.2), 8)
	prop("industrial_pastic_container", Vector3(2.7, 0, -10.6), 0)
	prop("old_military_crate", Vector3(1.9, 0, 3.1), 70)
	prop("metal_tool_chest", Vector3(-2.65, 0, -5.2), 100)
	prop("caged_hanging_light", Vector3(2.3, HEIGHT - 0.45, -10.6), 0)


func _build_litter() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(0.21, 0.297)
	var mats: Array[StandardMaterial3D] = []
	for c in [Color(0.42, 0.42, 0.4), Color(0.33, 0.33, 0.32), Color(0.38, 0.34, 0.27), Color(0.26, 0.27, 0.29)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.75
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats.append(m)
	for i in 46:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mats[rng.randi() % mats.size()]
		# More litter toward the walls and near the elevator.
		var x := rng.randf_range(-HALF_W + 0.3, HALF_W - 0.3)
		if rng.randf() < 0.5:
			x = signf(x) * rng.randf_range(1.6, HALF_W - 0.3)
		mi.position = Vector3(x, 0.004 + i * 0.0002, rng.randf_range(Z_END + 0.4, Z_FRONT - 2.5))
		mi.rotation_degrees = Vector3(-90 + rng.randf_range(-4, 4), rng.randf_range(0, 360), rng.randf_range(-3, 3))
		var s := rng.randf_range(0.6, 1.3)
		mi.scale = Vector3(s, s * rng.randf_range(0.5, 1.0), 1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 80.0
	add_child(cam)
	match shot:
		"tp":
			cam.position = Vector3(1.35, 1.72, 6.1)
			cam.look_at(Vector3(-0.15, 1.25, -8.0))
		"close":
			cam.fov = 48.0
			cam.position = Vector3(-0.6, 1.5, -2.4)
			cam.look_at(Vector3(0.6, 1.15, -12.0))
		_:
			cam.position = Vector3(0.45, 1.55, 6.6)
			cam.look_at(Vector3(-0.1, 1.3, -12.0))
	cam.current = true


func _build_characters() -> void:
	# Player in the foreground (third-person framing), officers further in.
	var player := Humanoid.create("res://assets/characters/player.glb")
	player.position = Vector3(0.35, 0, 3.4)
	player.face(Vector3(-0.1, 0, -1))
	add_child(player)
	player.play("idle")
	player.seek(0.6)
	var swat := Humanoid.create("res://assets/characters/cop_swat.glb")
	swat.position = Vector3(-2.15, 0, -6.9)
	swat.face(Vector3(-1, 0, -0.1))
	add_child(swat)
	swat.play("interact")
	swat.seek(0.9)
	var cop := Humanoid.create("res://assets/characters/cop_a.glb")
	cop.position = Vector3(1.75, 0, -9.6)
	cop.face(Vector3(-0.5, 0, 1))
	add_child(cop)
	cop.play("fold")
	cop.seek(0.3)

class_name BuildKit
extends RefCounted
## Helpers for building scenes in code: world-mapped PBR surfaces from the
## Poly Haven scans, boxes/cylinders with optional collision, props, signage.

const TEX := "res://assets/polyhaven/textures/"
const MODELS := "res://assets/polyhaven/models/"

var root: Node3D
var colliders: StaticBody3D
var unit_box := BoxMesh.new()
var world_shader: Shader = preload("res://shaders/pbr_world.gdshader")
var _cache := {}


func _init(root_node: Node3D) -> void:
	root = root_node
	colliders = StaticBody3D.new()
	colliders.name = "Colliders"
	colliders.collision_layer = Game.L_WORLD
	colliders.collision_mask = 0
	root.add_child(colliders)


## Frees instanced kit sources. Call when the scene is torn down.
func dispose() -> void:
	for k in _cache.keys():
		if _cache[k] is Node:
			(_cache[k] as Node).free()
	_cache.clear()


func surf(tex_name: String, opts: Dictionary = {}) -> ShaderMaterial:
	var key := tex_name + str(opts)
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = world_shader
	var base := TEX + tex_name + "/" + tex_name
	m.set_shader_parameter("albedo_tex", load(base + "_diff.jpg"))
	m.set_shader_parameter("normal_tex", load(base + "_nor.jpg"))
	m.set_shader_parameter("arm_tex", load(base + "_arm.jpg"))
	m.set_shader_parameter("puddle_tex", Mats.puddle_tex())
	for k in opts.keys():
		m.set_shader_parameter(k, opts[k])
	_cache[key] = m
	return m


func metal(color: Color, rough: float = 0.45, metallic: float = 0.9) -> StandardMaterial3D:
	return Mats.solid(color, rough, metallic)


func collider(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	colliders.add_child(cs)


func box(size: Vector3, pos: Vector3, mat: Material, solid: bool = false, parent: Node3D = null, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = unit_box
	mi.scale = size
	mi.position = pos
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else root).add_child(mi)
	if solid:
		collider(size, pos)
	return mi


func cyl(radius: float, length: float, pos: Vector3, axis: Vector3, mat: Material, parent: Node3D = null, segments: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = segments
	c.rings = 1
	mi.mesh = c
	mi.position = pos
	if absf(axis.x) > 0.5:
		mi.rotation_degrees = Vector3(0, 0, 90)
	elif absf(axis.z) > 0.5:
		mi.rotation_degrees = Vector3(90, 0, 0)
	mi.material_override = mat
	(parent if parent else root).add_child(mi)
	return mi


func prop(model: String, pos: Vector3, yaw_deg: float = 0.0, scl: float = 1.0, tilt: Vector3 = Vector3.ZERO) -> Node3D:
	var path := MODELS + model + "/" + model + ".gltf"
	var scene: PackedScene = load(path)
	var n := scene.instantiate() as Node3D
	n.position = pos
	n.rotation_degrees = Vector3(tilt.x, yaw_deg, tilt.z)
	n.scale = Vector3(scl, scl, scl)
	root.add_child(n)
	return n


## One named piece out of a modular kit, re-centred on its own origin.
func kit_part(model: String, part: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var key := "kit:" + model
	if not _cache.has(key):
		_cache[key] = (load(MODELS + model + "/" + model + ".gltf") as PackedScene).instantiate()
	var src: Node = _cache[key]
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
	root.add_child(holder)
	mi.position = -c
	holder.add_child(mi)
	return mi


func stencil(text: String, pos: Vector3, rot_deg: Vector3, color: Color, size: int = 96, px: float = 0.004) -> Label3D:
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
	root.add_child(l)
	return l


## Fake instrument read-out for decorative consoles.
func screen_material(seed_v: int, color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var w := 160
	var h := 100
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(color.darkened(0.88))
	var bright := color
	var mid := color.darkened(0.45)
	img.fill_rect(Rect2i(4, 4, w - 8, 9), mid)
	img.fill_rect(Rect2i(6, 6, 40, 5), bright)
	img.fill_rect(Rect2i(6, 18, 70, 46), mid.darkened(0.5))
	for i in 5:
		var bx := 12 + i * 13
		var bh := r.randi_range(8, 38)
		img.fill_rect(Rect2i(bx, 60 - bh, 8, bh), bright)
	for row in 9:
		var y := 18 + row * 6
		var length := r.randi_range(20, 68)
		img.fill_rect(Rect2i(84, y, length, 3), bright if row % 3 == 0 else mid)
	for i in 4:
		img.fill_rect(Rect2i(6 + i * 38, 72, 32, 20), mid.darkened(0.3))
		img.fill_rect(Rect2i(9 + i * 38, 75, r.randi_range(8, 26), 4), bright)
		img.fill_rect(Rect2i(9 + i * 38, 82, r.randi_range(8, 26), 3), mid)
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
	m.emission_energy_multiplier = energy
	m.roughness = 0.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


func hazard_material() -> StandardMaterial3D:
	if _cache.has("hazard"):
		return _cache["hazard"]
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
	_cache["hazard"] = m
	return m


func stain(pos: Vector3, size: Vector3, rot_deg: Vector3, darkness: float = 0.8) -> void:
	if not _cache.has("stain_tex"):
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
		_cache["stain_tex"] = ImageTexture.create_from_image(img)
	var d := Decal.new()
	d.texture_albedo = _cache["stain_tex"]
	d.size = size
	d.position = pos
	d.rotation_degrees = rot_deg
	d.albedo_mix = darkness
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	root.add_child(d)

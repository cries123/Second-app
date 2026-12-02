extends Node3D
## Stills built toward the concept targets in docs/concepts that are not part
## of the playable boat yet: the heavy dive suit in an airlock, and the biolab
## vault door with a security drone.
##
##   godot --path . res://showcase/targets.tscn -- --shot=suit|suit_plain|vault --out=/abs/file.png --frames=36

var k: BuildKit
var rng := RandomNumberGenerator.new()
var shot := "suit"
var shot_frames := 36
var shot_out := ""
var _frame := 0
var cam: Camera3D
var env: Environment
var _unit_box := BoxMesh.new()


func _ready() -> void:
	rng.seed = 77
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--frames="):
			shot_frames = int(a.substr(9))
		elif a.begins_with("--out="):
			shot_out = a.substr(6)
	k = BuildKit.new(self)
	cam = Camera3D.new()
	cam.near = 0.04
	cam.far = 200.0
	add_child(cam)
	cam.current = true
	if shot == "vault":
		_build_vault()
	elif shot == "suit_plain":
		_build_suit_plain([["idle", 0.4, Vector3(0, 0, 1)], ["idle", 0.4, Vector3(0.75, 0, 1)], ["idle", 0.4, Vector3(-0.2, 0, -1)]])
	elif shot == "suit_poses":
		_build_suit_plain([["walk", 0.3, Vector3(0.9, 0, 1)], ["interact", 0.9, Vector3(-0.5, 0, 1)], ["jog", 0.25, Vector3(1, 0, 0.25)]])
	else:
		_build_airlock()


func _exit_tree() -> void:
	if k:
		k.dispose()


func _process(_delta: float) -> void:
	_frame += 1
	if _frame >= shot_frames:
		var img := get_viewport().get_texture().get_image()
		var out := shot_out if shot_out != "" else "user://target_%s.png" % shot
		img.save_png(out)
		print("saved ", out)
		get_tree().quit()


# ------------------------------------------------------------------ helpers

func _environment(water: bool) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.4, 0.45) if water else Color(0.35, 0.4, 0.42)
	env.ambient_light_energy = 0.14 if water else 0.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3
	env.tonemap_white = 8.0
	env.ssao_enabled = true
	env.ssao_intensity = 3.0
	env.ssil_enabled = true
	env.ssr_enabled = not water
	env.sdfgi_enabled = not water
	env.sdfgi_min_cell_size = 0.1
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.06
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.2
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.7)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.016 if water else 0.009
	env.volumetric_fog_albedo = Color(0.2, 0.42, 0.46) if water else Color(0.8, 0.85, 0.88)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 40.0 if water else 14.0
	env.volumetric_fog_ambient_inject = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _omni(pos: Vector3, color: Color, energy: float, rng_m: float, shadows: bool = false, fog: float = 1.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadows
	l.light_volumetric_fog_energy = fog
	l.position = pos
	add_child(l)
	return l


func _mesh(mesh: Mesh, mat: Material, xf: Transform3D, parent: Node3D = self, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _pbr(tex: String, tint: Color, tile: float, rough_mul: float = 1.0) -> StandardMaterial3D:
	# Object-space textured metal for round and rotated parts.
	var m := StandardMaterial3D.new()
	var base := BuildKit.TEX + tex + "/" + tex
	m.albedo_texture = load(base + "_diff.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "_nor.jpg")
	m.roughness_texture = load(base + "_arm.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough_mul
	m.metallic_texture = load(base + "_arm.jpg")
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tile, tile, tile)
	return m


## A heavy round pressure door facing +Z, centred on the origin of the
## returned node. `r` is the door's radius.
func _pressure_door(r: float, rust: StandardMaterial3D, dark: Material, stripes: bool) -> Node3D:
	var n := Node3D.new()
	var face_z := Basis(Vector3.RIGHT, PI * 0.5)   # turns a cylinder's axis from Y to Z
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = r * 0.16
	disc.radial_segments = 48
	_mesh(disc, rust, Transform3D(face_z, Vector3.ZERO), n)
	var rim := TorusMesh.new()
	rim.inner_radius = r * 0.9
	rim.outer_radius = r * 1.06
	rim.rings = 48
	_mesh(rim, rust, Transform3D(face_z, Vector3(0, 0, r * 0.06)), n)
	var inner := TorusMesh.new()
	inner.inner_radius = r * 0.52
	inner.outer_radius = r * 0.58
	inner.rings = 40
	_mesh(inner, rust, Transform3D(face_z, Vector3(0, 0, r * 0.09)), n)
	# Rivets round the rim.
	var rivet := SphereMesh.new()
	rivet.radius = r * 0.022
	rivet.height = r * 0.044
	for i in 28:
		var a := i * TAU / 28.0
		_mesh(rivet, dark, Transform3D(Basis.IDENTITY, Vector3(cos(a) * r * 0.8, sin(a) * r * 0.8, r * 0.085)), n)
	# Locking bars crossing the door, and a hazard band across the middle.
	for ang in [0.0, 60.0, -60.0]:
		var bar := _mesh(_unit_box, rust, Transform3D(Basis(Vector3.BACK, deg_to_rad(ang)).scaled_local(Vector3(r * 1.84, r * 0.07, r * 0.07)), Vector3(0, 0, r * 0.13)), n)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if stripes:
		_mesh(_unit_box, k.hazard_material(), Transform3D(Basis.IDENTITY.scaled(Vector3(r * 1.5, r * 0.13, r * 0.02)), Vector3(0, -r * 0.24, r * 0.095)), n)
		_mesh(_unit_box, k.hazard_material(), Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.5, r * 0.5, r * 0.02)), Vector3(-r * 0.62, r * 0.2, r * 0.095)), n)
	# Hand wheel in the centre.
	var hub := CylinderMesh.new()
	hub.top_radius = r * 0.1
	hub.bottom_radius = r * 0.13
	hub.height = r * 0.2
	_mesh(hub, dark, Transform3D(face_z, Vector3(0, 0, r * 0.2)), n)
	var wheel := TorusMesh.new()
	wheel.inner_radius = r * 0.25
	wheel.outer_radius = r * 0.3
	wheel.rings = 32
	_mesh(wheel, dark, Transform3D(face_z, Vector3(0, 0, r * 0.27)), n)
	for i in 6:
		var a := i * PI / 6.0
		_mesh(_unit_box, dark, Transform3D(Basis(Vector3.BACK, a).scaled_local(Vector3(r * 0.55, r * 0.035, r * 0.035)), Vector3(0, 0, r * 0.27)), n)
	# Hinges on the right.
	for sy in [-1.0, 1.0]:
		_mesh(_unit_box, rust, Transform3D(Basis.IDENTITY.scaled(Vector3(r * 0.5, r * 0.2, r * 0.12)), Vector3(r * 1.0, sy * r * 0.42, r * 0.06)), n)
		var pin := CylinderMesh.new()
		pin.top_radius = r * 0.07
		pin.bottom_radius = r * 0.07
		pin.height = r * 0.3
		_mesh(pin, dark, Transform3D(Basis.IDENTITY, Vector3(r * 1.25, sy * r * 0.42, r * 0.08)), n)
	return n


# ------------------------------------------------------------------ the dive suit in an airlock

func _build_airlock() -> void:
	_environment(false)
	var rust := k.surf("rusty_painted_metal", {"uv_scale": 0.5, "tint": Color(0.42, 0.36, 0.33), "grime": 0.8, "wetness": 0.5, "normal_depth": 1.4})
	var plate := k.surf("metal_plate_02", {"uv_scale": 0.6, "tint": Color(0.5, 0.5, 0.52), "grime": 0.7, "wetness": 0.4, "normal_depth": 1.4})
	var deck := k.surf("metal_plate", {"uv_scale": 0.9, "tint": Color(0.5, 0.5, 0.5), "wetness": 0.8, "puddles": 0.5})
	var frame := k.surf("green_metal_rust", {"uv_scale": 0.7, "tint": Color(0.36, 0.34, 0.33), "wetness": 0.4})
	var dark := k.metal(Color(0.07, 0.07, 0.075), 0.5, 0.85)
	var hw := 1.7
	var h := 2.7
	var z0 := -4.2
	var z1 := 3.0
	k.box(Vector3(hw * 2.0 + 0.6, 0.3, z1 - z0), Vector3(0, -0.15, (z0 + z1) * 0.5), deck)
	k.box(Vector3(hw * 2.0 + 0.6, 0.3, z1 - z0), Vector3(0, h + 0.15, (z0 + z1) * 0.5), plate)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(0.3, h, z1 - z0), Vector3(sx * (hw + 0.15), h * 0.5, (z0 + z1) * 0.5), rust)
	k.box(Vector3(hw * 2.0 + 0.6, h, 0.3), Vector3(0, h * 0.5, z0 - 0.15), plate)
	# Arched frames along the chamber.
	var z := z0 + 0.5
	while z < z1:
		for sx in [-1.0, 1.0]:
			k.box(Vector3(0.2, h, 0.16), Vector3(sx * (hw - 0.1), h * 0.5, z), frame)
			var g := k.box(Vector3(0.6, 0.16, 0.16), Vector3(sx * (hw - 0.36), h - 0.28, z), frame)
			g.rotation_degrees.z = 38.0 * sx
		k.box(Vector3(hw * 2.0, 0.18, 0.16), Vector3(0, h - 0.09, z), frame)
		z += 1.45
	# The inner door behind the diver.
	var door := _pressure_door(1.05, _pbr("rusty_metal_02", Color(0.42, 0.38, 0.35), 1.2), dark, false)
	door.position = Vector3(0.55, 1.2, z0 + 0.1)
	add_child(door)
	# Pipes, gauges and chains.
	var pipe := _pbr("rusty_painted_metal", Color(0.4, 0.34, 0.3), 2.0)
	for i in 3:
		k.cyl(0.05 + i * 0.015, z1 - z0, Vector3(hw - 0.14 - i * 0.02, 1.5 + i * 0.26, (z0 + z1) * 0.5), Vector3(0, 0, 1), pipe)
		k.cyl(0.04, z1 - z0, Vector3(-hw + 0.12, 1.9 + i * 0.2, (z0 + z1) * 0.5), Vector3(0, 0, 1), pipe)
	k.cyl(0.07, h, Vector3(-hw + 0.3, h * 0.5, z0 + 0.45), Vector3(0, 1, 0), pipe)
	for gy in [1.3, 1.62]:
		k.cyl(0.09, 0.05, Vector3(-hw + 0.3, gy, z0 + 0.56), Vector3(0, 0, 1), Mats.solid(Color(0.7, 0.66, 0.5), 0.4))
	for cx in [-0.9, 1.1]:
		k.cyl(0.012, 1.1, Vector3(cx, h - 0.55, -1.6), Vector3(0, 1, 0), dark)
	k.cyl(0.11, 0.9, Vector3(-1.25, 0.45, -3.3), Vector3(0, 1, 0), pipe)
	# Shallow water sloshing over the deck.
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(hw * 2.0, z1 - z0)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.03, 0.08, 0.09, 0.7)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.04
	water.material_override = wm
	water.position = Vector3(0, 0.035, (z0 + z1) * 0.5)
	add_child(water)

	# The diver.
	var suit := DiverSuit.spawn(true)
	var diver: Humanoid = suit["body"]
	diver.position = Vector3(0.0, 0.0, -1.5)
	add_child(diver)
	for lamp in suit["lamps"]:
		(lamp as SpotLight3D).light_energy = 2.5
		(lamp as SpotLight3D).light_volumetric_fog_energy = 0.35
	(suit["lens"] as StandardMaterial3D).emission_energy_multiplier = 3.5
	diver.play("idle")
	diver.seek(0.4)

	# Light: a pale shaft from the hatch above, and a dim work lamp.
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(0.82, 0.92, 0.95)
	shaft.light_energy = 7.0
	shaft.spot_range = 5.0
	shaft.spot_angle = 36.0
	shaft.shadow_enabled = true
	shaft.light_volumetric_fog_energy = 5.0
	shaft.position = Vector3(0.1, h - 0.05, -1.9)
	shaft.rotation_degrees = Vector3(-90, 0, 0)
	add_child(shaft)
	k.box(Vector3(0.7, 0.04, 0.5), Vector3(0.1, h - 0.02, -1.9), Mats.emissive(Color(0.8, 0.92, 0.95), 1.2), false, null, false)
	_omni(Vector3(0.9, 1.75, 0.7), Color(1.0, 0.86, 0.66), 2.0, 5.5, true, 0.15)
	_omni(Vector3(-1.1, 1.2, 0.2), Color(0.55, 0.8, 0.9), 0.5, 4.0, false, 0.1)
	_omni(Vector3(-1.2, 0.9, -3.4), Color(0.4, 0.8, 0.9), 0.35, 4.0, false, 0.3)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(hw * 2.0 + 0.4, h + 0.3, z1 - z0 + 0.4)
	probe.position = Vector3(0, h * 0.5, (z0 + z1) * 0.5)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.7
	add_child(probe)

	cam.fov = 56.0
	cam.position = Vector3(0.15, 1.48, 1.2)
	cam.look_at(Vector3(0.0, 1.22, -1.5))


# ------------------------------------------------------------------ the suit on its own

## The dive suit with nothing around it: flat studio light, no fog, shown
## from the front, three-quarter and back.
func _build_suit_plain(poses: Array) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.82)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	# A plain overcast sky, used only for reflections, so metal has something to mirror.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.62, 0.66, 0.7)
	sky_mat.sky_horizon_color = Color(0.5, 0.52, 0.54)
	sky_mat.ground_bottom_color = Color(0.16, 0.17, 0.18)
	sky_mat.ground_horizon_color = Color(0.4, 0.42, 0.44)
	sky_mat.sun_angle_max = 0.0
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 32, 0)
	key.light_energy = 1.5
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, -120, 0)
	fill.light_energy = 0.45
	add_child(fill)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(30, 30)
	_mesh(floor_mesh, Mats.solid(Color(0.26, 0.28, 0.3), 0.9), Transform3D.IDENTITY)
	for i in poses.size():
		var diver: Humanoid = DiverSuit.spawn(false)["body"]
		diver.position = Vector3((i - 1) * 1.2, 0, 0)
		diver.face(poses[i][2])
		add_child(diver)
		diver.play(poses[i][0])
		diver.seek(poses[i][1])
		diver.anim.pause()
	cam.fov = 34.0
	cam.position = Vector3(0, 1.2, 5.1)
	cam.look_at(Vector3(0, 1.0, 0))


# ------------------------------------------------------------------ the vault door and its drone

func _build_vault() -> void:
	_environment(true)
	var rust := _pbr("rusty_metal_02", Color(0.42, 0.37, 0.33), 1.0)
	var wall := _pbr("metal_plate_02", Color(0.3, 0.33, 0.33), 0.5)
	var dark := k.metal(Color(0.06, 0.065, 0.07), 0.5, 0.85)
	# The wreck's hull around the door, and the sea floor.
	_mesh(_unit_box, wall, Transform3D(Basis.IDENTITY.scaled(Vector3(9.0, 7.0, 1.0)), Vector3(-1.6, 2.4, -0.6)))
	_mesh(_unit_box, wall, Transform3D(Basis(Vector3.UP, deg_to_rad(-64.0)).scaled_local(Vector3(9.0, 8.0, 1.0)), Vector3(4.6, 2.8, -4.2)))
	_mesh(_unit_box, wall, Transform3D(Basis.IDENTITY.scaled(Vector3(4.2, 1.0, 1.6)), Vector3(-1.6, 4.6, -0.2)))
	for px in [-3.9, 0.7]:
		_mesh(_unit_box, rust, Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 5.0, 0.7)), Vector3(px, 1.6, 0.05)))
	var floor_m := StandardMaterial3D.new()
	floor_m.albedo_color = Color(0.07, 0.085, 0.08)
	floor_m.albedo_texture = Mats._detail_albedo()
	floor_m.roughness = 0.95
	floor_m.uv1_triplanar = true
	floor_m.uv1_scale = Vector3(0.3, 0.3, 0.3)
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	_mesh(pm, floor_m, Transform3D(Basis.IDENTITY, Vector3(0, -1.2, 0)))
	_mesh(_unit_box, wall, Transform3D(Basis.IDENTITY.scaled(Vector3(5.0, 0.4, 3.0)), Vector3(-1.6, -1.05, 1.0)))

	var door := _pressure_door(1.75, rust, dark, true)
	door.position = Vector3(-1.6, 1.25, 0.0)
	add_child(door)
	# Side latch arm, as on the target.
	_mesh(_unit_box, rust, Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 0.22, 0.22)), Vector3(-3.3, 1.25, 0.32)))
	_mesh(_unit_box, dark, Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 0.7, 0.3)), Vector3(-3.95, 1.25, 0.3)))

	# Barnacles crusting the door and frame.
	var barnacle := Mats.rough(Color(0.5, 0.48, 0.42), 0.95, 2.0)
	var bm := SphereMesh.new()
	bm.radius = 1.0
	bm.height = 1.4
	bm.radial_segments = 8
	bm.rings = 4
	for cluster in [Vector3(-2.6, 2.3, 0.2), Vector3(-0.5, 0.2, 0.25), Vector3(-2.9, 0.1, 0.2), Vector3(-1.3, 1.35, 0.5), Vector3(0.75, 2.6, 0.45), Vector3(-3.9, 2.9, 0.45), Vector3(-0.4, 2.6, 0.2)]:
		for i in 22:
			var s := rng.randf_range(0.03, 0.075)
			var p: Vector3 = cluster + Vector3(rng.randf_range(-0.34, 0.34), rng.randf_range(-0.34, 0.34), rng.randf_range(-0.03, 0.05))
			_mesh(bm, barnacle, Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), p), self, false)

	# Kelp and glowing growth round the base and up the left side.
	var kelp := Mats.solid(Color(0.02, 0.05, 0.035), 0.8)
	var glow := Mats.emissive(Color(0.12, 0.8, 0.85), 1.5)
	for i in 70:
		var left := i % 3 != 0
		var bx := rng.randf_range(-5.6, -3.4) if left else rng.randf_range(-3.2, 1.6)
		var by := -1.1 + (rng.randf_range(0.0, 2.6) if left else 0.0)
		var bz := rng.randf_range(0.3, 1.9)
		var hgt := rng.randf_range(0.5, 1.8)
		var lit := rng.randf() < 0.3
		if lit:
			hgt *= 0.45
		# Each frond is three short pieces that lean a little more as they rise.
		var yaw := rng.randf_range(0, TAU)
		var lean := rng.randf_range(-0.35, 0.35)
		var base := Vector3(bx, by, bz)
		for seg in 3:
			var piece := hgt / 3.0
			var bas := Basis.from_euler(Vector3(0, yaw, lean * (seg + 1) * 0.6))
			var centre := base + bas * Vector3(0, piece * 0.5, 0)
			var blade := _mesh(_unit_box, glow if lit else kelp,
				Transform3D(bas.scaled_local(Vector3((0.05 if lit else 0.1) * (1.0 - seg * 0.25), piece, 0.012)), centre), self, false)
			blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			base += bas * Vector3(0, piece, 0)
	_omni(Vector3(-4.6, 0.2, 1.5), Color(0.15, 0.95, 1.0), 1.0, 5.0, false, 0.3)
	_omni(Vector3(-1.2, -0.7, 1.4), Color(0.15, 0.95, 1.0), 0.6, 4.0, false, 0.2)

	_build_drone(Vector3(2.5, 2.3, 1.6))
	_omni(Vector3(1.7, 2.9, 3.1), Color(0.7, 0.9, 1.0), 5.0, 5.5, true, 0.1)

	# The diver's torch, held low on the right, and its beam on the door.
	var torch := SpotLight3D.new()
	torch.light_color = Color(0.82, 0.93, 1.0)
	torch.light_energy = 30.0
	torch.spot_range = 16.0
	torch.spot_angle = 24.0
	torch.shadow_enabled = true
	torch.light_volumetric_fog_energy = 2.2
	torch.position = Vector3(0.9, 0.35, 4.1)
	add_child(torch)
	torch.look_at(Vector3(-0.9, 1.2, 0.3))
	var body := CylinderMesh.new()
	body.top_radius = 0.07
	body.bottom_radius = 0.055
	body.height = 0.5
	var tb := _mesh(body, dark, Transform3D(Basis.IDENTITY, Vector3(0.9, 0.35, 4.1)))
	tb.look_at(Vector3(-0.9, 1.2, 0.3))
	tb.rotate_object_local(Vector3.RIGHT, -PI * 0.5)
	var fill := SpotLight3D.new()
	fill.light_color = Color(0.45, 0.75, 0.85)
	fill.light_energy = 5.0
	fill.spot_range = 14.0
	fill.spot_angle = 55.0
	fill.light_volumetric_fog_energy = 0.1
	fill.position = Vector3(0.6, 2.2, 5.0)
	add_child(fill)
	fill.look_at(Vector3(-0.5, 1.4, 0.0))

	# Bubbles and drifting snow.
	var bubbles := GPUParticles3D.new()
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(5.0, 3.0, 1.8)
	pmat.direction = Vector3(0, 1, 0)
	pmat.spread = 20.0
	pmat.gravity = Vector3(0, 0.25, 0)
	pmat.initial_velocity_min = 0.05
	pmat.initial_velocity_max = 0.3
	pmat.scale_min = 0.4
	pmat.scale_max = 2.2
	bubbles.process_material = pmat
	bubbles.amount = 900
	bubbles.lifetime = 8.0
	bubbles.preprocess = 8.0
	bubbles.position = Vector3(0.5, 1.6, 1.7)
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(0.85, 0.95, 1.0)
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.emission_enabled = true
	qm.emission = Color(0.5, 0.8, 0.9)
	qm.emission_energy_multiplier = 0.08
	q.material = qm
	bubbles.draw_pass_1 = q
	add_child(bubbles)

	_visor()
	cam.fov = 64.0
	cam.position = Vector3(0.7, 1.2, 4.9)
	cam.look_at(Vector3(0.2, 1.4, 0.0))


func _build_drone(at: Vector3) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation_degrees = Vector3(6, -62, -4)
	add_child(n)
	var shell := _pbr("metal_plate_02", Color(0.5, 0.52, 0.55), 1.2, 0.8)
	var dark := k.metal(Color(0.05, 0.05, 0.055), 0.45, 0.9)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	# Hull: a flattened shell with a darker belly.
	_mesh(sm, shell, Transform3D(Basis.IDENTITY.scaled(Vector3(0.72, 0.42, 1.0)), Vector3(0, 0.08, 0)), n)
	_mesh(sm, dark, Transform3D(Basis.IDENTITY.scaled(Vector3(0.6, 0.3, 0.86)), Vector3(0, -0.12, 0.02)), n)
	# The eye.
	var eye := Mats.emissive(Color(1.0, 0.2, 0.08), 1.7)
	_mesh(sm, dark, Transform3D(Basis.IDENTITY.scaled(Vector3(0.26, 0.26, 0.16)), Vector3(0, -0.05, 0.9)), n)
	_mesh(sm, eye, Transform3D(Basis.IDENTITY.scaled(Vector3(0.13, 0.13, 0.08)), Vector3(0, -0.05, 1.0)), n, false)
	var el := OmniLight3D.new()
	el.light_color = Color(1.0, 0.2, 0.08)
	el.light_energy = 0.6
	el.omni_range = 3.5
	el.light_volumetric_fog_energy = 0.5
	el.position = Vector3(0, -0.05, 1.3)
	n.add_child(el)
	# Twin guns slung under the nose.
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.045
	barrel.bottom_radius = 0.055
	barrel.height = 1.0
	var along_z := Basis(Vector3.RIGHT, PI * 0.5)
	for sx in [-1.0, 1.0]:
		_mesh(barrel, dark, Transform3D(along_z, Vector3(sx * 0.2, -0.42, 0.75)), n)
		_mesh(_unit_box, dark, Transform3D(Basis.IDENTITY.scaled(Vector3(0.16, 0.2, 0.5)), Vector3(sx * 0.2, -0.36, 0.3)), n)
	_mesh(_unit_box, shell, Transform3D(Basis.IDENTITY.scaled(Vector3(0.62, 0.12, 0.34)), Vector3(0, -0.3, 0.3)), n)
	# Thrusters with a hot glow, and fins.
	var nozzle := CylinderMesh.new()
	nozzle.top_radius = 0.13
	nozzle.bottom_radius = 0.17
	nozzle.height = 0.4
	var hot := Mats.emissive(Color(1.0, 0.55, 0.3), 6.0)
	for sx in [-1.0, 1.0]:
		_mesh(nozzle, dark, Transform3D(along_z, Vector3(sx * 0.62, -0.08, -0.72)), n)
		_mesh(sm, hot, Transform3D(Basis.IDENTITY.scaled(Vector3(0.09, 0.09, 0.05)), Vector3(sx * 0.62, -0.08, -0.93)), n, false)
		_mesh(_unit_box, shell, Transform3D(Basis(Vector3.BACK, sx * 0.5).scaled_local(Vector3(0.5, 0.04, 0.36)), Vector3(sx * 0.6, 0.12, -0.3)), n)
	_mesh(_unit_box, shell, Transform3D(Basis.IDENTITY.scaled(Vector3(0.04, 0.34, 0.44)), Vector3(0, 0.5, -0.45)), n)


## A helmet-visor frame over the picture.
func _visor() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = pow(pow(abs(p.x), 4.5) + pow(abs(p.y), 4.5), 1.0 / 4.5);
	float edge = smoothstep(0.84, 1.0, d);
	float line = (1.0 - smoothstep(0.004, 0.008, abs(d - 0.8))) * 0.25;
	COLOR = vec4(vec3(0.1, 0.75, 0.8) * line, max(edge, line));
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	rect.material = m
	layer.add_child(rect)

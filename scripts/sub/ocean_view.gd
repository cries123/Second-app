class_name OceanView
extends Node3D
## What the crew sees through the windshield: the trench drawn in 3D around
## the boat. The boat's interior never moves; instead this whole scene is
## shifted and turned each frame so the right piece of ocean is outside the
## glass. Layout comes from OceanSim (rocks, wrecks, buoy, rival, torpedoes).

const FLOOR_Y := -20.0
const HULL_CENTRE := Vector3(0, 0, 2.25)
## The buoy tower stands a little north of the docking point, so it is the
## first thing in the headlights when a raid begins.
const BUOY_OFFSET := Vector2(0, 36)

var root: Node3D
var rival_node: Node3D
var torp_nodes: Array[Node3D] = []
var snow: GPUParticles3D
var snow_mat: ParticleProcessMaterial
var buoy_light: OmniLight3D
var buoy_glow: StandardMaterial3D
var leviathan: Node3D
var built_seed := -1
var _t := 0.0
var _rock_meshes: Array[ArrayMesh] = []
var _mat_cache := {}


static func to3(v: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(v.x, y, -v.y)


func _ready() -> void:
	# Thick water outside, clear air inside the hull.
	var water := FogVolume.new()
	water.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	water.size = Vector3(180, 70, 180)
	water.position = Vector3(0, 6, -30)
	var wm := FogMaterial.new()
	wm.density = 0.018
	wm.albedo = Color(0.14, 0.34, 0.38)
	water.material = wm
	add_child(water)
	var air := FogVolume.new()
	air.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	air.size = Vector3(5.0, 2.9, 18.0)
	air.position = Vector3(0, 1.25, 2.25)
	var am := FogMaterial.new()
	am.density = -0.018
	air.material = am
	add_child(air)

	# Marine snow drifting past the bow.
	snow = GPUParticles3D.new()
	snow_mat = ParticleProcessMaterial.new()
	snow_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_mat.emission_box_extents = Vector3(10, 5, 15)
	snow_mat.direction = Vector3(0, 0, 1)
	snow_mat.spread = 12.0
	snow_mat.gravity = Vector3(0, -0.05, 0)
	snow_mat.initial_velocity_min = 0.1
	snow_mat.initial_velocity_max = 0.4
	snow_mat.scale_min = 0.5
	snow_mat.scale_max = 1.8
	snow.process_material = snow_mat
	snow.amount = 2200
	snow.lifetime = 6.0
	snow.preprocess = 6.0
	snow.position = Vector3(0, 1.6, -23.5)
	snow.visibility_aabb = AABB(Vector3(-30, -20, -40), Vector3(60, 40, 90))
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var dot_grad := Gradient.new()
	dot_grad.set_color(0, Color(1, 1, 1, 1))
	dot_grad.set_color(1, Color(1, 1, 1, 0))
	var dot := GradientTexture2D.new()
	dot.gradient = dot_grad
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 32
	dot.height = 32
	var qm := StandardMaterial3D.new()
	qm.albedo_color = Color(0.9, 0.92, 0.85)
	qm.albedo_texture = dot
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.roughness = 1.0
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.emission_enabled = true
	qm.emission = Color(0.5, 0.7, 0.7)
	qm.emission_energy_multiplier = 0.04
	q.material = qm
	snow.draw_pass_1 = q
	snow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(snow)
	# Snow must not drift through the hull into the cabin.
	snow_mat.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	var hull_box := GPUParticlesCollisionBox3D.new()
	hull_box.size = Vector3(6.4, 4.4, 20.0)
	hull_box.position = Vector3(0, 1.25, 2.9)
	add_child(hull_box)


# ------------------------------------------------------------------ building

func _mat(color: Color, rough: float = 0.9, tile: float = 4.0) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f" % [color.to_html(), rough, tile]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = Mats._detail_albedo()
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = Mats.normal_tex()
	m.normal_scale = 0.8
	# Object-space mapping: the whole ocean moves, so world mapping would swim.
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tile, tile, tile)
	_mat_cache[key] = m
	return m


func _add(mesh: Mesh, mat: Material, parent: Node3D, pos: Vector3, scl: Vector3 = Vector3.ONE, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	mi.rotation_degrees = rot_deg
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if not _mat_cache.has("unit_box"):
		_mat_cache["unit_box"] = BoxMesh.new()
	return _add(_mat_cache["unit_box"], mat, parent, pos, size, rot_deg)


func _lamp(pos: Vector3, color: Color, parent: Node3D, energy: float = 5.0, size: float = 0.35) -> void:
	var m := Mats.emissive(color, energy)
	_box(Vector3(size, size, size), pos, m, parent).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _glow(pos: Vector3, color: Color, energy: float, rng_m: float, parent: Node3D) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.light_volumetric_fog_energy = 2.0
	l.position = pos
	parent.add_child(l)
	return l


func _rock_mesh(seed_v: int) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 56
	sm.rings = 28
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = 1.0
	for i in verts.size():
		var d := verts[i].normalized()
		var k := 1.0 + n.get_noise_3dv(d * 1.4) * 0.4 + n.get_noise_3dv(d * 4.5) * 0.14 + n.get_noise_3dv(d * 13.0) * 0.05
		verts[i] = d * k
	arr[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func build(sim: OceanSim, seed_v: int) -> void:
	if root != null:
		root.queue_free()
	built_seed = seed_v
	root = Node3D.new()
	root.name = "Ocean"
	add_child(root)
	if _rock_meshes.is_empty():
		for i in 3:
			_rock_meshes.append(_rock_mesh(40 + i))

	# Sea floor.
	var pm := PlaneMesh.new()
	pm.size = Vector2(OceanSim.HALF * 2.0 + 800.0, OceanSim.HALF * 2.0 + 800.0)
	_add(pm, _mat(Color(0.07, 0.08, 0.075), 0.95, 0.04), root, Vector3(0, FLOOR_Y, 0))

	# Rock pinnacles: the same obstacles the sonar shows.
	var rock_mat := _mat(Color(0.05, 0.062, 0.066), 0.92, 34.0)
	rock_mat.normal_scale = 1.6
	for i in sim.rocks.size():
		var rk: Dictionary = sim.rocks[i]
		var r: float = rk["r"]
		var half_h := r * 0.7 + 30.0
		var mi := _add(_rock_meshes[i % _rock_meshes.size()], rock_mat, root,
			to3(rk["pos"], FLOOR_Y + half_h * 0.55), Vector3(r * 1.05, half_h, r * 1.05), Vector3(0, i * 47.0, 0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Loose boulders on the floor for a sense of speed.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 31 + 5
	for i in 260:
		var p := Vector2(rng.randf_range(-OceanSim.HALF, OceanSim.HALF), rng.randf_range(-OceanSim.HALF, OceanSim.HALF))
		var s := rng.randf_range(1.5, 6.0)
		_add(_rock_meshes[i % 3], rock_mat, root, to3(p, FLOOR_Y + s * 0.2), Vector3(s, s * rng.randf_range(0.5, 1.0), s), Vector3(0, rng.randf_range(0, 360), 0))

	for w in sim.wrecks:
		_build_wreck(w)
	_build_buoy(sim.buoy + BUOY_OFFSET)
	_build_rival()
	_build_leviathan()
	torp_nodes.clear()
	for i in 6:
		var t := Node3D.new()
		t.visible = false
		root.add_child(t)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.22
		cm.bottom_radius = 0.26
		cm.height = 3.2
		_add(cm, Mats.solid(Color(0.12, 0.13, 0.14), 0.4, 0.8), t, Vector3.ZERO, Vector3.ONE, Vector3(90, 0, 0))
		_lamp(Vector3(0, 0, 1.7), Color(1.0, 0.5, 0.2), t, 6.0, 0.3)
		torp_nodes.append(t)


func _build_wreck(w: Dictionary) -> void:
	var n := Node3D.new()
	n.position = to3(w["pos"], 0)
	root.add_child(n)
	var steel := _mat(Color(0.16, 0.13, 0.11), 0.8, 0.25)
	var dark := _mat(Color(0.07, 0.075, 0.08), 0.85, 0.3)
	match w["id"]:
		"rig":
			# Four legs, cross-bracing and a slumped deck of modules.
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_box(Vector3(3.0, 70.0, 3.0), Vector3(sx * 17.0, 12.0, sz * 17.0), steel, n, Vector3(sx * 2.0, 0, sz * -3.0))
			for i in 4:
				_box(Vector3(46.0, 1.2, 1.2), Vector3(0, -8.0 + i * 9.0, 17.0 if i % 2 == 0 else -17.0), steel, n, Vector3(0, 0, 14.0 if i % 2 == 0 else -14.0))
				_box(Vector3(1.2, 1.2, 46.0), Vector3(17.0 if i % 2 == 0 else -17.0, -4.0 + i * 9.0, 0), steel, n, Vector3(13.0 if i % 2 == 0 else -13.0, 0, 0))
			_box(Vector3(40.0, 3.0, 40.0), Vector3(0, 9.0, 0), dark, n, Vector3(4, 0, -3))
			_box(Vector3(14.0, 7.0, 10.0), Vector3(-8.0, 13.5, 6.0), steel, n, Vector3(4, 12, -3))
			_box(Vector3(9.0, 5.0, 16.0), Vector3(9.0, 12.5, -5.0), dark, n, Vector3(4, 0, -3))
			_lamp(Vector3(-8.0, 15.0, 11.2), Color(1.0, 0.6, 0.2), n)
			_lamp(Vector3(13.6, 12.0, -5.0), Color(1.0, 0.6, 0.2), n)
			_glow(Vector3(0, 6.0, 0), Color(1.0, 0.6, 0.25), 2.0, 34.0, n)
		"ship":
			# A freighter lying on her side.
			_box(Vector3(16.0, 13.0, 84.0), Vector3(0, -11.0, 0), steel, n, Vector3(0, 20, 24))
			_box(Vector3(12.0, 10.0, 16.0), Vector3(-5.0, -2.0, -24.0), dark, n, Vector3(0, 20, 24))
			_box(Vector3(2.0, 18.0, 2.0), Vector3(-9.0, 1.0, 6.0), steel, n, Vector3(0, 20, 50))
			_lamp(Vector3(-9.0, 0.5, -22.0), Color(0.5, 0.9, 1.0), n)
			_glow(Vector3(-6.0, 0, -10.0), Color(0.4, 0.8, 1.0), 1.6, 30.0, n)
		_:
			# The biolab: a dome with sealed annexes and a lit ring of ports.
			var dome := SphereMesh.new()
			dome.radius = 18.0
			dome.height = 22.0
			dome.is_hemisphere = true
			_add(dome, steel, n, Vector3(0, FLOOR_Y, 0))
			_box(Vector3(12.0, 7.0, 30.0), Vector3(20.0, FLOOR_Y + 3.5, 0), dark, n)
			_box(Vector3(26.0, 6.0, 10.0), Vector3(-4.0, FLOOR_Y + 3.0, 22.0), dark, n)
			for i in 10:
				var a := i * TAU / 10.0
				_lamp(Vector3(cos(a) * 16.5, FLOOR_Y + 7.0, sin(a) * 16.5), Color(0.2, 1.0, 0.8), n, 4.0, 0.5)
			_glow(Vector3(0, FLOOR_Y + 14.0, 0), Color(0.2, 1.0, 0.8), 2.2, 40.0, n)


func _build_buoy(at: Vector2) -> void:
	var n := Node3D.new()
	n.position = to3(at, 0)
	root.add_child(n)
	var steel := _mat(Color(0.2, 0.17, 0.13), 0.75, 0.5)
	var dark := _mat(Color(0.07, 0.075, 0.08), 0.8, 0.6)
	# Main body with an overhanging cap, like a lantern.
	_box(Vector3(3.6, 5.6, 3.6), Vector3(0, 2.2, 0), steel, n)
	_box(Vector3(4.4, 1.0, 4.4), Vector3(0, 5.3, 0), dark, n)
	_box(Vector3(2.6, 1.6, 2.6), Vector3(0, 6.5, 0), steel, n)
	_box(Vector3(4.2, 0.8, 4.2), Vector3(0, -0.9, 0), dark, n)
	_box(Vector3(0.3, 4.5, 0.3), Vector3(0.6, 9.5, 0.4), dark, n)
	_box(Vector3(0.2, 3.2, 0.2), Vector3(-0.7, 8.8, -0.5), dark, n)
	# The lit hatch on each face: the way out.
	buoy_glow = Mats.emissive_unique(Color(1.0, 0.55, 0.15), 6.0)
	for i in 4:
		var a := i * PI * 0.5
		var hatch := _box(Vector3(1.5, 2.3, 0.12), Vector3(sin(a) * 1.82, 2.4, cos(a) * 1.82), buoy_glow, n, Vector3(0, rad_to_deg(a), 0))
		hatch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_box(Vector3(1.9, 0.18, 0.3), Vector3(sin(a) * 1.9, 3.7, cos(a) * 1.9), dark, n, Vector3(0, rad_to_deg(a), 0))
		_box(Vector3(1.9, 0.18, 0.3), Vector3(sin(a) * 1.9, 1.1, cos(a) * 1.9), dark, n, Vector3(0, rad_to_deg(a), 0))
	_lamp(Vector3(0.6, 11.9, 0.4), Color(1.0, 0.1, 0.08), n, 6.0, 0.25)
	_lamp(Vector3(-0.7, 10.5, -0.5), Color(1.0, 0.1, 0.08), n, 6.0, 0.2)
	_lamp(Vector3(1.9, 4.6, 1.9), Color(0.2, 1.0, 0.4), n, 5.0, 0.22)
	_lamp(Vector3(-1.9, 0.2, 1.9), Color(0.2, 1.0, 0.4), n, 5.0, 0.22)
	_lamp(Vector3(1.9, 0.6, -1.9), Color(1.0, 0.1, 0.08), n, 5.0, 0.22)
	# Mooring cables down to the floor and the lift line going up.
	for i in 6:
		var a := i * TAU / 6.0 + 0.3
		var foot := Vector3(cos(a) * 14.0, FLOOR_Y, sin(a) * 14.0)
		var top := Vector3(cos(a) * 1.6, -1.2, sin(a) * 1.6)
		var mid := (foot + top) * 0.5
		var holder := Node3D.new()
		holder.position = mid
		holder.basis = Basis.looking_at((foot - top).normalized(), Vector3.UP)
		n.add_child(holder)
		_box(Vector3(0.14, 0.14, foot.distance_to(top)), Vector3.ZERO, dark, holder)
	_box(Vector3(0.18, 60.0, 0.18), Vector3(0, 37.0, 0), dark, n)
	# Embers and silt drifting off the tower.
	var sparks := GPUParticles3D.new()
	var spm := ParticleProcessMaterial.new()
	spm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spm.emission_sphere_radius = 3.0
	spm.direction = Vector3(-0.6, 0.5, 0.3)
	spm.spread = 60.0
	spm.gravity = Vector3(0, 0.15, 0)
	spm.initial_velocity_min = 0.2
	spm.initial_velocity_max = 1.4
	spm.scale_min = 0.4
	spm.scale_max = 1.6
	sparks.process_material = spm
	sparks.amount = 260
	sparks.lifetime = 5.0
	sparks.preprocess = 5.0
	sparks.position = Vector3(0, 2.0, 0)
	sparks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var sq := QuadMesh.new()
	sq.size = Vector2(0.07, 0.07)
	var sqm := StandardMaterial3D.new()
	sqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sqm.albedo_color = Color(2.2, 1.1, 0.3)
	sqm.albedo_texture = dot_tex()
	sqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sqm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sq.material = sqm
	sparks.draw_pass_1 = sq
	n.add_child(sparks)
	buoy_light = _glow(Vector3(0, 2.6, 2.8), Color(1.0, 0.55, 0.15), 6.0, 38.0, n)
	buoy_light.light_volumetric_fog_energy = 0.7
	_glow(Vector3(0, 2.6, -2.8), Color(1.0, 0.55, 0.15), 3.0, 22.0, n).light_volumetric_fog_energy = 0.5


func _build_rival() -> void:
	rival_node = Node3D.new()
	root.add_child(rival_node)
	var hull_m := Mats.solid(Color(0.06, 0.065, 0.07), 0.45, 0.6)
	var cap := CapsuleMesh.new()
	cap.radius = 2.4
	cap.height = 24.0
	_add(cap, hull_m, rival_node, Vector3(0, 0.5, 0), Vector3.ONE, Vector3(90, 0, 0))
	_box(Vector3(1.6, 3.2, 5.0), Vector3(0, 3.6, -2.0), hull_m, rival_node)
	_box(Vector3(6.0, 0.3, 2.0), Vector3(0, 0.5, 10.0), hull_m, rival_node)
	_lamp(Vector3(0, 5.4, -2.0), Color(1.0, 0.12, 0.08), rival_node, 6.0, 0.3)
	_lamp(Vector3(1.9, 1.2, -9.0), Color(1.0, 0.9, 0.7), rival_node, 4.0, 0.4)
	_lamp(Vector3(-1.9, 1.2, -9.0), Color(1.0, 0.9, 0.7), rival_node, 4.0, 0.4)


## The trench's apex predator: a long, spined body with a heavy jaw. Built
## dark so that all the crew usually sees is a shape at the edge of the
## lights and the glow along its flanks. Hidden until placed.
func _build_leviathan() -> void:
	leviathan = Node3D.new()
	leviathan.visible = false
	root.add_child(leviathan)
	var hide := Mats.solid(Color(0.045, 0.055, 0.06), 0.38, 0.3)
	var glowm := Mats.emissive(Color(0.25, 0.95, 1.0), 7.0)
	var tooth := Mats.solid(Color(0.3, 0.31, 0.27), 0.5)
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.0
	cone.height = 1.0
	cone.radial_segments = 7
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	# Body: a chain of overlapping segments on an S-curve, head at +Z.
	var n_seg := 20
	for i in n_seg:
		var t := float(i) / (n_seg - 1)
		var r := lerpf(5.4, 0.7, pow(t, 0.85)) * (1.0 + 0.18 * sin(t * 9.0))
		var p := Vector3(sin(t * 4.2 + 0.4) * 6.0, sin(t * 5.0) * 2.4 + t * 5.0, -t * 66.0)
		_add(sm, hide, leviathan, p, Vector3(r, r * 0.86, 4.2)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Dorsal spines, swept back.
		for sp in 3:
			var sh := r * rng.randf_range(0.55, 1.15)
			_add(cone, hide, leviathan, p + Vector3(rng.randf_range(-0.35, 0.35) * r, r * 0.8 + sh * 0.3, rng.randf_range(-1.6, 1.6)),
				Vector3(r * 0.2, sh, r * 0.2), Vector3(-38.0 + rng.randf_range(-10, 10), 0, rng.randf_range(-14, 14)))
		# Ragged scales along the flanks.
		for side in [-1.0, 1.0]:
			for sp in 2:
				var sh2 := r * rng.randf_range(0.3, 0.6)
				_add(cone, hide, leviathan, p + Vector3(side * r * 0.9, rng.randf_range(-0.3, 0.5) * r, rng.randf_range(-1.6, 1.6)),
					Vector3(r * 0.14, sh2, r * 0.14), Vector3(-50.0, 0, -side * 70.0))
			# Broken lines of light down each side.
			if rng.randf() < 0.8:
				var gl := _add(_mat_cache["unit_box"], glowm, leviathan, p + Vector3(side * r * 0.97, rng.randf_range(-0.35, 0.25) * r, rng.randf_range(-1.0, 1.0)),
					Vector3(0.12, rng.randf_range(0.18, 0.4), rng.randf_range(1.2, 3.0)), Vector3(0, 0, rng.randf_range(-20, 20)))
				gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Head and jaws.
	_add(sm, hide, leviathan, Vector3(0.5, 0.6, 5.0), Vector3(5.0, 3.9, 7.5))
	_add(sm, hide, leviathan, Vector3(0.5, 0.9, 11.5), Vector3(3.5, 1.9, 6.5))
	var jaw := Node3D.new()
	jaw.position = Vector3(0.5, -1.4, 6.0)
	jaw.rotation_degrees.x = 27.0
	leviathan.add_child(jaw)
	_add(sm, hide, jaw, Vector3(0, -0.4, 5.2), Vector3(3.2, 1.3, 6.0))
	for i in 11:
		var tz := 1.5 + i * 0.95
		var tx := 3.0 - i * 0.16
		for side in [-1.0, 1.0]:
			_add(cone, tooth, leviathan, Vector3(0.5 + side * tx, -0.55, 6.0 + tz), Vector3(0.26, rng.randf_range(1.0, 1.9), 0.26), Vector3(180, 0, 0))
			_add(cone, tooth, jaw, Vector3(side * (tx - 0.2), 0.85, tz), Vector3(0.24, rng.randf_range(0.9, 1.6), 0.24))
	# Crown of horns and the eyes.
	for i in 9:
		_add(cone, hide, leviathan, Vector3(0.5 + rng.randf_range(-3.2, 3.2), 3.4 + rng.randf_range(0, 0.8), 2.0 + rng.randf_range(-3.0, 4.0)),
			Vector3(0.5, rng.randf_range(2.0, 4.2), 0.5), Vector3(-48.0 + rng.randf_range(-12, 12), 0, rng.randf_range(-22, 22)))
	for side in [-1.0, 1.0]:
		var eye := _add(sm, glowm, leviathan, Vector3(0.5 + side * 3.9, 1.9, 8.6), Vector3(0.34, 0.26, 0.5))
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for g in 5:
			var gl2 := _add(_mat_cache["unit_box"], glowm, leviathan, Vector3(0.5 + side * (4.3 - g * 0.25), 0.4 - g * 0.25, 4.0 + g * 1.5),
				Vector3(0.1, 0.22, 1.1), Vector3(0, 0, side * 20.0))
			gl2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func dot_tex() -> GradientTexture2D:
	if not _mat_cache.has("dot"):
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 32
		t.height = 32
		_mat_cache["dot"] = t
	return _mat_cache["dot"]


## Puts the leviathan in the water. `heading` is clockwise from north, like
## the boats; `pitch_deg` tips its tail up or down.
func show_leviathan(at: Vector2, height: float, heading: float, pitch_deg: float = 0.0) -> void:
	leviathan.visible = true
	leviathan.position = to3(at, height)
	leviathan.rotation = Vector3(deg_to_rad(pitch_deg), PI - heading, 0)


# ------------------------------------------------------------------ per frame

func update(sim: OceanSim, delta: float) -> void:
	if root == null:
		return
	_t += delta
	var b := Basis(Vector3.UP, sim.heading)
	root.transform = Transform3D(b, HULL_CENTRE - b * to3(sim.pos, 0))
	rival_node.position = to3(sim.rival["pos"], 0)
	rival_node.rotation.y = -float(sim.rival["heading"])
	for i in torp_nodes.size():
		var t := torp_nodes[i]
		if i < sim.torpedoes.size():
			t.visible = true
			t.position = to3(sim.torpedoes[i]["pos"], 0.4)
			t.rotation.y = -float(sim.torpedoes[i]["heading"])
		else:
			t.visible = false
	# The buoy's beacon pulses.
	var pulse := 0.55 + 0.45 * sin(_t * 2.4)
	buoy_light.light_energy = 2.5 + 4.5 * pulse
	buoy_glow.emission_energy_multiplier = 1.6 + 3.2 * pulse
	# Snow streams past faster as the boat gathers way.
	var sp := sim.speed
	snow_mat.direction = Vector3(0, 0, 1.0 if sp >= 0.0 else -1.0)
	snow_mat.initial_velocity_min = absf(sp) * 0.9 + 0.05
	snow_mat.initial_velocity_max = absf(sp) * 1.1 + 0.35

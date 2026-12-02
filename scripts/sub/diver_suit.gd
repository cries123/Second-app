class_name DiverSuit
extends RefCounted
## Dresses a Humanoid in a heavy dive suit built from simple shapes. Each
## piece rides one bone of the shared skeleton, so the suit walks, works and
## sits with every existing animation. The face is never visible.
##
## Pieces are designed in the skeleton's rest pose (a T-pose facing +Z) and
## converted into each bone's own space when attached.

static var _mats := {}


static func _mat(key: String, color: Color, rough: float, metal: float, tile: float = 6.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = Mats._detail_albedo()
	m.roughness = rough
	m.metallic = metal
	m.normal_enabled = true
	m.normal_texture = Mats.normal_tex()
	m.normal_scale = 0.9
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tile, tile, tile)
	_mats[key] = m
	return m


static func canvas() -> StandardMaterial3D:
	return _mat("canvas", Color(0.33, 0.3, 0.23), 0.95, 0.0, 9.0)


static func steel() -> StandardMaterial3D:
	return _mat("steel", Color(0.3, 0.28, 0.25), 0.5, 0.85, 7.0)


static func brass() -> StandardMaterial3D:
	return _mat("brass", Color(0.42, 0.3, 0.14), 0.45, 0.9, 7.0)


static func rubber() -> StandardMaterial3D:
	return _mat("rubber", Color(0.045, 0.045, 0.05), 0.75, 0.0, 8.0)


## Returns {"lamps": Array[SpotLight3D], "lens": StandardMaterial3D}.
static func dress(h: Humanoid, lamps_on: bool = true) -> Dictionary:
	var sk := h.skeleton
	for c in h.model.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).visible = false
	var d := _Dresser.new(sk)

	# Limbs: thick padded sleeves and legs.
	for s in ["l", "r"]:
		d.segment("upperarm_" + s, "lowerarm_" + s, 0.088, canvas())
		d.segment("lowerarm_" + s, "hand_" + s, 0.078, canvas())
		d.ball("lowerarm_" + s, Vector3.ZERO, 0.098, steel())
		d.ball("upperarm_" + s, Vector3.ZERO, 0.115, steel())
		d.ball("hand_" + s, Vector3((0.07 if s == "l" else -0.07), -0.01, 0.0), 0.085, rubber())
		d.ring("hand_" + s, Vector3((-0.02 if s == "l" else 0.02), 0, 0), Vector3(1, 0, 0), 0.07, 0.095, brass())
		d.segment("thigh_" + s, "calf_" + s, 0.118, canvas())
		d.segment("calf_" + s, "foot_" + s, 0.098, canvas())
		d.ball("calf_" + s, Vector3(0, 0, 0.03), 0.112, steel())
		d.box("foot_" + s, Vector3(0, -0.035, 0.085), Vector3(0.17, 0.15, 0.36), rubber())
		d.box("foot_" + s, Vector3(0, -0.095, 0.085), Vector3(0.19, 0.035, 0.39), steel())
		d.ring("calf_" + s, Vector3(0, -0.33, 0), Vector3(0, 1, 0), 0.09, 0.118, brass())

	# Torso: padded body, weighted belt, breastplate and collar.
	d.segment("pelvis", "spine_03", 0.2, canvas())
	d.blob("spine_03", Vector3(0, 0.0, 0.0), Vector3(0.27, 0.2, 0.2), canvas())
	d.blob("pelvis", Vector3(0, -0.03, 0.0), Vector3(0.23, 0.15, 0.2), canvas())
	d.ring("pelvis", Vector3(0, 0.07, 0.0), Vector3(0, 1, 0), 0.19, 0.245, steel())
	d.box("pelvis", Vector3(0, 0.07, 0.21), Vector3(0.13, 0.09, 0.05), brass())
	d.blob("spine_03", Vector3(0, 0.08, 0.03), Vector3(0.3, 0.1, 0.23), steel())      # breastplate
	d.ring("spine_03", Vector3(0, 0.17, 0.01), Vector3(0, 1, 0), 0.15, 0.235, brass())  # collar
	# Chest regulator with a gauge, and hoses up to the collar.
	d.box("spine_03", Vector3(0, -0.07, 0.2), Vector3(0.18, 0.15, 0.09), steel())
	d.disc("spine_03", Vector3(0.0, -0.05, 0.25), Vector3(0, 0, 1), 0.045, 0.02, _mat("dial", Color(0.75, 0.7, 0.55), 0.4, 0.0))
	for sx in [-1.0, 1.0]:
		d.tube("spine_03", Vector3(sx * 0.08, -0.03, 0.22), Vector3(sx * 0.2, 0.14, 0.12), 0.024, rubber())
		d.tube("spine_03", Vector3(sx * 0.2, 0.14, 0.12), Vector3(sx * 0.19, 0.2, -0.08), 0.024, rubber())
	# Twin air tanks on the back.
	for sx in [-1.0, 1.0]:
		d.tube("spine_03", Vector3(sx * 0.09, -0.3, -0.24), Vector3(sx * 0.09, 0.14, -0.24), 0.08, steel())
		d.ball("spine_03", Vector3(sx * 0.09, 0.14, -0.24), 0.08, steel())
	d.box("spine_03", Vector3(0, -0.08, -0.2), Vector3(0.3, 0.06, 0.1), brass())

	# Helmet: a steel dome with a round faceplate and side ports.
	var hc := Vector3(0, 0.09, 0.02)
	d.ball("head", hc, 0.245, steel())
	d.disc("head", hc + Vector3(0, -0.005, 0.215), Vector3(0, 0, 1), 0.135, 0.07, brass())
	d.disc("head", hc + Vector3(0, -0.005, 0.255), Vector3(0, 0, 1), 0.1, 0.012, Mats.solid(Color(0.004, 0.006, 0.008), 0.1, 0.2))
	for i in 8:
		var a := i * TAU / 8.0
		d.ball("head", hc + Vector3(cos(a) * 0.118, -0.005 + sin(a) * 0.118, 0.25), 0.014, steel())
	for sx in [-1.0, 1.0]:
		d.disc("head", hc + Vector3(sx * 0.22, 0.02, 0.03), Vector3(sx, 0, 0), 0.08, 0.06, brass())
		d.disc("head", hc + Vector3(sx * 0.255, 0.02, 0.03), Vector3(sx, 0, 0), 0.055, 0.012, rubber())
	d.disc("head", hc + Vector3(0.0, 0.235, -0.02), Vector3(0, 1, 0), 0.05, 0.05, brass())
	d.ring("head", hc + Vector3(0, -0.19, -0.01), Vector3(0, 1, 0), 0.16, 0.225, steel())

	# Shoulder floodlights.
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.5, 0.48, 0.4)
	lens.emission_enabled = true
	lens.emission = Color(1.0, 0.94, 0.78)
	lens.emission_energy_multiplier = 9.0 if lamps_on else 0.05
	var lamps: Array[SpotLight3D] = []
	for sx in [-1.0, 1.0]:
		var lp := Vector3(sx * 0.33, 0.26, 0.04)
		d.tube("spine_03", Vector3(sx * 0.2, 0.12, -0.02), lp + Vector3(0, -0.06, -0.03), 0.02, steel())
		d.box("spine_03", lp, Vector3(0.13, 0.13, 0.12), steel())
		d.box("spine_03", lp + Vector3(0, 0, 0.065), Vector3(0.1, 0.1, 0.015), lens, false)
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.93, 0.78)
		spot.light_energy = 5.0
		spot.spot_range = 16.0
		spot.spot_angle = 30.0
		spot.shadow_enabled = false
		spot.light_volumetric_fog_energy = 2.2
		spot.visible = lamps_on
		# Spot lights shine down their -Z; the suit faces +Z.
		d.attach("spine_03", spot, Transform3D(Basis(Vector3.UP, PI), lp + Vector3(0, 0, 0.09)))
		lamps.append(spot)
	return {"lamps": lamps, "lens": lens}


## Places shapes on bones.
class _Dresser:
	var sk: Skeleton3D
	var atts := {}
	var unit_box := BoxMesh.new()

	func _init(skeleton: Skeleton3D) -> void:
		sk = skeleton

	func rest(bone: String) -> Transform3D:
		return sk.get_bone_global_rest(sk.find_bone(bone))

	## Adds `node` so that in the rest pose it sits at `local` relative to the
	## bone's position, with axes matching the skeleton's (not the bone's).
	func attach(bone: String, node: Node3D, local: Transform3D) -> void:
		if not atts.has(bone):
			var a := BoneAttachment3D.new()
			a.bone_name = bone
			sk.add_child(a)
			atts[bone] = a
		var r := rest(bone)
		var in_skeleton := Transform3D(local.basis, r.origin + local.origin)
		node.transform = r.affine_inverse() * in_skeleton
		(atts[bone] as Node3D).add_child(node)

	func _mesh(bone: String, mesh: Mesh, mat: Material, local: Transform3D, shadows: bool = true) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach(bone, mi, local)
		return mi

	static func _along(dir: Vector3) -> Basis:
		# A basis whose Y axis points along `dir`.
		var y := dir.normalized()
		var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := y.cross(ref).normalized()
		return Basis(x, y, x.cross(y))

	func ball(bone: String, offset: Vector3, radius: float, mat: Material) -> void:
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = 20
		m.rings = 10
		_mesh(bone, m, mat, Transform3D(Basis.IDENTITY, offset))

	func blob(bone: String, offset: Vector3, radii: Vector3, mat: Material) -> void:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = 24
		m.rings = 12
		_mesh(bone, m, mat, Transform3D(Basis.IDENTITY.scaled(radii), offset))

	func box(bone: String, offset: Vector3, size: Vector3, mat: Material, shadows: bool = true) -> void:
		_mesh(bone, unit_box, mat, Transform3D(Basis.IDENTITY.scaled(size), offset), shadows)

	## A capsule from one bone to another, carried by the first.
	func segment(bone: String, to_bone: String, radius: float, mat: Material) -> void:
		var a := rest(bone).origin
		var b := rest(to_bone).origin
		tube(bone, Vector3.ZERO, b - a, radius, mat, true)

	## A cylinder (or capsule) between two points given relative to the bone.
	func tube(bone: String, from: Vector3, to: Vector3, radius: float, mat: Material, capsule: bool = false) -> void:
		var length := from.distance_to(to)
		var mesh: Mesh
		if capsule:
			var c := CapsuleMesh.new()
			c.radius = radius
			c.height = length + radius * 1.5
			c.radial_segments = 18
			mesh = c
		else:
			var cy := CylinderMesh.new()
			cy.top_radius = radius
			cy.bottom_radius = radius
			cy.height = length
			cy.radial_segments = 12
			mesh = cy
		_mesh(bone, mesh, mat, Transform3D(_along(to - from), (from + to) * 0.5))

	func disc(bone: String, offset: Vector3, axis: Vector3, radius: float, thickness: float, mat: Material) -> void:
		var cy := CylinderMesh.new()
		cy.top_radius = radius
		cy.bottom_radius = radius
		cy.height = thickness
		cy.radial_segments = 24
		_mesh(bone, cy, mat, Transform3D(_along(axis), offset))

	func ring(bone: String, offset: Vector3, axis: Vector3, inner: float, outer: float, mat: Material) -> void:
		var t := TorusMesh.new()
		t.inner_radius = inner
		t.outer_radius = outer
		t.rings = 28
		t.ring_segments = 10
		_mesh(bone, t, mat, Transform3D(_along(axis), offset))

class_name SubInterior
extends Node3D
## The inside of the player's submarine, built in code: control room (helm
## and sonar), a bunk passage, and the dive bay with the salvage winch and
## cargo rack. Forward is -Z, the deck is y = 0.

const CEIL := 2.5
const ROOM_W := 2.2      # half width of the control room and dive bay
const PASS_W := 1.1      # half width of the passage
const Z_BOW := -6.5
const Z_BH1 := 0.0       # bulkhead between control room and passage
const Z_BH2 := 5.0       # bulkhead between passage and dive bay
const Z_STERN := 11.0
const DOOR_W := 0.55
const DOOR_H := 2.05

var k: BuildKit
var rng := RandomNumberGenerator.new()

# Things the game layer drives.
var scope_mat: StandardMaterial3D     # round sonar scope on the dash
var status_mat: StandardMaterial3D    # read-out screen beside it
var gauge_mat: StandardMaterial3D     # analog dials
var headlights: Array[SpotLight3D] = []
var headlight_lens: StandardMaterial3D
var helm_point := Vector3(0, 0, -5.0)
var salvage_point := Vector3(1.35, 0, 7.3)
var salvage_screen_mat: StandardMaterial3D
var white_lights: Array[OmniLight3D] = []
var white_mats: Array[StandardMaterial3D] = []
var red_lights: Array[OmniLight3D] = []
var red_mats: Array[StandardMaterial3D] = []
var cargo_slots: Array[Vector3] = []
var cargo_nodes: Array[Node3D] = []
var leak_points: Array[Dictionary] = []
var water: MeshInstance3D
var winch_cable: MeshInstance3D
var throttle_lever: Node3D

var _hull: ShaderMaterial
var _deck: ShaderMaterial
var _overhead: ShaderMaterial
var _frame: ShaderMaterial
var _dark: StandardMaterial3D


func _ready() -> void:
	rng.seed = 99
	k = BuildKit.new(self)
	_hull = k.surf("metal_plate_02", {"uv_scale": 0.55, "tint": Color(0.5, 0.56, 0.62), "rough_scale": 0.8, "grime": 0.7, "wetness": 0.2, "normal_depth": 1.4})
	_deck = k.surf("metal_plate", {"uv_scale": 0.9, "tint": Color(0.42, 0.44, 0.46), "rough_scale": 0.75, "wetness": 0.35})
	_overhead = k.surf("metal_plate_02", {"uv_scale": 0.55, "tint": Color(0.3, 0.33, 0.37), "rough_scale": 0.9})
	_frame = k.surf("green_metal_rust", {"uv_scale": 0.7, "tint": Color(0.42, 0.46, 0.5), "rough_scale": 0.8})
	_dark = k.metal(Color(0.06, 0.065, 0.07), 0.5, 0.8)
	_build_shell()
	_build_control_room()
	_build_passage()
	_build_dive_bay()
	_dress_dive_bay()
	_build_services()
	_build_lights()
	_build_water()


func _exit_tree() -> void:
	if k:
		k.dispose()


# ------------------------------------------------------------------ shell

func _room(x0: float, x1: float, z0: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w := x1 - x0
	var d := z1 - z0
	k.box(Vector3(w + 0.6, 0.3, d + 0.3), Vector3(cx, -0.15, cz), _deck, true)
	k.box(Vector3(w + 0.6, 0.3, d + 0.3), Vector3(cx, CEIL + 0.15, cz), _overhead, true)
	k.box(Vector3(0.3, CEIL, d + 0.3), Vector3(x0 - 0.15, CEIL * 0.5, cz), _hull, true)
	k.box(Vector3(0.3, CEIL, d + 0.3), Vector3(x1 + 0.15, CEIL * 0.5, cz), _hull, true)


func _ribs(x0: float, x1: float, z0: float, z1: float, spacing: float = 1.3) -> void:
	var z := z0 + spacing * 0.5
	while z < z1 - 0.2:
		k.box(Vector3(0.16, CEIL, 0.12), Vector3(x0 + 0.08, CEIL * 0.5, z), _frame)
		k.box(Vector3(0.16, CEIL, 0.12), Vector3(x1 - 0.08, CEIL * 0.5, z), _frame)
		k.box(Vector3(x1 - x0, 0.16, 0.12), Vector3((x0 + x1) * 0.5, CEIL - 0.08, z), _frame)
		# Gusset plates in the corners.
		for side in [-1.0, 1.0]:
			var gx: float = (x0 + 0.24) if side < 0.0 else (x1 - 0.24)
			var g := k.box(Vector3(0.36, 0.05, 0.1), Vector3(gx, CEIL - 0.26, z), _frame)
			g.rotation_degrees.z = 45.0 * side
		z += spacing


func _bulkhead(z: float, half_w: float, label: String) -> void:
	var t := 0.3
	var side_w := half_w - DOOR_W
	k.box(Vector3(side_w, CEIL, t), Vector3(-(half_w + DOOR_W) * 0.5, CEIL * 0.5, z), _hull, true)
	k.box(Vector3(side_w, CEIL, t), Vector3((half_w + DOOR_W) * 0.5, CEIL * 0.5, z), _hull, true)
	k.box(Vector3(DOOR_W * 2.0, CEIL - DOOR_H, t), Vector3(0, (CEIL + DOOR_H) * 0.5, z), _hull, true)
	# Coaming around the watertight door.
	var coam := _frame
	k.box(Vector3(0.12, DOOR_H + 0.12, t + 0.12), Vector3(-DOOR_W - 0.06, (DOOR_H + 0.12) * 0.5, z), coam)
	k.box(Vector3(0.12, DOOR_H + 0.12, t + 0.12), Vector3(DOOR_W + 0.06, (DOOR_H + 0.12) * 0.5, z), coam)
	k.box(Vector3(DOOR_W * 2.0 + 0.24, 0.12, t + 0.12), Vector3(0, DOOR_H + 0.06, z), coam)
	k.box(Vector3(DOOR_W * 2.0 + 0.24, 0.06, 0.05), Vector3(0, DOOR_H + 0.2, z - t * 0.5 - 0.03), k.hazard_material())
	k.box(Vector3(DOOR_W * 2.0 + 0.24, 0.06, 0.05), Vector3(0, DOOR_H + 0.2, z + t * 0.5 + 0.03), k.hazard_material())
	# The door itself, swung open against the bulkhead on the aft side.
	var door := Node3D.new()
	door.position = Vector3(DOOR_W + 0.1, 0, z + t * 0.5 + 0.02)
	door.rotation_degrees.y = -8.0
	add_child(door)
	k.box(Vector3(1.05, DOOR_H - 0.1, 0.07), Vector3(0.55, DOOR_H * 0.5, 0.05), _frame, false, door)
	var wheel := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.13
	tor.outer_radius = 0.17
	wheel.mesh = tor
	wheel.material_override = k.metal(Color(0.5, 0.12, 0.08), 0.5, 0.6)
	wheel.rotation_degrees.x = 90.0
	wheel.position = Vector3(0.55, 1.15, 0.12)
	door.add_child(wheel)
	k.stencil(label, Vector3(0, DOOR_H + 0.33, z - t * 0.5 - 0.012), Vector3(0, 180, 0), Color(0.8, 0.78, 0.68, 0.7), 40, 0.004)


func _build_shell() -> void:
	_room(-ROOM_W, ROOM_W, Z_BOW, Z_BH1)
	_room(-PASS_W, PASS_W, Z_BH1, Z_BH2)
	_room(-ROOM_W, ROOM_W, Z_BH2, Z_STERN)
	# End caps.
	_build_bow()
	k.box(Vector3(ROOM_W * 2.0 + 0.6, CEIL, 0.3), Vector3(0, CEIL * 0.5, Z_STERN + 0.15), _hull, true)
	_bulkhead(Z_BH1, ROOM_W, "CONTROL")
	_bulkhead(Z_BH2, ROOM_W, "BERTHING")
	_ribs(-ROOM_W, ROOM_W, Z_BOW, Z_BH1 - 0.15)
	_ribs(-PASS_W, PASS_W, Z_BH1 + 0.15, Z_BH2 - 0.15, 1.2)
	_ribs(-ROOM_W, ROOM_W, Z_BH2 + 0.15, Z_STERN)
	k.stain(Vector3(0.6, 0.0, -2.6), Vector3(2.4, 0.4, 2.0), Vector3.ZERO, 0.6)
	k.stain(Vector3(-0.4, 0.0, 8.4), Vector3(2.8, 0.4, 2.6), Vector3(0, 30, 0), 0.7)
	for i in 6:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := rng.randf_range(Z_BOW + 0.8, Z_STERN - 0.8)
		var hw := PASS_W if (z > Z_BH1 and z < Z_BH2) else ROOM_W
		k.stain(Vector3(side * hw, rng.randf_range(1.2, 2.2), z), Vector3(rng.randf_range(0.6, 1.2), 0.5, rng.randf_range(1.2, 2.0)), Vector3(0, 0, 90), 0.85)


func _display(size: Vector2, pos: Vector3, tilt_deg: float, parent: Node3D) -> StandardMaterial3D:
	# A screen on the dash showing a SubViewport; the game assigns the texture.
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.15, 1.15, 1.15)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees.x = tilt_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return m


## The front of the boat: a framed windshield over an instrument dash, laid
## out so the helmsman sees the water and the instruments in one view.
func _build_bow() -> void:
	var wz := Z_BOW - 0.15
	var sill := 1.12
	var head := 2.22
	var half := 1.9
	var outer := ROOM_W + 0.3
	k.box(Vector3(outer * 2.0, sill, 0.3), Vector3(0, sill * 0.5, wz), _hull)
	k.box(Vector3(outer * 2.0, CEIL - head, 0.3), Vector3(0, (CEIL + head) * 0.5, wz), _hull)
	for side in [-1.0, 1.0]:
		k.box(Vector3(outer - half, head - sill, 0.3), Vector3(side * (half + outer) * 0.5, (sill + head) * 0.5, wz), _hull)
		# Mullions splitting the glass into three panes, and the side trim.
		k.box(Vector3(0.1, head - sill, 0.36), Vector3(side * 0.66, (sill + head) * 0.5, wz), _frame)
		k.box(Vector3(0.1, head - sill + 0.2, 0.36), Vector3(side * (half + 0.03), (sill + head) * 0.5, wz), _frame)
	k.box(Vector3(half * 2.0 + 0.2, 0.1, 0.36), Vector3(0, sill - 0.03, wz), _frame)
	k.box(Vector3(half * 2.0 + 0.2, 0.1, 0.36), Vector3(0, head + 0.03, wz), _frame)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.72, 0.78, 0.09)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.3
	glass.metallic_specular = 0.08
	k.box(Vector3(half * 2.0, head - sill, 0.04), Vector3(0, (sill + head) * 0.5, wz), glass, false, null, false)
	k.collider(Vector3(outer * 2.0, CEIL, 0.3), Vector3(0, CEIL * 0.5, wz))

	# Headlights on the hull outside, low at each corner of the windshield.
	headlight_lens = Mats.emissive_unique(Color(1.0, 0.93, 0.78), 8.0)
	for side in [-1.0, 1.0]:
		var hp := Vector3(side * 1.62, 1.0, Z_BOW - 0.62)
		k.cyl(0.24, 0.5, hp, Vector3(0, 0, 1), k.metal(Color(0.2, 0.19, 0.17), 0.5))
		var lens := k.cyl(0.19, 0.04, hp + Vector3(0, 0, -0.27), Vector3(0, 0, 1), headlight_lens)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.92, 0.76)
		spot.light_energy = 16.0
		spot.spot_range = 48.0
		spot.spot_angle = 24.0
		spot.spot_attenuation = 0.7
		spot.shadow_enabled = true
		spot.light_volumetric_fog_energy = 1.5
		spot.position = hp + Vector3(0, 0, -0.35)
		spot.rotation_degrees = Vector3(-2.0, side * -5.0, 0)
		add_child(spot)
		headlights.append(spot)

	# Dash: a cabinet under the sill with an instrument face leaning back
	# toward the seat.
	k.box(Vector3(half * 2.0 + 0.3, sill - 0.04, 0.5), Vector3(0, (sill - 0.04) * 0.5, Z_BOW + 0.25), _dark, true)
	k.box(Vector3(half * 2.0 + 0.3, 0.5, 0.36), Vector3(0, 0.25, Z_BOW + 0.66), _dark, true)
	var face := Node3D.new()
	face.position = Vector3(0, 0.84, Z_BOW + 0.69)
	face.rotation_degrees.x = -24.0
	add_child(face)
	k.box(Vector3(half * 2.0 + 0.2, 0.74, 0.05), Vector3(0, 0, -0.03), k.metal(Color(0.09, 0.09, 0.095), 0.5, 0.8), false, face)
	gauge_mat = _display(Vector2(0.86, 0.62), Vector3(-0.84, 0, 0.004), 0.0, face)
	scope_mat = _display(Vector2(0.62, 0.62), Vector3(0.0, 0, 0.004), 0.0, face)
	status_mat = _display(Vector2(0.86, 0.62), Vector3(0.84, 0, 0.004), 0.0, face)
	# Bezels, so the instruments sit in the panel instead of floating on it.
	var bezel := k.metal(Color(0.16, 0.15, 0.14), 0.45, 0.9)
	for inst in [[-0.84, 0.86], [0.0, 0.62], [0.84, 0.86]]:
		var cx: float = inst[0]
		var w: float = inst[1]
		k.box(Vector3(w + 0.07, 0.035, 0.03), Vector3(cx, 0.325, 0.012), bezel, false, face)
		k.box(Vector3(w + 0.07, 0.035, 0.03), Vector3(cx, -0.325, 0.012), bezel, false, face)
		k.box(Vector3(0.035, 0.69, 0.03), Vector3(cx - w * 0.5 - 0.018, 0, 0.012), bezel, false, face)
		k.box(Vector3(0.035, 0.69, 0.03), Vector3(cx + w * 0.5 + 0.018, 0, 0.012), bezel, false, face)
	# Small auxiliary screens at the ends of the dash.
	for side in [-1.0, 1.0]:
		var aux := MeshInstance3D.new()
		var aq := QuadMesh.new()
		aq.size = Vector2(0.42, 0.5)
		aux.mesh = aq
		aux.material_override = k.screen_material(60 + int(side), Color(1.0, 0.62, 0.16) if side < 0.0 else Color(0.35, 0.7, 1.0), 2.0)
		aux.position = Vector3(side * 1.62, 0.02, 0.004)
		aux.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.add_child(aux)
	_glow(Vector3(0, 1.0, Z_BOW + 1.4), Color(0.3, 1.0, 0.85), 0.45, 3.2)

	# Engine telegraph on a pedestal to starboard of the seat, yoke on a column.
	k.box(Vector3(0.26, 0.62, 0.3), Vector3(0.62, 0.31, -5.3), _dark)
	throttle_lever = Node3D.new()
	throttle_lever.position = Vector3(0.62, 0.62, -5.3)
	add_child(throttle_lever)
	k.cyl(0.018, 0.2, Vector3(0, 0.1, 0), Vector3(0, 1, 0), k.metal(Color(0.5, 0.5, 0.52), 0.3), throttle_lever)
	var knob := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.04
	sp.height = 0.08
	knob.mesh = sp
	knob.material_override = Mats.solid(Color(0.7, 0.1, 0.08), 0.4)
	knob.position = Vector3(0, 0.21, 0)
	throttle_lever.add_child(knob)
	k.cyl(0.03, 0.66, Vector3(0, 0.33, -5.42), Vector3(0, 1, 0), _dark)
	var yoke := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.15
	tor.outer_radius = 0.185
	yoke.mesh = tor
	yoke.material_override = _dark
	yoke.rotation_degrees.x = 62.0
	yoke.position = Vector3(0, 0.7, -5.38)
	add_child(yoke)


func set_headlights(on: bool) -> void:
	for h in headlights:
		h.visible = on
	headlight_lens.emission_energy_multiplier = 8.0 if on else 0.05


# ------------------------------------------------------------------ rooms

func _wall_screen(pos: Vector3, yaw: float, size: Vector2, seed_v: int, color: Color, energy: float = 2.6) -> StandardMaterial3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw
	add_child(holder)
	k.box(Vector3(size.x + 0.1, size.y + 0.1, 0.08), Vector3(0, 0, -0.045), _dark, false, holder)
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := k.screen_material(seed_v, color, energy)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	return m


func _glow(pos: Vector3, color: Color, energy: float, rng_m: float, shadows: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadows
	l.shadow_bias = 0.04
	l.light_volumetric_fog_energy = 0.12
	l.position = pos
	add_child(l)
	return l


func _valve(pos: Vector3, yaw: float, color: Color) -> void:
	var w := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.085
	tor.outer_radius = 0.115
	w.mesh = tor
	w.material_override = k.metal(color, 0.5, 0.5)
	w.position = pos
	w.rotation_degrees = Vector3(90, yaw, 0)
	add_child(w)


func _build_control_room() -> void:
	# Helm seat. The dash and windshield it faces are built in _build_bow().
	var seat_z := -4.75
	k.cyl(0.05, 0.42, Vector3(0, 0.21, seat_z), Vector3(0, 1, 0), _dark)
	k.box(Vector3(0.5, 0.08, 0.48), Vector3(0, 0.46, seat_z), Mats.solid(Color(0.12, 0.1, 0.08), 0.8))
	k.box(Vector3(0.48, 0.6, 0.08), Vector3(0, 0.78, seat_z + 0.24), Mats.solid(Color(0.12, 0.1, 0.08), 0.8))
	k.collider(Vector3(0.5, 0.9, 0.5), Vector3(0, 0.45, seat_z))
	helm_point = Vector3(0, 0, seat_z + 0.55)

	# Side stations: ballast and trim to port, engineering to starboard.
	for side in [-1.0, 1.0]:
		var x: float = side * (ROOM_W - 0.32)
		k.box(Vector3(0.62, 0.9, 2.2), Vector3(x, 0.45, -3.2), _dark, true)
		var desk := k.box(Vector3(0.66, 0.05, 2.2), Vector3(x - side * 0.02, 0.94, -3.2), k.metal(Color(0.1, 0.105, 0.11), 0.4, 0.8))
		desk.rotation_degrees.z = -10.0 * side
		var col: Color = Color(1.0, 0.68, 0.18) if side < 0.0 else Color(0.35, 1.0, 0.5)
		var yaw: float = 90.0 if side < 0.0 else -90.0
		_wall_screen(Vector3(side * (ROOM_W - 0.02), 1.6, -3.75), yaw, Vector2(0.9, 0.55), 20 + int(side), col)
		_wall_screen(Vector3(side * (ROOM_W - 0.02), 1.6, -2.7), yaw, Vector2(0.9, 0.55), 30 + int(side), col if side < 0.0 else Color(1.0, 0.3, 0.2))
		_glow(Vector3(side * (ROOM_W - 0.8), 1.5, -3.2), col, 0.5, 3.2)
		for i in 4:
			_valve(Vector3(side * (ROOM_W - 0.05), 2.12, -4.0 + i * 0.55), 90.0, Color(0.6, 0.12, 0.08) if i % 2 == 0 else Color(0.15, 0.3, 0.6))
		# Stool at each station.
		k.cyl(0.16, 0.06, Vector3(side * (ROOM_W - 1.05), 0.5, -3.2), Vector3(0, 1, 0), Mats.solid(Color(0.12, 0.1, 0.08), 0.8))
		k.cyl(0.03, 0.5, Vector3(side * (ROOM_W - 1.05), 0.25, -3.2), Vector3(0, 1, 0), _dark)

	# Periscope well.
	k.cyl(0.13, CEIL, Vector3(0, CEIL * 0.5, -1.7), Vector3(0, 1, 0), k.metal(Color(0.22, 0.23, 0.24), 0.3))
	k.cyl(0.18, 0.2, Vector3(0, 1.5, -1.7), Vector3(0, 1, 0), _dark)
	k.cyl(0.02, 0.5, Vector3(0, 1.42, -1.7), Vector3(1, 0, 0), _dark)
	k.collider(Vector3(0.32, CEIL, 0.32), Vector3(0, CEIL * 0.5, -1.7))

	k.prop("korean_fire_extinguisher_01", Vector3(-ROOM_W + 0.2, 0.0, -0.6), 80)
	k.prop("power_box_01", Vector3(ROOM_W - 0.06, 1.6, -0.9), -90)
	k.prop("fire_alarm", Vector3(-ROOM_W + 0.03, 1.5, -1.3), 90, 1.6)
	k.prop("utility_box_01", Vector3(ROOM_W - 0.32, 0, -5.4), -90, 0.9)
	k.collider(Vector3(0.5, 1.0, 0.5), Vector3(ROOM_W - 0.32, 0.5, -5.4))
	k.stencil("SILENCE ON DECK", Vector3(-ROOM_W + 0.012, 2.05, -5.3), Vector3(0, 90, 0), Color(0.8, 0.3, 0.2, 0.7), 44, 0.004)


func _build_passage() -> void:
	# Two-tier bunks to port.
	var bx := -PASS_W + 0.36
	for tier in 2:
		var y := 0.42 + tier * 0.95
		k.box(Vector3(0.7, 0.06, 2.0), Vector3(bx, y, 1.75), _dark)
		k.box(Vector3(0.62, 0.12, 1.9), Vector3(bx, y + 0.09, 1.75), Mats.rough(Color(0.2, 0.22, 0.2), 0.9, 1.5))
		k.box(Vector3(0.5, 0.1, 0.36), Vector3(bx, y + 0.19, 0.98), Mats.rough(Color(0.5, 0.5, 0.46), 0.9, 2.0))
	for z in [0.75, 2.75]:
		k.box(Vector3(0.05, 1.9, 0.05), Vector3(bx + 0.34, 0.95, z), _dark)
	k.collider(Vector3(0.72, 1.9, 2.05), Vector3(bx, 0.95, 1.75))
	# Curtain rail and a privacy curtain pulled half across the upper bunk.
	k.box(Vector3(0.02, 0.5, 0.9), Vector3(bx + 0.35, 1.72, 2.2), Mats.rough(Color(0.12, 0.16, 0.2), 0.95, 3.0))
	# Lockers to starboard.
	var lx := PASS_W - 0.24
	for i in 3:
		var z := 3.0 + i * 0.52
		k.box(Vector3(0.46, 1.85, 0.5), Vector3(lx, 0.93, z), _frame)
		k.box(Vector3(0.02, 0.08, 0.2), Vector3(lx - 0.24, 1.55, z), _dark)
		k.box(Vector3(0.02, 0.03, 0.06), Vector3(lx - 0.24, 1.05, z + 0.15), k.metal(Color(0.5, 0.5, 0.5), 0.3))
	k.collider(Vector3(0.48, 1.85, 1.56), Vector3(lx, 0.93, 3.52))
	k.prop("metal_jerrycan", Vector3(PASS_W - 0.3, 0, 1.2), 20)
	k.prop("plastic_crate_01", Vector3(PASS_W - 0.3, 0, 0.65), 5)
	k.stencil("WATCH YOUR HEAD", Vector3(0, DOOR_H + 0.33, Z_BH2 - 0.165), Vector3(0, 180, 0), Color(0.8, 0.6, 0.1, 0.7), 34, 0.004)


func _make_case(parent: Node3D, pos: Vector3, yaw: float, scl: float = 1.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = yaw
	n.scale = Vector3(scl, scl, scl)
	parent.add_child(n)
	var shell := k.surf("metal_plate_02", {"uv_scale": 1.6, "tint": Color(0.5, 0.52, 0.56), "rough_scale": 0.7})
	k.box(Vector3(0.6, 0.2, 0.4), Vector3(0, 0.1, 0), shell, false, n)
	k.box(Vector3(0.6, 0.12, 0.4), Vector3(0, 0.29, 0), shell, false, n)
	k.box(Vector3(0.57, 0.025, 0.42), Vector3(0, 0.215, 0), Mats.emissive(Color(0.15, 0.95, 1.0), 5.0), false, n, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.box(Vector3(0.07, 0.36, 0.07), Vector3(sx * 0.28, 0.18, sz * 0.18), _dark, false, n)
	return n


func _build_dive_bay() -> void:
	# Moon pool: the hatch in the deck the salvage line runs through.
	var pool := Vector3(0, 0, 8.4)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.78
	tor.outer_radius = 0.95
	tor.rings = 48
	ring.mesh = tor
	ring.material_override = k.hazard_material()
	ring.scale = Vector3(1, 0.45, 1)
	ring.position = pool + Vector3(0, 0.03, 0)
	add_child(ring)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.8
	cm.bottom_radius = 0.8
	cm.height = 0.02
	disc.mesh = cm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.0, 0.02, 0.03)
	wm.roughness = 0.03
	wm.metallic = 0.2
	wm.emission_enabled = true
	wm.emission = Color(0.0, 0.25, 0.3)
	wm.emission_energy_multiplier = 0.1
	disc.material_override = wm
	disc.position = pool + Vector3(0, 0.012, 0)
	add_child(disc)
	_glow(pool + Vector3(0, 0.5, 0), Color(0.1, 0.7, 0.85), 0.5, 3.0)
	# Winch gantry over the pool.
	var steel := k.metal(Color(0.2, 0.2, 0.21), 0.4)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(0.1, CEIL - 0.2, 0.1), Vector3(sx * 1.15, (CEIL - 0.2) * 0.5, 8.4), k.hazard_material())
		k.collider(Vector3(0.14, CEIL, 0.14), Vector3(sx * 1.15, CEIL * 0.5, 8.4))
	k.box(Vector3(2.5, 0.14, 0.14), Vector3(0, CEIL - 0.3, 8.4), steel)
	k.cyl(0.16, 0.34, Vector3(0, CEIL - 0.48, 8.4), Vector3(1, 0, 0), _dark)
	winch_cable = k.cyl(0.012, 1.9, Vector3(0, CEIL - 0.48 - 0.95, 8.4), Vector3(0, 1, 0), k.metal(Color(0.45, 0.45, 0.46), 0.3))
	k.box(Vector3(0.12, 0.14, 0.12), Vector3(0, 0.22, 8.4), k.metal(Color(0.6, 0.45, 0.05), 0.4))

	# Salvage console to starboard.
	var sx2 := ROOM_W - 0.3
	k.box(Vector3(0.58, 0.9, 1.3), Vector3(sx2, 0.45, 7.3), _dark, true)
	var desk := k.box(Vector3(0.62, 0.05, 1.3), Vector3(sx2 - 0.02, 0.94, 7.3), k.metal(Color(0.1, 0.105, 0.11), 0.4, 0.8))
	desk.rotation_degrees.z = -10.0
	salvage_screen_mat = _wall_screen(Vector3(ROOM_W - 0.02, 1.58, 7.3), -90, Vector2(1.0, 0.6), 44, Color(0.2, 0.95, 1.0), 2.8)
	_glow(Vector3(ROOM_W - 0.8, 1.5, 7.3), Color(0.2, 0.95, 1.0), 0.6, 3.2)
	k.stencil("SALVAGE WINCH", Vector3(ROOM_W - 0.012, 2.08, 7.3), Vector3(0, -90, 0), Color(0.8, 0.78, 0.68, 0.7), 40, 0.004)
	salvage_point = Vector3(sx2 - 0.75, 0, 7.3)

	# Cargo rack to port: two shelves of four.
	var rx := -ROOM_W + 0.34
	for tier in 2:
		var y := 0.5 + tier * 0.72
		k.box(Vector3(0.6, 0.05, 3.3), Vector3(rx, y, 7.9), _dark)
		for i in 4:
			cargo_slots.append(Vector3(rx, y + 0.03, 6.55 + i * 0.9))
	for z in [6.25, 7.9, 9.55]:
		k.box(Vector3(0.05, 1.7, 0.05), Vector3(rx + 0.28, 0.85, z), _dark)
		k.box(Vector3(0.05, 1.7, 0.05), Vector3(rx - 0.28, 0.85, z), _dark)
	k.collider(Vector3(0.64, 1.7, 3.4), Vector3(rx, 0.85, 7.9))
	k.stencil("CARGO", Vector3(-ROOM_W + 0.012, 2.08, 7.9), Vector3(0, 90, 0), Color(0.8, 0.78, 0.68, 0.7), 44, 0.004)
	for slot in cargo_slots:
		var case := _make_case(self, slot, 90.0 + rng.randf_range(-6, 6), 0.85)
		case.visible = false
		cargo_nodes.append(case)

	# Engine room hatch on the aft bulkhead (sealed).
	var hatch := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.55
	hc.bottom_radius = 0.55
	hc.height = 0.1
	hatch.mesh = hc
	hatch.material_override = _frame
	hatch.rotation_degrees.x = 90.0
	hatch.position = Vector3(0, 1.15, Z_STERN - 0.05)
	add_child(hatch)
	_valve(Vector3(0, 1.15, Z_STERN - 0.14), 0.0, Color(0.6, 0.12, 0.08))
	k.stencil("ENGINE ROOM", Vector3(0, 1.95, Z_STERN - 0.012), Vector3(0, 180, 0), Color(0.8, 0.78, 0.68, 0.7), 44, 0.004)
	k.stencil("NO ENTRY UNDERWAY", Vector3(0, 0.45, Z_STERN - 0.012), Vector3(0, 180, 0), Color(0.8, 0.3, 0.2, 0.7), 30, 0.004)

	k.prop("metal_tool_chest", Vector3(1.75, 0, 10.4), 200)
	k.prop("propane_tank", Vector3(1.3, 0, 10.55), 0)
	k.prop("old_military_crate", Vector3(-0.85, 0, 10.4), 95, 0.9)
	k.prop("industrial_pastic_container", Vector3(1.8, 0, 5.75), 10)
	k.prop("korean_fire_extinguisher_01", Vector3(-ROOM_W + 0.2, 0.0, 5.5), 80)
	k.prop("utility_box_02", Vector3(ROOM_W - 0.3, 0, 9.3), -90, 0.9)
	k.collider(Vector3(0.5, 1.0, 0.9), Vector3(ROOM_W - 0.3, 0.5, 9.3))

	# Places the hull can be breached: position, the wall normal, and a name.
	leak_points = [
		{"pos": Vector3(ROOM_W - 0.02, 1.35, -1.6), "normal": Vector3(-1, 0, 0), "room": "CONTROL ROOM"},
		{"pos": Vector3(-ROOM_W + 0.02, 1.7, -4.9), "normal": Vector3(1, 0, 0), "room": "CONTROL ROOM"},
		{"pos": Vector3(PASS_W - 0.02, 1.75, 2.1), "normal": Vector3(-1, 0, 0), "room": "BERTHING"},
		{"pos": Vector3(ROOM_W - 0.02, 1.45, 10.0), "normal": Vector3(-1, 0, 0), "room": "DIVE BAY"},
		{"pos": Vector3(-0.9, 1.5, Z_STERN - 0.02), "normal": Vector3(0, 0, -1), "room": "DIVE BAY"},
	]


func _sign(text: String, sub: String, pos: Vector3, yaw_deg: float, danger: bool) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	add_child(holder)
	k.box(Vector3(0.66, 0.4, 0.015), Vector3.ZERO, Mats.solid(Color(0.62, 0.6, 0.52), 0.6), false, holder)
	if danger:
		k.box(Vector3(0.6, 0.13, 0.016), Vector3(0, 0.115, 0.002), Mats.solid(Color(0.55, 0.08, 0.05), 0.6), false, holder)
	for row in [[text, 0.115, 44, Color(0.9, 0.88, 0.8) if danger else Color(0.08, 0.08, 0.08)], [sub, -0.06, 38, Color(0.08, 0.08, 0.08)]]:
		var l := Label3D.new()
		l.text = row[0]
		l.font_size = row[2]
		l.pixel_size = 0.0028
		l.modulate = row[3]
		l.outline_size = 0
		l.shaded = true
		l.position = Vector3(0, row[1], 0.012)
		holder.add_child(l)


func _caged_lamp(pos: Vector3, normal: Vector3) -> void:
	var m := Mats.emissive(Color(1.0, 0.86, 0.6), 4.5)
	k.box(Vector3(0.13, 0.2, 0.13), pos + normal * 0.09, m, false, null, false)
	k.box(Vector3(0.2, 0.05, 0.2), pos + normal * 0.09 + Vector3(0, 0.13, 0), _dark)
	for i in 4:
		var a := i * PI * 0.5
		k.box(Vector3(0.012, 0.22, 0.012), pos + normal * 0.09 + Vector3(cos(a) * 0.085, 0, sin(a) * 0.085), _dark)
	_glow(pos + normal * 0.35, Color(1.0, 0.84, 0.58), 0.55, 3.6)


## Fittings that make the bay a working space: the hoist over the moon pool,
## grating, caged lamps, red strip lights, lockers, signs and a spare suit.
func _dress_dive_bay() -> void:
	var pz := 8.4
	var yellow := Mats.rough(Color(0.5, 0.36, 0.05), 0.6, 1.4)
	var steel := k.metal(Color(0.2, 0.2, 0.21), 0.45)
	# Hoist: overhead rails, a trolley, the winch between two cheek plates.
	for sx in [-0.5, 0.5]:
		k.box(Vector3(0.1, 0.12, 4.8), Vector3(sx, CEIL - 0.1, pz), steel)
	k.box(Vector3(1.3, 0.1, 0.9), Vector3(0, CEIL - 0.2, pz), steel)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(0.16, 0.66, 0.84), Vector3(sx * 0.56, CEIL - 0.56, pz), yellow)
		k.box(Vector3(0.17, 0.12, 0.86), Vector3(sx * 0.56, CEIL - 0.86, pz), k.hazard_material())
	k.cyl(0.25, 0.96, Vector3(0, CEIL - 0.54, pz), Vector3(1, 0, 0), Mats.solid(Color(0.03, 0.03, 0.03), 0.55, 0.4), null, 24)
	k.box(Vector3(1.0, 0.1, 0.84), Vector3(0, CEIL - 0.26, pz), yellow)
	# The hook block hanging over the pool.
	for sx in [-0.15, 0.15]:
		k.cyl(0.012, 0.52, Vector3(sx, 1.67, pz), Vector3(0, 1, 0), steel)
	k.box(Vector3(0.52, 0.38, 0.24), Vector3(0, 1.25, pz), yellow)
	k.box(Vector3(0.54, 0.09, 0.26), Vector3(0, 1.08, pz), k.hazard_material())
	k.cyl(0.11, 0.3, Vector3(0, 1.27, pz), Vector3(0, 0, 1), steel)
	var hook := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.075
	tor.outer_radius = 0.12
	hook.mesh = tor
	hook.material_override = k.metal(Color(0.3, 0.2, 0.12), 0.5)
	hook.rotation_degrees.x = 90.0
	hook.position = Vector3(0, 0.93, pz)
	add_child(hook)
	# Deck grating round the pool: slats over a dark well.
	var slat := k.metal(Color(0.1, 0.1, 0.105), 0.55)
	var well := Mats.solid(Color(0.01, 0.01, 0.012), 0.9)
	for panel in [[Vector3(0, 0, pz - 1.35), Vector3(3.3, 0, 0.6), true], [Vector3(0, 0, pz + 1.35), Vector3(3.3, 0, 0.6), true],
			[Vector3(-1.38, 0, pz), Vector3(0.55, 0, 2.0), false], [Vector3(1.38, 0, pz), Vector3(0.55, 0, 2.0), false]]:
		var c: Vector3 = panel[0]
		var sz: Vector3 = panel[1]
		k.box(Vector3(sz.x, 0.006, sz.z), c + Vector3(0, 0.004, 0), well, false, null, false)
		var along_x: bool = panel[2]
		var count := int((sz.z if along_x else sz.x) / 0.09)
		for i in count:
			var off := (i - (count - 1) * 0.5) * 0.09
			if along_x:
				k.box(Vector3(sz.x, 0.03, 0.035), c + Vector3(0, 0.02, off), slat, false, null, false)
			else:
				k.box(Vector3(0.035, 0.03, sz.z), c + Vector3(off, 0.02, 0), slat, false, null, false)
	# Caged lamps and red strip lights.
	_caged_lamp(Vector3(-ROOM_W, 2.05, 5.75), Vector3(1, 0, 0))
	_caged_lamp(Vector3(-ROOM_W, 2.05, 10.2), Vector3(1, 0, 0))
	_caged_lamp(Vector3(ROOM_W, 2.05, 8.75), Vector3(-1, 0, 0))
	var red := Mats.emissive(Color(1.0, 0.1, 0.06), 6.0)
	for sx in [-1.25, 1.25]:
		k.box(Vector3(0.55, 0.07, 0.05), Vector3(sx, 2.12, Z_STERN - 0.03), red, false, null, false)
	k.box(Vector3(0.05, 0.07, 0.55), Vector3(ROOM_W - 0.03, 2.12, 10.1), red, false, null, false)
	_glow(Vector3(0.9, 2.0, Z_STERN - 0.6), Color(1.0, 0.12, 0.07), 0.7, 4.2)
	# Lockers by the forward bulkhead, hanging chains, and signs.
	for i in 2:
		k.box(Vector3(0.52, 1.86, 0.5), Vector3(-1.72 + i * 0.55, 0.93, Z_BH2 + 0.43), _frame)
		k.box(Vector3(0.02, 0.1, 0.02), Vector3(-1.56 + i * 0.55, 1.05, Z_BH2 + 0.69), k.metal(Color(0.5, 0.5, 0.5), 0.3))
		for v in 3:
			k.box(Vector3(0.3, 0.012, 0.012), Vector3(-1.72 + i * 0.55, 1.55 + v * 0.05, Z_BH2 + 0.685), _dark)
	k.collider(Vector3(1.1, 1.86, 0.5), Vector3(-1.45, 0.93, Z_BH2 + 0.43))
	for cx in [-0.95, -1.25]:
		k.cyl(0.014, 1.05, Vector3(cx, CEIL - 0.6, 6.9 + cx * 0.3), Vector3(0, 1, 0), _dark)
	_sign("DANGER", "DIVE BAY", Vector3(ROOM_W - 0.012, 1.78, 5.85), -90.0, true)
	_sign("SECURE", "GEAR", Vector3(-0.9, 2.12, Z_BH2 + 0.165), 0.0, false)
	_sign("DANGER", "KEEP CLEAR OF POOL", Vector3(-1.35, 1.75, Z_STERN - 0.012), 180.0, true)
	# A spare suit standing ready in the corner.
	var spare := Humanoid.create("res://assets/characters/player.glb")
	spare.position = Vector3(-1.72, 0.0, 10.55)
	spare.face(Vector3(0.7, 0, -1.0))
	add_child(spare)
	DiverSuit.dress(spare, false)
	spare.play("idle_subtle")


func _build_services() -> void:
	var pipe_a := k.surf("rusty_painted_metal", {"uv_scale": 0.9, "tint": Color(0.42, 0.36, 0.34)})
	var pipe_b := k.surf("green_metal_rust", {"uv_scale": 0.9, "tint": Color(0.4, 0.48, 0.5)})
	var steel := k.metal(Color(0.22, 0.22, 0.23), 0.4)
	# Pipe runs along the upper corners of the wide rooms.
	for seg in [[Z_BOW, Z_BH1 - 0.2, ROOM_W], [Z_BH2 + 0.2, Z_STERN, ROOM_W], [Z_BH1 + 0.2, Z_BH2 - 0.2, PASS_W]]:
		var z0: float = seg[0]
		var z1: float = seg[1]
		var hw: float = seg[2]
		var zc := (z0 + z1) * 0.5
		var length := z1 - z0
		k.cyl(0.07, length, Vector3(-hw + 0.28, CEIL - 0.3, zc), Vector3(0, 0, 1), pipe_a)
		k.cyl(0.045, length, Vector3(-hw + 0.46, CEIL - 0.27, zc), Vector3(0, 0, 1), pipe_b)
		k.cyl(0.055, length, Vector3(hw - 0.3, CEIL - 0.3, zc), Vector3(0, 0, 1), pipe_b)
		k.cyl(0.03, length, Vector3(hw - 0.46, CEIL - 0.26, zc), Vector3(0, 0, 1), steel)
		# Cable tray down the centreline.
		k.box(Vector3(0.24, 0.025, length), Vector3(0.45 if hw > 1.5 else 0.0, CEIL - 0.2, zc), _dark)
		for i in 3:
			k.cyl(0.011, length, Vector3((0.45 if hw > 1.5 else 0.0) - 0.07 + i * 0.07, CEIL - 0.18, zc), Vector3(0, 0, 1), Mats.solid(Color(0.02, 0.02, 0.02), 0.6))
	k.kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe02", Vector3(-ROOM_W + 0.14, 1.0, -5.9), Vector3(0, 90, 0))
	k.kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe03", Vector3(ROOM_W - 0.16, 0.8, 5.5), Vector3(0, -90, 0))
	k.kit_part("modular_industrial_pipes_01", "modular_industrial_pipes_01_pipe02", Vector3(-ROOM_W + 0.14, 1.0, 10.6), Vector3(0, 90, 0))


func _lamp(pos: Vector3, energy: float, shadows: bool) -> void:
	# Caged bulkhead lamp: a white bulb for normal running, red for silent.
	k.box(Vector3(0.3, 0.05, 0.16), pos + Vector3(0, 0.03, 0), _dark)
	var wm := Mats.emissive_unique(Color(1.0, 0.9, 0.74), 4.0)
	k.box(Vector3(0.2, 0.05, 0.08), pos + Vector3(0, -0.02, 0), wm, false, null, false)
	var wl := _glow(pos + Vector3(0, -0.2, 0), Color(1.0, 0.88, 0.72), energy, 6.5, shadows)
	white_lights.append(wl)
	white_mats.append(wm)
	wl.set_meta("base", energy)
	var rm := Mats.emissive_unique(Color(1.0, 0.1, 0.06), 0.0)
	k.box(Vector3(0.07, 0.045, 0.07), pos + Vector3(0.2, -0.02, 0), rm, false, null, false)
	var rl := _glow(pos + Vector3(0.2, -0.2, 0), Color(1.0, 0.12, 0.07), 0.0, 6.5, shadows)
	red_lights.append(rl)
	red_mats.append(rm)
	rl.set_meta("base", energy * 1.15)


func _build_lights() -> void:
	_lamp(Vector3(0.0, CEIL - 0.2, -4.2), 1.5, true)
	_lamp(Vector3(0.9, CEIL - 0.2, -1.0), 1.6, true)
	_lamp(Vector3(0.0, CEIL - 0.2, 2.5), 1.5, true)
	_lamp(Vector3(0.9, CEIL - 0.2, 6.4), 1.6, true)
	_lamp(Vector3(-0.6, CEIL - 0.2, 9.8), 1.5, true)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(ROOM_W * 2.0 + 0.4, CEIL + 0.3, (Z_STERN - Z_BOW) + 0.4)
	probe.position = Vector3(0, CEIL * 0.5, (Z_STERN + Z_BOW) * 0.5)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.7
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	add_child(probe)


func _build_water() -> void:
	water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(ROOM_W * 2.0, Z_STERN - Z_BOW)
	water.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.07, 0.09, 0.82)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.04
	m.metallic = 0.1
	water.material_override = m
	water.position = Vector3(0, -0.1, (Z_STERN + Z_BOW) * 0.5)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.visible = false
	add_child(water)


# ------------------------------------------------------------------ state

## 0 = normal white lighting, 1 = fully red (silent running / emergency).
func set_red(amount: float, pulse: float = 1.0) -> void:
	for i in white_lights.size():
		var base: float = white_lights[i].get_meta("base")
		white_lights[i].light_energy = base * lerpf(1.0, 0.04, amount)
		white_mats[i].emission_energy_multiplier = lerpf(4.0, 0.15, amount)
	for i in red_lights.size():
		var rbase: float = red_lights[i].get_meta("base")
		red_lights[i].light_energy = rbase * amount * pulse
		red_mats[i].emission_energy_multiplier = 6.0 * amount * pulse


func set_cargo(count: int) -> void:
	for i in cargo_nodes.size():
		cargo_nodes[i].visible = i < count


func set_flood(level: float) -> void:
	water.visible = level > 0.005
	water.position.y = lerpf(-0.05, 1.25, clampf(level, 0.0, 1.0))


func water_height() -> float:
	return water.position.y if water.visible else -1.0

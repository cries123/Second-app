extends Node3D
## Submarine salvage slice. You crew a small sub alone: take the helm and
## navigate by sonar, dock at wrecks, winch crates up in the dive bay, weld
## breaches when a rival's torpedo finds you, and get the haul back to the buoy.
##
## Co-op: one player hosts and owns the simulation; up to three friends join
## and mirror it. Helm orders and work at the stations go to the host as
## requests, and the host sends everyone the same picture back.
##
## Run:        godot --path . res://game/sub.tscn
## Host/join:  ... -- --host      |  ... -- --join=192.168.1.20
##             (add --profile=name to run two copies on one computer)
## Stills:     ... -- --shot=control|helm|bow|buoy|buoy_ext|rock|leviathan|bay|flood|silent|crew --out=/abs/file.png --frames=30
## Logic test: godot --headless --path . res://game/sub.tscn -- --selftest

enum Mode { TITLE, WALK, HELM, PAUSED, SUNK }

const SALVAGE_TIME := 6.0
const EXTRACT_TIME := 3.0
const WELD_TIME := 3.5
const REACH := 1.9
const PORT := 24642
const MAX_CREW := 4
const SPAWNS: Array[Vector3] = [Vector3(0.0, 0.05, -2.9), Vector3(0.9, 0.05, -2.3), Vector3(-0.9, 0.05, -2.3), Vector3(0.6, 0.05, -0.9)]

enum Net { SOLO, HOST, CLIENT }

var mode: int = Mode.TITLE
var interior: SubInterior
var player: PlayerFP
var sim: OceanSim
var sonar: SonarScreen        # read-out screen on the dash (also holds the dock hint)
var scope: SonarScreen        # round sonar scope
var gauges: GaugePanel        # analog dials, including the decibel meter
var ocean: OceanView          # the trench outside the windshield
var env: Environment

# Interaction.
var stations: Array[Dictionary] = []
var target: Dictionary = {}
var hold_t := 0.0
var holding := false
## Set when a press has just been used (e.g. to leave the helm) so the same
## press cannot trigger the next thing; cleared when the key is released.
var interact_lock := false

# Co-op. The host owns the simulation; everyone else mirrors it.
var net_mode: int = Net.SOLO
var world_seed := 7
var crew := {}            # peer id -> {"index": int, "avatar": CrewAvatar or null}
var helm_peer := 0        # who has the helm; 0 = nobody
var working := {}         # peer id -> "salvage" | "extract" | "leak:<n>"
var my_work := ""
var my_rudder := 0.0
var _sent_rudder := 0.0
var _snap_t := 0.0
var _pose_t := 0.0
var _placed := false
var _pending_events: Array[Dictionary] = []
var lbl_net: Label
var ip_edit: LineEdit
var _nettest: SubNetTest

# Damage control.
var leaks: Array[Dictionary] = []
var red_amount := 0.0
var shake := 0.0
var sunk_t := 0.0

# HUD nodes.
var ui: CanvasLayer
var lbl_prompt: Label
var bar_hold: ProgressBar
var lbl_objective: Label
var lbl_status: Label
var lbl_alert: Label
var alert_t := 0.0
var dot: ColorRect
var fade: ColorRect
var title_box: Control
var pause_box: Control

# Audio.
var snd_ping: AudioStreamWAV
var ping_player: AudioStreamPlayer
var engine: AudioStreamPlayer
var hum: AudioStreamPlayer
var alarm: AudioStreamPlayer
var heart: AudioStreamPlayer
var work: AudioStreamPlayer

# Screenshot / test harness.
var shot := ""
var shot_frames := 30
var shot_out := ""
var _frame := 0
var _t := 0.0
var _playtest: SubPlaytest
var _dot_tex: GradientTexture2D


func _ready() -> void:
	var selftest := false
	var playtest := false
	var want_host := false
	var join_ip := ""
	var port := PORT
	var nettest := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
		elif a.begins_with("--frames="):
			shot_frames = int(a.substr(9))
		elif a.begins_with("--out="):
			shot_out = a.substr(6)
		elif a == "--selftest":
			selftest = true
		elif a == "--playtest":
			playtest = true
		elif a == "--host":
			want_host = true
		elif a.begins_with("--join="):
			join_ip = a.substr(7)
		elif a.begins_with("--port="):
			port = int(a.substr(7))
		elif a.begins_with("--nettest="):
			nettest = a.substr(10)
	if selftest:
		var ok := SubSelfTest.run()
		get_tree().quit(0 if ok else 1)
		return
	_setup_input()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	crew = {1: {"index": 0, "avatar": null}}
	sim = OceanSim.new(world_seed)
	_build_environment()
	interior = SubInterior.new()
	add_child(interior)
	player = PlayerFP.new()
	player.position = Vector3(0.0, 0.05, -2.9)
	add_child(player)
	_build_sonar()
	_build_stations()
	_build_hud()
	_build_audio()
	if playtest:
		_playtest = SubPlaytest.new()
		_playtest.run(self)
	elif shot != "":
		_setup_shot()
	else:
		_set_mode(Mode.TITLE)
		if want_host:
			host_game(port)
		elif join_ip != "":
			join_game(join_ip, port)
	if nettest != "":
		_nettest = SubNetTest.new()
		_nettest.run(self, nettest)


func _setup_input() -> void:
	for pair in [["silent", KEY_R], ["ping", KEY_SPACE], ["quit_game", KEY_Q], ["lights", KEY_L]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var ev := InputEventKey.new()
			ev.physical_keycode = pair[1]
			InputMap.action_add_event(pair[0], ev)


# ------------------------------------------------------------------ build

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.42, 0.5)
	env.ambient_light_energy = 0.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.35
	env.tonemap_white = 8.0
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 3.0
	env.ssao_power = 1.6
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 3.0
	env.sdfgi_enabled = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.12
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.3
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.7)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.02
	env.volumetric_fog_albedo = Color(0.8, 0.88, 0.95)
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_gi_inject = 0.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _dash_view(control: Control, px: Vector2i) -> ViewportTexture:
	var vp := SubViewport.new()
	vp.size = px
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.disable_3d = true
	add_child(vp)
	vp.add_child(control)
	control.position = Vector2.ZERO
	control.size = Vector2(px)
	return vp.get_texture()


func _build_sonar() -> void:
	scope = SonarScreen.new()
	scope.layout = "scope"
	scope.font_scale = 1.5
	interior.scope_mat.albedo_texture = _dash_view(scope, Vector2i(640, 640))
	sonar = SonarScreen.new()
	sonar.layout = "status"
	interior.status_mat.albedo_texture = _dash_view(sonar, Vector2i(720, 520))
	gauges = GaugePanel.new()
	interior.gauge_mat.albedo_texture = _dash_view(gauges, Vector2i(720, 520))
	ocean = OceanView.new()
	add_child(ocean)
	_bind_sim()


## Points every display at the current simulation (it is replaced when
## joining a host or leaving a session).
func _bind_sim() -> void:
	scope.sim = sim
	sonar.sim = sim
	gauges.sim = sim
	if ocean.built_seed != world_seed or ocean.root == null:
		ocean.build(sim, world_seed)


func _build_stations() -> void:
	stations.append({"id": "helm", "pos": Vector3(0.0, 1.0, -4.75), "hold": 0.0})
	stations.append({"id": "salvage", "pos": Vector3(SubInterior.ROOM_W - 0.45, 1.15, 7.3), "hold": SALVAGE_TIME})


func _label(parent: Control, size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func _build_hud() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	dot = ColorRect.new()
	dot.color = Color(1, 1, 1, 0.75)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	root.add_child(dot)

	lbl_prompt = _label(root, 28, Color(1, 1, 1))
	lbl_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lbl_prompt.position = Vector2(0, -190)
	lbl_prompt.custom_minimum_size = Vector2(900, 0)
	lbl_prompt.offset_left = -450
	lbl_prompt.offset_right = 450

	bar_hold = ProgressBar.new()
	bar_hold.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar_hold.offset_left = -180
	bar_hold.offset_right = 180
	bar_hold.offset_top = -140
	bar_hold.offset_bottom = -122
	bar_hold.show_percentage = false
	bar_hold.max_value = 1.0
	bar_hold.visible = false
	root.add_child(bar_hold)

	lbl_objective = _label(root, 24, Color(0.75, 1.0, 0.92))
	lbl_objective.position = Vector2(36, 30)
	lbl_objective.custom_minimum_size = Vector2(640, 0)
	lbl_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	lbl_status = _label(root, 22, Color(0.85, 0.9, 0.92))
	lbl_status.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lbl_status.offset_left = -520
	lbl_status.offset_right = -36
	lbl_status.offset_top = 30

	lbl_alert = _label(root, 44, Color(1.0, 0.3, 0.22))
	lbl_alert.set_anchors_preset(Control.PRESET_CENTER_TOP)
	lbl_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_alert.offset_left = -800
	lbl_alert.offset_right = 800
	lbl_alert.offset_top = 150
	lbl_alert.modulate.a = 0.0

	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

	title_box = _overlay(root, "HULLJACK", "co-op prototype",
		"Crew a small salvage sub in a dark trench, alone or with up to three friends.\n\n"
		+ "WASD move   ·   mouse look   ·   SHIFT hurry   ·   E use / hold\n"
		+ "At the helm:  W/S engine   A/D rudder   SPACE ping   R silent running   F dock\n\n"
		+ "Pinging shows you the trench, and shows everyone where you are.\n"
		+ "Another boat is out there. It is not friendly.")
	_build_title_menu()
	pause_box = _overlay(root, "PAUSED", "", "ESC  resume\nQ  quit to desktop")
	pause_box.visible = false


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(210, 56)
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(on_press)
	return b


func _build_title_menu() -> void:
	var v := title_box.get_child(0) as VBoxContainer
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	row.add_child(_button("Dive solo", func() -> void: start_solo()))
	row.add_child(_button("Host a crew", func() -> void: host_game(PORT)))
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "host address"
	ip_edit.text = "127.0.0.1"
	ip_edit.custom_minimum_size = Vector2(260, 56)
	ip_edit.add_theme_font_size_override("font_size", 24)
	row.add_child(ip_edit)
	row.add_child(_button("Join", func() -> void: join_game(ip_edit.text.strip_edges(), PORT)))
	lbl_net = _label(v, 22, Color(1.0, 0.75, 0.4))
	lbl_net.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _overlay(parent: Control, heading: String, sub: String, body: String) -> Control:
	var box := ColorRect.new()
	box.color = Color(0.0, 0.02, 0.03, 0.86)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18)
	box.add_child(v)
	var h := _label(v, 96, Color(0.45, 1.0, 0.85))
	h.text = heading
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if sub != "":
		var s := _label(v, 24, Color(0.45, 0.7, 0.68))
		s.text = sub
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := _label(v, 26, Color(0.85, 0.92, 0.92))
	b.text = body
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return box


func _make_ping() -> AudioStreamWAV:
	var sr := 22050
	var n := int(sr * 1.6)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / sr
		var envl := exp(-t * 3.2) * minf(1.0, t * 400.0)
		var s := sin(TAU * 1180.0 * t) * envl
		# Two quieter echoes.
		if t > 0.45:
			s += sin(TAU * 1180.0 * (t - 0.45)) * exp(-(t - 0.45) * 4.0) * 0.28
		if t > 0.9:
			s += sin(TAU * 1180.0 * (t - 0.9)) * exp(-(t - 0.9) * 4.5) * 0.12
		data.encode_s16(i * 2, int(clampf(s * 0.7, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = false
	w.data = data
	return w


func _build_audio() -> void:
	snd_ping = _make_ping()
	ping_player = AudioStreamPlayer.new()
	ping_player.stream = snd_ping
	add_child(ping_player)
	engine = Sfx.loop("engine", -30.0)
	hum = Sfx.loop("city", -14.0)
	alarm = Sfx.loop("alarm", -80.0)
	heart = Sfx.loop("heartbeat", -80.0)
	work = Sfx.loop("rob", -80.0)


# ------------------------------------------------------------------ modes

func _set_mode(m: int) -> void:
	mode = m
	title_box.visible = m == Mode.TITLE
	pause_box.visible = m == Mode.PAUSED
	var live := m == Mode.WALK or m == Mode.HELM or m == Mode.SUNK
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if live else Input.MOUSE_MODE_VISIBLE
	dot.visible = m == Mode.WALK
	Game.set_state(Game.State.PLAYING if live else Game.State.PAUSED)
	if m == Mode.PAUSED:
		player.frozen = true
	elif m == Mode.WALK:
		player.frozen = false


func _unhandled_input(event: InputEvent) -> void:
	if shot != "":
		return
	if mode == Mode.TITLE:
		return
	if event.is_action_pressed("pause"):
		if mode == Mode.PAUSED:
			_set_mode(_resume_mode)
		elif mode == Mode.WALK or mode == Mode.HELM:
			_resume_mode = mode
			_set_mode(Mode.PAUSED)
	if mode == Mode.PAUSED and event.is_action_pressed("quit_game"):
		Game.save_game()
		get_tree().quit()

var _resume_mode: int = Mode.WALK


func _enter_helm() -> void:
	mode = Mode.HELM
	player.frozen = true
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.05, -4.85)
	player.yaw = 0.0
	player.rotation.y = 0.0
	player.cam.position.y = 1.4
	player.cam.rotation = Vector3(deg_to_rad(-10.0), 0.0, 0.0)
	var tw := create_tween()
	tw.tween_property(player.cam, "fov", 78.0, 0.35)
	dot.visible = false
	Sfx.play("click", -8.0)


func _leave_helm() -> void:
	mode = Mode.WALK
	interact_lock = true
	my_rudder = 0.0
	_sent_rudder = 0.0
	player.global_position = Vector3(0.0, 0.05, -4.05)
	player.yaw = 0.0
	player.pitch = 0.0
	player.frozen = false
	var tw := create_tween()
	tw.tween_property(player.cam, "fov", 72.0, 0.25)
	dot.visible = true
	Sfx.play("click", -8.0)


# ------------------------------------------------------------------ loop

func _physics_process(delta: float) -> void:
	if sim == null or mode == Mode.TITLE:
		return
	if mode == Mode.PAUSED and net_mode == Net.SOLO:
		return
	_t += delta
	if mode == Mode.HELM:
		_helm_input(delta)
	if is_host():
		sim.salvaging = sim.at_wreck() and working.values().has("salvage")
		sim.step(delta)
		var evs: Array[Dictionary] = []
		evs.assign(sim.events)
		sim.events.clear()
		evs.append_array(_pending_events)
		_pending_events.clear()
		_host_events(evs)
		_handle_events(evs)
		_update_flooding(delta)
		if _has_peers():
			if not evs.is_empty():
				net_events.rpc(evs)
			_snap_t -= delta
			if _snap_t <= 0.0:
				_snap_t = 1.0 / 12.0
				net_snapshot.rpc(sim.get_state())
	else:
		sim.advance_visual(delta)
	if mode == Mode.WALK:
		_update_interaction(delta)
	elif mode == Mode.SUNK:
		_update_sunk(delta)
	_send_pose(delta)
	_update_presentation(delta)


func _helm_input(delta: float) -> void:
	if Input.is_action_just_pressed("move_forward"):
		_helm_cmd("throttle", 1.0)
		Sfx.play("click", -12.0)
	if Input.is_action_just_pressed("move_back"):
		_helm_cmd("throttle", -1.0)
		Sfx.play("click", -12.0)
	var steer := Input.get_axis("move_left", "move_right")
	my_rudder = move_toward(my_rudder, steer, 2.5 * delta)
	if absf(my_rudder - _sent_rudder) > 0.02 or (my_rudder == 0.0 and _sent_rudder != 0.0):
		_sent_rudder = my_rudder
		_helm_cmd("rudder", my_rudder)
	if Input.is_action_just_pressed("ping"):
		if sim.ping_cd > 0.0:
			Sfx.play("deny", -14.0)
		else:
			_helm_cmd("ping")
	if Input.is_action_just_pressed("silent"):
		_helm_cmd("silent")
	if Input.is_action_just_pressed("lights"):
		_helm_cmd("lights")
		Sfx.play("click", -10.0)
	if Input.is_action_just_pressed("vehicle"):
		if sim.docked.is_empty() and sim.dock_candidate().is_empty():
			Sfx.play("deny", -14.0)
		_helm_cmd("dock")
	if Input.is_action_just_pressed("interact"):
		interact_lock = true
		_request_helm(false)
	var cand := sim.dock_candidate()
	sonar.hint = ("F  DOCK WITH " + str(cand["name"])) if not cand.is_empty() else ("F  UNDOCK" if not sim.docked.is_empty() else "")


## Host only: decisions that follow from what just happened in the sim.
func _host_events(evs: Array[Dictionary]) -> void:
	for e in evs:
		if e["type"] == "damage" and (e["cause"] == "torpedo" or float(e["amount"]) > 12.0):
			var idx := _pick_leak_idx()
			if idx >= 0:
				_spawn_leak_idx(idx)
				if _has_peers():
					net_spawn_leak.rpc(idx)


## Everyone: sounds, alerts and camera shake for what happened.
func _handle_events(evs: Array[Dictionary]) -> void:
	for e in evs:
		match e["type"]:
			"ping":
				if e["owner"] == "player":
					ping_player.pitch_scale = 1.0
					ping_player.volume_db = -4.0
					ping_player.play()
				else:
					var d: float = (sim.rival["pos"] as Vector2).distance_to(sim.pos)
					if d < 1800.0:
						ping_player.pitch_scale = 0.62
						ping_player.volume_db = lerpf(-6.0, -24.0, clampf(d / 1800.0, 0.0, 1.0))
						ping_player.play()
			"torpedo":
				Sfx.play("star", -4.0)
				_alert("TORPEDO IN THE WATER")
			"damage":
				shake = maxf(shake, 0.5 if e["cause"] == "torpedo" else 0.25)
				Sfx.play("crash", 0.0)
			"painted":
				_alert("THEY HAVE US ON SONAR")
			"found":
				Sfx.play("radio", -6.0)
			"dock":
				Sfx.play("door", -4.0)
			"undock":
				Sfx.play("door", -8.0, 0.8)
			"crate":
				Sfx.play("stash", -2.0)
			"sunk":
				_on_sunk()
			"silent":
				Sfx.play("click", -6.0, 0.7)


func _alert(text: String) -> void:
	lbl_alert.text = text
	alert_t = 3.2


## Host only: chooses where the next breach opens. -1 if every spot is open.
func _pick_leak_idx() -> int:
	var free: Array[int] = []
	for i in interior.leak_points.size():
		var used := false
		for l in leaks:
			if l["idx"] == i:
				used = true
		if not used:
			free.append(i)
	if free.is_empty():
		return -1
	return free[randi() % free.size()]


func _spawn_leak_idx(idx: int) -> void:
	for l in leaks:
		if l["idx"] == idx:
			return
	var lp: Dictionary = interior.leak_points[idx]
	var n: Vector3 = lp["normal"]
	var holder := Node3D.new()
	holder.position = lp["pos"]
	interior.add_child(holder)
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	pm.direction = n
	pm.spread = 14.0
	pm.initial_velocity_min = 4.5
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	p.process_material = pm
	p.amount = 280
	p.lifetime = 0.7
	if _dot_tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = grad
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 32
		_dot_tex.height = 32
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.7, 0.88, 1.0, 0.4)
	qm.albedo_texture = _dot_tex
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = qm
	p.draw_pass_1 = q
	holder.add_child(p)
	# Scorched split in the plating.
	var crack := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(0.05, 0.34, 0.03) if absf(n.z) > 0.5 else Vector3(0.03, 0.34, 0.05)
	crack.mesh = cb
	crack.material_override = Mats.solid(Color(0.01, 0.01, 0.01), 0.9)
	crack.rotation_degrees = Vector3(0, 0, 24) if absf(n.z) > 0.5 else Vector3(24, 0, 0)
	holder.add_child(crack)
	var spark := OmniLight3D.new()
	spark.light_color = Color(1.0, 0.75, 0.35)
	spark.light_energy = 0.0
	spark.omni_range = 3.5
	spark.position = n * 0.25
	holder.add_child(spark)
	leaks.append({"idx": idx, "node": holder, "spark": spark, "room": lp["room"]})
	stations.append({"id": "leak", "leak_idx": idx, "pos": lp["pos"] + n * 0.2, "hold": WELD_TIME})
	_alert("BREACH IN THE " + str(lp["room"]))


func _seal_leak(idx: int) -> void:
	for i in leaks.size():
		if leaks[i]["idx"] == idx:
			(leaks[i]["node"] as Node).queue_free()
			leaks.remove_at(i)
			break
	stations = stations.filter(func(s: Dictionary) -> bool: return not (s["id"] == "leak" and s["leak_idx"] == idx))
	sim.say("BREACH SEALED")
	Sfx.play("buy", -6.0)


func _update_flooding(delta: float) -> void:
	if sim.sunk:
		return
	if leaks.size() > 0:
		sim.flood = minf(1.0, sim.flood + leaks.size() * 0.011 * delta)
		if sim.flood >= 1.0:
			sim.say("FLOODED")
			sim.sink()
	else:
		sim.flood = maxf(0.0, sim.flood - 0.02 * delta)


func _on_sunk() -> void:
	mode = Mode.SUNK
	sunk_t = 0.0
	player.frozen = true
	Game.times_busted += 1
	Sfx.play("busted", 0.0)
	_alert("BOAT LOST")


func _update_sunk(delta: float) -> void:
	sunk_t += delta
	fade.color.a = clampf(sunk_t / 2.0, 0.0, 1.0)
	if sunk_t > 4.5 and is_host():
		sim.respawn()
		sim.say("TOWED BACK TO THE BUOY. CARGO LOST.")
		helm_peer = 0
		working.clear()
		if _has_peers():
			net_respawn.rpc()
		_local_respawn()


## Everyone: back on your feet in a patched-up boat.
func _local_respawn() -> void:
	for l in leaks:
		(l["node"] as Node).queue_free()
	leaks.clear()
	stations = stations.filter(func(s: Dictionary) -> bool: return s["id"] != "leak")
	helm_peer = 0
	working.clear()
	my_work = ""
	my_rudder = 0.0
	_sent_rudder = 0.0
	player.global_position = SPAWNS[_my_index() % SPAWNS.size()]
	player.velocity = Vector3.ZERO
	player.frozen = false
	player.cam.fov = 72.0
	mode = Mode.WALK
	dot.visible = true
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 0.0, 1.5)


# ------------------------------------------------------------------ interaction

func _station_state(s: Dictionary) -> Dictionary:
	# Returns {prompt, blocked, hold} for the station as things stand now.
	match s["id"]:
		"helm":
			if helm_peer != 0 and helm_peer != my_id():
				return {"prompt": "%s has the helm" % crew_name(helm_peer), "blocked": true, "hold": 0.0}
			return {"prompt": "E   Take the helm", "blocked": false, "hold": 0.0}
		"salvage":
			if sim.at_buoy():
				if sim.cargo.is_empty():
					return {"prompt": "Nothing in the hold to send up", "blocked": true, "hold": 0.0}
				return {"prompt": "Hold E   Send %s up the buoy line" % Game.money(sim.cargo_value()), "blocked": false, "hold": EXTRACT_TIME}
			if not sim.at_wreck():
				return {"prompt": "Winch idle. Dock at a wreck from the helm first", "blocked": true, "hold": 0.0}
			if sim.cargo.size() >= OceanSim.CARGO_MAX:
				return {"prompt": "Hold is full. Take it back to the buoy", "blocked": true, "hold": 0.0}
			if sim.crates_left() == 0:
				return {"prompt": "This wreck is picked clean", "blocked": true, "hold": 0.0}
			return {"prompt": "Hold E   Winch up a crate  (%d left, it is noisy)" % sim.crates_left(), "blocked": false, "hold": SALVAGE_TIME}
		"leak":
			return {"prompt": "Hold E   Weld the breach", "blocked": false, "hold": WELD_TIME}
	return {"prompt": "", "blocked": true, "hold": 0.0}


func _pick_station() -> Dictionary:
	var eye := player.eye_pos()
	var look := player.look_dir()
	var best: Dictionary = {}
	var best_score := -1.0
	for s in stations:
		var to: Vector3 = (s["pos"] as Vector3) - eye
		var d := to.length()
		if d > REACH:
			continue
		var facing := look.dot(to.normalized())
		if facing < 0.35:
			continue
		var score := facing - d * 0.2
		if score > best_score:
			best_score = score
			best = s
	return best


func _update_interaction(delta: float) -> void:
	if interact_lock:
		if Input.is_action_pressed("interact"):
			return
		interact_lock = false
	var s := _pick_station()
	if s.is_empty() or (not target.is_empty() and s != target):
		_stop_hold()
	target = s
	if s.is_empty():
		lbl_prompt.text = ""
		bar_hold.visible = false
		return
	var st := _station_state(s)
	lbl_prompt.text = st["prompt"]
	lbl_prompt.modulate = Color(1, 0.7, 0.5) if st["blocked"] else Color(1, 1, 1)
	if st["blocked"]:
		_stop_hold()
		if Input.is_action_just_pressed("interact"):
			Sfx.play("deny", -12.0)
		return
	var need: float = st["hold"]
	if need <= 0.0:
		if Input.is_action_just_pressed("interact") and s["id"] == "helm":
			_request_helm(true)
		return
	if Input.is_action_pressed("interact"):
		holding = true
		hold_t += delta
		_notify_work(_work_kind(s))
		bar_hold.visible = true
		bar_hold.value = hold_t / need
		if hold_t >= need:
			_complete(s)
			hold_t = 0.0
	else:
		_stop_hold()


func _stop_hold() -> void:
	holding = false
	hold_t = 0.0
	bar_hold.visible = false
	_notify_work("")


func _work_kind(s: Dictionary) -> String:
	if s["id"] == "leak":
		return "leak:%d" % int(s["leak_idx"])
	return "extract" if sim.at_buoy() else "salvage"


func _complete(s: Dictionary) -> void:
	var kind := _work_kind(s)
	var idx := int(s.get("leak_idx", -1))
	if is_host():
		_host_complete(kind, idx)
	else:
		req_complete.rpc_id(1, kind, idx)


# ------------------------------------------------------------------ presentation

func _objective() -> String:
	if mode == Mode.SUNK:
		return ""
	if leaks.size() > 0:
		return "BREACH! Find the spray and weld it before the boat floods."
	if sim.at_buoy() and not sim.cargo.is_empty():
		return "Docked at the buoy. Go aft to the dive bay and send the cargo up."
	if sim.at_wreck():
		if sim.cargo.size() >= OceanSim.CARGO_MAX or sim.crates_left() == 0:
			return "Done here. Take the helm, undock (F) and head for the buoy."
		return "Docked at %s. Go aft to the dive bay and winch up crates." % str(sim.docked["name"])
	if not sim.cargo.is_empty():
		return "Carrying %s. Get back to the buoy to bank it, or risk another wreck." % Game.money(sim.cargo_value())
	if mode == Mode.HELM:
		return "Ping (SPACE) to find a wreck, then close in and dock (F). Every ping gives you away."
	return "Take the helm at the front of the control room."


func _update_presentation(delta: float) -> void:
	# Lighting: red when silent, pulsing red when breached.
	var want := 1.0 if (sim.silent or leaks.size() > 0) else 0.0
	red_amount = move_toward(red_amount, want, delta * 1.6)
	var pulse := 1.0
	if leaks.size() > 0:
		pulse = 0.55 + 0.45 * sin(_t * 7.0)
	interior.set_red(red_amount, pulse)
	interior.set_cargo(sim.cargo.size())
	interior.set_flood(sim.flood)
	interior.set_headlights(sim.lights and not sim.sunk)
	ocean.update(sim, delta)
	player.wade = clampf(interior.water_height() / 0.9, 0.0, 1.0)
	interior.throttle_lever.rotation.x = lerpf(interior.throttle_lever.rotation.x, deg_to_rad(-34.0 + sim.step_i * 17.0), delta * 8.0)
	interior.winch_cable.visible = true
	interior.winch_cable.position.y = (SubInterior.CEIL - 0.48 - 0.95) + (sin(_t * 9.0) * 0.015 if sim.salvaging else 0.0)

	# Welding sparks.
	for l in leaks:
		var sp: OmniLight3D = l["spark"]
		var welding: bool = working.values().has("leak:%d" % int(l["idx"]))
		sp.light_energy = randf_range(1.5, 5.0) if welding else 0.0

	# The deck leans a little in a turn; hits shake the camera.
	var lean := -sim.rudder * clampf(sim.speed / 16.0, -1.0, 1.0) * 0.045
	player.roll = lerpf(player.roll, lean, delta * 2.0)
	shake = maxf(0.0, shake - delta * 0.9)
	player.cam.h_offset = randf_range(-1.0, 1.0) * shake * 0.08
	player.cam.v_offset = randf_range(-1.0, 1.0) * shake * 0.08
	if mode == Mode.HELM:
		player.cam.rotation.z = player.roll

	# Sound beds.
	if engine:
		var sp_frac := clampf(absf(sim.speed) / 16.0, 0.0, 1.0)
		engine.pitch_scale = 0.7 + sp_frac * 1.3
		engine.volume_db = lerpf(-34.0, -14.0, sp_frac) - (8.0 if sim.silent else 0.0)
	if alarm:
		alarm.volume_db = -20.0 if leaks.size() > 0 else -80.0
	if heart:
		heart.volume_db = -8.0 if sim.rival["state"] == OceanSim.Rival.HUNT else -80.0
	if work:
		work.volume_db = -8.0 if holding else -80.0

	# HUD text.
	lbl_objective.text = _objective()
	if mode == Mode.HELM:
		lbl_status.text = ""
		lbl_prompt.text = "W/S engine    A/D rudder    SPACE ping    R silent    L lights    F dock    E leave"
		lbl_prompt.modulate = Color(0.7, 0.85, 0.82, 0.75)
		bar_hold.visible = false
	else:
		lbl_status.text = "HULL %d%%    FLOOD %d%%\nCARGO %d/%d  (%s)\nBANKED %s" % [int(sim.hull), int(sim.flood * 100.0), sim.cargo.size(), OceanSim.CARGO_MAX, Game.money(sim.cargo_value()), Game.money(Game.banked)]
		if net_mode != Net.SOLO:
			lbl_status.text += "\nCREW %d   (%s)" % [crew.size(), "hosting" if net_mode == Net.HOST else "joined"]
	if alert_t > 0.0:
		alert_t -= delta
		lbl_alert.modulate.a = clampf(alert_t / 0.6, 0.0, 1.0)
		if alert_t <= 0.0:
			lbl_alert.add_theme_color_override("font_color", Color(1.0, 0.3, 0.22))


# ------------------------------------------------------------------ co-op: session

func my_id() -> int:
	return multiplayer.get_unique_id()


func is_host() -> bool:
	return net_mode != Net.CLIENT


func _has_peers() -> bool:
	return net_mode == Net.HOST and multiplayer.get_peers().size() > 0


func _my_index() -> int:
	if crew.has(my_id()):
		return int(crew[my_id()]["index"])
	return 0


func crew_name(peer: int) -> String:
	if not crew.has(peer):
		return "Someone"
	var i := int(crew[peer]["index"])
	return "The captain" if i == 0 else "Crew %d" % (i + 1)


func start_solo() -> void:
	net_mode = Net.SOLO
	_set_mode(Mode.WALK)


func host_game(port: int = PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CREW - 1)
	if err != OK:
		lbl_net.text = "Could not host on port %d. Is another copy already hosting?" % port
		return false
	multiplayer.multiplayer_peer = peer
	net_mode = Net.HOST
	crew = {1: {"index": 0, "avatar": null}}
	lbl_net.text = ""
	_set_mode(Mode.WALK)
	sim.say("HOSTING. CREW CAN JOIN YOUR ADDRESS")
	return true


func join_game(ip: String, port: int = PORT) -> bool:
	if ip == "":
		lbl_net.text = "Enter the host's address first."
		return false
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		lbl_net.text = "Could not start a connection to %s." % ip
		return false
	multiplayer.multiplayer_peer = peer
	net_mode = Net.CLIENT
	lbl_net.text = "Connecting to %s..." % ip
	return true


func _crew_indices() -> Dictionary:
	var out := {}
	for id in crew.keys():
		out[id] = int(crew[id]["index"])
	return out


## Makes the local crew list, and the characters standing in the boat,
## match the list the host holds.
func _sync_crew(indices: Dictionary) -> void:
	for id in crew.keys():
		if not indices.has(id):
			if crew[id]["avatar"] != null:
				(crew[id]["avatar"] as Node).queue_free()
			crew.erase(id)
	for id in indices.keys():
		var index := int(indices[id])
		if not crew.has(id):
			crew[id] = {"index": index, "avatar": null}
		crew[id]["index"] = index
		if id != my_id() and crew[id]["avatar"] == null:
			var av := CrewAvatar.create(index, crew_name(id))
			av.set_pose(SPAWNS[index % SPAWNS.size()], 0.0, CrewAvatar.Act.IDLE)
			interior.add_child(av)
			crew[id]["avatar"] = av


func _on_peer_connected(id: int) -> void:
	if net_mode != Net.HOST:
		return
	var used: Array[int] = []
	for c in crew.values():
		used.append(int(c["index"]))
	var index := 1
	while used.has(index):
		index += 1
	crew[id] = {"index": index, "avatar": null}
	var leak_ids: Array[int] = []
	for l in leaks:
		leak_ids.append(int(l["idx"]))
	net_welcome.rpc_id(id, world_seed, sim.get_state(), helm_peer, leak_ids, working)
	var indices := _crew_indices()
	_sync_crew(indices)
	net_crew.rpc(indices)
	sim.say("%s CAME ABOARD" % crew_name(id).to_upper())


func _on_peer_disconnected(id: int) -> void:
	if net_mode != Net.HOST or not crew.has(id):
		return
	sim.say("%s LEFT THE BOAT" % crew_name(id).to_upper())
	working.erase(id)
	if helm_peer == id:
		helm_peer = 0
		sim.rudder = 0.0
	var indices := _crew_indices()
	indices.erase(id)
	_sync_crew(indices)
	if _has_peers():
		net_crew.rpc(indices)
		net_helm.rpc(helm_peer)
		net_work.rpc(working)


func _on_connected_to_server() -> void:
	lbl_net.text = "Connected. Waiting for the host..."


func _on_connection_failed() -> void:
	_leave_session("Could not reach that host.")


func _on_server_disconnected() -> void:
	_leave_session("The host ended the raid.")


func _leave_session(msg: String) -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	net_mode = Net.SOLO
	for id in crew.keys():
		if crew[id]["avatar"] != null:
			(crew[id]["avatar"] as Node).queue_free()
	crew = {1: {"index": 0, "avatar": null}}
	if mode == Mode.HELM:
		_leave_helm()
	for l in leaks:
		(l["node"] as Node).queue_free()
	leaks.clear()
	stations = stations.filter(func(s: Dictionary) -> bool: return s["id"] != "leak")
	helm_peer = 0
	working = {}
	my_work = ""
	_placed = false
	sim = OceanSim.new(world_seed)
	_bind_sim()
	fade.color.a = 0.0
	_set_mode(Mode.TITLE)
	lbl_net.text = msg


@rpc("authority", "call_remote", "reliable")
func net_welcome(seed_v: int, state: Dictionary, helm: int, leak_ids: Array, work: Dictionary) -> void:
	world_seed = seed_v
	sim = OceanSim.new(seed_v)
	sim.set_state(state)
	_bind_sim()
	helm_peer = helm
	working = work
	for idx in leak_ids:
		_spawn_leak_idx(int(idx))
	lbl_net.text = ""
	_set_mode(Mode.WALK)


@rpc("authority", "call_remote", "reliable")
func net_crew(indices: Dictionary) -> void:
	_sync_crew(indices)
	if not _placed and crew.has(my_id()):
		_placed = true
		player.global_position = SPAWNS[_my_index() % SPAWNS.size()]


# ------------------------------------------------------------------ co-op: keeping in sync

@rpc("authority", "call_remote", "unreliable_ordered")
func net_snapshot(state: Dictionary) -> void:
	if net_mode == Net.CLIENT:
		sim.set_state(state)


@rpc("authority", "call_remote", "reliable")
func net_events(list: Array) -> void:
	var evs: Array[Dictionary] = []
	evs.assign(list)
	_handle_events(evs)


@rpc("authority", "call_remote", "reliable")
func net_spawn_leak(idx: int) -> void:
	_spawn_leak_idx(idx)


@rpc("authority", "call_remote", "reliable")
func net_seal_leak(idx: int) -> void:
	_seal_leak(idx)


@rpc("authority", "call_remote", "reliable")
func net_respawn() -> void:
	_local_respawn()


@rpc("authority", "call_remote", "reliable")
func net_banked(total: int, share: int) -> void:
	_apply_banked(total, share)


func _send_pose(delta: float) -> void:
	if net_mode == Net.SOLO or multiplayer.get_peers().is_empty():
		return
	_pose_t -= delta
	if _pose_t > 0.0:
		return
	_pose_t = 0.05
	var act: int = CrewAvatar.Act.IDLE
	var planar := Vector2(player.velocity.x, player.velocity.z).length()
	if mode == Mode.HELM:
		act = CrewAvatar.Act.HELM
	elif holding:
		act = CrewAvatar.Act.WORK
	elif planar > 3.2:
		act = CrewAvatar.Act.RUN
	elif planar > 0.3:
		act = CrewAvatar.Act.WALK
	net_pose.rpc(player.global_position, player.yaw, act)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func net_pose(pos: Vector3, yaw: float, act: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if crew.has(id) and crew[id]["avatar"] != null:
		(crew[id]["avatar"] as CrewAvatar).set_pose(pos, yaw, act)


# ------------------------------------------------------------------ co-op: the helm

func _request_helm(take: bool) -> void:
	if is_host():
		_host_helm(my_id(), take)
	else:
		req_helm.rpc_id(1, take)


## Host only: one player at the helm at a time.
func _host_helm(peer: int, take: bool) -> void:
	if take:
		if helm_peer != 0 or sim.sunk:
			return
		helm_peer = peer
	else:
		if helm_peer != peer:
			return
		helm_peer = 0
		sim.rudder = 0.0
	_apply_helm(helm_peer)
	if _has_peers():
		net_helm.rpc(helm_peer)


func _apply_helm(peer: int) -> void:
	helm_peer = peer
	if peer == my_id() and mode == Mode.WALK:
		_enter_helm()
	elif peer != my_id() and mode == Mode.HELM:
		_leave_helm()


@rpc("any_peer", "call_remote", "reliable")
func req_helm(take: bool) -> void:
	if is_host():
		_host_helm(multiplayer.get_remote_sender_id(), take)


@rpc("authority", "call_remote", "reliable")
func net_helm(peer: int) -> void:
	_apply_helm(peer)


func _helm_cmd(cmd: String, value: float = 0.0) -> void:
	if is_host():
		_host_helm_cmd(my_id(), cmd, value)
	else:
		req_helm_cmd.rpc_id(1, cmd, value)


## Host only: orders count only from whoever holds the helm.
func _host_helm_cmd(peer: int, cmd: String, value: float) -> void:
	if peer != helm_peer or sim.sunk:
		return
	match cmd:
		"throttle":
			sim.throttle(int(value))
		"rudder":
			sim.rudder = clampf(value, -1.0, 1.0)
		"ping":
			sim.ping()
		"silent":
			sim.set_silent(not sim.silent)
		"lights":
			sim.toggle_lights()
		"dock":
			if not sim.docked.is_empty():
				sim.undock()
			elif not sim.dock():
				sim.say("NOTHING TO DOCK WITH HERE")


@rpc("any_peer", "call_remote", "reliable")
func req_helm_cmd(cmd: String, value: float) -> void:
	if is_host():
		_host_helm_cmd(multiplayer.get_remote_sender_id(), cmd, value)


# ------------------------------------------------------------------ co-op: work at the stations

func _notify_work(kind: String) -> void:
	if kind == my_work:
		return
	my_work = kind
	if is_host():
		_host_work(my_id(), kind)
	else:
		req_work.rpc_id(1, kind)


func _host_work(peer: int, kind: String) -> void:
	if kind == "":
		working.erase(peer)
	else:
		working[peer] = kind
	if _has_peers():
		net_work.rpc(working)


@rpc("any_peer", "call_remote", "reliable")
func req_work(kind: String) -> void:
	if is_host():
		_host_work(multiplayer.get_remote_sender_id(), kind)


@rpc("authority", "call_remote", "reliable")
func net_work(state: Dictionary) -> void:
	working = state


## Host only: a player finished a hold at a station.
func _host_complete(kind: String, idx: int) -> void:
	if kind.begins_with("leak"):
		for l in leaks:
			if l["idx"] == idx:
				_seal_leak(idx)
				if _has_peers():
					net_seal_leak.rpc(idx)
				break
	elif kind == "extract":
		var total := sim.extract()
		if total > 0:
			var share := int(total / maxi(1, crew.size()))
			_apply_banked(total, share)
			if _has_peers():
				net_banked.rpc(total, share)
	elif kind == "salvage":
		var v := sim.take_crate()
		if v > 0:
			sim.say("CRATE ABOARD: " + Game.money(v))
			_pending_events.append({"type": "crate"})


@rpc("any_peer", "call_remote", "reliable")
func req_complete(kind: String, idx: int) -> void:
	if is_host():
		_host_complete(kind, idx)


## Everyone: the haul is split equally between the crew.
func _apply_banked(total: int, share: int) -> void:
	Game.banked += share
	Game.total_stolen += share
	Game.robberies += 1
	Game.save_game()
	Sfx.play("cash", 0.0)
	if crew.size() > 1:
		_alert("BANKED %s   YOUR SHARE %s" % [Game.money(total), Game.money(share)])
	else:
		_alert("BANKED " + Game.money(total))
	lbl_alert.add_theme_color_override("font_color", Color(0.5, 1.0, 0.7))


# ------------------------------------------------------------------ stills

func _setup_shot() -> void:
	title_box.visible = false
	pause_box.visible = false
	mode = Mode.WALK
	Game.set_state(Game.State.PLAYING)
	# Give the sonar something to show.
	sim.pos = Vector2(-150, -620)
	sim.heading = deg_to_rad(-28.0)
	sim.step_i = 3
	sim.speed = 9.0
	sim.rival["pos"] = Vector2(260, -180)
	sim.rival["heading"] = deg_to_rad(210.0)
	sim.rival["speed"] = 8.0
	for i in 40:
		if i == 0 or i == 22:
			sim.ping_cd = 0.0
			sim.ping()
		sim.step(0.1)
	sim.cargo = [300, 420, 380]
	match shot:
		"helm":
			_enter_helm()
			player.cam.fov = 78.0
		"bay":
			player.global_position = Vector3(0.35, 0.05, 5.45)
			player.yaw = deg_to_rad(184.0)
			player.pitch = deg_to_rad(-7.0)
			player.cam.fov = 80.0
			sim.cargo = [300, 420, 380, 500, 610]
			ui.visible = false
		"leviathan":
			# At the helm in open water, with something vast crossing ahead.
			_quiet_scene()
			sim.pos = Vector2(0, -1250)
			sim.heading = PI
			var ahead := OceanSim.fwd(sim.heading)
			var right := OceanSim.fwd(sim.heading + PI * 0.5)
			ocean.show_leviathan(sim.pos + ahead * 30.0 + right * 5.0, 1.0, sim.heading + deg_to_rad(122.0), -5.0)
			# A faint glow in the water beyond it, so its bulk reads as a shape.
			var back := OmniLight3D.new()
			back.light_color = Color(0.2, 0.75, 0.85)
			back.light_energy = 2.2
			back.omni_range = 70.0
			back.omni_attenuation = 0.8
			back.light_volumetric_fog_energy = 4.0
			back.position = OceanView.to3(sim.pos + ahead * 78.0 - right * 22.0, 9.0)
			ocean.root.add_child(back)
			_enter_helm()
			player.cam.fov = 78.0
			ui.visible = false
		"buoy_ext":
			# Outside the hull, between the boat and the buoy.
			_quiet_scene()
			var b3 := OceanView.to3(sim.buoy + OceanView.BUOY_OFFSET, 0.0)
			var c := Camera3D.new()
			var from := b3 + Vector3(-9.5, -1.5, 17.0)
			c.transform = Transform3D(Basis.looking_at((b3 + Vector3(1.0, 3.6, 0)) - from, Vector3.UP), from)
			c.fov = 56.0
			c.far = 500.0
			ocean.root.add_child(c)
			c.current = true
			ui.visible = false
		"flood":
			player.global_position = Vector3(-0.5, 0.05, -0.9)
			player.yaw = deg_to_rad(-70.0)
			player.pitch = deg_to_rad(-4.0)
			sim.flood = 0.3
			_spawn_leak_idx(0)
		"crew":
			# Staged: three crewmates placed by hand to show how they look aboard.
			player.global_position = Vector3(1.15, 0.05, -0.45)
			player.yaw = deg_to_rad(16.0)
			player.pitch = deg_to_rad(-5.0)
			var poses := [
				[Vector3(0.0, 0.05, -4.85), 0.0, CrewAvatar.Act.HELM],
				[Vector3(-1.25, 0.05, -3.2), PI * 0.5, CrewAvatar.Act.WORK],
				[Vector3(0.55, 0.05, -2.5), PI * 0.9, CrewAvatar.Act.WALK],
			]
			for i in poses.size():
				var av := CrewAvatar.create(i + 1, "Crew %d" % (i + 2))
				av.set_pose(poses[i][0], poses[i][1], poses[i][2])
				interior.add_child(av)
		"buoy":
			# At the helm at the start of a raid: the buoy tower dead ahead.
			sim.pos = sim.buoy
			sim.heading = 0.0
			sim.speed = 0.0
			sim.step_i = 1
			sim.cargo.clear()
			_enter_helm()
			player.cam.fov = 78.0
		"rock":
			# At the helm, creeping up on a rock pinnacle in the headlights.
			var rk: Dictionary = sim.rocks[4]
			var rr: float = rk["r"]
			sim.heading = deg_to_rad(40.0)
			sim.pos = (rk["pos"] as Vector2) - OceanSim.fwd(sim.heading) * (rr + 30.0) + OceanSim.fwd(sim.heading + PI * 0.5) * (rr * 0.5)
			sim.speed = 3.0
			sim.step_i = 2
			_enter_helm()
			player.cam.fov = 78.0
		"bow":
			# Standing behind the helm seat, looking out through the glass.
			player.global_position = Vector3(0.0, 0.05, -3.4)
			player.yaw = 0.0
			player.pitch = deg_to_rad(2.0)
		"silent":
			player.global_position = Vector3(1.0, 0.05, -0.6)
			player.yaw = deg_to_rad(14.0)
			player.pitch = deg_to_rad(-3.0)
			sim.set_silent(true)
			red_amount = 1.0
		_:
			player.global_position = Vector3(-1.05, 0.05, -0.55)
			player.yaw = deg_to_rad(-12.0)
			player.pitch = deg_to_rad(-4.0)
	player.frozen = true
	if shot != "helm" and shot != "buoy" and shot != "rock" and shot != "leviathan":
		player.rotation.y = player.yaw
		player.cam.rotation = Vector3(player.pitch, 0, 0)
	sim.events.clear()


## For stills: the boat stopped at the buoy with the rival far away.
func _quiet_scene() -> void:
	sim.pos = sim.buoy
	sim.heading = 0.0
	sim.speed = 0.0
	sim.step_i = 1
	sim.cargo.clear()
	sim.torpedoes.clear()
	sim.rival["pos"] = Vector2(1400, 1400)
	sim.rival["state"] = OceanSim.Rival.PATROL
	sim.rival["known_t"] = 999.0
	sim.rival["ping_t"] = 999.0
	sim.log_lines.clear()
	alert_t = 0.0


func _process(_delta: float) -> void:
	if shot == "":
		return
	_frame += 1
	if _frame >= shot_frames:
		var img := get_viewport().get_texture().get_image()
		var out := shot_out if shot_out != "" else "user://sub_%s.png" % shot
		img.save_png(out)
		print("saved ", out)
		get_tree().quit()

extends Node3D
## Submarine salvage slice. You crew a small sub alone: take the helm and
## navigate by sonar, dock at wrecks, winch crates up in the dive bay, weld
## breaches when a rival's torpedo finds you, and get the haul back to the buoy.
##
## Run:        godot --path . res://game/sub.tscn
## Stills:     ... -- --shot=control|helm|bay|flood|silent --out=/abs/file.png --frames=30
## Logic test: godot --headless --path . res://game/sub.tscn -- --selftest

enum Mode { TITLE, WALK, HELM, PAUSED, SUNK }

const SALVAGE_TIME := 6.0
const EXTRACT_TIME := 3.0
const WELD_TIME := 3.5
const REACH := 1.9

var mode: int = Mode.TITLE
var interior: SubInterior
var player: PlayerFP
var sim: OceanSim
var sonar: SonarScreen
var sonar_vp: SubViewport
var env: Environment

# Interaction.
var stations: Array[Dictionary] = []
var target: Dictionary = {}
var hold_t := 0.0
var holding := false
## Set when a press has just been used (e.g. to leave the helm) so the same
## press cannot trigger the next thing; cleared when the key is released.
var interact_lock := false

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
	if selftest:
		var ok := SubSelfTest.run()
		get_tree().quit(0 if ok else 1)
		return
	_setup_input()
	sim = OceanSim.new(7)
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


func _setup_input() -> void:
	for pair in [["silent", KEY_R], ["ping", KEY_SPACE], ["quit_game", KEY_Q]]:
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
	env.volumetric_fog_length = 20.0
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_gi_inject = 0.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _build_sonar() -> void:
	sonar_vp = SubViewport.new()
	sonar_vp.size = Vector2i(1280, 800)
	sonar_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sonar_vp.disable_3d = true
	add_child(sonar_vp)
	sonar = SonarScreen.new()
	sonar.sim = sim
	sonar_vp.add_child(sonar)
	sonar.position = Vector2.ZERO
	sonar.size = Vector2(sonar_vp.size)
	interior.monitor_mat.albedo_texture = sonar_vp.get_texture()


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

	title_box = _overlay(root, "BLACK TRENCH", "working title  ·  solo salvage prototype",
		"You are alone on a small salvage sub in a dark trench.\n\n"
		+ "WASD move   ·   mouse look   ·   SHIFT hurry   ·   E use / hold\n"
		+ "At the helm:  W/S engine   A/D rudder   SPACE ping   R silent running   F dock\n\n"
		+ "Pinging shows you the trench, and shows everyone where you are.\n"
		+ "Another boat is out there. It is not friendly.\n\n"
		+ "Click to begin")
	pause_box = _overlay(root, "PAUSED", "", "ESC  resume\nQ  quit to desktop")
	pause_box.visible = false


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


func _unhandled_input(event: InputEvent) -> void:
	if shot != "":
		return
	if mode == Mode.TITLE:
		if event is InputEventMouseButton and event.pressed:
			_set_mode(Mode.WALK)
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
	player.cam.position.y = 1.36
	player.cam.rotation = Vector3(deg_to_rad(5.0), 0.0, 0.0)
	var tw := create_tween()
	tw.tween_property(player.cam, "fov", 50.0, 0.35)
	dot.visible = false
	Sfx.play("click", -8.0)


func _leave_helm() -> void:
	mode = Mode.WALK
	interact_lock = true
	sim.rudder = 0.0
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
	if sim == null or mode == Mode.TITLE or mode == Mode.PAUSED:
		return
	_t += delta
	if mode == Mode.HELM:
		_helm_input(delta)
	sim.step(delta)
	_handle_events()
	_update_flooding(delta)
	if mode == Mode.WALK:
		_update_interaction(delta)
	elif mode == Mode.SUNK:
		_update_sunk(delta)
	_update_presentation(delta)


func _helm_input(delta: float) -> void:
	if Input.is_action_just_pressed("move_forward"):
		sim.throttle(1)
		Sfx.play("click", -12.0)
	if Input.is_action_just_pressed("move_back"):
		sim.throttle(-1)
		Sfx.play("click", -12.0)
	var steer := Input.get_axis("move_left", "move_right")
	sim.rudder = move_toward(sim.rudder, steer, 2.5 * delta)
	if Input.is_action_just_pressed("ping"):
		if not sim.ping():
			Sfx.play("deny", -14.0)
	if Input.is_action_just_pressed("silent"):
		sim.set_silent(not sim.silent)
	if Input.is_action_just_pressed("vehicle"):
		if not sim.docked.is_empty():
			sim.undock()
		elif not sim.dock():
			Sfx.play("deny", -14.0)
			sim.say("NOTHING TO DOCK WITH HERE")
	if Input.is_action_just_pressed("interact"):
		_leave_helm()
	var cand := sim.dock_candidate()
	sonar.hint = ("F  DOCK WITH " + str(cand["name"])) if not cand.is_empty() else ("F  UNDOCK" if not sim.docked.is_empty() else "")


func _handle_events() -> void:
	for e in sim.events:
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
				if e["cause"] == "torpedo" or float(e["amount"]) > 12.0:
					_spawn_leak()
			"painted":
				_alert("THEY HAVE US ON SONAR")
			"found":
				Sfx.play("radio", -6.0)
			"dock":
				Sfx.play("door", -4.0)
			"undock":
				Sfx.play("door", -8.0, 0.8)
			"sunk":
				_on_sunk()
			"silent":
				Sfx.play("click", -6.0, 0.7)
	sim.events.clear()


func _alert(text: String) -> void:
	lbl_alert.text = text
	alert_t = 3.2


func _spawn_leak() -> void:
	var free: Array[int] = []
	for i in interior.leak_points.size():
		var used := false
		for l in leaks:
			if l["idx"] == i:
				used = true
		if not used:
			free.append(i)
	if free.is_empty():
		return
	var idx: int = free[randi() % free.size()]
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
	if sunk_t > 4.5:
		for l in leaks:
			(l["node"] as Node).queue_free()
		leaks.clear()
		stations = stations.filter(func(s: Dictionary) -> bool: return s["id"] != "leak")
		sim.respawn()
		sim.say("TOWED BACK TO THE BUOY. CARGO LOST.")
		player.global_position = Vector3(0.0, 0.05, -2.9)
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
			_enter_helm()
		return
	if Input.is_action_pressed("interact"):
		holding = true
		hold_t += delta
		sim.salvaging = s["id"] == "salvage" and sim.at_wreck()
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
	sim.salvaging = false
	bar_hold.visible = false


func _complete(s: Dictionary) -> void:
	match s["id"]:
		"salvage":
			if sim.at_buoy():
				var total := sim.extract()
				if total > 0:
					Game.banked += total
					Game.total_stolen += total
					Game.robberies += 1
					Game.save_game()
					Sfx.play("cash", 0.0)
					_alert("BANKED " + Game.money(total))
					lbl_alert.add_theme_color_override("font_color", Color(0.5, 1.0, 0.7))
			else:
				var v := sim.take_crate()
				if v > 0:
					Sfx.play("stash", -2.0)
					sim.say("CRATE ABOARD: " + Game.money(v))
		"leak":
			_seal_leak(s["leak_idx"])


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
	player.wade = clampf(interior.water_height() / 0.9, 0.0, 1.0)
	interior.throttle_lever.rotation.x = lerpf(interior.throttle_lever.rotation.x, deg_to_rad(-34.0 + sim.step_i * 17.0), delta * 8.0)
	interior.winch_cable.visible = true
	interior.winch_cable.position.y = (SubInterior.CEIL - 0.48 - 0.95) + (sin(_t * 9.0) * 0.015 if sim.salvaging else 0.0)

	# Welding sparks.
	for l in leaks:
		var sp: OmniLight3D = l["spark"]
		var welding: bool = holding and not target.is_empty() and target["id"] == "leak" and target["leak_idx"] == l["idx"]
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
	var obj := _objective()
	sonar.objective = obj
	lbl_objective.text = "" if mode == Mode.HELM else obj
	if mode == Mode.HELM:
		lbl_status.text = ""
		lbl_prompt.text = ""
		bar_hold.visible = false
	else:
		lbl_status.text = "HULL %d%%    FLOOD %d%%\nCARGO %d/%d  (%s)\nBANKED %s" % [int(sim.hull), int(sim.flood * 100.0), sim.cargo.size(), OceanSim.CARGO_MAX, Game.money(sim.cargo_value()), Game.money(Game.banked)]
	if alert_t > 0.0:
		alert_t -= delta
		lbl_alert.modulate.a = clampf(alert_t / 0.6, 0.0, 1.0)
		if alert_t <= 0.0:
			lbl_alert.add_theme_color_override("font_color", Color(1.0, 0.3, 0.22))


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
			player.cam.fov = 50.0
		"bay":
			player.global_position = Vector3(-0.2, 0.05, 5.6)
			player.yaw = deg_to_rad(182.0)
			player.pitch = deg_to_rad(-6.0)
			sim.cargo = [300, 420, 380, 500, 610]
		"flood":
			player.global_position = Vector3(-0.5, 0.05, -0.9)
			player.yaw = deg_to_rad(-70.0)
			player.pitch = deg_to_rad(-4.0)
			sim.flood = 0.3
			_spawn_leak_at(0)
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
	if shot != "helm":
		player.rotation.y = player.yaw
		player.cam.rotation = Vector3(player.pitch, 0, 0)
	sim.events.clear()


func _spawn_leak_at(idx: int) -> void:
	# Deterministic version of _spawn_leak for stills.
	var saved := interior.leak_points
	interior.leak_points = [saved[idx]]
	_spawn_leak()
	interior.leak_points = saved
	leaks[leaks.size() - 1]["idx"] = idx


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

class_name SubPlaytest
extends RefCounted
## Drives the real game with simulated key presses to check the whole loop:
## walking, taking the helm, steering, pinging, docking, winching crates,
## welding a breach, banking the cargo, and sinking/respawning.
## Run: godot --headless --path . res://game/sub.tscn -- --playtest

var g: Node
var ok := true


func _check(name: String, cond: bool, detail: String = "") -> void:
	print("  [%s] %s %s" % ["PASS" if cond else "FAIL", name, detail])
	ok = ok and cond


func _frames(n: int) -> void:
	for i in n:
		await g.get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(ceil(t * 60.0)))


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(2)


## Stands the player `back` metres from a point, looking straight at it.
func _face(point: Vector3, from: Vector3) -> void:
	g.player.global_position = Vector3(from.x, 0.05, from.z)
	var eye: Vector3 = Vector3(from.x, 0.05 + PlayerFP.EYE, from.z)
	var to: Vector3 = point - eye
	g.player.yaw = atan2(-to.x, -to.z)
	g.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	g.player.velocity = Vector3.ZERO


func run(game: Node) -> void:
	g = game
	print("== submarine playtest ==")
	var banked_before: int = Game.banked
	g._set_mode(g.Mode.WALK)
	await _frames(10)

	# Walking.
	g.player.global_position = Vector3(0.6, 0.05, -0.8)
	g.player.yaw = 0.0
	var z0: float = g.player.global_position.z
	Input.action_press("move_forward")
	await _secs(1.0)
	Input.action_release("move_forward")
	await _frames(5)
	_check("player walks forward", g.player.global_position.z < z0 - 1.5, "(moved %.2fm)" % (z0 - g.player.global_position.z))
	_check("player stands on the deck", absf(g.player.global_position.y) < 0.2 and g.player.is_on_floor())
	# Walls stop the player.
	g.player.global_position = Vector3(1.4, 0.05, -1.0)
	g.player.yaw = -PI * 0.5
	Input.action_press("move_forward")
	await _secs(1.5)
	Input.action_release("move_forward")
	_check("hull stops the player", g.player.global_position.x < SubInterior.ROOM_W, "(x=%.2f)" % g.player.global_position.x)

	# Taking the helm.
	_face(Vector3(0.0, 1.0, -4.75), Vector3(0.0, 0.0, -3.5))
	await _frames(4)
	_check("helm is targeted", not g.target.is_empty() and g.target["id"] == "helm", "(%s)" % g.lbl_prompt.text)
	await _tap("interact")
	_check("took the helm", g.mode == g.Mode.HELM)
	await _tap("move_forward")
	await _tap("move_forward")
	_check("engine telegraph responds", g.sim.step_i == 3)
	await _secs(3.0)
	_check("boat gathers way", g.sim.speed > 4.0, "(%.1f m/s)" % g.sim.speed)
	var h0: float = g.sim.heading
	Input.action_press("move_right")
	await _secs(2.0)
	Input.action_release("move_right")
	_check("rudder turns the boat", wrapf(g.sim.heading - h0, -PI, PI) > 0.2, "(%.0f deg)" % rad_to_deg(wrapf(g.sim.heading - h0, -PI, PI)))
	await _tap("ping")
	_check("ping goes out", g.sim.pings.size() > 0 or g.sim.contacts.size() > 0)
	await _tap("silent")
	_check("silent running engages", g.sim.silent)
	await _secs(1.2)
	_check("lighting goes red", g.red_amount > 0.8)
	await _tap("silent")

	# Docking at a wreck.
	var wreck: Dictionary = g.sim.wrecks[0]
	g.sim.pos = (wreck["pos"] as Vector2) + Vector2(25, 10)
	g.sim.speed = 0.0
	g.sim.step_i = 1
	g.sim.rival["pos"] = Vector2(1300, 1300)
	await _frames(4)
	_check("dock hint shown", g.sonar.hint.contains("DOCK WITH"), "(%s)" % g.sonar.hint)
	await _tap("vehicle")
	_check("docked at the wreck", g.sim.at_wreck())
	await _tap("interact")
	_check("left the helm", g.mode == g.Mode.WALK and not g.player.frozen)

	# Winching crates in the dive bay.
	var st_pos: Vector3 = Vector3(SubInterior.ROOM_W - 0.45, 1.15, 7.3)
	_face(st_pos, Vector3(0.75, 0.0, 7.3))
	await _frames(4)
	_check("salvage console is targeted", not g.target.is_empty() and g.target["id"] == "salvage", "(%s)" % g.lbl_prompt.text)
	Input.action_press("interact")
	await _secs(g.SALVAGE_TIME + 0.4)
	_check("first crate aboard", g.sim.cargo.size() == 1, "(%s)" % Game.money(g.sim.cargo_value()))
	_check("winching is noisy", g.sim.noise() > 0.4)
	await _secs(g.SALVAGE_TIME + 0.2)
	Input.action_release("interact")
	await _frames(4)
	_check("second crate aboard", g.sim.cargo.size() == 2)
	_check("crates show on the rack", g.interior.cargo_nodes[1].visible and not g.interior.cargo_nodes[2].visible)

	# Damage control.
	g.sim.damage(30.0, "torpedo")
	await _frames(4)
	_check("torpedo hit opens a breach", g.leaks.size() == 1 and g.sim.hull == 70.0)
	await _secs(2.0)
	_check("boat takes on water", g.sim.flood > 0.01, "(%.1f%%)" % (g.sim.flood * 100.0))
	var leak: Dictionary = g.interior.leak_points[g.leaks[0]["idx"]]
	var lp: Vector3 = leak["pos"]
	var ln: Vector3 = leak["normal"]
	_face(lp + ln * 0.2, lp + ln * 1.0)
	await _frames(4)
	_check("breach is targeted", not g.target.is_empty() and g.target["id"] == "leak", "(%s)" % g.lbl_prompt.text)
	Input.action_press("interact")
	await _secs(g.WELD_TIME + 0.4)
	Input.action_release("interact")
	await _frames(4)
	_check("breach welded shut", g.leaks.is_empty())
	var f0: float = g.sim.flood
	await _secs(2.0)
	_check("pumps clear the water", g.sim.flood < f0)

	# Extraction.
	g.sim.undock()
	g.sim.pos = g.sim.buoy + Vector2(10, 5)
	g.sim.speed = 0.0
	await _frames(2)
	_check("can dock at the buoy", g.sim.dock() and g.sim.at_buoy())
	var carried: int = g.sim.cargo_value()
	_face(st_pos, Vector3(0.75, 0.0, 7.3))
	await _frames(4)
	Input.action_press("interact")
	await _secs(g.EXTRACT_TIME + 0.4)
	Input.action_release("interact")
	await _frames(4)
	_check("cargo banked at the buoy", g.sim.cargo.is_empty() and Game.banked == banked_before + carried, "(%s)" % Game.money(carried))

	# Losing the boat.
	g.sim.undock()
	g.sim.cargo.clear()
	g.sim.cargo.append(500)
	g.sim.damage(999.0, "torpedo")
	await _frames(4)
	_check("boat is lost at zero hull", g.mode == g.Mode.SUNK)
	await _secs(5.5)
	_check("respawn at the buoy without cargo", g.mode == g.Mode.WALK and g.sim.hull == 100.0 and g.sim.cargo.is_empty() and g.leaks.is_empty() and not g.player.frozen)

	# Leave the save file as we found it.
	Game.banked = banked_before
	Game.save_game()
	print("== %s ==" % ("ALL PASSED" if ok else "FAILURES"))
	g.get_tree().quit(0 if ok else 1)

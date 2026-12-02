class_name SubNetTest
extends RefCounted
## Co-op test: three copies of the game on one computer play a raid together.
## Each copy runs one role and checks what it can see of the others.
##
##   godot --headless --path . res://game/sub.tscn -- --host --nettest=host --profile=nt_host
##   godot --headless --path . res://game/sub.tscn -- --join=127.0.0.1 --nettest=client --profile=nt_client
##   godot --headless --path . res://game/sub.tscn -- --join=127.0.0.1 --nettest=idle --profile=nt_idle
##
## The host waits for the others, so the three can be started in any order.

var g: Node
var role := ""
var ok := true


func _check(name: String, cond: bool, detail: String = "") -> void:
	print("  [%s] %s: %s %s" % ["PASS" if cond else "FAIL", role, name, detail])
	ok = ok and cond


func _frames(n: int) -> void:
	for i in n:
		await g.get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(ceil(t * 60.0)))


## Waits until `cond` is true. Returns false if it takes longer than `timeout`.
func _until(cond: Callable, timeout: float) -> bool:
	var frames := int(timeout * 60.0)
	for i in frames:
		if cond.call():
			return true
		await g.get_tree().physics_frame
	return bool(cond.call())


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(3)
	Input.action_release(action)
	await _frames(3)


func _face(point: Vector3, from: Vector3) -> void:
	g.player.global_position = Vector3(from.x, 0.05, from.z)
	var eye: Vector3 = Vector3(from.x, 0.05 + PlayerFP.EYE, from.z)
	var to: Vector3 = point - eye
	g.player.yaw = atan2(-to.x, -to.z)
	g.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	g.player.velocity = Vector3.ZERO


func _log_has(text: String) -> bool:
	for line in g.sim.log_lines:
		if str(line).contains(text):
			return true
	return false


func _finish() -> void:
	print("== %s: %s ==" % [role, "ALL PASSED" if ok else "FAILURES"])
	g.get_tree().quit(0 if ok else 1)


func run(game: Node, which: String) -> void:
	g = game
	role = which
	print("== co-op test, role %s ==" % role)
	match role:
		"host":
			await _host()
		"client":
			await _client()
		_:
			await _idle()


# ------------------------------------------------------------------ host

func _host() -> void:
	var banked_before: int = Game.banked
	_check("is hosting", g.net_mode == g.Net.HOST and g.mode == g.Mode.WALK)
	_check("both crewmates joined", await _until(func() -> bool: return g.crew.size() == 3, 40.0), "(crew %d)" % g.crew.size())
	var avatars := 0
	for id in g.crew.keys():
		if g.crew[id]["avatar"] != null:
			avatars += 1
	_check("two crewmates are visible aboard", avatars == 2)

	# The client walks, takes the helm and drives.
	_check("a crewmate takes the helm", await _until(func() -> bool: return g.helm_peer > 1, 30.0), "(peer %d)" % g.helm_peer)
	var helmsman: int = g.helm_peer
	var av: CrewAvatar = g.crew[helmsman]["avatar"]
	await _secs(0.5)
	_check("the helmsman is shown seated at the helm", av.act == CrewAvatar.Act.HELM and av.target_pos.z < -4.0, "(z=%.2f)" % av.target_pos.z)
	g._request_helm(true)
	await _frames(3)
	_check("the helm cannot be taken while occupied", g.helm_peer == helmsman and g.mode == g.Mode.WALK)
	_check("the helm station says who has it", bool(g._station_state({"id": "helm"})["blocked"]), "(%s)" % g._station_state({"id": "helm"})["prompt"])
	_check("their engine orders reach the host's boat", await _until(func() -> bool: return g.sim.step_i == 3, 15.0))
	_check("the boat gathers way", await _until(func() -> bool: return g.sim.speed > 4.0, 10.0), "(%.1f m/s)" % g.sim.speed)
	_check("their rudder turns the boat", await _until(func() -> bool: return absf(g.sim.rudder) > 0.5, 10.0))
	_check("their ping goes out", await _until(func() -> bool: return g.sim.ping_cd > 0.0, 15.0))
	_check("they hand the helm back", await _until(func() -> bool: return g.helm_peer == 0, 20.0))

	# The host docks at a wreck and winches a crate.
	var wreck: Dictionary = g.sim.wrecks[0]
	g.sim.pos = (wreck["pos"] as Vector2) + Vector2(25, 10)
	g.sim.speed = 0.0
	g.sim.step_i = 1
	g.sim.rudder = 0.0
	g.sim.rival["pos"] = Vector2(1350, 1350)
	g.sim.rival["state"] = OceanSim.Rival.PATROL
	_check("host docks at the wreck", g.sim.dock() and g.sim.at_wreck())
	var st_pos: Vector3 = Vector3(SubInterior.ROOM_W - 0.45, 1.15, 7.3)
	_face(st_pos, Vector3(0.75, 0.0, 7.3))
	await _frames(4)
	Input.action_press("interact")
	var got := await _until(func() -> bool: return g.sim.cargo.size() == 1, g.SALVAGE_TIME + 2.0)
	Input.action_release("interact")
	_check("host winches a crate aboard", got)
	g.player.global_position = Vector3(0.0, 0.05, 3.0)

	# A torpedo hit; the client has to weld it.
	await _secs(1.0)
	g.sim.damage(30.0, "torpedo")
	_check("the hit opens a breach", await _until(func() -> bool: return g.leaks.size() == 1, 3.0))
	_check("a crewmate welds the breach", await _until(func() -> bool: return g.leaks.is_empty(), 40.0))

	# Back to the buoy; the client sends the cargo up.
	g.sim.undock()
	g.sim.pos = g.sim.buoy + Vector2(10, 5)
	g.sim.speed = 0.0
	_check("host docks at the buoy", g.sim.dock() and g.sim.at_buoy())
	var total: int = g.sim.cargo_value()
	var share := int(total / 3)
	_check("a crewmate sends the cargo up", await _until(func() -> bool: return g.sim.cargo.is_empty(), 40.0))
	await _frames(5)
	_check("host receives an equal share", Game.banked == banked_before + share, "(%s of %s)" % [Game.money(Game.banked - banked_before), Game.money(total)])

	# Losing the boat together.
	g.sim.undock()
	await _secs(0.5)
	g.sim.damage(999.0, "torpedo")
	_check("the boat is lost", await _until(func() -> bool: return g.mode == g.Mode.SUNK, 3.0))
	_check("the crew is back at the buoy", await _until(func() -> bool: return g.mode == g.Mode.WALK and g.sim.hull == 100.0, 12.0))

	g.sim.say("NETTEST DONE")
	await _secs(3.0)
	Game.banked = banked_before
	Game.save_game()
	_finish()


# ------------------------------------------------------------------ working client

func _client() -> void:
	var banked_before: int = Game.banked
	_check("joined the host's raid", await _until(func() -> bool: return g.mode == g.Mode.WALK and g.net_mode == g.Net.CLIENT, 30.0))
	_check("sees the full crew", await _until(func() -> bool: return g.crew.size() == 3, 40.0), "(crew %d)" % g.crew.size())
	_check("same ocean as the host", g.sim.rocks.size() == 30 and g.sim.wrecks.size() == 3)
	_check("the captain is visible aboard", g.crew.has(1) and g.crew[1]["avatar"] != null)
	_check("has a crew number", g._my_index() >= 1, "(crew %d)" % (g._my_index() + 1))

	# Walk, then take the helm.
	g.player.global_position = Vector3(0.6, 0.05, -0.8)
	g.player.yaw = 0.0
	var z0: float = g.player.global_position.z
	Input.action_press("move_forward")
	await _secs(1.0)
	Input.action_release("move_forward")
	_check("walks under their own control", g.player.global_position.z < z0 - 1.5)
	_face(Vector3(0.0, 1.0, -4.75), Vector3(0.0, 0.0, -3.5))
	await _frames(4)
	await _tap("interact")
	_check("is given the helm by the host", await _until(func() -> bool: return g.mode == g.Mode.HELM and g.helm_peer == g.my_id(), 5.0))
	await _secs(1.5)
	await _tap("move_forward")
	await _tap("move_forward")
	_check("sees the engine order take effect", await _until(func() -> bool: return g.sim.step_i == 3, 5.0))
	_check("sees the boat gather way", await _until(func() -> bool: return g.sim.speed > 4.0, 10.0), "(%.1f m/s)" % g.sim.speed)
	Input.action_press("move_right")
	await _secs(1.5)
	Input.action_release("move_right")
	await _tap("ping")
	_check("sees their ping on the scope", await _until(func() -> bool: return g.sim.pings.size() > 0 or g.sim.contacts.size() > 0, 5.0))
	await _secs(1.0)
	await _tap("interact")
	_check("leaves the helm", await _until(func() -> bool: return g.mode == g.Mode.WALK and g.helm_peer == 0, 5.0))

	# The host docks and winches; we watch, then weld the breach.
	_check("sees the host's crate in the hold", await _until(func() -> bool: return g.sim.cargo.size() == 1, 60.0))
	await _frames(5)
	_check("the crate shows on the rack", g.interior.cargo_nodes[0].visible)
	_check("the breach appears", await _until(func() -> bool: return g.leaks.size() == 1, 30.0))
	var leak: Dictionary = g.interior.leak_points[g.leaks[0]["idx"]]
	var lp: Vector3 = leak["pos"]
	var ln: Vector3 = leak["normal"]
	_face(lp + ln * 0.2, lp + ln * 1.0)
	await _frames(4)
	Input.action_press("interact")
	var sealed := await _until(func() -> bool: return g.leaks.is_empty(), g.WELD_TIME + 3.0)
	Input.action_release("interact")
	_check("welds the breach", sealed)

	# Send the cargo up at the buoy.
	_check("sees the boat dock at the buoy", await _until(func() -> bool: return g.sim.at_buoy(), 40.0))
	var total: int = g.sim.cargo_value()
	var st_pos: Vector3 = Vector3(SubInterior.ROOM_W - 0.45, 1.15, 7.3)
	_face(st_pos, Vector3(0.75, 0.0, 7.3))
	await _frames(4)
	Input.action_press("interact")
	var sent := await _until(func() -> bool: return g.sim.cargo.is_empty(), g.EXTRACT_TIME + 3.0)
	Input.action_release("interact")
	_check("sends the cargo up", sent)
	await _frames(10)
	_check("receives an equal share", Game.banked == banked_before + int(total / 3), "(%s of %s)" % [Game.money(Game.banked - banked_before), Game.money(total)])

	_check("goes down with the boat", await _until(func() -> bool: return g.mode == g.Mode.SUNK, 30.0))
	_check("is back at the buoy with the crew", await _until(func() -> bool: return g.mode == g.Mode.WALK, 12.0))
	await _until(func() -> bool: return _log_has("NETTEST DONE"), 20.0)
	Game.banked = banked_before
	Game.save_game()
	_finish()


# ------------------------------------------------------------------ third player, watching

func _idle() -> void:
	var banked_before: int = Game.banked
	_check("joined the host's raid", await _until(func() -> bool: return g.mode == g.Mode.WALK and g.net_mode == g.Net.CLIENT, 30.0))
	_check("sees the full crew", await _until(func() -> bool: return g.crew.size() == 3, 40.0), "(crew %d)" % g.crew.size())
	var avatars := 0
	for id in g.crew.keys():
		if g.crew[id]["avatar"] != null:
			avatars += 1
	_check("sees two crewmates aboard", avatars == 2)
	_check("sees someone else take the helm", await _until(func() -> bool: return g.helm_peer != 0 and g.helm_peer != g.my_id(), 30.0))
	_check("sees the same crate in the hold", await _until(func() -> bool: return g.sim.cargo.size() == 1, 90.0))
	_check("sees the breach", await _until(func() -> bool: return g.leaks.size() == 1, 30.0))
	_check("sees the breach sealed", await _until(func() -> bool: return g.leaks.is_empty(), 40.0))
	var before_share: int = Game.banked
	_check("receives a share without touching anything", await _until(func() -> bool: return Game.banked > before_share, 60.0), "(%s)" % Game.money(Game.banked - before_share))
	_check("goes down with the boat", await _until(func() -> bool: return g.mode == g.Mode.SUNK, 30.0))
	_check("is back at the buoy with the crew", await _until(func() -> bool: return g.mode == g.Mode.WALK, 12.0))
	await _until(func() -> bool: return _log_has("NETTEST DONE"), 20.0)
	Game.banked = banked_before
	Game.save_game()
	_finish()

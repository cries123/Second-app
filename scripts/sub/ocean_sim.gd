class_name OceanSim
extends RefCounted
## The world outside the hull: a top-down trench with rocks, wrecks, an
## extraction buoy, one rival submarine and its torpedoes. Pure logic with no
## nodes, so it can be stepped in tests.
##
## Coordinates: x = east, y = north, metres. Headings are radians clockwise
## from north, so forward = (sin h, cos h).

const HALF := 1500.0
const PING_RANGE := 1200.0
const PING_SPEED := 520.0
const PING_COOLDOWN := 2.5
const SPEEDS := [-4.0, 0.0, 5.0, 10.0, 16.0]
const STEP_NAMES := ["BACK", "STOP", "1/3", "2/3", "FULL"]
const NOISE := [0.25, 0.04, 0.2, 0.5, 1.0]
const DETECT_BASE := 900.0
const CARGO_MAX := 8
const DOCK_RANGE := 85.0
## A rival ping only gets a usable echo off us inside this range.
const RIVAL_PING_RANGE := 450.0
const HULL_RADIUS := 12.0
## A lit boat can be seen by eye at close range, however quiet it is.
const LIGHT_SEEN_RANGE := 140.0

enum Rival { PATROL, INVESTIGATE, HUNT }

var rng := RandomNumberGenerator.new()
var time := 0.0

# Player submarine.
var pos := Vector2(0, -1100)
var heading := 0.0
var speed := 0.0
var step_i := 1
var rudder := 0.0
var silent := false
var lights := true
var hull := 100.0
var flood := 0.0
var salvaging := false
var docked: Dictionary = {}
var cargo: Array[int] = []
var ping_cd := 0.0
var sunk := false

# World.
var rocks: Array[Dictionary] = []
var wrecks: Array[Dictionary] = []
var buoy := Vector2(0, -1100)

# Rival.
var rival := {}
var waypoints: Array[Vector2] = []
var torpedoes: Array[Dictionary] = []

# Sonar picture.
var pings: Array[Dictionary] = []
var contacts: Array[Dictionary] = []
var bearings: Array[Dictionary] = []
var _bearing_t := 0.0

# Things that happened this step, for the game layer to react to.
var events: Array[Dictionary] = []
var log_lines: Array[String] = []


func _init(seed_v: int = 7) -> void:
	rng.seed = seed_v
	_generate()


func _generate() -> void:
	wrecks = [
		{"id": "rig", "name": "RIG DELTA-7", "pos": Vector2(-360, -300), "crates": _crates(6, 200, 450), "known": false},
		{"id": "ship", "name": "MV CALLIOPE", "pos": Vector2(620, 480), "crates": _crates(8, 400, 800), "known": false},
		{"id": "lab", "name": "BIOLAB THETIS", "pos": Vector2(-720, 930), "crates": _crates(10, 700, 1500), "known": false},
	]
	waypoints = [Vector2(640, 700), Vector2(-560, 820), Vector2(-480, -120), Vector2(520, -380), Vector2(900, 200)]
	rival = {
		"pos": Vector2(760, 1150), "heading": PI, "speed": 0.0, "state": Rival.PATROL,
		"target": waypoints[0], "wp": 0, "timer": 0.0, "torp_cd": 8.0, "ping_t": 30.0,
		"known_pos": Vector2.ZERO, "known_t": 999.0, "noise": 0.3,
	}
	var tries := 0
	while rocks.size() < 30 and tries < 800:
		tries += 1
		var p := Vector2(rng.randf_range(-HALF + 80, HALF - 80), rng.randf_range(-HALF + 80, HALF - 80))
		var r := rng.randf_range(35.0, 130.0)
		var ok := p.distance_to(buoy) > r + 260.0 and p.distance_to(rival["pos"]) > r + 150.0
		for w in wrecks:
			if p.distance_to(w["pos"]) < r + 150.0:
				ok = false
		for wp in waypoints:
			if p.distance_to(wp) < r + 90.0:
				ok = false
		for other in rocks:
			if p.distance_to(other["pos"]) < r + other["r"] + 70.0:
				ok = false
		if ok:
			rocks.append({"pos": p, "r": r})


func _crates(n: int, lo: int, hi: int) -> Array[int]:
	var out: Array[int] = []
	for i in n:
		out.append(int(rng.randi_range(lo, hi) / 10) * 10)
	return out


static func fwd(h: float) -> Vector2:
	return Vector2(sin(h), cos(h))


static func bearing_to(from: Vector2, to: Vector2) -> float:
	var d := to - from
	return atan2(d.x, d.y)


func say(text: String) -> void:
	log_lines.append(text)
	if log_lines.size() > 6:
		log_lines.pop_front()


func _event(type: String, data: Dictionary = {}) -> void:
	data["type"] = type
	events.append(data)


# ------------------------------------------------------------------ player

func throttle(delta_steps: int) -> void:
	if not docked.is_empty():
		return
	step_i = clampi(step_i + delta_steps, 0, SPEEDS.size() - 1)


func set_silent(on: bool) -> void:
	if silent == on:
		return
	silent = on
	if on:
		lights = false
	say("RIGGED FOR SILENT RUNNING" if on else "SILENT RUNNING SECURED")
	_event("silent", {"on": on})


func toggle_lights() -> void:
	lights = not lights
	say("HEADLIGHTS ON" if lights else "HEADLIGHTS OFF")
	_event("lights", {"on": lights})


func max_speed_now() -> float:
	var top: float = SPEEDS[SPEEDS.size() - 1]
	if silent:
		top = SPEEDS[2]
	return top * (1.0 - 0.6 * flood)


func target_speed() -> float:
	var t: float = SPEEDS[step_i]
	return clampf(t, -max_speed_now(), max_speed_now())


## How loud the player is, 0..1.
func noise() -> float:
	if not docked.is_empty():
		return 0.45 if salvaging else 0.03
	var n: float = NOISE[step_i]
	if silent:
		n = minf(n, NOISE[2]) * 0.3
	# Coasting down from a higher speed is still loud for a moment.
	n = maxf(n, absf(speed) / 16.0 * 0.6 * (0.3 if silent else 1.0))
	return clampf(n, 0.0, 1.0)


func detect_radius() -> float:
	return noise() * DETECT_BASE


func ping() -> bool:
	if ping_cd > 0.0 or sunk:
		return false
	ping_cd = PING_COOLDOWN
	pings.append({"origin": pos, "radius": 0.0, "owner": "player", "seen": {}})
	_event("ping", {"owner": "player"})
	# Everyone in the trench hears an active ping.
	var d: float = (rival["pos"] as Vector2).distance_to(pos)
	if d < 2600.0:
		rival["known_pos"] = pos
		if rival["state"] != Rival.HUNT:
			rival["state"] = Rival.INVESTIGATE
			rival["target"] = pos
			rival["timer"] = 0.0
	return true


## The wreck or buoy the sub could dock to right now, or {}.
func dock_candidate() -> Dictionary:
	if absf(speed) > 2.2 or not docked.is_empty():
		return {}
	if pos.distance_to(buoy) < DOCK_RANGE:
		return {"id": "buoy", "name": "EXTRACTION BUOY", "pos": buoy}
	for w in wrecks:
		if pos.distance_to(w["pos"]) < DOCK_RANGE:
			return w
	return {}


func dock() -> bool:
	var c := dock_candidate()
	if c.is_empty():
		return false
	docked = c
	speed = 0.0
	step_i = 1
	rudder = 0.0
	if c.has("crates"):
		c["known"] = true
	say("DOCKED: " + str(c["name"]))
	_event("dock", {"id": c["id"]})
	return true


func undock() -> void:
	if docked.is_empty():
		return
	say("UNDOCKED FROM " + str(docked["name"]))
	docked = {}
	salvaging = false
	_event("undock")


func at_buoy() -> bool:
	return not docked.is_empty() and docked["id"] == "buoy"


func at_wreck() -> bool:
	return not docked.is_empty() and docked.has("crates")


func crates_left() -> int:
	if at_wreck():
		return (docked["crates"] as Array).size()
	return 0


## Pulls one crate aboard. Returns its value, or 0 if nothing was taken.
func take_crate() -> int:
	if not at_wreck() or cargo.size() >= CARGO_MAX:
		return 0
	var crates: Array = docked["crates"]
	if crates.is_empty():
		return 0
	var v: int = crates.pop_back()
	cargo.append(v)
	return v


func cargo_value() -> int:
	var total := 0
	for v in cargo:
		total += v
	return total


## Hands the cargo over at the buoy. Returns the total banked.
func extract() -> int:
	if not at_buoy():
		return 0
	var total := cargo_value()
	cargo.clear()
	if total > 0:
		say("CARGO EXTRACTED")
	return total


func damage(amount: float, cause: String) -> void:
	if sunk:
		return
	hull = maxf(0.0, hull - amount)
	_event("damage", {"amount": amount, "cause": cause})
	if hull <= 0.0:
		sink()


func sink() -> void:
	if sunk:
		return
	sunk = true
	speed = 0.0
	_event("sunk")


## Puts the player back at the buoy in a patched-up boat.
func respawn() -> void:
	sunk = false
	hull = 100.0
	flood = 0.0
	lights = true
	pos = buoy
	heading = 0.0
	speed = 0.0
	step_i = 1
	rudder = 0.0
	docked = {}
	salvaging = false
	cargo.clear()
	torpedoes.clear()
	rival["state"] = Rival.PATROL
	rival["known_t"] = 999.0
	rival["target"] = waypoints[rival["wp"]]


# ------------------------------------------------------------------ step

func step(dt: float) -> void:
	time += dt
	ping_cd = maxf(0.0, ping_cd - dt)
	if not sunk:
		_step_player(dt)
	_step_rival(dt)
	_step_torpedoes(dt)
	_step_pings(dt)
	_step_passive(dt)
	for c in contacts:
		c["age"] += dt
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c["age"] < c["life"])


func _step_player(dt: float) -> void:
	if not docked.is_empty():
		speed = 0.0
		return
	var target := target_speed()
	speed = move_toward(speed, target, 2.6 * dt)
	var authority := clampf(absf(speed) / 6.0, 0.12, 1.0) * (1.0 if speed >= 0.0 else -1.0)
	heading = wrapf(heading + rudder * 0.5 * authority * dt, -PI, PI)
	pos += fwd(heading) * speed * dt
	for rock in rocks:
		var d: float = pos.distance_to(rock["pos"])
		var min_d: float = rock["r"] + HULL_RADIUS
		if d < min_d:
			var n: Vector2 = (pos - rock["pos"]).normalized() if d > 0.01 else Vector2.UP
			pos = rock["pos"] + n * min_d
			if absf(speed) > 2.0:
				damage(absf(speed) * 1.6, "collision")
				say("COLLISION! HULL %d%%" % int(hull))
				speed = -speed * 0.2
				step_i = 1
	pos.x = clampf(pos.x, -HALF, HALF)
	pos.y = clampf(pos.y, -HALF, HALF)


func _steer(body: Dictionary, target: Vector2, top_speed: float, turn_rate: float, dt: float) -> void:
	var want := bearing_to(body["pos"], target)
	var diff := wrapf(want - body["heading"], -PI, PI)
	body["heading"] = wrapf(body["heading"] + clampf(diff, -turn_rate * dt, turn_rate * dt), -PI, PI)
	body["speed"] = move_toward(body["speed"], top_speed, 3.0 * dt)
	body["pos"] += fwd(body["heading"]) * body["speed"] * dt


func _step_rival(dt: float) -> void:
	var rp: Vector2 = rival["pos"]
	var dist := rp.distance_to(pos)
	rival["known_t"] += dt
	rival["torp_cd"] = maxf(0.0, rival["torp_cd"] - dt)
	rival["ping_t"] -= dt

	# Passive detection of the player.
	if not sunk and (dist < detect_radius() or (lights and dist < LIGHT_SEEN_RANGE)):
		rival["known_pos"] = pos
		rival["known_t"] = 0.0
		if rival["state"] != Rival.HUNT:
			rival["state"] = Rival.HUNT
			say("CONTACT IS TURNING TOWARD US")
			_event("hunted")

	match rival["state"]:
		Rival.PATROL:
			_steer(rival, rival["target"], 6.0, 0.5, dt)
			if rp.distance_to(rival["target"]) < 70.0:
				rival["wp"] = (rival["wp"] + 1) % waypoints.size()
				rival["target"] = waypoints[rival["wp"]]
			if rival["ping_t"] <= 0.0:
				_rival_ping()
				rival["ping_t"] = rng.randf_range(40.0, 65.0)
		Rival.INVESTIGATE:
			if rp.distance_to(rival["target"]) > 130.0:
				_steer(rival, rival["target"], 10.0, 0.6, dt)
				rival["timer"] = 0.0
			else:
				rival["speed"] = move_toward(rival["speed"], 0.0, 4.0 * dt)
				if rival["timer"] == 0.0:
					_rival_ping()
				rival["timer"] += dt
				if rival["timer"] > 9.0:
					rival["state"] = Rival.PATROL
					rival["target"] = waypoints[rival["wp"]]
		Rival.HUNT:
			var kp: Vector2 = rival["known_pos"]
			var kd := rp.distance_to(kp)
			_steer(rival, kp, 11.0 if kd > 280.0 else 3.0, 0.65, dt)
			if rival["ping_t"] <= 0.0:
				_rival_ping()
				rival["ping_t"] = 11.0
			if kd < 720.0 and rival["torp_cd"] <= 0.0 and rival["known_t"] < 7.0 and not sunk:
				_fire_torpedo()
			if rival["known_t"] > 20.0 or sunk:
				rival["state"] = Rival.INVESTIGATE
				rival["target"] = kp
				rival["timer"] = 0.0
				say("CONTACT HAS LOST US")
				_event("lost")

	# Keep the rival out of the rocks.
	for rock in rocks:
		var p: Vector2 = rival["pos"]
		var d: float = p.distance_to(rock["pos"])
		var min_d: float = rock["r"] + 22.0
		if d < min_d:
			var n: Vector2 = (p - rock["pos"]).normalized() if d > 0.01 else Vector2.UP
			rival["pos"] = rock["pos"] + n * min_d
	rival["noise"] = clampf(absf(rival["speed"]) / 12.0, 0.1, 1.0)


func _rival_ping() -> void:
	pings.append({"origin": rival["pos"], "radius": 0.0, "owner": "rival", "seen": {}})
	_event("ping", {"owner": "rival"})
	# An active ping gives away its source: we always get a fix on it.
	_contact("rival", rival["pos"], "rival", 10.0)


func _fire_torpedo() -> void:
	rival["torp_cd"] = 16.0
	var h := bearing_to(rival["pos"], rival["known_pos"])
	torpedoes.append({"pos": rival["pos"] + fwd(h) * 25.0, "heading": h, "speed": 24.0, "life": 45.0})
	say("TORPEDO IN THE WATER!")
	_event("torpedo")


func _step_torpedoes(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for t in torpedoes:
		t["life"] -= dt
		var tp: Vector2 = t["pos"]
		var d := tp.distance_to(pos)
		# Homes on noise: a quiet boat is hard to track.
		if not sunk and d < detect_radius() * 2.5:
			var want := bearing_to(tp, pos)
			var diff := wrapf(want - t["heading"], -PI, PI)
			t["heading"] = wrapf(t["heading"] + clampf(diff, -0.45 * dt, 0.45 * dt), -PI, PI)
		t["pos"] = tp + fwd(t["heading"]) * t["speed"] * dt
		var alive: bool = t["life"] > 0.0
		if not sunk and (t["pos"] as Vector2).distance_to(pos) < 16.0:
			alive = false
			say("TORPEDO HIT! HULL %d%%" % int(maxf(0.0, hull - 30.0)))
			damage(30.0, "torpedo")
		else:
			for rock in rocks:
				if (t["pos"] as Vector2).distance_to(rock["pos"]) < rock["r"]:
					alive = false
					_event("boom", {"pos": t["pos"]})
					break
		if alive:
			keep.append(t)
	torpedoes = keep


func _contact(id: String, p: Vector2, kind: String, life: float, r: float = 0.0, label: String = "") -> void:
	for c in contacts:
		if c["id"] == id:
			c["pos"] = p
			c["age"] = 0.0
			c["life"] = life
			return
	contacts.append({"id": id, "pos": p, "kind": kind, "r": r, "label": label, "age": 0.0, "life": life})


func _step_pings(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for p in pings:
		p["radius"] += PING_SPEED * dt
		var origin: Vector2 = p["origin"]
		var rad: float = minf(p["radius"], PING_RANGE)
		var seen: Dictionary = p["seen"]
		if p["owner"] == "player":
			for i in rocks.size():
				var rk: Dictionary = rocks[i]
				if not seen.has("rock%d" % i) and origin.distance_to(rk["pos"]) - rk["r"] < rad:
					seen["rock%d" % i] = true
					_contact("rock%d" % i, rk["pos"], "rock", 40.0, rk["r"])
			for w in wrecks:
				if not seen.has(w["id"]) and origin.distance_to(w["pos"]) < rad:
					seen[w["id"]] = true
					if not w["known"]:
						w["known"] = true
						say("WRECK LOCATED: " + str(w["name"]))
						_event("found", {"id": w["id"]})
			if not seen.has("rival") and origin.distance_to(rival["pos"]) < rad:
				seen["rival"] = true
				_contact("rival", rival["pos"], "rival", 9.0)
				_event("contact")
			for i in torpedoes.size():
				var tk := "torp%d" % i
				if not seen.has(tk) and origin.distance_to(torpedoes[i]["pos"]) < rad:
					seen[tk] = true
					_contact("torp_%d_%d" % [i, int(time * 10.0)], torpedoes[i]["pos"], "torpedo", 3.0)
		else:
			if not sunk and not seen.has("player") and origin.distance_to(pos) < rad and origin.distance_to(pos) < RIVAL_PING_RANGE:
				seen["player"] = true
				rival["known_pos"] = pos
				rival["known_t"] = 0.0
				if rival["state"] != Rival.HUNT:
					rival["state"] = Rival.HUNT
					_event("hunted")
				say("ACTIVE SONAR: THEY HAVE US")
				_event("painted")
		if p["radius"] < PING_RANGE:
			keep.append(p)
	pings = keep


func _step_passive(dt: float) -> void:
	for b in bearings:
		b["age"] += dt
	bearings = bearings.filter(func(b: Dictionary) -> bool: return b["age"] < 1.6)
	_bearing_t -= dt
	if _bearing_t > 0.0:
		return
	_bearing_t = 0.5
	var rp: Vector2 = rival["pos"]
	var d := rp.distance_to(pos)
	var hear: float = float(rival["noise"]) * 1100.0
	if d < hear:
		var strength := clampf(1.0 - d / hear, 0.1, 1.0)
		var jitter := rng.randf_range(-0.12, 0.12) * (1.0 - strength * 0.7)
		bearings.append({"angle": bearing_to(pos, rp) + jitter, "strength": strength, "kind": "rival", "age": 0.0})
	for t in torpedoes:
		var td: float = (t["pos"] as Vector2).distance_to(pos)
		if td < 800.0:
			bearings.append({"angle": bearing_to(pos, t["pos"]), "strength": clampf(1.2 - td / 800.0, 0.3, 1.0), "kind": "torpedo", "age": 0.0})


# ------------------------------------------------------------------ network state

## Everything a crewmate's copy needs to draw the same picture. The world
## layout itself is rebuilt from the seed, so only what changes is sent.
func get_state() -> Dictionary:
	var w: Array = []
	for wr in wrecks:
		w.append([wr["known"], wr["crates"]])
	var tp: Array = []
	for t in torpedoes:
		tp.append([t["pos"], t["heading"], t["speed"]])
	var pg: Array = []
	for p in pings:
		pg.append([p["origin"], p["radius"], p["owner"]])
	var ct: Array = []
	for c in contacts:
		ct.append([c["id"], c["pos"], c["kind"], c["r"], c["age"], c["life"]])
	var br: Array = []
	for b in bearings:
		br.append([b["angle"], b["strength"], b["kind"], b["age"]])
	return {
		"t": time, "pos": pos, "hd": heading, "sp": speed, "st": step_i, "rd": rudder, "si": silent, "lt": lights,
		"hull": hull, "fl": flood, "sv": salvaging, "dk": (docked["id"] if not docked.is_empty() else ""),
		"cg": cargo, "pc": ping_cd, "sunk": sunk, "w": w,
		"rv": [rival["pos"], rival["heading"], rival["speed"], rival["state"], rival["noise"]],
		"tp": tp, "pg": pg, "ct": ct, "br": br, "log": log_lines,
	}


func set_state(d: Dictionary) -> void:
	time = d["t"]
	pos = d["pos"]
	heading = d["hd"]
	speed = d["sp"]
	step_i = d["st"]
	rudder = d["rd"]
	silent = d["si"]
	lights = d["lt"]
	hull = d["hull"]
	flood = d["fl"]
	salvaging = d["sv"]
	ping_cd = d["pc"]
	sunk = d["sunk"]
	cargo.assign(d["cg"])
	log_lines.assign(d["log"])
	var w: Array = d["w"]
	for i in mini(w.size(), wrecks.size()):
		wrecks[i]["known"] = w[i][0]
		var crates: Array[int] = []
		crates.assign(w[i][1])
		wrecks[i]["crates"] = crates
	var dk: String = d["dk"]
	docked = {}
	if dk == "buoy":
		docked = {"id": "buoy", "name": "EXTRACTION BUOY", "pos": buoy}
	elif dk != "":
		for wr in wrecks:
			if wr["id"] == dk:
				docked = wr
	var rv: Array = d["rv"]
	rival["pos"] = rv[0]
	rival["heading"] = rv[1]
	rival["speed"] = rv[2]
	rival["state"] = rv[3]
	rival["noise"] = rv[4]
	torpedoes.clear()
	for t in d["tp"]:
		torpedoes.append({"pos": t[0], "heading": t[1], "speed": t[2], "life": 1.0})
	pings.clear()
	for p in d["pg"]:
		pings.append({"origin": p[0], "radius": p[1], "owner": p[2], "seen": {}})
	contacts.clear()
	for c in d["ct"]:
		contacts.append({"id": c[0], "pos": c[1], "kind": c[2], "r": c[3], "label": "", "age": c[4], "life": c[5]})
	bearings.clear()
	for b in d["br"]:
		bearings.append({"angle": b[0], "strength": b[1], "kind": b[2], "age": b[3]})


## Keeps a crewmate's copy moving smoothly between updates from the host.
## Only coasts things along; it never decides anything.
func advance_visual(dt: float) -> void:
	time += dt
	ping_cd = maxf(0.0, ping_cd - dt)
	if docked.is_empty() and not sunk:
		pos += fwd(heading) * speed * dt
	rival["pos"] = (rival["pos"] as Vector2) + fwd(rival["heading"]) * float(rival["speed"]) * dt
	for t in torpedoes:
		t["pos"] = (t["pos"] as Vector2) + fwd(t["heading"]) * float(t["speed"]) * dt
	for p in pings:
		p["radius"] += PING_SPEED * dt
	pings = pings.filter(func(p: Dictionary) -> bool: return p["radius"] < PING_RANGE)
	for c in contacts:
		c["age"] += dt
	for b in bearings:
		b["age"] += dt


func rival_state_name() -> String:
	return ["PATROL", "INVESTIGATE", "HUNT"][rival["state"]]

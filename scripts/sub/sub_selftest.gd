class_name SubSelfTest
extends RefCounted
## Headless logic test for the ocean simulation: plays a full raid with a
## simple autopilot and checks the rival reacts to noise and silence.
## Run: godot --headless --path . res://game/sub.tscn -- --selftest

const DT := 1.0 / 30.0


static func _check(name: String, ok: bool, detail: String = "") -> bool:
	print("  [%s] %s %s" % ["PASS" if ok else "FAIL", name, detail])
	return ok


## Steers toward `dest`, swerving around rocks. Returns true on arrival.
static func _drive(s: OceanSim, dest: Vector2, arrive: float, max_t: float, step_i: int) -> bool:
	var t := 0.0
	while t < max_t:
		var d := s.pos.distance_to(dest)
		if d < arrive:
			s.step_i = 1
			s.rudder = 0.0
			if absf(s.speed) < 2.0:
				return true
		else:
			s.step_i = step_i if d > 160.0 else 2
			var want := OceanSim.bearing_to(s.pos, dest)
			for rock in s.rocks:
				var to: Vector2 = (rock["pos"] as Vector2) - s.pos
				var ahead := to.dot(OceanSim.fwd(s.heading))
				var lateral := to.dot(OceanSim.fwd(s.heading + PI * 0.5))
				var clear: float = float(rock["r"]) + 45.0
				if ahead > 0.0 and ahead < 260.0 and absf(lateral) < clear:
					want = s.heading + (-0.9 if lateral > 0.0 else 0.9)
					break
			s.rudder = clampf(wrapf(want - s.heading, -PI, PI) * 2.0, -1.0, 1.0)
		s.step(DT)
		s.events.clear()
		t += DT
		if s.sunk:
			return false
	return false


static func run() -> bool:
	print("== submarine self-test ==")
	var ok := true

	# 1. A full quiet raid on the nearest wreck.
	var s := OceanSim.new(7)
	ok = _check("world generated", s.rocks.size() >= 20 and s.wrecks.size() == 3, "(%d rocks)" % s.rocks.size()) and ok
	ok = _check("starts at the buoy, can dock", not s.dock_candidate().is_empty()) and ok
	s.set_silent(true)
	var rig: Dictionary = s.wrecks[0]
	ok = _check("ping reveals nothing yet", not rig["known"]) and ok
	var reached := _drive(s, rig["pos"], 70.0, 600.0, 2)
	ok = _check("reached the wreck running silent", reached, "(t=%.0fs hull=%d rival=%s)" % [s.time, int(s.hull), s.rival_state_name()]) and ok
	ok = _check("docked", s.dock() and s.at_wreck()) and ok
	var before := s.crates_left()
	var taken := 0
	while s.take_crate() > 0:
		taken += 1
	ok = _check("winched crates aboard", taken == mini(before, OceanSim.CARGO_MAX) and s.cargo.size() == taken, "(%d crates, %s)" % [taken, Game.money(s.cargo_value())]) and ok
	ok = _check("cannot extract away from the buoy", s.extract() == 0) and ok
	var value := s.cargo_value()
	s.undock()
	var home := _drive(s, s.buoy, 70.0, 600.0, 2)
	ok = _check("returned to the buoy", home, "(t=%.0fs hull=%d)" % [s.time, int(s.hull)]) and ok
	ok = _check("docked at the buoy", s.dock() and s.at_buoy()) and ok
	var banked := s.extract()
	ok = _check("cargo banked", banked == value and banked > 0 and s.cargo.is_empty(), "(%s)" % Game.money(banked)) and ok

	# 2. Active sonar: pinging finds things and gives you away.
	var p := OceanSim.new(7)
	p.pos = Vector2(-300, -700)
	var pinged := p.ping()
	var cooled := not p.ping()
	for i in 120:
		p.step(DT)
	ok = _check("ping reveals the wreck in range", pinged and p.wrecks[0]["known"]) and ok
	ok = _check("ping reveals rocks", p.contacts.filter(func(c: Dictionary) -> bool: return c["kind"] == "rock").size() > 0) and ok
	ok = _check("rival comes to investigate a ping", p.rival["state"] == OceanSim.Rival.INVESTIGATE) and ok
	ok = _check("ping has a cooldown", cooled) and ok

	# 3. Noise: a loud boat near the rival gets hunted and shot at.
	var n := OceanSim.new(7)
	n.pos = (n.rival["pos"] as Vector2) + Vector2(-350, -200)
	n.step_i = 4
	var fired := false
	var hunted := false
	for i in int(40.0 / DT):
		n.step(DT)
		for e in n.events:
			if e["type"] == "torpedo":
				fired = true
			if e["type"] == "hunted":
				hunted = true
		n.events.clear()
	ok = _check("loud boat is detected", hunted) and ok
	ok = _check("rival fires a torpedo", fired) and ok
	ok = _check("torpedo damage lands or boat is sunk", n.hull < 100.0 or n.sunk, "(hull=%d)" % int(n.hull)) and ok

	# 4. Silence: the same boat stopped and silent is not found.
	var q := OceanSim.new(7)
	q.pos = (q.rival["pos"] as Vector2) + Vector2(-560, -330)
	q.set_silent(true)
	q.step_i = 1
	var found := false
	for i in int(40.0 / DT):
		q.step(DT)
		for e in q.events:
			if e["type"] == "hunted":
				found = true
		q.events.clear()
	ok = _check("silent, stopped boat stays hidden", not found and q.hull == 100.0, "(heard at %dm)" % int(q.detect_radius())) and ok

	# 4b. But the rival's own active sonar finds a silent boat at close range.
	var c := OceanSim.new(7)
	c.pos = (c.rival["pos"] as Vector2) + Vector2(-150, -250)
	c.set_silent(true)
	c.step_i = 1
	var painted := false
	for i in int(45.0 / DT):
		c.step(DT)
		for e in c.events:
			if e["type"] == "painted":
				painted = true
		c.events.clear()
	ok = _check("rival ping finds a silent boat close by", painted) and ok

	# 4c. Headlights: silent running switches them off, and a lit boat is
	# seen at close range however quiet it is.
	var h := OceanSim.new(7)
	h.pos = (h.rival["pos"] as Vector2) + Vector2(-70, -70)
	ok = _check("headlights start on", h.lights) and ok
	h.set_silent(true)
	h.step_i = 1
	ok = _check("silent running switches the headlights off", not h.lights) and ok
	h.toggle_lights()
	var lit_seen := false
	for i in int(3.0 / DT):
		h.step(DT)
		for e in h.events:
			if e["type"] == "hunted":
				lit_seen = true
		h.events.clear()
	ok = _check("a lit boat is seen at close range even when silent", lit_seen) and ok

	# 5. Sinking and respawn.
	var d := OceanSim.new(7)
	d.cargo = [100, 200]
	d.damage(150.0, "test")
	ok = _check("boat sinks at zero hull", d.sunk) and ok
	d.respawn()
	ok = _check("respawn restores the boat and loses cargo", not d.sunk and d.hull == 100.0 and d.cargo.is_empty() and d.pos == d.buoy) and ok

	print("== %s ==" % ("ALL PASSED" if ok else "FAILURES"))
	return ok

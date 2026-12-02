class_name SonarScreen
extends Control
## Draws the helm display: a north-up sonar scope plus the boat's status.
## Lives in a SubViewport whose texture is shown on the monitor in the
## control room.

const BG := Color(0.01, 0.035, 0.04)
const GRID := Color(0.1, 0.42, 0.4, 0.55)
const PHOS := Color(0.35, 1.0, 0.8)
const AMBER := Color(1.0, 0.72, 0.2)
const RED := Color(1.0, 0.25, 0.2)
const DIM := Color(0.2, 0.6, 0.55)

var sim: OceanSim
var font: Font
var sweep := 0.0
var hint := ""
## "full" (one big screen), "scope" (round scope only) or "status" (read-outs only).
var layout := "full"
var font_scale := 1.0
var objective := ""


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	sweep = fmod(sweep + delta * 1.3, TAU)
	queue_redraw()


func _text(p: Vector2, s: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	draw_string(font, p, s, align, width, int(size * font_scale), col)


func _draw() -> void:
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), BG)
	if sim == null:
		return
	if layout == "scope":
		var r := minf(sz.x, sz.y) * 0.43
		_draw_scope(sz * 0.5, r, r / OceanSim.PING_RANGE)
		return
	if layout == "status":
		_draw_status(Rect2(24.0, 16.0, sz.x - 48.0, sz.y - 32.0))
		return
	var scope_r := minf(sz.y * 0.46, sz.x * 0.33)
	var c := Vector2(scope_r + 34.0, sz.y * 0.5)
	var scale_px := scope_r / OceanSim.PING_RANGE
	_draw_scope(c, scope_r, scale_px)
	_draw_panel(Rect2(c.x + scope_r + 30.0, 24.0, sz.x - (c.x + scope_r + 30.0) - 24.0, sz.y - 48.0))


func _to_px(c: Vector2, world: Vector2, scale_px: float) -> Vector2:
	var d := world - sim.pos
	return c + Vector2(d.x, -d.y) * scale_px


func _draw_scope(c: Vector2, r: float, k: float) -> void:
	draw_circle(c, r, Color(0.0, 0.06, 0.06))
	for i in range(1, 5):
		draw_arc(c, r * i / 4.0, 0.0, TAU, 96, GRID, 1.5)
		_text(c + Vector2(4, -r * i / 4.0 + 16), "%dm" % int(OceanSim.PING_RANGE * i / 4.0), 14, DIM)
	for a in 12:
		var ang := a * TAU / 12.0
		var dir := Vector2(sin(ang), -cos(ang))
		draw_line(c + dir * (r * 0.06), c + dir * r, Color(GRID, 0.25), 1.0)
		_text(c + dir * (r + 16.0) - Vector2(16, -5), "%03d" % (a * 30), 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, 32)
	# Rotating sweep, purely cosmetic.
	for i in 14:
		var a2 := sweep - i * 0.035
		draw_line(c, c + Vector2(sin(a2), -cos(a2)) * r, Color(PHOS, 0.16 * (1.0 - i / 14.0)), 2.0)

	# Passive bearings: direction only, no range.
	for b in sim.bearings:
		var fade: float = 1.0 - float(b["age"]) / 1.6
		var col: Color = RED if b["kind"] == "torpedo" else AMBER
		var width: float = 0.05 + 0.1 * (1.0 - float(b["strength"]))
		var a3: float = b["angle"]
		var pts := PackedVector2Array([c, c + Vector2(sin(a3 - width), -cos(a3 - width)) * r, c + Vector2(sin(a3 + width), -cos(a3 + width)) * r])
		draw_colored_polygon(pts, Color(col, 0.22 * fade * (0.5 + float(b["strength"]))))
		draw_line(c, c + Vector2(sin(a3), -cos(a3)) * r, Color(col, 0.6 * fade), 1.5)

	# Remembered contacts from active pings.
	for ct in sim.contacts:
		var p := _to_px(c, ct["pos"], k)
		var fade2: float = clampf(1.0 - float(ct["age"]) / float(ct["life"]), 0.0, 1.0)
		if (p - c).length() > r + float(ct["r"]) * k:
			continue
		match ct["kind"]:
			"rock":
				_arc_clipped(c, r, p, maxf(3.0, float(ct["r"]) * k), Color(PHOS, 0.2 + 0.5 * fade2))
			"rival":
				if (p - c).length() < r:
					draw_circle(p, 7.0, Color(RED, 0.35 + 0.65 * fade2))
					draw_arc(p, 13.0, 0, TAU, 24, Color(RED, fade2), 2.0)
					_text(p + Vector2(16, 5), "SUB", 16, Color(RED, 0.5 + 0.5 * fade2))
			"torpedo":
				if (p - c).length() < r:
					draw_circle(p, 4.0, Color(RED, fade2))

	# Known wrecks and the buoy.
	for w in sim.wrecks:
		if w["known"]:
			_marker(c, r, k, w["pos"], str(w["name"]) + ("  x%d" % (w["crates"] as Array).size()), PHOS, true)
	_marker(c, r, k, sim.buoy, "BUOY", Color(0.5, 0.8, 1.0), false)

	# Ping rings.
	for pg in sim.pings:
		var pc := _to_px(c, pg["origin"], k)
		var col2: Color = PHOS if pg["owner"] == "player" else RED
		var a4: float = 1.0 - float(pg["radius"]) / OceanSim.PING_RANGE
		_arc_clipped(c, r, pc, float(pg["radius"]) * k, Color(col2, 0.85 * a4), 3.0)

	# Own boat.
	var f := Vector2(sin(sim.heading), -cos(sim.heading))
	var side := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([c + f * 15.0, c - f * 9.0 + side * 7.0, c - f * 9.0 - side * 7.0]), PHOS)
	draw_line(c + f * 15.0, c + f * (r * 0.16), Color(PHOS, 0.5), 1.5)
	# How far away we can be heard right now.
	var dr := sim.detect_radius() * k
	if dr > 4.0:
		draw_arc(c, minf(dr, r), 0, TAU, 64, Color(AMBER, 0.55), 1.5)
	draw_arc(c, r, 0.0, TAU, 128, PHOS, 2.5)


func _arc_clipped(c: Vector2, r: float, centre: Vector2, radius: float, col: Color, width: float = 2.0) -> void:
	# Draw a circle outline, keeping only the part inside the scope.
	var steps := 48
	var prev := Vector2.ZERO
	var prev_in := false
	for i in steps + 1:
		var a := i * TAU / steps
		var p := centre + Vector2(cos(a), sin(a)) * radius
		var inside := (p - c).length() <= r
		if i > 0 and inside and prev_in:
			draw_line(prev, p, col, width)
		prev = p
		prev_in = inside


func _marker(c: Vector2, r: float, k: float, world: Vector2, label: String, col: Color, diamond: bool) -> void:
	var p := _to_px(c, world, k)
	var d := p - c
	if d.length() > r - 6.0:
		# Off the scope: show a tick on the rim with the range.
		var e := c + d.normalized() * (r - 8.0)
		draw_circle(e, 5.0, col)
		_text(e + d.normalized() * -46.0 - Vector2(40, -5), "%s %dm" % [label.split(" ")[0], int(world.distance_to(sim.pos))], 14, col, HORIZONTAL_ALIGNMENT_CENTER, 80)
		return
	if diamond:
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(9, 0), p + Vector2(0, 9), p + Vector2(-9, 0)]), col)
	else:
		draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), col, false, 2.5)
	_text(p + Vector2(14, 5), label, 15, col)


func _bar(rect: Rect2, frac: float, col: Color, label: String, value: String) -> void:
	_text(rect.position + Vector2(0, -6), label, 16, DIM)
	_text(rect.position + Vector2(0, -6), value, 16, col, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x)
	draw_rect(rect, Color(0.03, 0.12, 0.12))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(frac, 0.0, 1.0), rect.size.y)), col)
	draw_rect(rect, Color(GRID, 0.9), false, 1.5)


## Compact read-out for the dash screen beside the scope.
func _draw_status(rect: Rect2) -> void:
	var x := rect.position.x
	var y := rect.position.y + 30.0
	var w := rect.size.x
	var mode := "DOCKED" if not sim.docked.is_empty() else ("SILENT RUNNING" if sim.silent else "UNDERWAY")
	_text(Vector2(x, y), mode, 30, RED if sim.silent else PHOS)
	_text(Vector2(x, y), "HDG %03d" % (int(round(rad_to_deg(wrapf(sim.heading, 0.0, TAU)))) % 360), 30, PHOS, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 16.0
	draw_line(Vector2(x, y), Vector2(x + w, y), GRID, 2.0)
	y += 44.0
	var n := OceanSim.STEP_NAMES.size()
	var bw := w / n
	for i in n:
		var r2 := Rect2(x + i * bw + 3.0, y - 30.0, bw - 6.0, 40.0)
		var on := i == sim.step_i
		draw_rect(r2, PHOS if on else Color(0.03, 0.12, 0.12))
		draw_rect(r2, GRID, false, 2.0)
		_text(r2.position + Vector2(0, 29), OceanSim.STEP_NAMES[i], 22, BG if on else DIM, HORIZONTAL_ALIGNMENT_CENTER, r2.size.x)
	y += 58.0
	var noise := sim.noise()
	var ncol := PHOS if noise < 0.25 else (AMBER if noise < 0.6 else RED)
	_wide_bar(Rect2(x, y, w, 18.0), noise, ncol, "NOISE", "heard at %dm" % int(sim.detect_radius()))
	y += 58.0
	_wide_bar(Rect2(x, y, w, 18.0), sim.flood, Color(0.3, 0.6, 1.0) if sim.flood < 0.5 else RED, "FLOODING", "%d%%" % int(sim.flood * 100.0))
	y += 58.0
	_wide_bar(Rect2(x, y, w, 18.0), float(sim.cargo.size()) / OceanSim.CARGO_MAX, AMBER, "CARGO %d/%d" % [sim.cargo.size(), OceanSim.CARGO_MAX], Game.money(sim.cargo_value()))
	y += 44.0
	draw_line(Vector2(x, y), Vector2(x + w, y), GRID, 2.0)
	y += 30.0
	if hint != "":
		_text(Vector2(x, y), hint, 23, AMBER)
		y += 30.0
	var lines := sim.log_lines
	var first := maxi(0, lines.size() - 4)
	for i in range(first, lines.size()):
		var a := 0.4 + 0.6 * float(i - first + 1) / maxf(1.0, float(lines.size() - first))
		var txt := lines[i]
		var col := RED if (txt.contains("TORPEDO") or txt.contains("HAVE US") or txt.contains("COLLISION")) else PHOS
		_text(Vector2(x, y), "> " + txt, 20, Color(col, a))
		y += 26.0


func _wide_bar(rect: Rect2, frac: float, col: Color, label: String, value: String) -> void:
	_text(rect.position + Vector2(0, -8), label, 21, DIM)
	_text(rect.position + Vector2(0, -8), value, 21, col, HORIZONTAL_ALIGNMENT_RIGHT, rect.size.x)
	draw_rect(rect, Color(0.03, 0.12, 0.12))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(frac, 0.0, 1.0), rect.size.y)), col)
	draw_rect(rect, Color(GRID, 0.9), false, 2.0)


func _draw_panel(rect: Rect2) -> void:
	var x := rect.position.x
	var y := rect.position.y + 22.0
	var w := rect.size.x
	_text(Vector2(x, y), "HELM", 30, PHOS)
	var mode := "DOCKED" if not sim.docked.is_empty() else ("SILENT RUNNING" if sim.silent else "UNDERWAY")
	_text(Vector2(x, y), mode, 18, RED if sim.silent else DIM, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 30.0
	draw_line(Vector2(x, y), Vector2(x + w, y), GRID, 1.5)
	y += 34.0

	# Engine telegraph.
	var n := OceanSim.STEP_NAMES.size()
	var bw := w / n
	for i in n:
		var r2 := Rect2(x + i * bw + 2.0, y - 22.0, bw - 4.0, 30.0)
		var on := i == sim.step_i
		draw_rect(r2, PHOS if on else Color(0.03, 0.12, 0.12))
		draw_rect(r2, GRID, false, 1.5)
		_text(r2.position + Vector2(0, 22), OceanSim.STEP_NAMES[i], 16, BG if on else DIM, HORIZONTAL_ALIGNMENT_CENTER, r2.size.x)
	y += 44.0
	_text(Vector2(x, y), "SPEED", 16, DIM)
	_text(Vector2(x, y), "%.1f m/s" % sim.speed, 22, PHOS, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 28.0
	_text(Vector2(x, y), "HEADING", 16, DIM)
	_text(Vector2(x, y), "%03d" % (int(round(rad_to_deg(wrapf(sim.heading, 0.0, TAU)))) % 360), 22, PHOS, HORIZONTAL_ALIGNMENT_RIGHT, w)
	y += 28.0
	_text(Vector2(x, y), "RUDDER", 16, DIM)
	var rc := Vector2(x + w - 70.0, y - 7.0)
	draw_line(rc - Vector2(60, 0), rc + Vector2(60, 0), GRID, 2.0)
	draw_circle(rc + Vector2(sim.rudder * 60.0, 0), 6.0, PHOS)
	y += 44.0

	var noise := sim.noise()
	var ncol := PHOS if noise < 0.25 else (AMBER if noise < 0.6 else RED)
	_bar(Rect2(x, y, w, 16.0), noise, ncol, "NOISE", "heard at %dm" % int(sim.detect_radius()))
	y += 52.0
	_bar(Rect2(x, y, w, 16.0), sim.hull / 100.0, PHOS if sim.hull > 50.0 else (AMBER if sim.hull > 25.0 else RED), "HULL", "%d%%" % int(sim.hull))
	y += 52.0
	_bar(Rect2(x, y, w, 16.0), sim.flood, Color(0.3, 0.6, 1.0) if sim.flood < 0.5 else RED, "FLOODING", "%d%%" % int(sim.flood * 100.0))
	y += 52.0
	_bar(Rect2(x, y, w, 16.0), float(sim.cargo.size()) / OceanSim.CARGO_MAX, AMBER, "CARGO %d/%d" % [sim.cargo.size(), OceanSim.CARGO_MAX], Game.money(sim.cargo_value()))
	y += 44.0

	draw_line(Vector2(x, y), Vector2(x + w, y), GRID, 1.5)
	y += 26.0
	if hint != "":
		_text(Vector2(x, y), hint, 18, AMBER)
		y += 28.0
	# Message log, newest brightest.
	var lines := sim.log_lines
	for i in lines.size():
		var a := 0.35 + 0.65 * float(i + 1) / lines.size()
		var txt := lines[i]
		var col := RED if (txt.contains("TORPEDO") or txt.contains("HAVE US") or txt.contains("COLLISION")) else PHOS
		_text(Vector2(x, y), "> " + txt, 16, Color(col, a))
		y += 22.0

	# Key reference along the bottom.
	var by := rect.position.y + rect.size.y - 6.0
	if objective != "":
		draw_multiline_string(font, Vector2(x, by - 150.0), objective, HORIZONTAL_ALIGNMENT_LEFT, w, 16, 3, Color(0.85, 0.95, 0.9))
	draw_line(Vector2(x, by - 70.0), Vector2(x + w, by - 70.0), GRID, 1.5)
	_text(Vector2(x, by - 44.0), "W/S engine   A/D rudder   SPACE ping", 15, DIM)
	_text(Vector2(x, by - 22.0), "R silent running   F dock / undock", 15, DIM)
	_text(Vector2(x, by), "E leave the helm", 15, DIM)

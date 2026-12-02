class_name GaugePanel
extends Control
## The analog side of the helm dash: speed, noise and hull dials, plus a row
## of warning lamps. The noise dial is the boat's decibel meter, so stealth
## can be read by eye as well as by ear.

const FACE := Color(0.78, 0.72, 0.55)
const INK := Color(0.07, 0.06, 0.05)
const PANEL := Color(0.05, 0.055, 0.06)
const RED := Color(0.85, 0.16, 0.1)

var sim: OceanSim
var font: Font
var _needles := [0.0, 0.0, 0.0]


func _ready() -> void:
	font = ThemeDB.fallback_font


func _process(delta: float) -> void:
	if sim != null:
		var want := [clampf(absf(sim.speed) / 16.0, 0.0, 1.0), sim.noise(), sim.hull / 100.0]
		for i in 3:
			_needles[i] = lerpf(_needles[i], want[i], clampf(delta * 6.0, 0.0, 1.0))
	queue_redraw()


func _dial(c: Vector2, r: float, frac: float, title: String, lo: String, hi: String, value: String, danger_from: float) -> void:
	draw_circle(c, r + 9.0, Color(0.16, 0.15, 0.13))
	draw_circle(c, r + 4.0, Color(0.02, 0.02, 0.02))
	draw_circle(c, r, FACE)
	var a0 := deg_to_rad(135.0)
	var sweep := deg_to_rad(270.0)
	if danger_from < 1.0:
		draw_arc(c, r - 9.0, a0 + sweep * danger_from, a0 + sweep, 24, RED, 7.0)
	for i in 21:
		var a := a0 + sweep * i / 20.0
		var d := Vector2(cos(a), sin(a))
		var major := i % 5 == 0
		draw_line(c + d * (r - (20.0 if major else 12.0)), c + d * (r - 4.0), INK, 3.0 if major else 1.5)
	draw_string(font, c + Vector2(-r, r * 0.42), title, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 21, INK)
	draw_string(font, c + Vector2(-r, r * 0.72), value, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 25, INK)
	draw_string(font, c + Vector2(-r * 0.72, r * 0.92), lo, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	draw_string(font, c + Vector2(-r * 0.3, r * 0.92), hi, HORIZONTAL_ALIGNMENT_RIGHT, r, 15, INK)
	var na := a0 + sweep * clampf(frac, 0.0, 1.0)
	var nd := Vector2(cos(na), sin(na))
	draw_line(c - nd * 14.0, c + nd * (r - 16.0), RED, 5.0)
	draw_circle(c, 9.0, INK)


func _lamp(pos: Vector2, label: String, on: bool, col: Color) -> void:
	draw_circle(pos, 19.0, Color(0.02, 0.02, 0.02))
	draw_circle(pos, 15.0, col if on else col.darkened(0.82))
	if on:
		draw_circle(pos, 23.0, Color(col, 0.18))
	draw_string(font, pos + Vector2(-70, 46), label, HORIZONTAL_ALIGNMENT_CENTER, 140, 17, Color(0.7, 0.68, 0.6))


func _draw() -> void:
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), PANEL)
	if sim == null:
		return
	var r := sz.x * 0.135
	var y := sz.y * 0.36
	var noise := sim.noise()
	_dial(Vector2(sz.x * 0.18, y), r, _needles[0], "SPEED", "0", "16", "%.1f m/s" % absf(sim.speed), 2.0)
	_dial(Vector2(sz.x * 0.5, y), r, _needles[1], "NOISE", "0", "100", "%d dB" % int(round(noise * 100.0)), 0.55)
	_dial(Vector2(sz.x * 0.82, y), r, _needles[2], "HULL", "0", "100", "%d %%" % int(sim.hull), 2.0)
	var ly := sz.y * 0.78
	_lamp(Vector2(sz.x * 0.14, ly), "LIGHTS", sim.lights, Color(1.0, 0.92, 0.7))
	_lamp(Vector2(sz.x * 0.38, ly), "SILENT", sim.silent, Color(1.0, 0.15, 0.1))
	_lamp(Vector2(sz.x * 0.62, ly), "DOCKED", not sim.docked.is_empty(), Color(0.3, 1.0, 0.5))
	_lamp(Vector2(sz.x * 0.86, ly), "FLOOD", sim.flood > 0.02, Color(0.3, 0.6, 1.0))

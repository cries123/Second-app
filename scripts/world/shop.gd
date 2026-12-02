class_name Shop
extends Node3D
## A robbable shop. Geometry is built by City; this holds the robbery logic.

signal robbery_started(shop: Shop)
signal robbed(shop: Shop, amount: int)

const RESTOCK_TIME := 210.0
const ALARM_TIME := 45.0

var def: Dictionary = {}
var register: Interactable
var cooldown := 0.0
var alarm_on := false
var alarm_left := 0.0
var alarm_delay := -1.0
var alarm_light: OmniLight3D
var alarm_mesh_mat: StandardMaterial3D
var alarm_audio: AudioStreamPlayer3D
var door_pos := Vector3.ZERO      # world position just outside the door
var register_pos := Vector3.ZERO  # world position where the player stands
var clerk_xform := Transform3D.IDENTITY
var clerk: Node = null
var _t := 0.0


func display_name() -> String:
	return def.get("name", "Shop")


func bind_register(it: Interactable) -> void:
	register = it
	it.prompt = "Rob the register"
	it.blocker = _blocker
	it.hold_time_fn = func() -> float: return float(def.get("time", 5.0)) * Game.rob_time_mult()
	it.hold_started.connect(_on_hold_started)
	it.hold_stopped.connect(_on_hold_stopped)


func _blocker() -> String:
	if cooldown > 0.0:
		return "Register is empty (restocks in %d:%02d)" % [int(cooldown) / 60, int(cooldown) % 60]
	if Game.bag_room() <= 0:
		return "Your bag is full. Stash it at the safehouse"
	return ""


func _on_hold_started(_who: Node) -> void:
	if not alarm_on and alarm_delay < 0.0:
		alarm_delay = float(def.get("alarm_delay", 1.5))
	robbery_started.emit(self)
	if clerk and clerk.has_method("panic"):
		clerk.panic()


func _on_hold_stopped(_who: Node, completed: bool) -> void:
	if not completed:
		return
	var amount := int(randf_range(def.get("loot_min", 300), def.get("loot_max", 600)) / 10.0) * 10
	var taken := Game.add_loot(amount)
	cooldown = RESTOCK_TIME
	Game.robberies += 1
	Sfx.play("cash")
	if taken < amount:
		Game.say("+%s  (bag full, left %s behind)" % [Game.money(taken), Game.money(amount - taken)], Color(0.5, 1.0, 0.6))
	else:
		Game.say("+%s from %s" % [Game.money(taken), display_name()], Color(0.5, 1.0, 0.6))
	if not alarm_on:
		_trigger_alarm()
	robbed.emit(self, taken)


func _trigger_alarm() -> void:
	alarm_on = true
	alarm_left = ALARM_TIME
	alarm_delay = -1.0
	if alarm_audio == null:
		alarm_audio = Sfx.loop_3d("alarm", self, -6.0, 70.0)
		alarm_audio.position = to_local(door_pos) + Vector3(0, 3, 0)
	alarm_audio.play()
	if Game.heat:
		Game.heat.report_crime(door_pos, float(def.get("heat", 1.0)), display_name())


func _process(delta: float) -> void:
	if not Game.is_playing():
		return
	_t += delta
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
	if alarm_delay >= 0.0 and not alarm_on:
		alarm_delay -= delta
		if alarm_delay <= 0.0:
			_trigger_alarm()
	if alarm_on:
		alarm_left -= delta
		var flash := 1.0 if fmod(_t, 0.5) < 0.25 else 0.05
		if alarm_light:
			alarm_light.light_energy = 6.0 * flash
		if alarm_mesh_mat:
			alarm_mesh_mat.emission_energy_multiplier = 9.0 * flash
		if alarm_left <= 0.0:
			stop_alarm()


func stop_alarm() -> void:
	alarm_on = false
	alarm_delay = -1.0
	if alarm_light:
		alarm_light.light_energy = 0.0
	if alarm_mesh_mat:
		alarm_mesh_mat.emission_energy_multiplier = 0.2
	if alarm_audio:
		alarm_audio.stop()

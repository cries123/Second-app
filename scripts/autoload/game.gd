extends Node
## Global game state: economy, upgrades, settings, save/load and the input map.
## Registered as the "Game" autoload.

signal cash_changed
signal upgrades_changed
signal state_changed(new_state: int)
signal toast(text: String, color: Color)
signal settings_changed

enum State { MENU, PLAYING, PAUSED, BUSTED, WON }

const DEBT_TOTAL := 25000
const BAIL_COST := 400
## Save file. A different profile can be chosen with the launch argument
## --profile=name, so two copies on one computer do not share progress.
var SAVE_PATH := "user://save.json"

const UPGRADES := {
	"hands": {"name": "Quick Hands", "desc": "Empty registers faster", "costs": [1200, 3000]},
	"bag": {"name": "Duffel Bag", "desc": "Carry more loot per run", "costs": [1500, 3500]},
	"shoes": {"name": "Running Shoes", "desc": "Sprint faster, for longer", "costs": [1000, 2800]},
	"engine": {"name": "Tuned Engine", "desc": "Faster getaway car", "costs": [2000, 4500]},
}

# Physics layers (bit values).
const L_WORLD := 1
const L_PLAYER := 2
const L_POLICE := 4
const L_VEHICLE := 8
const L_INTERACT := 16
const L_CIVILIAN := 32

var state: int = State.MENU
var bag := 0
var banked := 0
var debt_paid := 0
var total_stolen := 0
var times_busted := 0
var robberies := 0
var play_time := 0.0
var debt_cleared := false
var upgrades := {"hands": 0, "bag": 0, "shoes": 0, "engine": 0}
var settings := {"mouse_sens": 1.0, "quality": 2, "fullscreen": false, "volume": 0.8}

# Scene references, filled in by main.gd while the world is built.
var main: Node = null
var city: Node = null
var player: Node = null
var heat: Node = null
var hud: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profile="):
			var prof := a.substr(10).validate_filename()
			if prof != "":
				SAVE_PATH = "user://save_%s.json" % prof
	_setup_input()
	load_game()


func _process(delta: float) -> void:
	if state == State.PLAYING:
		play_time += delta


# ---------------------------------------------------------------- state

func set_state(s: int) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(s)


func is_playing() -> bool:
	return state == State.PLAYING


func say(text: String, color: Color = Color(1, 1, 1)) -> void:
	toast.emit(text, color)


# ---------------------------------------------------------------- economy

func debt_left() -> int:
	return maxi(0, DEBT_TOTAL - debt_paid)


func bag_capacity() -> int:
	return [3000, 6000, 12000][upgrades["bag"]]


func bag_room() -> int:
	return maxi(0, bag_capacity() - bag)


func rob_time_mult() -> float:
	return [1.0, 0.75, 0.55][upgrades["hands"]]


func sprint_speed() -> float:
	return [7.2, 7.8, 8.4][upgrades["shoes"]]


func stamina_max() -> float:
	return [6.0, 9.0, 13.0][upgrades["shoes"]]


func car_top_speed() -> float:
	return [27.0, 32.0, 38.0][upgrades["engine"]]


## Adds loot to the bag, limited by capacity. Returns the amount actually taken.
func add_loot(amount: int) -> int:
	var taken := mini(amount, bag_room())
	if taken > 0:
		bag += taken
		total_stolen += taken
		cash_changed.emit()
	return taken


## Moves everything in the bag into the stash. Returns the amount stashed.
func stash_bag() -> int:
	var amount := bag
	if amount > 0:
		banked += amount
		bag = 0
		cash_changed.emit()
		save_game()
	return amount


## Pays as much of the debt as the stash allows. Returns the amount paid.
func pay_debt() -> int:
	var amount := mini(banked, debt_left())
	if amount > 0:
		banked -= amount
		debt_paid += amount
		cash_changed.emit()
		save_game()
	return amount


func lose_bag() -> int:
	var lost := bag
	bag = 0
	cash_changed.emit()
	return lost


func charge(amount: int) -> int:
	var paid := mini(amount, banked)
	banked -= paid
	cash_changed.emit()
	return paid


func upgrade_level(id: String) -> int:
	return upgrades.get(id, 0)


func upgrade_cost(id: String) -> int:
	var costs: Array = UPGRADES[id]["costs"]
	var lvl := upgrade_level(id)
	if lvl >= costs.size():
		return -1
	return costs[lvl]


func buy_upgrade(id: String) -> bool:
	var cost := upgrade_cost(id)
	if cost < 0 or banked < cost:
		return false
	banked -= cost
	upgrades[id] = upgrade_level(id) + 1
	cash_changed.emit()
	upgrades_changed.emit()
	save_game()
	return true


# ---------------------------------------------------------------- save / load

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH) and (total_stolen > 0 or debt_paid > 0 or banked > 0)


func save_game() -> void:
	var data := {
		"version": 1,
		"banked": banked,
		"debt_paid": debt_paid,
		"total_stolen": total_stolen,
		"times_busted": times_busted,
		"robberies": robberies,
		"play_time": play_time,
		"debt_cleared": debt_cleared,
		"upgrades": upgrades,
		"settings": settings,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var d: Dictionary = parsed
	banked = int(d.get("banked", 0))
	debt_paid = int(d.get("debt_paid", 0))
	total_stolen = int(d.get("total_stolen", 0))
	times_busted = int(d.get("times_busted", 0))
	robberies = int(d.get("robberies", 0))
	play_time = float(d.get("play_time", 0.0))
	debt_cleared = bool(d.get("debt_cleared", false))
	var up: Dictionary = d.get("upgrades", {})
	for k in upgrades.keys():
		upgrades[k] = clampi(int(up.get(k, 0)), 0, (UPGRADES[k]["costs"] as Array).size())
	var st: Dictionary = d.get("settings", {})
	for k in settings.keys():
		if st.has(k):
			settings[k] = st[k]
	settings["quality"] = clampi(int(settings["quality"]), 0, 3)


func reset_progress() -> void:
	bag = 0
	banked = 0
	debt_paid = 0
	total_stolen = 0
	times_busted = 0
	robberies = 0
	play_time = 0.0
	debt_cleared = false
	for k in upgrades.keys():
		upgrades[k] = 0
	cash_changed.emit()
	upgrades_changed.emit()
	save_game()


func apply_settings() -> void:
	settings_changed.emit()
	save_game()


static func money(amount: int) -> String:
	var s := str(absi(amount))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-$" if amount < 0 else "$") + s + out


# ---------------------------------------------------------------- input

func _setup_input() -> void:
	_action("move_forward", [KEY_W, KEY_UP])
	_action("move_back", [KEY_S, KEY_DOWN])
	_action("move_left", [KEY_A, KEY_LEFT])
	_action("move_right", [KEY_D, KEY_RIGHT])
	_action("sprint", [KEY_SHIFT], [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_SHOULDER])
	_action("jump", [KEY_SPACE], [JOY_BUTTON_A])
	_action("interact", [KEY_E], [JOY_BUTTON_X])
	_action("vehicle", [KEY_F], [JOY_BUTTON_Y])
	_action("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_action("handbrake", [KEY_SPACE], [JOY_BUTTON_B])
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_action("look_left", [])
	_action("look_right", [])
	_action("look_up", [])
	_action("look_down", [])
	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)
	_action("gas", [])
	_action("brake", [])
	_axis("gas", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)


func _action(action: String, keys: Array, buttons: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	for b in buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = b
		InputMap.action_add_event(action, jb)


func _axis(action: String, axis: int, value: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)

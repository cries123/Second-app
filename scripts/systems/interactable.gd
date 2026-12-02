class_name Interactable
extends Area3D
## A spot in the world the player can use: press (hold_time 0) or hold.

signal interacted(who: Node)
signal hold_started(who: Node)
signal hold_stopped(who: Node, completed: bool)

var prompt := "Interact"
var hold_time := 0.0
var enabled := true
## Optional Callable() -> String. Return "" when usable, otherwise the reason.
var blocker: Callable = Callable()
## Optional Callable() -> float overriding hold_time at the moment of use.
var hold_time_fn: Callable = Callable()


static func create(size: Vector3, prompt_text: String, hold: float = 0.0) -> Interactable:
	var it := Interactable.new()
	it.prompt = prompt_text
	it.hold_time = hold
	it.collision_layer = Game.L_INTERACT
	it.collision_mask = 0
	it.monitoring = false
	it.monitorable = true
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	it.add_child(cs)
	return it


func block_reason() -> String:
	if not enabled:
		return "Unavailable"
	if blocker.is_valid():
		return str(blocker.call())
	return ""


func current_hold_time() -> float:
	if hold_time_fn.is_valid():
		return float(hold_time_fn.call())
	return hold_time

class_name PlayerFP
extends CharacterBody3D
## First-person crew member walking around inside the submarine.

const WALK := 2.7
const RUN := 4.3
const EYE := 1.62
const GRAVITY := 12.0

var cam: Camera3D
var yaw := 0.0
var pitch := 0.0
var frozen := false          # true while seated at a station
var wade := 0.0              # 0..1 how deep the flood water is around us
var step_t := 0.0
var _bob := 0.0
var roll := 0.0              # cosmetic lean fed in from the boat's motion


func _ready() -> void:
	collision_layer = Game.L_PLAYER
	collision_mask = Game.L_WORLD
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 72.0
	cam.near = 0.04
	cam.far = 500.0
	add_child(cam)
	cam.current = true


func _unhandled_input(event: InputEvent) -> void:
	if frozen or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := 0.0022 * float(Game.settings.get("mouse_sens", 1.0))
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens, -1.45, 1.45)


func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector3.ZERO
		return
	# Gamepad look.
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.length() > 0.05:
		yaw -= look.x * 2.4 * delta
		pitch = clampf(pitch - look.y * 1.8 * delta, -1.45, 1.45)
	rotation.y = yaw
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	dir.y = 0.0
	var top := (RUN if Input.is_action_pressed("sprint") else WALK) * lerpf(1.0, 0.45, wade)
	var want := dir.normalized() * top * minf(1.0, input.length())
	velocity.x = move_toward(velocity.x, want.x, 22.0 * delta)
	velocity.z = move_toward(velocity.z, want.z, 22.0 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()

	# Footsteps and head bob.
	var planar := Vector2(velocity.x, velocity.z).length()
	if planar > 0.4 and is_on_floor():
		step_t += planar * delta
		_bob += planar * delta * 3.2
		if step_t > 1.5:
			step_t = 0.0
			Sfx.play("step", -14.0 if wade < 0.1 else -8.0, randf_range(0.85, 1.1) * (0.7 if wade > 0.1 else 1.0))
	cam.position.y = EYE + sin(_bob) * 0.022
	cam.rotation = Vector3(pitch, 0.0, roll)


func look_dir() -> Vector3:
	return -cam.global_transform.basis.z


func eye_pos() -> Vector3:
	return cam.global_position

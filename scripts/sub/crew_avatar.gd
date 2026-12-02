class_name CrewAvatar
extends Node3D
## Another player seen inside the boat: a character model that follows the
## position, facing and activity their copy of the game reports.

const MODELS: Array[String] = [
	"res://assets/characters/player.glb",
	"res://assets/characters/civ_3.glb",
	"res://assets/characters/civ_4.glb",
	"res://assets/characters/civ_1.glb",
]
## Activity codes sent over the network.
enum Act { IDLE, WALK, RUN, HELM, WORK }

var body: Humanoid
var label: Label3D
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var act: int = Act.IDLE
var _snapped := false


static func create(index: int, crew_name: String) -> CrewAvatar:
	var a := CrewAvatar.new()
	a.body = Humanoid.create(MODELS[index % MODELS.size()])
	a.add_child(a.body)
	# Crew are seen in their dive suits: faces stay hidden, lamps off aboard.
	DiverSuit.dress(a.body, false)
	a.label = Label3D.new()
	a.label.text = crew_name
	a.label.font_size = 40
	a.label.pixel_size = 0.0028
	a.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	a.label.modulate = Color(0.6, 1.0, 0.9, 0.9)
	a.label.outline_size = 8
	a.label.position = Vector3(0, 2.18, 0)
	a.add_child(a.label)
	return a


func set_pose(pos: Vector3, yaw: float, activity: int) -> void:
	target_pos = pos
	target_yaw = yaw
	act = activity
	if not _snapped:
		_snapped = true
		position = pos
		rotation.y = yaw + PI


func _process(delta: float) -> void:
	position = position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	# Characters are authored facing +Z; players look down -Z.
	rotation.y = lerp_angle(rotation.y, target_yaw + PI, clampf(delta * 12.0, 0.0, 1.0))
	match act:
		Act.WALK:
			body.play("walk")
		Act.RUN:
			body.play("jog")
		Act.HELM:
			body.play("drive")
		Act.WORK:
			body.play("interact")
		_:
			body.play("idle")

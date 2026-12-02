class_name Humanoid
extends Node3D
## Visual humanoid: loads a character model and plays shared animations.
## All characters use the same CC0 skeleton, so one animation library
## (built once from the clips in assets/animations) drives every model.

const ANIM_DIR := "res://assets/animations/"
## logical name -> [file, looping]
const ANIMS := {
	"idle": ["idle_a", true],
	"idle_subtle": ["idle_subtle", true],
	"walk": ["walk", true],
	"walk_relaxed": ["walk_relaxed", true],
	"walk_formal": ["walk_formal", true],
	"walk_female": ["walk_female", true],
	"texting": ["texting_walk", true],
	"jog": ["jog", true],
	"sprint": ["sprint", true],
	"run_female": ["run_female", true],
	"sneak": ["run_stealth", true],
	"crouch": ["crouch_idle", true],
	"crouch_walk": ["crouch_walk", true],
	"air": ["jump_air", true],
	"interact": ["interact", true],
	"pickup": ["pickup_table", true],
	"talk": ["idle_talking", true],
	"fold": ["idle_foldarms", true],
	"listen": ["idle_listening", true],
	"phone": ["idle_talkingphone", true],
	"aim": ["pistol_idle_aim", true],
	"aim_walk": ["pistol_walk", true],
	"drive": ["driving", true],
	"tired": ["tired_hunched", true],
	"kneel": ["kneel", false],
	"knockback": ["hit_knockback", false],
	"victory": ["victory", false],
	"salute": ["salute", false],
}

static var _library: AnimationLibrary = null

var model: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var current := ""


static func library() -> AnimationLibrary:
	if _library != null:
		return _library
	_library = AnimationLibrary.new()
	for key in ANIMS.keys():
		var path: String = ANIM_DIR + ANIMS[key][0] + ".glb"
		if not ResourceLoader.exists(path):
			push_warning("Humanoid: missing animation " + path)
			continue
		var scene: PackedScene = load(path)
		var inst := scene.instantiate()
		var players := inst.find_children("*", "AnimationPlayer", true, false)
		if players.size() > 0:
			var ap := players[0] as AnimationPlayer
			var names := ap.get_animation_list()
			if names.size() > 0:
				var a: Animation = ap.get_animation(names[0]).duplicate()
				a.loop_mode = Animation.LOOP_LINEAR if ANIMS[key][1] else Animation.LOOP_NONE
				_library.add_animation(key, a)
		inst.free()
	return _library


static func create(model_path: String) -> Humanoid:
	var h := Humanoid.new()
	h.setup(model_path)
	return h


func setup(model_path: String) -> void:
	var scene: PackedScene = load(model_path)
	model = scene.instantiate() as Node3D
	add_child(model)
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		skeleton = skels[0]
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.add_animation_library("", library())
	anim.playback_default_blend_time = 0.2
	play("idle")


func play(anim_name: String, speed: float = 1.0, blend: float = 0.2) -> void:
	if anim == null or not anim.has_animation(anim_name):
		return
	anim.speed_scale = speed
	if current == anim_name and anim.is_playing():
		return
	current = anim_name
	anim.play(anim_name, blend)


## Jumps the current animation to a pose (for still shots / desync).
func seek(t: float) -> void:
	if anim and anim.is_playing():
		anim.seek(fmod(t, anim.current_animation_length), true)


## Characters are authored facing +Z.
func face(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(dir.x, dir.z)

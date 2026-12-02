extends SceneTree
## Dev tool: prints the character skeleton's bones with rest positions.
## Run: godot --headless --path . -s tools/print_bones.gd

func _init() -> void:
	var scene: PackedScene = load("res://assets/characters/player.glb")
	var inst := scene.instantiate()
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	for i in sk.get_bone_count():
		var p := sk.get_bone_global_rest(i).origin
		print("%2d %-18s parent=%-16s pos=(%.2f, %.2f, %.2f)" % [i, sk.get_bone_name(i), (sk.get_bone_name(sk.get_bone_parent(i)) if sk.get_bone_parent(i) >= 0 else "-"), p.x, p.y, p.z])
	inst.free()
	quit()

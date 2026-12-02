extends SceneTree
## Dev tool: checks that a model exported from Blender kept the original
## skeleton's rest pose, so the shared animations still fit it.
## Run: godot --headless --path . -s tools/compare_skeletons.gd -- /abs/path/to/model.glb

func _skeleton_of(n: Node) -> Skeleton3D:
	return n.find_children("*", "Skeleton3D", true, false)[0]

func _init() -> void:
	var other_path := ""
	for a in OS.get_cmdline_user_args():
		other_path = a
	var ref_scene: PackedScene = load("res://assets/characters/player.glb")
	var ref := ref_scene.instantiate()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(other_path, state) != OK:
		print("could not read ", other_path)
		quit(1)
		return
	var other := doc.generate_scene(state)
	var a := _skeleton_of(ref)
	var b := _skeleton_of(other)
	print("bones ", a.get_bone_count(), " vs ", b.get_bone_count(), "  skeleton path: ", other.get_path_to(b))
	var worst_pos := 0.0
	var worst_rot := 0.0
	var missing := 0
	for i in a.get_bone_count():
		var j := b.find_bone(a.get_bone_name(i))
		if j < 0:
			missing += 1
			continue
		var ra := a.get_bone_rest(i)
		var rb := b.get_bone_rest(j)
		worst_pos = maxf(worst_pos, ra.origin.distance_to(rb.origin))
		worst_rot = maxf(worst_rot, ra.basis.get_rotation_quaternion().angle_to(rb.basis.get_rotation_quaternion()))
	print("missing bones: ", missing, "  worst rest offset: %.4f m  worst rest rotation: %.3f deg" % [worst_pos, rad_to_deg(worst_rot)])
	ref.free()
	other.free()
	quit()

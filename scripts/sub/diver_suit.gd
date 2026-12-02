class_name DiverSuit
extends RefCounted
## The heavy dive suit: one skinned model on the shared character skeleton
## (built by tools/make_dive_suit.py), so it walks, works and sits with every
## existing animation. The face is never visible.

const MODEL := "res://assets/characters/diver.glb"
## Lamp lens centres in the model's rest pose (the suit faces +Z).
const LAMPS: Array[Vector3] = [Vector3(-0.3, 1.69, 0.07), Vector3(0.3, 1.69, 0.07)]


## Returns {"body": Humanoid, "lamps": Array[SpotLight3D], "lens": StandardMaterial3D}.
## The caller adds `body` to the scene.
static func spawn(lamps_on: bool = false) -> Dictionary:
	var h := Humanoid.create(MODEL)
	var lens := _own_lens(h)
	if lens != null:
		lens.emission_enabled = true
		lens.emission = Color(1.0, 0.94, 0.78)
		lens.emission_energy_multiplier = 9.0 if lamps_on else 0.05
	var lamps: Array[SpotLight3D] = []
	var sk := h.skeleton
	var bone := sk.find_bone("spine_03") if sk != null else -1
	if bone >= 0:
		var hold := BoneAttachment3D.new()
		hold.bone_name = "spine_03"
		sk.add_child(hold)
		var rest := sk.get_bone_global_rest(bone)
		for at in LAMPS:
			var spot := SpotLight3D.new()
			spot.light_color = Color(1.0, 0.93, 0.78)
			spot.light_energy = 5.0
			spot.spot_range = 16.0
			spot.spot_angle = 30.0
			spot.shadow_enabled = false
			spot.light_volumetric_fog_energy = 2.2
			spot.visible = lamps_on
			# Spot lights shine down their -Z; the suit faces +Z.
			spot.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.UP, PI), at)
			hold.add_child(spot)
			lamps.append(spot)
	return {"body": h, "lamps": lamps, "lens": lens}


## Gives this suit its own copy of the lamp-lens material, so one diver's
## lamps can be lit without lighting everyone's.
static func _own_lens(h: Humanoid) -> StandardMaterial3D:
	for node in h.model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m != null and m.resource_name == "lens":
				var own := m.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(s, own)
				return own
	return null

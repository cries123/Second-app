extends Node3D
## Dev tool: renders every Poly Haven model in a grid and prints its node
## tree and size, so props can be picked and placed by name.
## Run: godot --path . res://tools/catalog.tscn

const DIR := "res://assets/polyhaven/models/"
var frames := 0


func _aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var box := mi.global_transform * mi.get_aabb()
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.32, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var names: Array[String] = []
	for d in DirAccess.get_directories_at(DIR):
		names.append(d)
	names.sort()
	var cols := 8
	var i := 0
	for nm in names:
		var path := DIR + nm + "/" + nm + ".gltf"
		if not ResourceLoader.exists(path):
			print("MISSING ", path)
			continue
		var scene: PackedScene = load(path)
		var inst := scene.instantiate() as Node3D
		add_child(inst)
		var box := _aabb_of(inst)
		var kids: Array[String] = []
		for c in inst.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			var b := mi.global_transform * mi.get_aabb()
			kids.append("%s(%.2fx%.2fx%.2f @%.1f,%.1f,%.1f)" % [mi.name, b.size.x, b.size.y, b.size.z, b.get_center().x, b.get_center().y, b.get_center().z])
		print("%s size=%.2fx%.2fx%.2f min=(%.2f,%.2f,%.2f) meshes=%d" % [nm, box.size.x, box.size.y, box.size.z, box.position.x, box.position.y, box.position.z, kids.size()])
		if kids.size() > 1:
			print("    ", ", ".join(kids))
		var cx := (i % cols) * 4.0
		var cz := int(i / cols) * 5.0
		var s := minf(1.0, 3.0 / maxf(box.size.x, maxf(box.size.y, box.size.z)))
		inst.scale = Vector3(s, s, s)
		inst.position = Vector3(cx, 0, cz) - Vector3(box.get_center().x, box.position.y, box.get_center().z) * s
		var lbl := Label3D.new()
		lbl.text = nm
		lbl.font_size = 40
		lbl.position = Vector3(cx, 0.05, cz + 2.0)
		lbl.rotation_degrees = Vector3(-90, 0, 0)
		add_child(lbl)
		i += 1
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 24.0
	cam.position = Vector3(14, 20, 8.5 + 14)
	cam.rotation_degrees = Vector3(-55, 0, 0)
	add_child(cam)


func _process(_d: float) -> void:
	frames += 1
	if frames == 6:
		get_viewport().get_texture().get_image().save_png("user://catalog.png")
		print("saved ", ProjectSettings.globalize_path("user://catalog.png"))
		get_tree().quit()

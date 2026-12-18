extends Node3D
## 选模型用：把一批 GLB（工程外的目录）同灯光同取景渲成图。cand.tscn -- --dir=<目录> --out=<目录> [--only=a,b] [--anims]
func _ready() -> void:
	var dir := ""
	var out := ""
	var only := ""
	var anims := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dir="): dir = a.substr(6)
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7)
		if a == "--anims": anims = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.36, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.9)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 28, 0)
	sun.light_energy = 1.1
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 28.0
	add_child(cam)
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".glb") or (only != "" and not only.split(",").has(f.get_basename())):
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(dir + "/" + f, st) != OK:
			print("[cand] 读不了 ", f)
			continue
		var n: Node3D = doc.generate_scene(st)
		add_child(n)
		var ap: AnimationPlayer = null
		for c: Node in n.find_children("*", "AnimationPlayer", true, false):
			ap = c
		var names: Array = Array(ap.get_animation_list()) if ap != null else []
		var shots: Array = [["idle", "", 0.4]]
		for k: String in names:
			if k.contains("100100"):
				shots[0][1] = k
		if anims:
			shots = []
			for k: String in names:
				for u: float in [0.2, 0.5, 0.8]:
					shots.append([k.get_slice("_", k.get_slice_count("_") - 1), k, u])
		var box := AABB()
		var first := true
		for s: Array in shots:
			if ap != null and s[1] != "":
				ap.play(s[1])
				ap.seek(ap.get_animation(s[1]).length * float(s[2]), true)
				ap.pause()
			await get_tree().process_frame
			await get_tree().process_frame
			if first:
				first = false
				for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
					var b := _skinned(mi)
					box = b if box.size == Vector3.ZERO else box.merge(b)
			var c := box.get_center()
			var r := maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.8) * 0.5 * (1.5 if anims else 1.08)
			for v in ([0] if anims else [0, 1]):
				var d := Vector3(sin([3.55, 4.6][v]), 0.12, cos([3.55, 4.6][v])).normalized()
				cam.look_at_from_position(c + d * r / tan(deg_to_rad(14.0)), c, Vector3.UP)
				await get_tree().process_frame
				await get_tree().process_frame
				var img := get_viewport().get_texture().get_image()
				img.save_jpg("%s/%s_%s_%d.jpg" % [out, f.get_basename(), str(s[0]), int(float(s[2]) * 10.0) if anims else v], 0.9)
		print("[cand] ", f, " ", box, " ", names.size())
		n.queue_free()
	get_tree().quit()


func _skinned(mi: MeshInstance3D) -> AABB:
	var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if sk == null or mi.skin == null:
		return mi.global_transform * mi.get_aabb()
	var out := AABB()
	var ok := false
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(i))
		if b < 0:
			continue
		var p := sk.global_transform * sk.get_bone_global_pose(b).origin
		out = out.expand(p) if ok else AABB(p, Vector3.ZERO)
		ok = true
	return out.grow(maxf(out.size.y, 0.2) * 0.08)

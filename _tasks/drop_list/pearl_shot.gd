extends SceneTree
## 地上掉落的丹丸（pearl.glb，按品阶染色，同 raid_pickup.gd）排一排拍一张
const Data := preload("res://scripts/raid_data.gd")
var out := ""
func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
	await process_frame
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.12, 0.12, 0.14)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.9, 5.2)
	cam.look_at_from_position(cam.position, Vector3(0, 0.3, 0))
	cam.fov = 40
	root.add_child(cam)
	cam.make_current.call_deferred()
	const Models := preload("res://scripts/creature_model.gd")
	for t in 5:
		var box := Node3D.new()
		root.add_child(box)
		box.position = Vector3((t - 2) * 1.0, 0, 0)
		var info: Dictionary = Models.place("pearl", box, false)
		var r: Node3D = info["root"]
		var bb: AABB = info["aabb"]
		var k := 0.7 / maxf(maxf(bb.size.x, bb.size.y), bb.size.z)
		r.scale = Vector3.ONE * k
		var c := bb.get_center()
		r.position = Vector3(-c.x * k, -bb.position.y * k, -c.z * k)
		var col: Color = Data.TIER_COLORS[t]
		var pm := StandardMaterial3D.new()
		pm.albedo_color = col.lerp(Color.WHITE, 0.25)
		pm.roughness = 0.3
		pm.emission_enabled = true
		pm.emission = col
		pm.emission_energy_multiplier = 0.7
		for mi: MeshInstance3D in info["meshes"]:
			mi.material_override = pm
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	quit()

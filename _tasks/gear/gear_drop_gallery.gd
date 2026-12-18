extends Node3D
## 2026-12-10 装备地面掉落小样（EQ-02）：五个部位 × 五种品质，按游戏里真实的地面造型（raid_pickup.gd）排开拍一张。
## 用法：godot --path . --resolution 1600x900 res://_tasks/gear/gear_drop_gallery.tscn [--rendering-method gl_compatibility] -- [--tag=web]
## 出图 _shots/preview/gear_drops[_<tag>].jpg。不读写存档、不进关卡。故意不写 class_name。

const Pickup := preload("res://scripts/raid_pickup.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const GD := preload("res://scripts/gear/gear_defs.gd")
const SP := 2.7

var _font: SystemFont


func _ready() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans SC"])
	Vfx.font = _font
	_run.call_deferred()


func _run() -> void:
	var tag := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = "_" + a.trim_prefix("--tag=")
	var we := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.35, 0.6, 0.95)
	ps.sky_horizon_color = Color(0.75, 0.85, 0.95)
	ps.ground_horizon_color = Color(0.75, 0.85, 0.95)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.37, 0.41)      # 柏油路那种灰（涩谷街面）
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	var r := RandomNumberGenerator.new()
	r.seed = 1210
	var x0 := -2.0 * SP
	var z0 := -2.0 * SP
	for si in 5:
		var sl: String = GD.SLOTS[si]
		for q in 5:
			var it := Gear.make(q, sl, "" if q < GD.SET_MIN_Q else str(GD.SET_IDS[(si + q) % GD.SET_IDS.size()]), 10, false, r)
			var pk := Pickup.new()
			pk.item = it
			pk.grace = 999.0
			add_child(pk)
			pk.position = Vector3(x0 + float(q) * SP, 0.0, z0 + float(si) * SP)
		_label(str(GD.SLOT_NAMES[sl]), Vector3(x0 - SP * 0.75, 0.3, z0 + float(si) * SP), Color.WHITE)
	for q in 5:
		_label(str(GD.Q_NAMES[q]), Vector3(x0 + float(q) * SP, 0.3, z0 - SP * 0.7), Color(1, 1, 1))
	var cam := Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	cam.position = Vector3(0.0, 11.5, 12.5)
	cam.look_at(Vector3(0.0, 0.0, 0.6), Vector3.UP)
	cam.current = true
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.save_jpg("res://_shots/preview/gear_drops%s.jpg" % tag, 0.88)
	print("[gear-drops] 出图 _shots/preview/gear_drops%s.jpg" % tag)
	get_tree().quit()


func _label(t: String, p: Vector3, c: Color) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = _font
	l.font_size = 64
	l.pixel_size = 0.006
	l.outline_size = 14
	l.outline_modulate = Color(0.05, 0.06, 0.1)
	l.modulate = c
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = p
	add_child(l)

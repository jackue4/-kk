extends Node3D
## 2026-12-14 掉落物光柱 / 法阵圈 / 撤离传送阵的光效小样。
## 后排：一排真实的地面掉落（raid_pickup.gd）—— 稀有 / 史诗 / 传说的单件、传承碎片、储物袋、Boss 遗藏，
##   最左边立一根「老光柱 + 老法阵圈」（改之前的样子）对照。前排：不立光柱的（普通 / 精良 / 传承材料），只看法阵圈。
## 右边 70 米外：两座传送阵（raid_manager._build_extract 的阵台 + 石柱照搭），左老右新（scripts/extract_fx.gd）。
## 机位：near mid close foot top far dark（光柱）· ring ring_low（法阵圈）· gate gate_in gate_top gate_far（传送阵）。--only=gate 只拍名字以它开头的。
## 左边 70 米外：拾取光效（scripts/loot_orb.gd）—— 一根柱子当主角，五个品阶各从几米外飞进去，慢放连拍 12 张 orb_0 … orb_11。
## 用法（隐藏窗口；网页档在场景名前加 --rendering-method gl_compatibility，用户参数加 --tag=web）：
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/loot_beam --resolution 1280x720 res://_tasks/loot_beam/lab.tscn -- [--tag=名] [--lite]
## 出图 _shots/preview/loot_beam[_<tag>]_<机位>.jpg。不读写存档、不进关卡。故意不写 class_name。

const Pickup := preload("res://scripts/raid_pickup.gd")
const Items := preload("res://scripts/raid_items.gd")
const Data := preload("res://scripts/raid_data.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const ExtractFx := preload("res://scripts/extract_fx.gd")
const OLD_RING := preload("res://shaders/mob_ring.gdshader")
const LootOrb := preload("res://scripts/loot_orb.gd")
const ORB_X := -70.0
const SP := 3.4
const GATE_X := 70.0
const GATE_R := 6.0

var _font: SystemFont
var _tag := ""
var _only := ""


func _ready() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans SC"])
	Vfx.font = _font
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = "_" + a.trim_prefix("--tag=")
		elif a.begins_with("--only="):
			_only = a.trim_prefix("--only=")
		elif a == "--lite":
			Vfx.lite = true
	_run.call_deferred()


func _run() -> void:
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
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.37, 0.41)
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)
	# 右半边背后一堵深色的楼（看暗背景上的样子），左半边背后是天
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(SP * 3.6, 22.0, 2.0)
	wall.mesh = bm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.13, 0.14, 0.2)
	wm.roughness = 1.0
	wall.material_override = wm
	wall.position = Vector3(SP * 2.2, 11.0, -7.0)
	add_child(wall)

	var rows: Array = [
		["稀有", Items.gear(2, 0), [], ""],
		["史诗", Items.gear(3, 1), [], ""],
		["传说", Items.gear(4, 2), [], ""],
		["地阶碎片", InhDefs.shard_item(3, 1), [], ""],
		["储物袋", {}, [Items.gear(2, 1)], "韩立的储物袋"],
		["Boss 遗藏", {}, [Items.gear(4, 0)], "Boss 遗藏"],
	]
	var x0 := -float(rows.size()) * 0.5 * SP + SP
	_old_beam(Data.TIER_COLORS[4], Vector3(x0 - SP, 0.0, 0.0), 0.22, 9.0, 0.35)
	_old_ring(Data.TIER_COLORS[4], Vector3(x0 - SP, 0.1, 0.0))
	_label("老光柱 / 老圈", Vector3(x0 - SP, 0.25, 1.6))
	# 前排：不立光柱的，只看圈
	var low: Array = [["普通", Items.gear(0, 0)], ["精良", Items.gear(1, 1)], ["灵晶", InhDefs.mat_item("lingjing", 1)], ["兽骨", InhDefs.mat_item("shougu", 1)]]
	for i in low.size():
		var lr: Array = low[i]
		var lp := Pickup.new()
		lp.item = lr[1]
		lp.grace = 999.0
		add_child(lp)
		lp.position = Vector3(x0 + float(i) * SP, 0.0, 4.6)
		_label(str(lr[0]), Vector3(x0 + float(i) * SP, 0.25, 6.2))
	# 传送阵：左老右新
	_gate(Vector3(GATE_X - 9.0, 0.0, 0.0), Color(0.4, 0.95, 1.0), false)
	_gate(Vector3(GATE_X + 9.0, 0.0, 0.0), Color(0.4, 0.95, 1.0), true)
	_gate(Vector3(GATE_X + 9.0, 0.0, -40.0), Color(1.0, 0.82, 0.35), true)
	_gate(Vector3(GATE_X + 30.0, 0.0, -40.0), Color(1.0, 0.5, 0.4), true)
	_gate(Vector3(GATE_X - 12.0, 0.0, -40.0), Color(0.85, 0.55, 1.0), true)
	for i in rows.size():
		var r: Array = rows[i]
		var pk := Pickup.new()
		pk.item = r[1]
		pk.items = r[2]
		pk.title = str(r[3])
		pk.grace = 999.0
		add_child(pk)
		pk.position = Vector3(x0 + float(i) * SP, 0.0, 0.0)
		_label(str(r[0]), Vector3(x0 + float(i) * SP, 0.25, 1.6))
	var cx := x0 + float(rows.size() - 2) * 0.5 * SP
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	for i in 50:
		await get_tree().process_frame
	# [名字, 机位, 看向]
	var views: Array = [
		["near", Vector3(cx - 2.0, 1.7, 9.0), Vector3(cx - 2.0, 2.6, 0.0)],
		["mid", Vector3(cx, 2.2, 21.0), Vector3(cx, 6.0, 0.0)],
		["close", Vector3(x0 + SP * 2.0 + 1.2, 1.5, 4.2), Vector3(x0 + SP * 2.0, 1.9, 0.0)],
		["foot", Vector3(x0 + SP * 1.5, 2.6, 5.5), Vector3(x0 + SP * 1.5, 0.6, 0.0)],
		["top", Vector3(cx, 13.0, 10.0), Vector3(cx, 0.0, 0.0)],
		["far", Vector3(cx + 6.0, 3.0, 75.0), Vector3(cx, 6.0, 0.0)],
		["dark", Vector3(x0 + SP * 4.0, 1.8, 10.0), Vector3(x0 + SP * 4.0, 4.5, 0.0)],
		["ring", Vector3(cx - 3.0, 6.5, 11.5), Vector3(cx - 3.0, 0.0, 2.2)],
		["ring_low", Vector3(x0 + SP * 1.5, 2.4, 9.6), Vector3(x0 + SP * 1.5, 0.3, 2.0)],
		["ring_close", Vector3(x0 + SP * 2.5, 2.2, 3.4), Vector3(x0 + SP * 2.5, 0.1, 0.0)],
		["ring_chest", Vector3(x0 + SP * 4.6, 3.0, 5.0), Vector3(x0 + SP * 4.6, 0.1, 0.0)],
		["gate", Vector3(GATE_X, 3.2, 24.0), Vector3(GATE_X, 5.0, 0.0)],
		["gate_new", Vector3(GATE_X + 9.0, 3.4, 15.0), Vector3(GATE_X + 9.0, 2.2, 0.0)],
		["gate_in", Vector3(GATE_X + 9.0, 2.6, 7.5), Vector3(GATE_X + 9.0, 3.6, -3.0)],
		["gate_top", Vector3(GATE_X + 9.0, 15.0, 9.0), Vector3(GATE_X + 9.0, 0.0, 0.0)],
		["gate_far", Vector3(GATE_X - 30.0, 6.0, 260.0), Vector3(GATE_X, 60.0, 0.0)],
		["gate_kinds", Vector3(GATE_X + 9.0, 5.0, -8.0), Vector3(GATE_X + 9.0, 5.0, -40.0)],
	]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	for v: Array in views:
		if _only != "" and not str(v[0]).begins_with(_only):
			continue
		cam.position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for i in 14:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "res://_shots/preview/loot_beam%s_%s.jpg" % [_tag, str(v[0])]
		img.save_jpg(path, 0.9)
		print("[loot-beam] 出图 ", path)
	if _only == "" or _only.begins_with("orb"):
		await _orb_shots(cam)
	get_tree().quit()


## 拾取光效连拍：柱子当主角，五个品阶从不同方向飞进去；时间放慢到三成拍 12 张
func _orb_shots(cam: Camera3D) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		Vfx.root = self
	var dummy := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.45
	cm.height = 1.8
	dummy.mesh = cm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.8, 0.9)
	dummy.material_override = dm
	add_child(dummy)
	dummy.position = Vector3(ORB_X, 0.9, 0.0)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(7.0, 8.0, 1.0)
	back.mesh = bm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.13, 0.14, 0.2)
	back.material_override = wm
	add_child(back)
	back.position = Vector3(ORB_X + 4.0, 4.0, -5.0)
	var orbs: Node = LootOrb.new()
	orbs.set("player", dummy)
	add_child(orbs)
	cam.position = Vector3(ORB_X, 2.4, 9.5)
	cam.look_at(Vector3(ORB_X, 1.5, 0.0), Vector3.UP)
	for i in 6:
		await get_tree().process_frame
	Engine.time_scale = 0.3
	var from: Array = [Vector3(-4.6, 0.6, 0.5), Vector3(-2.2, 0.6, 2.2), Vector3(1.6, 0.6, 2.6), Vector3(3.6, 0.6, 0.4), Vector3(5.0, 0.6, -1.5)]
	for t in 5:
		orbs.call("launch", Vector3(ORB_X, 0.0, 0.0) + from[t], Data.TIER_COLORS[t], {"name": "x"}, t)
	for n in 12:
		for i in 8 if n > 0 else 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "res://_shots/preview/loot_beam%s_orb_%d.jpg" % [_tag, n]
		img.save_jpg(path, 0.9)
		print("[loot-beam] 出图 ", path)
	# 入体那一下单独看：等上面五个都到了，再放一个史诗的，从它到胸口那一刻起按游戏时间拍 4 张 orb_in_0 … 3
	while int(orbs.call("pending")) > 0:
		await get_tree().process_frame
	await _wait_game(0.5)
	orbs.call("launch", Vector3(ORB_X + 3.6, 0.6, 0.4), Data.TIER_COLORS[3], {"name": "x"}, 3)
	while int(orbs.call("pending")) > 0:
		await get_tree().process_frame
	var gaps: Array = [0.03, 0.07, 0.08, 0.09]
	for n2 in gaps.size():
		await _wait_game(float(gaps[n2]))
		await RenderingServer.frame_post_draw
		var img2 := get_viewport().get_texture().get_image()
		var path2 := "res://_shots/preview/loot_beam%s_orb_in_%d.jpg" % [_tag, n2]
		img2.save_jpg(path2, 0.9)
		print("[loot-beam] 出图 ", path2)
	Engine.time_scale = 1.0


## 等这么多「游戏时间」（慢放时帧间隔是缩过的）
func _wait_game(sec: float) -> void:
	var acc := 0.0
	while acc < sec:
		await get_tree().process_frame
		acc += get_process_delta_time()


## 改之前的光柱：十字两片纯色加色面片（对照用）
func _old_beam(col: Color, p: Vector3, w: float, h: float, alpha: float) -> void:
	for i in 2:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(w, h)
		q.mesh = qm
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		lm.cull_mode = BaseMaterial3D.CULL_DISABLED
		lm.albedo_color = Color(col.r, col.g, col.b, alpha)
		lm.disable_fog = true
		q.material_override = lm
		q.position = p + Vector3(0.0, h * 0.5, 0.0)
		q.rotation.y = PI * 0.5 * float(i)
		add_child(q)


## 改之前的法阵圈（mob_ring.gdshader，单件那一档；对照用）
func _old_ring(col: Color, p: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var rp := PlaneMesh.new()
	rp.size = Vector2(2.18, 2.18)
	ring.mesh = rp
	var rm := ShaderMaterial.new()
	rm.shader = OLD_RING
	rm.set_shader_parameter("tint", col)
	rm.set_shader_parameter("power", 0.7)
	rm.set_shader_parameter("spokes", 0.0)
	ring.material_override = rm
	ring.position = p
	add_child(ring)


## 一座亮着的撤离传送阵（阵台 + 六根石柱照 raid_manager._build_extract 搭）。fresh = 新光效（extract_fx.gd）；否则改之前的样子
func _gate(pos: Vector3, col: Color, fresh: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.6, 0.62, 0.66)
	stone.roughness = 0.9
	var base := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = GATE_R
	cm.bottom_radius = GATE_R + 0.6
	cm.height = 0.5
	cm.radial_segments = 16
	base.mesh = cm
	base.material_override = stone
	base.position.y = 0.1
	root.add_child(base)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var pm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 5.0, 0.9)
		pm.mesh = bm
		pm.material_override = stone
		pm.position = Vector3(cos(a), 0.0, sin(a)) * (GATE_R - 0.6) + Vector3(0.0, 2.5, 0.0)
		pm.rotation = Vector3(0.0, -a, 0.0)
		root.add_child(pm)
	if fresh:
		root.add_child(ExtractFx.build(col, GATE_R, 0.36, Vfx.lite))
	else:
		_old_beam(col, pos, 3.0, 220.0, 0.5)
		var glow := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = GATE_R - 1.2
		gm.bottom_radius = GATE_R - 1.2
		gm.height = 0.08
		gm.radial_segments = 16
		glow.mesh = gm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col.darkened(0.35)
		glow.material_override = m
		glow.position.y = 0.4
		root.add_child(glow)


func _label(t: String, p: Vector3) -> void:
	var l := Label3D.new()
	l.text = t
	l.font = _font
	l.font_size = 48
	l.pixel_size = 0.006
	l.outline_size = 12
	l.outline_modulate = Color(0.05, 0.06, 0.1)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = p
	add_child(l)

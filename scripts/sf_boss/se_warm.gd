extends Node
## SF-BOSS 进图预编：网页 / 手机（兼容渲染器）每种材质第一次画到才现编着色器，攒在一起就是转阶段那一下卡一秒。
## 进图的黑幕里把这一场要用的各画一帧：画的是小到看不见的样本（天裂 / 虚空 / 火眼用真节点、参数停在「还没出来」，黑幕先撤了也看不见）。
## 桥面剖开用的材质（se_deck 的 _cut_mats）要等桥块搭完才有，走近断口时再一帧画一个。照 city_boss/cb_director.gd 的做法。故意不写 class_name。

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const Rift := preload("res://scripts/sf_boss/se_rift.gd")
const Void := preload("res://scripts/sf_boss/se_void.gd")
const Gate := preload("res://scripts/sf_boss/se_gate.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")

var deck: Node3D = null
var mobile := false
var done := 0
var _box: Node3D = null


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_run()


func _exit_tree() -> void:
	if is_instance_valid(_box):
		_box.queue_free()


func _run() -> void:
	var nv := Fx.Nv
	var todo: Array[Callable] = []
	var quad := nv.quad2()
	for sh: Shader in [Fx.SH_RAY, Fx.SH_ORB]:
		todo.append(func() -> void: _draw(Fx.tube() if sh == Fx.SH_RAY else quad, Fx.mat(sh)))
	for sh: Shader in [Fx.SH_IRIS, Fx.SH_LANE, Fx.SH_HALO, Deck.SH_CRACK]:
		todo.append(func() -> void: _draw(quad, Fx.mat(sh)))
	for sh: Shader in [nv.SH_FLARE, nv.SH_RING, nv.SH_SIGIL, nv.SH_WARN, nv.SH_CRACK, nv.SH_BURN, nv.SH_LINE, nv.SH_LIGHT]:
		todo.append(func() -> void: _draw(quad, nv.mat(sh)))
	for sh: Shader in [nv.SH_WALL, nv.SH_BEAM]:
		todo.append(func() -> void: _draw(nv.tube(), nv.mat(sh)))
	todo.append(func() -> void: _draw(nv.sphere(), nv.mat(nv.SH_SHELL)))
	todo.append(func() -> void: _draw(nv.arc_mesh(1.0), nv.mat(nv.SH_SLASH)))
	todo.append(_parts)
	todo.append(func() -> void: _sky(0))
	todo.append(func() -> void: _sky(1))
	todo.append(func() -> void: _sky(2))
	todo.append(func() -> void: _sky(3))
	for sh: Shader in [Gate.SH_TILES, Gate.SH_HOLE, Gate.SH_MAW]:
		todo.append(func() -> void: _draw(quad, Fx.mat(sh, {"k": 0.0, "front": 50.0})))
	todo.append(func() -> void: _draw(Fx.tube(), Fx.mat(Gate.SH_SPOUT)))
	for sh: Shader in [Gate.SH_CLAW, Gate.SH_CLAW_LINE]:
		todo.append(func() -> void: _many(Gate.crystal(), Fx.mat(sh, {"clip_on": false})))
	todo.append(func() -> void: _many(Gate.crystal(), Fx.mat(Gate.SH_SUCK)))
	todo.append(func() -> void: _draw(nv.quad2(), Fx.mat(Gate.SH_SCAN)))
	todo.append(_cell)
	var t0 := Time.get_ticks_usec()
	var per := 1 if mobile or RenderingServer.get_current_rendering_method() == "gl_compatibility" else 4
	if not await _play(todo, per):
		return
	print("[sf-boss] 进图预编 %d 项，共 %.0f ms" % [done, float(Time.get_ticks_usec() - t0) / 1000.0])
	# 桥面剖开的那几份：桥块搭完（走近断口）才有
	while is_instance_valid(deck) and (int(deck.get("_built")) >= 0 or not bool(deck.get("ready_ok"))):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	var late: Array[Callable] = []
	var seen := {}
	for e: Array in (deck.get("_swap") as Array):
		var mi := e[0] as MeshInstance3D
		if is_instance_valid(mi) and not seen.has(e[2]):
			seen[e[2]] = true
			late.append(func() -> void: _draw(mi.mesh, e[2], mi.cast_shadow))
	await _play(late, 1)


## 一帧画 per 个；中途离关返回 false
func _play(list: Array[Callable], per: int) -> bool:
	var i := 0
	while i < list.size():
		await get_tree().process_frame
		if not is_inside_tree():
			return false
		var eye := get_viewport().get_camera_3d()
		if eye == null:
			continue
		_box = Node3D.new()
		eye.add_child(_box)
		_box.position = Vector3(0.0, 0.0, -1.5)
		for k in per:
			if i < list.size():
				list[i].call()
				i += 1
				done += 1
		await RenderingServer.frame_post_draw
		if is_instance_valid(_box):
			_box.queue_free()
		if not is_inside_tree():
			return false
	return true


func _draw(mesh: Mesh, m: Material, shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = shadow
	mi.extra_cull_margin = 4.0
	_box.add_child(mi)
	mi.scale = Vector3.ONE * (0.0004 / maxf(mesh.get_aabb().get_longest_axis_size(), 1.0))


## NovaFx 的粒子层
func _parts() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = Fx.Nv.quad1()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.0003), Vector3.ZERO))
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Fx.Nv.mat(Fx.Nv.SH_PART)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	_box.add_child(mi)


## 走 MultiMesh 的材质：和单个网格是两份着色器
func _many(mesh: Mesh, m: ShaderMaterial) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.0003), Vector3.ZERO))
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	_box.add_child(mi)


## 天上的：真节点，参数都停在「还没出来」，所以什么也看不见
func _sky(k: int) -> void:
	var n: Node3D = Void.new() if k == 1 else Rift.new()
	n.top_level = true
	_box.add_child(n)
	var c: Vector3 = deck.call("at", 1386.0, 0.0)
	var d: Vector3 = deck.get("dir")
	var r: Vector3 = deck.get("rgt")
	match k:
		0:
			n.call("sky", c, d, r, mobile)
		1:
			n.call("setup", c, d, r, 34.0, mobile)
		2:
			n.call("flame", c, d, r, 1, mobile)
		3:
			n.call("deep", c, d, r, mobile)


## 一块桥面：塌下去那种材质（带影子）
func _cell() -> void:
	if int(deck.get("_built")) == 0:
		deck.call("prep_step")
	var cells: Array = deck.get("cells")
	if cells.is_empty() or (cells[0] as Dictionary)["top"] == null:
		return
	for k: String in ["node", "top"]:
		var src := (cells[0] as Dictionary)[k] as Node3D
		for mi: Node in ([src] if src is MeshInstance3D else src.find_children("*", "MeshInstance3D", true, false)):
			_draw((mi as MeshInstance3D).mesh, (mi as MeshInstance3D).material_override, (mi as MeshInstance3D).cast_shadow)

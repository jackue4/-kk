extends Node3D
## 学院里的学生（NPC，2026-12-11）：模型是 miniw_assets 的八个人，_tasks/academy/npc_glb.py 剥过、并过
## （一个人一件网格一个表面，八个人一张贴图 npc.png；源文件 221 MB → 3 MB；只带待机、走两段动画）。
## 站着的走近了转过身看你，走路的绕着广场 / 沿中轴线来回走，跟前有人就停下。离得最近的那个头顶说一句话。不挡路、打不着。
## 动画不让引擎自己走：按离镜头多远隔几帧推一次，画面外的不推（手机上骨骼动画贵）。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const SH := preload("res://shaders/academy/ac_npc.gdshader")
const DIR := "res://assets/academy/npc/"
const IDLE := "100100"
const MOVE := "100101"
const NEAR := 6.5                 # 多近会看你
const TALK := 4.6                 # 多近说话
const WALK := 1.6                 # 走多快（米/秒）
const FAR := 85.0                 # 再远就不画了（手机减半）

## m 哪个模型；p 站哪 (x, z)、look 朝着哪个点；ring 绕广场走的半径（a 从哪个角度起、dir 哪个方向）/ path 走的点（来回）；say 说的话
const ROSTER: Array = [
	{"m": "sailor", "p": [-5.4, 67.2], "look": [0.0, 71.0], "say": "欢迎来到超能学院！传送门就在广场正北"},
	{"m": "boy", "p": [5.4, 67.2], "look": [0.0, 71.0], "say": "新同学？先去涩谷练练手吧"},
	{"m": "maid", "p": [-64.58, 27.49], "look": [-54.26, 29.23], "say": "超能商店今天也在营业哦"},
	{"m": "glasses", "p": [58.54, 14.33], "look": [60.55, 16.54], "say": "下次榜首一定是我"},
	{"m": "cyber", "p": [-3.4, -58.0], "look": [0.0, -10.0], "say": "想去哪座城市？我帮你校准传送门"},
	{"m": "cat", "p": [-58.35, 14.30], "look": [-60.55, 16.54], "say": "今天的公告看了吗？"},
	{"m": "hoodie", "ring": 46.0, "a": 0.4, "dir": 1.0, "say": "黄昏的广场最好看了"},
	{"m": "bucket", "ring": 31.0, "a": 2.2, "dir": -1.0, "say": "擂台那边有人在排队"},
	{"m": "sailor", "ring": 46.0, "a": 0.361, "dir": 1.0, "say": "等等我——"},
	{"m": "bucket", "p": [59.51, 19.56], "look": [60.85, 17.55], "say": "会长又是第一……"},
	{"m": "boy", "path": [[4.4, 64.0], [4.4, 42.0]], "say": "再不跑就要迟到啦"},
	{"m": "cyber", "p": [10.6, 13.0], "look": [0.0, 0.0], "say": "能量核心今天的读数也很漂亮"},
	{"m": "hoodie", "p": [-31.0, -50.5], "look": [-48.2, -53.5], "say": "纽约那边楼好高，飞起来才过瘾"},
]
## 各模型头顶多高（米，带帽子耳朵）和放大多少（主角约 1.75 米）
const TOP := {"boy": [1.86, 0.92], "sailor": [1.70, 0.97], "hoodie": [1.88, 0.91], "glasses": [1.88, 0.91], "cyber": [1.76, 0.96], "bucket": [1.56, 1.06], "cat": [1.64, 1.0], "maid": [1.51, 1.06]}
const ROSTER_M := 9               # 手机只放前面这么多个

var hub: Node
var _ps: Array = []
var _t := 0.0
var _mobile := false
var _tag: Label3D
var _tag_i := -1
var _tag_a := 0.0


func _ready() -> void:
	_mobile = bool(hub.get("mobile"))
	var mat := ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("tex", load(DIR + "npc.png"))
	_tag = Label3D.new()
	_tag.font = VK.title()
	_tag.font_size = 44
	_tag.pixel_size = 0.0072
	_tag.outline_size = 16
	_tag.outline_modulate = Color("1b2a63")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.modulate.a = 0.0
	_tag.visible = false
	add_child(_tag)
	# 学生不挡路。先备好对话节点，等校园解压缓冲释放再读模型，避免两个峰值叠在一起。
	# 总开关与单项对照需共用PF-109b 的取值。
	var sliced := not PerfFlags.baseline("PF-109b")
	if sliced:
		var campus: Node = hub.get("campus")
		if not campus.get("visuals_built"):
			await campus.visuals_ready
	var packs := {}
	for i in (mini(ROSTER.size(), ROSTER_M) if _mobile else ROSTER.size()):
		# 保持出生点附近的学生优先；重复模型复用同一份场景，实例化也按帧错开。
		if sliced:
			await get_tree().process_frame
		var d: Dictionary = ROSTER[i]
		var m := str(d["m"])
		if not packs.has(m):
			packs[m] = load(DIR + m + ".glb")
		var ps: PackedScene = packs[m]
		if ps == null:
			continue
		var body: Node3D = ps.instantiate()
		var ap: AnimationPlayer = null
		var mi: MeshInstance3D = null
		for n: Node in body.find_children("*", "", true, false):
			if n is AnimationPlayer:
				ap = n
			elif n is MeshInstance3D:
				mi = n
		if ap == null or mi == null:
			body.free()
			continue
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for an: String in ap.get_animation_list():
			ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
		mi.material_override = mat
		mi.extra_cull_margin = 60.0      # 模型节点上有 0.01 的缩放，这是模型自己的单位（厘米）
		if _mobile:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var holder := Node3D.new()
		holder.name = "Npc_%d_%s" % [i, m]
		holder.add_child(body)
		add_child(holder)
		var kk := float((TOP[m] as Array)[1])
		body.scale *= kk
		body.rotation.y = PI              # 模型脸朝 -z，这边的朝向按 +z 算
		var q := {"d": d, "n": holder, "ap": ap, "i": i, "pos": Vector3.ZERO, "yaw": 0.0, "base": 0.0,
				"walk": d.has("ring") or d.has("path"), "a": float(d.get("a", 0.0)), "seg": 0, "acc": 0.0, "an": "", "h": float((TOP[m] as Array)[0]) * kk}
		if d.has("p"):
			var p: Array = d["p"]
			q["pos"] = _gp(float(p[0]), float(p[1]))
			var l: Array = d["look"]
			q["base"] = atan2(float(l[0]) - float(p[0]), float(l[1]) - float(p[1]))
			q["yaw"] = q["base"]
		elif d.has("path"):
			var a: Array = (d["path"] as Array)[0]
			q["pos"] = _gp(float(a[0]), float(a[1]))
		_play(q, IDLE)
		ap.advance(0.0)
		ap.seek(fposmod(float(i) * 0.83, ap.current_animation_length), true)
		holder.position = q["pos"]
		holder.rotation.y = float(q["yaw"])
		_ps.append(q)


func _play(q: Dictionary, an: String) -> void:
	var ap: AnimationPlayer = q["ap"]
	if q["an"] == an or not ap.has_animation(an):
		return
	ap.play(an, 0.0 if q["an"] == "" else 0.2)
	q["an"] = an


func _gp(x: float, z: float) -> Vector3:
	return Vector3(x, float(hub.call("ground", x, z)), z)


func _process(dt: float) -> void:
	if hub == null or not bool(hub.get("active")):
		return
	_t += dt
	var pl: Node3D = hub.get("player")
	var pp: Vector3 = pl.global_position if pl != null else Vector3(INF, 0, 0)
	var cam := get_viewport().get_camera_3d()
	var cp: Vector3 = cam.global_position if cam != null else pp
	var far := FAR * (0.55 if _mobile else 1.0)
	var best := -1
	var bd := TALK
	for k in _ps.size():
		var q: Dictionary = _ps[k]
		var holder: Node3D = q["n"]
		var pos: Vector3 = q["pos"]
		var dp := pp - pos
		var dist := dp.length()
		var mv := false
		if bool(q["walk"]) and dist > 2.2:
			_walk(q, dt)
			pos = q["pos"]
			mv = true
		var cd := cp.distance_to(pos)
		holder.visible = cd < far
		if not holder.visible:
			continue
		if not mv:
			var want := float(q["base"])
			if dist < NEAR:
				want = atan2(dp.x, dp.z)
			elif bool(q["walk"]):
				want = float(q["yaw"])
			q["yaw"] = lerp_angle(float(q["yaw"]), want, 1.0 - exp(-dt * 5.0))
		holder.position = pos
		holder.rotation.y = float(q["yaw"])
		if dist < bd:
			bd = dist
			best = k
		# 动画：近的每帧推，远的隔着推，画面外的不推
		q["acc"] = float(q["acc"]) + dt
		var step := 0.0 if cd < 16.0 and not _mobile else (0.033 if cd < 32.0 else 0.09)
		if float(q["acc"]) >= step and (cam == null or cam.is_position_in_frustum(pos + Vector3(0, 1.0, 0)) or cd < 4.0):
			_play(q, MOVE if mv else IDLE)
			(q["ap"] as AnimationPlayer).advance(minf(float(q["acc"]), 0.2))
			q["acc"] = 0.0
	# 说话
	if best >= 0:
		if best != _tag_i:
			_tag_i = best
			_tag_a = 0.0
			_tag.text = str((_ps[best]["d"] as Dictionary)["say"])
		_tag_a = minf(_tag_a + dt * 4.0, 1.0)
	else:
		_tag_a = maxf(_tag_a - dt * 4.0, 0.0)
		if _tag_a <= 0.0:
			_tag_i = -1
	_tag.visible = _tag_a > 0.01
	if _tag.visible and _tag_i >= 0:
		_tag.modulate.a = _tag_a
		_tag.outline_modulate.a = _tag_a
		_tag.global_position = (_ps[_tag_i]["n"] as Node3D).global_position + Vector3(0.0, float(_ps[_tag_i]["h"]) + 0.42 + 0.05 * _tag_a, 0.0)


func _walk(q: Dictionary, dt: float) -> void:
	var d: Dictionary = q["d"]
	var np: Vector2
	if d.has("ring"):
		var r := float(d["ring"])
		q["a"] = float(q["a"]) + float(d["dir"]) * WALK / r * dt
		np = Vector2.from_angle(float(q["a"])) * r
	else:
		var pts: Array = d["path"]
		var s := (int(q["seg"]) + 1) % pts.size()
		var to := Vector2(float(pts[s][0]), float(pts[s][1]))
		var at := Vector2((q["pos"] as Vector3).x, (q["pos"] as Vector3).z)
		np = at.move_toward(to, WALK * dt)
		if np.distance_to(to) < 0.05:
			q["seg"] = s
	var old: Vector3 = q["pos"]
	var v := np - Vector2(old.x, old.z)
	if v.length() > 0.0001 and v.length() < 2.0:
		q["yaw"] = lerp_angle(float(q["yaw"]), atan2(v.x, v.y), 1.0 - exp(-dt * 7.0))
	q["pos"] = _gp(np.x, np.y)

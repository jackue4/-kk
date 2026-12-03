extends SceneTree
## 宣传片镜头脚本的基类（2026-12-01）。
## 一个镜头 = shots/<名>.gd，extends 这个文件，重写 setup_profile()（开机前改自检档）和 run()（开机后编排动作 + 运镜）。
## 由 rec.py 在「录制专用工程」里以离线录像模式跑：1920×1080、60 帧、带声音；真实时钟已换成按帧计的虚拟时钟（见 mkproj.py）。
## 开机流程 = 正常游玩（主城），存档是录制工程自己的自检档，和游戏本体互不相干。
##
## 约定：
##   - 时间一律按成片时间算：wait(秒) / frames(帧)。
##   - 运镜走 CameraRig 的演出接口（cine_xf / cine_k / cine_fov），不另建相机：速度线、遮挡、流式加载这些照常工作。
##     cam_* 系列函数设定「镜头程序」，每帧在节点处理之前写进 CameraRig。游戏自己的过场（觉醒 / 传承登场 / 结婴）要用镜头时先 cam_off()。
##   - 要进成片的区间用 clip("名") … clip_end() 标出来，日志里是 `[clip] 名 起帧 止帧`，剪辑脚本按帧号切。
##   - 故意不写 class_name。

const FPS := 60
## 游戏脚本一律运行时 load（-s 脚本解析得早，那时全局类名还没登记，preload 会连带把 main.gd 编坏）
var Profile: GDScript
var AwakenCine: GDScript
var Combat: GDScript

var m: Node                 # main.gd
var player: Node3D
var cam: Node3D             # CameraRig
var hud: Node
var shot_name := ""
var args: PackedStringArray

var _mf := 0                # 已经写进录像的帧数（下一帧的帧号）
var _clip_name := ""
var _clip_f0 := 0
var _ui_hidden: Array = []
var _guard: Node

# ---- 镜头程序 ----
var _cam_fn := Callable()   # func(t: float) -> Dictionary {pos, look, fov, roll}
var _cam_t := 0.0
var _cam_k := 0.0           # 当前混合（0 = 游戏自己的跟随机位，1 = 完全接管）
var _cam_k_to := 0.0
var _cam_k_rate := 0.0      # 每秒变化量（0 = 立即）
var _cam_last := {}
var _shake_seed := 0.0
var hand := 0.0             # 手持感（0 关；0.3 很轻；1 明显），叠在镜头程序上
var _noise := FastNoiseLite.new()


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("--promo-shot="):
			shot_name = a.get_slice("=", 1)
	_noise.frequency = 0.9
	Profile = load("res://scripts/raid_profile.gd")
	AwakenCine = load("res://scripts/awaken_cine.gd")
	Combat = load("res://scripts/combat.gd")
	Profile.data()              # 先读出一份全新的自检档
	setup_profile()
	Profile.save()
	RenderingServer.frame_post_draw.connect(func() -> void: _mf += 1)
	m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(m)
	set_deferred("current_scene", m)
	_boot.call_deferred()


func _boot() -> void:
	await process_frame
	await process_frame
	player = m.get("player")
	cam = m.get("cam")
	hud = m.get("hud")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_guard = Node.new()
	_guard.name = "PromoInputGuard"
	_guard.set_script(load("res://_tasks/promo/input_guard.gd"))
	root.add_child(_guard)
	say("boot ok  size=%s" % str(root.size))
	await run()
	if _clip_name != "":
		clip_end()
	say("done  movie_frames=%d" % _mf)
	await frames(2)
	quit()


## 开机前改自检档（Profile.data() 已是一份全新的档）：境界 / 英雄 / 仓库……
func setup_profile() -> void:
	pass


## 镜头内容
func run() -> void:
	pass


func _process(delta: float) -> bool:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if cam != null and is_instance_valid(cam):
		cam.set("capture_mouse", false)
		_cam_tick(delta)
	return false


# ---------- 时间 ----------

func say(s: String) -> void:
	print("[promo] f%05d %s" % [_mf, s])


func frames(n := 1) -> void:
	for _i in n:
		await process_frame


## 等成片时间（慢动作时成片时间照走）
func wait(sec: float) -> void:
	await frames(maxi(int(round(sec * FPS)), 1))


## 等到条件成立（最多 timeout 秒成片时间），返回成没成
func wait_until(cond: Callable, timeout := 10.0) -> bool:
	var n := int(timeout * FPS)
	while n > 0:
		if cond.call():
			return true
		await process_frame
		n -= 1
	return bool(cond.call())


func clip(name: String) -> void:
	if _clip_name != "":
		clip_end()
	_clip_name = name
	_clip_f0 = _mf


func clip_end() -> void:
	if _clip_name == "":
		return
	print("[clip] %s %d %d" % [_clip_name, _clip_f0, _mf])
	_clip_name = ""


# ---------- 界面 ----------

func ui_hide() -> void:
	if _ui_hidden.is_empty():
		_ui_hidden = AwakenCine.ui_hide(self)


func ui_show() -> void:
	AwakenCine.ui_restore(_ui_hidden)


# ---------- 运镜 ----------

func _cam_tick(delta: float) -> void:
	var dt := 1.0 / FPS          # 镜头按成片时间走，不跟慢动作
	if _cam_k_rate <= 0.0:
		_cam_k = _cam_k_to
	else:
		_cam_k = move_toward(_cam_k, _cam_k_to, _cam_k_rate * dt)
	if not _cam_fn.is_valid():
		return
	_cam_t += dt
	var d: Dictionary = _cam_fn.call(_cam_t)
	if d.is_empty():
		d = _cam_last
	if d.is_empty():
		return
	_cam_last = d
	var pos: Vector3 = d["pos"]
	var look: Vector3 = d["look"]
	var fov: float = d.get("fov", 60.0)
	var roll: float = d.get("roll", 0.0)
	if hand > 0.0:
		_shake_seed += dt
		var a := hand * 0.012
		look += Vector3(_noise.get_noise_2d(_shake_seed * 60.0, 0.0), _noise.get_noise_2d(0.0, _shake_seed * 60.0),
				_noise.get_noise_2d(_shake_seed * 60.0, 99.0)) * a * pos.distance_to(look)
	var up := Vector3.UP
	var fwd := (look - pos)
	if fwd.length() < 0.001:
		return
	if absf(fwd.normalized().dot(Vector3.UP)) > 0.995:
		up = Vector3.FORWARD
	var xf := Transform3D(Basis.IDENTITY, pos).looking_at(look, up)
	if roll != 0.0:
		xf.basis = xf.basis.rotated(xf.basis.z, roll)
	# smoothstep 一下混合量，进出都不生硬
	var k := _cam_k * _cam_k * (3.0 - 2.0 * _cam_k)
	cam.set("cine_xf", xf)
	cam.set("cine_fov", fov)
	cam.set("cine_k", k)


## 接管镜头：fn(t) 返回 {pos, look, fov[, roll]}；blend = 从游戏机位混过来的秒数（0 = 硬切）
func cam_fn(fn: Callable, blend := 0.0) -> void:
	_cam_fn = fn
	_cam_t = 0.0
	_cam_k_to = 1.0
	_cam_k_rate = 0.0 if blend <= 0.0 else 1.0 / blend
	if blend <= 0.0:
		_cam_k = 1.0


## 还给游戏自己的机位（blend 秒混回去）
func cam_off(blend := 0.0) -> void:
	_cam_k_to = 0.0
	_cam_k_rate = 0.0 if blend <= 0.0 else 1.0 / blend
	if blend <= 0.0:
		_cam_k = 0.0
		_cam_fn = Callable()
		if cam != null:
			cam.set("cine_k", 0.0)


static func ease_io(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


static func ease_out(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 3.0)


static func ease_in(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * u


static func _ez(u: float, mode: String) -> float:
	match mode:
		"lin":
			return clampf(u, 0.0, 1.0)
		"out":
			return ease_out(u)
		"in":
			return ease_in(u)
	return ease_io(u)


## 固定机位
func cam_fix(pos: Vector3, look: Vector3, fov := 55.0, blend := 0.0) -> void:
	cam_fn(func(_t: float) -> Dictionary: return {"pos": pos, "look": look, "fov": fov}, blend)


## 从 A 机位移到 B 机位（dur 秒，到了停住）。a / b = {pos, look, fov}
func cam_move(a: Dictionary, b: Dictionary, dur: float, mode := "io", blend := 0.0) -> void:
	cam_fn(func(t: float) -> Dictionary:
		var u := _ez(t / maxf(dur, 0.001), mode)
		return {"pos": (a["pos"] as Vector3).lerp(b["pos"], u), "look": (a["look"] as Vector3).lerp(b["look"], u),
				"fov": lerpf(a.get("fov", 55.0), b.get("fov", 55.0), u), "roll": lerpf(a.get("roll", 0.0), b.get("roll", 0.0), u)}, blend)


## 沿若干个机位走样条（Catmull-Rom），keys = [{pos, look, fov}, …]，匀速参数、整体缓入缓出
func cam_path(keys: Array, dur: float, mode := "io", blend := 0.0) -> void:
	cam_fn(func(t: float) -> Dictionary:
		var u := _ez(t / maxf(dur, 0.001), mode) * float(keys.size() - 1)
		var i := clampi(int(floor(u)), 0, keys.size() - 2)
		var f := u - float(i)
		var k0: Dictionary = keys[maxi(i - 1, 0)]
		var k1: Dictionary = keys[i]
		var k2: Dictionary = keys[i + 1]
		var k3: Dictionary = keys[mini(i + 2, keys.size() - 1)]
		return {"pos": _cr(k0["pos"], k1["pos"], k2["pos"], k3["pos"], f), "look": _cr(k0["look"], k1["look"], k2["look"], k3["look"], f),
				"fov": lerpf(k1.get("fov", 55.0), k2.get("fov", 55.0), ease_io(f)), "roll": lerpf(k1.get("roll", 0.0), k2.get("roll", 0.0), ease_io(f))}, blend)


static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


## 绕一个点（或一个会动的节点）转：半径 / 高度 / 方位角 / 视角都从 0 值变到 1 值。
## center 可以是 Vector3 或 Node3D（跟着它）；yaw 是弧度（0 = 机位在目标的 +Z 一侧，即从南往北看）；look_up = 看的点比中心高多少
func cam_orbit(center: Variant, r0: float, r1: float, h0: float, h1: float, yaw0: float, yaw1: float, dur: float,
		fov0 := 55.0, fov1 := 55.0, look_up := 1.0, mode := "io", blend := 0.0) -> void:
	cam_fn(func(t: float) -> Dictionary:
		var u := _ez(t / maxf(dur, 0.001), mode)
		var c := _pt(center)
		var r := lerpf(r0, r1, u)
		var yaw := lerpf(yaw0, yaw1, u)
		return {"pos": c + Vector3(sin(yaw) * r, lerpf(h0, h1, u), cos(yaw) * r), "look": c + Vector3(0, look_up, 0), "fov": lerpf(fov0, fov1, u)}, blend)


## 跟拍一个节点：机位 = 节点位置 + off（世界系；local = true 时按节点朝向转），看向节点 + look_off；lag = 位置平滑的时间常数（秒）
func cam_follow(node: Node3D, off: Vector3, look_off := Vector3(0, 1.0, 0), fov := 55.0, lag := 0.25, local := false, blend := 0.0) -> void:
	var st := {"p": Vector3.INF, "l": Vector3.INF}
	cam_fn(func(_t: float) -> Dictionary:
		if not is_instance_valid(node):
			return {}
		var o := off
		if local:
			o = node.global_transform.basis.orthonormalized() * off
		var want_p := node.global_position + o
		var want_l := node.global_position + look_off
		if (st["p"] as Vector3) == Vector3.INF or lag <= 0.0:
			st["p"] = want_p
			st["l"] = want_l
		else:
			var a := 1.0 - exp(-(1.0 / FPS) / lag)
			st["p"] = (st["p"] as Vector3).lerp(want_p, a)
			st["l"] = (st["l"] as Vector3).lerp(want_l, minf(a * 2.0, 1.0))
		return {"pos": st["p"], "look": st["l"], "fov": fov}, blend)


static func _pt(v: Variant) -> Vector3:
	if typeof(v) == TYPE_OBJECT:
		return (v as Node3D).global_position if is_instance_valid(v) else Vector3.ZERO
	return v as Vector3


## 现在这一帧的机位（接着上一个镜头往下走时取起点）
func cam_now() -> Dictionary:
	var c: Camera3D = root.get_camera_3d()
	if c == null:
		return {"pos": Vector3.ZERO, "look": Vector3.FORWARD, "fov": 55.0}
	var xf := c.global_transform
	return {"pos": xf.origin, "look": xf.origin - xf.basis.z * 20.0, "fov": c.fov}


# ---------- 换场 ----------

## 不走过场直接进关卡（mulan 木兰草原 / desert 沙海古墟 / lab 天工秘所），单人；返回关卡节点（进不去 = null）。
## 境界不够的图先 set_realm（desert 结丹 2、lab 元婴 3）。要拍「飞向星球 + 空间跳跃」的过场另走 hub_planets / main.enter_from_sky。
func enter_level(id := "mulan") -> Node:
	(m.get("level_ui") as Node).set("mode", "solo")
	await m.call("_enter_level", id)
	while bool(m.get("_switching")):
		await process_frame
	await wait(1.0)
	return m.get("level")


## 去试剑台（平整的测试场，摆木桩 / 陪练拍招式最干净）
func goto_test_hall() -> void:
	await m.call("_goto_test_hall")
	while bool(m.get("_switching")):
		await process_frame
	await wait(0.5)


## 境界：0 炼气 1 筑基 2 结丹 3 元婴 4 化神 5 炼虚 6 合体 7 大乘
func set_realm(i: int) -> void:
	player.call("set_realm", i, false)


func set_hero(id: String) -> void:
	Profile.call("set_hero", id)
	if player.has_method("set_hero"):
		player.call("set_hero", id)


# ---------- 主角 ----------

## 把主角放到某处、朝某个方向（yaw：0 = 朝北 −Z）；镜头的跟随机位也转过去
func place(pos: Vector3, yaw := 0.0) -> void:
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	if player.get("facing") != null:
		player.set("facing", yaw)
	if cam != null:
		cam.set("yaw", yaw)


## 发一个动作键（device 29 = 脚本自己发的，输入闸不拦）
func press(action: String, hold := 0.08) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	e.device = 29
	Input.parse_input_event(e)
	await wait(hold)
	var e2 := InputEventAction.new()
	e2.action = action
	e2.pressed = false
	e2.device = 29
	Input.parse_input_event(e2)

extends CanvasLayer
## 雷神宙斯 · 全屏镜头后处理（2026-12-07 第二版美术方向：照参考图做「电影镜头」的感觉，见 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）。
## 参考图里那种镜头感的来源：重击瞬间的 RGB 色散 + 径向抹开（ref3）、压暗去色 + 暗角（ref1）、变形镜头横向光斑 + 角落的彩虹棱镜漏光（ref2）。
##
## 用法（全 static；别的脚本 const LzPost := preload("res://scripts/inherit/leishen_zeus/lz_post.gd")）：
##   LzPost.pulse(world_pos, strength := 1.0, opts := {})      一次重击脉冲：以这一点的屏幕位置为心的色散错位 + 径向抹开 + 一团乳白薄纱
##       opts: chroma 色散倍率 · blur 抹开倍率 · dur 秒（缺省 0.22）· aw 觉醒暖色 · veil 薄纱倍率（0 = 不要）· flat = true 不按距离衰减
##             fresh = true 不吃「一秒内第几次」的递减（大招出手那一下，前面普攻刚打过也要满强度）
##   LzPost.dim(amount := 0.6, sec := 0.4, opts := {})          压暗 + 去色 + 暗角：fade_in 秒内升到 amount，从调用起满 sec 秒后用 fade_out 秒退掉
##       opts: fade_in（0.08）· fade_out（0.28）· keep_pos: Vector3 这一点附近少压（缺省 = 本机主角）· aw 暖调 · desat 去色倍率 · vig 暗角倍率
##   LzPost.streak(world_pos, strength := 1.0, aw := false, sec := 0.1)   变形镜头横向光斑：穿过这一点、横贯屏幕的细长暖白横线 + 淡蓝鬼影
##   LzPost.prism(strength := 0.6, sec := 0.4, corners := 0)    角落扫进来的彩虹棱镜漏光。corners 位掩码：1 左上 · 2 右上 · 4 左下 · 8 右下；0 = 自动挑一对对角
##   LzPost.rush(k, focus := Vector3.INF)                       猛冲期间每帧调：持续的径向抹开 + 轻微色散（0..1）；不再调就自己平滑退掉。focus = 抹开的中心（缺省屏幕中心）
##   LzPost.negative(sec := 0.06)                               极短的高对比黑白反相冲击帧（只给觉醒 / 终结；0.4 秒内再调不理）
##   LzPost.clear() · LzPost.warm_nodes() -> Array · LzPost.set_quality(level)（0 手机 / 1 桌面 / -1 自动）
##   另外：LzPost.keep_node(n)（哪个节点算「自己的角色」，缺省自动找当前场景的 player）· LzPost.levels() -> Dictionary（各通道当前强度，自检用）
##        LzPost.fixed_dt（> 0 = 每帧按这个步长走，小样连拍用；平时 -1 = 真实时间）
##
## 做法：一个按需创建的单例节点（挂 Vfx.root，没有就挂场景树根），CanvasLayer 第 2 层 —— 盖住 3D 世界和 main.gd 的画面后处理（第 1 层），
##   在伤害飘字 / 修为飘字（3）、关卡界面（4）、准星（6）、HUD（10~13）、触屏按钮（20）下面：界面不会被糊掉、去色。
##   两张全屏 ColorRect：读屏的 lzp_post（色散 / 抹开 / 压暗去色 / 反相 / 薄纱）+ 不读屏纯加色的 lzp_flare（横线光斑 / 棱镜漏光）；
##   各自只在有强度时可见，全 0 时整个节点隐藏并停掉 _process（零开销）。
## 时间：全部按真实时间走（Time.get_ticks_usec），不受 Engine.time_scale / 顿帧影响。每个通道各自平滑起落：
##   脉冲 = 两帧升到顶、之后缓出（峰值只有一两帧）；不是频闪 —— 一秒内第 2 次脉冲 ×0.7、第 3 次起 ×0.35 / ×0.2，反相有 0.4 秒冷却。
## 位置：每帧用当前视口的相机重新投影（镜头在抖也对得上）；点在镜头背后 = 按屏幕中心、强度减半；按镜头距离衰减（10 米内不减，30 米 ×0.3，80 米 ×0.1）。
## 自己的角色：抹开 / 色散以冲击点为心、中心清晰向外加重，主角那一块另外少抹 85%；压暗 / 去色在 keep_pos（缺省主角）附近少压六成。
## 画质：手机档（Vfx.lite / 网页 / 兼容渲染器）读屏 4 次、半抖、强度和时长收一点；桌面 9 次 + 按像素抖（逐帧换位）。
## 帧耗（GTX 1050 Ti，1280×720，同进程交替量）：桌面 压暗 +0.17 / 抹开 +0.54 / 光斑层 +0.42 / 全开 +0.94 毫秒；兼容渲染器 +0.11 / +0.36 / +0.38 / +0.81。
## 故意不写 class_name。

const SH_POST := preload("res://shaders/lzp_post.gdshader")
const SH_FLARE := preload("res://shaders/lzp_flare.gdshader")
const PATH := "res://scripts/inherit/leishen_zeus/lz_post.gd"
const NODE_NAME := "LzPost"
const LAYER := 2
const BLUR_K := 0.15            # strength = 1 的脉冲：离中心一个屏高处抹多长
const CHROMA_K := 0.0085        # strength = 1 的脉冲：色散量
const SPLIT_K := 0.55           # 整幅错位占色散量的多少
const BLUR_MAX := 0.24
const CHROMA_MAX := 0.02
const RUSH_BLUR := 0.11
const RUSH_CHROMA := 0.004
const DIM_MAX := 0.85
const NEG_GAP := 0.4
const COOL := Vector3(0.9, 0.97, 1.1)
const COOL_AW := Vector3(1.05, 1.0, 0.92)

static var fixed_dt := -1.0
static var _inst: Node = null
static var _q := -1
static var _keep_ref: WeakRef = null
static var _keep_auto := true
# 脉冲
static var _pu_on := false
static var _pu_pos := Vector3.ZERO
static var _pu_t := 0.0
static var _pu_dur := 0.22
static var _pu_k := 0.0
static var _pu_base := 0.0
static var _pu_ch := 1.0
static var _pu_bl := 1.0
static var _pu_veil := 1.0
static var _pu_aw := false
static var _pu_ax := Vector2.RIGHT
static var _pu_e := 0.0
static var _pu_log: Array[float] = []
static var _clock := 0.0
# 猛冲
static var _ru_want := 0.0
static var _ru_v := 0.0
static var _ru_stamp := -9.0
static var _ru_focus := Vector3.INF
# 压暗
static var _dm_v := 0.0
static var _dm_goal := 0.0
static var _dm_until := -9.0
static var _dm_in := 0.08
static var _dm_out := 0.28
static var _dm_keep := Vector3.INF
static var _dm_aw := false
static var _dm_desat := 1.0
static var _dm_vig := 1.0
# 横线光斑（两条槽位）
static var _st_on: Array[bool] = [false, false]
static var _st_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
static var _st_t: Array[float] = [0.0, 0.0]
static var _st_sec: Array[float] = [0.1, 0.1]
static var _st_k: Array[float] = [0.0, 0.0]
static var _st_aw: Array[bool] = [false, false]
static var _st_e: Array[float] = [0.0, 0.0]
static var _st_log: Array[float] = []
# 棱镜漏光（四个角：左上 右上 左下 右下）
static var _pr_on: Array[bool] = [false, false, false, false]
static var _pr_t: Array[float] = [0.0, 0.0, 0.0, 0.0]
static var _pr_sec: Array[float] = [0.4, 0.4, 0.4, 0.4]
static var _pr_k: Array[float] = [0.0, 0.0, 0.0, 0.0]
static var _pr_seed: Array[float] = [0.0, 0.0, 0.0, 0.0]
static var _pr_e: Array[float] = [0.0, 0.0, 0.0, 0.0]
static var _pr_flip := false
# 反相
static var _ng_on := false
static var _ng_t := 0.0
static var _ng_sec := 0.06
static var _ng_e := 0.0
static var _ng_stamp := -9.0

var _post: ColorRect = null
var _flare: ColorRect = null
var _pm: ShaderMaterial = null
var _fm: ShaderMaterial = null
var _last_us := 0
var _sleep_us := 0
var _sleep_frame := 0
var _q_set := -2


# ---------------------------------------------------------------- 对外接口

static func pulse(world_pos: Vector3, strength := 1.0, opts := {}) -> void:
	if strength <= 0.001 or not _wake():
		return
	# 一秒内的第几次：越往后越弱（连续命中不把屏幕搞成一片糊）
	while not _pu_log.is_empty() and _clock - _pu_log[0] > 1.0:
		_pu_log.pop_front()
	var scale: float = 1.0 if bool(opts.get("fresh", false)) else [1.0, 0.7, 0.35, 0.2][mini(_pu_log.size(), 3)]
	var k := clampf(strength, 0.0, 2.0) * scale
	if not bool(opts.get("flat", false)):
		k *= _att_of(world_pos)
	if _pu_on and _pu_e * _pu_k > k:
		return          # 场上那一下更强：不抢中心
	_pu_log.append(_clock)
	_pu_base = clampf(_pu_e * _pu_k / maxf(k, 0.001), 0.0, 1.0) if _pu_on else 0.0
	_pu_on = true
	_pu_pos = world_pos
	_pu_t = 0.0
	_pu_dur = clampf(float(opts.get("dur", 0.22)), 0.08, 0.6) * (0.85 if _quality() == 0 else 1.0)
	_pu_k = k
	_pu_ch = maxf(float(opts.get("chroma", 1.0)), 0.0)
	_pu_bl = maxf(float(opts.get("blur", 1.0)), 0.0)
	_pu_veil = maxf(float(opts.get("veil", 1.0)), 0.0)
	_pu_aw = bool(opts.get("aw", false))
	# 整幅错位的方向：大体横着（变形镜头的色散是横向的），每次偏一点、左右随机
	_pu_ax = Vector2.from_angle(randf_range(-0.4, 0.4)) * (1.0 if randf() < 0.5 else -1.0)


static func dim(amount := 0.6, sec := 0.4, opts := {}) -> void:
	if amount <= 0.001 or not _wake():
		return
	var live := _dm_v > 0.004 and _clock < _dm_until
	_dm_goal = clampf(maxf(amount, _dm_goal) if live else amount, 0.0, DIM_MAX)
	_dm_until = maxf(_dm_until, _clock + maxf(sec, 0.02)) if live else _clock + maxf(sec, 0.02)
	_dm_in = maxf(float(opts.get("fade_in", 0.08)), 0.02)
	_dm_out = maxf(float(opts.get("fade_out", 0.28)), 0.04)
	var kp: Variant = opts.get("keep_pos", null)
	_dm_keep = Vector3.INF
	if kp is Vector3:
		_dm_keep = kp
	_dm_aw = bool(opts.get("aw", false))
	_dm_desat = maxf(float(opts.get("desat", 1.0)), 0.0)
	_dm_vig = maxf(float(opts.get("vig", 1.0)), 0.0)


static func streak(world_pos: Vector3, strength := 1.0, aw := false, sec := 0.1) -> void:
	if strength <= 0.001 or not _wake():
		return
	while not _st_log.is_empty() and _clock - _st_log[0] > 1.0:
		_st_log.pop_front()
	var k := clampf(strength, 0.0, 2.0) * (1.0 if _st_log.size() < 3 else 0.5)
	k *= lerpf(1.0, _att_of(world_pos), 0.7)
	# 挑槽位：空的优先，不然顶掉更暗的那条
	var slot := 0
	if _st_on[0] and (not _st_on[1] or _st_e[1] * _st_k[1] < _st_e[0] * _st_k[0]):
		slot = 1
	if _st_on[slot] and _st_e[slot] * _st_k[slot] > k:
		return
	_st_log.append(_clock)
	_st_on[slot] = true
	_st_pos[slot] = world_pos
	_st_t[slot] = 0.0
	_st_sec[slot] = clampf(sec, 0.03, 0.6)
	_st_k[slot] = k
	_st_aw[slot] = aw


static func prism(strength := 0.6, sec := 0.4, corners := 0) -> void:
	if strength <= 0.001 or not _wake():
		return
	var mask := corners & 15
	if mask == 0:
		# 自动：右上 + 左下（参考图那一对）和左上 + 右下轮着来
		mask = 9 if _pr_flip else 6
		_pr_flip = not _pr_flip
	for i in 4:
		if (mask & (1 << i)) == 0:
			continue
		var k := clampf(strength, 0.0, 1.5)
		if _pr_on[i] and _pr_e[i] * _pr_k[i] > k * 0.5:
			# 这个角已经亮着：不重扫，只续时间 / 提亮度
			_pr_k[i] = maxf(_pr_k[i], k)
			_pr_sec[i] = maxf(_pr_sec[i], _pr_t[i] + sec)
			continue
		_pr_on[i] = true
		_pr_t[i] = 0.0
		_pr_sec[i] = clampf(sec, 0.08, 3.0)
		_pr_k[i] = k
		_pr_seed[i] = randf() * 6.28


static func rush(k: float, focus := Vector3.INF) -> void:
	if k <= 0.001 and _ru_v <= 0.001:
		return
	if not _wake():
		return
	_ru_want = clampf(k, 0.0, 1.0)
	_ru_stamp = _clock
	_ru_focus = focus


static func negative(sec := 0.06) -> void:
	if not _wake():
		return
	if _clock - _ng_stamp < NEG_GAP:
		return
	_ng_stamp = _clock
	_ng_on = true
	_ng_t = 0.0
	_ng_sec = clampf(sec, 0.02, 0.12)


static func clear() -> void:
	_pu_on = false
	_pu_e = 0.0
	_pu_log.clear()
	_ru_want = 0.0
	_ru_v = 0.0
	_dm_v = 0.0
	_dm_goal = 0.0
	_dm_until = -9.0
	_ng_on = false
	_ng_e = 0.0
	_st_log.clear()
	for i in 2:
		_st_on[i] = false
		_st_e[i] = 0.0
	for i in 4:
		_pr_on[i] = false
		_pr_e[i] = 0.0
	if _inst != null and is_instance_valid(_inst):
		_inst.call("_sleep")


## 0 手机 / 1 桌面 / -1 自动（Vfx.lite、网页、兼容渲染器 = 手机）
static func set_quality(level: int) -> void:
	_q = clampi(level, -1, 1)


## 哪个节点算「自己的角色」（抹开 / 压暗都避开它）。null = 回到自动（当前场景的 player）
static func keep_node(n: Node3D) -> void:
	_keep_ref = weakref(n) if n != null and is_instance_valid(n) else null
	_keep_auto = n == null


## 各通道此刻的强度（自检 / 调试）：pulse rush dim neg streak prism，on = 节点是不是在画
static func levels() -> Dictionary:
	var on := _inst != null and is_instance_valid(_inst) and bool(_inst.get("visible"))
	return {"on": on, "pulse": _pu_e * _pu_k if _pu_on else 0.0, "rush": _ru_v, "dim": _dm_v, "neg": _ng_e,
			"streak": maxf(_st_e[0] * _st_k[0], _st_e[1] * _st_k[1]),
			"prism": maxf(maxf(_pr_e[0] * _pr_k[0], _pr_e[1] * _pr_k[1]), maxf(_pr_e[2] * _pr_k[2], _pr_e[3] * _pr_k[3]))}


## 预热：两张着色器各画一小块（交给 HeroFx.warm 摆到镜头前的是外面这个空 Node3D，里面带一层自己的 CanvasLayer）。
## 读屏那张摆 2 像素见方，脉冲 / 压暗 / 反相的分支都走到；光斑那张把横线 / 漏光 / 薄纱都点亮。
static func warm_nodes() -> Array:
	var out: Array = []
	if DisplayServer.get_name() == "headless":
		return out
	var holder := Node3D.new()
	holder.name = "LzPostWarm"
	var cl := CanvasLayer.new()
	cl.layer = -49
	holder.add_child(cl)
	var pm := ShaderMaterial.new()
	pm.shader = SH_POST
	pm.set_shader_parameter("taps", 4 if _quality() == 0 else 9)
	pm.set_shader_parameter("fa", Vector4(0.5, 0.5, 0.05, 0.004))
	pm.set_shader_parameter("fb", Vector4(0.5, 0.5, 0.02, 0.001))
	pm.set_shader_parameter("safe", Vector4(0.4, 0.6, 0.1, 0.85))
	pm.set_shader_parameter("rays", 0.2)
	pm.set_shader_parameter("split", Vector2(0.002, 0.0))
	pm.set_shader_parameter("dim", 0.3)
	pm.set_shader_parameter("desat", 0.3)
	pm.set_shader_parameter("vig", 0.3)
	pm.set_shader_parameter("keep", Vector4(0.4, 0.6, 0.1, 0.5))
	pm.set_shader_parameter("neg", 0.2)
	pm.set_shader_parameter("veil", Vector4(0.5, 0.5, 0.2, 0.0))
	var fm := ShaderMaterial.new()
	fm.shader = SH_FLARE
	fm.set_shader_parameter("s0", Vector4(0.5, 0.5, 0.2, 0.0))
	fm.set_shader_parameter("s1", Vector4(0.5, 0.4, 0.2, 1.0))
	fm.set_shader_parameter("pr_k", Vector4(0.2, 0.2, 0.2, 0.2))
	fm.set_shader_parameter("pr_p", Vector4(1.0, 1.0, 1.0, 1.0))
	var mats: Array[ShaderMaterial] = [pm, fm]
	for i in 2:
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.material = mats[i]
		r.position = Vector2(float(i) * 3.0, 0.0)
		r.size = Vector2(2.0, 2.0)
		cl.add_child(r)
	out.append(holder)
	return out


# ---------------------------------------------------------------- 内部

static func _quality() -> int:
	if _q >= 0:
		return _q
	if Vfx.lite or OS.has_feature("web") or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return 0
	return 1


## 按镜头距离衰减：10 米内不减，30 米 ×0.3，80 米 ×0.1；镜头背后再减半
static func _att_of(world_pos: Vector3) -> float:
	if _inst == null or not is_instance_valid(_inst) or not _inst.is_inside_tree():
		return 1.0
	var cam := _inst.get_viewport().get_camera_3d()
	if cam == null:
		return 1.0
	var d := cam.global_position.distance_to(world_pos)
	var a := 1.0
	if d > 30.0:
		a = lerpf(0.3, 0.1, clampf((d - 30.0) / 50.0, 0.0, 1.0))
	elif d > 10.0:
		a = lerpf(1.0, 0.3, (d - 10.0) / 20.0)
	if cam.is_position_behind(world_pos):
		a *= 0.5
	return a


## 保证单例在、在走。无头模式 / 没有场景树 = false（什么都不做）
static func _wake() -> bool:
	if _inst == null or not is_instance_valid(_inst) or not _inst.is_inside_tree():
		_inst = null
		if DisplayServer.get_name() == "headless":
			return false
		var host: Node = null
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			host = Vfx.root
		else:
			var ml := Engine.get_main_loop()
			if ml is SceneTree:
				host = (ml as SceneTree).root
		if host == null:
			return false
		var n: Node = (load(PATH) as GDScript).new()
		n.name = NODE_NAME
		host.add_child(n)
		if not n.is_inside_tree():
			n.free()
			return false
		_inst = n
	_inst.call("_awake")
	return true


func _init() -> void:
	layer = LAYER
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_pm = ShaderMaterial.new()
	_pm.shader = SH_POST
	_fm = ShaderMaterial.new()
	_fm.shader = SH_FLARE
	_post = _rect(_pm)
	_flare = _rect(_fm)
	_sleep_us = Time.get_ticks_usec()
	_sleep_frame = Engine.get_process_frames()
	set_process(false)


func _rect(m: ShaderMaterial) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = m
	r.visible = false
	add_child(r)
	return r


func _awake() -> void:
	if is_processing():
		return
	# 睡着的这段时间补进自己的钟（「一秒内第几次」要按真实间隔算）
	_last_us = Time.get_ticks_usec()
	if fixed_dt > 0.0:
		_clock += float(Engine.get_process_frames() - _sleep_frame) * fixed_dt
	else:
		_clock += float(_last_us - _sleep_us) / 1.0e6
	set_process(true)


func _sleep() -> void:
	visible = false
	if _post != null:
		_post.visible = false
		_flare.visible = false
	if is_processing():
		_sleep_us = Time.get_ticks_usec()
		_sleep_frame = Engine.get_process_frames()
	set_process(false)


func _process(_delta: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) / 1.0e6, 0.0, 0.1)
	_last_us = us
	if fixed_dt > 0.0:
		dt = fixed_dt
	_step(dt)


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 世界点 → 屏幕 uv（x, y）+ 权重 z（镜头背后 = 屏幕中心、0.5）
func _uv_of(cam: Camera3D, vs: Vector2, p: Vector3) -> Vector3:
	if cam == null or cam.is_position_behind(p):
		return Vector3(0.5, 0.5, 0.5)
	var sp := cam.unproject_position(p)
	return Vector3(clampf(sp.x / vs.x, -0.4, 1.4), clampf(sp.y / vs.y, -0.4, 1.4), 1.0)


## 「自己的角色」在屏幕上的椭圆：xy 中心 · z 半径（屏高为 1）；找不到 = z 0
func _keep_ellipse(cam: Camera3D, vs: Vector2) -> Vector3:
	var n: Node3D = null
	if _keep_ref != null:
		n = _keep_ref.get_ref() as Node3D
	if (n == null or not is_instance_valid(n)) and _keep_auto:
		var sc := get_tree().current_scene
		if sc != null:
			var p: Variant = sc.get("player")
			if p is Node3D and is_instance_valid(p):
				n = p as Node3D
				_keep_ref = weakref(n)
	if n == null or not is_instance_valid(n) or not n.is_inside_tree() or cam == null:
		return Vector3.ZERO
	var c := n.global_position + Vector3.UP
	if n.has_method("center"):
		var cv: Variant = n.call("center")
		if cv is Vector3:
			c = cv
	return _ellipse_at(cam, vs, c, 1.15)


func _ellipse_at(cam: Camera3D, vs: Vector2, c: Vector3, half_h: float) -> Vector3:
	if cam == null or cam.is_position_behind(c):
		return Vector3.ZERO
	var a := cam.unproject_position(c)
	var b := cam.unproject_position(c + cam.global_transform.basis.y * half_h)
	var r := clampf(absf(a.y - b.y) / vs.y, 0.03, 0.34)
	return Vector3(a.x / vs.x, a.y / vs.y, r)


func _step(dt: float) -> void:
	_clock += dt
	var q := _quality()
	if q != _q_set:
		_q_set = q
		_pm.set_shader_parameter("taps", 4 if q == 0 else 9)
		_pm.set_shader_parameter("jitter", 0.45 if q == 0 else 1.0)
	var lite_k := 0.82 if q == 0 else 1.0
	var vp := get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	# ---- 脉冲：两帧升到顶（接着上一下的余量起），之后缓出；色散比抹开退得慢一点
	var pu_bl := 0.0
	var pu_ch := 0.0
	var pu_uv := Vector3(0.5, 0.5, 1.0)
	if _pu_on:
		_pu_t += dt
		var ta := minf(0.035, _pu_dur * 0.25)
		var e_bl := 0.0
		var e_ch := 0.0
		if _pu_t < ta:
			_pu_e = lerpf(_pu_base, 1.0, _ease(_pu_t / ta))
			e_bl = _pu_e
			e_ch = _pu_e
		else:
			var x := clampf((_pu_t - ta) / maxf(_pu_dur - ta, 0.01), 0.0, 1.0)
			_pu_e = (1.0 - x) * (1.0 - x)
			e_bl = pow(1.0 - x, 2.4)
			e_ch = pow(1.0 - x, 1.6)
			if x >= 1.0:
				_pu_on = false
				_pu_e = 0.0
		pu_uv = _uv_of(cam, vs, _pu_pos)
		pu_bl = minf(BLUR_K * _pu_k * _pu_bl * e_bl * pu_uv.z * lite_k, BLUR_MAX)
		pu_ch = minf(CHROMA_K * _pu_k * _pu_ch * e_ch * pu_uv.z, CHROMA_MAX)
	# ---- 猛冲：0.1 秒没人再调就往 0 退
	if _clock - _ru_stamp > 0.1:
		_ru_want = 0.0
	if _ru_v != _ru_want:
		_ru_v = move_toward(lerpf(_ru_v, _ru_want, 1.0 - exp(-dt * (9.0 if _ru_want > _ru_v else 5.0))), _ru_want, dt * 0.25)
	var ru_uv := Vector3(0.5, 0.5, 1.0)
	if _ru_v > 0.001 and _ru_focus != Vector3.INF:
		ru_uv = _uv_of(cam, vs, _ru_focus)
		ru_uv.x = clampf(ru_uv.x, 0.25, 0.75)
		ru_uv.y = clampf(ru_uv.y, 0.25, 0.75)
	# ---- 压暗
	if _dm_v > 0.0 or _clock < _dm_until:
		if _clock < _dm_until:
			_dm_v = lerpf(_dm_v, _dm_goal, 1.0 - exp(-dt * 3.6 / _dm_in))
		else:
			_dm_v *= exp(-dt * 3.6 / _dm_out)
			if _dm_v < 0.004:
				_dm_v = 0.0
				_dm_goal = 0.0
	# ---- 反相
	if _ng_on:
		_ng_t += dt
		if _ng_t <= _ng_sec:
			_ng_e = _ease(_ng_t / 0.012)
		else:
			var nx := clampf((_ng_t - _ng_sec) / 0.055, 0.0, 1.0)
			_ng_e = (1.0 - nx) * (1.0 - nx)
			if nx >= 1.0:
				_ng_on = false
				_ng_e = 0.0
	var post_on := pu_bl + pu_ch > 0.0002 or _ru_v > 0.003 or _dm_v > 0.003 or _ng_e > 0.003
	if post_on:
		var ke := _keep_ellipse(cam, vs)
		_pm.set_shader_parameter("fa", Vector4(pu_uv.x, pu_uv.y, pu_bl, pu_ch))
		_pm.set_shader_parameter("fb", Vector4(ru_uv.x, ru_uv.y, RUSH_BLUR * _ru_v * lite_k, RUSH_CHROMA * _ru_v))
		_pm.set_shader_parameter("split", _pu_ax * pu_ch * SPLIT_K)
		_pm.set_shader_parameter("safe", Vector4(ke.x, ke.y, ke.z, 0.85))
		_pm.set_shader_parameter("rays", clampf(_pu_e * _pu_k, 0.0, 1.5) if _pu_on else 0.0)
		var dk := ke
		if _dm_keep != Vector3.INF:
			dk = _ellipse_at(cam, vs, _dm_keep, 1.3)
		_pm.set_shader_parameter("keep", Vector4(dk.x, dk.y, dk.z, 0.62))
		_pm.set_shader_parameter("dim", _dm_v)
		_pm.set_shader_parameter("desat", clampf(_dm_v * 1.4 * _dm_desat, 0.0, 0.95))
		var pulse_now := _pu_e * _pu_k if _pu_on else 0.0
		_pm.set_shader_parameter("vig", clampf(_dm_v * 0.95 * _dm_vig + 0.2 * pulse_now + 0.22 * _ru_v, 0.0, 0.9))
		_pm.set_shader_parameter("cool", COOL_AW if _dm_aw else COOL)
		_pm.set_shader_parameter("neg", _ng_e)
		_pm.set_shader_parameter("tick", float(Engine.get_process_frames() % 64))
		# 薄纱：跟着脉冲
		var veil_k := 0.5 * _pu_e * _pu_k * _pu_veil * pu_uv.z if _pu_on else 0.0
		_pm.set_shader_parameter("veil", Vector4(pu_uv.x, pu_uv.y, minf(veil_k, 0.7), 1.0 if _pu_aw else 0.0))
	_post.visible = post_on
	# ---- 横线光斑
	var flare_on := false
	var s_len := Vector2.ONE
	for i in 2:
		var sv := Vector4(0.5, 0.5, 0.0, 0.0)
		if _st_on[i]:
			_st_t[i] += dt
			var t := _st_t[i]
			var hold := maxf(_st_sec[i] * 0.45, 0.02)
			var tail := _st_sec[i] * 0.55 + 0.07
			if t <= hold:
				_st_e[i] = _ease(t / 0.02)
				s_len[i] = lerpf(0.3, 1.0, _ease(t / 0.034))
			else:
				var sx := clampf((t - hold) / tail, 0.0, 1.0)
				_st_e[i] = (1.0 - sx) * (1.0 - sx)
				s_len[i] = lerpf(0.5, 1.0, 1.0 - sx * sx)
				if sx >= 1.0:
					_st_on[i] = false
					_st_e[i] = 0.0
			var suv := _uv_of(cam, vs, _st_pos[i])
			sv = Vector4(clampf(suv.x, -0.1, 1.1), suv.y, _st_e[i] * _st_k[i] * suv.z, 1.0 if _st_aw[i] else 0.0)
			if sv.z > 0.002:
				flare_on = true
		_fm.set_shader_parameter("s0" if i == 0 else "s1", sv)
	_fm.set_shader_parameter("s_len", s_len)
	# ---- 棱镜漏光：0.16 秒扫进来，之后慢慢漂；亮度 0.1 秒起、到时 0.3 秒退
	var pk := Vector4.ZERO
	var pp := Vector4.ZERO
	for i in 4:
		if not _pr_on[i]:
			continue
		_pr_t[i] += dt
		var t := _pr_t[i]
		var e := _ease(t / 0.1)
		if t > _pr_sec[i]:
			var px := clampf((t - _pr_sec[i]) / 0.3, 0.0, 1.0)
			e *= 1.0 - _ease(px)
			if px >= 1.0:
				_pr_on[i] = false
				e = 0.0
		_pr_e[i] = e
		pk[i] = e * _pr_k[i]
		pp[i] = _ease(t / 0.16) + maxf(t - 0.16, 0.0) * 0.5
		if pk[i] > 0.002:
			flare_on = true
	_fm.set_shader_parameter("pr_k", pk)
	_fm.set_shader_parameter("pr_p", pp)
	_fm.set_shader_parameter("pr_seed", Vector4(_pr_seed[0], _pr_seed[1], _pr_seed[2], _pr_seed[3]))
	_flare.visible = flare_on
	visible = post_on or flare_on
	if not visible and not _busy():
		_sleep()


## 还有没有在走的通道（都没了才停 _process）
static func _busy() -> bool:
	return _pu_on or _ng_on or _ru_v > 0.0 or _ru_want > 0.0 or _dm_v > 0.0 or _clock < _dm_until \
			or _st_on[0] or _st_on[1] or _pr_on[0] or _pr_on[1] or _pr_on[2] or _pr_on[3]

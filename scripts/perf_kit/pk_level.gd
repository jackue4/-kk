extends Node
## 通用稳帧套件 · 关卡节点（2026-12-11 PK-01，用户：「web 能跑稳定 60 帧，大量破坏、技能释放也能扛得住，这些框架要做成统一的，未来其它关卡也会用的上」）。
## 任何关卡一行接上（设计 / 实测见 _tasks/perf_kit/DESIGN.md）：
##     const Perf := preload("res://scripts/perf_kit/pk_level.gd")
##     Perf.attach(self, {"sun": sun, "env": env, "dk": dk, "tier": 0 / 1 / 2})        # 关卡 _ready 最后
## 它管三件事（都不用关卡再写代码）：
##   ① 稳帧：盯真实的帧间隔，掉帧就按「省帧多、看着不明显」的顺序一档档收画面（特效 / 碎块 → 投影距离 → 3D 分辨率 → …），
##      稳住了再一档档放回来；放回来又掉，下次隔久一倍再试（不来回跳）。关卡自己能收的东西从 opts.steps 加。
##      先分清是谁卡：主线程（脚本 / 提交绘制）自己就占满了一帧 = 降 3D 分辨率没用，只收特效 / 碎块 / 投影这些；
##      主线程很闲、帧还是慢 = 显卡跟不上，分辨率才有用。
##   ② 技能特效预算：别人放的技能（HeroFx.remote，联机 / AI）每帧最多花这么多毫秒，超了的排到后面几帧放；
##      离得太远 / 在镜头背后 / 场上活着的特效太多又不在跟前的不放。自己的技能不过这里，永远满放。
##   ③ 破坏预算：掉帧时把 DK 破坏的每帧预算 / 碎块 / 烟打折（dk_world.load_k）；手机 / 网页上还看着整帧的花销错峰：
##      这一帧脚本已经花了 soft_us，技能特效和爆破就排到下一帧（不然「技能齐放」和「大片坍塌」撞在一帧里鼓包）。
## opts：
##   tier   0 电脑 / 1 手机原生 / 2 网页（不给 = 按 Vfx.lite 和平台猜）
##   sun    DirectionalLight3D（收投影用）    env  Environment（关泛光用）    dk  DkWorld 节点
##   period 循环世界周期（米，0 = 不循环）
##   steps  关卡自己的档：[[名字, func(on: bool) 收 / 放], …]，排在「3D 分辨率 ×0.85」后面
## 命令行：`--pk-off` 整个不开（对照）、`--pk-lv=N` 钉死在第 N 档、`--pk-log` 每次换档打印一行。
## 故意不写 class_name：用 preload 引用。

const HeroFx := preload("res://scripts/hero_fx.gd")
const Warm := preload("res://scripts/warmup.gd")

const TARGET_MS := 1000.0 / 60.0
const SLOW_MS := TARGET_MS * 1.25       # 超过它算掉了一帧
const DOWN_SHARE := 0.08                # 一个窗口里掉帧的占到这么多 → 收一档
const UP_SHARE := 0.015                 # 连着好几秒掉帧的不到这么多 → 试着放一档
const WIN := 1.0                        # 窗口（秒）
const FX_QUEUE := 64
const FX_AGE := 0.25                    # 排队的特效过了这么久（秒）还轮不到：远处的就不放了

var tier := 0
var lv := 0                             # 现在收到第几档（0 = 满画面）
var opts := {}
var soft_us := 0                        # 一帧里脚本花到这么多微秒就算「这帧满了」（0 = 不看）
var fx_budget_us := 3000
var fx_far := 220.0
var fx_live := 380
var fx_k := 1.0
var stats := {"fx": 0, "fx_played": 0, "fx_deferred": 0, "fx_far": 0, "fx_live": 0, "fx_old": 0, "fx_us": 0, "fx_max_us": 0, "down": 0, "up": 0, "lv_max": 0}
var log_on := false

var _steps: Array = []                  # [名字, Callable(on), 只省显卡？]
var _stack: Array = []                  # 现在收着的档（_steps 里的号，按收的先后）
var _f0 := 0                            # 这一帧的 _process 开头（微秒）
var _busy := 0.0                        # 上一帧主线程忙了多少毫秒（_process 开头 → 画完）
var _slow_cpu := 0                      # 窗口里：掉的帧有几帧是主线程自己占满的
var _forced := -1
var _t := 0.0
var _win_t := 0.0
var _n := 0
var _slow := 0
var _sum := 0.0
var _good_t := 0.0                      # 连着稳了多久
var _up_wait := 5.0                     # 稳够多久才试着放一档（放回来又掉 → 翻倍，最多 80 秒）
var _last_up := -1.0e9
var _cap_n := 0                         # 连着几个窗口帧间隔都钉在 33 毫秒上（浏览器 / 省电模式锁 30 帧）
var _capped := false
var _cam := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _fr := -1
var _spent := 0
var _q: Array = []                      # 排着的特效 [画面号, 位置, 方向, 滚转, 颜色, 几时排的]
var _base := {}


static func attach(level: Node, o := {}) -> Node:
	if OS.get_cmdline_user_args().has("--pk-off"):
		return null
	var n: Node = (load("res://scripts/perf_kit/pk_level.gd") as GDScript).new()
	n.name = "PkLevel"
	n.set("opts", o)
	level.add_child(n)
	return n


func _ready() -> void:
	process_priority = -200
	tier = int(opts.get("tier", (2 if OS.has_feature("web") else 1) if Vfx.lite else 0))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pk-lv="):
			_forced = int(a.get_slice("=", 1))
		elif a == "--pk-log":
			log_on = true
	match tier:
		0:
			fx_budget_us = 4000
			fx_far = 260.0
			fx_live = 420
		1:
			fx_budget_us = 2500
			fx_far = 160.0
			fx_live = 260
		_:
			fx_budget_us = 1800
			fx_far = 120.0
			fx_live = 190
	if tier > 0:
		soft_us = 8000
	var dk: Object = opts.get("dk")
	if dk != null and soft_us > 0:
		dk.set("soft_us", soft_us)
		(dk as Node).process_priority = 50      # 最后做：看别的脚本剩下多少时间
	_build_steps()
	HeroFx.gate = _gate
	get_window().size_changed.connect(_on_resize)
	RenderingServer.frame_post_draw.connect(_post)
	if _forced >= 0:
		_go(_forced, "命令行钉死")


func _exit_tree() -> void:
	if HeroFx.gate == _gate:
		HeroFx.gate = Callable()
	var dk: Variant = opts.get("dk")
	if is_instance_valid(dk):
		(dk as Object).set("soft_us", 0)
	if _root != null and is_instance_valid(_root):
		_root.child_entered_tree.disconnect(_fx_in)
		_root.child_exiting_tree.disconnect(_fx_out)
	_root = null
	# 画面设置还原：3D 分辨率 / 投影是全局 / 关卡外也用的
	while not _stack.is_empty():
		_pop()
	if RenderingServer.frame_post_draw.is_connected(_post):
		RenderingServer.frame_post_draw.disconnect(_post)
	if get_window().size_changed.is_connected(_on_resize):
		get_window().size_changed.disconnect(_on_resize)


# ---------- 档位 ----------

func _build_steps() -> void:
	var vp := get_viewport()
	_base["scale"] = vp.scaling_3d_scale
	var sun: DirectionalLight3D = opts.get("sun")
	var env: Environment = opts.get("env")
	# 兼容渲染器（网页 / 手机）里，投影开关、级联数、泛光开关都是着色器的编译开关：一改，场上每种材质当场重编一遍
	# （网页实测一次卡 1~5 秒）。所以那边只用不动着色器的档：特效 / 碎块、投影距离、3D 分辨率、关卡自己的；这三样只在桌面用
	var full := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_steps.append(["特效和碎块 ×0.65", func(on: bool) -> void: _load(0.65 if on else 1.0)])
	if sun != null:
		var md := sun.directional_shadow_mode
		var dist := sun.directional_shadow_max_distance
		_steps.append(["投影近一半" + ("、少级联" if full else ""), func(on: bool) -> void:
			sun.directional_shadow_max_distance = dist * 0.55 if on else dist
			if full:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else md])
	_steps.append(["3D 分辨率 ×0.85", func(on: bool) -> void: _scale(0.85 if on else 1.0), true])
	for s: Array in (opts.get("steps", []) as Array):
		_steps.append(s)
	_steps.append(["特效和碎块 ×0.4", func(on: bool) -> void:
		_load(0.4 if on else 0.65)
		if full and env != null and bool(_base.get("glow", env.glow_enabled)):
			_base["glow"] = true
			env.glow_enabled = not on])
	_steps.append(["3D 分辨率 ×0.7", func(on: bool) -> void: _scale(0.7 if on else 0.85), true])
	if sun != null and full:
		_steps.append(["投影关", func(on: bool) -> void: sun.shadow_enabled = not on])
	_steps.append(["3D 分辨率 ×0.55", func(on: bool) -> void: _scale(0.55 if on else 0.7), true])


func _load(k: float) -> void:
	fx_k = k
	var dk: Object = opts.get("dk")
	if dk != null and is_instance_valid(dk):
		dk.set("load_k", k)


var _scale_k := 1.0

func _scale(k: float) -> void:
	_scale_k = k
	get_viewport().scaling_3d_scale = maxf(float(_base["scale"]) * k, 0.25)


## 窗口大小变了：main 会按新窗口重算 3D 缩放（同一个信号），等它算完再乘上我们的
func _on_resize() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_base["scale"] = get_viewport().scaling_3d_scale
	_scale(_scale_k)


## 收一档：cpu = 主线程卡，跳过「只省显卡」的档。收不动了返回 false
func _push(cpu: bool) -> bool:
	for i in _steps.size():
		if _stack.has(i) or (cpu and (_steps[i] as Array).size() > 2 and bool(_steps[i][2])):
			continue
		(_steps[i][1] as Callable).call(true)
		_stack.append(i)
		lv = _stack.size()
		stats["lv_max"] = maxi(int(stats["lv_max"]), lv)
		return true
	return false


func _pop() -> void:
	if _stack.is_empty():
		return
	(_steps[int(_stack.pop_back())][1] as Callable).call(false)
	lv = _stack.size()


func _say(why: String) -> void:
	if log_on:
		print("[perf] 第 %d 档 / %d（%s）%s" % [lv, _steps.size(), why, "· " + str(_steps[int(_stack[-1])][0]) if lv > 0 else "· 满画面"])


func _go(to: int, why: String) -> void:
	to = clampi(to, 0, _steps.size())
	if to == lv:
		return
	while lv < to:
		if not _push(false):
			break
	while lv > to:
		_pop()
	_say(why)


func _post() -> void:
	if _f0 > 0:
		_busy = float(Time.get_ticks_usec() - _f0) / 1000.0


func step_names() -> Array:
	var o: Array = []
	for s: Array in _steps:
		o.append(s[0])
	return o


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	_f0 = Time.get_ticks_usec()
	if soft_us > 0:
		var dk: Variant = opts.get("dk")
		if is_instance_valid(dk):
			(dk as Object).set("frame_t0", _f0)
	var c3 := get_viewport().get_camera_3d()
	if c3 != null:
		_cam = c3.global_position
		_fwd = -c3.global_basis.z
	if Vfx.root != _root:
		_hook_root()
	if not _q.is_empty():
		_drain()
	_t += dt
	if _forced >= 0 or _t < 4.0 or (_t < 180.0 and tier > 0 and _warming()):
		return
	_govern(dt * 1000.0)


## 开机预热（warmup.gd）还在画：那会儿一帧一帧都是现编着色器，不算数
func _warming() -> bool:
	var m := get_tree().current_scene
	return m != null and bool(m.get("_warm")) and not Warm.done


func _govern(ms: float) -> void:
	if ms > 120.0:       # 载入 / 切后台 / 现编着色器的大停顿：不是画得太多，这个窗口作废，歇一秒再看
		_win_t = -1.0
		_n = 0
		_slow = 0
		_slow_cpu = 0
		_sum = 0.0
		return
	if _win_t < 0.0:
		_win_t = minf(_win_t + ms * 0.001, 0.0)
		return
	_n += 1
	_sum += ms
	if ms > SLOW_MS:
		_slow += 1
		if _busy > TARGET_MS * 0.8:
			_slow_cpu += 1
	_win_t += ms * 0.001
	if _win_t < WIN or _n < 12:
		return
	var share := float(_slow) / float(_n)
	var avg := _sum / float(_n)
	var cpu := _slow_cpu * 2 > _slow
	_win_t = 0.0
	_n = 0
	_slow = 0
	_slow_cpu = 0
	_sum = 0.0
	# 浏览器 / 系统锁 30 帧（省电模式）：帧间隔死死钉在 33 毫秒，收再多画面也没用 —— 认出来就放回去、不再收
	if absf(avg - 33.3) < 1.2 and share > 0.95:
		_cap_n += 1
		if _cap_n >= 6 and not _capped:
			_capped = true
			_go(0, "锁 30 帧")
		if _capped:
			return
	else:
		_cap_n = 0
		_capped = false
	if share > DOWN_SHARE:
		_good_t = 0.0
		if _t - _last_up < 6.0:
			_up_wait = minf(_up_wait * 2.0, 80.0)
		var was := lv
		for _i in (2 if avg > 28.0 else 1):
			_push(cpu)
		if lv > was:
			stats["down"] = int(stats["down"]) + 1
			_say("掉帧 %d%%、平均 %.1f ms、%s卡" % [int(share * 100.0), avg, "主线程" if cpu else "显卡"])
	elif share < UP_SHARE:
		_good_t += WIN
		if lv > 0 and _good_t >= _up_wait:
			_good_t = 0.0
			_last_up = _t
			stats["up"] = int(stats["up"]) + 1
			_go(lv - 1, "稳了 %.0f 秒" % _up_wait)
	else:
		_good_t = 0.0


# ---------- 技能特效预算 ----------

func _img(p: Vector3) -> Vector3:
	var per := float(opts.get("period", 0.0))
	if per <= 0.0:
		return p
	return Vector3(p.x - per * roundf((p.x - _cam.x) / per), p.y, p.z - per * roundf((p.z - _cam.z) / per))


## HeroFx.remote 来问：返回 true = 它自己放；这里一律自己放（好量时间）或接管，返回 false
func _gate(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> bool:
	stats["fx"] = int(stats["fx"]) + 1
	var to := _img(pos) - _cam
	var d := to.length()
	if d > fx_far * lerpf(0.6, 1.0, fx_k) or (d > 30.0 and to.dot(_fwd) < -0.2 * d):
		stats["fx_far"] = int(stats["fx_far"]) + 1
		return false
	if d > 26.0 and _alive() > int(float(fx_live) * fx_k):
		stats["fx_live"] = int(stats["fx_live"]) + 1
		return false
	var fr := Engine.get_process_frames()
	if fr != _fr:
		_fr = fr
		_spent = 0
	if _spent < _fx_budget() and _q.is_empty() and (soft_us == 0 or Time.get_ticks_usec() - _f0 < soft_us):
		_play(kind, pos, dir, roll, col)
	elif _q.size() < FX_QUEUE:
		stats["fx_deferred"] = int(stats["fx_deferred"]) + 1
		_q.append([kind, pos, dir, roll, col, _t])
	else:
		stats["fx_old"] = int(stats["fx_old"]) + 1
	return false


## 场上活着的特效有几个。特效都挂在 Vfx.root 下面，但那里还挂着怪、掉落物、搜点这些常驻的 —— 只数最近 6 秒里冒出来的
var _root: Node = null
var _born := {}              # 节点号 → 几时冒出来的
var _alive_n := 0
var _alive_t := -1.0

func _alive() -> int:
	if _t - _alive_t < 0.1:
		return _alive_n
	_alive_t = _t
	var n := 0
	for id: int in _born:
		if _t - float(_born[id]) < 6.0:
			n += 1
	_alive_n = n
	return n


func _hook_root() -> void:
	if _root != null and is_instance_valid(_root):
		_root.child_entered_tree.disconnect(_fx_in)
		_root.child_exiting_tree.disconnect(_fx_out)
	_root = Vfx.root
	_born.clear()
	if _root != null:
		_root.child_entered_tree.connect(_fx_in)
		_root.child_exiting_tree.connect(_fx_out)


func _fx_in(n: Node) -> void:
	_born[n.get_instance_id()] = _t


func _fx_out(n: Node) -> void:
	_born.erase(n.get_instance_id())


func _fx_budget() -> int:
	return int(float(fx_budget_us) * fx_k)


func _play(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	var t0 := Time.get_ticks_usec()
	HeroFx.play(kind, pos, dir, roll, col)
	var us := Time.get_ticks_usec() - t0
	_spent += us
	stats["fx_played"] = int(stats["fx_played"]) + 1
	stats["fx_us"] = int(stats["fx_us"]) + us
	stats["fx_max_us"] = maxi(int(stats["fx_max_us"]), us)


func _drain() -> void:
	var fr := Engine.get_process_frames()
	if fr != _fr:
		_fr = fr
		_spent = 0
	var i := 0
	while i < _q.size() and (_spent == 0 or _spent < _fx_budget()):
		var e: Array = _q[i]
		i += 1
		if not HeroFx.ok():
			break
		if _t - float(e[5]) > FX_AGE and (_img(e[1]) - _cam).length() > 26.0:
			stats["fx_old"] = int(stats["fx_old"]) + 1
			continue
		_play(e[0], e[1], e[2], e[3], e[4])
	_q = _q.slice(i)

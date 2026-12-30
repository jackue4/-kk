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

const Quality := preload("res://scripts/quality.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const FxBatch := preload("res://scripts/nova_fx/fx_batch.gd")
const Warm := preload("res://scripts/warmup.gd")

const TARGET_MS := 1000.0 / 60.0
const DOWN_SHARE := 0.08                # 一个窗口里掉帧的占到这么多 → 收一档
const UP_SHARE := 0.015                 # 连着好几秒掉帧的不到这么多 → 试着放一档
const UP_SHARE_PHONE := 0.04            # 手机：浏览器自己每秒会漏掉一两次屏幕刷新，和画面轻重无关。一次都不许漏就永远放不回来
const UP_LAG := 1.03                    # 手机放回来还要平均帧间隔贴着目标，确实有余量
const WIN := 1.0                        # 窗口（秒）
const LAG := 1.05                       # 手机：一个窗口平均比一帧慢这么多，就算没有一帧慢到 20.8 毫秒也算跟不上
const LAG_FAR := 1.12                   # 收过一档、下一个窗口平均还慢这么多，直接收到分辨率那一档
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
var _busy_sum := 0.0                    # 窗口里主线程一共忙了多少毫秒
var _lag_n := 0                         # 连着几个窗口显卡跟不上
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
# PF-151：真实停顿和连续超慢帧都会超过 120 毫秒，需保留前台长帧的邻近记录。挂起和失焦可能交错到达。
var _long_left := 0.0
var _paused := false
var _unfocused := false
# 建场和预热并不代表可玩场景负载，不能消耗玩家的初始画质。
var _transitioning := false
var _transition_host: Node
var _near_30 := 0
var _cam := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _fr := -1
var _spent := 0
var _q: Array = []                      # 排着的特效 [画面号, 位置, 方向, 滚转, 颜色, 几时排的]
# PF-115：固定档只收两档特效和碎块，关卡插入的步骤数可变，不能写死序号。
var _fx_steps: Array[int] = []
var _map_steps: Array[int] = []
# PF-182：特效和破坏的每帧时限按目标帧率给。画质升降仍按 60 帧判断，免得高刷屏的电脑被提前收画面。
var _by_rate := true
var _aim := TARGET_MS
var _aim_left := 0
var _aim_cap := -1
var _pace := 1.0                        # 弱显卡手机锁 30 帧时每帧的时限放宽几倍
var _fx_soft := 0                       # 这一帧脚本花过这么多微秒，别人的招式就排到下一帧。电脑也看
var _screen_hz := 0.0
var _fast_screen := false               # 浏览器和手机读不准刷新率，连着跑出过高帧才算高刷屏
var _quick := 0
# PF-182：弱显卡手机以稳 30 帧为准，够 30 帧就不收画面（用户 2026-12-23 定：稳 30 帧的前提下画质尽量高）。
# 原来按 60 帧收，K20 卡在主线程上，收分辨率一点不快，却一路收到了 0.37。
var _calm := false
var _phys0 := 0                         # 这一帧第一个物理步的开头（微秒），0 = 没有物理步
# PF-156：建场时稳帧先于生活区挂载，只在行人确实存在时插入一档。纯道具和仅核心的房间不占降档窗口。
var _city_life: Node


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
	# 主场景通常先盖幕再挂关卡，连信号还要同步一次当前值。独立地图和测试场景可以没有这个信号。
	var host := get_tree().current_scene
	if host != null and host.has_signal(&"scene_switching_changed"):
		_transition_host = host
		host.connect(&"scene_switching_changed", _on_transition)
		_on_transition(bool(host.get("_switching")))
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
	_fx_soft = soft_us
	_by_rate = not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_calm = Quality.calm()
	set_physics_process(_calm)
	if _by_rate:
		_screen_hz = DisplayServer.screen_get_refresh_rate()
		_set_aim()
	var dk: Object = opts.get("dk")
	if dk != null and soft_us > 0:
		dk.set("soft_us", soft_us)
		(dk as Node).process_priority = 50      # 最后做：看别的脚本剩下多少时间
	_build_steps()
	# 房间接入时也允许生活区先建，重复绑定不增加步骤。
	var life := get_parent().get_node_or_null("CityLife")
	if life != null and life.has_method("set_far_budget") and is_instance_valid(life.get("folk")):
		bind_city_life(life)
	HeroFx.gate = _gate
	RenderingServer.frame_post_draw.connect(_post)
	if _forced >= 0:
		_go(_forced, "命令行钉死")


func _exit_tree() -> void:
	# 切图取消后旧视图可能继续存在；离树时必须停收新场景的信号。
	if is_instance_valid(_transition_host) and _transition_host.is_connected(&"scene_switching_changed", _on_transition):
		_transition_host.disconnect(&"scene_switching_changed", _on_transition)
	_transition_host = null
	if HeroFx.gate == _gate:
		HeroFx.gate = Callable()
	var dk: Variant = opts.get("dk")
	if is_instance_valid(dk):
		(dk as Object).set("soft_us", 0)
	if _root != null and is_instance_valid(_root):
		_root.child_entered_tree.disconnect(_fx_in)
		_root.child_exiting_tree.disconnect(_fx_out)
	_root = null
	# 逐档撤销使两个系数都回到 1，回城时由画质入口恢复最近一次基准。
	while not _stack.is_empty():
		_pop()
	# 先退出稳帧的情况也要解除旧视图绑定，防止重进复用上轮裁剪。
	if is_instance_valid(_city_life):
		unbind_city_life(_city_life)
	if RenderingServer.frame_post_draw.is_connected(_post):
		RenderingServer.frame_post_draw.disconnect(_post)


# ---------- 档位 ----------

func _build_steps() -> void:
	var sun: DirectionalLight3D = opts.get("sun")
	var env: Environment = opts.get("env")
	# 兼容渲染器（网页 / 手机）里，投影开关、级联数、泛光开关都是着色器的编译开关：一改，场上每种材质当场重编一遍
	# （网页实测一次卡 1~5 秒）。所以那边只用不动着色器的档：特效 / 碎块、投影距离、3D 分辨率、关卡自己的；这三样只在桌面用
	var full := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	_fx_steps.append(_steps.size())
	_steps.append(["特效和碎块 ×0.65", func(on: bool) -> void: _load(0.65 if on else 1.0)])
	if sun != null:
		_steps.append(["投影近一半" + ("、少级联" if full else ""), func(on: bool) -> void:
			Quality.set_dynamic_shadow(sun, 0.55 if on else 1.0)])
	_steps.append(["3D 分辨率 ×0.85", func(on: bool) -> void: _scale(0.85 if on else 1.0), true])
	for s: Array in (opts.get("steps", []) as Array):
		_map_steps.append(_steps.size())
		_steps.append(s)
	_fx_steps.append(_steps.size())
	_steps.append(["特效和碎块 ×0.4", func(on: bool) -> void:
		_load(0.4 if on else 0.65)
		if full and env != null:
			Quality.set_dynamic_glow(env, on)])
	_steps.append(["3D 分辨率 ×0.7", func(on: bool) -> void: _scale(0.7 if on else 0.85), true])
	if sun != null and full:
		# 关投影这一步总在缩短距离之后撤回，开关也要服从面板的最新选择。
		_steps.append(["投影关", func(on: bool) -> void: Quality.set_dynamic_shadow(sun, 0.55, on)])
	_steps.append(["3D 分辨率 ×0.55", func(on: bool) -> void: _scale(0.55 if on else 0.7), true])
	if _calm:
		# 这类手机从满分辨率起步，比 K20 还弱的要能多收一级
		_steps.append(["3D 分辨率 ×0.42", func(on: bool) -> void: _scale(0.42 if on else 0.55), true])


# 行人在第二级特效之前收放。只挪动该级及其后方的索引，不重放已执行过的投影、碎块和分辨率动作。
func bind_city_life(life: Node) -> void:
	# 同包基线同时还原采样和绘制预算，不能只跳过预热。
	if OS.get_cmdline_user_args().has("--pf156-baseline"):
		return
	if life == _city_life or not is_instance_valid(life) or not is_instance_valid(life.get("folk")):
		return
	if is_instance_valid(_city_life):
		unbind_city_life(_city_life)
	_city_life = life
	var slot := _fx_steps[1]
	_map_steps.append(slot)
	_steps.insert(slot, ["远处闲逛行人", _far_folk])
	_fx_steps[1] += 1
	for i in _stack.size():
		if int(_stack[i]) >= slot:
			_stack[i] = int(_stack[i]) + 1
	# 命令行强制档在生活区建好前就可能已钉住；插入后按最终顺序恢复指定档数。
	if _forced > slot and Quality.dynamic_allowed():
		_go(slot, "补挂生活区")
		_go(_forced, "补挂生活区")


func unbind_city_life(life: Node) -> void:
	if _city_life != life or life == null:
		return
	_far_folk(false)
	_city_life = null
	var slot := int(_map_steps.pop_back())
	_steps.remove_at(slot)
	_fx_steps[1] -= 1
	_stack.erase(slot)
	for i in _stack.size():
		if int(_stack[i]) > slot:
			_stack[i] = int(_stack[i]) - 1
	lv = _stack.size()


func _far_folk(on: bool) -> void:
	if is_instance_valid(_city_life):
		_city_life.call("set_far_budget", on and Quality.dynamic_allowed())


## 固定档暂停关卡自己的降档，切回自动时只重放仍在栈中的步骤。
func sync_map_steps() -> void:
	for i: int in _map_steps:
		if _stack.has(i):
			(_steps[i][1] as Callable).call(Quality.dynamic_allowed())


func _load(k: float) -> void:
	fx_k = k
	var dk: Object = opts.get("dk")
	if dk != null and is_instance_valid(dk):
		dk.set("load_k", k)


# 窗口变化由主场景提交新基准，稳帧不再监听同一信号或回读降档后的视口。
func _scale(k: float) -> void:
	Quality.set_dynamic_scale(get_viewport(), k)


## 收一档：cpu = 主线程卡，跳过「只省显卡」的档。收不动了返回 false
func _push(cpu: bool) -> bool:
	# 选中第一步才会执行回调并返回，同一次查找不必逐步查档；下一次收档仍读取面板最新选择。
	var allow_dynamic := Quality.dynamic_allowed()
	for i in _steps.size():
		if not allow_dynamic and not _fx_steps.has(i):
			continue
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


func _physics_process(_dt: float) -> void:
	if _phys0 == 0:
		_phys0 = Time.get_ticks_usec()


func _post() -> void:
	if _f0 > 0:
		_busy = float(Time.get_ticks_usec() - (_phys0 if _phys0 > 0 else _f0)) / 1000.0
	_phys0 = 0


func step_names() -> Array:
	var o: Array = []
	for s: Array in _steps:
		o.append(s[0])
	return o


# ---------- 每帧 ----------

# 暂停只打断采样，不撤掉已收的档和回升等待。恢复后不能把后台累计时间记成一次前台长帧。
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_paused = false
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_unfocused = true
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_unfocused = false
			# 窗口可能刚拖到另一块屏幕上。
			if _by_rate:
				_screen_hz = DisplayServer.screen_get_refresh_rate()
				_aim_left = 0
		NOTIFICATION_UNPAUSED:
			pass
		_:
			return
	_f0 = 0
	_interrupt_window()


# 网页限 30 / 60 时是浏览器那边在数拍子，引擎的 max_fps 不是它。测试直接写 max_fps 的照它算。
# 归不归浏览器数只看平台、启动参数和上限本身，上限没换就不重问。
var _cap_of := -1
var _cap_web := false

func _cap() -> int:
	var cap := Quality.frame_cap()
	if cap != _cap_of:
		_cap_of = cap
		_cap_web = Quality.FramePolicy.by_browser(cap)
	return cap if _cap_web else Engine.max_fps


# 开着垂直同步时，超过屏幕刷新率的帧不会出现，按屏幕给。不限帧或高刷按 120 帧给。
func _set_aim() -> void:
	_aim_left = 60
	_aim_cap = _cap()
	var hz := 120.0 if tier == 0 or _fast_screen else 60.0
	if tier == 0 and _screen_hz > 1.0:
		var sync := DisplayServer.window_get_vsync_mode()
		if sync == DisplayServer.VSYNC_ENABLED or sync == DisplayServer.VSYNC_ADAPTIVE:
			hz = minf(hz, _screen_hz)
	if _aim_cap > 0:
		hz = minf(hz, float(_aim_cap))
	_aim = 1000.0 / clampf(hz, 30.0, 120.0)
	_fx_soft = roundi(minf(_aim, TARGET_MS) * 480.0)
	if _calm:
		# 弱显卡手机锁 30 帧时一帧有两倍时间，脚本能花的也放宽，别人的招式和破坏每秒做的量才不变少
		_pace = 1.8 if _aim > 25.0 else 1.0
		soft_us = roundi(8000.0 * _pace)
		_fx_soft = soft_us
		var dk: Variant = opts.get("dk")
		if is_instance_valid(dk) and int((dk as Object).get("soft_us")) > 0:
			(dk as Object).set("soft_us", soft_us)


# 破坏这一帧要截断一栋楼，那一步拆不开，别人的招式让它一帧。排了 0.1 秒以上的不再让，免得等过时限被丢掉。
func _yield_cut() -> bool:
	if not _by_rate or (not _q.is_empty() and _t - float(_q[0][5]) > 0.1):
		return false
	var dk: Variant = opts.get("dk")
	return is_instance_valid(dk) and (dk as Object).has_method("cut_due") and bool((dk as Object).call("cut_due"))


func _process(dt: float) -> void:
	# 引擎可能截短慢帧的逻辑步长，复用预算计时器量相邻帧的实际间隔，不改特效使用的游戏时钟。
	var previous := _f0
	_f0 = Time.get_ticks_usec()
	if _by_rate:
		if tier > 0 and not _fast_screen and previous > 0:
			_quick = _quick + 1 if _f0 - previous < 11000 else maxi(_quick - 6, 0)
			if _quick >= 120:
				_fast_screen = true
				_aim_left = 0
		_aim_left -= 1
		if _aim_left <= 0 or _cap() != _aim_cap:
			_set_aim()
	if soft_us > 0 or _by_rate:
		var dk: Variant = opts.get("dk")
		if is_instance_valid(dk):
			if soft_us > 0:
				(dk as Object).set("frame_t0", _f0)
			if _by_rate:
				(dk as Object).set("frame_ms", _aim)
	if Vfx.root != _root:
		_hook_root()
	if not _q.is_empty() and not _yield_cut():
		_drain()
	_t += dt
	if _forced >= 0 or _t < 4.0 or previous == 0 or _paused or _unfocused:
		return
	# 开机预热期的首编不算慢帧。完成标记可直接排除预热，避免此后三分钟每帧查场景和动态属性。
	if _t < 180.0 and tier > 0 and not Warm.done:
		var m := get_tree().current_scene
		if m != null and bool(m.get("_warm")):
			return
	_govern(float(_f0 - previous) * 0.001)


func _clear_window() -> void:
	_win_t = 0.0
	_n = 0
	_slow = 0
	_slow_cpu = 0
	_busy_sum = 0.0
	_sum = 0.0
	_near_30 = 0


func _on_transition(active: bool) -> void:
	# 只截断采样，不撤销已有档和回升等待。撤幕首帧没有可比较的前一帧，下一帧就能正常计时。
	_transitioning = active
	_f0 = 0
	if active:
		_interrupt_window(_paused or _unfocused)


func _interrupt_window(quarantine := true) -> void:
	# 两侧窗口不连续，不能拼成六个锁帧窗或一次稳定回升。
	_clear_window()
	_win_t = -WIN if quarantine else 0.0
	_long_left = 0.0
	_lag_n = 0
	_good_t = 0.0
	_cap_n = 0
	_capped = false


func _govern(ms: float) -> void:
	# 只暂停画质判断。相机、特效队列和破坏帧预算仍在 _process 里逐帧更新。
	if _paused or _unfocused or _transitioning:
		return
	# 前台第一次大停顿仍丢弃当前窗并隔离一秒。间隔不足一秒就再次出现，说明并非单次卡顿；
	# 从第二个长帧起按真实负载统计，否则慢机每帧都会重新进入隔离，永远凑不齐一窗。
	if ms > 120.0:
		if _long_left <= 0.0:
			_interrupt_window()
			_long_left = WIN
			return
		_long_left = WIN
		_win_t = maxf(0.0, _win_t)
	elif _long_left > 0.0:
		_long_left = maxf(0.0, _long_left - ms * 0.001)
	if _win_t < 0.0:
		_win_t = minf(_win_t + ms * 0.001, 0.0)
		return
	_n += 1
	_sum += ms
	_busy_sum += _busy
	# 长短帧交替也能均到约 33 毫秒，必须核实逐帧节奏才能把它当成系统限帧。
	if absf(ms - 1000.0 / 30.0) <= 2.5:
		_near_30 += 1
	# 主动限 30 时正常帧间隔就有 33 毫秒，不能在等系统锁帧确认的前五窗误降画质。
	# 弱显卡手机默认就限 30。玩家自己改成 60 的，照 60 帧收画面。
	var budget := TARGET_MS * 2.0 if _cap() == 30 or (_calm and _cap() == 0) else TARGET_MS
	if ms > budget * 1.25:
		_slow += 1
		# 弱显卡手机上引擎自己还有几毫秒没算进来，主线程占到这一帧的六成就算它卡
		if _busy > (ms * 0.6 if _calm else budget * 0.8):
			_slow_cpu += 1
	_win_t += ms * 0.001
	if _win_t < WIN or _n < 12:
		return
	var share := float(_slow) / float(_n)
	var avg := _sum / float(_n)
	var cpu := _slow_cpu * 2 > _slow
	# 每帧都只慢两三毫秒时，没有一帧够得上「掉帧」，画面却一直停在 50 帧。黑鲨 4S 百人齐放就是这样，
	# 而那种时候省特效和投影几乎没用（49.0 → 50.3 → 50.0 帧），收分辨率才有用（58.5 帧）。
	# 只看手机，而且要显卡慢：主线程自己占满的走原来的判断。弱机按 30 帧算，不走这条。
	var lag := tier > 0 and not _calm and budget < TARGET_MS * 1.5 and avg > budget * LAG and _busy_sum / float(_n) < budget * 0.8
	var near_30 := absf(avg - 33.3) < 1.2 and _near_30 >= 0.95 * _n
	_clear_window()
	# 锁 30 只说明当前档稳定，不代表有余量一次性放开全部画面。确认后走同一条逐档回升路径。
	if near_30:
		_cap_n += 1
		if _cap_n == 6:
			_capped = true
			_good_t = 0.0
			_say("确认锁 30 帧，保留原档")
			return
	else:
		_cap_n = 0
		_capped = false
	if not _capped and (share > DOWN_SHARE or lag):
		_good_t = 0.0
		var was := lv
		for _i in (2 if avg > budget * 1.68 else 1):
			_push(cpu)
		# 头一个慢窗照旧只收一档，免得偶尔一下就看出画面变了；收了还慢，说明省特效没用
		_lag_n = _lag_n + 1 if lag and not cpu else 0
		if _lag_n > 1 and avg > budget * LAG_FAR and Quality.dynamic_allowed():
			while lv > was and not _stack.slice(was).any(func(i: int) -> bool: return (_steps[i] as Array).size() > 2) and _push(false):
				pass
		if lv > was:
			# 一次回升失败只延长一次等待，不能被接下来的每个慢窗连续翻倍。
			if _t - _last_up < 6.0:
				_up_wait = minf(_up_wait * 2.0, 80.0)
				_last_up = -1.0e9
			stats["down"] = int(stats["down"]) + 1
			_say("掉帧 %d%%、平均 %.1f ms、%s卡" % [int(share * 100.0), avg, "主线程" if cpu else "显卡"])
	elif _capped or share < UP_SHARE or (tier > 0 and not _calm and share < UP_SHARE_PHONE and avg < budget * UP_LAG):
		_lag_n = 0
		_good_t += WIN
		if lv > 0 and _good_t >= _up_wait:
			_good_t = 0.0
			_last_up = _t
			stats["up"] = int(stats["up"]) + 1
			_go(lv - 1, "稳了 %.0f 秒" % _up_wait)
	else:
		_lag_n = 0
		_good_t = 0.0


# ---------- 技能特效预算 ----------

# 镜头只有筛别人的特效时才用，用到的那一帧取一次。
var _cam_fr := -1

func _look() -> void:
	var fr := Engine.get_process_frames()
	if fr == _cam_fr:
		return
	_cam_fr = fr
	var c3 := get_viewport().get_camera_3d()
	if c3 != null:
		_cam = c3.global_position
		_fwd = -c3.global_basis.z


func _img(p: Vector3) -> Vector3:
	var per := float(opts.get("period", 0.0))
	if per <= 0.0:
		return p
	return Vector3(p.x - per * roundf((p.x - _cam.x) / per), p.y, p.z - per * roundf((p.z - _cam.z) / per))


## HeroFx.remote 来问：返回 true = 它自己放；这里一律自己放（好量时间）或接管，返回 false
func _gate(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> bool:
	stats["fx"] = int(stats["fx"]) + 1
	_look()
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
	if _spent < _fx_budget() and _q.is_empty() and (_fx_soft == 0 or Time.get_ticks_usec() - _f0 < _fx_soft) and not _yield_cut():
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
	# 高刷屏每帧按帧时折算，每秒合计不变。排久了放回整份，远处的招式不会因为折算多等而被丢掉。
	var k := fx_k * _pace
	if _aim < TARGET_MS and (_q.is_empty() or _t - float(_q[0][5]) < 0.1):
		k *= _aim / TARGET_MS
	return int(float(fx_budget_us) * k)


func _play(kind: int, pos: Vector3, dir: Vector3, roll: float, col: Color) -> void:
	var t0 := Time.get_ticks_usec()
	# 这里只放别人的招：同一帧特效太多时，弱机先从别人的远处特效减起
	FxBatch.whose = FxBatch.OTHER
	HeroFx.play(kind, pos, dir, roll, col)
	FxBatch.whose = FxBatch.UNKNOWN
	var us := Time.get_ticks_usec() - t0
	_spent += us
	stats["fx_played"] = int(stats["fx_played"]) + 1
	stats["fx_us"] = int(stats["fx_us"]) + us
	stats["fx_max_us"] = maxi(int(stats["fx_max_us"]), us)


func _drain() -> void:
	_look()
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
	# 预算已用尽时原队列未动，全部处理完也没有尾部要拷贝。只在部分消耗时复制剩下的原序请求。
	if i == _q.size():
		_q.clear()
	elif i > 0:
		_q = _q.slice(i)

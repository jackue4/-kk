extends Node
## 主城的稳帧：只在手机档，只调 3D 分辨率（界面不受影响）。关卡里归 pk_level.gd 管，主城原来没有，
## 走到广场中央的喷泉跟前显卡满载，黑鲨只剩 51 帧（NET-01，2026-12-30）。
## 主线程自己就忙不过来时不动：降分辨率没用。

const Quality := preload("res://scripts/quality.gd")
const Warm := preload("res://scripts/warmup.gd")
const STEPS: Array[float] = [1.0, 0.88, 0.78]
const SLOW_K := 1.05           # 一秒的平均帧长超过该有的这么多倍算跟不上
const BUSY_K := 0.72           # 主线程平均占到一帧的这么多，就不是显卡的事

var hub: Node3D
var main: Node
var lv := 0
var _on := false
var _t := 0.0
var _n := 0
var _busy := 0.0
var _f0 := 0
var _bad := 0
var _good := 0.0
var _wait := 15.0              # 稳够多久才放回一档，放回来又掉就翻倍
var _first := 0.0              # 开始收之前的平均帧长
var _check := false            # 刚收到底，等着看有没有用
var _rest := 0.0               # 收了没用：歇这么多秒再试


func _ready() -> void:
	process_priority = -200
	RenderingServer.frame_post_draw.connect(_post)


func _exit_tree() -> void:
	RenderingServer.frame_post_draw.disconnect(_post)
	if _on:
		Quality.set_dynamic_scale(get_viewport(), 1.0)


func _post() -> void:
	if _f0 > 0:
		_busy += float(Time.get_ticks_usec() - _f0) / 1000.0
	_f0 = 0


func _process(dt: float) -> void:
	var on := is_instance_valid(hub) and bool(hub.get("active")) and main != null and main.get("level") == null and not bool(main.get("_switching")) \
			and Quality.dynamic_allowed() and (Warm.done or not bool(main.get("_warm")))      # 手选档不动；开机预热那阵不算
	if on != _on:
		_on = on
		# 离开主城先还原，关卡的稳帧从满分辨率接手；回来接着用上次那一档，不再从头试
		Quality.set_dynamic_scale(get_viewport(), STEPS[lv] if on else 1.0)
		_clear()
	if not on or dt > 0.12:        # 切后台、开整页界面那种长停顿不算
		_clear()
		return
	_f0 = Time.get_ticks_usec()
	_t += dt
	_n += 1
	if _t < 1.0:
		return
	var avg := _t * 1000.0 / float(_n)
	var busy := _busy / float(_n)
	_clear()
	var cap := Quality.frame_cap()
	var aim := 1000.0 / float(mini(cap, 60) if cap > 0 else 60)      # 弱手机默认限 30 帧，33 毫秒就是满的
	_rest = maxf(_rest - 1.0, 0.0)
	if avg > aim * SLOW_K and busy < aim * BUSY_K:
		_good = 0.0
		_bad += 1
		if _bad < 2 or _rest > 0.0:
			return
		_bad = 0
		if lv < STEPS.size() - 1:
			if lv == 0:
				_first = avg
			_go(lv + 1)
			_check = lv == STEPS.size() - 1
		elif _check:
			_check = false
			if avg > _first * 0.97:      # 省电模式把屏幕锁在 30 帧之类：收到底也没快，白白变糊，放回去
				_rest = 120.0
				_go(0)
	else:
		_bad = 0
		_check = false
		_good += 1.0
		if lv > 0 and avg < aim * 1.02 and _good >= _wait:
			_good = 0.0
			_wait = minf(_wait * 2.0, 240.0)
			_go(lv - 1)


func _clear() -> void:
	_t = 0.0
	_n = 0
	_busy = 0.0
	_f0 = 0


func _go(to: int) -> void:
	lv = to
	Quality.set_dynamic_scale(get_viewport(), STEPS[lv])
	print("[perf] 主城 3D 分辨率 ×%.2f" % STEPS[lv])

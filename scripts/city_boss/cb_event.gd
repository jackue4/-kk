extends "res://scripts/boss_kit/bk_event.gd"
## 涩谷 Boss「晶渊巨像」随机降临活动（2026-12-10 用户：「boss 变成随机概率出现，作为一个活动，当 boss 要出现的时候，
## 全屏播报一个顶部的 1 分钟倒计时，提示」）。时间线 / 播报 / 联机都在 boss_kit/bk_event.gd（2026-12-15 抽成通用，东京铁塔也用），这里只填涩谷自己的。
## 试玩：`-- --cb-event[=秒]`；自检 `-- --cb-event-test`（cb_event_test.gd）。故意不写 class_name。


func _init() -> void:
	boss_name = "晶渊巨像"
	snd_warn = "boss_cg_arrive"
	where = "全向十字路口"
	warn_tip = "迎战或尽早撤离"
	flag = "--cb-event"
	test_path = "res://scripts/city_boss/cb_event_test.gd"


# SDK 只借用顶部播报画布。没有本地导演，倒计时以服务端模拟毫秒定相位，暂停或重连不自行开战。
var room_mirror := false
var room_tick := -1


func room_apply(frame: Dictionary) -> bool:
	var tick := int(frame.get("tick", -1))
	var next := ["IDLE", "WARN", "OPEN", "COOL"].find(frame.get("phase", ""))
	if not room_mirror or tick <= room_tick or next < 0 or not frame.has("endsAt"):
		return false
	room_tick = tick
	phase = next
	_warn_len = WARN
	_t = maxf(0.0, (WARN if phase == E.WARN else OPEN) - maxf(0.0, float(frame.endsAt) * 0.001 - tick * 0.05))
	_gone = maxf(0.0, float(frame.get("goneUntil", 0)) * 0.001 - tick * 0.05)
	_show = 1.0 if phase == E.WARN or (phase == E.OPEN and frame.get("director") == "WAIT") or _gone > 0.0 else 0.0
	if is_instance_valid(_c):
		_c.queue_redraw()
	return true


static var _lean: bool = OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _held := 0.0
var _mir_at := -1
var _mir := false


# 走一次表要问两三遍，同一帧里答案不变，问一次记住。
func _mirror() -> bool:
	var f := Engine.get_process_frames()
	if f != _mir_at:
		_mir_at = f
		_mir = super()
	return _mir


func _process(delta: float) -> void:
	if room_mirror:
		return
	# 手机 / 网页：等着掷、冷却中只是走表，一秒走四次。基类一次最多认 0.1 秒，多出来的先记进几只表
	if _lean and _show <= 0.0 and _gone <= 0.0 and (phase == E.IDLE or phase == E.COOL):
		_held += delta
		if _held < 0.25:
			return
		var more := minf(_held, 0.5) - 0.1
		_held = 0.0
		_t += more
		_beat -= more
		if phase == E.IDLE and _force < 0.0 and dir != null and is_instance_valid(dir) and bool(dir.get("auto")) and not _mirror():
			_roll -= more
		super(0.1)
		return
	# 牌子已经停稳：倒计时的数字本来就 33 毫秒才换一次。最后十秒会弹，照旧每帧
	if _lean and _show >= 1.0 and _gone <= 0.0 and left() > 10.5:
		_held += delta
		if _held < 0.030:
			return
		delta = minf(_held, 0.1)
		_held = 0.0
		super(delta)
		return
	# 首领打着的时候屏幕上没有播报，攒几帧走一次。原来一次最多认 0.1 秒，攒的不超过它
	if _lean and _show <= 0.0 and _gone <= 0.0 and phase != E.WARN:
		if _held > 0.0 and _held + delta > 0.1:
			super(_held)
			_held = 0.0
			super(delta)
			return
		_held += delta
		if _held < 0.06:
			return
		delta = _held
	_held = 0.0
	super(delta)

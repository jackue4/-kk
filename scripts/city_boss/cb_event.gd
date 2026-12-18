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


func _process(delta: float) -> void:
	if not room_mirror:
		super(delta)

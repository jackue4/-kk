extends "res://scripts/tt_boss/tb_event.gd"
## 烛阴降临播报。只按服务端时间线走，不掷骰、不开打。

var room_tick := -1
var _busy := false


func room_apply(line: Dictionary) -> bool:
	var tick := int(line.get("tick", -1))
	var next := ["IDLE", "WARN", "OPEN", "COOL"].find(str(line.get("phase", "")))
	if tick <= room_tick or next < 0 or not line.has("endsAt"):
		return false
	room_tick = tick
	var turned := next != phase
	phase = next
	var span := WARN if phase == E.WARN else OPEN
	_warn_len = WARN
	_t = maxf(0.0, span - maxf(0.0, float(line.endsAt) * 0.001 - tick * 0.05))
	_gone = maxf(0.0, float(line.get("goneUntil", 0)) * 0.001 - tick * 0.05)
	_busy = str(line.get("director", "WAIT")) != "WAIT"
	# 中途进来只接倒计时，不补播早已过去的大字。
	if turned and _t < 1.5 and is_instance_valid(_band):
		if phase == E.WARN:
			_band.call("play", "%s 来袭" % boss_name, VK.PINK, "%d 秒后降临 · %s" % [int(left()), where], "警")
			Sfx.play(snd_warn, 1.0, 0.6)
		elif phase == E.OPEN:
			if not _busy:
				_band.call("play", "%s 降临" % boss_name, VK.PINK, "%s · 靠近即开战" % where, "临")
			Sfx.play(snd_warn, 2.0, 0.5)
	return true


func _process(delta: float) -> void:
	_t += delta
	_gone = maxf(_gone - delta, 0.0)
	var on := phase == E.WARN or (phase == E.OPEN and not _busy) or _gone > 0.0
	_show = move_toward(_show, 1.0 if on else 0.0, delta * 3.0)
	if is_instance_valid(_c):
		_c.queue_redraw()

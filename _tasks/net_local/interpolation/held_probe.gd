extends SceneTree
## 通过编辑器侧车验证持续按键，不指定起手序号、燃料、结束时刻或战斗结果。
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const View := preload("res://scripts/net_v2/sync.gd")
var _wire := Desktop.new()
var _view := View.new()
var _stage := 0
var _deadline := 0
var _start := -1
var _key := 0
var _original := 0
var _confirmed := 0


func _initialize() -> void:
	_deadline = Time.get_ticks_msec() + 25000
	_wire.received.connect(_packet)
	_view.notice.connect(_notice)
	if not _wire.start():
		_finish("侧车未启动")


func _notice(event: Dictionary) -> void:
	if int(event.get("kind", -1)) == View.Event.CAST and int(event.id) == _view.self_id and event.get("ok") == true:
		_confirmed += 1


func _finish(error := "") -> void:
	if _stage < 0:
		return
	print("PF42C2B ", JSON.stringify({"stage": "held-done" if error.is_empty() else "held-error",
			"at": _stage, "reason": error, "result": _view.result, "confirmed": _confirmed}))
	_stage = -1
	_wire.leave()
	quit(0 if error.is_empty() else 1)


func _packet(kind: String, h: Dictionary, rows: PackedFloat32Array) -> void:
	if _stage < 0:
		return
	_view.control(kind, h)
	if kind == "error":
		_finish("连接失败 " + str(h.get("message", "")).left(100))
	elif kind == "baseline":
		if not _view.baseline(h, rows) or not _wire.applied(_view.round_id):
			_finish("基线或战斗能力未就绪")
			return
		if _stage == 0:
			print("PF42C2B ", JSON.stringify({"stage": "enter", "sidecar": _wire.get("_sidecar_pid")}))
			_original = _view.round_id
			_stage = 1
		elif _stage == 5:
			if _view.round_id <= _original or _view.release_hold(_original, _key):
				_finish("旧轮松手未清")
				return
			_stage = 6
		_start = int(h.baselineTick)
	elif kind == "frame":
		if not _view.frame(h, rows):
			_finish("未接受本轮帧")
			return
		_view.displayed(_wire)


func _process(_dt: float) -> bool:
	if _stage < 0:
		return true
	if Time.get_ticks_msec() > _deadline:
		_finish("等待超时")
		return true
	if not _wire.ready or _view.render_tick < 0:
		return false
	var tick := _view.render_tick
	if _stage == 1 and tick >= _start + 18:
		_key = _view.hold(_wire, View.DRAGON_E, Vector3.FORWARD)
		if _key <= 0 or not _view.release_hold(_original, _key):
			_finish("点按暂存失败")
		else:
			_stage = 2
	elif _stage == 2 and _view.result == "release-sent" and _confirmed == 1:
		# 首次提前松手仍消耗吸气和最低喷射时长，等房间自然退场再取新起手号。
		_start = tick
		_stage = 3
	elif _stage == 3 and tick >= _start + 16:
		_key = _view.hold(_wire, View.DRAGON_E, Vector3.FORWARD)
		if _key <= 0:
			_finish("续燃暂存失败")
		else:
			_start = tick
			_stage = 4
	elif _stage == 4 and tick >= _start + 14 and _view.phase == View.Phase.HELD:
		_stage = 8
		if not _view.release_hold(_original, _key) or _view.release_hold(_original, _key):
			_finish("重复松手校验失败")
	elif _stage == 8 and _view.result == "release-sent" and _confirmed == 2:
		_stage = 7
		_start = tick
	elif _stage == 7 and tick >= _start + 5:
		_stage = 5
		if not _wire.resync():
			_finish("未提交恢复请求")
	elif _stage == 6 and tick >= _start + 3:
		_finish("" if _confirmed == 2 else "恢复重放起手")
	elif _view.result in ["expired", "cast-rejected", "busy", "bridge-rejected"]:
		_finish("施放或松手遭拒")
	return false

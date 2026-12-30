extends SceneTree
## 只允许隔离目录运行，避免写到玩家的画质偏好。命令行加 -- --fps-isolated。
const Quality := preload("res://scripts/quality.gd")
const Phone := preload("res://scripts/phone/ph_ctl.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
var checks := 0
var failures := 0


class Host extends Node3D:
	var _touch := false
	var _server_room := true
	var hud: Node
	var player: Node
	var net: Node
	var _room_navigation := true
	var _switching := false
	var _dying := false
	var touch: Node
	var level: Node
	var hub: Node


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 命令行标志本身不足以防误写，再确认独立用户目录。
	if not OS.get_cmdline_user_args().has("--fps-isolated") or not OS.get_user_data_dir().contains("fps-1221"):
		push_error("只在隔离的帧率测试目录运行")
		quit(2)
		return
	var host := Host.new()
	root.add_child(host)
	var ph := Phone.new()
	ph.main = host
	host.add_child(ph)
	Quality.start_frames()
	if OS.get_cmdline_user_args().has("--check-saved"):
		_check(Engine.max_fps == 120 and Quality.current() == "mid", "重启恢复手选")
	else:
		_check(Engine.max_fps == 0, "电脑默认不限")
	_check(Quality.platform_fps(false, {"ua":"Android"}) == 60, "安卓浏览器")
	_check(Quality.platform_fps(true, {}) == 60, "手机原生")
	_check(Quality.platform_fps(false, {"platform":"MacIntel", "touch":5}) == 60, "桌面模式平板")
	_check(Quality.platform_fps(false, {"platform":"Win32", "touch":5}) == 0, "触屏电脑")
	ph.open_phone()
	var panel := ph.phone
	_check(panel._page_to == 0 and ph.info().room, "联机共用手机首页")
	panel.tap("app_car")
	_check(ph.garage == null and panel._launch.is_empty(), "联机避开本机购买和车库")
	panel.tap("app_quality")
	_check(panel._page_to == 1, "从首页打开设置")
	for limit: int in [30, 60, 0, 120]:
		var old_id := Quality.current()
		panel.tap("q_fps_" + str(limit))
		_check(Engine.max_fps == limit and Quality.current() == old_id, "帧率与画质独立")
		panel.tap("q_low")
		_check(Quality.current() == "low" and Engine.max_fps == limit, "换画质不动帧率")
		Quality.apply(null, host)
		Quality.apply_frames(true)
		Quality.apply_frames()
		_check(Engine.max_fps == limit and ph.info().fps == limit, "切图与前台恢复")
		if limit == 30:
			var pk := Perf.attach(root, {"tier": 2}) as Perf
			for i in 160:
				pk._govern(33.35)
			_check(pk.lv == 0, "主动限帧不应被当成持续慢帧")
			for i in 30:
				pk._govern(60.0)
			_check(pk.lv > 0, "真实过载仍应降档")
			pk.free()
	panel.tap("q_mid")
	Quality._frame.compat = true
	Quality.apply_frames()
	_check(Engine.max_fps == 30 and Quality.auto_target() == "low", "兼容自动低档")
	for id: String in ["low", "auto", "high"]:
		panel.tap("q_" + id)
		panel.tap("q_fps_120")
		Quality.measure_unlimited()
		_check(Engine.max_fps == 30 and ph.info().fps_locked, "兼容包不能绕过上限")
		if id != "high":
			_check(Quality.value("shadow", 1) == 0 and not Quality.value("glow", true), "低档关阴影与辉光")
	Quality._frame.compat = false
	panel.tap("q_back")
	_check(panel._page_to == 0 and ph.garage == null, "设置返回同一首页")
	ph.close_phone()
	ph.room_mode = false
	ph.open_phone()
	ph.phone.tap("d_gear")
	_check(ph.phone._page_to == 1 and not ph.info().room, "单机保留车库并共用设置")

	host.free()
	print("PF97 FRAMES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

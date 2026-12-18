extends SceneTree
## PF-36i2 L2 真服探针：经桌面传输（desktop.gd + 侧车）连 offline_real_check.mjs 起的临时独立服，
## 核对本人视图里的离线结果 offline，并用 hub_hall.gd 的子类（只截获 _later 飘字，不进场景树）跑真实的
## _settle_offline / _remote_offline / _offline_tip，统计离线提示次数。只由 offline_real_check.mjs 启动。
## 模式 --phase=r1：首登发放 → 等服务端断线重连 → 主动退出 → 等主控放行后立即重登；--phase=r3：9 小时离线截到 8 小时。

const Profile := preload("res://scripts/raid_profile.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const Prog := preload("res://scripts/progression.gd")
const WAIT_MS := 40000


## 包一层真实桌面传输：收到基线时确认，并记录连接状态的掉线与恢复次数。
class Link:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var net: RefCounted
	var drops := 0
	var readies := 0
	var _up := false
	var ready: bool:
		get:
			return net != null and bool(net.get("ready"))

	func _init(transport: RefCounted) -> void:
		net = transport
		net.connect("received", _relay)

	func _relay(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
		if kind == "baseline":
			net.call("applied", int(header.get("recoveryId", 0)))
		if kind == "state":
			var now_up: bool = header.get("state") == "ready"
			if now_up and not _up:
				readies += 1
			elif not now_up and _up:
				drops += 1
			_up = now_up
		received.emit(kind, header, positions)

	func account_action(_intent: Dictionary) -> bool:
		return false


## 主城子类：不进场景树，只把延后飘字记下来；离线结算、去重、文案全部走 hub_hall.gd 原实现。
class Hub:
	extends "res://scripts/hub_hall.gd"
	var tips: Array[String] = []

	func _later(text: String, _hold := 1.6) -> void:
		tips.append(text)


var _net: RefCounted
var _link: Link
var _hub := Hub.new()
var _phase := ""
var _ctl := ""
var _failed := false
var _step := ""


func _initialize() -> void:
	_run.call_deferred()


func _mark(event: String, extra: Dictionary = {}) -> void:
	var row := {"event": event, "step": _step}
	row.merge(extra)
	print("PF36I2 " + JSON.stringify(row))


func _fail(message: String) -> void:
	if not _failed:
		_failed = true
		_mark("error", {"message": message})


func _check(condition: bool, label: String) -> bool:
	if not condition:
		_fail(label)
	return condition


func _until(cond: Callable, label: String, ms := WAIT_MS) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(cond.call()):
		if Time.get_ticks_msec() - t0 > ms:
			_fail("等待超时 " + label)
			return false
		await process_frame
	return true


func _settle_frames(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


## 主控（mjs）核完 KV 后在控制目录放一个同名文件放行下一步。
func _go(name: String) -> bool:
	var path := _ctl.path_join(name)
	return await _until(func() -> bool: return FileAccess.file_exists(path), "主控放行 " + name, 60000)


func _offline_tips() -> Array[String]:
	var out: Array[String] = []
	for t: String in _hub.tips:
		if t.begins_with("离线闭关"):
			out.append(t)
	return out


func _view() -> Dictionary:
	var actions := Profile.remote_actions()
	if actions == null:
		return {}
	return {"lv": actions.field("lv", -1), "xp": actions.field("xp", -1.0), "realm": actions.field("realm", -1),
			"offline": actions.field("offline", {}), "hasOffline": actions.field("offline", null) != null}


func _connect() -> bool:
	_net = Desktop.new()
	_link = Link.new(_net)
	Profile.bind_remote(_link)
	# 视图未到时就进主城：_remote_offline 挂到 refreshed 上，视图后到时补提示（与开机进主城顺序一致）。
	_hub._settle_offline(0.0)
	if not _check(bool(_net.call("start")), "未启动桌面传输"):
		return false
	return await _until(func() -> bool: return Profile.remote_ready(), "本人账号就绪")


func _leave() -> void:
	Profile.unbind_remote()
	if _net != null:
		_net.call("leave")


func _run() -> void:
	_mark("started", {"enginePid": OS.get_process_id()})
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):
			_phase = arg.substr(8)
		elif arg.begins_with("--ctl="):
			_ctl = arg.substr(6)
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-pf36i2-real-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	_hub.active = true
	var ok := _check(_phase in ["r1", "r3"] and not _ctl.is_empty(), "缺 --phase / --ctl 参数")
	if ok:
		_step = "首登"
		ok = await _connect()
	if ok:
		# 视图就绪后给一秒让 refreshed 回调跑完，再读提示计数。
		await _settle_frames(1000)
		_mark("login", {"sidecarPid": _net.get("_sidecar_pid"), "view": _view(), "tips": _offline_tips(), "allTips": _hub.tips})
	if ok and _phase == "r1":
		_step = "断线重连"
		ok = await _until(func() -> bool: return _link.drops >= 1, "服务端断开本连接")
		if ok:
			ok = await _until(func() -> bool: return _link.readies >= 2 and Profile.remote_ready(), "保留期内重连就绪")
		if ok:
			await _settle_frames(1500)
			_mark("reconnected", {"drops": _link.drops, "readies": _link.readies, "view": _view(), "tips": _offline_tips()})
			ok = await _go("quit")
		if ok:
			_step = "主动退出"
			_leave()
			_mark("quit", {"tips": _offline_tips()})
			ok = await _go("relog")
		if ok:
			_step = "立即重登"
			ok = await _connect()
		if ok:
			await _settle_frames(1500)
			_mark("relogged", {"sidecarPid": _net.get("_sidecar_pid"), "view": _view(), "tips": _offline_tips()})
	_step = "收尾"
	_leave()
	_hub.free()
	await process_frame
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	_mark("exit", {"ok": not _failed})
	quit(0 if not _failed else 1)

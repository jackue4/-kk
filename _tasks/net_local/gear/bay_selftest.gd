extends SceneTree
## PF-36c 新备战页（gear_bay/bay_page.gd）联机接线自检：用真实页面、账号门面和内存传输，
## 证明穿脱、鉴定只发意图，只有匹配请求号的确认才改显示和播成功提示；未知结果冻结、切选择后的迟到确认不误报。
## 所有测试数据只在内存里。运行：godot --headless --path 游戏源码 --script res://_tasks/net_local/gear/bay_selftest.gd

const Profile := preload("res://scripts/raid_profile.gd")
const Bay := preload("res://scripts/gear_bay/bay_page.gd")
const UID_A := "b0a40001-04cb-4193-a393-e97716ec02fe"
const UID_B := "b0a40001-04cb-4193-a393-e97716ec02ff"


class Transport:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent: Array[Dictionary] = []

	func account_action(intent: Dictionary) -> bool:
		sent.append(intent.duplicate(true))
		return true

	func deliver(kind: String, payload: Dictionary) -> void:
		received.emit(kind, payload, PackedFloat32Array())


class Shell:
	extends Control
	var page: Control
	var notes: Array[String] = []
	var warnings: Array[String] = []
	var money := -1

	func refresh_money(_animate := true) -> void:
		money = Profile.lingshi()

	func warn(text: String) -> void:
		warnings.append(text)

	func ok(text: String) -> void:
		notes.append(text)


var _t := Transport.new()
var _sh := Shell.new()
var _pg: Control
var _revision := 1
var _checked := 0
var _errors := 0
var _row := {"format": 2, "lv": 17, "realm": 1, "xp": 0.5, "weapon": "fist", "lingshi": 900,
		"stats": {"raids": 2, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
		"stash": [], "gear": [], "ring_cap": 1, "ring": [], "carry": []}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_errors += 1
		push_error("PF-36c BAY " + label)


func _gear(uid: String, hidden := false) -> Dictionary:
	return {"kind": "gear", "uid": uid, "tier": 2 if uid == UID_A else 0, "slot": "badge",
			"set": "", "main": "" if hidden else "hp_flat", "subs": [] if hidden else [{"k": "atk_flat", "r": [1]}],
			"exp": 0, "ilv": 1, "lv": 0, "lk": false, "unid": hidden, "value": 420 if uid == UID_A else 30,
			"ident_cost": 72 if hidden else 0, "xp_in": 0}


func _piece(id: String) -> void:
	_t.deliver("game:account", {"recoveryId": 1, "baseRevision": 0, "revision": _revision,
			"requestId": id, "body": JSON.stringify(_row), "index": 0, "count": 1})


func _result(id: String, code := "OK") -> void:
	_t.deliver("game:account-result", {"version": 1, "requestId": id, "code": code,
			"recoveryId": 1, "revision": _revision})


func _sent(op: String, fields: Dictionary = {}) -> void:
	_check(_t.sent.size() == _checked + 1, op + " 应只产生一条新请求")
	_checked = _t.sent.size()
	if _checked == 0:
		return
	var req: Dictionary = _t.sent.back()
	_check(req.requestId == Profile.remote_actions().pending_request_id(), op + " 没有关联请求号")
	if op == "refresh":
		_check(req.op == "refresh", "未知提交后重复消费")
		return
	var expected := fields.duplicate()
	expected["op"] = op
	_check(req.op == "gear" and req.get("action") == expected, "意图或字段不符 " + str(expected) + " 实际 " + str(req))


func _commit() -> void:
	# 服务端先发确认档，客户端仍须等同一编号的成功结果。
	var id := Profile.remote_actions().pending_request_id()
	_revision += 1
	_piece(id)
	_result(id)
	_check(Profile.remote_ready(), "确认后账号未就绪")


func _idle() -> void:
	var t0 := Time.get_ticks_msec()
	while bool(_pg.call("busy")) and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	await process_frame


func _flow() -> void:
	_pg.call("select", UID_A)
	_check(str(_pg.call("sel_uid")) == UID_A, "选不中未鉴定件")
	_check(str(_pg.call("action_text")) == "鉴定", "未鉴定件按钮应为鉴定")
	var act := _pg.get("_act") as Control
	_check(str(act.get("sub")).contains("72"), "鉴定费未读服务端确认档 " + str(act.get("sub")))

	# 1. 鉴定：只发意图，本地不揭示、不扣钱；旧编号回执无效
	_pg.call("press_action")
	_sent("identify", {"uid": UID_A})
	_check(Profile.stash()[0].unid and Profile.lingshi() == 900 and _sh.notes.is_empty(), "鉴定提前在本地结算")
	_pg.call("press_action")
	_check(_t.sent.size() == _checked, "等待确认时重复提交")
	_result("旧编号")
	_check(_sh.notes.is_empty() and Profile.stash()[0].unid, "非法回执提前鉴定")
	_row.stash[0] = _gear(UID_A)
	_row.lingshi -= 72
	_commit()
	_check(_sh.notes.size() == 1 and _sh.notes[0].contains("72"), "鉴定成功提示缺失或金额错 " + str(_sh.notes))
	_check(_sh.money == 828, "余额未刷新")
	_check(str(_pg.call("sel_uid")) == UID_A and str(_pg.call("action_text")) == "装备", "鉴定后未重画为装备")

	# 2. 穿上
	_pg.call("press_action")
	_sent("equip", {"uid": UID_A})
	_check(str(_pg.call("worn_uid", "badge")) == "", "确认前已显示穿上")
	_row.gear.append(_row.stash.pop_front())
	_commit()
	_check(str(_pg.call("worn_uid", "badge")) == UID_A and str(_pg.call("action_text")) == "卸下", "穿上确认后未更新")
	_check(_sh.notes.size() == 2, "穿上确认缺提示")

	# 3. 卸下遇到结果未知：冻结，下一次点击只重读，不重复卸下
	_pg.call("press_action")
	_sent("unequip", {"uid": UID_A})
	var lost := Profile.remote_actions().pending_request_id()
	_result(lost, "COMMIT_UNKNOWN")
	_check(not Profile.remote_ready() and _sh.notes.size() == 2, "未知结果被当成成功")
	_pg.call("press_action")
	_sent("refresh")
	_row.stash.append(_row.gear.pop_back())
	_commit()
	_result(lost)
	_check(_sh.notes.size() == 2, "重读或迟到结果误报成功")
	_check(str(_pg.call("worn_uid", "badge")) == "" and str(_pg.call("action_text")) == "装备", "重读后未按服务端档重画")

	# 4. 发出后切换选择：迟到确认只重画，不按新选择播成功
	_pg.call("press_action")
	_sent("equip", {"uid": UID_A})
	_pg.call("select", UID_B)
	_check(str(_pg.call("sel_uid")) == UID_B, "切不到另一件")
	_row.gear.append(_row.stash.pop_back())
	_commit()
	_check(_sh.notes.size() == 2, "切选择后仍播旧请求成功")
	_check(str(_pg.call("worn_uid", "badge")) == UID_A and str(_pg.call("sel_uid")) == UID_B, "切选择后未刷新或丢失新选择")

	# 5. 服务端拒绝：不改显示，给失败提示
	_pg.call("press_action")
	_sent("equip", {"uid": UID_B})
	var warns := _sh.warnings.size()
	_result(Profile.remote_actions().pending_request_id(), "IN_RAID")
	_check(_sh.warnings.size() == warns + 1 and str(_pg.call("worn_uid", "badge")) == UID_A, "拒绝后改了显示或无提示")


func _run() -> void:
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-bay-ui-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	Profile.bind_remote(_t)
	_row.stash = [_gear(UID_A, true), _gear(UID_B)]
	_t.deliver("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	_piece("")
	_check(Profile.remote_ready(), "初始账号不可用")
	_sh.size = Vector2(1600, 900)
	root.add_child(_sh)
	_pg = Bay.new()
	_pg.set("shell", _sh)
	_sh.page = _pg
	_sh.add_child(_pg)
	_pg.call("layout", Vector2(1600, 900))
	_pg.call("focus", "badge")
	await _idle()
	_check(str(_pg.call("state")) == "detail", "进不了徽章详情")
	if _errors == 0:
		_flow()
	_sh.queue_free()
	await process_frame
	Profile.unbind_remote()
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	if _errors == 0:
		print("PF-36c BAY UI PASS requests=", _checked)
	quit(0 if _errors == 0 else 1)

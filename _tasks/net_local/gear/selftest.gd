extends SceneTree
## 用真实面板和账号门面分开发送私有快照、结果，证明只有匹配确认才能改变余额展示与成功反馈。
## 三页同时装载在独立壳中，用同一账号模拟跨入口互斥。所有测试数据仅存在于内存里。

const Profile := preload("res://scripts/raid_profile.gd")
const GearUI := preload("res://scripts/net_v2/gear_ui.gd")
const Prep := preload("res://scripts/ex/meta_prep.gd")
const Shop := preload("res://scripts/ex/meta_shop.gd")
const Abode := preload("res://scripts/abode_ui.gd")
const UID_A := "acfa4106-04cb-4193-a393-e97716ec02fe"
const UID_B := "acfa4106-04cb-4193-a393-e97716ec02ff"
const REVEAL := 70 * 16 + 11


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
	var approve: Callable
	var money := -1

	func refresh_money() -> void:
		money = Profile.lingshi()

	func click(_pitch := 1.0) -> void:
		pass

	func sfx(_kind: String, _volume := 0.0, _pitch := 1.0) -> void:
		pass

	func warn(text: String) -> void:
		warnings.append(text)

	func ok(text: String) -> void:
		notes.append(text)

	func confirm(_question: String, _label: String, fn: Callable) -> void:
		approve = fn

	func accept() -> void:
		var fn := approve
		approve = Callable()
		if fn.is_valid():
			fn.call()


var _t := Transport.new()
var _p := Shell.new()
var _s := Shell.new()
var _prep := Prep.new()
var _shop := Shop.new()
var _home := Abode.new()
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
		push_error("PF-36c5 " + label)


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
	_check(req.op == "gear" and req.get("action") == expected, "意图或字段不符 " + str(expected))


func _commit() -> void:
	# 模拟服务端已经发来确认档，客户端仍须等同一编号的成功结果。
	var id := Profile.remote_actions().pending_request_id()
	var money := Profile.lingshi()
	_revision += 1
	_piece(id)
	_check(Profile.lingshi() == money and _p.money == money and _s.money == money, "确认前余额已变")
	_result(id)
	_check(Profile.remote_ready() and _p.money == _row.lingshi and _s.money == _row.lingshi, "确认后余额未同步")
	_check(_home._head_ls.text == "%d 灵石" % _row.lingshi, "旧洞府余额未更新")


func _fixture(stash: Array, money: int) -> void:
	_row.stash = stash
	_row.lingshi = money
	_check(Profile.remote_actions().refresh(), "无法申请刷新")
	_sent("refresh")
	_commit()


func _abode_press(src: String, index: int, label: String) -> void:
	_home._select(src, index)
	for btn in _home._acts.get_children():
		if btn is Button and not btn.disabled and not btn.is_queued_for_deletion() and btn.text.begins_with(label):
			btn.pressed.emit()
			return
	_check(false, "洞府缺操作 " + label)


func _equipment() -> void:
	_p.page = _prep
	_prep.select("stash", 0)
	_check(_prep.press_action("鉴定"), "缺鉴定")
	_prep.press_action("鉴定")
	_shop.press_action("买 1")
	_sent("identify", {"uid": UID_A})
	_result("旧编号")
	_check(_p.notes.is_empty() and Profile.stash()[0].unid and _p.money == 900, "非法回执提前鉴定")
	_row.stash[0] = _gear(UID_A)
	_row.lingshi -= 72
	_commit()
	_check(_p.notes.size() == 1 and not Profile.stash()[0].unid, "鉴定未揭示")
	for on in [true, false]:
		_check(_prep.press_action("上锁" if on else "解锁"), "缺锁定")
		_sent("gear-lock", {"uid": UID_A, "on": on})
		_row.stash[0].lk = on
		_commit()
	_check(_prep.press_action("强化") and _p.approve.is_valid(), "缺强化确认")
	_prep.select("stash", 1)
	_p.accept()
	_check(_t.sent.size() == _checked, "旧强化框误作用于新选中物")
	_prep.select("stash", 0)
	_prep.press_action("强化")
	_p.accept()
	_sent("enhance", {"uid": UID_A, "feed": [UID_B]})
	_row.stash.remove_at(1)
	_row.stash[0].lv = 1
	_row.lingshi -= 10
	_commit()
	_check(Profile.stash().size() == 1 and Profile.stash()[0].lv == 1, "强化后未更新材料和等级")
	_check(_prep.press_action("佩戴"), "缺佩戴")
	_sent("equip", {"uid": UID_A})
	_row.gear.append(_row.stash.pop_back())
	_commit()
	_check(_prep.press_action("取下"), "缺卸下")
	_sent("unequip", {"uid": UID_A})
	_row.stash.append(_row.gear.pop_back())
	_commit()
	_check(_prep.press_foot() == false, "无未鉴定装备仍可批量鉴定")
	_fixture([_gear(UID_A, true), _gear(UID_B, true)], 1000)
	_check(_prep.foot_text().contains("144") and _prep.press_foot(), "一键鉴定费用未读本人档")
	_sent("identify-all")
	_row.stash = [_gear(UID_A), _gear(UID_B)]
	_row.lingshi -= 144
	_commit()


func _commerce() -> void:
	_fixture([], 321)
	_shop.goto("tool")
	_shop.select(0)
	_check(_shop.press_action("买 10"), "不足十件时购买入口不可用")
	_sent("buy", {"sku": "reveal", "quantity": 10})
	_row.stash = [REVEAL, REVEAL]
	_row.lingshi -= 320
	_commit()
	_check(_s.notes.has("买入 2 件，花费 320 灵石"), "部分成交未按回执提示")
	_abode_press("stash", 0, "随身带上")
	_sent("pack", {"index": 0, "revision": _revision})
	_row.carry.append(_row.stash.pop_front())
	_commit()
	_abode_press("carry", 0, "放回仓库")
	_sent("unpack", {"index": 0, "revision": _revision})
	_row.stash.append(_row.carry.pop_back())
	_commit()
	_abode_press("stash", 0, "收进储物戒")
	_sent("to-ring", {"index": 0, "revision": _revision})
	_row.ring.append(_row.stash.pop_front())
	_commit()
	_abode_press("ring", 0, "取回仓库")
	_sent("from-ring", {"index": 0, "revision": _revision})
	_row.stash.append(_row.ring.pop_back())
	_commit()
	_abode_press("stash", 0, "卖出")
	_sent("sell", {"index": 0, "quantity": 1, "revision": _revision})
	_row.stash.remove_at(0)
	_row.lingshi += 70
	_commit()
	_fixture([630 * 16 + 3, 1134 * 16 + 3, _gear(UID_B)], 1000)
	_check(GearUI.sell_price(Profile.stash(), 0, 2) == 1764, "同种异价合计错误")
	_shop.goto("sell")
	_shop.select(0)
	_check(_shop.press_action("全部卖出"), "缺成摞出售")
	_s.accept()
	_sent("sell", {"index": 0, "quantity": 2, "revision": _revision})
	_row.stash = [_gear(UID_B)]
	_row.lingshi += 1764
	_commit()
	_check(_shop.press_bulk() and _s.approve.is_valid(), "缺一键出售")
	_s.accept()
	_sent("sell-junk", {"revision": _revision})
	_row.stash.clear()
	_row.lingshi += 30
	_commit()
	_shop.goto("ring")
	_check(_shop.press_action("扩到"), "缺商店扩格")
	_sent("upgrade-ring", {"cap": 1})
	_row.ring_cap = 2
	_row.lingshi -= 500
	_commit()
	_prep.goto("ring")
	_check(_prep.foot_text().contains("3 格") and _prep.press_foot(), "备战扩格显示未联动")
	_sent("upgrade-ring", {"cap": 2})
	_row.ring_cap = 3
	_row.lingshi -= 2000
	_commit()
	_prep.goto("stash")
	_home._set_tab(1)
	_abode_press("shop", 0, "买入")
	_sent("buy", {"sku": "reveal", "quantity": 1})
	_row.stash.append(REVEAL)
	_row.lingshi -= 160
	_commit()
	_check(_home._msg.contains("买入 1 件"), "洞府购买未显示确认件数")


func _recovery() -> void:
	# 未知提交后用不同入口点击，先重读已落库的那一笔，不重卖、不显示购买成功。
	_fixture([REVEAL], 600)
	_shop.goto("tool")
	_shop.select(0)
	var notes := _s.notes.size()
	_check(_shop.press_action("买 1"), "缺单件购买")
	_sent("buy", {"sku": "reveal", "quantity": 1})
	var lost := Profile.remote_actions().pending_request_id()
	_result(lost, "COMMIT_UNKNOWN")
	_check(not Profile.remote_ready() and _s.notes.size() == notes, "未知结果被当成成功")
	_prep.select("stash", 0)
	_check(_prep.press_action("卖出"), "缺单件出售")
	_home._set_tab(0)
	_abode_press("stash", 0, "收进储物戒")
	_shop.press_action("买 1")
	_sent("refresh")
	_row.stash.append(REVEAL)
	_row.lingshi -= 160
	_commit()
	_result(lost)
	_check(_s.notes.size() == notes and Profile.stash().size() == 2, "刷新或迟到的结果误报购买")
	_prep.select("stash", 0)
	_check(_prep.press_action("卖出这一摞"), "备战缺成摞出售")
	_sent("sell", {"index": 0, "quantity": 2, "revision": _revision})
	var old := _p.notes.size()
	_prep.goto("ring")
	_row.stash.clear()
	_row.lingshi += 140
	_commit()
	_check(_p.notes.size() == old and _prep.foot_text().contains("4 格"), "切页后错误选择或提示")
	_prep.goto("stash")
	_fixture([], 199)
	_check(_prep.foot_text().contains("补给") and _prep.press_foot(), "补给资格误判")
	_sent("kit")
	_result(Profile.remote_actions().pending_request_id(), "IN_RAID")
	_check(_p.notes.size() == old and Profile.gear().is_empty(), "拒绝时误发补给")
	_fixture([], 900)
	_shop.goto("gear")
	_shop.select(0)
	_check(_shop.press_action("买 1"), "装备购买不完整")
	_sent("buy", {"sku": "gear:0:badge", "quantity": 1})
	_s.page = null
	_row.stash = [_gear(UID_B)]
	_row.lingshi -= 180
	_revision += 1
	var id := Profile.remote_actions().pending_request_id()
	_piece(id)
	_result(id)
	_check(_s.notes.size() == notes and _p.money == 720 and _s.money == 900, "退场页收到新提示或吞掉其他入口刷新")
	_home._set_tab(0)
	_abode_press("stash", 0, "佩戴")
	_sent("equip", {"uid": UID_B})
	_home.free()
	_row.gear.append(_row.stash.pop_back())
	_revision += 1
	id = Profile.remote_actions().pending_request_id()
	_piece(id)
	_result(id)
	_check(Profile.gear().size() == 1 and Profile.stash().is_empty(), "销毁旧界面影响全局确认")


func _run() -> void:
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-gear-ui-%s.json" % Crypto.new().generate_random_bytes(16).hex_encode())
	Profile.bind_remote(_t)
	_row.stash = [_gear(UID_A, true), _gear(UID_B)]
	_t.deliver("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	_piece("")
	_check(Profile.remote_ready(), "初始账号不可用")
	root.add_child(_p)
	root.add_child(_s)
	_p.page = _prep
	_s.page = _shop
	_prep.shell = _p
	_shop.shell = _s
	_p.add_child(_prep)
	_s.add_child(_shop)
	_home.font = ThemeDB.fallback_font
	root.add_child(_home)
	_equipment()
	await process_frame
	if _errors == 0:
		_commerce()
	await process_frame
	if _errors == 0:
		_recovery()
	_p.queue_free()
	_s.queue_free()
	if is_instance_valid(_home):
		_home.queue_free()
	await process_frame
	Profile.unbind_remote()
	_check(not FileAccess.file_exists(Profile.path_override), "误写本地档")
	if _errors == 0:
		print("PF-36c5 GEAR UI PASS requests=", _checked)
	quit(0 if _errors == 0 else 1)

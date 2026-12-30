extends SceneTree
## 按真实同步视图校验对拼按键。测试不伪造移动许可、胜负或其他图的授权。

const RaidView := preload("res://scripts/net_v2/raid_view.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
var bad := 0

# 复现收到消息时比实际绘制早一步的侧车。只记正式取样的数据，不能用渲染前的步号来补按。
class Bridge extends RefCounted:
	var sent: Array[Dictionary] = []
	func stage_combat(_rid: int, _sample: int, intent: Dictionary) -> bool:
		sent.append(intent)
		return true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		bad += 1
		printerr("修士对拼错误 ", why)


func _run() -> void:
	var view := RaidView.new()
	view.rid = 4
	root.add_child(view)
	var sync := Sync.new()
	sync.round_id = 4
	sync._birth[Sync.PLAYERS + 1] = 103
	var msg := {"hp": 78, "mp": 23, "tick": 34, "recoveryId": 3,
			"forced": {"active": true, "start": 32, "air": true, "x": 4, "y": 7, "z": 10},
			"brawl": {"id": Sync.PLAYERS + 1, "incarnation": 103, "u": 0.632}}
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.pressed = true
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	var tap := InputEventAction.new()
	tap.action = &"room_attack"
	tap.pressed = true
	view.receive("game:raid-state", msg)
	_check(not view.brawl_input(key, 4, sync, 32, false, true), "旧轮")
	msg.recoveryId = 4
	view.receive("game:raid-state", msg)
	_check(view._tip.text.contains("连点攻  63%"), "优势条")
	var bridge := Bridge.new()
	sync.self_id = 0
	sync._birth[0] = 11
	sync._ready = true
	sync._latest = 34
	sync.brawl_displayed(bridge)
	_check(sync.render_tick == 34 and view.brawl_ready(4, sync, 32), "对拼保留有效显示步")
	sync._latest = 35
	_check(not sync.attack(bridge, Sync.ATTACK_FIST, Vector3.RIGHT), "普通起手仍要等显示")
	_check(sync.brawl_press(bridge, Sync.ATTACK_FIST, Vector3.RIGHT) and bridge.sent.is_empty(), "对拼只暂存不抢发")
	sync.brawl_displayed(bridge)
	sync.brawl_displayed(bridge)
	_check(bridge.sent.size() == 1 and bridge.sent[0].renderTick == 35 and bridge.sent[0].skill == Sync.ATTACK_FIST, "对拼只取一次真实显示")
	sync.cancel()
	sync.brawl_displayed(bridge)
	sync._latest = 36
	_check(sync.brawl_press(bridge, Sync.ATTACK_SWORD, Vector3.RIGHT), "剑对拼待取样")
	sync.cancel()
	sync.displayed(bridge)
	_check(bridge.sent.size() == 1, "受控结束或遮挡后不补交")
	sync.flash_ready = true
	sync.has_melee = true
	sync._latest = 37
	_check(sync.melee_flash(bridge, Vector3.RIGHT), "闪键恰好早一帧")
	sync.displayed(bridge)
	_check(bridge.sent.size() == 2 and bridge.sent[1].renderTick == 37 and bridge.sent[1].skill == Sync.M1_FLASH, "闪键也是实际显示步")
	sync.cancel()
	_check(view.brawl_input(key, 4, sync, 32, false, true), "键盘")
	_check(not view.brawl_input(key, 4, sync, 31, false, true), "受击起手不同")
	_check(not view.brawl_input(key, 5, sync, 32, false, true), "换轮")
	key.echo = true
	_check(not view.brawl_input(key, 4, sync, 32, false, true), "自动重复")
	key.echo = false
	key.ctrl_pressed = true
	_check(not view.brawl_input(key, 4, sync, 32, false, true), "修饰键")
	_check(view.brawl_input(mouse, 4, sync, 32, false, true), "捕捉鼠标")
	_check(not view.brawl_input(mouse, 4, sync, 32, false, false), "未捕捉")
	_check(not view.brawl_input(mouse, 4, sync, 32, true, true), "模拟鼠标不重复")
	_check(view.brawl_input(tap, 4, sync, 32, true, false), "触控")
	tap.pressed = false
	_check(not view.brawl_input(tap, 4, sync, 32, true, false), "松开")
	tap.pressed = true
	tap.action = &"room_descend"
	_check(not view.brawl_input(tap, 4, sync, 32, true, false), "其余触控不放行")
	tap.action = &"room_attack"
	sync._birth[Sync.PLAYERS + 1] = 104
	_check(not view.brawl_input(tap, 4, sync, 32, true, false), "修士换代")
	sync._birth[Sync.PLAYERS + 1] = 103
	msg.tick = 35
	msg.ride = {"phase": "ready"}
	view.receive("game:raid-state", msg)
	_check(not view.brawl_input(tap, 4, sync, 32, true, false), "驭龙互斥")
	msg.erase("ride")
	msg.tick = 36
	msg.hp = 0
	view.receive("game:raid-state", msg)
	_check(not view.brawl_input(tap, 4, sync, 32, true, false), "死亡")
	msg.tick = 40
	msg.hp = 80
	msg.erase("brawl")
	view.receive("game:raid-state", msg)
	_check(not view.brawl_input(tap, 4, sync, 32, true, false) and not view._tip.text.contains("连点攻"), "旧服和普通受击")
	view.queue_free()
	await process_frame
	print("PF59 修士对拼 errors=", bad)
	quit(1 if bad else 0)

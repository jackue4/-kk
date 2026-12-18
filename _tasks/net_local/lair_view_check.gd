extends SceneTree
## 同房异图、重连和死亡都可能让预警提前终止，必须经正式搜撤视图的恢复门闸验证。

const RaidView := preload("res://scripts/net_v2/raid_view.gd")
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		bad += 1
		printerr("东京镇守视图错误 ", why)


func _run() -> void:
	var view := RaidView.new()
	view.rid = 4
	root.add_child(view)
	var row := {"scene": 2, "kind": "tk_bull", "id": 41, "incarnation": 152, "hp": 118, "maxHp": 200, "level": 55,
			"warning": {"name": "rush", "start": 34, "until": 62, "shapes": [[20, 3, 8, 20, 30, 6.0]]}}
	var msg := {"tick": 39, "recoveryId": 3, "hp": 200, "mp": 15, "lair": row}
	view.receive("game:raid-state", msg)
	_check(view._lair == null, "旧轮")
	msg.recoveryId = 4
	view.receive("game:raid-state", msg)
	var marker := view._lair._markers[0]
	_check(marker.visible and marker.scale.z == 22 and view._tip.text.contains("59%"), "重连中段")
	msg.tick = 43
	row.scene = 4
	view.receive("game:raid-state", msg)
	_check(not marker.visible, "异图")
	msg.tick = 42
	row.scene = 2
	view.receive("game:raid-state", msg)
	_check(not marker.visible, "乱序")
	msg.tick = 48
	row.kind = "tk_warden"
	row.incarnation = 153
	row.warning = {"name": "storm", "start": 39, "until": 68, "shapes": [[2, 3, 4, 2.6], [10, 2, 4, 2.6]]}
	view.receive("game:raid-state", msg)
	_check(marker.visible and marker.mesh is CylinderMesh and view._lair._markers.size() == 2, "换代复用")
	# 用同一时钟从半程重建两轮针弹，电鞭、雷暴等预警与针弹互相独立。
	msg.tick = 49
	row.shots = [[10, 2000, 300, 800, 0, 0, 1000], [46, 2000, 300, 800, 1000, 0, 0, -1000, 0, 0]]
	view.receive("game:raid-state", msg)
	var effect := view._lair
	var batch := effect._needles
	_check(batch.visible_instance_count == 3 and marker.visible and effect.is_processing(), "两轮和雷暴同时在场")
	_check(is_equal_approx(effect._buffer[11], 66.5) and is_equal_approx(effect._buffer[23], 24.5), "重连从当步续飞")
	effect._process(0.1)
	_check(batch.visible_instance_count == 2 and is_equal_approx(effect._buffer[3], 27.5), "寿命结束只清旧轮")
	msg.tick = 50
	row.erase("warning")
	row.shots = [[46, 2000, 300, 800, -1000, 0, 0]]
	view.receive("game:raid-state", msg)
	_check(not marker.visible and batch.visible_instance_count == 1 and is_equal_approx(effect._buffer[3], 14.0), "消耗后只显示剩余针")
	msg.tick = 51
	row.shots = [[53, 1, 2, 3, 0, 0, 1000], [5, 1, 2, 3, 0, 0, 1000], [51, 1, 2, 3, 1000]]
	view.receive("game:raid-state", msg)
	_check(not effect.is_processing() and not batch.visible_instance_count, "未来、过期与残包")
	msg.tick = 52
	row.shots = [[52, 2000, 300, 800, 0, 0, 1000]]
	view.receive("game:raid-state", msg)
	_check(batch == effect._needles and batch.visible_instance_count == 1, "批次复用")
	msg.tick = 53
	msg.erase("lair")
	msg.gates = [{"active": true, "kind": "boss", "id": "lair.0", "position": [266, 12, 151]}]
	view.receive("game:raid-state", msg)
	_check(not marker.visible and view._tags["gate:lair.0"].text == "镇守阵", "首领倒地亮阵")
	_check(not batch.visible_instance_count and not effect.is_processing(), "镇守倒地清针")
	msg.tick = 54
	msg.lair = row
	view.receive("game:raid-state", msg)
	effect._process(0.61)
	_check(not batch.visible_instance_count and not effect.is_processing(), "断流隐藏")
	msg.tick = 55
	view.receive("game:raid-state", msg)
	_check(batch.visible_instance_count == 1 and is_equal_approx(effect._buffer[11], 12.5), "重连不从手部重射")
	msg.tick = 56
	msg.hp = 0
	view.receive("game:raid-state", msg)
	_check(not marker.visible and not view._tip.text.contains("59%"), "本人倒地")
	_check(not batch.visible_instance_count, "本人倒地撤回针弹")
	msg.hp = 200
	msg.tick = 57
	row.kind = "tk_bull"
	row.incarnation = 154
	row.pounce = "strike"
	view.receive("game:raid-state", msg)
	_check(view._tip.text.contains("扑击") and not batch.visible_instance_count, "换代不继承机卫针弹")
	view.queue_free()
	await process_frame
	_check(not is_instance_valid(marker), "返厅回收")
	print("PF59 东京镇守视图 errors=", bad)
	quit(1 if bad else 0)

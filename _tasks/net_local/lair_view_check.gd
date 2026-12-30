extends SceneTree
## 同房异图、重连和死亡都可能让预警提前终止，必须经正式搜撤视图的恢复门闸验证。

const RaidView := preload("res://scripts/net_v2/raid_view.gd")
var bad := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		bad += 1
		printerr("房间巢穴视图错误 ", why)


# 两轮四十席的上限与正式投影一致，包含负坐标，用于检测重连后错误地从起点按弹龄重飞。
func _guided(count: int) -> String:
	var data := PackedByteArray()
	data.resize(count * 12)
	for i in count:
		data.encode_s16(i * 12, -550)
		data.encode_s16(i * 12 + 2, 100)
		data.encode_s16(i * 12 + 4, 250)
		data.encode_s16(i * 12 + 6, 1000)
	return Marshalls.raw_to_base64(data)


func _city_case(kind: String, spell: String) -> void:
	var view := RaidView.new()
	root.add_child(view)
	view.rid = 9
	var disc := spell in ["storm", "bomb"]
	var row := {"scene": 1, "kind": kind, "id": 56, "incarnation": 123, "hp": 180, "maxHp": 300, "level": 28,
			"warning": {"name": spell, "start": 90, "until": 112, "shapes": [[3, 2, 8, 2.6]] if disc else [[3, 2, 8, 3, 23, 5.6]]}}
	var msg := {"tick": 100, "recoveryId": 9, "hp": 200, "mp": 15, "lair": row}
	# 即使错误包同时夹带另一种通道，每个种类也只能显示自己的弹道。
	row.shots = [[90, 2000, 300, 800, 0, 0, 1000]]
	row.guided = [[90, 2000, 300, 800, _guided(1)]]
	view.receive("game:raid-state", msg)
	var fx := view._lair
	var marker := fx._markers[0]
	var hp := fx._hp
	_check(hp.visible and hp.value == 180 and view._tip.text.contains("60%"), kind + " 血条")
	_check(marker.visible and (marker.mesh is CylinderMesh) == disc, kind + " 范围")
	if kind in ["field_stego", "field_dilo"]:
		_check(fx._count == 1 and is_equal_approx(fx._buffer[3], 14.5) and is_equal_approx(fx._buffer[11], 10.5), kind + " 转向续飞")
		fx._process(0.1)
		_check(is_equal_approx(fx._buffer[3], 15.9 if kind == "field_stego" else 16.1), kind + " 瞬时方向")
	elif kind == "field_trex":
		_check(fx._count == 1 and is_equal_approx(fx._buffer[11], 20.0), "暴龙直线针")
	else:
		_check(fx._needles == null, kind + " 不应发射")
	row.hp = 155
	view.receive("game:raid-state", msg)
	_check(hp.value == 180 and not fx._hit.visible, kind + " 重复帧")
	msg.tick = 101
	view.receive("game:raid-state", msg)
	_check(hp.value == 155 and fx._hit.visible and fx._hit.text == "−25", kind + " 扣血提示")
	msg.tick = 102
	msg.erase("lair")
	view.receive("game:raid-state", msg)
	_check(not hp.visible and not marker.visible and not fx.is_processing() and fx._count == 0, kind + " 出视野")
	row.hp = 99
	msg.lair = row
	msg.tick = 103
	view.receive("game:raid-state", msg)
	_check(hp.visible and not fx._hit.visible and marker.visible, kind + " 再进场清旧伤害")
	msg.tick = 104
	row.incarnation = 124
	row.hp = 70
	row.guided = [[90, 2, 3, 4], [105, 2, 3, 4, _guided(1)], [30, 2, 3, 4, _guided(1)]]
	row.shots = [[90, 2000, 300, 800, 1], [60, 2000, 300, 800, 0, 0, 1000]]
	view.receive("game:raid-state", msg)
	_check(not fx._hit.visible and fx._count == 0, kind + " 换代残包")
	fx._process(0.61)
	_check(not hp.visible and not marker.visible and not fx.is_processing(), kind + " 断流")
	msg.recoveryId = 10
	msg.tick = 105
	row.guided = [[40, 2000, 300, 800, _guided(40)], [104, 2000, 300, 800, _guided(40)]]
	view.receive("game:raid-state", msg)
	_check(not hp.visible, kind + " 跨轮拒绝")
	# 真正恢复会换 RaidView，不让上一轮弹道及身份参与首帧。
	view.free()
	_check(not is_instance_valid(hp) and not is_instance_valid(marker), kind + " 退场")
	view = RaidView.new()
	view.rid = 10
	root.add_child(view)
	view.receive("game:raid-state", msg)
	fx = view._lair
	_check(fx._hp.visible and not fx._hit.visible and fx._markers[0].visible, kind + " 重连中段")
	if kind == "field_dilo":
		_check(fx._count == 80 and fx._needles.visible_instance_count == 80, "两轮四十席")
		fx._process(0.26)
		_check(fx._needles.visible_instance_count == 40, "只清已过期的上一轮")
	msg.tick = 106
	row.hp = 0
	view.receive("game:raid-state", msg)
	_check(not fx._hp.visible and fx._count == 0 and not fx._markers[0].visible, kind + " 死亡清理")
	view.free()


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
	# 按地图正式白名单逐类走同一个接收入口，核对直线、弯曲、范围和各代清理。
	for kind: String in ["city_gale", "city_tide", "field_crab", "field_tricera", "field_stego", "field_dilo", "field_trex", "field_yeti"]:
		var spell: String = {"city_tide": "chain", "field_crab": "bomb", "field_yeti": "storm"}.get(kind, "rush")
		_city_case(kind, spell)
	print("PF59 SV21 房间巢穴视图 checks=", checks, " errors=", bad)
	quit(1 if bad else 0)

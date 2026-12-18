extends SceneTree
## 走作者原始骨骼和材质，验证重连不会启动本地受击、物理挤压或结算。

const View := preload("res://scripts/net_v2/yuantong_view.gd")
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		bad += 1
		printerr("金门渊瞳错误 ", reason)


func _run() -> void:
	var view := View.new()
	root.add_child(view)
	var desc: Dictionary = root.get_node("Content").call("get_desc", "map_sfgate")
	var version := str(desc.get("map_version", ""))
	# 用地图原生的盒表检验换轮和复原，防止只检查画面而实际仍撞上旧晶体。
	var data := (load("res://scripts/sfgate/sf_data.gd") as GDScript).new() as RefCounted
	view.setup(version, data)
	view.reset(3)
	var eye := {"scene": 4, "mapVersion": version, "id": 67, "incarnation": 32, "state": "attack",
			"phase": 1, "maxHp": 24000, "hp": 15100, "x": -70, "y": 115, "z": -850,
			"yaw": 0.5, "pitch": 0.2, "roll": 0.0, "lookYaw": 0.05, "lookPitch": 0.1, "clip": "100100",
			"time": 0.3, "eyelid": 0.71, "rage": 0.4, "shards": [["B", false, -83, 101, -844], ["A", true]],
			"nails": [["B", -83, -844, 3.024, 97.5, 99.45]],
			"marks": [["safe", -75, 77, -848, -75, 77, -848, 7.0, 45], ["ray", -71, 78, -836, -71, 114, -836, 1.7, 47]]}
	var msg := {"tick": 38, "recoveryId": 2, "hp": 100, "eye": eye}
	view.receive(msg)
	_check(view._eye == null, "拒绝旧轮")
	msg.recoveryId = 3
	eye.scene = 2
	view.receive(msg)
	_check(view._eye == null, "拒绝异图")
	eye.scene = 4
	view.receive(msg)
	var model: Variant = view._eye
	_check(model.room_mirror and not model.is_physics_processing() and not model.is_processing(), "本地玩法已停")
	_check(model.visible and model.hp == 15100 and model.sh["B"]["free"] and model.sh["A"].broken, "活体与七晶")
	_check(view._markers.size() == 2 and view._markers[1].visible, "预警和光束")
	var slot := int(view._nails.B.id)
	_check(is_equal_approx(float(data.get("by1a")[slot]), 99.45) and view._markers[0].material_override == view._safe, "矮盒高度和安全点")
	msg.tick = 42
	view.receive(msg)
	_check(int(data.call("box_count")) == 1, "同代不重复登记")
	view.reset(4)
	_check(float(data.get("bhx")[slot]) < 0, "旧盒清理")
	_check(not model.visible and not view._markers[0].visible, "重连等待")
	msg.recoveryId = 4
	msg.tick = 46
	eye.shards = [["A", false], ["B", false]]
	view.receive(msg)
	_check(model.visible and not model.sh["B"]["free"] and not model.sh["A"].broken, "恢复当前帧")
	_check(view._markers[0].visible and not view._markers[1].visible, "剔除过期落点")
	_check(view._nails.size() == 1, "同场恢复矮盒")
	var restored := int(view._nails.B.id)
	view.receive({"tick": 47, "recoveryId": 4, "hp": 100})
	_check(not model.visible and not view._markers[0].visible, "胜利清场")
	_check(view._nails.is_empty() and float(data.get("bhx")[restored]) < 0, "复原清除")
	view.queue_free()
	await process_frame
	_check(not is_instance_valid(model), "换图回收")
	print("PF59 渊瞳视图 errors=", bad)
	quit(1 if bad else 0)

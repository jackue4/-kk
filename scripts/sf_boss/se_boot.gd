extends Node
## SF-BOSS 开发用入口：scripts/sf_boss/sf_boss_test.tscn = 主场景 + 旧金山的 SfBoot + 这个节点。
##   Godot --path . res://scripts/sf_boss/sf_boss_test.tscn      直接站到断口边上，预警 6 秒后 Boss 登场；`-- --sf-event=<秒>` 自己定预警多长
##   … -- --sfb=<模式>   自检 / 截图（scripts/sf_boss/se_selftest.gd）
## 故意不写 class_name。

const DIRECTOR := "res://scripts/sf_boss/se_director.gd"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var m := get_parent()
	var t := 0.0
	var lv: Node = null
	while t < 120.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var l: Variant = m.get("level")
		if l is Node and is_instance_valid(l) and (l as Node).get("bridge") != null and not bool(m.get("_switching")):
			lv = l
			break
	if lv == null:
		push_error("[sf-boss] 旧金山没建起来")
		return
	var d := lv.get_node_or_null("SfBoss")
	if d == null:
		d = (load(DIRECTOR) as GDScript).new()
		d.name = "SfBoss"
		d.set("level", lv)
		d.set("main", m)
		lv.add_child(d)
	var dk: Node3D = d.get("deck")
	var p: Vector3 = dk.call("at", 1440.0, 8.0)
	var pl: Node3D = lv.get("player")
	p.y = float(lv.call("floor_at", p.x, p.z, p.y + 3.0)) + 0.1
	pl.global_position = p
	pl.set("velocity", Vector3.ZERO)
	var to: Vector3 = (dk.call("at", 1386.0, -30.0) as Vector3) - p
	var yaw := atan2(-to.x, -to.z)
	pl.call("face_now", yaw)
	(lv.get("cam") as Node).call("snap", yaw, -0.06, 9.0)
	print("[sf-boss] 到断口边上了 ", p.snapped(Vector3.ONE))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sfb") or a.begins_with("--sf-event"):
			return          # 自检自己点火；--sf-event 由活动自己触发
	var ev: Variant = d.get("event")
	if ev != null:
		(ev as Node).call("trigger", 6.0)

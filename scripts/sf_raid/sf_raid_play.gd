extends Node
## 旧金山搜打撤试玩入口（2026-12-14 DK-01）：`Godot --path . res://scripts/sf_raid/sf_raid_play.tscn -- --max-lv`。
## scripts/sfgate/sfgate_test.tscn 是关卡本体的试玩（sf_boot 自己建关卡，不挂搜打撤、桥上没有怪）；这里走正式进图 main.enter_from_sky("sfgate")
## （main._enter_level 挂 SfRaid），进图后把人放到大桥南边跨（翻车路段空场南面 30 米）、面朝北，直接看桥面的怪和搜点。
## `-- --sf-play-spawn` = 不挪，留在正式出生点（外圈城区）。不改 main.gd。故意不写 class_name。

const DECK_S := 2190.0         # 桥面弧长：南边跨·翻车路段（s 2156）南面

var m: Node


func _ready() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	if not bool(m.call("enter_from_sky", "sfgate")):
		push_warning("[sf-play] 进不去旧金山（境界不够？带 -- --max-lv 启动）")
		return
	t = 0.0
	var lv: Node3D = null
	while t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var l0: Variant = m.get("level")
		if l0 != null and is_instance_valid(l0) and str((l0 as Node).name) == "SfGate" and not bool(m.get("_switching")):
			lv = l0
			break
	if lv == null:
		push_warning("[sf-play] 等不到旧金山载入")
		return
	await _secs(2.0)
	if OS.get_cmdline_user_args().has("--sf-play-spawn"):
		return
	var br: Variant = lv.get("bridge")
	var pl: Variant = lv.get("player")
	if not (br is Node3D) or not (pl is Node3D):
		return
	var q: Array = (br as Node3D).call("at_s", DECK_S)
	var c: Vector3 = q[0]
	var d: Vector2 = q[1]      # s 增大的方向 = 往南；人要面朝北 = -d
	var p: Node3D = pl
	p.global_position = Vector3(c.x, float(lv.call("floor_at", c.x, c.z, c.y + 2.0)) + 0.05, c.z)
	p.set("velocity", Vector3.ZERO)
	p.set("ground_ref", c.y)
	var cam: Variant = lv.get("cam")
	if cam != null:
		(cam as Object).set("yaw", atan2(d.x, d.y))
	print("[sf-play] 放到大桥南边跨 s %.0f %s，往北走：桥面的怪 / 搜点见 scripts/sf_raid/sf_raid_deck.gd" % [DECK_S, str(p.global_position)])

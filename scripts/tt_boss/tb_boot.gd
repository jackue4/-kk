extends Node
## TB-01 开发用入口：scripts/tt_boss/tt_boss_test.tscn = 主场景 + 东京铁塔的 TtBoot + 这个节点。
## 等东京铁塔关卡建好，把人送到塔底的 Boss 场；关卡自己没挂导演（"TtBoss"）就在这里挂一个。
##   Godot --path . res://scripts/tt_boss/tt_boss_test.tscn                      直接进 Boss 场试玩
##   … -- --ttb=<模式>   自检 / 截图（scripts/tt_boss/tb_selftest.gd，导演看到 --ttb 开头的参数自己挂）
## 故意不写 class_name。

const DIRECTOR := "res://scripts/tt_boss/tb_director.gd"

var m: Node


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	if m == null:
		m = get_parent()
	var t := 0.0
	var lv: Node = null
	while t < 90.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var l: Variant = m.get("level")
		if l is Node and (l as Node).has_method("boss_point") and not bool(m.get("_switching")):
			lv = l
			break
	if lv == null:
		push_error("[ttb] 东京铁塔关卡没建起来")
		return
	var d := lv.get_node_or_null("TtBoss")
	if d == null:
		var scr: GDScript = load(DIRECTOR)
		d = scr.new()
		d.name = "TtBoss"
		d.set("level", lv)
		d.set("main", m)
		lv.add_child(d)
	lv.call("goto_boss")
	print("[ttb] 已到塔底 Boss 场")
	# 2026-12-15 正式关卡里龙是随机降临的；这个试玩入口不让人干等，进场就预警 10 秒（之后照正式的节奏）
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ttb") or a.begins_with("--tt-event"):
			return
	var ev: Variant = d.get("event")
	if ev != null and is_instance_valid(ev):
		(ev as Node).call("trigger", 10.0)

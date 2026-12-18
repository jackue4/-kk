extends SceneTree
## 投放体检的启动脚本（不用渲染）：
##   Godot --headless --path . -s res://scripts/raid_kit/rk_audit_run.gd -- --level=city      涩谷
##   … --level=sfgate   旧金山        … --level=tokyo_tower   东京        … --level=demo   假想新关卡：2 公里平地，61~90 级三圈，表里只填等级和怪
## 最后一行 [rk] RESULT PASS / FAIL。加新关卡：在 LEVELS 里加一行。

const Audit := preload("res://scripts/raid_kit/rk_audit.gd")
## 名字 → [启动场景, 关卡脚本, 几何脚本]
const LEVELS := {
	"city": ["res://scripts/city/city_test.tscn", "city_level.gd", "res://scripts/city_raid/city_geo.gd"],
	"sfgate": ["res://scripts/sfgate/sfgate_test.tscn", "sf_level.gd", "res://scripts/sf_raid/sf_raid_geo.gd"],
	"tokyo_tower": ["res://scripts/tokyo_tower/tokyo_tower_test.tscn", "tt_level.gd", "res://scripts/tokyo_raid/tokyo_geo.gd"],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var which := "demo"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			which = a.substr(8)
	var level: Node3D = null
	var geo: RefCounted = null
	if which == "demo":
		var d := load("res://scripts/raid_kit/rk_demo.gd") as GDScript
		level = d.call("flat")
		root.add_child(level)
		geo = d.new(level)
	else:
		var e: Array = LEVELS.get(which, [])
		if e.is_empty():
			print("[rk] RESULT FAIL 没有这一关：", which)
			quit(1)
			return
		change_scene_to_file(str(e[0]))
		for i in 2400:
			await process_frame
			level = _find(root, str(e[1]))
			if level != null and level.is_node_ready():
				break
		if level == null:
			print("[rk] RESULT FAIL 关卡没进去")
			quit(1)
			return
		for i in 30:
			await process_frame
		geo = (load(str(e[2])) as GDScript).new(level)
	print("[rk] ====== %s ======" % str(geo.call("map_name")))
	var bad := Audit.check(geo)
	for b: String in bad:
		print("[rk] 不对：", b)
	print("[rk] RESULT ", "PASS" if bad.is_empty() else "FAIL（%d 处）" % bad.size())
	quit(0 if bad.is_empty() else 1)


func _find(n: Node, want: String) -> Node3D:
	var s: Script = n.get_script()
	if s != null and s.resource_path.ends_with(want):
		return n as Node3D
	for c: Node in n.get_children():
		var r := _find(c, want)
		if r != null:
			return r
	return null

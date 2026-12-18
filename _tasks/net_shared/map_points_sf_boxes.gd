extends SceneTree
## PF-56h 给 PF-59d3 用：旧金山战损布景按画质档摆放，手机档和桌面档的碰撞盒不同。两档各搭一遍整关，逐值比对布景登记的盒子，
## 列出只在一档里有的。共享碰撞表（collision.bin.gz）里的楼和桥两档相同，不在比对范围内。只读，不写文件。
## 用法（仓库根）：Godot --headless --path 游戏源码 --script res://_tasks/net_shared/map_points_sf_boxes.gd
## 每行：哪一档、桥面弧长 s、横向 u（正 = 西）、中心、半宽、朝向、底顶高。故意不写 class_name。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fixed: RefCounted = (load("res://scripts/sfgate/sf_data.gd") as GDScript).new()
	if not bool(fixed.call("load_all")):
		print("PF56H BOXES sfgate FAIL 地图数据加载失败")
		quit(1)
		return
	var first := int(fixed.call("box_count"))
	var mob: Dictionary = await _boxes(true, first)
	var desk: Dictionary = await _boxes(false, first)
	if mob.is_empty() or desk.is_empty():
		print("PF56H BOXES sfgate FAIL 关卡加载失败")
		quit(1)
		return
	var only_m := _only(mob, desk)
	var only_d := _only(desk, mob)
	for line: String in only_m:
		print("PF56H BOX 仅手机档 ", line)
	for line: String in only_d:
		print("PF56H BOX 仅桌面档 ", line)
	print("PF56H BOXES sfgate 固定盒=%d 布景盒 手机档=%d 桌面档=%d 仅手机档=%d 仅桌面档=%d" % [first, _total(mob), _total(desk), only_m.size(), only_d.size()])
	quit(0)


## 布景盒 → 出现次数。行首是弧长，排序后就是从北到南
func _boxes(mobile: bool, first: int) -> Dictionary:
	var env: Dictionary = await Lib.offline_geo(self, "sfgate", mobile)
	if env.is_empty():
		return {}
	var level: Node3D = env["level"]
	var d: Object = level.get("data")
	var deck: Object = (env["geo"] as RefCounted).get("deck")
	var bx: PackedFloat32Array = d.get("bx")
	var bz: PackedFloat32Array = d.get("bz")
	var hx: PackedFloat32Array = d.get("bhx")
	var hz: PackedFloat32Array = d.get("bhz")
	var bc: PackedFloat32Array = d.get("bc")
	var bs: PackedFloat32Array = d.get("bs")
	var y0: PackedFloat32Array = d.get("by0")
	var ya: PackedFloat32Array = d.get("by1a")
	var yb: PackedFloat32Array = d.get("by1b")
	var out := {}
	for i in range(first, bx.size()):
		var su: Vector3 = deck.call("su_of", Vector3(bx[i], ya[i], bz[i]))
		var line := "s=%07.1f u=%.1f 中心=(%.4f, %.4f) 半宽=(%.4f, %.4f) 朝向=(%.5f, %.5f) 底=%.4f 顶=%.4f/%.4f" % [su.x, su.y, bx[i], bz[i],
				hx[i], hz[i], bc[i], bs[i], y0[i], ya[i], yb[i]]
		out[line] = int(out.get(line, 0)) + 1
	level.free()
	return out


static func _only(a: Dictionary, b: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for line: String in a:
		for _i in maxi(int(a[line]) - int(b.get(line, 0)), 0):
			out.append(line)
	out.sort()
	return out


static func _total(a: Dictionary) -> int:
	var n := 0
	for k: String in a:
		n += int(a[k])
	return n

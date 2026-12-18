extends SceneTree
## 2026-12-10：把 res://scripts 下所有 .gd 都 load 一遍（编译），打印编译失败的。用法：godot --headless --path . -s res://_tasks/drop_reskin/compile_all.gd


func _init() -> void:
	var bad: Array = []
	var n := 0
	var stack: Array = ["res://scripts"]
	while not stack.is_empty():
		var d: String = stack.pop_back()
		for sub: String in DirAccess.get_directories_at(d):
			stack.append(d + "/" + sub)
		for f: String in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				n += 1
				var s: Variant = load(d + "/" + f)
				if s == null or not (s as GDScript).can_instantiate():
					bad.append(d + "/" + f)
	print("[compile-all] %d 个脚本，失败 %d 个：%s" % [n, bad.size(), str(bad)])
	quit()

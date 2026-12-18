extends SceneTree
## 只编译：把 scripts/sword_god、_tasks/sword_god 下的脚本都载入一遍。
func _init() -> void:
	for d: String in ["res://scripts/sword_god", "res://_tasks/sword_god"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd") and f != "check.gd":
				var s: GDScript = load(d + "/" + f)
				if s == null or not s.can_instantiate():
					print("[chk] FAIL ", f)
	quit()

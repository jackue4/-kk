extends SceneTree
## 编译自检：五个画面节点文件 + kit + 特效库都能载入
func _init() -> void:
	var bad := 0
	for f: String in ["lz_spear", "lz_shade", "lz_tear", "lz_rod", "look_leishen_zeus", "lz_vfx", "lz_post", "kit_leishen_zeus", "wk/lz48_look"]:
		var p := "res://scripts/inherit/leishen_zeus/%s.gd" % f
		if not ResourceLoader.exists(p):
			print("MISSING ", p)
			continue
		var gs: Variant = load(p)
		var ok: bool = gs is GDScript and (gs as GDScript).can_instantiate()
		print("OK   " if ok else "FAIL ", p)
		if not ok:
			bad += 1
	print("CHECK bad=", bad)
	quit(bad)

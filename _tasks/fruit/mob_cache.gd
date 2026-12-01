extends SceneTree
## 测试脚本（无 class_name）：load 过、引用放掉之后脚本还在不在缓存里（决定 warm 之后第一次化龙 / 神龙降世要不要重新解析脚本）
func _initialize() -> void:
	var fx := Node3D.new()
	root.add_child(fx)
	Vfx.root = fx
	var p := ["res://scripts/heroes/kit_dragon.gd", "res://scripts/heroes/dragon_body.gd", "res://scripts/heroes/dragon_fx.gd", "res://scripts/heroes/dragon_breath.gd", "res://scripts/heroes/dragon_serpent.gd", "res://scripts/heroes/dragon_cine.gd"]
	if true:
		var ks: GDScript = load(p[0])
		var wn: Array = ks.call("warm_nodes")
		for n in wn:
			if n is Node:
				(n as Node).free()
	await process_frame
	await process_frame
	for q: String in p:
		print("[cache] %s cached=%s" % [q.get_file(), str(ResourceLoader.has_cached(q))])
	var t := Time.get_ticks_usec()
	load(p[5])
	print("[cache] load dragon_cine %.1f ms" % ((Time.get_ticks_usec() - t) * 0.001))
	quit()

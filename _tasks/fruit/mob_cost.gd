extends SceneTree
## 化龙果实：几个现做的东西各花多少 CPU（测试脚本，故意不写 class_name）。headless 跑：
## Godot --headless --path . -s res://_tasks/fruit/mob_cost.gd [-- --lite]

func _initialize() -> void:
	var fx := Node3D.new()
	root.add_child(fx)
	Vfx.root = fx
	Vfx.lite = OS.get_cmdline_user_args().has("--lite")
	var t := Time.get_ticks_usec()
	var Body: GDScript = load("res://scripts/heroes/dragon_body.gd")
	var Fx: GDScript = load("res://scripts/heroes/dragon_fx.gd")
	var Kit: GDScript = load("res://scripts/heroes/kit_dragon.gd")
	var Cine: GDScript = load("res://scripts/heroes/dragon_cine.gd")
	print("[cost] load scripts %.1f ms" % ((Time.get_ticks_usec() - t) * 0.001))
	for k in 3:
		t = Time.get_ticks_usec()
		var s: Node3D = Body.call("make_serpent", 14.0)
		var t1 := Time.get_ticks_usec()
		fx.add_child(s)
		s.call("reset", Vector3(0, 2, 0), Vector3.FORWARD)
		var t2 := Time.get_ticks_usec()
		for i in 10:
			s.call("drive", Vector3(sin(i * 0.3) * 3.0, 2.0 + i * 0.2, -i * 0.8))
		var t3 := Time.get_ticks_usec()
		print("[cost] serpent#%d make %.2f ms, add+reset %.2f ms, drive x10 %.2f ms" % [k, (t1 - t) * 0.001, (t2 - t1) * 0.001, (t3 - t2) * 0.001])
		t = Time.get_ticks_usec()
		s.call("set_look", true, 0.35)
		print("[cost] serpent#%d set_look ghost %.2f ms" % [k, (Time.get_ticks_usec() - t) * 0.001])
		t = Time.get_ticks_usec()
		var a: Variant = s.call("afterimage")
		print("[cost] serpent#%d afterimage %.2f ms" % [k, (Time.get_ticks_usec() - t) * 0.001])
		s.queue_free()
	t = Time.get_ticks_usec()
	var wn: Array = Kit.call("warm_nodes")
	print("[cost] kit warm_nodes %.1f ms (%d nodes)" % [(Time.get_ticks_usec() - t) * 0.001, wn.size()])
	for n in wn:
		if n is Node and (n as Node).get_parent() == null:
			(n as Node).free()
	quit()

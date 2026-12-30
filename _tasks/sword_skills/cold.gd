extends SceneTree
## 首放卡顿探针：预热一遍、再真放一遍，列出最慢的几帧。显卡驱动会按源码存编好的着色器，所以每次往源码里掺一个新数，逼它重编。
##   python -I <隐藏运行器> … -s res://_tasks/sword_skills/cold.gd -- [--no-warm] [--yin | --oath]

func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var salt := "\nconst float salt_%d = %d.5;\n" % [Time.get_ticks_usec(), randi() % 1000]
	for dir: String in ["res://fx/yin_mo_zhan/shaders/", "res://fx/crimson_oath/shaders/"]:
		for f: String in DirAccess.get_files_at(dir):
			if f.ends_with(".gdshader"):
				var sh: Shader = load(dir + f)
				sh.set_meta("keep", true)
				var code := sh.code
				var at := code.find("void fragment()")
				code = code.insert(at, salt).insert(code.insert(at, salt).find("{", at + salt.length()) + 1, "\n\tif (UV.x > 1e6 + salt_%s) discard;\n" % salt.get_slice("salt_", 1).get_slice(" ", 0))
				sh.code = code
				_hold.append(sh)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 4, 14)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	root.add_child(env)
	var stage := Node3D.new()
	root.add_child(stage)
	Vfx.root = stage
	for i in 5:
		await process_frame
	var which: Array = ["cg_yin", "cg_oath"]
	if args.has("--yin"):
		which = ["cg_yin"]
	elif args.has("--oath"):
		which = ["cg_oath"]
	for nm: String in which:
		var kit: GDScript = load("res://scripts/heroes/%s.gd" % nm)
		if not args.has("--no-warm"):
			var t0 := Time.get_ticks_usec()
			var box := Node3D.new()
			cam.add_child(box)
			box.position = Vector3(0, 0, -6)
			for n: Node3D in kit.call("warm_nodes"):
				box.add_child(n)
			for i in 3:
				await process_frame
			box.queue_free()
			await process_frame
			print("[cold] %s 预热 %.0f ms" % [nm, (Time.get_ticks_usec() - t0) * 0.001])
		var n: Node3D
		if nm == "cg_yin":
			n = kit.call("fly", Vector3(0, 3.5, 6), Vector3.FORWARD, 30.0, 1.0)
		else:
			n = kit.call("make", Vector3(0, 1, 6), Vector3.FORWARD, 0.0, not args.has("--peer"))
			root.add_child(n)
		var slow: Array = []
		var last := Time.get_ticks_usec()
		var t := 0.0
		while is_instance_valid(n) and t < 10.0:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) * 0.001
			last = now
			t += root.get_process_delta_time()
			if ms > 25.0:
				slow.append("%.2f 秒 %.0f ms" % [t, ms])
		print("[cold] %s 慢帧：%s" % [nm, "，".join(slow) if not slow.is_empty() else "没有"])
	print("[cold] 完")
	quit()


var _hold: Array = []

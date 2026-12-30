extends SceneTree
## 都市计划开页开销：每一帧脚本用了多久、哪一步最慢。每步量两遍，第一遍是冷的（贴图和着色器都没见过）。
## python -I _tasks/trailer/run_hidden.py . _shots/spcost --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/season/open_cost.gd
const Fake := preload("res://_tasks/season/fake_room.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(nm: String, n: int) -> void:
	var v: Array[String] = []
	var worst := 0.0
	for i in n:
		var t := Time.get_ticks_usec()
		await process_frame
		var ms := float(Time.get_ticks_usec() - t) / 1000.0
		worst = maxf(worst, ms)
		v.append("%.0f" % ms)
	print("[cost] %s 最慢 %.1f 毫秒，超过 16.7 的 %d 帧：%s" % [nm, worst, v.filter(func(x: String) -> bool: return x.to_float() > 16.7).size(), " ".join(v)])


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var f := Fake.new()
	f.set_day(14)
	f.level(23, 20)
	f.bind()
	var gd: GDScript = load("res://scripts/season/sp_page.gd")
	for i in 60:
		await process_frame
	for k in 2:
		var t0 := Time.get_ticks_usec()
		var p: Node = gd.new()
		var t1 := Time.get_ticks_usec()
		root.add_child(p)
		var t2 := Time.get_ticks_usec()
		print("[cost] 第 %d 遍 new %.1f add_child %.1f 毫秒" % [k + 1, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
		await _frames("开页", 40)
		await create_timer(0.8).timeout
		for i in [1, 2, 0]:
			var t := Time.get_ticks_usec()
			p.call("tap", "tab%d" % i)
			print("[cost] tap tab%d %.1f 毫秒" % [i, (Time.get_ticks_usec() - t) / 1000.0])
			await _frames("切页 %d" % i, 50)
			await create_timer(0.5).timeout
			if i == 1:
				(p.get("_sec") as Node).call("tap", "sub1", Vector2.ZERO)
				await _frames("本周", 40)
		# 领一级：按下去、回执、闪光、金币飞
		var tc := Time.get_ticks_usec()
		p.call("tap", "f%d" % (21 + k), Vector2(700, 430))
		f.level(23, 21 + k)
		f.row["lingshi"] = int(f.row["lingshi"]) + 1800
		f.answer("OK", {"op": "claim", "at": "f%d" % (21 + k), "gain": {"d": 0, "c": 1800, "shard": 0, "reveal": 0, "rune": 0, "gear": [], "skills": [], "picks": [0, 0, 0]}}, "season")
		print("[cost] tap 领取 %.1f 毫秒" % [(Time.get_ticks_usec() - tc) / 1000.0])
		await _frames("领一级", 60)
		p.call("_pop").call("show_unlock", p.get("_s"), 2, 23, 33)
		await _frames("解锁成功", 40)
		(p.get("_modal") as Node).call("shut")
		await create_timer(0.4).timeout
		var t3 := Time.get_ticks_usec()
		p.call("tap", "shop")
		print("[cost] tap shop %.1f 毫秒" % [(Time.get_ticks_usec() - t3) / 1000.0])
		await _frames("购买页", 40)
		p.call("shut", false, true)
		await create_timer(0.3).timeout
	print("[cost] PASS")
	quit()

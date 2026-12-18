extends SceneTree
## 天上的眼的小样（不进游戏）：二阶段的裂缝 + 大眼 → 三阶段裂缝撑开吞掉整片天、眼珠冲过来 → 各个方向看一圈 → 一只开火 → 收回去。跑法同 lab.gd：
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/se_rift [--rendering-method gl_compatibility] -s res://_tasks/sf_boss/lab_rift.gd -- [--tag=gl_] [--lite]
## 输出 _shots/preview/rift_<tag>*.jpg

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const Rift := preload("res://scripts/sf_boss/se_rift.gd")
const Void := preload("res://scripts/sf_boss/se_void.gd")

var cam: Camera3D
var vd: Node3D = null


func _initialize() -> void:
	_run.call_deferred()


func _look(az: float, el: float, fov := 70.0) -> void:
	var f := Rift.frame(Vector3.RIGHT, Vector3.BACK)
	cam.fov = fov
	cam.look_at(cam.position + (Void._dir(f, az, el) as Vector3) * 100.0)


func _run() -> void:
	var av := OS.get_cmdline_user_args()
	var tag := ""
	for a: String in av:
		if a.begins_with("--tag="):
			tag = a.substr(6)
	var lite := av.has("--lite")
	root.get_window().size = Vector2i(1280, 592)
	var w := Node3D.new()
	root.add_child(w)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.06, 0.26)
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	cam = Camera3D.new()
	cam.far = 6000.0
	w.add_child(cam)
	cam.current = true
	Fx.setup(w, lite)
	var c := Vector3(0.0, 71.0, 0.0)
	var d := Vector3.RIGHT
	var r := Vector3.BACK
	cam.position = c + Vector3.UP * 3.0
	var ns: Array = []
	var rift: Node3D = Rift.new()
	w.add_child(rift)
	rift.call("sky", c, d, r, lite)
	rift.call("rip")
	ns.append(rift)

	var t := 0.0
	var shots: Array = [[3.2, -4.0, 20.0, 70.0], [4.2, -4.0, 22.0, 78.0], [4.6, -4.0, 24.0, 86.0], [5.3, -4.0, 26.0, 92.0], [6.0, -4.0, 26.0, 92.0], [8.0, -4.0, 22.0, 80.0],
		[8.3, 62.0, 20.0, 80.0], [8.6, 130.0, 20.0, 80.0], [8.9, 200.0, 20.0, 80.0], [9.2, 262.0, 20.0, 80.0], [9.5, 310.0, 14.0, 80.0], [9.8, 20.0, -30.0, 80.0],
		[13.2, 93.0, 18.0, 70.0], [14.0, 93.0, 18.0, 70.0], [15.4, 60.0, -52.0, 80.0], [17.3, -4.0, 22.0, 80.0]]
	var ev: Array = [[1.9, func() -> void: rift.call("wake")],
		[3.5, func() -> void:
			vd = Void.new()
			w.add_child(vd)
			vd.call("setup", c, d, r, 34.0, lite)
			vd.call("swallow")
			for i in Rift.EYES.size():
				var n: Node3D = Rift.new()
				w.add_child(n)
				n.call("flame", c, d, r, i, lite)
				n.call("arrive", 0.95 + 0.13 * float(i))
				ns.append(n)],
		[4.25, func() -> void: rift.call("melt")],
		[10.0, func() -> void:
			for i in range(1, ns.size()):
				(ns[i] as Node3D).call("gaze" if i == 5 else "stare", 3.8 if i == 5 else true)],
		[13.85, func() -> void: (ns[5] as Node3D).call("fire")],
		[14.1, func() -> void:
			var n: Node3D = Rift.new()
			w.add_child(n)
			n.call("deep", Vector3(0.0, 34.0, 0.0), d, r, lite)
			n.call("arrive", 0.0)
			ns.append(n)],
		[16.4, func() -> void:
			vd.call("spit")
			for n: Variant in ns:
				(n as Node3D).call("shut")]]
	var k := 0
	while k < shots.size():
		var s: Array = shots[k]
		_look(s[1], s[2], s[3])
		await process_frame
		t += 1.0 / 60.0
		while not ev.is_empty() and t >= float((ev[0] as Array)[0]):
			((ev.pop_front() as Array)[1] as Callable).call()
		var rg := 0.0
		for n: Variant in ns:
			if is_instance_valid(n):
				(n as Node3D).call("tick", 1.0 / 60.0, c)
				rg = maxf(rg, float((n as Node3D).get("_rage")))
		if is_instance_valid(vd):
			vd.set("rage", rg)
			vd.set("stare", 1.0 if t > 10.0 else 0.0)
			vd.call("tick", 1.0 / 60.0, c)
		if t >= float(s[0]):
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg("res://_shots/preview/rift_%s%02d.jpg" % [tag, k], 0.92)
			k += 1
	quit()

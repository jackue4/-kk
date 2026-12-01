extends SceneTree
## 无窗口：沿 dragon_gallery 的俯冲路径喂头，打印脊线各节的位置 / 上方向 / 相邻节夹角（查急弯、拧转）
## Godot --headless --path . -s res://_tasks/fruit/dragon_spine_dump.gd
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var d := DragonBody.make_serpent(13.0)
	w.add_child(d)
	var a := Vector3(0, 16, -14)
	var b := Vector3(0, 16, -4)
	var g := Vector3(0, 0.6, 6)
	d.call("reset", a, Vector3(0, 0, 1))
	for f in 74:
		var t := float(f) / 100.0
		var p: Vector3
		if t < 0.35:
			p = a.lerp(b, t / 0.35)
		else:
			var k := (t - 0.35) / 0.65
			var q0 := b.lerp(b + Vector3(0, 2, 5), k)
			var q1 := (b + Vector3(0, 2, 5)).lerp(g, k)
			p = q0.lerp(q1, k * k)
		d.call("drive", p)
		await process_frame
	var pts: PackedVector3Array = d.get("_pts")
	var ups: PackedVector3Array = d.get("_ups")
	var tr: PackedVector3Array = d.get("_trail")
	print("trail n=", tr.size(), " first=", tr.slice(0, 6))
	for k in pts.size():
		var ang := 0.0
		if k > 0 and k < pts.size() - 1:
			ang = rad_to_deg((pts[k] - pts[k - 1]).angle_to(pts[k + 1] - pts[k]))
		print("%2d p=%s up=%s bend=%.1f seg=%.3f" % [k, pts[k], ups[k], ang, pts[k].distance_to(pts[maxi(k - 1, 0)])])
	# 开销：drive（重算脊线）+ _push（写给材质）各 1000 次
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		d.call("drive", Vector3(sin(i * 0.05) * 5.0, 10.0, i * 0.3))
	var t1 := Time.get_ticks_usec()
	for i in 1000:
		d.call("_push")
	var t2 := Time.get_ticks_usec()
	print("[cost] drive %.1f us/次  push %.1f us/次" % [float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0])
	quit()

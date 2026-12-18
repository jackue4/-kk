extends SceneTree
## 旧金山整张图的俯视总览（规划局内三圈用）：godot --headless --path . -s res://_tasks/lv90/sf_overview.gd -- [out.png] [m_per_px]
## 海 = 蓝、陆地按海拔灰绿、楼 = 深靛、桥面 = 橙；核心区 / 城区框线；地标打点（控制台打印坐标）。故意不写 class_name。

const SfData := preload("res://scripts/sfgate/sf_data.gd")


func _initialize() -> void:
	# 地图数据在内容包里，要等 Content 节点进树后才能取路径
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "res://_tasks/lv90/sf_overview.png"
	var mpp := float(args[1]) if args.size() > 1 else 8.0
	var d := SfData.new()
	if not d.load_all():
		quit(1)
		return
	var w := int((d.hi.x - d.lo.x) / mpp)
	var h := int((d.hi.y - d.lo.y) / mpp)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var land := 0
	var bld := 0
	for j in h:
		for i in w:
			var x := d.lo.x + (float(i) + 0.5) * mpp
			var z := d.lo.y + (float(j) + 0.5) * mpp
			var t := d.terrain(x, z)
			var c := Color(0.25, 0.45, 0.75)
			if t > d.sea + 0.3:
				land += 1
				var k := clampf(t / 200.0, 0.0, 1.0)
				c = Color(0.55, 0.68, 0.5).lerp(Color(0.85, 0.82, 0.7), k)
				var sh := d.solid_h(x, z)
				if sh > t + 2.0:
					c = Color(0.22, 0.22, 0.38)
					bld += 1
			elif d.solid_h(x, z) > d.sea + 20.0:
				c = Color(0.95, 0.45, 0.15)
			if d.tier(x, z) != d.tier(x + mpp, z) or d.tier(x, z) != d.tier(x, z + mpp):
				c = Color(1, 1, 1)
			img.set_pixel(i, j, c)
	for bd: Dictionary in d.meta.get("buildings", []):
		var i0 := int((float(bd["x"]) - d.lo.x) / mpp)
		var j0 := int((float(bd["z"]) - d.lo.y) / mpp)
		if i0 >= 0 and i0 < w and j0 >= 0 and j0 < h:
			img.set_pixel(i0, j0, Color(0.2, 0.18, 0.4))
			bld += 1
	for q: Array in (d.meta["bridge"] as Dictionary).get("deck", []):
		var i1 := int((float(q[0]) - d.lo.x) / mpp)
		var j1 := int((float(q[1]) - d.lo.y) / mpp)
		if i1 >= 0 and i1 < w and j1 >= 0 and j1 < h:
			img.set_pixel(i1, j1, Color(0.95, 0.45, 0.15))
	var lm: Dictionary = d.meta.get("landmarks", {})
	for k: String in lm.keys():
		var p: Array = lm[k]
		var i := int((float(p[0]) - d.lo.x) / mpp)
		var j := int((float(p[1]) - d.lo.y) / mpp)
		for a in range(-3, 4):
			for b in range(-3, 4):
				if i + a >= 0 and i + a < w and j + b >= 0 and j + b < h:
					img.set_pixel(i + a, j + b, Color(1.0, 0.1, 0.3))
		print("[sfov] 地标 %s (%.0f, %.0f) 海拔 %.1f" % [k, float(p[0]), float(p[1]), d.terrain(float(p[0]), float(p[1]))])
	img.save_png(out)
	print("[sfov] %d×%d 像素（%.0f 米 / 像素）范围 x %.0f..%.0f z %.0f..%.0f；陆地 %.1f km² 楼 %.0f 栋" % [w, h, mpp, d.lo.x, d.hi.x, d.lo.y, d.hi.y,
			float(land) * mpp * mpp / 1.0e6, float(bld)])
	quit(0)

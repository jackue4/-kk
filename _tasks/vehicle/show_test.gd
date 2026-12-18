extends SceneTree
## VH-01 演出 · 无头彩排：自动驾驶（show_pilot.gd）跑盘山道（下山）/ 城市路线，量用时、均速、离走线 / 出路面、漂移 / 氮气占比、方向顺不顺。
##   Godot --headless --path . -s res://_tasks/vehicle/show_test.gd [-- --car=wolf --road=touge|city --edge --trace]
## 地面高度取路线自己的点（坡照算），没有楼和墙 —— 碰墙要进图跑（vh_boot --do=show）。
const Show := preload("res://_tasks/vehicle/vh_show.gd")


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _init() -> void:
	var road := _arg("--road", "touge")
	var path := PackedVector3Array()
	var bounds := PackedVector2Array()
	var w := 7.0
	var cap := 75.0
	if road == "touge":
		var r: Array = Show.touge_path()
		path = r[0]
		w = float(r[1])
		cap = 62.0
	else:
		var r: Array = Show.city_path()
		path = r[0]
		bounds = r[1]
	cap = float(_arg("--cap", str(cap)))
	for car: String in _arg("--car", "meteor,wolf,cat,wild").split(","):
		var tn: Dictionary = (load("res://scripts/vehicle/vh_tune.gd") as GDScript).call("of", car)
		var pl: RefCounted = (load("res://_tasks/vehicle/show_pilot.gd") as GDScript).new()
		pl.set("cap", cap)
		var t0 := Time.get_ticks_msec()
		pl.call("setup", path, w, tn, 1.3, bounds)
		var ms := Time.get_ticks_msec() - t0
		if OS.get_cmdline_user_args().has("--widths"):
			var Wv: PackedVector2Array = pl.get("W")
			var Ov: PackedFloat32Array = pl.get("O")
			var zs := PackedStringArray()
			for z: Array in pl.get("Z"):
				zs.append("%d-%d" % [int(z[0]), int(z[1])])
			print("  漂移弯 ", " ".join(zs))
			var ws := PackedStringArray()
			for i in range(0, Wv.size(), 25):
				ws.append("%d:%.0f/%.0f(%+.1f)" % [i, Wv[i].x, Wv[i].y, Ov[i]])
			print("  路宽 左/右(走线) ", " ".join(ws))
		var L: PackedVector3Array = pl.get("L")
		var s: RefCounted = (load("res://scripts/vehicle/vh_sim.gd") as GDScript).new()
		s.call("setup", tn, func(_x: float, _z: float, _y: float) -> float: return L[int(pl.get("idx"))].y)
		s.call("place", L[0], atan2(L[6].x - L[0].x, L[6].z - L[0].z))
		var t := 0.0
		var dt := 1.0 / float(_arg("--fps", "60"))
		var worst := 0.0
		var sum := 0.0
		var fr := 0
		var outs := 0
		var was_out := false
		var drifts := 0
		var was_dr := false
		var vmax := 0.0
		while not bool(pl.get("done")) and t < 400.0:
			if OS.get_cmdline_user_args().has("--lag"):      # 同进图：这一帧算的输入下一帧才用上
				s.call("step", dt)
				pl.call("drive", s, dt)
			else:
				pl.call("drive", s, dt)
				s.call("step", dt)
			s.set("events", [])
			t += dt
			var ol: float = pl.call("off_line", s)
			var orr: float = float(pl.call("over", s)) + w * 0.5      # 同 w/2 比：> w/2 就是出了路面
			worst = maxf(worst, orr)
			sum += ol
			fr += 1
			vmax = maxf(vmax, float(s.call("speed")))
			if orr > w * 0.5 - 0.2 and not was_out:
				outs += 1
				was_out = true
				if OS.get_cmdline_user_args().has("--edge"):
					print("    出去：%.1f 秒 第 %d 米 车速 %.0f 漂 %s 离中心 %.1f 在%s侧" % [t, int(pl.get("idx")), float(s.call("speed")) * 3.6, s.get("drift"), orr, "弯内" if float(pl.call("side", s)) > 0.0 else "弯外"])
			elif orr < w * 0.5 - 0.8:
				was_out = false
			var dr: bool = s.get("drift")
			if dr and not was_dr:
				drifts += 1
			was_dr = dr
			if OS.get_cmdline_user_args().has("--trace") and int(t * 60.0) % 12 == 0:
				print("  %.1f 秒 第 %d 米 车速 %.0f 计划 %.0f 打 %.2f 油 %.2f 刹 %.1f 手 %s 氮 %s 漂 %s 角 %.0f 离线 %.1f 地 %s 高 %.1f 路高 %.1f" % [t, int(pl.get("idx")), float(s.call("speed")) * 3.6, float((pl.get("V") as PackedFloat32Array)[int(pl.get("idx"))]) * 3.6, float(s.get("in_steer")), float(s.get("in_gas")), float(s.get("in_brake")), s.get("in_hand"), s.get("in_nitro"), dr, rad_to_deg(float(s.get("ang"))), ol, s.get("grounded"), (s.get("pos") as Vector3).y, L[int(pl.get("idx"))].y])
		var ln := float(pl.call("length"))
		var st: Dictionary = pl.get("stat")
		print("%s %s %.0f 米（算走线 %d ms，%d 个漂移弯）：%.1f 秒，均速 %.0f 最高 %.0f；离走线平均 %.2f，离中心最远 %.1f / %.1f，贴边 %d；漂 %d 把（换边 %d，占 %.0f%%），氮气占 %.0f%%；方向每秒走 %.2f、来回 %.1f 次/秒；%s" % [
			car, road, ln, ms, (pl.get("Z") as Array).size(), t, ln / t * 3.6, vmax * 3.6, sum / fr, worst, w * 0.5, outs, drifts, int(st["flip"]), float(st["drift_t"]) / t * 100.0, float(st["nos_t"]) / t * 100.0,
			float(st["st_rate"]) / t, float(st["rev"]) / t, "跑完" if bool(pl.get("done")) else "没跑完"])
	quit()

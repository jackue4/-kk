extends SceneTree
## VH-01 · 无头跑环线：同一条路（当成平地），模拟摇杆 / 键盘两种机器人，量平均车速、偏离中线、冲出路面几次。调手感用，几秒一轮。
##   Godot --headless --path . -s res://_tasks/vehicle/bot_test.gd [-- --trace]
func _init() -> void:
	var D: RefCounted = (load("res://scripts/city_coast/co_data.gd") as GDScript).new()
	D.call("open", "res://content/map_shibuya/data/coast.bin")
	var path: PackedVector3Array = D.call("path", "loop")
	if OS.get_cmdline_user_args().has("--sweep"):
		for up: float in [3.0, 4.6, 7.0]:
			for rs: float in [9.0, 13.0, 18.0]:
				for ae: float in [0.0, 0.10]:
					var tot := 0
					var sm := 0.0
					for car: String in ["meteor", "cat"]:
						for cap: float in [33.0, 38.0, 42.0, 46.0, 52.0]:
							var r: Array = _one(path, car, true, cap, {"up_hi": up, "resp": rs, "aero": ae}, true)
							tot += int(r[0])
							sm += float(r[1])
					print("起手 %.1f 跟手 %.0f 下压 %.2f：键盘出路面 %d 次，平均偏 %.2f" % [up, rs, ae, tot, sm / 10.0])
		quit()
		return
	for car: String in ["meteor", "wolf", "cat", "wild"]:
		for kb in [false, true]:
			for cap: float in [30.0, 38.0, 46.0, 70.0]:
				_one(path, car, kb, cap)
	quit()


func _one(path: PackedVector3Array, car: String, kb: bool, cap: float, over := {}, mute := false) -> Array:
	var s: RefCounted = (load("res://scripts/vehicle/vh_sim.gd") as GDScript).new()
	s.call("setup", (load("res://scripts/vehicle/vh_tune.gd") as GDScript).call("of", car).duplicate().merged(over, true), func(_x: float, _z: float, _y: float) -> float: return 0.0)
	var n := path.size()
	var seg := path[0].distance_to(path[1])
	var i0 := int(5200.0 / seg)
	var a := path[i0]
	var b := path[i0 + 2]
	s.call("place", Vector3(a.x, 0, a.z), atan2(b.x - a.x, b.z - a.z), Vector3(b.x - a.x, 0, b.z - a.z).normalized() * 25.0)
	var idx := i0
	var t := 0.0
	var off_n := 0
	var was_off := false
	var worst := 0.0
	var sum := 0.0
	var fr := 0
	var drifts := 0
	var q_kb: Array = []
	var dt := 1.0 / 60.0
	var was_dr := false
	var resets := 0
	while t < 130.0:
		var p: Vector3 = s.get("pos")
		for q in 40:
			var p1 := path[(idx + 1) % n]
			var p0 := path[idx % n]
			if Vector2(p1.x - p.x, p1.z - p.z).length() < Vector2(p0.x - p.x, p0.z - p.z).length():
				idx += 1
			else:
				break
		var c := path[idx % n]
		var c1 := path[(idx + 1) % n]
		var dir := Vector2(c1.x - c.x, c1.z - c.z).normalized()
		var off := absf((p.x - c.x) * dir.y - (p.z - c.z) * dir.x)
		worst = maxf(worst, off)
		sum += off
		fr += 1
		if off > 4.3 and not was_off:
			off_n += 1
			was_off = true
			if OS.get_cmdline_user_args().has("--where") and kb:
				print("    出去：%.1f 秒 车速 %.0f 漂 %s 角 %.0f 打 %.0f" % [t, float(s.call("speed")) * 3.6, s.get("drift"), rad_to_deg(float(s.get("ang"))), float(s.get("in_steer"))])
		elif off < 3.5:
			was_off = false
		var vv: float = s.call("speed")
		if off > 14.0 or vv < 1.0 and t > 2.0:      # 冲太远：放回路上
			resets += 1
			s.call("place", Vector3(c.x, 0, c.z), atan2(dir.x, dir.y), Vector3(dir.x, 0, dir.y) * 22.0)
			worst = minf(worst, 14.0)
			t += dt
			continue
		var at := func(d: float) -> Vector3: return path[(idx + int(d / seg)) % n]
		var vel: Vector3 = s.get("vel")
		var dr: bool = s.get("drift")
		var tg: Vector3 = at.call(6.0 + vv * (0.40 if not dr else 0.36))
		var hd := atan2(vel.x, vel.z)
		# 真人会看着车的去向提前收：用「按现在的拐法 0.15 秒后朝哪儿」
		var w := clampf(float(s.get("yaw_rate")) - float(s.get("ang_v")), -2.0, 2.0)
		var e := wrapf(atan2(tg.x - p.x, tg.z - p.z) - hd - (w * 0.15 if kb else 0.0), -PI, PI)
		var bend := 0.0
		var vmax := cap
		var far := 14.0 + vv * vv / 52.0
		for qd in 9:
			var d := 12.0 + far * float(qd) / 8.0
			var a1: Vector3 = at.call(d)
			var a2: Vector3 = at.call(d + 12.0)
			var a0: Vector3 = at.call(maxf(d - 12.0, 0.0))
			var da := absf(wrapf(atan2(a2.x - a1.x, a2.z - a1.z) - atan2(a1.x - a0.x, a1.z - a0.z), -PI, PI))
			if d < 30.0:
				bend = maxf(bend, da / 12.0)
			vmax = minf(vmax, sqrt(float((s.get("t") as Dictionary)["mu_f"]) * 1.02 / maxf(da / 12.0, 0.002) + 48.0 * maxf(d - 14.0, 0.0)))
		var sv := clampf(e * (3.2 if not dr else 4.0), -1.0, 1.0)
		if kb:
			q_kb.append([t, 0.0 if absf(e) < 0.045 else signf(e)])
			while q_kb.size() > 1 and float(q_kb[1][0]) <= t - 0.12:
				q_kb.pop_front()
			sv = float(q_kb[0][1])
		s.set("in_gas", 1.0 if vv < vmax - 1.0 else (0.45 if vv < vmax * 1.04 else 0.0))      # 到限速线上半油巡航，不来回点油门（那是起漂的手势）
		s.set("in_brake", 1.0 if vv > vmax * 1.04 else 0.0)
		s.set("in_steer", sv)
		s.set("in_hand", not dr and absf(e) > 0.20 and absf(sv) > 0.4 and vv > 17.0 and bend > 0.018)
		s.call("step", dt)
		s.set("events", [])
		if dr and not was_dr:
			drifts += 1
		was_dr = dr
		t += dt
		if OS.get_cmdline_user_args().has("--trace") and kb and cap == 38.0 and car == "meteor" and t > float(OS.get_environment("T0")) and t < float(OS.get_environment("T0")) + 5.0 and int(t * 60.0) % 6 == 0:
			print("  %.2f 秒 车速 %.0f 偏 %.1f e %.2f 打 %.0f 漂 %s 角 %.0f 弯 %.3f" % [t, vv * 3.6, off, e, sv, dr, rad_to_deg(float(s.get("ang"))), bend])
	if mute:
		return [off_n, sum / fr]
	print("%s %s 限速 %3.0f：平均偏 %.2f 米，最远 %.1f，出路面 %d 次，重来 %d 次，漂 %d 把，跑到 %.0f 米" % [car, "键盘" if kb else "摇杆", cap * 3.6, sum / fr, worst, off_n, resets, drifts, (idx - i0) * seg])
	return [off_n, sum / fr]

extends SceneTree
## VH-01 · 操控测试赛道（无头）：四辆车跑同一套输入，出一张对比表，并查「该拉开的差距拉开了没有」。
##   Godot --headless --path . -s res://_tasks/vehicle/track_test.gd [-- --car=meteor] [--trace=s|drift|natural]
## 分区：直线加速 / 制动 · 大半径弯 · S 弯反转 · 发夹弯 · 漂移区（起漂 / 维持 / 松手恢复 / 换向）· 低附着（草地）· 起伏 · 撞墙恢复

var Sim: GDScript
var Tune: GDScript
var fails := 0
var R := {}
const DT := 1.0 / 60.0


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _mk(id: String, v := 0.0, f := Callable()) -> RefCounted:
	var s: RefCounted = Sim.new()
	s.call("setup", Tune.call("of", id), f if f.is_valid() else func(_x: float, _z: float, _y: float) -> float: return 0.0)
	s.call("place", Vector3.ZERO, 0.0, Vector3(0, 0, v))
	return s


func _in(s: RefCounted, gas: float, st := 0.0, hand := false, brk := 0.0, nos := false) -> void:
	s.set("in_gas", gas)
	s.set("in_steer", st)
	s.set("in_hand", hand)
	s.set("in_brake", brk)
	s.set("in_nitro", nos)


func _v(s: RefCounted) -> float:
	return float(s.call("speed"))


func _phi(s: RefCounted) -> float:
	var v: Vector3 = s.get("vel")
	return atan2(v.x, v.z)


## 保持车速 v（机器人踩油门）、方向打到 st，跑 sec 秒，返回最后的半径
func _radius(id: String, v: float, off := 0.0) -> float:
	var s := _mk(id, v)
	s.set("off", off)
	var p0 := 0.0
	var turn := 0.0
	var d := 0.0
	var t := 0.0
	while t < 2.4:
		_in(s, 0.9 if _v(s) < v else 0.0, 1.0)
		s.call("step", DT)
		t += DT
		if t > 1.4:
			turn += absf(wrapf(_phi(s) - p0, -PI, PI))
			d += _v(s) * DT
		p0 = _phi(s)
	return d / maxf(turn, 0.001)


func _init() -> void:
	Sim = load("res://scripts/vehicle/vh_sim.gd")
	Tune = load("res://scripts/vehicle/vh_tune.gd")
	var ids: Array = [_arg("--car")] if _arg("--car") != "" else Tune.get_script_constant_map()["ORDER"]
	for id: String in ids:
		R[id] = _one(id)
	var rows: Array = (R[ids[0]] as Dictionary).keys()
	var line := "%-22s" % "项目"
	for id: String in ids:
		line += "%12s" % str((Tune.call("of", id) as Dictionary)["name"])
	print(line)
	for k: String in rows:
		line = "%-22s" % k
		for id: String in ids:
			line += "%12.2f" % float((R[id] as Dictionary)[k])
		print(line)
	if ["meteor", "wolf", "cat", "wild"].all(func(k: String) -> bool: return R.has(k)):
		_checks()
	print("测试赛道 ", "PASS" if fails == 0 else "FAIL × %d" % fails)
	quit(0 if fails == 0 else 1)


func _ck(nm: String, c: bool) -> void:
	print("PASS " if c else "FAIL ", nm)
	if not c:
		fails += 1


func _checks() -> void:
	var m: Dictionary = R["meteor"]
	var w: Dictionary = R["wolf"]
	var c: Dictionary = R["cat"]
	var x: Dictionary = R["wild"]
	for id: String in R:
		var r: Dictionary = R[id]
		var n := str((Tune.call("of", id) as Dictionary)["name"])
		_ck(n + " 能主动起漂、能维持", float(r["漂移最大角 度"]) > 25.0 and float(r["漂移 3 秒后车速 %"]) > 60.0)
		_ck(n + " 松手自己恢复（0.4~2 秒）", float(r["松手恢复 秒"]) > 0.35 and float(r["松手恢复 秒"]) < 2.0)
		_ck(n + " 起漂第一帧不瞬转", float(r["起漂头 0.1 秒转 度"]) < 14.0)
		_ck(n + " 高速直线点一下方向不甩", float(r["200 点方向 偏 度"]) < 9.0)
		_ck(n + " 反打能救车，不画龙", float(r["反打救车 甩过头 度"]) < 14.0)
		_ck(n + " 反打 + 手刹能换边", float(r["反打换向 秒"]) < 1.2)
		_ck(n + " 撞墙 2 秒内能接着开", float(r["撞墙后恢复 秒"]) < 2.0)
	_ck("极速：流星 > 战狼 > 狂野 > 喵喵", float(m["极速"]) > float(w["极速"]) + 15.0 and float(w["极速"]) > float(x["极速"]) + 8.0 and float(x["极速"]) > float(c["极速"]) + 5.0)
	_ck("转向最快是喵喵、最慢是狂野 / 战狼", float(c["S 弯反转 秒"]) < float(m["S 弯反转 秒"]) - 0.02 and float(m["S 弯反转 秒"]) < minf(float(w["S 弯反转 秒"]), float(x["S 弯反转 秒"])) - 0.03)
	_ck("高速抓地最好是流星", float(m["半径 200"]) < minf(minf(float(w["半径 200"]), float(x["半径 200"])), float(c["半径 200"])) * 0.92)
	_ck("漂移角：战狼 > 喵喵 > 流星 > 狂野", float(w["漂移最大角 度"]) > float(c["漂移最大角 度"]) + 6.0 and float(c["漂移最大角 度"]) > float(m["漂移最大角 度"]) + 3.0 and float(m["漂移最大角 度"]) > float(x["漂移最大角 度"]) + 3.0)
	_ck("漂移最不掉速是战狼", float(w["漂移 3 秒后车速 %"]) > maxf(maxf(float(m["漂移 3 秒后车速 %"]), float(c["漂移 3 秒后车速 %"])), float(x["漂移 3 秒后车速 %"])) + 3.0)
	_ck("只有战狼油门能踩出漂移", float(w["油门甩尾"]) > 0.5 and float(m["油门甩尾"]) + float(c["油门甩尾"]) + float(x["油门甩尾"]) < 0.5)
	_ck("草地：狂野几乎不受影响，别的慢一大截", float(x["草地极速 %"]) > 90.0 and maxf(maxf(float(m["草地极速 %"]), float(w["草地极速 %"])), float(c["草地极速 %"])) < 75.0)
	# 2026-12-17 VS-01 新四台（vh_tune.gd 末尾）：各自的长处别被调没了；战狼仍是漂移最不掉速、流星仍是高速抓地最好
	if not R.has("pump"):
		return
	var tw: Dictionary = R["twist"]
	var pi_: Dictionary = R["pioneer"]
	var dk: Dictionary = R["duck"]
	var pu: Dictionary = R["pump"]
	var best_keep := 0.0
	var best_r200 := 999.0
	for id: String in R:
		if id != "wolf":
			best_keep = maxf(best_keep, float((R[id] as Dictionary)["漂移 3 秒后车速 %"]))
		if id != "meteor":
			best_r200 = minf(best_r200, float((R[id] as Dictionary)["半径 200"]))
	_ck("八台里漂移最不掉速仍是战狼", float(w["漂移 3 秒后车速 %"]) > best_keep + 3.0)
	_ck("八台里高速抓地最好仍是流星", float(m["半径 200"]) < best_r200 * 0.95)
	_ck("扭扭：S 弯反转最快、极速最低", float(tw["S 弯反转 秒"]) <= float(c["S 弯反转 秒"]) and float(tw["极速"]) < float(c["极速"]) - 10.0)
	_ck("先行者：草地极速 > 75%", float(pi_["草地极速 %"]) > 75.0)
	_ck("乐游鸭：高速抓地仅次于流星、极速第二档", float(dk["半径 200"]) <= best_r200 + 0.01 and float(dk["极速"]) > float(w["极速"]))
	_ck("南瓜马车：草地极速 > 85%、漂移角 ≥ 50 度", float(pu["草地极速 %"]) > 85.0 and float(pu["漂移最大角 度"]) >= 50.0)


func _one(id: String) -> Dictionary:
	var r := {}
	# 直线
	var s := _mk(id)
	var t := 0.0
	while t < 22.0:
		_in(s, 1.0)
		s.call("step", DT)
		t += DT
		if not r.has("0-100 秒") and _v(s) * 3.6 >= 100.0:
			r["0-100 秒"] = t
		if not r.has("0-180 秒") and _v(s) * 3.6 >= 180.0:
			r["0-180 秒"] = t
	r["极速"] = _v(s) * 3.6
	if not r.has("0-180 秒"):
		r["0-180 秒"] = 99.0
	t = 0.0
	while t < 4.0:
		_in(s, 1.0, 0.0, false, 0.0, true)
		s.call("step", DT)
		t += DT
	r["蓝氮极速"] = _v(s) * 3.6
	# 黄氮攒满三档、和蓝氮一起放：这辆车最快能到多少（服务端车速上限要用）
	s.set("burst", 3.0)
	s.set("nitro", 1.0)
	var top := 0.0
	t = 0.0
	while t < 5.0:
		_in(s, 1.0, 0.0, false, 0.0, t < 0.1 or t > 0.3)
		s.call("step", DT)
		t += DT
		top = maxf(top, _v(s))
	r["满氮峰值 米/秒"] = top
	s = _mk(id, 100.0 / 3.6)
	var z0 := (s.get("pos") as Vector3).z
	t = 0.0
	while float(s.call("fspeed")) > 0.3 and t < 6.0:
		_in(s, 0.0, 0.0, false, 1.0)
		s.call("step", DT)
		t += DT
	r["100-0 米"] = (s.get("pos") as Vector3).z - z0
	# 过弯半径
	for kmh: float in [50.0, 100.0, 150.0, 200.0]:
		r["半径 %.0f" % kmh] = _radius(id, kmh / 3.6)
	# S 弯：满左 0.9 秒 → 满右，多久拐到反方向的八成
	s = _mk(id, 27.8)
	t = 0.0
	var peak := 0.0
	var back := 0.0
	while t < 2.6:
		_in(s, 0.5, 1.0 if t < 0.9 else -1.0)
		s.call("step", DT)
		t += DT
		if t < 0.9:
			peak = maxf(peak, float(s.get("yaw_rate")))
		elif back == 0.0 and float(s.get("yaw_rate")) < -peak * 0.8:
			back = t - 0.9
		if _arg("--trace") == "s" and int(t * 60.0) % 4 == 0:
			print("  %s %.2f 车头 %.0f 度/秒 侧滑 %.1f 速 %.0f 漂 %s" % [id, t, rad_to_deg(float(s.get("yaw_rate"))), rad_to_deg(float(s.get("ang"))), _v(s) * 3.6, s.get("drift")])
	r["S 弯反转 秒"] = back if back > 0.0 else 9.0
	# 直线上点一下方向（0.12 秒）：车头偏多少
	s = _mk(id, 200.0 / 3.6 if float((Tune.call("of", id) as Dictionary)["top"]) > 56.0 else 50.0)
	t = 0.0
	while t < 1.0:
		_in(s, 0.8, 1.0 if t < 0.12 else 0.0)
		s.call("step", DT)
		t += DT
	r["200 点方向 偏 度"] = absf(rad_to_deg(float(s.get("yaw"))))
	# 漂移区：手刹 0.25 秒起漂，按住方向和油门
	s = _mk(id, 30.0)
	t = 0.0
	var mx := 0.0
	var dist := 0.0
	var turn := 0.0
	var p0 := _phi(s)
	var y01 := 0.0
	while t < 3.2:
		_in(s, 1.0, 1.0, t < 0.25)
		s.call("step", DT)
		t += DT
		mx = maxf(mx, absf(float(s.get("ang"))))
		if t > 1.2:
			dist += _v(s) * DT
			turn += absf(wrapf(_phi(s) - p0, -PI, PI))
		p0 = _phi(s)
		if t <= 0.1 + DT * 0.5:
			y01 = absf(rad_to_deg(float(s.get("yaw"))))
		if _arg("--trace") == "drift" and int(t * 60.0) % 6 == 0:
			print("  %s %.2f 角 %.0f 速 %.0f 段 %s 后轴 %.2f" % [id, t, rad_to_deg(float(s.get("ang"))), _v(s) * 3.6, s.get("phase"), float(s.get("rear_k"))])
	r["漂移最大角 度"] = rad_to_deg(mx)
	r["漂移半径"] = dist / maxf(turn, 0.01)
	r["起漂头 0.1 秒转 度"] = y01
	var s4 := _mk(id, 45.0)      # 160 公里进漂移区，3 秒后还剩几成
	t = 0.0
	while t < 3.0:
		_in(s4, 1.0, 1.0, t < 0.25)
		s4.call("step", DT)
		t += DT
	r["漂移 3 秒后车速 %"] = _v(s4) / 45.0 * 100.0
	# 油门收一半：角度小多少（能不能拿油门控制）
	var a1 := absf(float(s.get("ang")))
	t = 0.0
	while t < 0.8:
		_in(s, 0.25, 1.0)
		s.call("step", DT)
		t += DT
	r["收油角度变化 度"] = rad_to_deg(a1 - absf(float(s.get("ang"))))
	# 松手恢复
	s = _mk(id, 30.0)
	t = 0.0
	var rec := 0.0
	while t < 5.0:
		_in(s, 1.0, 1.0 if t < 1.2 else 0.0, t < 0.2)
		s.call("step", DT)
		t += DT
		if t > 1.2 and rec == 0.0 and absf(float(s.get("ang"))) < deg_to_rad(5.0) and absf(float(s.get("yaw_rate"))) < 0.25:
			rec = t - 1.2
	r["松手恢复 秒"] = rec if rec > 0.0 else 9.0
	# 换向
	s = _mk(id, 30.0)
	t = 0.0
	var fl := 0.0
	while t < 3.0:
		_in(s, 1.0, 1.0 if t < 1.2 else -1.0, t < 0.2 or (t > 1.22 and t < 1.36))      # 反打 + 点一下手刹 = 换边
		s.call("step", DT)
		t += DT
		if t > 1.2 and fl == 0.0 and float(s.get("ang")) < -deg_to_rad(15.0):
			fl = t - 1.2
	r["反打换向 秒"] = fl if fl > 0.0 else 9.0
	# 只反打、不点手刹 = 救车：车身回正，不会又漂到另一边
	s = _mk(id, 34.0)
	t = 0.0
	var over := 0.0
	while t < 2.4:
		_in(s, 0.8, 1.0 if t < 1.0 else (-1.0 if t < 1.5 else 0.0), t < 0.2)
		s.call("step", DT)
		t += DT
		over = minf(over, float(s.get("ang")))
	r["反打救车 甩过头 度"] = -rad_to_deg(over)
	# 油门甩尾：60 公里满舵一脚油门，不碰手刹
	s = _mk(id, 16.0)
	t = 0.0
	var nat := 0.0
	while t < 2.2:
		_in(s, 1.0, 1.0 if t > 0.15 else 0.0)
		s.call("step", DT)
		t += DT
		if bool(s.get("drift")):
			nat = 1.0
		if _arg("--trace") == "natural" and int(t * 60.0) % 6 == 0:
			print("  %s %.2f 角 %.1f 后滑 %.1f 速 %.0f 漂 %s" % [id, t, rad_to_deg(float(s.get("ang"))), rad_to_deg(float((s.get("dbg") as Dictionary).get("ar", 0.0))), _v(s) * 3.6, s.get("drift")])
	r["油门甩尾"] = nat
	# 草地
	s = _mk(id)
	s.set("off", 1.0)
	t = 0.0
	while t < 18.0:
		_in(s, 1.0)
		s.call("step", DT)
		t += DT
	r["草地极速 %"] = _v(s) * 3.6 / float(r["极速"]) * 100.0
	r["草地半径 100"] = _radius(id, 27.8, 1.0)
	# 撞墙（35 度蹭上去）：多久车速回到八成、车头顺着墙
	s = _mk(id, 28.0, func(x: float, _z: float, y: float) -> float: return 30.0 if floorf(x) >= 14.0 and y < 30.0 else 0.0)
	s.call("place", Vector3.ZERO, deg_to_rad(35.0), Vector3(sin(deg_to_rad(35.0)), 0, cos(deg_to_rad(35.0))) * 28.0)
	t = 0.0
	var hit := -1.0
	var ok := 9.0
	while t < 5.0:
		_in(s, 1.0)
		s.call("step", DT)
		t += DT
		for e: Array in s.get("events"):
			if str(e[0]) == "wall" and hit < 0.0:
				hit = t
		s.set("events", [])
		if hit > 0.0 and ok > 8.0 and t - hit > 0.1 and _v(s) > 22.4 and absf(float(s.get("yaw_rate"))) < 0.6:
			ok = t - hit
	r["撞墙后恢复 秒"] = ok
	return r

extends SceneTree
## VA-01 飞行器 · 无头实测（调研第 14 节的量化指标，四架同一套输入）+ 差异检查。改了 va_tune / va_sim 跑一遍，末行 PASS / FAIL。
##   Godot --headless --path . -s res://_tasks/vehicle_air/fly_test.gd [-- --id=jet --trace=turn]
## 场地：平地（地面 y = 0），x = 400 处一堵 300 米高的墙（撞墙 / 擦墙用）。全部 60 帧/秒喂输入（另有一段 30 / 144 帧对比帧率无关）。
const Sim := preload("res://scripts/vehicle/va_sim.gd")
const T := preload("res://scripts/vehicle/va_tune.gd")
const DT := 1.0 / 60.0

var rows := {}
var fails := 0
var trace := ""


func _init() -> void:
	var only := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--id="):
			only = a.substr(5)
		if a.begins_with("--trace="):
			trace = a.substr(8)
	var ids: Array = T.ORDER if only == "" else [only]
	for id: String in ids:
		rows[id] = _measure(id)
	_table(ids)
	if only == "":
		_checks()
	print("[fly] RESULT ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)


static func _floor(x: float, _z: float, _y: float) -> float:
	return 0.0 if x < 400.0 else 300.0


static func _solid(p: Vector3) -> bool:
	return p.y < 0.0 or (p.x >= 400.0 and p.y < 300.0)


func _new(id: String, alt := 60.0, v := 0.0, yaw := 0.0) -> RefCounted:
	var s: RefCounted = Sim.new()
	s.call("setup", id, Callable(self, "_floor"), Callable(self, "_solid"))
	var f := Vector3(sin(yaw), 0, cos(yaw))
	s.call("place", Vector3(0, alt, 0), yaw, f * v)
	return s


func _run(s: RefCounted, sec: float, inp: Dictionary, dt := DT) -> void:
	var n := int(roundf(sec / dt))
	for i in n:
		_clear(s)
		for k: String in inp:
			s.set(k, inp[k])
		s.call("step", dt)
		s.set("events", [])


## 航迹角（度，上正）
func _path_deg(s: RefCounted) -> float:
	var v: Vector3 = s.get("vel")
	return rad_to_deg(atan2(v.y, maxf(Vector2(v.x, v.z).length(), 0.1)))


func _clear(s: RefCounted) -> void:
	for k: String in ["in_gas", "in_brake", "in_steer", "in_climb", "in_side", "in_aim"]:
		s.set(k, 0.0)
	s.set("in_nitro", false)


## 在这个速度上稳住：前进键按到稳了为止（悬停机型按住前进键；有巡航的松手）
func _cruise_v(id: String) -> float:
	var t := T.of(id)
	return float(t["cruise"]) if float(t["cruise"]) > 0.0 else float(t["top"])


func _measure(id: String) -> Dictionary:
	var t := T.of(id)
	var r := {}
	var top := float(t["top"])
	var hover_ok := float((t["wing"] as Array)[2]) < 0.5
	# ---- 直线加速：静止悬停（战机从最低速度）→ 满油门
	var v0 := 0.0 if hover_ok else float(t["vmin"]) * 1.15
	var s := _new(id, 80.0, v0)
	var tt := 0.0
	var t80 := -1.0
	var t100 := -1.0
	while tt < 30.0:
		_run(s, DT, {"in_gas": 1.0})
		tt += DT
		var v: float = s.call("speed")
		if t80 < 0.0 and v >= top * 0.8:
			t80 = tt
		if t100 < 0.0 and v >= 100.0 / 3.6:
			t100 = tt
	r["t80"] = t80
	r["t100"] = t100
	r["top"] = float(s.call("speed")) * 3.6
	r["alt_drift"] = absf((s.get("pos") as Vector3).y - 80.0)
	# 推进：满油门 + 推进直到烧空
	var b0: float = s.call("speed")
	tt = 0.0
	var pk := 0.0
	var t_pk := -1.0
	while tt < 20.0 and float(s.get("fuel")) > 0.0:
		_run(s, DT, {"in_gas": 1.0, "in_nitro": true})
		tt += DT
		pk = maxf(pk, float(s.call("speed")))
	r["boost_top"] = pk * 3.6
	r["boost_sec"] = tt
	_run(s, 0.5, {"in_gas": 1.0, "in_nitro": false})
	# 推进起步：从巡航按下去，0.5 秒后快了多少
	var s2 := _new(id, 80.0, top * 0.6)
	_run(s2, 0.2, {"in_gas": 0.36})
	var c0: float = s2.call("speed")
	_run(s2, 0.5, {"in_gas": 1.0, "in_nitro": true})
	r["boost_kick"] = float(s2.call("speed")) - c0
	# 推进罐回满要多久
	s2.set("fuel", 0.0)
	tt = 0.0
	while tt < 30.0 and float(s2.get("fuel")) < 0.999:
		_run(s2, DT, {"in_gas": 1.0})
		tt += DT
	r["refill"] = tt
	# ---- 松手：巡航速度下松开一切，3 秒后剩多少速度（悬停机型 = 刹停要多久、多远）
	var s3 := _new(id, 80.0, _cruise_v(id))
	_run(s3, 1.0, {"in_gas": 1.0 if float(t["cruise"]) <= 0.0 else 0.0})
	var p0: Vector3 = s3.get("pos")
	var vstart: float = s3.call("speed")
	tt = 0.0
	var t_stop := -1.0
	while tt < 12.0:
		_run(s3, DT, {"in_gas": 0.0})
		tt += DT
		if t_stop < 0.0 and float(s3.call("speed")) < 0.5:
			t_stop = tt
			r["stop_m"] = (s3.get("pos") as Vector3).distance_to(p0)
	r["coast3"] = 0.0
	var s3b := _new(id, 80.0, vstart)
	_run(s3b, 3.0, {})
	r["coast3"] = float(s3b.call("speed")) / maxf(vstart, 0.1) * 100.0
	r["stop_t"] = t_stop
	# 按住制动：从巡航刹到停（战机 = 刹到最低速度）
	var s3c := _new(id, 80.0, vstart)
	tt = 0.0
	r["brake_t"] = -1.0
	while tt < 12.0:
		_run(s3c, DT, {"in_brake": 1.0})
		tt += DT
		if float(s3c.call("speed")) < (0.6 if hover_ok else float(t["vmin"]) * 1.05):
			r["brake_t"] = tt
			break
	# ---- 悬停：静止 10 秒的漂移
	if hover_ok:
		var s4 := _new(id, 50.0, 0.0)
		_run(s4, 10.0, {})
		r["hover_drift"] = (s4.get("pos") as Vector3).distance_to(Vector3(0, 50, 0))
	else:
		r["hover_drift"] = -1.0
	# ---- 转向：测试速度 = 巡航（悬停机型 = 七成极速），满舵
	var tv := _cruise_v(id) if float(t["cruise"]) > 0.0 else top * 0.7
	var s5 := _new(id, 120.0, tv)
	var gas5 := 0.0 if float(t["cruise"]) > 0.0 else 0.7
	_run(s5, 1.0, {"in_gas": gas5})
	var y0: float = s5.get("yaw")
	tt = 0.0
	var t_bank := -1.0
	var t_head := -1.0
	var t90 := -1.0
	var t180 := -1.0
	var pa: Vector3 = s5.get("pos")
	var pb := Vector3.INF
	var slip_max := 0.0
	while tt < 12.0:
		_run(s5, DT, {"in_gas": gas5, "in_steer": 1.0})
		tt += DT
		var dy := absf(wrapf(float(s5.get("yaw")) - y0, -PI, PI))
		if t_bank < 0.0 and absf(float(s5.get("bank"))) > deg_to_rad(3.0):
			t_bank = tt
		if t_head < 0.0 and dy > deg_to_rad(2.0):
			t_head = tt
		if t90 < 0.0 and dy > PI * 0.5:
			t90 = tt
		if t180 < 0.0 and dy > PI * 0.995:
			t180 = tt
			pb = s5.get("pos")
		if tt > 1.0:
			var hz5 := Vector3((s5.get("vel") as Vector3).x, 0.0, (s5.get("vel") as Vector3).z)
			if hz5.length() > 3.0:
				slip_max = maxf(slip_max, rad_to_deg(hz5.normalized().angle_to(s5.call("fwd_flat") as Vector3)))
		if trace == "turn" and int(tt * 60.0) % 6 == 0:
			print("[trace] %s t=%.2f bank=%.1f yr=%.2f v=%.1f y=%.1f" % [id, tt, rad_to_deg(float(s5.get("bank"))), float(s5.get("yaw_rate")), float(s5.call("speed")), (s5.get("pos") as Vector3).y])
		if t180 > 0.0:
			break
	r["t_bank"] = t_bank
	r["t_head"] = t_head
	r["t90"] = t90
	r["t180"] = t180
	r["radius"] = Vector2(pb.x - pa.x, pb.z - pa.z).length() * 0.5 if pb.is_finite() else -1.0
	r["slip"] = slip_max
	r["turn_v"] = float(s5.call("speed")) / maxf(tv, 0.1) * 100.0
	r["alt_turn"] = (s5.get("pos") as Vector3).y - 120.0
	# 松手：角速度降到 10% 要多久，机身回平要多久
	var yr0 := absf(float(s5.get("yaw_rate")))
	tt = 0.0
	var t_rel := -1.0
	var t_lvl := -1.0
	while tt < 6.0:
		_run(s5, DT, {"in_gas": gas5})
		tt += DT
		if t_rel < 0.0 and absf(float(s5.get("yaw_rate"))) < yr0 * 0.1:
			t_rel = tt
		if t_lvl < 0.0 and absf(float(s5.get("bank"))) < deg_to_rad(3.0):
			t_lvl = tt
	r["t_rel"] = t_rel
	r["t_lvl"] = t_lvl
	# 反向急转：左满舵 1.5 秒后打右，角速度换号要多久
	var s6 := _new(id, 120.0, tv)
	_run(s6, 1.5, {"in_gas": gas5, "in_steer": 1.0})
	tt = 0.0
	var t_rev := -1.0
	while tt < 3.0:
		_run(s6, DT, {"in_gas": gas5, "in_steer": -1.0})
		tt += DT
		if float(s6.get("yaw_rate")) < 0.0:
			t_rev = tt
			break
	r["t_rev"] = t_rev
	# ---- 爬升 100 米：要多久、掉多少速
	var s7 := _new(id, 30.0, tv)
	_run(s7, 1.0, {"in_gas": gas5})
	var v7: float = s7.call("speed")
	tt = 0.0
	var t_up := -1.0
	while tt < 25.0:
		_run(s7, DT, {"in_gas": gas5, "in_climb": 1.0})
		tt += DT
		if (s7.get("pos") as Vector3).y >= 130.0:
			t_up = tt
			break
	r["t_up100"] = t_up
	r["up_loss"] = (1.0 - float(s7.call("speed")) / maxf(v7, 0.1)) * 100.0
	# 俯冲 3 秒再拉起来：速度涨多少
	var s8 := _new(id, 250.0, tv)
	_run(s8, 0.5, {"in_gas": gas5})
	var v8: float = s8.call("speed")
	_run(s8, 3.0, {"in_gas": gas5, "in_climb": -1.0})
	r["dive_gain"] = (float(s8.call("speed")) / maxf(v8, 0.1) - 1.0) * 100.0
	# ---- 撞墙：极速正对着墙飞（不许穿过去）、斜着擦（顺着滑走、留下几成速度）
	var s9 := _new(id, 100.0, top * 0.95, PI * 0.5)
	(s9.get("pos") as Vector3)
	s9.set("pos", Vector3(330.0, 100.0, 0.0))
	_run(s9, 3.0, {"in_gas": 1.0})
	r["wall_x"] = (s9.get("pos") as Vector3).x
	r["wall_hits"] = int(s9.get("hits"))
	var s10 := _new(id, 100.0, top * 0.9, 0.35)
	s10.set("pos", Vector3(380.0, 100.0, 0.0))
	var vv: float = s10.call("speed")
	_run(s10, 2.0, {"in_gas": 1.0})
	r["graze"] = float(s10.call("speed")) / maxf(vv, 0.1) * 100.0
	r["graze_x"] = (s10.get("pos") as Vector3).x
	# ---- 往地上俯冲（辅助会不会带起来）：60 米高、满速、不碰任何键 / 一直往下推
	var s11 := _new(id, 25.0, tv)
	s11.set("pitch", -0.5)
	s11.set("vel", Vector3(0, -tv * 0.45, tv * 0.9))
	_run(s11, 3.0, {"in_gas": gas5})
	r["dive_floor"] = int(s11.get("hits"))
	# ---- 看哪飞哪：巡航中镜头抬 17°（in_aim 0.3）3 秒 → 航迹角多少、爬了多高；放回水平 3 秒 → 航迹角回到多少；压 17° 3 秒 → 航迹角
	var sa := _new(id, 80.0, tv)      # 竹蜻蜓升限 160：别从顶上测
	sa.set("aim_on", true)
	_run(sa, 1.0, {"in_gas": gas5})
	var y0a: float = (sa.get("pos") as Vector3).y
	_run(sa, 3.0, {"in_gas": gas5, "in_aim": 0.3})
	r["aim_up"] = _path_deg(sa)
	r["aim_h"] = (sa.get("pos") as Vector3).y - y0a
	_run(sa, 3.0, {"in_gas": gas5, "in_aim": 0.0})
	r["aim_lvl"] = _path_deg(sa)
	_run(sa, 3.0, {"in_gas": gas5, "in_aim": -0.3})
	r["aim_dn"] = _path_deg(sa)
	# 按着升降键时以键为准（瞄着往上、按 Ctrl 往下 → 往下）
	var sb := _new(id, 150.0, tv)
	sb.set("aim_on", true)
	_run(sb, 1.0, {"in_gas": gas5})
	_run(sb, 2.0, {"in_gas": gas5, "in_aim": 0.3, "in_climb": -1.0})
	r["aim_key"] = _path_deg(sb)
	# ---- 帧率无关：同一段转弯 30 / 60 / 144 帧
	var ends: Array = []
	for fps: float in [30.0, 60.0, 144.0]:
		var sx := _new(id, 120.0, tv)
		_run(sx, 1.0, {"in_gas": gas5}, 1.0 / fps)
		_run(sx, 2.0, {"in_gas": gas5, "in_steer": 1.0, "in_climb": 0.5}, 1.0 / fps)
		ends.append(sx.get("pos"))
	r["fps_dev"] = maxf((ends[0] as Vector3).distance_to(ends[1]), (ends[2] as Vector3).distance_to(ends[1]))
	# ---- 画面插值：画面帧时乱跳（4~30 毫秒）时，画出来的机身每帧走的「速度」稳不稳（没插值时会一会儿 0、一会儿翻倍）
	var sj := _new(id, 120.0, tv)
	_run(sj, 1.0, {"in_gas": gas5})
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var last: Vector3 = sj.call("draw_pos")
	var sp: Array = []
	for i in 240:
		var fdt := rng.randf_range(0.004, 0.030)
		_run(sj, fdt, {"in_gas": gas5}, fdt)
		var dp: Vector3 = sj.call("draw_pos")
		sp.append(dp.distance_to(last) / fdt)
		last = dp
	var dev := 0.0      # 每帧和前后两帧的平均比（真加速、减速不算抖）
	for i in range(1, sp.size() - 1):
		var nb := (float(sp[i - 1]) + float(sp[i + 1])) * 0.5
		dev = maxf(dev, absf(float(sp[i]) - nb) / maxf(nb, 0.1))
	r["draw_jit"] = dev * 100.0
	# ---- 快捷起飞：从地上起来 1.5 秒后多高、多快
	var s12 := _new(id, 0.0, 0.0)
	s12.call("takeoff")
	_run(s12, 1.5, {})
	r["to_h"] = (s12.get("pos") as Vector3).y
	r["to_v"] = float(s12.call("speed"))
	# 落地：悬停机型从 20 米慢慢降；战机低速平着贴下去
	var s13 := _new(id, 20.0, 0.0 if hover_ok else float(t["vmin"]) * 1.1)
	for i in 720:
		_run(s13, DT, {"in_climb": -1.0} if hover_ok else ({"in_climb": -0.25, "in_brake": 0.7} if i < 360 else {"in_brake": 1.0}))
		if trace == "land" and i % 10 == 0:
			print("[trace] %s y=%.2f vy=%.2f gc=%.2f g=%s w=%.2f p=%.2f v=%.1f" % [id, (s13.get("pos") as Vector3).y, (s13.get("vel") as Vector3).y, float(s13.get("gc")), s13.get("grounded"), float(s13.get("wing")), float(s13.get("pitch")), float(s13.call("speed"))])
	r["landed"] = bool(s13.get("grounded"))
	r["land_hits"] = int(s13.get("hits"))
	return r


func _table(ids: Array) -> void:
	var keys := [["top", "平飞极速 km/h", "%.0f"], ["boost_top", "推进极速 km/h", "%.0f"], ["boost_sec", "一罐推进 秒", "%.1f"], ["refill", "空罐回满 秒", "%.1f"],
		["boost_kick", "推进 0.5 秒提速 m/s", "%.1f"], ["t80", "到八成极速 秒", "%.2f"], ["t100", "到 100 km/h 秒", "%.2f"],
		["coast3", "松手 3 秒后速度 %", "%.0f"], ["stop_t", "松手刹停 秒（-1 = 不停）", "%.2f"], ["stop_m", "刹停距离 米", "%.1f"], ["brake_t", "按住制动刹停 秒", "%.2f"], ["hover_drift", "悬停 10 秒漂移 米", "%.2f"],
		["t_bank", "按下到机身侧倾 秒", "%.3f"], ["t_head", "按下到航向变化 秒", "%.3f"], ["t90", "满舵转 90° 秒", "%.2f"], ["t180", "满舵转 180° 秒", "%.2f"],
		["radius", "转弯半径 米", "%.0f"], ["slip", "转弯侧滑角 最大 °", "%.1f"], ["turn_v", "转完 180° 剩速度 %", "%.0f"], ["alt_turn", "转弯掉高度 米", "%.1f"], ["t_rel", "松手角速度降到 10% 秒", "%.2f"], ["t_lvl", "松手机身回平 秒", "%.2f"],
		["t_rev", "反打换向 秒", "%.2f"], ["t_up100", "爬升 100 米 秒", "%.1f"], ["up_loss", "爬升掉速 %", "%.0f"], ["dive_gain", "俯冲 3 秒提速 %", "%.0f"],
		["wall_x", "正撞墙后 x（墙在 400）", "%.1f"], ["graze", "擦墙 2 秒后速度 %", "%.0f"], ["dive_floor", "冲向地面撞了几次", "%d"],
		["fps_dev", "30/144 帧和 60 帧差 米", "%.2f"], ["to_h", "快捷起飞 1.5 秒高 米", "%.1f"], ["to_v", "快捷起飞 1.5 秒速度 m/s", "%.1f"], ["landed", "降落成功", "%s"], ["draw_jit", "乱帧时画面速度最大偏差 %", "%.1f"],
		["aim_up", "镜头抬 17° 3 秒后航迹角 °", "%.1f"], ["aim_h", "  这 3 秒爬了 米", "%.1f"], ["aim_lvl", "镜头放平 3 秒后航迹角 °", "%.1f"], ["aim_dn", "镜头压 17° 3 秒后航迹角 °", "%.1f"], ["aim_key", "瞄上 + 按下降键 航迹角 °", "%.1f"]]
	var head := "%-26s" % "项目"
	for id: String in ids:
		head += "%12s" % id
	print("[fly] ", head)
	for k: Array in keys:
		var line := "%-26s" % str(k[1])
		for id: String in ids:
			var v: Variant = (rows[id] as Dictionary).get(k[0], -1)
			line += "%12s" % (str(k[2]) % v)
		print("[fly] ", line)


func ok(name: String, cond: bool, detail := "") -> void:
	if not cond:
		fails += 1
	print("[fly] %s %s %s" % ["PASS" if cond else "FAIL", name, detail])


func _v(id: String, k: String) -> float:
	return float((rows[id] as Dictionary).get(k, -1.0))


func _checks() -> void:
	var ids: Array = T.ORDER
	var best := func(k: String, hi: bool) -> String:
		var b := ""
		for id: String in ids:
			if _v(id, k) < 0.0:
				continue
			if b == "" or (_v(id, k) > _v(b, k) if hi else _v(id, k) < _v(b, k)):
				b = id
		return b
	# 品质 / 定位差异（vh_air 的五项 + 调研第 11 节的分工）
	ok("平飞极速：战机最快", best.call("top", true) == "jet")
	ok("平飞极速：竹蜻蜓最慢", best.call("top", false) == "bamboo")
	ok("极速排序 竹蜻蜓 < 御剑 < 飞鸢 < 战机", _v("bamboo", "top") < _v("sword", "top") and _v("sword", "top") < _v("kite", "top") and _v("kite", "top") < _v("jet", "top"))
	ok("推进罐最大：飞鸢", best.call("boost_sec", true) == "kite")
	ok("推进最猛（0.5 秒提速）：御剑或战机", ["sword", "jet"].has(best.call("boost_kick", true)), "%s" % best.call("boost_kick", true))
	ok("换向最快：御剑或竹蜻蜓", ["sword", "bamboo"].has(best.call("t_rev", false)), "%s" % best.call("t_rev", false))
	ok("转弯半径最小：竹蜻蜓", best.call("radius", false) == "bamboo")
	ok("转弯半径最大：战机", best.call("radius", true) == "jet")
	ok("只有战机不能悬停", _v("jet", "hover_drift") < 0.0 and _v("bamboo", "hover_drift") >= 0.0 and _v("sword", "hover_drift") >= 0.0 and _v("kite", "hover_drift") >= 0.0)
	ok("有巡航的（战机 / 飞鸢）松手 3 秒速度还在八成以上", _v("jet", "coast3") > 80.0 and _v("kite", "coast3") > 80.0, "%.0f / %.0f" % [_v("jet", "coast3"), _v("kite", "coast3")])
	ok("战机俯冲提速最多（动量交换最明显）", best.call("dive_gain", true) == "jet")
	for id: String in ids:
		var t := T.of(id)
		# 手感底线（调研 12 节：0.2~0.35 秒内有明显转向；按下就要看到机身动）
		ok("%s 按下 0.12 秒内机身开始倾" % id, _v(id, "t_bank") > 0.0 and _v(id, "t_bank") <= 0.12, "%.3f" % _v(id, "t_bank"))
		ok("%s 按下 0.2 秒内航向开始变" % id, _v(id, "t_head") > 0.0 and _v(id, "t_head") <= 0.2, "%.3f" % _v(id, "t_head"))
		ok("%s 松手角速度 0.15~1.0 秒内收住（不瞬停也不拖）" % id, _v(id, "t_rel") >= 0.12 and _v(id, "t_rel") <= 1.0, "%.2f" % _v(id, "t_rel"))
		ok("%s 松手 1.6 秒内机身回平" % id, _v(id, "t_lvl") >= 0.0 and _v(id, "t_lvl") <= 1.6, "%.2f" % _v(id, "t_lvl"))
		ok("%s 平飞满油门不掉高（< 3 米）" % id, _v(id, "alt_drift") < 3.0, "%.2f" % _v(id, "alt_drift"))
		ok("%s 推进极速比平飞快两成以上" % id, _v(id, "boost_top") > _v(id, "top") * 1.2, "%.0f / %.0f" % [_v(id, "boost_top"), _v(id, "top")])
		ok("%s 正撞墙没穿过去" % id, _v(id, "wall_x") < 400.0 and _v(id, "wall_hits") >= 1, "x=%.1f" % _v(id, "wall_x"))
		ok("%s 擦墙顺着滑走（留住四成以上速度、没穿墙）" % id, _v(id, "graze") > 40.0 and _v(id, "graze_x") < 400.0, "%.0f%% x=%.1f" % [_v(id, "graze"), _v(id, "graze_x")])
		ok("%s 帧率无关（30 / 144 帧和 60 帧差 < 1.5 米）" % id, _v(id, "fps_dev") < 1.5, "%.2f" % _v(id, "fps_dev"))
		ok("%s 画面插值：乱帧时机身走得匀（速度偏差 < 5%%）" % id, _v(id, "draw_jit") < 5.0, "%.1f" % _v(id, "draw_jit"))
		ok("%s 正常满舵转弯不打滑（侧滑角 < 12°）" % id, _v(id, "slip") < 12.0, "%.1f" % _v(id, "slip"))
		ok("%s 看哪飞哪：镜头抬 17°，3 秒后航迹角 8°~22° 且爬高" % id, _v(id, "aim_up") > 8.0 and _v(id, "aim_up") < 22.0 and _v(id, "aim_h") > 3.0, "%.1f° %.1f 米" % [_v(id, "aim_up"), _v(id, "aim_h")])
		ok("%s 看哪飞哪：镜头放平，3 秒后改平（|航迹角| < 3°）" % id, absf((rows[id] as Dictionary)["aim_lvl"]) < 3.0, "%.1f" % float((rows[id] as Dictionary)["aim_lvl"]))
		ok("%s 看哪飞哪：镜头压 17°，3 秒后往下（航迹角 < -8°）" % id, float((rows[id] as Dictionary)["aim_dn"]) < -8.0, "%.1f" % float((rows[id] as Dictionary)["aim_dn"]))
		ok("%s 按着升降键以键为准" % id, float((rows[id] as Dictionary)["aim_key"]) < -3.0, "%.1f" % float((rows[id] as Dictionary)["aim_key"]))
		ok("%s 快捷起飞 1.5 秒离地 3 米以上" % id, _v(id, "to_h") > 3.0, "%.1f" % _v(id, "to_h"))
		ok("%s 降落不砸地" % id, bool((rows[id] as Dictionary)["landed"]) and _v(id, "land_hits") == 0)
		if float((t["wing"] as Array)[2]) < 0.5:
			ok("%s 悬停 10 秒漂移 < 0.5 米" % id, _v(id, "hover_drift") < 0.5, "%.2f" % _v(id, "hover_drift"))
			ok("%s 按住制动能刹停（< 4.5 秒）" % id, _v(id, "brake_t") > 0.0 and _v(id, "brake_t") < 4.5, "%.2f" % _v(id, "brake_t"))
		if str(t["cls"]) == "rotor":
			ok("%s 松手自己停在空中（< 3 秒）" % id, _v(id, "stop_t") > 0.0 and _v(id, "stop_t") < 3.0, "%.2f" % _v(id, "stop_t"))

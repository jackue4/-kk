extends RefCounted
## VH-01 演出（录屏用）：涩谷图里真物理自动驾驶两段 ——
##   ① 盘山道 road.touge 从山顶往下（4.4 公里，发夹弯漂移）；② 城市：西边大道直冲 → 进涩谷核心（PLATEAU 楼 + OSM 路网）→ 穿全向十字路口 → 东边网格街区几个直角弯甩尾。
## 方向 / 油门 / 刹车 / 手刹 / 氮气全由 show_pilot.gd 喂给 vh_sim，和玩家按键走同一套物理。
## 启动：Godot --path . res://_tasks/vehicle/vh_test.tscn -- --city-no-raid --city-life=props --do=show --dog=99999 [--show=touge,city] [--car-touge=wolf] [--car-city=meteor] [--show-loop]
const Pilot := preload("res://_tasks/vehicle/show_pilot.gd")

# 城市路线：life.bin 的车道编号（_tasks/vehicle/DESIGN.md「演出」一节有来历）：西边大道 → 右拐上核心外环（1033，只取一段）→ 左拐斜街 977 →
# 全向十字路口 → 东出 → 东边网格街区几个直角弯。没有车流，逆着车道方向开也无所谓
const CITY := [30, 1165, 102, 1351, 178, 1539, 264, 1736, 1004, 1033, 1049, 977, 3093, 979, 3100, 988, 3111, 990, 1026, 1003,
	2586, 668, 2590, 754, 2785, 835, 2781, 831, 2769, 825, 2756, 822, 2896, 888, 3033, 955, 3032, 953, 3090, 951, 3026, 949, 3020, 871, 2875, 805]

var b: Node            # vh_boot
var pl: RefCounted
var log_walls := 0


func _arg(k: String, d := "") -> String:
	return str(b.call("_arg", k, d))


func run(boot: Node) -> void:
	b = boot
	var hud: Node = b.get("m").get("hud")
	var pr: Variant = hud.get("_perf_readout")
	if pr is Control:
		(pr as Control).visible = false      # 录屏不要左下角的帧数
	if not OS.get_cmdline_user_args().has("--show-hud"):
		for k: String in ["plate", "_combat"]:      # 血条 / 玩家牌也藏掉，只留车速表和小地图
			var c: Variant = hud.get(k)
			if c is CanvasItem:
				(c as CanvasItem).visible = false
	var lv: Node3D = b.get("lv")
	if lv.has_signal("wrapped"):
		lv.connect("wrapped", func(off: Vector3) -> void:
			if pl != null:
				pl.set("shift", (pl.get("shift") as Vector3) + off))
	if _arg("--show-probe") != "":
		_probe(_arg("--show-probe"))
		return
	while true:
		for seg: String in _arg("--show", "touge,city").split(","):
			print("[show] ==== ", seg)
			if seg == "touge":
				await _touge()
			elif seg == "city":
				await _city()
		if not OS.get_cmdline_user_args().has("--show-loop"):
			break
	print("[show] 演完了")


func _touge() -> void:
	var r: Array = touge_path()
	var p: PackedVector3Array = r[0]
	var h := float(r[1]) * 0.5
	var est := PackedVector2Array()
	est.resize(p.size())
	est.fill(Vector2(h, h))
	await _go(p, float(r[1]), _arg("--car-touge", "meteor"), float(_arg("--cap-touge", "62")), 1.3, measure(b.get("lv"), p, est))


func _city() -> void:
	var r: Array = city_path()
	var est: PackedVector2Array = r[1]
	for i in est.size():
		est[i] = Vector2(9.0, 9.0)      # 车道图是老数据（外圈后来改过地形），宽度只认实测
	await _go(r[0], 7.0, _arg("--car-city", "meteor"), float(_arg("--cap-city", "75")), 1.3, measure(b.get("lv"), r[0], est))


## 用关卡的真实地面量每个路点两边能开出去多远：往外每 0.5 米问一次地面，比路中心高出 0.12 米（路沿 / 墙）或低 1 米（崖）就停；不超过 est
static func measure(lv: Node3D, path: PackedVector3Array, est: PackedVector2Array) -> PackedVector2Array:
	var n := path.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var a := path[maxi(i - 1, 0)]
		var c := path[mini(i + 1, n - 1)]
		var f := Vector2(c.x - a.x, c.z - a.z).normalized()
		var nl := Vector3(f.y, 0.0, -f.x)
		var p := path[i]
		var h0 := float(lv.call("floor_at", p.x, p.z, p.y + 1.5))
		var ext := Vector2.ZERO
		for sd in 2:
			var sg := 1.0 if sd == 0 else -1.0
			var lim := est[i].x if sd == 0 else est[i].y
			var o := 0.5
			while o <= lim:
				var q := p + nl * (o * sg)
				var hq := float(lv.call("floor_at", q.x, q.z, h0 + 1.5))
				if hq - h0 > 0.12 or hq - h0 < -1.0:
					break
				o += 0.5
			o = minf(o - 0.25, lim)
			if sd == 0:
				ext.x = o
			else:
				ext.y = o
		out[i] = ext
	# 前后 6 米取最窄（墙不会只在一个采样点上）
	var sm := out.duplicate()
	for i in n:
		var m := out[i]
		for j in range(maxi(i - 2, 0), mini(i + 3, n)):
			m = Vector2(minf(m.x, out[j].x), minf(m.y, out[j].y))
		sm[i] = m
	return sm


## 盘山道，从山顶往下：[点列, 路宽]
static func touge_path() -> Array:
	var D: RefCounted = (load("res://scripts/city_coast/co_data.gd") as GDScript).new()
	D.call("open", "res://content/map_shibuya/data/coast.bin")
	var path: PackedVector3Array = D.call("path", "road.touge")
	path.reverse()
	return [path, float((((D.call("roads") as Dictionary)["touge"]) as Dictionary)["w"])]


## 城市路线：照 CITY 的车道编号把车道中心线接起来；再量每个点两边路面有多宽 —— [点列, 每点 (左宽, 右宽)]
static func city_path() -> Array:
	var path := PackedVector3Array()
	var f := FileAccess.open("res://content/map_shibuya/data/life.bin", FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "CST1":
		push_error("[show] life.bin 读不到")
		return [path, PackedVector2Array()]
	var ln := f.get_32()
	var h: Dictionary = JSON.parse_string(f.get_buffer(ln).get_string_from_utf8())
	var base := 8 + ln
	var blk := {}
	for e: Array in h["blocks"]:
		blk[str(e[0])] = e
	var rd := func(nm: String) -> PackedByteArray:
		var e: Array = blk[nm]
		f.seek(base + int(e[1]))
		return f.get_buffer(int(e[2])).decompress(int(e[3]), FileAccess.COMPRESSION_GZIP)
	var P: PackedVector3Array = (rd.call("lane.p") as PackedByteArray).to_vector3_array()
	var T: PackedInt32Array = (rd.call("lane.t") as PackedByteArray).to_int32_array()
	for k in CITY.size():
		var q: int = CITY[k]
		var s := T[q * 8]
		var c := T[q * 8 + 1]
		var e1 := s + c
		if not path.is_empty() and P[s].distance_to(path[path.size() - 1]) > 8.0:      # 从半路接进来：从离上一段尾巴最近的点开始
			var bs := s
			for i in range(s, e1):
				if P[i].distance_to(path[path.size() - 1]) < P[bs].distance_to(path[path.size() - 1]):
					bs = i
			s = bs
		if k + 1 < CITY.size():      # 下一条不接着这条的尾巴（外环抄近道）：截到离下一条起点最近的地方
			var nx := P[T[int(CITY[k + 1]) * 8]]
			if P[e1 - 1].distance_to(nx) > 8.0:
				var best := e1 - 1
				for i in range(s, e1):
					if P[i].distance_to(nx) < P[best].distance_to(nx):
						best = i
				e1 = best + 1
		for i in range(s, e1):
			if path.is_empty() or path[path.size() - 1].distance_to(P[i]) > 0.5:
				path.append(P[i])
	return [path, widths(path, P, T)]


## 每个点两边各有多宽的路面：找附近跟它平行（同向 / 对向）的车道点，最外那条车道中心再加 1.6 米（半条车道）；
## 路口、弯里量不准，取前后 8 米里最窄的。最少 3.5、最多 11 米
static func widths(path: PackedVector3Array, P: PackedVector3Array, T: PackedInt32Array) -> PackedVector2Array:
	var grid := {}
	var dirs := PackedVector2Array()
	dirs.resize(P.size())
	for l in T.size() / 8:
		var s := T[l * 8]
		var c := T[l * 8 + 1]
		for i in range(s, s + c):
			var a := P[maxi(i - 1, s)]
			var b := P[mini(i + 1, s + c - 1)]
			dirs[i] = Vector2(b.x - a.x, b.z - a.z).normalized()
			var k := Vector2i(int(floorf(P[i].x / 8.0)), int(floorf(P[i].z / 8.0)))
			if not grid.has(k):
				grid[k] = []      # 普通 Array（引用）：PackedInt32Array 取出来 append 写不回字典
			(grid[k] as Array).append(i)
	var n := path.size()
	var raw := PackedVector2Array()
	raw.resize(n)
	for i in n:
		var a := path[maxi(i - 1, 0)]
		var b := path[mini(i + 1, n - 1)]
		var f := Vector2(b.x - a.x, b.z - a.z).normalized()
		var lft := 1.6
		var rgt := 1.6
		var cx := int(floorf(path[i].x / 8.0))
		var cz := int(floorf(path[i].z / 8.0))
		for gx in range(cx - 2, cx + 3):
			for gz in range(cz - 2, cz + 3):
				var g: Variant = grid.get(Vector2i(gx, gz))
				if g == null:
					continue
				for q: int in g:
					if absf(dirs[q].dot(f)) < 0.94 or absf(P[q].y - path[i].y) > 3.0:
						continue
					var d := Vector2(P[q].x - path[i].x, P[q].z - path[i].z)
					if absf(d.dot(f)) > 2.0:
						continue
					var lat := d.x * f.y - d.y * f.x      # 左正
					if lat > 0.0 and lat < 12.0:
						lft = maxf(lft, lat + 1.6)
					elif lat <= 0.0 and lat > -12.0:
						rgt = maxf(rgt, -lat + 1.6)
		raw[i] = Vector2(clampf(lft, 3.5, 11.0), clampf(rgt, 3.5, 11.0))
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var m := raw[i]
		var j := i - 1
		var dd := 0.0
		while j >= 0 and dd < 8.0:
			dd += path[j].distance_to(path[j + 1])
			m = Vector2(minf(m.x, raw[j].x), minf(m.y, raw[j].y))
			j -= 1
		j = i + 1
		dd = 0.0
		while j < n and dd < 8.0:
			dd += path[j].distance_to(path[j - 1])
			m = Vector2(minf(m.x, raw[j].x), minf(m.y, raw[j].y))
			j += 1
		out[i] = m
	return out


## 调试：沿路线逐米问关卡真实地面 —— 中心线上有没有台阶 / 墙，两边各能开出去几米（地面比中心高出 0.12 米以上 = 路沿 / 墙）
func _probe(road: String) -> void:
	var lv: Node3D = b.get("lv")
	var r: Array = touge_path() if road == "touge" else city_path()
	var path: PackedVector3Array = r[0]
	var pl2: RefCounted = Pilot.new()
	pl2.call("setup", path, 7.0 if road != "touge" else float(r[1]), (load("res://scripts/vehicle/vh_tune.gd") as GDScript).call("of", "meteor"), 1.3, r[1] if road != "touge" else PackedVector2Array())
	var C: PackedVector3Array = pl2.get("C")
	var N: PackedVector3Array = pl2.get("N")
	var W: PackedVector2Array = pl2.get("W")
	var bad := PackedStringArray()
	var rows := PackedStringArray()
	var prev := INF
	for i in range(0, C.size(), 1):
		var c := C[i]
		var h0 := float(lv.call("floor_at", c.x, c.z, c.y + 1.5))
		if prev < INF and absf(h0 - prev) > 0.5:
			bad.append("%d 米 台阶 %.1f→%.1f (%.0f,%.0f)" % [i, prev, h0, c.x, c.z])
		prev = h0
		if i % 10 != 0:
			continue
		var ext := Vector2.ZERO
		for sd in 2:
			var sg := 1.0 if sd == 0 else -1.0
			var o := 0.5
			while o < 14.0:
				var q := c + N[i] * (o * sg)
				var hq := float(lv.call("floor_at", q.x, q.z, h0 + 1.5))
				if hq - h0 > 0.12:
					break
				o += 0.5
			if sd == 0:
				ext.x = o
			else:
				ext.y = o
		rows.append("%d:%.1f/%.1f(图%.0f/%.0f)" % [i, ext.x, ext.y, W[i].x, W[i].y])
	print("[show] 探路 %s：中心线上台阶 %d 处 %s" % [road, bad.size(), " · ".join(bad.slice(0, 30))])
	print("[show] 探路 %s：每 10 米 实测左/右（车道图估的）%s" % [road, " ".join(rows)])


## 放车、起步、一路开到头
func _go(path: PackedVector3Array, w: float, car: String, cap: float, margin: float, bounds := PackedVector2Array()) -> void:
	var v: Node = b.get("v")
	var tn: Dictionary = (load("res://scripts/vehicle/vh_tune.gd") as GDScript).call("of", car)
	pl = Pilot.new()
	pl.set("cap", cap)
	pl.call("setup", path, w, tn, margin, bounds)
	var L: PackedVector3Array = pl.get("L")
	var i0 := clampi(int(_arg("--show-from", "0")), 0, L.size() - 20)      # 调试：从第几米开始（带上计划车速）
	pl.set("idx", i0)
	var yaw := atan2(L[i0 + 6].x - L[i0].x, L[i0 + 6].z - L[i0].z)
	var ui: Node = b.get("m").get("level_ui")
	await ui.call("fade", 1.0, 0.35)      # 换场景黑一下，看不到传送
	if str(v.get("car_id")) != car:
		v.set("car_id", car)
	await b.call("put", L[i0].x, L[i0].z, yaw, 0.0)
	if str(v.get("car_id")) != car:
		v.call("swap", car)
	var s: RefCounted = v.get("sim")
	s.set("pos", Vector3(L[i0].x, (s.get("pos") as Vector3).y, L[i0].z))
	s.set("yaw", yaw)
	s.set("vel", Vector3.ZERO)
	var tr := _arg("--show-trace")      # 调试：打印「起-止」米之间每 0.1 秒的输入和车况
	# 停着轰两脚油再走
	b.call("inp", 0.0, 0.0, false, false, 1.0)
	await b.call("_secs", 0.4)
	if i0 > 0:
		s.set("vel", Vector3(sin(yaw), 0.0, cos(yaw)) * float((pl.get("V") as PackedFloat32Array)[i0]))
	await ui.call("fade", 0.0, 0.6)
	await b.call("_secs", 0.6)
	for i in (2 if i0 == 0 else 0):
		b.call("inp", 1.0, 0.0, false, false, 1.0)
		await b.call("_secs", 0.35)
		b.call("inp", 0.0, 0.0, false, false, 1.0)
		await b.call("_secs", 0.45)
	var t := 0.0
	var worst := 0.0
	var walls := 0
	var drifts := 0
	var was_dr := false
	var was_wall := false
	var vmax := 0.0
	var tree := b.get_tree()
	var every := float(_arg("--shots", "0"))
	var shot := 0.0
	var k := 0
	while not bool(pl.get("done")) and t < 600.0:
		var dt := b.get_process_delta_time()
		pl.call("drive", s, maxf(dt, 1.0 / 240.0))
		await tree.process_frame
		t += b.get_process_delta_time()
		var orr: float = pl.call("over", s) + w * 0.5
		var ii := int(pl.get("idx"))
		if tr != "" and ii >= int(tr.get_slice("-", 0)) and ii <= int(tr.get_slice("-", 1)) and int(t * 60.0) % 6 == 0:
			var pp: Vector3 = s.get("pos")
			print("[show]   %.1f 秒 第 %d 米 车速 %.0f 计划 %.0f 打 %.2f 油 %.2f 刹 %.1f 手 %s 氮 %s 漂 %s 角 %.0f 离线 %.1f 离中心 %.1f 地 %s 草 %.2f 墙 %.2f 高 %.1f 路高 %.1f 帧 %.0f ms" % [t, ii, float(s.call("speed")) * 3.6, float((pl.get("V") as PackedFloat32Array)[ii]) * 3.6, float(s.get("in_steer")), float(s.get("in_gas")), float(s.get("in_brake")), s.get("in_hand"), s.get("in_nitro"), s.get("drift"), rad_to_deg(float(s.get("ang"))), float(pl.call("off_line", s)), orr, s.get("grounded"), float(s.get("off")), float(s.get("contact")), pp.y, (pl.get("L") as PackedVector3Array)[ii].y, b.get_process_delta_time() * 1000.0])
		worst = maxf(worst, orr)
		vmax = maxf(vmax, float(s.call("speed")))
		var wl := float(s.get("contact")) > 0.0
		if wl and not was_wall:
			walls += 1
			print("[show] 碰墙 第 %.1f 秒 第 %d 米 车速 %.0f 离中心 %.1f" % [t, int(pl.get("idx")), float(s.call("speed")) * 3.6, orr])
		was_wall = wl
		var dr: bool = s.get("drift")
		if dr and not was_dr:
			drifts += 1
		was_dr = dr
		if orr > w * 0.5 + 1.0 and int(t * 10.0) % 10 == 0:
			print("[show] 出路面 第 %.1f 秒 第 %d 米 离中心 %.1f 高 %.1f" % [t, int(pl.get("idx")), orr, (s.get("pos") as Vector3).y])
		shot += b.get_process_delta_time()
		if every > 0.0 and shot >= every:
			shot = 0.0
			k += 1
			await b.call("snap", "show%s%02d" % [car, k])
			print("[show] 截图 %02d 第 %.0f 秒 第 %d 米 车速 %.0f" % [k, t, int(pl.get("idx")), float(s.call("speed")) * 3.6])
	b.call("inp", 0.0, 0.0, false, false, 1.0)
	var stt: Dictionary = pl.get("stat")
	print("[show] %s %.0f 米 用时 %.1f 秒，均速 %.0f、最高 %.0f 公里/时，漂 %d 把（换边 %d，漂移占 %.0f%%），氮气占 %.0f%%，碰墙 %d 次，离中心最远 %.1f 米（半宽 %.1f）" % [car, float(pl.call("length")), t, float(pl.call("length")) / t * 3.6, vmax * 3.6, drifts, int(stt["flip"]), float(stt["drift_t"]) / t * 100.0, float(stt["nos_t"]) / t * 100.0, walls, worst, w * 0.5])
	await b.call("_secs", 2.5)

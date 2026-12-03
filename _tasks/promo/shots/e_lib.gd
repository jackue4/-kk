extends "res://_tasks/promo/promo_base.gd"
## 英雄线（e_）公共部分：摆对手、摆位、出招、等判定、双人机位。各 e_*.gd 镜头脚本 extends 这个文件。

var P                       # player，不标类型（要访问 air / kit / cam 等成员）
var foes: Array = []        # 摆出来的空战对手（AirFoe）
var hide_tags := true
var keep_hp := true
var _cam_st := {}


func _process(delta: float) -> bool:
	var r := super._process(delta)
	if P != null and is_instance_valid(P):
		if keep_hp and P.melee != null and not P.dead:
			P.melee.hp = maxf(P.melee.hp, 60.0)
		if P.fajue != null and is_instance_valid(P.fajue):
			var wh = P.fajue.get("wheel")
			if wh != null and is_instance_valid(wh):
				wh.visible = false          # 法诀的肩侧诀盘：英雄线的镜头里收起来，轮廓干净
	if hide_tags:
		for f in foes:
			if is_instance_valid(f):
				for k: String in ["_tag", "_bar", "_gbar"]:
					var n = f.get(k)
					if n != null and is_instance_valid(n):
						n.visible = false
	return r


## 开机后的公共准备：境界、英雄、关掉擂台匹配
func prep(hero_id: String, realm := 4) -> void:
	P = player
	set_realm(realm)
	set_hero(hero_id)
	var hub = m.get("hub")
	if hub != null and hub.get("duel") != null:
		(hub.get("duel") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	await frames(4)


func ground_y(x: float, z: float) -> float:
	var fn: Callable = P.cam.floor_fn
	if fn.is_valid():
		return float(fn.call(x, z))
	var hub = m.get("hub")
	if hub != null:
		return float(hub.call("ground", x, z))
	return 0.0


func on_ground(p: Vector3, up := 0.0) -> Vector3:
	return Vector3(p.x, ground_y(p.x, p.z) + up, p.z)


## 摆一个空战对手。ai = false 只挨打；true = 真人式打法会还手
func spawn_foe(pos: Vector3, nm := "魔修", ai := false, hp := 1.0e6, style := 0, qi := Color(0.95, 0.22, 0.32), parent: Node = null) -> Node3D:
	var S: GDScript = load("res://scripts/air_foe.gd")
	var e: Node3D = S.new()
	e.set("player", P)
	e.set("display_name", nm)
	e.set("ai_enabled", ai)
	e.set("style", style)
	e.set("qi", qi)
	e.set("hp_max", hp)
	e.set("raid", true)
	if ai:
		e.set("pro", true)
		e.set("hostile", true)
	var fn: Callable = P.cam.floor_fn
	if not fn.is_valid() and m.get("hub") != null:
		fn = Callable(m.get("hub"), "ground")
	e.set("floor_fn", fn)
	e.position = pos
	var host: Node = parent
	if host == null:
		host = m.get("level") if m.get("level") != null else m.get("hub")
	if host == null:
		host = m
	host.add_child(e)
	e.set("home", pos)
	e.set("hp", hp)
	foes.append(e)
	return e


func clear_foes() -> void:
	for f in foes:
		if is_instance_valid(f):
			f.queue_free()
	foes.clear()


## 对手回到站位、满血
func reset_foes() -> void:
	for f in foes:
		if not is_instance_valid(f):
			continue
		f.set("hp", f.get("hp_max"))
		f.global_position = f.get("home")
		f.set("_vel", Vector3.ZERO)


func reset_cds() -> void:
	if P.kit != null:
		for i in 4:
			(P.kit.get("cds") as Array)[i] = 0.0
			(P.kit.get("cds_aw") as Array)[i] = 0.0
	P.mp = P.mp_max()


## 把主角摆到 target 前 dist 米、朝它，进空战并锁定它。from = 从哪个方向接近（单位向量，主角站在 target − from × dist）
func park(target: Node3D, dist: float, from := Vector3(0, 0, -1), up := 0.6) -> void:
	if P.st != P.St.AIR:
		P.enter_air_combat()
	var to: Vector3 = target.global_position
	var pos := to - from.normalized() * dist
	pos.y = ground_y(pos.x, pos.z) + up
	P.global_position = pos
	P.velocity = Vector3.ZERO
	var d := to - pos
	var yaw := atan2(-d.x, -d.z)
	P.face_now(yaw)
	P.air.target = target
	P.cam.snap(yaw, P.cam.PITCH_DEFAULT, P.cam.zoom)


func attack() -> void:
	if P.st != P.St.AIR:
		P.enter_air_combat()
	P.air.press_attack()


## 平砍连段：按招式表的节奏点 n 下（缺省整套）
func m1(n := -1) -> void:
	var chain: Array = P.air.ATK
	var cnt := chain.size() if n < 0 else mini(n, chain.size())
	for k in cnt:
		attack()
		var mv: Dictionary = P.air._mv(str(chain[k]))
		var ch := float(mv["chain"])
		await wait(maxf(ch if ch < 5.0 else float(mv["end"]) * 0.6, 0.14) + 0.02)


func skill(i: int) -> void:
	P.kit.call("press", i)


## 等这一招的判定那一帧（最多 timeout 秒）
func wait_hit(timeout := 3.0) -> void:
	await wait_until(func() -> bool: return bool(P.air.get("_hit_done")) or P.air.state != P.air.A.ATTACK, timeout)


## 等这一招放完
func wait_done(timeout := 5.0) -> void:
	await wait_until(func() -> bool: return P.air.state != P.air.A.ATTACK, timeout)


## 觉醒（游戏自己的漫画帧过场，镜头交还给它）；返回成没成
func awaken() -> bool:
	cam_off()
	P.air.awaken = 100.0
	return bool(P.air.press_awaken())


func keep_awake(sec := 10.0) -> void:
	if P.air.awake_t <= 0.0:
		P.air.awaken = 100.0
		P.air.press_awaken()
	P.air.awake_t = maxf(P.air.awake_t, sec)


## 双人机位：机位在两人连线的一侧（side = ±1），距离 = base + sep × grow，高度 h，看两人的加权中点（bias 0 = 看主角，1 = 看对手）。
## lag = 平滑时间常数。yaw_off = 绕中点再转多少弧度（0 = 正侧面，正值往主角身后转）
func cam_duo(b: Node3D, base := 7.0, grow := 0.55, h := 1.6, fov := 50.0, side := 1.0, bias := 0.5, lag := 0.3, yaw_off := 0.0, look_up := 1.0, drift := 0.0, sep_cap := 7.0) -> void:
	var st := {"p": Vector3.INF, "l": Vector3.INF, "axis": Vector3.INF}
	cam_fn(func(t: float) -> Dictionary:
		if not is_instance_valid(b):
			return {}
		var pa: Vector3 = P.global_position
		var pb: Vector3 = b.global_position
		var ax := pb - pa
		ax.y = 0.0
		var sep := ax.length()
		if sep > 0.5:
			ax = ax / sep
			# 轴向也平滑：两人换位时机位不甩
			if (st["axis"] as Vector3) == Vector3.INF:
				st["axis"] = ax
			else:
				st["axis"] = ((st["axis"] as Vector3).lerp(ax, 0.04)).normalized()
		var a: Vector3 = st["axis"] if (st["axis"] as Vector3) != Vector3.INF else Vector3(0, 0, -1)
		# 对手被打飞远了：机位留在主角这边（sep 封顶），只往那边偏一点
		var mid := pa.lerp(pb, bias)
		if sep > sep_cap:
			mid = pa + (pb - pa) * (sep_cap / sep) * bias
			sep = sep_cap
		var perp := a.cross(Vector3.UP).normalized() * side
		var ang := yaw_off + drift * t
		var dir := (perp * cos(ang) - a * sin(ang)).normalized()
		var want_p := mid + dir * (base + sep * grow) + Vector3(0, h, 0)
		var gy := ground_y(want_p.x, want_p.z) + 0.35
		want_p.y = maxf(want_p.y, gy)
		var want_l := mid + Vector3(0, look_up, 0)
		if (st["p"] as Vector3) == Vector3.INF or lag <= 0.0:
			st["p"] = want_p
			st["l"] = want_l
		else:
			var k := 1.0 - exp(-(1.0 / FPS) / lag)
			st["p"] = (st["p"] as Vector3).lerp(want_p, k)
			st["l"] = (st["l"] as Vector3).lerp(want_l, minf(k * 1.8, 1.0))
		return {"pos": st["p"], "look": st["l"], "fov": fov})


## 低机位仰拍主角：机位在主角前方偏侧 off（按主角朝向转），看胸口
func cam_hero(off := Vector3(1.6, -0.2, -3.2), look_up := 1.1, fov := 42.0, lag := 0.15) -> void:
	var st := {"p": Vector3.INF}
	cam_fn(func(_t: float) -> Dictionary:
		var want: Vector3 = P.global_position + (P.facing_basis() as Basis) * off
		want.y = maxf(want.y, ground_y(want.x, want.z) + 0.3)
		if (st["p"] as Vector3) == Vector3.INF or lag <= 0.0:
			st["p"] = want
		else:
			st["p"] = (st["p"] as Vector3).lerp(want, 1.0 - exp(-(1.0 / FPS) / lag))
		return {"pos": st["p"], "look": P.global_position + Vector3(0, look_up, 0), "fov": fov})


## 过肩机位：锚在主角身上——机位在主角身后 back 米、侧移 side_m 米、高 h，看主角前方 lead 米处（朝对手的方向）。
## 对手被轰飞是往画面深处飞，一直在画里。b = 用来定方向的对手（没有就用主角朝向）
func cam_back(b: Node3D, back := 3.2, side_m := 1.3, h := 1.0, lead := 6.0, fov := 50.0, lag := 0.2, look_up := 0.9) -> void:
	var st := {"p": Vector3.INF, "l": Vector3.INF, "axis": Vector3.INF}
	cam_fn(func(_t: float) -> Dictionary:
		var pa: Vector3 = P.global_position
		var ax: Vector3 = -(P.facing_basis() as Basis).z
		if b != null and is_instance_valid(b):
			var d: Vector3 = b.global_position - pa
			d.y = 0.0
			if d.length() > 0.5:
				ax = d.normalized()
		if (st["axis"] as Vector3) == Vector3.INF:
			st["axis"] = ax
		else:
			st["axis"] = ((st["axis"] as Vector3).lerp(ax, 0.05)).normalized()
		var a: Vector3 = st["axis"]
		var perp := a.cross(Vector3.UP).normalized()
		var want_p := pa - a * back + perp * side_m + Vector3(0, h, 0)
		want_p.y = maxf(want_p.y, ground_y(want_p.x, want_p.z) + 0.3)
		var want_l := pa + a * lead + Vector3(0, look_up, 0)
		if (st["p"] as Vector3) == Vector3.INF or lag <= 0.0:
			st["p"] = want_p
			st["l"] = want_l
		else:
			var k := 1.0 - exp(-(1.0 / FPS) / lag)
			st["p"] = (st["p"] as Vector3).lerp(want_p, k)
			st["l"] = (st["l"] as Vector3).lerp(want_l, minf(k * 1.8, 1.0))
		return {"pos": st["p"], "look": st["l"], "fov": fov})


## 把不参与这一条的对手挪到远处（别入画）
func stash(list: Array) -> void:
	for f in list:
		if is_instance_valid(f):
			f.global_position = Vector3(f.global_position.x, -200.0, f.global_position.z)
			f.set("home", f.global_position)


func set_home(f: Node3D, pos: Vector3) -> void:
	f.global_position = pos
	f.set("home", pos)
	f.set("_vel", Vector3.ZERO)
	f.set("hp", f.get("hp_max"))


## 舞台机位：按「主角站位 a → 目标站位 b」这条轴摆一个基本不动的机位（三脚架），只做缓推 / 缓弧 / 轻跟。
## along：沿轴的位置（0 = a，1 = b，可小于 0 或大于 1）；side：侧向多少米（正 = 轴的右手边）；h：机位离地高度；
## look_along / look_h：看轴上的哪一点、多高；push：dur 秒里往看点推近多少米；arc：dur 秒里绕看点转多少弧度；
## track / track_k：看点往这个节点身上偏多少（0 不跟，1 全跟），带平滑
func cam_stage(a: Vector3, b: Vector3, along: float, side: float, h: float, look_along := 0.5, look_h := 1.0, fov := 46.0,
		dur := 4.0, push := 0.0, arc := 0.0, track: Node3D = null, track_k := 0.0, track_lag := 0.25) -> void:
	var ax := b - a
	ax.y = 0.0
	var ln := maxf(ax.length(), 0.01)
	var dir := ax / ln
	var perp := dir.cross(Vector3.UP).normalized()
	# 两头的地面可能差一两米（台地）：机位高度按沿轴位置在两头的地面之间插值，看点高度按两人的身体中心插值
	var ga := a.y - 0.6            # 主角那头的地面（主角悬在地面上 0.6）
	var gb := b.y - 1.3            # 目标那头的地面（对手悬在地面上 1.3）
	var p0 := a + dir * (along * ln) + perp * side
	p0.y = maxf(lerpf(ga, gb, clampf(along, 0.0, 1.0)) + h, ground_y(p0.x, p0.z) + 0.3)
	var l0 := a + dir * (look_along * ln)
	l0.y = lerpf(a.y + 0.8, b.y + 0.8, clampf(look_along, 0.0, 1.0)) + (look_h - 1.0)
	var st := {"l": Vector3.INF, "dy": 0.0}
	var y0 := a.y
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / maxf(dur, 0.01))
		# 主角出手时会升到对手的高度（空战）：机位和看点跟着主角的高度变化一起抬 / 落（平滑），不然人会顶到画面上沿
		st["dy"] = lerpf(float(st["dy"]), float(P.global_position.y) - y0, 1.0 - exp(-(1.0 / FPS) / 0.18))
		var lift := Vector3(0, float(st["dy"]), 0)
		var look := l0 + lift
		if track != null and is_instance_valid(track) and track_k > 0.0:
			var tp: Vector3 = track.global_position + Vector3(0, look_h - 0.6, 0)
			look = (l0 + lift).lerp(tp, track_k)
		if (st["l"] as Vector3) == Vector3.INF:
			st["l"] = look
		else:
			st["l"] = (st["l"] as Vector3).lerp(look, 1.0 - exp(-(1.0 / FPS) / maxf(track_lag, 0.01)))
		var off := p0 - l0
		if arc != 0.0:
			off = off.rotated(Vector3.UP, arc * u)
		var d := off.length()
		off = off.normalized() * maxf(d - push * u, 0.8)
		var pos := l0 + lift + off
		pos.y = maxf(pos.y, ground_y(pos.x, pos.z) + 0.3)
		return {"pos": pos, "look": st["l"], "fov": fov})


## 找平地：在 around 周围（r0~r1 米）挑 n 块互相隔开 gap 米以上、起伏最小的场地中心（地面点）。half = 场地半边长
func find_sites(around: Vector3, n := 4, r0 := 20.0, r1 := 80.0, half := 14.0, gap := 30.0) -> Array:
	var cands: Array = []
	var r := r0
	while r <= r1:
		for k in 16:
			var ang := TAU * float(k) / 16.0
			var c := around + Vector3(sin(ang) * r, 0.0, cos(ang) * r)
			if site_blocked(c, half + 5.0):
				continue
			var lo := 1.0e9
			var hi := -1.0e9
			var x := -half
			while x <= half:
				var z := -half
				while z <= half:
					var gy := ground_y(c.x + x, c.z + z)
					lo = minf(lo, gy)
					hi = maxf(hi, gy)
					z += 2.0
				x += 2.0
			cands.append([hi - lo, Vector3(c.x, ground_y(c.x, c.z), c.z)])
		r += 10.0
	cands.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var out: Array = []
	for cd: Array in cands:
		var ok := true
		for o: Vector3 in out:
			if o.distance_to(cd[1]) < gap:
				ok = false
				break
		if ok:
			out.append(cd[1])
			say("site %d %s 起伏 %.1f" % [out.size(), str(cd[1]), float(cd[0])])
			if out.size() >= n:
				break
	return out


## 这块地附近有没有实心的东西（墙、牌坊、树、灯柱……地面高度表里没有它们，会挡镜头）
func site_blocked(c: Vector3, r: float) -> bool:
	var lv = m.get("level")
	if lv == null:
		return false
	var w = lv.get("world")
	if w != null and w.has_method("solid_any"):
		return bool(w.call("solid_any", c.x, c.z, r))
	if lv.has_method("solid_at"):
		var gy := ground_y(c.x, c.z)
		for hh: float in [1.2, 3.0]:
			for k in 8:
				var ang := TAU * float(k) / 8.0
				var d := Vector3(sin(ang), 0.0, cos(ang))
				var s := 2.0
				while s <= r:
					if bool(lv.call("solid_at", Vector3(c.x, gy + hh, c.z) + d * s)):
						return true
					s += 1.0
	return false

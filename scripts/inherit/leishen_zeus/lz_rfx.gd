extends RefCounted
## 雷神宙斯 · 全远程重构的画面（2026-12-14 v3；2026-12-15 按「没有气派的感觉、按一下就没有了」整套重画，DESIGN_v3_ranged.md 第九节）：
## 雷矢 / 炸膛 / 命中 / 落点爆 / 雷遁那一圈 / 雷门 / 雷圈 / 天雷 / 矛翼 / 巨矛 / 神罚炮 / 矛林。
## 零件在 lz_grand（雷矛本体 · 大雷印 · 粗雷柱 · 分叉细电 · 羽状雷爆），配色同蓄力飞矛（NovaComic 的 PAL_BOLT，觉醒 PAL_GOLD）；
## 爆散用羽状光丝，不用锯齿爆花（负责人 2026-12-15：「三角形像刺一样的爆炸太丑，周围爆开的特效要细腻」）。
## 全是 static：本机（lz_m1r / lz_skr / lz_shots）和远端（各模块的 remote_fx → draw）画同一份。只画，不碰判定。
## 画面根还没有（或 `-- --lz-real`）时退回 lz_vfx 的一个小光斑，不报错。时间一律走战斗时钟（Nvc.run）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Nvc := preload("res://scripts/nova_fx/nvc.gd")
const G := preload("res://scripts/inherit/leishen_zeus/lz_grand.gd")
const Host := preload("res://scripts/inherit/leishen_zeus/lz_host.gd")
const Sfx := preload("res://scripts/sfx.gd")

const WING_META := "lz48_wing"       # 矛翼的总节点打这个记号（远端收「取消」时按它找）
const DART_LEN := 2.7                # 一支雷矢的矛身多长（size = 1；米）
const DART_TAIL := 9.0               # 尾流多长
const DART_WID := 0.17
const WING_LEN := 3.0                # 矛翼上每一支多长
const STONES := [Color(0.2, 0.22, 0.6), Color(0.12, 0.1, 0.34), Color(0.44, 0.43, 0.5), Color(0.95, 0.95, 1.0)]


static func ready() -> bool:
	return G.ready()


static func pal(aw: bool) -> Dictionary:
	return G.pal(aw)


## sec 秒后（战斗时钟）调 fn。fn 里别攥会被释放的东西
static func later(sec: float, fn: Callable) -> void:
	if sec <= 0.0:
		fn.call()
		return
	if not ready():
		return
	var st := {"done": false}
	Nvc.run(sec + 0.05, func(_n: Node3D, t: float, _dt: float) -> void:
		if t >= sec and not bool(st["done"]):
			st["done"] = true
			fn.call())


static func _fallback(pos: Vector3, size: float, aw: bool) -> void:
	IDS.soft("vfx", "flare", [pos, size, aw, 0.1])


static func _flat(v: Vector3, fb: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 0.0001 else fb


static func _col(aw: bool) -> Color:
	return Color(1.0, 0.86, 0.55) if aw else Color(0.72, 0.84, 1.0)


# ================================================================ 雷矢

## 一支雷矢：真的是一杆雷矛（三叉刃 + 杆，绕着轴自转）拖着一条带电螺旋的尾流。
## 调用方每帧 dart_at(n, 矛尖, 飞行方向)，结束 dart_end(n)（尾流收成一线后自己删）。opts：len（矛身米数）· trail（false = 没有尾流）
static func dart(size: float, aw: bool, opts := {}) -> Variant:
	if not ready():
		return null
	var ln := float(opts.get("len", DART_LEN * lerpf(1.0, size, 0.75)))
	var trail := bool(opts.get("trail", true))
	var wid := DART_WID * size
	var tl := DART_TAIL * lerpf(1.0, size, 0.6)
	var h := G.sp_new()
	var tm: ShaderMaterial = null
	var st := {"end": -1.0, "last": Vector3.INF, "acc": 0.0, "run": 0.0}
	var tail_n: Node3D = null
	if trail:
		var tp := G.tail(tl, wid, aw)
		tail_n = tp[0]
		tm = tp[1]
	var n: Node3D = Nvc.run(-1.0, func(nd: Node3D, t: float, dt: float) -> void:
		if nd.has_meta("end") and float(st["end"]) < 0.0:
			st["end"] = t
			G.sp_free(h)
		var ek := clampf((t - float(st["end"])) / 0.2, 0.0, 1.0) if float(st["end"]) >= 0.0 else 0.0
		if ek >= 1.0:
			nd.queue_free()
			return
		var p := nd.global_position
		var d := -nd.global_basis.z.normalized()
		if float(st["end"]) < 0.0:
			G.sp_put(h, p, d, ln, clampf(t / 0.05, 0.2, 1.0), 1.15, aw, 1.25 if size < 1.5 else 1.5, t * 16.0)
		if tm != null:
			tm.set_shader_parameter("t", t)
			if float(st["end"]) >= 0.0:
				tm.set_shader_parameter("hold", 0.0)
				tm.set_shader_parameter("k", 0.5 + 0.5 * ek)
		var last: Vector3 = st["last"]
		st["last"] = p
		if last != Vector3.INF:
			st["run"] = float(st["run"]) + p.distance_to(last)
		if is_instance_valid(tail_n):
			tail_n.scale.z = clampf(float(st["run"]) / tl, 0.08, 1.0)      # 尾流不许伸到出手点后面去（会糊住镜头）
		if not trail or last == Vector3.INF or dt <= 0.0 or float(st["end"]) >= 0.0:
			return
		st["acc"] = float(st["acc"]) + p.distance_to(last)
		var step := 3.6 if Nvc.lite else 1.8
		while float(st["acc"]) >= step:
			st["acc"] = float(st["acc"]) - step
			var back := p - d * randf_range(0.5, tl * 0.7)
			Nvc.emit(Nvc.DASH, back + Nvc.rand_dir() * wid * 2.0, -d * randf_range(4.0, 14.0) + Nvc.rand_dir() * 2.0, randf_range(0.16, 0.32), 0.07 * size, 0.03, 2.0, 0.0, 0.0)
			if randf() < 0.35:
				Nvc.emit(Nvc.STAR, back + Nvc.rand_dir() * wid * 2.5, Vector3.ZERO, randf_range(0.2, 0.45), 0.2 * size, 0.14, 0.0, 0.0, 0.0))
	if tail_n != null:
		n.add_child(tail_n)
		tail_n.rotation.y = PI
		tail_n.position.z = ln * 0.2
	n.tree_exiting.connect(func() -> void: G.sp_free(h) if float(st["end"]) < 0.0 else null)
	return n


static func dart_at(n: Variant, tip: Vector3, dir: Vector3) -> void:
	if is_instance_valid(n) and (n as Node).is_inside_tree():
		Nvc.aim(n as Node3D, tip, dir)


static func dart_end(n: Variant) -> void:
	if is_instance_valid(n):
		(n as Node).set_meta("end", true)


## 出手那一下从出手点到目标的一道细电（一闪就没：看得出打向谁）
static func tracer(a: Vector3, b: Vector3, size: float, aw: bool) -> void:
	if ready():
		G.arc(a, b, 0.16, aw, {"lw": 0.03 * size, "wid": 0.5})


## 不逐帧管的那种（远端）：自己从 a 直飞到 b，到了就散
static func dart_fly(a: Vector3, b: Vector3, speed: float, size: float, aw: bool) -> void:
	var dn: Variant = dart(size, aw)
	if dn == null:
		_fallback(a, 0.4 * size, aw)
		return
	var d := b - a
	var dist := d.length()
	if dist < 0.5:
		dart_end(dn)
		return
	d /= dist
	dart_at(dn, a, d)
	tracer(a, b, size, aw)
	var mover: Node3D = Nvc.run(dist / maxf(speed, 1.0), func(_n: Node3D, t: float, _dt: float) -> void:
		dart_at(dn, a + d * minf(t * speed, dist), d))
	mover.tree_exiting.connect(func() -> void: dart_end(dn))


## 弧线的控制点（矛翼齐射 / 远端同一条弧）
static func arc_ctrl(p0: Vector3, p1: Vector3) -> Vector3:
	var dist := p0.distance_to(p1)
	return p0.lerp(p1, 0.3) + Vector3.UP * (2.2 + 0.2 * dist)


static func arc_pos(p0: Vector3, c: Vector3, p1: Vector3, k: float) -> Vector3:
	var u := 1.0 - k
	return p0 * (u * u) + c * (2.0 * u * k) + p1 * (k * k)


## 不逐帧管的弧线矢（远端）：sec 秒沿弧线从 a 飞到 b
static func arc_fly(a: Vector3, b: Vector3, sec: float, size: float, aw: bool) -> void:
	var dn: Variant = dart(size, aw)
	if dn == null:
		return
	var c := arc_ctrl(a, b)
	var dur := maxf(sec, 0.05)
	dart_at(dn, a, c - a)
	var mover: Node3D = Nvc.run(dur, func(_n: Node3D, t: float, _dt: float) -> void:
		var k := clampf(t / dur, 0.0, 1.0)
		var p := arc_pos(a, c, b, k)
		var q := arc_pos(a, c, b, minf(k + 0.03, 1.0))
		dart_at(dn, p, q - p if k < 0.97 else b - c))
	mover.tree_exiting.connect(func() -> void: dart_end(dn))


# ================================================================ 炸膛 / 命中 / 落点

## 出手点的「炸膛」：矛是从一枚小雷印里穿出去的。tier 0 一支 · 1 一把 / 朝天的那一掷 · 2 大雷枪（三枚雷印叠着、脚下一圈震波）
static func muzzle(pos: Vector3, dir: Vector3, tier: int, aw: bool, ground_y := NAN) -> void:
	if not ready():
		_fallback(pos, 0.5 + 0.3 * float(tier), aw)
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var s: float = [1.5, 2.3, 3.0][clampi(tier, 0, 2)]
	pos += d * 0.45
	G.sigil(pos + d * 0.25, d, s, 0.42 + 0.14 * float(tier), aw, {"open": 0.07, "thin": 1.7, "spin": 5.0, "veil": 0.12, "fade": 0.24})
	G.bloom(pos + d * 0.3, s * (0.5 if d.y > 0.7 else 0.95), 0.24, aw, false, {"fan": d * 0.9, "core": 0.4})
	G.sparks(pos, 7 + 5 * tier, 36.0, d, 0.4, 0.08)
	for i in Nvc.cnt(1 + tier):
		G.arc(pos, pos + (Nvc.rand_dir() - d * 0.3).normalized() * randf_range(0.8, 1.5) * (1.0 + 0.4 * float(tier)), 0.15, aw, {"lw": 0.022, "pin": 0.0})
	if tier < 2:
		return
	G.sigil(pos + d * 1.5, d, s * 1.35, 0.6, aw, {"open": 0.1, "thin": 1.4, "spin": -4.0, "veil": 0.08, "fade": 0.28})
	G.sigil(pos + d * 2.9, d, s * 0.8, 0.5, aw, {"open": 0.12, "thin": 1.7, "spin": 6.0, "veil": 0.08, "fade": 0.28})
	if not is_nan(ground_y) and pos.y - ground_y < 2.4:
		var gp := Vector3(pos.x, ground_y, pos.z) - d * 0.5
		G.bloom(gp, 6.5, 0.5, aw, true, {"fan": -d * 0.5, "hole": 0.08})
		G.ground_arcs(gp, 2.6, 5, 0.3, aw, 0.03)


## 雷矢打在人身上。tier 0 普通 · 1 重的
static func hit(pos: Vector3, dir: Vector3, tier: int, aw: bool) -> void:
	if not ready():
		IDS.soft("vfx", "impact", [Vfx.root, pos, -dir, 0.5 + 0.4 * float(tier), aw])
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var s := 3.0 if tier < 1 else 5.2
	G.bloom(pos, s, 0.36 + 0.1 * float(tier), aw, false, {"fan": d * 0.45})
	G.sparks(pos, 7 + 9 * tier, 24.0, d, 1.3, 0.085)
	for i in Nvc.cnt(2 + 3 * tier):
		G.arc(pos, pos + (Nvc.rand_dir() + d * 0.5).normalized() * s * randf_range(0.35, 0.65), 0.2, aw, {"lw": 0.028, "pin": 0.0})
	if tier >= 1:
		G.sigil(pos, d, s * 0.8, 0.5, aw, {"open": 0.08, "thin": 1.4, "spin": 6.0, "veil": 0.0})


## 飞到头没打中：矛尖散成几粒星火
static func fizzle(pos: Vector3, aw: bool) -> void:
	if not ready():
		return
	G.bloom(pos, 1.3, 0.26, aw, false, {"core": 0.4})


## 小范围的落点爆。size ≈ 判定直径（米）；sky ≠ 0 = 从 pos + sky 劈下来一道粗雷柱；ground = pos 是不是贴着地
static func strike(pos: Vector3, size: float, aw: bool, sky := Vector3.ZERO, ground := true) -> void:
	if not ready():
		_fallback(pos + Vector3.UP * 0.5, size * 0.3, aw)
		return
	var s := size
	var up := pos + Vector3.UP * s * (0.2 if ground else 0.0)
	if sky.length_squared() > 1.0:
		G.beam(pos + sky, pos, 0.17 * s, 0.42, aw, 0.035)
		G.arc(pos + sky, pos, 0.3, aw, {"lw": 0.06, "wid": 1.4})
	G.bloom(up, s * 1.45, 0.42, aw, false, {"fan": Vector3.UP * (0.6 if ground else 0.0)})
	G.sparks(up, 8, 22.0, Vector3.UP, 1.4, 0.08)
	if not ground:
		return
	G.bloom(pos, s * 1.75, 0.5, aw, true, {"lobes": 8.0})
	G.ground_arcs(pos, s * 0.7, 3, 0.24, aw, 0.028)
	if sky.length_squared() > 1.0:
		G.sigil(pos + Vector3.UP * 0.12, Vector3.UP, s * 1.15, 0.7, aw, {"open": 0.08, "thin": 1.6, "veil": 0.15, "spin": 3.0})


## 大的落点爆（大雷枪第一个命中点 / 雷门的重矢 / 蓄满的雷）。rad = 判定半径
static func land(pos: Vector3, dir: Vector3, rad: float, aw: bool, tier := 1) -> void:
	if not ready():
		_fallback(pos + Vector3.UP * 0.8, rad * 0.4, aw)
		return
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.DOWN
	var t := float(clampi(tier, 1, 3))
	var up := pos + Vector3.UP * rad * 0.28
	G.beam(pos + Vector3(randf_range(-1.5, 1.5), 26.0, randf_range(-1.5, 1.5)), pos, rad * 0.16 * (1.0 + 0.25 * t), 0.5, aw, 0.04)
	G.sigil(pos + Vector3.UP * 0.14, Vector3.UP, rad * 2.3, 1.3 + 0.2 * t, aw, {"open": 0.14, "veil": 0.3, "spin": 2.5})
	G.bloom(up, rad * 2.5, 0.55, aw, false, {"lobes": 12.0, "fan": Vector3.UP * 0.35 - _flat(d, Vector3.ZERO) * 0.1})
	G.bloom(up, rad * 1.6, 0.36, aw, false, {"pal": Nvc.PAL_WIND, "core": 0.0, "fan": Vector3.UP * 0.5})
	G.bloom(pos, rad * 3.1, 0.62, aw, true, {"lobes": 13.0, "hole": 0.05})
	G.ground_arcs(pos, rad * 1.25, 6, 0.36, aw, 0.042)
	G.sparks(up, 18, 32.0, Vector3.UP, 1.6, 0.1)
	G.linger(pos, rad * 1.1, 1.3, aw)
	Vfx.flash_light(up, _col(aw), 5.0, rad * 3.0, 0.25)
	Vfx.debris(pos + Vector3.UP * 0.3, Vector3.UP, STONES, Nvc.cnt(8), 10.0, 0.9)


## 雷遁脚下那一圈：c = 身体中心，feet = 脚下的地面（不在地上传 Vector3.INF），r = 判定半径
static func nova(c: Vector3, feet: Vector3, r: float, aw: bool) -> void:
	if not ready():
		_fallback(c, r * 0.4, aw)
		return
	G.bloom(c, r * 2.1, 0.46, aw, false, {"lobes": 14.0, "core": 0.5})
	G.sparks(c, 18, 34.0)
	var on_ground := feet.is_finite()
	var base := feet if on_ground else c
	G.sigil(base + Vector3.UP * 0.14, Vector3.UP, r * 2.15, 0.95, aw, {"open": 0.12, "spin": 5.0, "veil": 0.3})
	G.ground_arcs(base, r * 1.1, 10, 0.34, aw, 0.045)
	if on_ground:
		G.bloom(feet, r * 2.9, 0.55, aw, true, {"lobes": 15.0, "hole": 0.1})
		# 一圈细雷柱跟着往外冒
		for i in Nvc.cnt(8):
			var ang := TAU * float(i) / float(Nvc.cnt(8)) + 0.3
			var p := feet + Vector3(cos(ang), 0.0, sin(ang)) * r * 0.8
			later(0.05 + 0.012 * float(i), func() -> void: G.beam(p, p + Vector3.UP * randf_range(4.0, 7.0), 0.2, 0.3, aw, 0.05))
	Vfx.space_ring(c, r * 1.5, _col(aw), 0.4, 0.05)


# ================================================================ 雷门 / 雷圈 / 天雷

## 雷门：立在 pos、正对 dir 的一枚大雷印，后面还套着一枚小的反着转。hold 秒后散。返回节点（sigil_at 能挪）
static func gate(pos: Vector3, dir: Vector3, size: float, hold: float, aw: bool) -> Variant:
	if not ready():
		_fallback(pos, size * 0.3, aw)
		return null
	var g: Variant = G.sigil(pos, dir, size, hold + 0.45, aw, {"open": 0.22, "veil": 0.22, "thin": 1.25, "spin": 2.5})
	G.bloom(pos, size * 1.1, 0.3, aw, false, {"core": 0.0, "lobes": 11.0, "hole": 0.35})
	G.sparks(pos, 10, 18.0, dir, 1.4, 0.08)
	return g


## 雷门上的一点：u −1~1 = 沿横向，k 0~1 = 离中心多远。雷矢从这里射出去
static func gate_point(pos: Vector3, dir: Vector3, size: float, u: float, k: float) -> Vector3:
	var f := _flat(dir, Vector3.FORWARD)
	var right := f.cross(Vector3.UP).normalized()
	var sgn := 1.0 if randf() < 0.5 else -1.0
	return pos + (right * u * 0.92 + Vector3.UP * (1.0 - absf(u)) * sgn) * size * 0.45 * k


## 天雷阵：地上一整幅雷阵 + 天上三重雷穹（大中小叠着、正反着转）+ 圈边一圈细雷柱连着天地。返回天上那三枚（打雷时顶亮）
static func ring(c: Vector3, r: float, life: float, aw: bool, _toward := Vector3.FORWARD) -> Array:
	if not ready():
		_fallback(c + Vector3.UP, r * 0.3, aw)
		return []
	var sky := c + Vector3.UP * IDS.RQ_SEAL_UP
	G.sigil(c + Vector3.UP * 0.15, Vector3.UP, r * 2.14, life + 0.5, aw, {"open": 0.4, "veil": 0.34, "spin": 1.6, "thin": 0.9})
	G.bloom(c, r * 2.6, 0.7, aw, true, {"lobes": 15.0, "hole": 0.2})
	var out: Array = []
	for i in 3:
		var k: float = [1.0, 0.68, 0.42][i]
		later(0.07 * float(i), func() -> void:
			var s: Variant = G.sigil(sky + Vector3.UP * 2.6 * float(i), Vector3.DOWN, r * 3.0 * k, life + 0.5, aw, {"open": 0.35, "veil": 0.4, "spin": (1.4 + 0.7 * float(i)) * (1.0 if i % 2 == 0 else -1.0), "thin": 0.85 + 0.25 * float(i)})
			if s != null:
				out.append(weakref(s)))
	G.bloom(sky, r * 2.6, 0.55, aw, true, {"lobes": 13.0})
	var np := Nvc.cnt(8)
	var a0 := randf() * TAU
	for i in np:
		var ang := a0 + TAU * float(i) / float(np)
		var p := c + Vector3(cos(ang), 0.0, sin(ang)) * r
		later(0.1 + 0.02 * float(i), func() -> void: G.beam(p + Vector3.UP * IDS.RQ_SEAL_UP, p, 0.13, 0.7, aw, 0.12))
	# 罩在里面的余电：一直到收尾都在窜
	var st := {"next": 0.15}
	var slow := 2.0 if Nvc.lite else 1.0
	Nvc.run(life, func(_n: Node3D, t: float, _dt: float) -> void:
		if t < float(st["next"]):
			return
		st["next"] = t + randf_range(0.06, 0.13) * slow
		var a1 := randf() * TAU
		var a2 := a1 + randf_range(0.5, 1.2)
		var q1 := c + Vector3(cos(a1), 0.0, sin(a1)) * r + Vector3.UP * 0.3
		var q2 := c + Vector3(cos(a2), 0.0, sin(a2)) * r * randf_range(0.5, 1.0) + Vector3.UP * randf_range(0.2, 2.6)
		G.arc(q1, q2, 0.22, aw, {"lw": 0.032})
		if randf() < 0.4:
			G.arc(sky + Vector3(cos(a2), 0.0, sin(a2)) * r * 1.2, sky + Vector3(cos(a1), 0.0, sin(a1)) * r * 0.4, 0.24, aw, {"lw": 0.05})
		Nvc.motes(c + Vector3(cos(a2), 0.0, sin(a2)) * r * randf(), 0.6, 1, 0.1, 4.0))
	return out


static func ring_flash(seals: Array, power := 2.4) -> void:
	for w: Variant in seals:
		if w is WeakRef:
			G.sigil_flash((w as WeakRef).get_ref(), power)


## 落点预告圈（巨矛）：一枚雷阵沿着圈写满 = 要砸了
static func ring_line(c: Vector3, r: float, life: float, aw: bool) -> void:
	if not ready():
		return
	G.sigil(c + Vector3.UP * 0.15, Vector3.UP, r * 2.12, life + 0.3, aw, {"open": minf(life * 0.7, 0.8), "veil": 0.36, "spin": 3.0, "fade": 0.3})


## 落雷前地上先亮的小雷印（预告）
static func mark(pos: Vector3, size: float, life: float, aw: bool) -> void:
	if not ready():
		return
	G.sigil(pos + Vector3.UP * 0.13, Vector3.UP, size * 3.0, life + 0.2, aw, {"open": maxf(life * 0.7, 0.1), "thin": 1.9, "veil": 0.25, "spin": 6.0, "fade": 0.2})
	G.arc(pos + Vector3.UP * 5.0, pos, life, aw, {"lw": 0.018, "wid": 0.3})


## 一道天雷：从 from（天上的雷印）劈到 pos。final = 收尾的大雷柱（撑住大半秒）
static func thunder(pos: Vector3, from: Vector3, rad: float, aw: bool, final := false) -> void:
	if not final:
		strike(pos, rad * 1.9, aw, from - pos, true)
		return
	if not ready():
		_fallback(pos + Vector3.UP, rad * 0.5, aw)
		return
	G.beam(from + Vector3.UP * 8.0, pos, rad * 0.62, 1.0, aw, 0.05, 1.2)
	G.beam(from + Vector3.UP * 8.0, pos, rad * 1.1, 0.42, aw, 0.05, 0.0)
	for i in Nvc.cnt(5):
		var off := Nvc.rand_dir() * rad
		later(0.06 * float(i), func() -> void: G.arc(from + off, pos + Vector3(off.x, 0.0, off.z) * 1.4, 0.3, aw, {"lw": 0.07, "wid": 1.8}))
	land(pos, Vector3.DOWN, rad, aw, 2)
	G.linger(pos, rad * 1.4, 1.8, aw)
	Vfx.space_ring(pos + Vector3.UP * 0.6, rad * 2.8, _col(aw), 0.55, 0.07)


# ================================================================ 矛翼 / 巨矛

## 矛翼第 i 支（共 n 支）悬在哪：返回 [矛尖位置, 矛尖朝向]。c = 身体中心，fwd = 朝向。扇面在身后、从一侧铺到另一侧（孔雀尾）
static func wing_slot(c: Vector3, fwd: Vector3, i: int, n: int, r: float) -> Array:
	var f := _flat(fwd, Vector3.FORWARD)
	var right := f.cross(Vector3.UP).normalized()
	var k := (float(i) / float(maxi(n - 1, 1))) * 2.0 - 1.0      # −1 ~ 1
	var ang := deg_to_rad(88.0) * k
	var radial := (right * sin(ang) + Vector3.UP * cos(ang)).normalized()
	var out := (radial + f * 0.12).normalized()
	var hub := c - f * 0.9 + Vector3.UP * 1.9
	return [hub + radial * (r + WING_LEN * 0.8), out]


## 矛翼：n 支雷矛在身后成扇凝出来，后面再衬一层更大的（只画，最后化光冲天去凝巨矛），背后一枚大雷印。撑到 hold 秒，之后每隔 gap 秒放掉一支。
## 返回总节点：本机拿它 wing_fire(节点, i) 一支支放、wing_end(节点) 全收（被打断）；远端什么都不用管。
static func wing(c: Vector3, fwd: Vector3, n: int, r: float, form: float, hold: float, gap: float, aw: bool) -> Variant:
	if not ready():
		_fallback(c + Vector3.UP * 1.5, 1.0, aw)
		return null
	var f := _flat(fwd, Vector3.FORWARD)
	var hs: Array = []
	for i in n:
		hs.append(G.sp_new())
	var n2 := 0 if Nvc.lite else n + 3
	var hs2: Array = []
	for i in n2:
		hs2.append(G.sp_new())
	var st := {"fired": 0, "seal": null}
	var rise_at := hold + gap * float(n) * 0.5
	var total := hold + gap * float(n) + 0.55
	var root: Node3D = Nvc.run(total, func(nd: Node3D, t: float, _dt: float) -> void:
		if nd.has_meta("end"):
			for i in n:
				if int(hs[i]) >= 0:
					G.bloom(wing_slot(c, fwd, i, n, r)[0], 1.3, 0.25, aw, false, {"core": 0.3})
			G.sigil_end(st["seal"])
			nd.queue_free()
			return
		for k in n:
			var i := wing_order(k, n)
			if int(hs[i]) < 0:
				continue
			var t0 := form * float(k) / float(n)
			var a := clampf((t - t0) / 0.12, 0.0, 1.0)
			var sl := wing_slot(c, fwd, i, n, r)
			var d: Vector3 = sl[1]
			var ov := 1.0 - pow(1.0 - a, 3.0)
			# 凝满之后一起往目标压过去，矛尖慢慢转向前
			var lean := smoothstep(form, hold, t)
			d = d.slerp((d + f * 1.3).normalized(), lean)
			G.sp_put(int(hs[i]), (sl[0] as Vector3) - d * (1.0 - ov) * 2.0 + d * 0.06 * sin(t * 9.0 + float(i)), d, WING_LEN, a, 0.55 + 0.9 * lean, aw, 1.3, t * 2.0)
		for i in n2:
			var t1 := form * 0.5 + form * absf(float(i) - float(n2 - 1) * 0.5) / float(n2)
			var a2 := clampf((t - t1) / 0.14, 0.0, 1.0)
			var s2 := wing_slot(c - f * 0.7, fwd, i, n2, r + 2.1)
			var up := clampf((t - rise_at - 0.015 * float(i)) / 0.4, 0.0, 1.0)
			var p2: Vector3 = (s2[0] as Vector3) + Vector3.UP * 34.0 * up * up
			G.sp_put(int(hs2[i]), p2, (s2[1] as Vector3).slerp(Vector3.UP, smoothstep(0.0, 0.3, up)), WING_LEN * 1.35 * (1.0 + up), a2 * (1.0 - smoothstep(0.85, 1.0, up)), 0.45 + up, aw, 1.1)
		# 自己放（远端）；本机用 wing_fire 提前拿走
		while not nd.has_meta("manual") and int(st["fired"]) < n and t >= hold + gap * float(int(st["fired"])):
			var j := wing_fire_order(int(st["fired"]), n)
			st["fired"] = int(st["fired"]) + 1
			G.sp_free(int(hs[j]))
			hs[j] = -1, c)
	root.set_meta(WING_META, true)
	root.set_meta("hs", hs)
	root.tree_exiting.connect(func() -> void:
		for h: int in hs + hs2:
			G.sp_free(h))
	st["seal"] = G.sigil(c - f * 0.6 + Vector3.UP * (2.2 + r * 1.1), f, r * 2.3, total, aw, {"open": form, "veil": 0.1, "spin": 2.0, "thin": 0.9})      # 悬在头顶上方：镜头在身后，垫在背后会把人和目标都挡住
	var feet := c - Vector3.UP * 0.95
	G.sigil(feet + Vector3.UP * 0.1, Vector3.UP, 5.5, total, aw, {"open": form, "veil": 0.3, "spin": -2.0})
	G.bloom(c - f * 0.9 + Vector3.UP * 0.6, 6.0, 0.5, aw, false, {"core": 0.0, "lobes": 13.0, "fan": Vector3.UP * 0.9})
	return root


## 凝出来的顺序：从正中往两边交替（第 k 个凝的是哪个槽）
static func wing_order(k: int, n: int) -> int:
	var half := int(k / 2.0)
	var lo := int((n - 1) / 2.0) - half
	var hi := int(n / 2.0) + half + (1 if n % 2 == 1 else 0)
	return clampi(lo if k % 2 == 0 else hi, 0, n - 1)


## 射出去的顺序：外侧先走，左右交替往里收（第 k 个射的是哪个槽）
static func wing_fire_order(k: int, n: int) -> int:
	var step := int(k / 2.0)
	return clampi(step if k % 2 == 0 else n - 1 - step, 0, n - 1)


## 本机：这个槽的那一支放掉（真正飞出去的雷矢由 lz_shots 另画）。先 wing_manual(节点) 关掉自动放
static func wing_manual(root: Variant) -> void:
	if is_instance_valid(root):
		(root as Node).set_meta("manual", true)


static func wing_fire(root: Variant, slot: int) -> void:
	if not is_instance_valid(root):
		return
	var hs: Array = (root as Node).get_meta("hs", [])
	if slot >= 0 and slot < hs.size():
		G.sp_free(int(hs[slot]))
		hs[slot] = -1


static func wing_end(root: Variant) -> void:
	if is_instance_valid(root):
		(root as Node).set_meta("end", true)


## 远端收到「矛翼取消」：pos 附近的矛翼全收
static func wing_cancel_near(pos: Vector3, r: float) -> void:
	if not Nvc.ok():
		return
	for nd: Node in Nvc.root.get_children():
		if nd is Node3D and nd.has_meta(WING_META) and (nd as Node3D).global_position.distance_to(pos) <= r:
			nd.set_meta("end", true)


## 巨矛：天上三重雷穹里凝出来、悬住聚能 hang 秒（四面的光往矛上收），然后 sec 秒砸到 b。len = 矛多长
static func spear_fall(a: Vector3, b: Vector3, sec: float, aw: bool, hang := IDS.HX_R_HANG, len := 14.0) -> void:
	if not ready():
		_fallback(b + Vector3.UP * 2.0, 1.2, aw)
		return
	var d := (b - a).normalized()
	var h := G.sp_new()
	var total := hang + sec
	var st := {"next": 0.0, "go": false}
	var sp: Node3D = Nvc.run(total, func(_n: Node3D, t: float, _dt: float) -> void:
		if t < hang:
			var k := clampf(t / hang, 0.0, 1.0)
			var pull := sin(PI * smoothstep(0.55, 1.0, k) * 0.5) * 3.0      # 砸之前往后收一下
			var tip := a + d * (len * 0.4) - d * pull
			G.sp_put(h, tip, d, len * (0.72 + 0.28 * k), minf(k * 2.2, 1.0), 0.6 + k * 0.9, aw, 1.45, t * 3.0)
			if t >= float(st["next"]):
				st["next"] = t + (0.06 if Nvc.lite else 0.03)
				var q := tip - d * len * randf_range(0.1, 0.8)
				G.arc(q + Nvc.rand_dir() * randf_range(5.0, 9.0), q, 0.2, aw, {"lw": 0.07})
			return
		if not bool(st["go"]):
			st["go"] = true
			G.bloom(a, len * 1.1, 0.5, aw, false, {"lobes": 13.0, "fan": -d * 0.5})
			G.beam(a - d * 6.0, b, 0.7, sec + 0.25, aw, sec)
			Sfx.play("elem_bolt_cast", -2.0, 0.8)
		var f := clampf((t - hang) / sec, 0.0, 1.0)
		var tip2 := (a + d * (len * 0.4 - 3.0)).lerp(b, f * f)
		G.sp_put(h, tip2, d, len, 1.0, 1.4, aw, 1.45, t * 20.0))
	sp.tree_exiting.connect(func() -> void: G.sp_free(h))
	var back := a - d * len * 0.35
	for i in 3:
		var s: float = [15.0, 10.5, 6.5][i]
		G.sigil(back + d * 2.8 * float(i), d, s, total + 0.35, aw, {"open": hang * 0.8, "veil": 0.4, "spin": (2.0 + float(i)) * (1.0 if i % 2 == 0 else -1.0), "thin": 0.85 + 0.2 * float(i)})


## 巨矛砸地：一根通天的雷柱撑住一秒多 + 三圈往外推的羽状震波 + 大雷阵 + 满地窜电，矛留在坑里。
## in_air = 目标在高空、矛在半空炸开：不铺地上的那些
static func spear_land(pos: Vector3, dir: Vector3, aw: bool, in_air := false) -> void:
	Sfx.play("fist_boom", -1.0, 0.72)
	Sfx.play("thunder", -1.0, 0.7)
	if not ready():
		_fallback(pos, 2.0, aw)
		return
	var r := IDS.RR_SPEAR_R
	var d := dir.normalized()
	var up := pos + Vector3.UP * (2.0 if not in_air else 0.0)
	G.bloom(up, r * 3.0, 0.8, aw, false, {"lobes": 15.0, "fan": Vector3.UP * (0.4 if not in_air else 0.0)})
	G.bloom(up, r * 1.9, 0.5, aw, false, {"lobes": 11.0, "pal": Nvc.PAL_WIND, "core": 0.0})
	for i in Nvc.cnt(10):
		G.arc(up, up + (Nvc.rand_dir() + Vector3.UP * 0.4).normalized() * r * randf_range(0.8, 1.5), 0.4, aw, {"lw": 0.07, "pin": 0.0})
	G.sparks(up, 40, 46.0, Vector3.UP, 1.8, 0.13)
	Vfx.flash_light(up, _col(aw), 9.0, r * 3.5, 0.5)
	Vfx.space_ring(up, r * 2.6, _col(aw), 0.7, 0.09)
	if in_air:
		G.sigil(pos, d, r * 2.2, 1.2, aw, {"open": 0.12, "spin": 4.0})
		return
	G.beam(pos + Vector3.UP * 46.0, pos, r * 0.36, 1.35, aw, 0.03, 1.2)
	G.beam(pos + Vector3.UP * 46.0, pos, r * 0.7, 0.5, aw, 0.03, 0.0)
	G.sigil(pos + Vector3.UP * 0.16, Vector3.UP, r * 3.0, 2.6, aw, {"open": 0.2, "veil": 0.42, "spin": 1.8, "thin": 0.8})
	for i in 3:
		later(0.11 * float(i), func() -> void:
			G.bloom(pos, r * (2.4 + 1.3 * float(i)), 0.75, aw, true, {"lobes": 15.0, "hole": 0.1 + 0.12 * float(i)})
			G.ground_arcs(pos, r * (1.0 + 0.4 * float(i)), 8, 0.42, aw, 0.06))
	G.linger(pos, r * 1.5, 2.6, aw)
	Vfx.debris(pos + Vector3.UP * 0.3, Vector3.UP, STONES, Nvc.cnt(24), 20.0, 1.7)


# ================================================================ 神罚炮（E 再按一次）/ 矛林（巨矛砸地之后）

## 炮口：三枚大雷印在身前叠成一列，光往正中收。from = 炮口，dir = 朝哪
static func cannon_charge(from: Vector3, dir: Vector3, aw: bool) -> void:
	if not ready():
		_fallback(from, 1.4, aw)
		return
	var d := dir.normalized()
	var life := IDS.HX_E2_CHARGE + IDS.HX_E2_T + 0.5
	for i in 4:
		var s: float = [2.6, 3.8, 5.0, 6.2][i]
		later(0.05 * float(i), func() -> void: G.sigil(from - d * (1.0 * float(i)), d, s, life - 0.05 * float(i), aw, {"open": 0.22, "veil": 0.08, "thin": 1.1, "spin": (4.0 + float(i)) * (1.0 if i % 2 == 0 else -1.0)}))
	var st := {"next": 0.0}
	Nvc.run(IDS.HX_E2_CHARGE, func(_n: Node3D, t: float, _dt: float) -> void:
		if t < float(st["next"]):
			return
		st["next"] = t + (0.05 if Nvc.lite else 0.025)
		G.arc(from + (Nvc.rand_dir() - d * 0.4).normalized() * randf_range(2.5, 4.5), from + d * 0.6, 0.16, aw, {"lw": 0.04}))


## 开炮：一道撑住大半秒的粗雷柱
static func cannon_fire(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ready():
		_fallback(to, 1.6, aw)
		return
	var d := (to - from).normalized()
	G.beam(from, to, IDS.HX_E2_R * 0.95, IDS.HX_E2_T + 0.55, aw, 0.07, 1.3)
	G.beam(from, to, IDS.HX_E2_R * 1.7, IDS.HX_E2_T * 0.75, aw, 0.07, 0.0)
	G.bloom(from + d * 0.5, 5.5, 0.45, aw, false, {"lobes": 13.0, "fan": d * 0.5})
	G.sparks(from, 22, 48.0, d, 0.5, 0.12)
	var pp := Nvc._perp(d)
	var ln := from.distance_to(to)
	for i in Nvc.cnt(5):
		later(0.04 + 0.05 * float(i), func() -> void: G.sigil(from + d * ln * (0.18 + 0.17 * float(i)), d, 3.2 + 0.5 * float(i), 0.55, aw, {"open": 0.08, "thin": 1.5, "veil": 0.0, "spin": 8.0}))
	var st := {"next": 0.0}
	Nvc.run(IDS.HX_E2_T, func(_n: Node3D, t: float, _dt: float) -> void:
		if t < float(st["next"]):
			return
		st["next"] = t + (0.08 if Nvc.lite else 0.04)
		var q := from + d * ln * randf()
		var sd := (pp[0] * randf_range(-1.0, 1.0) + pp[1] * randf_range(-1.0, 1.0)).normalized()
		G.arc(q, q + sd * randf_range(1.5, 3.2) + d * 2.0, 0.2, aw, {"lw": 0.045, "pin": 0.0})
		G.bloom(to, 4.5, 0.3, aw))
	Sfx.play("elem_bolt_cast", -1.0, 0.72)
	Sfx.play("thunder", -3.0, 0.9)


static func cannon_end(p: Vector3, dir: Vector3, aw: bool) -> void:
	land(p, dir, IDS.HX_E2_END_R, aw, 3)
	if ready():
		G.bloom(p + Vector3.UP, IDS.HX_E2_END_R * 3.0, 0.6, aw, false, {"lobes": 15.0, "fan": dir.normalized() * 0.4})
	Sfx.play("fist_boom", -3.0, 0.9)


## 神王裁决（觉醒 R）起手：脚下和空中各张一枚大雷阵，光往上冲。p = 地面，top = 升到哪
static func final_rise(p: Vector3, top: Vector3) -> void:
	if not ready():
		return
	G.beam(p, top + Vector3.UP * 12.0, 1.5, 0.9, true, 0.18)
	G.sigil(p + Vector3.UP * 0.15, Vector3.UP, 13.0, 1.8, true, {"open": 0.25, "spin": 3.0, "veil": 0.3})
	G.bloom(p, 11.0, 0.6, true, true, {"lobes": 15.0, "hole": 0.1})
	G.ground_arcs(p, 6.0, 10, 0.45, true, 0.06)
	for i in 3:
		later(0.12 * float(i), func() -> void: G.sigil(top - Vector3.UP * (2.2 + 2.0 * float(i)), Vector3.UP, 9.0 + 4.0 * float(i), 3.2, true, {"open": 0.4, "spin": (2.0 + float(i)) * (1.0 if i % 2 == 0 else -1.0), "veil": 0.12}))


## 神王裁决砸地：在原来的裂地 / 黑洞之上加一根通天金柱、三圈羽状震波和满地金矛雨印
static func final_crash(c: Vector3, r: float) -> void:
	if not ready():
		return
	G.beam(c + Vector3.UP * 60.0, c, r * 0.4, 1.5, true, 0.03, 1.3)
	G.beam(c + Vector3.UP * 60.0, c, r * 0.8, 0.5, true, 0.03, 0.0)
	G.sigil(c + Vector3.UP * 0.2, Vector3.UP, r * 3.2, 3.0, true, {"open": 0.2, "spin": 2.0, "veil": 0.35, "thin": 0.7})
	G.bloom(c + Vector3.UP * 2.0, r * 2.8, 0.8, true, false, {"lobes": 15.0, "fan": Vector3.UP * 0.4})
	for i in 3:
		later(0.12 * float(i), func() -> void:
			G.bloom(c, r * (2.2 + 1.2 * float(i)), 0.8, true, true, {"lobes": 15.0, "hole": 0.1 + 0.12 * float(i)})
			G.ground_arcs(c, r * (1.0 + 0.4 * float(i)), 8, 0.5, true, 0.07))
	var n := Nvc.cnt(12)
	for i in n:
		var ang := TAU * float(i) / float(n)
		var p := c + Vector3(cos(ang), 0.0, sin(ang)) * r * 1.35
		later(0.1 + 0.025 * float(i), func() -> void: strike(p, 3.2, true, Vector3.UP * 26.0, true))
	G.sparks(c + Vector3.UP * 2.0, 40, 50.0, Vector3.UP, 1.8, 0.14)
	G.linger(c, r * 1.4, 2.4, true)


## 矛林的一支从地里刺出来：只画刺的那一下，之后归矛阵管
static func grove_burst(p: Vector3, aw: bool) -> void:
	if not ready():
		return
	G.bloom(p + Vector3.UP * 0.8, 2.8, 0.4, aw, false, {"fan": Vector3.UP * 0.8})
	G.bloom(p, 2.6, 0.42, aw, true)
	G.beam(p, p + Vector3.UP * 6.0, 0.24, 0.32, aw, 0.05)


# ================================================================ 联机：远端按画面号画（本机的雷矢是逐帧管的，不走这里）

## 返回 true = 画了。off = lz_ids.FX_* 偏移
static func draw(off: int, pos: Vector3, dir: Vector3, roll: float) -> bool:
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	var val := int(r["val"])
	var aw := bool(r["aw"])
	var ln := dir.length()
	var d := dir / ln if ln > 0.001 else Vector3.FORWARD
	match off:
		IDS.FX_THROW:
			match sub:
				IDS.THROW_DART:
					dart_fly(pos, pos + dir, clampf(float(val) * 2.0, 40.0, 180.0), 1.0, aw)
				IDS.THROW_HEAVY:
					dart_fly(pos, pos + dir, clampf(float(val) * 2.0, 40.0, 180.0), 2.0, aw)
				IDS.THROW_FALL:
					var hr := float(val) * 0.1
					dart_fly(pos, pos + dir, IDS.RN_SPEED, 1.0, aw)
					var end := pos + dir
					later(ln / IDS.RN_SPEED, func() -> void:
						strike(end, hr * 1.9, aw, Vector3.ZERO, true)
						Host.remote_shot("land", end, d, aw))
				IDS.THROW_ARC2:
					var sec := maxf(float(val) / 50.0, 0.08)
					arc_fly(pos, pos + dir, sec, 1.0, aw)
					var end2 := pos + dir
					later(sec, func() -> void:
						strike(end2, IDS.RR_HIT_R * 1.9, aw, Vector3.ZERO, true)
						Host.remote_shot("land", end2, d, aw))
				_:
					return false
			return true
		IDS.FX_RUSH:
			muzzle(pos, d, clampi(sub, 0, 2), aw)
			return true
		IDS.FX_MELEE:
			var size := float(val) * 0.1
			match sub:
				IDS.RB_HIT:
					hit(pos, d, 0, aw)
					if val == 0:
						Host.remote_shot("hit", pos, d, aw)      # 穿过去插在他身边（归矛的那些 val = 1：不再插）
				IDS.RB_HIT_HEAVY:
					hit(pos, d, 1, aw)
				IDS.RB_STRIKE:
					strike(pos, size * 1.9, aw, Vector3.ZERO, ln < 1.5)
				IDS.RB_LAND:
					land(pos, d, size, aw)
				IDS.RB_NOVA:
					nova(pos, pos + dir if ln > 0.05 else Vector3.INF, size, aw)
				IDS.RB_FIZZLE:
					fizzle(pos, aw)
				_:
					return false
			return true
		IDS.FX_E_MARK:
			gate(pos, d, IDS.RE_SIZE, float(val) * 0.1, aw)
			return true
		IDS.FX_Z_HOP:
			nova(pos, pos + dir if ln > 0.05 else Vector3.INF, float(val) * 0.1, aw)
			return true
		IDS.FX_Q_STANCE:
			ring(pos, float(val) * 0.1, float(sub) * 0.5, aw, d)
			return true
		IDS.FX_Q_SELF:
			if sub == 2:
				mark(pos, 1.0, float(val) * 0.1 if val > 0 else IDS.RQ_MARK, aw)
			else:
				thunder(pos, pos + dir, float(val) * 0.1, aw, sub == 1)
			return true
		IDS.FX_R_THROW:
			if sub == 1:
				wing_cancel_near(pos, 6.0)
			else:
				wing(pos, d, clampi(val, 1, 16), IDS.RR_WING_R, IDS.RR_WING_T, IDS.RR_HIT, IDS.RR_GAP, aw)
			return true
		IDS.FX_R_IMPACT:
			if sub == 0:
				spear_fall(pos, pos + dir, maxf(float(val) / 50.0, 0.1), aw)
			elif sub == 2:
				ring_line(pos, IDS.RR_SPEAR_R, maxf(float(val) * 0.1, 0.2), aw)
			else:
				spear_land(pos, d, aw, val == 0)
			return true
		IDS.FX_SPARE1:
			return Host.remote_fx(pos, dir, roll)
		IDS.FX_SPARE2:
			match sub:
				0:
					cannon_charge(pos, d, aw)
				1:
					cannon_fire(pos, pos + dir, aw)
				2:
					cannon_end(pos, d, aw)
				3:
					# 矛林一圈：值 = 第几圈
					var gv: Array = IDS.HX_GROVE[clampi(val, 0, IDS.HX_GROVE.size() - 1)]
					for i in int(gv[1]):
						var ang := TAU * (float(i) + 0.5 * float(val)) / float(int(gv[1]))
						var gp := pos + Vector3(cos(ang), 0.0, sin(ang)) * float(gv[0])
						grove_burst(gp, aw)
						Host.remote_shot("land", gp, Vector3(cos(ang), 0.0, sin(ang)) * -0.4, aw)
				_:
					return false
			return true
	return false


static func warm_nodes() -> Array:
	return G.warm_nodes()      # NovaComic 的那几个由 lz_charge / lz_comic 的预热带上了

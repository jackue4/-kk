extends RefCounted
## 异象口袋（CE-01 第二版）· 外观：路口被晶渊顶开，一条环状铁轨从地里盘旋上天，山手线列车还在上面开；整块落在一个色相里（红 / 蓝）。
## 参考（异环的「异象空间」：浮空车厢、单一色调）只借想法，造型自己做。地面保持平的、中间留空地打架，碎块都在 6 米以上。
## 单色的染色在 ce_mood.gd。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")

const HUES := {
	"red": {"hi": Color(1.0, 0.36, 0.34), "mid": Color(0.80, 0.26, 0.30), "lo": Color(0.40, 0.14, 0.22), "pale": Color(1.0, 0.78, 0.72)},
	"blue": {"hi": Color(0.36, 0.66, 1.0), "mid": Color(0.30, 0.46, 0.86), "lo": Color(0.14, 0.20, 0.46), "pale": Color(0.76, 0.90, 1.0)},
}
const GLOW := 1.0
const TURNS := 1.7
const R_RAIL := 36.0


static func build(root: Node3D, kit: RefCounted, p: Dictionary) -> void:
	var c: Vector2 = p["c"]
	var rad: float = p["r"]
	var hue: Dictionary = HUES[str(p["hue"])]
	var hi: Color = hue["hi"]
	var mid: Color = hue["mid"]
	var lo: Color = hue["lo"]
	var pale: Color = hue["pale"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(p["id"]))
	# ---------- 地：同心环铺装 + 放射裂缝（细亮线） ----------
	var g := M.new()
	# 按圆环切格（不是方格，边上不会有锯齿），每格四角贴地形
	var seg := 48
	var bands := [[0.0, 4.0], [4.0, 8.0], [8.0, 12.0], [12.0, 17.0], [17.0, 22.0], [22.0, 27.0], [27.0, 32.0], [32.0, 36.0], [36.0, 41.0], [41.0, 46.0], [46.0, 51.0], [51.0, 56.0], [56.0, rad - 4.0], [rad - 4.0, rad]]
	for bi in bands.size():
		var r0: float = bands[bi][0]
		var r1: float = bands[bi][1]
		var co := pale.lerp(Color.WHITE, 0.5 if r1 <= 12.0 else 0.15)
		if bi == 7 or bi == bands.size() - 1:
			co = mid.lerp(pale, 0.35)
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var q: Array[Vector3] = []
			for e: Vector2 in [Vector2(a0, r0), Vector2(a0, r1), Vector2(a1, r1), Vector2(a1, r0)]:
				q.append(kit.at(c.x + cos(e.x) * e.y, c.y + sin(e.x) * e.y, 0.08))
			var n := (q[2] - q[0]).cross(q[3] - q[1]).normalized()
			if n.length() < 0.5:
				n = Vector3.UP
			var sp: float = M.SPAN[0]
			g.quad(q[0], q[1], q[2], q[3], n if n.y > 0.0 else -n, M.PAVER, Vector2(q[0].x, q[0].z) / sp, Vector2(q[1].x, q[1].z) / sp, Vector2(q[2].x, q[2].z) / sp, Vector2(q[3].x, q[3].z) / sp, co, co)
	for k in 9:
		var a := TAU * (float(k) + rng.randf() * 0.5) / 9.0
		var q0 := c + Vector2(cos(a), sin(a)) * 14.0
		for j in 7:
			a += rng.randf_range(-0.10, 0.10)
			var q1 := c + Vector2(cos(a), sin(a)) * (14.0 + 6.4 * float(j + 1))
			var d := (q1 - q0).normalized()
			var s := Vector2(-d.y, d.x) * (0.34 - 0.04 * float(j))
			var pts: Array[Vector3] = []
			for e: Vector2 in [q0 - s, q0 + s, q1 + s, q1 - s]:
				pts.append(kit.at(e.x, e.y, 0.13))
			g.slab(pts[0], pts[1], pts[2], pts[3], Vector3.UP, M.FLAT, Color(hi.r, hi.g, hi.b, 0.0))
			q0 = q1
	g.ring(Vector3(c.x, 0.14, c.y), 11.6, 12.0, M.FLAT, Color(pale.r, pale.g, pale.b, 0.1), 40, 0.0, TAU, kit.h_fn)
	kit.node(root, g, "PocketGround_" + str(p["id"]), GLOW, false)

	var o := M.new()
	var y0: float = kit.h_fn.call(c.x, c.y)
	var a0 := rng.randf() * TAU
	# 环线上一点：t 0 → 1，从地下 2 米升到 46 米，越高越往里收
	var rail := func(t: float) -> Vector3:
		var a := a0 + t * TAU * TURNS
		var r := lerpf(R_RAIL + 6.0, R_RAIL - 12.0, t)
		return Vector3(c.x + cos(a) * r, y0 - 2.0 + 48.0 * pow(t, 1.15), c.y + sin(a) * r)
	# ---------- 铁轨：道床板 + 两根轨 + 枕木，高处断开几截 ----------
	var n := 56 if kit.mobile else 96
	for i in n:
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		var p0: Vector3 = rail.call(t0)
		var p1: Vector3 = rail.call(t1)
		var f := (p1 - p0).normalized()
		var s := f.cross(Vector3.UP).normalized()
		if i % 13 == 11:
			continue
		g = o
		g.beam(p0, p1, 3.6, 0.5, M.CONCRETE, mid.lerp(pale, 0.6))
		for e: float in [-0.75, 0.75]:
			g.beam(p0 + s * e + Vector3(0, 0.45, 0), p1 + s * e + Vector3(0, 0.45, 0), 0.16, 0.2, M.FLAT, pale)
		for e: float in [-1.86, 1.86]:
			g.beam(p0 + s * e + Vector3(0, 0.1, 0), p1 + s * e + Vector3(0, 0.1, 0), 0.12, 0.3, M.FLAT, Color(hi.r, hi.g, hi.b, 0.35))
		if not kit.mobile:
			var q := p0.lerp(p1, 0.5) + Vector3(0, 0.3, 0)
			g.beam(q - s * 1.3, q + s * 1.3, 0.34, 0.16, M.FLAT, lo)
	# ---------- 列车：一列五节追着往上开 ----------
	var total := 0.0
	var prev: Vector3 = rail.call(0.0)
	var ts: Array[float] = [0.0]
	var ls: Array[float] = [0.0]
	for i in range(1, 201):
		var q: Vector3 = rail.call(float(i) / 200.0)
		total += q.distance_to(prev)
		prev = q
		ts.append(float(i) / 200.0)
		ls.append(total)
	var at_len := func(l: float) -> Vector3:
		for i in range(1, ls.size()):
			if ls[i] >= l:
				return rail.call(lerpf(ts[i - 1], ts[i], (l - ls[i - 1]) / maxf(ls[i] - ls[i - 1], 0.001)))
		return rail.call(1.0)
	var car := _car(hue, kit.mobile)
	var l0 := total * 0.34
	for k in 5:
		var qa: Vector3 = at_len.call(l0 + 14.6 * float(k))
		var qb: Vector3 = at_len.call(l0 + 14.6 * float(k) + 13.0)
		var f := (qb - qa).normalized()
		o.append(car, Transform3D(Basis.looking_at(f, Vector3.UP), (qa + qb) * 0.5 + Vector3(0, 0.75, 0)))
	# ---------- 掀起来的路面板：围着外圈，离地 6 米以上；上面还立着路灯 ----------
	for i in (8 if kit.mobile else 16):
		var a := TAU * float(i) / (8.0 if kit.mobile else 16.0) + rng.randf() * 0.3
		var r := rng.randf_range(rad * 0.62, rad * 0.95)
		var q := Vector3(c.x + cos(a) * r, y0 + rng.randf_range(7.0, 34.0), c.y + sin(a) * r)
		var sl := M.new()
		var w := rng.randf_range(3.0, 7.0)
		var dd := rng.randf_range(3.0, 6.0)
		sl.box(Vector3(0, -0.35, 0), Vector3(w, 0.7, dd), 0.0, M.CONCRETE, mid, mid.lerp(pale, 0.5), M.PAVER, pale, true)
		sl.box(Vector3(0, -0.9, 0), Vector3(w * 0.7, 0.6, dd * 0.7), 0.3, M.STONE, lo, lo.lerp(mid, 0.5), -2.0, Color(0, 0, 0, -1), true)
		sl.box(Vector3(0, 0.36, 0), Vector3(w, 0.02, 0.3), 0.0, M.FLAT, pale)
		if i % 4 == 1:
			sl.prism(Vector3(w * 0.3, 0.35, 0), 6, 0.1, 0.08, 4.6, M.FLAT, lo, lo, true, true)
			sl.box(Vector3(w * 0.3 - 0.5, 4.8, 0), Vector3(1.4, 0.16, 0.34), 0.0, M.FLAT, Color(pale.r, pale.g, pale.b, 0.1))
		o.append(sl, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))), q))
	# ---------- 晶簇：三堆，矮、贴边 ----------
	for k in 3:
		var a := a0 + 1.0 + TAU * float(k) / 3.0
		var b: Vector3 = kit.at(c.x + cos(a) * (rad - 8.0), c.y + sin(a) * (rad - 8.0))
		for j in 6:
			var d := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)).normalized()
			var h := rng.randf_range(1.6, 4.2)
			var cr := M.new()
			cr.prism(Vector3.ZERO, 6, 0.42, 0.55, h * 0.75, M.FLAT, hi, pale, false)
			cr.prism(Vector3(0, h * 0.75, 0), 6, 0.55, 0.02, h * 0.25, M.FLAT, pale, Color.WHITE, false)
			o.append(cr, Transform3D(Basis(Quaternion(Vector3.UP, d)), b + Vector3(rng.randf_range(-1.8, 1.8), -0.2, rng.randf_range(-1.8, 1.8))))
	# ---------- 正中一道细光柱（远处找得到），从 14 米以上开始，不挡打架 ----------
	o.prism(Vector3(c.x, y0 + 14.0, c.y), 8, 0.05, 0.5, 20.0, M.FLAT, Color(hi.r, hi.g, hi.b, 0.2), Color(pale.r, pale.g, pale.b, 0.1), false, true)
	o.prism(Vector3(c.x, y0 + 34.0, c.y), 8, 0.5, 0.3, 90.0, M.FLAT, Color(pale.r, pale.g, pale.b, 0.1), Color(hi.r, hi.g, hi.b, 0.2), false, true)
	kit.node(root, o, "Pocket_" + str(p["id"]), GLOW, false)


## 一节车厢（长 13、宽 2.9、高 3.2，头朝 -z）：金属车身 + 一条色带 + 一排亮窗 + 三对门 + 车顶空调 + 底下转向架
static func _car(hue: Dictionary, lite: bool) -> RefCounted:
	var g := M.new()
	var hi: Color = hue["hi"]
	var mid: Color = hue["mid"]
	var lo: Color = hue["lo"]
	var pale: Color = hue["pale"]
	var body := pale.lerp(mid, 0.18)
	g.box(Vector3(0, 0.1, 0), Vector3(2.9, 2.9, 13.0), 0.0, M.METAL, body.lerp(mid, 0.3), body, M.FLAT, mid, true)
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var u := (-n).cross(Vector3.UP)
		var o := n * 1.485 - u * 6.5      # 色带、车窗、车门、门窗依次各高出 3 厘米多，再近就闪（SCN-11）
		g.face(o + Vector3(0, 0.75, 0), u, 13.0, 0.32, n, M.FLAT, hi)
		g.face(o + Vector3(0, 2.7, 0), u, 13.0, 0.22, n, M.FLAT, hi)
		for k in 4:
			g.pane(o + n * 0.02 + u * (0.5 + 3.25 * float(k)) + Vector3(0, 1.25, 0), u, 1.6, 1.15, n, M.WIN_OFFICE, Color(pale.r, pale.g, pale.b, 0.15))
		for k in 3:
			var d := o + n * 0.035 + u * (2.3 + 3.25 * float(k)) + Vector3(0, 0.2, 0)
			g.face(d, u, 1.25, 2.4, n, M.FLAT, mid)
			g.face(d + n * 0.035 + u * 0.12 + Vector3(0, 1.05, 0), u, 0.45, 1.1, n, M.FLAT, Color(pale.r, pale.g, pale.b, 0.2))
			g.face(d + n * 0.035 + u * 0.68 + Vector3(0, 1.05, 0), u, 0.45, 1.1, n, M.FLAT, Color(pale.r, pale.g, pale.b, 0.2))
		# 端面
		var e := Vector3(0, 0, s)
		var eu := (-e).cross(Vector3.UP)
		g.face(e * 6.535 - eu * 1.2 + Vector3(0, 1.2, 0), eu, 2.4, 1.3, e, M.FLAT, lo)
		for q: float in [-0.95, 0.65]:
			g.face(e * 6.54 + eu * q + Vector3(0, 0.55, 0), eu, 0.3, 0.24, e, M.FLAT, Color(pale.r, pale.g, pale.b, 0.0))
	g.box(Vector3(0, 3.0, 0), Vector3(2.5, 0.22, 12.6), 0.0, M.FLAT, mid)
	if not lite:
		for z: float in [-3.6, 0.0, 3.6]:
			g.box(Vector3(0, 3.2, z), Vector3(1.8, 0.4, 2.0), 0.0, M.METAL, pale)
	for z: float in [-4.2, 4.2]:
		g.box(Vector3(0, -0.4, z), Vector3(2.2, 0.55, 2.6), 0.0, M.FLAT, lo, lo, -2.0, Color(0, 0, 0, -1), true)
	return g

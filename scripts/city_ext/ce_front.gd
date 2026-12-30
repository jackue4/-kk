extends RefCounted
## 道玄坂挡土墙的街面（SCN-11）：南北两面做成一排贴着坡脚的小店 —— 拱券、卷帘、招牌、自贩机凹龛、种植槽，各留一条石阶上到横街；
## 西面简单些：壁画、绿墙、壁灯。墙的位置和高低用 ce_patch 的 front（和碰撞同一份），凹进去的只往墙里凹，不占人行道。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")
const House := preload("res://scripts/city_ext/ce_house.gd")
const Patch := preload("res://scripts/city_ext/ce_patch.gd")

const WHITE := Color(0.98, 0.97, 0.95)
const STONE := Color(0.86, 0.86, 0.90)
const LEAF := Color(0.80, 1.0, 0.78)
const WARM := Color(1.0, 0.82, 0.52, 0.25)
## 一组两三间一种配色：墙 [层, 色]、壁柱 [层, 色]、雨棚色
const COAT := [
	[11.0, Color(1.0, 0.95, 0.85), 4.0, Color(0.96, 0.62, 0.48), Color(0.16, 0.58, 0.56)],
	[3.0, Color(0.80, 0.92, 1.0), 5.0, Color(0.99, 0.98, 0.96), Color(0.94, 0.42, 0.36)],
	[11.0, Color(1.0, 0.87, 0.60), 3.0, Color(0.99, 0.97, 0.94), Color(0.24, 0.42, 0.74)],
	[18.0, Color(0.76, 0.95, 0.87), 11.0, Color(0.99, 0.97, 0.93), Color(0.98, 0.66, 0.24)],
	[4.0, Color(1.0, 0.82, 0.70), 11.0, Color(0.99, 0.96, 0.90), Color(0.30, 0.58, 0.40)]]
## 每间开什么：正数 = 陈列号（hb_parlor：1 咖啡 2 拉面 3 面包 4 花 6 书 7 古着 8 唱片 9 玩具 10 药 11 果物），-1 卷帘，-2 自贩机，-3 种植龛
const ROW := [[3, -1, 4, 6, -3, 1, 8, -1, 11, 7, -2, 2, 9, -1, 1, 4, -3, 6], [11, 1, -3, 7, -1, 3, 2, -2, 6, 4, -1, 9, 1, -3, 8, 3, -1, 10]]
## 楼上那一段：0 三扇窗 1 两扇大窗 2 海报 3 绿墙
const UPPER := [0, 2, 1, 3, 0, 1, 2, 0, 3, 1]


static func build(g: RefCounted, kit: RefCounted, info: Dictionary) -> void:
	var lite: bool = kit.mobile
	var tally := [0, 0, 0]
	var prev := [-INF, -INF, -INF]          # 上一段的顶：壁柱按两边高的那段收头
	for e: Array in info["front"]:
		var side: int = e[0]
		var n: Vector3 = [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0)][side]
		var u := (-n).cross(Vector3.UP)
		var a := float(e[1])
		var w := float(e[2]) - a
		var lo: float = e[3]
		var o: Vector3 = [Vector3(a + w, lo, 496.0), Vector3(a, lo, 704.0), Vector3(-829.0, lo, a)][side]
		var fl: float = float(e[4]) - lo
		var top: float = float(e[5]) - lo
		var k: int = tally[side]
		tally[side] += 1
		if side == 2:
			_west(g, o, u, n, w, fl, top, k, lite)
		else:
			_bay(g, kit, o, u, n, w, fl, top, k, side, lite)
		_crown(g, o, u, n, w, fl, top)
		# 段与段之间一根壁柱，连墙顶的高差一起收住；石阶两旁的往外让开，不占石阶
		var at := Vector3(a, lo, o.z) if side < 2 else Vector3(-829.0, lo, a)
		var ht := maxf(float(e[5]), prev[side])
		var gate := side < 2 and (is_equal_approx(a, -666.0) or is_equal_approx(a, -670.0))
		if gate:
			at.x += 0.4 if a > -668.0 else -0.4
			ht = float(e[5])
		_post(g, at, n, ht, side, k)
		if side < 2 and is_equal_approx(a + w, -670.0):
			_post(g, Vector3(-670.4, lo, o.z), n, float(e[5]), side, k)
		prev[side] = e[5]
	_post(g, Vector3(-624.0, float(kit.h_fn.call(-624.0, 495.4)), 496.0), Vector3(0, 0, -1), float(prev[0]), 0, 26)
	_post(g, Vector3(-624.0, float(kit.h_fn.call(-624.0, 704.6)), 704.0), Vector3(0, 0, 1), float(prev[1]), 1, 26)
	for st: Array in info["stairs"]:
		_stairs(g, kit, st)


## 墙面上的四边形：a b c d 是墙面坐标（沿 u、往上），dn = 离墙面多远（负数往里凹）；贴图按世界位置对齐
static func _pan(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, dn: float, a: Vector2, b: Vector2, c: Vector2, d: Vector2, layer: float, lo: Color, hi := Color(0, 0, 0, -1)) -> void:
	var s := 1.0 / M.SPAN[int(layer)] if layer >= 0.0 else 1.0
	var q: Array[Vector3] = []
	var t: Array[Vector2] = []
	for p: Vector2 in [a, b, c, d]:
		var v := o + u * p.x + n * dn + Vector3(0, p.y, 0)
		q.append(v)
		t.append(Vector2(v.dot(u), -v.y) * s)
	g.quad(q[0], q[1], q[2], q[3], n, layer, t[0], t[1], t[2], t[3], lo, lo if hi.a < 0.0 else hi)


static func _rect(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, dn: float, x0: float, y0: float, x1: float, y1: float, layer: float, lo: Color, hi := Color(0, 0, 0, -1)) -> void:
	_pan(g, o, u, n, dn, Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1), layer, lo, hi)


## 横线脚 / 种植槽：正面 + 顶 + 底，两头顶在壁柱上不画
static func _ledge(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, x0: float, x1: float, y: float, h: float, d: float, layer: float, c: Color, tl: float, tc: Color) -> void:
	_rect(g, o, u, n, d, x0, y, x1, y + h, layer, c)
	var a := o + u * x0 + Vector3(0, y, 0)
	var b := o + u * x1 + Vector3(0, y, 0)
	var up := Vector3(0, h, 0)
	g.slab(a + n * d + up, b + n * d + up, b + up, a + up, Vector3.UP, tl, tc)
	g.slab(a + n * d, b + n * d, b, a, Vector3.DOWN, layer, M.dim(c, 0.82))


## 墙顶：檐口线脚 + 齐胸的绿篱（和碰撞同高）；朝坡上的一面也画
static func _crown(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, w: float, fl: float, top: float) -> void:
	var y := maxf(fl, 0.0) + 0.1
	_ledge(g, o, u, n, 0.0, w, y, 0.35, 0.2, M.CONCRETE, WHITE, M.CONCRETE, WHITE)
	_rect(g, o, u, n, -0.1, 0.0, y + 0.35, w, top, M.GRASS, M.dim(LEAF, 0.78), LEAF)
	var a := o + Vector3(0, top, 0)
	g.slab(a - n * 0.1, a + u * w - n * 0.1, a + u * w - n * 0.9, a - n * 0.9, Vector3.UP, M.GRASS, LEAF)
	var bk := o + u * w - n * 0.9
	g.face(bk + Vector3(0, y + 0.35, 0), -u, w, top - y - 0.35, -n, M.GRASS, M.dim(LEAF, 0.78), LEAF)
	g.face(bk - n * 0.1 + Vector3(0, y - 1.3, 0), -u, w, 1.65, -n, M.CONCRETE, STONE, WHITE)
	g.slab(bk + Vector3(0, y + 0.35, 0), bk - u * w + Vector3(0, y + 0.35, 0), bk - u * w - n * 0.1 + Vector3(0, y + 0.35, 0), bk - n * 0.1 + Vector3(0, y + 0.35, 0), Vector3.UP, M.CONCRETE, WHITE)


static func _post(g: RefCounted, p: Vector3, n: Vector3, top: float, side: int, k: int) -> void:
	var c: Array = COAT[(k / 3 + side * 2) % 5]
	var h := top + 0.12 - p.y + 0.4
	# 背面比墙的里皮多 4 厘米，两边的墙和绿篱都顶在柱子上，不同面
	var sz := Vector3(0.8, h, 1.28) if side < 2 else Vector3(1.28, h, 0.8)
	g.box(p - n * 0.4 - Vector3(0, 0.4, 0), sz, 0.0, c[2], M.dim(c[3], 0.88), c[3])


## 南北面的一间
static func _bay(g: RefCounted, kit: RefCounted, o: Vector3, u: Vector3, n: Vector3, w: float, fl: float, top: float, k: int, side: int, lite: bool) -> void:
	var coat: Array = COAT[(k / 3 + side * 2) % 5]
	var wl: float = coat[0]
	var wc: Color = coat[1]
	var dk := M.dim(wc, 0.9)
	var hc := maxf(fl, 0.0) + 0.1
	if w < 4.0 or hc < 2.4:
		# 坡脚矮的几段和石阶两旁：一面墙 + 墙根一条花槽
		_rect(g, o, u, n, 0.0, 0.0, -0.4, w, hc, wl, dk, wc)
		if w > 4.0:
			_ledge(g, o, u, n, 0.6, w - 0.6, -0.2, 0.62, 0.36, M.CONCRETE, WHITE, M.GRASS, LEAF)
			_rect(g, o, u, n, 0.18, 0.7, 0.42, w - 0.7, minf(hc - 0.25, 0.95), M.GRASS, M.dim(LEAF, 0.8), LEAF)
		return
	var cx := w * 0.5
	var kind: int = ROW[side][k % 18]
	var sill := 0.16
	if hc < 4.7:
		# 半高的几段：方龛，自贩机或者告示栏
		var box := 1.95 if k % 2 == 0 else 0.0
		var yh := 2.45
		if box > 0.0 and hc > 2.7:
			_rect(g, o, u, n, 0.0, 0.0, -0.4, cx - box, hc, wl, dk, wc)
			_rect(g, o, u, n, 0.0, cx + box, -0.4, w, hc, wl, dk, wc)
			_rect(g, o, u, n, 0.0, cx - box, yh, cx + box, hc, wl, wc)
			_niche(g, o, u, n, cx - box, cx + box, sill, yh, 0.9, coat[4])
			_vend(g, kit, o, u, n, cx, sill)
			return
		_rect(g, o, u, n, 0.0, 0.0, -0.4, w, hc, wl, dk, wc)
		_ledge(g, o, u, n, 0.6, w - 0.6, -0.2, 0.62, 0.36, M.CONCRETE, WHITE, M.GRASS, LEAF)
		for j in 3:
			var x := cx - 2.55 + 1.75 * float(j)
			g.sign_(o + u * x + n * 0.05 + Vector3(0, 0.9, 0), u, 1.5, 1.5, n, 2, [5, 0, 2, 4, 14, 1][(k + j * 2) % 6], WHITE)
		return
	# 拱券：4.4 米以下是店面，往里凹半米
	var hw := 2.55
	var spring := 2.3
	var rise := 1.15
	var ya := 4.4
	var rec := 0.5 if kind > -2 else 0.95
	var seg := 6 if lite else 10
	_rect(g, o, u, n, 0.0, 0.0, -0.4, cx - hw, ya, wl, dk, wc)
	_rect(g, o, u, n, 0.0, cx + hw, -0.4, w, ya, wl, dk, wc)
	var rim := M.dim(coat[3], 0.9)
	for i in seg:
		var t0 := PI * (1.0 - float(i) / float(seg))
		var t1 := PI * (1.0 - float(i + 1) / float(seg))
		var p0 := Vector2(cx + cos(t0) * hw, spring + sin(t0) * rise)
		var p1 := Vector2(cx + cos(t1) * hw, spring + sin(t1) * rise)
		_pan(g, o, u, n, 0.0, p0, p1, Vector2(p1.x, ya), Vector2(p0.x, ya), wl, wc)
		var q0 := o + u * p0.x + Vector3(0, p0.y, 0)
		var q1 := o + u * p1.x + Vector3(0, p1.y, 0)
		var mid := (t0 + t1) * 0.5
		g.slab(q0, q1, q1 - n * rec, q0 - n * rec, -(u * cos(mid) + Vector3.UP * sin(mid)), M.FLAT, rim)
	for s: float in [-1.0, 1.0]:
		var j := o + u * (cx + s * hw)
		g.slab(j + Vector3(0, -0.2, 0), j + Vector3(0, spring, 0), j + Vector3(0, spring, 0) - n * rec, j + Vector3(0, -0.2, 0) - n * rec, -u * s, M.FLAT, rim)
	var fa := o + u * (cx - hw) + Vector3(0, sill, 0)
	g.slab(fa, fa + u * hw * 2.0, fa + u * hw * 2.0 - n * rec, fa - n * rec, Vector3.UP, M.CONCRETE, WHITE)
	_rect(g, o, u, n, 0.0, cx - hw, -0.4, cx + hw, sill, M.CONCRETE, STONE)
	var rich: bool = not (kit.get("_ward_tex") as Dictionary).is_empty()
	var back := o + u * (cx - hw) - n * rec
	if kind >= -1:
		var cap: int = kind if kind > 0 else [0, 5, 10, 8][k % 4]
		cap += 12 * ((k * 3 + side * 5) % 10)
		var ink := Color.from_string(House.INK[cap % 12], WHITE).darkened(0.1)
		if kind > 0:
			g.pane(back + Vector3(0, sill, 0), u, hw * 2.0, 2.42, n, M.CAFE if kind in [1, 2, 3] else M.SHOP, Color(1, 1, 1, 0.05), 1.0, float(kind + 1))
		else:
			g.pane(back + Vector3(0, sill, 0), u, hw * 2.0, 2.42, n, M.SHUTTER, (coat[4] as Color).lerp(WHITE, 0.62), 2.0)
		_rect(g, o, u, n, -rec, cx - hw, sill + 2.42, cx + hw, spring + rise, M.FLAT, ink.lerp(WHITE, 0.25) if kind < 0 else WARM)
		# 店招：贴在拱券上方
		_ledge(g, o, u, n, cx - 2.8, cx + 2.8, 3.62, 0.72, 0.12, M.FLAT, ink, M.FLAT, ink)
		for s: float in [-1.0, 1.0]:
			var e := o + u * (cx + s * 2.8) + Vector3(0, 3.62, 0)
			g.face(e if s < 0.0 else e + n * 0.12, n if s < 0.0 else -n, 0.12, 0.72, u * s, M.FLAT, M.dim(ink, 0.9))
		if rich:
			g.pane(o + u * (cx - 2.72) + n * 0.155 + Vector3(0, 3.64, 0), u, 5.44, 0.68, n, M.SIGN, Color(1, 1, 1, 0.35), 1.0, float(cap + 64))
		else:
			g.sign_(o + u * (cx - 1.36) + n * 0.155 + Vector3(0, 3.64, 0), u, 2.72, 0.68, n, 1, [1, 2, 3, 4, 5, 6][k % 6], Color(1, 1, 1, 0.35))
		if kind > 0 and k % 2 == 0:
			var ns := 6
			var dw := 5.1 / float(ns)
			for i in ns:
				var c: Color = coat[4] if i % 2 == 0 else WHITE
				var p := o + u * (cx - 2.55 + dw * float(i))
				g.slab(p + n * 0.95 + Vector3(0, 2.62, 0), p + u * dw + n * 0.95 + Vector3(0, 2.62, 0), p + u * dw + n * 0.02 + Vector3(0, 3.1, 0), p + n * 0.02 + Vector3(0, 3.1, 0), (n * 0.5 + Vector3.UP).normalized(), M.FLAT, c)
				g.slab(p + n * 0.95 + Vector3(0, 2.62, 0), p + u * dw + n * 0.95 + Vector3(0, 2.62, 0), p + u * dw + n * 0.02 + Vector3(0, 3.06, 0), p + n * 0.02 + Vector3(0, 3.06, 0), Vector3.DOWN, M.FLAT, M.dim(c, 0.8))
				g.face(p + n * 0.95 + Vector3(0, 2.4, 0), u, dw, 0.22, n, M.FLAT, M.dim(c, 0.92))
	else:
		_rect(g, o, u, n, -rec, cx - hw, sill, cx + hw, spring + rise, wl, M.dim((coat[4] as Color).lerp(WHITE, 0.45), 0.9), (coat[4] as Color).lerp(WHITE, 0.55))
		if kind == -2:
			_vend(g, kit, o, u, n, cx, sill)
		else:
			_ledge(g, o - n * 0.95, u, n, cx - hw, cx + hw, sill, 0.55, 0.8, M.BRICK, coat[3], M.GRASS, LEAF)
			for j in (2 if lite else 3):
				var q := o - n * 0.55 + u * (cx - 1.5 + (3.0 if lite else 1.5) * float(j)) + Vector3(0, 1.15, 0)
				g.blob(q, Vector3(0.75, 0.62, 0.36), Color(0.30, 0.58, 0.36), [Color(1.0, 0.68, 0.78), Color(1.0, 0.90, 0.60), Color(0.98, 0.95, 0.98)][(k + j) % 3], 7, 4, 0.08)
	# 楼上：一两层窗、海报、绿墙；够高的中间再加一道种植槽
	_ledge(g, o, u, n, 0.0, w, ya, 0.2, 0.16, M.CONCRETE, WHITE, M.CONCRETE, WHITE)
	_rect(g, o, u, n, 0.0, 0.0, ya + 0.2, w, hc, wl, wc)
	var room := hc - ya - 0.2
	var up: int = UPPER[(k + side * 3) % 10]
	if room < 1.9:
		return
	var tall := room > 5.4
	var h1 := minf(room, 3.3) if tall else room
	var wide := minf(6.6, w - 0.9)          # 墙角 5 米宽的那几段收窄，不穿过壁柱
	match up:
		0, 1:
			for f in (2 if tall else 1):
				var y := ya + 0.2 + (0.75 if room > 2.6 else 0.35) + (3.55 * float(f))
				var m := 3 if up == 0 else 2
				var ww := minf(1.35 if up == 0 else 2.4, wide / float(m) - 0.1)
				var hh := minf(1.6, hc - y - 0.25)
				for j in m:
					var x := cx + (float(j) - float(m - 1) * 0.5) * (wide / float(m)) - ww * 0.5
					g.pane(o + u * x + n * 0.04 + Vector3(0, y, 0), u, ww, hh, n, M.WIN_HOME if up == 0 else M.WIN_OFFICE, Color(1, 1, 1))
				if f == 0 and hh > 1.2:
					_box3(g, o, u, n, cx - minf(2.9, wide * 0.5), cx + minf(2.9, wide * 0.5), y - 0.42, 0.34, 0.34, M.WOOD, Color(0.92, 0.70, 0.52), M.GRASS, LEAF)
		2:
			var ph := minf(minf(h1 - 0.5, 2.9), (w - 1.5) * 0.5)
			for j in (2 if ph < 2.95 else 1):
				var x := cx - ph - 0.15 + (ph + 0.3) * float(j)
				_box3(g, o, u, n, x - 0.1, x + ph + 0.1, ya + 0.45, ph + 0.2, 0.1, M.FLAT, Color(0.28, 0.32, 0.44), M.FLAT, Color(0.28, 0.32, 0.44))
				g.sign_(o + u * x + n * 0.135 + Vector3(0, ya + 0.55, 0), u, ph, ph, n, 2, [5, 0, 2, 12, 1, 4, 14, 7][(k * 3 + j) % 8], Color(1, 1, 1, 0.7))
			if tall:
				_box3(g, o, u, n, 0.8, w - 0.8, ya + 4.3, 0.5, 0.45, M.CONCRETE, WHITE, M.GRASS, LEAF)
				_rect(g, o, u, n, 0.2, 0.95, ya + 4.8, w - 0.95, ya + 5.35, M.GRASS, M.dim(LEAF, 0.8), LEAF)
		_:
			_box3(g, o, u, n, 0.9, w - 0.9, ya + 0.55, 0.45, 0.4, M.CONCRETE, WHITE, M.GRASS, LEAF)
			_rect(g, o, u, n, 0.06, 1.1, ya + 1.0, w - 1.1, hc - 0.45, M.GRASS, M.dim(LEAF, 0.72), LEAF)
			if room > 4.0:
				_box3(g, o, u, n, 2.0, w - 2.0, ya + 0.2 + room * 0.55, 0.45, 0.4, M.CONCRETE, WHITE, M.GRASS, LEAF)


## 贴墙的箱：正面 + 顶 + 底 + 两头
static func _box3(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, x0: float, x1: float, y: float, h: float, d: float, layer: float, c: Color, tl: float, tc: Color) -> void:
	_ledge(g, o, u, n, x0, x1, y, h, d, layer, c, tl, tc)
	g.face(o + u * x0 + Vector3(0, y, 0), n, d, h, -u, layer, M.dim(c, 0.92))
	g.face(o + u * x1 + n * d + Vector3(0, y, 0), -n, d, h, u, layer, M.dim(c, 0.92))


## 方龛：里墙、两侧、顶、地
static func _niche(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, x0: float, x1: float, y0: float, y1: float, rec: float, c: Color) -> void:
	var a := o + u * x0
	var b := o + u * x1
	var v0 := Vector3(0, y0, 0)
	var v1 := Vector3(0, y1, 0)
	var r := n * rec
	_rect(g, o, u, n, -rec, x0, y0, x1, y1, M.TILE_W, c.lerp(WHITE, 0.55))
	_rect(g, o, u, n, 0.0, x0, -0.4, x1, y0, M.CONCRETE, STONE)
	g.slab(a + v0, b + v0, b + v0 - r, a + v0 - r, Vector3.UP, M.CONCRETE, WHITE)
	g.slab(a + v1, b + v1, b + v1 - r, a + v1 - r, Vector3.DOWN, M.FLAT, WARM)
	g.slab(a + v0, a + v1, a + v1 - r, a + v0 - r, u, M.FLAT, WHITE)
	g.slab(b + v0, b + v1, b + v1 - r, b + v0 - r, -u, M.FLAT, WHITE)


static func _vend(g: RefCounted, kit: RefCounted, o: Vector3, u: Vector3, n: Vector3, cx: float, y: float) -> void:
	for j in 3:
		kit.vending(g, o - n * 0.5 + u * (cx - 1.22 + 1.22 * float(j)) + Vector3(0, y, 0), 0.0 if n.z > 0.0 else PI, [Color(0.86, 0.24, 0.26), WHITE, Color(0.24, 0.44, 0.80)][j])


## 西面的一段：石勒脚 + 壁画（三段连成一幅 24 米）/ 绿墙 / 海报和壁灯
static func _west(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, w: float, fl: float, top: float, k: int, lite: bool) -> void:
	var hc := fl + 0.1
	var coat: Array = COAT[(k / 6 * 2 + 1) % 5]
	var kind := k % 6
	var y1 := 7.3
	_ledge(g, o, u, n, 0.0, w, -0.5, 1.6, 0.14, M.STONE, Color(0.94, 0.94, 0.97), M.CONCRETE, WHITE)
	_rect(g, o, u, n, 0.0, 0.0, y1, w, hc, coat[0], coat[1])
	_ledge(g, o, u, n, 0.0, w, y1, 0.5, 0.45, M.CONCRETE, WHITE, M.GRASS, LEAF)
	_rect(g, o, u, n, 0.2, 0.0, y1 + 0.5, w, y1 + 1.15, M.GRASS, M.dim(LEAF, 0.8), LEAF)
	if kind < 3:
		_mural(g, o, u, n, w, 1.1, y1, k, lite)
		return
	_rect(g, o, u, n, 0.0, 0.0, 1.1, w, y1, coat[0], M.dim(coat[1], 0.92), coat[1])
	if kind == 4:
		for j in 2:
			var x := w * 0.5 - 3.05 + 3.2 * float(j)
			_box3(g, o, u, n, x - 0.1, x + 3.0, 2.0, 3.1, 0.1, M.FLAT, Color(0.28, 0.32, 0.44), M.FLAT, Color(0.28, 0.32, 0.44))
			g.sign_(o + u * x + n * 0.135 + Vector3(0, 2.1, 0), u, 2.9, 2.9, n, 2, [5, 2, 0, 12, 14, 1, 4, 8][(k + j * 3) % 8], Color(1, 1, 1, 0.8))
			var l := o + u * (0.95 if j == 0 else w - 0.95) + n * 0.2 + Vector3(0, 5.6, 0)
			g.box(l, Vector3(0.34, 0.5, 0.34), 0.0, M.FLAT, WARM, WARM, M.FLAT, Color(0.28, 0.32, 0.44))
	else:
		_rect(g, o, u, n, 0.06, 0.9, 1.55, w - 0.9, y1 - 0.5, M.GRASS, M.dim(LEAF, 0.72), LEAF)
		_box3(g, o, u, n, 0.8, w - 0.8, 1.1, 0.5, 0.45, M.CONCRETE, WHITE, M.GRASS, LEAF)
		_box3(g, o, u, n, 2.2, w - 2.2, 4.1, 0.45, 0.4, M.CONCRETE, WHITE, M.GRASS, LEAF)


## 壁画：天、远山、海（或花田）、近处的坡，一条条接着拼，不叠
static func _mural(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, w: float, y0: float, y1: float, k: int, lite: bool) -> void:
	var cut := 4 if lite else 8
	var spring := (k / 6) % 2 == 1
	var tone: Array[Color] = [Color(0.36, 0.68, 0.46), Color(0.98, 0.66, 0.76) if spring else Color(0.26, 0.64, 0.86), Color(0.58, 0.80, 0.70) if spring else Color(0.48, 0.80, 0.92), Color(0.62, 0.76, 0.92)]
	var h := y1 - y0
	var line := func(j: int, x: float) -> float:
		match j:
			0: return y0
			1: return y0 + h * (0.20 + 0.07 * sin(x * 0.31 + 0.6))
			2: return y0 + h * (0.36 + (0.04 * sin(x * 0.42) if spring else 0.0))
			3: return y0 + h * (maxf(0.44 + 0.05 * sin(x * 0.27 + 2.0), 0.41) if spring else 0.44)
			4: return y0 + h * maxf(0.60 + 0.10 * sin(x * 0.23 + 1.0) + 0.05 * sin(x * 0.61), 0.52)      # 山脚不低过海面，不叠
			_: return y1
	for i in cut:
		var x0 := w * float(i) / float(cut)
		var x1 := w * float(i + 1) / float(cut)
		var s0 := (o + u * x0).dot(u)
		var s1 := (o + u * x1).dot(u)
		for j in 5:
			var c := tone[j] if j < 4 else Color(0.99, 0.93, 0.84)
			var c2 := tone[j].lerp(Color.WHITE, 0.16) if j < 4 else Color(0.50, 0.80, 1.0)
			_pan(g, o, u, n, 0.0, Vector2(x0, line.call(j, s0)), Vector2(x1, line.call(j, s1)), Vector2(x1, line.call(j + 1, s1)), Vector2(x0, line.call(j + 1, s0)), M.FLAT, c, c2)
	if k % 6 == 1:
		var p := o + u * (w * 0.55) + n * 0.04 + Vector3(0, y0 + h * 0.80, 0)
		for i in 14:
			var a0 := TAU * float(i) / 14.0
			var a1 := TAU * float(i + 1) / 14.0
			g.slab(p, p + (u * cos(a0) + Vector3.UP * sin(a0)) * 0.85, p + (u * cos(a1) + Vector3.UP * sin(a1)) * 0.85, p, n, M.FLAT, Color(1.0, 0.72, 0.42) if not spring else Color(1.0, 0.96, 0.80))


## 石阶：34 级 12 厘米，中线就是脚下的直坡；两旁种植槽和碰撞同高，上口一块「道玄坂」横匾
static func _stairs(g: RefCounted, kit: RefCounted, st: Array) -> void:
	var s: float = st[0]
	var lo: float = st[1]
	var up: float = st[2]
	var cx: float = Patch.STAIR.x
	var z0 := 496.0 if s < 0.0 else 704.0
	var d := Vector3(0, 0, -s)                 # 往坡里走的方向
	var n := -d
	var u := (-n).cross(Vector3.UP)
	var c := Color(0.97, 0.95, 0.92)
	var left := Vector3(cx, 0, z0) - u * 2.0
	var tread := func(a: float, b: float, y: float) -> void:
		var p := left + d * a + Vector3(0, y, 0)
		var q := left + d * b + Vector3(0, y, 0)
		g.slab(p, p + u * 4.0, q + u * 4.0, q, Vector3.UP, M.PAVER, c)
	tread.call(0.0, 1.0, lo + 0.06)
	var cnt := 34
	var r := (up - lo) / float(cnt)
	for k in cnt:
		var y := lo + 0.03 + r * float(k + 1)
		var a := 1.0 + 8.5 * float(k) / float(cnt)
		g.face(left + d * a + Vector3(0, y - r - 0.02, 0), u, 4.0, r + 0.02, n, M.PAVER, Color(0.70, 0.70, 0.75))
		tread.call(a, a + 8.5 / float(cnt), y)
	tread.call(9.5, 10.0, up + 0.06)
	for e: float in [-1.0, 1.0]:
		var top: float = st[3] if cx + u.x * e * 2.0 < cx else st[4]
		var p := Vector3(cx, 0, z0) + u * (2.0 * e)
		# 口上 1.04 米是壁柱的侧面，往里才是边墙；边墙只到种植槽底，上面 0.75 米是槽自己的侧面
		var a := p + d * 1.04
		var b := p + d * 10.0
		var m := -u * e
		g.slab(a + Vector3(0, lo - 0.3, 0), b + Vector3(0, up - 0.3, 0), b + Vector3(0, top - 0.75, 0), a + Vector3(0, top - 0.75, 0), m, M.STONE, Color(0.90, 0.90, 0.94), WHITE)
		var bd := p + u * e
		g.box(bd + d * 5.52 + Vector3(0, top - 0.75, 0), Vector3(2.0, 0.75, 8.96), 0.0, M.CONCRETE, STONE, WHITE, M.GRASS, LEAF)
		var ra := p + m * 0.12
		g.beam(ra + d * 1.0 + Vector3(0, lo + 0.95, 0), ra + d * 9.5 + Vector3(0, up + 0.95, 0), 0.08, 0.08, M.FLAT, Color(0.94, 0.42, 0.36))
	# 横匾：跨在石阶口上，离地 3.5 米
	var bz := Vector3(cx, lo + 3.55, z0) + d * 0.5
	g.box(bz, Vector3(4.0, 0.95, 0.3), 0.0, M.FLAT, Color(0.18, 0.09, 0.26), Color(0.18, 0.09, 0.26), -2.0, Color(0, 0, 0, -1), true)
	for e: float in [-1.0, 1.0]:
		var nn := n * e
		var uu := (-nn).cross(Vector3.UP)
		g.sign_(bz + nn * 0.185 - uu * 1.8 + Vector3(0, 0.03, 0), uu, 3.6, 0.9, nn, 1, 7, Color(1, 1, 1, 0.4))

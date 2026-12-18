extends RefCounted
## 道玄坂·圆山町（CE-01 第二版）· 外观：一条向上的坡，坡顶广场立着圆筒形屏幕塔（地标，一路都看得见）；夜景、暖窗、霓虹招牌。
## 半坡北侧 Live House + 门前小广场，坡脚南侧露天停车场；坡的三面是石挡土墙。楼在 ce_house（主题 night）；
## 地形 / 碰撞 / 摆位在 ce_patch.gd「道玄坂」一段。霓虹只用细条，不做大块发白的灯箱。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")
const Patch := preload("res://scripts/city_ext/ce_patch.gd")
const Zones := preload("res://scripts/city_ext/ce_zones.gd")

const WHITE := Color(0.92, 0.92, 0.96)
const DARK := Color(0.16, 0.17, 0.26)
const GREY := Color(0.52, 0.54, 0.64)
const N_PINK := Color(1.0, 0.30, 0.56, 0.0)
const N_CYAN := Color(0.24, 0.84, 1.0, 0.0)
const N_WARM := Color(1.0, 0.72, 0.36, 0.0)
const N_VIO := Color(0.62, 0.40, 1.0, 0.0)
const GLOW := 1.15


static func build(root: Node3D, kit: RefCounted, z: Dictionary, info: Dictionary) -> void:
	_ground(root, kit, Zones.site(z))
	await kit.step("道玄坂地面")
	await kit.houses(root, info["lots"], "night", GLOW, "DogenHouse", Vector2(-708.0, 600.0))
	var t := M.new()
	_drum(t, kit.at(Patch.DRUM.x + 12.0, Patch.DRUM.y) - Vector3(12.0, 0, 0))
	_live(t, kit, info["live"])
	_gate(t, kit.at(-613.0, Patch.DZ))
	kit.node(root, t, "DogenLandmark", GLOW)
	await kit.step("道玄坂地标")
	_dress(root, kit, info, Zones.site(z))


static func _ground(root: Node3D, kit: RefCounted, r: Rect2) -> void:
	var dz0 := Patch.DZ
	var g := M.new()
	var walk := Color(0.82, 0.82, 0.90)
	g.ground(r, 2.0, 0.06, kit.h_fn, func(x: float, zz: float) -> Array:
		var dz := absf(zz - dz0)
		# 坡顶广场：圆形铺装
		if x < -744.0 and dz < 30.0:
			var q := Vector2(x, zz).distance_to(Patch.DRUM)
			if x > -746.0 or dz > 28.0:
				return [M.PAVER, Color(0.62, 0.62, 0.74)]
			return [M.PAVER, Color(0.90, 0.88, 0.94)] if int(q / 6.0) % 2 == 0 else [M.PAVER, Color(0.72, 0.70, 0.82)]
		if dz < 6.0:
			return [M.ASPHALT, Color(0.92, 0.92, 1.0)]
		if dz < 9.0:
			return [M.HERRING, Color(0.86, 0.70, 0.74)]
		# 横街（x = -668、-740）和后巷（z = 544、656）
		if absf(x + 668.0) < 4.0 or (absf(x + 740.0) < 4.0):
			return [M.ASPHALT, Color(0.86, 0.86, 0.96)] if absf(x + 668.0) < 2.0 or absf(x + 740.0) < 2.0 else [M.PAVER, walk]
		if absf(zz - 544.0) < 4.0 or absf(zz - 656.0) < 4.0:
			return [M.HERRING, Color(0.72, 0.64, 0.76)]
		# Live House 门前小广场
		if x > -708.0 and x < -672.0 and zz > 548.0 and zz < 591.0:
			return [M.PAVER, Color(0.84, 0.82, 0.92)] if (int(floor((x + 2000.0) / 4.0)) + int(floor(zz / 4.0))) % 2 == 0 else [M.PAVER, Color(0.66, 0.64, 0.78)]
		# 停车场
		if x > -642.0 and zz > 609.0 and zz < 652.0:
			return [M.ASPHALT, Color(0.80, 0.80, 0.92)]
		return [M.CONCRETE, Color(0.74, 0.74, 0.84)])
	# 路面线：中线虚线、两条横街口的斑马线、停车位
	var x := -618.0
	while x > -742.0:
		if absf(x + 668.0) > 8.0 and absf(x + 740.0) > 6.0:
			g.decal(Rect2(x - 3.0, dz0 - 0.12, 3.0, 0.24), 0.10, kit.h_fn, M.FLAT, WHITE, 1.5)
		x -= 7.0
	for cx: float in [-622.0, -661.0, -675.0, -733.0]:
		for k in 6:
			g.decal(Rect2(cx - 1.6, dz0 - 5.6 + 2.0 * float(k), 3.2, 1.0), 0.10, kit.h_fn, M.FLAT, WHITE, 1.6)
	for zb: float in [615.0, 637.0]:
		for k in 6:
			g.decal(Rect2(-641.0 + 6.4 * float(k) - 0.1, zb, 0.2, 6.0), 0.10, kit.h_fn, M.FLAT, WHITE, 2.0)
	# 坡顶广场：屏幕塔脚下两圈细灯带
	var c: Vector3 = kit.at(Patch.DRUM.x + 12.0, Patch.DRUM.y, 0.11) - Vector3(12.0, 0, 0)
	g.ring(c, 12.0, 12.25, M.FLAT, N_CYAN, 48)
	g.ring(c, 18.0, 18.2, M.FLAT, N_VIO, 60)
	kit.node(root, g, "DogenGround", GLOW, false)


## 圆筒屏幕塔（原创造型）：石座 + 落地玻璃大厅 + 一整圈弧形大屏（四张海报轮着贴）+ 窗带 + 顶上三圈错开的灯环
static func _drum(g: RefCounted, p: Vector3) -> void:
	var rr := Patch.DRUM_R
	var sg := 32
	g.prism(p - Vector3(0, 1.0, 0), sg, rr + 0.8, rr + 0.8, 1.8, M.STONE, GREY, WHITE, true, true)
	g.prism(p + Vector3(0, 0.8, 0), sg, rr - 0.6, rr - 0.6, 6.4, M.FLAT, DARK, DARK, false, true)
	g.prism(p + Vector3(0, 0.8, 0), sg, rr - 1.2, rr - 1.2, 39.0, M.FLAT, DARK, Color(0.26, 0.26, 0.42), true, true)
	for i in sg:
		var a0 := TAU * float(i) / float(sg)
		var a1 := TAU * float(i + 1) / float(sg)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var n := (d0 + d1).normalized()
		var up := Vector3.UP
		# 大厅玻璃（每段一片）
		var q0 := p + d1 * (rr - 0.5)
		var q1 := p + d0 * (rr - 0.5)
		g.quad(q0 + up * 1.0, q1 + up * 1.0, q1 + up * 6.8, q0 + up * 6.8, n, M.CAFE, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Color(1.0, 0.86, 0.64, 0.25), Color(1.0, 0.86, 0.64, 0.25))
		# 弧形大屏：8 段一张海报
		var k := i / 8
		var t0 := float(i % 8) / 8.0
		var t1 := t0 + 0.125
		for row in 2:
			var id := 8 + (k * 3 + row * 5 + 1) % 8
			var ox := float(id % 8) / 8.0
			var oy := 0.75 + float(id / 8) / 8.0
			var y0 := 9.0 + float(row) * 13.4
			var s0 := p + d1 * (rr + 0.3)
			var s1 := p + d0 * (rr + 0.3)
			# 从外面看右手边 = 角度变小的那边
			var ua := ox + 0.002 + (1.0 - t1) * 0.121
			var ub := ox + 0.002 + (1.0 - t0) * 0.121
			var sc := Color(1, 1, 1, 0.25)
			g.quad(s0 + up * y0, s1 + up * y0, s1 + up * (y0 + 12.6), s0 + up * (y0 + 12.6), n, M.SIGN, Vector2(ua, oy + 0.123), Vector2(ub, oy + 0.123), Vector2(ub, oy + 0.002), Vector2(ua, oy + 0.002), sc, sc)
		# 窗带
		g.quad(p + d1 * (rr - 0.9) + up * 35.6, p + d0 * (rr - 0.9) + up * 35.6, p + d0 * (rr - 0.9) + up * 39.0, p + d1 * (rr - 0.9) + up * 39.0, n, M.WIN_OFFICE, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Color(1.0, 0.84, 0.58, 0.2), Color(1.0, 0.84, 0.58, 0.2))
	for e: Array in [[7.2, 0.9, 1.4, GREY], [21.7, 0.6, 0.6, DARK], [35.1, 0.6, 0.9, GREY], [39.2, 0.9, 0.6, GREY]]:
		g.prism(p + Vector3(0, e[0], 0), sg, rr + float(e[2]), rr + float(e[2]), e[1], M.FLAT, M.dim(e[3], 0.8), e[3], true, true)
	for e: Array in [[8.15, 1.45, N_CYAN], [35.75, 0.95, N_PINK]]:
		g.prism(p + Vector3(0, e[0], 0), sg, rr + float(e[1]), rr + float(e[1]), 0.22, M.FLAT, e[2], e[2], false, true)
	# 顶上三圈错开的环 + 细桅杆
	for k in 3:
		var y := 43.0 + 3.0 * float(k)
		var r2 := rr - 1.0 - 2.2 * float(k)
		var tilt := Basis(Vector3(1, 0, 0.4).normalized(), 0.16 * (1.0 if k % 2 == 0 else -1.0))
		for i in sg:
			var a0 := TAU * float(i) / float(sg)
			var a1 := TAU * float(i + 1) / float(sg)
			g.beam(p + Vector3(0, y, 0) + tilt * Vector3(cos(a0), 0, sin(a0)) * r2, p + Vector3(0, y, 0) + tilt * Vector3(cos(a1), 0, sin(a1)) * r2, 0.32, 0.32, M.FLAT, [N_CYAN, N_VIO, N_PINK][k])
	g.prism(p + Vector3(0, 39.8, 0), 8, 0.45, 0.15, 15.0, M.FLAT, GREY, WHITE, true, true)


## Live House：黑砖盒子 + 大招牌 + 海报墙 + 门口灯泡檐 + 屋顶桁架射灯
static func _live(g: RefCounted, kit: RefCounted, r: Rect2) -> void:
	var y0: float = kit.h_fn.call(r.end.x - 1.0, r.end.y - 1.0)
	var y1: float = kit.h_fn.call(r.position.x + 1.0, r.position.y + 1.0)
	var lo := minf(y0, y1)
	var hi := maxf(y0, y1)
	var h := 17.0
	var c := Vector3(r.get_center().x, lo - 0.5, r.get_center().y)
	var wall := Color(0.44, 0.40, 0.54)
	g.box(c, Vector3(r.size.x, hi - lo + h + 0.5, r.size.y), 0.0, M.BRICK, M.dim(wall, 0.8), wall, M.CONCRETE, GREY)
	g.box(c + Vector3(0, hi - lo + h + 0.4, 0), Vector3(r.size.x + 0.6, 0.9, r.size.y + 0.6), 0.0, M.FLAT, DARK)
	# 东面（对着小广场）
	var n := Vector3(1, 0, 0)
	var u := Vector3(0, 0, -1)
	var o := Vector3(r.end.x, lo, r.end.y)
	var w := r.size.y
	g.pane(o + n * 0.06 + u * 10.0 + Vector3(0, 0.2, 0), u, 15.0, 3.4, n, M.CAFE, Color(1.0, 0.80, 0.60, 0.1), 4.0)
	var can := c + Vector3(r.size.x * 0.5 + 1.6, 4.4, 0)
	g.box(can, Vector3(3.2, 0.9, 18.0), 0.0, M.FLAT, DARK, DARK, -2.0, Color(0, 0, 0, -1), true)
	for k in 18:
		g.blob(can + Vector3(1.66, 0.45, -8.5 + float(k)), Vector3(0.16, 0.16, 0.16), N_WARM, N_WARM, 6, 4)
	var so := o + n * 0.5 + u * ((w - 24.0) * 0.5) + Vector3(0, 8.6, 0)
	g.box(Vector3(so.x - 0.2, so.y - 0.3, c.z), Vector3(0.5, 6.6, 24.8), 0.0, M.FLAT, DARK)
	g.sign_(so + n * 0.08, u, 24.0, 6.0, n, 1, 8, Color(1, 1, 1, 0.1))
	_frame(g, so + n * 0.2 - u * 0.2 - Vector3(0, 0.2, 0), u, 24.4, 6.4, N_PINK)
	for k in 3:
		for e: float in [1.2, w - 6.0]:
			if k < 2:
				var po := o + n * 0.1 + u * e + Vector3(0, 0.8 + 3.9 * float(k), 0)
				g.sign_(po, u, 3.5, 3.5, n, 2, 8 + (k * 2 + int(e) % 5) % 8, Color(1, 1, 1, 0.45))
	# 南面（对着主路）：竖招牌 + 一排海报
	var n2 := Vector3(0, 0, 1)
	var u2 := Vector3(1, 0, 0)
	var o2 := Vector3(r.position.x, hi, r.end.y)
	for k in 4:
		g.sign_(o2 + n2 * 0.1 + u2 * (1.6 + 6.6 * float(k)) + Vector3(0, 1.6, 0), u2, 5.0, 5.0, n2, 2, 8 + (k * 3) % 8, Color(1, 1, 1, 0.4))
	g.sign_(o2 + n2 * 0.1 + u2 * 4.0 + Vector3(0, 8.4, 0), u2, 20.0, 5.0, n2, 1, 8, Color(1, 1, 1, 0.1))
	_frame(g, o2 + n2 * 0.2 + u2 * 3.8 + Vector3(0, 8.2, 0), u2, 20.4, 5.4, N_CYAN)
	# 屋顶桁架
	var ty := c + Vector3(0, hi - lo + h + 1.2, 0)
	for s: float in [-1.0, 1.0]:
		g.beam(ty + Vector3(8.0, 4.0, s * 14.0), ty + Vector3(8.0, 0, s * 14.0), 0.5, 0.5, M.FLAT, GREY)
	g.beam(ty + Vector3(8.0, 4.0, -14.5), ty + Vector3(8.0, 4.0, 14.5), 0.5, 0.5, M.FLAT, GREY)
	g.beam(ty + Vector3(8.0, 3.0, -14.5), ty + Vector3(8.0, 3.0, 14.5), 0.3, 0.3, M.FLAT, GREY)
	for k in 7:
		var q := ty + Vector3(8.2, 2.6, -12.0 + 4.0 * float(k))
		g.prism(q - Vector3(0, 0.5, 0), 8, 0.45, 0.3, 0.8, M.FLAT, [N_PINK, N_CYAN, N_WARM][k % 3], DARK, true, true)


## 一圈细霓虹边
static func _frame(g: RefCounted, o: Vector3, u: Vector3, w: float, h: float, c: Color) -> void:
	var up := Vector3(0, h, 0)
	for e: Array in [[o, o + u * w], [o + up, o + u * w + up], [o, o + up], [o + u * w, o + u * w + up]]:
		g.beam(e[0], e[1], 0.14, 0.14, M.FLAT, c)


## 坡脚牌楼「道玄坂」：跨在人行道外侧的两根方柱 + 双面招牌 + 细灯边
static func _gate(g: RefCounted, p: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		g.box(p + Vector3(0, -0.6, s * 9.0), Vector3(1.4, 2.0, 1.4), 0.0, M.STONE, GREY, WHITE)
		g.box(p + Vector3(0, 1.4, s * 9.0), Vector3(0.9, 8.6, 0.9), 0.0, M.FLAT, Color(0.50, 0.16, 0.22), Color(0.72, 0.22, 0.26))
		for e: float in [-0.48, 0.48]:
			g.beam(p + Vector3(e, 1.6, s * 8.5), p + Vector3(e, 9.8, s * 8.5), 0.1, 0.1, M.FLAT, N_WARM)
	g.box(p + Vector3(0, 8.3, 0), Vector3(0.9, 4.2, 15.8), 0.0, M.FLAT, DARK)
	g.box(p + Vector3(0, 12.4, 0), Vector3(2.0, 0.45, 20.4), 0.0, M.FLAT, Color(0.50, 0.16, 0.22), Color(0.72, 0.22, 0.26))
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var u := (-n).cross(Vector3.UP)
		g.sign_(p + n * 0.48 - u * 7.4 + Vector3(0, 8.55, 0), u, 14.8, 3.7, n, 1, 7, Color(1, 1, 1, 0.1))
		_frame(g, p + n * 0.56 - u * 7.7 + Vector3(0, 8.4, 0), u, 15.4, 4.0, N_PINK)


static func _dress(root: Node3D, kit: RefCounted, info: Dictionary, r: Rect2) -> void:
	var o := M.new()
	var dz0 := Patch.DZ
	# 挡土墙：北 / 南 / 西三面，8 米一段跟着坡走，顶上一道栏杆
	for s: float in [-1.0, 1.0]:
		var zz := r.position.y + 0.5 if s < 0.0 else r.end.y - 0.5
		var x := r.position.x
		while x < -624.0:
			_wall(o, kit, Vector2(x, zz), Vector2(x + 8.0, zz), Vector2(0, s))
			x += 8.0
	var z2 := r.position.y
	while z2 < r.end.y - 0.1:
		_wall(o, kit, Vector2(r.position.x + 0.5, z2), Vector2(r.position.x + 0.5, z2 + 8.0), Vector2(-1, 0))
		z2 += 8.0
	# 主路两侧：电线杆 + 电线、灯笼串、贩卖机
	var prev := {}
	for k in 6:
		var px := -630.0 - 21.0 * float(k)
		for s: float in [-1.0, 1.0]:
			var p: Vector3 = kit.at(px, dz0 + s * 8.4)
			if (k + (0 if s > 0.0 else 1)) % 2 == 0:
				kit.pole(o, p, 10.5, GREY)
				if prev.has(s):
					var q: Vector3 = prev[s]
					for j in 3:
						kit.swag(o, q + Vector3(0, 9.7 - 0.45 * float(j), 0.5 * float(j - 1)), p + Vector3(0, 9.7 - 0.45 * float(j), 0.5 * float(j - 1)), 1.1, 6, DARK)
				prev[s] = p
			else:
				_lamp(o, p, -s)
				kit.vending(o, kit.at(px - 3.0, dz0 + s * 8.5, 0.06), 0.0 if s < 0.0 else PI, [Color(0.72, 0.18, 0.24), Color(0.22, 0.34, 0.66), WHITE][k % 3])
	var hang := func(gg: RefCounted, q: Vector3, i: int, _d: Vector3) -> void:
		kit.lantern(gg, q - Vector3(0, 0.4, 0), Color(1.0, 0.36, 0.22, 0.15) if i % 2 == 0 else Color(1.0, 0.80, 0.52, 0.15), 0.3)
	for k in 5:
		var px2 := -640.0 - 20.0 * float(k)
		if absf(px2 + 668.0) > 6.0:
			kit.swag(o, kit.at(px2, dz0 - 9.0, 8.4), kit.at(px2 - 4.0, dz0 + 9.0, 8.4), 0.9, 10, DARK, hang)
	# 后巷：墙上拉灯泡串
	for zb: float in [544.0, 656.0]:
		for k in 7:
			var px3 := -634.0 - 26.0 * float(k)
			kit.swag(o, kit.at(px3, zb - 4.0, 5.6), kit.at(px3 - 8.0, zb + 4.0, 5.6), 0.6, 8, DARK, func(gg: RefCounted, q: Vector3, _i: int, _d: Vector3) -> void:
				gg.blob(q - Vector3(0, 0.16, 0), Vector3(0.13, 0.16, 0.13), N_WARM, N_WARM, 6, 4))
	# 停车场的车
	var cc: Array[Color] = [Color(0.80, 0.24, 0.28), Color(0.88, 0.88, 0.92), Color(0.24, 0.40, 0.70), Color(0.94, 0.72, 0.26), Color(0.34, 0.36, 0.46), Color(0.50, 0.72, 0.70)]
	for e: Array in info["cars"]:
		var cp: Vector2 = e[0]
		_car(o, kit.at(cp.x, cp.y, 0.06), cc[int(e[1]) % 6])
	for tr: Array in info["trees"]:
		var tp: Vector2 = tr[0]
		kit.planter(o, kit.at(tp.x, tp.y), 3.0, GREY)
		kit.tree(o, kit.at(tp.x, tp.y), int(tr[1]), float(tr[2]), 0.92)
	# 坡顶广场：屋台两辆 + 长椅；小广场：屋台一辆
	kit.stall(o, kit.at(-764.0, 620.0, 0.05), PI, Color(0.80, 0.22, 0.24), 9, 1.0)
	kit.stall(o, kit.at(-764.0, 580.0, 0.05), 0.0, Color(0.20, 0.32, 0.62), 10, 1.0)
	kit.stall(o, kit.at(-676.5, 560.0, 0.05), -PI * 0.5, Color(0.90, 0.60, 0.22), 11, 1.0)
	for e: Array in [[-784.0, 614.0], [-784.0, 586.0]]:
		kit.bench(o, kit.at(e[0], e[1], 0.06), PI * 0.5)
	for e: Array in [[-748.0, 610.0], [-748.0, 590.0], [-790.0, 626.0], [-790.0, 574.0]]:
		_lamp(o, kit.at(e[0], e[1]), 0.6)
	kit.node(root, o, "DogenDress", GLOW)


static func _wall(g: RefCounted, kit: RefCounted, a: Vector2, b: Vector2, out: Vector2) -> void:
	var inn := -out * 1.2
	var ya: float = kit.h_fn.call(a.x + inn.x, clampf(a.y + inn.y, 497.6, 702.4))
	var yb: float = kit.h_fn.call(b.x + inn.x, clampf(b.y + inn.y, 497.6, 702.4))
	var lo: float = minf(float(kit.h_fn.call(a.x + out.x * 2.0, a.y + out.y * 2.0)), float(kit.h_fn.call(b.x + out.x * 2.0, b.y + out.y * 2.0))) - 0.5
	var n := Vector3(out.x, 0, out.y)
	var t := maxf(ya, yb) + 0.5
	if t - lo < 1.0:
		return
	var pa := Vector3(a.x, lo, a.y) + n * 0.5
	var pb := Vector3(b.x, lo, b.y) + n * 0.5
	var u := (-n).cross(Vector3.UP)
	var o := pa if (pb - pa).dot(u) > 0.0 else pb
	g.face(o, u, pa.distance_to(pb), t - lo, n, M.STONE, Color(0.60, 0.60, 0.70), Color(0.82, 0.82, 0.90))
	g.face(o + u * pa.distance_to(pb) - n, -u, pa.distance_to(pb), t - lo, -n, M.CONCRETE, Color(0.72, 0.72, 0.82))
	var cc := Vector3((a.x + b.x) * 0.5, t, (a.y + b.y) * 0.5)
	g.box(cc, Vector3(absf(b.x - a.x) + 1.2, 0.25, absf(b.y - a.y) + 1.2), 0.0, M.CONCRETE, WHITE)
	var ra := Vector3(a.x, t + 1.1, a.y)
	var rb := Vector3(b.x, t + 1.1, b.y)
	g.beam(ra, rb, 0.1, 0.1, M.FLAT, GREY)
	g.beam(ra - Vector3(0, 0.5, 0), rb - Vector3(0, 0.5, 0), 0.07, 0.07, M.FLAT, GREY)
	for k in 4:
		var q := ra.lerp(rb, float(k) / 4.0)
		g.beam(q - Vector3(0, 1.0, 0), q, 0.08, 0.08, M.FLAT, GREY)


static func _lamp(g: RefCounted, p: Vector3, s: float) -> void:
	g.prism(p, 8, 0.11, 0.09, 5.4, M.FLAT, DARK, DARK, true, true)
	var h := p + Vector3(0, 5.3, s * 1.3)
	g.lamps.append(h)
	g.beam(p + Vector3(0, 5.3, 0), h, 0.09, 0.09, M.FLAT, DARK)
	g.box(h - Vector3(0, 0.16, 0), Vector3(0.36, 0.16, 0.9), 0.0, M.FLAT, N_WARM, DARK, -2.0, Color(0, 0, 0, -1), true)


## 小轿车（头朝 -z，4 × 1.8 米）
static func _car(g: RefCounted, p: Vector3, c: Color) -> void:
	for sx: float in [-0.8, 0.8]:
		for sz: float in [-1.25, 1.25]:
			g.box(p + Vector3(sx, 0.02, sz), Vector3(0.24, 0.62, 0.64), 0.0, M.FLAT, Color(0.10, 0.10, 0.15))
	g.box(p + Vector3(0, 0.3, 0), Vector3(1.8, 0.62, 4.2), 0.0, M.FLAT, M.dim(c, 0.84), c, -2.0, Color(0, 0, 0, -1), true)
	# 车厢：上窄下宽
	var b := p + Vector3(0, 0.92, 0.2)
	var v: Array[Vector3] = [Vector3(-0.82, 0, -1.2), Vector3(0.82, 0, -1.2), Vector3(0.82, 0, 1.35), Vector3(-0.82, 0, 1.35), Vector3(-0.66, 0.6, -0.6), Vector3(0.66, 0.6, -0.6), Vector3(0.66, 0.6, 1.0), Vector3(-0.66, 0.6, 1.0)]
	var gl := Color(0.22, 0.28, 0.42)
	for e: Array in [[0, 1, 5, 4, Vector3(0, 0.6, -1)], [1, 2, 6, 5, Vector3(1, 0.3, 0)], [2, 3, 7, 6, Vector3(0, 0.4, 1)], [3, 0, 4, 7, Vector3(-1, 0.3, 0)]]:
		g.slab(b + v[e[0]], b + v[e[1]], b + v[e[2]], b + v[e[3]], (e[4] as Vector3).normalized(), M.FLAT, gl, M.dim(gl, 1.5))
	g.box(b + Vector3(0, 0.58, 0.2), Vector3(1.36, 0.1, 1.66), 0.0, M.FLAT, c)
	for s: float in [-0.6, 0.6]:
		g.box(p + Vector3(s, 0.58, -2.1), Vector3(0.36, 0.18, 0.06), 0.0, M.FLAT, Color(1.0, 0.95, 0.80, 0.5))
		g.box(p + Vector3(s, 0.62, 2.1), Vector3(0.36, 0.14, 0.06), 0.0, M.FLAT, Color(1.0, 0.20, 0.20, 0.5))

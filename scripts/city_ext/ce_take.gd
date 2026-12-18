extends RefCounted
## 竹下通（CE-01 第二版）· 外观：南口拱门 → 16 米主街 → 中央广场 → 正对主街的扭蛋塔（地标）→ 塔两侧的街 → 北边林荫大道。
## 白天、中性墙面 + 跳色招牌。楼在 ce_house（主题 pop）；地形 / 碰撞 / 摆位在 ce_patch.gd「竹下通」一段。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")
const Patch := preload("res://scripts/city_ext/ce_patch.gd")
const Zones := preload("res://scripts/city_ext/ce_zones.gd")

const WHITE := Color(0.99, 0.98, 0.96)
const PINK := Color(1.0, 0.56, 0.68)
const TEAL := Color(0.22, 0.68, 0.66)
const YEL := Color(1.0, 0.80, 0.28)
const BLUE := Color(0.30, 0.52, 0.92)
const RED := Color(0.94, 0.28, 0.32)
const DARK := Color(0.28, 0.30, 0.40)
const FLAG: Array[Color] = [PINK, YEL, TEAL, BLUE, WHITE]
const GLOW := 0.35


static func build(root: Node3D, kit: RefCounted, z: Dictionary, info: Dictionary) -> void:
	var tx := Patch.TX
	_ground(root, kit, Zones.site(z))
	await kit.step("竹下通地面")
	await kit.houses(root, info["lots"], "pop", GLOW, "TakeHouse", Vector2(tx, -596.0))
	var t := M.new()
	_gacha(t, kit.at(Patch.GACHA.x, Patch.GACHA.y))
	_arch(t, kit.at(tx, -497.5))
	kit.node(root, t, "TakeLandmark", GLOW)
	await kit.step("竹下通地标")
	_dress(root, kit, info)


static func _ground(root: Node3D, kit: RefCounted, r: Rect2) -> void:
	var tx := Patch.TX
	var g := M.new()
	g.ground(r, 2.0, 0.06, kit.h_fn, func(x: float, zz: float) -> Array:
		var dx := absf(x - tx)
		# 主街：人字砖 + 两边浅色石条
		if dx < 8.0 and zz > -580.0:
			return [M.HERRING, Color(1.0, 0.82, 0.76)] if dx < 6.0 else [M.PAVER, Color(0.90, 0.88, 0.90)]
		# 中央广场：大格子
		if dx < 68.0 and zz > -632.0 and zz < -580.0:
			if dx > 66.0 or zz < -630.0 or zz > -582.0:
				return [M.PAVER, Color(0.80, 0.80, 0.86)]
			return [M.PAVER, Color(1.0, 0.98, 0.96)] if (int(floor((x + 2000.0) / 8.0)) + int(floor((zz + 2000.0) / 8.0))) % 2 == 0 else [M.PAVER, Color(0.96, 0.88, 0.86)]
		# 塔周围和塔两侧的街
		if dx < 27.0 and zz <= -632.0 and zz > -690.0:
			return [M.HERRING, Color(0.98, 0.90, 0.84)]
		# 北边林荫大道
		if zz <= -690.0:
			return [M.ASPHALT, Color(1, 1, 1)] if absf(zz + 694.0) < 2.0 else [M.PAVER, Color(0.94, 0.93, 0.92)]
		# 小巷
		if dx >= 68.0 and dx <= 76.0:
			return [M.ASPHALT, Color(1.10, 1.08, 1.10)] if dx > 70.0 and dx < 74.0 else [M.PAVER, Color(0.90, 0.90, 0.92)]
		if zz > -614.0 and zz < -598.0 and dx > 76.0:
			return [M.PAVER, Color(0.95, 0.92, 0.90)]
		return [M.CONCRETE, Color(0.98, 0.97, 0.98)])
	# 主街中线：一串浅色圆点指路，广场上一个大圆靶，塔下一圈彩环
	for k in 10:
		g.ring(kit.at(tx, -506.0 - 8.0 * float(k), 0.09), 0.0, 1.1, M.FLAT, FLAG[k % 4].lerp(WHITE, 0.25), 18)
	var c: Vector3 = kit.at(tx, -606.0, 0.09)
	for e: Array in [[0.0, 3.0, PINK], [4.0, 5.0, WHITE], [6.0, 7.2, YEL], [9.0, 9.8, TEAL]]:
		g.ring(c, e[0], e[1], M.PAVER, (e[2] as Color).lerp(WHITE, 0.2), 40)
	var gc: Vector3 = kit.at(Patch.GACHA.x, Patch.GACHA.y, 0.09)
	for i in 24:
		g.ring(gc, 10.2, 11.6, M.FLAT, FLAG[i % 4].lerp(WHITE, 0.2), 2, TAU * float(i) / 24.0, TAU * float(i + 1) / 24.0)
	# 南北两头的斑马线
	for k in 8:
		g.decal(Rect2(tx - 7.6 + 2.0 * float(k), -497.0 + 0.2, 1.0, 0.8), 0.1, kit.h_fn, M.FLAT, WHITE)
	kit.node(root, g, "TakeGround", GLOW, false)


## 扭蛋塔（原创地标）：红机身 + 大旋钮 + 出货口 + 一球彩色扭蛋 + 白圈「玻璃罩」骨架 + 帽子
static func _gacha(g: RefCounted, p: Vector3) -> void:
	# 机座 12 × 12（和碰撞一样大）
	g.box(p, Vector3(12.4, 0.8, 12.4), 0.0, M.CONCRETE, WHITE)
	g.box(p + Vector3(0, 0.8, 0), Vector3(11.4, 6.6, 11.4), 0.0, M.FLAT, M.dim(RED, 0.86), RED)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			g.prism(p + Vector3(sx * 5.6, 0.4, sz * 5.6), 10, 0.65, 0.65, 7.2, M.FLAT, WHITE, WHITE, true, true)
	var ns: Array[Vector3] = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	for n: Vector3 in ns:
		var u := (-n).cross(Vector3.UP)
		var f := p + n * 5.72
		# 面板 + 出货口 + 旋钮 + 招牌
		g.face(f - u * 4.2 + Vector3(0, 1.4, 0), u, 8.4, 4.2, n, M.FLAT, Color(1.0, 0.95, 0.88))
		g.face(f - u * 3.4 + n * 0.04 + Vector3(0, 1.9, 0), u, 2.8, 2.4, n, M.FLAT, DARK)
		g.face(f - u * 3.2 + n * 0.08 + Vector3(0, 2.0, 0), u, 2.4, 1.1, n, M.METAL, Color(0.70, 0.74, 0.84))
		var kc := f + u * 1.8 + Vector3(0, 3.4, 0)
		for i in 24:
			var a0 := TAU * float(i) / 24.0
			var a1 := TAU * float(i + 1) / 24.0
			var d0 := u * cos(a0) + Vector3.UP * sin(a0)
			var d1 := u * cos(a1) + Vector3.UP * sin(a1)
			g.slab(kc + n * 0.3, kc + n * 0.3 + d0 * 1.7, kc + n * 0.3 + d1 * 1.7, kc + n * 0.3, n, M.FLAT, YEL)
			g.slab(kc + d0 * 1.7, kc + d1 * 1.7, kc + d1 * 1.7 + n * 0.3, kc + d0 * 1.7 + n * 0.3, d0, M.FLAT, M.dim(YEL, 0.8))
		var bh := (u + Vector3.UP * 0.5).normalized()
		g.beam(kc - bh * 1.4 + n * 0.6, kc + bh * 1.4 + n * 0.6, 0.7, 0.7, M.FLAT, WHITE)
		g.sign_(f - u * 3.4 + n * 0.12 + Vector3(0, 5.75, 0), u, 6.8, 1.6, n, 1, 12, Color(1, 1, 1, 0.5))
	# 托盘
	g.prism(p + Vector3(0, 7.4, 0), 32, 6.6, 7.2, 0.9, M.FLAT, WHITE, WHITE, true, true)
	g.prism(p + Vector3(0, 8.3, 0), 32, 6.4, 6.0, 0.8, M.FLAT, M.dim(RED, 0.9), RED, true, true)
	# 扭蛋：半球两色的小球挤满一个球面 + 里面一个底色球
	var c := p + Vector3(0, 14.6, 0)
	g.blob(c, Vector3(5.2, 5.2, 5.2), Color(0.52, 0.62, 0.84), Color(0.82, 0.90, 1.0), 14, 9)
	var cols: Array[Color] = [PINK, YEL, TEAL, BLUE, RED, Color(0.66, 0.50, 0.92), Color(1.0, 0.62, 0.30)]
	var n := 64
	for i in n:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(n)
		var rr := sqrt(1.0 - y * y)
		var th := PI * (1.0 + sqrt(5.0)) * float(i)
		var d := Vector3(cos(th) * rr, y, sin(th) * rr)
		if y < -0.86:
			continue
		var col := cols[(i * 5 + i / 7) % cols.size()]
		g.blob(c + d * 5.3, Vector3.ONE * 1.28, WHITE if i % 2 == 0 else M.dim(col, 0.8), col, 9, 7)
	# 罩子骨架：六道经线 + 赤道圈
	for k in 6:
		var a := TAU * float(k) / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		for j in 10:
			var t0 := lerpf(-1.15, 1.35, float(j) / 10.0)
			var t1 := lerpf(-1.15, 1.35, float(j + 1) / 10.0)
			g.beam(c + (d * cos(t0) + Vector3.UP * sin(t0)) * 7.1, c + (d * cos(t1) + Vector3.UP * sin(t1)) * 7.1, 0.3, 0.3, M.FLAT, WHITE)
	for i in 32:
		var a0 := TAU * float(i) / 32.0
		var a1 := TAU * float(i + 1) / 32.0
		g.beam(c + Vector3(cos(a0), 0, sin(a0)) * 7.1, c + Vector3(cos(a1), 0, sin(a1)) * 7.1, 0.3, 0.45, M.FLAT, WHITE)
	# 帽子 + 顶上一颗星
	g.prism(c + Vector3(0, 6.3, 0), 28, 4.2, 3.6, 0.9, M.FLAT, WHITE, WHITE, true, true)
	g.prism(c + Vector3(0, 7.2, 0), 28, 3.6, 1.4, 1.8, M.FLAT, M.dim(RED, 0.9), RED, true, true)
	g.prism(c + Vector3(0, 9.0, 0), 12, 0.4, 0.3, 2.0, M.FLAT, WHITE, WHITE, true, true)
	var sc := c + Vector3(0, 13.0, 0)
	for k in 5:
		var a := PI * 0.5 + TAU * float(k) / 5.0
		var a2 := a + PI / 5.0
		var a3 := a - PI / 5.0
		var tip := sc + Vector3(cos(a), sin(a), 0) * 2.6
		var q0 := sc + Vector3(cos(a2), sin(a2), 0) * 1.15
		var q1 := sc + Vector3(cos(a3), sin(a3), 0) * 1.15
		for s: float in [-1.0, 1.0]:
			var m := sc + Vector3(0, 0, 0.7 * s)
			g.slab(m, q0, tip, m, (Vector3(cos(a + 0.5), sin(a + 0.5), 1.6 * s)).normalized(), M.FLAT, Color(1.0, 0.84, 0.30, 0.6))
			g.slab(m, q1, tip, m, (Vector3(cos(a - 0.5), sin(a - 0.5), 1.6 * s)).normalized(), M.FLAT, Color(1.0, 0.74, 0.22, 0.6))


## 南口拱门：两根糖果条柱子 + 弧形门头 + 两面「竹下通」招牌 + 气球
static func _arch(g: RefCounted, p: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		var b := p + Vector3(s * 9.0, 0, 0)
		g.box(b, Vector3(1.8, 0.9, 1.8), 0.0, M.CONCRETE, WHITE)
		for k in 8:
			g.prism(b + Vector3(0, 0.9 + float(k), 0), 12, 0.62, 0.62, 1.0, M.FLAT, PINK if k % 2 == 0 else WHITE, PINK if k % 2 == 0 else WHITE, true, true)
	var n := 14
	for i in n:
		var t0 := float(i) / float(n) * 2.0 - 1.0
		var t1 := float(i + 1) / float(n) * 2.0 - 1.0
		var a := p + Vector3(t0 * 10.2, 8.9 + 2.6 * (1.0 - t0 * t0), 0)
		var b := p + Vector3(t1 * 10.2, 8.9 + 2.6 * (1.0 - t1 * t1), 0)
		g.beam(a, b, 1.2, 0.9, M.FLAT, WHITE)
		g.beam(a + Vector3(0, 0.75, 0), b + Vector3(0, 0.75, 0), 0.9, 0.7, M.FLAT, [PINK, YEL, TEAL, BLUE][i % 4])
	g.box(p + Vector3(0, 7.6, 0), Vector3(12.8, 3.4, 0.9), 0.0, M.FLAT, WHITE)
	g.sign_(p + Vector3(-6.0, 7.8, 0.48), Vector3(1, 0, 0), 12.0, 3.0, Vector3(0, 0, 1), 1, 0, Color(1, 1, 1, 0.5))
	g.sign_(p + Vector3(6.0, 7.8, -0.48), Vector3(-1, 0, 0), 12.0, 3.0, Vector3(0, 0, -1), 1, 0, Color(1, 1, 1, 0.5))
	for s: float in [-1.0, 1.0]:
		for k in 7:
			var a := float(k) * 2.1
			g.blob(p + Vector3(s * 9.6 + cos(a) * 1.0, 10.0 + 0.55 * float(k % 4), sin(a) * 0.9), Vector3(0.8, 0.95, 0.8), M.dim(FLAG[k % 5], 0.86), FLAG[k % 5], 10, 7)


static func _dress(root: Node3D, kit: RefCounted, info: Dictionary) -> void:
	var tx := Patch.TX
	var o := M.new()
	# 主街上空的三角彩旗（离地 7 米以上）+ 路灯
	var flags := func(gg: RefCounted, q: Vector3, i: int, d: Vector3) -> void:
		var c := FLAG[i % 5]
		var nn := d.cross(Vector3.UP).normalized()
		for s: float in [-1.0, 1.0]:
			gg.slab(q - d * 0.42, q + d * 0.42, q - Vector3(0, 0.9, 0), q - Vector3(0, 0.9, 0), nn * s, M.FLAT, c)
	for k in 6:
		var zz := -509.0 - 13.0 * float(k)
		var a: Vector3 = kit.at(tx - 8.0, zz, 8.2)
		var b: Vector3 = kit.at(tx + 8.0, zz - (5.0 if k % 2 == 0 else -5.0), 8.2)
		kit.swag(o, a, b, 0.7, 14, DARK, flags)
	for k in 5:
		for s: float in [-1.0, 1.0]:
			_lamp(o, kit.at(tx + s * 7.2, -512.0 - 16.0 * float(k)), -s)
	# 广场：旗绳从四角灯柱拉到塔，长椅围着圆靶，花箱压边
	for sx: float in [-1.0, 1.0]:
		for sz: float in [0.0, 1.0]:
			var lp: Vector3 = kit.at(tx + sx * 34.0, -626.0 + sz * 40.0)
			_mast(o, lp)
			kit.swag(o, lp + Vector3(0, 9.6, 0), kit.at(tx + sx * 5.0, -638.5, 15.0), 1.6, 18, DARK, flags)
	for k in 8:
		var a := TAU * (float(k) + 0.5) / 8.0
		kit.bench(o, kit.at(tx + cos(a) * 14.0, -606.0 + sin(a) * 14.0, 0.06), PI * 0.5 - a)
	var pot: Array[Color] = [WHITE, Color(0.96, 0.70, 0.66), Color(0.66, 0.86, 0.84)]
	var i := 0
	for e: Array in [[-60.0, -628.0], [-48.0, -628.0], [48.0, -628.0], [60.0, -628.0], [-60.0, -584.0], [-28.0, -584.0], [28.0, -584.0], [60.0, -584.0]]:
		_flowers(o, kit.at(tx + float(e[0]), e[1], 0.05), pot[i % 3], i)
		i += 1
	for tr: Array in info["trees"]:
		var tp: Vector2 = tr[0]
		kit.planter(o, kit.at(tp.x, tp.y), 3.0, WHITE)
		kit.tree(o, kit.at(tp.x, tp.y), int(tr[1]), float(tr[2]))
	for k: Array in info["kiosks"]:
		var kp: Vector2 = k[0]
		_kiosk(o, kit, kit.at(kp.x, kp.y), int(k[1]))
	# 街边小东西：自动贩卖机 / 立牌 / 花盆，贴墙放，不占街心
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for k in 9:
		for s: float in [-1.0, 1.0]:
			var q: Vector3 = kit.at(tx + s * 7.35, -504.0 - 8.4 * float(k) - r.randf() * 2.0, 0.06)
			var yaw := -s * PI * 0.5
			match r.randi() % 4:
				0: kit.vending(o, q, yaw, [RED, WHITE, BLUE][r.randi() % 3])
				1: _board(o, q - Vector3(s * 0.5, 0, 0), yaw, r.randi() % 8)
				_: _pot(o, q, r)
	for k in 6:
		for s: float in [-1.0, 1.0]:
			var q2: Vector3 = kit.at(tx + s * 75.4, -506.0 - 14.0 * float(k), 0.06)
			if k % 2 == 0:
				kit.vending(o, q2, -s * PI * 0.5, [RED, WHITE, TEAL][k % 3])
			else:
				_pot(o, q2, r)
	# 塔两侧的街和林荫大道的路灯
	for s: float in [-1.0, 1.0]:
		for k in 3:
			_lamp(o, kit.at(tx + s * 25.8, -642.0 - 18.0 * float(k)), -s)
		for k in 4:
			_lamp(o, kit.at(tx + s * (24.0 + 22.0 * float(k)), -691.2), 0.0)
	kit.node(root, o, "TakeDress", GLOW)


static func _lamp(g: RefCounted, p: Vector3, s: float) -> void:
	g.prism(p, 8, 0.2, 0.16, 0.6, M.FLAT, DARK, DARK, true, true)
	g.prism(p, 8, 0.1, 0.08, 4.6, M.FLAT, DARK, DARK, true, true)
	var h := p + Vector3(s * 0.8, 4.7, 0)
	g.lamps.append(h)
	g.beam(p + Vector3(0, 4.55, 0), h, 0.08, 0.08, M.FLAT, DARK)
	g.blob(h - Vector3(0, 0.1, 0), Vector3(0.32, 0.32, 0.32), Color(1.0, 0.95, 0.82, 0.3), Color(1.0, 0.98, 0.92, 0.3), 8, 6)


static func _mast(g: RefCounted, p: Vector3) -> void:
	g.prism(p, 8, 0.45, 0.45, 0.7, M.CONCRETE, WHITE, WHITE, true, true)
	for k in 5:
		g.prism(p + Vector3(0, 0.7 + 1.8 * float(k), 0), 8, 0.16, 0.16, 1.8, M.FLAT, WHITE if k % 2 == 0 else PINK, WHITE if k % 2 == 0 else PINK, false, true)
	g.blob(p + Vector3(0, 9.9, 0), Vector3(0.4, 0.4, 0.4), YEL, YEL, 8, 6)


static func _pot(g: RefCounted, p: Vector3, r: RandomNumberGenerator) -> void:
	var c: Color = [Color(0.86, 0.52, 0.40), WHITE, Color(0.52, 0.72, 0.80)][r.randi() % 3]
	g.prism(p, 8, 0.28, 0.38, 0.55, M.FLAT, M.dim(c, 0.85), c, true, true)
	g.blob(p + Vector3(0, 0.95, 0), Vector3(0.5, 0.55, 0.5), Color(0.28, 0.56, 0.38), Color(0.56, 0.80, 0.46), 7, 5, 0.08)
	if r.randf() < 0.6:
		for k in 4:
			var a := float(k) * 1.7
			g.blob(p + Vector3(cos(a) * 0.38, 1.1 + 0.1 * float(k), sin(a) * 0.38), Vector3(0.14, 0.14, 0.14), PINK, WHITE, 5, 4)


## 长花箱：木箱 + 一排矮花
static func _flowers(g: RefCounted, p: Vector3, c: Color, seed_: int) -> void:
	g.box(p, Vector3(5.0, 0.42, 1.1), 0.0, M.WOOD, Color(0.82, 0.62, 0.46), Color(0.92, 0.72, 0.54), M.GRASS, WHITE)
	for k in 9:
		var x := -2.1 + 0.52 * float(k)
		var f: Color = [PINK, YEL, WHITE, Color(0.74, 0.60, 0.96)][(k + seed_) % 4]
		g.blob(p + Vector3(x, 0.52, 0.22 * sin(float(k) * 2.2)), Vector3(0.34, 0.26, 0.38), Color(0.34, 0.62, 0.40), Color(0.54, 0.78, 0.46), 6, 4)
		g.blob(p + Vector3(x, 0.74, 0.22 * sin(float(k) * 2.2)), Vector3(0.2, 0.16, 0.2), M.dim(f, 0.9), f.lerp(c, 0.1), 6, 4)


static func _board(g: RefCounted, p: Vector3, yaw: float, i: int) -> void:
	var b := Basis(Vector3.UP, yaw)
	g.box(p, Vector3(0.95, 1.3, 0.12), yaw, M.WOOD, Color(0.70, 0.50, 0.38))
	g.sign_(p + b * Vector3(-0.4, 0.35, 0.07), b.x, 0.8, 0.8, b.z, 2, i, WHITE)


## 广场上的两间小亭子：圆角木作 + 条纹大棚 + 顶上一个大可丽饼 / 大汽水杯（10 × 8，碰撞同）
static func _kiosk(g: RefCounted, kit: RefCounted, p: Vector3, kind: int) -> void:
	var c: Color = PINK if kind == 0 else TEAL
	g.box(p, Vector3(8.6, 1.1, 6.6), 0.0, M.WOOD, Color(0.90, 0.70, 0.54), Color(0.98, 0.82, 0.66))
	g.box(p + Vector3(0, 1.1, 0), Vector3(8.0, 2.4, 6.0), 0.0, M.FLAT, c.lerp(WHITE, 0.75))
	for n: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var u := (-n).cross(Vector3.UP)
		g.pane(p + n * 3.03 - u * 3.4 + Vector3(0, 1.2, 0), u, 6.8, 1.9, n, M.CAFE, Color(1, 1, 1, 0.2), 2.0)
		g.box(p + n * 3.5 + Vector3(0, 1.0, 0), Vector3(8.6, 0.14, 1.0), 0.0, M.FLAT, WHITE)
	for s: float in [-1.0, 1.0]:
		for k in 10:
			var x0 := -5.0 + float(k)
			var cc: Color = c if k % 2 == 0 else WHITE
			g.slab(p + Vector3(x0, 3.2, 4.4 * s), p + Vector3(x0 + 1.0, 3.2, 4.4 * s), p + Vector3(x0 + 1.0, 4.5, 0), p + Vector3(x0, 4.5, 0), Vector3(0, 3.0, s).normalized(), M.FLAT, cc)
			g.face(p + Vector3(x0 if s > 0.0 else x0 + 1.0, 2.8, 4.42 * s), Vector3(s, 0, 0), 1.0, 0.42, Vector3(0, 0, s), M.FLAT, M.dim(cc, 0.94))
		g.slab(p + Vector3(5.0 * s, 3.2, 4.4), p + Vector3(5.0 * s, 3.2, -4.4), p + Vector3(5.0 * s, 4.5, 0), p + Vector3(5.0 * s, 4.5, 0), Vector3(s, 0, 0), M.FLAT, WHITE)
	var t := p + Vector3(0, 4.4, 0)
	if kind == 0:
		# 大可丽饼：锥形饼皮 + 奶油 + 草莓
		g.prism(t, 14, 0.25, 1.5, 2.8, M.FLAT, Color(0.92, 0.70, 0.42), Color(1.0, 0.86, 0.58), false, true)
		g.blob(t + Vector3(0, 3.0, 0), Vector3(1.5, 0.9, 1.5), Color(0.98, 0.90, 0.86), WHITE, 12, 7, 0.05)
		g.blob(t + Vector3(0.5, 3.8, 0.4), Vector3(0.6, 0.7, 0.6), RED, PINK, 9, 6)
		g.blob(t + Vector3(-0.6, 3.7, -0.2), Vector3(0.55, 0.65, 0.55), RED, PINK, 9, 6)
		g.beam(t + Vector3(-0.3, 3.2, 0.5), t + Vector3(-0.9, 5.0, 0.9), 0.22, 0.22, M.FLAT, Color(0.62, 0.38, 0.28))
	else:
		# 大汽水杯：杯身 + 盖 + 吸管
		g.prism(t, 16, 1.0, 1.35, 2.8, M.FLAT, M.dim(TEAL, 0.9), Color(0.70, 0.94, 0.90), true, true)
		g.prism(t + Vector3(0, 0.9, 0), 16, 1.14, 1.26, 1.0, M.FLAT, WHITE, WHITE, false, true)
		g.prism(t + Vector3(0, 2.8, 0), 16, 1.5, 1.5, 0.3, M.FLAT, WHITE, WHITE, true, true)
		g.blob(t + Vector3(0, 3.1, 0), Vector3(1.15, 0.8, 1.15), WHITE, WHITE, 12, 7)
		g.beam(t + Vector3(0.2, 3.2, 0), t + Vector3(0.8, 5.4, 0), 0.26, 0.26, M.FLAT, RED)

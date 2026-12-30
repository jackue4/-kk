extends RefCounted
## 神宫参道（CE-01 第二版）· 外观。12-15 负责人：「有大面积的树，不要这些，遮挡玩法」→ 树林去掉，改成开阔的石板参道 + 祭典 + 石台社殿；
## 树只剩边角 11 棵点缀。地形 / 碰撞 / 摆位都在 ce_patch.gd 的「神宫参道」一段。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")
const Patch := preload("res://scripts/city_ext/ce_patch.gd")
const Zones := preload("res://scripts/city_ext/ce_zones.gd")

const RED := Color(0.90, 0.25, 0.16)
const RED_D := Color(0.62, 0.15, 0.12)
const GOLD := Color(0.98, 0.78, 0.30)
const INK := Color(0.16, 0.15, 0.20)
const COPPER := Color(0.48, 0.80, 0.72)
const WHITE := Color(0.98, 0.97, 0.94)
const STONE := Color(0.95, 0.94, 0.92)
const ROPE := Color(0.93, 0.84, 0.60)
const ROPE_D := Color(0.84, 0.73, 0.48)
const GLOW := 0.55


static func build(root: Node3D, kit: RefCounted, z: Dictionary, info: Dictionary) -> void:
	var base: float = info["base"]
	_ground(root, kit, Zones.site(z), base)
	await kit.step("神宫地面")
	_terrace(root, kit, info, base)
	await kit.step("神宫石台")
	var cx := Patch.SX
	var ty := base + Patch.TERRACE_H
	var b := M.new()
	var h := M.new()
	_hall(h, kit, Vector3.ZERO)
	b.append(h, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.34), info["hall"]))
	for s: float in [-1.0, 1.0]:
		_corridor(b, kit, Vector3(cx + s * 52.0, ty, -814.0), 50.0)
	_stage(b, kit, kit.at(Patch.STAGE.x, Patch.STAGE.y))
	_pagoda(b, kit, kit.at(Patch.PAGODA.x, Patch.PAGODA.y))
	kit.node(root, b, "ShrineHall", GLOW)
	await kit.step("神宫社殿")
	_dress(root, kit, info, base)


static func _ground(root: Node3D, kit: RefCounted, r: Rect2, base: float) -> void:
	# 石板参道 / 广场，白砂边，其余草坪
	var cx := Patch.SX
	var pond: Vector2 = Patch.POND
	var pr: Vector2 = Patch.POND_R
	var g := M.new()
	var ter := Rect2(-802.0, -828.0, 164.0, 62.0)          # 石台单独铺：里外差两米多，合在一张格子上边沿会斜着拉下去
	var col := func(x: float, zz: float) -> Array:
		var dx := absf(x - cx)
		var q := Vector2((x - pond.x) / pr.x, (zz - pond.y) / pr.y).length()
		if minf(minf(x - r.position.x, r.end.x - x), minf(zz - r.position.y, r.end.y - zz)) < 4.0:
			# 玉垣外面 3 米的人行道；参道口 28 米宽是石阶。石台北墙脚、东西四个口子的门槛另铺（下面）
			var gap := (x < -828.0 and x > -830.0 or x > -612.0 and x < -610.0) and (absf(zz + 757.0) < 13.0 or absf(zz + 652.0) < 12.0)
			return [] if dx < 14.0 and zz > -614.0 or gap or zz < -828.0 and zz > -830.0 and dx < 82.0 else [M.PAVER, Color(0.88, 0.87, 0.87)]
		if dx < 14.0 and zz > -614.0:
			return []
		if absf(zz - pond.y) < 4.0 and absf(x - pond.x) < pr.x + 3.0:
			return []                       # 拱桥自己画，桥底下另铺一条池底
		if zz < -760.0 and zz > -766.0 and dx < 82.0:
			return [] if dx < 24.0 else [M.PAVER, Color(0.97, 0.96, 0.94)]
		if q < 0.96:
			return [M.GRAVEL, Color(0.42, 0.62, 0.66)]
		if q < 1.12:
			return [M.PAVER, Color(0.80, 0.81, 0.83)]
		if zz > -690.0:
			if dx < 8.0:
				return [M.PAVER, Color(1.0, 0.99, 0.97)]
			if dx < 10.0:
				return [M.PAVER, Color(0.80, 0.79, 0.80)]
			if dx < 26.0:
				return [M.GRAVEL, Color(1.0, 1.0, 0.99)]
		elif zz > -760.0 and dx < 56.0:
			return [M.PAVER, Color(0.82, 0.81, 0.82)] if (dx > 54.0 or zz > -692.0 or zz < -758.0) else [M.PAVER, Color(0.99, 0.98, 0.96)]
		elif ter.has_point(Vector2(x, zz)):
			return []
		# 东草坪：千本鸟居底下的小路；西草坪：通三重塔的小路 + 塔院
		if absf(x - Patch.SENBON.x) < 2.0 and zz > -694.0 and zz < -612.0:
			return [M.PAVER, Color(0.92, 0.90, 0.90)]
		if absf(x - Patch.PAGODA.x) < 12.0 and absf(zz - Patch.PAGODA.y) < 12.0:
			return [M.PAVER, Color(0.86, 0.86, 0.90)] if maxf(absf(x - Patch.PAGODA.x), absf(zz - Patch.PAGODA.y)) > 10.0 else [M.GRAVEL, WHITE]
		if absf(zz - Patch.PAGODA.y) < 2.0 and x > Patch.PAGODA.x and x < cx:
			return [M.PAVER, Color(0.92, 0.90, 0.90)]
		if absf(zz + 652.0) < 2.0 and x > cx and x < Patch.SENBON.x:
			return [M.PAVER, Color(0.92, 0.90, 0.90)]
		if x > -664.0 and x < -618.0 and zz > -750.0 and zz < -694.0:
			return [M.GRAVEL, WHITE]
		return [M.GRASS, Color(1, 1, 1)]
	g.ground(r, 2.0, 0.06, kit.h_fn, col, 0.7)
	# 石台北墙脚：地形从墙那一格起往上抬，2 米的格子会斜着铺上去，铺到墙面为止。四个口子：街面在墙那一格格心拐弯，沿折线分两条（SCN-11）
	var pave := func(_x: float, _z: float) -> Array: return [M.PAVER, Color(0.88, 0.87, 0.87)]
	g.ground(Rect2(-802.0, -830.0, 164.0, 1.0), 2.0, 0.06, func(x: float, zz: float) -> float: return kit.h_fn.call(x, minf(zz, -829.5)), pave)
	for zg: Vector2 in [Vector2(-770.0, 26.0), Vector2(-664.0, 24.0)]:
		for xg: Vector2 in [Vector2(-830.0, 1.5), Vector2(-828.5, 0.5), Vector2(-612.0, 0.5), Vector2(-611.5, 1.5)]:
			g.ground(Rect2(xg.x, zg.x, xg.y, zg.y), 2.0, 0.06, kit.h_fn, pave)
	g.ground(ter, 2.0, 0.06, kit.h_fn, func(x: float, zz: float) -> Array:
		if absf(x - cx) < 24.0 and zz > -768.0:
			return []
		return [M.GRAVEL, WHITE] if absf(x - cx) > 24.0 and zz < -770.0 else [M.PAVER, Color(0.97, 0.96, 0.94)], 1.5)
	g.ground(Rect2(pond.x - pr.x - 3.0, pond.y - 4.0, pr.x * 2.0 + 6.0, 8.0), 2.0, 0.06, func(x: float, zz: float) -> float: return base + Patch.pond_h(x, zz), func(x: float, zz: float) -> Array:
		var q := Vector2((x - pond.x) / pr.x, (zz - pond.y) / pr.y).length()
		return [M.GRAVEL, Color(0.42, 0.62, 0.66)] if q < 0.96 else [M.PAVER, Color(0.80, 0.81, 0.83)])
	_entry(g, kit, base)
	# 广场正中的图案：两圈深石 + 八道放射
	var c: Vector3 = kit.at(cx, -725.0, 0.09)
	var dk := Color(0.66, 0.66, 0.72)
	g.ring(c, 15.0, 16.0, M.PAVER, dk, 48)
	g.ring(c, 8.0, 8.8, M.PAVER, dk, 36)
	g.ring(c, 0.0, 3.2, M.PAVER, Color(0.92, 0.60, 0.50), 24)
	for k in 8:
		var a := TAU * (float(k) + 0.5) / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		var s := Vector3(-d.z, 0, d.x) * 0.4
		g.slab(c + d * 8.8 - s, c + d * 15.0 - s, c + d * 15.0 + s, c + d * 8.8 + s, Vector3.UP, M.PAVER, dk)
	# 水面：三圈平色（中间深、边上浅）拼在同一高度，不做反射。叠着铺只差 2 厘米，远看会一条条地闪（SCN-11）
	var wy := base - 0.17
	for e: Array in [[0.80, 0.985, Color(0.46, 0.80, 0.86)], [0.5, 0.80, Color(0.34, 0.70, 0.82)], [0.0, 0.5, Color(0.26, 0.60, 0.78)]]:
		var k0: float = e[0]
		var k1: float = e[1]
		var o := Vector3(pond.x, wy, pond.y)
		for i in 36:
			var a0 := TAU * float(i) / 36.0
			var a1 := TAU * float(i + 1) / 36.0
			var d0 := Vector3(cos(a0) * pr.x, 0, sin(a0) * pr.y)
			var d1 := Vector3(cos(a1) * pr.x, 0, sin(a1) * pr.y)
			g.slab(o + d0 * k0, o + d0 * k1, o + d1 * k1, o + d1 * k0, Vector3.UP, M.FLAT, e[2])
	for i in 9:       # 荷叶
		var a := float(i) * 2.4
		var lp := Vector3(pond.x + cos(a) * pr.x * (0.35 + 0.06 * float(i)), wy + 0.04, pond.y + sin(a) * pr.y * (0.35 + 0.05 * float(i)))
		if absf(lp.z - pond.y) > 4.0:
			var lr := 0.9 + 0.1 * float(i % 4)
			g.prism(lp, 9, lr, lr + 0.05, 0.04, M.FLAT, Color(0.40, 0.72, 0.42), Color(0.52, 0.82, 0.48))
			if i % 3 == 0:
				g.blob(lp + Vector3(0.2, 0.3, 0), Vector3(0.32, 0.3, 0.32), Color(1.0, 0.62, 0.76), Color(1.0, 0.9, 0.94), 6, 4)
	kit.node(root, g, "ShrineGround", GLOW, false)


## 参道口：街面西高东低，石阶越往东级数越多，每级都是平的（扇形），画的和脚下的直坡差不过 7 厘米（SCN-11）
static func _entry(g: RefCounted, kit: RefCounted, base: float) -> void:
	var cx := Patch.SX
	var z0 := Patch.ENTRY.x
	var run := Patch.ENTRY.x - Patch.ENTRY.y
	var rise := 0.14
	var cut := 8
	var c := Color(0.97, 0.96, 0.94)
	# 一条等高线（比 base 低 dn 米）在第 i 条竖线上的 z；落到街面以下就贴着下沿
	var xs := PackedFloat32Array()
	var drop := PackedFloat32Array()
	for i in cut + 1:
		xs.append(cx - 14.0 + 28.0 * float(i) / float(cut))
		drop.append(maxf(base - float(kit.h_fn.call(xs[i], z0)), 0.01))
	var line := func(dn: float, i: int) -> float: return z0 - run * clampf(1.0 - dn / drop[i], 0.0, 1.0)
	g.slab(Vector3(cx - 14.0, base + 0.06, -614.0), Vector3(cx + 14.0, base + 0.06, -614.0), Vector3(cx + 14.0, base + 0.06, z0 - run), Vector3(cx - 14.0, base + 0.06, z0 - run), Vector3.UP, M.PAVER, c)
	for k in 24:
		var y := base + 0.06 - rise * float(k)
		var up := maxf(rise * (float(k) - 0.5), 0.0)
		var dn := rise * (float(k) + 0.5)
		for i in cut:
			var a0: float = line.call(up, i)
			var a1: float = line.call(up, i + 1)
			var b0: float = line.call(dn, i)
			var b1: float = line.call(dn, i + 1)
			if a0 >= z0 and a1 >= z0:
				continue
			# 最西一两条的街面比参道还高，那里没有台阶，铺面贴着路面走，不然脚下悬空二十多厘米
			var on := func(j: int, z: float) -> Vector3: return Vector3(xs[j], y if drop[j] > 0.01 else maxf(y, float(kit.h_fn.call(xs[j], z)) + 0.03), z)
			g.slab(on.call(i, a0), on.call(i + 1, a1), on.call(i + 1, b1), on.call(i, b0), Vector3.UP, M.PAVER, c)
			var f := Vector3(b0 - b1, 0.0, xs[i + 1] - xs[i]).normalized()
			g.slab(Vector3(xs[i], y - rise - 0.02, b0), Vector3(xs[i + 1], y - rise - 0.02, b1), Vector3(xs[i + 1], y, b1), Vector3(xs[i], y, b0), f, M.PAVER, Color(0.72, 0.71, 0.74))
	g.decal(Rect2(cx - 14.0, z0, 28.0, 0.5), 0.05, kit.h_fn, M.PAVER, Color(0.88, 0.87, 0.87), 7.0)
	# 只有东边（落差 3 米）有垂带石；西边和街面齐平，放一条会孤零零躺在人行道上
	g.beam(kit.at(cx + 14.2, z0 + 0.1, 0.12), Vector3(cx + 14.2, base + 0.12, -614.2), 0.4, 0.5, M.STONE, Color(0.94, 0.94, 0.96))


## 石台：挡土墙 + 台阶 + 守护兽。墙的位置、墙脚和墙顶都用 ce_patch 的 rim（和碰撞同一份）
static func _terrace(root: Node3D, kit: RefCounted, info: Dictionary, base: float) -> void:
	var cx := Patch.SX
	var t := M.new()
	var ty := base + Patch.TERRACE_H
	for w: Array in info["rim"]:
		var p := Vector3((float(w[0]) + float(w[2])) * 0.5, w[4], (float(w[1]) + float(w[3])) * 0.5)
		var sz := Vector3(float(w[2]) - float(w[0]), float(w[5]) - float(w[4]), float(w[3]) - float(w[1]))
		if sz.y > 1.2:
			t.box(p, sz - Vector3(0, 0.24, 0), 0.0, M.STONE, Color(0.86, 0.87, 0.90), Color(0.97, 0.97, 0.98))
			t.box(p + Vector3(0, sz.y - 0.26, 0), Vector3(sz.x + 0.2, 0.26, sz.z + 0.2), 0.0, M.CONCRETE, WHITE)
		else:
			t.box(p, sz, 0.0, M.CONCRETE, Color(0.90, 0.90, 0.92), WHITE)
	# 20 级石阶，中线就是脚下那条直坡
	var x0 := cx - 22.0
	for k in 20:
		var y := base + 0.03 + 0.12 * float(k + 1)
		var z := -760.0 - 0.375 * float(k)
		t.face(Vector3(x0, y - 0.13, z), Vector3(1, 0, 0), 44.0, 0.13, Vector3(0, 0, 1), M.PAVER, Color(0.72, 0.72, 0.75))
		t.slab(Vector3(x0, y, z), Vector3(x0 + 44.0, y, z), Vector3(x0 + 44.0, y, z - 0.375), Vector3(x0, y, z - 0.375), Vector3.UP, M.PAVER, STONE)
	t.slab(Vector3(x0, ty + 0.06, -767.5), Vector3(x0 + 44.0, ty + 0.06, -767.5), Vector3(x0 + 44.0, ty + 0.06, -768.0), Vector3(x0, ty + 0.06, -768.0), Vector3.UP, M.PAVER, STONE)
	# 社殿正面四级石阶（1 米深一级，和碰撞同）
	for k in 4:
		t.box(Vector3(cx, ty, -798.5 + float(k)), Vector3(18.0, 1.5 - 0.375 * float(k), 1.0), 0.0, M.PAVER, Color(0.80, 0.80, 0.84), Color(0.90, 0.90, 0.92), M.PAVER, STONE)
	for s: float in [-1.0, 1.0]:
		t.box(Vector3(cx + s * 23.0, base - 0.3, -764.0), Vector3(2.0, Patch.TERRACE_H + 1.2, 8.0), 0.0, M.STONE, Color(0.86, 0.87, 0.90), WHITE, M.CONCRETE, WHITE)
		_rail(t, Vector3(cx + s * 8.0, base, -760.0), Vector3(cx + s * 8.0, ty, -767.5))
		_guardian(t, Vector3(cx + s * 25.5, base, -757.0), s)
	kit.node(root, t, "ShrineTerrace", GLOW)


## 鸟居、石灯笼、摊位、灯笼串、玉垣、桥、树
static func _dress(root: Node3D, kit: RefCounted, info: Dictionary, base: float) -> void:
	var cx := Patch.SX
	var ty := base + Patch.TERRACE_H
	var o := M.new()
	torii(o, Vector3(cx, base, -616.0), 10.0, 18.0, 0.3)
	torii(o, Vector3(cx, base, -696.0), 7.6, 11.0)
	for k in 7:
		for s: float in [-1.0, 1.0]:
			_ishidoro(o, kit.at(cx + s * 12.0, -624.0 - float(k) * 10.0))
	var sc: Array[Color] = [Color(0.92, 0.26, 0.24), Color(0.20, 0.48, 0.80), Color(0.98, 0.70, 0.20), Color(0.24, 0.62, 0.50)]
	var sg := [13, 14, 11, 12, 15, 1]
	for e: Array in info["stalls"]:
		var p: Vector2 = e[0]
		var side: float = e[1]
		var i := int(e[2]) * 2 + (0 if side < 0.0 else 1)
		kit.stall(o, kit.at(p.x, p.y, 0.05), PI * 0.5 if side < 0.0 else -PI * 0.5, sc[i % 4], sg[i % 6], 0.8)
		# 幡旗（两面都有字）
		var fp: Vector3 = kit.at(p.x - side * 2.4, p.y - 3.4)
		o.beam(fp, fp + Vector3(0, 4.6, 0), 0.08, 0.08, M.FLAT, WHITE)
		var vi: int = [13, 30, 11, 31][i % 4]
		o.sign_(fp + Vector3(0.06, 1.3, 0.01), Vector3(1, 0, 0), 0.8, 3.2, Vector3(0, 0, 1), 0, vi, Color(1, 1, 1))
		o.sign_(fp + Vector3(0.86, 1.3, -0.01), Vector3(-1, 0, 0), 0.8, 3.2, Vector3(0, 0, -1), 0, vi, Color(1, 1, 1))
	# 参道上空的灯笼串（离地 7 米以上，不挡视线）
	var hang := func(gg: RefCounted, p: Vector3, i: int, _d: Vector3) -> void:
		kit.lantern(gg, p - Vector3(0, 0.45, 0), Color(0.96, 0.36, 0.26, 0.2) if i % 2 == 0 else Color(1.0, 0.94, 0.84, 0.2), 0.36)
	for k in 6:
		var zz := -625.0 - float(k) * 12.0
		kit.swag(o, Vector3(cx - 17.0, base + 8.2, zz), Vector3(cx + 17.0, base + 8.2, zz), 1.0, 10, INK, hang)
		for s: float in [-1.0, 1.0]:
			o.prism(Vector3(cx + s * 17.0, base, zz), 6, 0.18, 0.14, 8.3, M.FLAT, RED_D, RED, true, true)
	for w: Array in info["walls"]:
		_tamagaki(o, kit, w)
	_bridge(o, base)
	for tr: Array in info["trees"]:
		var tp: Vector2 = tr[0]
		kit.tree(o, kit.at(tp.x, tp.y), int(tr[1]), float(tr[2]))
	for s: float in [-1.0, 1.0]:
		_ema(o, Vector3(cx + s * 30.0, ty, -790.0))
	_chozu(o, kit, kit.at(cx - 44.0, -750.0))
	# 千本鸟居：两头高、一路朱红
	for k in Patch.SENBON_N:
		var sp: Vector3 = kit.at(Patch.SENBON.x, Patch.SENBON.y - float(k) * Patch.SENBON_D)
		_small_torii(o, sp, 2.5, 4.6)
	# 广场两侧：幡旗 + 石灯笼，石阶前两座酒樽架
	for s: float in [-1.0, 1.0]:
		for k in 9:
			var q: Vector3 = kit.at(cx + s * 50.0, -694.0 - 7.5 * float(k))
			if absf(q.z - Patch.POND.y) < 5.0 and s < 0.0:
				continue
			if k % 2 == 0:
				_ishidoro(o, q)
			else:
				_nobori(o, q, [31, 30, 31, 30][k % 4], [RED, Color(0.22, 0.46, 0.76)][k / 2 % 2])
		_barrels(o, kit.at(cx + s * 34.0, -757.0))
	# 草坪上的矮杜鹃丛（齐膝，不挡视线）
	var az := RandomNumberGenerator.new()
	az.seed = 9
	for k in (26 if kit.mobile else 60):
		var s := -1.0 if k % 2 == 0 else 1.0
		var ax := cx + s * az.randf_range(29.0, 104.0)
		var azz := az.randf_range(-686.0, -614.0)
		if absf(ax - Patch.SENBON.x) < 5.0 or absf(azz + 652.0) < 4.0 or (absf(ax - Patch.PAGODA.x) < 14.0 and absf(azz - Patch.PAGODA.y) < 14.0):
			continue
		var fc: Color = [Color(1.0, 0.56, 0.70), Color(1.0, 0.90, 0.94), Color(0.50, 0.76, 0.42)][az.randi() % 3]
		for j in az.randi_range(2, 4):
			var rr := az.randf_range(0.45, 0.85)
			o.blob(kit.at(ax + az.randf_range(-1.2, 1.2), azz + az.randf_range(-1.0, 1.0), rr * 0.4), Vector3(rr * 1.2, rr * 0.75, rr * 1.1), M.dim(fc, 0.82), fc, 8, 5, 0.06)
	for e: Array in [[-690.0, -694.0, PI], [-750.0, -694.0, PI], [-665.5, -712.0, -PI * 0.5], [-665.5, -742.0, -PI * 0.5]]:
		kit.bench(o, kit.at(e[0], e[1], 0.05), e[2])
	kit.node(root, o, "ShrineDress", GLOW)


## sink = 柱脚的黑石墩往地下多埋几米
static func torii(g: RefCounted, p: Vector3, hw: float, h: float, sink := 0.0) -> void:
	var k := h / 18.0
	for s: float in [-1.0, 1.0]:
		var a := p + Vector3(s * hw, 0, 0)
		g.prism(a - Vector3(0, sink, 0), 14, 1.55 * k, 1.5 * k, 1.8 * k + sink, M.FLAT, INK, INK, true, true)
		g.prism(a + Vector3(0, 1.8 * k, 0), 14, 1.15 * k, 0.95 * k, h - 3.2 * k, M.FLAT, RED, RED, false, true)
		g.prism(a + Vector3(0, h - 2.0 * k, 0), 14, 1.3 * k, 1.3 * k, 0.5 * k, M.FLAT, INK, INK, true, true)
	g.beam(p + Vector3(-hw * 1.22, h * 0.72, 0), p + Vector3(hw * 1.22, h * 0.72, 0), 0.9 * k, 1.5 * k, M.FLAT, RED)
	# 笠木：两头翘
	var n := 10
	for i in n:
		var t0 := float(i) / float(n) * 2.0 - 1.0
		var t1 := float(i + 1) / float(n) * 2.0 - 1.0
		var a := p + Vector3(t0 * hw * 1.48, h - 0.9 * k + pow(absf(t0), 2.6) * 1.5 * k, 0)
		var b := p + Vector3(t1 * hw * 1.48, h - 0.9 * k + pow(absf(t1), 2.6) * 1.5 * k, 0)
		g.beam(a, b, 1.7 * k, 1.3 * k, M.FLAT, RED)
		g.beam(a + Vector3(0, 1.05 * k, 0), b + Vector3(0, 1.05 * k, 0), 2.3 * k, 0.8 * k, M.FLAT, INK)
	# 匾 + 注连绳 + 纸垂
	g.box(p + Vector3(0, h * 0.75, 0), Vector3(2.6, 3.0, 1.3) * k, 0.0, M.FLAT, GOLD)
	for s: float in [-1.0, 1.0]:
		g.box(p + Vector3(0, h * 0.75 + 0.25 * k, s * 0.66 * k), Vector3(2.0, 2.5, 0.1) * k, 0.0, M.FLAT, INK)
		g.blob(p + Vector3(0, h * 0.75 + 1.5 * k, s * 0.74 * k), Vector3(0.6, 0.6, 0.1) * k, GOLD, GOLD, 10, 6)
	var m := 12
	for i in m:
		var t0 := float(i) / float(m)
		var t1 := float(i + 1) / float(m)
		var a := p + Vector3(lerpf(-hw, hw, t0), h * 0.69 - sin(t0 * PI) * 1.3 * k, 0)
		var b := p + Vector3(lerpf(-hw, hw, t1), h * 0.69 - sin(t1 * PI) * 1.3 * k, 0)
		var th := (0.35 + sin((t0 + t1) * 0.5 * PI) * 0.5) * k
		g.beam(a, b, th, th, M.FLAT, ROPE if i % 2 == 0 else ROPE_D)
		if i % 3 == 1:
			for j in 3:
				g.box(b + Vector3(0.22 * float(j % 2), -0.5 - 0.62 * float(j + 1) * k, 0), Vector3(0.5, 0.6, 0.06) * k, 0.0, M.FLAT, WHITE)


static func _small_torii(g: RefCounted, p: Vector3, hw: float, h: float) -> void:
	for s: float in [-1.0, 1.0]:
		g.prism(p + Vector3(s * hw, 0, 0), 8, 0.26, 0.26, 0.5, M.FLAT, INK, INK, true, true)
		g.prism(p + Vector3(s * hw, 0.5, 0), 8, 0.2, 0.17, h - 0.5, M.FLAT, RED, RED, false, true)
	g.beam(p + Vector3(-hw * 1.15, h * 0.8, 0), p + Vector3(hw * 1.15, h * 0.8, 0), 0.2, 0.28, M.FLAT, RED)
	g.beam(p + Vector3(-hw * 1.35, h, 0), p + Vector3(hw * 1.35, h, 0), 0.36, 0.3, M.FLAT, RED)
	g.beam(p + Vector3(-hw * 1.42, h + 0.24, 0), p + Vector3(hw * 1.42, h + 0.24, 0), 0.5, 0.18, M.FLAT, INK)


static func _nobori(g: RefCounted, p: Vector3, i: int, c: Color) -> void:
	g.prism(p, 8, 0.35, 0.3, 0.3, M.FLAT, STONE, WHITE, true, true)
	g.beam(p, p + Vector3(0, 5.6, 0), 0.1, 0.1, M.FLAT, INK)
	g.beam(p + Vector3(0, 5.4, 0), p + Vector3(0, 5.4, 1.1), 0.07, 0.07, M.FLAT, INK)
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var u := (-n).cross(Vector3.UP)
		g.sign_(p + Vector3(0.02 * s, 1.3, 0.06 if u.z > 0.0 else 1.06), u, 1.0, 4.0, n, 0, i, Color(1, 1, 1))
	g.blob(p + Vector3(0, 5.75, 0), Vector3(0.14, 0.16, 0.14), c, GOLD, 6, 4)


## 酒樽架：三层菰樽（白底红带）
static func _barrels(g: RefCounted, p: Vector3) -> void:
	for j in 3:
		for i in 6 - j:
			var q := p + Vector3((float(i) - float(5 - j) * 0.5) * 1.25, 0.3 + 1.05 * float(j), 0)
			var c: Color = [RED, Color(0.20, 0.44, 0.72), Color(0.92, 0.66, 0.22)][(i + j) % 3]
			g.prism(q, 10, 0.56, 0.6, 0.3, M.FLAT, WHITE, WHITE, false, true)
			g.prism(q + Vector3(0, 0.3, 0), 10, 0.6, 0.6, 0.35, M.FLAT, c, c, false, true)
			g.prism(q + Vector3(0, 0.65, 0), 10, 0.6, 0.54, 0.35, M.FLAT, WHITE, WHITE, true, true)
	g.box(p, Vector3(8.2, 0.3, 1.6), 0.0, M.WOOD, Color(0.72, 0.46, 0.32))


## 三重塔：石座 + 三层收分的塔身 + 三重檐 + 相轮
static func _pagoda(g: RefCounted, kit: RefCounted, p: Vector3) -> void:
	g.box(p, Vector3(12.0, 1.0, 12.0), 0.0, M.STONE, Color(0.90, 0.90, 0.93), WHITE, M.PAVER, STONE)
	var y := 1.0
	for k in 3:
		var w := 8.0 - 1.1 * float(k)
		var hh := 4.4 - 0.5 * float(k)
		g.box(p + Vector3(0, y, 0), Vector3(w, hh, w), 0.0, M.STUCCO, WHITE)
		for s: float in [-1.0, 1.0]:
			for n: Vector3 in [Vector3(0, 0, s), Vector3(s, 0, 0)]:
				var u := (-n).cross(Vector3.UP)
				g.pane(p + n * (w * 0.5 + 0.05) - u * 1.1 + Vector3(0, y + 0.3, 0), u, 2.2, hh - 1.2, n, M.SHOJI, Color(1, 1, 1, 0.4))
				# 角柱：四根，只在前后两面画（四面都画会叠成两份）；柱顶比墙顶低 10 厘米，不同面
				for e: float in ([-1.0, 1.0] if n.x == 0.0 else []):
					g.beam(p + n * (w * 0.5) + u * (e * w * 0.5) + Vector3(0, y, 0), p + n * (w * 0.5) + u * (e * w * 0.5) + Vector3(0, y + hh - 0.1, 0), 0.4, 0.4, M.FLAT, RED)
				g.beam(p + n * (w * 0.5 + 0.1) - u * w * 0.5 + Vector3(0, y + hh - 0.5, 0), p + n * (w * 0.5 + 0.1) + u * w * 0.5 + Vector3(0, y + hh - 0.5, 0), 0.4, 0.5, M.FLAT, RED)
				if k > 0:
					g.beam(p + n * (w * 0.5 + 0.7) - u * (w * 0.5 + 0.7) + Vector3(0, y + 0.8, 0), p + n * (w * 0.5 + 0.7) + u * (w * 0.5 + 0.7) + Vector3(0, y + 0.8, 0), 0.14, 0.14, M.FLAT, RED)
		y += hh
		# 檐：四坡，檐角起翘
		var r0 := w * 0.5 + 3.0
		var r1 := (w - 1.1) * 0.5 + 0.1 if k < 2 else 0.25
		var rise := 1.7 if k < 2 else 3.0
		for n: Vector3 in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
			var u := (-n).cross(Vector3.UP)
			for i in 6:
				var a0 := float(i) / 3.0 - 1.0
				var a1 := float(i + 1) / 3.0 - 1.0
				var l0 := pow(absf(a0), 4.0) * 0.8
				var l1 := pow(absf(a1), 4.0) * 0.8
				var rm := lerpf(r0, r1, 0.55)
				var e0 := p + Vector3(0, y - 0.2 + l0, 0) + n * r0 + u * a0 * r0
				var e1 := p + Vector3(0, y - 0.2 + l1, 0) + n * r0 + u * a1 * r0
				var m0 := p + Vector3(0, y - 0.2 + rise * 0.42, 0) + n * rm + u * a0 * rm
				var m1 := p + Vector3(0, y - 0.2 + rise * 0.42, 0) + n * rm + u * a1 * rm
				var t0 := p + Vector3(0, y - 0.2 + rise, 0) + n * r1 + u * a0 * r1
				var t1 := p + Vector3(0, y - 0.2 + rise, 0) + n * r1 + u * a1 * r1
				var sn := (n + Vector3.UP * 1.6).normalized()
				g.slab(e0, e1, m1, m0, sn, M.KAWARA, COPPER)
				g.slab(m0, m1, t1, t0, sn, M.KAWARA, COPPER)
				var dn := Vector3(0, -0.35, 0)
				g.slab(e0 + dn, e1 + dn, e1, e0, n, M.FLAT, GOLD)
				var b0 := p + Vector3(0, y - 0.5, 0) + n * w * 0.5 + u * a0 * w * 0.5
				var b1 := p + Vector3(0, y - 0.5, 0) + n * w * 0.5 + u * a1 * w * 0.5
				g.slab(e0 + dn, e1 + dn, b1, b0, Vector3.DOWN, M.WOOD, RED_D)
		y += rise - 0.3
	g.prism(p + Vector3(0, y - 0.2, 0), 8, 0.16, 0.08, 5.0, M.FLAT, GOLD, GOLD, true, true)
	for k in 5:
		g.prism(p + Vector3(0, y + 0.9 + 0.6 * float(k), 0), 12, 0.62 - 0.07 * float(k), 0.62 - 0.07 * float(k), 0.16, M.FLAT, GOLD, GOLD, true, true)


static func _hall(g: RefCounted, kit: RefCounted, p: Vector3) -> void:
	# 石基 36 × 18，高 1.4，往下再埋 1.6（后沿已经在接坡上）；殿身 28 × 11
	g.box(p - Vector3(0, 1.6, 0), Vector3(36.0, 3.0, 18.0), 0.0, M.STONE, Color(0.90, 0.90, 0.93), WHITE, M.PAVER, STONE)
	var y := p + Vector3(0, 1.4, 0)
	var n := Vector3(0, 0, 1)
	g.box(y + Vector3(0, 0, -1.0), Vector3(28.0, 5.6, 11.0), 0.0, M.STUCCO, WHITE)
	for i in 7:
		g.pane(y + Vector3(-13.75 + 4.0 * float(i), 0.1, 4.55), Vector3(1, 0, 0), 3.5, 4.2, n, M.SHOJI, Color(1, 1, 1, 0.35))
	for s: float in [-1.0, 1.0]:
		var nx := Vector3(s, 0, 0)
		var u := (-nx).cross(Vector3.UP)
		for i in 2:
			g.pane(y + Vector3(s * 14.05, 0.1, -1.0) + u * (-4.6 + 5.0 * float(i)), u, 4.2, 4.2, nx, M.SHOJI, Color(1, 1, 1, 0.5))
	# 前廊柱 + 额枋 + 斗拱 + 栏杆
	for i in 8:
		var x := -15.4 + 4.4 * float(i)
		g.prism(y + Vector3(x, 0, 7.6), 10, 0.42, 0.40, 5.6, M.FLAT, RED, RED, false, true)
		g.prism(y + Vector3(x, 0, 7.6), 10, 0.55, 0.5, 0.5, M.FLAT, GOLD, GOLD, true, true)
		g.box(y + Vector3(x, 5.3, 7.6), Vector3(1.5, 0.45, 1.5), 0.0, M.FLAT, RED_D, GOLD)
		if i < 7 and (i < 2 or i > 4):          # 石阶正对的三间不设栏杆，石阶在 _terrace 里画
			for hy: float in [0.45, 0.95]:
				g.beam(y + Vector3(x, hy, 8.2), y + Vector3(x + 4.4, hy, 8.2), 0.16, 0.16, M.FLAT, RED)
	for zz: float in [7.6, 4.6]:
		g.beam(y + Vector3(-16.4, 5.0, zz), y + Vector3(16.4, 5.0, zz), 0.5, 0.7, M.FLAT, RED)
		g.beam(y + Vector3(-16.4, 5.75, zz), y + Vector3(16.4, 5.75, zz), 0.7, 0.35, M.FLAT, Color(0.20, 0.50, 0.46))
	for i in 8:
		var t0 := float(i) / 8.0
		var t1 := float(i + 1) / 8.0
		var th := 0.5 + sin(t0 * PI) * 0.5
		g.beam(y + Vector3(lerpf(-6.4, 6.4, t0), 4.7 - sin(t0 * PI) * 0.9, 8.1), y + Vector3(lerpf(-6.4, 6.4, t1), 4.7 - sin(t1 * PI) * 0.9, 8.1), th, th, M.FLAT, ROPE if i % 2 == 0 else ROPE_D)
	g.box(y + Vector3(0, 0, 7.4), Vector3(3.6, 1.1, 1.3), 0.0, M.WOOD, Color(0.72, 0.46, 0.32))
	for s: float in [-1.0, 1.0]:
		for i in 2:
			kit.lantern(g, y + Vector3(s * (9.0 + 4.2 * float(i)), 4.0, 8.3), Color(1.0, 0.90, 0.66, 0.1), 0.6)
	kit.irimoya(g, y + Vector3(0, 6.0, 0.6), 20.5, 12.5, 9.6, COPPER, RED_D, GOLD)
	# 正面唐破风（中间拱起来的小檐）
	var f := func(t: float) -> float: return 1.9 * exp(-t * t * 3.2) + 0.25 * pow(absf(t), 3.0)
	for i in 10:
		var t0 := float(i) / 5.0 - 1.0
		var t1 := float(i + 1) / 5.0 - 1.0
		var a := y + Vector3(t0 * 6.0, 6.1 + float(f.call(t0)), 14.2)
		var b := y + Vector3(t1 * 6.0, 6.1 + float(f.call(t1)), 14.2)
		var back := Vector3(0, 0.5, -5.5)
		var dn := Vector3(0, -0.55, 0)
		g.slab(a, b, b + back, a + back, Vector3(a.y - b.y, 1.2, 0.0).normalized(), M.KAWARA, COPPER)
		g.slab(a + dn, b + dn, b, a, n, M.FLAT, GOLD)
		g.slab(Vector3(a.x, y.y + 5.5, a.z - 0.1), Vector3(b.x, y.y + 5.5, b.z - 0.1), b + dn - n * 0.1, a + dn - n * 0.1, n, M.FLAT, WHITE)


static func _corridor(g: RefCounted, kit: RefCounted, p: Vector3, w: float) -> void:
	g.box(p, Vector3(w, 0.5, 6.4), 0.0, M.STONE, Color(0.90, 0.90, 0.93), WHITE, M.PAVER, STONE)
	g.box(p + Vector3(0, 0.5, -1.6), Vector3(w - 1.0, 3.2, 2.6), 0.0, M.STUCCO, WHITE)
	var n := int(w / 3.8)
	for i in n + 1:
		var x := -w * 0.5 + 0.6 + (w - 1.2) * float(i) / float(n)
		g.prism(p + Vector3(x, 0.5, 2.5), 8, 0.24, 0.24, 3.2, M.FLAT, RED, RED, false, true)
		if i < n:
			g.pane(p + Vector3(x + 0.3, 0.9, -0.26), Vector3(1, 0, 0), (w - 1.2) / float(n) - 0.6, 2.3, Vector3(0, 0, 1), M.SHOJI, Color(1, 1, 1, 0.5))
			kit.lantern(g, p + Vector3(x + 1.9, 3.1, 2.7), Color(1.0, 0.90, 0.66, 0.2), 0.3)
	g.beam(p + Vector3(-w * 0.5, 3.6, 2.5), p + Vector3(w * 0.5, 3.6, 2.5), 0.4, 0.5, M.FLAT, RED)
	var ex := Vector3(w * 0.5 + 0.6, 0, 0)
	for s: float in [-1.0, 1.0]:
		var e := p + Vector3(0, 3.6, s * 4.2)
		var rg := p + Vector3(0, 5.6, 0)
		var dn := Vector3(0, -0.25, 0)
		g.slab(e - ex, e + ex, rg + ex, rg - ex, Vector3(0, 2.0, s).normalized(), M.KAWARA, COPPER)
		g.slab(e - ex + dn, e + ex + dn, e + ex, e - ex, Vector3(0, 0, s), M.FLAT, GOLD)
		g.slab(e - ex + dn, e + ex + dn, p + ex + Vector3(0, 3.7, 0), p - ex + Vector3(0, 3.7, 0), Vector3.DOWN, M.WOOD, RED_D)
		var gx := p + Vector3(s * (w * 0.5 + 0.3), 0, 0)
		g.slab(gx + Vector3(0, 3.6, 4.0), gx + Vector3(0, 3.6, -4.0), gx + Vector3(0, 5.5, -0.1), gx + Vector3(0, 5.5, 0.1), Vector3(s, 0, 0), M.FLAT, WHITE)
	g.beam(p + Vector3(-w * 0.5 - 0.9, 5.75, 0), p + Vector3(w * 0.5 + 0.9, 5.75, 0), 0.6, 0.5, M.FLAT, M.dim(COPPER, 0.65))


static func _stage(g: RefCounted, kit: RefCounted, p: Vector3) -> void:
	g.box(p, Vector3(16.0, 1.2, 14.0), 0.0, M.STONE, Color(0.90, 0.90, 0.93), WHITE, M.WOOD, Color(0.96, 0.80, 0.62))
	for x: float in [-7.0, 0.0, 7.0]:
		for z: float in [-6.0, 6.0]:
			if x == 0.0 and z > 0.0:
				continue
			g.prism(p + Vector3(x, 1.2, z), 10, 0.36, 0.34, 5.0, M.FLAT, RED, RED, false, true)
	for z: float in [-6.0, 6.0]:
		g.beam(p + Vector3(-7.6, 5.9, z), p + Vector3(7.6, 5.9, z), 0.5, 0.6, M.FLAT, RED)
	# 背板：大日轮
	g.box(p + Vector3(6.9, 1.2, 0), Vector3(0.25, 4.4, 11.6), 0.0, M.FLAT, Color(1.0, 0.93, 0.74))
	var c := p + Vector3(6.74, 3.5, 0)
	for i in 20:
		var a0 := TAU * float(i) / 20.0
		var a1 := TAU * float(i + 1) / 20.0
		g.slab(c, c + Vector3(0, sin(a0), cos(a0)) * 1.6, c + Vector3(0, sin(a1), cos(a1)) * 1.6, c, Vector3(-1, 0, 0), M.FLAT, RED)
	kit.irimoya(g, p + Vector3(0, 6.4, 0), 10.4, 9.2, 5.4, COPPER, RED_D, GOLD, false)
	for s: float in [-1.0, 1.0]:      # 太鼓
		g.prism(p + Vector3(3.5, 1.2, s * 3.6), 14, 0.9, 1.0, 1.3, M.FLAT, RED_D, RED, false, true)
		g.prism(p + Vector3(3.5, 2.5, s * 3.6), 14, 1.0, 1.0, 0.08, M.FLAT, GOLD, WHITE, true, true)


static func _rail(g: RefCounted, a: Vector3, b: Vector3) -> void:
	g.beam(a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), 0.12, 0.12, M.FLAT, RED)
	for i in 4:
		var p := a.lerp(b, float(i) / 3.0)
		g.beam(p, p + Vector3(0, 1.0, 0), 0.1, 0.1, M.FLAT, RED)


## 石座上的守护兽（原创的圆胖造型：身子 + 脑袋 + 耳朵 + 尾巴 + 围兜）
static func _guardian(g: RefCounted, p: Vector3, s: float) -> void:
	g.box(p, Vector3(2.6, 1.6, 2.8), 0.0, M.STONE, Color(0.86, 0.87, 0.9), WHITE)
	var c := Color(0.82, 0.84, 0.88)
	var h := Color(0.97, 0.97, 0.98)
	g.blob(p + Vector3(0, 2.5, -0.2), Vector3(0.85, 1.0, 1.05), c, h, 10, 7)
	g.blob(p + Vector3(0, 3.6, 0.5), Vector3(0.8, 0.72, 0.75), c, h, 10, 7)
	g.blob(p + Vector3(0, 3.4, 1.15), Vector3(0.4, 0.3, 0.3), c, h, 8, 5)
	g.blob(p + Vector3(0, 3.0, -1.2), Vector3(0.4, 0.8, 0.4), c, h, 8, 5)
	for e: float in [-0.5, 0.5]:
		g.prism(p + Vector3(e, 4.05, 0.4), 5, 0.28, 0.04, 0.6, M.FLAT, c, h, false, true)
		g.box(p + Vector3(e, 1.6, 0.85), Vector3(0.4, 0.8, 0.5), 0.0, M.FLAT, c, h)
	g.prism(p + Vector3(0, 2.75, 0.35), 12, 0.82, 0.78, 0.3, M.FLAT, RED if s > 0.0 else Color(0.2, 0.46, 0.76), Color(0, 0, 0, -1), false, true)


static func _ishidoro(g: RefCounted, p: Vector3) -> void:
	var c := Color(0.80, 0.81, 0.85)
	var h := Color(0.95, 0.95, 0.96)
	g.prism(p, 6, 0.62, 0.55, 0.35, M.FLAT, c, h)
	g.prism(p + Vector3(0, 0.35, 0), 8, 0.26, 0.22, 1.2, M.FLAT, c, h, false, true)
	g.prism(p + Vector3(0, 1.55, 0), 6, 0.3, 0.55, 0.28, M.FLAT, c, h)
	g.prism(p + Vector3(0, 1.83, 0), 6, 0.34, 0.34, 0.55, M.FLAT, Color(1.0, 0.86, 0.56, 0.1), Color(1.0, 0.92, 0.70, 0.1), false)
	g.prism(p + Vector3(0, 2.38, 0), 6, 0.85, 0.12, 0.5, M.FLAT, c, h)
	g.blob(p + Vector3(0, 2.98, 0), Vector3(0.14, 0.2, 0.14), c, h, 6, 4)


## 玉垣：石座 + 一排红柱 + 两道横杆
static func _tamagaki(g: RefCounted, kit: RefCounted, w: Array) -> void:
	var a := Vector2(float(w[0]) + 0.5, float(w[1]) + 0.5)
	var b := Vector2(float(w[2]) - 0.5, float(w[3]) - 0.5)
	var n := maxi(2, int(a.distance_to(b) / 8.0))
	for i in n:
		var q0 := a.lerp(b, float(i) / float(n))
		var q1 := a.lerp(b, float(i + 1) / float(n))
		var p0: Vector3 = kit.at(q0.x, q0.y)
		var p1: Vector3 = kit.at(q1.x, q1.y)
		g.beam(p0 + Vector3(0, 0.15, 0), p1 + Vector3(0, 0.15, 0), 0.9, 0.7, M.STONE, Color(0.94, 0.94, 0.96))
		for hy: float in [0.85, 1.3]:
			g.beam(p0 + Vector3(0, hy, 0), p1 + Vector3(0, hy, 0), 0.16, 0.16, M.FLAT, RED)
		for k in 4:
			g.box(p0.lerp(p1, float(k) / 4.0) + Vector3(0, 0.45, 0), Vector3(0.26, 1.15, 0.26), 0.0, M.FLAT, RED, RED, M.FLAT, INK)


static func _bridge(g: RefCounted, base: float) -> void:
	var p: Vector2 = Patch.POND
	var hw: float = Patch.POND_R.x + 3.0
	var n := 16
	var dz := Vector3(0, 0, 2.5)
	for i in n:
		var x0 := p.x + lerpf(-hw, hw, float(i) / float(n))
		var x1 := p.x + lerpf(-hw, hw, float(i + 1) / float(n))
		var a := Vector3(x0, base + Patch.bridge_h(x0) + 0.08, p.y)
		var b := Vector3(x1, base + Patch.bridge_h(x1) + 0.08, p.y)
		g.slab(a - dz, b - dz, b + dz, a + dz, Vector3(a.y - b.y, 2.0, 0).normalized(), M.WOOD, Color(0.96, 0.78, 0.60))
		for s: float in [-1.0, 1.0]:
			var e := dz * s * 1.04
			g.slab(a + e - Vector3(0, 0.6, 0), b + e - Vector3(0, 0.6, 0), b + e, a + e, Vector3(0, 0, s), M.FLAT, RED_D)
			g.beam(a + e + Vector3(0, 1.0, 0), b + e + Vector3(0, 1.0, 0), 0.18, 0.18, M.FLAT, RED)
			g.beam(a + e + Vector3(0, 0.55, 0), b + e + Vector3(0, 0.55, 0), 0.12, 0.12, M.FLAT, RED)
			if i % 2 == 0:
				g.beam(a + e, a + e + Vector3(0, 1.25, 0), 0.22, 0.22, M.FLAT, RED)
				g.prism(a + e + Vector3(0, 1.25, 0), 6, 0.2, 0.05, 0.3, M.FLAT, GOLD)


static func _ema(g: RefCounted, p: Vector3) -> void:
	for s: float in [-2.6, 2.6]:
		g.box(p + Vector3(s, 0, 0), Vector3(0.22, 2.6, 0.22), 0.0, M.FLAT, RED)
	for hy: float in [1.0, 1.7, 2.35]:
		g.beam(p + Vector3(-2.7, hy, 0), p + Vector3(2.7, hy, 0), 0.1, 0.1, M.FLAT, RED)
	for s: float in [-1.0, 1.0]:
		g.slab(p + Vector3(-3.1, 2.5, s * 0.9), p + Vector3(3.1, 2.5, s * 0.9), p + Vector3(3.1, 3.1, 0), p + Vector3(-3.1, 3.1, 0), Vector3(0, 1.5, s).normalized(), M.KAWARA, COPPER)
	for j in 2:
		for i in 9:
			g.box(p + Vector3(-2.2 + 0.55 * float(i), 1.0 + 0.7 * float(j) + 0.06 * float((i * 3 + j) % 3), 0.1), Vector3(0.42, 0.32, 0.05), 0.0, M.FLAT, Color(0.96, 0.82, 0.60) if (i + j) % 4 else Color(1.0, 0.72, 0.62))


static func _chozu(g: RefCounted, kit: RefCounted, p: Vector3) -> void:
	g.box(p, Vector3(3.6, 0.9, 1.6), 0.0, M.STONE, Color(0.84, 0.85, 0.89), WHITE, M.FLAT, Color(0.50, 0.82, 0.88))
	for sx: float in [-2.4, 2.4]:
		for sz: float in [-1.6, 1.6]:
			g.box(p + Vector3(sx, 0, sz), Vector3(0.26, 3.2, 0.26), 0.0, M.FLAT, RED)
	kit.irimoya(g, p + Vector3(0, 3.3, 0), 3.9, 3.0, 2.0, COPPER, RED_D, GOLD)

extends RefCounted
## 涩谷分区的楼（CE-01 第二版）：一块地 → 一栋带门面的小楼。碰撞是 ce_patch 写进楼号栅格的整米箱子，这里只管看的。
## 临街面：勒脚 + 橱窗分格 + 壁柱 + 横招牌 + 条纹雨棚；楼上按开间排窗（窗框 / 窗台 / 空调外机 / 阳台），楼角挂竖招牌；背面只有墙和少量窗。
## lite（手机档）：不做窗台、外机、管道、屋顶小件，窗和招牌照旧。故意不写 class_name。

const M := preload("res://scripts/city_ext/ce_mesh.gd")

const NS: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
const US: Array[Vector3] = [Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1)]

## 主题：walls = [层, 颜色]（中性色为主、跳色点缀）；signs_v / signs_h = 招牌号；awn = 雨棚色；lit = 亮窗比例；win_e / sign_e = 自发光份额
## 对应 hb_bill 的 16 块横招和 hb_parlor 的 12 种陈列。
const POP_STORE := [9, 3, 7, 4, 0, 11, 5, 9, 10, 1, 7, 6]
const HILL_STORE := [8, 1, 0, 2, 5, 7, 6, 8, 3, 1, 2, 4]
const INK := ["007c78","522f31","b6262f","fcdfad","fff1ed","372065","203a64","f9f2dd","172243","eb506c","fbfaf0","ffb72b"]
const DISPLAY := [0, 3, 6, 0, 7, 10, 1, 8, 8, 1, 2, 2, 9, 3, 11, 4]
const THEMES := {
	"pop": {
		"walls": [[3.0, Color(0.98, 0.97, 0.95)], [11.0, Color(1.0, 0.93, 0.80)], [4.0, Color(0.86, 0.47, 0.40)], [11.0, Color(0.98, 0.80, 0.83)], [3.0, Color(0.80, 0.92, 0.97)],
			[4.0, Color(0.97, 0.82, 0.56)], [11.0, Color(0.97, 0.97, 0.95)], [18.0, Color(0.72, 0.90, 0.84)], [5.0, Color(0.95, 0.94, 0.93)], [4.0, Color(0.95, 0.91, 0.87)]],
		"trim": Color(0.97, 0.96, 0.94), "frame": Color(0.34, 0.36, 0.46), "signs_v": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15], "signs_h": [1, 2, 3, 4, 5, 6, 12, 13, 1, 4],
		"awn": [Color(0.93, 0.30, 0.38), Color(0.22, 0.60, 0.60), Color(0.98, 0.74, 0.26), Color(0.30, 0.46, 0.82), Color(1.0, 0.58, 0.66)], "lit": 0.0, "win_e": 0.35, "sign_e": 0.6, "shop_e": 1.0},
	"night": {
		"walls": [[4.0, Color(0.62, 0.36, 0.34)], [5.0, Color(0.62, 0.64, 0.74)], [3.0, Color(0.50, 0.54, 0.70)], [11.0, Color(0.80, 0.74, 0.74)], [18.0, Color(0.40, 0.44, 0.60)],
			[4.0, Color(0.52, 0.46, 0.50)], [3.0, Color(0.84, 0.82, 0.86)], [11.0, Color(0.56, 0.42, 0.56)]],
		"trim": Color(0.60, 0.60, 0.70), "frame": Color(0.20, 0.20, 0.30), "signs_v": [16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 10, 3], "signs_h": [8, 9, 10, 11, 6, 9, 11, 10],
		"awn": [Color(0.72, 0.20, 0.28), Color(0.20, 0.26, 0.48), Color(0.36, 0.22, 0.44), Color(0.16, 0.42, 0.46)], "lit": 0.42, "win_e": 0.9, "sign_e": 1.0, "shop_e": 1.0},
}
## 横招牌的底色（招牌箱的侧面 / 门头板接着它刷）
const H_BG: Array[Color] = [Color(0.15, 0.27, 0.63), Color(1.0, 0.64, 0.73), Color(0.15, 0.27, 0.63), Color(0.16, 0.59, 0.55), Color(0.98, 0.81, 0.24), Color(0.98, 0.98, 0.97), Color(0.36, 0.24, 0.19), Color(0.13, 0.09, 0.26),
		Color(0.13, 0.09, 0.26), Color(0.18, 0.07, 0.12), Color(0.08, 0.11, 0.26), Color(0.84, 0.17, 0.17), Color(0.24, 0.55, 0.86), Color(0.84, 0.17, 0.17), Color(0.84, 0.17, 0.17), Color(0.98, 0.97, 0.94)]


## lot = {x0, z0, x1, z1, y（一楼地面）, low（地基底）, h, faces（临街面位掩码：1 北 -z / 2 东 +x / 4 南 +z / 8 西 -x）, seed}
## grade 有效 = 晴湾贴图齐了，换门牌和陈列；sit = 街面高度，每一档都给：坡上的店面按门前街面落地，不悬空（SCN-11）
static func build(g: RefCounted, lot: Dictionary, theme: String, lite: bool, grade := Callable(), sit := Callable()) -> void:
	var T: Dictionary = THEMES[theme]
	var r := RandomNumberGenerator.new()
	r.seed = int(lot["seed"])
	var x0: float = lot["x0"]
	var z0: float = lot["z0"]
	var x1: float = lot["x1"]
	var z1: float = lot["z1"]
	var y: float = lot["y"]
	var low: float = lot["low"]
	var h: float = lot["h"]
	var wl: Array = (T["walls"] as Array)[r.randi() % (T["walls"] as Array).size()]
	var office := r.randf() < (0.30 if theme == "pop" else 0.45)
	var wall: Color = M.dim(wl[1], r.randf_range(0.95, 1.03))
	var trim: Color = T["trim"]
	if float(wl[0]) == 4.0 or r.randf() < 0.4:
		trim = trim.lerp(wall, 0.35)
	var o: Array[Vector3] = [Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(x0, y, z0)]
	var ws: Array[float] = [x1 - x0, z1 - z0, x1 - x0, z1 - z0]
	var st := {"pop": theme=="pop", "grade": grade, "sit": sit, "dress":grade.is_valid(), "g": g, "T": T, "r": r, "wall": wall, "wl": float(wl[0]), "trim": trim, "office": office, "h": h, "lite": lite, "balcony": (not office) and r.randf() < 0.30}
	for i in 4:
		if y - low > 0.05:
			g.face(o[i] - Vector3(0, y - low, 0), US[i], ws[i], y - low, NS[i], M.STONE, Color(0.82, 0.82, 0.86))
		# 墙：底下一截压暗一点（接地感）
		g.face(o[i], US[i], ws[i], 4.2, NS[i], float(wl[0]), M.dim(wall, 0.86), wall)
		g.face(o[i] + Vector3(0, 4.2, 0), US[i], ws[i], h - 4.2, NS[i], float(wl[0]), wall)
		if (int(lot["faces"]) >> i) & 1:
			_street(st, o[i], US[i], NS[i], ws[i])
		else:
			_back(st, o[i], US[i], NS[i], ws[i])
	_roof(st, x0, z0, x1, z1, y + h)


static func _street(st: Dictionary, o: Vector3, u: Vector3, n: Vector3, w: float) -> void:
	var g: RefCounted = st["g"]
	var T: Dictionary = st["T"]
	var r: RandomNumberGenerator = st["r"]
	var trim: Color = st["trim"]
	var frame: Color = T["frame"]
	var h: float = st["h"]
	var lite: bool = st["lite"]
	# 一楼：1~2 家店
	var shops := 2 if w > 11.0 else 1
	var sw := w / float(shops)
	for s in shops:
		var a := o + u * (sw * float(s))
		var first: int = g.pos.size()
		var hi: int = (T["signs_h"] as Array)[r.randi() % (T["signs_h"] as Array).size()]
		var bg: Color = H_BG[hi]
		var showcase := float(DISPLAY[hi] + 1)
		var grade: Callable = st["grade"]
		var caption := -1
		if grade.is_valid():
			# 门牌按街面坐标固定，不随店铺随机陈设和画质切换。
			var address := a + u * (sw * .5)
			var seed_id := posmod(roundi(address.x*4.)*109 + roundi(address.z*4.)*83, 1061)
			var serial := posmod(floori(address.dot(u)*.235) + roundi(address.dot(n)*2.75),12)
			if seed_id % 6 != 0 or hi in [2,6,9,10,11]:
				var brand: int = (POP_STORE if st["pop"] else HILL_STORE)[serial]
				caption = brand + 12 * ((seed_id / 12) % 10)
				showcase = float(brand + 1)
				bg = Color.from_string(INK[brand],bg).darkened(.145)
		var kind := r.randf()
		var sc := Color(1, 1, 1, 1.0 - float(T["shop_e"]))
		var iw := sw - 0.9
		var ins := a + u * 0.45 + n * 0.05
		if kind < 0.45:
			g.pane(ins + Vector3(0, 0.35, 0), u, iw, 2.75, n, M.SHOP, sc, maxf(1.0, roundf(iw / 6.56)), showcase)
		elif kind < 0.78:
			g.pane(ins + Vector3(0, 0.1, 0), u, iw, 3.0, n, M.CAFE, sc, maxf(1.0, roundf(iw / 6.56)), showcase)
		else:
			var hw := iw * 0.5
			g.pane(ins + Vector3(0, 0.1, 0), u, hw - 0.15, 3.0, n, M.SHUTTER, Color(0.86, 0.90, 0.94) if r.randf() < 0.5 else M.dim(bg.lerp(Color.WHITE, 0.45), 1.0))
			g.pane(ins + u * hw + Vector3(0, 0.1, 0), u, hw, 3.0, n, M.CAFE, sc, 1.0, showcase)
		# 台阶沿 + 两侧壁柱
		_bar(g, a + u * 0.1 + n * 0.0, u, n, sw - 0.2, 0.22, 0.45, M.CONCRETE, Color(0.86, 0.85, 0.84))
		_bar(g, a, u, n, 0.42, 3.3, 0.28, float(st["wl"]), trim)
		_bar(g, a + u * (sw - 0.42), u, n, 0.42, 3.3, 0.28, float(st["wl"]), trim)
		# 门头：底板 + 招牌
		_bar(g, a + Vector3(0, 3.2, 0), u, n, sw, 1.05, 0.42, M.FLAT, bg)
		var sgw := minf(sw - 0.3, 4.0)
		var tint_sign := Color(1, 1, 1, 1.0 - float(T["sign_e"]))
		if caption < 0:
			g.sign_(a + u * ((sw - sgw) * 0.5) + n * 0.45 + Vector3(0, 3.24, 0), u, sgw, 0.97, n, 1, hi, tint_sign)
		else:
			var box_width := minf(sw-.26,7.83)
			g.pane(a + u * ((sw-box_width)*.5) + n*.457 + Vector3.UP*3.223,u,box_width,1.,n,M.SIGN,tint_sign,1.,float(caption+64))
		if r.randf() < 0.55:
			var aw: Color = (T["awn"] as Array)[r.randi() % (T["awn"] as Array).size()]
			var ns := maxi(3, roundi((sw - 0.6) / 0.62))
			var dw := (sw - 0.6) / float(ns)
			var wn := (n * 0.45 + Vector3.UP * 1.3).normalized()
			for k in ns:
				var c: Color = aw if k % 2 == 0 else Color(0.98, 0.97, 0.94)
				var p := a + u * (0.3 + dw * float(k))
				g.slab(p + n * 1.55 + Vector3(0, 2.72, 0), p + u * dw + n * 1.55 + Vector3(0, 2.72, 0), p + u * dw + n * 0.3 + Vector3(0, 3.18, 0), p + n * 0.3 + Vector3(0, 3.18, 0), wn, M.FLAT, c)
				g.face(p + n * 1.55 + Vector3(0, 2.44, 0), u, dw, 0.28, n, M.FLAT, M.dim(c, 0.9))
		var sit: Callable = st["sit"]
		if sit.is_valid():
			g.fit_storefront(first, a, u, n, sw, sit)
	# 楼上
	var fl := 3.2
	var nf := maxi(1, int((h - 4.4) / fl))
	fl = (h - 4.5) / float(nf)
	var bays := maxi(1, int((w - 0.8) / 2.9))
	var bw := (w - 0.8) / float(bays)
	var ac_c := Color(0.90, 0.91, 0.92)
	var blade_u := 0.9 if r.randf() < 0.5 else w - 0.9
	for f in nf:
		var fy := 4.4 + fl * float(f)
		if not lite or f == 0:
			_bar(g, o + Vector3(0, fy - 0.06, 0), u, n, w, 0.2, 0.12, M.FLAT, trim)
		if bool(st["balcony"]) and f % 2 == 0:
			_bar(g, o + u * 0.5 + Vector3(0, fy, 0), u, n, w - 1.0, 0.18, 1.2, M.CONCRETE, trim)
			g.face(o + u * 0.5 + n * 1.2 + Vector3(0, fy + 0.18, 0), u, w - 1.0, 0.85, n, M.METAL, (st["wall"] as Color).lerp(Color.WHITE, 0.4))
			g.face(o + u * (w - 0.5) + n * 1.17 + Vector3(0, fy + 0.18, 0), -u, w - 1.0, 0.85, -n, M.METAL, trim)
			_bar(g, o + u * 0.45 + n * 1.12 + Vector3(0, fy + 1.0, 0), u, n, w - 0.9, 0.09, 0.14, M.FLAT, frame)
		for b in bays:
			var lit := r.randf() < float(T["lit"])
			var tint := Color(1, 1, 1)
			if lit:
				tint = Color(1.0, 0.86, 0.60) if r.randf() < 0.75 else Color(0.80, 0.90, 1.0)
				tint.a = 1.0 - float(T["win_e"])
			elif float(T["lit"]) > 0.0:
				tint = Color(0.52, 0.56, 0.74)
			var cx := 0.4 + bw * (float(b) + 0.5)
			if bool(st["office"]):
				var ww := bw - 0.34
				g.pane(o + u * (cx - ww * 0.5) + n * 0.04 + Vector3(0, fy + 0.55, 0), u, ww, fl - 1.0, n, M.WIN_OFFICE, tint)
			else:
				var ww2 := minf(bw - 0.9, 1.9)
				var wh := minf(fl - 1.5, 1.65)
				var p2 := o + u * (cx - ww2 * 0.5) + Vector3(0, fy + 0.85, 0)
				g.pane(p2 + n * 0.04, u, ww2, wh, n, M.WIN_HOME, tint)
				# 在两档里保持一样的随机取值顺序。手机不画这台外机，但角店的第二面、窗灯和楼顶仍要对齐。
				var can_place := r.randf()<.22 if (not lite or bool(st["dress"])) else false
				if not lite:
					_bar(g, p2 - u * 0.12 + Vector3(0, -0.14, 0), u, n, ww2 + 0.24, 0.14, 0.24, M.FLAT, trim)
					_bar(g, p2 - u * 0.08 + Vector3(0, wh, 0), u, n, ww2 + 0.16, 0.12, 0.18, M.FLAT, trim)
					if can_place and not bool(st["balcony"]):
						var pa := o + u * (cx + ww2 * 0.5 - 0.75) + Vector3(0, fy + 0.12, 0)
						_bar(g, pa, u, n, 0.82, 0.56, 0.42, M.FLAT, ac_c)
						g.face(pa + u * 0.1 + n * 0.455 + Vector3(0, 0.08, 0), u, 0.42, 0.4, n, M.FLAT, Color(0.50, 0.54, 0.62))
	# 竖招牌：探出街面、两面有字
	if w > 5.0 and h > 8.5 and r.randf() < 0.8:
		var vi: int = (T["signs_v"] as Array)[r.randi() % (T["signs_v"] as Array).size()]
		var vh := clampf(h - 6.0, 3.6, 6.4)
		var vw := vh * 0.25
		var c0 := o + u * blade_u + n * 0.35 + Vector3(0, 4.9, 0)
		var sc2 := Color(1, 1, 1, 1.0 - float(T["sign_e"]))
		g.sign_(c0 + u * 0.14 + n * vw, -n, vw, vh, u, 0, vi, sc2)
		g.sign_(c0 - u * 0.14, n, vw, vh, -u, 0, vi, sc2)
		g.face(c0 - u * 0.14 + n * vw, u, 0.28, vh, n, M.FLAT, frame)
		for k in 2:
			g.beam(c0 + Vector3(0, 0.6 + (vh - 1.2) * float(k), 0) - n * 0.4, c0 + Vector3(0, 0.6 + (vh - 1.2) * float(k), 0), 0.1, 0.1, M.FLAT, frame)
	# 大海报：压在二三楼（办公楼不贴，免得盖窗）
	if w > 9.0 and h > 13.0 and r.randf() < 0.28:
		var pw := minf(w * 0.5, 5.6)
		var po := o + u * ((w - pw) * 0.5) + Vector3(0, 5.2, 0)
		_bar(g, po - u * 0.15 - Vector3(0, 0.15, 0), u, n, pw + 0.3, pw + 0.3, 0.3, M.FLAT, frame)
		g.sign_(po + n * 0.34, u, pw, pw, n, 2, (r.randi() % 8) + (8 if float(T["lit"]) > 0.0 else 0), Color(1, 1, 1, 1.0 - float(T["sign_e"])))


static func _back(st: Dictionary, o: Vector3, u: Vector3, n: Vector3, w: float) -> void:
	var g: RefCounted = st["g"]
	var r: RandomNumberGenerator = st["r"]
	var h: float = st["h"]
	var T: Dictionary = st["T"]
	var nf := maxi(1, int((h - 1.2) / 3.2))
	var nb := maxi(1, int(w / 4.6))
	for f in nf:
		for b in nb:
			if r.randf() < 0.35:
				continue
			var lit := r.randf() < float(T["lit"]) * 0.7
			var tint := Color(1.0, 0.86, 0.60, 1.0 - float(T["win_e"])) if lit else (Color(0.52, 0.56, 0.74) if float(T["lit"]) > 0.0 else Color(1, 1, 1))
			g.pane(o + u * (w * (float(b) + 0.5) / float(nb) - 0.7) + n * 0.04 + Vector3(0, 1.2 + 3.2 * float(f), 0), u, 1.4, 1.2, n, M.WIN_HOME, tint)
	# 空墙上刷一张大广告画（缺口 / 后院看进去不至于一面白墙）
	if w > 7.5 and h > 8.0 and r.randf() < 0.6:
		var pw := minf(w - 2.0, 6.0)
		var po := o + u * ((w - pw) * 0.5) + Vector3(0, 1.6, 0)
		_bar(g, po - u * 0.12 - Vector3(0, 0.12, 0), u, n, pw + 0.24, pw + 0.24, 0.12, M.FLAT, T["frame"])
		g.sign_(po + n * 0.15, u, pw, pw, n, 2, (r.randi() % 8) + (8 if float(T["lit"]) > 0.0 else 0), Color(1, 1, 1, 1.0 - 0.5 * float(T["sign_e"])))
	if not bool(st["lite"]):
		_bar(g, o + u * 0.5, u, n, 0.16, h, 0.16, M.FLAT, M.dim(st["trim"], 0.86))


static func _roof(st: Dictionary, x0: float, z0: float, x1: float, z1: float, y: float) -> void:
	var g: RefCounted = st["g"]
	var r: RandomNumberGenerator = st["r"]
	var trim: Color = st["trim"]
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var wx := x1 - x0
	var wz := z1 - z0
	var fc: Color = [Color(0.78, 0.82, 0.84), Color(0.50, 0.74, 0.66), Color(0.86, 0.60, 0.50), Color(0.70, 0.74, 0.84), Color(0.92, 0.84, 0.70)][r.randi() % 5]
	g.slab(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, M.CONCRETE, fc)
	# 压顶两头收在山墙里 3 厘米：伸出去两栋挨着会打架，齐平又和山墙同面（SCN-11）
	for e: Array in [[Vector3(cx, y - 0.25, z0 + 0.1), Vector3(wx - 0.06, 0.75, 0.3)], [Vector3(cx, y - 0.25, z1 - 0.1), Vector3(wx - 0.06, 0.75, 0.3)],
			[Vector3(x0 + 0.1, y - 0.25, cz), Vector3(0.3, 0.75, wz - 0.4)], [Vector3(x1 - 0.1, y - 0.25, cz), Vector3(0.3, 0.75, wz - 0.4)]]:
		g.box(e[0], e[1], 0.0, M.FLAT, trim)
	if minf(wx, wz) < 7.0:
		return
	# 楼梯间 + 水箱 + 外机
	var hx := cx + r.randf_range(-0.2, 0.2) * wx
	g.box(Vector3(hx, y, cz - wz * 0.2), Vector3(3.2, 2.5, 2.8), 0.0, float(st["wl"]), st["wall"], Color(0, 0, 0, -1), M.CONCRETE, fc)
	if bool(st["lite"]):
		return
	if r.randf() < 0.55:
		var p := Vector3(cx - wx * 0.22, y, cz + wz * 0.2)
		for k in 4:
			g.box(p + Vector3(0.8 if k % 2 == 0 else -0.8, 0, 0.8 if k < 2 else -0.8), Vector3(0.14, 1.2, 0.14), 0.0, M.FLAT, Color(0.5, 0.52, 0.6))
		g.prism(p + Vector3(0, 1.2, 0), 10, 1.15, 1.15, 1.9, M.METAL, Color(0.92, 0.90, 0.84), Color(0.97, 0.96, 0.92), true, true)
	for k in r.randi_range(1, 3):
		g.box(Vector3(cx + wx * 0.22, y, cz + wz * 0.28 - float(k) * 1.5), Vector3(1.3, 1.0, 1.0), 0.0, M.FLAT, Color(0.80, 0.82, 0.86), Color(0.92, 0.93, 0.94))


## 贴墙突出来的一条（正面 + 两侧 + 顶 + 底）：o 左下角、宽 w 高 h、突出 d
static func _bar(g: RefCounted, o: Vector3, u: Vector3, n: Vector3, w: float, h: float, d: float, layer: float, c: Color) -> void:
	var up := Vector3(0, h, 0)
	g.face(o + n * d, u, w, h, n, layer, c)
	g.face(o, n, d, h, -u, layer, M.dim(c, 0.94))
	g.face(o + u * w + n * d, -n, d, h, u, layer, M.dim(c, 0.94))
	g.slab(o + n * d + up, o + u * w + n * d + up, o + u * w + up, o + up, Vector3.UP, layer, c)
	if o.y > -1.0e6 and h < 2.0:
		g.slab(o + n * d, o + u * w + n * d, o + u * w, o, Vector3.DOWN, layer, M.dim(c, 0.82))

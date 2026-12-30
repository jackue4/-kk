extends Node3D
## SF-01 金门大桥（程序化搭）：桥面中线 / 高度 / 塔位来自 content/map_sfgate/data/meta.json 的 bridge 段（OSM 桥线 + 3DEP 地形 + 公开尺寸）。
## 搭：桥面（路面 + 人行道 + 车道线 + 栏杆）、两侧加劲桁架、两座塔（两条腿分四段收分 + 竖肋 + 门式横梁 + 桥面下 X 撑 + 鞍座罩）、
## 两根主缆（主跨抛物线 + 边跨）、吊索、两头锚碇、引桥墩柱、Fort Point 上空的钢拱。
## 碰撞：桥面 / 塔腿 / 横梁 / 墩柱 / 锚碇已由 SfData 从共享碰撞表读入（人能在桥面上走、在塔里穿、在桥下飞）。
## 故意不写 class_name：用 preload 引用。

const SfGeo := preload("res://scripts/sfgate/sf_geo.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const SfWreck := preload("res://scripts/sfgate/sf_wreck.gd")

## 2026-12-14 SF-02 战损大桥：桥面比真实尺寸（meta 里的 27.4 米）宽这么多 —— 40 米、八车道，打架的地方大一倍。
## 两根主缆 / 塔腿 / 锚碇上的塔墩跟着往外挪同样的距离（塔高、跨度、桥面高度不变）。
const WIDEN := 12.6
const WALK_W := 4.0              # 两边人行道各这么宽（路面 = 桥宽 − 2 × 它）
const LANES := 8

# 国际橙（International Orange，#C0362C），三渲二里提亮一点、受光面更像动画里的朱橙
const ORANGE := Color(0.86, 0.29, 0.19)
const ORANGE_D := Color(0.66, 0.21, 0.15)       # 桥面底板 / 桁架里侧
const CONCRETE := Color(0.80, 0.78, 0.74)
const ROAD := Color(0.459, 0.467, 0.49)       # SCN-12：和 sf_ground 的沥青、sf_props / sf_boss/se_deck 的 ROAD 同色
const WALK := Color(0.76, 0.75, 0.725)
const LINE := Color(0.88, 0.88, 0.87)
const LINE_Y := Color(0.96, 0.80, 0.26)

var _staged := false             # 仅分帧路径省去桥面平涂不读的通道，保留原版对照。
var data                         # SfData（不标类型：动态调它的方法）
var br: Dictionary
var deck: Array = []             # [Vector3(x, deck_y, z), kind]
var deck_s := PackedFloat32Array()   # 每个点的弧长
var tris := 0
var mobile := false
var deck_w := 27.4               # 桥面总宽（meta 的真实宽度 + WIDEN）
var cable_gap := 27.4            # 两根主缆的间距（同上）
var holes: Array = []            # 桥面破洞 [s0, s1, u0, u1]（SfWreck.HOLES，u = 横向偏移、正的在西侧）
var cut_hangers: Array = []      # 被炸断的吊索 [s, 哪一侧 ±1, 主缆高度]（SfWreck 拿去画断茬 / 垂下来的那截）
var wreck: Node3D                # 战损布景（sf_wreck.gd）
var _cs := PackedFloat32Array()  # 两座塔 / 两头锚碇的弧长 [s_tn, s_ts, s_an, s_as]


# 分帧时先跑桥线和战损布局。吊索断点影响后续随机数，必须在第一件残骸之前算完。
func build(d, staged := false) -> void:
	_staged = staged
	data = d
	br = d.meta["bridge"]
	deck_w = float(br["deck_w"]) + WIDEN
	cable_gap = float(br["cable_gap"]) + WIDEN
	holes = SfWreck.HOLES
	for p: Array in br["deck"]:
		deck.append([Vector3(float(p[0]), float(p[2]), float(p[1])), int(p[3])])
	var s := 0.0
	for i in deck.size():
		if i > 0:
			s += _p(i).distance_to(_p(i - 1))
		deck_s.append(s)
	if staged:
		_cables(null)
		_add_wreck(true)
		return
	_build_structure()


func _build_structure() -> void:
	for job in visual_jobs():
		job.call()
	_add_wreck(false)


func _add_wreck(staged: bool) -> void:
	wreck = SfWreck.new()
	wreck.name = "Wreck"
	add_child(wreck)
	wreck.call("build", self, data, mobile, staged)
	tris += int(wreck.get("tris"))


# 按原来的切块位置划分任务，桁架跨块的最后一对端点留给下一段，避免接缝缺梁。
func visual_jobs() -> Array[Callable]:
	var jobs: Array[Callable] = []
	var mat := CityCel.flat(Color.WHITE, {"vcol": true})
	var first := 0
	for i in deck.size() - 1:
		if deck_s[i + 1] - deck_s[first] > 240.0 or i == deck.size() - 2:
			jobs.append(_deck_part.bind(mat, first, i + 1))
			first = i + 1
	var cursor := {"s": 0.0, "prev": []}
	var s := 0.0
	var start := 0.0
	while s <= deck_s[-1]:
		if s - start > 240.0:
			jobs.append(_truss_all.bind(mat, cursor))
			start = s
		s += 7.6
	jobs.append(_truss_all.bind(mat, cursor))
	for tw: String in ["tower_n", "tower_s"]:
		jobs.append(_tower_part.bind(mat, tw))
	jobs.append(_cable_part.bind(mat))
	jobs.append(_pier_part.bind(mat))
	return jobs


func _deck_part(mat: Material, begin: int, end: int) -> void:
	var g := SfGeo.new()
	for i in range(begin, end):
		_deck_seg(g, i)
	_emit(g, mat, "Deck")


func _tower_part(mat: Material, tw: String) -> void:
	var g := SfGeo.new()
	_tower(g, Vector2(br[tw][0], br[tw][1]), tw == "tower_s")
	_emit(g, mat, "Tower")


func _cable_part(mat: Material) -> void:
	# 同步布局已用过一遍断点，显示阶段重新填充，避免重复登记。
	cut_hangers.clear()
	var g := SfGeo.new()
	_cables(g)
	_emit(g, mat, "Cables")


func _pier_part(mat: Material) -> void:
	var g := SfGeo.new()
	for an: String in ["anchor_n", "anchor_s"]:
		_anchor(g, Vector2(br[an][0], br[an][1]), 1.0 if an == "anchor_s" else 0.0)
	_piers(g)
	_emit(g, mat, "Piers")


## 路面半宽（车道部分）
func road_hw() -> float:
	return deck_w * 0.5 - WALK_W


## (s, u) 是不是落在破洞里（m = 往洞外多算的一圈）
func in_hole(s: float, u: float, m := 0.0) -> bool:
	for h: Array in holes:
		if s > float(h[0]) - m and s < float(h[1]) + m and u > float(h[2]) - m and u < float(h[3]) + m:
			return true
	return false


func _emit(g: Object, mat: Material, nm: String) -> void:
	if g.count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = nm
	# 桥面有贴地标线，主缆、桥墩跨度大，保留位置精度；短桁架和塔身可局部量化。
	mi.mesh = g.mesh(_staged, _staged and nm in ["Truss", "Tower"], _staged)
	mi.material_override = mat
	add_child(mi)
	tris += g.idx.size() / 3


func _p(i: int) -> Vector3:
	return deck[i][0]


func _axis() -> Vector2:
	return Vector2(float(br["axis"][0]), float(br["axis"][1]))


## 弧长 s 处的桥面中线点（含高度）和水平方向
func at_s(s: float) -> Array:
	s = clampf(s, 0.0, deck_s[deck_s.size() - 1])
	var i := deck_s.bsearch(s)
	i = clampi(i, 1, deck_s.size() - 1)
	var a := _p(i - 1)
	var b := _p(i)
	var f := (s - deck_s[i - 1]) / maxf(deck_s[i] - deck_s[i - 1], 0.001)
	var d := Vector2(b.x - a.x, b.z - a.z).normalized()
	return [a.lerp(b, f), d, int(deck[i][1])]


## 塔 / 锚碇的弧长（投影到中线上找最近点）
func s_of(xz: Vector2) -> float:
	var best := 0.0
	var bd := INF
	for i in deck.size():
		var p := _p(i)
		var dd := Vector2(p.x, p.z).distance_squared_to(xz)
		if dd < bd:
			bd = dd
			best = deck_s[i]
	return best


# ---------- 桥面 ----------

func _deck_seg(g: Object, i: int) -> void:
	var a := _p(i)
	var b := _p(i + 1)
	var dir := Vector2(b.x - a.x, b.z - a.z)
	var ln := dir.length()
	if ln < 0.01:
		return
	dir /= ln
	var r := Vector3(-dir.y, 0, dir.x)          # 横向
	var hw := deck_w * 0.5
	var rw := hw - WALK_W
	var s0 := deck_s[i]
	var s1 := deck_s[i + 1]
	# 破洞：沿桥按洞的两头切开，每一小段再横着把洞扣掉，剩下的一条条各自画。碰撞已在烘焙时按同一组边界切开
	var cuts: Array[float] = [s0, s1]
	var hs: Array = []
	for h: Array in holes:
		if float(h[1]) > s0 and float(h[0]) < s1:
			hs.append(h)
			for k in 2:
				var c := float(h[k])
				if c > s0 + 0.01 and c < s1 - 0.01:
					cuts.append(c)
	cuts.sort()
	# 段与段之间的接缝：两头各往外多伸 0.3 米，免得转弯处露缝
	var ext := Vector3(dir.x, 0, dir.y) * 0.3
	var lw := 0.16
	for k in cuts.size() - 1:
		var c0 := cuts[k]
		var c1 := cuts[k + 1]
		if c1 - c0 < 0.01:
			continue
		var sm := (c0 + c1) * 0.5
		var iv: Array = [[-hw, hw]]
		for h: Array in hs:
			if float(h[0]) < sm and float(h[1]) > sm:
				iv = _cut(iv, float(h[2]), float(h[3]))
		var pa := a.lerp(b, (c0 - s0) / (s1 - s0))
		var pb := a.lerp(b, (c1 - s0) / (s1 - s0))
		var pa2 := (pa - ext) if k == 0 else pa
		var pb2 := (pb + ext) if k == cuts.size() - 2 else pb
		for v: Array in iv:
			_deck_strip(g, pa, pb, pa2, pb2, r, dir, float(v[0]), float(v[1]))
		# 实线：路中间一对黄线、两边贴路缘各一条白线（洞上不画）
		for e: Array in [[-0.24, 1], [0.24, 1], [-(rw - 0.4), 0], [rw - 0.4, 0]]:
			var off := float(e[0])
			if _covered(iv, off, 0.3):
				var lc := LINE_Y if int(e[1]) == 1 else LINE
				var q0 := pa2 + r * off + Vector3(0, 0.03, 0)
				var q1 := pb2 + r * off + Vector3(0, 0.03, 0)
				g.quad(q0 - r * lw * 0.6, q1 - r * lw * 0.6, q1 + r * lw * 0.6, q0 + r * lw * 0.6, Vector3.UP, lc)
	# 车道线：每个方向四条车道、三条虚线，3 米划 / 6 米空，按全局弧长定相位
	for li in LANES - 1:
		if li == LANES / 2 - 1:
			continue
		var off2 := -rw + (rw * 2.0) * float(li + 1) / float(LANES)
		var t := ceilf(s0 / 9.0) * 9.0
		while t < s1:
			if not in_hole(t + 1.5, off2, 0.6):
				var f0 := (t - s0) / (s1 - s0)
				var f1 := minf((t + 3.0 - s0) / (s1 - s0), 1.0)
				var p0 := a.lerp(b, f0) + r * off2 + Vector3(0, 0.03, 0)
				var p1 := a.lerp(b, f1) + r * off2 + Vector3(0, 0.03, 0)
				g.quad(p0 - r * lw, p1 - r * lw, p1 + r * lw, p0 + r * lw, Vector3.UP, LINE)
			t += 9.0


## 一条桥面（沿桥 pa → pb，横向 u0 … u1）：路面 / 人行道 / 栏杆（只有贴着桥边才有）/ 底板 + 碰撞盒
func _deck_strip(g: Object, pa: Vector3, pb: Vector3, pa2: Vector3, pb2: Vector3, r: Vector3, dir: Vector2, u0: float, u1: float) -> void:
	var hw := deck_w * 0.5
	var rw := hw - WALK_W
	var td := float(br["truss_d"])
	var ln := Vector2(pb.x - pa.x, pb.z - pa.z).length()
	# 只生成可见部分，斜顶和洞口接缝由离线表统一给两端使用。
	var dn := Vector3(0, -0.9, 0)
	g.kind = 2.0
	# 路面（车道部分）
	var lo := maxf(u0, -rw)
	var hi := minf(u1, rw)
	if hi - lo > 0.01:
		g.hexa([pa2 + r * lo + dn, pb2 + r * lo + dn, pb2 + r * hi + dn, pa2 + r * hi + dn],
				[pa2 + r * lo, pb2 + r * lo, pb2 + r * hi, pa2 + r * hi], ROAD, true)
	# 两边人行道（高出 0.25 米）+ 外侧栏杆
	for sd: float in [-1.0, 1.0]:
		var w0 := maxf(u0, rw) if sd > 0.0 else maxf(u0, -hw)
		var w1 := minf(u1, hw) if sd > 0.0 else minf(u1, -rw)
		if w1 - w0 > 0.01:
			var up := Vector3(0, 0.25, 0)
			g.hexa([pa2 + r * w0 + dn, pb2 + r * w0 + dn, pb2 + r * w1 + dn, pa2 + r * w1 + dn],
					[pa2 + r * w0 + up, pb2 + r * w0 + up, pb2 + r * w1 + up, pa2 + r * w1 + up], WALK, true)
		var edge := (u1 >= hw - 0.01) if sd > 0.0 else (u0 <= -hw + 0.01)
		if not edge:
			continue
		# 栏杆：扶手 + 立柱（每 4.5 米一根）
		var rr := r * sd * (hw - 0.15)
		g.beam(pa2 + rr + Vector3(0, 1.35, 0), pb2 + rr + Vector3(0, 1.35, 0), 0.16, ORANGE)
		g.beam(pa2 + rr + Vector3(0, 0.75, 0), pb2 + rr + Vector3(0, 0.75, 0), 0.08, ORANGE)
		var np := maxi(int(ln / 4.5), 1)
		for k in np:
			var f := (float(k) + 0.5) / float(np)
			var p := pa.lerp(pb, f) + rr
			g.vbox(p.x, p.z, dir, 0.09, 0.09, p.y + 0.25, p.y + 1.43, ORANGE)
	# 桥面底板（从下面看是一整片深橙）
	var bot := Vector3(0, -td, 0)
	g.quad(pa2 + r * u0 + bot, pb2 + r * u0 + bot, pb2 + r * u1 + bot, pa2 + r * u1 + bot, Vector3.DOWN, ORANGE_D)


## 从一组横向区间里扣掉 u0 … u1
static func _cut(iv: Array, u0: float, u1: float) -> Array:
	var out: Array = []
	for v: Array in iv:
		var a := float(v[0])
		var b := float(v[1])
		if u1 <= a or u0 >= b:
			out.append(v)
			continue
		if u0 - a > 0.05:
			out.append([a, u0])
		if b - u1 > 0.05:
			out.append([u1, b])
	return out


static func _covered(iv: Array, u: float, m: float) -> bool:
	for v: Array in iv:
		if u > float(v[0]) + m and u < float(v[1]) - m:
			return true
	return false


## 两侧加劲桁架：上弦 / 下弦沿全长，竖杆每 7.6 米、斜杆 N 字
func _truss_all(mat: Material, cursor: Dictionary) -> void:
	var td := float(br["truss_d"])
	var hw := deck_w * 0.5 - 0.4
	var total := deck_s[deck_s.size() - 1]
	var g := SfGeo.new()
	var s: float = cursor.s
	var step := 7.6
	var prev: Array = cursor.prev
	var seg0 := s - step if s > 0.0 else 0.0
	while s <= total:
		var q := at_s(s)
		var c: Vector3 = q[0]
		var d: Vector2 = q[1]
		var r := Vector3(-d.y, 0, d.x)
		var cur: Array = []
		for sd: float in [-1.0, 1.0]:
			var top := c + r * sd * hw + Vector3(0, -0.9, 0)
			var bot := c + r * sd * hw + Vector3(0, -td, 0)
			cur.append([top, bot])
			g.beam(top, bot, 0.5, ORANGE)
		if not prev.is_empty():
			for k in 2:
				var pt: Vector3 = prev[k][0]
				var pb: Vector3 = prev[k][1]
				var ct: Vector3 = cur[k][0]
				var cb: Vector3 = cur[k][1]
				g.beam(pt, ct, 0.7, ORANGE)
				g.beam(pb, cb, 0.7, ORANGE)
				g.beam(pt if int(s / step) % 2 == 0 else pb, cb if int(s / step) % 2 == 0 else ct, 0.35, ORANGE)
			# 下弦之间的横梁
			g.beam(cur[0][1], cur[1][1], 0.45, ORANGE_D)
		prev = cur
		if s - seg0 > 240.0:
			_emit(g, mat, "Truss")
			cursor.s = s + step
			cursor.prev = prev
			return
		s += step
	_emit(g, mat, "Truss")


# ---------- 塔 ----------

func _tower(g: Object, c: Vector2, broken := false) -> void:
	var ax := _axis()                         # 沿桥（北 → 南）
	var r := Vector2(-ax.y, ax.x)             # 横桥
	var gap := cable_gap * 0.5
	var top := float(br["tower_h"])
	var dk := float(br["deck_tower"])
	var ground: float = data.terrain(c.x, c.y)
	var pier_top := maxf(ground, 0.0) + 8.0
	# 塔墩：水里的是混凝土大墩（南塔有一圈护舷），岸上的是墩座
	var pb := minf(ground, -3.0) - 2.0
	g.kind = 2.0
	g.vbox(c.x, c.y, ax, 26.0, gap + 12.0, pb, pier_top, CONCRETE, true)
	# 两条腿：四段收分（沿桥 × 横桥 的半宽），竖肋
	var stages := [[pier_top, dk + 8.0, 8.4, 5.4], [dk + 8.0, 136.0, 7.6, 4.9], [136.0, 178.0, 6.8, 4.4], [178.0, top - 6.0, 6.0, 3.9]]
	for sd: float in [-1.0, 1.0]:
		var lc := c + r * sd * gap
		for st: Array in stages:
			var y0: float = st[0]
			var y1: float = st[1]
			var hx: float = st[2]
			var hz: float = st[3]
			g.vbox(lc.x, lc.y, ax, hx, hz, y0, y1, ORANGE, true)
			# 竖肋：沿桥方向的两面（桥面上看得见的正立面）各三条，凸出 0.6 米；横桥的两面各两条
			for fs: float in [-1.0, 1.0]:
				for k in 3:
					var o := (float(k) - 1.0) * hz * 0.62
					var fc := lc + ax * fs * (hx + 0.3) + r * o
					g.vbox(fc.x, fc.y, ax, 0.3, 0.55, y0, y1, ORANGE, true)
				for k in 2:
					var o2 := (float(k) - 0.5) * hx * 0.9
					var fc2 := lc + r * fs * (hz + 0.3) + ax * o2
					g.vbox(fc2.x, fc2.y, ax, 0.55, 0.3, y0, y1, ORANGE, true)
			# 收分处一圈台阶（墨线会描出来）
			g.vbox(lc.x, lc.y, ax, hx + 0.9, hz + 0.9, y1 - 1.2, y1, ORANGE)
		# 鞍座罩：腿顶上一块，主缆从这里过
		g.vbox(lc.x, lc.y, ax, 5.0, 3.2, top - 6.0, top, ORANGE)
		g.vbox(lc.x, lc.y, ax, 3.6, 2.4, top, top + 1.2, ORANGE_D)
	# 门式横梁（桥面以上四道，最上面一道最厚、带阶梯装饰）
	var struts := [[top - 20.0, top - 6.0, 4.2], [168.0, 176.0, 3.4], [128.0, 135.0, 3.4], [dk + 34.0, dk + 41.0, 3.4]]
	var inner := gap - 4.0
	for st2: Array in struts:
		var y0b: float = st2[0]
		var y1b: float = st2[1]
		var hxb: float = st2[2]
		if broken and st2 == struts[3]:
			# 被打断的那道：两头各剩一截（长短不一），断口一级级缩进去；中间 SfWreck.STRUT_GAP 那段掉下去了
			for e: Array in [[-inner, float(SfWreck.STRUT_GAP[0]), 1.0], [float(SfWreck.STRUT_GAP[1]), inner, -1.0]]:
				var e0: float = e[0]
				var e1: float = e[1]
				var sc := c + r * ((e0 + e1) * 0.5)
				g.vbox(sc.x, sc.y, r, (e1 - e0) * 0.5, hxb, y0b, y1b, ORANGE, false)
				var tip := e1 if float(e[2]) > 0.0 else e0
				for k in 3:
					var tl := 0.8 + 0.9 * float(k)
					var tc := c + r * (tip + float(e[2]) * tl * 0.5)
					g.vbox(tc.x, tc.y, r, tl * 0.5, hxb * (0.8 - 0.22 * float(k)), y0b + 1.1 * float(k), y1b - 0.6 - 1.2 * float(k), ORANGE_D, false)
			continue
		g.vbox(c.x, c.y, r, inner, hxb, y0b, y1b, ORANGE)
		# 横梁正面的阶梯装饰（凹进去的一格，墨线描）
		for fs2: float in [-1.0, 1.0]:
			var fc3 := c + ax * fs2 * (hxb + 0.25)
			g.vbox(fc3.x, fc3.y, r, inner * 0.72, 0.25, y0b + 1.6, y1b - 1.6, ORANGE_D)
	# 桥面下：托住桥面的横梁 + X 撑
	var yb := dk - float(br["truss_d"]) - 2.0
	g.vbox(c.x, c.y, r, inner, 2.6, yb - 4.0, yb, ORANGE)
	var l0 := c - r * inner
	var l1 := c + r * inner
	for fs3: float in [-1.0, 1.0]:
		var o3 := ax * fs3 * 3.0
		var pa := Vector3(l0.x + o3.x, pier_top + 2.0, l0.y + o3.y)
		var pb2 := Vector3(l1.x + o3.x, yb - 4.0, l1.y + o3.y)
		var pc := Vector3(l1.x + o3.x, pier_top + 2.0, l1.y + o3.y)
		var pd := Vector3(l0.x + o3.x, yb - 4.0, l0.y + o3.y)
		g.beam(pa, pb2, 2.2, ORANGE)
		g.beam(pc, pd, 2.2, ORANGE)


# ---------- 主缆 / 吊索 ----------

func _cable_y(s: float, s_tn: float, s_ts: float, s_an: float, s_as: float) -> float:
	var top := float(br["tower_h"]) - 3.0
	var low := float(br["deck_mid"]) + 2.5
	var anc := float(br["deck_anchor"]) + 5.0
	if s >= s_tn and s <= s_ts:
		var f := (s - s_tn) / (s_ts - s_tn)
		return low + (top - low) * pow(2.0 * f - 1.0, 2.0)
	var f2: float
	if s < s_tn:
		f2 = (s - s_an) / (s_tn - s_an)
	else:
		f2 = (s_as - s) / (s_as - s_ts)
	f2 = clampf(f2, 0.0, 1.0)
	# 边跨：锚碇 → 塔顶的弦线往下垂一点
	return lerpf(anc, top, f2) - 10.0 * 4.0 * f2 * (1.0 - f2)


## 两座塔 / 两头锚碇的弧长 [s_tn, s_ts, s_an, s_as]
func key_s() -> PackedFloat32Array:
	if _cs.is_empty():
		for k: String in ["tower_n", "tower_s", "anchor_n", "anchor_s"]:
			_cs.append(s_of(Vector2(br[k][0], br[k][1])))
	return _cs


## 弧长 s 处主缆的高度
func cable_y(s: float) -> float:
	var ks := key_s()
	return _cable_y(s, ks[0], ks[1], ks[2], ks[3])


func _cables(g: Object) -> void:
	var ks := key_s()
	var s_tn := ks[0]
	var s_ts := ks[1]
	var s_an := ks[2]
	var s_as := ks[3]
	var gap := cable_gap * 0.5
	var hstep := float(br["hanger_step"])
	for sd: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		var s := s_an
		while g != null and s <= s_as + 0.01:
			var q := at_s(s)
			var c: Vector3 = q[0]
			var d: Vector2 = q[1]
			var off := Vector3(-d.y, 0, d.x) * sd * gap
			pts.append(Vector3(c.x, _cable_y(s, s_tn, s_ts, s_an, s_as), c.z) + off)
			s += 6.0
		if g != null:
			g.tube(pts, 0.6, 8, ORANGE)
		# 吊索：主跨 + 边跨，每 15.24 米一根，从主缆到桥面边
		var sh := s_an + hstep
		while sh < s_as - hstep * 0.5:
			if absf(sh - s_tn) > 9.0 and absf(sh - s_ts) > 9.0:
				var q2 := at_s(sh)
				var c2: Vector3 = q2[0]
				var d2: Vector2 = q2[1]
				var off2 := Vector3(-d2.y, 0, d2.x) * sd * gap
				var cy := _cable_y(sh, s_tn, s_ts, s_an, s_as)
				if SfWreck.hanger_cut(sh, sd):
					cut_hangers.append([sh, sd, cy])
				elif g != null and cy - c2.y > 1.5:
					g.vbox(c2.x + off2.x, c2.z + off2.z, d2, 0.14, 0.14, c2.y - 0.9, cy, ORANGE_D)
			sh += hstep


# ---------- 锚碇 / 引桥墩 / 拱 ----------

## broken：哪一侧（±1，0 = 都完好）的塔墩上半截塌了
func _anchor(g: Object, c: Vector2, broken := 0.0) -> void:
	var ax := _axis()
	var aw := 24.0 + WIDEN * 0.5             # 锚碇块横桥方向的半宽（跟着桥面加宽）
	var gr: float = data.terrain(c.x, c.y)
	var top := float(br["deck_anchor"]) + 8.0
	g.kind = 2.0
	var y_bot := minf(gr, 0.0) - 6.0
	var y_mid := lerpf(y_bot, top - 9.0, 0.55)
	var groove := Color(0.68, 0.66, 0.62)
	# 锚碇块：两层收分（下层宽、上层往里收 2 米），每层顶一圈压檐；正立面竖向凹槽（装饰艺术风的混凝土）
	g.vbox(c.x, c.y, ax, 22.0, aw, y_bot, y_mid, CONCRETE, true)
	g.vbox(c.x, c.y, ax, 22.8, aw + 0.8, y_mid - 1.4, y_mid, groove)
	g.vbox(c.x, c.y, ax, 20.0, aw - 2.0, y_mid, top - 9.0, CONCRETE, true)
	var r := Vector2(-ax.y, ax.x)
	for fs: float in [-1.0, 1.0]:
		for k in 9:
			var o := (float(k) - 4.0) * (aw / 4.6)
			var fp := c + ax * fs * 22.1 + r * o
			g.vbox(fp.x, fp.y, ax, 0.3, 0.9, y_bot, y_mid - 1.4, groove, true)
			var fp2 := c + ax * fs * 20.1 + r * o * 0.9
			g.vbox(fp2.x, fp2.y, ax, 0.3, 0.8, y_mid, top - 10.0, groove, true)
	# 锚碇上面两座装饰塔墩（桥面两侧，主缆从这里钻进去）：三段收分 + 竖槽 + 顶上一层压檐
	var gap := cable_gap * 0.5
	for sd: float in [-1.0, 1.0]:
		var p := c + r * sd * (gap + 1.5)
		g.vbox(p.x, p.y, ax, 7.0, 4.0, top - 9.0, top + 6.0, CONCRETE)
		for fs2: float in [-1.0, 1.0]:
			for k2 in 3:
				var fq := p + ax * fs2 * 7.05 + r * (float(k2) - 1.0) * 2.2
				g.vbox(fq.x, fq.y, ax, 0.2, 0.45, top - 8.0, top + 5.0, groove, true)
		if sd == broken:
			# 塌掉的那座：只剩下半截，断口参差（三块高低不一的茬）
			g.vbox(p.x - ax.x * 3.4, p.y - ax.y * 3.4, ax, 2.6, 3.4, top + 6.0, top + 9.4, CONCRETE)
			g.vbox(p.x + ax.x * 1.2, p.y + ax.y * 1.2, ax, 2.0, 3.4, top + 6.0, top + 7.6, CONCRETE)
			g.vbox(p.x + ax.x * 4.6, p.y + ax.y * 4.6, ax, 1.4, 2.4, top + 6.0, top + 8.3, groove)
			continue
		g.vbox(p.x, p.y, ax, 6.0, 3.4, top + 6.0, top + 14.0, CONCRETE)
		g.vbox(p.x, p.y, ax, 6.6, 3.9, top + 14.0, top + 15.2, groove)
		g.vbox(p.x, p.y, ax, 4.6, 2.6, top + 15.2, top + 18.0, CONCRETE)


## 引桥（kind 0）每 ~40 米一对钢柱；柱脚落在楼上（Fort Point 的炮台堡）就不立，那一段改成一道钢拱
func _piers(g: Object) -> void:
	var td := float(br["truss_d"])
	var hw := deck_w * 0.5 - 2.0
	var s_an := s_of(Vector2(br["anchor_n"][0], br["anchor_n"][1]))
	var s_as := s_of(Vector2(br["anchor_s"][0], br["anchor_s"][1]))
	var total := deck_s[deck_s.size() - 1]
	# 预装的引桥柱不能挡住自己的渲染位置，仍按原先每次一对的顺序避让。
	var before: int = data.first_pier
	var skipped: Array = []
	for side: int in 2:
		var s := s_an - 40.0 if side == 0 else s_as + 40.0
		while (s > 20.0) if side == 0 else (s < total - 20.0):
			var q := at_s(s)
			var c: Vector3 = q[0]
			var d: Vector2 = q[1]
			var r := Vector2(-d.y, d.x)
			var ok := true
			var feet := []
			for sd: float in [-1.0, 1.0]:
				var f := Vector2(c.x, c.z) + r * sd * hw
				var gy: float = maxf(data.terrain(f.x, f.y), -1.0)
				if data.solid_h(f.x, f.y, c.y - td - 1.0, before) > gy + 1.0:
					ok = false
				feet.append([f, gy])
			var low := c.y - td
			if not ok:
				skipped.append(s)
			elif low - maxf(feet[0][1], feet[1][1]) > 4.0:
				before += 2
				for ft: Array in feet:
					var fp: Vector2 = ft[0]
					g.vbox(fp.x, fp.y, d, 1.6, 1.6, float(ft[1]) - 1.0, low, ORANGE, true)
					# 柱脚混凝土座
					g.vbox(fp.x, fp.y, d, 2.6, 2.6, float(ft[1]) - 1.0, float(ft[1]) + 1.5, CONCRETE, true)
				var a3 := Vector3((feet[0][0] as Vector2).x, low - 1.0, (feet[0][0] as Vector2).y)
				var b3 := Vector3((feet[1][0] as Vector2).x, low - 1.0, (feet[1][0] as Vector2).y)
				g.beam(a3, b3, 1.6, ORANGE)
				# 两柱之间的 X 撑（柱子够高才加）
				var mid_y := (low + maxf(feet[0][1], feet[1][1])) * 0.5
				if low - mid_y > 8.0:
					g.beam(Vector3(a3.x, low - 2.0, a3.z), Vector3(b3.x, mid_y, b3.z), 0.7, ORANGE)
					g.beam(Vector3(b3.x, low - 2.0, b3.z), Vector3(a3.x, mid_y, a3.z), 0.7, ORANGE)
			s += -40.0 if side == 0 else 40.0
	# 跳过的那几根连成一段 → 一道钢拱（Fort Point 拱桥）
	if skipped.is_empty():
		return
	skipped.sort()
	var sa: float = skipped[0] - 40.0
	var sb: float = skipped[skipped.size() - 1] + 40.0
	for sd2: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		var n := 28
		var foot_a: Vector3 = at_s(sa)[0]
		var foot_b: Vector3 = at_s(sb)[0]
		var ga: float = data.terrain(foot_a.x, foot_a.z)
		var gb: float = data.terrain(foot_b.x, foot_b.z)
		for k in n + 1:
			var f2 := float(k) / float(n)
			var q2 := at_s(lerpf(sa, sb, f2))
			var c2: Vector3 = q2[0]
			var d2: Vector2 = q2[1]
			var off := Vector3(-d2.y, 0, d2.x) * sd2 * hw
			var base := lerpf(ga, gb, f2)
			var crown := c2.y - td - 1.0
			var y := base + (crown - base) * pow(sin(PI * f2), 0.55)
			pts.append(Vector3(c2.x, y, c2.z) + off)
		for k in n:
			g.beam(pts[k], pts[k + 1], 2.2, ORANGE, 3.0)
		# 拱上立柱（拱肋到桥面底）
		for k in range(2, n - 1, 2):
			var q3 := at_s(lerpf(sa, sb, float(k) / float(n)))
			var c3: Vector3 = q3[0]
			if c3.y - td - pts[k].y > 1.5:
				g.beam(pts[k], Vector3(pts[k].x, c3.y - td, pts[k].z), 0.8, ORANGE)

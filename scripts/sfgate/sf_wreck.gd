extends "res://scripts/sfgate/sf_props.gd"
## SF-02 战损大桥的布置（2026-12-14）：金门大桥桥面上从南到北十几个「段落」怎么摆。零件在 sf_props.gd。
## 用户原话：「给旧金山的桥上加入一些细节，我想要加入一些战斗场景的关卡布局，模拟一下战斗损坏的大桥，有一些破损的车，石柱，
## 倒塌的障碍物等……尽可能的将这个桥做的更丰富一点……桥可以再宽一点」。
##
## 布局的想法（参考了 COD:AW「Collapse」、L4D2「The Parish」大桥、Halo 2「Metropolis」、HL2「Highway 17」、Gears 的战斗碗）：
##   · 沙漏节奏：搜打撤的桥面刷怪点每 120 米一处（sf_raid_geo.extra_camps），那一圈留成**空场**（打架的地方不放东西）；
##     两个空场中间放一处**段落**（窄口 / 掩体群 / 高台），所以一路是「空场 → 段落 → 空场」；
##   · 密度从两头往中间加：南引桥是逃难堵车 + 军方检查站（东西多但都完好）→ 边跨开始有翻车、弹坑 → 主跨是击毁的车队、
##     坠机、集装箱街垒、岩柱林，正中间**东半幅桥面整个塌了**；
##   · 每处损伤都围着一件事摆：南塔横梁被打断砸在桥面上、一号弹坑炸断了三根吊索、直升机坠毁点的焦痕和甩出去的尾梁…；
##   · 矮车当掩体、巴士 / 集装箱 / 挂车顶上能站（高台）；破洞放在场地边上、离刷怪点至少 25 米，洞里看得见桁架和海，
##     掉下去落到海面、能从洞里飞上来；断桥那段留了两根能走的钢梁；
##   · 岩柱：按「修士在桥上斗法、土系法术从桥面底下顶上来的石柱」做的（我定的解读，用户只说了「石柱」）。
## 2026-12-14 第二轮（负责人：「模型精度不够……miniw_assets 里有没有适配的拿来用」）：_models / _models_north 里摆的是从资源库烘出来的模型 ——
##   本关的怪是「铁穹」的机器（ex_mobs 的 sf_*），所以桥上躺的是它们的残骸：打瘫的铁穹巨像（断桥南面）、从桥面底下钻上来的裂地战车（几处弹坑）、
##   被打倒的钳击兵 / 炮击兵（军方阵地北面）；军方这边是站岗的 / 被击毁的机甲、坠毁的战机、炸药桶、铁丝网、警示钢板、断下来的桁架。
##   堵车里一小部分换成模型车。`--sf-no-models` = 不用模型（退回纯方块，对比用）。
## 方向：u 正 = 西（太平洋一侧，往南开的车道）、u 负 = 东（海湾 / 城区一侧，往北开的车道）；s 小 = 北（马林岬）、s 大 = 南（旧金山）。
## 故意不写 class_name：用 preload 引用。

const SH_SMOKE := preload("res://shaders/sfgate/sf_smoke.gdshader")

## 桥面破洞 [s0, s1, u0, u1]（sf_bridge 按它切桥面和碰撞）。一个洞由几块矩形拼成参差的边
const HOLES := [
	# 一号弹坑（主跨南段，东侧车道）
	[1849.0, 1853.0, -12.0, -6.5], [1853.0, 1859.0, -15.5, -4.0], [1859.0, 1863.0, -14.0, -5.5], [1863.0, 1866.0, -11.0, -8.0],
	# 断桥（主跨正中，东半幅连人行道一起塌了）
	[1364.0, 1368.0, -20.0, -10.0], [1368.0, 1374.0, -20.0, -4.0], [1374.0, 1395.0, -20.0, 1.5], [1395.0, 1400.0, -20.0, -2.5],
	[1400.0, 1405.0, -20.0, -9.0], [1405.0, 1408.0, -20.0, -14.5],
	# 西侧桥边的缺口
	[1126.0, 1130.0, 14.5, 20.0], [1130.0, 1137.0, 10.5, 20.0], [1137.0, 1141.0, 13.0, 20.0],
	# 二号弹坑（主跨北段，路中偏西）
	[888.0, 891.0, 3.5, 8.0], [891.0, 897.0, 1.0, 10.5], [897.0, 901.0, 2.5, 9.0], [901.0, 903.0, 4.5, 7.0],
	# 北边跨东侧桥边的缺口
	[655.0, 659.0, -20.0, -13.5], [659.0, 664.0, -20.0, -11.0], [664.0, 667.0, -20.0, -15.0],
]
## 被炸断的吊索 [中心 s, 前后多远, 哪一侧（−1 东 / +1 西）]
const HANGER_CUTS := [[1857.0, 22.0, -1.0], [1385.0, 30.0, -1.0], [1133.0, 13.0, 1.0], [895.0, 14.0, 1.0], [661.0, 10.0, -1.0]]
## 南塔最矮那道横梁断掉的一段（横向 u 的范围）；掉下来的两块在 _tower_s 里摆
const STRUT_GAP := [-6.0, 9.5]
## 损伤热点 [s, 半径]：越近路灯倒得越多、碎渣越多
const HOT := [[1857.0, 70.0], [1385.0, 90.0], [1133.0, 50.0], [895.0, 55.0], [1497.0, 50.0], [2021.0, 45.0], [2118.0, 40.0],
		[661.0, 35.0], [1736.0, 45.0], [2355.0, 35.0], [1255.0, 45.0], [2655.0, 25.0]]
const SPAWN_S := 40.0                # 只逛模式的出生点 = 南锚碇往南这么远（sf_level._pick_spawn）
const CAMP_R := 8.0                  # 刷怪点周围这么远不摆挡路的东西

var camps: Array = []                # 桥面刷怪点的 s（和 sf_raid_geo.extra_camps 同一套算法）
var _smoke: MultiMeshInstance3D


static func hanger_cut(s: float, sd: float) -> bool:
	for e: Array in HANGER_CUTS:
		if absf(s - float(e[0])) < float(e[1]) and sd == float(e[2]):
			return true
	return false


func build(b: Node3D, d: Object, mob: bool, staged := false) -> void:
	# 只推迟几何，布局、占位、随机数和登记盒子的顺序必须和整桥同步生成一致。
	_recording = staged
	var t0 := Time.get_ticks_usec()
	bridge = b
	data = d
	mobile = mob
	hw = float(b.get("deck_w")) * 0.5
	rw = float(b.call("road_hw"))
	var ds: PackedFloat32Array = b.get("deck_s")
	total = ds[ds.size() - 1]
	rng.seed = 20261214
	mrng.seed = 20261215
	use_models = not OS.get_cmdline_user_args().has("--sf-no-models")
	_reserve(ds)
	_dress_holes()
	_dress_hangers()
	# 从南往北
	_toll_plaza()
	_south_approach()
	_south_anchor()
	_south_span()
	_tower_s()
	_main_south()
	_main_mid()
	_main_north()
	_tower_n()
	_models()
	_north_side()
	_lamps()
	_clutter()
	if staged:
		_recording = false
		_prepare_materials()
		return
	emit_all()
	_build_smoke()
	print("[sf-wreck] 战损布景 %.0f ms：实心盒子 %d、三角形 %d、烟 / 火 %d 处、刷怪点空场 %d 处" % [
			float(Time.get_ticks_usec() - t0) / 1000.0, solids, tris, burns.size(), camps.size()])
	if OS.get_cmdline_user_args().has("--sf-wreck-check"):
		var cs: PackedStringArray = []
		for c: float in camps:
			cs.append("%.0f" % c)
		print("[sf-wreck] 刷怪点 s = %s" % ", ".join(cs))
		var ms: PackedStringArray = []
		for k: String in mcount:
			ms.append("%s×%d" % [k, int(mcount[k])])
		print("[sf-wreck] 模型道具 %d 个三角形：%s" % [mtris, " ".join(ms)])
		if not mskip.is_empty():
			print("[sf-wreck] 位置被占没摆成的模型：%s" % " ".join(mskip))


## 车道中心（0 = 最东，7 = 最西）
func lane(k: int) -> float:
	return -rw + (float(k) + 0.5) * rw * 0.25


## 这里的损伤程度 0 ~ 1
func hot(s: float) -> float:
	var v := 0.0
	for e: Array in HOT:
		v = maxf(v, 1.0 - absf(s - float(e[0])) / float(e[1]))
	return v


## 刷怪点 / 出生点留空：和 sf_raid_geo.extra_camps 同一套走法（沿桥攒够 110 米放一处，只在海峡上空那段）
func _reserve(ds: PackedFloat32Array) -> void:
	var deck: Array = data.meta["bridge"]["deck"]
	var acc := 0.0
	var prev := Vector2.INF
	for i in deck.size():
		var e: Array = deck[i]
		var q := Vector2(float(e[0]), float(e[1]))
		if prev.is_finite():
			acc += q.distance_to(prev)
		prev = q
		if q.y > -260.0 or q.y < -1840.0 or acc < 110.0:
			continue
		acc = 0.0
		camps.append(ds[i])
		keep(ds[i], 0.0, CAMP_R)
	var ks: PackedFloat32Array = bridge.key_s()
	keep(ks[3] + SPAWN_S, 0.0, 9.0)


# ---------- 破洞 / 断吊索的收拾 ----------

## 洞口一圈：露出来的钢筋、挂着的碎板；洞里：没掉下去的纵梁 / 横梁（细的，只是看的）；弹坑外一圈焦痕
func _dress_holes() -> void:
	for h: Array in HOLES:
		var s0: float = h[0]
		var s1: float = h[1]
		var u0: float = h[2]
		var u1: float = h[3]
		big(s0)
		# 四条边上每 1.3 米一处，洞外那一侧是实的才算洞沿
		var edges := [[s0, u0, 0.0, 1.0, u1 - u0, -1.0, 0.0], [s1, u0, 0.0, 1.0, u1 - u0, 1.0, 0.0],
				[s0, u0, 1.0, 0.0, s1 - s0, 0.0, -1.0], [s0, u1, 1.0, 0.0, s1 - s0, 0.0, 1.0]]
		for e: Array in edges:
			var ln: float = e[4]
			var t := 0.5
			while t < ln:
				var es := float(e[0]) + float(e[2]) * t
				var eu := float(e[1]) + float(e[3]) * t
				var os := float(e[5])
				var ou := float(e[6])
				t += rng.randf_range(0.9, 1.7)
				if absf(eu + ou * 0.3) > hw - 0.2 or in_hole(es + os * 0.3, eu + ou * 0.3, 0.0):
					continue
				# 钢筋：从板的断面往洞里伸，往下耷拉
				var a := pt(es, clampf(eu, -rw, rw), -rng.randf_range(0.25, 0.7))
				var into := (pt(es - os, eu - ou) - pt(es, eu)).normalized()
				var b2 := a + into * rng.randf_range(0.5, 1.5) + Vector3(0.0, -rng.randf_range(0.1, 0.8), 0.0) + _sdir(es) * rng.randf_range(-0.3, 0.3)
				bar(a, b2, 0.07, DARK)
				if rng.randf() < 0.22:
					# 挂在钢筋上的碎板
					var cx := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.5, 1.1)), b2 + Vector3(0.0, -0.3, 0.0))
					ob(cx, Vector3(rng.randf_range(0.7, 1.5), 0.3, rng.randf_range(0.6, 1.2)), Vector3.ZERO, CONC_D, ROAD)
		# 洞里的钢格子：纵梁每 3.2 米一根（有的断了一截），横梁跟着桁架 7.6 米一道
		var uu := ceilf(u0 / 3.2) * 3.2
		while uu < u1:
			if rng.randf() < 0.7 and absf(uu) < hw - 1.0:
				var c0 := s0 - 0.3
				var c1 := s1 + 0.3
				if rng.randf() < 0.45:
					if rng.randf() < 0.5:
						c0 += (s1 - s0) * rng.randf_range(0.3, 0.6)
					else:
						c1 -= (s1 - s0) * rng.randf_range(0.3, 0.6)
				bar(pt(c0, uu, -1.25), pt(c1, uu, -1.25) + Vector3(0.0, -rng.randf_range(0.0, 0.5), 0.0), 0.3, ORANGE_D, 0.6)
			uu += 3.2
		var ss := ceilf(s0 / 7.6) * 7.6
		while ss < s1:
			bar(pt(ss, maxf(u0, -hw + 0.6), -1.6), pt(ss, minf(u1, hw - 0.6), -1.6), 0.36, ORANGE_D, 0.8)
			ss += 7.6
	# 弹坑外圈的焦痕和裂纹（_patch 会把落在洞上的三角形扔掉）
	scorch(1857.0, -9.5, 13.0)
	cracks(1857.0, -9.5, 17.0, 11)
	scorch(895.0, 5.8, 11.0)
	cracks(895.0, 5.8, 15.0, 10)
	cracks(1385.0, 3.0, 13.0, 9)
	cracks(1133.0, 11.0, 9.0, 7)
	cracks(661.0, -12.0, 8.0, 6)


## 断了的吊索：上半截还挂在主缆上（断头两股岔开），下半截有的立在桥边、有的甩在桥面上
func _dress_hangers() -> void:
	var cut: Array = bridge.get("cut_hangers")
	for e: Array in cut:
		var s: float = e[0]
		var sd: float = e[1]
		var cy: float = e[2]
		big(s)
		var foot := pt(s, sd * (hw - 0.02), -0.25)
		var top := Vector3(foot.x, cy, foot.z)
		var keep_k := rng.randf_range(0.3, 0.62)
		var tip := top.lerp(foot, keep_k)
		bar(top, tip, 0.28, ORANGE_D)
		for k in 2:
			bar(tip, tip + Vector3(rng.randf_range(-0.6, 0.6), -rng.randf_range(0.8, 1.8), rng.randf_range(-0.6, 0.6)), 0.12, DARK)
		if in_hole(s, sd * (hw - 1.0), 0.5):
			continue
		if rng.randf() < 0.45:
			# 桥边还立着一小截
			bar(foot, foot + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(1.6, 4.5), rng.randf_range(-0.5, 0.5)), 0.28, ORANGE_D)
		else:
			# 甩在桥面上的那截：从桥边往路中间蜿蜒
			var pts := PackedVector3Array()
			var q := Vector2(s, sd * (hw - 0.6))
			var an := (PI if sd > 0.0 else 0.0) + rng.randf_range(-0.7, 0.7)
			pts.append(pt(q.x, q.y, 1.1))
			for k in 7:
				pts.append(pt(q.x, q.y, 0.16))
				an += rng.randf_range(-0.6, 0.6)
				q += Vector2(sin(an), cos(an)) * 2.2
				if absf(q.y) > hw - 0.8 or in_hole(q.x, q.y, 0.6):
					break
			if pts.size() >= 3:
				# 断索与钢梁共用块，按生成顺序排队，避免同步展开管面。
				if _recording:
					_record(_hanger_tube.bind(pts))
				else:
					_hanger_tube(pts)


func _hanger_tube(pts: PackedVector3Array) -> void:
	_g.tube(pts, 0.14, 5, ORANGE_D)


# ---------- 小帮手 ----------

## 拖头 + 挂车：(s, u) = 两截铰接的那一点，tyaw = 挂车朝向，bend = 车头相对挂车又拐了多少（折刀）。返回 [车头, 挂车] 的坐标系
func rig(s: float, u: float, tyaw: float, bend: float, tkind: String, co := {}, to := {}) -> Array:
	var c2 := co.duplicate()
	c2["free"] = true
	var t2 := to.duplicate()
	t2["free"] = true
	var cq := Vector2(s, u) + along(tyaw + bend) * 2.7
	var tq := Vector2(s, u) - along(tyaw) * 5.6
	var cab := veh("semi", cq.x, cq.y, tyaw + bend, c2)
	var tr := veh(tkind, tq.x, tq.y, tyaw, t2)
	return [cab, tr]


func _pick_car() -> String:
	var r := rng.randf()
	if r < 0.44:
		return "sedan"
	if r < 0.70:
		return "suv"
	if r < 0.82:
		return "pickup"
	if r < 0.92:
		return "taxi"
	return "boxtruck"


## 堵车：s0 … s1 之间、这几条车道上一辆接一辆（按占位表自动让开已经摆了的东西和空场）；d0 → d1 = 两头的密度
func jam(s0: float, s1: float, lanes: Array, d0: float, d1: float, yaw: float, burnt_p := 0.0, door_p := 0.22) -> void:
	for k: int in lanes:
		var s := s0 + rng.randf_range(0.0, 5.0)
		while s < s1:
			var kind := _pick_car()
			var ln := float((DIMS[kind] as Array)[2])
			if rng.randf() < lerpf(d0, d1, (s - s0) / (s1 - s0)):
				var o := {}
				if rng.randf() < burnt_p:
					o["burnt"] = true
					if rng.randf() < 0.3:
						o["pose"] = 3
				elif rng.randf() < door_p:
					o["door"] = 1 + rng.randi() % 3
				var cu := lane(k) + rng.randf_range(-0.55, 0.55)
				var cy := yaw + rng.randf_range(-0.13, 0.13)
				var xf := Transform3D.IDENTITY
				if use_models and kind != "boxtruck" and mrng.randf() < (0.04 if mobile else 0.08):
					# 模型车（跑车 / 越野车 / 敞篷车）：方块车那边抽漆色的随机数照样抽掉，后面的布局不跟着变
					rng.randi()
					var mo := {}
					if o.has("burnt"):
						mo["burnt"] = true
					if o.has("pose"):
						mo["pose"] = 3
					xf = mveh(["car", "cabrio", "buggy", "car", "cabrio"][mrng.randi() % 5], s + ln * 0.5, cu, cy, mo)
				else:
					xf = veh(kind, s + ln * 0.5, cu, cy, o)
				if xf != Transform3D.IDENTITY and o.has("door") and rng.randf() < 0.6:
					luggage(s + ln * 0.5 + rng.randf_range(-1.0, 1.0), cu + (2.0 if rng.randf() < 0.5 else -2.0), 2 + rng.randi() % 3)
			s += ln + rng.randf_range(1.0, 3.4)


## 坠毁的直升机（机身歪着、主旋翼断了两片、尾梁甩在一边）
func _heli(s: float, u: float, yaw: float) -> void:
	_pb()        # DK-04：机身一件、尾梁一件，打得碎
	var xf := frame(s, u, yaw, -0.25) * Transform3D(Basis(Vector3.BACK, 0.26) * Basis(Vector3.RIGHT, -0.12), Vector3.ZERO)
	var body := Color(0.36, 0.42, 0.40)
	var dk := Color(0.24, 0.28, 0.27)
	ob(xf, Vector3(2.3, 2.2, 5.4), Vector3(0.0, 1.5, 0.0), body)
	ob(xf, Vector3(2.34, 0.3, 5.0), Vector3(0.0, 1.0, 0.0), ORANGE)
	var nx := xf * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 1.5, -2.7))
	fr(nx, Vector3.ZERO, 2.3, 2.2, 1.3, 1.1, 1.7, GLASS, NOC, Vector3(0.0, 0.0, -0.35))
	ob(xf, Vector3(1.5, 0.7, 3.2), Vector3(0.0, 2.95, 0.4), dk)
	ob(xf, Vector3(0.08, 1.5, 1.7), Vector3(1.24, 1.6, 1.4), dk)
	ob(xf, Vector3(2.0, 1.4, 0.1), Vector3(0.0, 1.5, 2.72), CHAR)
	cyl(xf, Vector3(0.0, 3.6, 0.2), 1, 0.16, 0.16, 0.7, 6, STEEL_D)
	ob(xf, Vector3(0.7, 0.22, 0.7), Vector3(0.0, 3.95, 0.2), STEEL_D)
	var lens := [6.4, 2.3, 6.0, 0.0]
	for k in 4:
		var bl: float = lens[k]
		if bl < 0.1:
			continue
		var bx := xf * Transform3D(Basis(Vector3.UP, PI * 0.5 * float(k) + 0.45) * Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 3.95, 0.2))
		ob(bx, Vector3(0.44, 0.08, bl), Vector3(0.0, 0.0, -bl * 0.5 - 0.3), DARK)
	for sx: float in [-1.15, 1.15]:
		ob(xf, Vector3(0.13, 0.13, 4.6), Vector3(sx, 0.1, 0.0), STEEL_D)
		for sz: float in [-1.3, 1.3]:
			ob(xf, Vector3(0.1, 0.6, 0.1), Vector3(sx * 0.95, 0.4, sz), STEEL_D)
	solid(xf, Vector3(2.4, 3.0, 5.6), Vector3(0.0, 1.5, 0.0))
	_pe(1, body)
	take(s, u, 4.2)
	burn(xf * Vector3(0.0, 3.0, 0.6), 1.7)
	scorch(s, u, 9.5)
	cracks(s, u, 13.0, 9)
	# 尾梁：甩到机身后面偏一点
	var tq := Vector2(s, u) - along(yaw) * 7.5 + Vector2(1.5, -4.0)
	_pb()
	var tb := frame(tq.x, tq.y, yaw + 0.8) * Transform3D(Basis(Vector3.BACK, 0.5), Vector3.ZERO)
	cyl(tb, Vector3(0.0, 0.62, 0.0), 2, 0.6, 0.24, 5.8, 6, body, CHAR)
	ob(tb, Vector3(0.14, 1.9, 1.0), Vector3(0.0, 1.3, 2.5), body)
	ob(tb, Vector3(0.06, 1.7, 0.16), Vector3(0.22, 1.5, 2.6), DARK)
	ob(tb, Vector3(0.06, 0.16, 1.7), Vector3(0.22, 1.5, 2.6), DARK)
	solid(tb, Vector3(1.3, 1.3, 5.8), Vector3(0.0, 0.65, 0.0))
	_pe(0, body)
	take(tq.x, tq.y, 3.0)
	# 飞出去插在桥面上的一片旋翼
	var bq := Vector2(s, u) + along(yaw) * 10.0 + Vector2(0.0, 8.0)
	if not in_hole(bq.x, bq.y, 1.0) and absf(bq.y) < rw - 1.0:
		var sb := frame(bq.x, bq.y, yaw + 1.9) * Transform3D(Basis(Vector3.RIGHT, 0.95), Vector3.ZERO)
		ob(sb, Vector3(0.44, 0.08, 5.2), Vector3(0.0, 0.0, -1.9), DARK)
		cracks(bq.x, bq.y, 3.5, 5)


## 能走的钢梁（断桥上剩下的纵梁 / 横梁）：两头的桥面坐标，顶面比桥面低 0.5 米
func girder(sa: float, ua: float, sb: float, ub: float, w := 1.1) -> void:
	big(sa)
	var a := pt(sa, clampf(ua, -rw, rw), -0.5)
	var b := pt(sb, clampf(ub, -rw, rw), -0.5)
	var dn := Vector3(0.0, -0.45, 0.0)
	bar(a, b, w, ORANGE, 0.16)
	bar(a + dn, b + dn, 0.24, ORANGE_D, 0.8)
	bar(a + dn * 2.0, b + dn * 2.0, w, ORANGE, 0.16)
	solid_ramp(a + Vector3(0.0, 0.08, 0.0), b + Vector3(0.0, 0.08, 0.0), w, 1.0, 1)


# ---------- 段落：从南往北 ----------

## 南头的收费站 + 军方检查站（s 2590 ~ 2670）：四座收费亭顶着一张大雨棚，西边三分之一塌下来成了一道坡（能走上棚顶）；
## 往北是两道错开的隔离墩（之字口）、沙袋掩体、拒马、军卡和帐篷。一座完好的龙门架路牌。
func _toll_plaza() -> void:
	var sc := 2655.0
	for e: Array in [[-12.0, false], [-4.0, false], [4.0, false], [12.0, true]]:
		booth(sc, float(e[0]), bool(e[1]))
	var roof := Color(0.93, 0.92, 0.88)
	# 雨棚：东边三分之二还在（u −17.5 … 7），柱子落在收费亭顶上
	var cx := frame(sc, -5.25, 0.0)
	ob(cx, Vector3(24.5, 0.5, 9.4), Vector3(0.0, 5.85, 0.0), roof, WHITE)
	for sz: float in [-4.7, 4.7]:
		ob(cx, Vector3(24.6, 1.0, 0.3), Vector3(0.0, 5.8, sz), ORANGE)
		for k in 5:
			ob(cx, Vector3(2.2, 0.3, 0.06), Vector3(-8.0 + 4.0 * float(k), 5.85, sz + signf(sz) * 0.16), WHITE)
	solid(cx, Vector3(24.5, 0.5, 9.4), Vector3(0.0, 5.85, 0.0), 0.5)
	for bu: float in [-12.0, -4.0, 4.0]:
		var bx := frame(sc, bu, 0.0)
		for sz: float in [-1.2, 1.2]:
			ob(bx, Vector3(0.3, 3.2, 0.3), Vector3(0.0, 4.0, sz), STEEL)
	var ex := frame(sc, -17.0, 0.0)
	for sz: float in [-3.6, 3.6]:
		ob(ex, Vector3(0.45, 5.4, 0.45), Vector3(0.0, 2.7, sz), STEEL)
	# 塌下来的那块：一头还挂在棚上，一头砸在西侧人行道边
	var an := atan2(5.2, 10.6)
	var ln := Vector2(5.2, 10.6).length()
	var rx := frame(sc, 7.0, 0.0, 5.85) * Transform3D(Basis(Vector3.BACK, -an), Vector3.ZERO)
	ob(rx, Vector3(ln, 0.5, 9.4), Vector3(ln * 0.5, 0.0, 0.0), roof, WHITE)
	for sz: float in [-4.7, 4.7]:
		ob(rx, Vector3(ln, 1.0, 0.3), Vector3(ln * 0.5, -0.05, sz), ORANGE)
	solid_ramp(rx * Vector3(ln, 0.25, 0.0), rx * Vector3(0.0, 0.25, 0.0), 9.4, 0.7, 4)
	big(sc)
	for k in 5:
		var a := rx * Vector3(0.2, -0.2, -4.0 + 2.0 * float(k))
		bar(a, a + Vector3(rng.randf_range(-0.4, 0.4), -rng.randf_range(0.6, 1.4), rng.randf_range(-0.3, 0.3)), 0.07, DARK)
	rubble(sc, 13.0, 4.5, 16)
	rubble(sc - 3.0, 8.0, 3.0, 8)
	# 检查站：两道错开的隔离墩（北面那道挡西半幅、南面那道挡东半幅 → 之字口）
	jersey(2624.0, -16.0, -PI * 0.5, 5)
	jersey(2612.0, 16.0, PI * 0.5, 5)
	nest(2604.0, -9.5, PI)
	nest(2630.0, 9.0, PI)
	for k in 5:
		hedgehog(2595.0 + (1.6 if k % 2 == 0 else -1.6), -13.0 + 6.2 * float(k))
	veh("mtruck", 2637.0, 12.6, 0.25, {"free": true})
	veh("humvee", 2632.0, -13.2, PI + 0.4, {"free": true})
	tent(2641.0, -8.5, 0.0)
	crate(2636.5, -4.6, 0.3, true, true)
	crate(2638.0, -3.0, 0.0, true)
	crate(2619.0, 12.5, 0.4, true)
	for k in 6:
		cone(2618.0 + rng.randf_range(-1.0, 1.0), 2.0 + 2.6 * float(k) - 8.0, rng.randf() < 0.3)
	gantry(2578.0)


## 南引桥（s 2420 ~ 2590）：逃难的车堵成一片 —— 西半幅四条车道全是往南（城里）开的，车门敞着、行李丢了一地；
## 东半幅靠中间两条当应急通道，救护车和警车顶着头停着。一辆厢货刹不住撞进了车阵。
func _south_approach() -> void:
	veh("boxtruck", 2503.0, 6.3, 0.32, {"free": true, "paint": BLUE})
	skid(2478.0, 4.6, 0.0, 22.0, 0.32)
	veh("sedan", 2509.6, 8.0, -0.5, {"free": true, "crush": 0.8, "paint": RED})
	veh("suv", 2508.0, 12.2, 0.2, {"free": true, "pose": 1})
	rubble(2507.0, 9.0, 3.5, 10, STEEL_D)
	veh("ambulance", 2470.0, -6.2, PI + 0.1, {"free": true, "door": 1})
	veh("police", 2478.0, -10.4, PI - 0.6, {"free": true, "door": 1})
	veh("police", 2462.5, -2.2, PI + 0.7, {"free": true})
	luggage(2466.0, -9.0, 4)
	veh("sedan", 2532.0, 13.4, 0.1, {"free": true, "burnt": true, "fire": 0.8})
	for k in 5:
		cone(2484.0 + 1.2 * float(k), -14.0 + 2.6 * float(k), k == 3)
	jam(2428.0, 2588.0, [4, 5, 6, 7], 0.5, 0.82, 0.0)
	jam(2440.0, 2588.0, [0, 1], 0.2, 0.5, 0.0)
	jam(2500.0, 2588.0, [2, 3], 0.0, 0.3, 0.0)


## 南锚碇（s 2335 ~ 2400）：西侧那座混凝土塔墩的上半截塌了，三大块砸在西半幅（最大那块压扁了一辆车）；
## 东半幅拉了一道隔离墩，留一个口子；沙袋掩体、烧着的悍马。
func _south_anchor() -> void:
	var groove := Color(0.68, 0.66, 0.62)
	var blocks := [[2356.0, 9.6, 0.5, Vector3(5.6, 3.8, 7.2), -0.5, 0.13], [2348.5, 3.2, -0.7, Vector3(4.0, 3.0, 4.6), -0.3, -0.2], [2344.0, -4.0, 1.1, Vector3(2.7, 2.1, 3.1), -0.2, 0.1]]
	for e: Array in blocks:
		var sz: Vector3 = e[3]
		var xf := frame(float(e[0]), float(e[1]), float(e[2]), float(e[4])) * Transform3D(Basis(Vector3.BACK, float(e[5])), Vector3.ZERO)
		chunk(xf, sz, Vector3(0.0, sz.y * 0.5, 0.0), CONC, CONC.lightened(0.08))
		# 装饰艺术风的竖槽（塔墩原来的立面，现在朝天 / 朝侧面）
		for k in 3:
			ob(xf, Vector3(0.5, sz.y + 0.1, 0.24), Vector3((float(k) - 1.0) * sz.x * 0.28, sz.y * 0.5, sz.z * 0.5 + 0.02), groove)
		for k in 4:
			var a := xf * Vector3((float(k) - 1.5) * sz.x * 0.2, sz.y * 0.6, -sz.z * 0.5)
			bar(a, a + xf.basis * Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.3), -rng.randf_range(0.6, 1.3)), 0.08, DARK)
		take(float(e[0]), float(e[1]), maxf(sz.x, sz.z) * 0.62)
		rubble(float(e[0]), float(e[1]), maxf(sz.x, sz.z) * 0.9 + 1.5, 12)
		cracks(float(e[0]), float(e[1]), maxf(sz.x, sz.z) + 2.0, 6)
	veh("sedan", 2361.2, 5.2, 0.5, {"free": true, "crush": 0.9, "paint": YELLOW})
	jersey(2386.0, -16.0, -PI * 0.5, 6, [3])
	nest(2378.0, -11.0, PI)
	veh("humvee", 2392.0, 10.5, 0.45, {"free": true, "burnt": true, "fire": 0.9})
	crate(2381.0, -4.0, 0.2, true)
	hedgehog(2372.0, -1.5)
	hedgehog(2370.5, 2.6)


## 南边跨（s 2040 ~ 2330）：折刀的挂车横在西半幅、侧翻的巴士和追尾的车堵着东半幅（两处错开，一左一右绕过去）；
## 再往北一处把桥面顶鼓起来的弹坑（翘板能当坡），和第一片岩柱。
func _south_span() -> void:
	# 折刀的挂车：挂车斜着横过中间，车头顶到西侧路缘
	rig(2294.5, 6.5, -0.76, -0.9, "trailer", {"paint": RED}, {"paint": Color(0.20, 0.45, 0.72)})
	skid(2262.0, 2.0, 0.25, 26.0, -0.9)
	crate(2280.0, -7.6, 0.3)
	crate(2278.6, -4.9, 0.9, false, true)
	crate(2281.5, -10.4, 0.1)
	luggage(2279.0, -2.0, 5)
	# 侧翻的巴士 + 追尾
	veh("bus", 2244.0, -9.6, PI + 0.22, {"free": true, "pose": 2})
	veh("sedan", 2253.4, -8.2, PI + 0.1, {"free": true, "crush": 0.5})
	veh("suv", 2253.8, -12.6, PI - 0.3, {"free": true, "door": 3})
	veh("pickup", 2259.4, -9.6, PI + 0.25, {"free": true})
	skid(2262.0, -10.0, PI + 0.1, 14.0, 0.5)
	rubble(2250.0, -9.0, 5.0, 14, STEEL_D)
	veh("sedan", 2204.0, 4.6, 2.2, {"free": true, "burnt": true, "fire": 0.75})
	veh("taxi", 2196.0, -5.5, PI + 1.0, {"free": true, "door": 2})
	# 顶鼓的弹坑：四块翘板围一圈（高的一头朝外，中间塌下去一点），正中一辆烧焦的车四轮朝天
	var cs := 2118.0
	var cu := -6.0
	scorch(cs, cu, 8.5)
	cracks(cs, cu, 13.0, 10)
	for k in 5:
		var an := TAU * float(k) / 5.0 + 0.3
		var q := Vector2(cs, cu) + Vector2(cos(an), sin(an)) * 1.8
		slab(q.x, q.y, -an, rng.randf_range(3.6, 4.6), rng.randf_range(2.6, 3.4), rng.randf_range(1.1, 1.7))
	veh("suv", cs + 9.5, cu + 1.5, 0.9, {"free": true, "burnt": true, "pose": 3})
	rubble(cs, cu, 9.0, 26)
	# 第一片岩柱（西半幅）：三根立着、一根倒了，最矮那根顶上还顶着一辆车
	pillar(2096.0, 8.5, 1.5, 9.0)
	pillar(2088.0, 12.6, 1.2, 6.0)
	var top := pillar(2091.0, 3.4, 1.35, 4.0, false)
	var tq := _su(top)
	veh("sedan", tq.x, tq.y, 0.7, {"free": true, "lift": top.y - pt(tq.x, tq.y).y - 0.05, "lean": 0.22, "roll": 0.16, "paint": Color(0.55, 0.75, 0.90)})
	pillar_fallen(2082.0, 13.0, 1.4, 1.3, 3)
	veh("pickup", 2101.5, 13.0, 0.3, {"free": true, "pose": 1})


## 南塔（s 2021）：桥面上头最矮那道横梁被打断，中间一大一小两块砸进桥面（国际橙的钢箱梁，最大的 9 米长、顶上能站）
func _tower_s() -> void:
	var ks: PackedFloat32Array = bridge.key_s()
	var st := ks[1]
	var blocks := [[st - 1.5, 3.4, 1.27, Vector3(6.6, 6.0, 9.0), -1.6, 0.13, 0.05], [st + 4.0, -6.8, 0.6, Vector3(4.2, 4.4, 5.0), -1.2, -0.2, 0.22]]
	for e: Array in blocks:
		var sz: Vector3 = e[3]
		var xf := frame(float(e[0]), float(e[1]), float(e[2]), float(e[4])) * Transform3D(Basis(Vector3.BACK, float(e[5])) * Basis(Vector3.RIGHT, float(e[6])), Vector3.ZERO)
		chunk(xf, sz, Vector3(0.0, sz.y * 0.5, 0.0), ORANGE, ORANGE.lightened(0.06))
		# 横梁正面的阶梯装饰（凹进去的一格）+ 断口露出来的隔板
		ob(xf, Vector3(0.3, sz.y - 2.4, sz.z * 0.7), Vector3(sz.x * 0.5 + 0.02, sz.y * 0.5, 0.0), ORANGE_D)
		ob(xf, Vector3(0.3, sz.y - 2.4, sz.z * 0.7), Vector3(-sz.x * 0.5 - 0.02, sz.y * 0.5, 0.0), ORANGE_D)
		for sgn: float in [-1.0, 1.0]:
			ob(xf, Vector3(sz.x - 0.8, sz.y - 0.8, 0.12), Vector3(0.0, sz.y * 0.5, sgn * (sz.z * 0.5 + 0.03)), CHAR)
			for k in 3:
				ob(xf, Vector3(sz.x * rng.randf_range(0.2, 0.34), 0.5, rng.randf_range(0.5, 1.2)), Vector3((float(k) - 1.0) * sz.x * 0.3, sz.y * rng.randf_range(0.25, 0.8), sgn * (sz.z * 0.5 + 0.4)), ORANGE_D)
		take(float(e[0]), float(e[1]), maxf(sz.x, sz.z) * 0.6)
		rubble(float(e[0]), float(e[1]), maxf(sz.x, sz.z) * 0.8 + 2.0, 16, ORANGE_D)
		scorch(float(e[0]), float(e[1]), maxf(sz.x, sz.z) * 0.75 + 1.0)
		cracks(float(e[0]), float(e[1]), maxf(sz.x, sz.z) + 3.5, 9)
	veh("taxi", st - 5.2, 10.0, 0.4, {"free": true, "crush": 0.9})
	# 砸飞出去的小块钢板
	for k in 6:
		var s := st + rng.randf_range(-11.0, 9.0)
		var u := rng.randf_range(-12.0, 12.0)
		if clear_at(s, u, 1.2):
			var xf2 := frame(s, u, rng.randf() * TAU) * Transform3D(Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.2)), Vector3.ZERO)
			small(s)
			ob(xf2, Vector3(rng.randf_range(0.8, 1.8), 0.12, rng.randf_range(0.6, 1.4)), Vector3(0.0, 0.1, 0.0), ORANGE, ORANGE_D)


## 主跨南段（s 1700 ~ 2000）：救援现场（消防车、救护车、警车）→ 一号弹坑（东侧，炸穿了桥面、炸断三根吊索，
## 西边一辆折刀的油罐车可以当垫脚石）→ 被伏击的军车队。
func _main_south() -> void:
	# 救援现场（西半幅）：消防车是逆着车流开上来的
	veh("firetruck", 1984.0, 9.8, PI + 0.15, {"free": true})
	veh("ambulance", 1971.5, 12.6, PI - 0.35, {"free": true, "door": 1})
	veh("police", 1967.0, 5.4, PI + 0.8, {"free": true, "door": 2})
	veh("police", 1992.5, 2.8, -0.6, {"free": true})
	veh("sedan", 1978.0, -8.0, 0.4, {"free": true, "burnt": true, "fire": 0.8})
	veh("suv", 1970.5, -11.6, PI + 0.3, {"free": true, "burnt": true, "pose": 3})
	veh("sedan", 1986.0, -4.0, PI - 0.2, {"free": true, "door": 3})
	luggage(1984.0, -6.5, 4)
	for k in 6:
		cone(1962.0 + rng.randf_range(-0.5, 0.5), 2.0 + 2.4 * float(k), k == 1)
	# 一号弹坑：洞沿的翘板（低的一头在外面，往洞口翘）、被掀开的车
	slab(1842.5, -9.0, 0.0, 5.0, 4.2, 1.6)
	slab(1872.0, -10.5, PI, 4.6, 3.6, 1.4)
	slab(1857.0, 1.6, PI * 0.5, 4.4, 4.0, 1.5)
	veh("sedan", 1845.0, -2.6, 0.7, {"free": true, "burnt": true, "pose": 1})
	veh("suv", 1869.0, -1.6, 2.4, {"free": true, "burnt": true})
	veh("sedan", 1851.5, 4.6, 1.2, {"free": true, "burnt": true, "pose": 3, "fire": 1.0})
	veh("pickup", 1876.5, -13.4, PI + 0.5, {"free": true, "burnt": true})
	rubble(1857.0, -9.5, 15.0, 50)
	rig(1875.0, 9.6, 0.12, -0.75, "tanker", {"paint": WHITE}, {"paint": YELLOW})
	skid(1846.0, 8.0, 0.0, 20.0, 0.12)
	# 被伏击的军车队（东半幅，本来是往北开的）：坦克打头，后面的卡车有的烧了、有的翻了
	veh("tank", 1712.0, -6.0, PI, {"free": true, "aim": 0.35})
	veh("mtruck", 1724.0, -6.2, PI + 0.04, {"free": true})
	veh("mtruck", 1735.5, -6.6, PI + 0.12, {"free": true, "burnt": true, "fire": 1.25})
	veh("humvee", 1745.0, -3.2, PI - 0.6, {"free": true})
	veh("mtruck", 1754.0, -10.6, PI + 0.3, {"free": true, "pose": 2})
	veh("humvee", 1762.0, -1.6, 0.9, {"free": true, "burnt": true, "pose": 3})
	for e: Array in [[1750.0, -5.6], [1751.6, -3.9], [1757.5, -6.4], [1747.8, -8.3]]:
		crate(float(e[0]), float(e[1]), rng.randf() * 1.5, true, rng.randf() < 0.3)
	scorch(1741.0, -9.5, 5.0)
	scorch(1759.0, 2.5, 4.5)
	cracks(1741.0, -9.5, 8.0, 6)
	jersey(1728.0, 9.0, 0.18, 3)
	jersey(1748.0, 11.5, -0.25, 2)
	sandbags(1738.0, 6.5, PI * 0.5, 4.5)


## 主跨中段（s 1340 ~ 1650）：集装箱街垒（两道错开的墙，叠了两层，顶上能站）→ 坠毁的直升机和拖着电缆盘的平板车 →
## **断桥**：东半幅桥面塌了 44 米，只剩两根钢梁（一根中间断了 8 米，要跳）和一道横梁；西半幅剩下的窄路上横着一辆被击毁的坦克。
func _main_mid() -> void:
	# 集装箱街垒
	container(1622.0, -9.9, PI * 0.5, 12.2, 0, BOX_PAINTS[0])
	container(1622.0, 5.0, PI * 0.5, 6.1, 0, BOX_PAINTS[4])
	container(1622.2, -12.4, PI * 0.5 + 0.06, 6.1, 1, BOX_PAINTS[1])
	container(1608.0, 9.9, PI * 0.5, 12.2, 0, BOX_PAINTS[2])
	container(1608.0, -6.5, PI * 0.5, 6.1, 0, BOX_PAINTS[3])
	container(1607.8, 9.2, PI * 0.5 - 0.09, 12.2, 1, BOX_PAINTS[1])
	container(1614.6, 14.2, 0.1, 6.1, 0, BOX_PAINTS[5])
	crate(1611.0, 1.0, 0.3, true)
	crate(1619.0, 11.0, 0.1, false, true)
	sandbags(1603.5, -1.8, PI * 0.5, 5.0)
	hedgehog(1628.0, -1.0)
	hedgehog(1629.5, 10.5)
	veh("tank", 1636.0, 3.4, PI, {"free": true, "aim": -0.3})
	# 坠机点（东半幅）+ 平板车（西半幅）
	_heli(1497.0, -7.5, 0.6)
	var fb := rig(1509.0, 10.2, 0.08, -0.3, "flatbed", {"paint": GREEN}, {})
	var ft: Transform3D = fb[1]
	big(1503.0)
	reel(ft, Vector3(0.0, 2.8, -2.6), 1.3, 1.7)
	reel(ft, Vector3(0.0, 2.8, 1.2), 1.3, 1.7)
	var rr := frame(1488.5, 12.4, 0.9)
	reel(rr, Vector3(0.0, 1.3, 0.0), 1.3, 1.7)
	solid(rr, Vector3(1.7, 2.6, 2.6), Vector3(0.0, 1.3, 0.0))
	take(1488.5, 12.4, 1.7)
	# 断桥：钢梁
	girder(1366.6, -6.0, 1401.0, -6.0)
	girder(1363.0, -13.0, 1380.0, -13.0)
	girder(1388.0, -13.0, 1406.0, -13.0)
	girder(1385.0, -13.0, 1385.0, 2.0, 1.0)
	# 挂在西边洞沿上的大块桥面板（耷拉下去的，只是看的）
	big(1385.0)
	for e: Array in [[1378.0, 0.75], [1389.5, 0.95]]:
		var hx2 := frame(float(e[0]), 1.5, 0.0, -0.2) * Transform3D(Basis(Vector3.BACK, float(e[1])), Vector3.ZERO)
		ob(hx2, Vector3(5.0, 0.6, 6.0), Vector3(-2.5, -0.3, 0.0), CONC_D, ROAD)
	# 西半幅：被击毁的坦克横在窄路上，前后各有半截隔离墩
	veh("tank", 1384.0, 8.6, PI + 0.25, {"free": true, "wreck": true, "fire": 1.3})
	jersey(1368.0, 12.5, 0.1, 2)
	jersey(1398.0, 5.0, -0.12, 2)
	veh("suv", 1408.5, 4.0, 2.7, {"free": true, "burnt": true})
	veh("sedan", 1359.5, 6.5, 0.5, {"free": true, "burnt": true, "pose": 3})
	rubble(1385.0, 6.0, 12.0, 40)
	scorch(1385.0, 9.0, 7.5)


## 主跨北段（s 780 ~ 1320）：岩柱林（七根，横过整条路，最大的 11 米）→ 西侧桥边的缺口 + 烧毁的巴士 →
## 前沿阵地（帐篷、沙袋、隔离墩）→ 二号弹坑。
func _main_north() -> void:
	# 岩柱林
	pillar(1262.0, -9.0, 1.6, 11.0)
	pillar(1256.0, -2.5, 1.3, 7.0)
	pillar(1249.0, 5.5, 1.5, 9.5)
	pillar(1258.0, 11.0, 1.2, 5.0, true, 0.2, 1.0)
	pillar(1268.0, 4.0, 1.4, 3.2)
	pillar(1272.0, -12.6, 1.1, 6.0)
	var top := pillar(1244.0, -7.5, 1.3, 4.2, false)
	var tq := _su(top)
	veh("suv", tq.x, tq.y, 2.1, {"free": true, "lift": top.y - pt(tq.x, tq.y).y - 0.05, "lean": -0.2, "roll": 0.14, "paint": RED})
	pillar_fallen(1266.5, 14.5, 1.875, 1.3, 4)
	veh("sedan", 1252.0, 13.5, 0.3, {"free": true, "pose": 1})
	veh("taxi", 1240.0, 2.0, 1.4, {"free": true, "door": 1})
	# 西侧缺口 + 烧毁的巴士
	veh("bus", 1136.0, -4.0, 0.62, {"free": true, "burnt": true, "fire": 1.3})
	veh("sedan", 1127.0, 6.6, 0.3, {"free": true, "burnt": true})
	veh("suv", 1144.5, 4.0, 2.0, {"free": true, "pose": 1})
	veh("sedan", 1124.0, -10.5, PI + 0.4, {"free": true, "door": 1})
	slab(1121.5, 14.0, 0.0, 4.2, 3.6, 1.3)
	rubble(1133.0, 9.0, 8.0, 30)
	# 前沿阵地
	jersey(996.0, -16.0, -PI * 0.5, 10, [2, 3, 6, 7])
	nest(1005.0, -7.0, PI)
	nest(1005.0, 7.0, PI)
	hedgehog(1001.0, 0.0)
	hedgehog(990.0, -7.0)
	hedgehog(990.0, 5.0)
	tent(1024.0, -12.0, 0.0)
	tent(1024.0, 12.0, 0.0)
	veh("humvee", 1030.0, -4.0, PI + 0.3, {"free": true, "sand": true})
	veh("humvee", 1033.0, 5.0, 0.4, {"free": true})
	crate(1018.0, -6.5, 0.2, true, true)
	crate(1019.6, -8.0, 0.6, true)
	crate(1017.0, 7.0, 0.4, true)
	# 二号弹坑
	slab(883.5, 6.0, 0.0, 4.6, 4.0, 1.5)
	slab(907.5, 5.5, PI, 4.4, 3.6, 1.4)
	slab(895.0, -3.5, -PI * 0.5, 4.2, 4.0, 1.4)
	veh("boxtruck", 884.0, -9.5, PI + 0.2, {"free": true, "pose": 1, "burnt": true})
	veh("sedan", 905.0, 13.0, 0.9, {"free": true, "burnt": true, "pose": 3})
	veh("sedan", 899.5, -6.0, 1.9, {"free": true, "burnt": true, "fire": 0.9})
	veh("suv", 880.0, 12.0, 0.2, {"free": true, "burnt": true})
	pillar(909.0, -8.5, 1.4, 8.0)
	rubble(895.0, 5.8, 13.0, 44)


## 北塔（s 745）和它南面的街垒：一个集装箱 + 一辆横过来的巴士，东边留口子；塔门里两个沙袋掩体
func _tower_n() -> void:
	var ks: PackedFloat32Array = bridge.key_s()
	var st := ks[0]
	container(790.0, 10.8, PI * 0.5, 12.2, 0, BOX_PAINTS[1])
	container(790.3, 12.0, PI * 0.5 + 0.1, 6.1, 1, BOX_PAINTS[3])
	veh("bus", 783.5, -3.4, PI * 0.5 + 0.2, {"free": true, "burnt": true})
	jersey(796.0, -16.0, 0.0, 2)
	hedgehog(778.0, -12.0)
	nest(st + 7.0, -7.0, PI)
	nest(st + 7.0, 7.0, PI)
	crate(st + 2.0, 0.0, 0.5, true, true)
	veh("mtruck", st - 6.0, -9.0, PI + 0.1, {"free": true, "bare": true})


## 北边跨 + 北锚碇 + 北引桥（s 0 ~ 720）：东西越来越少 —— 零星丢下的车（往北逃的）、东侧桥边的缺口、一处连环追尾、
## 北锚碇的半截路障、倒下来横在路上的龙门架（能当坡走上去）。
func _north_side() -> void:
	slab(651.0, -13.0, 0.0, 4.0, 3.4, 1.3)
	veh("suv", 671.5, -9.0, PI + 0.6, {"free": true, "burnt": true, "fire": 0.8})
	rubble(661.0, -12.0, 7.0, 22)
	# 连环追尾
	veh("boxtruck", 541.0, -6.0, PI - 0.5, {"free": true})
	veh("sedan", 534.5, -4.0, PI + 0.2, {"free": true, "crush": 0.7})
	veh("suv", 532.0, -9.0, PI - 0.2, {"free": true, "door": 3})
	veh("sedan", 527.0, -5.5, PI + 0.5, {"free": true})
	skid(549.0, -6.0, PI, 12.0, 0.5)
	luggage(530.0, -12.0, 5)
	# 北锚碇的路障
	var ks: PackedFloat32Array = bridge.key_s()
	var sa := ks[2]
	jersey(sa + 14.0, 16.0, PI * 0.5, 4)
	jersey(sa + 8.0, -16.0, -PI * 0.5, 3)
	nest(sa + 20.0, 4.0, 0.0)
	veh("mtruck", sa + 2.0, 9.5, 0.2, {"free": true})
	crate(sa + 16.0, -6.0, 0.2, true)
	# 北边跨西半幅：又一处土系法诀的岩柱（小一号），掀翻一辆悍马；东半幅留给人走
	pillar(628.0, 6.5, 1.3, 7.5)
	pillar(634.5, 12.0, 1.1, 4.6)
	pillar(621.5, 12.5, 1.2, 3.0, true, 0.22, 2.4)
	pillar_fallen(640.0, 5.0, 0.5, 1.1, 3)
	veh("humvee", 619.0, 4.5, 1.9, {"free": true, "pose": 1, "burnt": true})
	veh("sedan", 636.0, -3.5, PI + 0.9, {"free": true, "door": 1})
	cracks(628.0, 8.0, 9.0, 7)
	rubble(629.0, 8.5, 9.0, 26)
	# 北锚碇北面：折刀的货柜车横在西侧四条车道上，货箱散了一地
	rig(470.0, 8.0, PI - 0.3, 0.7, "trailer", {"paint": BLUE}, {"paint": WHITE})
	crate(462.0, 3.0, 0.3)
	crate(460.5, 5.2, 1.1)
	crate(463.5, 12.5, 0.7, false, true)
	skid(482.0, 8.0, PI, 14.0, 0.4)
	_models_north()
	# 北引桥
	gantry(312.0, true)
	veh("bus", 150.0, -6.2, PI + 0.05, {"free": true, "door": 1})
	gantry(84.0)
	jam(420.0, 700.0, [0, 1, 2, 3], 0.12, 0.26, PI, 0.12)
	jam(420.0, 700.0, [4, 5, 6, 7], 0.06, 0.12, PI, 0.1)
	jam(20.0, 390.0, [0, 1, 2, 3], 0.2, 0.12, PI, 0.05)
	jam(20.0, 390.0, [5, 6], 0.05, 0.08, PI, 0.0)


# ---------- 模型道具（第二轮） ----------

## 一批被打倒的铁穹小兵：[种类, s, u, 朝向, 烧没烧]。手机上隔一个摆一个
func _fallen(list: Array) -> void:
	for i in list.size():
		if mobile and i % 2 == 1:
			continue
		var e: Array = list[i]
		var o := {"tint": DULL}
		if bool(e[4]):
			o = {"burnt": true}
		mveh(str(e[0]), float(e[1]), float(e[2]), float(e[3]), o)
		if not bool(e[4]) and i % 3 == 0:
			rubble(float(e[1]), float(e[2]), 2.6, 6, STEEL_D)


## 北塔以南（s > 700）的模型道具。都走占位表：压到刷怪点空场 / 已经摆了的东西就不摆（记在 mskip 里，自检时打印）
func _models() -> void:
	if not has_model("drill"):
		return
	# —— 铁穹巨像：它把主跨钻塌了（断桥就在北面 60 米），自己被打瘫在东半幅，旁边就是 s=1436 那个空场
	var tx := mveh("titan", 1462.0, -8.5, 0.12, {"tint": WRECK, "lift": -0.6, "lean": -0.06, "roll": 0.09, "fire": 2.0})
	if tx != Transform3D.IDENTITY:
		cracks(1462.0, -8.5, 16.0, 12)
		rubble(1462.0, -8.5, 10.0, 34)
		rubble(1455.0, -1.5, 3.0, 8, STEEL_D)
	# —— 铁穹裂地战车：从桥面底下钻上来的。顶鼓的那处弹坑正中露着半截，另外几处弹坑边各瘫着一辆
	mveh("drill", 2118.0, -6.0, 0.5, {"free": true, "tint": WRECK, "lift": -0.9, "lean": 0.42, "fire": 1.1})
	mveh("drill", 1833.5, -9.0, PI + 0.4, {"burnt": true, "roll": 0.2})
	if mveh("drill", 1741.5, -13.2, 1.2, {"tint": WRECK, "lift": -0.6, "lean": 0.3}) != Transform3D.IDENTITY:
		cracks(1741.5, -13.2, 7.0, 6)
	mveh("drill", 871.5, 2.5, 0.3, {"tint": WRECK, "roll": -0.12, "fire": 1.0})
	# —— 被打倒的钳击兵 / 炮击兵：军方每处阵地的北面（它们是从北边压过来的）
	_fallen([["claw", 2138.0, 7.5, 0.4, false], ["gunner", 2172.0, -11.0, 2.0, true], ["gunner", 2062.0, -9.0, 1.1, false],
			["claw", 1703.0, 8.5, 2.6, false], ["gunner", 1697.5, 13.0, 0.3, true], ["claw", 1766.0, 9.5, 1.0, true],
			["gunner", 1772.0, -9.0, 3.0, false], ["claw", 1783.0, -13.0, 0.2, false],
			["claw", 1594.0, 5.0, 0.8, true], ["gunner", 1588.5, -9.0, 2.4, false], ["claw", 1581.0, 11.5, 4.0, false],
			["gunner", 1296.0, 10.0, 0.5, false], ["claw", 1215.0, 8.5, 1.2, true], ["gunner", 1174.0, -9.0, 2.2, false],
			["claw", 984.0, -12.5, 0.3, false], ["gunner", 979.0, 11.0, 5.0, true], ["claw", 971.5, -6.0, 1.7, true], ["gunner", 966.0, 4.5, 0.9, false]])
	# —— 军方的机甲：站岗的三台（检查站、车队阵地、前沿阵地），被击毁的两台，断桥南面还守着一台
	mveh("mech", 2606.0, 7.0, PI + 0.2)
	mveh("mech", 1740.5, 12.2, PI - 0.15)
	mveh("mech", 1040.0, -11.5, PI + 0.1)
	mveh("breaker", 1424.0, 10.0, PI + 0.3)
	mveh("breaker", 2369.0, 11.0, 0.6, {"burnt": true, "pose": 1})
	mveh("breaker", 811.0, 7.0, 1.2, {"burnt": true, "pose": 2, "fire": 1.0})
	# —— 坠毁的战机：一头扎在西半幅
	if mveh("jet", 1538.0, 8.5, 2.5, {"tint": WRECK, "lift": -0.5, "lean": -0.28, "roll": 0.3, "fire": 1.4}) != Transform3D.IDENTITY:
		cracks(1538.0, 8.5, 12.0, 9)
		rubble(1538.0, 8.5, 7.0, 16, STEEL_D)
	# —— 零星的模型车
	mveh("buggy", 2230.0, 9.0, 0.4)
	mveh("car", 1647.0, -10.5, PI + 0.2)
	mveh("car", 2006.0, 13.0, 0.6, {"burnt": true})
	mveh("cabrio", 1180.0, 11.5, 0.2)
	# —— 炸药桶
	barrels(2643.0, 7.5, 3)
	barrels(2385.0, 7.0, 2)
	barrels(1731.0, 13.5, 2)
	barrels(1615.0, -13.5, 3)
	barrels(1013.0, 1.0, 3)
	# —— 铁丝网：前沿阵地背后的围栏（中间留 11 米的口子）、南引桥东边护栏外的一段
	fence(1048.0, 4.0, -PI * 0.5, 4, [2])
	fence(1048.0, -16.0, -PI * 0.5, 3)
	fence(2570.0, -16.4, PI, 4, [2])
	# —— 警示钢板：断桥两头各一道，把塌掉的那半幅拦起来
	steel(1414.0, -15.5, -PI * 0.5, 4)
	steel(1357.0, -16.0, -PI * 0.5, 4)
	# —— 断下来的桁架：南塔横梁砸下来的地方、断桥两头、西侧缺口
	truss(2031.0, 11.5, 0.4)
	truss(2010.0, -12.5, 1.0, 2.2, 0.3)
	truss(1411.5, -3.5, 0.2, 2.0)
	truss(1360.0, -3.0, 0.7, 2.2, -0.25)
	truss(1147.5, 13.5, 1.1)
	truss(1118.0, 9.5, 0.3, 1.9, 0.2)
	# —— 南锚碇塌下来的混凝土：补几块带贴图的小块
	block(2338.0, 3.0, 0.5, Vector3(1.8, 1.4, 1.6), false, 0.12)
	block(2349.5, 13.6, 1.1, Vector3(2.2, 1.5, 1.7), true, -0.1)
	block(2363.5, -2.5, 0.2, Vector3(1.5, 1.3, 1.4), true, 0.08)
	# —— 洞口边上的修补铁板（抢修到一半）
	plates(1846.0, -0.5, 3)
	plates(1370.0, 4.0, 3)
	plates(1131.0, 6.5, 3)
	plates(886.0, -1.5, 3)
	# —— 人行道上的垃圾桶（每 55 米左右一只，倒了一半）
	var s := 60.0
	var side := 1.0
	while s < total - 40.0:
		bin(s + mrng.randf_range(-6.0, 6.0), side * (rw + 1.7), mrng.randf() < 0.45)
		side = -side
		s += 55.0


## 北塔以北（s < 700）的模型道具：越往北越少
func _models_north() -> void:
	if not has_model("drill"):
		return
	mveh("drill", 682.0, 6.0, 0.3, {"tint": WRECK, "roll": 0.15, "fire": 0.9})
	_fallen([["claw", 556.0, 8.0, 0.6, false], ["gunner", 505.0, 10.5, 2.8, true], ["claw", 441.0, -9.0, 1.9, false],
			["gunner", 360.0, 7.5, 0.4, false], ["claw", 250.0, -3.0, 3.3, true]])
	mveh("buggy", 583.0, -12.0, PI + 0.5)
	block(674.5, -13.5, 0.3, Vector3(1.6, 1.3, 1.5), true, 0.1)
	plates(657.0, -9.0, 2)
	barrels(424.0, 11.0, 2)


## 路灯：两侧每 45.72 米（三根吊索）一盏；越靠近损伤热点倒得越多
func _lamps() -> void:
	var ks: PackedFloat32Array = bridge.key_s()
	var s := 22.0
	while s < total - 20.0:
		var skip := false
		for k in 4:
			if absf(s - ks[k]) < 13.0:
				skip = true
		if not skip:
			var hv := hot(s)
			for side: float in [-1.0, 1.0]:
				var r := rng.randf()
				var state := 0
				if r < 0.42 * hv:
					state = 2
				elif r < 0.68 * hv:
					state = 1
				elif r < 0.85 * hv:
					state = 3
				elif r < 0.85 * hv + 0.04:
					state = 1
				lamp(s, side, state)
		s += 45.72


## 填空：主跨上零星的弃车 / 烧毁的车（按占位表塞进段落之间），热点附近的碎渣和焦痕，沿路的行李
func _clutter() -> void:
	var ks: PackedFloat32Array = bridge.key_s()
	# 边跨和主跨：密度不高，烧毁的比例跟着损伤程度走
	jam(ks[1] + 30.0, ks[3] - 40.0, [0, 1, 2, 3], 0.16, 0.22, PI, 0.25)
	jam(ks[1] + 30.0, ks[3] - 40.0, [4, 5, 6, 7], 0.2, 0.3, 0.0, 0.2)
	jam(ks[0] + 60.0, ks[1] - 30.0, [0, 1, 2, 3], 0.13, 0.13, PI, 0.5)
	jam(ks[0] + 60.0, ks[1] - 30.0, [4, 5, 6, 7], 0.13, 0.13, 0.0, 0.5)
	var s := 30.0
	while s < total - 30.0:
		var hv := hot(s)
		if rng.randf() < 0.25 + hv * 0.6:
			var u := rng.randf_range(-rw + 1.5, rw - 1.5)
			rubble(s, u, 2.0 + hv * 4.0, 4 + int(hv * 12.0))
			if hv > 0.25 and rng.randf() < 0.5 and not in_hole(s, u, 4.0):
				scorch(s, u, rng.randf_range(1.8, 3.6))
		s += rng.randf_range(9.0, 20.0)


# ---------- 烟 / 火 ----------

## 一张 MultiMesh：位置在顶点着色器里按时间往上飘（不透明的色块烟团，不走粒子、不半透明）
func _build_smoke() -> void:
	if burns.is_empty():
		return
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 7 if mobile else 9
	sp.rings = 3 if mobile else 4
	var per_s := 7 if mobile else 10
	var per_f := 3 if mobile else 5
	var n := 0
	for e: Array in burns:
		n += per_s if int(e[2]) == 0 else per_f
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sp
	mm.instance_count = n
	var i := 0
	for e: Array in burns:
		var p: Vector3 = e[0]
		var sz: float = e[1]
		var fire := int(e[2]) == 1
		var cnt := per_f if fire else per_s
		var ph0 := rng.randf()
		for k in cnt:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(rng.randf_range(-0.5, 0.5), 0.0, rng.randf_range(-0.5, 0.5)) * sz))
			# 自定义数据：相位、寿命（秒）、大小、种类（0 烟 / 1 火）
			mm.set_instance_custom_data(i, Color(fposmod(ph0 + float(k) / float(cnt) + rng.randf_range(-0.03, 0.03), 1.0),
					(1.1 if fire else 11.0) * rng.randf_range(0.9, 1.1), sz * rng.randf_range(0.85, 1.15), 1.0 if fire else 0.0))
			i += 1
	var mat := ShaderMaterial.new()
	mat.shader = SH_SMOKE
	mat.set_shader_parameter("srgb_in", RenderingServer.get_current_rendering_method() != "gl_compatibility")
	_smoke = MultiMeshInstance3D.new()
	_smoke.name = "Smoke"
	_smoke.multimesh = mm
	_smoke.material_override = mat
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.extra_cull_margin = 80.0
	_smoke.visibility_range_end = 2600.0
	add_child(_smoke)
	tris += n * (sp.radial_segments * sp.rings * 2)

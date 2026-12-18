extends Node3D
## 葬神剑主的「万剑」：插满整座城的神剑虚影（MultiMesh，落下 / 升空 / 化光全在 shaders/sword_god/sg_ghost.gdshader 里，CPU 只推时钟）。
## rain() 剑雨落下；lift(尖, 方向, 长) 全部升空汇成巨剑；fade() 化光；tick(dt)。
## 2026-12-17 重做（负责人：太规律、不要实体、插得要有艺术感、要砸楼）：一丛一丛地插 —— 每丛各有各的样子
## （炸开的刺冠 / 并排斜着的一列 / 两柄交叉 / 一柄孤零零的巨剑带几柄碎的 / 东倒西歪的一片），来的方向也不同；
## 落地先后按丛随机，丛里挨着落；巨剑砸在楼上，楼真的塌。故意不写 class_name。

const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const SH := preload("res://shaders/sword_god/sg_ghost.gdshader")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SgFx := preload("res://scripts/sword_god/sg_fx.gd")

const COOL := Color(0.50, 0.44, 1.0)
const RED := Color(1.0, 0.16, 0.30)

var level: Node = null
var lite := false
var center := Vector3.ZERO
var mat: ShaderMaterial
var clk := -1.0
var lft := -1.0
var gone := 0.0
var wake := 0.0                         # 全场的剑一起亮起来（大招）
var _fade_v := 0.0
var throne := Vector3.ZERO              # 它站的那柄：剑柄顶在哪
var throne_h := 30.0
var count := 0
var _mm: Array[MultiMesh] = []
var _roof: Array = []                   # [哪个 MultiMesh, 第几个, 底]
var _ri := 0
var wreck: Node = null                  # boss_kit 的拆场景（导演接上）；没接就只插不砸
var _nbig := 0
var _near: Array = []                   # 近处的：[第几秒落地, 位置, 高] 按时间排，落地时给个响动
var _ni := 0
var _hue := COOL
var _hue_to := COOL


## flat = 虚空里（水面是平的、没有楼）：柄数少一些，还有一批悬在半空
func setup(lv: Node, c: Vector3, is_lite: bool, dir: Vector3, flat := false) -> void:
	level = lv
	lite = is_lite
	center = c
	_flat = flat
	_flat_y = c.y
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.render_priority = -3
	mat.set_shader_parameter("nz_b", Nv.NZ_B)
	mat.set_shader_parameter("tex", load(Rig.SWORD_TEX))
	var rng := RandomNumberGenerator.new()
	rng.seed = 8190 if not flat else 577
	var n := (300 if lite else 620) if flat else (620 if lite else 1500)
	_lists = [[], [], [], [], []]
	var bd: Array = level.call("scene_bounds") if level.has_method("scene_bounds") else [c, 900.0, 0.0]
	var rmax := 420.0 if flat else minf(float(bd[1]), 1000.0)
	# 它站的那柄（就是从裂缝里飞出来的那一柄）插在大道正中：不归这里画，这里只记位置
	throne = c + dir * 46.0
	throne_h = 34.0
	throne.y = _top(throne)
	throne.y += throne_h * 0.90
	var tries := 0
	var got := 0
	while got < n and tries < n * 3:
		tries += 1
		var u := rng.randf()
		var r := lerpf(24.0, rmax, pow(u, 1.5))
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if absf((p - c).dot(dir.cross(Vector3.UP))) < 13.0 and (p - c).dot(dir) > -30.0 and r < 190.0:
			continue                       # 大道正中留空：巨剑、裂地的剑气都走这条线
		if Vector2(p.x - throne.x, p.z - throne.z).length() < 16.0:
			continue
		got += _clump(p, r, rng, 0.15 + rng.randf() * 3.9 + clampf(1.0 - r / rmax, 0.0, 1.0) * 0.5)
	if not flat:
		_pick_doom(dir, rng)
	_near.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	_heavy.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	for k in 5:
		var l: Array = _lists[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true          # 兼容渲染档：只开 custom_data 时实例颜色是 0；明写成白的
		mm.mesh = Rig.mesh_of("god%d" % k)
		mm.instance_count = l.size()
		for i in l.size():
			var e: Array = l[i]
			var h: float = e[1]
			var y: Vector3 = e[2]
			var x := y.cross(Vector3(sin(float(e[3])), 0.13, cos(float(e[3])))).normalized()
			var bs := Basis(x, y, x.cross(y)).scaled_local(Vector3(h * float(e[4]), h, h * float(e[4])))
			mm.set_instance_transform(i, Transform3D(bs, e[0]))
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(float(e[5]), rng.randf(), float(e[7]), h))
			if e.size() > 8:
				(_doom[int(e[8])] as Dictionary)["at"] = [k, i, mm.get_instance_transform(i)]
			elif bool(e[6]):
				_roof.append([k, i, (e[0] as Vector3).y])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(c - Vector3(rmax + 80.0, 100.0, rmax + 80.0) - global_position, Vector3((rmax + 80.0) * 2.0, 900.0, (rmax + 80.0) * 2.0))
		add_child(mi)
		_mm.append(mm)
		count += l.size()
	_lists.clear()
	_push()


var _flat := false
var _flat_y := 0.0
var _lists: Array = []
var _heavy: Array = []                  # 砸楼的：[第几秒, 位置, 高, 飞来的方向]
var _hi := 0


var _doom: Array = []                   # 要塌的楼：{b 楼号, t 第几秒, at 那柄巨剑, cut 断在哪, ...}


## 挑大道前方两侧的十来栋高楼：每栋从天上贯下来一柄百米巨剑，楼从断口往上整段塌下去
func _pick_doom(dir: Vector3, rng: RandomNumberGenerator) -> void:
	var dk: Variant = level.get("dk")
	if not (dk is Node3D):
		return
	var g: Object = (dk as Node3D).get("g")
	if g == null:
		return
	var rc: PackedInt32Array = g.get("b_rect")
	var tp: PackedFloat32Array = g.get("b_top")
	var side := dir.cross(Vector3.UP).normalized()
	var cand: Array = []
	for b in range(1, tp.size()):
		var m := Vector3(float(rc[b * 4] + rc[b * 4 + 2]) * 0.5, 0.0, float(rc[b * 4 + 1] + rc[b * 4 + 3]) * 0.5)
		var v := m - center
		var f := v.dot(dir)
		var l := absf(v.dot(side))
		if f < 20.0 or f > 360.0 or l < 22.0 or l > 60.0 + f * 0.5:
			continue
		var gy := float(level.call("ground", m.x, m.z))
		var hh := tp[b] - gy
		if hh < 34.0 or rc[b * 4 + 2] - rc[b * 4] > 90 or rc[b * 4 + 3] - rc[b * 4 + 1] > 90:
			continue
		cand.append([f * 0.5 + rng.randf() * 60.0, b, m, gy, hh])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var want := 5 if lite else 10
	for e: Array in cand:
		var m: Vector3 = e[2]
		var ok := true
		for o: Dictionary in _doom:
			if (o["m"] as Vector3).distance_to(m) < 42.0:
				ok = false
				break
		if not ok:
			continue
		var i := _doom.size()
		var h := rng.randf_range(78.0, 135.0)
		var t := 0.55 + 0.26 * float(i) + rng.randf() * 0.12
		var gy := float(e[3])
		var hh := float(e[4])
		var p := Vector3(m.x, gy + hh, m.z)
		var yaw := rng.randf() * TAU
		var til := rng.randf_range(0.14, 0.55)
		var y := (Vector3(cos(yaw), 0.0, sin(yaw)) * sin(til) + Vector3.UP * cos(til)).normalized()
		p -= y * h * rng.randf_range(0.18, 0.30)
		(_lists[[0, 2, 4][i % 3]] as Array).append([p, h, y, rng.randf() * TAU, 1.5, t, true, 1.0, i])
		_doom.append({"b": int(e[1]), "t": t, "m": m, "g": gy, "top": gy + hh, "cut": ceilf((gy + hh * rng.randf_range(0.10, 0.42)) / 8.0) * 8.0, "y": y, "h": h, "st": 0})
		if _doom.size() >= want:
			break


func _tick_doom() -> void:
	var dkv: Variant = level.get("dk")
	var dk: Node3D = dkv as Node3D if dkv is Node3D else null
	for d: Dictionary in _doom:
		if int(d["st"]) == 2 or clk < float(d["t"]):
			continue
		if int(d["st"]) == 0:
			d["st"] = 1
			if dk == null or clk - float(d["t"]) > 0.6:
				d["st"] = 2
				continue
			var top := Vector3((d["m"] as Vector3).x, float(d["top"]), (d["m"] as Vector3).z)
			dk.set("max_falls", 3 if lite else 7)               # 演出这几秒多让几栋一起倒
			var pend: Dictionary = dk.get("_col_pend")
			pend[int(d["b"])] = minf(float(pend.get(int(d["b"]), 1.0e9)), float(d["cut"]))
			SgFx.burst_rocks(top, 14, 30.0, 0.8, 2.4, Vector3.UP)
			SgFx.hoop(top, d["y"], 4.0, 34.0, 0.6)
			Nv.emit(Nv.GLOW, top, Vector3.ZERO, 0.6, 40.0, 70.0, 0.9, 0.0, 0.0, 0.0, 0.0, _hue)
			for i in 2:
				SgFx.bolt(top + (d["y"] as Vector3) * float(d["h"]) * 0.5, top + Nv.rand_dir() * Vector3(30, 6, 30), 1.4, 0.35, _hue, 0.2, 10)
			Sfx.play_at("slam", top, 3.0, 0.5, 90.0, 600.0)
			Sfx.play_at("rock_break", top, 2.0, 0.6, 90.0, 600.0)
			continue
		# 楼往下坐，剑跟着一起歪下去；塌完插在废墟里
		var fs: Dictionary = dk.call("fall_state", int(d["b"])) if dk != null else {}
		if fs.is_empty():
			if clk - float(d["t"]) > 9.0:
				d["st"] = 2
				if dk != null:
					dk.set("max_falls", 2 if lite else 3)
			continue
		var at: Array = d["at"]
		var x0: Transform3D = at[2]
		var xf: Transform3D = (fs["xf"] as Transform3D) * x0
		var lo := float(fs["cut"]) - float(d["h"]) * 0.16
		xf.origin.y = maxf(xf.origin.y, lo)
		_mm[int(at[0])].set_instance_transform(int(at[1]), xf)


## 一丛。返回放了几柄
func _clump(p: Vector3, r: float, rng: RandomNumberGenerator, t: float) -> int:
	var far := clampf((r - 50.0) / 320.0, 0.0, 1.0)
	var sz := rng.randf_range(4.0, 9.5) + far * rng.randf_range(2.0, 16.0)
	var a0 := rng.randf() * TAU
	var kind := rng.randf()
	var n := 0
	if kind < 0.24:
		# 刺冠：从一个点往四面炸开，中间的高、边上的快躺平
		var m := rng.randi_range(6, 13)
		for i in m:
			var a := a0 + TAU * float(i) / float(m) + rng.randf_range(-0.3, 0.3)
			var til := rng.randf_range(0.35, 1.12)
			n += _one(p + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(0.2, 1.4), a, til, sz * rng.randf_range(0.6, 1.2) * (1.15 - til * 0.35), rng, t + rng.randf() * 0.22)
		n += _one(p, a0, 0.1, sz * 1.5, rng, t)
	elif kind < 0.44:
		# 一列：都朝一个方向斜，越往后越高
		var m := rng.randi_range(4, 9)
		var d := Vector3(cos(a0), 0.0, sin(a0))
		var til := rng.randf_range(0.35, 0.75)
		for i in m:
			n += _one(p + d * float(i) * sz * 0.28 + d.cross(Vector3.UP) * rng.randf_range(-0.8, 0.8), a0 + PI + rng.randf_range(-0.12, 0.12), til + rng.randf_range(-0.08, 0.08), sz * (0.55 + 0.16 * float(i)), rng, t + 0.07 * float(i))
	elif kind < 0.60:
		# 交叉
		n += _one(p + Vector3(cos(a0), 0, sin(a0)) * sz * 0.24, a0 + PI, 0.5, sz * 1.25, rng, t)
		n += _one(p - Vector3(cos(a0), 0, sin(a0)) * sz * 0.24, a0, 0.55, sz * 1.15, rng, t + 0.16)
		n += _one(p + Vector3(cos(a0 + 1.6), 0, sin(a0 + 1.6)) * 1.5, a0 + 1.4, 0.95, sz * 0.6, rng, t + 0.3)
	elif kind < 0.72 and r > 70.0:
		# 一柄巨剑：斜着贯进来，砸在楼上就把楼砸塌；脚边散着几柄小的
		var h := rng.randf_range(44.0, 105.0) if r > 110.0 else rng.randf_range(26.0, 44.0)
		var til := rng.randf_range(0.10, 0.62)
		n += _one(p, a0, til, h, rng, t, rng.randf_range(0.7, 1.0))
		for i in rng.randi_range(2, 5):
			n += _one(p + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * h * 0.2, rng.randf() * TAU, rng.randf_range(0.2, 1.1), h * rng.randf_range(0.10, 0.2), rng, t + rng.randf_range(0.1, 0.6))
	else:
		# 东倒西歪的一片
		for i in rng.randi_range(3, 8):
			var a := rng.randf() * TAU
			n += _one(p + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(1.0, sz * 1.3), rng.randf() * TAU, pow(rng.randf(), 1.4) * 1.25, sz * rng.randf_range(0.45, 1.3), rng, t + rng.randf() * 0.7)
	return n


## 一柄：朝 yaw 那边歪 tilt 弧度
func _one(p: Vector3, yaw: float, tilt: float, h: float, rng: RandomNumberGenerator, t: float, lum := -1.0) -> int:
	p.y = _top(p)
	var g := _flat_y if _flat else float(level.call("ground", p.x, p.z))
	var roof := p.y - g > 4.0
	if not roof and p.y < -1.0:
		return 0
	if roof and p.distance_to(Vector3(center.x, p.y, center.z)) < 110.0:
		h = minf(h, 12.0)
	var y := (Vector3(cos(yaw), 0.0, sin(yaw)) * sin(tilt) + Vector3.UP * cos(tilt)).normalized()
	var d := Vector2(p.x - center.x, p.z - center.z).length()
	if _flat and rng.randf() < 0.16 and d > 40.0:
		p.y += rng.randf_range(8.0, 70.0)                  # 虚空里：有些悬着没落下来
	else:
		p -= y * h * rng.randf_range(0.04, 0.24)            # 扎进去多深也不一样
	var k := rng.randi_range(0, 4)
	if h > 34.0:
		k = [0, 2, 4][rng.randi_range(0, 2)]
	(_lists[k] as Array).append([p, h, y, rng.randf() * TAU, rng.randf_range(0.9, 1.35), t, roof and not _flat, pow(rng.randf(), 2.0) if lum < 0.0 else lum])
	if d < 95.0 and h > 6.0:
		_near.append([t, p + y * h * 0.12, h, y])
	if not _flat and roof and (h > 30.0 or d < 210.0 and h > 9.0):
		_heavy.append([t, p, h, -y, p.y - g])
	return 1


func _top(p: Vector3) -> float:
	if _flat:
		return _flat_y
	return float(level.call("floor_at", p.x, p.z)) if level.has_method("floor_at") else float(level.call("ground", p.x, p.z))


func rain(from := 0.0) -> void:
	clk = from
	lft = -1.0
	gone = 0.0
	_fade_v = 0.0
	_ni = 0
	_hi = 0 if from < 1.0 else _heavy.size()
	while _ni < _near.size() and float((_near[_ni] as Array)[0]) < from:
		_ni += 1
	_push()


## 已经落完的样子（自检跳过登场 / 联机半路进来）
func settled() -> void:
	rain(30.0)


func lift(tip: Vector3, dir: Vector3, l: float) -> void:
	lft = 0.0
	mat.set_shader_parameter("g_tip", tip)
	mat.set_shader_parameter("g_dir", dir)
	mat.set_shader_parameter("g_len", l)


func fade(sec: float) -> void:
	_fade_v = 1.0 / maxf(sec, 0.1)


func set_hue(c: Color, snap := false) -> void:
	_hue_to = c
	if snap:
		_hue = c


func tick(dt: float) -> void:
	if clk < 0.0:
		return
	clk += dt
	if lft >= 0.0:
		lft += dt
	gone = minf(gone + _fade_v * dt, 1.0)
	_hue = _hue.lerp(_hue_to, 1.0 - exp(-1.5 * dt))
	_push()
	# 近处的落地：裂口、掀石头、一把火星、声音
	var n := 0
	while _ni < _near.size() and float((_near[_ni] as Array)[0]) <= clk:
		var e: Array = _near[_ni]
		_ni += 1
		n += 1
		if n > 3 or clk - float(e[0]) > 0.3:
			continue
		var p: Vector3 = e[1]
		p.y = _top(p) + 0.1
		Nv.ring(p, 1.0, float(e[2]) * 0.9, 0.45)
		Nv.sparks(p, 8, 18.0, 0.3, e[3], 0.8, 0.6, -20.0, _hue.lerp(Color.WHITE, 0.6))
		Nv.emit(Nv.GLOW, p + Vector3.UP, Vector3.ZERO, 0.4, float(e[2]) * 0.5, float(e[2]) * 0.9, 0.7, 0.0, 0.0, 0.0, 0.0, _hue)
		if n == 1:
			SgFx.burst_rocks(p, 8, 11.0, 0.15, 0.7, e[3])
			Sfx.play_at("sword_sea_stick", p, 1.0, randf_range(0.6, 0.85), 30.0, 190.0)
	# 砸在楼上的：顺着来的方向一路捅进去，大的连楼脚一起捅穿 —— 楼就塌了
	n = 0
	while _hi < _heavy.size() and float((_heavy[_hi] as Array)[0]) <= clk and wreck != null:
		var e: Array = _heavy[_hi]
		_hi += 1
		n += 1
		if n > 2:
			continue
		var p: Vector3 = e[1]
		var d: Vector3 = e[3]
		var h := float(e[2])
		var bh := float(e[4])
		var big := h > 30.0
		var rr := clampf(h * 0.11, 3.5, 8.8)
		wreck.call("hit", p + Vector3.DOWN * 1.5, rr, 4.0, d, n > 1, true, true)
		if big or _nbig < 14:
			_nbig += 1
			var foot := p + d * minf(bh / maxf(-d.y, 0.3), 70.0)
			foot.y = p.y - bh + 3.5
			wreck.call("hit", p.lerp(foot, 0.5), rr, 3.4, d, true, true, true)
			for o: Vector3 in [Vector3.ZERO, Vector3(8, 0, 0), Vector3(-8, 0, 0), Vector3(0, 0, 8), Vector3(0, 0, -8)]:
				wreck.call("hit", foot + o, 8.5, 4.5, d, o != Vector3.ZERO, true, true)
		if n == 1:
			SgFx.burst_rocks(p, 12, 20.0, 0.5, 2.2, -d)
			Nv.emit(Nv.GLOW, p, Vector3.ZERO, 0.5, rr * 3.0, rr * 6.0, 0.8, 0.0, 0.0, 0.0, 0.0, _hue)
			Sfx.play_at("rock_break", p, 2.0, randf_range(0.6, 0.8), 60.0, 420.0)
			if big:
				Sfx.play_at("brk_collapse", p, 2.0, randf_range(0.8, 1.0), 80.0, 500.0)
	_tick_doom()
	# 楼塌了，插在上面的掉下去
	if lft < 0.0 and clk > 5.0 and not _roof.is_empty():
		for _i in 6:
			_ri = (_ri + 1) % _roof.size()
			var r: Array = _roof[_ri]
			var mm := _mm[int(r[0])]
			var xf := mm.get_instance_transform(int(r[1]))
			if xf.origin.distance_squared_to(center) > 62500.0:
				continue
			var top := _top(xf.origin)
			if top < float(r[2]) - 3.0:
				xf.origin.y = top - xf.basis.y.y * 0.1
				r[2] = xf.origin.y
				mm.set_instance_transform(int(r[1]), xf)


func _push() -> void:
	mat.set_shader_parameter("clk", clk)
	mat.set_shader_parameter("lift", lft)
	mat.set_shader_parameter("gone", gone)
	mat.set_shader_parameter("hue", _hue)
	mat.set_shader_parameter("deep", Color(_hue.r * 0.30, _hue.g * 0.14, _hue.b * 0.42))
	mat.set_shader_parameter("wake", wake)
	visible = clk >= 0.0 and gone < 1.0 and (lft < 0.0 or lft < 4.2)

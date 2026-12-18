extends Node3D
## TB-01 东京铁塔 Boss 战：把塔熔断（三阶转场，设计 _tasks/tt_boss/DESIGN.md 第 5 节）。导演（tb_director.gd）建一个挂在自己下面，重打 / 退场时 reset()。
## 关卡的塔是烘焙好的一整个网格（节点 TokyoTower 下几块，顶点直接是世界坐标）。不改网格、不改关卡的着色器：
## · 开切：关卡那几块换上 shaders/tt_boss/tb_tower.gdshader 的「只留断口以下」材质；断口以上另挂一份同网格的「只留断口以上」；断口烧红；
## · 切完：断口以上再分三截（各一份同网格、各留自己那一段），先一起朝一边歪，再各自砸到定好的落点 ——
##   大展望台那截、顶层展望台那截横着砸在外圈的楼上（压到的楼整栋推倒），天线那截倒插进场子里（留着当掩体：挡日轮、挡光炮、能站上去）。
## · 碰撞：断口以上不再算实心（关卡的 tb_cut_y）、天线那截按一根圆柱算（关卡的 tb_solids）；挡不挡视线另给 Boss 一份 blockers。
## 故意不写 class_name。

const SH := preload("res://shaders/tt_boss/tb_tower.gdshader")
const TbFx := preload("res://scripts/tt_boss/tb_fx.gd")
const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const ComicSfx := preload("res://scripts/comic_sfx.gd")

const TOPPLE_T := 1.4            # 先一起歪这么久
const TOPPLE_ANG := 0.42

var level: Node = null
var director: Node = null
var mobile := false
var base := Vector3.ZERO         # 塔脚（地面）
var cut := 120.0                 # 断口离塔脚多高
var top := 333.0
var severed := false
var cutting := false
var settled := false             # 三截都落定了
var blockers: Array = []         # 落下来的几截：[a, b, r]（Boss 查视线 / 大招的黑洞照不照得到用）
var solids: Array = []           # 给关卡碰撞的圆柱：[x, z, r, y0, y1]
var stat := {"flat": 0, "hits": 0}

var _src: Array = []             # 关卡的塔网格（MeshInstance3D）
var _mat0: Material = null
var _stump: ShaderMaterial = null
var _upper: Node3D = null
var _upper_mat: ShaderMaterial = null
var _pieces: Array = []          # {node, mat, lo, hi, c, kind, T, e, a, q1, c1, done}
var _t := 0.0
var _fall_t := 0.0
var _melt := 0.0
var _melt_goal := 0.0
var _melt_rate := 1.0
var _ember_t := 0.0
var _dir := Vector3.RIGHT
var _hinge := Vector3.ZERO
var _axis := Vector3.FORWARD


func setup(lv: Node, dir_node: Node, is_mobile: bool) -> void:
	level = lv
	director = dir_node
	mobile = is_mobile
	var tp: Variant = lv.get("tower_pos")
	if tp is Vector3:
		base = tp
	var root := lv.get_node_or_null("TokyoTower")
	if root == null:
		return
	for c: Node in root.get_children():
		if c is MeshInstance3D:
			_src.append(c)
	if not _src.is_empty():
		_mat0 = (_src[0] as MeshInstance3D).material_override


func ok() -> bool:
	return not _src.is_empty() and _mat0 != null


func _mk_mat(lo: float, hi: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	if _mat0 is ShaderMaterial:
		for k: String in ["srgb_in", "base_y"]:
			m.set_shader_parameter(k, (_mat0 as ShaderMaterial).get_shader_parameter(k))
	m.set_shader_parameter("cut_lo", lo)
	m.set_shader_parameter("cut_hi", hi)
	return m


## 同一份塔网格再挂一遍（材质决定留哪一段）
func _clone(m: ShaderMaterial) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	for s: MeshInstance3D in _src:
		var mi := MeshInstance3D.new()
		mi.mesh = s.mesh
		mi.transform = s.global_transform
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


## 光炮开始切：塔身换成两半（断口以下 / 以上），断口 dur 秒里烧红
func cut_begin(dur: float) -> void:
	if not ok() or severed or cutting:
		return
	cutting = true
	_stump = _mk_mat(-1.0e5, cut)
	for s: MeshInstance3D in _src:
		s.material_override = _stump
	_upper_mat = _mk_mat(cut, 1.0e5)
	_upper = _clone(_upper_mat)
	_melt = 0.0
	_melt_goal = 1.0
	_melt_rate = 1.0 / maxf(dur, 0.05)


## 切完：上半截朝 dir 倒下去（dir = 水平方向，一般是背着龙的那边）。quick = 自检直接摆到落定的样子
func cut_end(dir: Vector3, quick := false) -> void:
	if not ok() or severed:
		return
	if not cutting:
		cut_begin(0.05)
		_melt = 1.0
	cutting = false
	severed = true
	settled = false
	if _upper != null and is_instance_valid(_upper):
		_upper.queue_free()
	_upper = null
	_dir = Vector3(dir.x, 0.0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.01 else Vector3.RIGHT
	var half := float(level.call("tower_half", cut)) if level.has_method("tower_half") else 24.0
	_hinge = base + Vector3.UP * cut + _dir * half
	_axis = Vector3.UP.cross(_dir).normalized()
	_fall_t = 0.0
	if not quick:
		Sfx.play("boss_td_tower_fall", 6.0)      # 熔断 → 倾倒 → 2.9 秒处砸地，正对上三截落地
	level.set("tb_cut_y", base.y + cut)
	# 三截：大展望台那截 / 顶层展望台那截 / 天线
	var pp: Vector3 = (director.get("player") as Node3D).global_position if director != null and director.get("player") != null else base
	var sd := _dir.rotated(Vector3.UP, 0.9)
	for _k in 6:
		if Vector2(base.x + sd.x * 58.0 - pp.x, base.z + sd.z * 58.0 - pp.z).length() > 28.0:
			break
		sd = sd.rotated(Vector3.UP, 0.7)
	var spec: Array = [
		{"lo": cut, "hi": 200.0, "kind": "lie", "d": _dir.rotated(Vector3.UP, -0.5), "r": 112.0, "T": 3.5, "lift": 16.0},
		{"lo": 200.0, "hi": 262.0, "kind": "lie", "d": _dir.rotated(Vector3.UP, 0.42), "r": 120.0, "T": 3.1, "lift": 13.0},
		{"lo": 262.0, "hi": 1.0e5, "kind": "spire", "d": sd, "r": 58.0, "T": 2.7, "lift": 0.0},
	]
	var q1 := Quaternion(_axis, TOPPLE_ANG)
	for e: Dictionary in spec:
		var lo := float(e["lo"])
		var hi := minf(float(e["hi"]), top)
		var len := hi - lo
		var m := _mk_mat(lo, float(e["hi"]))
		m.set_shader_parameter("melt", 1.0)
		var n := _clone(m)
		var c := base + Vector3.UP * (lo + hi) * 0.5
		var d: Vector3 = e["d"]
		var g := Vector3(base.x + d.x * float(e["r"]), 0.0, base.z + d.z * float(e["r"]))
		g.y = float(level.call("ground", g.x, g.z))
		var a: Vector3
		var ec: Vector3
		if str(e["kind"]) == "spire":
			a = (Vector3.DOWN + d * 0.2 + _dir * 0.08).normalized()       # 尖朝下、斜着插进去
			ec = g - a * (len * 0.5 - 9.0)
		else:
			a = (d * 0.94 + Vector3.UP * 0.34).normalized()               # 横着、外头翘一点（搭在碎楼上）
			ec = g + Vector3.UP * float(e["lift"])
		var c1 := _hinge + Basis(q1) * (c - _hinge)
		_pieces.append({"node": n, "mat": m, "lo": lo, "hi": hi, "len": len, "c": c, "kind": str(e["kind"]), "T": float(e["T"]),
				"e": ec, "a": a, "q1": q1, "q2": Quaternion(Vector3.UP, a) , "c1": c1, "g": g, "done": false})
	if quick:
		_fall_t = 99.0
		_tick_fall(0.0, true)


func reset() -> void:
	for s: Variant in _src:
		if s != null and is_instance_valid(s) and _mat0 != null:
			(s as MeshInstance3D).material_override = _mat0
	if _upper != null and is_instance_valid(_upper):
		_upper.queue_free()
	_upper = null
	for e: Dictionary in _pieces:
		var n: Variant = e["node"]
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_pieces.clear()
	blockers.clear()
	solids.clear()
	severed = false
	cutting = false
	settled = false
	_melt = 0.0
	_melt_goal = 0.0
	if level != null and is_instance_valid(level):
		level.set("tb_cut_y", INF)
		level.set("tb_solids", [])


func _exit_tree() -> void:
	reset()


func _process(delta: float) -> void:
	if not cutting and not severed:
		return
	var dt := Combat.cdt(delta)
	_t += dt
	_melt = move_toward(_melt, _melt_goal, dt * _melt_rate)
	for m: ShaderMaterial in [_stump, _upper_mat]:
		if m != null:
			m.set_shader_parameter("melt", _melt)
			m.set_shader_parameter("t", _t)
	if severed:
		if not settled:
			_fall_t += dt
			_tick_fall(dt, false)
		else:
			_melt_goal = 0.6
			_melt_rate = 0.2
		for e: Dictionary in _pieces:
			(e["mat"] as ShaderMaterial).set_shader_parameter("t", _t)
			(e["mat"] as ShaderMaterial).set_shader_parameter("melt", _melt)
	# 断口一直冒火星
	_ember_t -= dt
	if _ember_t <= 0.0 and TbFx.ok():
		_ember_t = 0.2 if mobile else 0.09
		var half := float(level.call("tower_half", cut)) if level.has_method("tower_half") else 24.0
		var a := randf() * TAU
		var p := base + Vector3.UP * cut + Vector3(cos(a), 0.0, sin(a)) * half * randf_range(0.5, 1.0)
		if cutting or _fall_t < 4.0:
			TbFx.puff(p, Vector3(randf_range(-4.0, 4.0), randf_range(10.0, 22.0), randf_range(-4.0, 4.0)), randf_range(0.6, 1.0), 4.0, randf_range(7.0, 11.0), randf_range(0.5, 1.0), 1.8, 0.6, 2.0)
		else:
			TbFx.embers(p, 4.0, 2)


func _tick_fall(_dt: float, quick: bool) -> void:
	var all_done := true
	for e: Dictionary in _pieces:
		if bool(e["done"]):
			continue
		var n := e["node"] as Node3D
		var c: Vector3 = e["c"]
		var T := float(e["T"])
		var q: Quaternion
		var pos: Vector3
		if _fall_t <= TOPPLE_T:
			var u := _fall_t / TOPPLE_T
			q = Quaternion(_axis, TOPPLE_ANG * u * u)
			pos = _hinge + Basis(q) * (c - _hinge)
		else:
			var v := clampf((_fall_t - TOPPLE_T) / (T - TOPPLE_T), 0.0, 1.0)
			var c1: Vector3 = e["c1"]
			var ec: Vector3 = e["e"]
			q = (e["q1"] as Quaternion).slerp(e["q2"], v * v * (3.0 - 2.0 * v))
			pos = Vector3(lerpf(c1.x, ec.x, v), lerpf(c1.y, ec.y, v * v), lerpf(c1.z, ec.z, v))
			if v >= 1.0:
				e["done"] = true
				_land(e, quick)
		n.transform = Transform3D(Basis(q), pos - Basis(q) * c)
		if not bool(e["done"]):
			all_done = false
			# 掉的时候一路拖火
			if not quick and TbFx.ok() and randf() < 0.6:
				var a: Vector3 = Basis(q) * Vector3.UP
				TbFx.puff(pos + a * randf_range(-0.5, 0.5) * float(e["len"]), Vector3(0.0, 8.0, 0.0), randf_range(0.5, 0.8), 6.0, randf_range(8.0, 12.0), randf_range(0.4, 0.9), 1.4, 0.6, 2.0)
	if all_done:
		settled = true


## 一截砸到地方了
func _land(e: Dictionary, quick: bool) -> void:
	var a: Vector3 = e["a"]
	var ec: Vector3 = e["e"]
	var len := float(e["len"])
	var p0 := ec - a * len * 0.5
	var p1 := ec + a * len * 0.5
	var g: Vector3 = e["g"]
	var spire := str(e["kind"]) == "spire"
	if spire:
		blockers.append([g, g - a * (len - 9.0), 4.5])
		solids.append([g.x, g.z, 4.0, g.y, g.y + (len - 12.0) * absf(a.y)])
		level.set("tb_solids", solids)
	else:
		blockers.append([p0, p1, 9.0])
		# 压到的外圈楼：整栋推倒
		if level.has_method("dk_ring") and level.has_method("dk_flatten"):
			var ring: Array = level.call("dk_ring")
			for b: Dictionary in ring:
				if not bool(b.get("alive", true)):
					continue
				var bc := Vector3((float(b["x0"]) + float(b["x1"])) * 0.5, 0.0, (float(b["z0"]) + float(b["z1"])) * 0.5)
				var half := maxf(float(b["x1"]) - float(b["x0"]), float(b["z1"]) - float(b["z0"])) * 0.5
				var q := Geometry3D.get_closest_point_to_segment(Vector3(bc.x, p0.y, bc.z), p0, p1)
				if Vector2(q.x - bc.x, q.z - bc.z).length() < half + 13.0:
					level.call("dk_flatten", int(b["i"]), Vector3(a.x, 0.0, a.z).normalized())
					stat["flat"] = int(stat["flat"]) + 1
	if quick:
		return
	# 画面 + 声音 + 震
	var cnt := 3 if spire else (4 if mobile else 7)
	for i in cnt:
		var p := g if spire else p0.lerp(p1, float(i) / float(cnt - 1))
		var gp := Vector3(p.x, float(level.call("ground", p.x, p.z)), p.z)
		TbFx.burst(gp + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0)) * (1.0 if spire else 0.0), 12.0 if spire else 10.0)
		TbFx.shards(gp + Vector3.UP * 2.0, 2.4, 4 if mobile else 8, 1.3)
		if not spire and level.has_method("dx_city_blast"):
			level.call("dx_city_blast", p, 12.0, 4.0, Vector3.DOWN, {})
	TbFx.boom(g + Vector3.UP * 3.0, 30.0)
	if spire:
		for i in 6:
			var d := Vector3(cos(TAU * float(i) / 6.0 + 0.3), 0.0, sin(TAU * float(i) / 6.0 + 0.3))
			TbFx.crack(g, d, randf_range(16.0, 28.0), 3.0, 3.0, true)
		TbFx.wave(g, 5.0, 46.0, 3.4, 0.9)
		ComicSfx.pop(g + Vector3.UP * 16.0, "ZUDON!", {"size": 1.8, "tilt": -0.08})
	else:
		ComicSfx.pop(ec + Vector3.UP * 20.0, "GRAAASH!", {"size": 2.0, "tilt": 0.06})
	Sfx.play("slam", -1.0, 0.5)
	Sfx.play("quake", -1.0, 0.6)
	var player := director.get("player") as Player if director != null else null
	if player != null:
		if player.cam != null:
			player.cam.add_trauma(clampf(1.0 - player.global_position.distance_to(g) / 260.0, 0.3, 1.0))
		# 砸到人
		var pc := player.center()
		var q2 := g if spire else Geometry3D.get_closest_point_to_segment(pc, p0, p1)
		if Vector2(q2.x - pc.x, q2.z - pc.z).length() < (10.0 if spire else 14.0) and pc.y - g.y < 34.0:
			stat["hits"] = int(stat["hits"]) + 1
			director.call("hit_player", {"dmg": 28.0, "heavy": true, "kb": 34.0, "launch": "up", "brk": true}, q2)


## a → b 这条线被落下来的几截挡住没有
func blocks(a: Vector3, b: Vector3) -> bool:
	for e: Array in blockers:
		var pts := Geometry3D.get_closest_points_between_segments(a, b, e[0], e[1])
		if pts.size() == 2 and (pts[0] as Vector3).distance_to(pts[1]) < float(e[2]):
			return true
	return false

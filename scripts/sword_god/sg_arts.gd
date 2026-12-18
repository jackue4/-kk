extends "res://scripts/sword_god/sg_body.gd"
## 二阶段起的新招（弹幕 / 钻裂缝）和一、二阶段的大招。sg_boss 在它上面接着写换剑和挨打。故意不写 class_name。
##   comet    星陨：一簇簇彗星绕着弧线落过来（参考图四）。能弹
##   lattice  剑幕：一整面飞剑推过来，留着一道缺口。钻缺口 / 飞过去 / 弹开面前那几柄
##   wheel    剑轮：剑在你四周围成一圈，一拍一拍往里扎。踩着拍子弹
##   rdash    裂步：一刀划开空间钻进去，从你背后、侧面、头顶的裂缝里劈出来；最后一刀红招
##   sever    一阶大招「裁城」；rift 二阶大招「裂界」
##   duel     问剑（2026-12-17 负责人：弹反要有专门的一波）：退远、升空、摆开架势，一拍一柄晶剑射过来 —— 看黄圈一柄柄弹回去；
##            一二三阶 3 / 5 / 7 柄，越到后面拍子越紧；全弹回去它架不住，踉跄

const SH_PHANTOM := preload("res://shaders/sword_god/sg_phantom.gdshader")
const GRAND_AT: Array[float] = [0.84, 0.52]      # 一、二阶段血掉到这儿放大招（一场各一次）
const RED_LINE := {"c_core": Color(1.0, 0.96, 0.94), "c_hot": Color(1.0, 0.45, 0.42), "c_body": Color(1.0, 0.10, 0.16), "c_deep": Color(0.5, 0.0, 0.16), "c_dark": Color(0.1, 0.0, 0.05), "band": 0.5}
const PINK := Color(1.0, 0.32, 0.82)

var grand_done: Array[bool] = [false, false]
var _grand := false                              # 正在放一、二阶段的大招：打不断
var _air_h := 1.6                                # 二阶起平时悬多高（时高时低，逼人上天）


func _cancel() -> void:
	super()
	_grand = false
	if _m != null:
		_m.visible = true


## 该放大招了吗（sg_boss._choose 问）
func _grand_due() -> String:
	if phase < 2 and not grand_done[phase] and hp < GRAND_AT[phase] * max_hp:
		return "sever" if phase == 0 else "rift"
	return ""


# ====================================================================
# 积木
# ====================================================================

## 一柄巨剑虚影。返回特效节点，meta "m" = 材质；摆放用 _blade_at
func _phantom(h: float, col: Color, life: float, tick: Callable, mesh := "god1") -> Node3D:
	var m := ShaderMaterial.new()
	m.shader = SH_PHANTOM
	m.render_priority = 1
	m.set_shader_parameter("nz_b", Nv.NZ_B)
	m.set_shader_parameter("tex", load(Rig.SWORD_TEX))
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("len", h)
	var n := Nv.run(life, func(nd: Nv.Fx, t: float, dt: float) -> void: tick.call(nd, t, dt), aim_point())
	n.set_meta("m", m)
	n.set_meta("h", h)
	Nv.mesh_node(Rig.mesh_of(mesh), m, n, h)
	_blade_at(n, Vector3(0.0, -900.0, 0.0), Vector3.DOWN)
	return n


## 剑尖在 tip、朝 d 刺；edge = 刃口朝哪边（挥的时候朝挥的方向，不然就是拿剑面拍人）
static func _blade_at(n: Node3D, tip: Vector3, d: Vector3, fat := 1.3, edge := Vector3.ZERO) -> void:
	var h := float(n.get_meta("h"))
	var y := -d.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var e := edge - y * edge.dot(y)
	if e.length_squared() > 0.01:
		x = e.normalized()
	n.global_transform = Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3(h * fat, h, h * fat)), tip)


static func _clip(n: Node3D, p: Vector3, nn: Vector3) -> void:
	_sp(n, "clip_p", p)
	_sp(n, "clip_n", nn)


static func _sp(n: Node3D, k: String, v: Variant) -> void:
	(n.get_meta("m") as ShaderMaterial).set_shader_parameter(k, v)


## 裂缝里刺出来一柄巨剑：裂缝张开 → 剑尖探出来、红线亮着 → lead 秒后贯穿 l 米 → 散掉
func _pierce(a: Vector3, d: Vector3, l: float, lead: float, r: float, info: Dictionary, col: Color, tag: String) -> void:
	_live(SgFx.tear(a, d, l * 0.30, l * 0.17, randf_range(-35.0, 35.0), lead + 0.45, 4.0))
	_live(Nv.line(a, a + d * l, lead, 0.13, 0.05, RED_LINE))
	var n := _phantom(l * 1.12, col, lead + 0.75, func(nd: Node3D, t: float, _dt: float) -> void:
		var u := 0.0
		if t < lead:
			u = 0.10 * smoothstep(0.15, 0.6, t / lead) - 0.03 * smoothstep(0.8, 1.0, t / lead)      # 探出来、往回一缩
		else:
			u = lerpf(0.07, 1.0, 1.0 - pow(1.0 - clampf((t - lead) / 0.10, 0.0, 1.0), 2.0))
		_blade_at(nd, a + d * l * u, d)
		_sp(nd, "heat", 1.4 * exp(-maxf(t - lead, 0.0) * 5.0) if t > lead else 0.6)
		_sp(nd, "k", clampf((t - lead - 0.32) / 0.42, 0.0, 1.0)))
	_clip(n, a, d)
	_live(n)
	var me := _n
	_at(lead, func() -> void:
		if _n != me:
			return
		_line_hit(tag, a, a + d * l, r, info, 0.09)
		SgFx.hoop(a + d * 2.0, d, 1.0, l * 0.22, 0.35)
		Sfx.play_at("sword_sea_fire", a, 1.0, randf_range(0.7, 0.9), 30.0, 160.0)
		var e := a + d * l
		var g := _gy(e.x, e.z)
		if e.y < g + 1.5:
			SgFx.burst_rocks(Vector3(e.x, g, e.z), 6, 11.0, 0.2, 0.7)
		_cam(tgt_pos(), 0.22))


## 地上的危险圈：一道细红边 + 一道从外往里缩的红圈，缩到位 = 砸下来。只画线，不铺色块
func _zone(p: Vector3, r: float, lead: float) -> Node3D:
	var ms: Array[ShaderMaterial] = []
	var q := r * 1.9
	for i in 2:
		ms.append(Nv.mat(Nv.SH_RING, {"seed": randf() * 10.0, "turns": 12.0, "heat": 0.9, "w": (0.9 if i == 0 else 1.5) / q, "r": r / q, "k": 0.0}, RED_LINE))
	var n := Nv.run(lead + 0.12, func(_nd: Nv.Fx, t: float, _dt: float) -> void:
		var u := clampf(t / lead, 0.0, 1.0)
		ms[1].set_shader_parameter("r", lerpf(r * 1.75, r, u) / q)
		for m in ms:
			m.set_shader_parameter("t", t)
			m.set_shader_parameter("k", clampf((t - lead) / 0.12, 0.0, 1.0)), p)
	for m in ms:
		Nv.mesh_node(Nv.plane(), m, n, q).scale = Vector3(q, 1.0, q)
	return n


## 彗星出发前先在原地凝起来的一点光
func _charge_dot(p: Vector3, col: Color, sec: float) -> void:
	Nv.emit(Nv.GLOW, p, Vector3.ZERO, sec, 0.3, 2.6, 0.9, 0.0, 0.0, 0.0, 0.0, col)
	Nv.emit(Nv.STAR, p, Vector3.ZERO, sec, 0.2, 1.7, 1.0, 0.0, 0.0, 0.0, 2.0, col.lerp(Color.WHITE, 0.6))


func _low_at(q: Vector3) -> bool:
	return q.y - _gy(q.x, q.z) < 3.5


## 弹幕出发那一刻的落点：带提前量、散开 off；人贴地就落在地上
func _aim_at(lead: float, off: Vector3) -> Vector3:
	var q := tgt_center() + tgt_vel() * lead + off
	if _low_at(q):
		q.y = _gy(q.x, q.z) + (0.9 if off == Vector3.ZERO else 0.2)
	return q


# ====================================================================
# 二阶起的弹幕
# ====================================================================

func _a_comet() -> void:
	_begin("comet", 10.0)
	var n := _n
	var beats := 3 if phase == 1 else 4
	_go(func() -> Vector3: return _near_tgt(25.0, 20.0 * _side) + Vector3.UP * 9.0, 0.5, 0.2)
	rig.call("play", "spread", 1.2, 0.15)
	_snd("sword_gate_gather", 1.0, 1.35)
	_stance(0.5, 0.95 + 0.62 * float(beats) + 1.0)
	_at(0.5, func() -> void:
		if _n != n:
			return
		var c := aim_point()
		var d := (tgt_center() - c).normalized()
		var x := d.cross(Vector3.UP).normalized()
		var y := x.cross(d)
		_live(_red_ring(aim_point, 0.55, false, 3.6))
		for g in beats:
			var tag := _tag("cm")
			for i in 5:
				var a := TAU * (float(i) / 5.0 + float(g) * 0.13) + 0.3
				var o := x * cos(a) + y * sin(a) * 0.8
				var from := c + o * (4.2 + 1.2 * float(g)) - d * 1.5
				var wait := 0.45 + 0.62 * float(g) + 0.045 * float(i)
				var col: Color = Volley.CYAN if g % 2 == 0 else Volley.VIOLET
				_charge_dot(from, col, wait)
				var off := Vector3.ZERO if i == 0 else Vector3(cos(a * 2.0), 0.0, sin(a * 2.0)) * randf_range(1.6, 4.6)
				var mid := from + o * randf_range(13.0, 22.0) + d * 7.0 + Vector3.UP * randf_range(3.0, 10.0)
				vol.call("fire", 1, from, mid, tgt_center() + off, wait, 1.05 + 0.03 * float(i), {"info": _i(11.0, false, 9.0), "col": col, "w": 0.45, "tail": 0.55, "tag": tag, "boom": 2.2, "snd": "sword_sea_fire", "pitch": 1.5,
						"aim": func() -> Vector3: return _aim_at(0.55, off)}))
	for g in beats:
		_at(0.95 + 0.62 * float(g), func() -> void:
			if _n == n:
				rig.call("play", "raise" if g % 2 == 0 else "spread", 1.6, 0.1)
				SgFx.hoop(aim_point(), (tgt_center() - aim_point()).normalized(), 1.0, 9.0, 0.35))
	_recover(0.95 + 0.62 * float(beats) + 0.15, 1.35)


func _a_lattice() -> void:
	_begin("lattice", 12.0)
	var n := _n
	var walls := 2 if phase == 1 else 3
	_go(func() -> Vector3: return _near_tgt(24.0, 12.0 * _side) + Vector3.UP * 4.0, 0.5, 0.2)
	rig.call("play", "spread", 1.2, 0.15)
	_snd("sword_sea_call", 0.0, 1.3)
	var gap0 := randi_range(2, 8)
	for w in walls:
		_at(0.5 + 1.05 * float(w), func() -> void:
			if _n == n:
				_wall(n, w, gap0))
	_recover(0.5 + 1.05 * float(walls) + 0.75, 1.45)


func _wall(n: int, w: int, gap0: int) -> void:
	var p := tgt_center()
	var d := _flat(p - global_position)
	var x := d.cross(Vector3.UP).normalized()
	var g := gap0
	if w == 1:
		g += 4 if gap0 < 5 else -4
	var tag := _tag("la")
	var y0 := _gy(p.x, p.z) + 0.8 if _low_at(p) else p.y - 4.4
	_tele(false, 1.4, 0.72)
	for i in 11:
		if absi(i - g) <= 1:
			continue
		for r in 4 if Nv.lite else 5:
			if (i + r) % 2 == 1 and r > 2:
				continue
			var q := p - d * 22.0 + x * (float(i) - 5.0) * 2.15
			q.y = y0 + float(r) * 2.1
			var e := q + d * 44.0
			vol.call("fire", 1, q, (q + e) * 0.5, e, 0.68 + 0.012 * float(absi(i - 5)), 1.35, {"info": _i(13.0, true, 14.0, "fwd"), "col": Volley.VIOLET if w % 2 == 0 else Volley.CYAN, "w": 0.34, "tail": 0.16, "tag": tag})
	_at(0.66, func() -> void:
		if _n == n:
			rig.call("play", "th_r" if w % 2 == 0 else "th_l", 1.6, 0.05)
			_snd("sword_sea_fire", 2.0, 0.8)
			SgFx.hoop(p - d * 22.0, d, 4.0, 20.0, 0.5))


func _a_wheel() -> void:
	_begin("wheel", 11.0)
	var n := _n
	var beats := 5 if phase == 1 else 7
	_go(func() -> Vector3: return _near_tgt(24.0, 30.0 * _side) + Vector3.UP * 9.0, 0.5, 0.2)
	rig.call("play", "raise", 1.2, 0.15)
	_snd("sword_sea_call", 0.0, 1.5)
	_stance(0.5, 1.1 + 0.45 * float(beats) + 0.8)
	var a0 := randf() * TAU
	for g in beats:
		_at(0.35 + 0.05 * float(g), func() -> void:
			if _n != n:
				return
			var tag := _tag("wh")
			var c := tgt_center()
			for i in 3:
				var a := a0 + TAU * (float(i) / 3.0 + float(g) / float(beats * 3)) + (PI / 3.0 if g % 2 == 1 else 0.0)
				var p := c + Vector3(cos(a), 0.0, sin(a)) * 12.5 + Vector3.UP * (2.2 + 1.4 * float(g % 3))
				vol.call("fire", 1, p, (p + c) * 0.5, c, 0.75 + 0.40 * float(g), 0.46, {"info": _i(9.0, false, 8.0), "col": Volley.VIOLET if g % 2 == 0 else Volley.CYAN, "w": 0.42, "tail": 0.4, "tag": tag, "snd": "sword_sea_fire", "pitch": 1.2 + 0.06 * float(g),
						"aim": func() -> Vector3: return tgt_center() + tgt_vel() * 0.3}))
		_at(1.10 + 0.45 * float(g), func() -> void:
			if _n == n:
				_tele(false, 0.8, 0.4))
	_recover(1.1 + 0.45 * float(beats) + 0.1, 1.4)


# ====================================================================
# 问剑：专门给弹反的一波
# ====================================================================

var _duel_t := -9.0                              # 这一刻之前它在「弹反架势」里：头顶写着可弹反，按攻击不会自动冲过去打它
var _duel_got := 0
const DUEL_N: Array[int] = [3, 5, 7]
const DUEL_GAP: Array[float] = [0.95, 0.80, 0.68]


## 摆开弹反架势：at 秒后剑上亮起金光、身后撑开一圈金环；一直到 until 秒
func _stance(at: float, until: float) -> void:
	var n := _n
	_duel_t = _t + until
	_at(at, func() -> void:
		if _n != n:
			return
		var c := aim_point()
		var d := (tgt_center() - c).normalized()
		SgFx.hoop(c - d * 1.5, d, 1.0, 11.0, 0.55, Volley.GOLD)
		Nv.flare(rig.call("blade_tip"), 3.2, 0.4, {"power": 0.6, "pal": Volley.GOLD, "spike_n": 4.0, "streak": 1.6, "ring": 0.5, "rays": 0.4})
		_live(Nv.gather(c, 7.0, 0.5, Volley.GOLD["c_hot"], false))
		_sword_param("charge", 1.0)
		_snd("sword_gate_gather", 2.0, 1.6)
		if player != null and director != null:
			ComicSfx.pop(c + Vector3.UP * 4.0, "EN GARDE!", {"size": 0.75, "tilt": -0.08}))


## 弹反架势里 / 能弹的东西正朝人飞来（人离它 8 米外）：按攻击是要弹东西，不是去打它 —— 身上的部位暂时退出敌人组，
## 主角的自动索敌就不会把人拽过去（索敌拿的是部位不是 Boss 本身）。贴身对砍时不算，不影响近战
func stealthed() -> bool:
	if _t < _duel_t and state == S.ATTACK:
		return true
	if vol == null or player == null or float(vol.get("eta")) > 0.9:
		return false
	return player.center().distance_to(aim_point()) > 8.0


func _tick_foe() -> void:
	var off := stealthed() and alive()
	if off == _foe_off:
		return
	_foe_off = off
	for k: String in parts:
		var pt: Node = parts[k]
		if k.begins_with("b_") and not off:
			continue                                 # 插着的剑回不回组由 _blade_foe 按距离管
		if is_instance_valid(pt) and pt.has_method("set_foe"):
			pt.call("set_foe", not off)


func _a_duel() -> void:
	_begin("duel", 12.0)
	var n := _n
	var cnt: int = DUEL_N[mini(phase, 2)]
	var gap: float = DUEL_GAP[mini(phase, 2)]
	_duel_got = 0
	# 退远、升空：拉开二十多米，人和它之间是一条干净的弹道
	_go(func() -> Vector3: return _near_tgt(26.0, 16.0 * _side) + Vector3.UP * (9.0 if _low() else 5.0), 0.6, 0.25)
	rig.call("play", "raise", 1.0, 0.2)
	var t := 1.25
	var last := 0.0
	for i in cnt:
		var g := gap * (0.82 if i >= cnt - 2 and cnt > 3 else 1.0)       # 最后两柄拍子更紧
		var fin := i == cnt - 1
		_at(t, func() -> void:
			if _n == n:
				_duel_shot(i, cnt, fin))
		last = t
		t += g
	_stance(0.6, last + 1.4)
	_recover(last + 1.0, 1.5)


## 问剑里的一柄：挥一刀，剑尖上凝出一柄晶剑射过来（不跟人拐，飞直线略带弧，按得准）
func _duel_shot(i: int, cnt: int, fin: bool) -> void:
	rig.call("play", "th_r" if i % 2 == 0 else "th_l", 1.5, 0.06)
	var from: Vector3 = rig.call("blade_tip")
	var to := tgt_center() + tgt_vel() * 0.55
	var l := from.distance_to(to)
	var side := (to - from).cross(Vector3.UP).normalized() * (1.0 if i % 2 == 0 else -1.0) * l * 0.24      # 左一柄右一柄斜着切进来：看得见整柄剑和尾巴，不是迎面一个点
	var sec := clampf(l / (34.0 + 3.0 * float(phase)), 0.55, 1.2)
	var col := Volley.CYAN.lerp(Color.WHITE, 0.25) if not fin else Color(0.70, 0.55, 1.0)
	Nv.flare(from, 2.2 if not fin else 3.6, 0.25, {"power": 0.5, "pal": Volley.GOLD, "spike_n": 4.0, "ring": 0.3, "streak": 1.2, "rays": 0.2})
	_snd("sword_sea_fire", 1.0, 1.3 + 0.05 * float(i))
	var tag := _tag("du")
	vol.call("fire", 1, from, (from + to) * 0.5 + side + Vector3.UP * l * 0.05, to, 0.0, sec, {"info": _i(10.0 if not fin else 16.0, false, 10.0 if not fin else 16.0), "col": col, "w": 0.55 if not fin else 0.85, "tail": 0.45, "tag": tag, "boom": 0.0,
			"back_k": 0.8 if not fin else 2.2, "back_spd": 70.0, "on_back": func(q: Vector3) -> void: _duel_back(q, cnt, fin)})


## 问剑里弹回去的一柄打中它了；一柄不落全弹回去 = 架不住，踉跄
func _duel_back(q: Vector3, cnt: int, fin: bool) -> void:
	_duel_got += 1
	if not fin or not alive():
		return
	if _duel_got >= cnt and state != S.DOWN and atk != "stagger" and not _grand and not puppet:
		Combat.hitstop(0.16, 0.0)
		Combat.slowmo(0.30, 0.22, 0.30)
		SgFx.impact(q, -_fwd(), 2.2, Volley.GOLD)
		Nv.flare(q, 7.0, 0.45, {"power": 0.7, "pal": Volley.GOLD, "spike_n": 6.0, "streak": 2.0, "ring": 0.8, "rays": 0.6})
		SgFx.ripple(q, 14.0, 0.6, 0.07, Color(1.0, 0.9, 0.6))
		ComicSfx.pop(q + Vector3.UP * 3.0, "FULL COUNTER!!", {"size": 1.15, "life": 1.1})
		_snd("hit_crit", 4.0, 0.8)
		_cam(q, 0.8)
		set("_poise", 0.0)
		call("_stagger", 2.8)


## 钻进裂缝 / 从裂缝里出来
func _gone(on: bool) -> void:
	_m.visible = not on
	sub = "gone" if on else ""
	if on:
		SgFx.ripple(aim_point(), 12.0, 0.4, 0.05)


func _a_rdash() -> void:
	_begin("rdash", 9.0)
	var n := _n
	var hops := 2 if phase == 1 else 3
	var d0 := _fwd()
	rig.call("play", "throw", 1.6, 0.06)
	_snd("sword_gate_cut", 0.0, 1.3)
	_live(SgFx.tear(aim_point() + d0 * 2.0, -d0 + Vector3.UP * 0.01, 8.0, 5.0, 65.0, 0.45, 5.0))
	_at(0.30, func() -> void:
		if _n == n:
			_gone(true))
	var degs: Array[float] = [165.0, -95.0, 100.0]
	for i in hops:
		var last := i == hops - 1
		var t := 0.55 + 1.02 * float(i)
		_at(t, func() -> void:
			if _n == n:
				_step_out(degs[i % 3] * _side, last))
		if not last:
			_at(t + 0.86, func() -> void:
				if _n == n:
					_live(SgFx.tear(aim_point() - _fwd() * 0.5, _fwd(), 7.0, 4.4, 60.0, 0.35, 6.0))
					_gone(true))
	_recover(0.55 + 1.02 * float(hops) + 0.12, 1.5)


## 在主角身边 deg 度的地方撕开一道口子，劈出来
func _step_out(deg: float, last: bool) -> void:
	var me := _n
	var p := tgt_pos()
	var d := _flat(global_position - p).rotated(Vector3.UP, deg_to_rad(deg))
	var o := p + d * 7.5 + Vector3.UP * (6.5 if last else 0.6)
	var ac := o + Vector3.UP * AIM * SC
	var f := (tgt_center() - ac).normalized()
	_live(SgFx.tear(ac, f, 10.0, 6.0, 12.0 if last else 68.0, 0.8, 5.0))
	_snd("brk_glass", 0.0, 0.8)
	SgFx.ripple(ac, 12.0, 0.4, 0.045)
	_mv = {}
	_at(0.16, func() -> void:
		if _n != me:
			return
		global_position = o
		_yaw = atan2(-f.x, -f.z)
		_yaw_goal = _yaw
		_gone(false)
		if last:
			_cut("mt_slam" if sword == "mountain" else "th_o", 0.74, {"dist": 2.4, "dmg": 19.0, "heavy": true, "kb": 20.0, "launch": "down", "roll": -90.0, "reach": 5.0, "brk": true, "big": 1.4, "shake": 0.5, "dash": 0.16, "snd": "sword_gate_cut", "pitch": 0.9, "cb": _step_slam})
		else:
			_cut("th_r" if randf() < 0.5 else "th_l", 0.54, {"dist": 2.3, "dmg": 10.0, "roll": randf_range(-40.0, 40.0), "reach": 4.5, "dash": 0.14, "pitch": 1.4}))


func _step_slam() -> void:
	if _low():
		SgFx.rend(_ahead(1.5), _fwd(), 13.0, 5.0, 0.35, pal())
		_blast(_ahead(3.0), 3.6, 2.6, _fwd(), false)


# ====================================================================
# 一阶大招「裁城」：升到半空，手里长出一柄七十米的剑，把整条街连楼一起裁开
# ====================================================================

const SV_CUT: Array[float] = [2.7, 4.0, 5.2]     # 三刀落在第几秒
const SV_FIN := 6.75                             # 劈到地上那一下

func _a_sever() -> void:
	_begin("sever", 0.0)
	grand_done[0] = true
	_grand = true
	uses += 1
	var n := _n
	var base := tgt_pos()
	var bd := _flat(global_position - base)
	if bd.dot(dirv) < 0.3:
		bd = dirv                                  # 站到大道深处那一头去：镜头朝着它、也朝着满城的楼
	var spot := base + bd * 27.0
	spot.y = _gy(base.x, base.z) + 15.0
	_go(func() -> Vector3: return spot, 0.9, 0.9)
	rig.call("play", "raise", 1.0, 0.2)
	_snd("sword_sea_call", 4.0, 0.75)
	if director != null and director.has_method("grand_shot"):
		director.call("grand_shot", 0)
	# 手里那柄大的：from 绕 ax 转 ang 度；挥完慢慢回到头顶
	var st := {"from": Vector3.UP, "t0": -9.0, "ax": Vector3.RIGHT, "ang": 0.0}
	var col: Color = pal()["c_body"]
	_live(_phantom(70.0, col.lerp(Volley.VIOLET, 0.5), SV_FIN + 1.1, func(nd: Node3D, t: float, _dt: float) -> void:
		var s := _t - float(st["t0"])
		var u := clampf(s / 0.13, 0.0, 1.0)
		var dd: Vector3 = (st["from"] as Vector3).rotated(st["ax"], float(st["ang"]) * (1.0 - pow(1.0 - u, 2.0)))
		if s > 0.35 and t < SV_FIN - 0.1:
			dd = dd.lerp(Vector3.UP, smoothstep(0.35, 0.85, s)).normalized()
		var hand: Vector3 = rig.call("hand_pos")
		_blade_at(nd, hand + dd * 61.0, dd, 0.95, (st["ax"] as Vector3).cross(dd) if s < 0.6 else dirv.cross(Vector3.UP))
		_sp(nd, "form", smoothstep(0.35, 1.5, t))
		_sp(nd, "heat", 0.5 + 1.5 * exp(-maxf(s, 0.0) * 4.0))
		_sp(nd, "k", clampf((t - SV_FIN - 0.35) / 0.7, 0.0, 1.0)), "god1"))
	_at(0.4, func() -> void:
		if _n == n:
			_live(Nv.gather(rig.call("hand_pos"), 16.0, 1.2, pal()["c_hot"], false))
			_snd("boss_sf_charge", 2.0, 0.7))
	_sever_one(SV_CUT[0], 90.0, st, n, 0.95)
	_sever_one(SV_CUT[1], 16.0 * _side, st, n, 0.90)
	_sever_one(SV_CUT[2], 48.0, st, n, 0.85)
	_sever_one(SV_CUT[2] + 0.22, -48.0, st, n, 0.95)
	_sever_fin(st, n)
	_recover(SV_FIN + 0.5, 3.6)


## 收尾：举过头顶，一直劈到地上
func _sever_fin(st: Dictionary, n: int) -> void:
	var fin := {"a": Vector3.ZERO, "d": Vector3.FORWARD}
	_at(SV_FIN - 1.15, func() -> void:
		if _n != n:
			return
		rig.call("play", "o_hold", 1.0, 0.15)
		_tele(true, 2.0, 1.15)
		_live(_red_ring(tgt_center, 1.15, true, 3.0))
		_snd("boss_sf_charge", 3.0, 0.9))
	_at(SV_FIN - 0.62, func() -> void:
		if _n != n:
			return
		sub = "lock"
		var d := _flat(tgt_pos() + tgt_vel() * 0.2 - global_position)
		var a := Vector3(global_position.x, _gy(global_position.x, global_position.z) + 0.3, global_position.z) + d * 3.0
		fin["a"] = a
		fin["d"] = d
		_yaw_goal = atan2(-d.x, -d.z)
		for s: float in [-3.4, 0.0, 3.4]:
			var o := d.cross(Vector3.UP) * s
			_live(Nv.line(a + o, a + o + d * 62.0, 0.62, 0.22 if s == 0.0 else 0.12, 0.08, RED_LINE)))
	_at(SV_FIN, func() -> void:
		if _n != n:
			return
		var a: Vector3 = fin["a"]
		var d: Vector3 = fin["d"]
		rig.call("play", "o_fin", 1.2, 0.03)
		st["from"] = (Vector3.UP - d * 0.25).normalized()
		st["ax"] = Vector3.UP.cross(d).normalized()
		st["ang"] = deg_to_rad(112.0)
		st["t0"] = _t
		var foot := Vector3(a.x, _gy(a.x, a.z), a.z)
		_go(func() -> Vector3: return foot, 0.30, 0.3, 1.3)
		_at(0.10, _sever_land.bind(a, d)))
	_at(SV_FIN + 0.6, func() -> void:
		if _n == n:
			rig.call("play", "kneel", 1.0, 0.2)
			ComicSfx.pop(aim_point() + Vector3.UP * 3.5, "OPEN!", {"size": 1.0, "tilt": -0.08}))


func _sever_land(a: Vector3, d: Vector3) -> void:
	var b := a + d * 62.0
	SgFx.rend(a, d, 62.0, 12.0, 0.75, pal())
	_line_hit(_tag("sv"), a, b, 3.3, _i(30.0, true, 30.0, "up", true), 0.14)
	for i in 5:
		_at(0.04 * float(i), func() -> void:
			var q := a.lerp(b, (float(i) + 0.5) / 5.0)
			_blast(q, 4.5, 3.2, d, false)
			SgFx.burst_rocks(q, 7, 16.0, 0.2, 0.7))
	SgFx.ripple(a.lerp(b, 0.4) + Vector3.UP * 4.0, 50.0, 0.8, 0.055)
	_snd("slam", 5.0, 0.6)
	_snd("thunder", 4.0, 0.7)
	Combat.hitstop(0.10, 0.0)
	_cam(tgt_pos(), 1.0)


## 裁一刀：先亮出这一刀的面（红线 + 红圈），锁住不再跟人 → 斩：人在这一面上就挨
func _sever_one(at: float, roll: float, st: Dictionary, n: int, lead: float) -> void:
	var pl := {"p": Vector3.ZERO, "x": Vector3.RIGHT, "d": Vector3.FORWARD}
	_at(at - lead, func() -> void:
		if _n == n:
			_tele(false, 1.6, lead)
			rig.call("play", "spread" if absf(roll) < 30.0 else "raise", 1.4, 0.12))
	_at(at - lead * 0.80, func() -> void:
		if _n != n:
			return
		var p := tgt_center() + tgt_vel() * 0.15
		var d := (p - aim_point()).normalized()
		var x0 := d.cross(Vector3.UP).normalized()
		var x := (x0 * cos(deg_to_rad(roll)) + x0.cross(d) * sin(deg_to_rad(roll))).normalized()
		pl["p"] = p
		pl["d"] = d
		pl["x"] = x
		var sec := lead * 0.80
		_live(Nv.line(p - x * 70.0, p + x * 70.0, sec, 0.20, 0.06, RED_LINE))
		_live(Nv.line(p - x * 90.0 - d * 45.0, p + x * 90.0 - d * 45.0, sec, 0.30, 0.06, RED_LINE))
		_live(Nv.line(p - x * 50.0 - d * 14.0, p + x * 50.0 - d * 14.0, sec, 0.14, 0.06, RED_LINE)))
	_at(at, func() -> void:
		if _n == n:
			_sever_hit(pl["p"], pl["d"], pl["x"], roll, st))


func _sever_hit(p: Vector3, d: Vector3, x: Vector3, roll: float, st: Dictionary) -> void:
	var nn := d.cross(x).normalized()
	var sgn := 1.0 if x.y >= 0.0 else -1.0
	rig.call("play", "th_o" if absf(roll) > 60.0 else ("th_r" if sgn > 0.0 else "th_l"), 2.2, 0.03)
	# 手里的大剑沿着这一面扫过去
	var from := (x * sgn - d * 0.25).normalized()
	st["from"] = from
	st["ax"] = from.cross(d).normalized()
	st["ang"] = deg_to_rad(165.0)
	st["t0"] = _t
	var l := p.distance_to(aim_point())
	var b := SgFx.plane(d, roll)
	SgFx.arc(aim_point(), b * Basis(Vector3.UP, deg_to_rad(5.0)), l + 24.0, deg_to_rad(170.0), 0.10, 0.42, pal(), 1.0, 0.8)
	SgFx.arc(aim_point(), b * Basis(Vector3.UP, deg_to_rad(12.0)), l + 5.0, deg_to_rad(156.0), 0.09, 0.30, pal(), 1.0, 0.35)
	_scar(p - d * 12.0, d, x, 150.0)
	_wins.append([_t + 0.10, _test.bind(_tag("sv"), _i(18.0, true, 18.0, "fwd"), aim_point(), func(c: Vector3) -> bool: return absf((c - p).dot(nn)) < 1.55)])
	_slice_city(p, d, nn, 3)
	SgFx.ripple(p - d * 8.0, 40.0, 0.5, 0.045)
	_snd("sword_gate_cut", 5.0, randf_range(0.7, 0.85))
	_snd("sword_qi", 3.0, 0.6)
	Combat.hitstop(0.05, 0.0)
	_cam(tgt_pos(), 0.7)


## 空间被划开的一道长口子：一闪而过，慢慢合上
func _scar(c: Vector3, face: Vector3, x: Vector3, w: float) -> void:
	var z := face.normalized()
	var x0 := Vector3.UP.cross(z).normalized()
	var ang := rad_to_deg(atan2(x.dot(z.cross(x0)), x.dot(x0)))
	SgFx.tear(c, z, w, w * 0.065, ang, 0.75, 7.0, {"crack": 0.5})


## 这一面切到的楼：从断口整段滑下去（只动它那一侧、镜头看得见的）
func _slice_city(p: Vector3, d: Vector3, nn: Vector3, most: int) -> void:
	var dkv: Variant = level.get("dk")
	if not (dkv is Node3D):
		return
	var dk: Node3D = dkv
	var g: Object = dk.get("g")
	if g == null:
		return
	var rc: PackedInt32Array = g.get("b_rect")
	var tp: PackedFloat32Array = g.get("b_top")
	var pend: Dictionary = dk.get("_col_pend")
	var cand: Array = []
	for b in range(1, tp.size()):
		var mx := float(rc[b * 4] + rc[b * 4 + 2]) * 0.5
		var mz := float(rc[b * 4 + 1] + rc[b * 4 + 3]) * 0.5
		var v := Vector3(mx - p.x, 0.0, mz - p.z)
		var ds := v.length()
		if ds < 14.0 or ds > 190.0 or v.dot(-d) < -10.0 or pend.has(b):
			continue
		var gy := float(level.call("ground", mx, mz))
		if tp[b] - gy < 26.0:
			continue
		var y := gy + 18.0 + fmod(float(b) * 7.3, 16.0)
		if absf(nn.y) > 0.15:
			y = p.y - (v.x * nn.x + v.z * nn.z) / nn.y
		elif absf(v.x * nn.x + v.z * nn.z) > 34.0:
			continue
		if y < gy + 12.0 or y > tp[b] - 9.0:
			continue
		cand.append([ds, b, Vector3(mx, y, mz)])
	cand.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	dk.set("max_falls", 2 if Nv.lite else 4)
	for i in mini(cand.size(), 2 if Nv.lite else most):
		var q: Vector3 = cand[i][2]
		pend[int(cand[i][1])] = q.y
		SgFx.burst_rocks(q + d * 8.0, 8, 24.0, 0.6, 1.8, d)
		Nv.emit(Nv.GLOW, q, Vector3.ZERO, 0.5, 26.0, 44.0, 0.9, 0.0, 0.0, 0.0, 0.0, pal()["c_body"])
		Sfx.play_at("rock_break", q, 1.0, 0.6, 90.0, 500.0)


# ====================================================================
# 二阶大招「裂界」：天上裂开一道大口子（参考图五），它钻进去，从四面八方的裂缝里杀出来
#   一、剑狱：你四周开一圈裂缝，巨剑一轮轮对穿（1.05 秒预警，站到红线之间）
#   二、星陨：大裂缝里倾下来彗星（能弹）
#   三、背后一斩（红招）
#   四、天坠：大裂缝里吐出一柄百米巨剑，砸在大红圈里 → 它脱力，长破绽
# ====================================================================

func _a_rift() -> void:
	_begin("rift", 0.0)
	grand_done[1] = true
	_grand = true
	uses += 1
	var n := _n
	var base := tgt_pos()
	var g0 := _gy(base.x, base.z)
	var sky := Vector3(home.x, g0 + 78.0, home.z) + dirv * 95.0
	var spot := Vector3(home.x, g0 + 12.0, home.z) + dirv * 26.0
	_go(func() -> Vector3: return spot, 0.7, 0.7)
	rig.call("play", "o_hold", 1.0, 0.2)
	_snd("sword_sea_call", 4.0, 0.7)
	if director != null and director.has_method("grand_shot"):
		director.call("grand_shot", 1)
	_at(0.35, func() -> void:
		if _n == n:
			_tele(true, 2.0, 0.75)
			_live(Nv.gather(aim_point(), 22.0, 0.75, Volley.VIOLET, false)))
	_at(1.10, func() -> void:
		if _n == n:
			_rift_open(sky, n))
	for w in 3:
		_at(2.15 + 1.15 * float(w), func() -> void:
			if _n == n:
				_rift_cage(4 if Nv.lite else 4 + w))
	_at(5.75, func() -> void:
		if _n == n:
			_rift_rain(sky))
	_at(9.35, func() -> void:
		if _n == n:
			_step_out(180.0, true))
	_at(10.75, func() -> void:
		if _n == n:
			_fall_sky(sky, n))
	_at(13.9, func() -> void:
		if _n == n:
			rig.call("play", "kneel", 1.0, 0.2)
			ComicSfx.pop(aim_point() + Vector3.UP * 3.5, "OPEN!", {"size": 1.0, "tilt": -0.08}))
	_recover(13.8, 4.2)


## 一刀把天划开，人钻进裂缝里
func _rift_open(sky: Vector3, n: int) -> void:
	rig.call("play", "o_fin", 1.3, 0.03)
	var f := (tgt_center() - sky).normalized()
	var big := SgFx.tear(sky, f, 250.0, 62.0, 27.0, 13.2, 1.5, {"wide": 0.34})
	big.set_meta("surge", 0.7)
	_live(big)
	SgFx.tear_burst(sky + f * 8.0, f, 36.0)
	_arc(-60.0, 9.0, 220.0)
	for i in 3:
		_at(0.12 * float(i), func() -> void: SgFx.ripple(sky + f * 20.0, 60.0 + 20.0 * float(i), 0.8, 0.04))
	_snd("sword_gate_cut", 6.0, 0.5)
	_snd("thunder", 3.0, 0.6)
	_snd("brk_glass", 5.0, 0.4)
	Combat.hitstop(0.10, 0.0)
	_cam(tgt_pos(), 0.9)
	_at(0.45, func() -> void:
		if _n == n:
			_live(SgFx.tear(aim_point(), _fwd(), 12.0, 7.0, 70.0, 0.6, 5.0))
			_gone(true))


## 剑狱一轮：k 道裂缝围着你，同一刻对穿
func _rift_cage(k: int) -> void:
	var c := tgt_center() + tgt_vel() * 0.2
	var a0 := randf() * TAU
	var tag := _tag("rj")
	_snd("brk_glass", 2.0, 0.7)
	_live(_red_ring(tgt_center, 1.05, false, 3.0))
	for i in k:
		var a := a0 + TAU * float(i) / float(k) + randf_range(-0.12, 0.12)
		var o := Vector3(cos(a), randf_range(0.18, 0.75), sin(a)).normalized()
		_pierce(c + o * 19.0, -o, 19.0 * (1.22 if _low_at(c) else 1.7), 1.05, 1.15, _i(15.0, true, 14.0, "fwd"), Volley.VIOLET if i % 2 == 0 else PINK, tag)


func _rift_rain(sky: Vector3) -> void:
	var cols: Array[Color] = [Volley.CYAN, Volley.VIOLET, PINK]
	_snd("sword_sea_fire", 4.0, 0.6)
	for g in 5:
		var tag := _tag("rc")
		for i in 4 if Nv.lite else 6:
			var off := Vector3.ZERO if i == 0 else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 9.0
			var from := sky + dirv.cross(Vector3.UP) * randf_range(-70.0, 70.0) + Vector3.UP * randf_range(-12.0, 12.0)
			var mid := from.lerp(tgt_center(), 0.45) + dirv.cross(Vector3.UP) * randf_range(26.0, 60.0) * (1.0 if randf() < 0.5 else -1.0) + Vector3.UP * randf_range(20.0, 52.0)      # 大弧线甩下来
			vol.call("fire", 1, from, mid, tgt_center() + off, 0.1 + 0.5 * float(g) + 0.05 * float(i), 1.35, {"info": _i(12.0, false, 10.0), "col": cols[(g + i) % 3], "w": 0.55, "tail": 0.50, "tag": tag, "boom": 2.6, "snd": "sword_sea_fire", "pitch": 1.2,
					"aim": func() -> Vector3: return _aim_at(0.6, off)})


## 大裂缝里吐出来一柄百米巨剑，斜着砸进大红圈
func _fall_sky(sky: Vector3, n: int) -> void:
	var lead := 2.05
	var rr := 13.0
	rig.call("play", "raise", 1.0, 0.15)
	var up := tgt_pos() + dirv * 21.0                 # 从人头顶掠过去，落到裂缝那一侧：镜头跟着它转过来，正好看见天上那柄剑
	up.y = _gy(up.x, up.z) + 9.0
	_go(func() -> Vector3: return up, 0.5, 0.5)
	if director != null and director.has_method("grand_shot"):
		director.call("grand_shot", 2)
	_snd("sword_sea_call", 5.0, 0.55)
	_snd("boss_sf_charge", 4.0, 0.5)
	_live(_red_ring(tgt_center, lead, true, 3.4))
	var p0 := tgt_pos() + tgt_vel() * 0.4
	p0.y = _gy(p0.x, p0.z)
	_live(_zone(p0 + Vector3.UP * 0.15, rr, lead))
	# 先从大裂缝里直直悬下来（整柄侧影都看得见），再猛地一调头扎向红圈
	# 裂口开在人前上方（离远了百米的剑也只剩一根细条）：镜头抬头正好装下整柄
	var hole := p0 + dirv * 34.0 + dirv.cross(Vector3.UP) * 12.0 + Vector3.UP * 96.0
	_live(SgFx.tear(hole + Vector3.DOWN * 2.0, -dirv + Vector3.DOWN * 0.35, 34.0, 11.0, 8.0, lead + 0.9, 3.0, {"wide": 0.45}))
	var d := (p0 - hole + Vector3.UP * 46.0).normalized()           # 扎下来比裂缝到人的连线更陡
	var t1 := lead - 0.26
	var tip1 := hole + Vector3.DOWN * 70.0
	var b := _phantom(104.0, Color(0.74, 0.26, 1.0), lead + 2.6, func(nd: Node3D, t: float, _dt: float) -> void:
		if t < t1:
			var u := smoothstep(0.0, 0.82, t / t1)
			var jit := sin(t * 70.0) * 0.35 * smoothstep(0.75, 1.0, t / t1)
			_blade_at(nd, hole + Vector3.DOWN * 70.0 * u + dirv.cross(Vector3.UP) * jit, Vector3.DOWN, 1.25, dirv.cross(Vector3.UP))
		else:
			if not nd.has_meta("go"):
				nd.set_meta("go", true)
				_clip(nd, Vector3.ZERO, Vector3.ZERO)
			var e := clampf((t - t1) / 0.26, 0.0, 1.0)
			var dd := Vector3.DOWN.slerp(d, smoothstep(0.0, 0.5, e))
			var lift := Vector3.UP * sin(minf(e * 2.0, 1.0) * PI) * 16.0      # 先往上一提再砸
			var sh := sin(t * 80.0) * 0.012 * exp(-(t - lead) * 4.0) if t > lead else 0.0
			_blade_at(nd, tip1.lerp(p0 + d * 9.0, e * e) + lift, dd.rotated(Vector3.RIGHT, sh), 1.25, dirv.cross(Vector3.UP))
		_sp(nd, "heat", 0.7 + (1.5 * exp(-maxf(t - lead, 0.0) * 2.0) if t > t1 else 0.0))
		_sp(nd, "k", clampf((t - lead - 1.3) / 1.2, 0.0, 1.0)), "god0")
	_clip(b, hole, Vector3.DOWN)
	_live(b)
	_at(lead - 0.22, func() -> void:
		if _n == n:
			rig.call("play", "o_fin", 1.4, 0.03)
			_snd("sword_sea_fire", 6.0, 0.45))
	_at(lead, func() -> void:
		if _n == n:
			_fall_land(p0, rr))
	_at(lead + 0.35, func() -> void:
		if _n == n:
			_fall = true
			_vy = 0.0)


func _fall_land(p0: Vector3, rr: float) -> void:
	_ring_hit(_tag("fs"), p0, rr, 30.0, _i(34.0, true, 30.0, "up", true))
	_shock(p0, rr * 0.6, 30.0, _tag("fs2"), 3.4, 12.0, 1.4)
	# 砸点就在人脚下、镜头十来米：爆团小一点、不带闪，冲击交给地裂 + 雷 + 空间波动（不全屏发白）
	Nv.explosion(p0, 5.0, true, {"smoke": false, "flash": 0.0})
	SgFx.burst_rocks(p0, 30, 34.0, 0.3, 1.3)
	for i in 6:
		var a := TAU * float(i) / 6.0 + randf() * 0.5
		var o := Vector3(cos(a), 0.0, sin(a))
		SgFx.rend(p0 + o * 5.0, o, 24.0, 6.0, 0.5, pal())
		SgFx.bolt(p0 + Vector3.UP * 30.0, p0 + o * 18.0, 0.5, 0.4, Volley.VIOLET, 0.2, 12)
	for i in 3:
		_at(0.10 * float(i), func() -> void: SgFx.ripple(p0 + Vector3.UP * 4.0, 34.0 + 12.0 * float(i), 0.8, 0.055))
	_snd("slam", 7.0, 0.45)
	_snd("thunder", 5.0, 0.5)
	Combat.hitstop(0.14, 0.0)
	_cam(tgt_pos(), 1.0)

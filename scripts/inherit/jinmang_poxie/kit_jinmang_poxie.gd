extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「金芒破邪」的技能脚本（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/jinmang_poxie/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 JinmangPoxieKit），air_melee._layer_moves = def_jinmang_poxie.DEF.moves。
##
## 破邪：本传承所有伤害包都带 brk（破防：护体挡不住、各传承的壳一下敲开）；目标一律从 Proj.targets 找（不走自动索敌）→ 隐身的人照样点得上 / 打得到。
## E 星芒锁（按住类，3C「扫星点锁」）：按下 = 进点星（不出招、不进冷却）：镜头收窄（cam_req fov −8、dist 0.8），屏幕正中七芒准星（jp_lock）；
##   准星扫过的敌人（离屏幕中心 8° 内、30 米内）点一枚星（头顶一颗小星，对方也看得见 FX_PAINT）；离开准星再扫回来 = 第二枚；最多 4 枚、一人 2 枚。
##   松手（release 0，或按满 3 秒）= 每枚星一道追踪星芒（32 米/秒、拐弯 5 弧度/秒）：0.3、破防；没点星 = 往前 3 道不追踪的。进冷却。
## 星芒钉：打空的星芒（追丢 / 落地 / 飞满）钉在落点 4 秒（最多 8 枚）；彼此 10 米内的钉子之间连一根星链（离地 1 米）：
##   敌人碰到星链（离链 0.6 米、离地 2 米以内）= 0.15、破防（每根链每人 1 秒一次）。
## 延时的判定走 _after（认 _gen、战斗时钟）。号段 1780~1809（名录下标 26）。故意不写 class_name。

const Def := preload("res://scripts/inherit/jinmang_poxie/def_jinmang_poxie.gd")
const Look := preload("res://scripts/inherit/jinmang_poxie/look_jinmang_poxie.gd")
const JpFx := preload("res://scripts/inherit/jinmang_poxie/jp_fx.gd")
const JpBody := preload("res://scripts/inherit/jinmang_poxie/jp_body.gd")
const JpDart := preload("res://scripts/inherit/jinmang_poxie/jp_dart.gd")
const JpLock := preload("res://scripts/inherit/jinmang_poxie/jp_lock.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 1780
const FX_EAT := FX0 + 0         # 吃下去：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1         # 传承结束：pos 人
const FX_PAINT := FX0 + 2       # 点星：pos 被点的人（瞄准点）/ roll 第几枚 + 1000 × 觉醒（被点的真人自己看得见）
const FX_DART := FX0 + 3        # 一道星芒：pos 出手点 / dir 初速方向 / roll 1 = 追踪 + 1000 × 觉醒
const FX_NAIL := FX0 + 4        # 钉一枚：pos 钉点（地面）/ roll 存在秒 + 100 × 大钉
const FX_NAIL_END := FX0 + 5    # 钉子收掉：pos 钉点 / roll 1 = 炸开
const FX_LINK := FX0 + 6        # 一根星链：pos 钉 A（离地 1 米）/ dir B − A / roll 存在秒 + 1000 × 觉醒
const FX_SEAL_WARN := FX0 + 7   # 星阵预警：pos 阵心（地面）/ roll 半径 + 100 × 秒 + 1000 × 觉醒
const FX_SEAL := FX0 + 8        # 星印落下 / 破邪阵生效：pos 阵心 / roll 半径 + 100 × 落下秒（× 10）+ 1000 × 觉醒
const FX_BREAK := FX0 + 9       # 破邪命中：pos 被打的人 / dir 来向
const FX_AWK := FX0 + 10        # 觉醒开场：pos 人 / roll 半径
const FX_FIN_SUN := FX0 + 11    # 终结日曜星：pos 星（空中）/ dir 落点 − 星 / roll 秒
const FX_FIN_RAIN := FX0 + 12   # 终结万芒齐落：pos 落点 / roll 半径
const FX_THROW := FX0 + 13      # 破邪钉的弧线：pos 出手点 / dir 落点 − 出手点 / roll 飞行秒 × 100

const MV := [["jp26_e", "jp26_ae"], ["jp26_z", "jp26_az"], ["jp26_q", "jp26_aq"], ["jp26_r", "jp26_ar"]]

# ---- E 星芒锁 / 天罡星锁 ----
const PAINT_MAX := 4
const PAINT_PER := 2
const APAINT_MAX := 8
const APAINT_PER := 3
const PAINT_ANG := 0.1396       # 8°
const PAINT_RANGE := 30.0
const PAINT_T := 3.0
const E_U := 0.3
const AE_U := 0.25
const DART_SPEED := 32.0
const DART_TURN := 5.0
const ADART_TURN := 8.0
const DART_RANGE := 30.0
const DART_W := 0.25
const TAP_N := 3
const TAP_SPREAD := 0.105       # 6°
# ---- 钉 / 链 ----
const NAIL_LIFE := 4.0
const NAIL_MAX := 8
const LINK_R := 10.0
const LINK_U := 0.15
const ALINK_U := 0.2
const LINK_W := 0.6
const LINK_H := 2.0
const LINK_CD := 1.0
# ---- Z 破邪钉 / 镇邪七星 ----
const Z_RANGE := 18.0
const Z_AHEAD := 12.0
const Z_FLY := 0.5
const Z_R := 3.0
const Z_U := 0.6
const AZ_R := 4.0
const AZ_T := 3.0
const AZ_U := 0.15
const AZ_MAX := 6
# ---- Q 星链 / 星河链 ----
const Q_LIFE := 3.0
const AQ_LIFE := 5.0
const Q_NEAR := 1.5
const Q_U := 0.25
const Q_PULL := 2.0
const AQ_PULL := 3.0
# ---- R 天罡破邪 ----
const R_RANGE := 16.0
const R_AHEAD := 12.0
const R_R := 6.0
const R_WARN := 0.5
const R_DROP := 0.32
const R_U := 1.0
const R_NAIL_R := 15.0
const R_NAIL_U := 0.03
const R_NAIL_MAX := 4
# ---- 终结 诛邪万芒 ----
const F_RANGE := 14.0
const F_AHEAD := 10.0
const F_SUN_H := 12.0
const F_PRE := 1.0
const F_RAIN_N := 8
const F_RAIN_U := 0.15
const F_RAIN_T := 0.6
const F_SEAL_U := 0.9
const F_R := 6.0
# ---- 觉醒开场 ----
const AWK_R := 8.0
const AWK_U := 0.3

var _paint := {}                # 点星中：{"t", "aw", "marks": {iid: {"n", "wr", "in"}}, "total"}
var _darts: Array = []
var _nails: Array = []          # {"p", "t", "id", "node": WeakRef, "big"}
var _nail_seq := 0
var _links := {}                # "idA-idB" -> {"a", "b", "t"}（画面 / 判定都按钉子现算，这里记已经画过的那根）
var _link_cd := {}              # "key|iid" -> 剩几秒
var _link_u := LINK_U
var _link_u_t := 0.0
var _fields: Array = []         # 七芒星阵：{"c", "r", "t", "acc", "hits"}
var _evs: Array = []
var _drags: Array = []
var _z_at := Vector3.INF
var _r_at := Vector3.INF
var _lock: CanvasLayer = null
var _fin_t := 0.0


# ---------- E：按住点星 / 松手齐射 ----------

func painting() -> bool:
	return not _paint.is_empty()


func press(i: int) -> void:
	if i == 0:
		if player.dead or player.is_downed() or player.ult.active or _locked() or not _fruit_on():
			return
		if slot_locked(0):
			_deny_locked(0)
			return
		if not _paint.is_empty():
			return
		var aw := _aw(0)
		if _cd_left(0, aw) > 0.0:
			_deny()
			return
		if not _air():
			return
		_paint_begin(aw)
		return
	super.press(i)


func release(i: int) -> void:
	if i == 0 and not _paint.is_empty():
		_paint_fire()


func _paint_begin(aw: bool) -> void:
	_paint = {"t": 0.0, "aw": aw, "marks": {}, "total": 0, "gen": _gen}
	if _lock == null or not is_instance_valid(_lock):
		_lock = JpLock.make()
	if _lock != null:
		_lock.set("aw", aw)
		_lock.call("show_lock", true)
	var b := _body()
	if b != null:
		b.call("set_paint", true)
	Sfx.play("elem_light_cast", -10.0, 1.12)
	_st("paint_begin", 1)
	_paint_scan()


## 准星扫过的敌人点一枚星（离开准星再扫回来 = 下一枚）
func _paint_scan() -> void:
	var vp := player.get_viewport()
	var c3 := vp.get_camera_3d() if vp != null else null
	if c3 == null:
		return
	var sc := vp.get_visible_rect().size * 0.5
	var o := c3.project_ray_origin(sc)
	var fwd := c3.project_ray_normal(sc)
	var aw := bool(_paint["aw"])
	var mx := APAINT_MAX if aw else PAINT_MAX
	var per := APAINT_PER if aw else PAINT_PER
	var marks: Dictionary = _paint["marks"]
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		var v := ep - o
		var dist := (ep - player.center()).length()
		var inside := dist <= PAINT_RANGE + Proj.body_r(e) and v.length() > 0.5 and fwd.angle_to(v.normalized()) <= PAINT_ANG + atan2(Proj.body_r(e), maxf(v.length(), 1.0))
		var id := e.get_instance_id()
		var m: Dictionary = marks.get(id, {"n": 0, "wr": weakref(e), "in": false})
		if inside and not bool(m["in"]) and int(_paint["total"]) < mx and int(m["n"]) < per:
			m["n"] = int(m["n"]) + 1
			_paint["total"] = int(_paint["total"]) + 1
			JpFx.paint_star(e, int(m["n"]), aw, PAINT_T + 1.0)
			HeroFx.send(player, FX_PAINT, ep, Vector3.UP, float(m["n"]) + (1000.0 if aw else 0.0))
			Sfx.play("perfect", -14.0, 1.8 + 0.1 * float(_paint["total"]))
			_st("painted", 1)
		m["in"] = inside
		marks[id] = m


func _paint_fire() -> void:
	if _paint.is_empty():
		return
	var aw := bool(_paint["aw"])
	var marks: Dictionary = _paint["marks"]
	_paint = {}
	if _lock != null and is_instance_valid(_lock):
		_lock.call("show_lock", false)
	var b := _body()
	if b != null:
		b.call("set_paint", false)
		b.call("burn", -1)
	_commit(0, aw)
	player.air.kit_move(str(MV[0][1 if aw else 0]), player.air.pick_target(), false, true)
	var tips: Array = b.call("tips") if b != null else []
	var from0 := player.center() + Vector3.UP * 0.5
	var key := _new_key()
	var n_fired := 0
	var targets: Array = []
	for id: Variant in marks.keys():
		var m: Dictionary = marks[id]
		var e: Node3D = (m["wr"] as WeakRef).get_ref() as Node3D
		if e == null or not Proj.alive(e) or int(m["n"]) <= 0:
			continue
		for k in int(m["n"]):
			targets.append([e, int(m["n"])])
		JpFx.paint_star(e, 0, aw)
		HeroFx.send(player, FX_PAINT, Proj.aim_of(e), Vector3.UP, 0.0)
	var fwd := _aim_fwd()
	if targets.is_empty():
		# 没点星：往前 3 道不追踪的
		var side := fwd.cross(Vector3.UP).normalized() if absf(fwd.y) < 0.95 else Vector3.RIGHT
		for k in TAP_N:
			var d := fwd.rotated(Vector3.UP, (float(k) - 1.0) * TAP_SPREAD)
			var o := (tips[k * 2] as Vector3) if tips.size() > k * 2 else from0 + side * (float(k) - 1.0) * 0.4
			_shoot(o, d, null, aw, key, 1)
			n_fired += 1
		_st("e_tap", 1)
	else:
		for k in targets.size():
			var e2: Node3D = targets[k][0]
			var o2 := (tips[k % tips.size()] as Vector3) if not tips.is_empty() else from0
			# 先往外甩出去再拐回来（初速往上 / 往两侧散开）
			var to := (Proj.aim_of(e2) - o2).normalized()
			var side2 := to.cross(Vector3.UP).normalized() if absf(to.y) < 0.95 else Vector3.RIGHT
			var spread := (float(k % 4) - 1.5) * 0.16
			var d2 := (to + Vector3.UP * 0.22 + side2 * spread).normalized()
			_shoot(o2, d2, e2, aw, key, int(targets[k][1]))
			n_fired += 1
	JpFx.needles(from0, fwd, 0, aw, 3.4, 0.28, 0.07, 14)
	CgFx.ring_warp(from0 + fwd * 3.0, fwd, 1.6, JpFx.glow(aw), 0.32, 0.04)
	_cam(0.12, 3.0, 0.0)
	Sfx.play("inh_jinmang_poxie_sig", 0.0)
	_st("ae_cast" if aw else "e_cast", 1)
	stat["e_fired"] = n_fired


func _tick_paint(dt: float) -> void:
	if _paint.is_empty():
		return
	if int(_paint["gen"]) != _gen or player.dead or player.is_downed():
		_paint_cancel()
		return
	_paint["t"] = float(_paint["t"]) + dt
	_paint_scan()
	if _lock != null and is_instance_valid(_lock):
		var list: Array = []
		var marks: Dictionary = _paint["marks"]
		for id: Variant in marks.keys():
			var m: Dictionary = marks[id]
			var e: Node3D = (m["wr"] as WeakRef).get_ref() as Node3D
			if e != null and int(m["n"]) > 0:
				list.append([e, int(m["n"])])
		var mx := APAINT_MAX if bool(_paint["aw"]) else PAINT_MAX
		_lock.call("set_marks", list, int(_paint["total"]) >= mx)
	if float(_paint["t"]) >= PAINT_T:
		_paint_fire()      # 按满 3 秒自己射


func _paint_cancel() -> void:
	_paint = {}
	if _lock != null and is_instance_valid(_lock):
		_lock.call("show_lock", false)
	var b := _body()
	if b != null:
		b.call("set_paint", false)


func paint_total() -> int:
	return int(_paint.get("total", 0))


# ---------- 星芒（飞行 / 命中）----------

var _vkey := 0
var _volley := {}


func _new_key() -> int:
	_vkey += 1
	_volley[_vkey] = {}
	if _volley.size() > 24:
		var ks := _volley.keys()
		ks.sort()
		_volley.erase(ks[0])
	return _vkey


func _take(key: int, e: Node3D, cap: int) -> bool:
	if not _volley.has(key):
		_volley[key] = {}
	var m: Dictionary = _volley[key]
	var id := e.get_instance_id()
	var n := int(m.get(id, 0))
	if n >= cap:
		return false
	m[id] = n + 1
	return true


func _shoot(o: Vector3, d: Vector3, home: Node3D, aw: bool, key: int, cap: int, u := -1.0) -> void:
	var dart := {"p": o, "d": d.normalized(), "left": DART_RANGE, "gen": _gen, "aw": aw, "key": key, "cap": cap,
			"u": u if u >= 0.0 else (AE_U if aw else E_U), "turn": ADART_TURN if aw else DART_TURN,
			"home": weakref(home) if home != null else null}
	var node: Node3D = JpDart.make(aw, 1.1, false)
	if node != null:
		node.call("place", o, d)
	dart["node"] = weakref(node) if node != null else null
	_darts.append(dart)
	HeroFx.send(player, FX_DART, o, d, (1.0 if home != null else 0.0) + (1000.0 if aw else 0.0))


func _tick_darts(cdt: float) -> void:
	if _darts.is_empty():
		return
	var foes := _foes()
	for k in range(_darts.size() - 1, -1, -1):
		var dt_: Dictionary = _darts[k]
		var node: Node3D = (dt_["node"] as WeakRef).get_ref() as Node3D if dt_["node"] is WeakRef else null
		if int(dt_["gen"]) != _gen:
			_darts.remove_at(k)
			if node != null:
				node.call("finish")
			continue
		var p0: Vector3 = dt_["p"]
		var d: Vector3 = dt_["d"]
		var hw: Variant = dt_.get("home")
		var home_n: Node3D = null
		if hw is WeakRef:
			var hn: Node3D = (hw as WeakRef).get_ref() as Node3D
			if hn != null and Proj.alive(hn):
				var aim := Proj.aim_of(hn)
				var want := (aim - p0).normalized()
				var ang := d.angle_to(want)
				if JpDart.lost(dt_, aim, ang, cdt):
					# 追丢（急闪 / 瞬身甩掉、或者绕到身后）：不再追、直飞，谁挡着打谁，打空照样钉地
					dt_["home"] = null
					_st("dart_lost", 1)
					JpFx.lose_spark(p0, d, bool(dt_["aw"]))
				else:
					home_n = hn
					var ax := d.cross(want)
					if ang > 1e-3 and ax.length_squared() > 1e-8:
						d = d.rotated(ax.normalized(), minf(ang, float(dt_["turn"]) * cdt)).normalized()
						dt_["d"] = d
		var step := minf(DART_SPEED * cdt, float(dt_["left"]))
		var p1 := p0 + d * step
		var hit_e: Node3D = null
		# 追踪的星芒只认自己点的那个人（穿过别人）；没有目标 / 目标没了 = 谁挡着打谁
		for e: Node3D in ([home_n] if home_n != null else foes):
			var ec := Proj.aim_of(e)
			var s := clampf((ec - p0).dot(d), 0.0, step)
			if (p0 + d * s).distance_to(ec) <= DART_W + 0.55 + Proj.body_r(e):
				hit_e = e
				p1 = p0 + d * s
				break
		dt_["p"] = p1
		dt_["left"] = float(dt_["left"]) - step
		if node != null:
			node.call("place", p1, d)
		if hit_e != null:
			_darts.remove_at(k)
			if node != null:
				node.call("finish")
			if _take(int(dt_["key"]), hit_e, int(dt_["cap"])):
				if _strike(hit_e, float(dt_["u"]), {"kb": 3.0, "stun": 0.3, "pstun": 0.22, "ranged": true, "dir": d}):
					_st("dart_hits", 1)
					stat["dart_last_u"] = float(dt_["u"])
			continue
		var gy := floor_y(p1)
		if p1.y <= gy + 0.05 or float(dt_["left"]) <= 0.01:
			_darts.remove_at(k)
			if node != null:
				node.call("finish")
			var at := Vector3(p1.x, gy, p1.z)
			if p1.y - gy < 22.0:
				_nail_add(at, bool(dt_["aw"]))
				_st("dart_miss", 1)


# ---------- 星芒钉 / 星链 ----------

func _nail_add(at: Vector3, aw: bool, big := false, life := NAIL_LIFE) -> void:
	_nail_seq += 1
	var node := JpFx.nail(at, aw, life, big)
	_nails.append({"p": at, "t": life, "id": _nail_seq, "node": weakref(node) if node != null else null, "big": big, "aw": aw})
	HeroFx.send(player, FX_NAIL, at, Vector3.UP, life + (100.0 if big else 0.0))
	while _nails.size() > NAIL_MAX:
		var old: Dictionary = _nails.pop_front()
		var on: Node3D = (old["node"] as WeakRef).get_ref() as Node3D if old["node"] is WeakRef else null
		JpFx.nail_pop(on, aw)
		HeroFx.send(player, FX_NAIL_END, old["p"] as Vector3, Vector3.UP, 0.0)
	_st("nails", 1)
	_links_refresh(aw, false)


func nails_n() -> int:
	return _nails.size()


func links_n() -> int:
	var n := 0
	for i in _nails.size():
		for j in range(i + 1, _nails.size()):
			if (_nails[i]["p"] as Vector3).distance_to(_nails[j]["p"] as Vector3) <= LINK_R:
				n += 1
	return n


## 两两 10 米内的钉子连链：没画过的那根画上（远端发 FX_LINK）；flash = 拍手那一下全部重新闪一遍
func _links_refresh(aw: bool, flash: bool) -> void:
	for i in _nails.size():
		for j in range(i + 1, _nails.size()):
			var a: Dictionary = _nails[i]
			var b: Dictionary = _nails[j]
			var pa: Vector3 = a["p"]
			var pb: Vector3 = b["p"]
			if pa.distance_to(pb) > LINK_R:
				continue
			var key := "%d-%d" % [int(a["id"]), int(b["id"])]
			var life := minf(float(a["t"]), float(b["t"]))
			if _links.has(key) and not flash:
				continue
			_links[key] = true
			JpFx.link(pa + Vector3.UP, pb + Vector3.UP, aw, life, true)
			HeroFx.send(player, FX_LINK, pa + Vector3.UP, pb - pa, life + (1000.0 if aw else 0.0))
			_st("links_drawn", 1)


func _tick_nails(cdt: float) -> void:
	for k in range(_nails.size() - 1, -1, -1):
		var n: Dictionary = _nails[k]
		n["t"] = float(n["t"]) - cdt
		if float(n["t"]) <= 0.0:
			_nails.remove_at(k)
	# 链：碰到的人 0.15、破防（每根链每人 1 秒一次）
	for key: Variant in _link_cd.keys():
		_link_cd[key] = float(_link_cd[key]) - cdt
		if float(_link_cd[key]) <= 0.0:
			_link_cd.erase(key)
	if _link_u_t > 0.0:
		_link_u_t -= cdt
		if _link_u_t <= 0.0:
			_link_u = LINK_U
	if _nails.size() < 2:
		return
	var foes := _foes()
	for i in _nails.size():
		for j in range(i + 1, _nails.size()):
			var pa: Vector3 = _nails[i]["p"]
			var pb: Vector3 = _nails[j]["p"]
			if pa.distance_to(pb) > LINK_R:
				continue
			var lk := "%d-%d" % [int(_nails[i]["id"]), int(_nails[j]["id"])]
			for e: Node3D in foes:
				var feet := e.global_position
				if feet.y - floor_y(feet) > LINK_H:
					continue
				var q := _closest_on(pa, pb, feet)
				if Vector2(feet.x - q.x, feet.z - q.z).length() > LINK_W + Proj.body_r(e):
					continue
				var ck := lk + "|" + str(e.get_instance_id())
				if _link_cd.has(ck):
					continue
				_link_cd[ck] = LINK_CD
				var dn := (pb - pa).normalized().cross(Vector3.UP)
				if _strike(e, _link_u, {"kb": 2.0, "stun": 0.3, "pstun": 0.2, "ranged": true, "dir": dn if dn.length_squared() > 0.01 else Vector3.UP}):
					_st("link_hits", 1)
					JpFx.hit(Proj.aim_of(e), dn, _look_aw())
					JpFx.link_spark(pa + Vector3.UP, pb + Vector3.UP, _look_aw())


static func _closest_on(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	return a + ab * t


## 走查 / 剧本：在地上直接钉几枚
func jp_nails(points: Array) -> void:
	for p: Variant in points:
		if p is Vector3:
			var v: Vector3 = p
			_nail_add(Vector3(v.x, floor_y(v), v.z), _look_aw())


# ---------- 出招（Z Q R）----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 1 or i > 3:
		return false
	var air := player.air
	var id := str(MV[i][1 if aw else 0])
	if i == 1:
		_z_at = _pick_point(Z_RANGE, Z_AHEAD)      # 落点按键那一下就定死
	elif i == 3:
		_r_at = _pick_point(F_RANGE if aw else R_RANGE, F_AHEAD if aw else R_AHEAD)
	return air.kit_move(id, air.pick_target(), false, true)


## 落点：range 米内最近的敌人脚下（隐身的也算），没有就正前 ahead 米（地面）
func _pick_point(rng: float, ahead: float) -> Vector3:
	var c := player.center()
	var t := _nearest_foe(c, rng)
	var p: Vector3
	if t != null:
		p = Proj.aim_of(t)
	else:
		var f := _aim_fwd()
		f.y = 0.0
		p = c + (f.normalized() if f.length_squared() > 0.01 else Vector3.FORWARD) * ahead
	return Vector3(p.x, floor_y(p), p.z)


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	var aw := move_aw(id)
	if phase == "start":
		_on_start(tag, id, aw)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit(aw)
		"awk":
			_awk_hit()
		"z":
			if id == "jp26_az":
				_az()
			else:
				_z()
		"q":
			_q(id == "jp26_aq")
		"r":
			if id == "jp26_ar":
				_fin_hit()
			else:
				_r()


func _on_start(tag: String, id: String, aw: bool) -> void:
	match tag:
		"z":
			if _z_at != Vector3.INF:
				var r := AZ_R if id == "jp26_az" else Z_R
				JpFx.warn(_z_at, r, 0.3 + Z_FLY, aw)
				HeroFx.send(player, FX_SEAL_WARN, _z_at, Vector3.UP, r + 100.0 * 0.8 + (1000.0 if aw else 0.0))
		"r":
			if id == "jp26_r" and _r_at != Vector3.INF:
				JpFx.warn(_r_at, R_R, 0.35 + R_WARN, false)
				HeroFx.send(player, FX_SEAL_WARN, _r_at, Vector3.UP, R_R + 100.0 * 0.85)
				stat["r_warn_ms"] = Time.get_ticks_msec()
				Sfx.play("elem_light_cast", -6.0, 0.97)


# ---------- 吃下去 / 觉醒开场 ----------

func _eat_hit(aw: bool) -> void:
	var c := player.center()
	_eat_fx(c, aw)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)


static func _eat_fx(c: Vector3, aw: bool) -> void:
	if not JpFx.ok():
		return
	JpFx.ring(c - Vector3.UP * 0.5, Vector3.UP, 0.8, 4.0, 0.4, aw, 0.5)
	QiFx.wave(c, 4.0, JpFx.glow(aw), 0.35, false, 0.04)
	JpFx.needles(c + Vector3.UP * 0.3, Vector3.UP, 0, aw, 3.0, 0.4, 0.07, 18)
	JpFx.sfx("elem_light_cast", -8.0, 1.12)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	var b := _body()
	if b != null:
		b.call("set_paint", true)
		b.call("burn", -1)
	JpFx.ring(player.center() - Vector3.UP * 0.6, Vector3.UP, 1.0, 5.0, 0.55, _look_aw(), 0.6, 0.15)
	_after(0.8, func() -> void:
		var b2 := _body()
		if b2 != null:
			b2.call("set_paint", false))


func _awk_hit() -> void:
	var c := player.center()
	JpFx.awk_burst(c, AWK_R, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, AWK_R)
	for e: Node3D in _foes_in(c, AWK_R):
		var d := Proj.aim_of(e) - c
		d.y = 0.0
		_strike(e, AWK_U, {"kb": 6.0, "stun": 0.4, "pstun": 0.3, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD})
	_cam(0.2, 5.0, 0.0)


# ---------- Z 破邪钉 / 镇邪七星 ----------

func _z() -> void:
	var g := _z_at if _z_at != Vector3.INF else _pick_point(Z_RANGE, Z_AHEAD)
	_z_at = Vector3.INF
	var from := player.center() + Vector3.UP * 0.8
	_throw_fx(from, g, Z_FLY, false)
	HeroFx.send(player, FX_THROW, from, g - from, Z_FLY * 100.0)
	var b := _body()
	if b != null:
		b.call("burn", 1)
	_after(Z_FLY, func() -> void: _z_land(g))
	Sfx.play("elem_light_cast", -7.0, 1.03)
	_st("z_cast", 1)


func _z_land(g: Vector3) -> void:
	var n := 0
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() > Z_R + Proj.body_r(e) or ep.y - g.y > 4.5:
			continue
		var d := ep - g
		d.y = 0.0
		if _strike(e, Z_U, {"kb": 6.0, "stun": 0.5, "pstun": 0.35, "dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) + Vector3.UP * 0.3).normalized()}):
			n += 1
			JpFx.hit(ep, -d.normalized() if d.length_squared() > 0.04 else Vector3.DOWN, false, true)
			HeroFx.send(player, FX_BREAK, ep, -d.normalized() if d.length_squared() > 0.04 else Vector3.DOWN, 0.0)
	JpFx.seal_land(g, Z_R, false, false)
	HeroFx.send(player, FX_SEAL, g, Vector3.UP, Z_R)
	_nail_add(g, false, true)
	if g.y - floor_y(g) < 0.6:
		blast(g, 1.2, 0.35)
	Combat.hitstop(0.04 if n > 0 else 0.0)
	_cam(0.2, 0.0, 0.15)
	_st("z_land", 1)
	stat["z_hits"] = n


## 破邪钉的弧线：一枚大七芒星从 from 抛到 g（dur 秒、转着）
static func _throw_fx(from: Vector3, g: Vector3, dur: float, aw: bool) -> void:
	if not JpFx.ok():
		return
	var m := JpFx.shared_mat(aw)
	var mi := JpFx._mi(JpFx.star7_mesh(), m)
	var mid := from.lerp(g, 0.5) + Vector3.UP * (3.0 + from.distance_to(g) * 0.15)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.5), from)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(mi):
			var p := from.lerp(mid, t).lerp(mid.lerp(g + Vector3.UP * 0.4, t), t)
			mi.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, t * 9.0).scaled(Vector3.ONE * lerpf(0.5, 0.75, t)), p), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)
	var s := Vfx.persistent_sprite(JpFx.pal(aw)["glow"], 2)
	s.add_to_group(JpFx.GROUP)
	var t2 := s.create_tween()
	t2.tween_method(func(t: float) -> void:
		if is_instance_valid(s):
			var p := from.lerp(mid, t).lerp(mid.lerp(g + Vector3.UP * 0.4, t), t)
			var p2 := from.lerp(mid, maxf(t - 0.1, 0.0)).lerp(mid.lerp(g + Vector3.UP * 0.4, maxf(t - 0.1, 0.0)), maxf(t - 0.1, 0.0))
			var v := p - p2
			if v.length_squared() > 1e-4:
				Vfx.place_streak(s, (p + p2) * 0.5, v.normalized(), v.length() * 1.4 + 0.5, 0.3), 0.0, 1.0, dur)
	t2.tween_callback(s.queue_free)


func _az() -> void:
	var g := _z_at if _z_at != Vector3.INF else _pick_point(Z_RANGE, Z_AHEAD)
	_z_at = Vector3.INF
	var from := player.center() + Vector3.UP * 0.8
	_throw_fx(from, g, Z_FLY, true)
	HeroFx.send(player, FX_THROW, from, g - from, Z_FLY * 100.0 + 1000.0)
	_after(Z_FLY, func() -> void:
		for k in 7:
			var a := TAU * float(k) / 7.0 - PI * 0.5
			var p := g + Vector3(cos(a), 0.0, sin(a)) * AZ_R
			_nail_add(Vector3(p.x, floor_y(p), p.z), true, false, AZ_T + 0.3)
		_fields.append({"c": g, "r": AZ_R, "t": AZ_T, "acc": 0.0, "hits": {}, "gen": _gen})
		JpFx.warn(g, AZ_R, AZ_T, true)
		HeroFx.send(player, FX_SEAL_WARN, g, Vector3.UP, AZ_R + 100.0 * AZ_T + 1000.0)
		JpFx.seal_land(g, AZ_R, true, false)
		_cam(0.2, 3.0, 0.0))
	_st("az_cast", 1)


func _tick_fields(cdt: float) -> void:
	for k in range(_fields.size() - 1, -1, -1):
		var f: Dictionary = _fields[k]
		f["t"] = float(f["t"]) - cdt
		if float(f["t"]) <= 0.0 or int(f["gen"]) != _gen:
			_fields.remove_at(k)
			continue
		f["acc"] = float(f["acc"]) + cdt
		if float(f["acc"]) < 0.5:
			continue
		f["acc"] = float(f["acc"]) - 0.5
		var c: Vector3 = f["c"]
		for e: Node3D in _foes():
			var ep := Proj.aim_of(e)
			if Vector2(ep.x - c.x, ep.z - c.z).length() > float(f["r"]) + Proj.body_r(e) or ep.y - c.y > 4.0:
				continue
			var id := e.get_instance_id()
			var cnt := int((f["hits"] as Dictionary).get(id, 0))
			if cnt >= AZ_MAX:
				continue
			(f["hits"] as Dictionary)[id] = cnt + 1
			if _strike(e, AZ_U, {"kb": 1.0, "stun": 0.3, "pstun": 0.2, "dir": Vector3.UP}):
				_st("seal_hits", 1)
				JpFx.hit(ep, Vector3.UP, true)


# ---------- Q 星链 / 星河链 ----------

func _q(aw: bool) -> void:
	var life := AQ_LIFE if aw else Q_LIFE
	for n: Dictionary in _nails:
		n["t"] = maxf(float(n["t"]), life)
		var node: Node3D = (n["node"] as WeakRef).get_ref() as Node3D if n["node"] is WeakRef else null
		if node != null and is_instance_valid(node):
			# 钉子跟着续命（画面那边重新给一份寿命）
			JpFx.expire(node, life + 0.2)
	_links_refresh(aw, true)
	if aw:
		_link_u = ALINK_U
		_link_u_t = life
	# 链边 1.5 米内的人往链上拽
	var pulled := 0
	var pull := AQ_PULL if aw else Q_PULL
	for e: Node3D in _foes():
		var feet := e.global_position
		if feet.y - floor_y(feet) > LINK_H + 0.5:
			continue
		var best := Vector3.INF
		var bd := Q_NEAR + Proj.body_r(e)
		for i in _nails.size():
			for j in range(i + 1, _nails.size()):
				var pa: Vector3 = _nails[i]["p"]
				var pb: Vector3 = _nails[j]["p"]
				if pa.distance_to(pb) > LINK_R:
					continue
				var q := _closest_on(pa, pb, feet)
				var dd := Vector2(feet.x - q.x, feet.z - q.z).length()
				if dd <= bd:
					bd = dd
					best = q
		if best == Vector3.INF:
			continue
		var to := Vector3(best.x - feet.x, 0.0, best.z - feet.z)
		var dist := to.length()
		var pl := minf(pull, dist)
		var dn := to / maxf(dist, 0.01) if dist > 0.05 else Vector3.ZERO
		if _strike(e, Q_U, {"kb": _pull_kb(e, pl) if dist > 0.05 else 0.0, "stun": 0.5, "pstun": 0.35, "dir": dn if dist > 0.05 else Vector3.DOWN}):
			pulled += 1
			if dist > 0.05:
				_drag(e, dn * pl, 0.2)
			JpFx.hit(Proj.aim_of(e), -dn if dist > 0.05 else Vector3.UP, aw)
			HeroFx.send(player, FX_BREAK, Proj.aim_of(e), -dn if dist > 0.05 else Vector3.UP, 0.0)
	var c := player.center()
	QiFx.wave(c, 3.0, JpFx.glow(aw), 0.25, false, 0.04)
	JpFx.needles(c + Vector3.UP * 0.2, Vector3.UP, 2, aw, 2.4, 0.28, 0.06, 14)
	var b := _body()
	if b != null:
		b.call("burn", -1)
	Sfx.play("block", -8.0, 1.6)
	Sfx.play("elem_light_cast", -10.0, 1.06)
	_cam(0.12, 2.0, 0.0)
	_st("aq_cast" if aw else "q_cast", 1)
	stat["q_pulled"] = pulled


# ---------- R 天罡破邪 ----------

func _r() -> void:
	var g := _r_at if _r_at != Vector3.INF else _pick_point(R_RANGE, R_AHEAD)
	_r_at = Vector3.INF
	var drop := R_WARN - 0.0
	JpFx.seal_drop(g, R_R, drop, false, false)
	HeroFx.send(player, FX_SEAL, g, Vector3.UP, R_R + 100.0 * (drop * 10.0))
	# 钉子补射：15 米内的钉子各射一道（跟着星印一起到）
	_after(drop * 0.5, func() -> void:
		var key := _new_key()
		var targets := _foes_in_disk(g, R_R)
		if targets.is_empty():
			return
		var k := 0
		for n: Dictionary in _nails:
			var np: Vector3 = n["p"]
			if np.distance_to(g) > R_NAIL_R:
				continue
			var t: Node3D = targets[k % targets.size()]
			k += 1
			var o := np + Vector3.UP * 0.6
			_shoot(o, (Proj.aim_of(t) - o).normalized(), t, false, key, R_NAIL_MAX, R_NAIL_U))
	_after(drop, func() -> void: _r_land(g))
	_cam(0.12, 0.0, 0.0)
	_st("r_cast", 1)


func _r_land(g: Vector3) -> void:
	var n := 0
	for e: Node3D in _foes_in_disk(g, R_R):
		var ep := Proj.aim_of(e)
		var d := ep - g
		d.y = 0.0
		if _strike(e, R_U, {"kb": 13.0, "stun": 0.8, "pstun": 0.55, "heavy": true,
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.5 + Vector3.UP).normalized()}):
			n += 1
			HeroFx.send(player, FX_BREAK, ep, Vector3.DOWN, 0.0)
			JpFx.hit(ep, Vector3.DOWN, false, true)
	if g.y - floor_y(g) < 0.6:
		blast(g, 2.0, 0.5)
	Combat.hitstop(0.06 if n > 0 else 0.0)
	_cam(0.35, 0.0, 0.25)
	_st("r_land", 1)
	stat["r_hits"] = n


func _foes_in_disk(g: Vector3, r: float) -> Array:
	var out: Array = []
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() <= r + Proj.body_r(e) and ep.y - g.y <= 8.0:
			out.append(e)
	return out


# ---------- 终结 诛邪万芒 ----------

func _fin_hit() -> void:
	Sfx.fin("jinmang_poxie", F_PRE)
	_fin_t = F_PRE + F_RAIN_T * 0.6
	var g := _r_at if _r_at != Vector3.INF else _pick_point(F_RANGE, F_AHEAD)
	_r_at = Vector3.INF
	var sun := g + Vector3.UP * F_SUN_H
	var s := JpFx.fin_sun(sun, F_PRE, true)
	if s != null:
		Vfx.root.set_meta("jp26_fin_sun", weakref(s))
	HeroFx.send(player, FX_FIN_SUN, sun, g - sun, F_PRE)
	JpFx.warn(g, F_R, F_PRE + F_RAIN_T + 0.2, true)
	# 14 米内所有敌人自动点星
	var marked: Array = []
	for e: Node3D in _foes():
		var ep := Proj.aim_of(e)
		if Vector2(ep.x - g.x, ep.z - g.z).length() <= F_RANGE + Proj.body_r(e):
			marked.append(weakref(e))
			JpFx.paint_star(e, 3, true, F_PRE + F_RAIN_T + 0.4)
			HeroFx.send(player, FX_PAINT, ep, Vector3.UP, 3.0 + 1000.0)
	# 万芒齐落：每人 8 道 × 0.15（0.6 秒里落完）
	_after(F_PRE, func() -> void:
		JpFx.fin_rain(sun, g, F_RANGE * 0.6, F_RAIN_T, true)
		HeroFx.send(player, FX_FIN_RAIN, g, Vector3.UP, F_RANGE * 0.6)
		for k in F_RAIN_N:
			_after(F_RAIN_T * float(k) / float(F_RAIN_N), func() -> void:
				for w: Variant in marked:
					var e2: Node3D = (w as WeakRef).get_ref() as Node3D
					if e2 == null or not Proj.alive(e2):
						continue
					if _strike(e2, F_RAIN_U, {"kb": 0.5, "stun": 0.2, "pstun": 0.12, "dir": Vector3.DOWN, "ranged": true}):
						_st("fin_rain_hits", 1))
		_cam(0.3, 4.0, 0.0))
	# 最后一记星印
	_after(F_PRE + F_RAIN_T, func() -> void:
		JpFx.seal_drop(g, F_R, 0.18, true, true)
		HeroFx.send(player, FX_SEAL, g, Vector3.UP, F_R + 100.0 * 2.0 + 1000.0))
	_after(F_PRE + F_RAIN_T + 0.18, func() -> void: _fin_land(g))
	_cam(0.15, 4.0, 0.0)
	_st("fin_cast", 1)


func _fin_land(g: Vector3) -> void:
	var n := 0
	for e: Node3D in _foes_in_disk(g, F_R):
		var ep := Proj.aim_of(e)
		var d := ep - g
		d.y = 0.0
		if _strike(e, F_SEAL_U, {"kb": 15.0, "stun": 1.2, "pstun": 0.8, "heavy": true,
				"dir": ((d.normalized() if d.length_squared() > 0.04 else Vector3.FORWARD) * 0.4 + Vector3.UP).normalized()}):
			n += 1
	# 所有钉子炸开
	for nl: Dictionary in _nails:
		var node: Node3D = (nl["node"] as WeakRef).get_ref() as Node3D if nl["node"] is WeakRef else null
		JpFx.nail_pop(node, true, true)
		HeroFx.send(player, FX_NAIL_END, nl["p"] as Vector3, Vector3.UP, 1.0)
	_nails.clear()
	if g.y - floor_y(g) < 0.8:
		blast(g, 4.0, 1.3)
	Combat.hitstop(0.12)
	_cam(0.55, 10.0, 0.35)
	if player.cam != null and player.cam.has_method("slam"):
		player.cam.slam(1.0)
	JpFx.manga(g + Vector3.UP * 1.5, 0.24, "诛邪万芒")
	_st("fin_land", 1)
	stat["fin_hits"] = n
	finish_all()


# ---------- 3C ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _paint.is_empty():
		return {"fov": -8.0, "dist": 0.8, "lag": 0.05, "rate": 7.0}
	if _fin_t > 0.0:
		# 终结：往后拉、视角往上歪 —— 12 米高的日曜星整个进画面
		return {"dist": 1.6, "height": 1.5, "pitch": 0.32, "fov": 6.0, "lag": 0.2, "rate": 4.0}
	return {}


func touch_text(i: int) -> String:
	if i == 0 and not _paint.is_empty():
		return "点%d" % int(_paint.get("total", 0))
	return super.touch_text(i)


func net_bits() -> int:
	return FORM_FLAG if _fruit_on() and not _paint.is_empty() else 0


# ---------- 小工具 ----------

func _aim_fwd() -> Vector3:
	var t: Node3D = player.air.target
	if t != null and Proj.alive(t):
		return (Proj.aim_of(t) - player.center()).normalized()
	var f := -player.cam.global_basis.z if player.cam != null else player.air._fwd()
	return f.normalized()


func _foes() -> Array:
	var out: Array = []
	if player == null or not player.is_inside_tree():
		return out
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e):
			out.append(e)
	return out


func _foes_in(c: Vector3, r: float) -> Array:
	var out: Array = []
	for e: Node3D in _foes():
		if Proj.aim_of(e).distance_to(c) <= r + Proj.body_r(e):
			out.append(e)
	return out


func _nearest_foe(c: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in _foes():
		var d := Proj.aim_of(e).distance_to(c) - Proj.body_r(e)
		if d <= bd:
			bd = d
			best = e
	return best


## 打一下：破邪 = 一律带 brk（护体挡不住）；伤害按单位（熟练倍率 _hit_one 里乘）
func _strike(e: Node3D, u: float, opt: Dictionary) -> bool:
	if e == null or not Proj.alive(e):
		return false
	var d: Vector3 = opt.get("dir", Vector3.ZERO)
	if d.length_squared() < 1e-4:
		var v := Proj.aim_of(e) - player.center()
		d = v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD
	var info := {"dmg": units(u), "kb": float(opt.get("kb", 4.0)), "stun": float(opt.get("stun", 0.4)), "pstun": float(opt.get("pstun", 0.3)),
			"heavy": bool(opt.get("heavy", false)), "brk": true, "launch": "", "dir": d, "ranged": bool(opt.get("ranged", false))}
	info["contact"] = Proj.aim_of(e) - d * minf(Proj.body_r(e), 0.8)
	var ok := _hit_one(e, info) >= 0
	if ok:
		_st("brk_hits", 1)
	return ok


func _pull_kb(e: Node3D, dist: float) -> float:
	if dist <= 0.05:
		return 0.0
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) == 0:
			return 2.0
		return 5.0 * dist if dist <= 1.8 else 9.0 + (dist - 1.8) * 0.7
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return clampf(sqrt(60.0 * dist), 5.0, 26.0)
	return 3.0


func _drag(e: Node3D, delta: Vector3, dur: float) -> void:
	if e == null or not is_instance_valid(e) or delta.length_squared() < 0.04:
		return
	if e is EnemyDummy:
		if int((e as EnemyDummy).kind) != 0:
			return
	elif e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return
	else:
		var pv: Variant = e.get("puppet")
		if pv is bool and bool(pv):
			return
	var from := e.global_position
	var to := from + delta
	if from.y - floor_y(from) < 0.3:
		to.y = floor_y(to)
	_drags.append([weakref(e), from, to, 0.0, maxf(dur, 0.05)])


func _body() -> Node3D:
	return JpBody.of(player.hero) if player != null and player.hero != null else null


func _cam(trauma: float, fov: float, impact: float) -> void:
	var cam: Node = player.cam
	if cam == null:
		return
	if trauma > 0.0 and cam.has_method("add_trauma"):
		cam.call("add_trauma", trauma)
	if fov > 0.0 and cam.has_method("fov_punch"):
		cam.call("fov_punch", fov)
	if impact > 0.0 and cam.has_method("impact"):
		cam.call("impact", impact)


func _st(k: String, add: int) -> void:
	stat[k] = int(stat.get(k, 0)) + add


# ---------- 每帧 ----------

func _after(sec: float, fn: Callable) -> void:
	_evs.append([maxf(sec, 0.0), _gen, fn])


func _tick(dt: float) -> void:
	var cdt := Combat.cdt(dt)
	if not _evs.is_empty():
		var due: Array = []
		for k in range(_evs.size() - 1, -1, -1):
			var ev: Array = _evs[k]
			ev[0] = float(ev[0]) - cdt
			if float(ev[0]) <= 0.0:
				_evs.remove_at(k)
				due.append(ev)
		due.reverse()
		for ev: Array in due:
			if int(ev[1]) == _gen and _fruit_on():
				(ev[2] as Callable).call()
	if not _fruit_on():
		return
	_fin_t = maxf(_fin_t - cdt, 0.0)
	_tick_paint(dt)
	_tick_darts(cdt)
	_tick_nails(cdt)
	_tick_fields(cdt)
	for k in range(_drags.size() - 1, -1, -1):
		var dg: Array = _drags[k]
		var n: Node3D = (dg[0] as WeakRef).get_ref() as Node3D
		if n == null or not is_instance_valid(n):
			_drags.remove_at(k)
			continue
		dg[3] = float(dg[3]) + cdt
		var u := clampf(float(dg[3]) / float(dg[4]), 0.0, 1.0)
		n.global_position = (dg[1] as Vector3).lerp(dg[2] as Vector3, 1.0 - (1.0 - u) * (1.0 - u))
		if u >= 1.0:
			_drags.remove_at(k)


# ---------- 传承开始 / 结束 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_clear_all()
	_st("eat", 1)
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_clear_all()
	if _lock != null and is_instance_valid(_lock):
		_lock.queue_free()
	_lock = null
	Look.detach_half(player.hero, 0.3)
	HeroFx.send(player, FX_END, player.global_position, Vector3.UP, 0.0)
	_end_fx(player.center())
	super.on_fruit_end()


func _clear_all() -> void:
	_paint_cancel()
	for dt_: Dictionary in _darts:
		var node: Variant = (dt_["node"] as WeakRef).get_ref() if dt_["node"] is WeakRef else null
		if node != null and is_instance_valid(node):
			(node as Node).call("finish")
	_darts.clear()
	for n: Dictionary in _nails:
		var nn: Variant = (n["node"] as WeakRef).get_ref() if n["node"] is WeakRef else null
		if nn != null and is_instance_valid(nn):
			(nn as Node).queue_free()
	_nails.clear()
	_links.clear()
	_link_cd.clear()
	_link_u = LINK_U
	_link_u_t = 0.0
	_fields.clear()
	_evs.clear()
	_drags.clear()
	_z_at = Vector3.INF
	_r_at = Vector3.INF
	_fin_t = 0.0


static func _end_fx(c: Vector3) -> void:
	if JpFx.ok():
		JpFx.ring(c - Vector3.UP * 0.4, Vector3.UP, 1.2, 2.6, 0.3, false, 0.5)


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（别人机器上）----------

static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			_eat_fx(pos, aw)
		FX_END:
			_end_fx(pos)
		FX_PAINT:
			var who := _node_near(pos, 2.5)
			if who != null:
				JpFx.paint_star(who, int(round(v)), aw, PAINT_T + 1.0)
		FX_DART:
			var homing := v >= 0.5
			var home: Node3D = null
			if homing:
				home = _home_in_cone(pos, dir)
			var d: Node3D = JpDart.make(aw, 1.1, true)
			if d != null:
				d.call("fly", pos, dir, DART_SPEED, DART_RANGE, home, ADART_TURN if aw else DART_TURN)
		FX_NAIL:
			var big := v >= 100.0
			JpFx.nail(pos, aw, v - (100.0 if big else 0.0) + 0.2, big)
		FX_NAIL_END:
			var n := JpFx.nail_near(pos, 0.8)
			JpFx.nail_pop(n, aw, v >= 1.0)
		FX_LINK:
			JpFx.link(pos, pos + dir, aw, v, true)
		FX_SEAL_WARN:
			var sec := floorf(v / 100.0)
			var r := v - sec * 100.0
			JpFx.warn(pos, r, maxf(sec, 0.5), aw)
		FX_SEAL:
			var sec2 := floorf(v / 100.0) / 10.0
			var r2 := v - floorf(v / 100.0) * 100.0
			if sec2 > 0.0:
				JpFx.seal_drop(pos, r2, sec2, aw, r2 >= F_R)
			else:
				JpFx.seal_land(pos, r2, aw, false)
		FX_BREAK:
			JpFx.hit(pos, dir, aw, true)
		FX_AWK:
			JpFx.awk_burst(pos, v, true)
		FX_FIN_SUN:
			JpFx.fin_sun(pos, v, true)
			JpFx.warn(pos + dir, F_R, v + F_RAIN_T + 0.2, true)
			var g := pos + dir
			JpFx.later(v, func() -> void: JpFx.fin_rain(g + Vector3.UP * F_SUN_H, g, F_RANGE * 0.6, F_RAIN_T, true))
		FX_FIN_RAIN:
			pass      # 万芒齐落跟着 FX_FIN_SUN 的计时画（这一包只是对时用）
		FX_THROW:
			var fly := fmod(v, 1000.0) / 100.0
			_throw_fx(pos, pos + dir, fly, aw)


## 远端：星芒追谁 —— 初速方向 60° 锥里最近的人（本机主角 / 木偶）
static func _home_in_cone(pos: Vector3, dir: Vector3) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var tree := Vfx.root.get_tree()
	var cands: Array = []
	cands.append_array(tree.get_nodes_in_group("player"))
	cands.append_array(Proj.targets(tree))
	var best: Node3D = null
	var bd := INF
	var d := dir.normalized()
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var nd := n as Node3D
		var v := nd.global_position + Vector3.UP * 1.0 - pos
		var dist := v.length()
		if dist < 1.0 or dist > DART_RANGE or d.dot(v / dist) < 0.3:
			continue
		if dist < bd:
			bd = dist
			best = nd
	return best


static func _node_near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var tree := Vfx.root.get_tree()
	var cands: Array = []
	cands.append_array(tree.get_nodes_in_group("player"))
	cands.append_array(Proj.targets(tree))
	var best: Node3D = null
	var bd := within
	for n: Variant in cands:
		if not (n is Node3D) or not is_instance_valid(n):
			continue
		var nd := n as Node3D
		var p := nd.global_position + Vector3.UP * 1.0
		if nd is EnemyDummy:
			p = (nd as EnemyDummy).aim_point()
		elif nd.has_method("center"):
			p = nd.call("center")
		var d := p.distance_to(pos)
		if d < bd:
			bd = d
			best = nd
	return best


static func warm_nodes() -> Array:
	return JpFx.warm_nodes()

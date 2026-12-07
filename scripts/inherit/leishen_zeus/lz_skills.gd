extends RefCounted
## 雷神宙斯 · 模块 lz_skills：四招 E 掣电·引雷 / Z 神速·雷光步 / Q 雷返·埃癸斯 / R 雷霆万钧 + 觉醒版 E Z Q（DESIGN 第六节、第七节的表；觉醒 R = 终结，归 lz_final）。
## 模块规矩同 lz_m1.gd 文件头（RefCounted、_init(kit, player)、跨多次吃复用、只 preload lz_ids、存对象用 WeakRef、判定不依赖画面节点）。
##
## 一、怎么跑的
##   · cast(i, aw) 起招（air.kit_move）并把这一招要用的东西在「按下那一刻」锁死：E 的落点表、Z 的三段路径、觉醒 Z 的五个落点、R 的落点。
##   · 招式内的时间一律看 air._t（战斗时钟，顿帧时不走；24 帧下和 60 帧走得一样）：tick 里按它推进各段。
##     Z / Q / 觉醒 Z / 觉醒 Q 这四招在招式表里的 hit 写在「不可取消段」的末尾（Z 的突刺、Q 的架势结束、觉醒 Z 回到起点），
##     所以这之前 air.kit_move 一律拒收 —— 别的模块的招顶不掉三段瞬移 / 架势。
##   · 出了手的东西（E 的预警 → 落雷、觉醒 E 的雷墙、R 掷出去的巨矛）不跟人走：记在 _jobs / _walls 里按真实时间倒数，人被打断也照落；
##     没出手的（E 的圈还没落下、Z 走到一半、Q 架势、R 还举着）被打断就没了。传承结束（clear）全清。
##   · 「同一目标一次 E 最多吃主锚一道 + 其余合计一道」/ 觉醒 E 的 2.8 上限：每次 E 一本小账 rec，跟着那一次的落雷走。
## 二、kit 会调的：begin · tick · cast · on_fx · hurt（Q 的反制窗口）· cam · locked_attack / locked_blink · m1_press（不可取消段里吞掉「攻」）·
##   cancel · clear · static remote_fx · static warm_nodes。
## 三、对别的模块的依赖（都走 kit 的公开函数；对方还没写 = 没效果，不报错）：
##   kit.ask("blink", "leave_shade", [null])（Z 起点、Q 反制原地各留一个雷影）· kit.volley(目标, 落点)（E 落圈 / Z 突刺 / Q 自雷 / R 掷出时让雷影掷影矛）·
##   kit.ask("anchor", "pulse", [id])（雷桩被 E 劈中亮一下）· kit.add_rod（R 的巨矛留成桩）· kit.spear_set(SP_RETURNING…)（E 过载 / Z 空手：归矛）。
## 四、走查读 dbg（每招一项，量到的数）；画面只软调用 lz_vfx / lz_post / lz_spear，本机和远端走同一个 draw()。
## 数字全在 lz_ids 第九、十组和「十四点五」；冷却在 def.skills 里。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")      # 引擎侧的叶子脚本（同 lz_charge）：找人 / 瞄准点
const Combat := preload("res://scripts/combat.gd")

var kit: Variant = null        # kit_leishen_zeus 节点（无类型：模块不 preload kit）
var player: Variant = null
var dbg := {}                  # 自检：{"e": {...}, "z": {...}, "az": {...}, "q": {...}, "r": {...}}

var _mode := ""                # 手上这一招："" / "e" / "z" / "az" / "q" / "r"
var _id := ""                  # 它的招式 id
var _aw := false
var _s := {}                   # 这一招的状态
var _jobs: Array = []          # 出了手的东西：[{"k": 种类, "t": 还剩几秒, "real": 真实时间?, …}]
var _walls: Array = []         # 觉醒 E 的雷墙：[{"a", "b", "left", "rec", "prev"}]
var _zflip := 1.0              # Z 的之字先往哪边摆（一次一换）
var _cam_tail := 0             # 招收了以后补几帧回位
var _cam_blink := 0.0          # Q 反制瞬移后的取景慢跟还剩多久
var _shake_at := -1


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


func begin() -> void:
	clear()
	dbg = {}


# ================================================================ 小工具

static func _wr(o: Variant) -> Variant:
	return weakref(o) if IDS.ok(o) else null


static func _ref(w: Variant) -> Variant:
	var o: Variant = (w as WeakRef).get_ref() if w is WeakRef else null
	return o if IDS.ok(o) else null


## 手上这一招是不是还在出（没被别的招顶掉、没被打断、没收完）
func _mine() -> bool:
	if _mode == "":
		return false
	var air: Variant = player.air
	return int(air.state) == int(air.A.ATTACK) and str(air.move_id) == _id


func _target() -> Variant:
	var t: Variant = player.air.get("target")
	return t if IDS.ok(t) and t is Node3D and Proj.alive(t) else null


## 身体中心比脚底高多少
func _off() -> Vector3:
	var c: Vector3 = player.center()
	var g: Vector3 = player.global_position
	return c - g


func _face(dir: Vector3) -> void:
	if dir.x * dir.x + dir.z * dir.z < 0.0001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	player.air.face_yaw = yaw
	player.air.has_face = true
	player.face_now(yaw)


## 人直接换位置（脚底坐标）：速度清零、转身、镜头不硬跳（取景靠 cam() 的慢跟）
func _warp(feet: Vector3, face: Vector3) -> void:
	player.global_position = feet
	player.velocity = Vector3.ZERO
	_face(face)
	if player.cam != null:
		player.cam.warp_follow(Vector3.ZERO)
	player.air._note_swap()


func _shake(v: float) -> void:
	var f := Engine.get_process_frames()
	if f == _shake_at or player.cam == null:
		return
	_shake_at = f
	player.cam.add_trauma(v)


## 发一个画面号 + 本机照同一个画法画一遍
func _fx(off: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	kit.fx_send(off, pos, dir, roll)
	draw(kit.fx_root(), off, pos, dir, roll, true)


func _begin(mode: String, id: String, aw_on: bool) -> void:
	if _mode != "":
		_drop()
	_mode = mode
	_id = id
	_aw = aw_on
	_s = {}
	_cam_tail = 0


## 手上这一招到此为止（收完 / 被顶掉 / 被打断）：没出手的东西收掉，出了手的（_jobs / _walls）照走
func _drop() -> void:
	var m := _mode
	_mode = ""
	if m == "r" and not bool(_s.get("thrown", false)):
		_r_free(_s.get("node"))
	if m == "q" and not bool(_s.get("closed", true)):
		var c: Vector3 = player.center()
		kit.fx_send(IDS.FX_Q_STANCE, c, Vector3.UP, IDS.roll(1, 0, _aw))
	if m == "z" or m == "az" or m == "q" or m == "r":
		_cam_tail = IDS.CAM_BACK_FRAMES
	_s = {}


## 不可取消段：这会儿别的招（技能 / 攻）都不接
func _committed() -> bool:
	if not _mine():
		return false
	match _mode:
		"z":
			return not bool(_s.get("stab", false)) or bool(_s.get("whiff", false))
		"az":
			return not bool(_s.get("back", false))
		"q":
			return not bool(_s.get("moved", false))
		"r":
			return not bool(_s.get("thrown", false))
	return false


# ================================================================ kit 的钩子

func tick(dt: float, rdt: float) -> void:
	_run_jobs(rdt)
	_tick_walls(rdt)
	if _cam_blink > 0.0:
		_cam_blink = maxf(_cam_blink - rdt, 0.0)
	if _mode == "":
		if _cam_tail > 0:
			_cam_tail -= 1
		return
	if not _mine():
		_drop()
		return
	match _mode:
		"e":
			if not bool(_s.get("fired", false)) and float(player.air._t) >= IDS.E_HIT:
				_e_fire()
		"z":
			_tick_z(rdt)
		"az":
			_tick_az()
		"q":
			_tick_q()
		"r":
			_tick_r(dt)


## i = 0 E / 1 Z / 2 Q / 3 R。返回 true = 出手了（kit 记冷却）；false = 进 0.3 秒缓冲
func cast(i: int, aw_on: bool) -> bool:
	if i < 0 or i > 3 or (i == 3 and aw_on) or _committed():
		return false
	match i:
		0:
			return _cast_e(aw_on)
		1:
			return _cast_az() if aw_on else _cast_z()
		2:
			return _cast_q(aw_on)
	return _cast_r()


func on_fx(_tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit" or id != _id:
		return
	if _mode == "e":
		_e_fire()
	elif _mode == "r":
		_r_throw()


func locked_attack() -> bool:
	return _committed()


func locked_blink() -> bool:
	return _mode != "r" and _committed()


## 不可取消段里按「攻」：吞掉（skills 排在 m1 前面被问）
func m1_press() -> bool:
	return _committed()


func cam() -> Dictionary:
	if _cam_blink > 0.0:
		return IDS.BLINK_CAM
	match _mode:
		"e":
			if not bool(_s.get("fired", false)):
				return IDS.E_CAM
		"z":
			if int(_s.get("phase", 0)) < 3:
				return IDS.Z_CAM
		"az":
			var d: Dictionary = IDS.AZ_CAM.duplicate()
			var tg: Variant = _ref(_s.get("tg"))
			if tg != null and not bool(_s.get("back", false)):
				d["follow"] = tg
			return d
		"q":
			if not bool(_s.get("closed", true)):
				return IDS.Q_CAM
		"r":
			return IDS.R_CAM
	if _cam_tail > 0:
		return IDS.CAM_BACK
	return {}


func cancel() -> void:
	if _mode != "":
		_drop()


func clear() -> void:
	if _mode == "r":
		_r_free(_s.get("node"))
	for j: Dictionary in _jobs:
		if str(j.get("k", "")) == "r":
			_r_free(j.get("node"))
	_jobs.clear()
	_walls.clear()
	_mode = ""
	_id = ""
	_s = {}
	_cam_tail = 0
	_cam_blink = 0.0


func _run_jobs(rdt: float) -> void:
	if _jobs.is_empty():
		return
	var cdt := float(kit.cdt())
	var due: Array = []
	var i := 0
	while i < _jobs.size():
		var j: Dictionary = _jobs[i]
		j["t"] = float(j["t"]) - (rdt if bool(j.get("real", true)) else cdt)
		if float(j["t"]) <= 0.0:
			due.append(j)
			_jobs.remove_at(i)
		else:
			i += 1
	for j: Dictionary in due:
		match str(j["k"]):
			"e":
				_e_strike(j)
			"wall":
				_wall_on(j)
			"r":
				_r_impact(j)
			"qc":
				_q_ctr_hit(j)


# ================================================================ E 掣电 · 引雷 / 觉醒 E 万钧 · 天罚

func _cast_e(aw_on: bool) -> bool:
	var air: Variant = player.air
	var id := str(IDS.MV[0][1 if aw_on else 0])
	if not bool(air.kit_move(id, air.pick_target(), false, true)):
		return false
	_begin("e", id, aw_on)
	var pts := _e_points()
	_s = {"pts": pts, "fired": false, "tg": _wr(_target())}
	var cs: Array = []
	for pt: Dictionary in pts:
		cs.append(pt["c"])
	dbg["e"] = {"pts": pts.size(), "at": cs, "fired": false, "strikes": 0, "hits": [], "ret": false, "walls": 0, "wall_hits": 0, "t0": float(kit.now()), "t_strike": -1.0}
	return true


## 按下那一刻的落点表（主锚排第一）：每个锚点一处；没有锚点 = 锁定目标所在；再没有 = 准星落点
func _e_points() -> Array:
	var tg: Variant = _target()
	var anc: Array = kit.anchors()
	var pts: Array = []
	if anc.is_empty():
		var p := Vector3.ZERO
		if tg != null:
			p = Proj.aim_of(tg)
		else:
			var aim: Dictionary = kit.target_or_aim({"range": IDS.E_AIM_RANGE})
			p = aim["point"]
		pts.append(_e_pt(p, true, {}))
		return pts
	var main_i := -1
	for i in anc.size():
		if str((anc[i] as Dictionary).get("kind", "")) == "spear":
			main_i = i
			break
	if main_i < 0:
		# 主矛不在场上：主锚 = 离锁定目标最近的雷桩（没有目标 = 最新的那根）
		main_i = anc.size() - 1
		if tg != null:
			var tp := Proj.aim_of(tg)
			var bd := INF
			for i in anc.size():
				var d := ((anc[i] as Dictionary)["pos"] as Vector3).distance_to(tp)
				if d < bd:
					bd = d
					main_i = i
	pts.append(_e_pt((anc[main_i] as Dictionary)["pos"], true, anc[main_i]))
	for i in anc.size():
		if i != main_i:
			pts.append(_e_pt((anc[i] as Dictionary)["pos"], false, anc[i]))
	return pts


## 一处落点：c 判定球心（贴地的抬到胸口高）· g 圈画在哪 · main 主锚 · spear 是主矛 · rod 雷桩 id
func _e_pt(p: Vector3, main: bool, a: Dictionary) -> Dictionary:
	var fy := float(kit.floor_y(p))
	var c := p
	if c.y - fy < IDS.E_CHEST:
		c.y = fy + IDS.E_CHEST
	var g := Vector3(p.x, fy, p.z) if c.y - fy <= IDS.E_RING_H else c
	var kind := str(a.get("kind", ""))
	return {"c": c, "g": g, "main": main, "spear": kind == "spear", "rod": int(a.get("id", -1)) if kind == "rod" else -1}


## 抬手、圈落下（lz48_e 的 hit）：从这一刻起这些雷和人没关系了
func _e_fire() -> void:
	if _mode != "e" or bool(_s.get("fired", false)):
		return
	_s["fired"] = true
	var pts: Array = _s["pts"]
	var rec := {"main": {}, "side": {}, "sum": {}, "wall": {}, "aw": _aw}
	var n := IDS.AE_R.size() if _aw else 1
	var r0 := float(IDS.AE_R[0]) if _aw else IDS.E_R
	for pt: Dictionary in pts:
		_fx(IDS.FX_E_MARK, pt["g"], Vector3.UP, IDS.roll(IDS.E_MAIN if bool(pt["main"]) else IDS.E_SIDE, int(round(r0 * 10.0)), _aw))
		for k in n:
			_jobs.append({"k": "e", "t": IDS.E_WARN + IDS.AE_GAP * float(k), "real": true, "pt": pt, "i": k, "rec": rec})
	if _aw and pts.size() >= 2:
		# 雷墙：锚点之间一段一段连起来（三个以上首尾相接），第一道雷落下时拉起来
		var m := pts.size() if pts.size() >= 3 else 1
		for i in m:
			_jobs.append({"k": "wall", "t": IDS.E_WARN, "real": true, "a": (pts[i] as Dictionary)["c"], "b": (pts[(i + 1) % pts.size()] as Dictionary)["c"], "rec": rec})
	kit.volley(_ref(_s.get("tg")), (pts[0] as Dictionary)["c"])
	if dbg.has("e"):
		(dbg["e"] as Dictionary)["fired"] = true
		(dbg["e"] as Dictionary)["t_fire"] = float(kit.now())


func _e_strike(j: Dictionary) -> void:
	var pt: Dictionary = j["pt"]
	var rec: Dictionary = j["rec"]
	var k := int(j["i"])
	var aw_on := bool(rec["aw"])
	var main := bool(pt["main"])
	var r := float(IDS.AE_R[k]) if aw_on else IDS.E_R
	var c: Vector3 = pt["c"]
	_fx(IDS.FX_E_STRIKE, pt["g"], Vector3.UP, IDS.roll(IDS.E_MAIN if main else IDS.E_SIDE, int(round(r * 10.0)), aw_on))
	# 主矛还插在落点这儿：宿主多吃 0.3 并续麻痹；劈完过载、直线飞回手
	var sp_here := false
	var host: Variant = null
	if main and bool(pt["spear"]) and k == 0:
		var st := int(kit.spear_state())
		var sp: Vector3 = kit.spear_pos()
		sp_here = (st == IDS.SP_IN_FOE or st == IDS.SP_IN_GROUND) and sp.distance_to(c) <= r + 1.0
		if sp_here and st == IDS.SP_IN_FOE:
			host = (kit.spear_info() as Dictionary).get("host")
	var d: Dictionary = dbg.get("e", {})
	var key := "main" if main else "side"
	for e: Variant in kit.area_targets(c, r):
		var id := int((e as Object).get_instance_id())
		var info: Dictionary = (IDS.HIT["e_main" if main else "e_side"] as Dictionary).duplicate()
		var u := 0.0
		if aw_on:
			u = float(IDS.AE_U[k]) if main else IDS.AE_SIDE_U
		else:
			if (rec[key] as Dictionary).has(id):
				continue
			u = IDS.E_U if main else IDS.E_SIDE_U
		if host != null and e == host:
			u += IDS.E_HOST_U
			info["para"] = [IDS.E_PARA, IDS.E_PARA]
		if aw_on:
			u = minf(u, IDS.AE_CAP - float((rec["sum"] as Dictionary).get(id, 0.0)))
			if u <= 0.001:
				continue
		info["u"] = u
		if int(kit.hit(e, info)) >= 0:
			(rec[key] as Dictionary)[id] = true
			(rec["sum"] as Dictionary)[id] = float((rec["sum"] as Dictionary).get(id, 0.0)) + u
			if d.has("hits"):
				(d["hits"] as Array).append([id, u, key, k])
	if sp_here:
		if bool(kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_LINE, "u": IDS.RET_U, "why": "e"})):
			d["ret"] = true
	if int(pt["rod"]) >= 0:
		kit.ask("anchor", "pulse", [int(pt["rod"])])
	_shake(IDS.E_TRAUMA)
	if d.has("strikes"):
		d["strikes"] = int(d["strikes"]) + 1
		if float(d["t_strike"]) < 0.0:
			d["t_strike"] = float(kit.now())


func _wall_on(j: Dictionary) -> void:
	var a: Vector3 = j["a"]
	var b: Vector3 = j["b"]
	_fx(IDS.FX_E_STRIKE, a, b - a, IDS.roll(IDS.E_WALL, 0, true))
	var prev := {}
	for e: Variant in kit.foes():
		prev[int((e as Object).get_instance_id())] = Proj.aim_of(e)
	_walls.append({"a": a, "b": b, "left": IDS.AE_WALL_T, "rec": j["rec"], "prev": prev})
	if dbg.has("e"):
		(dbg["e"] as Dictionary)["walls"] = int((dbg["e"] as Dictionary)["walls"]) + 1


## 雷墙不是碰撞体：只看「这一帧有没有人从墙的一边到了另一边」，每个目标一次 E 最多算一次（算进 2.8 上限）
func _tick_walls(rdt: float) -> void:
	if _walls.is_empty():
		return
	var foes: Array = kit.foes()
	var i := 0
	while i < _walls.size():
		var w: Dictionary = _walls[i]
		var prev: Dictionary = w["prev"]
		var rec: Dictionary = w["rec"]
		var a: Vector3 = w["a"]
		var b: Vector3 = w["b"]
		var now := {}
		for e: Variant in foes:
			if not IDS.ok(e):
				continue
			var id := int((e as Object).get_instance_id())
			var p := Proj.aim_of(e)
			now[id] = p
			if not prev.has(id) or (rec["wall"] as Dictionary).has(id):
				continue
			if not _crosses(prev[id], p, a, b):
				continue
			(rec["wall"] as Dictionary)[id] = true
			var info: Dictionary = IDS.HIT_AE_WALL.duplicate()
			var u := minf(float(info["u"]), IDS.AE_CAP - float((rec["sum"] as Dictionary).get(id, 0.0)))
			if u <= 0.001:
				continue
			info["u"] = u
			if int(kit.hit(e, info)) >= 0:
				(rec["sum"] as Dictionary)[id] = float((rec["sum"] as Dictionary).get(id, 0.0)) + u
				if dbg.has("e"):
					(dbg["e"] as Dictionary)["wall_hits"] = int((dbg["e"] as Dictionary)["wall_hits"]) + 1
		w["prev"] = now
		w["left"] = float(w["left"]) - rdt
		if float(w["left"]) <= 0.0:
			_walls.remove_at(i)
		else:
			i += 1


## 水平面上 p0→p1 有没有穿过墙 a→b（穿过点的高度在墙的上下范围里）
static func _crosses(p0: Vector3, p1: Vector3, a: Vector3, b: Vector3) -> bool:
	var r := Vector2(p1.x - p0.x, p1.z - p0.z)
	var s := Vector2(b.x - a.x, b.z - a.z)
	var den := r.cross(s)
	if absf(den) < 0.000001:
		return false
	var qp := Vector2(a.x - p0.x, a.z - p0.z)
	var t := qp.cross(s) / den
	var u := qp.cross(r) / den
	if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
		return false
	var wy := lerpf(a.y, b.y, u)
	var py := lerpf(p0.y, p1.y, t)
	return py >= wy - IDS.AE_WALL_DOWN and py <= wy + IDS.AE_WALL_UP


# ================================================================ Z 神速 · 雷光步

func _cast_z() -> bool:
	var air: Variant = player.air
	if not bool(air.kit_move(IDS.MV_Z, air.pick_target(), false, true)):
		return false
	_begin("z", IDS.MV_Z, false)
	var tg: Variant = _target()
	var c0: Vector3 = player.center()
	var dir: Vector3 = air._fwd()
	var end := c0
	if tg != null:
		var v := Proj.aim_of(tg) - c0
		var dist := v.length()
		if dist > 0.05:
			dir = v / dist
		end = c0 + dir * clampf(dist - IDS.Z_GAP, 0.0, IDS.Z_FWD)
	else:
		var sd: Vector3 = kit.stick_dir(false)
		if sd.length() > IDS.STICK_PUSH:
			dir = sd.normalized()
		end = c0 + dir * IDS.Z_FWD
	# 之字：三分点往两边摆（一次一换边），第三段回到正路上的终点
	var side := Vector3(dir.x, 0.0, dir.z).cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		var f: Vector3 = air._fwd()
		side = f.cross(Vector3.UP)
	side = side.normalized() * _zflip
	_zflip = -_zflip
	var wd := lerpf(IDS.Z_SIDE_NEAR, IDS.Z_SIDE, clampf(end.distance_to(c0) / IDS.Z_FWD, 0.0, 1.0))
	var pts: Array = [c0 + (end - c0) / 3.0 + side * wd, c0 + (end - c0) * (2.0 / 3.0) - side * wd, end]
	_s = {"dir": dir, "pts": pts, "hop": 0, "phase": 0, "wait": 0.0, "bare": false, "stab": false, "whiff": false, "tg": _wr(tg)}
	dbg["z"] = {"path": [c0], "shade": null, "shade_asks": 0, "bare": false, "ret": false, "wait": 0.0, "stab": false, "hit": 0, "u": 0.0,
		"t0": float(kit.now()), "t_end": -1.0, "t_stab": -1.0}
	_face(dir)
	kit.vfx("gather", [kit.fx_root(), c0, IDS.Z_GATHER_R, IDS.Z_SINK, false])
	return true


## phase：0 下沉 + 三段 · 1 空手、等主矛飞回 · 2 终点架势（到 Z_HIT 刺出）· 3 刺完
func _tick_z(rdt: float) -> void:
	var air: Variant = player.air
	var t := float(air._t)
	var hop := int(_s["hop"])
	while hop < IDS.Z_HOPS and t >= IDS.Z_SINK + IDS.Z_HOP_T * float(hop):
		_z_hop(hop)
		hop += 1
		_s["hop"] = hop
	var d: Dictionary = dbg.get("z", {})
	if int(_s["phase"]) == 0 and t >= IDS.Z_T_END:
		d["t_end"] = float(kit.now())
		if int(kit.spear_state()) == IDS.SP_HAND:
			_z_ready(false)
		else:
			_s["phase"] = 1
	if int(_s["phase"]) == 1:
		var st := int(kit.spear_state())
		if st == IDS.SP_HAND or float(_s["wait"]) >= IDS.Z_RET_WAIT:
			_z_ready(true)
		else:
			if st == IDS.SP_IN_FOE or st == IDS.SP_IN_GROUND:
				if bool(kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_LINE, "u": IDS.RET_U, "why": "z"})):
					d["ret"] = true
			_s["wait"] = float(_s["wait"]) + rdt
			d["wait"] = float(_s["wait"])
			air._t = IDS.Z_T_END      # 招式时间按在终点上：矛到手才接着走
		return
	if int(_s["phase"]) == 2 and float(air._t) >= IDS.Z_HIT:
		_z_stab()


func _z_hop(k: int) -> void:
	var d: Dictionary = dbg.get("z", {})
	var off := _off()
	var from_c: Vector3 = player.center()
	if k == 0:
		var r: Variant = kit.ask("blink", "leave_shade", [null])      # 起点留一个雷影（途中只留余辉）
		d["shade"] = r
		d["shade_asks"] = int(d.get("shade_asks", 0)) + 1
	var to_c := _z_spot(from_c, (_s["pts"] as Array)[k])
	if to_c.distance_to(from_c) > 0.05:
		_warp(to_c - off, _s["dir"])
	_fx(IDS.FX_Z_HOP, from_c, to_c - from_c, IDS.roll(k, 0, false))
	if d.has("path"):
		(d["path"] as Array).append(to_c)


## 这一段落在哪（身体中心）：想去的点不合法就沿这一段往回缩；都不行 = 这一段原地不动
func _z_spot(from_c: Vector3, want_c: Vector3) -> Vector3:
	var air: Variant = player.air
	var off := _off()
	for f: float in [1.0, 0.75, 0.5, 0.25]:
		var feet := from_c.lerp(want_c, f) - off
		feet.y = maxf(feet.y, float(kit.floor_y(feet)) + IDS.BLINK_FLOOR_PAD)
		if bool(air._legal(feet, from_c)):
			return feet + off
	return from_c


func _z_ready(bare: bool) -> void:
	var air: Variant = player.air
	_s["phase"] = 2
	_s["bare"] = bare
	if bare:
		air._t = IDS.Z_T_END
	IDS.call_on(air.rig, "play", [IDS.SEQ_Z_END_B if bare else IDS.SEQ_Z_END_A])
	if dbg.has("z"):
		(dbg["z"] as Dictionary)["bare"] = bare


func _z_stab() -> void:
	var air: Variant = player.air
	_s["stab"] = true
	_s["phase"] = 3
	var bare := bool(_s["bare"])
	var c: Vector3 = player.center()
	var sdir: Vector3 = _s["dir"]
	var tg: Variant = _ref(_s.get("tg"))
	if tg != null and Proj.alive(tg):
		# 方向是按下时锁的：到了终点目标还在正前方这一小锥里才修正（闪开了就刺空）
		var v := Proj.aim_of(tg) - c
		if v.length() > 0.05 and rad_to_deg(v.angle_to(sdir)) <= IDS.Z_AIM_DEG:
			sdir = v.normalized()
	else:
		tg = null
	_face(sdir)
	var info: Dictionary = (IDS.HIT["z"] as Dictionary).duplicate()
	info["u"] = IDS.Z_U_BARE if bare else IDS.Z_U
	info["dir"] = sdir
	var got: Array = kit.sweep(c, c + sdir * IDS.Z_REACH, IDS.Z_STAB_R, info)
	_fx(IDS.FX_Z_END, c, sdir * IDS.Z_REACH, IDS.roll(IDS.Z_END_BARE if bare else IDS.Z_END_SPEAR, 0, false))
	kit.volley(tg, c + sdir * IDS.Z_REACH)
	if got.is_empty():
		# 打空：从这一刻起 Z_MISS_END 秒收招（收招里不能闪、不能接别的）
		_s["whiff"] = true
		air._whiff = true
		air._whiff_pen = maxf(float(air._t) + IDS.Z_MISS_END - IDS.Z_END * 0.8, 0.0)
	else:
		Combat.hitstop(IDS.Z_STOP)
		_shake(IDS.Z_TRAUMA)
		if player.cam != null:
			player.cam.fov_punch(IDS.Z_FOV)
	var d: Dictionary = dbg.get("z", {})
	d["stab"] = true
	d["hit"] = got.size()
	d["u"] = float(info["u"])
	d["t_stab"] = float(kit.now())


# ================================================================ 觉醒 Z 千雷 · 瞬狱

func _cast_az() -> bool:
	var air: Variant = player.air
	if not bool(air.kit_move(IDS.MV_AZ, air.pick_target(), false, true)):
		return false
	_begin("az", IDS.MV_AZ, true)
	var tg: Variant = _target()
	var c0: Vector3 = player.center()
	var fwd: Vector3 = air._fwd()
	var c := c0 + fwd * IDS.AZ_FREE
	if tg != null:
		c = Proj.aim_of(tg)      # 圆心 = 按下时目标的位置（之后不跟）
	var off := _off()
	var ring_y := maxf(c.y, float(kit.floor_y(c)) + off.y + IDS.BLINK_FLOOR_PAD)
	var to_s := Vector3(c0.x - c.x, 0.0, c0.z - c.z)
	if to_s.length_squared() < 0.01:
		to_s = -fwd
	var a0 := atan2(to_s.z, to_s.x)      # 第一个落点朝着起点这一侧
	var vs: Array = []
	for i in IDS.AZ_N:
		var ang := a0 + TAU * float(i) / float(IDS.AZ_N)
		vs.append(Vector3(c.x + cos(ang) * IDS.AZ_RADIUS, ring_y, c.z + sin(ang) * IDS.AZ_RADIUS))
	var home: Vector3 = player.global_position
	_s = {"c": c, "vs": vs, "k": 0, "home": home, "tg": _wr(tg), "back": false}
	dbg["az"] = {"c": c, "vs": vs, "slashes": 0, "hits": 0, "path": [c0], "home": home, "back": false, "t0": float(kit.now()), "t_first": -1.0, "t_back": -1.0}
	var ring_c := Vector3(c.x, ring_y, c.z)
	_fx(IDS.FX_Z_HOP, ring_c, (vs[0] as Vector3) - ring_c, IDS.roll(IDS.Z_HOP_MARK, 0, true))
	return true


func _tick_az() -> void:
	var t := float(player.air._t)
	var k := int(_s["k"])
	while k < IDS.AZ_N and t >= IDS.AZ_LEAD + IDS.AZ_GAP * float(k):
		_az_slash(k)
		k += 1
		_s["k"] = k
	if k >= IDS.AZ_N and not bool(_s["back"]) and t >= IDS.AZ_HIT:
		_az_back()


## 第 k 段穿斩：从上一个落点直穿到隔一个的落点（五段连成五芒），沿途判定
func _az_slash(k: int) -> void:
	var vs: Array = _s["vs"]
	var off := _off()
	var c: Vector3 = _s["c"]
	var from_c: Vector3 = player.center()
	var a: Vector3 = vs[int(IDS.AZ_ORDER[k])]
	if k == 0:
		_fx(IDS.FX_Z_HOP, from_c, a - from_c, IDS.roll(0, 0, true))      # 入阵：起点 → 第一个落点
	else:
		a = from_c
	var to_c := _az_spot(a, vs[int(IDS.AZ_ORDER[k + 1])], c)
	var info: Dictionary = IDS.HIT_AZ.duplicate()
	var sd := to_c - a
	if sd.length_squared() > 0.0001:
		info["dir"] = sd.normalized()
	var got: Array = kit.sweep(a, to_c, IDS.AZ_SLASH_R, info)
	_warp(to_c - off, c - to_c)
	_fx(IDS.FX_Z_HOP, a, to_c - a, IDS.roll(k + 1, 0, true))
	if k == 0:
		kit.volley(_ref(_s.get("tg")), c)
	if not got.is_empty():
		Combat.hitstop(IDS.AZ_STOP)
		_shake(IDS.AZ_TRAUMA)
	var d: Dictionary = dbg.get("az", {})
	if d.has("slashes"):
		d["slashes"] = int(d["slashes"]) + 1
		d["hits"] = int(d["hits"]) + got.size()
		(d["path"] as Array).append(to_c)
		if float(d["t_first"]) < 0.0:
			d["t_first"] = float(kit.now())


## 落点不合法（进墙 / 出界）：往圆心缩；都不行 = 这一段人不动（判定照样沿原定的线扫）
func _az_spot(from_c: Vector3, want_c: Vector3, ring_c: Vector3) -> Vector3:
	var air: Variant = player.air
	var off := _off()
	var mid := Vector3(ring_c.x, want_c.y, ring_c.z)
	for f: float in [1.0, 0.7, 0.45]:
		var feet := mid.lerp(want_c, f) - off
		feet.y = maxf(feet.y, float(kit.floor_y(feet)) + IDS.BLINK_FLOOR_PAD)
		if bool(air._legal(feet, mid)):
			return feet + off
	return from_c


func _az_back() -> void:
	var air: Variant = player.air
	_s["back"] = true
	var off := _off()
	var home: Vector3 = _s["home"]
	var c: Vector3 = _s["c"]
	var from_c: Vector3 = player.center()
	var ok := bool(air._legal(home, home + off))
	if ok:
		_warp(home, c - (home + off))
	var now_c: Vector3 = player.center()
	_fx(IDS.FX_Z_END, now_c, from_c - now_c, IDS.roll(IDS.Z_END_AW, 0, true))
	var d: Dictionary = dbg.get("az", {})
	d["back"] = ok
	d["t_back"] = float(kit.now())


# ================================================================ Q 雷返 · 埃癸斯 / 觉醒 Q 天穹 · 雷返

func _cast_q(aw_on: bool) -> bool:
	var air: Variant = player.air
	var id := str(IDS.MV[2][1 if aw_on else 0])
	if not bool(air.kit_move(id, air.pick_target(), false, true)):
		return false
	_begin("q", id, aw_on)
	var win: Array = IDS.AQ_WIN if aw_on else IDS.Q_WIN
	# done 这一次架势已经用掉了（反制 / 无效化 / 被破）· moved 瞬移反制了（后面的自雷不落）· closed 架势收了
	_s = {"win": win, "n": IDS.AQ_N if aw_on else 1, "k": 0, "r": IDS.AQ_R if aw_on else IDS.Q_SELF_R, "u": IDS.AQ_U if aw_on else IDS.Q_SELF_U,
		"stance": IDS.AQ_HIT if aw_on else IDS.Q_STANCE, "seen": {}, "done": false, "moved": false, "closed": false, "volley": false, "tg": _wr(_target())}
	dbg["q"] = {"self": 0, "self_hits": 0, "ctr": 0, "null": 0, "brk": 0, "skip": "", "ctr_hit": -2, "spot": Vector3.INF, "shade": null, "shade_asks": 0, "t0": float(kit.now())}
	var c: Vector3 = player.center()
	_fx(IDS.FX_Q_STANCE, c, Vector3.UP, IDS.roll(0, int(round(float(win[1]) * 10.0)), aw_on))
	return true


func _tick_q() -> void:
	var t := float(player.air._t)
	if not bool(_s["moved"]):
		var k := int(_s["k"])
		while k < int(_s["n"]) and t >= IDS.Q_SELF_AT + IDS.AQ_GAP * float(k):
			_q_self(k)
			k += 1
			_s["k"] = k
	if not bool(_s["closed"]) and t >= float(_s["stance"]):
		_s["closed"] = true
		var c: Vector3 = player.center()
		kit.fx_send(IDS.FX_Q_STANCE, c, Vector3.UP, IDS.roll(1, 0, _aw))


## 自引天雷劈自己：身周一圈（觉醒三连：每个目标只吃一道）
func _q_self(k: int) -> void:
	var c: Vector3 = player.center()
	var r := float(_s["r"])
	var seen: Dictionary = _s["seen"]
	var fy := float(kit.floor_y(c))
	var g := Vector3(c.x, fy, c.z) if c.y - fy <= IDS.E_RING_H else c
	_fx(IDS.FX_Q_SELF, g, Vector3.UP, IDS.roll(k, int(round(r * 10.0)), _aw))
	var n := 0
	for e: Variant in kit.area_targets(c, r):
		var id := int((e as Object).get_instance_id())
		if seen.has(id):
			continue
		var info: Dictionary = (IDS.HIT["q_self"] as Dictionary).duplicate()
		info["u"] = float(_s["u"])
		if int(kit.hit(e, info)) >= 0:
			seen[id] = true
			n += 1
	if not bool(_s["volley"]):
		_s["volley"] = true
		kit.volley(_ref(_s.get("tg")), c)
	_shake(IDS.Q_TRAUMA)
	var d: Dictionary = dbg.get("q", {})
	if d.has("self"):
		d["self"] = int(d["self"]) + 1
		d["self_hits"] = int(d["self_hits"]) + n


## 受击钩子：架势窗口里挨打 = 无效化（+ 闪到对方身后反制）。返回 {"res": 2} = 这一下没打着（同瞬身）；null = 照常挨打
func hurt(src: Variant, info: Dictionary) -> Variant:
	if _mode != "q" or not _mine() or bool(_s.get("done", true)):
		return null
	var d: Dictionary = dbg.get("q", {})
	var t := float(player.air._t)
	var win: Array = _s["win"]
	if t < float(win[0]) or t > float(win[1]):
		d["skip"] = "window"
		return null
	if bool(info.get("chip", false)):
		d["skip"] = "chip"
		return null
	if int(info.get("sum", 0)) != 0 or (IDS.ok(src) and (src as Node).is_in_group("combat_foes")):
		d["skip"] = "summon"
		return null
	_s["done"] = true
	if bool(info.get("brk", false)):
		d["brk"] = int(d.get("brk", 0)) + 1      # 破防的一下：架势被破，照常挨打
		return null
	return _q_counter(src)


func _q_counter(src: Variant) -> Dictionary:
	var air: Variant = player.air
	var d: Dictionary = dbg.get("q", {})
	var me: Vector3 = player.center()
	air._iframe = maxf(float(air._iframe), IDS.Q_IFRAME)
	var near := IDS.ok(src) and src is Node3D and Proj.alive(src)
	var sc := me
	if near:
		sc = Proj.aim_of(src)
		near = sc.distance_to(me) <= IDS.Q_FAR
	var spot := Vector3.INF
	if near:
		var away := Vector3(sc.x - me.x, 0.0, sc.z - me.z)
		if away.length_squared() > 0.0001:
			away = away.normalized()
		else:
			away = air._fwd()
		spot = air.safe_spot(sc, sc + away * (float(air._gap(src, sc + away * 10.0)) + 0.3) - Vector3(0.0, float(air.BODY_Y), 0.0))
	if not spot.is_finite():
		# 太远的远程 / 身后没地方落：只无效化
		var fd := sc - me
		_fx(IDS.FX_Q_COUNTER, me, fd, IDS.roll(1, 0, _aw))
		d["null"] = int(d.get("null", 0)) + 1
		return {"res": 2}
	var r: Variant = kit.ask("blink", "leave_shade", [null])      # 原地留一个雷影
	d["shade"] = r
	d["shade_asks"] = int(d.get("shade_asks", 0)) + 1
	if bool(player.is_dashing()):
		player.stop_dash()
	var off := _off()
	_warp(spot, sc - (spot + off))
	air.target = src
	if bool(air._pvp(src)):
		player.melee.combat_event.emit("air_protect", {"t": IDS.Q_IFRAME})      # 真人对打：告诉对面这一会儿打不到
	if (src as Object).has_method("on_vanished"):
		(src as Object).call("on_vanished")
	Combat.clear_hitstop()
	IDS.call_on(air.rig, "play", [IDS.SEQ_Q_CTR])
	air._t = float(_s["stance"])      # 架势到此为止：下一帧起就是收招
	_s["moved"] = true
	_s["closed"] = true
	var now_c: Vector3 = player.center()
	kit.fx_send(IDS.FX_Q_STANCE, now_c, Vector3.UP, IDS.roll(1, 0, _aw))
	_fx(IDS.FX_Q_COUNTER, now_c, sc - now_c, IDS.roll(0, 0, _aw))
	_jobs.append({"k": "qc", "t": IDS.Q_CTR_AT, "real": false, "src": weakref(src)})
	if not bool(_s["volley"]):
		_s["volley"] = true
		kit.volley(src, sc)
	_cam_blink = IDS.BLINK_CAM_T
	d["ctr"] = int(d.get("ctr", 0)) + 1
	d["spot"] = now_c
	return {"res": 2}


## 闪到身后的反手一下（轻击 + 麻痹）：人被打断了 / 对方已经跑远就不出
func _q_ctr_hit(j: Dictionary) -> void:
	var d: Dictionary = dbg.get("q", {})
	var src: Variant = _ref(j.get("src"))
	if _mode != "q" or not _mine() or src == null or not Proj.alive(src):
		d["ctr_hit"] = -1
		return
	var me: Vector3 = player.center()
	var sc := Proj.aim_of(src)
	if sc.distance_to(me) > IDS.Q_CTR_REACH + Proj.body_r(src):
		d["ctr_hit"] = -1
		return
	var info: Dictionary = (IDS.HIT["q_ctr"] as Dictionary).duplicate(true)
	var res := int(kit.hit(src, info))
	d["ctr_hit"] = res
	if res >= 0:
		_shake(IDS.Q_TRAUMA)


# ================================================================ R 雷霆万钧

func _cast_r() -> bool:
	var air: Variant = player.air
	if not bool(air.kit_move(IDS.MV_R, air.pick_target(), false, true)):
		return false
	_begin("r", IDS.MV_R, false)
	var tg: Variant = _target()
	var c0: Vector3 = player.center()
	var p := c0
	if tg != null:
		p = Proj.aim_of(tg)
	else:
		var aim: Dictionary = kit.target_or_aim({"range": IDS.R_RANGE})
		p = aim["point"]
	var flat := Vector3(p.x - c0.x, 0.0, p.z - c0.z)
	if flat.length() > IDS.R_RANGE:
		flat = flat.normalized() * IDS.R_RANGE
	var fwd: Vector3 = air._fwd()
	if flat.length() > 0.1:
		fwd = flat.normalized()
	# 落点 = 按下这一刻锁的地面点（目标之后怎么动都不跟）
	var land := Vector3(c0.x + flat.x, 0.0, c0.z + flat.z)
	land.y = float(kit.floor_y(land))
	var p0: Vector3 = player.global_position
	_s = {"land": land, "p0": p0, "p1": p0 + Vector3.UP * IDS.R_RISE - fwd * IDS.R_BACK, "rose": false, "held": false, "thrown": false, "node": null, "tg": _wr(tg)}
	dbg["r"] = {"land": land, "p0": p0, "top": p0, "t0": float(kit.now()), "t_throw": -1.0, "t_impact": -1.0, "hit": -1, "rod": -2}
	_face(fwd)
	return true


func _tick_r(dt: float) -> void:
	var air: Variant = player.air
	var t := float(air._t)
	if not bool(_s["rose"]):
		# 后跃升高：位置按招式时间走（24 帧和 60 帧升到同一个地方），速度交给招式位移
		var k := clampf(t / IDS.R_RISE_T, 0.0, 1.0)
		var want := (_s["p0"] as Vector3).lerp(_s["p1"], 1.0 - (1.0 - k) * (1.0 - k))
		var now_p: Vector3 = player.global_position
		if dt > 0.0001:
			air.drive_vel = (want - now_p) / dt
		if k >= 1.0:
			_s["rose"] = true
	elif not bool(_s["held"]):
		_s["held"] = true
		var c: Vector3 = player.center()
		if dbg.has("r"):
			(dbg["r"] as Dictionary)["top"] = player.global_position
		var n: Variant = IDS.soft("spear", "make", [kit.fx_root(), IDS.R_SPEAR, false])
		if IDS.ok(n):
			_s["node"] = weakref(n)
			IDS.call_on(n, "hover", [player, Vector3(0.0, _off().y + IDS.R_SPEAR_UP, 0.0)])
		kit.vfx("gather", [kit.fx_root(), c + Vector3.UP * IDS.R_SPEAR_UP, IDS.R_GATHER_R, IDS.R_HOLD, false])
	if not bool(_s["thrown"]) and t >= IDS.R_HIT:
		_r_throw()


## 掷出（lz48_r 的 hit）：预警圈落在锁定的落点上，R_WARN 秒后砸到。从这一刻起和人没关系了
func _r_throw() -> void:
	if _mode != "r" or bool(_s.get("thrown", false)):
		return
	_s["thrown"] = true
	var land: Vector3 = _s["land"]
	var c: Vector3 = player.center()
	var from := c + Vector3.UP * IDS.R_SPEAR_UP
	_fx(IDS.FX_R_THROW, from, land - from, IDS.roll(0, int(round(IDS.R_WARN * 100.0)), false))
	var n: Variant = _ref(_s.get("node"))
	if n == null:
		n = IDS.soft("spear", "make", [kit.fx_root(), IDS.R_SPEAR, false])
	IDS.call_on(n, "fly", [from, land, from.distance_to(land) / IDS.R_WARN, Callable()])
	kit.volley(_ref(_s.get("tg")), land)
	_jobs.append({"k": "r", "t": IDS.R_WARN, "real": true, "land": land, "node": _wr(n)})
	if dbg.has("r"):
		(dbg["r"] as Dictionary)["t_throw"] = float(kit.now())


## 砸地：判定是立在圈上的圆柱（对手读的是地上的圈）；成坑；巨矛留成雷桩
func _r_impact(j: Dictionary) -> void:
	var land: Vector3 = j["land"]
	var n_hit := 0
	for e: Variant in kit.foes():
		var p := Proj.aim_of(e)
		var dy := p.y - land.y
		if dy < -IDS.R_COL_DOWN or dy > IDS.R_COL_H:
			continue
		var out := Vector3(p.x - land.x, 0.0, p.z - land.z)
		if out.length() > IDS.R_WARN_R + Proj.body_r(e):
			continue
		var info: Dictionary = (IDS.HIT["r"] as Dictionary).duplicate()
		out = out.normalized() if out.length() > 0.05 else Vector3.ZERO
		info["dir"] = (out * IDS.R_DIR_OUT + Vector3.UP).normalized()
		if int(kit.hit(e, info)) >= 0:
			n_hit += 1
	kit.blast(land, IDS.R_BLAST, IDS.R_BLAST_POW)
	var rod_p := Vector3(land.x, float(kit.floor_y(land)), land.z)
	var rod := int(kit.add_rod(rod_p, IDS.R_SPEAR, IDS.R_ROD_LIFE))
	_fx(IDS.FX_R_IMPACT, rod_p, Vector3.UP, IDS.roll(0, int(round(IDS.R_WARN_R * 10.0)), false))
	kit.post("pulse", [rod_p, 1.0, {}])
	_shake(IDS.R_TRAUMA)
	if n_hit > 0:
		Combat.hitstop(IDS.R_STOP)
	_r_free(j.get("node"))
	if dbg.has("r"):
		var d: Dictionary = dbg["r"]
		d["t_impact"] = float(kit.now())
		d["hit"] = n_hit
		d["rod"] = rod


## 收掉巨矛的画面节点（判定和雷桩都不靠它）
static func _r_free(w: Variant) -> void:
	var n: Variant = _ref(w)
	if n == null:
		return
	if (n as Object).has_method("pop"):
		(n as Object).call("pop")
	else:
		(n as Node).queue_free()


# ================================================================ 画面（本机和远端同一个画法；只软调用）

static func _rad(val: int, fb: float) -> float:
	return float(val) / 10.0 if val > 0 else fb


## 按画面号画（parent = 挂在哪；local = 本机：巨矛节点自己管，这里不再建）。返回认不认这个号
static func draw(parent: Variant, off: int, pos: Vector3, dir: Vector3, roll: float, local := false) -> bool:
	var r := IDS.unroll(roll)
	var sub := int(r["sub"])
	var val := int(r["val"])
	var aw_on := bool(r["aw"])
	var known := off == IDS.FX_PLACE or (off >= IDS.FX_E_MARK and off <= IDS.FX_R_IMPACT)
	if not known:
		return false
	if not IDS.ok(parent) or not pos.is_finite() or not dir.is_finite():
		return true
	var ln := dir.length()
	match off:
		IDS.FX_E_MARK:
			IDS.soft("vfx", "warn", [parent, pos, _rad(val, IDS.E_R), IDS.E_WARN, aw_on])
		IDS.FX_E_STRIKE:
			if sub == IDS.E_WALL:
				if ln > 0.2:
					IDS.soft("vfx", "bolt", [parent, pos, pos + dir, aw_on, {}])
					IDS.soft("vfx", "afterglow", [parent, pos, pos + dir, aw_on, IDS.AE_WALL_T])
					var up := Vector3.UP * (IDS.AE_WALL_UP * 0.6)
					IDS.soft("vfx", "afterglow", [parent, pos + up, pos + dir + up, aw_on, IDS.AE_WALL_T])
			else:
				IDS.soft("vfx", "strike", [parent, pos, _rad(val, IDS.E_R), aw_on, {"big": sub == IDS.E_MAIN}])
		IDS.FX_Z_HOP:
			if sub == IDS.Z_HOP_MARK:
				if ln > 0.2:
					for i in IDS.AZ_N:
						IDS.soft("vfx", "warn", [parent, pos + dir.rotated(Vector3.UP, TAU * float(i) / float(IDS.AZ_N)), IDS.AZ_MARK_R, IDS.AZ_LEAD, aw_on])
			elif ln > 0.05:
				IDS.soft("vfx", "afterglow", [parent, pos, pos + dir, aw_on, IDS.AZ_MARK_T if (aw_on and sub >= 1) else 0.3])
				IDS.soft("vfx", "flare", [pos + dir, 0.6, aw_on, 0.1])
		IDS.FX_Z_END:
			if sub == IDS.Z_END_AW:
				IDS.soft("vfx", "flare", [pos, 0.8, aw_on, 0.12])
				if ln > 0.05:
					IDS.soft("vfx", "afterglow", [parent, pos + dir, pos, aw_on, 0.3])
			elif ln > 0.05:
				IDS.soft("vfx", "streaks", [parent, pos, dir / ln, ln, aw_on, 0.25])
				IDS.soft("vfx", "impact", [parent, pos + dir, -dir / ln, 1.0, aw_on, {}])
		IDS.FX_Q_STANCE:
			if sub == 0:
				IDS.soft("vfx", "gather", [parent, pos, IDS.Q_SELF_R, IDS.Q_SELF_AT, aw_on])
		IDS.FX_Q_SELF:
			IDS.soft("vfx", "strike", [parent, pos, _rad(val, IDS.Q_SELF_R), aw_on, {"big": true}])
		IDS.FX_Q_COUNTER:
			if sub == 0:
				IDS.soft("vfx", "flare", [pos, 0.8, aw_on, 0.1])
				if ln > 0.05:
					IDS.soft("vfx", "streaks", [parent, pos, dir / ln, ln, aw_on, 0.2])
			else:
				IDS.soft("vfx", "flare", [pos, 1.0, aw_on, 0.12])
				IDS.soft("vfx", "ring", [parent, pos, Vector3.UP, IDS.Q_NULL_RING, aw_on])
		IDS.FX_R_THROW:
			var sec := float(val) / 100.0 if val > 0 else IDS.R_WARN
			IDS.soft("vfx", "warn", [parent, pos + dir, IDS.R_WARN_R, sec, aw_on])
			if not local and ln > 0.5:
				var sp: Variant = IDS.soft("spear", "make", [parent, IDS.R_SPEAR, aw_on])
				if IDS.ok(sp) and sp is Node3D:
					var n := sp as Node3D
					n.add_to_group(IDS.REMOTE_GROUP)
					n.global_position = pos
					IDS.call_on(n, "fly", [pos, pos + dir, ln / sec, Callable()])
					var tw := n.create_tween()
					tw.tween_interval(sec + 0.05)
					tw.tween_callback(n.queue_free)
		IDS.FX_R_IMPACT:
			var rr := _rad(val, IDS.R_WARN_R)
			IDS.soft("vfx", "strike", [parent, pos, rr, aw_on, {"big": true}])
			IDS.soft("vfx", "impact", [parent, pos, Vector3.UP, 3.0, aw_on, {}])
			IDS.soft("vfx", "smoke", [parent, pos, rr * 0.8, aw_on, {}])
		IDS.FX_PLACE:
			IDS.soft("vfx", "ring", [parent, pos, Vector3.UP, maxf(float(val), 1.0), aw_on])      # 占位圈：lz_final 的占位终结还在发
	return true


static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	return draw(Vfx.root, off, pos, dir, roll, false)


static func warm_nodes() -> Array:
	return []

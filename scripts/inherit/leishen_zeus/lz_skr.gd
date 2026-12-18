extends RefCounted
## 雷神宙斯 · 四招（2026-12-14 全远程重构，DESIGN_v3_ranged.md；顶替 lz_skills.gd，在 lz_ids.SCRIPTS 里换的 "skills"）。
## 负责人：「所有技能我希望都是远程式的……技能招式要炫酷，有大面积 aoe 伤害，多段式技能」。
##   E 雷门 · 连珠：头顶后方开一道雷门，八支雷矢连珠射向目标（末支是重矢，落点爆一圈）；门立在原地，人放完就能动。觉醒 = 三道门十五支。
##   Z 雷遁 · 散华：脚下炸一圈把贴身的人震开 → 往后翻出去（推摇杆 = 往摇杆方向）→ 半空甩出七支成扇的雷矢，各自落点爆一圈。觉醒 = 九支 + 落点再炸一遍。
##   Q 天雷阵：目标脚下亮一个雷圈、天上一枚雷印，圈里连落七道天雷（追着圈里的人劈，先亮预告），最后圈心一道大的。场上的雷桩各引一道。觉醒 = 更大的圈、十二道、三道收尾。
##   R 万矛 · 神罚：身后凝出十支雷矛成翼 → 齐射成弧线落进目标区 → 天上一杆巨矛砸下来，落点立一根雷桩。（觉醒 R 还是 lz_final 的神王裁决）
## 雷矢的飞行和判定借 lz_m1r 持有的那个 lz_shots（kit.ask("m1", "shots_ref")）；画面全在 lz_rfx（蓄力飞矛那一套 NovaComic）。
## 已经出手的东西（门里的连珠、圈里的天雷、落下来的巨矛）记在 _jobs，人挨打 / 换招都照走；只有传承结束 clear() 才收。
## 自检：dbg[招] = 各自的计数。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Rfx := preload("res://scripts/inherit/leishen_zeus/lz_rfx.gd")
const G := preload("res://scripts/inherit/leishen_zeus/lz_grand.gd")

const DT_MAX := 0.05
const CENTER := Vector3(0.0, 0.95, 0.0)      # player.center() − global_position
const GROUND_SNAP := 1.7         # 落点离地不到这么高：贴到地面上
const Q_GROUND := 6.0            # 天雷阵：目标离地不到这么高，圈铺在地上；再高就铺在他脚下那一层
const Q_FREE := 14.0             # 没有目标时圈放在准星方向多远
const Z_HOLD_AFTER := 0.1        # 雷遁翻完之后镜头再钉这么久才放开（真实秒）
const Z_SIDE_MIX := Vector2(0.5, 0.87)      # 没推摇杆时往哪翻：x = 背离目标的成分，y = 往左的成分（主要是横着翻：正对镜头往后翻会一头撞到镜头上）
const Z_CAM_NEAR := 1.4          # 镜头钉着的时候，人朝镜头这边过来超过这么多米 / 横着出去超过 Z_CAM_WIDE 米：锚点跟上超出的那一截
const Z_CAM_WIDE := 3.2
const SPEAR_AIR := 14.0          # 巨矛：目标离地超过这么高就在半空炸，不追到地面
const SPEAR_BACK := -5.0          # 巨矛从目标后上方斜着下来：起点往放招的人这边偏多远
const R_FREE := 14.0             # 没有目标时矛雨落在前方多远

var kit: Variant = null
var player: Variant = null
var dbg := {}

var _mode := ""                  # "e" "z" "q" "r"
var _id := ""
var _aw := false
var _s := {}
var _jobs: Array = []            # {"k": 种类, "t": 还有多久（招式时钟）, …}
var _mdt := 0.0
var _cam_tail := 0
var _anchor: Variant = null      # 雷遁钉镜头用的锚点
var _anchor_t := 0.0             # 还钉多久（真实秒）
var _gates := {}                 # 还开着的雷门：{left, age, aw, n, fwd, nodes, tg}
var _e2_want := 0.0             # 神罚炮的按键缓冲（秒）
var _wide := 0.0                 # 天雷阵 / 万矛还在放：镜头轻轻拉远一点（真实秒）
var _wide_cam := {}


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p


# ================================================================ 生命周期

func begin() -> void:
	clear()
	dbg = {}


## 挨打 / 被抓 / 倒地 / 死：手上这一招收掉（没放完的矛翼散了）；已经出手的照走
func cancel() -> void:
	if _mode != "":
		_drop()


func clear() -> void:
	if _mode == "r":
		Rfx.wing_end(_wing())
	_jobs.clear()
	_gates_close()
	_mode = ""
	_id = ""
	_s = {}
	_cam_tail = 0
	_anchor_t = 0.0
	_wide = 0.0
	if IDS.ok(_anchor):
		(_anchor as Node).queue_free()
	_anchor = null


# ================================================================ 小工具

func _mine() -> bool:
	if _mode == "":
		return false
	var a: Variant = player.air
	return int(a.state) == int(a.A.ATTACK) and str(a.move_id) == _id


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _ref(w: Variant) -> Node3D:
	if not (w is WeakRef):
		return null
	var o: Variant = (w as WeakRef).get_ref()
	if IDS.ok(o) and o is Node3D and Proj.alive(o):
		return o as Node3D
	return null


static func _wr(o: Variant) -> WeakRef:
	return weakref(o) if IDS.ok(o) else null


func _shots() -> Variant:
	return kit.ask("m1", "shots_ref", [])


## 自动索敌：和普攻同一套（锁定的 / 准星宽锥里的 / 身边最近的）
func _pick(rng: float, from: Variant = null) -> Node3D:
	var r: Variant = kit.ask("m1", "pick", [rng, from])
	if IDS.ok(r) and r is Node3D and Proj.alive(r):
		return r as Node3D
	return null


func _fwd() -> Vector3:
	var f: Vector3 = player.air._fwd()
	return f


func _face(dir: Vector3) -> void:
	var f := _flat(dir)
	if f.length_squared() < 0.0004:
		return
	var a: Variant = player.air
	a.face_yaw = atan2(-f.x, -f.z)
	a.has_face = true


func _hand() -> Vector3:
	var c: Vector3 = player.center()
	var rig: Variant = player.air.rig
	if rig != null:
		var hp: Vector3 = rig.hand_pos()
		if hp.is_finite() and hp.distance_to(c) < 3.0:
			return hp
	return c + _fwd() * 0.7 + Vector3.UP * 0.35


## 顺着准星的方向 / 落点
func _free_aim(from: Vector3, rng: float) -> Dictionary:
	var ta: Dictionary = kit.target_or_aim({"from": from, "lock": false, "no_snap": true, "range": rng})
	var d: Vector3 = ta["dir"] if ta.get("dir") is Vector3 else _fwd()
	d = d.normalized() if d.length_squared() > 0.0001 else _fwd()
	var p: Vector3 = ta["point"] if ta.get("point") is Vector3 else from + d * rng
	return {"dir": d, "point": p}


## 落点贴地：离地不到 GROUND_SNAP 就落到地面上
func _snap_ground(p: Vector3) -> Vector3:
	var fy := float(kit.floor_y(p))
	if p.y - fy < GROUND_SNAP:
		p.y = fy
	return p


func _near_k(p: Vector3) -> float:
	var c: Vector3 = player.center()
	return clampf(1.0 - (p.distance_to(c) - 12.0) / 30.0, 0.0, 1.0)


func _shake(v: float, at: Vector3) -> void:
	if player.cam != null and v > 0.0:
		player.cam.add_trauma(v * _near_k(at))


## 线段 a → b 周围 r 米内的敌方各打一下，过一张「同一个人最多几下」的小账。返回打中几个
func _area_cap(a: Vector3, b: Vector3, r: float, hit_key: String, caps: Dictionary, cap: int) -> int:
	var got := 0
	var mid := (a + b) * 0.5
	for e: Variant in kit.seg_targets(a, b, r):
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if int(caps.get(id, 0)) >= cap:
			continue
		var info: Dictionary = (IDS.RHIT[hit_key] as Dictionary).duplicate()
		if not (info.get("dir") is Vector3):
			var dv := Proj.aim_of(e as Node3D) - Vector3(mid.x, Proj.aim_of(e as Node3D).y, mid.z)
			info["dir"] = dv.normalized() if dv.length_squared() > 0.01 else Vector3.UP
		if int(kit.hit(e, info)) >= 0:
			caps[id] = int(caps.get(id, 0)) + 1
			got += 1
	return got


## 从 a 到 b 的路上有没有墙：有 = 停在墙前 0.5 米，没有 = b（a b 都是身体中心；同老普攻的 _clip）
func _clip(a: Vector3, b: Vector3) -> Vector3:
	var d := b - a
	var ln := d.length()
	if ln < 0.05:
		return b
	d /= ln
	var to := b
	var lv: Vector3 = player.solid_hit(a, to, 0.4)
	if lv.is_finite():
		to = lv - d * 0.5
	var w3: Variant = player.get_world_3d()
	if w3 != null:
		var q := PhysicsRayQueryParameters3D.create(a, to + d * 0.4, int(player.collision_mask))
		q.exclude = [player.get_rid()]
		var hit: Dictionary = w3.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hc: Variant = hit.get("collider")
			if not (hc is Node and ((hc as Node).is_in_group("combatants") or (hc as Node).is_in_group("remote_players") or (hc as Node).is_in_group("enemies"))):
				to = (hit["position"] as Vector3) - d * 0.5
	if (to - a).dot(d) < 0.0:
		return a
	return to


func _begin(mode: String, id: String, aw_on: bool) -> void:
	if _mode != "":
		_drop()
	_mode = mode
	_id = id
	_aw = aw_on
	_s = {}
	_cam_tail = 0


## 手上这一招到此为止（收完 / 被顶掉 / 被打断）
func _drop() -> void:
	var m := _mode
	_mode = ""
	if m == "r" and not bool(_s.get("done", false)):
		# 齐射没放完：剩下的矛翼散了（放出去的照落；巨矛不来了）
		Rfx.wing_end(_wing())
		var c: Vector3 = _s.get("c", player.center())
		kit.fx_send(IDS.FX_R_THROW, c, _s.get("fwd", Vector3.FORWARD), IDS.roll(1, 0, _aw))
		(dbg["r"] as Dictionary)["broken"] = true
	if m == "z":
		_anchor_t = minf(_anchor_t, Z_HOLD_AFTER)
	if m == "z" or m == "q" or m == "r":
		_cam_tail = IDS.CAM_BACK_FRAMES
	_s = {}


func _wing() -> Variant:
	var w: Variant = _s.get("wing")
	return (w as WeakRef).get_ref() if w is WeakRef else null


## 不可取消段：雷遁翻身到甩出雷矢之前 / 万矛齐射放完之前，别的招（技能 / 攻）都不接
func _committed() -> bool:
	if not _mine():
		return false
	match _mode:
		"z":
			return not bool(_s.get("thrown", false))
		"r":
			return not bool(_s.get("done", false))
	return false


# ================================================================ kit 的钩子

func tick(dt: float, rdt: float) -> void:
	_mdt = minf(dt, DT_MAX) * float(Combat.time_scale())
	_run_jobs()
	_tick_gates(_mdt)
	_hold_buffer(rdt)
	if _wide > 0.0:
		_wide = maxf(_wide - rdt, 0.0)
	if _mode != "z" and _anchor_t > 0.0:
		_anchor_t = maxf(_anchor_t - rdt, 0.0)
	if _mode == "":
		if _cam_tail > 0:
			_cam_tail -= 1
		return
	if not _mine():
		_drop()
		return
	_tick_clock()
	var a: Variant = player.air
	match _mode:
		"e":
			if not bool(_s.get("opened", false)) and bool(a._hit_done):
				_e_open()
		"e2":
			if not bool(_s.get("opened", false)) and bool(a._hit_done):
				_e2_open()
		"z":
			_tick_z(dt, rdt)
		"q":
			if not bool(_s.get("opened", false)) and bool(a._hit_done):
				_q_open()
		"r":
			_tick_r()


## 招式时钟补到 min(dt, DT_MAX)（同 lz_m1r：24 帧下出手和收招不慢）
func _tick_clock() -> void:
	var a: Variant = player.air
	if float(a._open_hold) > 0.0:
		return
	var extra: float = _mdt - float(kit.cdt())
	if extra > 0.000001:
		a._t = float(a._t) + extra
		a.rig.update(extra)


## i = 0 E / 1 Z / 2 Q / 3 R。true = 出手了（kit 记冷却）；false = 进 0.3 秒缓冲。觉醒 R 归 lz_final
func cast(i: int, aw_on: bool) -> bool:
	if i < 0 or i > 3 or (i == 3 and aw_on) or _committed():
		return false
	match i:
		0:
			return _cast_e(aw_on)
		1:
			return _cast_z(aw_on)
		2:
			return _cast_q(aw_on)
	return _cast_r()


## 按键先过这里（kit.press 在看冷却之前问）：雷门还开着时再按一次 E = 神罚炮（不看 E 的冷却）
func press(i: int) -> bool:
	if i != 0 or not gate_ready():
		return false
	if not _try_e2():
		_e2_want = 0.45      # 普攻起手里按的：记着，出手那一刻接上
	return true


func _try_e2() -> bool:
	var a: Variant = player.air
	if not gate_ready() or _committed() or (int(a.state) == int(a.A.ATTACK) and not bool(a._hit_done)):
		return false
	return _cast_e2()


## 技能缓冲：按下的那一刻普攻还在起手（判定点之前）就先别让它过期 —— 命中多、顿帧多，起手按战斗时钟会被拉长，缓冲却按真实时间走，会把这一下吞掉
func _hold_buffer(rdt: float) -> void:
	var a: Variant = player.air
	var windup := int(a.state) == int(a.A.ATTACK) and not bool(a._hit_done)
	if windup and int(kit._buf_i) >= 0:
		kit._buf_t = maxf(float(kit._buf_t), 0.15)
	if _e2_want > 0.0:
		if not windup:
			_e2_want -= rdt
		if gate_ready() and _try_e2():
			_e2_want = 0.0
		elif not gate_ready():
			_e2_want = 0.0


## 雷门开着、够久了：再按 E 能放炮
func gate_ready() -> bool:
	return not _gates.is_empty() and float(_gates["age"]) >= IDS.HX_E2_AFTER


func touch_text(i: int) -> String:
	return "炮" if i == 0 and gate_ready() else ""


func _host() -> Variant:
	return kit.ask("m1", "host_ref", [])


func _title(i: int, aw: bool, text := "") -> void:
	var c: Vector3 = player.center()
	var s := text if text != "" else str(kit.skill_name(i))
	# 写在主角左上方，别压在目标和雷印上
	var right := _flat(_fwd()).cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.001 else Vector3.RIGHT
	Rfx.later(0.04, func() -> void: G.title(c - right * 4.6 + Vector3.UP * 2.6, s.replace(" ", ""), 1.1, 1.0, aw))


func on_fx(_tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase != "hit" or id != _id:
		return
	match _mode:
		"e":
			if not bool(_s.get("opened", false)):
				_e_open()
		"e2":
			if not bool(_s.get("opened", false)):
				_e2_open()
		"q":
			if not bool(_s.get("opened", false)):
				_q_open()
		"z":
			if not bool(_s.get("nova", false)):
				_z_nova()


func locked_attack() -> bool:
	return _committed()


func locked_blink() -> bool:
	return _mode == "z" and _committed()


## 不可取消段里按「攻」：吞掉（skills 排在 m1 前面被问）
func m1_press() -> bool:
	return _committed()


func cam() -> Dictionary:
	if _anchor_t > 0.0 and IDS.ok(_anchor):
		var d: Dictionary = IDS.RZ_CAM.duplicate()
		d["follow"] = _anchor
		return d
	if _wide > 0.0 and not _wide_cam.is_empty():
		return _wide_cam
	if _cam_tail > 0:
		return IDS.CAM_BACK
	return {}


func _run_jobs() -> void:
	if _jobs.is_empty() or _mdt <= 0.0:
		return
	var due: Array = []
	var i := 0
	while i < _jobs.size():
		var j: Dictionary = _jobs[i]
		j["t"] = float(j["t"]) - _mdt
		if float(j["t"]) <= 0.0:
			due.append(j)
			_jobs.remove_at(i)
		else:
			i += 1
	for j: Dictionary in due:
		match str(j["k"]):
			"e":
				_e_shot(j)
			"e2f":
				_e2_fire(j)
			"e2t":
				_e2_tick(j)
			"e2e":
				_e2_end(j)
			"echo":
				_z_echo(j)
			"call":
				_z_call(j)
			"grove":
				_r_grove(j)
			"qm":
				_q_mark(j)
			"qs":
				_q_strike(j)
			"qf":
				_q_final(j)
			"spear":
				_r_spear(j)
			"impact":
				_r_impact(j)


# ================================================================ E 雷门 · 连珠

func _cast_e(aw_on: bool) -> bool:
	var a: Variant = player.air
	var id := str(IDS.MVR[0][1 if aw_on else 0])
	var tg := _pick(IDS.RE_RANGE)
	if not bool(a.kit_move(id, tg, false, false)):
		return false
	_begin("e", id, aw_on)
	kit.ask("m1", "stance", [IDS.RN_CAM_KEEP])
	_s = {"tg": _wr(tg), "opened": false}
	var c: Vector3 = player.center()
	_face(Proj.aim_of(tg) - c if tg != null else _free_aim(c, IDS.RE_RANGE)["dir"])
	dbg["e"] = {"gates": 0, "shots": 0, "last": 0, "t0": float(kit.now()), "t_open": -1.0, "t_first": -1.0, "aw": aw_on}
	return true


func _e_open() -> void:
	_s["opened"] = true
	var aw := _aw
	var c: Vector3 = player.center()
	var tg := _ref(_s.get("tg"))
	var fwd := _flat(Proj.aim_of(tg) - c) if tg != null else _flat(_fwd())
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var n_g: int = IDS.HX_GATES_AW if aw else IDS.HX_GATES
	var total: int = IDS.RAE_N if aw else IDS.RE_N
	var gap: float = IDS.RAE_GAP if aw else IDS.RE_GAP
	var hold := IDS.RE_FIRST + gap * float(total) + 0.3
	_gates_close()
	var nodes: Array = []
	_gates = {"left": hold + IDS.HX_GATE_LIFE, "age": 0.0, "aw": aw, "n": n_g, "fwd": fwd, "nodes": nodes, "at": c}
	for g in n_g:
		var gp := _gate_pos(g)
		nodes.append(_wr(Rfx.gate(gp, fwd, _gate_size(g), 99.0, aw)))
		kit.fx_send(IDS.FX_E_MARK, gp, fwd, IDS.roll(0, int(hold * 10.0), aw))
	var key := str(_shots().group("e"))
	_jobs.append({"k": "e", "t": IDS.RE_FIRST, "i": 0, "n": total, "gap": gap, "ng": n_g, "dir": fwd, "tg": _s.get("tg"), "key": key, "aw": aw})
	Sfx.play("inh_leishen_zeus_sig", -2.0)
	kit.volley(tg, Proj.aim_of(tg) if tg != null else c + fwd * 14.0)
	var d: Dictionary = dbg["e"]
	d["gates"] = n_g
	d["t_open"] = float(kit.now())


## 门里射一支；没射完就把自己重新排进去
func _e_shot(j: Dictionary) -> void:
	var i := int(j["i"])
	var n := int(j["n"])
	var ng := int(j["ng"])
	if _gates.is_empty():
		return      # 门已经收去放炮了：剩下的不射
	var g := i % ng
	var gp := _gate_pos(g)
	var fwd: Vector3 = j["dir"]
	var aw := bool(j["aw"])
	var tg := _ref(j.get("tg"))
	if tg == null:
		tg = _pick(IDS.RE_RANGE, gp)      # 原来的人没了：换一个
		j["tg"] = _wr(tg)
	var from := Rfx.gate_point(gp, fwd, _gate_size(g), randf_range(-0.8, 0.8), randf_range(0.15, 0.7)) + fwd * 0.4
	var sh: Variant = _shots()
	var real: bool = sh.real_near(tg)
	var spd: float = IDS.RN_SPEED_REAL if real else IDS.RN_SPEED
	# 对真人：门里的雷矢带提前量（朝「飞到时他会在哪」射）—— 横着走躲不开连珠，要护体 / 闪现；普攻的雷矢不带
	var aim: Vector3 = from + fwd * 10.0
	if tg != null:
		aim = (sh.lead_point(tg, from, spd) as Vector3) if real else Proj.aim_of(tg)
	var dir := (aim - from).normalized() if tg != null else (_free_aim(from, IDS.RE_RANGE)["dir"] as Vector3)
	# 出门时散开一点，飞出去再拐回来
	dir = (dir + Vector3(randf_range(-0.09, 0.09), randf_range(-0.03, 0.08), randf_range(-0.09, 0.09))).normalized()
	var last := i >= n - ng
	var o := {"from": from, "dir": dir, "target": tg, "speed": spd, "turn": IDS.RN_TURN_REAL if real else IDS.RN_TURN,
			"turn_max": IDS.RN_TURN_MAX_REAL if real else 0.0, "lead": real, "range": IDS.RE_RANGE, "key": str(j["key"]), "cap": n, "aw": aw, "tag": "e", "hit": "ae" if aw else "e"}
	if last:
		var lk := "ae_last" if aw else "e_last"
		o["heavy"] = true
		o["size"] = 1.6
		o["r"] = IDS.RN_HEAVY_R
		o["r_real"] = IDS.RN_HEAVY_R_REAL
		o["burst_only"] = true
		o["burst"] = {"r": IDS.RE_LAST_R, "hit": lk, "key": "%sL%d" % [str(j["key"]), g], "cap": 1, "fx": IDS.RB_LAND, "stop": 0.05, "trauma": 0.22}
	sh.fire(o)
	Rfx.muzzle(from, dir, 1 if last else 0, aw)
	kit.fx_send(IDS.FX_RUSH, from, dir, IDS.roll(1 if last else 0, 0, aw))
	Sfx.play("swing_heavy" if last else "swing", -8.0, (1.1 if last else 1.35) + 0.03 * float(i))
	var d: Dictionary = dbg.get("e", {})
	d["shots"] = int(d.get("shots", 0)) + 1
	if last:
		d["last"] = int(d.get("last", 0)) + 1
	if float(d.get("t_first", -1.0)) < 0.0:
		d["t_first"] = float(kit.now())
	if i + 1 < n:
		j["i"] = i + 1
		j["t"] = float(j["t"]) + float(j["gap"])
		_jobs.append(j)


# ---------------------------------------------------------------- 雷门常驻：跟着人走，普攻时一起射；再按 E 收成神罚炮

func _gate_size(g: int) -> float:
	var n := int(_gates.get("n", 3))
	return IDS.RE_SIZE * (1.0 - 0.14 * absf(float(g) - float(n - 1) * 0.5))


## 第 g 道门现在该在哪：身后一道拱，正中的最高
func _gate_pos(g: int) -> Vector3:
	var n := int(_gates["n"])
	var fwd: Vector3 = _gates["fwd"]
	var c: Vector3 = _gates["at"]
	var k := float(g) - float(n - 1) * 0.5
	var right := fwd.cross(Vector3.UP).normalized()
	return c - fwd * (IDS.RE_BACK + 0.35 * absf(k)) + Vector3.UP * (IDS.RE_UP + 1.5 - 1.15 * absf(k)) + right * IDS.RAE_SIDE * k


func _tick_gates(dt: float) -> void:
	if _gates.is_empty():
		return
	_gates["left"] = float(_gates["left"]) - dt
	_gates["age"] = float(_gates["age"]) + dt
	if float(_gates["left"]) <= 0.0:
		_gates_close()
		return
	var c: Vector3 = player.center()
	_gates["at"] = (_gates["at"] as Vector3).lerp(c, clampf(dt * 7.0, 0.0, 1.0))
	var f := _flat(_fwd())
	if f.length_squared() > 0.01:
		_gates["fwd"] = (_gates["fwd"] as Vector3).slerp(f.normalized(), clampf(dt * 5.0, 0.0, 1.0)).normalized() if (_gates["fwd"] as Vector3).dot(f.normalized()) > -0.95 else f.normalized()
	var nodes: Array = _gates["nodes"]
	for g in nodes.size():
		var w: Variant = nodes[g]
		if w is WeakRef:
			G.sigil_at((w as WeakRef).get_ref(), _gate_pos(g) + Vector3.UP * 0.12 * sin(float(_gates["age"]) * 2.2 + float(g)), _gates["fwd"])


func _gates_close() -> void:
	if _gates.is_empty():
		return
	for w: Variant in _gates["nodes"]:
		if w is WeakRef:
			G.sigil_end((w as WeakRef).get_ref())
	_gates = {}


## 普攻出手：每道门跟着射一支（lz_m1r 每一段叫一次）
func gate_sync(t: Variant, aw: bool, _seg: int) -> int:
	if _gates.is_empty() or float(_gates["age"]) < 0.3:
		return 0
	var tg: Node3D = t as Node3D if IDS.ok(t) else _pick(IDS.RE_RANGE)
	var sh: Variant = _shots()
	var real: bool = sh.real_near(tg)
	var key := str(sh.group("sync"))
	var nodes: Array = _gates["nodes"]
	var fwd: Vector3 = _gates["fwd"]
	for g in nodes.size():
		var from := _gate_pos(g) + fwd * 0.4
		var dir: Vector3 = (Proj.aim_of(tg) - from).normalized() if tg != null else (_free_aim(from, IDS.RE_RANGE)["dir"] as Vector3)
		sh.fire({"from": from, "dir": dir, "target": tg, "speed": IDS.RN_SPEED_REAL if real else IDS.RN_SPEED, "turn": IDS.RN_TURN_REAL if real else IDS.RN_TURN,
				"turn_max": IDS.RN_TURN_MAX_REAL if real else 0.0, "range": IDS.RE_RANGE, "hit": "hx_sync", "key": key, "cap": 3, "tag": "sync", "aw": aw, "delay": 0.05 + 0.035 * float(g)})
		G.sigil_flash((nodes[g] as WeakRef).get_ref() if nodes[g] is WeakRef else null, 2.4)
	var d: Dictionary = dbg.get("e", {})
	d["sync"] = int(d.get("sync", 0)) + nodes.size()
	return nodes.size()


func _cast_e2() -> bool:
	var a: Variant = player.air
	var aw := bool(_gates["aw"])
	var id := str(IDS.MVR[0][1 if aw else 0])
	var tg := _pick(IDS.RE_RANGE)
	if not bool(a.kit_move(id, tg, false, false)):
		return false
	_begin("e2", id, aw)
	kit.ask("m1", "stance", [IDS.RN_CAM_KEEP])
	_s = {"tg": _wr(tg), "opened": false}
	var c: Vector3 = player.center()
	_face(Proj.aim_of(tg) - c if tg != null else _free_aim(c, IDS.RE_RANGE)["dir"])
	_title(0, aw, "神罚炮")
	dbg["e2"] = {"ticks": 0, "hits": 0, "end": 0, "t0": float(kit.now()), "t_fire": -1.0, "aw": aw}
	return true


## 门全收，雷印在身前叠成炮口
func _e2_open() -> void:
	_s["opened"] = true
	_gates_close()
	var c: Vector3 = player.center()
	var tg := _ref(_s.get("tg"))
	# 炮口悬在头顶上方：镜头在身后，从胸口平着打出去光柱整根被自己挡住
	var flat := _flat(_fwd())
	var fw := flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD
	var from := c + fw * 0.6 + Vector3.UP * IDS.HX_E2_UP
	var to_pt: Vector3 = Proj.aim_of(tg) if tg != null else c + (_free_aim(c, IDS.RE_RANGE)["dir"] as Vector3) * 16.0
	var dir := (to_pt - from).normalized()
	Rfx.cannon_charge(from, dir, _aw)
	kit.fx_send(IDS.FX_SPARE2, from, dir, IDS.roll(0, 0, _aw))
	_jobs.append({"k": "e2f", "t": IDS.HX_E2_CHARGE, "from": from, "dir": dir, "tg": _s.get("tg"), "aw": _aw, "real": bool(_shots().real_near(tg))})
	_wide = (IDS.HX_E2_CHARGE + IDS.HX_E2_T + 0.4) / maxf(Engine.time_scale, 0.05)
	_wide_cam = IDS.RR_CAM
	Sfx.play("fist_charge", -5.0, 1.2)


func _e2_fire(j: Dictionary) -> void:
	var from: Vector3 = j["from"]
	var dir: Vector3 = j["dir"]
	var aw := bool(j["aw"])
	var tg := _ref(j.get("tg"))
	if tg != null and not bool(j["real"]):
		dir = (Proj.aim_of(tg) - from).normalized()      # 打怪：开炮那一刻重新对一次；附近有真人：朝蓄力时定下的方向，走开就躲掉
	var to := from + dir * IDS.HX_E2_LEN
	var stop: Vector3 = _shots()._stop_between(from, to)
	if stop.is_finite() and from.distance_to(stop) > 2.0:
		to = stop
	var end := to
	if tg != null:
		# 收尾炸在他身上（炮柱照样穿过去打到底）
		var ap := Proj.aim_of(tg)
		var s := clampf((ap - from).dot(dir), 0.0, from.distance_to(to))
		if (from + dir * s).distance_to(ap) < IDS.HX_E2_R + 1.0:
			end = ap
	Rfx.cannon_fire(from, to, aw)
	kit.fx_send(IDS.FX_SPARE2, from, to - from, IDS.roll(1, 0, aw))
	var n := int(IDS.HX_E2_T / IDS.HX_E2_TICK)
	for i in n:
		_jobs.append({"k": "e2t", "t": 0.03 + IDS.HX_E2_TICK * float(i), "a": from, "b": to, "aw": aw})
	_jobs.append({"k": "e2e", "t": IDS.HX_E2_T, "p": end, "dir": dir, "aw": aw})
	if player.cam != null:
		player.cam.fov_punch(5.0)
		player.cam.add_trauma(0.35)
	kit.post("pulse", [from + dir * 4.0, 0.9, {"blur": 1.2, "chroma": 1.2, "veil": 0.5, "dur": 0.4, "aw": aw, "fresh": true}])
	var d: Dictionary = dbg.get("e2", {})
	d["t_fire"] = float(kit.now())


func _e2_tick(j: Dictionary) -> void:
	var got: Array = kit.sweep(j["a"], j["b"], IDS.HX_E2_R, (IDS.RHIT["hx_cannon"] as Dictionary).duplicate())
	if not got.is_empty():
		Combat.hitstop(0.02)
	if player.cam != null:
		player.cam.add_trauma(0.07)
	var d: Dictionary = dbg.get("e2", {})
	d["ticks"] = int(d.get("ticks", 0)) + 1
	d["hits"] = int(d.get("hits", 0)) + got.size()


func _e2_end(j: Dictionary) -> void:
	var p := _snap_ground(j["p"])
	var aw := bool(j["aw"])
	var dir: Vector3 = j["dir"]
	Rfx.cannon_end(p, dir, aw)
	kit.fx_send(IDS.FX_SPARE2, p, dir, IDS.roll(2, 0, aw))
	var got: Array = kit.area(p, IDS.HX_E2_END_R, (IDS.RHIT["hx_cannon_end"] as Dictionary).duplicate())
	Combat.hitstop(0.08)
	_shake(0.42, p)
	if absf(p.y - float(kit.floor_y(p))) < 0.5:
		kit.blast(p, 3.0, 1.0, dir)
	_host().resonate(p, IDS.HX_RES_RANGE, aw)
	(dbg.get("e2", {}) as Dictionary)["end"] = got.size()


# ================================================================ Z 雷遁 · 散华

func _cast_z(aw_on: bool) -> bool:
	var a: Variant = player.air
	var id := str(IDS.MVR[1][1 if aw_on else 0])
	var tg := _pick(IDS.RN_RANGE)
	if not bool(a.kit_move(id, tg, false, false)):
		return false
	_begin("z", id, aw_on)
	kit.ask("m1", "stance", [IDS.RN_CAM_KEEP])
	var c: Vector3 = player.center()
	var back := -_flat(_fwd())
	var sd: Vector3 = kit.stick_dir(true)
	if sd.length() > 0.3:
		back = _flat(sd)
	else:
		if tg != null and _flat(c - Proj.aim_of(tg)).length_squared() > 0.04:
			back = _flat(c - Proj.aim_of(tg))
		back = back.normalized() if back.length_squared() > 0.0001 else Vector3.BACK
		# 没推摇杆：斜着往左后方翻（左 = 背对着目标时的右手边的反面，也就是镜头在身后时的画面左边）
		var left := back.cross(Vector3.UP).normalized()
		back = back * Z_SIDE_MIX.x + left * Z_SIDE_MIX.y
	back = back.normalized() if back.length_squared() > 0.0001 else Vector3.BACK
	_face(Proj.aim_of(tg) - c if tg != null else -back)
	var p0: Vector3 = player.global_position
	_s = {"tg": _wr(tg), "p0": p0, "back": back, "nova": false, "landed": false, "thrown": false}
	_anchor_set(p0)
	dbg["z"] = {"nova": 0, "moved": 0.0, "darts": 0, "echo": 0, "t0": float(kit.now()), "t_throw": -1.0, "aw": aw_on}
	return true


## 钉镜头的锚点放到 feet（脚底坐标；镜头自己加身高）
func _anchor_set(feet: Vector3) -> void:
	if not IDS.ok(_anchor):
		var n := Node3D.new()
		n.name = "LzZAnchor"
		n.top_level = true
		(kit as Node).add_child(n)
		_anchor = n
	(_anchor as Node3D).global_position = feet
	_anchor_t = 1.0


func _tick_z(dt: float, rdt: float) -> void:
	var a: Variant = player.air
	var t := float(a._t)
	if not bool(_s["nova"]) and (bool(a._hit_done) or t >= IDS.RZ_HIT):
		_z_nova()
	if bool(_s["nova"]) and not bool(_s["landed"]):
		var k := clampf((t - IDS.RZ_HIT) / IDS.RZ_FLIP_T, 0.0, 1.0)
		var e := 1.0 - (1.0 - k) * (1.0 - k)
		var p0: Vector3 = _s["p0"]
		var should := p0 + (_s["back"] as Vector3) * IDS.RZ_BACK * e + Vector3.UP * IDS.RZ_UP * sin(PI * k)
		var pos: Vector3 = player.global_position
		var to := _clip(pos + CENTER, should + CENTER) - CENTER
		if k >= 1.0:
			_s["landed"] = true
			a.drive_vel = Vector3.ZERO
			(dbg["z"] as Dictionary)["moved"] = _flat(pos - p0).length()
		else:
			a.drive_vel = (to - pos) / maxf(dt, 0.001)
	if bool(_s["landed"]) and not bool(_s["thrown"]) and t >= IDS.RZ_THROW:
		_z_throw()
	# 镜头：翻的这一下钉在起翻的位置，甩完再放开。朝镜头这边 / 横着出去太多时，锚点只跟超出的那一截（人不会糊到镜头上、也不会出画）
	if IDS.ok(_anchor) and player.cam != null:
		var p0a: Vector3 = _s["p0"]
		var dv := _flat((player.global_position as Vector3) - p0a)
		var cf: Vector3 = _flat(player.cam.flat_forward())
		cf = cf.normalized() if cf.length_squared() > 0.0001 else Vector3.FORWARD
		var along := dv.dot(cf)
		var lat := dv - cf * along
		var ap := p0a
		if -along > Z_CAM_NEAR:
			ap -= cf * (-along - Z_CAM_NEAR)
		if lat.length() > Z_CAM_WIDE:
			ap += lat.normalized() * (lat.length() - Z_CAM_WIDE)
		(_anchor as Node3D).global_position = ap
	if not bool(_s["thrown"]):
		_anchor_t = Z_HOLD_AFTER
	elif _anchor_t > 0.0:
		_anchor_t = maxf(_anchor_t - rdt, 0.0)


func _z_nova() -> void:
	_s["nova"] = true
	var aw := _aw
	var c: Vector3 = player.center()
	var r: float = IDS.RAZ_NOVA_R if aw else IDS.RZ_NOVA_R
	var fy := float(kit.floor_y(c))
	var feet := Vector3(c.x, fy, c.z) if c.y - fy < 2.4 else Vector3.INF
	var got: Array = kit.area(c, r, (IDS.RHIT["z_nova"] as Dictionary).duplicate())
	Rfx.nova(c, feet, r, aw)
	kit.fx_send(IDS.FX_Z_HOP, c, feet - c if feet.is_finite() else Vector3.ZERO, IDS.roll(0, int(r * 10.0), aw))
	if not got.is_empty():
		Combat.hitstop(0.05)
	_shake(0.22 if not got.is_empty() else 0.1, c)
	Sfx.play("fist_boom", -8.0, 1.3)
	Sfx.play("thunder", -11.0, 1.55)
	if feet.is_finite():
		kit.blast(feet, 2.0, 0.6, Vector3.ZERO)
	(dbg["z"] as Dictionary)["nova"] = got.size()


func _z_throw() -> void:
	_s["thrown"] = true
	var aw := _aw
	var n: int = IDS.RAZ_N if aw else IDS.RZ_N
	var c: Vector3 = player.center()
	var from := _hand()
	var back: Vector3 = _s["back"]
	var tg := _ref(_s.get("tg"))
	if tg == null:
		tg = _pick(IDS.RN_RANGE)
	var p0c: Vector3 = (_s["p0"] as Vector3) + CENTER
	var sh: Variant = _shots()
	# 附近有真人：落得慢、每个落点先亮一颗小星（PvP：出手到判定至少 0.4 秒）
	var real: bool = sh.real_near(tg)
	var fly: float = IDS.RZ_FLY_REAL if real else IDS.RZ_FLY
	var mid: Vector3 = Proj.aim_of(tg) if tg != null else p0c - back * IDS.RZ_ARC_R
	if tg != null:
		mid += _flat(_vel_of(tg)).limit_length(30.0) * fly * 0.7      # 他刚被震开、还在往外飘：落点往前估一点（照甩出这一刻的速度估；之后变向 / 闪现就落空）
	var v := _flat(mid - c)
	var dist := maxf(v.length(), 2.5)
	var f := v.normalized() if v.length_squared() > 0.0001 else -back
	_face(f)
	var step := minf(1.7 / dist, deg_to_rad(IDS.RZ_ARC_DEG) / float(maxi(n - 1, 1)))      # 相邻两支隔 1.7 米（判定半径 2 米：正对着的那个吃得到两支）
	var key := str(sh.group("z"))
	var cap: int = IDS.RAZ_CAP if aw else IDS.RZ_CAP
	var pts: Array = []
	for i in n:
		var k := float(i) - float(n - 1) * 0.5
		var p := c + f.rotated(Vector3.UP, step * k) * dist
		p.y = mid.y
		p = _snap_ground(p)
		pts.append(p)
		sh.fire({"mode": "lob", "arc": true, "from": from, "to": p, "sec": fly + IDS.RZ_STEP * absf(k), "tag": "z", "aw": aw,
				"burst": {"r": IDS.RZ_HIT_R, "hit": "z_dart", "key": key, "cap": cap, "fx": IDS.RB_STRIKE, "trauma": 0.06}})
		if real:
			Rfx.mark(p, 0.9, fly, aw)
			kit.fx_send(IDS.FX_Q_SELF, p, Vector3.UP, IDS.roll(2, int(round(fly * 10.0)), aw))
	Rfx.muzzle(from, (f + Vector3.UP * 0.4).normalized(), 1, aw)
	kit.fx_send(IDS.FX_RUSH, from, f, IDS.roll(1, 0, aw))
	if player.cam != null:
		player.cam.fov_punch(2.0)
	Sfx.play("elem_bolt_cast", -5.0, 1.09)
	Sfx.play("elem_bolt_cast", -6.0, 1.06)
	_jobs.append({"k": "call", "t": fly + IDS.HX_CALL_AT + (IDS.RAZ_ECHO if aw else 0.0), "tg": _wr(tg), "p": mid, "aw": aw})
	if aw:
		_jobs.append({"k": "echo", "t": fly + IDS.RAZ_ECHO, "pts": pts, "aw": aw})
	kit.volley(tg, mid)
	var d: Dictionary = dbg["z"]
	d["darts"] = n
	d["t_throw"] = float(kit.now())
	d["key"] = key
	d["fly"] = fly


## 归矛：连同之前攒下的，场上的矛全部拔起追射
func _z_call(j: Dictionary) -> void:
	var tg := _ref(j.get("tg"))
	if tg == null:
		tg = _pick(IDS.RN_RANGE)
	if tg != null and bool(_shots().real_near(tg)) and Proj.aim_of(tg).distance_to(j["p"]) > IDS.HX_CALL_KEEP_REAL:
		tg = null      # 真人一次闪现躲掉落矢，就把整招都躲掉了
	var n := int(_host().recall(tg, j["p"], bool(j["aw"])))
	if n > 0:
		_title(1, bool(j["aw"]), "万矛归宗")
		_wide = 1.3 / maxf(Engine.time_scale, 0.05)
		_wide_cam = IDS.RR_CAM
	(dbg.get("z", {}) as Dictionary)["call"] = n


## 觉醒：七八个落点各再落一道雷
func _z_echo(j: Dictionary) -> void:
	var aw := bool(j["aw"])
	var caps := {}
	var got := 0
	for p: Vector3 in j["pts"]:
		var sky := p + Vector3(randf_range(-1.0, 1.0), 12.0, randf_range(-1.0, 1.0))
		Rfx.thunder(p, sky, IDS.RZ_HIT_R, aw, false)
		kit.fx_send(IDS.FX_Q_SELF, p, sky - p, IDS.roll(0, int(IDS.RZ_HIT_R * 10.0), aw))
		got += _area_cap(p, p + Vector3.UP * 1.0, IDS.RZ_HIT_R, "az_echo", caps, 1)
	Sfx.play("thunder", -9.0, 1.3)
	if got > 0:
		_shake(0.16, j["pts"][0])
	var d: Dictionary = dbg.get("z", {})
	d["echo"] = got


# ================================================================ Q 天雷阵

func _cast_q(aw_on: bool) -> bool:
	var a: Variant = player.air
	var id := str(IDS.MVR[2][1 if aw_on else 0])
	var tg := _pick(IDS.RQ_RANGE)
	if not bool(a.kit_move(id, tg, false, false)):
		return false
	_begin("q", id, aw_on)
	kit.ask("m1", "stance", [IDS.RN_CAM_KEEP])
	_s = {"tg": _wr(tg), "opened": false}
	var c: Vector3 = player.center()
	_face(Proj.aim_of(tg) - c if tg != null else _free_aim(c, IDS.RQ_RANGE)["dir"])
	dbg["q"] = {"marks": 0, "strikes": 0, "hits": 0, "finals": 0, "final_hits": 0, "rods": 0, "t0": float(kit.now()), "t_open": -1.0, "t_first": -1.0, "aw": aw_on}
	return true


func _q_open() -> void:
	_s["opened"] = true
	var aw := _aw
	var c: Vector3 = player.center()
	var tg := _ref(_s.get("tg"))
	var p: Vector3
	if tg != null:
		p = Proj.aim_of(tg)
	else:
		var fa := _free_aim(c, IDS.RQ_RANGE)
		p = fa["point"]
		if p.distance_to(c) > Q_FREE:
			p = c + (fa["dir"] as Vector3) * Q_FREE
	var fy := float(kit.floor_y(p))
	var ground := p.y - fy < Q_GROUND
	var plane := Vector3(p.x, fy if ground else p.y - 1.2, p.z)
	var r: float = IDS.RAQ_R if aw else IDS.RQ_R
	var n: int = IDS.RAQ_N if aw else IDS.RQ_N
	var gap: float = IDS.RAQ_GAP if aw else IDS.RQ_GAP
	var n_last: int = IDS.RAQ_LAST if aw else 1
	var t_last := IDS.RQ_LEAD + gap * float(n) + IDS.RQ_LAST_WAIT
	var life := t_last + 0.14 * float(n_last - 1) + 0.3
	var toward := _flat(c - plane)
	toward = toward.normalized() if toward.length_squared() > 0.01 else -_flat(_fwd()).normalized()
	var seals := Rfx.ring(plane, r, life, aw, toward)
	_title(2, aw)
	kit.fx_send(IDS.FX_Q_STANCE, plane, toward, IDS.roll(clampi(int(round(life / 0.5)), 1, 9), int(r * 10.0), aw))
	var qd := {"c": plane, "r": r, "ground": ground, "caps": {}, "cap": IDS.RAQ_CAP if aw else IDS.RQ_CAP, "aw": aw, "rr": 0, "tg": _s.get("tg"), "seals": seals, "cond": {}}
	for i in n:
		_jobs.append({"k": "qm", "t": IDS.RQ_LEAD + gap * float(i) - IDS.RQ_MARK, "q": qd, "i": i})
	for i2 in n_last:
		_jobs.append({"k": "qf", "t": t_last + 0.14 * float(i2), "q": qd, "i": i2})
	_wide = life / maxf(Engine.time_scale, 0.05)
	_wide_cam = IDS.RQ_CAM
	Sfx.play("elem_light_cast", -10.0, 0.91)
	Sfx.play("thunder", -10.0, 1.2)
	var d: Dictionary = dbg["q"]
	d["t_open"] = float(kit.now())
	d["c"] = plane
	d["r"] = r


## 圈里（一根从圈面到雷印的柱子）还没吃满的人
func _q_foes(qd: Dictionary) -> Array:
	var c: Vector3 = qd["c"]
	var out: Array = []
	var caps: Dictionary = qd["caps"]
	for e: Variant in kit.seg_targets(c + Vector3.UP * 0.3, c + Vector3.UP * IDS.RQ_SEAL_UP, float(qd["r"])):
		if IDS.ok(e) and int(caps.get(int((e as Object).get_instance_id()), 0)) < int(qd["cap"]):
			out.append(e)
	return out


## 这一道落在哪：圈里有人就轮着追人，没人就随机落在圈里
func _q_point(qd: Dictionary) -> Vector3:
	var c: Vector3 = qd["c"]
	var foes := _q_foes(qd)
	var p: Vector3
	if not foes.is_empty():
		# 隔一道追一次主目标（他还在圈里、没吃满的话），其余轮着追别人
		var rr := int(qd["rr"])
		qd["rr"] = rr + 1
		var main := _ref(qd.get("tg"))
		var e: Node3D = foes[int(rr / 2.0) % foes.size()]
		if main != null and foes.has(main) and rr % 2 == 0:
			e = main
		var ap := Proj.aim_of(e)
		p = Vector3(ap.x, c.y, ap.z)
	else:
		var ang := randf() * TAU
		p = c + Vector3(cos(ang), 0.0, sin(ang)) * float(qd["r"]) * sqrt(randf_range(0.03, 0.85))
	if bool(qd["ground"]):
		p.y = float(kit.floor_y(p + Vector3.UP * 2.0))
	return p


func _q_seal(qd: Dictionary) -> Vector3:
	return (qd["c"] as Vector3) + Vector3.UP * IDS.RQ_SEAL_UP


## 目标这会儿的速度（木桩 / 怪是 velocity() 方法，真人木偶是 velocity 属性）
func _vel_of(t: Node3D) -> Vector3:
	if not IDS.ok(t):
		return Vector3.ZERO
	var v: Variant = t.call("velocity") if t.has_method("velocity") else t.get("velocity")
	return (v as Vector3) if v is Vector3 else Vector3.ZERO


## 预告：地上先亮一颗小星，RQ_MARK 秒后劈
func _q_mark(j: Dictionary) -> void:
	var qd: Dictionary = j["q"]
	var aw := bool(qd["aw"])
	var p := _q_point(qd)
	Rfx.mark(p, 1.0, IDS.RQ_MARK, aw)
	kit.fx_send(IDS.FX_Q_SELF, p, Vector3.UP, IDS.roll(2, 0, aw))
	_jobs.append({"k": "qs", "t": IDS.RQ_MARK, "q": qd, "p": p})
	var d: Dictionary = dbg.get("q", {})
	d["marks"] = int(d.get("marks", 0)) + 1


func _q_strike(j: Dictionary) -> void:
	var qd: Dictionary = j["q"]
	var aw := bool(qd["aw"])
	var p: Vector3 = j["p"]
	# 每一道都是从正上方直着劈下来的一根光柱（一片错落的竖线），不是从雷印那一个点斜着拉过来
	var seal := Vector3(p.x, _q_seal(qd).y, p.z) + Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
	Rfx.thunder(p, seal, IDS.RQ_HIT_R, aw, false)
	kit.fx_send(IDS.FX_Q_SELF, p, seal - p, IDS.roll(0, int(IDS.RQ_HIT_R * 10.0), aw))
	var got := _area_cap(p, p + Vector3.UP * (IDS.RQ_SEAL_UP - 2.0), IDS.RQ_HIT_R, "q", qd["caps"], int(qd["cap"]))
	Rfx.ring_flash(qd["seals"])
	# 劈下来的雷顺着插在场上的矛导出去；每隔一道留一支矛在落点
	(dbg["q"] as Dictionary)["cond"] = int((dbg["q"] as Dictionary).get("cond", 0)) + int(_host().conduct(p, 2, qd["cond"], aw))
	qd["sn"] = int(qd.get("sn", 0)) + 1
	if bool(qd["ground"]) and int(qd["sn"]) % 2 == 1:
		_host().on_shot("land", p, Vector3.DOWN, "q", aw)
	if got > 0:
		Combat.hitstop(IDS.RN_LIGHT_STOP)
	_shake(0.08 if got > 0 else 0.03, p)
	Sfx.play("thunder", -11.0, randf_range(1.35, 1.7))
	Sfx.play("hit_heavy", -12.0, 1.3)
	var d: Dictionary = dbg.get("q", {})
	d["strikes"] = int(d.get("strikes", 0)) + 1
	d["hits"] = int(d.get("hits", 0)) + got
	if float(d.get("t_first", -1.0)) < 0.0:
		d["t_first"] = float(kit.now())


## 收尾：圈心一道大的（觉醒三道：第二、三道追圈里的人）；第一道时场上的雷桩各引一道
func _q_final(j: Dictionary) -> void:
	var qd: Dictionary = j["q"]
	var aw := bool(qd["aw"])
	var i := int(j["i"])
	var c: Vector3 = qd["c"]
	var p := c
	if i > 0:
		qd["caps"] = {}      # 收尾各算各的（同一个人三道都吃）
		p = _q_point(qd)
	var seal := _q_seal(qd)
	Rfx.thunder(p, seal, IDS.RQ_LAST_R, aw, true)
	Rfx.ring_flash(qd["seals"], 4.0)
	if i == 0:
		_host().resonate(p, float(qd["r"]) + 3.0, aw)
	kit.fx_send(IDS.FX_Q_SELF, p, seal - p, IDS.roll(1, int(IDS.RQ_LAST_R * 10.0), aw))
	var got := _area_cap(p, p + Vector3.UP * (IDS.RQ_SEAL_UP - 2.0), IDS.RQ_LAST_R, "q_last", {}, 1)
	Combat.hitstop(0.06 if got > 0 else 0.03)
	_shake(0.36, p)
	if player.cam != null:
		player.cam.fov_punch(3.0)
	Sfx.play("fist_boom", -5.0, 0.95)
	Sfx.play("thunder", -5.0, 0.95)
	if bool(qd["ground"]):
		kit.blast(p, 2.8, 1.0, Vector3.DOWN)
	var d: Dictionary = dbg.get("q", {})
	d["finals"] = int(d.get("finals", 0)) + 1
	d["final_hits"] = int(d.get("final_hits", 0)) + got
	if i > 0:
		return
	var tg := _ref(qd.get("tg"))
	kit.volley(tg, p)
	# 场上的雷桩各引一道
	var rods := 0
	for an: Variant in kit.anchors():
		if rods >= IDS.RQ_ROD_MAX:
			break
		if not (an is Dictionary) or str((an as Dictionary).get("kind", "")) != "rod" or not ((an as Dictionary).get("pos") is Vector3):
			continue
		var rp: Vector3 = (an as Dictionary)["pos"]
		if rp.distance_to(c) > IDS.RQ_RANGE:
			continue
		rods += 1
		var sky := rp + Vector3(0.0, IDS.RQ_SEAL_UP, 0.0)
		Rfx.thunder(rp, sky, IDS.RQ_HIT_R, aw, false)
		kit.fx_send(IDS.FX_Q_SELF, rp, sky - rp, IDS.roll(0, int(IDS.RQ_HIT_R * 10.0), aw))
		d["hits"] = int(d.get("hits", 0)) + _area_cap(rp, rp + Vector3.UP * 3.0, IDS.RQ_HIT_R, "q", qd["caps"], int(qd["cap"]))
	d["rods"] = rods


# ================================================================ R 万矛 · 神罚

func _cast_r() -> bool:
	var a: Variant = player.air
	var id := str(IDS.MVR[3][0])
	var tg := _pick(IDS.RR_RANGE)
	if not bool(a.kit_move(id, tg, false, false)):
		return false
	_begin("r", id, false)
	kit.ask("m1", "stance", [IDS.RN_CAM_KEEP])
	var c: Vector3 = player.center()
	var fwd := _flat(Proj.aim_of(tg) - c) if tg != null else _flat(_free_aim(c, IDS.RR_RANGE)["dir"])
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else _flat(_fwd()).normalized()
	_face(fwd)
	var wing: Variant = Rfx.wing(c, fwd, IDS.RR_N, IDS.RR_WING_R, IDS.RR_WING_T, IDS.RR_HIT, IDS.RR_GAP, false)
	Rfx.wing_manual(wing)
	_host().wheel_hide(1.6)
	_title(3, false)
	kit.fx_send(IDS.FX_R_THROW, c, fwd, IDS.roll(0, IDS.RR_N, false))
	var zone: Vector3 = Proj.aim_of(tg) if tg != null else _snap_ground(c + fwd * R_FREE)
	_s = {"tg": _wr(tg), "c": c, "fwd": fwd, "wing": _wr(wing), "i": 0, "next": IDS.RR_HIT, "done": false, "key": str(_shots().group("r")), "zone": zone, "rr": 0}
	_wide = (IDS.RR_HIT + IDS.RR_GAP * float(IDS.RR_N) + IDS.RR_SPEAR_AT + IDS.HX_R_HANG + IDS.RR_SPEAR_T + 0.9) / maxf(Engine.time_scale, 0.05)
	_wide_cam = IDS.RR_CAM
	Sfx.play("fist_charge", -8.0, 1.15)
	dbg["r"] = {"darts": 0, "spear": false, "spear_hits": 0, "rod": -1, "broken": false, "t0": float(kit.now()), "t_first": -1.0, "t_spear": -1.0}
	return true


func _tick_r() -> void:
	var a: Variant = player.air
	var t := float(a._t)
	while not bool(_s["done"]) and t >= float(_s["next"]):
		_r_dart(int(_s["i"]))
		_s["i"] = int(_s["i"]) + 1
		_s["next"] = float(_s["next"]) + IDS.RR_GAP
		if int(_s["i"]) >= IDS.RR_N:
			_s["done"] = true
			var locked := bool(_s.get("lock", false))
			_jobs.append({"k": "spear", "t": IDS.RR_SPEAR_AT, "tg": null if locked else _s.get("tg"), "zone": _s["zone"], "fwd": _s["fwd"], "lock": locked, "fed": int(_s.get("fed", 0))})


## 矛翼上放一支：外侧先走；头几支落在人身上，其余散在目标区里
func _r_dart(i: int) -> void:
	var c: Vector3 = _s["c"]
	var fwd: Vector3 = _s["fwd"]
	var slot := Rfx.wing_fire_order(i, IDS.RR_N)
	var sl := Rfx.wing_slot(c, fwd, slot, IDS.RR_N, IDS.RR_WING_R)
	var from: Vector3 = sl[0]
	Rfx.wing_fire(_wing(), slot)
	var tg := _ref(_s.get("tg"))
	if tg != null and not bool(_s.get("lock", false)):
		_s["zone"] = Proj.aim_of(tg)
		# 附近有真人：目标区在第一支出手这一刻定死（之后不跟人），地上亮圈到巨矛落地 —— 走出圈 / 闪现躲得开；打怪照旧跟着主目标
		if i == 0 and bool(_shots().real_near(tg)):
			_s["lock"] = true
			_r_ring(_s["zone"], IDS.RR_GAP * float(IDS.RR_N) + IDS.RR_SPEAR_AT + IDS.HX_R_HANG + IDS.RR_SPEAR_T, fwd)
			(dbg["r"] as Dictionary)["lock"] = true
	var zone: Vector3 = _s["zone"]
	if i == 0:
		# 场上攒的矛全部化光升天，喂给巨矛
		_s["fed"] = int(_host().ascend(zone - fwd * SPEAR_BACK + Vector3.UP * IDS.RR_SPEAR_UP, false))
		(dbg["r"] as Dictionary)["fed"] = int(_s["fed"])
	var to := zone
	var foes: Array = kit.area_targets(zone, IDS.RR_ZONE)
	if tg != null and (i < 4 or (i < IDS.RR_CAP and foes.size() <= 1)):
		to = zone + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))      # 头几支落在主目标身上
	elif i < IDS.RR_N - 2 and not foes.is_empty():
		var e: Node3D = foes[int(_s["rr"]) % foes.size()]      # 再轮着照顾圈里的每一个
		_s["rr"] = int(_s["rr"]) + 1
		to = Proj.aim_of(e) + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
	else:
		var ang := randf() * TAU
		to = zone + Vector3(cos(ang), 0.0, sin(ang)) * IDS.RR_ZONE * sqrt(randf_range(0.1, 1.0))
	to = _snap_ground(to)
	var sh: Variant = _shots()
	sh.fire({"mode": "lob", "arc": true, "from": from, "to": to, "sec": IDS.RR_FLY, "tag": "r", "aw": false,
			"burst": {"r": IDS.RR_HIT_R, "hit": "r_rain", "key": str(_s["key"]), "cap": IDS.RR_CAP, "fx": IDS.RB_STRIKE, "trauma": 0.05}})
	Rfx.muzzle(from, sl[1], 0, false)
	Sfx.play("swing", -9.0, 1.25 + 0.05 * float(i))
	var d: Dictionary = dbg["r"]
	d["darts"] = int(d["darts"]) + 1
	if float(d["t_first"]) < 0.0:
		d["t_first"] = float(kit.now())


## 巨矛落点的预告圈（贴地；悬空的目标就画在他那个高度）
func _r_ring(at: Vector3, life: float, fwd: Vector3) -> void:
	var p := _snap_ground(at)
	Rfx.ring_line(p, IDS.RR_SPEAR_R, life, false)
	kit.fx_send(IDS.FX_R_IMPACT, p, fwd, IDS.roll(2, int(round(life * 10.0)), false))


## 巨矛起落：从目标后上方斜着砸下来
func _r_spear(j: Dictionary) -> void:
	var tg := _ref(j.get("tg"))
	var zone: Vector3 = Proj.aim_of(tg) if tg != null else (j["zone"] as Vector3)
	var fwd: Vector3 = j["fwd"]
	var fy := float(kit.floor_y(zone))
	var in_air := zone.y - fy > SPEAR_AIR
	var rp := zone if in_air else Vector3(zone.x, fy, zone.z)
	var from := rp - fwd * SPEAR_BACK + Vector3.UP * IDS.RR_SPEAR_UP
	if not bool(j.get("lock", false)):
		_r_ring(rp, IDS.RR_RING_LIFE, fwd)      # 打怪：落点这会儿才定，圈亮到落地
	var fed := mini(int(j.get("fed", 0)), IDS.HX_R_N)
	_wide_cam = IDS.RR_LOOK
	Rfx.spear_fall(from, rp, IDS.RR_SPEAR_T, false, IDS.HX_R_HANG, 12.0 + 0.6 * float(fed))
	kit.fx_send(IDS.FX_R_IMPACT, from, rp - from, IDS.roll(0, int(IDS.RR_SPEAR_T * 50.0), false))
	Sfx.play("elem_bolt_cast", -3.0, 0.91)
	Sfx.play("thunder", -9.0, 1.7)
	_jobs.append({"k": "impact", "t": IDS.HX_R_HANG + IDS.RR_SPEAR_T, "from": from, "rp": rp, "air": in_air, "tg": j.get("tg"), "fed": fed})
	var d: Dictionary = dbg.get("r", {})
	d["spear"] = true
	d["t_spear"] = float(kit.now())


func _r_impact(j: Dictionary) -> void:
	var from: Vector3 = j["from"]
	var rp: Vector3 = j["rp"]
	var in_air := bool(j["air"])
	var dv := (rp - from).normalized()
	var info: Dictionary = (IDS.RHIT["r_spear"] as Dictionary).duplicate()
	info["u"] = float(info["u"]) + IDS.HX_R_U * float(int(j.get("fed", 0)))      # 吸了几支矛，多几分
	var got: Array = kit.sweep(from.lerp(rp, 0.5), rp, 2.4, info)      # 落下来那一路上（下半程）穿到的
	got.append_array(kit.area(rp, IDS.RR_SPEAR_R, info, got))
	_wide_cam = IDS.RR_CAM
	Rfx.spear_land(rp, dv, false, in_air)
	kit.fx_send(IDS.FX_R_IMPACT, rp, dv, IDS.roll(1, 0 if in_air else int(IDS.RR_SPEAR_R * 10.0), false))
	Combat.hitstop(IDS.RR_STOP)
	_shake(IDS.RR_TRAUMA, rp)
	if player.cam != null:
		player.cam.fov_punch(4.0)
	kit.post("pulse", [rp, 1.3, {"blur": 1.3, "chroma": 1.4, "veil": 1.6, "dur": 0.5, "aw": false, "fresh": true}])
	var d: Dictionary = dbg.get("r", {})
	d["spear_hits"] = got.size()
	if not in_air:
		kit.blast(rp, IDS.RR_CRATER, 1.0, dv)
		d["rod"] = int(kit.add_rod(rp, IDS.ROD_SIZE, IDS.RR_ROD_LIFE))
		var caps := {}
		for g in IDS.HX_GROVE.size():
			_jobs.append({"k": "grove", "t": 0.12 + IDS.HX_GROVE_GAP * float(g), "g": g, "c": rp, "caps": caps})
	kit.volley(_ref(j.get("tg")), rp)


## 矛林：一圈圈雷矛从地里往外刺出来，之后就插在那儿（归矛 / 下一轮联动接着用）
func _r_grove(j: Dictionary) -> void:
	var g := int(j["g"])
	var c: Vector3 = j["c"]
	var gv: Array = IDS.HX_GROVE[g]
	var n := int(gv[1])
	kit.fx_send(IDS.FX_SPARE2, c, Vector3.UP, IDS.roll(3, g, false))
	for i in n:
		var ang := TAU * (float(i) + 0.5 * float(g)) / float(n)
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var p := c + out * float(gv[0])
		var fy := float(kit.floor_y(p + Vector3.UP * 2.0))
		if absf(fy - c.y) > 5.0:
			continue
		p.y = fy
		Rfx.grove_burst(p, false)
		_host().on_shot("land", p, out * -0.4, "grove", false)
		var d: Dictionary = dbg.get("r", {})
		d["grove"] = int(d.get("grove", 0)) + _area_cap(p, p + Vector3.UP * 2.5, IDS.HX_GROVE_R, "hx_grove", j["caps"], IDS.HX_GROVE_CAP)
	_shake(0.2, c)
	Sfx.play("hit_heavy", -6.0, 0.9 + 0.1 * float(g))


# ================================================================ 联机 / 预热

static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	match off:
		IDS.FX_E_MARK, IDS.FX_Z_HOP, IDS.FX_Q_STANCE, IDS.FX_Q_SELF, IDS.FX_R_THROW, IDS.FX_R_IMPACT, IDS.FX_SPARE2:
			return Rfx.draw(off, pos, dir, roll)
	return false


static func warm_nodes() -> Array:
	return []

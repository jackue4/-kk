extends RefCounted
## 雷神宙斯 · 普攻「雷矢五连」（2026-12-14 全远程重构，DESIGN_v3_ranged.md；顶替 lz_m1.gd，在 lz_ids.SCRIPTS 里换的 "m1"）。
## 负责人：「所有技能我希望都是远程式的，保留长按攻击的蓄力飞矛，除了蓄力技能以外，普攻攻击的连携也改成远程攻击」。
## 主矛一直悬在背后（SP_HAND），手里丢出去的全是现凝的雷矢：
##   一段 掷雷：右手一支追踪雷矢                         二段 连掷：左右手各一支
##   三段 散华：一把五支成扇（各找各的人，同一个人最多吃三支）   四段 落雷：朝天一掷，目标头顶落下六支（每支落点爆一小圈）
##   五段 贯雷：凝一杆大雷枪掷出去，第一个命中点爆开一大圈（顿帧 + 震屏）
## 点按 = 往下连；段与段之间 RN_KEEP 秒不按回到一段。出手期间摇杆还能慢慢挪（五段不行）。
## 任何一段按住满 HOLD_T 秒 = 转蓄力飞矛（lz_charge，那一套一点没动）；蓄力放完还按着，蓄力模块会回头调这里的 m1_press。
## 雷矢的飞行和判定在 lz_shots（这里持有一个，lz_skr 经 shots_ref() 借用）；画面在 lz_rfx。
## 自检：marks = [名字, kit.now(), air._t, 附带]；stat = 各段出手次数 / 转蓄力次数。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Rfx := preload("res://scripts/inherit/leishen_zeus/lz_rfx.gd")
const Shots := preload("res://scripts/inherit/leishen_zeus/lz_shots.gd")
const Host := preload("res://scripts/inherit/leishen_zeus/lz_host.gd")

const DT_MAX := 0.05             # 招式时钟每帧最多走这么多
const MARK_MAX := 240
const MOVE_SPD := [5.5, 5.5, 5.0, 4.0, 0.0]      # 各段出手期间摇杆还能挪多快（米 / 秒）
const HAND_FALLBACK := Vector3(0.0, 0.35, 0.0)
const RAIN_SEC := 0.11           # 落雷从头顶落到人身上飞多久
const TOSS_UP := 13.0            # 四段朝天那一掷飞多高

var kit: Variant = null
var player: Variant = null
var shots: Variant = null        # lz_shots
var host: Variant = null         # lz_host：矛阵（雷矢打到头就插在场上，招与招的联动都走它）
var marks: Array = []
var stat := {"n": [0, 0, 0, 0, 0], "chg": 0, "rain": 0}

var _seg := -1                   # 手上是第几段（0~4；-1 = 没在出）
var _next := 0                   # 下一下出第几段
var _keep := 0.0                 # 连段还留多久（真实秒）
var _fired := 0                  # 这一段已经出了几支
var _mdt := 0.0                  # 这一帧招式时钟走了多少
var _down := false               # 攻键按着（按下那一刻起；松了就一直 false 到下一次按下）
var _hr := 0.0                   # 这一下按了多久（真实秒）
var _want := 0.0                 # 有一下按键等着消费：还剩几秒
var _hint := false
var _hold := false               # 这一段开始时的那次按键还没松过：只有它能把动作按在预备、转蓄力
var _nochg := false              # 这一段蓄力模块没接：照常出手，别再问
var _rig_pin := -1.0
var _tgt: WeakRef = null
var _key := ""
var _jobs: Array = []            # 四段的落雷：{t, left, tgt, point, key, aw}
var _rods := {}                  # 上一帧场上有哪些雷桩
var _stance := 0.0               # 远程架势机位还留多久（真实秒；出手 / 放招时续上）


func _init(k: Variant = null, p: Variant = null) -> void:
	kit = k
	player = p
	shots = Shots.new(k, p)
	host = Host.new(k, p, shots)
	shots.on_land = _on_land


# ================================================================ 生命周期

func begin() -> void:
	_wipe()
	marks.clear()
	stat = {"n": [0, 0, 0, 0, 0], "chg": 0, "rain": 0}
	shots.begin()
	host.begin()
	_rods = {}


## 挨打 / 被抓 / 倒地 / 死的那一帧：手上这一段和缓冲收掉（已经离手的雷矢、已经在落的雷照旧）
func cancel() -> void:
	_end_seg("cancel")
	_want = 0.0
	_down = false
	_next = 0
	_keep = 0.0


func clear() -> void:
	_wipe()
	shots.clear()
	host.clear()


func _wipe() -> void:
	_seg = -1
	_next = 0
	_keep = 0.0
	_fired = 0
	_mdt = 0.0
	_down = false
	_hr = 0.0
	_want = 0.0
	_hint = false
	_hold = false
	_nochg = false
	_rig_pin = -1.0
	_tgt = null
	_key = ""
	_jobs.clear()
	_stance = 0.0


func shots_ref() -> Variant:
	return shots


func host_ref() -> Variant:
	return host


## 雷矢到头：插矛；第五段的大雷枪爆开 = 场上的矛跟着共振
func _on_land(kind: String, p: Vector3, d: Vector3, tag: String, aw: bool, burst: bool) -> void:
	if tag == "n5" and burst:
		host.resonate(p, IDS.HX_RES_RANGE, aw)
	host.on_shot(kind, p, d, tag, aw)


## 蓄力飞矛落地也让矛阵共振：它每次落地都会立一根新的雷桩，认新桩就行（不改蓄力模块）
func _watch_rods() -> void:
	var now := {}
	for an: Variant in kit.anchors():
		if an is Dictionary and str((an as Dictionary).get("kind", "")) == "rod" and (an as Dictionary).get("pos") is Vector3:
			var id := int((an as Dictionary).get("id", 0))
			now[id] = true
			if not _rods.has(id):
				host.resonate(an["pos"], IDS.HX_RES_RANGE, _aw())
	_rods = now


func shoot(opts: Dictionary) -> int:
	return int(shots.fire(opts))


## 自动索敌（lz_skr 借用：四招和普攻挑同一个人）。from 缺省 = 身体中心
func pick(rng: float, from: Variant = null) -> Variant:
	var f: Vector3 = from if from is Vector3 else (player.center() as Vector3)
	return _auto_target(f, rng)


## 远程架势机位续上 sec 秒（lz_skr 放招时也调）
func stance(sec: float = IDS.RN_CAM_KEEP) -> void:
	_stance = maxf(_stance, sec)


## 机位请求（kit.cam_req 按 ORDER_CAM 问：m1 排在 charge / skills 前面）。架势机位是底：
## 后面的模块（蓄力 / 四招 / 雷闪）有自己的请求时，侧移 / 高度 / 机距和它取大的再交上去 —— 它们的机位一样生效，只是不会掉回正后方。
func cam() -> Dictionary:
	var base: Dictionary = IDS.RN_CAM
	if _stance <= 0.0 or base.is_empty():
		return {}
	for mod: String in ["charge", "skills", "blink", "sky"]:
		var r: Variant = kit.ask(mod, "cam", [])
		if r is Dictionary and not (r as Dictionary).is_empty():
			var out: Dictionary = (r as Dictionary).duplicate()
			for k: String in ["side", "height"]:
				out[k] = maxf(float(out.get(k, 0.0)), float(base.get(k, 0.0)))
			var d := float(out.get("dist", 1.0))
			out["dist"] = d if d < 1.0 else maxf(d, float(base.get("dist", 1.0)))      # 小于 1 = 人家故意推近（蓄力出膛后的那一下），不拦
			return out
	return base


## 现在在第几段（-1 = 没在出）/ 下一下是第几段（自检 / 触屏字）
func seg() -> int:
	return _seg


func next_seg() -> int:
	return _next if _keep > 0.0 or _seg >= 0 else 0


# ================================================================ 小工具

static func _mine(id: String) -> bool:
	return IDS.MV_N.has(id)


func _in(id: String) -> bool:
	var a: Variant = player.air
	return int(a.state) == int(a.A.ATTACK) and str(a.move_id) == id


func _mark(name: String, data: Dictionary = {}) -> void:
	if marks.size() >= MARK_MAX:
		marks.pop_front()
	marks.append([name, float(kit.now()), float(player.air._t), data])


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _ref(w: Variant) -> Node3D:
	if not (w is WeakRef):
		return null
	var o: Variant = (w as WeakRef).get_ref()
	if IDS.ok(o) and o is Node3D and Proj.alive(o):
		return o as Node3D
	return null


func _aw() -> bool:
	return bool(kit.aw())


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


## 出手点：右手 / 左手（姿势还没到位时手可能贴在身上：离身体中心太近就往前推一点）
func _hand(right: bool) -> Vector3:
	var c: Vector3 = player.center()
	var p := c + HAND_FALLBACK + _fwd() * 0.7
	var rig: Variant = player.air.rig
	if rig != null:
		var hp: Vector3 = rig.hand_pos() if right else rig.left_hand_pos()
		if hp.is_finite() and hp.distance_to(c) < 3.0:
			p = hp
	var f := _fwd()
	if (p - c).dot(f) < 0.45:
		p += f * (0.45 - (p - c).dot(f))
	return p


func _pin_rig() -> void:
	var rig: Variant = player.air.rig
	if _rig_pin < 0.0:
		_rig_pin = float(rig._t)
	rig._t = _rig_pin
	rig.update(0.0)


func _unpin_rig() -> void:
	_rig_pin = -1.0


## 现在能不能起下一段：没在出招，或者手上这招已经过了判定（我自己的招还要整段的雷矢都出完、过了取消点）
func _free() -> bool:
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK):
		return true
	if not bool(a._hit_done):
		return false
	if _mine(str(a.move_id)):
		if _seg >= 0 and _fired < (IDS.RN_T[_seg] as Array).size():
			return false
		if bool(a._whiff) and float(a._whiff_pen) > 0.0:
			return false
		return float(a._t) >= float((a._atk as Dictionary).get("cancel", 99.0))
	return true


func _goto(id: String, t: Variant) -> bool:
	var a: Variant = player.air
	if int(a.state) == int(a.A.ATTACK) and _mine(str(a.move_id)):
		a._to_idle()
	var tn: Node3D = null
	if IDS.ok(t) and t is Node3D and Proj.alive(t):
		tn = t
	return bool(a.kit_move(id, tn, false, false))


func _ask_charge() -> bool:
	var r: Variant = kit.ask("charge", "start", [true])
	return r is bool and bool(r)


## 自动索敌（同老普攻）：先问 kit（锁定的 / 准星宽锥里的），没有就在 rng 米内挑一个：越近、越靠镜头前方越优先
func _auto_target(from: Vector3, rng: float) -> Node3D:
	var ta: Dictionary = kit.target_or_aim({"from": from, "range": rng, "cone": IDS.S1_AUTO_CONE})
	var t: Variant = ta.get("target")
	if IDS.ok(t) and t is Node3D and Proj.alive(t):
		return t as Node3D
	var look := _flat(-(player.cam.global_basis.z as Vector3)) if player.cam != null else _fwd()
	if look.length_squared() < 0.001:
		look = _fwd()
	look = look.normalized()
	var best: Node3D = null
	var best_s := INF
	for e: Node3D in Proj.targets(player.get_tree()):
		if not Proj.alive(e) or Proj.hidden(e) or e == player:
			continue
		var v := Proj.aim_of(e) - from
		var dist := v.length()
		if dist > rng or dist < 0.05:
			continue
		var ang := _flat(v).normalized().angle_to(look) if _flat(v).length_squared() > 0.0001 else 0.0
		var score := dist * (1.0 + ang / PI * IDS.S1_AUTO_BACK_K)
		if score < best_s:
			best_s = score
			best = e
	return best


## 没有目标时顺着准星出手：返回 {dir, point}
func _free_aim(from: Vector3) -> Dictionary:
	var ta: Dictionary = kit.target_or_aim({"from": from, "lock": false, "no_snap": true, "range": IDS.RN_RANGE})
	var d: Vector3 = ta["dir"] if ta.get("dir") is Vector3 else _fwd()
	if d.length_squared() < 0.0001:
		d = _fwd()
	d = d.normalized()
	var p: Vector3 = ta["point"] if ta.get("point") is Vector3 else from + d * IDS.RN_RAIN_AHEAD
	return {"dir": d, "point": p}


## 从 from 出手该朝哪：有目标朝他的瞄准点，没有顺准星
func _aim_dir(from: Vector3, t: Node3D) -> Vector3:
	if t != null:
		var v := Proj.aim_of(t) - from
		if v.length_squared() > 0.01:
			return v.normalized()
	return _free_aim(from)["dir"]


# ================================================================ 输入

func m1_press() -> bool:
	_down = bool(kit.m1_held())
	_hr = 0.0
	_hint = false
	_mark("press", {"seg": _seg, "next": _next})
	if _try_next():
		_want = 0.0
	else:
		_want = IDS.BUF
	return true


func m1_release() -> void:
	_down = false


## 框架兜底用的那张连段表（m1_press 一律自己接，正常走不到）
func m1_chain() -> Array:
	return [IDS.MV_N[0]]


func _try_next() -> bool:
	if not _free():
		return false
	var a: Variant = player.air
	var chained := _seg >= 0 or _keep > 0.0
	# 手上是别的模块收招中的招（技能出过手了）：从一段起
	if int(a.state) == int(a.A.ATTACK) and not _mine(str(a.move_id)):
		chained = false
	return _start(_next if chained else 0)


func _tick_input(rdt: float) -> void:
	if _down:
		if bool(kit.m1_held()):
			_hr += rdt
		else:
			_down = false
	if _want > 0.0:
		_want -= rdt
		if _try_next():
			_want = 0.0


# ================================================================ 每帧

func tick(dt: float, rdt: float) -> void:
	_tick_input(rdt)
	if _seg >= 0 and not _in(str(IDS.MV_N[_seg])):
		_end_seg("lost")      # 被闪现取消 / 换成别的招 / 自然收完
	_tick_clock(dt)
	if _seg >= 0:
		_tick_seg()
	elif _keep > 0.0:
		_keep -= rdt
		if _keep <= 0.0:
			_next = 0
	_tick_jobs()
	shots.tick(_mdt)
	_watch_rods()
	host.tick(_mdt, rdt)
	if _seg >= 0 or not _jobs.is_empty():
		_stance = maxf(_stance, IDS.RN_CAM_KEEP)
	elif _stance > 0.0:
		_stance = maxf(_stance - rdt, 0.0)


## 招式时钟：框架已经给 air._t 走了 cdt = min(dt, 1/30) × 顿帧倍率，这里补到 min(dt, DT_MAX)（24 帧下出手和收招不会慢两成）
func _tick_clock(dt: float) -> void:
	var hs: float = Combat.time_scale()
	_mdt = minf(dt, DT_MAX) * hs
	var a: Variant = player.air
	if int(a.state) != int(a.A.ATTACK) or not _mine(str(a.move_id)) or float(a._open_hold) > 0.0:
		return
	var extra: float = _mdt - float(kit.cdt())
	if extra > 0.000001:
		a._t = float(a._t) + extra
		a.rig.update(extra)


func _end_seg(why: String) -> void:
	if _seg < 0:
		return
	var was := _seg
	_seg = -1
	_unpin_rig()
	_keep = IDS.RN_KEEP
	_mark("end", {"seg": was, "why": why, "fired": _fired})


# ================================================================ 出一段

func _start(seg: int) -> bool:
	seg = clampi(seg, 0, IDS.MV_N.size() - 1)
	var c: Vector3 = player.center()
	var t := _auto_target(c, IDS.RN_RANGE)
	if not _goto(str(IDS.MV_N[seg]), t):
		return false
	_seg = seg
	_next = (seg + 1) % IDS.MV_N.size()
	_keep = 0.0
	_fired = 0
	_hold = _down
	_nochg = false
	_unpin_rig()
	_tgt = weakref(t) if t != null else null
	_face(_aim_dir(c, t))
	_key = str(shots.group("n%d" % (seg + 1)))
	(stat["n"] as Array)[seg] = int((stat["n"] as Array)[seg]) + 1
	_mark("start", {"seg": seg, "tgt": t != null, "hold": _hold})
	return true


func _tick_seg() -> void:
	var a: Variant = player.air
	var seg := _seg
	var times: Array = IDS.RN_T[seg]
	# 出手期间摇杆还能慢慢挪（框架把原地出手的招速度清零了，这里给回一点）
	var spd := float(MOVE_SPD[seg])
	if spd > 0.0 and not Combat.frozen():
		a.drive_vel = a._glide(float(kit.cdt()), spd)
	# 按住：第一支出手前把动作按在预备，按满转蓄力
	if _fired == 0 and not bool(a._hit_done):
		if not _down:
			_hold = false
		if _hold and not _nochg:
			if _hr >= IDS.HOLD_T:
				_unpin_rig()
				if _to_charge():
					return
				_nochg = true
				_mark("nochg", {"seg": seg, "hr": _hr})
				return
			if _hr >= IDS.HOLD_HINT and not _hint:
				_hint = true
				kit.vfx("gather", [kit.fx_root(), _hand(true), 0.5, IDS.HOLD_T - IDS.HOLD_HINT, _aw()])
			if float(a._t) >= float(IDS.RN_WIND[seg]):
				a._t = float(IDS.RN_WIND[seg])
				_pin_rig()
			return
		_unpin_rig()
	# 第一支由框架的判定点（on_proj）出；万一没转过来（招式归属表没认上）这里补
	if _fired == 0 and bool(a._hit_done):
		_shoot(seg, 0)
		_fired = 1
	while _fired > 0 and _fired < times.size() and float(a._t) >= float(times[_fired]):
		_shoot(seg, _fired)
		_fired += 1


## 按满了：控制权交给蓄力（它 _to_idle 后起 lz48_chg）。二段以后的招蓄力模块不认，先自己收掉再问；不接就把这一段重新起来
func _to_charge() -> bool:
	var a: Variant = player.air
	var seg := _seg
	var t := _ref(_tgt)
	if seg > 0 and int(a.state) == int(a.A.ATTACK) and not bool(a._hit_done):
		a._to_idle()
	if _ask_charge():
		_seg = -1
		_next = 0
		_keep = 0.0
		_want = 0.0
		stat["chg"] = int(stat["chg"]) + 1
		_mark("to_chg", {"seg": seg, "hr": _hr})
		return true
	if seg > 0 and int(a.state) != int(a.A.ATTACK):
		if _goto(str(IDS.MV_N[seg]), t):
			a._t = float(IDS.RN_WIND[seg])
			a.rig.update(float(IDS.RN_WIND[seg]))
		else:
			_seg = -1
	return false


## 框架的判定点：这一段的第一支
func on_proj(_kind: String, id: String, _t: Variant) -> bool:
	if not _mine(id):
		return false
	var seg := IDS.MV_N.find(id)
	if seg != _seg or _fired > 0:
		return true
	_unpin_rig()
	_shoot(seg, 0)
	_fired = 1
	return true


func _shoot(seg: int, i: int) -> void:
	var aw := _aw()
	var t := _ref(_tgt)
	if t == null:
		t = _auto_target(player.center(), IDS.RN_RANGE)      # 起手时的人没了：现找一个
		_tgt = weakref(t) if t != null else null
	var real: bool = shots.real_near(t)
	var speed: float = IDS.RN_SPEED_REAL if real else IDS.RN_SPEED
	var turn: float = IDS.RN_TURN_REAL if real else IDS.RN_TURN
	var tmax: float = IDS.RN_TURN_MAX_REAL if real else 0.0
	match seg:
		0:
			var from := _hand(true)
			var dir := _aim_dir(from, t)
			shots.fire({"from": from, "dir": dir, "target": t, "speed": speed, "turn": turn, "turn_max": tmax, "hit": "n1", "key": _key, "cap": 1, "tag": "n1", "aw": aw, "size": 1.2})
			_side(from, dir, t, aw, speed, turn, tmax, int(IDS.RN_SIDE[0]))
			_muzzle(from, dir, 0, aw, seg)
			Sfx.play("elem_bolt_cast", -7.0, 1.15)
		1:
			var from1 := _hand(i == 1)
			var dir1 := _aim_dir(from1, t)
			# 两支一左一右稍微张开，飞出去再拐回来（看得出是两支）
			var side := dir1.cross(Vector3.UP)
			if side.length_squared() > 0.0001:
				dir1 = (dir1 + side.normalized() * (0.1 if i == 1 else -0.1) + Vector3.UP * 0.03).normalized()
			shots.fire({"from": from1, "dir": dir1, "target": t, "speed": speed, "turn": turn, "turn_max": tmax, "hit": "n2", "key": _key, "cap": 2, "tag": "n2", "aw": aw, "size": 1.2})
			_side(from1, dir1, t, aw, speed, turn, tmax, int(IDS.RN_SIDE[1]))
			_muzzle(from1, dir1, 0, aw, seg)
			Sfx.play("swing", -7.0, 1.6 + 0.12 * float(i))
		2:
			_fan(t, aw, speed, turn, tmax)
		3:
			_toss(t, aw)
		4:
			var from4 := _hand(true)
			var dir4 := _aim_dir(from4, t)
			shots.fire({"from": from4, "dir": dir4, "target": t, "speed": IDS.RN_HEAVY_SPEED_REAL if real else IDS.RN_HEAVY_SPEED, "turn": turn * 0.6, "turn_max": tmax,
					"r": IDS.RN_HEAVY_R, "r_real": IDS.RN_HEAVY_R_REAL, "hit": "n5", "key": _key, "cap": 1, "heavy": true, "size": 2.0, "tag": "n5", "aw": aw,
					"burst": {"r": IDS.RN_BURST_R, "hit": "n5_burst", "key": _key + "b", "cap": 1, "fx": IDS.RB_LAND,
						"stop": IDS.RN_BURST_STOP, "trauma": IDS.RN_BURST_TRAUMA, "crater": 2.4}})
			_side(from4, dir4, t, aw, speed, turn, tmax, int(IDS.RN_SIDE[4]))
			_muzzle(from4, dir4, 2, aw, seg)
			Sfx.play("elem_bolt_cast", -4.0, 1.06)
			Sfx.play("thunder", -11.0, 1.35)
			if player.cam != null:
				player.cam.add_trauma(0.16)
			# 场上的雷影跟着各掷一道
			var pt: Vector3 = Proj.aim_of(t) if t != null else from4 + dir4 * 16.0
			kit.volley(t, pt)
	if i == 0:
		kit.ask("skills", "gate_sync", [t, aw, seg])      # 雷门还开着：每一段普攻门里都跟着射一轮
	_mark("shoot", {"seg": seg, "i": i, "tgt": t != null})


## 陪射的小矛：从主矢旁边一圈张开着出去，绕着拐回同一个人身上
func _side(from: Vector3, dir: Vector3, t: Node3D, aw: bool, speed: float, turn: float, tmax: float, n: int) -> void:
	var r := dir.cross(Vector3.UP)
	r = r.normalized() if r.length_squared() > 0.0001 else Vector3.RIGHT
	var u := r.cross(dir).normalized()
	for k in n:
		var ang := PI * (0.12 + 0.76 * float(k) / float(maxi(n - 1, 1))) if n > 1 else randf_range(0.3, 2.8)
		var off := r * cos(ang) + u * sin(ang)
		var d := (dir + off * 0.2).normalized()
		shots.fire({"from": from + off * 0.75, "dir": d, "target": t, "speed": speed * 0.8, "turn": turn, "turn_max": tmax, "hit": "n_side", "key": _key + "s", "cap": 4, "tag": "side",
				"aw": aw, "size": 0.75, "quiet": true, "mute": true, "delay": 0.02 + 0.02 * float(k)})


func _muzzle(from: Vector3, dir: Vector3, tier: int, aw: bool, seg: int) -> void:
	Rfx.muzzle(from, dir, tier, aw, float(kit.floor_y(from)))
	kit.fx_send(IDS.FX_RUSH, from, dir, IDS.roll(tier, 0, aw))
	if player.cam != null:
		player.cam.fov_punch(float(IDS.RN_FOV[seg]))


## 三段：一把五支成扇。每支先在自己那个方向的小锥里找人，找不到的：中间三支追主目标，外侧两支直飞
func _fan(t: Node3D, aw: bool, speed: float, turn: float, tmax: float) -> void:
	var from := _hand(true)
	var mid := _aim_dir(from, t)
	var n: int = IDS.RN_FAN_N
	var foes: Array = []
	for e: Node3D in Proj.targets(player.get_tree()):
		if Proj.alive(e) and not Proj.hidden(e) and e != player and Proj.aim_of(e).distance_to(from) <= IDS.RN_RANGE:
			foes.append(e)
	var half := deg_to_rad(IDS.RN_FAN_DEG) * 0.6
	for i in n:
		var k := float(i) - float(n - 1) * 0.5
		var dir := mid.rotated(Vector3.UP, -deg_to_rad(IDS.RN_FAN_DEG) * k).normalized()
		var own: Node3D = null
		var best := half
		for e: Node3D in foes:
			var ang := dir.angle_to((Proj.aim_of(e) - from).normalized())
			if ang < best:
				best = ang
				own = e
		if own == null and absf(k) <= 1.0:
			own = t
		shots.fire({"from": from, "dir": dir, "target": own, "speed": speed, "turn": turn * (1.0 if own != null else 0.0), "turn_max": tmax, "hit": "n3",
				"key": _key, "cap": IDS.RN_FAN_CAP, "tag": "n3", "aw": aw, "quiet": absf(k) > 1.0})
	_muzzle(from, mid, 1, aw, 2)
	Sfx.play("elem_bolt_cast", -6.0, 1.12)
	Sfx.play("elem_bolt_cast", -7.0, 1.09)


## 四段：朝天一掷（只是画面）→ 登记落雷
func _toss(t: Node3D, aw: bool) -> void:
	var from := _hand(true)
	var up := (Vector3.UP + _fwd() * 0.25).normalized()
	Rfx.dart_fly(from, from + up * TOSS_UP, IDS.RN_SPEED, 1.0, aw)
	kit.fx_send(IDS.FX_THROW, from, up * TOSS_UP, IDS.roll(IDS.THROW_DART, int(IDS.RN_SPEED * 0.5), aw))
	_muzzle(from, up, 1, aw, 3)
	var sky: Vector3 = (Proj.aim_of(t) if t != null else from + _fwd() * IDS.RN_RAIN_AHEAD) + Vector3.UP * 9.0
	Rfx.later(0.04, func() -> void: Rfx.gate(sky, Vector3.DOWN, 7.0, 0.75, aw))      # 目标头顶张开一枚雷印，矛从里面往下落
	Sfx.play("elem_bolt_cast", -6.0, 1.06)
	var point: Vector3 = Proj.aim_of(t) if t != null else _free_aim(from)["point"]
	if t == null and point.distance_to(from) > IDS.RN_RAIN_AHEAD:
		point = from + (point - from).normalized() * IDS.RN_RAIN_AHEAD
	_jobs.append({"t": IDS.RN_RAIN_LEAD, "left": IDS.RN_RAIN_N, "tgt": weakref(t) if t != null else null, "point": point, "key": _key, "aw": aw})


func _tick_jobs() -> void:
	if _jobs.is_empty() or _mdt <= 0.0:
		return
	var i := 0
	while i < _jobs.size():
		var j: Dictionary = _jobs[i]
		j["t"] = float(j["t"]) - _mdt
		while float(j["t"]) <= 0.0 and int(j["left"]) > 0:
			j["t"] = float(j["t"]) + IDS.RN_RAIN_GAP
			_rain_one(j)
			j["left"] = int(j["left"]) - 1
		if int(j["left"]) <= 0:
			_jobs.remove_at(i)
		else:
			i += 1


## 落一支：第一支正对着人，其余散在 RN_RAIN_R 米内；人在地面附近就落到地上
func _rain_one(j: Dictionary) -> void:
	var t := _ref(j.get("tgt"))
	var c: Vector3 = Proj.aim_of(t) if t != null else (j["point"] as Vector3)
	j["point"] = c
	# 头 RN_RAIN_CAP 支追着人落（第一支正中，其余偏一米多以内 —— 都在判定半径里），剩下的散在外圈
	var idx := IDS.RN_RAIN_N - int(j["left"])
	var to := c
	if idx > 0:
		var ang := randf() * TAU
		var rad := randf_range(0.5, 1.2) if idx < IDS.RN_RAIN_CAP else randf_range(2.0, IDS.RN_RAIN_R)
		to += Vector3(cos(ang), 0.0, sin(ang)) * rad
	var fy := float(kit.floor_y(to))
	if to.y - fy < 1.7:
		to.y = fy
	var from := to + Vector3(randf_range(-1.2, 1.2), IDS.RN_RAIN_UP, randf_range(-1.2, 1.2))
	shots.fire({"mode": "lob", "from": from, "to": to, "sec": RAIN_SEC, "tag": "n4", "aw": bool(j["aw"]),
			"burst": {"r": IDS.RN_RAIN_HIT_R, "hit": "n4", "key": str(j["key"]), "cap": IDS.RN_RAIN_CAP, "fx": IDS.RB_STRIKE, "trauma": 0.05}})
	stat["rain"] = int(stat["rain"]) + 1


# ================================================================ 界面 / 联机 / 预热

func btn_text(id: String) -> String:
	if id != "attack":
		return ""
	return "雷"


static func remote_fx(off: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> bool:
	if off != IDS.FX_THROW and off != IDS.FX_RUSH and off != IDS.FX_MELEE and off != IDS.FX_SPARE1:
		return false
	return Rfx.draw(off, pos, dir, roll)


static func warm_nodes() -> Array:
	return Rfx.warm_nodes()

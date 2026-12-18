extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「旋风破罡」的技能脚本（2026-12-02，凡阶 · 元素；设计 _tasks/inherit/xuanfeng_pogang/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 XuanfengPogangKit），air_melee._layer_moves = def_xuanfeng_pogang.DEF.moves。
## 招式都是 "show"：出手那一下（_layer_fx 的 phase "hit"）在这里放风刃 / 预警 / 化旋风 / 出枪 / 拔巨龙卷；之后的判定（风刃一路扫、风柱托人、
## 旋风身卷人 + 每 0.5 秒一下、龙卷枪钻过去、巨龙卷吸人 + 俯冲）都在 _tick 里按时间 / 位置算。画面在 xp_fx.gd / xp_wind.gd（本机和联机共用）。
##
## 核心规则「破罡」：每一道风打中人（_wind）叠一层（护体挡住也叠：_hit_one 返回 1），5 秒没新层就散；已经三层时下一道风「罡碎」：
## 这一下带 brk（破防）+ G_BONUS 单位、层数清零（头顶三个小风环炸掉，xp_badge.gd）。R 龙卷枪必定破防、每层 +R_STACK_U 并吃掉层数。
## 独有 3C「御风骑旋」：Q 旋风身期间 drive_move 接管移动（贴地 floor_y + 1.2、速度朝摇杆方向很慢地跟 —— 漂移、最快 15）、cam_req 拉远抬高轻摆、
## hurt_hook 清掉击退、attack_locked 锁 M1、触屏「攻」写「旋」、Q 写「散」（再按 = 提前散开一炸）、net_bits 第 17 位 = 旋风身（远端藏人换龙卷）。
## 延时的东西一律认 _gen（吃 / 结束 +1）；传承结束时托着的人放回地面、旋风身收掉。号段 2260~2289。故意不写 class_name。

const Def := preload("res://scripts/inherit/xuanfeng_pogang/def_xuanfeng_pogang.gd")
const Look := preload("res://scripts/inherit/xuanfeng_pogang/look_xuanfeng_pogang.gd")
const XpFx := preload("res://scripts/inherit/xuanfeng_pogang/xp_fx.gd")
const XpWind := preload("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
const XpBody := preload("res://scripts/inherit/xuanfeng_pogang/xp_body.gd")
const XpBadge := preload("res://scripts/inherit/xuanfeng_pogang/xp_badge.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

const FX0 := 2260
const FX_EAT := FX0 + 0       # 吃下 / 觉醒开场：pos 人，roll 1000 = 觉醒配色
const FX_END := FX0 + 1       # 散去：pos 人
const FX_BLADE := FX0 + 2     # 风刃一扇：pos 出手点，dir = 方向 × 射程，roll = 道数 + 1000 × 觉醒（道数 ≥ 8 = 千风刃：先绕身转再飞）
const FX_PILLAR := FX0 + 3    # 风柱：pos 落点（地面），dir = 要走的路（0 = 不走），roll = 高（个位）+ 10 × 秒数 × 10 + 1000 × 觉醒
const FX_GUARD := FX0 + 4     # 破罡层数：pos 目标，roll = 层数（9 = 罡碎）+ 1000 × 觉醒
const FX_SPEAR := FX0 + 5     # 龙卷枪：pos 起点，dir = 终点 − 起点，roll = 秒数 + 1000 × 觉醒
const FX_BURST := FX0 + 6     # 旋风身散开一炸 / 风暴眼：pos 人，roll = 半径 + 1000 × 觉醒
const FX_GIANT := FX0 + 7     # 九霄巨龙卷：pos 中心，roll = 拔起秒数
const FX_WARN := FX0 + 8      # 预警圈：pos 地面，roll = 半径 + 100 × 预警秒 × 10 + 1000 × 觉醒
const FX_RWIND := FX0 + 9     # 龙卷枪蓄势（0.3 秒前摇，PvP 读招）：pos 手前，dir = 朝向，roll = 秒数

# ---------- 数值（单位 = 英雄基数；熟练倍率在 _hit_one 里乘；觉醒 ×1.3 在 units() 里）----------
const G_MAX := 3              # 破罡几层罡碎
const G_LIFE := 5.0           # 几秒没新层就散
const G_BONUS := 0.2          # 罡碎那一下多打
const E_U := 0.3
const E_CAP := 0.6            # 同一人一扇最多吃两道
const E_N := 3
const E_SPREAD := 7.0         # 12-02 PvP 实测 12 → 7：±12° 时 8 米外真人只吃得到中间一道（0.3）；±7° 中距离吃两道（封顶 0.6）
const E_W := 1.3              # 风刃半宽（2.6 米宽）
const E_SPD := 40.0
const E_RANGE := 20.0
const AE_N := 8
const AE_ORBIT := 0.6
const AE_ORBIT_R := 2.4
const AE_TOUCH_U := 0.1
const AE_U := 0.25
const AE_CAP := 0.75          # 同一人最多三道
const AE_SPD := 34.0
const AE_LIFE := 1.3
const Z_U := 0.6
const Z_RANGE := 16.0
const Z_FWD := 10.0
const Z_R := 2.5              # 12-02 PvP 实测 3 → 2.5：半径 3 时看到圈就横走也走不出去（木偶落后 0.1~0.2 秒），DESIGN 写的「走出去」不成立
const Z_WARN := 0.5            # 12-02 PvP 实测 0.4 → 0.5：0.4 时真人横走出圈一回过一回不过（木偶落后 0.1~0.2 秒）
const Z_H := 6.0
const Z_LIFT := 5.0
const Z_HOLD := 0.8
const Z_PHOLD := 0.5
const AZ_TU := 0.2
const AZ_MAX := 5
const AZ_TICK := 0.5
const AZ_DUR := 2.5
const AZ_SPD := 7.0
const AZ_R := 2.6
const AZ_LIFT := 3.5
const Q_DUR := 3.5
const Q_PULL_R := 4.5
const Q_PULL_V := 6.0
const Q_IN_R := 2.5
const Q_TICK := 0.5
const Q_TU := 0.1
const Q_CAP := 0.5
const Q_SPD := 15.0
const Q_RATE := 2.0           # 速度跟摇杆的快慢（1 − e^(−k·dt)）：越小越「甩不住」（DESIGN 起点 2.5 → 2.0：打 90° 后 0.4 秒只转过 ~52°）
const Q_H := 1.2
const Q_BURST_U := 0.2
const Q_BURST_R := 3.0
const AQ_DUR := 5.0
const AQ_PULL_R := 6.5
const AQ_IN_R := 3.2
const AQ_TU := 0.12
const AQ_CAP := 0.72
const AQ_MAXH := 12.0
const R_LEN := 14.0
const R_T := 0.4
const R_W := 1.6
const R_U := 0.66
const R_STACK_U := 0.1
const AR_U := 1.8
const AR_RISE := 1.2
const AR_DIVE := 0.3
const AR_H := 14.0
const AR_PULL_R := 12.0
const AR_HIT_R := 7.5

## 给走查 / 界面读的（每招 [平时, 觉醒] 的单体伤害单位上限）
const U := [[E_CAP, AE_CAP], [Z_U, AZ_TU * float(AZ_MAX)], [Q_CAP, AQ_CAP], [R_U, AR_U]]

var _stk := {}                # 目标 instance_id → {"wr", "n", "t"}：破罡层数
var _caps := {}               # "招_批号_目标" → 这一批已经打了多少单位
var _cast_n := 0
var _blades: Array = []       # 飞着的风刃（判定）
var _pills: Array = []        # 风柱（等预警 / 托人 / 追人）
var _holds: Array = []        # 被托在半空的（能直接挪位置的目标）
var _whirl := {}              # 旋风身
var _spear := {}              # 龙卷枪飞行中
var _giant := {}              # 九霄巨龙卷
var _gust_t := 0.0
var _r_aim := Vector3.ZERO    # 龙卷枪的方向：蓄势开始那一刻定（12-02 PvP 实测：原来出枪那一刻重新瞄，前摇里闪开也会被追着瞄上）
var _rq_t := 0.0


func _st(key: String, add := 1) -> void:
	stat[key] = int(stat.get(key, 0)) + add


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _spear.is_empty() or not _giant.is_empty():
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("xp42_ae" if aw else "xp42_e", _tgt(E_RANGE + 2.0), false, false)
		1:
			return air.kit_move("xp42_az" if aw else "xp42_z", _tgt(Z_RANGE), false, false)
		2:
			if not _whirl.is_empty():
				return false
			return air.kit_move("xp42_aq" if aw else "xp42_q", _tgt(10.0), false, false)
		3:
			return air.kit_move("xp42_ar" if aw else "xp42_r", _tgt(R_LEN + 2.0), false, false)
	return false


## 旋风身中：Q = 提前散开（一炸，不走冷却）；R = 收身直接出枪 / 终结
func press(i: int) -> void:
	if not _whirl.is_empty() and _fruit_on():
		if i == 2:
			_whirl_end(true)
			return
		if i == 3 and skill_ready(3):
			_whirl_end(false)
	super.press(i)


func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	if phase == "start" and tag == "r":
		# 前摇 0.3 秒：身前风往里收成一根锥（压迫六步的「蓄势」，也是给对面看的读招）
		var f := aim_dir(_tgt(R_LEN + 2.0))
		# 放在人右上方一点（正前方会被人自己挡住：镜头在身后）
		var sd := f.cross(Vector3.UP).normalized() if f.cross(Vector3.UP).length_squared() > 1e-4 else Vector3.RIGHT
		var at := player.center() + f * 0.8 + sd * 0.7 + Vector3.UP * 0.6
		_r_aim = f
		XpFx.spear_windup(at, f, 0.3, false)
		HeroFx.send(player, FX_RWIND, at, f, 0.3)
		Sfx.play("elem_wind_cast", -6.0, 0.83)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_fx_eat(move_aw(id))
		"awk":
			_fx_eat(true)
		"e":
			_blade_fan(false)
		"ae":
			_blade_orbit()
		"z":
			_pillar_cast(false)
		"az":
			_pillar_cast(true)
		"q":
			_whirl_begin(false)
		"aq":
			_whirl_begin(true)
		"r":
			_spear_begin()
		"ar":
			_giant_begin()


# ---------- 小工具 ----------

func _hand() -> Vector3:
	var rig: Variant = player.air.get("rig")
	if rig != null and is_instance_valid(rig) and (rig as Object).has_method("hand_pos"):
		return (rig as Object).call("hand_pos")
	return player.center() + aim_dir() * 0.5 + Vector3.UP * 0.3


func _tgt(r: float) -> Node3D:
	var t: Variant = player.air.target
	if t != null and is_instance_valid(t) and Proj.alive(t as Node3D) and Proj.aim_of(t as Node3D).distance_to(player.center()) - Proj.body_r(t as Node3D) <= r:
		return t as Node3D
	return near_target(r)


func _gpos(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_y(p), p.z)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## 能直接挪位置的目标（地上的木桩、本机的野怪）；真人 / 联机木偶 / 空战 AI / 浮空木桩靠击退
func _draggable(e: Node3D) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if e is EnemyDummy:
		return int((e as EnemyDummy).kind) == 0
	if e.has_method("pvp_peer") or e.has_method("time_to_hit"):
		return false
	var pv: Variant = e.get("puppet")
	if pv is bool and bool(pv):
		return false
	return true


func _pushable(e: Node3D) -> bool:
	return e != null and is_instance_valid(e) and (e.has_method("pvp_peer") or e.has_method("time_to_hit"))


# ---------- 破罡 ----------

func stacks_of(e: Node3D) -> int:
	if e == null or not is_instance_valid(e):
		return 0
	var s: Variant = _stk.get(e.get_instance_id())
	return int((s as Dictionary)["n"]) if s is Dictionary else 0


## 走查用：直接摆层数
func set_stacks(e: Node3D, n: int) -> void:
	if e == null:
		return
	if n <= 0:
		_stk.erase(e.get_instance_id())
	else:
		_stk[e.get_instance_id()] = {"wr": weakref(e), "n": mini(n, G_MAX), "t": G_LIFE}
	XpBadge.show_on(e, n, _look_aw())


func _add_stack(e: Node3D, aw: bool) -> void:
	var n := mini(stacks_of(e) + 1, G_MAX)
	_stk[e.get_instance_id()] = {"wr": weakref(e), "n": n, "t": G_LIFE}
	XpBadge.show_on(e, n, aw)
	HeroFx.send(player, FX_GUARD, Proj.aim_of(e), Vector3.UP, float(n) + (1000.0 if aw else 0.0))
	_st("stack")


## 罡碎 / 被龙卷枪吃掉：层数清零、头顶小风环炸掉
func _break(e: Node3D, aw: bool, shatter := true) -> void:
	_stk.erase(e.get_instance_id())
	var b := XpBadge.of(e)
	if b != null:
		b.call("pop")
	if shatter:
		var at := Proj.aim_of(e)
		XpFx.break_fx(at, aw)
		HeroFx.send(player, FX_GUARD, at, Vector3.UP, 9.0 + (1000.0 if aw else 0.0))
		Sfx.play("guard_break", -6.0, 1.2)
		_st("break")


func _tick_stacks(dt: float) -> void:
	for key: Variant in _stk.keys():
		var s: Dictionary = _stk[key]
		var e: Variant = (s["wr"] as WeakRef).get_ref()
		s["t"] = float(s["t"]) - dt
		if e == null or not is_instance_valid(e) or not Proj.alive(e as Node3D) or float(s["t"]) <= 0.0:
			_stk.erase(key)
			if e != null and is_instance_valid(e):
				var b := XpBadge.of(e as Node3D)
				if b != null:
					b.call("pop")


## 一道风打中 e：u 单位；cap_key / cap：同一批同一人封顶；已经 G_MAX 层 = 罡碎（破防 + G_BONUS）。stack = 这一下叠不叠层。
## 返回 _hit_one 的结果（-1 = 没打 / 封顶了）
func _wind(e: Node3D, u: float, info: Dictionary, aw: bool, cap_key := "", cap := 0.0, stack := true) -> int:
	if e == null or not is_instance_valid(e) or not Proj.alive(e):
		return -1
	var uu := u
	var key := ""
	if cap_key != "" and cap > 0.0:
		key = "%s_%d" % [cap_key, e.get_instance_id()]
		var done := float(_caps.get(key, 0.0))
		if done >= cap - 0.001:
			return -1
		uu = minf(u, cap - done)
	var one := info.duplicate()
	var brk := stacks_of(e) >= G_MAX
	var add := uu
	if brk:
		add += G_BONUS
		one["brk"] = true
		one["heavy"] = true
	one["dmg"] = units(add)
	var ec := Proj.aim_of(e)
	if not one.has("dir") or (one["dir"] as Vector3) == Vector3.ZERO:
		var d := ec - player.center()
		one["dir"] = d.normalized() if d.length_squared() > 0.01 else Vector3.UP
	one["contact"] = ec - (one["dir"] as Vector3) * minf(Proj.body_r(e), 0.8)
	var r := _hit_one(e, one)
	if r == 0 or r == 1:
		if key != "":
			_caps[key] = float(_caps.get(key, 0.0)) + uu
		if brk:
			_break(e, aw)
		elif stack:
			_add_stack(e, aw)
		if r == 1:
			_st("blocked")
		_st("wind_hit")
	return r


func _new_cast(tag: String) -> String:
	_cast_n += 1
	if _caps.size() > 256:
		_caps.clear()
	return "%s%d" % [tag, _cast_n]


# ---------- 吃下 / 觉醒开场 ----------

func _fx_eat(aw: bool) -> void:
	XpFx.eat_burst(player.center(), aw)
	var b := XpBody.of(player.hero)
	if b != null:
		for w: Variant in b.get("_minis"):
			if is_instance_valid(w):
				w.call("flash", 0.9, 0.35)
	HeroFx.send(player, FX_EAT, player.center(), Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_wind_cast", -6.0, 0.91)


func intro_cine(_cine: Node) -> void:
	if player == null or player.hero == null:
		return
	XpFx.eat_burst(player.center(), _look_aw())


# ---------- E 风刃 ----------

func _blade_fan(aw: bool) -> void:
	var t := _tgt(E_RANGE + 2.0)
	var dir := aim_dir(t)
	var from := player.center() + _flat(dir).normalized() * 0.6
	var key := _new_cast("e")
	for i in E_N:
		var off := lerpf(-E_SPREAD, E_SPREAD, float(i) / float(E_N - 1))
		var d := dir.rotated(Vector3.UP, deg_to_rad(off)).normalized()
		_blades.append({"p0": from + d * 0.6, "d": d, "spd": E_SPD, "len": E_RANGE, "t": 0.0, "hit": [], "key": key, "u": E_U, "cap": E_CAP,
				"aw": aw, "w": E_W, "mode": "line"})
	XpFx.blade_fan(from, dir, E_N, E_SPREAD, E_RANGE, E_SPD, aw)
	HeroFx.send(player, FX_BLADE, from, dir * E_RANGE, float(E_N) + (1000.0 if aw else 0.0))
	player.cam.fov_punch(3.0)
	player.cam.add_trauma(0.06)
	Sfx.play("elem_wind_cast", -6.0, 1.07)
	Sfx.play("elem_wind_cast", -8.0, 0.94)
	_st("e")


## 觉醒 E 千风刃：八道风刃绕身转 AE_ORBIT 秒（碰到的人 0.1），再各自飞向最近的敌人
func _blade_orbit() -> void:
	var key := _new_cast("ae")
	var f := aim_dir(_tgt(30.0))
	for i in AE_N:
		var vis := XpFx.blade_node(true, 0.85)
		Vfx.root.add_child(vis)
		vis.global_position = player.center()
		_blades.append({"mode": "orbit", "a0": TAU * float(i) / float(AE_N), "t": 0.0, "key": key, "aw": true, "vis": vis, "hit": [],
				"p": player.center(), "d": f, "goal": null, "k": i})
	HeroFx.send(player, FX_BLADE, player.center(), f * 20.0, float(AE_N) + 1000.0)
	QiFx.wave(player.center(), AE_ORBIT_R * 1.4, XpFx.main(true), 0.4, true, 0.05)
	Sfx.play("elem_wind_cast", -5.0, 0.97)
	_st("ae")


func _tick_blades(dt: float) -> void:
	if _blades.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for b: Dictionary in _blades.duplicate():
		b["t"] = float(b["t"]) + dt
		match str(b["mode"]):
			"line":
				var s0 := minf(float(b["spd"]) * (float(b["t"]) - dt), float(b["len"]))
				var s1 := minf(float(b["spd"]) * float(b["t"]), float(b["len"]))
				var p0: Vector3 = b["p0"]
				var d: Vector3 = b["d"]
				var a := p0 + d * maxf(s0, 0.0)
				var c := p0 + d * s1
				for e in tg:
					if (b["hit"] as Array).has(e) or not Proj.alive(e):
						continue
					var ec := Proj.aim_of(e)
					var q := Geometry3D.get_closest_point_to_segment(ec, a, c)
					if q.distance_to(ec) <= float(b["w"]) + Proj.body_r(e):
						(b["hit"] as Array).append(e)
						if _wind(e, float(b["u"]), {"kb": 3.5, "stun": 0.3, "pstun": 0.25, "ranged": true, "dir": d}, bool(b["aw"]), str(b["key"]), float(b["cap"])) >= 0:
							Vfx.space_ring(ec, 1.2, XpFx.main(bool(b["aw"])), 0.3, 0.04)
				if s1 >= float(b["len"]) - 0.01:
					_blades.erase(b)
			"orbit":
				var vis: Variant = b["vis"]
				var c2 := player.center()
				var a2 := float(b["a0"]) + float(b["t"]) * 9.0
				var p := c2 + Vector3(cos(a2), 0.15 * sin(a2 * 2.0), sin(a2)) * AE_ORBIT_R
				var tang := Vector3(-sin(a2), 0.0, cos(a2))
				b["p"] = p
				if vis != null and is_instance_valid(vis):
					(vis as Node3D).global_transform = Transform3D(CgFx.arc_basis(tang, Vector3.UP), p)
				for e in tg:
					if not Proj.alive(e):
						continue
					if Proj.aim_of(e).distance_to(p) <= 0.9 + Proj.body_r(e):
						_wind(e, AE_TOUCH_U, {"kb": 2.0, "stun": 0.2, "pstun": 0.15, "ranged": true, "dir": tang}, true, str(b["key"]) + "o", AE_TOUCH_U, false)
				if float(b["t"]) >= AE_ORBIT:
					b["mode"] = "home"
					b["t"] = 0.0
					b["d"] = tang
					# 挑目标：近的先分，八道轮着分到每个人身上
					var near: Array = []
					for e in tg:
						if Proj.alive(e) and Proj.aim_of(e).distance_to(c2) < 30.0:
							near.append(e)
					near.sort_custom(func(x: Node3D, y: Node3D) -> bool: return Proj.aim_of(x).distance_to(c2) < Proj.aim_of(y).distance_to(c2))
					if not near.is_empty():
						var gt: Node3D = near[int(b["k"]) % near.size()]
						b["goal"] = weakref(gt)
						# 一出手就半朝着目标（顺着绕圈的切线甩出去、再拐过去）
						var to0 := Proj.aim_of(gt) - p
						if to0.length_squared() > 0.01:
							b["d"] = (tang * 0.5 + to0.normalized()).normalized()
					else:
						var fw: Vector3 = _flat(player.air._fwd()).normalized()
						b["d"] = fw.rotated(Vector3.UP, (float(int(b["k"])) - 3.5) * 0.12)
					Sfx.play("elem_wind_cast", -12.0, 1.15)
			"home":
				var vis3: Variant = b["vis"]
				var p3: Vector3 = b["p"]
				var d3: Vector3 = b["d"]
				var gw: Variant = b["goal"]
				var goal: Variant = (gw as WeakRef).get_ref() if gw is WeakRef else null
				if goal != null and is_instance_valid(goal) and Proj.alive(goal as Node3D):
					var to := Proj.aim_of(goal as Node3D) - p3
					d3 = d3.slerp(to.normalized(), minf(1.0, dt * 14.0)).normalized() if to.length_squared() > 0.01 else d3
				var p4 := p3 + d3 * AE_SPD * dt
				b["p"] = p4
				b["d"] = d3
				if vis3 != null and is_instance_valid(vis3):
					var side := d3.cross(Vector3.UP)
					(vis3 as Node3D).global_transform = Transform3D(CgFx.arc_basis(d3, side if side.length_squared() > 1e-4 else Vector3.RIGHT), p4)
				var done := false
				for e in tg:
					if not Proj.alive(e):
						continue
					var ec2 := Proj.aim_of(e)
					if Geometry3D.get_closest_point_to_segment(ec2, p3, p4).distance_to(ec2) <= 0.9 + Proj.body_r(e):
						if _wind(e, AE_U, {"kb": 4.0, "stun": 0.3, "pstun": 0.25, "ranged": true, "dir": d3}, true, str(b["key"]), AE_CAP) >= 0:
							Vfx.space_ring(ec2, 1.2, XpFx.main(true), 0.3, 0.045)
							done = true
							break
				if done or float(b["t"]) >= AE_LIFE:
					if vis3 != null and is_instance_valid(vis3):
						_fade_blade(vis3 as Node3D)
					_blades.erase(b)


func _fade_blade(n: Node3D) -> void:
	var arc := n.get_node_or_null("Arc") as MeshInstance3D
	if arc == null:
		n.queue_free()
		return
	var m := arc.material_override as ShaderMaterial
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.18)
	tw.tween_property(n, "scale", Vector3.ONE * 1.3, 0.18)
	tw.chain().tween_callback(n.queue_free)


func _clear_blades() -> void:
	for b: Dictionary in _blades:
		var v: Variant = b.get("vis")
		if v != null and is_instance_valid(v):
			(v as Node).queue_free()
	_blades.clear()


# ---------- Z 卷风柱 / 觉醒 Z 龙卷柱 ----------

func _pillar_cast(aw: bool) -> void:
	var key := _new_cast("az" if aw else "z")
	if aw:
		var fw := _flat(aim_dir(_tgt(Z_RANGE))).normalized()
		if fw.length_squared() < 0.01:
			fw = _flat(player.air._fwd()).normalized()
		var g := _gpos(player.global_position + fw * 3.0)
		var node := XpFx.pillar(g, Z_H, AZ_DUR + 0.15, true)
		var goal := _tgt(25.0)
		var path := Vector3.ZERO
		if goal != null:
			path = _flat(goal.global_position - g)
			path = path.limit_length(AZ_SPD * AZ_DUR)
		_pills.append({"g": g, "p": g, "t": 0.0, "fire": 0.0, "fired": true, "aw": true, "node": node, "key": key, "tick": 0.05, "n": {}, "gen": _gen, "moving": true})
		HeroFx.send(player, FX_PILLAR, g, path, float(int(Z_H)) + 10.0 * roundf(AZ_DUR * 10.0) + 1000.0)
		Sfx.play("inh_xuanfeng_pogang_sig", 0.0)
		Sfx.play("quake", -10.0, 1.4)
		player.cam.add_trauma(0.15)
		_st("az")
		return
	var t := _tgt(Z_RANGE)
	var g2: Vector3
	if t != null:
		g2 = _gpos(t.global_position)
	else:
		g2 = _gpos(player.global_position + _flat(player.air._fwd()).normalized() * Z_FWD)
	var ring := XpFx.warn(g2, Z_R, Z_WARN, false)
	_pills.append({"g": g2, "p": g2, "t": 0.0, "fire": Z_WARN, "fired": false, "aw": false, "node": null, "ring": ring, "key": key, "gen": _gen, "moving": false})
	HeroFx.send(player, FX_WARN, g2, Vector3.UP, Z_R + 100.0 * roundf(Z_WARN * 10.0))
	Sfx.play("elem_wind_cast", -8.0, 0.88)
	_st("z")


func _tick_pillars(dt: float) -> void:
	if _pills.is_empty():
		return
	var tg := Proj.targets(player.get_tree())
	for pl: Dictionary in _pills.duplicate():
		if int(pl["gen"]) != _gen:
			_pills.erase(pl)
			continue
		pl["t"] = float(pl["t"]) + dt
		if not bool(pl["moving"]):
			if not bool(pl["fired"]) and float(pl["t"]) >= float(pl["fire"]):
				pl["fired"] = true
				_pillar_fire(pl, tg)
			if bool(pl["fired"]) and float(pl["t"]) > float(pl["fire"]) + Z_HOLD + 0.6:
				_pills.erase(pl)
			continue
		# 觉醒 Z：追最近的敌人走，托住范围里的人，每 AZ_TICK 一下
		var p: Vector3 = pl["p"]
		var near: Node3D = null
		var bd := 30.0
		for e in tg:
			if not Proj.alive(e):
				continue
			var dd := _flat(e.global_position - p).length()
			if dd < bd:
				bd = dd
				near = e
		if near != null and bd > 0.4:
			var step := _flat(near.global_position - p).limit_length(AZ_SPD * dt)
			p += step
			p.y = floor_y(p)
			pl["p"] = p
		var node: Variant = pl["node"]
		if node != null and is_instance_valid(node):
			(node as Node3D).global_position = p
		pl["tick"] = float(pl["tick"]) - dt
		var last := float(pl["t"]) >= AZ_DUR
		if float(pl["tick"]) <= 0.0 or last:
			pl["tick"] = AZ_TICK
			var nmap: Dictionary = pl["n"]
			for e in tg:
				if not Proj.alive(e):
					continue
				var ec: Vector3 = e.global_position
				if _flat(ec - p).length() > AZ_R + Proj.body_r(e) or ec.y - p.y > Z_H + 1.0 or ec.y < p.y - 1.5:
					continue
				var id := e.get_instance_id()
				var k := int(nmap.get(id, 0))
				if k >= AZ_MAX:
					continue
				nmap[id] = k + 1
				var drag := _draggable(e)
				var info := {"kb": (14.0 if last else 3.0) if not drag else 0.0, "stun": 0.7, "pstun": 0.45, "ranged": true, "dir": Vector3.UP if last else (_flat(p - ec).normalized() + Vector3.UP * 0.6).normalized(),
						"launch": "up" if (last and not drag) else ""}
				if _wind(e, AZ_TU, info, true, str(pl["key"]), AZ_TU * float(AZ_MAX), k == 0 or last) >= 0:
					_st("az_tick")
					if drag:
						_hold(e, AZ_LIFT, 0.0 if last else AZ_TICK + 0.1, pl)
			if last:
				_release_holds(pl)
				if node != null and is_instance_valid(node):
					(node as Node).call("flash", 0.8, 0.25)
				_pills.erase(pl)


func _pillar_fire(pl: Dictionary, tg: Array) -> void:
	var g: Vector3 = pl["g"]
	var aw := bool(pl["aw"])
	var ring: Variant = pl.get("ring")
	if ring != null and is_instance_valid(ring):
		(ring as Node).queue_free()
	pl["node"] = XpFx.pillar(g, Z_H, Z_HOLD + 0.25, aw)
	HeroFx.send(player, FX_PILLAR, g, Vector3.ZERO, float(int(Z_H)) + 10.0 * roundf((Z_HOLD + 0.25) * 10.0) + (1000.0 if aw else 0.0))
	var hits := 0
	for e in tg:
		if not Proj.alive(e):
			continue
		var ec: Vector3 = e.global_position
		if _flat(ec - g).length() > Z_R + Proj.body_r(e) or ec.y - g.y > Z_H or ec.y < g.y - 1.5:
			continue
		var drag := _draggable(e)
		# 真人 / 联机木偶：往上掀 7 + 硬直 Z_PHOLD（12-02 PvP 实测：原来 13 的「击飞」会让他进起身保护，空中 E / R 全打空，标准连段接不上）
		var info := {"kb": 0.0 if drag else 9.0, "stun": Z_HOLD + 0.25, "pstun": Z_PHOLD, "ranged": true, "dir": Vector3.UP, "launch": ""}
		if _wind(e, Z_U, info, aw, str(pl["key"]), Z_U) >= 0:
			hits += 1
			if drag:
				_hold(e, Z_LIFT, Z_HOLD, null, g)
	blast(g, 1.2, 0.35)
	player.cam.add_trauma(0.12 if hits == 0 else 0.22)
	if hits > 0:
		Combat.hitstop(0.04, 0.03)
	Sfx.play("elem_wind_cast", -4.0, 0.88)
	Sfx.play("quake", -12.0, 1.5)
	_st("z_hit" if hits > 0 else "z_miss")


## 托起来：e 升到离地 lift 米、托 hold 秒、落回地面。pl = 跟着哪根风柱走（觉醒 Z）；axis = 往这根轴靠
func _hold(e: Node3D, lift: float, hold: float, pl: Variant = null, axis := Vector3.INF) -> void:
	for h: Array in _holds:
		var o: Variant = (h[0] as WeakRef).get_ref()
		if o == e:
			h[3] = 0.0 if float(h[3]) > 0.22 else float(h[3])
			h[4] = maxf(float(h[4]), hold)
			h[6] = pl
			return
	var base := e.global_position
	_holds.append([weakref(e), base, lift, 0.0, hold, axis, pl, _gen])


func _release_holds(pl: Variant) -> void:
	for h: Array in _holds:
		if h[6] == pl:
			h[4] = 0.0
			h[3] = maxf(float(h[3]), 0.22)


func holds_n() -> int:
	return _holds.size()


func _tick_holds(dt: float) -> void:
	for k in range(_holds.size() - 1, -1, -1):
		var h: Array = _holds[k]
		var e: Variant = (h[0] as WeakRef).get_ref()
		if e == null or not is_instance_valid(e) or int(h[7]) != _gen:
			_holds.remove_at(k)
			continue
		var n := e as Node3D
		h[3] = float(h[3]) + dt
		var t := float(h[3])
		var up_t := 0.22
		var hold := float(h[4])
		var down_t := 0.3
		var base: Vector3 = h[1]
		var pl: Variant = h[6]
		if pl is Dictionary:
			var pp: Vector3 = (pl as Dictionary)["p"]
			base = base.lerp(Vector3(pp.x, base.y, pp.z), minf(1.0, dt * 6.0))
			h[1] = base
		var ax: Vector3 = h[5]
		if ax != Vector3.INF:
			base = base.lerp(Vector3(ax.x, base.y, ax.z), minf(1.0, dt * 2.0))
			h[1] = base
		var fy := floor_y(base)
		var top := fy + float(h[2])
		var y: float
		if t < up_t:
			var u := t / up_t
			y = lerpf(base.y, top, 1.0 - (1.0 - u) * (1.0 - u))
		elif t < up_t + hold:
			y = top + sin((t - up_t) * 7.0) * 0.15
		else:
			var u2 := clampf((t - up_t - hold) / down_t, 0.0, 1.0)
			y = lerpf(top, fy, u2 * u2)
			if u2 >= 1.0:
				n.global_position = Vector3(base.x, fy, base.z)
				_holds.remove_at(k)
				continue
		n.global_position = Vector3(base.x, y, base.z)


func _drop_all_holds() -> void:
	for h: Array in _holds:
		var e: Variant = (h[0] as WeakRef).get_ref()
		if e != null and is_instance_valid(e):
			var b: Vector3 = h[1]
			(e as Node3D).global_position = Vector3(b.x, floor_y(b), b.z)
	_holds.clear()


# ---------- Q 旋风身（独有 3C：御风骑旋）----------

func whirl_on() -> bool:
	return not _whirl.is_empty()


func whirl_info() -> Dictionary:
	return _whirl


func _whirl_begin(aw: bool) -> void:
	_whirl = {"t": 0.0, "dur": AQ_DUR if aw else Q_DUR, "aw": aw, "tick": Q_TICK * 0.5, "n": {}, "key": _new_cast("aq" if aw else "q"),
			"pull_r": AQ_PULL_R if aw else Q_PULL_R, "in_r": AQ_IN_R if aw else Q_IN_R, "tu": AQ_TU if aw else Q_TU, "cap": AQ_CAP if aw else Q_CAP,
			"h": Q_H, "vel": Vector3.ZERO, "pulse": 0.0, "gen": _gen}
	XpBody.set_whirl(player.hero, true, aw)
	QiFx.wave(_gpos(player.global_position) + Vector3.UP * 0.1, 4.0, XpFx.main(aw), 0.4, false, 0.05)
	Vfx.dust(_gpos(player.global_position) + Vector3.UP * 0.1, 10, 5.0, 1.2)
	Sfx.play("elem_wind_cast", -4.0, 0.86)
	player.cam.add_trauma(0.12)
	_st("q")


func _whirl_end(burst: bool) -> void:
	if _whirl.is_empty():
		return
	var aw := bool(_whirl["aw"])
	var key := str(_whirl["key"])
	_whirl = {}
	if burst:
		var c := player.center()
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var d := Proj.aim_of(e) - c
			if _flat(d).length() > Q_BURST_R + Proj.body_r(e) or absf(d.y) > 3.5:      # 圆柱（同旋风身的判定）
				continue
			_wind(e, Q_BURST_U, {"kb": 10.0, "stun": 0.4, "pstun": 0.3, "ranged": true, "dir": (_flat(d).normalized() + Vector3.UP * 0.25).normalized()}, aw, key + "b", Q_BURST_U)
		XpFx.burst(c, Q_BURST_R, aw)
		HeroFx.send(player, FX_BURST, c, Vector3.UP, Q_BURST_R + (1000.0 if aw else 0.0))
		player.cam.add_trauma(0.2)
		Sfx.play("fist_boom", -6.0, 1.3)
		_st("q_burst")
	XpBody.set_whirl(player.hero, false, aw)
	_st("q_end")


func drive_move(dt: float, want: Vector3) -> Variant:
	if _whirl.is_empty() or not _fruit_on():
		return null
	var aw := bool(_whirl["aw"])
	var sd := stick_dir(true)
	var hv := _flat(player.velocity)
	hv = hv.lerp(sd * Q_SPD, 1.0 - exp(-Q_RATE * dt))
	hv = hv.limit_length(Q_SPD)
	var fy := floor_y(player.global_position)
	if aw:
		var h := float(_whirl["h"])
		h = clampf(h + want.y / maxf(Player.AIR_SPEED, 1.0) * 7.0 * dt, Q_H, AQ_MAXH)
		_whirl["h"] = h
	var want_y := fy + float(_whirl["h"])
	var vy := clampf((want_y - player.global_position.y) * 7.0, -18.0, 18.0)
	if player.st != Player.St.AIR:
		vy = -2.0
	if hv.length() > 0.6:
		player.air.face_yaw = atan2(-hv.x, -hv.z)
		player.air.has_face = true
	_whirl["vel"] = hv
	return Vector3(hv.x, vy, hv.z)


func _tick_whirl(dt: float) -> void:
	if _whirl.is_empty():
		return
	if int(_whirl["gen"]) != _gen or player.dead:
		_whirl_end(false)
		return
	_whirl["t"] = float(_whirl["t"]) + dt
	var aw := bool(_whirl["aw"])
	if float(_whirl["t"]) >= float(_whirl["dur"]):
		_whirl_end(false)
		return
	Sfx.loop("xp_whirl", "elem_wind_loop", -2.0, 1.0, 0.15)
	var c := player.center()
	var tg := Proj.targets(player.get_tree())
	var pull_r := float(_whirl["pull_r"])
	var in_r := float(_whirl["in_r"])
	_whirl["pulse"] = float(_whirl["pulse"]) - dt
	var pulse := float(_whirl["pulse"]) <= 0.0
	if pulse:
		_whirl["pulse"] = 0.5
	for e in tg:
		if not Proj.alive(e):
			continue
		var ec: Vector3 = e.global_position
		var d := _flat(c - ec)
		var dh := d.length()
		if dh > pull_r + Proj.body_r(e) or absf(Proj.aim_of(e).y - c.y) > (8.0 if aw else 4.0):
			continue
		if _draggable(e):
			var mv := d.normalized() * minf(Q_PULL_V * dt, maxf(dh - 1.0, 0.0)) if dh > 0.01 else Vector3.ZERO
			var np := ec + mv
			if aw:
				np.y = move_toward(np.y, maxf(player.global_position.y - 0.6, floor_y(np)), 6.0 * dt)
			e.global_position = np
		elif pulse and dh > in_r and _pushable(e) and not e.has_method("pvp_peer"):
			# 本机的空战 AI 靠 0 伤害的击退卷进来；真人卷不动（擂台 / 联机把 0 伤害的命中包丢掉，带伤害又会每 0.5 秒硬直一次）—— 旋风身要开着撞上去
			_hit_one(e, {"dmg": 0.0, "kb": 6.0, "stun": 0.05, "pstun": 0.0, "ranged": true, "dir": (d.normalized() + Vector3.UP * 0.1).normalized()})
	_whirl["tick"] = float(_whirl["tick"]) - dt
	if float(_whirl["tick"]) <= 0.0:
		_whirl["tick"] = Q_TICK
		var nmap: Dictionary = _whirl["n"]
		for e in tg:
			if not Proj.alive(e):
				continue
			var ec2 := Proj.aim_of(e)
			var dv := ec2.y - c.y
			# 按圆柱判（旋风是一根柱子；12-02 PvP 实测：真人浮在 3 米、旋风贴地 1.2 米，按球判一下都打不到）
			if _flat(ec2 - c).length() > in_r + Proj.body_r(e) or dv > (6.0 if aw else 3.5) or dv < -2.5:
				continue
			var id := e.get_instance_id()
			var k := int(nmap.get(id, 0))
			var toward := (c - ec2)
			if _wind(e, float(_whirl["tu"]), {"kb": 2.0, "stun": 0.35, "pstun": 0.25, "ranged": true, "dir": toward.normalized() if toward.length_squared() > 0.01 else Vector3.UP},
					aw, str(_whirl["key"]), float(_whirl["cap"]), k % 2 == 1) >= 0:
				nmap[id] = k + 1
				_st("q_tick")
	_gust_t -= dt
	if _gust_t <= 0.0:
		_gust_t = 0.42
		Sfx.play("elem_wind_cast", -15.0, lerpf(1.0, 0.5 + randf() * 0.1, 0.3))


# ---------- R 破罡龙卷枪 ----------

func spear_on() -> bool:
	return not _spear.is_empty()


func _spear_begin() -> void:
	var t := _tgt(R_LEN + 2.0)
	var dir := aim_dir(t) if _r_aim == Vector3.ZERO else _r_aim
	_r_aim = Vector3.ZERO
	if dir.y < -0.5:
		dir = (dir + Vector3.UP * 0.4).normalized()
	var from := player.global_position
	var to := from + dir * R_LEN
	to.y = maxf(to.y, floor_y(to) + 0.2)
	var aw := false
	_spear = {"from": from, "to": to, "t": 0.0, "T": R_T, "hit": [], "last": player.center(), "gen": _gen, "aw": aw, "ring": 0.0}
	var up := Vector3.UP * (player.center().y - from.y)
	XpFx.spear(from + up, to + up, R_T, aw)
	HeroFx.send(player, FX_SPEAR, from + up, to - from, R_T + (1000.0 if aw else 0.0))
	# 沿路犁一道浅沟（贴地才犁）
	if from.y - floor_y(from) < 2.5 and to.y - floor_y(to) < 2.5:
		trench(_gpos(from), _gpos(to), 1.4, 0.45)
	player.cam.fov_punch(7.0)
	player.cam.add_trauma(0.25)
	player.cam.kick_rush(0.6)
	Sfx.play("elem_wind_cast", -3.0, 0.91)
	Sfx.play("elem_wind_cast", -4.0, 0.88)
	_st("r")


func _tick_spear(dt: float) -> void:
	if _spear.is_empty():
		return
	if int(_spear["gen"]) != _gen or player.dead:
		_spear = {}
		return
	var air := player.air
	if air.state != air.A.ATTACK or air.move_id != "xp42_r":
		_spear_end()
		return
	_spear["t"] = float(_spear["t"]) + dt
	var tt := float(_spear["T"])
	var u2 := clampf((float(_spear["t"]) + dt) / tt, 0.0, 1.0)
	var from: Vector3 = _spear["from"]
	var to: Vector3 = _spear["to"]
	var p2 := from.lerp(to, u2)
	air.drive_vel = (p2 - player.global_position) / maxf(dt, 1e-3)
	var aw := bool(_spear["aw"])
	var a: Vector3 = _spear["last"]
	var b := player.center()
	var dir := (to - from).normalized()
	for e in Proj.targets(player.get_tree()):
		if (_spear["hit"] as Array).has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var q := Geometry3D.get_closest_point_to_segment(ec, a, b + dir * 1.5)
		if q.distance_to(ec) > R_W + Proj.body_r(e):
			continue
		(_spear["hit"] as Array).append(e)
		var n := stacks_of(e)
		var u := R_U + R_STACK_U * float(n)
		var info := {"dmg": units(u), "kb": 14.0, "stun": 0.6, "pstun": 0.45, "heavy": true, "brk": true, "dir": (dir + Vector3.UP * 0.3).normalized(),
				"contact": ec - dir * minf(Proj.body_r(e), 0.8)}
		if _hit_one(e, info) >= 0:
			_break(e, aw, n > 0)
			stat["spear_u"] = u
			stat["spear_stacks"] = n
			_st("spear_hit")
			Combat.hitstop(0.06, 0.03)
			player.cam.impact(0.18)
			player.cam.add_trauma(0.3)
			Vfx.space_ring(ec, 2.2, XpFx.main(aw), 0.4, 0.06)
			Sfx.play("punch_heavy", -4.0, 0.8)
	_spear["last"] = b
	if float(_spear["t"]) >= tt:
		_spear_end()


func _spear_end() -> void:
	if _spear.is_empty():
		return
	_st("spear_miss" if (_spear["hit"] as Array).is_empty() else "spear_done")
	_spear = {}
	if player != null and is_instance_valid(player):
		player.velocity = player.velocity.limit_length(4.0)


# ---------- 觉醒 R 九霄破罡（终结）----------

func giant_on() -> bool:
	return not _giant.is_empty()


func _giant_begin() -> void:
	var c := _gpos(player.global_position)
	var node := XpFx.giant(c, AR_RISE, AR_DIVE + 0.5, true)
	_giant = {"t": 0.0, "c": c, "y0": player.global_position.y, "node": node, "gen": _gen, "pulse": 0.0, "hit": false}
	HeroFx.send(player, FX_GIANT, c, Vector3.UP, AR_RISE)
	Sfx.fin("xuanfeng_pogang", AR_RISE + AR_DIVE)
	Sfx.play("elem_wind_cast", -3.0, 0.83)
	player.cam.add_trauma(0.25)
	_st("ar")


func _tick_giant(dt: float) -> void:
	if _giant.is_empty():
		return
	if int(_giant["gen"]) != _gen or player.dead:
		_giant = {}
		return
	var air := player.air
	var c: Vector3 = _giant["c"]
	if air.state != air.A.ATTACK or air.move_id != "xp42_ar":
		_giant_impact()
		return
	_giant["t"] = float(_giant["t"]) + dt
	var t := float(_giant["t"])
	var top := c.y + AR_H
	if t < AR_RISE:
		var u := clampf((t + dt) / AR_RISE, 0.0, 1.0)
		var y := lerpf(float(_giant["y0"]), top, 1.0 - (1.0 - u) * (1.0 - u))
		var cur := player.global_position
		var want := Vector3(lerpf(cur.x, c.x, minf(1.0, dt * 6.0)), y, lerpf(cur.z, c.z, minf(1.0, dt * 6.0)))
		air.drive_vel = (want - cur) / maxf(dt, 1e-3)
		# 12 米内全往里卷
		_giant["pulse"] = float(_giant["pulse"]) - dt
		var pulse := float(_giant["pulse"]) <= 0.0
		if pulse:
			_giant["pulse"] = 0.4
		for e in Proj.targets(player.get_tree()):
			if not Proj.alive(e):
				continue
			var ec: Vector3 = e.global_position
			var d := _flat(c - ec)
			if d.length() > AR_PULL_R + Proj.body_r(e):
				continue
			if _draggable(e):
				var mv := d.normalized() * minf(9.0 * dt, maxf(d.length() - 1.6, 0.0)) if d.length() > 0.01 else Vector3.ZERO
				var np := ec + mv
				np.y = move_toward(np.y, floor_y(np) + 1.8, 4.0 * dt)
				e.global_position = np
			elif pulse and _pushable(e) and not e.has_method("pvp_peer"):
				# 真人不卷（同旋风身）：龙卷拔起 1.2 秒看得见，跑出 7.5 米就砸不到
				_hit_one(e, {"dmg": 0.0, "kb": 7.0, "stun": 0.1, "pstun": 0.05, "ranged": true, "dir": (d.normalized() + Vector3.UP * 0.2).normalized()})
		player.cam.add_trauma(0.02)
	elif t < AR_RISE + AR_DIVE:
		var rem := maxf(AR_RISE + AR_DIVE - t, dt)
		var tgt := Vector3(c.x, c.y + 0.3, c.z)
		air.drive_vel = (tgt - player.global_position) / rem
	else:
		_giant_impact()


func _giant_impact() -> void:
	if _giant.is_empty():
		return
	var c: Vector3 = _giant["c"]
	var node: Variant = _giant["node"]
	_giant = {}
	var at := c + Vector3.UP * 1.0
	var hits := 0
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var d := ec - at
		if _flat(d).length() > AR_HIT_R + Proj.body_r(e) or absf(d.y) > 6.0:
			continue
		var info := {"dmg": units(AR_U), "kb": 22.0, "stun": 1.1, "pstun": 0.9, "heavy": true, "brk": true, "launch": "up", "ranged": true,
				"dir": (_flat(d).normalized() + Vector3.UP * 0.8).normalized(), "contact": ec}
		if _hit_one(e, info) >= 0:
			hits += 1
			_break(e, true, stacks_of(e) > 0)
	if node != null and is_instance_valid(node):
		(node as Node).call("flash", 1.0, 0.3)
	XpFx.burst(at, 7.0, true)
	HeroFx.send(player, FX_BURST, at, Vector3.UP, 7.0 + 1000.0)
	blast(c, 4.5, 1.5)
	XpFx.manga(at)
	player.cam.slam(0.9)
	player.cam.impact(0.4)
	player.cam.add_trauma(0.7)
	Combat.hitstop(0.12, 0.05)
	Sfx.play("fist_boom", -2.0, 0.7)
	Sfx.play("quake", -4.0, 0.8)
	_st("ar_hit" if hits > 0 else "ar_miss")
	finish_all()


# ---------- 3C：镜头 / 触屏 / 受击 / 联机状态位 ----------

func cam_req() -> Dictionary:
	if not _fruit_on():
		return {}
	if not _giant.is_empty():
		var t := float(_giant["t"])
		if t < AR_RISE:
			return {"dist": 1.75, "height": 1.5, "fov": 8.0, "rate": 3.0}
		return {"dist": 1.3, "fov": 12.0, "rate": 7.0}
	if not _whirl.is_empty():
		var aw := bool(_whirl["aw"])
		return {"dist": 1.5 if aw else 1.35, "height": 1.0, "fov": 6.0, "roll": sin(float(_whirl["t"]) * 5.0) * 0.045, "lag": 0.2, "rate": 4.0}
	if not _spear.is_empty():
		return {"fov": 8.0, "rate": 8.0}
	return {}


func attack_locked() -> bool:
	return not _whirl.is_empty()


func touch_text(i: int) -> String:
	if i == 2 and not _whirl.is_empty():
		return "散"
	return super.touch_text(i)


func btn_text(id: String) -> String:
	if id == "attack" and not _whirl.is_empty():
		return "旋"
	return ""


func btn_act(_id: String) -> String:
	return ""


## 旋风身不吃击退（照样掉血、照样硬直）
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if _whirl.is_empty():
		return {}
	var one := info.duplicate()
	one["kb"] = 0.0
	one["launch"] = ""
	_st("kb_eaten")
	return {"info": one}


func net_bits() -> int:
	return FORM_FLAG if not _whirl.is_empty() else 0


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	if not _fruit_on():
		return
	var cdt := Combat.cdt(dt)
	_tick_stacks(cdt)
	_tick_blades(cdt)
	_tick_pillars(cdt)
	_tick_holds(cdt)
	_tick_whirl(cdt)
	_tick_spear(dt)
	_tick_giant(dt)


# ---------- 传承开始 / 结束（常驻外形挂在这里）----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_reset_state()
	Look.attach_half(player.hero, _look_aw())


func on_fruit_end() -> void:
	_whirl_end(false)
	_spear = {}
	_giant = {}
	_drop_all_holds()
	_reset_state()
	Look.detach_half(player.hero, 0.25)
	HeroFx.send(player, FX_END, player.center(), Vector3.UP, 0.0)
	super.on_fruit_end()


func _reset_state() -> void:
	_clear_blades()
	for pl: Dictionary in _pills:
		var ring: Variant = pl.get("ring")
		if ring != null and is_instance_valid(ring):
			(ring as Node).queue_free()
	_pills.clear()
	for key: Variant in _stk.keys():
		var e: Variant = ((_stk[key] as Dictionary)["wr"] as WeakRef).get_ref()
		if e != null and is_instance_valid(e):
			var b := XpBadge.of(e as Node3D)
			if b != null:
				b.call("pop")
	_stk.clear()
	_caps.clear()
	_whirl = {}
	_r_aim = Vector3.ZERO


func _layer_awaken() -> void:
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


# ---------- 联机画面（远端；本机画面是同一套 XpFx 函数）----------

static func _near_body(pos: Vector3, r: float) -> Node3D:
	if not HeroFx.ok():
		return null
	var tree := Vfx.root.get_tree()
	var best: Node3D = null
	var bd := r
	var cands: Array = []
	for g in ["player", "remote_players"]:
		cands.append_array(tree.get_nodes_in_group(g))
	cands.append_array(Proj.targets(tree))
	for n in cands:
		var e := n as Node3D
		if e == null or not is_instance_valid(e) or not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(pos) - Proj.body_r(e)
		if d < bd:
			bd = d
			best = e
	return best


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not XpFx.ok():
		return
	var aw := roll >= 1000.0
	var v := roll - (1000.0 if aw else 0.0)
	match kind:
		FX_EAT:
			XpFx.eat_burst(pos, aw)
		FX_END:
			XpFx.burst(pos, 1.6, false)
		FX_BLADE:
			var n := int(v)
			if n >= 8:
				XpFx.orbit_volley(pos, dir, n, AE_ORBIT, aw)
			else:
				XpFx.blade_fan(pos, dir.normalized(), maxi(n, 1), E_SPREAD, clampf(dir.length(), 4.0, 40.0), E_SPD, aw)
		FX_PILLAR:
			var h := fmod(v, 10.0)
			var secs := floorf(v / 10.0) / 10.0
			XpFx.pillar(pos, maxf(h, 2.0), maxf(secs, 0.2), aw, dir, minf(dir.length() / AZ_SPD, secs) if dir.length_squared() > 0.01 else 0.0)
		FX_GUARD:
			var n2 := int(roundf(v))
			var host := _near_body(pos, 2.0)
			if n2 >= 9:
				XpFx.break_fx(pos, aw)
				if host != null:
					var b := XpBadge.of(host)
					if b != null:
						b.call("pop")
			elif host != null:
				XpBadge.show_on(host, n2, aw)
		FX_SPEAR:
			XpFx.spear(pos, pos + dir, maxf(v, 0.05), aw)
		FX_BURST:
			XpFx.burst(pos, maxf(v, 1.0), aw)
		FX_GIANT:
			XpFx.giant(pos, maxf(v, 0.2), AR_DIVE + 0.5, true)
		FX_WARN:
			XpFx.warn(pos, maxf(fmod(v, 100.0), 0.5), maxf(floorf(v / 100.0) / 10.0, 0.1), aw)
		FX_RWIND:
			XpFx.spear_windup(pos, dir, maxf(v, 0.05), aw)


## 预热：风的三种材质 + 风色的风刃（xp_fx.warm_nodes）
static func warm_nodes() -> Array:
	return XpFx.warm_nodes()

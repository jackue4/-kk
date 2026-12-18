extends "res://scripts/boss_kit/bk_boss.gd"
## 葬神剑主的「身子」：六米多高的吕布（大头身、两根大翎子），能飞、快。boss_kit 按巨物写的模型 / 走路 / 贴地 / 倒地在这里全部换掉；
## 名剑（插着 / 飞着 / 在手里）的管理、走位、出招的积木也在这里。招式和规矩在 sg_boss.gd。
## 留用 boss_kit 的：状态、任务队列 _at、命中 _hit、阶段血线、部位、联机约定（瞄 tgt_*、判 player、puppet 不自己想招）。
## 故意不写 class_name。

const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const Moves := preload("res://scripts/sword_god/sg_moves.gd")
const Blade := preload("res://scripts/sword_god/sg_blade.gd")
const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const Volley := preload("res://scripts/sword_god/sg_volley.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const AirMoves := preload("res://scripts/air_moves.gd")

var _weak_k := 0.0
var only := ""                                   # 试玩 --sg-move=：只用这一招
const SC := 3.0                                  # 盔顶离地 6.3 米（2026-12-18 负责人：换吕布、再放大一点；原来牛角武者 5 米）。大头身胳膊短，肩高约 3 米和原来差不多
const AIM := 1.08                                # 胸腹高（乘 SC）：瞄它、判它的刀都从这里量
const SC0 := 2.4                                 # 招式表里的上下判定（dy）是按这个身材写的：判定从胸口（aim_point）往上下量，胸口跟着 SC 抬高了，dy 也要跟着放大
const RK := 1.65                                 # 招式表里的近身距离 / 刀长按原来的身材写，统一放大（跟着 SC 放大了一档，剑长和判定对得上）
const IDS: Array[String] = ["thunder", "mountain", "moon", "burial"]
const CN := {"none": "空手", "thunder": "雷剑 · 惊蛰", "mountain": "山剑 · 不周", "moon": "月剑 · 望舒", "burial": "葬剑 · 归墟"}
const USES: Array[int] = [2, 2, 3]               # 一柄剑出几套就换
const OPEN_K: Array[float] = [1.15, 1.0, 0.9]    # 收招窗口按阶段缩放
const TOP := 62.0                                # 最高飞到离街面多少米

var rig: Node3D
var field: Node3D = null
var vol: Node3D = null                           # 弹幕和弹反（sg_volley.gd）
var in_void := false                             # 已经在虚空里了（二阶段起）
var blades := {}                                 # 剑 → sg_blade.gd
var slots: Array[Vector3] = []
var slot_of := {}
var sword := "none"
var uses := 0
var sub := ""                                    # swap = 空手换剑中；lock = 出招里不再转身
var pick := ""                                   # 正奔哪柄去
var open_t := 0.0
var vel := Vector3.ZERO
var sun := Vector3(-0.50, 0.66, -0.56).normalized()
var dirv := Vector3(0.0, 0.0, 1.0)               # 大道方向

var _mv := {}
var _wins: Array = []
var _fall := false
var _vy := 0.0
var _side := 1.0
var _strafe_t := 0.0
var _flash2 := 0.0
var _pitch := 0.0
var _pitch_goal := 0.0
var _last_sword := ""
var _seq := 0
var _cut_tag := ""
var _gr := 0.0
var _out := Vector3.INF                          # 冲进楼里以后要退去的空地（见 _keep_out）


# ====================================================================
# 搭
# ====================================================================

func _ready() -> void:
	Nv.setup(self, mobile, Rig.PALS["none"])
	s = 1.0
	_m = Node3D.new()
	_m.name = "Model"
	add_child(_m)
	rig = Rig.new()
	_m.add_child(rig)
	rig.call("setup", mobile, SC)
	rig.call("param", "hgt", 2.1 * SC)
	rig.call("param", "shade_dir", sun)
	vol = Volley.new()
	vol.name = "Volley"
	vol.set("b", self)
	add_child(vol)
	_ov = ShaderMaterial.new()
	_ov.shader = OVERLAY
	_meshes = [rig.get("mi")]
	wreck = wreck_script.new()
	wreck.name = "Wreck"
	wreck.set("level", level)
	wreck.set("mobile", mobile)
	add_child(wreck)
	_offs = {"body": [0, Vector3.ZERO], "core": [0, Vector3.ZERO]}
	_build()
	visible = false
	set_physics_process(false)


func _build() -> void:
	add_part("core", 1.8, 1.0)
	for id: String in IDS:
		var b := Blade.new()
		b.setup(id, sun)
		add_child(b)
		blades[id] = b
		var pl: Dictionary = Rig.PALS[id]
		var p := add_part("b_" + id, 1.15, 1.0, 0.0032, str(CN[id]))
		p.set_meta("detached", true)
		p.chips = [pl["c_body"], pl["c_hot"], Color(0.3, 0.3, 0.4), Color(0.1, 0.1, 0.16)]
		_part_on(id, false)


func _part_on(id: String, on: bool) -> void:
	var p: BkPart = parts["b_" + id]
	p.broken = not on
	p.own_hp = p.own_max
	p.set_foe(false)


## 插着的剑什么时候算「能打的目标」：走到它跟前、它比它近得多。不然正打着它，自动索敌会被旁边的剑拽走
var _foe_off := false                            # 弹反架势里：身上的部位、插着的剑都暂时不进敌人组（sg_arts._tick_foe）


func _blade_foe(id: String, b: Blade) -> void:
	var p: BkPart = parts["b_" + id]
	if p.broken or player == null:
		return
	var pc := player.center()
	var d := b.mid().distance_to(pc)
	var on := b.planted() and d < (11.0 if p.is_foe() else 9.0) and (d + 2.5 < aim_point().distance_to(pc) or pick == id) and not _foe_off
	if on != p.is_foe():
		p.set_foe(on)


func pt(key: String) -> Vector3:
	if key.begins_with("b_"):
		return (blades[key.substr(2)] as Blade).mid()
	if rig == null:
		return global_position + Vector3.UP * 0.95 * SC
	return rig.call("bone_pos", "spine") as Vector3


func aim_point() -> Vector3:
	return global_position + Vector3.UP * AIM * SC


func body_mid() -> Vector3:
	return aim_point()


## 场上插名剑的位置：街面上、离场中 9~23 米，互相离得开
func find_slots(c: Vector3) -> void:
	slots.clear()
	var cand: Array[Vector3] = []
	for r: float in [9.0, 13.0, 18.0, 23.0]:
		for i in 20:
			var a := TAU * float(i) / 20.0
			var p := c + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var g := _gy(p.x, p.z)
			var ok := true
			for o: Vector3 in [Vector3.ZERO, Vector3(2, 0, 0), Vector3(-2, 0, 0), Vector3(0, 0, 2), Vector3(0, 0, -2)]:
				ok = ok and float(level.call("floor_at", p.x + o.x, p.z + o.z)) - g < 0.8
			if ok:
				cand.append(Vector3(p.x, g, p.z))
	if cand.is_empty():
		cand.append(Vector3(c.x, _gy(c.x, c.z), c.z) + dirv * 14.0)
	slots.append(cand[0])
	while slots.size() < 7 and slots.size() < cand.size():
		var best := cand[0]
		var bd := -1.0
		for p in cand:
			var d := INF
			for q in slots:
				d = minf(d, p.distance_to(q))
			if d > bd:
				bd = d
				best = p
		slots.append(best)


func _free_slot(near: Vector3) -> Vector3:
	var best := slots[0]
	var bd := INF
	for p in slots:
		var used := false
		for k: String in slot_of:
			used = used or (slot_of[k] as Vector3).distance_to(p) < 1.0
		if used:
			continue
		var d := absf(p.distance_to(near) - 6.0) + randf() * 5.0
		if d < bd:
			bd = d
			best = p
	return best


func planted() -> Array[String]:
	var o: Array[String] = []
	for id in IDS:
		if (blades[id] as Blade).planted():
			o.append(id)
	return o


func allowed() -> Array[String]:
	return IDS if phase >= 1 else IDS.slice(0, 3)


func plant_at(id: String, p: Vector3, fx := true) -> void:
	slot_of[id] = p
	(blades[id] as Blade).plant(p, fx)
	_part_on(id, true)


## 一柄剑从 from 飞到空位插下
func _send(id: String, from: Vector3, near: Vector3, sec: float, peak: float) -> void:
	var p := _free_slot(near)
	slot_of[id] = p
	(blades[id] as Blade).fly(from, p, sec, peak, func() -> void:
		_part_on(id, true)
		Sfx.play_at("sword_sea_stick", p, 1.0, 0.9, 20.0, 140.0))


func take(id: String) -> void:
	sword = id
	uses = USES[mini(phase, USES.size() - 1)]
	_last_sword = id
	rig.call("set_sword", id)
	_sword_param("shade_dir", sun)
	rig.call("set_stance", "idle_" + id)
	Nv.set_palette(Rig.PALS[id])
	(blades[id] as Blade).vanish()
	_part_on(id, false)
	slot_of.erase(id)


func drop_hand() -> void:
	sword = "none"
	rig.call("set_sword", "none")
	rig.call("set_stance", "idle_none")


func _sword_param(k: String, v: Variant) -> void:
	var m: Variant = rig.get("sword_mat")
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter(k, v)


func pal() -> Dictionary:
	return Rig.PALS[sword]


# ====================================================================
# 登场用（导演摆位置，这里只管状态）
# ====================================================================

func rise(at: Vector3) -> void:
	home = Vector3(at.x, 0.0, at.z)
	visible = true
	set_physics_process(true)
	state = S.RISE
	_state_t = 0.0
	phase = 0
	ult_done = false
	_face_player(true)


func finish_rise() -> void:
	if slots.is_empty():
		find_slots(global_position)
	for id: String in ["thunder", "mountain", "moon"]:
		if sword != id and (blades[id] as Blade).st == Blade.B.GONE:
			plant_at(id, _free_slot(home), false)
	if sword == "none":
		take("thunder")
	rig.call("stop", 0.1)


func shift_world(off: Vector3) -> void:
	global_position += off
	home += off
	Nv.shift(off)


# ====================================================================
# 每帧
# ====================================================================

func _process(delta: float) -> void:
	_watch_player()
	super(delta)
	if state == S.DORMANT:
		return
	var dt := Combat.cdt(delta)
	open_t = maxf(open_t - dt, 0.0)
	_flash2 = maxf(_flash2 - dt * 4.0, 0.0)
	# 空手 / 倒地：整圈轮廓亮着慢慢呼吸 = 现在打它
	var weak := sub == "swap" or state == S.DOWN or atk == "stagger"
	_weak_k = move_toward(_weak_k, 1.0 if weak else 0.0, dt * 5.0)
	rig.call("param", "flash", maxf(_flash2, _weak_k * (0.85 + 0.35 * sin(_t * 11.0))))
	rig.call("param", "y0", global_position.y)
	for id in IDS:
		var b: Blade = blades[id]
		b.want = move_toward(b.want, 1.0 if pick == id else 0.0, dt * 5.0)
		b.tick(dt)
		_blade_foe(id, b)
	var i := 0
	while i < _wins.size():
		var w: Array = _wins[i]
		if _t > float(w[0]):
			_wins.remove_at(i)
			continue
		(w[1] as Callable).call()
		i += 1


func _tick_anim(dt: float) -> void:
	if tgt() != null and state != S.DYING and state != S.DOWN:
		rig.set("look_at_p", tgt_center() + Vector3.UP * 0.5)
	else:
		rig.set("look_at_p", Vector3.INF)
	rig.call("tick", dt)


func _tick_rise(_dt: float) -> void:
	pass


func _tick_wreck(_dt: float) -> void:
	pass


func _fl(p: Vector3) -> float:
	if level.has_method("floor_at"):
		return float(level.call("floor_at", p.x, p.z, p.y + 0.6))
	return _gy(p.x, p.z)


## 身子在楼里头吗（胸口那一点）
func _solid(p: Vector3) -> bool:
	return level.has_method("solid_at") and bool(level.call("solid_at", p + Vector3.UP * 1.6))


## 不进楼：走着 / 被打飞撞上楼就贴着墙滑；冲刺可以劈穿楼，冲完人在楼里就退到最近的空地上。
## 不管的话，「脚下的地」会在楼里一层层往上找，把它抬到楼顶去（2026-12-17 自动对打试出来的）
func _keep_out(p0: Vector3, dt: float) -> void:
	var p := global_position
	if not _mv.is_empty() or not _solid(p):
		_out = Vector3.INF
		return
	if not _solid(p0):
		for q: Vector3 in [Vector3(p.x, p.y, p0.z), Vector3(p0.x, p.y, p.z), Vector3(p0.x, p.y, p0.z)]:
			if not _solid(q):
				global_position = q
				return
	if not _out.is_finite():
		_out = home
		var bd := INF
		for r: float in [3.0, 6.0, 10.0, 15.0, 22.0, 30.0]:
			for i in 12:
				var a := TAU * float(i) / 12.0
				var q := p + Vector3(cos(a) * r, 0.0, sin(a) * r)
				var d := r + _hd(q, tgt_pos()) * 0.3
				if d < bd and not _solid(q):
					bd = d
					_out = q
			if bd < INF:
				break
	var to := Vector3(_out.x - p.x, 0.0, _out.z - p.z)
	global_position += to.limit_length(20.0 * dt)
	vel = Vector3.ZERO


func _tick_body(dt: float) -> void:
	var p0 := global_position
	if puppet and net_pos.is_finite() and _mv.is_empty() and state != S.RISE and state != S.DYING:
		global_position = global_position.lerp(net_pos, 1.0 - exp(-7.0 * dt))
	if not _mv.is_empty():
		_mv["t"] = float(_mv["t"]) + dt
		var t := float(_mv["t"])
		var dur := float(_mv["dur"])
		if t < dur - float(_mv["lock"]):
			_mv["to"] = (_mv["fn"] as Callable).call()
		var u := clampf(t / dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, float(_mv["pow"]))
		global_position = (_mv["from"] as Vector3).lerp(_mv["to"], e)
		if u >= 1.0:
			_mv = {}
			vel = Vector3.ZERO
	elif _fall:
		_vy -= 46.0 * dt
		global_position += Vector3(vel.x, _vy, vel.z) * dt
		vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-2.0 * dt))
	elif state != S.RISE:
		global_position += vel * dt
	if state != S.RISE and state != S.ULT:
		var off := Vector2(global_position.x - home.x, global_position.z - home.z)
		if off.length() > roam:
			off = off.normalized() * roam
			global_position.x = home.x + off.x
			global_position.z = home.z + off.y
		global_position.y = minf(global_position.y, maxf(_gy(global_position.x, global_position.z) + TOP, p0.y if _fall else 0.0))
		_keep_out(p0, dt)
	_gr = _gy(global_position.x, global_position.z) if _solid(global_position) else _fl(Vector3(global_position.x, maxf(global_position.y, p0.y), global_position.z))
	if global_position.y <= _gr and state != S.RISE:
		global_position.y = _gr
		if _fall:
			_fall = false
			if _vy < -16.0:
				_land_fx()
			_vy = 0.0
	hover = global_position.y - _gr
	_yaw = rotate_toward(_yaw, _yaw_goal, _turn * dt)
	rotation.y = _yaw
	_pitch = lerpf(_pitch, _pitch_goal if hover > 1.0 else clampf(_pitch_goal, 0.0, 0.5), 1.0 - exp(-12.0 * dt))
	var b := Basis(Vector3.RIGHT, _pitch)
	var c := Vector3(0.0, AIM * SC, 0.0)
	_m.transform = Transform3D(b, c - b * c)
	# 移动时身子往前倾
	var v := (global_position - p0) / maxf(dt, 0.001)
	var lv := global_basis.inverse() * v
	var l: Vector2 = rig.get("lean")
	rig.set("lean", l.lerp(Vector2(clampf(lv.x / 16.0, -1.0, 1.0), clampf(-lv.z / 16.0, -1.0, 1.0)), 1.0 - exp(-9.0 * dt)))


func _land_fx() -> void:
	var p := global_position
	Nv.ring(p, 0.5, 9.0, 0.5)
	Nv.shards(p, 14, 12.0, 0.5, 1.0)
	Nv.puff(p + Vector3.UP, Vector3.UP * 2.0, 0.9, 2.0, 6.0, 0.0)
	_cam(p, 0.4)
	Sfx.play_at("slam", p, 0.0, 0.8, 20.0, 160.0)
	_blast(p, 3.0, 2.0, Vector3.DOWN, false)


func _place_parts() -> void:
	for k: String in parts:
		(parts[k] as BkPart).global_position = pt(k)


func _physics_process(_dt: float) -> void:
	if player == null or not alive() or state == S.DOWN or state == S.RISE or state == S.ULT or not _mv.is_empty():
		return
	var c := global_position
	var p := player.global_position
	if absf(p.y - c.y) > 2.0:
		return
	var dv := Vector2(p.x - c.x, p.z - c.z)
	var dl := dv.length()
	if dl < 2.2:
		var n := dv / dl if dl > 0.01 else Vector2(sin(_yaw), cos(_yaw))
		player.global_position.x = c.x + n.x * 2.2
		player.global_position.z = c.z + n.y * 2.2


# ====================================================================
# 走位
# ====================================================================

## dur 秒冲到 fn() 给的点（最后 lock 秒不再追）
func _go(fn: Callable, dur: float, lock := 0.05, pw := 2.2) -> void:
	var from := global_position
	var to: Vector3 = fn.call()
	_mv = {"t": 0.0, "dur": maxf(dur, 0.03), "from": from, "fn": fn, "lock": lock, "pow": pw, "to": to}
	if from.distance_to(to) > 5.0:
		SgFx.streak(from + Vector3.UP * 2.4, to + Vector3.UP * 2.4, pal())
		Sfx.play_at("whoosh_fist", from, -3.0, randf_range(1.15, 1.4), 14.0, 90.0)


## 离目标 dist 米、从它现在这一侧转 deg 度的点（出刀前的落位）
func _near_tgt(dist: float, deg: float) -> Vector3:
	var p := tgt_pos() + tgt_vel() * 0.07
	var d := _flat(global_position - p).rotated(Vector3.UP, deg_to_rad(deg))
	var o := p + d * dist
	o.y = maxf(p.y, _gy(o.x, o.z))
	return o


func _tick_brain(dt: float) -> void:
	if tgt() == null:
		return
	_turn = 11.0
	_face_player(false)
	_aim_pitch(0.5)
	var me := global_position
	var pp := tgt_pos()
	var d := _hd(pp, me)
	var want_d := 13.0 if sword == "moon" else (8.6 if phase == 0 else 9.4)
	var to := _flat(pp - me)
	_strafe_t -= dt
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(1.2, 2.6)
		_side = -_side if randf() < 0.6 else _side
	var v := to.cross(Vector3.UP) * _side * (3.2 if phase == 0 else 6.0)
	v += to * clampf((d - want_d) * 1.8, -7.0, 26.0)
	var ty := pp.y
	if pp.y - _gy(pp.x, pp.z) < 3.0:
		ty = _gy(me.x, me.z) + (0.0 if phase == 0 else float(get("_air_h")))      # 人在街上，它就不赖在楼顶
	elif phase > 0:
		ty = pp.y + (0.4 if float(get("_air_h")) < 3.0 else 3.0)
	v.y = clampf((ty - me.y) * 2.6, -20.0, 20.0)
	vel = vel.lerp(v, 1.0 - exp(-5.0 * dt))
	_idle_stance("dash" if vel.length() > 15.0 else ("float" if hover > 1.6 else "idle_" + sword))
	_gap -= dt
	if _gap <= 0.0 and d < 60.0:
		if only == "" and (sword == "none" or uses <= 0):
			attack("swap")
		else:
			_choose()


func _tick_mirror(_dt: float) -> void:
	_turn = 11.0
	_face_player(false)


func _idle_stance(nm: String) -> void:
	if str(rig.get("stance")) != nm:
		rig.call("set_stance", nm)


func _aim_pitch(k: float) -> void:
	var v := tgt_center() - aim_point()
	_pitch_goal = clampf(atan2(v.y, maxf(Vector2(v.x, v.z).length(), 1.0)) * k, -0.75, 0.75)


func _tick_attack(_dt: float) -> void:
	if sub == "lock" or tgt() == null:
		return
	_face_player(false)
	_aim_pitch(0.9)


# ====================================================================
# 出招的积木
# ====================================================================

func _begin(nm: String, cd: float) -> void:
	super(nm, cd)
	vel = Vector3.ZERO
	_fall = false
	_turn = 14.0
	_wins.clear()


func _cancel() -> void:
	super()
	_mv = {}
	_wins.clear()
	vel = Vector3.ZERO
	sub = ""
	pick = ""
	open_t = 0.0


## 收招：from 秒后开始能打 sec 秒，之后回到想招
func _recover(from: float, sec: float) -> void:
	var n := _n
	var w := sec * OPEN_K[mini(phase, 2)]
	_at(from, func() -> void:
		if state == S.ATTACK and _n == n:
			open_t = w
			_turn = 1.2
			_pitch_goal = 0.0
			_sword_param("charge", 0.0))
	_at(from + w, func() -> void:
		if state == S.ATTACK and _n == n:
			state = S.IDLE
			atk = ""
			sub = ""
			uses -= 1
			_gap = gap[mini(phase, 2)] * randf_range(0.8, 1.25)
			rig.call("stop", 0.2))


## 一刀的起手提示：红圈从外面缩进来、缩到位 = 落下来（lead 秒）；剑尖一点星芒 + 出鞘声；红招的圈带四个尖角和一个叉、另一种声音
## 收缩红圈，顺便记下「哪一刻打到、格不格得住」（自动对打照着它看招，跟人看圈是一回事）
var due: Array = []


func _red_ring(at: Callable, lead: float, brk: bool, r: float) -> Node3D:
	if due.size() > 12:
		due.pop_front()
	due.append({"t": _t + lead, "red": brk, "n": _n})
	return SgFx.tell(at, lead, brk, r)


func _tele(brk := false, big := 1.0, lead := 0.0) -> void:
	var p: Vector3 = rig.call("blade_tip")
	Nv.flare(p, (2.3 if brk else 1.5) * big, 0.28, {"power": 0.5, "pal": Nv.PAL_CRIMSON if brk else pal(), "spike_n": 4.0, "ring": 0.0, "streak": 1.0, "rays": 0.2})
	_sword_param("charge", 1.0)
	if lead > 0.05:
		_live(_red_ring(aim_point, lead, brk, 3.6))
	if brk:
		Sfx.play_at("fj_warn", p, 0.0, 1.25, 30.0, 160.0)
	else:
		Sfx.play_at("blade_draw", p, -3.0, randf_range(1.1, 1.3), 24.0, 120.0)


func _i(dmg: float, heavy := false, kb := 8.0, launch := "", brk := false) -> Dictionary:
	return {"dmg": dmg, "heavy": heavy, "kb": kb, "launch": launch, "brk": brk}


# ---------- 振刀的第二种：快打到的那一下按防御 / 瞬移 → 一小段子弹时间（复用现成的瞬身和完美闪避） ----------

const JUST_BLINK := 0.30                         # 瞬移出去这么久内、原来站的地方挨了一下 = 卡准了
const JUST_GUARD := 0.24                         # 按下防御到挨打差这么多以内 = 卡准了
var _ghost_p := Vector3.INF                      # 瞬移前站的地方
var _ghost_t := -9.0
var _guard_t := -9.0
var _sprint_t := -9.0
var _was_dash := false
var _was_guard := false
var _last_pc := Vector3.INF
var n_just := {"blink": 0, "guard": 0}


## 每帧看主角是不是刚瞬移、刚按下防御（看状态不看按键：触屏、手柄、脚本都一样）
func _watch_player() -> void:
	if player == null:
		return
	var d := player.is_dashing()
	if d and not _was_dash and _last_pc.is_finite():
		_ghost_p = _last_pc
		_ghost_t = _t
	_was_dash = d
	if Input.is_action_just_pressed("sprint"):
		_sprint_t = _t
	var g := bool(player.air.guard_held) or bool(player.melee.guard_held)
	if g and not _was_guard:
		_guard_t = _t
	_was_guard = g
	_last_pc = player.center()


## 主角正按着防御、刚按了防御、刚瞬移出去（卡准的窗口里）：飞来的能弹的东西碰到人时不再「定住等弹反」（sg_volley.GRACE），
## 当场判 —— 不然这一下被拖出卡准防御 / 卡准瞬移的窗口
func just_pending() -> bool:
	if player == null:
		return false
	if bool(player.air.guard_held) or bool(player.melee.guard_held) or _t - _guard_t < JUST_GUARD:
		return true
	return (player.is_dashing() and _t - _ghost_t < JUST_BLINK) or (_t - _sprint_t < 0.22 and Input.is_action_pressed("sprint"))


## 判一下：test(身子中心) 说打不打得到。人已经瞬移走了、原来站的地方挨了这一下，也算卡准躲开
func _test(tag: String, info: Dictionary, from: Vector3, test: Callable) -> bool:
	if _hit_tags.has(tag) or player == null:
		return false
	if bool(test.call(player.center())):
		return _hit(tag, info, from)
	if _ghost_p.is_finite() and _t - _ghost_t < JUST_BLINK and bool(test.call(_ghost_p)):
		_hit_tags[tag] = _t
		_just_blink()
	return false


func _hit(tag: String, info: Dictionary, from: Vector3) -> bool:
	if _hit_tags.has(tag) or director == null or player == null or player.dead:
		return false
	if player.is_dashing() and _ghost_p.is_finite() and _t - _ghost_t < JUST_BLINK:
		_hit_tags[tag] = _t
		_just_blink()
		return false
	# 闪现是「短按松开」才出的：键已经按下、还没松开就挨到了，也算他的，替他闪出去
	if _t - _sprint_t < 0.22 and Input.is_action_pressed("sprint"):
		_sprint_t = -9.0
		var pc := player.center()
		if player.blink():
			_ghost_p = pc
			_was_dash = true
			_hit_tags[tag] = _t
			_just_blink()
			return false
	var fresh := _t - _guard_t < JUST_GUARD
	if fresh and _just_guard_air(info):
		_hit_tags[tag] = _t
		return false
	var b0 := int(stat["blocked"])
	var ok := super(tag, info, from)
	if ok and fresh and int(stat["blocked"]) > b0 and player.st == Player.St.GROUND:
		# 地面上踩着点格挡 = 振刀：定住一瞬 + 黑白一闪 + 紫色爆闪（sg_zhen），放开后再慢一小段，够接一刀
		_guard_t = -9.0
		n_just["guard"] = int(n_just["guard"]) + 1
		player.melee.arm_warp(parts["core"], true)
		_just_fx()
		var pc := player.center()
		var dd := (aim_point() - pc).normalized()
		var zh: Node = vol.get("zhen")
		if zh != null:
			zh.call("play", player, pc + dd * 0.9 + Vector3.UP * 0.2, dd, true, func() -> void: Combat.slowmo(0.2, 0.24, 0.35))
		else:
			Combat.slowmo(0.2, 0.24, 0.35)
		return false
	return ok


## 空中 / 飞着的时候卡准防御：现成的瞬身（绕到它背后 + 子弹时间 + 反击窗口）
func _just_guard_air(_info: Dictionary) -> bool:
	if player.st != Player.St.AIR and player.st != Player.St.FLY:
		return false
	if player.ult.active or player.dun_active or player.mp < AirMoves.VANISH_MP or player.is_invuln() or state == S.ULT:
		return false
	if player.st == Player.St.FLY and not player.enter_air_combat():
		return false
	var am: Node = player.air
	if float(am.get("_iframe")) > 0.0 or int(am.get("state")) in [am.A.HURT, am.A.BLOWN, am.A.DEAD, am.A.CLASH, am.A.BRAWL, am.A.GRABBED, am.A.DOWN, am.A.CRUSH]:
		return false
	_guard_t = -9.0
	n_just["guard"] = int(n_just["guard"]) + 1
	var far := aim_point().distance_to(player.center()) > 16.0
	am.call("_vanish_counter", parts["core"], far)
	if far:
		am.set("_counter_until", float(am.get("_clock")) + AirMoves.COUNTER_T)
	_just_fx()
	return true


## 卡准瞬移
func _just_blink() -> void:
	var from := _ghost_p
	_ghost_t = -9.0
	n_just["blink"] = int(n_just["blink"]) + 1
	if player.st == Player.St.GROUND:
		player.perfect_dodge(parts["core"])
	else:
		var am: Node = player.air
		var col := Realm.line_color(player.realm)
		Combat.clear_hitstop()
		Combat.slowmo(0.14, 0.3, 0.4)
		Vfx.body_ghost(player.visual, Color.WHITE.lerp(col, 0.35), 0.7, 0.6)
		Vfx.perfect_dodge(from, aim_point(), col)
		Sfx.play("perfect", -2.0)
		player.cam.fov_punch(-7.0)
		player.cam.add_trauma(0.12)
		am.set("target", parts["core"])
		am.set("_iframe", maxf(float(am.get("_iframe")), 0.4))
		am.set("_counter_until", float(am.get("_clock")) + AirMoves.COUNTER_T)
	_just_fx()


## 卡准了它也不好受：架势亏一截，这一招打空
func _just_fx() -> void:
	SgFx.ripple(player.center(), 7.0, 0.45, 0.06, Color(0.75, 0.9, 1.0))
	_just_seen()


func _just_seen() -> void:
	pass


## 近身一刀的判定窗口：面前 arc 度、reach 米、上下 dy 米
func _swing(tag: String, reach: float, arc: float, dy: float, info: Dictionary, sec := 0.09) -> void:
	_wins.append([_t + sec, func() -> void:
		var c := aim_point()
		if _test(tag, info, c, func(q: Vector3) -> bool:
			var v := q - c
			var h := Vector2(v.x, v.z).length()
			if h > reach * RK + 0.4 or absf(v.y) > dy * SC / SC0:
				return false
			return h <= 2.4 or rad_to_deg(absf(wrapf(atan2(-v.x, -v.z) - _yaw, -PI, PI))) <= arc * 0.5):
			_on_cut()])


## 砍中了：它这边顿一下；主角身上顺着刀一道长光、碎光、空间抖一下
func _on_cut() -> void:
	rig.set("hold_t", 0.07)
	var pc := player.center()
	SgFx.impact(pc.lerp(aim_point(), 0.2), (pc - aim_point()).normalized(), 1.0, pal())
	Combat.hitstop(0.06, 0.0)
	_cam(pc, 0.3)


## 圆柱范围的一下（落雷、砸地）
func _ring_hit(tag: String, c: Vector3, r: float, h: float, info: Dictionary) -> void:
	_wins.append([_t + 0.1, func() -> void:
		_test(tag, info, c, func(q: Vector3) -> bool:
			var v := q - c
			return Vector2(v.x, v.z).length() < r and v.y > -2.0 and v.y < h)])


## 一条线上的一下（突刺、剑线）
func _line_hit(tag: String, a: Vector3, b: Vector3, r: float, info: Dictionary, sec := 0.08) -> void:
	_wins.append([_t + sec, func() -> void:
		_test(tag, info, a, func(q: Vector3) -> bool:
			return Geometry3D.get_closest_point_to_segment(q, a, b).distance_to(q) < r)])


func _shock(c: Vector3, r0: float, v: float, tag: String, h := 3.6, dmg := 14.0, life := 1.15) -> void:
	Nv.wave(c, r0, v, h, life, {"pal": pal()})
	Nv.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var r := r0 + v * t
		var pp := player.global_position
		if absf(_hd(pp, c) - r) < 1.4 and pp.y - c.y < h - 0.4 and pp.y > c.y - 2.0:
			_hit(tag, {"dmg": dmg, "heavy": false, "kb": 12.0, "launch": "up", "jump": true}, Vector3(c.x, pp.y, c.z)))


func _tag(nm: String) -> String:
	_seq += 1
	return "%s_%d" % [nm, _seq]


## 一大弯厚刀光钉在出刀那一下的平面上，外面再套一道细的；贴地时带起尘和碎石
func _arc(roll: float, r: float, span_deg := 170.0, rev := false, fat := 1.0) -> void:
	var f := (tgt_center() - aim_point()).normalized() if hover > 1.5 else _fwd()
	var b := SgFx.plane(f, roll)
	if rev:
		b = b * Basis(Vector3(0, 0, 1), PI)
	var sp := minf(span_deg * 1.15, 320.0)
	b = b * Basis(Vector3.UP, deg_to_rad(90.0 - sp * 0.5))
	var c := aim_point()
	SgFx.arc(c, b, r * RK * 1.12, deg_to_rad(sp), 0.075, 0.30, pal(), 1.0, fat)
	SgFx.arc(c, b * Basis(Vector3.RIGHT, 0.10), r * RK * 1.26, deg_to_rad(sp * 0.9), 0.10, 0.20, pal(), 1.0, fat * 0.35)
	var hot: Color = pal()["c_hot"]
	for i in Nv.cnt(12):
		var a := deg_to_rad(sp) * randf()
		var o := b * Vector3(cos(a), 0.0, -sin(a))
		var tg := b * Vector3(-sin(a), 0.0, -cos(a))
		Nv.emit(Nv.SPARK, c + o * r * RK * randf_range(0.9, 1.15), tg * randf_range(8.0, 26.0) + o * 5.0, randf_range(0.2, 0.45), 0.34, 0.05, 1.0, 1.4, -6.0, 2.6, 0.0, hot)
	if hover < 1.5 and r > 4.5:
		SgFx.burst_rocks(global_position + _fwd() * r * 0.8, 7, 9.0, 0.12, 0.45, Vector3.UP + _fwd() * 0.5)


func _snd(nm: String, vol := 0.0, pitch := 1.0) -> void:
	Sfx.play_at(nm, global_position, vol, pitch * randf_range(0.95, 1.05), 26.0, 180.0)


## 标准的一刀：clip 的判定时刻对到 lead 秒后；dash 秒冲到位（0 = 不冲）
func _cut(clip: String, lead: float, o: Dictionary) -> void:
	var tag := _tag(atk)
	_cut_tag = tag
	var n := _n
	var brk := bool(o.get("brk", false))
	var dash := float(o.get("dash", 0.2))
	var dist := float(o.get("dist", 2.5)) * RK
	var deg := float(o.get("deg", 0.0))
	rig.call("play", clip, float(Moves.clip(clip)["hit"]) / lead, 0.08)
	_tele(brk, float(o.get("big", 1.0)), lead)
	_turn = 14.0
	sub = ""
	if dash > 0.0:
		_at(maxf(lead - dash - 0.03, 0.0), func() -> void:
			if _n == n:
				_go(func() -> Vector3: return _near_tgt(dist, deg), dash, 0.06))
	_at(lead - 0.05, func() -> void:
		if _n == n:
			_turn = 1.5)
	_at(lead, func() -> void:
		if _n != n:
			return
		var reach := float(o.get("reach", 4.2))
		_arc(float(o.get("roll", 0.0)), reach * 1.15, float(o.get("span", 170.0)), bool(o.get("rev", false)))
		_swing(tag, reach, float(o.get("arc", 150.0)), float(o.get("dy", 2.6)),
				_i(float(o.get("dmg", 9.0)), bool(o.get("heavy", false)), float(o.get("kb", 8.0)), str(o.get("launch", "")), brk))
		_snd(str(o.get("snd", "sword_cleave")), float(o.get("vol", -2.0)), float(o.get("pitch", 1.2)))
		_cam(global_position, float(o.get("shake", 0.16)))
		if o.has("cb"):
			(o["cb"] as Callable).call())


## 飞出去的月牙。不是红招的都能弹回去（sg_volley 管）
func _crescent(from: Vector3, dir: Vector3, roll: float, r: float, v: float, life: float, info: Dictionary, p := {}) -> Node3D:
	var tag := str(info.get("tag", "")) if info.has("tag") else _tag("cr")      # 给了 tag = 和那一刀算同一下，不重复挨
	var st := {"w": 0.0, "reg": {}}
	var pl: Dictionary = pal() if p.is_empty() else p
	var n := SgFx.crescent(from, dir, roll, r, v, life, pl, func(nd: Node3D, _tt: float, dt: float) -> void:
		if nd.has_meta("gone"):
			return
		# 能弹的碰到人了：先停在身上等 GRACE 秒（晚一两帧按的弹反也接得住），过了才算挨打
		var reg: Dictionary = st["reg"]
		if not reg.is_empty() and player != null and not player.dead and not _hit_tags.has(tag) and SgFx.crescent_near(nd, player.center(), r):
			if bool(vol.call("hold", reg)):
				nd.set_meta("hold", true)
				return
		if nd.has_meta("hold"):
			nd.remove_meta("hold")
		if _test(tag, info, nd.global_position - dir * 3.0, func(q: Vector3) -> bool: return SgFx.crescent_near(nd, q, r)):
			SgFx.impact(player.center(), dir, 0.9, pl)
		st["w"] = float(st["w"]) + v * dt
		if float(st["w"]) > 7.0:
			st["w"] = 0.0
			wreck.call("hit", nd.global_position, 3.2, 2.2, dir, true))
	if not bool(info.get("brk", false)):
		var wr: WeakRef = weakref(n)
		var lp: Array[Vector3] = [from]
		st["reg"] = vol.call("register", func() -> Vector3:
			var nd := wr.get_ref() as Node3D
			if nd != null:
				lp[0] = nd.global_position
			return lp[0], v, func(perfect: bool) -> void:
			var nd := wr.get_ref() as Node3D
			if nd == null:
				return
			nd.set_meta("gone", true)
			nd.queue_free()
			_hit_tags[tag] = _t
			_wave_back(nd.global_position, r, v, roll, info, 1, perfect), func() -> bool:
			var nd := wr.get_ref() as Node3D
			return nd != null and not nd.is_queued_for_deletion(), r)
	return n


var _rally := 0                                  # 这一轮对弹，它打算再还几下


## 被弹回去的光波：金色的，直追它。它有时候会再抽回来，一来一回越来越快；抽不动了就是一个大空门
func _wave_back(p: Vector3, r: float, v: float, roll: float, info: Dictionary, n: int, perfect: bool) -> void:
	if n == 1:
		_rally = 0 if not perfect else (randi_range(0, 1) if phase == 0 else randi_range(1, 3))
	var v2 := minf(v * 1.55 + 10.0 * float(n), 120.0)
	var d := (aim_point() - p).normalized()
	var k := {"done": false}
	SgFx.crescent(p, d, roll, r * 0.9, v2, 2.0, Volley.GOLD, func(nd: Node3D, _tt: float, _dt: float) -> void:
		if bool(k["done"]):
			return
		var to := aim_point() - nd.global_position
		nd.global_position += to.normalized() * v2 * _dt - d * v2 * _dt      # 追着它拐
		if to.length() < maxf(v2 * _dt * 1.3, 2.6):
			k["done"] = true
			nd.queue_free()
			if _rally > 0 and alive() and (state == S.IDLE or state == S.ATTACK) and sword != "none" and sub != "swap":
				_rally -= 1
				rig.call("play", "guard_b", 1.0, 0.04)
				SgFx.clash(aim_point() + _fwd() * 1.4, _fwd(), 1.3, pal())
				_arc(randf_range(-70.0, 70.0), 4.4, 170.0)
				_snd("clash", 3.0, 0.85 + 0.1 * float(n))
				Combat.hitstop(0.05, 0.0)
				var i2 := info.duplicate()
				i2.erase("tag")
				var a := aim_point() + _fwd() * 2.0
				var nn := _crescent(a, (tgt_center() - a).normalized(), randf_range(-80.0, 80.0), r, minf(v2 * 1.05, 105.0), 2.2, i2)
				nn.set_meta("rally", n + 1)
			else:
				_got_back(nd.global_position, 1.6 + 0.8 * float(n), n))


## 弹回去的打中它了（sg_boss 里算伤害和踉跄）
func _got_back(_p: Vector3, _k: float, _n_: int) -> void:
	pass


## 贴着地：补地面的效果（在天上出招时不补）
func _low() -> bool:
	return hover < 3.0


## 身前 d 米的地面上（在天上就是身前）
func _ahead(d: float) -> Vector3:
	var p := global_position + _fwd() * d
	if _low():
		p.y = _gy(p.x, p.z) + 0.1
	return p


# ====================================================================
# 换掉 boss_kit 里按巨物写的表现
# ====================================================================

func _took_fx() -> void:
	if _took.is_empty() or not is_instance_valid(_took[0]):
		return
	var p: BkPart = _took[0]
	if p.has_meta("detached"):
		return
	var c := p.global_position
	var d := Vector3.UP
	if is_instance_valid(_took[1]) and _took[1] is Node3D:
		d = (c - (_took[1] as Node3D).global_position).normalized()
	var heavy := bool(_took[2])
	SgFx.impact(c + Nv.rand_dir() * 0.4, d, 1.25 if heavy else 0.5, Nv.PAL_CRIMSON)
	if heavy and Crit.mine(_took[1] as Node):
		rig.set("hold_t", 0.07)
		_cam(c, 0.32)


func _crack_at(_p: BkPart, _to: Vector3, _k: float, _mine: bool) -> void:
	pass


func _hit_mats() -> Array:
	return []


func _warn(_p: Vector3) -> void:
	_tele()


func _impact_fx(p: Vector3, r: float, power: float, _word: String) -> void:
	Nv.explosion(p, r * 0.6, true, {"flash": 0.5})
	_cam(p, 0.6 * power)
	Sfx.play("slam", 2.0, 0.6)

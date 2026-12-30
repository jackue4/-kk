extends "res://scripts/sword_god/sg_arts.gd"
## 葬神剑主（神格者原型，设计 _tasks/sword_god/DESIGN.md）：招式、换剑、挨打的规矩、转阶段、击败。
## 手里是什么剑就用什么招。持剑站着 = 正面打不动（格开，连打四下挨反斩）；一套打完收招 open_t 秒能打；
## 手里这柄用够了就扔向主角、奔场上的下一柄 —— 奔过去到拔出来这一段空手（sub = "swap"），伤害加倍，被重击打中就掉下来。
## 场上的名剑主角也能打：轻攻几下打碎（逼它改拿别的），重击 / 连段收尾 = 打飞了掷向它。
## 故意不写 class_name。

const Ult := preload("res://scripts/sword_god/sg_ult.gd")
const Halo := preload("res://scripts/sword_god/sg_halo.gd")

const PULL: Array[float] = [1.15, 0.9, 0.8]      # 蹲在剑柄上拔剑要多久（破绽）
const GUARD_K := 0.10                            # 正面打在剑上
const SWAP_K := 2.0                              # 空手换剑时
const DOWN_K := 2.5                              # 打下来以后

var ult: Node3D = null
var halo: Node3D = null
var stats2 := {"guarded": 0, "swap": 0, "down": 0, "broke": 0, "fling": 0, "cut": 0, "dmg_guard": 0.0, "dmg_open": 0.0, "dmg_swap": 0.0, "dmg_down": 0.0, "dmg_fling": 0.0}

var spirit := 0.0                                # 剑势（0~1）：硬砍它的剑会喂出来，放着不砍慢慢散；满了 = 下一次换剑剑自己飞到手里，不露空
var _full := false
var _sp_t := 0.0
var _g_n := 0
var _g_t := -9.0
var _cnt_cd := -9.0
var _g_anim := -9.0
var _g_alt := false
var _swap_dmg := 0.0
var _cut_cd := -9.0
var _k_now := 1.0


func _init() -> void:
	boss_name = "葬神剑主"
	boss_title = "万剑为冢 · 诸神长眠"
	eng_tag = "THE GODGRAVE SWORDLORD"
	height = 1.9 * SC
	hp_base = 11000.0
	phase_at = [0.66, 0.33]
	phase_names = ["一剑", "群葬", "归葬"]
	gap = [0.85, 0.6, 0.45]
	speed = [1.0, 1.0, 1.0]
	col_main = Color(1.0, 0.16, 0.24)
	col_alt = Color(0.62, 0.82, 1.0)
	hit_tone = Color(1.0, 0.5, 0.45)
	roam = 150.0
	snd_roar = "sword_gate_gather"
	snd_die = "shatter"


func _ready() -> void:
	super()
	ult = Ult.new()
	ult.name = "Ult"
	ult.set("b", self)
	add_child(ult)
	halo = Halo.new()
	halo.name = "Halo"
	halo.set("b", self)
	add_child(halo)


func _process(delta: float) -> void:
	super(delta)
	_tick_foe()
	var dt := Combat.cdt(delta)
	if state == S.DORMANT or state == S.DYING or state == S.DEAD:
		return
	if _t - _g_t > 1.2:
		spirit = maxf(spirit - dt * 0.09, 0.0)
	var f := spirit >= 1.0 or (_full and spirit > 0.6)
	if f and not _full:
		Nv.flare(aim_point(), 4.5, 0.4, {"power": 0.45, "pal": Nv.PAL_CRIMSON, "ring": 1.0})
		Sfx.play_at("sword_gate_gather", global_position, 0.0, 1.5, 24.0, 140.0)
	_full = f
	if _full and sword != "none":
		_sp_t += dt
		while _sp_t > 0.05:
			_sp_t -= 0.05
			var a: Vector3 = rig.call("blade_root")
			var c: Vector3 = rig.call("blade_tip")
			Nv.emit(Nv.SPARK, a.lerp(c, randf()) + Nv.rand_dir() * 0.15, Vector3.UP * randf_range(1.0, 3.5), randf_range(0.25, 0.5), 0.3, 0.05, 0.9, 1.0, 0.0, 1.6, 0.0, Color(1.0, 0.35, 0.35))


func moves() -> Array[String]:
	return ["th3", "thrust", "sky", "slam", "sweep", "whirl", "cres", "full", "fade", "flurry", "exec", "cross", "cnt", "swap", "call", "rain", "comet", "lattice", "wheel", "rdash", "sever", "rift", "duel"]


## 这一招要拿哪柄剑（自检点招用）
static func sword_for(nm: String) -> String:
	match nm:
		"th3", "thrust", "sky": return "thunder"
		"slam", "sweep", "whirl": return "mountain"
		"cres", "full", "fade": return "moon"
		"flurry", "exec", "cross": return "burial"
	return ""


func _weights(d: float, alt: float) -> Dictionary:
	var w := {}
	match sword:
		"thunder": w = {"th3": 3.0, "thrust": 3.0 if d > 7.0 else 1.4, "sky": 1.8 if alt < 14.0 else 1.0}
		"mountain": w = {"slam": 2.4, "sweep": 2.6 if d < 12.0 else 1.2, "whirl": 1.6}
		"moon": w = {"cres": 2.6, "full": 1.9, "fade": 3.0 if d < 7.0 else 0.2}
		"burial": w = {"flurry": 2.4, "exec": 2.2, "cross": 1.7}
	if not w.is_empty():
		w["duel"] = [1.5, 1.8, 2.0][mini(phase, 2)] * (1.3 if d > 12.0 else 1.0)      # 问剑：专门给弹反的一波，三个阶段都有
	if phase >= 1 and not w.is_empty():
		# 二阶起：弹幕和裂步掺进来，离得越远越爱放弹幕
		var far := 1.5 if d > 12.0 else 1.0
		w["comet"] = 2.6 * far
		w["lattice"] = 1.9 * far
		w["wheel"] = 1.9
		w["rdash"] = 2.6
	return w


func _choose() -> void:
	if only != "":
		var w := sword_for(only)
		if w != "" and sword != w:
			take(w)
		if only == "rain" and sword != "none":
			_open_hand()
		attack(only)
		_gap = 1.6
		return
	var gr := _grand_due()
	if gr != "":
		attack(gr)
		return
	super()
	if phase >= 1:
		_air_h = randf_range(5.0, 8.5) if randf() < 0.5 else 1.6      # 打完这一招，一半时候浮高：上天来打
	if bool(halo.get("on")) and state == S.ATTACK:
		_at(0.9, func() -> void: halo.call("fire", 3))


# ====================================================================
# 雷剑 · 惊蛰：快
# ====================================================================

## 三闪：左、右、劈，每一下从另一侧切进来；二阶起第三下会压着不落（慢刀）
func _a_th3() -> void:
	_begin("th3", 2.5)
	var late := phase >= 1 and randf() < 0.55
	var l3 := 0.86 if late else 0.44
	_cut("th_r", 0.50, {"deg": 35.0, "dmg": 8.0, "roll": 14.0, "pitch": 1.45})
	_at(0.72, func() -> void: _cut("th_l", 0.42, {"deg": -60.0, "dmg": 8.0, "roll": -16.0, "rev": true, "pitch": 1.55}))
	_at(1.36, func() -> void: _cut("th_o_late" if late else "th_o", l3, {"deg": 25.0, "dist": 2.3, "dmg": 13.0, "heavy": true, "kb": 15.0, "launch": "down", "roll": -90.0, "reach": 4.4, "shake": 0.28, "cb": _th3_end}))
	_recover(1.36 + l3 + 0.12, 1.0)


func _th3_end() -> void:
	if _low():
		SgFx.thunder(_ahead(2.6), 3.2, pal())
	_snd("mag_thunder", -5.0, 1.2)


## 一线天：退开，伏身，一道直线贯过去
func _a_thrust() -> void:
	_begin("thrust", 5.0)
	rig.call("set_stance", "back")
	_go(func() -> Vector3: return _near_tgt(10.0, 0.0), 0.34, 0.2)
	var n := _n
	var lead := 0.78
	var st := {"d": Vector3.FORWARD, "a": Vector3.ZERO}
	_at(0.36, func() -> void:
		if _n != n:
			return
		rig.call("play", "th_thrust", 0.66 / lead, 0.1)
		_tele(false, 1.0, lead)
		_live(Nv.gather(rig.call("blade_tip"), 4.0, lead - 0.1, pal()["c_hot"], false))
		_snd("boss_sf_charge", -4.0, 1.5))
	_at(0.36 + lead - 0.46, func() -> void:
		if _n != n:
			return
		sub = "lock"
		var a := aim_point()
		var d := (tgt_center() + tgt_vel() * 0.22 - a).normalized()
		st["d"] = d
		st["a"] = a
		_yaw_goal = atan2(-d.x, -d.z)
		_turn = 30.0
		_pitch_goal = asin(clampf(d.y, -0.9, 0.9))
		_live(Nv.line(a, a + d * 30.0, 0.44, 0.22, 0.1, pal())))
	_at(0.36 + lead, func() -> void:
		if _n != n:
			return
		var a: Vector3 = st["a"]
		var d: Vector3 = st["d"]
		var b := a + d * 25.0
		var foot := b - Vector3.UP * AIM * SC
		_go(func() -> Vector3: return foot, 0.15, 0.2, 1.4)
		for i in 2:
			SgFx.bolt(a, b, 0.5 - 0.18 * float(i), 0.26, pal()["c_body"], 0.05, 18)
		Nv.slash(b, SgFx.plane(d, -60.0), 4.0, 2.6, 0.05, 0.25, 0.3)
		_snd("mag_thunder", -2.0, 1.35)
		_cam(a, 0.3)
		_line_hit(_tag("thr"), a, b, 1.35, _i(17.0, true, 18.0, "fwd"), 0.14)
		wreck.call("hit", b, 4.0, 2.6, d, true))
	_recover(0.36 + lead + 0.2, 1.25)


## 升雷：挑起来，人在天上一翻，带着雷砸下来。躲开地上那个圈
func _a_sky() -> void:
	_begin("sky", 7.0)
	var n := _n
	var st := {"p": Vector3.ZERO}
	_cut("th_up", 0.52, {"dist": 2.2, "dmg": 9.0, "launch": "up", "kb": 12.0, "roll": -105.0, "rev": true, "pitch": 1.35})
	_at(0.62, func() -> void:
		if _n == n:
			var h := tgt_pos().y
			_go(func() -> Vector3: return Vector3(tgt_pos().x, h + 11.0, tgt_pos().z) - _fwd() * 2.0, 0.32, 0.1))
	_at(0.96, func() -> void:
		if _n != n:
			return
		var p := tgt_pos() + tgt_vel() * 0.25
		var g := _gy(p.x, p.z)
		var low := p.y - g < 9.0
		p.y = g + 0.1 if low else p.y - 0.5
		st["p"] = p
		rig.call("play", "th_dive", 0.6 / 0.66, 0.08)
		_tele(false, 1.0, 0.66)
		_live(_zone(p + Vector3.UP * 0.15, 5.6, 0.66) if low else Nv.warn_cyl(p, 5.0, p.y - 3.0, p.y + 8.0, 0.66))
		_snd("boss_sf_charge", -3.0, 1.7))
	_at(1.48, func() -> void:
		if _n == n:
			var q: Vector3 = st["p"]
			_go(func() -> Vector3: return q, 0.14, 0.2, 1.0))
	_at(1.62, func() -> void:
		if _n != n:
			return
		var p: Vector3 = st["p"]
		sub = "lock"
		rig.call("play", "plunge", 0.75, 0.03)
		SgFx.thunder(p, 5.6, pal())
		Nv.explosion(p, 3.4, true, {"smoke": false, "flash": 0.6})
		_snd("thunder", 0.0, 1.1)
		_cam(p, 0.6)
		_blast(p, 4.0, 3.0, Vector3.DOWN, false)
		_ring_hit(_tag("sky"), p, 5.6, 3.2, _i(18.0, true, 16.0, "up"))
		if phase >= 1:
			_shock(p, 4.0, 19.0, _tag("sk2"), 2.2, 9.0, 1.0))
	_recover(1.72, 1.5)


# ====================================================================
# 山剑 · 不周：重
# ====================================================================

## 崩山：举过头顶劈下来，街面裂出去一条，竖着一道剑浪。红招。二阶起转身再劈一次
func _a_slam() -> void:
	_begin("slam", 4.0)
	var lead := 0.98
	_cut("mt_slam", lead, _slam_o())
	if phase >= 1:
		_at(lead + 0.34, func() -> void: _cut("mt_slam2", 0.74, _slam_o()))
		_recover(lead + 1.18, 1.55)
	else:
		_recover(lead + 0.1, 1.6)


func _slam_o() -> Dictionary:
	return {"dist": 3.6, "dash": 0.26, "dmg": 21.0, "heavy": true, "brk": true, "kb": 24.0, "launch": "down", "roll": -90.0, "reach": 5.2, "arc": 80.0, "dy": 3.2,
		"pitch": 0.62, "vol": 3.0, "shake": 0.75, "big": 1.6, "cb": _slam_fx}


func _slam_fx() -> void:
	var f := _fwd()
	var p := _ahead(4.8)
	_snd("slam", 3.0, 0.6)
	_snd("rock_break", -1.0, 0.7)
	_snd("sword_gate_cut", 1.0, 0.75)
	var info := _i(14.0, true, 18.0, "fwd", true)
	if not _low():
		info["tag"] = _cut_tag
		_crescent(aim_point() + f * 3.0 + Vector3.UP * 0.8, (tgt_center() - aim_point()).normalized(), -90.0, 4.2, 36.0, 0.85, info)
		return
	# 裂地：一道剑气撕着街面冲出去，往两边让
	var l := 34.0 if phase == 0 else 48.0
	var tag := _cut_tag
	var st := {"w": 0.0}
	SgFx.ripple(p + Vector3.UP * 2.0, 14.0, 0.5, 0.08)
	Nv.explosion(p, 2.6, true, {"flash": 0.4, "smoke": false})
	Nv.ring(p, 1.0, 11.0, 0.5)
	SgFx.burst_rocks(p, 22, 17.0, 0.25, 1.2, Vector3.UP * 0.9 + f * 0.4)
	SgFx.rend(p, f, l, 6.4, l / 46.0, pal(), func(q: Vector3, _tt: float, dt: float) -> void:
		var v := player.center() - q
		if absf(v.dot(f)) < 2.6 and absf(v.dot(f.cross(Vector3.UP))) < 1.7 and v.y < 5.6 and v.y > -2.0:
			_hit(tag, info, q - f * 2.0)
		st["w"] = float(st["w"]) + 46.0 * dt
		if float(st["w"]) > 7.0:
			st["w"] = 0.0
			wreck.call("hit", q + Vector3.UP * 2.0, 3.8, 3.0, f, true, false))
	_blast(p, 3.8, 3.0, f, false)


## 横断：门板一样的剑抡大半圈。往上飞 / 往外退都行
func _a_sweep() -> void:
	_begin("sweep", 3.5)
	var lead := 0.88
	_cut("mt_sweep", lead, {"dist": 4.0, "dash": 0.26, "dmg": 17.0, "heavy": true, "kb": 26.0, "launch": "fwd", "roll": 4.0, "span": 240.0, "reach": 6.6, "arc": 235.0, "dy": 2.1,
			"pitch": 0.7, "vol": 2.0, "shake": 0.5, "big": 1.4, "cb": _sweep_fx})
	if phase >= 1 and randf() < 0.5:
		_at(lead + 0.36, func() -> void: _cut("mt_slam2", 0.78, _slam_o()))
		_recover(lead + 1.24, 1.5)
	else:
		_recover(lead + 0.12, 1.25)


func _sweep_fx() -> void:
	wreck.call("ring", global_position, 6.0, global_position.y + 1.5, 4.0, 3.0, 2.4)
	_snd("rock_break", -4.0, 0.8)
	_snd("sword_gate_cut", -1.0, 0.9)
	SgFx.ripple(aim_point(), 12.0, 0.45, 0.06)
	if _low():
		Nv.ring(global_position, 2.0, 10.5, 0.45)
		SgFx.burst_rocks(global_position, 16, 12.0, 0.15, 0.7, Vector3.UP * 0.7, 1.6)


## 回山：抡圆了追着人转。退开等它停 —— 停下来晕一会儿
func _a_whirl() -> void:
	_begin("whirl", 8.0)
	var n := _n
	var lead := 0.72
	var spin := 1.05
	rig.call("play", "mt_spin", 0.66 / lead, 0.1)
	_tele(false, 1.5, lead)
	for i in 6:
		_at(lead + float(i) * 0.18, func() -> void:
			if _n != n:
				return
			_swing(_tag("wh"), 5.4, 360.0, 2.2, _i(7.0, i == 5, 10.0 if i < 5 else 24.0, "fwd" if i == 5 else ""))
			_arc(6.0 * (1.0 if i % 2 == 0 else -1.0), 6.0, 250.0)
			_snd("sword_cleave", -2.0, 0.8 + 0.05 * float(i))
			wreck.call("ring", global_position, 5.0, global_position.y + 1.5, 4.0, 2.6, 2.0))
	_at(lead - 0.12, func() -> void:
		if _n != n:
			return
		_wins.append([_t + spin, func() -> void:
			var to := tgt_pos() - global_position
			to.y = clampf(to.y, -4.0, 4.0)
			vel = vel.lerp(to.limit_length(1.0) * (12.0 if phase == 0 else 15.0), 0.16)]))
	_at(lead + spin, func() -> void:
		if _n == n:
			vel = Vector3.ZERO)
	_recover(lead + spin + 0.1, 1.7)


# ====================================================================
# 月剑 · 望舒：远
# ====================================================================

## 三钩月：拉开，横、横、竖三道月牙；二阶起再补一个叉
func _a_cres() -> void:
	_begin("cres", 2.5)
	var n := _n
	var t := 0.0
	if _hd(tgt_pos(), global_position) < 10.0:
		rig.call("set_stance", "back")
		_go(func() -> Vector3: return _near_tgt(11.0, 25.0 * _side), 0.36, 0.2)
		t = 0.38
	var seq: Array = [["mn_r", 0.56, 8.0], ["mn_l", 0.44, -8.0], ["mn_o", 0.50, -90.0]]
	if phase >= 1:
		seq.append(["mn_r", 0.46, 42.0])
		seq.append(["mn_l", 0.42, -42.0])
	for e: Array in seq:
		_at(t, func() -> void:
			if _n == n:
				_cut(str(e[0]), float(e[1]), {"dash": 0.0, "dmg": 9.0, "reach": 4.4, "roll": float(e[2]), "rev": str(e[0]) == "mn_l", "snd": "sword_qi", "pitch": 1.15,
						"cb": func() -> void: _shoot(float(e[2]), 4.2, 46.0, 1.05, _i(10.0, false, 11.0))}))
		t += float(e[1]) + 0.14
	_recover(t + 0.02, 1.15)


## 朝主角推一道月牙（带一点提前量）
func _shoot(roll: float, r: float, v: float, life: float, info: Dictionary) -> void:
	var a := aim_point()
	var d := (tgt_center() + tgt_vel() * 0.14 - a).normalized()
	_crescent(a + d * 2.0, d, roll, r, v, life, info)


## 望舒满月：收刀入怀，一整圈月光推出去。换个高度，或者贴到它怀里
func _a_full() -> void:
	_begin("full", 7.0)
	var n := _n
	var lead := 1.0
	rig.call("play", "mn_full", 0.82 / lead, 0.12)
	_tele(false, 1.4, lead)
	_live(Nv.gather(aim_point(), 9.0, lead - 0.05, pal()["c_hot"], true))
	# 光环的高度蓄到 LOCK 秒时按人的高度定下（只在它脚到头之间），提示圈这时亮在这个高度：看见圈再换高度就躲得开。
	# 不在起手就定：空战里人本来就上下飘，起手定的话不用躲也打不中。
	# 2026-12-22 修：原来从胸口往下 0.7 米出，SC 放大后离地约三米，站在同一高度的人永远打不到
	var lock := 0.45
	var st := {"oy": 0.95}
	_at(lock, func() -> void:
		if _n != n:
			return
		st["oy"] = clampf(tgt_center().y - global_position.y, 0.95, 1.9 * SC)
		SgFx.hoop(global_position + Vector3.UP * float(st["oy"]), Vector3.UP, 13.0, 3.7, lead - lock, pal()))
	_snd("sword_gate_gather", -2.0, 1.3)
	for i in 1 if phase == 0 else 2:
		_at(lead + 0.62 * float(i), func() -> void:
			if _n != n:
				return
			var c := global_position + Vector3.UP * float(st["oy"])
			if i == 1:
				c.y = clampf(tgt_center().y, c.y - 6.0, c.y + 6.0)
				rig.call("play", "mn_back", 1.1, 0.06)
			_moon_ring(c))
	_recover(lead + (0.15 if phase == 0 else 0.85), 1.35)


func _moon_ring(c: Vector3) -> void:
	var tag := _tag("full")
	var v := 30.0
	var st := {"w": 0.0}
	Nv.wave(c, 4.8, v, 1.0, 1.35, {"air": true, "pal": pal(), "vis": 1.5})
	Nv.run(1.35, func(_nd: Node3D, tt: float, dt: float) -> void:
		var r := 4.8 + v * tt
		var w := player.center() - c
		if absf(Vector2(w.x, w.z).length() - r) < 1.2 and absf(w.y) < 1.5:
			_hit(tag, _i(16.0, true, 18.0, "fwd"), c)
		st["w"] = float(st["w"]) + v * dt
		if float(st["w"]) > 8.0:
			st["w"] = 0.0
			wreck.call("ring", c, r, c.y, 9.0, 2.6, 2.0))
	_arc(0.0, 7.0, 300.0)
	_snd("sword_qi", 2.0, 0.8)
	_cam(c, 0.35)


## 残月：贴得太近就一刀划开、人已经退远了，原地留一弯月牙
func _a_fade() -> void:
	_begin("fade", 4.0)
	_cut("mn_back", 0.46, {"dash": 0.0, "dmg": 10.0, "reach": 4.6, "roll": -20.0, "kb": 14.0, "snd": "sword_qi", "pitch": 1.3, "cb": func() -> void:
		_shoot(-20.0, 3.6, 26.0, 0.9, _i(9.0, false, 10.0))
		_go(func() -> Vector3: return _near_tgt(12.0, 20.0 * _side), 0.3, 0.3)})
	_recover(0.82, 0.75)


# ====================================================================
# 葬剑 · 归墟：二阶起
# ====================================================================

## 乱葬：六刀连着来，停一拍，最后一刀格不住
func _a_flurry() -> void:
	_begin("flurry", 5.0)
	var n := _n
	var k := 0.53 / 0.56
	var rolls: Array[float] = [12.0, -14.0, -90.0, -80.0, 26.0, -30.0]
	rig.call("play", "bu_flurry", k, 0.1)
	_tele(false, 1.0, 0.53 / k)
	for i in 6:
		var at_t := (0.53 + 0.19 * float(i)) / k
		_at(at_t - 0.12, func() -> void:
			if _n == n:
				_turn = 16.0
				_go(func() -> Vector3: return _near_tgt(3.5, 34.0 * (1.0 if i % 2 == 0 else -1.0)), 0.11, 0.04))
		_at(at_t, func() -> void:
			if _n != n:
				return
			_swing(_tag("fl"), 4.0, 160.0, 2.4, _i(5.0, false, 4.0), 0.07)
			_arc(rolls[i], 4.6, 160.0, i % 2 == 1)
			_snd("sword_cleave", -3.0, 1.35 + 0.05 * float(i)))
	var t := (0.46 + 0.19 * 6.0 + 0.44) / k
	_at(t - 0.42, func() -> void:
		if _n == n:
			_tele(true, 1.3, 0.42))
	_at(t - 0.16, func() -> void:
		if _n == n:
			_go(func() -> Vector3: return _near_tgt(3.9, 0.0), 0.13, 0.05))
	_at(t, func() -> void:
		if _n != n:
			return
		_swing(_tag("fl"), 4.8, 110.0, 3.0, _i(19.0, true, 22.0, "down", true))
		_arc(-90.0, 5.6, 190.0)
		_shoot(-90.0, 3.8, 40.0, 0.6, _i(10.0, true, 12.0))
		_snd("sword_gate_cut", 1.0, 1.0)
		_cam(global_position, 0.45)
		if _low():
			_blast(_ahead(3.0), 3.6, 2.6, _fwd(), false))
	_recover(t + 0.12, 1.45)


## 一瞬千丘：收剑。先看见线，再听见声
func _a_exec() -> void:
	_begin("exec", 7.0)
	var n := _n
	rig.call("play", "bu_exec", 0.68 / 1.25, 0.12)
	_tele(false, 1.3, 1.24)
	_go(func() -> Vector3: return _near_tgt(9.5, 40.0 * _side), 0.3, 0.2)
	_snd("sword_gate_gather", -1.0, 1.5)
	var segs: Array = []
	for i in 6 if phase == 1 else 8:
		_at(0.42 + 0.05 * float(i), func() -> void:
			if _n != n:
				return
			var c := tgt_center() + tgt_vel() * 0.25
			if i > 0:
				c += Nv.rand_dir() * Vector3(5.0, 2.0, 5.0)
			var a := randf() * TAU
			var d := Vector3(cos(a), randf_range(-0.35, 0.35), sin(a)).normalized()
			segs.append([c - d * 24.0, c + d * 24.0])
			_live(Nv.line(c - d * 24.0, c + d * 24.0, 0.82 - 0.01 * float(i), 0.16, 0.08, pal())))
	_at(1.24, func() -> void:
		if _n != n:
			return
		_snd("sword_gate_cut", 3.0, 1.1)
		_cam(tgt_pos(), 0.5)
		for i in segs.size():
			_at(0.04 * float(i), _cut_line.bind(segs[i], i % 2 == 0)))
	_recover(1.62, 1.45)


func _cut_line(sg: Array, dig: bool) -> void:
	var a: Vector3 = sg[0]
	var b: Vector3 = sg[1]
	var mid := (a + b) * 0.5
	SgFx.bolt(a, b, 0.34, 0.24, pal()["c_body"], 0.0, 4)
	Nv.slash(mid, SgFx.plane((b - a).normalized().cross(Vector3.UP).normalized(), randf_range(-40, 40)), 7.0, 2.2, 0.05, 0.24, 0.16)
	_line_hit(_tag("ex"), a, b, 0.95, _i(9.0, false, 6.0), 0.06)
	if dig:
		wreck.call("hit", mid + (b - a).normalized() * 12.0, 3.0, 2.0, b - a, true)


## 十字冢：两刀叠成一个叉推过来，跟着把剑也掷出去 —— 掷完它就是空手
func _a_cross() -> void:
	_begin("cross", 8.0)
	var n := _n
	for e: Array in [["bu_cross_a", 0.0, 0.50, 45.0], ["bu_cross_b", 0.60, 0.42, -45.0]]:
		_at(float(e[1]), func() -> void:
			if _n == n:
				_cut(str(e[0]), float(e[2]), {"dash": 0.0, "dmg": 9.0, "reach": 4.0, "roll": float(e[3]), "rev": float(e[3]) < 0.0, "snd": "sword_qi", "pitch": 0.95,
						"cb": func() -> void: _shoot(float(e[3]), 4.6, 34.0, 1.2, _i(11.0, true, 13.0))}))
	_at(1.22, func() -> void:
		if _n == n:
			_throw(0.46))
	_recover(1.80, 0.5)


# ====================================================================
# 反斩：正面连打被格开四下，横着一推把人送出去
# ====================================================================

func _a_cnt() -> void:
	_begin("cnt", 0.0)
	var mt := sword == "mountain"
	uses += 1
	_cut("mt_sweep" if mt else "th_l", 0.44, {"dash": 0.12, "dist": 2.2, "dmg": 11.0, "kb": 20.0, "launch": "fwd", "roll": -8.0, "rev": not mt, "reach": 4.4, "arc": 200.0, "shake": 0.3})
	_recover(0.58, 0.35)


# ====================================================================
# 弹反：丢出来的飞剑、光波被打回来
# ====================================================================

var _poise := 0.0                                # 挨了多少弹回来的（满 POISE_MAX 就踉跄）
var _poise_t := -9.0
const POISE_MAX := 4.0


func _got_back(p: Vector3, k: float, n: int) -> void:
	if not alive():
		return
	stats2["back"] = int(stats2.get("back", 0)) + 1
	SgFx.impact(p, _fwd() * -1.0, clampf(0.6 + k * 0.3, 0.6, 1.8), Volley.GOLD)
	_snd("sword_counter" if n > 1 else "hit_crit", 1.0, 1.0 + 0.05 * float(n))
	if invuln() or puppet or state == S.ULT:
		return
	rig.set("hold_t", 0.06)
	var dm := max_hp * 0.0045 * k
	Vfx.damage_number(p + Vector3.UP * 1.2, EnemyDummy.shown_dmg(self, dm), Volley.GOLD["c_hot"], {"heavy": k > 1.2, "crit": k > 1.2})
	var h0 := hp
	net_damage("", dm, 0.0)
	stats2["dmg_back"] = float(stats2.get("dmg_back", 0.0)) + h0 - hp
	if not alive() or invuln():
		return
	if _t - _poise_t > 9.0:
		_poise = 0.0
	_poise_t = _t
	_poise += k
	spirit = maxf(spirit - 0.2 * k, 0.0)
	if _poise >= POISE_MAX and state != S.DOWN and atk != "stagger" and atk != "duel" and not _grand:      # 问剑一串不打断，最后一柄另算
		_poise = 0.0
		Combat.hitstop(0.14, 0.0)
		Combat.slowmo(0.25, 0.2, 0.3)
		_cam(p, 0.7)
		SgFx.impact(aim_point(), -_fwd(), 1.8, Volley.GOLD)
		_stagger(2.6)


## 主角卡准了一次瞬移：它也亏一点架势
func _just_seen() -> void:
	_poise_t = _t
	_poise += 0.5


# ====================================================================
# 换剑
# ====================================================================

## 把手里的剑朝主角掷过去，过后插在附近
func _throw(lead := 0.46) -> void:
	if sword == "none":
		return
	var n := _n
	var id := sword
	rig.call("play", "throw", 0.40 / lead, 0.08)
	_tele(false, 1.2, lead)
	_at(lead, func() -> void:
		if _n != n or sword != id:
			return
		var a: Vector3 = rig.call("hand_pos")
		var aim := tgt_center() + tgt_vel() * 0.18
		var bl: Blade = blades[id]
		drop_hand()
		_snd("sword_sea_fire", 0.0, 1.0)
		var slot := _free_slot(aim + (aim - a).normalized() * 6.0)
		slot_of[id] = slot
		var sec := clampf(a.distance_to(slot) / 42.0, 0.35, 1.1)
		bl.fly(a, slot, sec, 0.0, func() -> void:
			_part_on(id, true)
			Sfx.play_at("sword_sea_stick", slot, 1.0, 0.9, 20.0, 140.0))
		var tag := _tag("tw")
		var st := {"p": a}
		var reg: Dictionary = vol.call("register", func() -> Vector3: return bl.global_position, 42.0, func(_perfect: bool) -> void:
			# 把它掷过来的剑原样打回去
			bl.held = false
			_hit_tags[tag] = _t
			slot_of.erase(id)
			_part_on(id, false)
			bl.chase(bl.global_position, func() -> Vector3: return aim_point(), 92.0, func() -> void: _flung(id, true)), func() -> bool: return bl.st == Blade.B.FLY and not _hit_tags.has(tag), 2.2)
		Nv.run(sec + 0.4, func(_nd: Node3D, _tt: float, _dt: float) -> void:
			var q := bl.global_position
			var c := Geometry3D.get_closest_point_to_segment(player.center(), st["p"], q)
			st["p"] = q
			if bl.st != Blade.B.FLY or _hit_tags.has(tag):
				bl.held = false
				return
			if c.distance_to(player.center()) < 1.5 or bl.held:
				# 碰到人了：先停在半空等 GRACE 秒（晚一两帧按的弹反也接得住），过了才算挨打
				bl.held = not player.dead and bool(vol.call("hold", reg))
				if not bl.held:
					_hit(tag, _i(12.0, true, 14.0), a)))


func _choose_next() -> String:
	var best := ""
	var bw := -1.0
	var ok := allowed()
	for id in planted():
		if not ok.has(id):
			continue
		var w := randf() + (0.0 if id == _last_sword else 0.8) + clampf(1.0 - global_position.distance_to((blades[id] as Blade).at) / 40.0, 0.0, 1.0) * 1.2
		if id == "burial":
			w += 0.35
		if w > bw:
			bw = w
			best = id
	return best


func _a_swap() -> void:
	var nx := _choose_next()
	if nx == "":
		attack("rain")
		return
	if _full and sword != "none":
		_spirit_swap(nx)
		return
	if phase >= 1 and randf() < (0.35 if phase == 1 else 0.5):
		_a_call()
		return
	_begin("swap", 0.0)
	var n := _n
	var t := 0.0
	var b: Blade = blades[nx]
	pick = nx
	_snd("swap_sword", 0.0, 0.9)
	var f := _flat(tgt_pos() - b.at)
	Nv.flare(b.mid() + Vector3.UP, 5.0, 0.4, {"power": 0.45, "pal": b.pal()})
	if sword != "none":
		_throw(0.46)
		t = 0.62
	_at(t, func() -> void:
		if _n == n:
			_open_hand()
			rig.call("set_stance", "dash")
			var dur := clampf(global_position.distance_to(b.perch_p(f)) / 30.0, 0.45, 1.0)
			_go(func() -> Vector3: return b.perch_p(f), dur, 0.0, 1.6)
			_perch(nx, dur))


## 剑势满了的换剑：下一柄直接飞到手里，一圈剑气荡开，全程不空手
func _spirit_swap(nx: String) -> void:
	_begin("swap", 0.0)
	var n := _n
	var b: Blade = blades[nx]
	pick = nx
	sub = "spirit"
	stats2["spirit"] = int(stats2.get("spirit", 0)) + 1
	spirit = 0.35
	_full = false
	_snd("sword_gate_gather", 0.0, 1.4)
	rig.call("play", "spread", 1.4, 0.12)
	_part_on(nx, false)
	slot_of.erase(nx)
	_at(0.18, func() -> void:
		if _n != n:
			return
		b.chase(b.global_position, func() -> Vector3: return rig.call("hand_pos"), 120.0, func() -> void:
			if _n != n or state != S.ATTACK:
				_send(nx, aim_point(), aim_point(), 0.6, 5.0)
				return
			var old := sword
			var a: Vector3 = rig.call("hand_pos")
			if old != "none":
				_send(old, a, a, 0.7, 7.0)
			sub = ""
			pick = ""
			take(nx)
			SgFx.clash(aim_point(), Vector3.UP, 1.2, pal())
			Nv.wave(aim_point(), 1.0, 22.0, 1.4, 0.5, {"air": true, "pal": pal()})
			_snd("sword_counter", 1.0, 1.0)
			if tgt_pos().distance_to(global_position) < 7.0:
				_hit(_tag("sw"), _i(6.0, false, 20.0, "fwd"), aim_point())
			_at(0.3, func() -> void:
				if _n == n and state == S.ATTACK:
					state = S.IDLE
					atk = ""
					rig.call("stop", 0.12)
					_gap = 0.1)))


func _open_hand() -> void:
	sub = "swap"
	_swap_dmg = 0.0
	stats2["swap"] = int(stats2["swap"]) + 1
	rig.call("stop", 0.1)
	ComicSfx.pop(aim_point() + Vector3.UP * 3.5, "OPEN!", {"size": 0.9, "tilt": -0.08})      # 不用屏幕中间的牌子：会正好盖住它
	if pick != "":
		rig.call("param", "rim_col", (Rig.PALS[pick] as Dictionary)["c_hot"])
	_turn = 14.0


func _perch(nx: String, dur: float) -> void:
	var n := _n
	var b: Blade = blades[nx]
	var pl := PULL[mini(phase, 2)]
	_at(dur, func() -> void:
		if _n == n:
			rig.call("play", "perch", 1.0, 0.12)
			Nv.ring(b.at + Vector3.UP * 0.1, 0.6, 4.0, 0.4)
			_snd("blade_draw", 0.0, 0.7))
	for k in 3:
		_at(dur + pl * (0.2 + 0.27 * float(k)), func() -> void:
			if _n == n:
				b.hit(b.hurt)
				Nv.sparks(b.at + Vector3.UP * 0.4, 8, 9.0, 0.22, Vector3.UP, 0.8, 0.4, -20.0, b.pal()["c_hot"]))
	_at(dur + pl, func() -> void:
		if _n == n:
			_pull(nx))


func _pull(id: String) -> void:
	var b: Blade = blades[id]
	if not b.planted():
		_stumble()
		return
	var p := b.at
	var n := _n
	sub = ""
	pick = ""
	take(id)
	rig.call("play", "pull", 1.0, 0.06)
	_snd("sword_counter", 1.0, 0.9)
	Nv.explosion(p, 2.6, true, {"smoke": false, "flash": 0.6})
	_shock(p, 1.0, 17.0, _tag("pull"), 2.4, 7.0, 0.55)
	_cam(p, 0.35)
	_blast(p, 2.8, 2.0, Vector3.UP, true)
	_at(0.7, func() -> void:
		if _n == n and state == S.ATTACK:
			state = S.IDLE
			atk = ""
			_gap = 0.25)


## 二阶起：不去拔了，抬手让剑自己飞过来。窗口更短
func _a_call() -> void:
	var nx := _choose_next()
	if nx == "":
		attack("rain")
		return
	_begin("call", 0.0)
	var n := _n
	var t := 0.0
	var b: Blade = blades[nx]
	pick = nx
	_snd("swap_sword", 0.0, 1.2)
	if sword != "none":
		_throw(0.46)
		t = 0.62
	_at(t, func() -> void:
		if _n == n:
			_open_hand()
			rig.call("play", "spread", 1.0, 0.18)
			_go(func() -> Vector3: return _near_tgt(7.5, 70.0 * _side) + Vector3.UP * 1.5, 0.4, 0.2))
	_at(t + 0.65, func() -> void:
		if _n != n:
			return
		if not b.planted():
			_stumble()
			return
		_part_on(nx, false)
		slot_of.erase(nx)
		b.chase(b.global_position, func() -> Vector3: return rig.call("hand_pos"), 70.0, _caught.bind(nx, n)))


func _caught(id: String, n: int) -> void:
	if _n != n or state != S.ATTACK:
		_send(id, aim_point(), aim_point(), 0.6, 5.0)       # 半路被打下来了：剑落回地上
		return
	sub = ""
	pick = ""
	take(id)
	SgFx.clash(aim_point(), Vector3.UP, 1.0, pal())
	_snd("sword_counter", 0.0, 1.1)
	state = S.IDLE
	atk = ""
	rig.call("stop", 0.12)
	_gap = 0.12


## 场上一柄都没了：跪下去再召一场剑雨。这一段最长的空手
func _a_rain() -> void:
	_begin("rain", 0.0)
	var n := _n
	_open_hand()
	_swap_dmg = -1.0e9                         # 打不断，但随便打
	rig.call("play", "kneel", 1.0, 0.15)
	_fall = true
	_vy = 0.0
	_snd("sword_sea_call", 1.0, 1.0)
	_at(1.6, func() -> void:
		if _n != n:
			return
		rig.call("play", "raise", 1.0, 0.25)
		var i := 0
		for id in allowed():
			if id != sword and (blades[id] as Blade).st == Blade.B.GONE:
				_fall_blade(id, 0.45 + 0.22 * float(i))
				i += 1)
	_at(3.4, func() -> void:
		if _n == n and state == S.ATTACK:
			sub = ""
			state = S.IDLE
			atk = ""
			_gap = 0.2
			rig.call("stop", 0.2))


## 一柄名剑从天上砸到一个空位上（地上先画圈）
func _fall_blade(id: String, wait: float) -> void:
	var p := _free_slot(tgt_pos())
	slot_of[id] = p
	Nv.sigil(p, 3.4, wait + 0.5, {"pal": Rig.PALS[id]})
	_at(wait, func() -> void:
		(blades[id] as Blade).fly(p + Vector3(randf_range(-8, 8), 75.0, randf_range(-8, 8)), p, 0.5, 0.0, func() -> void:
			_part_on(id, true)
			_snd("sword_sea_stick", 3.0, 0.7)
			_cam(p, 0.35)
			_ring_hit(_tag("rn"), p, 3.4, 3.0, _i(12.0, true, 14.0, "up"))))


## 正要拔的那柄没了
func _stumble() -> void:
	stats2["cut"] = int(stats2["cut"]) + 1
	_down(3.2)


# ====================================================================
# 挨打
# ====================================================================

func _guarding(from: Node) -> bool:
	if sword == "none" or open_t > 0.0 or sub == "swap" or not (state == S.IDLE or state == S.MOVE or state == S.ATTACK):
		return false
	if state == S.ATTACK and from is Node3D:
		return _flat((from as Node3D).global_position - global_position).dot(_fwd()) > -0.25      # 出招时绕到背后能打
	return true


func _dmg_k() -> float:
	return _k_now


func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	if not alive():
		return -1
	if p.has_meta("detached"):
		return _blade_hit(p, info, from)
	if state == S.ULT:
		return int(ult.call("boss_hit", info, from))
	if sub == "gone":
		return -1                                  # 人在裂缝里
	var launch := str(info.get("launch", "")) != ""
	var g := _guarding(from)
	var key := "dmg_open"
	_k_now = 1.0
	if g:
		_k_now = GUARD_K
		key = "dmg_guard"
	elif state == S.DOWN:
		_k_now = DOWN_K
		key = "dmg_down"
	elif sub == "swap":
		_k_now = SWAP_K
		key = "dmg_swap"
	if _grand_due() != "" and not _grand:
		_k_now *= 0.35                             # 大招还没放，别想一口气跳过这一阶段
	var h0 := hp
	var ph := phase
	var r := super(p, info, from)
	stats2[key] = float(stats2[key]) + h0 - hp
	_k_now = 1.0
	if r < 0 or not alive() or invuln() or phase != ph:
		return r
	if g:
		stats2["guarded"] = int(stats2["guarded"]) + 1
		_guard_fx(from)
		return 1
	_flash2 = 1.0
	if bool(info.get("heavy", false)) or launch:
		rig.set("hold_t", 0.05)
	if sub == "swap" and not puppet:
		_swap_dmg += h0 - hp
		if _swap_dmg > -1.0e8 and (launch or _swap_dmg > max_hp * 0.035):
			_knock(from)
	return r


## 换剑的时候被打下来
func _knock(from: Node) -> void:
	stats2["down"] = int(stats2["down"]) + 1
	var d := _flat(global_position - (from as Node3D).global_position) if from is Node3D else -_fwd()
	Combat.hitstop(0.10, 0.0)
	ComicSfx.pop(aim_point() + Vector3.UP * 3.5, "BREAK!", {"size": 1.1, "tilt": -0.12})
	_down(4.2)
	vel = d * 13.0
	_vy = 5.0


func _guard_fx(from: Node) -> void:
	var c := aim_point() + _fwd() * 1.4
	if from is Node3D:
		c = aim_point() + (((from as Node3D).global_position + Vector3.UP) - aim_point()).normalized() * 1.5
	if _t - _g_anim > 0.13:
		_g_anim = _t
		SgFx.clash(c, (c - aim_point()).normalized(), 0.7, pal())
		Sfx.play_at("clash", c, -2.0, randf_range(0.95, 1.2), 20.0, 110.0)
		if state != S.ATTACK:
			_g_alt = not _g_alt
			rig.call("play", "guard_a" if _g_alt else "guard_b", 1.0, 0.05)
	if state == S.ATTACK and Crit.mine(from):
		spirit = minf(spirit + 0.09, 1.4)
	if puppet or state == S.ATTACK or not Crit.mine(from):
		return                                     # 只有真人的连打会招来反斩（AI 助战不算）
	if _t - _g_t > 2.2:
		_g_n = 0
	_g_t = _t
	spirit = minf(spirit + 0.12, 1.4)
	_g_n += 1
	if _g_n >= 4 and _t > _cnt_cd:
		_g_n = 0
		_cnt_cd = _t + 4.5                         # 隔几秒才再来一次，不然它只会反斩、自己的招出不来
		attack("cnt")


func _blade_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	var id := p.part.substr(2)
	var b: Blade = blades[id]
	if not b.planted() or state == S.SHIFT or state == S.ULT:
		return -1
	if not Crit.mine(from):
		return 0                                   # AI 助战不动剑：毁哪柄是玩家的决定
	if str(info.get("launch", "")) != "":
		_fling(id)
		return 0
	var r := super.part_hit(p, info, from)
	if not p.broken:
		b.hit(1.0 - p.own_hp / maxf(p.own_max, 1.0))
		SgFx.clash(b.at + Vector3.UP * 1.6, Vector3.UP, 0.5, b.pal())
		Sfx.play_at("clash", b.at, -3.0, 0.8, 20.0, 100.0)
	return r


## 打碎一柄
func _break_part(p: BkPart) -> void:
	if not puppet:
		net_event.emit("pb", [str(p.name)])
	p.broken = true
	p.set_foe(false)
	var id := p.part.substr(2)
	stats2["broke"] = int(stats2["broke"]) + 1
	_shatter(id)
	Combat.hitstop(0.08, 0.0)
	part_broken.emit(p.part)
	if pick == id and not puppet:
		_lost_pick()


## 它要去拔的那柄没了：已经空手 = 一脚踏空摔下来；剑还在手里 = 改奔别的
func _lost_pick() -> void:
	if sub == "swap":
		_stumble()
	elif state == S.ATTACK:
		_cancel()
		state = S.IDLE
		uses = 0
		_gap = 0.9
		rig.call("stop", 0.15)


func _shatter(id: String) -> void:
	var b: Blade = blades[id]
	SgFx.shatter(b.at if b.planted() else b.global_position, Vector3.UP, b.grip_h(), b.pal())
	Sfx.play_at("shatter", b.mid(), 2.0, 1.1, 24.0, 160.0)
	_cam(b.mid(), 0.3)
	b.vanish()
	slot_of.erase(id)


## 拔起来掷向它
func _fling(id: String) -> void:
	var b: Blade = blades[id]
	stats2["fling"] = int(stats2["fling"]) + 1
	_part_on(id, false)
	slot_of.erase(id)
	Combat.hitstop(0.07, 0.0)
	Sfx.play_at("sword_counter", b.at, 2.0, 1.15, 24.0, 160.0)
	Nv.ring(b.at + Vector3.UP * 0.2, 0.5, 5.0, 0.4)
	Nv.sparks(b.at + Vector3.UP * 0.5, 16, 16.0, 0.3, Vector3.UP, 0.6, 0.5, -20.0, b.pal()["c_hot"])
	ComicSfx.pop(b.at + Vector3.UP * 5.6, "SWING!", {"size": 0.9, "tilt": 0.1})
	_cam(b.at, 0.3)
	b.chase(b.global_position, func() -> Vector3: return aim_point(), 74.0, func() -> void: _flung(id))
	if pick == id and sub != "swap":
		_lost_pick()


func _flung(id: String, parried := false) -> void:
	var b: Blade = blades[id]
	var p := aim_point()
	var pa := b.pal()
	if not alive() or invuln() or puppet or state == S.ULT:
		SgFx.shatter(p, Vector3.UP, 2.0, pa)
		return
	if not parried and _t < _cut_cd and sub != "swap" and open_t <= 0.0 and state != S.DOWN and sword != "none":
		# 刚吃过一次亏，这柄它看见了：一剑劈开
		if state != S.ATTACK:
			rig.call("play", "guard_b", 1.0, 0.04)
		SgFx.shatter(p + _fwd() * 1.4, Vector3.UP, 2.0, pa)
		_arc(-60.0, 4.0, 150.0)
		_snd("clash", 1.0, 0.8)
		return
	var swap := sub == "swap"
	var h0 := hp
	SgFx.shatter(p, Vector3.UP, 2.2, pa)
	Nv.explosion(p, 1.3, false, {"smoke": false, "flash": 0.5})
	_snd("shatter", 2.0, 0.9)
	_cam(p, 0.45)
	Combat.hitstop(0.12, 0.0)
	Vfx.damage_number(p + Vector3.UP * 1.2, EnemyDummy.shown_dmg(self, max_hp * 0.03), pa["c_hot"], {"heavy": true, "crit": true})
	net_damage("", max_hp * 0.03, 0.0)
	stats2["dmg_fling"] = float(stats2["dmg_fling"]) + h0 - hp
	if not alive() or invuln():
		return
	_cut_cd = _t + 10.0
	if swap:
		stats2["down"] = int(stats2["down"]) + 1
		_down(4.2)
	elif state != S.DOWN:
		_stagger(1.9)


func _stagger(sec: float) -> void:
	_cancel()
	_begin("stagger", 0.0)
	uses += 1
	sub = "lock"
	rig.call("play", "stagger", 1.0 / sec, 0.05)
	var back := global_position - _fwd() * 2.6
	_go(func() -> Vector3: return back, 0.25, 0.3)
	ComicSfx.pop(aim_point() + Vector3.UP * 3.5, "OPEN!", {"size": 0.9, "tilt": -0.08})
	downed.emit(-1.0)
	_recover(0.0, sec / OPEN_K[mini(phase, 2)])


## 倒地：单膝跪下，手里的剑脱手
func _down(sec: float) -> void:
	_cancel()
	_n += 1
	spirit = 0.0
	state = S.DOWN
	down_left = sec
	_fall = true
	_vy = 0.0
	if sword != "none":
		var id := sword
		var a: Vector3 = rig.call("hand_pos")
		drop_hand()
		_send(id, a, global_position, 0.7, 6.0)
	rig.call("play", "kneel", 1.0, 0.1)
	_pitch_goal = 0.0
	Sfx.play("boss_cg_stagger", -4.0, 1.6)
	downed.emit(sec)
	_at(sec, func() -> void:
		rig.call("stop", 0.15)
		rig.call("set_stance", "back")
		_go(func() -> Vector3: return _near_tgt(9.5, 30.0 * _side), 0.4, 0.2)
		_shock(global_position, 0.8, 20.0, _tag("up"), 2.2, 5.0, 0.5)
		_rearm())
	_at(sec + 0.45, func() -> void:
		state = S.IDLE
		_gap = 0.6)


## 起身：一柄名剑自己飞回手里。不给的话它爬起来又得空手去换剑，会被同一招反复打下来、整场锁死（2026-12-17 自动对打试出来的）
func _rearm() -> void:
	if sword != "none":
		return
	var nx := _choose_next()
	if nx == "":
		return                                     # 场上一柄都没了：照旧跪下召剑雨
	var n := _n
	_part_on(nx, false)
	slot_of.erase(nx)
	(blades[nx] as Blade).chase((blades[nx] as Blade).global_position, func() -> Vector3: return rig.call("hand_pos"), 120.0, func() -> void:
		if _n != n or sword != "none" or not (state == S.DOWN or state == S.IDLE):
			_send(nx, aim_point(), aim_point(), 0.6, 5.0)
			return
		take(nx)
		SgFx.clash(aim_point(), Vector3.UP, 1.0, pal())
		_snd("sword_counter", 0.0, 1.1))


# ====================================================================
# 转阶段 / 大招 / 击败
# ====================================================================

func _shift(to: int) -> void:
	if not puppet:
		net_event.emit("ph", [to])
	_cancel()
	_n += 1
	state = S.SHIFT
	phase = to
	phase_changed.emit(to)
	_fall = false
	Combat.hitstop(0.14, 0.0)
	Combat.slowmo(0.3, 0.25, 0.45)
	if director != null and director.has_method("stage"):
		director.call("stage", to)
	rig.call("stop", 0.1)
	rig.call("set_stance", "float")
	if to == 1:
		_shift_one()
	else:
		_go(func() -> Vector3: return global_position + Vector3.UP * 5.0, 0.5, 0.6)
		_at(0.7, func() -> void: attack("ult"))


## 一 → 二：退上半空，张开双臂，第四柄剑从天上落进手里；接着整座城化没，露出虚空
func _shift_one() -> void:
	var c := Vector3(home.x, _gy(home.x, home.z) + 9.0, home.z) + dirv * 9.0
	var d := director
	_snd("sword_sea_call", 3.0, 0.8)
	Nv.wave(global_position, 1.0, 26.0, 3.0, 0.8, {"kick": false})
	if player != null and player.global_position.distance_to(global_position) < 12.0:
		_hit(_tag("sh1"), _i(1.0, false, 22.0, "fwd"), global_position)
	_go(func() -> Vector3: return c, 0.8, 0.9)
	_at(0.75, func() -> void:
		if sword != "none":
			drop_hand()
		for id in IDS:                             # 插着的也一起收走：它们要到那一边再落下来
			_part_on(id, false)
			slot_of.erase(id)
			(blades[id] as Blade).vanish()
		rig.call("play", "spread", 1.0, 0.3))
	_at(1.4, func() -> void:
		(blades["burial"] as Blade).chase(c + Vector3(0, 80.0, 0) - dirv * 10.0, func() -> Vector3: return rig.call("hand_pos"), 105.0, _take_burial))
	_at(float(d.get("T_MELT")), func() -> void: d.call("melt"))
	_at(4.2, func() -> void: rig.call("play", "raise", 1.0, 0.4))
	_at(7.2, func() -> void:
		rig.call("stop", 0.3)
		for id: String in ["thunder", "mountain", "moon"]:
			if (blades[id] as Blade).st == Blade.B.GONE:
				_fall_blade(id, 0.1))
	_at(float(d.get("T_OPEN")) - 0.5, func() -> void:
		state = S.IDLE
		rig.call("stop", 0.2)
		_gap = 0.9)


func _take_burial() -> void:
	take("burial")
	rig.call("play", "pull", 1.1, 0.05)
	SgFx.clash(aim_point(), Vector3.UP, 1.4, pal())
	Nv.flare(aim_point(), 9.0, 0.5, {"power": 0.55, "pal": pal()})
	Nv.wave(aim_point(), 1.0, 34.0, 1.2, 0.9, {"air": true, "pal": pal()})
	_snd("sword_gate_cut", 4.0, 0.8)
	_cam(aim_point(), 0.6)
	for i in 10:
		var a := TAU * float(i) / 10.0
		SgFx.bolt(aim_point(), aim_point() + Vector3(cos(a) * 9.0, randf_range(-3, 5), sin(a) * 9.0), 0.16, 0.35, Color(1.0, 0.15, 0.2), 0.2, 8)


func _ult_begin() -> void:
	ult_done = true
	_n += 1
	ult_state.emit(true)
	ult.call("begin")


func _tick_ult(dt: float) -> void:
	ult.call("tick", dt)


func _ult_end(cleared: bool) -> void:
	ult_left = -1.0
	ult_state.emit(false)
	ult.call("finish", cleared)


## 大招收尾（sg_ult 调）
func _halo_start() -> void:
	halo.call("show_on", true)


## 对斩赢了：它从护手上掉下去，砸在街上，长破绽
func _drop_down(sec: float) -> void:
	stats2["down"] = int(stats2["down"]) + 1
	state = S.IDLE
	net_damage("", max_hp * 0.05, 0.0)
	if alive():
		_down(sec)
		vel = dirv * 46.0          # 往前摔出去：主角从剑上往下看，它就在正前方的街上


## 没冲到：它落回街上接着打
func _after_fail() -> void:
	_cancel()
	_n += 1
	state = S.IDLE
	_gap = 2.4
	var g := home + dirv * 14.0
	g.y = _gy(g.x, g.z) + 3.0
	_go(func() -> Vector3: return g, 0.8, 0.9)


func _die() -> void:
	if not puppet:
		net_event.emit("die", [])
	_cancel()
	_n += 1
	state = S.DYING
	hp = 0.0
	for p: BkPart in parts.values():
		p.set_foe(false)
	_fall = true
	_vy = 0.0
	halo.call("show_on", false)
	Combat.hitstop(0.28, 0.0)
	Combat.slowmo(0.2, 0.7, 0.8)
	Sfx.play("sword_gate_cut", 3.0, 0.7)
	if sword == "none":
		take("burial")
	Nv.flare(aim_point(), 8.0, 0.5, {"power": 0.6, "pal": pal()})
	for i in 3:
		_at(0.02 + 0.07 * float(i), func() -> void:
			Nv.slash(aim_point(), SgFx.plane(_fwd(), [-50.0, 40.0, -90.0][i]), 6.0, 2.9, 0.06, 0.4, 0.22))
	rig.call("set_stance", "idle_none")
	rig.call("play", "die", 1.0, 0.12)
	_turn = 3.0
	if director != null and director.has_method("die_shot"):
		director.call("die_shot")
	_at(3.0, func() -> void:
		for id in IDS:
			if (blades[id] as Blade).planted():
				_shatter(id)
		Sfx.play("sword_sea_call", 0.0, 1.4)
		if field != null:
			field.call("fade", 4.2))
	for i in 24:
		_at(4.3 + 0.1 * float(i), func() -> void:
			var k := float(i) / 23.0
			rig.call("param", "dissolve", k)
			_sword_param("form", 1.0 - k)
			Nv.embers(global_position + Vector3.UP * (0.3 + 3.6 * k), 0.9, 8, 0.22, 5.0, 1.8, Color(1.0, 0.75, 0.7)))
	_at(6.9, func() -> void:
		_m.visible = false
		Nv.glints(aim_point(), 1.4, 10, 1.0, 0.9)
		Sfx.play(snd_die, 0.0, 1.3)
		died.emit())
	_at(8.5, func() -> void:
		state = S.DEAD
		set_physics_process(false))


# ====================================================================
# 血条
# ====================================================================

func hud_info() -> Dictionary:
	var nw: String = CN[sword]
	if sub == "swap" or sword == "none":
		nw = "倒地" if state == S.DOWN else "空手"
	elif _full:
		nw += "　剑势满"
	if _t < _duel_t and state == S.ATTACK:
		nw += "　◆ 可弹反"
	return {"phase": phase, "phase_name": "%s　%s" % [phase_names[mini(phase, 2)], nw], "pips": allowed().size(), "pips_left": planted().size() + (1 if sword != "none" else 0),
		"countdown": ult_left if state == S.ULT else -1.0, "counter": "冲上剑身" if state == S.ULT else ""}


func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"intro":
			return [boss_name, col_main, boss_title, "剑"]
		"phase":
			return [["一剑", "群葬", "万剑归葬"][clampi(int(arg), 0, 2)], col_main, "", ""]
		"part", "ult", "down", "gap":
			return []                            # 它就站在画面正中，中间的牌子会盖住它；破绽靠头顶的字、身上亮起的轮廓和血条旁的状态
		"won":
			return ["剑冢　长眠", Color(1.0, 0.86, 0.2), "", "胜"]
	return super(ev, arg)

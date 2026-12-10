extends "res://scripts/boss_kit/bk_boss.gd"
## 涩谷 Boss「晶渊巨像 · 异次元侵蚀体」（2026-12-09，设计 _tasks/city_boss/DESIGN.md）。通用部分在 boss_kit（bk_boss.gd：状态机 / 时间线 / 挨打 / 贴地 / 拆城），
## 这里只有它自己的：配置、骨骼挂点、七招、晶冠 / 界钉的规矩、三阶大招「晶渊崩界」、击碎的演出。
## 模型 = 生物资源库的晶石巨像（crystal_golem，资源库编号 100246），放大到约 34 米高。
## 用到的动画（编号 → 招式）：110390 单臂抡砸（崩山锤）· 100105 拧身回旋（回旋横扫）· 100109 双臂上举砸地（晶脉裂地 / 压城坠击的落地）·
##   110316 双臂高举（召柱 / 晶矢 / 界环 / 咆哮 / 崩界）· 100107 受击 · 100106 仰面倒地（破绽 / 击败；倒放 = 爬起来）· 100101 走 · 100100 待机。
## 出招时刻按骨骼轨迹量出来的（DESIGN.md「动画时刻」）：110390 左手 1.28 秒砸到正前方 2.7 米；100105 0.84~1.06 秒双臂扫过一圈；100109 0.78 秒双手砸地。
## 12-09 用户：「这个 boss 是浮空的」—— 各阶都站在地上；离地只有压城坠击那一跳（蹲 → 一跃 50 米 → 追着主角头顶 → 砸下）。
## 12-09 晚：「发出来的波是一个椭圆形，不是圆柱的效果」—— 冲击环 / 界环换成 BkFx.wave 圆柱波，横扫换成立体预警筒 + 刀幕，光柱 / 晶体重画。
## 故意不写 class_name：const CbBoss := preload("res://scripts/city_boss/cb_boss.gd")。

const SH_VEINS := preload("res://shaders/city_boss/cb_veins.gdshader")

const LEAP := 50.0               # 压城坠击跳多高
const CROWN_HP := 0.05           # 每顶晶冠的血 = Boss 总血 × 这个
const ANCHOR_HP := 0.018         # 每根界钉的血
const ULT_TIME := 14.0
const MAG := Color(1.0, 0.22, 0.72)
const VIO := Color(0.58, 0.28, 1.0)

var anchors_left := 0
var _anchors: Array = []
var _ult_tethers: Array = []
var _track := false              # 压城坠击：跳在半空追着主角的头顶
var _track_tele: Node3D = null


func _init() -> void:
	boss_name = "晶渊巨像"
	boss_title = "异次元侵蚀体"
	eng_tag = "BOSS // SHIBUYA RIFT"
	model_id = "crystal_golem"
	height = 34.0
	hp_base = 30000.0            # 元婴的血量（剑冢魔像是 12000，这个有三阶 + 破绽，给两倍半）
	phase_at = [0.65, 0.30]
	phase_names = ["一阶 · 破城", "二阶 · 裂空", "三阶 · 暴走"]
	speed = [0.72, 0.8, 0.95]
	gap = [1.5, 1.15, 0.7]
	turn = [0.55, 0.7, 0.95]
	move_spd = 7.5
	roam = 150.0                 # 设计：Boss 在路口 ±150 米内活动
	approach = 46.0
	anim = {"idle": "100100", "walk": "100101", "hurt": "100107", "down": "100106", "roar": "110316"}
	walk_cycle = 1.67
	down_fall = 1.3
	down_len = 2.33
	feet = ["Bip01 L Foot", "Bip01 R Foot"]
	pip_parts = ["crown_l", "crown_r"]
	col_main = MAG
	col_alt = VIO
	veins_shader = SH_VEINS


func _build() -> void:
	# 部位挂点：骨骼 + 待机姿势里的偏移（骨架空间，厘米）
	_off("core", "105", Vector3(0.0, 0.0, -62.0))
	_off("crown_l", "Bip01 Head", Vector3(80.0, 62.0, -6.0))
	_off("crown_r", "Bip01 Head", Vector3(-80.0, 62.0, -6.0))
	_off("foot_l", "Bip01 L Foot", Vector3(0.0, 4.0, -18.0))
	_off("foot_r", "Bip01 R Foot", Vector3(0.0, 4.0, -18.0))
	_off("body", "105", Vector3(0.0, 40.0, 14.0))
	_off("hand_l", "Bip01 L Hand", Vector3.ZERO)
	_off("hand_r", "Bip01 R Hand", Vector3.ZERO)
	add_part("body", 0.95, 0.8)
	add_part("core", 0.3, 1.0)
	add_part("crown_l", 0.3, 1.2, CROWN_HP, "晶冠")
	add_part("crown_r", 0.3, 1.2, CROWN_HP, "晶冠")
	add_part("foot_l", 0.42, 0.7)
	add_part("foot_r", 0.42, 0.7)


func moves() -> Array[String]:
	return ["smash", "sweep", "vein", "pillars", "shards", "ring", "slam"]


## 兼容自检 / HUD 的老名字
func crowns_left() -> int:
	return pips_left()


func _weights(d: float, alt: float) -> Dictionary:
	var top := 1.95 * s
	var opts := {}
	match phase:
		0:
			if d > 10.0 and d < 48.0:
				opts["smash"] = 3.0
			if d < 36.0 and alt < top:
				opts["sweep"] = 2.5
			if d < 90.0:
				opts["vein"] = 2.0
			opts["pillars"] = 1.4 + (2.0 if d > 50.0 or alt > top * 0.8 else 0.0)
		1:
			# 裂空：招式往天上打（光柱 / 晶矢 / 半空的界环 / 一跃压城），地上的压迫照样留一点
			opts["pillars"] = 2.0
			opts["shards"] = 2.4
			opts["ring"] = 2.2
			opts["slam"] = 2.4
			if d < 36.0 and alt > -4.0 and alt < top:
				opts["sweep"] = 1.6
			if d > 10.0 and d < 48.0 and alt < top * 0.5:
				opts["smash"] = 1.2
			if d < 90.0 and alt < 8.0:
				opts["vein"] = 1.0
		_:
			if d > 10.0 and d < 48.0:
				opts["smash"] = 2.6
			if d < 36.0 and alt < top:
				opts["sweep"] = 2.2
			if d < 90.0:
				opts["vein"] = 2.0
			opts["pillars"] = 1.6 + (1.5 if d > 50.0 else 0.0)
			opts["shards"] = 1.8
			opts["ring"] = 1.8
	return opts


func _tick_attack(dt: float) -> void:
	if atk == "pillars" or atk == "shards" or atk == "ring":
		_face_player(false)
	# 压城坠击：跳在半空时追着主角的头顶（地上的影子跟着走）
	if _track and player != null:
		var tp := player.global_position
		var d := Vector2(tp.x - global_position.x, tp.z - global_position.z)
		var step := d.limit_length(34.0 * dt)
		global_position.x += step.x
		global_position.z += step.y
		if _track_tele != null and is_instance_valid(_track_tele):
			_track_tele.global_position = Vector3(global_position.x, _gy(global_position.x, global_position.z) + 0.22, global_position.z)


func _on_shift(to: int) -> void:
	if to == 1:
		_veins_goal = 0.25
		_at(2.8, func() -> void:
			state = S.IDLE
			_gap = 0.6)
	else:
		_hover_goal = 0.0
		_hover_rate = 12.0
		_veins_goal = 0.6
		_at(2.6, func() -> void:
			if not ult_done:
				attack("ult")
			else:
				state = S.IDLE)


func _dmg_k() -> float:
	return 0.3 if state == S.ULT else 1.0       # 崩界时本体硬得很：先去砸界钉


func _on_part_broken(p: BkPart) -> void:
	var c := p.global_position
	Sfx.play("ice_shatter", 2.0, 0.8)
	if p.part.begins_with("crown"):
		ComicSfx.pop(c + Vector3.UP * 3.0, "BREAK!", {"size": 1.3, "tilt": 0.08})
		if state != S.ULT and state != S.SHIFT and state != S.DYING:
			_down(6.0)
	elif p.part == "anchor":
		anchors_left -= 1
		var i := _anchors.find(p)
		if i >= 0 and i < _ult_tethers.size():
			var tn: Variant = _ult_tethers[i]
			if is_instance_valid(tn):
				(tn as Node).queue_free()
		if p.has_meta("mesh"):
			var mn: Variant = p.get_meta("mesh")
			if is_instance_valid(mn):
				(mn as Node).queue_free()
		if anchors_left <= 0:
			_ult_end(true)


func shift_world(off: Vector3) -> void:
	super(off)
	for a in _anchors:
		if is_instance_valid(a):
			(a as Node3D).global_position += off


func hud_info() -> Dictionary:
	var d := super()
	if state == S.ULT:
		d["counter"] = "界钉 %d/4" % anchors_left
	return d


func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"part":
			if str(arg).begins_with("crown"):
				return ["晶冠碎裂", Color(0.75, 1.0, 0.3), "破绽 · 核心伤害提升", "破"]
			return []
		"ult":
			return ["晶渊崩界", MAG, "击碎天上四根界钉", ""]
		"won":
			return ["%s　击破" % boss_name, Color(1.0, 0.86, 0.2), "异次元侵蚀体 · 已肃清", "胜"]
		"lost":
			return ["败退", Color(1.0, 0.24, 0.66), "片刻后在路口重整", ""]
		"flee":
			return ["脱离战斗", Color.WHITE, "巨像退回裂隙", ""]
	return super(ev, arg)


# ====================================================================
# 招式
# ====================================================================

## 崩山锤：左臂从背后抡过头顶砸在正前方（预警圈 = 落点，填满 = 砸下）→ 落点重击 + 一圈贴地圆柱冲击波（跳起 / 飞高躲）；暴走时再补一圈
func _a_smash() -> void:
	_begin("smash", 7.0)
	var sp := _spd()
	var d := _flat(player.global_position - global_position)
	var yf := atan2(-d.x, -d.z)
	_yaw_goal = yf
	_turn = 3.2
	var imp := global_position + Basis(Vector3.UP, yf) * (Vector3(0.51, 0.0, -2.70) * s)
	imp.y = _gy(imp.x, imp.z)
	var t_imp := 1.28 / sp
	var r := 0.95 * s
	_play("110390", sp)
	_live(BkFx.tele(imp, r, t_imp))
	_warn(imp)
	_at(t_imp - 0.3, func() -> void: Sfx.play("swing_heavy", 2.0, 0.5))
	var tag := "smash%d" % _n
	_at(t_imp, func() -> void:
		_live_fx.clear()
		_turn = 0.5
		var pc := player.center()
		if _hd(pc, imp) < r + 0.6 and pc.y - imp.y < r * 0.9:
			_hit(tag, {"dmg": 26.0, "heavy": true, "kb": 30.0, "launch": "up"}, imp)
		_shock(imp, r * 0.6, 40.0, tag + "w")
		_impact_fx(imp, r, 1.0, "DOOM!")
		_blast(imp + Vector3.UP * 3.0, r * 0.95, 3.0, _fwd(), false))
	if phase == 2:
		_at(t_imp + 0.42, func() -> void:
			_shock(imp, r * 0.5, 34.0, tag + "w2")
			Sfx.play("quake", 0.0, 0.7)
			_cam(imp, 0.35))
	_end_at(2.37 / sp + 0.25)


## 回旋横扫：拧身一圈，双臂扫过身边 R 米、脚底到 1.95 倍身高的一整圈（立体预警筒 + 地面预警 → 刀幕转一圈）→ 飞到它头顶以上、或退到圈外
func _a_sweep() -> void:
	_begin("sweep", 8.0)
	var sp := _spd() * 0.9
	_play("100105", sp)
	var R := 3.05 * s
	var y1 := 1.95 * s
	var t0 := 0.84 / sp
	var c := global_position
	_live(BkFx.warn_cyl(c, R, c.y, c.y + y1, t0))
	if hover < 1.0:
		_live(BkFx.tele(Vector3(c.x, _gy(c.x, c.z), c.z), R, t0))
	_warn(c + Vector3.UP * y1 * 0.5)
	var tag := "sweep%d" % _n
	var chk := func() -> void:
		var pc := player.center()
		var g := global_position
		if _hd(pc, g) < R + 0.5 and pc.y > g.y - 1.5 and pc.y < g.y + y1:
			var out := _flat(pc - g)
			var tan := out.cross(Vector3.UP)
			_hit(tag, {"dmg": 20.0, "heavy": true, "kb": 34.0, "launch": "fwd", "dir": (out + tan * 0.6).normalized()}, g + Vector3.UP * pc.y)
	_at(t0, func() -> void:
		_live_fx.clear()
		chk.call()
		var g := global_position
		# 刀幕从身子右边起、转一整圈（动画是往左拧）；手臂那个高度再推出一圈压风的空中环
		BkFx.sweep(g, R, g.y + 0.2 * s, g.y + y1, _fwd().cross(Vector3.UP), 0.3, -1.0)
		BkFx.wave(g + Vector3.UP * (1.25 * s), R * 0.7, R * 1.6, 3.0, 0.4, {"air": true, "vis": 2.0})
		Sfx.play("swing_heavy", 3.0, 0.42)
		Sfx.play("whoosh_fist", 0.0, 0.5)
		_cam(g, 0.4)
		for i in 4:
			var a := _yaw + TAU * float(i) / 4.0 + 0.4
			var bp := g + Vector3(sin(a), 0.0, cos(a)) * R * 0.85 + Vector3.UP * 0.6 * s
			_blast(bp, 0.5 * s, 2.0, Vector3(cos(a), 0.0, -sin(a)), false)
		# 双臂扫过的一整圈：圈里的楼在手臂的高度上被拦腰扫断
		wreck.call("ring", g, R * 0.8, g.y + 0.55 * s, 8.0, 7.0, 2.8)
		wreck.call("ring", g, R * 0.5, g.y + 0.55 * s, 8.0, 7.0, 2.8))
	_at(t0 + 0.12, chk)
	_end_at(1.83 / sp + 0.2)


## 晶脉裂地：双臂上举砸地；地面先裂出几道霓虹地缝（预警），砸下的一瞬晶刺沿着地缝一路顶出去（一道正对主角，其余扇开）
func _a_vein() -> void:
	_begin("vein", 9.0)
	var sp := _spd() * 0.8
	_play("100109", sp)
	var d := _flat(player.global_position - global_position)
	_yaw_goal = atan2(-d.x, -d.z)
	_turn = 2.5
	var n := 3 if phase < 2 else 5
	var offs: Array[float] = [0.0, -0.62, 0.62, -1.25, 1.25]
	var t_imp := 0.78 / sp
	var tag := "vein%d" % _n
	var L := 78.0
	for i in n:
		var dir := d.rotated(Vector3.UP, offs[i])
		var from := global_position + dir * 0.85 * s
		from.y = _gy(from.x, from.z)
		var ck := BkFx.crack(from, dir, L, 5.5, t_imp + 2.6)
		_live(ck)
		var ck_ref: WeakRef = weakref(ck)      # 别直接抓节点：被打断时地缝先删了，带着已释放节点的匿名函数每帧调用都报错
		BkFx.run(t_imp + 2.6, func(nd: Node3D, t: float, _dt: float) -> void:
			var ckn := ck_ref.get_ref() as Node3D
			if ckn == null:
				nd.queue_free()
				return
			ckn.set_meta("reach", clampf(t / 0.4, 0.0, 1.0))
			var heat := 0.45 * clampf(t / t_imp, 0.0, 1.0)
			if t >= t_imp:
				heat = 1.0 if t < t_imp + 1.5 else maxf(1.0 - (t - t_imp - 1.5) / 0.6, 0.02)
			ckn.set_meta("heat", heat))
		_at(t_imp, func() -> void:
			_live_fx.erase(ck)
			_vein_wave(from, dir, L, tag))
	_warn(global_position + d * 20.0)
	_at(t_imp, func() -> void:
		var hp_ := (pt("hand_l") + pt("hand_r")) * 0.5
		hp_.y = _gy(hp_.x, hp_.z)
		_impact_fx(hp_, 0.7 * s, 0.8, "")
		_blast(hp_ + Vector3.UP * 2.0, 0.6 * s, 2.4, _fwd(), false))
	_end_at(0.87 / sp + 1.2)


func _vein_wave(from: Vector3, dir: Vector3, L: float, tag: String) -> void:
	var step := 4.5
	var cnt := int(L / step)
	for j in cnt:
		_at(float(j) * step / 58.0, func() -> void:
			var p := from + dir * (float(j) + 0.5) * step
			p.y = _gy(p.x, p.z)
			BkFx.spike(p + dir.cross(Vector3.UP) * randf_range(-1.0, 1.0), randf_range(7.0, 10.5), randf_range(1.5, 2.1), 1.0, dir, 0.32)
			if j % 3 == 0:
				Sfx.play("ice_spike", -4.0, randf_range(0.6, 0.8))
				if not mobile:
					BkFx.wave(p, 1.2, 16.0, 1.0, 0.28, {"vis": 2.4, "kick": false})     # 顶出来那一下地面一圈小波
			# 晶刺一路顶穿楼脚（街上每三根掀一下路边的东西）
			wreck.call("hit", p + Vector3.UP * 3.0, 5.0, 2.2, Vector3.UP, j % 2 == 1, j % 3 != 0)
			wreck.call("hit", p + Vector3.UP * 9.0, 5.0, 2.0, Vector3.UP, true)
			var pc := player.center()
			if _hd(pc, p) < 3.8 and player.global_position.y - p.y < 9.0:
				_hit(tag, {"dmg": 16.0, "heavy": true, "kb": 9.0, "launch": "up", "dir": (dir + Vector3.UP).normalized()}, p - dir * 2.0))


## 天坠晶柱：双臂高举，头顶裂隙里一根接一根砸下光柱，一根落在主角脚下、一根落在主角跑去的地方（预警圈 = 落点；飞在天上照样中，圈也画在主角那个高度）
func _a_pillars() -> void:
	_begin("pillars", 10.0)
	var n: int = [6, 8, 10][phase]
	_loop_play("110316", 1.0)
	for i in n:
		_at(0.45 + float(i) * 0.36, func() -> void: _pillar(i))
	_end_at(0.45 + float(n) * 0.36 + 1.3)


func _pillar(i: int) -> void:
	var p := player.global_position
	if i % 2 == 1:
		p += Vector3(player.velocity.x, 0.0, player.velocity.z) * 0.6
	p.y = _gy(p.x, p.z)
	var r := 6.5
	var dur := 1.05
	BkFx.tele(p, r, dur)
	var alt := player.center().y - p.y
	if alt > 6.0:
		BkFx.tele(Vector3(p.x, player.center().y, p.z), r, dur, {"kind": 2})
	if i == 0:
		Sfx.play("fj_warn", -4.0, 0.8)
	var tag := "pil%d_%d" % [_n, i]
	_at(dur, func() -> void:
		BkFx.beam(p, r)
		Sfx.play("thunder", -6.0, 1.5)
		Sfx.play("ice_shatter", -4.0, 0.7)
		_cam(p, 0.22)
		var pc := player.center()
		if _hd(pc, p) < r + 0.4 and pc.y < p.y + 220.0:
			_hit(tag, {"dmg": 12.0, "heavy": false, "kb": 10.0, "launch": ""}, Vector3(p.x, pc.y + 4.0, p.z))
		wreck.call("column", p, 7.0, 3.0))


## 晶矢齐射：身前一排晶矢悬停瞄准主角，依次射出、头一段会拐弯追（护体可以一掌拨开；横着飞就躲开）
func _a_shards() -> void:
	_begin("shards", 9.0)
	_loop_play("110316", 1.1)
	var n := 8 if phase == 1 else 12
	for i in n:
		_at(0.25 + float(i) * 0.05, func() -> void: _bolt(i, n))
	Sfx.play("ice_form", -2.0, 0.6)
	_end_at(0.25 + 0.7 + float(n) * 0.09 + 0.9)


func _bolt(i: int, n: int) -> void:
	var u := float(i) / float(maxi(n - 1, 1)) * 2.0 - 1.0
	var side := _fwd().cross(Vector3.UP)
	var p0 := pt("body") + side * u * 1.5 * s + Vector3.UP * (0.55 * s + absf(u) * -0.25 * s) + _fwd() * 0.6 * s
	var b := BkFx.bolt_node()
	b.global_position = p0
	var tag := "bolt%d_%d" % [_n, i]
	var st := {"v": Vector3.ZERO, "go": 0.7 + float(i) * 0.09}
	BkFx.run(4.6, func(nd: Node3D, t: float, dt: float) -> void:
		if not is_instance_valid(b):
			nd.queue_free()
			return
		var aim := player.center()
		var bp := b.global_position
		var v: Vector3 = st["v"]
		if t < float(st["go"]):
			var to := aim - bp
			if to.length_squared() > 0.1:
				b.basis = Basis.looking_at(to.normalized(), Vector3.UP if absf(to.normalized().y) < 0.98 else Vector3.FORWARD)
			b.global_position = p0 + Vector3.UP * sin(t * 6.0 + float(i)) * 0.4
			return
		if v == Vector3.ZERO:
			v = (aim - bp).normalized() * 50.0
			Sfx.play("whoosh_fist", -6.0, 1.4)
		elif t - float(st["go"]) < 0.85:
			var want := (aim - bp).normalized() * 50.0
			v = v.slerp(want, clampf(2.2 * dt, 0.0, 1.0)) if v.normalized().dot(want.normalized()) > -0.95 else v
		st["v"] = v
		bp += v * dt
		b.global_position = bp
		if v.length_squared() > 0.1:
			b.basis = Basis.looking_at(v.normalized(), Vector3.UP if absf(v.normalized().y) < 0.98 else Vector3.FORWARD)
		if bp.distance_to(aim) < 1.8:
			_hit(tag, {"dmg": 5.0, "heavy": false, "ranged": true, "kb": 7.0, "dir": v.normalized()}, bp - v.normalized() * 2.0)
			BkFx.shards(bp, 0.5, 3)
			b.queue_free()
			nd.queue_free()
			return
		var into := bool(wreck.call("inside", bp))
		if bp.y < _gy(bp.x, bp.z) + 0.3 or t > 4.4 or into:
			BkFx.shards(bp, 0.5, 3)
			if t <= 4.4:
				wreck.call("hit", bp, 3.5, 1.4, v.normalized(), true, false)
			b.queue_free()
			nd.queue_free())


## 界环扩散：咆哮，从身上推出几道紫焰圆柱环，环跟环之间留一道缝（预警 = 那个高度上的一圈亮边）。
## 地上：一道贴地的矮环（跳起来躲）+ 一道 9 米高的环；天上：环在主角的高度上下错开 8 米，要往缝里钻
func _a_ring() -> void:
	_begin("ring", 10.0)
	_loop_play("110316", 1.0)
	var c := global_position
	var gy := _gy(c.x, c.z)
	var pa := player.center().y
	var hs: Array[float] = []
	if pa - gy < 4.5:
		hs = [-1.0, gy + 9.5]
	elif phase == 2:
		hs = [maxf(pa - 8.0, gy + 2.5), pa, pa + 8.0]
	else:
		hs = [pa, pa + (8.0 if randf() < 0.5 else -8.0)]
	var r0 := 0.9 * s
	for h: float in hs:
		var hy := gy + 0.3 if h < 0.0 else h
		_live(BkFx.tele(Vector3(c.x, hy, c.z), r0, 0.8, {"kind": 2}))
	Sfx.play("fj_warn", -3.0, 0.7)
	var tag := "ring%d" % _n
	_at(0.8, func() -> void:
		_live_fx.clear()
		Sfx.play("frost_wave", 0.0, 0.55)
		Sfx.play("boss_roar", -8.0, 1.2)
		_cam(c, 0.3)
		for k in hs.size():
			_ring_emit(c, gy, hs[k], r0, "%s_%d" % [tag, k]))
	_end_at(0.8 + 1.6)


func _ring_emit(c: Vector3, gy: float, h: float, r0: float, tag: String) -> void:
	var v := 24.0
	var life := 4.2
	if h < 0.0:
		var hh := 2.6
		BkFx.wave(Vector3(c.x, gy, c.z), r0, v, hh, life)
		var st := {"next": 0.0}
		BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
			var r := r0 + v * t
			var pp := player.global_position
			if absf(_hd(pp, c) - r) < 1.5 and pp.y - _gy(pp.x, pp.z) < hh - 0.2:
				_hit(tag, {"dmg": 15.0, "heavy": true, "kb": 18.0, "launch": "up"}, Vector3(c.x, pp.y, c.z))
			if r >= float(st["next"]) and r < 90.0:
				st["next"] = r + 7.0
				wreck.call("ring", c, r, gy + 1.5, 9.0, 5.5, 2.2))
	else:
		var th := 4.0
		# 速度线只往外蹿一米（vis 1.5）：环跟环之间那道缝要看得清
		BkFx.wave(Vector3(c.x, h, c.z), r0, v, th, life, {"air": true, "vis": 1.5})
		var st := {"next": 0.0}
		BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
			var r := r0 + v * t
			var pc := player.center()
			if absf(_hd(pc, c) - r) < 1.5 and absf(pc.y - h) < th * 0.5 + 0.4:
				_hit(tag, {"dmg": 15.0, "heavy": true, "kb": 20.0, "launch": "fwd"}, Vector3(c.x, h, c.z))
			# 半空的环把楼拦腰切一圈（切断就整段塌下来）
			if r >= float(st["next"]) and r < 80.0:
				st["next"] = r + 7.0
				wreck.call("ring", c, r, h, 9.0, 5.5, 2.2))


## 压城坠击（二阶起）：蹲身蓄力 → 一跃 50 米（脚下的街和楼炸开；起跳那一下把头顶上 / 身边飞着的人撞飞）→ 举着双臂追到主角头顶
## （地上一块越压越密的影子）→ 整个砸下来 —— 红招，护体挡不住；砸完卡在地里 2.6 秒（背后空门），再站起来。
func _a_slam() -> void:
	_begin("slam", 16.0)
	_play("100109", 0.45)        # 双臂上举的前半段放慢 = 蹲身蓄力
	_turn = 1.5
	var g0 := global_position
	var tl := BkFx.tele(Vector3(g0.x, _gy(g0.x, g0.z) + 0.22, g0.z), 1.1 * s, 2.25, {"kind": 1, "col": MAG, "hold": 0.6})
	_track_tele = tl
	_live(tl)
	Sfx.play("fj_warn", -2.0, 0.6)
	var tag := "slam%d" % _n
	_at(0.5, func() -> void:
		_hold("100109", 0.5)
		_hover_goal = LEAP
		_hover_rate = 120.0
		_track = true
		var p := global_position
		p.y = _gy(p.x, p.z)
		_impact_fx(p, 0.8 * s, 0.7, "")
		_shock(p, 0.6 * s, 30.0, tag + "j", 3.0, 10.0)
		_blast(p + Vector3.UP * 3.0, 12.0, 3.0, Vector3.UP, false)
		Sfx.play("whoosh_fist", 2.0, 0.4))
	var up_chk := func() -> void:
		var pc := player.center()
		var gp := global_position
		if _hd(pc, gp) < 1.0 * s and pc.y > gp.y and pc.y < gp.y + 2.6 * s:
			_hit(tag + "u", {"dmg": 18.0, "heavy": true, "kb": 28.0, "launch": "up", "dir": (_flat(pc - gp) + Vector3.UP * 1.4).normalized()}, gp)
	for k in 5:
		_at(0.55 + 0.08 * float(k), up_chk)
	_at(1.65, func() -> void: _track = false)
	_at(1.95, func() -> void:
		_hover_goal = 0.0
		_hover_rate = 170.0
		_play("100109", 0.9, 0.08, 0.5)
		Sfx.play("swing_heavy", 4.0, 0.4))
	_at(2.27, func() -> void:
		_live_fx.clear()
		_track_tele = null
		var p := global_position
		p.y = _gy(p.x, p.z)
		var r := 1.1 * s
		var pc := player.center()
		if _hd(pc, p) < r + 0.5 and pc.y - p.y < 2.4 * s:
			_hit(tag, {"dmg": 32.0, "heavy": true, "brk": true, "kb": 38.0, "launch": "up"}, p)
		_shock(p, r * 0.85, 44.0, tag + "a")
		_at(0.3, func() -> void: _shock(p, r * 0.6, 30.0, tag + "b"))
		_impact_fx(p, r * 1.2, 1.4, "CRASH!")
		_blast(p + Vector3.UP * 4.0, 16.0, 4.0, Vector3.DOWN, false)
		for i in 5:
			var a := TAU * float(i) / 5.0
			_blast(p + Vector3(sin(a), 0.4, cos(a)) * r * 1.3, 9.0, 2.5, Vector3(sin(a), 0.0, cos(a)), true)
		downed.emit(-2.6))
	_at(4.9, func() -> void: _loop_play("100100", 1.0, 0.4))
	_end_at(5.9)


func _cancel() -> void:
	super()
	_track = false


# ====================================================================
# 三阶大招：晶渊崩界
# ====================================================================

func _ult_begin() -> void:
	_cancel()
	state = S.ULT
	ult_done = true
	ult_left = ULT_TIME
	_hover_goal = 0.0            # 站在路口中间撑着四根界钉
	_loop_play("110316", 0.7)
	Sfx.play("horn", 0.0, 0.6)
	Sfx.play("boss_roar", 0.0, 0.6)
	_anchors.clear()
	_ult_tethers.clear()
	anchors_left = 4
	var g := global_position
	for i in 4:
		var a := _yaw + PI * 0.25 + PI * 0.5 * float(i)
		var ap := Vector3(g.x, _gy(g.x, g.z), g.z) + Vector3(sin(a), 0.0, cos(a)) * 52.0 + Vector3.UP * (32.0 + 7.0 * float(i % 2))
		var p := BkPart.new()
		p.host = self
		p.part = "anchor"
		p.display_name = "界钉"
		p.body_r = 4.0
		p.own_max = max_hp * ANCHOR_HP
		p.own_hp = p.own_max
		p.top_level = true
		p.name = "Anchor%d" % i
		p.set_meta("detached", true)      # 打它只扣它自己的血
		add_child(p)
		p.global_position = ap
		_anchors.append(p)
		# 界钉本身：一根倒插的大晶体（描边 + 尖端白光）+ 一圈慢转的预警环
		var mesh := BkFx.run(-1.0, func(nd: Node3D, t: float, _dt: float) -> void:
			nd.rotation.y = t * 0.8
			nd.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 5.0)), ap)
		var cm := BkFx.crystal_mat(0.25, 0.22)
		var mi := BkFx.mesh_node(BkFx.crystal(), cm, mesh)
		mi.scale = Vector3(2.6, 9.0, 2.6)
		mi.position.y = 4.5
		mi.rotation.x = PI
		var tl := BkFx.tele(ap, 6.0, ULT_TIME + 1.0, {"kind": 2})
		tl.reparent(mesh)
		p.set_meta("mesh", mesh)
		# 拉向 Boss 胸口的一根细光索
		var tm := BkFx.mat4(BkFx.SH_BEAM, {"k": 0.7, "bands": 10.0})
		var teth := BkFx.run(-1.0, Callable(), ap)
		var tmi := BkFx.mesh_node(BkFx.tube(), tm, teth)
		# 光索打碎界钉时就删了：只抓弱引用（直接抓节点的话，节点一释放这个匿名函数每帧调用都报一次错，12-09 自检里刷了两千条、拖慢帧）
		var teth_ref: WeakRef = weakref(teth)
		var tmi_ref: WeakRef = weakref(tmi)
		BkFx.run(ULT_TIME + 2.0, func(nd: Node3D, t: float, _dt: float) -> void:
			var tn := teth_ref.get_ref() as Node3D
			var tmn := tmi_ref.get_ref() as Node3D
			if tn == null or tmn == null:
				nd.queue_free()
				return
			tm.set_shader_parameter("t", t)
			var to := pt("core")
			var d := to - ap
			var l := d.length()
			if l < 0.1:
				return
			tn.global_transform = Transform3D(Basis.looking_at(d / l, Vector3.UP if absf(d.y / l) < 0.98 else Vector3.FORWARD) * Basis(Vector3.RIGHT, -PI * 0.5), ap)
			tmn.scale = Vector3(0.35, l, 0.35))
		_ult_tethers.append(teth)
		BkFx.boom(ap, 8.0)
	ult_state.emit(true)


## 崩界收尾：四根全碎 → 本体失衡摔下来、长破绽；没碎完 → 以它为心炸开一整圈（剩几根加几成），然后接着打
func _ult_end(cleared: bool) -> void:
	ult_left = -1.0
	ult_state.emit(false)
	for n in _ult_tethers:      # 不写类型：里面可能有已经自己释放的节点（带类型的循环变量一赋值就报错）
		if is_instance_valid(n):
			(n as Node).queue_free()
	_ult_tethers.clear()
	var left := 0
	for pv in _anchors:
		if is_instance_valid(pv):
			var p := pv as BkPart
			if not p.broken:
				left += 1
				if p.has_meta("mesh"):
					var mn: Variant = p.get_meta("mesh")
					if is_instance_valid(mn):
						(mn as Node).queue_free()
				BkFx.shards(p.global_position, 1.8, 8)
			p.queue_free()
	_anchors.clear()
	if cleared:
		Combat.hitstop(0.18, 0.0)
		ComicSfx.pop(pt("core") + Vector3.UP * 6.0, "BREAK!", {"size": 1.6, "tilt": -0.08})
		_down(8.0)
		return
	var c := global_position
	var gy := _gy(c.x, c.z)
	var dmg := 40.0 + 12.0 * float(left)
	BkFx.wave(Vector3(c.x, gy, c.z), 6.0, 260.0, 90.0, 0.9, {"vis": 1.3, "kick": false})
	BkFx.boom(pt("body"), 30.0)
	BkFx.petals(Vector3(c.x, gy, c.z), 26.0, 10)
	Sfx.play("ult", 4.0, 0.6)
	Sfx.play("quake", 4.0, 0.5)
	ComicSfx.pop(pt("body") + Vector3.UP * 8.0, "DOOM!", {"size": 2.0})
	_cam(c, 1.0)
	var pc := player.center()
	if _hd(pc, c) < 230.0:
		_hit("ult%d" % _n, {"dmg": dmg, "heavy": true, "brk": true, "kb": 42.0, "launch": "fwd"}, Vector3(c.x, pc.y, c.z))
	for i in 6:
		var a := TAU * float(i) / 6.0
		_blast(Vector3(c.x, gy, c.z) + Vector3(sin(a), 0.3, cos(a)) * 40.0, 12.0, 3.0, Vector3(sin(a), 0.0, cos(a)), true)
	state = S.ATTACK
	_hover_goal = 0.0
	_hover_rate = 14.0
	_end_at(2.4)


## 击碎：身子消失，一大圈晶块 + 几根光柱 + SHATTER!
func _on_shatter(c: Vector3) -> void:
	_m.visible = false
	BkFx.shards(c, 4.0, 16 if mobile else 36, 1.4)
	BkFx.boom(c, 26.0)
	for i in 5:
		var a := randf() * TAU
		BkFx.beam(global_position + Vector3(sin(a), 0.0, cos(a)) * randf_range(0.0, 14.0), randf_range(3.0, 6.0))
	ComicSfx.pop(c + Vector3.UP * 4.0, "SHATTER!", {"size": 1.8, "tilt": -0.06})
	Sfx.play("shatter", 6.0, 0.45)
	Sfx.play("ice_shatter", 4.0, 0.5)
	_cam(c, 0.9)

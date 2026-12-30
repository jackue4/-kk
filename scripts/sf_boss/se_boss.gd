extends "res://scripts/sf_boss/se_eye.gd"
## SF-BOSS 旧金山 Boss「渊瞳」：招式 / 三个阶段 / 大招「万目」（设计 _tasks/sf_boss/DESIGN.md）。身体在 se_eye.gd，桥面塌陷在 se_deck.gd，特效在 se_fx.gd。
## 一句话：它看着你就会打你 —— 碎晶是它的护甲，也是你的掩体；闭着眼别打它，睁眼那一下才是空当。
##   一阶「窥视」：落晶钉（钉在桥面上的碎晶 = 掩体）→ 凝视横扫（躲到碎晶后面，它自己的光会烧自己的晶）、晶刃回环、瞳印追踪、闭目（停手，引它睁眼）；
##   二阶「裂桥」：凝视会把桥面切开；桥底窥视（裂纹亮在你脚下）、穿桥、折光晶网（打碎一块晶，光就断在那里）、掀桥石；
##   三阶「万目」：桥面整段塌掉，剩下的几块悬在半空；天空换成另一个空间、八只火焰之眼围着你，三次凝视：前两次躲到碎晶的影子里，第三次从脚底下往上看，要站在桥块上；
##             之后它脱力 8 秒；再打就是三目、连环凝视，和前面的招混着来。
## 每招的位置都在蓄力末尾才锁定，锁定到打下来至少 0.35 秒。故意不写 class_name。

const Vf := preload("res://scripts/vfx.gd")
const Rift := preload("res://scripts/sf_boss/se_rift.gd")
const KEEP_MIN := 0.45            # 二阶最多塌掉多少（剩下的不再塌，留给大招）

var _side := -1.0                 # 现在悬在桥的哪一侧（−1 东 / +1 西）
var _side_n := 0
var _lead := -1.0                 # 沿桥错到主角的哪一头（−1 北 / +1 南）
var _drift := 0.0
var _queue := ""                  # 下一招指定放什么（落晶钉之后接凝视）
var _nail := {}                   # 钉在地上的碎晶：键 → {"y": 地面高, "until": 到点收回}
var _shut := false
var _shut_hits := 0
var _beam_on := false             # 正在放激光（镜头轻轻震、身子往后坐）
var _broken_n := 0                # 这一阶碎了几块晶
var _u := {}                      # 大招的状态
var _eyes: Array = []             # 这一招 / 这次大招轮到哪几只天眼开火
var _fakes: Array = []            # 三目：画出来的那两只眼
var _downs := 0


func _init() -> void:
	boss_name = "渊瞳"
	boss_title = "晶渊之眼 · 领域者"
	eng_tag = "THE ABYSSAL EYE"
	hp_base = 24000.0
	phase_at = [0.70, 0.35]
	phase_names = ["窥视", "裂桥", "万目"]
	speed = [1.0, 1.0, 1.0]
	gap = [1.5, 1.15, 0.85]
	turn = [1.1, 1.4, 1.8]
	roam = 400.0
	push_r = 0.0
	anim = {"idle": A_IDLE, "walk": A_IDLE, "hurt": A_HURT, "down": A_HURT, "roar": A_SPREAD}
	col_main = Color(0.72, 0.45, 1.0)
	col_alt = Color(0.45, 0.62, 1.0)
	fx_palette = {}
	pip_parts = ["sh_A", "sh_B", "sh_C", "sh_D", "sh_E", "sh_F", "sh_G"]
	hand_keys = []


## 血量固定按领域者（桥面就是这一档），不跟着进来的人缩放
func setup_hp(_realm: int) -> void:
	max_hp = hp_base * CS.boss_k(4)
	hp = max_hp
	for p: BkPart in parts.values():
		if p.has_meta("own_k"):
			p.own_max = max_hp * float(p.get_meta("own_k"))
			p.own_hp = p.own_max


func deck() -> Node3D:
	return director.get("deck") if director != null else null


func moves() -> Array[String]:
	return ["nail", "gaze", "blade", "track", "shut", "peek", "ram", "web", "hurl", "triple", "chain", "sky"]


func _weights(_d: float, alt: float) -> Dictionary:
	if _queue != "":
		var q := _queue
		_queue = ""
		return {q: 1.0}
	var up := alt > 10.0            # 主角飞在高处：贴地的招少放
	match phase:
		0:
			return {"nail": 3.0, "blade": 2.2 if not up else 1.0, "track": 2.0, "shut": 1.5, "chain": 2.0 if up else 0.6}
		1:
			return {"nail": 2.0, "peek": 2.4, "ram": 1.6, "web": 2.0, "hurl": 2.0, "blade": 1.0 if not up else 0.4, "shut": 1.0, "chain": 1.6 if up else 0.5, "sky": 2.4}
	return {"sky": 4.0, "triple": 2.0, "chain": 1.8, "hurl": 1.8, "web": 1.6, "track": 1.4, "shut": 0.9, "ram": 1.0}


# ====================================================================
# 想招 / 悬在哪
# ====================================================================

func _tick_brain(dt: float) -> void:
	if tgt() == null:
		return
	_turn = turn[mini(phase, 2)]
	_hover_home(dt)
	_gap -= dt
	if _gap <= 0.0:
		_side_n += 1
		if _side_n >= 3 and _queue == "":
			_side_n = 0
			_side = -_side
			_lead = -_lead if randf() < 0.5 else _lead
		_choose()


func _tick_mirror(dt: float) -> void:
	_turn = turn[mini(phase, 2)]
	_hover_home(dt)


## 平时悬在桥外侧，隔着栏杆看人：离主角约 46 米、比他高十来米，慢慢沿桥漂
func _hover_home(dt: float) -> void:
	_drift += dt * 0.35
	fly_to(_duel_pt(), 24.0, 16.0)
	f_bob = 1.0


func _duel_pt(far := 46.0, up := 13.0, u_min := 40.0) -> Vector3:
	var dk := deck()
	var tp := tgt_pos()
	var q: Vector2 = dk.call("su", tp)
	# 斜对着人（沿桥错开三十来米）：锁定镜头往后退的时候是顺着桥退，不会退到栏杆外面去
	var u := _side * maxf(_side * q.y + far * 0.72, u_min)
	var mid := (float(dk.get("s0")) + float(dk.get("s1"))) * 0.5
	if absf(q.x - mid) > 45.0:
		_lead = -signf(q.x - mid)
	var s1 := clampf(q.x + _lead * far * 0.72 + sin(_drift) * 8.0, float(dk.get("s0")) - 60.0, float(dk.get("s1")) + 60.0)
	var y: float = dk.call("deck_y", s1)
	var p: Vector3 = dk.call("at", s1, u)
	p.y = maxf(y + up, tp.y + up * 0.6) if tp.y > y - 8.0 else tp.y + up + 6.0      # 主角掉到海面上：跟下去
	return p


func _flr(p: Vector3) -> float:
	return float(level.call("floor_at", p.x, p.z, p.y))


## 目标脚下 / 落点：贴着能站的地面
func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _flr(p + Vector3.UP * 2.0), p.z)


# ====================================================================
# 蓄力 / 放 / 判定
# ====================================================================

## 蓄力：眼往后收、碎晶张开、光往眼心流，眼前长出黑球；场子压暗，只剩它的眼睛和你。dur 秒后放（放的那一刻叫 _release）
func _charge(dur: float, r := 11.0, dim := 0.8) -> void:
	open_goal = 1.0
	rage_goal = 1.0
	glow_goal = 1.0
	halo_open = 0.95
	_play(A_ATK, 2.4 / dur, 0.15)
	_live(Fx.orb(muzzle, r, dur))
	director.call("dim_to", dim)
	Sfx.play("fj_warn", -1.0, 0.5)
	Sfx.play("portal", -4.0, 0.6)
	# 最后一小截：声音和光都往里一收，再放
	_at(maxf(dur - 0.3, 0.05), func() -> void:
		Sfx.play("warp", -2.0, 1.5)
		if player != null and player.cam != null and _near(90.0):
			player.cam.fov_punch(-3.5))


func _near(d: float) -> bool:
	return player != null and player.global_position.distance_to(global_position) < d


func _release(power := 1.0) -> void:
	_play(A_ATK, 1.3, 0.05, 2.9)
	f_vel -= gaze_dir() * 20.0 * power                # 后坐
	Combat.hitstop(0.07 * power, 0.0)
	Sfx.play("ult", 3.0, 0.75)
	Sfx.play("thunder", 1.0, 0.7)
	Sfx.play("fist_boom", 2.0, 0.55)
	_shake(0.8 * power, 7.0 * power)
	Vf.space_ring(muzzle(), 18.0 * power, Color(0.72, 0.86, 1.0), 0.5, 0.08)


## 震屏（离得越近越狠，最远也留一成半）+ 视野一冲
func _shake(k: float, fov := 0.0) -> void:
	if player == null or player.cam == null or not bool(director.get("engaged")):
		return
	var f := clampf(1.25 - player.global_position.distance_to(global_position) / 160.0, 0.15, 1.0)
	player.cam.add_trauma(k * f)
	if fov != 0.0:
		player.cam.fov_punch(fov * f)


func _calm() -> void:
	rage_goal = 0.0
	glow_goal = 0.0
	halo_open = 0.35
	_beam_on = false
	director.call("dim_to", 0.0)
	director.call("rift_calm")


## 点到线段多远
static func _seg_d(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## a → b 被哪块钉在地上的碎晶挡住：返回 [键, 挡住的那一点]，没有 = []
func _blocked(a: Vector3, b: Vector3, skip := "") -> Array:
	var best := 2.0
	var out: Array = []
	var ab := b - a
	var h2 := Vector2(ab.x, ab.z)
	var l2 := maxf(h2.length_squared(), 0.01)
	for k: String in _nail:
		if k == skip or not sh_alive(k):
			continue
		var c: Vector3 = sh[k]["p"]
		var t := clampf(Vector2(c.x - a.x, c.z - a.z).dot(h2) / l2, 0.0, 1.0)
		var q := a + ab * t
		var r := float((SHARDS[k] as Array)[2])
		if Vector2(q.x - c.x, q.z - c.z).length() > r or q.y > float(_nail[k]["y"]) + float((SHARDS[k] as Array)[3]) or t >= best:
			continue
		best = t
		out = [k, q - ab.normalized() * r * 0.8]
	return out


## 一根激光的判定：照到主角（被碎晶挡着就没事）
func _ray_hit(tag: String, a: Vector3, b: Vector3, r: float, dmg: float, brk := true) -> bool:
	var pc := player.center()
	if _seg_d(pc, a, b) > r + 0.8:
		return false
	var d := _flat(b - a)
	return _hit(tag, {"dmg": dmg, "heavy": true, "kb": 26.0, "launch": "fwd", "ranged": true, "brk": brk, "dir": (d + Vector3.UP * 0.35).normalized()}, a)


## 裂开几块桥面（权威定，镜像照做）
func _crack(ids: Array, sec: float, push := 0.0, force := false) -> void:
	if puppet or ids.is_empty():
		return
	var dk := deck()
	var out: Array = []
	for id: int in ids:
		if force or float(dk.get("fallen")) + float(out.size()) < float(dk.get("total")) * KEEP_MIN:
			out.append(id)
	if out.is_empty():
		return
	dk.call("break_cells", out, sec, push)
	net_event.emit("dk", [out, sec, push])


## 哪几只眼开火：权威抽签、告诉镜像，两边看到的是同一只。n = 几发；连着两发不挑同一只
func _draw_eyes(n: int) -> void:
	if puppet:
		return
	_eyes.clear()
	var last := -1
	for j in n:
		var e := 0
		if phase >= 2:
			e = randi() % Rift.EYES.size()
			if e == last:
				e = (e + 1 + randi() % (Rift.EYES.size() - 1)) % Rift.EYES.size()
		_eyes.append(e)
		last = e
	net_event.emit("ey", [_eyes.duplicate()])


func _eye_n(j: int) -> int:
	return clampi(int(_eyes[j]), 0, Rift.EYES.size() - 1) if j < _eyes.size() else 0


func net_apply(kind: String, data: Array) -> void:
	if kind == "ey":
		if puppet and data.size() >= 1 and data[0] is Array:
			_eyes = (data[0] as Array).duplicate()
		return
	if kind == "dk" and puppet and data.size() >= 3:
		deck().call("break_cells", data[0], float(data[1]), float(data[2]))
		return
	super(kind, data)


func _floor_under(p: Vector3) -> int:
	return int(deck().call("cell_at", p))


# ====================================================================
# 一阶
# ====================================================================

## 落晶钉：几块碎晶飞上天、照着地上的瞳印砸下来，钉在桥面上 —— 接下来它要看你了，躲到后面去
func _a_nail() -> void:
	var ks := sh_list(3 if phase == 0 else 4)
	if ks.size() < 2 or tgt_pos().y < float(deck().call("deck_y", 1386.0)) - 8.0:
		_a_chain()
		return
	_begin("nail", 13.0)
	glow_goal = 0.6
	_play(A_SPREAD, 1.2)
	Sfx.play("ascend", -2.0, 0.7)
	var q: Vector2 = deck().call("su", tgt_pos())
	var offs := [-13.0, 4.0, 18.0, -26.0]
	var last := 0.0
	for i in ks.size():
		var k := ks[i]
		var d := 0.25 + 0.28 * float(i)
		last = d
		_at(d, func() -> void:
			var p := _nail_spot(q, float(offs[i]), i)
			if p.is_finite() and sh_alive(k):
				_drop_shard(k, p, 1.25))
	_queue = "gaze"
	_at(last + 1.7, func() -> void: glow_goal = 0.0)
	_end_at(last + 1.9)


func _nail_spot(q: Vector2, ds: float, i: int) -> Vector3:
	for j in 6:
		var s1 := q.x + ds + (float(j) * 3.0 if j > 0 else 0.0) * (1.0 if j % 2 == 0 else -1.0)
		var u := clampf(q.y + (4.0 if i % 2 == 0 else -5.0) - float(j) * signf(q.y) * 2.0, -15.0, 15.0)
		var id := int(deck().call("cell_su", s1, u))
		if id >= 0 and int((deck().get("cells") as Array)[id]["st"]) == 0:
			var p: Vector3 = deck().call("at", s1, u)
			if absf(_flr(p + Vector3.UP * 2.0) - p.y) < 1.0:
				return p
	return Vector3.INF


## 一块碎晶：升到落点上空 → 停一下 → 砸下来钉住。dur = 从叫这个函数到砸下来的秒数
func _drop_shard(k: String, p: Vector3, dur: float, dmg := 18.0, stay := 20.0) -> void:
	sh_free(k)
	_nail.erase(k)
	var a: Vector3 = sh[k]["p"]
	var qa: Quaternion = sh[k]["q"]
	var hh := float((SHARDS[k] as Array)[3])
	var r := float((SHARDS[k] as Array)[2])
	var top := p + Vector3.UP * 30.0
	var rest := p + Vector3.UP * hh * 0.36
	var qb := Quaternion(Vector3.UP, randf() * TAU) * Quaternion(Vector3.RIGHT, randf_range(-0.14, 0.14))
	var tag := "nail%s%d" % [k, _n]
	_live(Fx.mark(p, 6.0, dur))
	var fall := 0.14
	_live(Fx.Nv.run(dur, func(_nd: Node3D, t: float, _dt: float) -> void:
		if not sh_alive(k) or not bool(sh[k]["free"]):
			return
		if t < dur - fall:
			var u := clampf(t / (dur - fall - 0.12), 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u, 3.0)
			sh[k]["p"] = a.lerp(top, e) + Vector3.UP * sin(u * PI) * 8.0
			sh[k]["q"] = qa.slerp(qb, e)
		else:
			var u2 := clampf((t - dur + fall) / fall, 0.0, 1.0)
			sh[k]["p"] = top.lerp(rest, u2 * u2)
			sh[k]["q"] = qb, p))
	_at(dur, func() -> void:
		if not sh_alive(k):
			return
		sh[k]["p"] = rest
		sh[k]["q"] = qb
		sh_box(k, p.y)
		_nail[k] = {"y": p.y, "until": _t + stay}
		_thump(p, 4.2, 0.5)
		if dmg > 0.0 and _hd(player.global_position, p) < 6.2 and absf(player.global_position.y - p.y) < 8.0:
			_hit(tag, {"dmg": dmg, "heavy": true, "kb": 16.0, "launch": "up"}, p))


func _thump(p: Vector3, r: float, k: float) -> void:
	Fx.blast(p, r)
	Sfx.play_at("slam", p, 2.0, randf_range(0.7, 0.85), 45.0, 300.0)
	Sfx.play_at("rock_break", p, -2.0, 0.8, 45.0, 300.0)
	_cam(p, k)
	_blast(p + Vector3.UP * 1.5, r * 0.8, 1.6, Vector3.DOWN, false)


## 凝视横扫：蓄力时地上亮出它要扫过去的那条线；放出来从一头扫到另一头。被钉着的碎晶挡住的地方没事（光会一直烧那块晶）
func _a_gaze() -> void:
	_begin("gaze", 9.0)
	var ch: float = [1.75, 1.5, 1.3][phase]
	var sw: float = [2.3, 2.1, 1.9][phase]
	var half := 30.0
	var sg := 1.0 if randf() < 0.5 else -1.0
	var tag := "gaze%d" % _n
	var dk := deck()
	var st := {"q": dk.call("su", tgt_pos()), "lock": false}
	var at_u := func(u: float) -> Vector3:
		var q: Vector2 = st["q"]
		var p: Vector3 = dk.call("at", q.x + sg * half * (u * 2.0 - 1.0), q.y)
		p.y = maxf(_flr(Vector3(p.x, p.y + 1.0, p.z)), p.y - 30.0)
		return p
	_charge(ch)
	_side_fix()
	_live(Fx.lane(at_u.call(0.0), at_u.call(1.0), ch, 4.6))
	look_pt = at_u.call(0.0)
	_at(ch, func() -> void:
		_release()
		_beam_on = true
		var cells := {}
		var sear := {"t": 0.0, "end": at_u.call(0.0), "burn": at_u.call(0.0), "n": 0}
		var ray := Fx.ray(muzzle, func() -> Vector3: return sear["end"], 2.1, sw + 0.3)
		_live(ray)
		_live(Fx.Nv.run(sw, func(_nd: Node3D, t: float, dt: float) -> void:
			var u := clampf(t / sw, 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u) * 0.5 + u * 0.5
			var g: Vector3 = at_u.call(u)
			look_pt = g
			var a := muzzle()
			var bl := _blocked(a, g + Vector3.UP * 0.5)
			var b: Vector3 = g if bl.is_empty() else bl[1]
			sear["end"] = b
			_ray_hit(tag, a, b, 2.1, 24.0)
			_shake(dt * 2.4)
			if not bl.is_empty():
				_burn_shard(str(bl[0]), dt)
			sear["t"] = float(sear["t"]) - dt
			if float(sear["t"]) <= 0.0:
				sear["t"] = 0.045
				Fx.sear(b, (a - b).normalized(), 2.0)
				if bl.is_empty():
					_blast(b + Vector3.UP, 2.6, 1.4, _flat(b - a), true)
			if bl.is_empty() and (g - (sear["burn"] as Vector3)).length() > 7.0:
				if g.y > 20.0:
					Fx.Nv.burn_strip(sear["burn"], g, 3.0, 2.6)
				sear["burn"] = g
				Sfx.play_at("slam", g, -5.0, 1.3, 45.0, 300.0)
			elif not bl.is_empty():
				sear["burn"] = g
			if phase >= 1 and bl.is_empty() and int(sear["n"]) < 5:
				var id := _floor_under(g)
				if id >= 0 and not cells.has(id):
					cells[id] = true
					sear["n"] = int(sear["n"]) + 1
					_crack([id], 0.9, 4.0))))
	_at(ch + sw + 0.2, func() -> void:
		look_pt = Vector3.INF
		_calm()
		# 扫完了碎晶才收回去：不在掩体旁边留一堆
		_at(1.2, _unnail_all))
	_end_at(ch + sw + 0.8)


## 放激光的时候停住、悬得高一点往下看（光才够得着桥面，晶钉的影子也短）
func _side_fix() -> void:
	var p := _duel_pt(40.0, 19.0)
	fly_to(p, 26.0, 22.0)
	f_bob = 0.3


## 它自己的光烧自己的晶：一秒烧掉六成
func _burn_shard(k: String, dt: float) -> void:
	var p: BkPart = parts["sh_" + k]
	if puppet or p.broken:
		return
	p.own_hp = maxf(p.own_hp - p.own_max * 0.6 * dt, 0.0)
	if p.own_hp <= 0.0:
		_break_part(p)


func _unnail_all() -> void:
	for k: String in _nail.keys():
		_nail.erase(k)
		sh_home(k, 1.1)


## 晶刃回环：三块碎晶贴着桥面飞出去、在你身后停一下、再朝你现在的位置收回来
func _a_blade() -> void:
	var ks := sh_list(3)
	if ks.is_empty():
		_a_track()
		return
	_begin("blade", 8.0)
	glow_goal = 0.7
	_play(A_SPREAD, 1.3)
	Sfx.play("ascend", -4.0, 1.1)
	var tp := _ground(tgt_pos())
	var out := _flat(tp - global_position)
	var lane := out.cross(Vector3.UP)
	var warn := 0.95
	for i in ks.size():
		var k := ks[i]
		var off := (float(i) - float(ks.size() - 1) * 0.5) * 11.0
		var a0 := tp - out * 24.0 + lane * off * 0.5
		var b0 := tp + out * 22.0 + lane * off
		_live(Fx.lane(_lift(a0, 0.0), _lift(b0, 0.0), warn + 0.12 * float(i), 6.0))
		_at(0.12 * float(i), func() -> void: _blade(k, a0, b0, warn, "blade%d%s" % [_n, k]))
	_at(warn + 0.3 + 2.4, func() -> void: glow_goal = 0.0)
	_end_at(warn + 2.9)


func _lift(p: Vector3, h: float) -> Vector3:
	return Vector3(p.x, maxf(_flr(Vector3(p.x, tgt_pos().y + 3.0, p.z)), tgt_pos().y - 4.0) + h, p.z)


func _blade(k: String, a0: Vector3, b0: Vector3, warn: float, tag: String) -> void:
	if not sh_alive(k):
		return
	sh_free(k)
	var p0: Vector3 = sh[k]["p"]
	var q0: Quaternion = sh[k]["q"]
	var st := {"back": Vector3.INF, "to": Vector3.INF, "go": false, "ret": false}
	var out_t := 0.5
	var hang := 0.45
	var ret_t := 0.62
	var tot := warn + out_t + hang + ret_t
	_live(Fx.Nv.run(tot, func(_nd: Node3D, t: float, dt: float) -> void:
		if not sh_alive(k):
			return
		var a := _lift(a0, 2.4)
		var b := _lift(b0, 2.4)
		var spin := 3.0
		var p: Vector3
		if t < warn:
			var u := t / warn
			p = p0.lerp(a, u * u * (3.0 - 2.0 * u)) + Vector3.UP * sin(u * PI) * 7.0
			spin = 4.0 + 22.0 * u
		elif t < warn + out_t:
			if not bool(st["go"]):
				st["go"] = true
				Sfx.play_at("swing_heavy", a, 3.0, 0.6, 45.0, 300.0)
			var u2 := (t - warn) / out_t
			p = a.lerp(b, 1.0 - pow(1.0 - u2, 2.0))
			spin = 30.0
		elif t < warn + out_t + hang:
			p = b
			spin = 30.0
			if not (st["to"] as Vector3).is_finite():
				# 停住那一下瞄准：回来走的是朝你现在位置的线
				var tp := tgt_pos()
				st["to"] = tp + (tp - b).normalized() * 26.0
				_live(Fx.lane(_lift(b, 0.0), _lift(st["to"], 0.0), hang, 6.0))
		else:
			if not bool(st["ret"]):
				st["ret"] = true
				Sfx.play_at("swing_heavy", b, 3.0, 0.7, 45.0, 300.0)
			var u3 := (t - warn - out_t - hang) / ret_t
			p = b.lerp(_lift(st["to"], 2.4), u3 * u3 * 0.5 + u3 * 0.5)
			spin = 30.0
		sh[k]["p"] = p
		sh[k]["q"] = (Quaternion(Vector3.UP, spin * dt) * (sh[k]["q"] as Quaternion)).normalized() if t > 0.05 else q0
		if t > warn:
			if randf() < dt * 40.0:
				Fx.Nv.sparks(p + Vector3.DOWN * 2.0, 2, 14.0, 0.5, Vector3.UP, 1.2, 0.5, -24.0, Fx.ICE)
			if player.center().distance_to(p) < 4.4:
				_hit(tag + ("b" if bool(st["ret"]) else "a"), {"dmg": 14.0, "heavy": true, "kb": 18.0, "launch": "fwd"}, p), p0))
	_at(tot + 0.02, func() -> void: sh_home(k, 1.0))


## 瞳印追踪：脚下一只接一只睁开的眼，红透了就往上喷
func _a_track() -> void:
	_begin("track", 8.0)
	glow_goal = 0.5
	rage_goal = 0.5
	_play(A_BULGE, 0.9)
	var n: int = [5, 6, 7][phase]
	var step: float = [0.55, 0.48, 0.42][phase]
	for i in n:
		_at(0.3 + step * float(i), func() -> void:
			var p := _ground(tgt_pos() + tgt_vel().limit_length(14.0) * 0.45)
			_eye_burst(p, 6.0, 0.95, 15.0, "trk%d_%d" % [_n, i], phase == 1 and i % 2 == 1))
	_at(0.3 + step * float(n), _calm)
	_end_at(0.3 + step * float(n) + 0.9)


func _eye_burst(p: Vector3, r: float, dur: float, dmg: float, tag: String, crack := false) -> void:
	_live(Fx.mark(p, r, dur))
	Sfx.play_at("glint" if false else "chip", p, -4.0, 0.6, 30.0, 200.0)
	_at(dur, func() -> void:
		Fx.Nv.pillar(p, r * 0.34, 40.0, 0.4, 1.0)
		Fx.blast(p, r * 0.55)
		Sfx.play_at("fist_boom", p, 2.0, 0.8, 45.0, 300.0)
		_cam(p, 0.4)
		_blast(p + Vector3.UP * 1.5, r * 0.8, 1.5, Vector3.UP, false)
		if _hd(player.global_position, p) < r and player.global_position.y > p.y - 2.0 and player.global_position.y < p.y + 22.0:
			_hit(tag, {"dmg": dmg, "heavy": true, "kb": 12.0, "launch": "up"}, p)
		if crack:
			_crack([_floor_under(p)], 0.8, 2.0))


## 闭目：眼睛合上、碎晶收拢成甲。这时候打它（四下）它就当场炸一圈回敬；停手等它自己睁眼，它会晃神
func _a_shut() -> void:
	_begin("shut", 20.0)
	_shut = true
	_shut_hits = 0
	open_goal = 0.0
	glow_goal = 0.35
	halo_open = 0.02
	_play(A_CLAMP, 1.1)
	_at(0.95, func() -> void: _hold(A_CLAMP, 1.0))
	Sfx.play("block", 2.0, 0.5)
	(director.get("hud") as Node).call("part", "shut")
	_tick_shut_ring()
	var n := _n
	_at(3.4, func() -> void:
		if not _shut or _n != n:
			return
		_shut = false
		open_goal = 1.0
		_down(4.5))


func _tick_shut_ring() -> void:
	# 闭着的时候每 0.6 秒一圈淡淡的涟漪：提醒「它在听」
	for i in 5:
		_at(0.3 + 0.6 * float(i), func() -> void:
			if _shut:
				Vf.space_ring(eye(), 20.0, Color(0.6, 0.5, 1.0), 0.6, 0.025))


func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	var r := super(p, info, from)
	# 只认真人出手：来助战的 AI 会一直打，算上它们这招就没法「停手」了
	if r >= 0 and not (from != null and from.has_method("_brain")):
		_shut_touch(p.global_position)
	return r


## 联机：别人那边打过来的（都是真人）
func net_damage(part: String, eff: float, raw: float) -> void:
	super(part, eff, raw)
	_shut_touch(eye())


func _shut_touch(at: Vector3) -> void:
	if not _shut or puppet:
		return
	_shut_hits += 1
	Vf.glint(at, Color(1.0, 0.6, 0.9), 2.4)
	if _shut_hits == 4:
		_reflect()


func _reflect() -> void:
	_shut = false
	_cancel()
	open_goal = 1.0
	rage_goal = 1.0
	state = S.ATTACK
	_n += 1
	var tag := "refl%d" % _n
	_play(A_SPREAD, 2.2, 0.05)
	Sfx.play("guard_break", 3.0, 0.7)
	# 先一瞬间缩住，再炸：近身的人有 0.4 秒走开；远处的人挨一束直射
	_live(Fx.orb(muzzle, 8.0, 0.4))
	var aim := tgt_center()
	_live(Fx.aim(muzzle(), aim, 0.4, 1.6, 0.08))
	_at(0.4, func() -> void:
		_release(0.8)
		Fx.blast(eye(), 22.0, false)
		var a := muzzle()
		var b := aim + (aim - a).normalized() * 40.0
		Fx.ray(func() -> Vector3: return a, func() -> Vector3: return b, 1.5, 0.45, {"slim": true})
		if player.center().distance_to(eye()) < 24.0:
			_hit(tag, {"dmg": 20.0, "heavy": true, "kb": 40.0, "launch": "fwd"}, eye())
		else:
			_ray_hit(tag, a, b, 1.5, 20.0, false))
	_at(1.0, _calm)
	_end_at(1.5)


# ====================================================================
# 二阶
# ====================================================================

## 桥底窥视：绕到桥肚子底下。你脚下的桥面从缝里透光 = 它正从下面看你：三下，一下一块
func _a_peek() -> void:
	if _floor_under(tgt_pos()) < 0:
		_a_chain()
		return
	_begin("peek", 12.0)
	_play(A_BULGE, 0.8)
	var q: Vector2 = deck().call("su", tgt_pos())
	var y0: float = deck().call("deck_y", q.x)
	var a := global_position
	var m: Vector3 = deck().call("at", q.x, _side * 46.0)
	m.y = y0 - 14.0
	var b: Vector3 = deck().call("at", q.x, 0.0)
	b.y = y0 - 34.0
	fly_track(func(u: float) -> Vector3: return a.lerp(m, u).lerp(m.lerp(b, u), u), 1.3)
	Sfx.play("warp", 0.0, 0.5)
	follow_pitch = 0.9
	var n := 3
	for i in n:
		_at(1.35 + 1.25 * float(i), func() -> void: _peek_shot("peek%d_%d" % [_n, i]))
	var end := 1.35 + 1.25 * float(n) + 0.3
	_at(end, func() -> void:
		follow_pitch = 0.55
		_side = -_side
		var a2 := global_position
		var b2 := _duel_pt()
		var m2 := b2 + Vector3.DOWN * 40.0
		fly_track(func(u: float) -> Vector3: return a2.lerp(m2, u).lerp(m2.lerp(b2, u), u), 1.2)
		_calm())
	_end_at(end + 1.1)


func _peek_shot(tag: String) -> void:
	var tp := tgt_pos() + tgt_vel().limit_length(10.0) * 0.3
	var id := _floor_under(tp)
	var p := _ground(tp)
	if id >= 0:
		p = deck().call("cell_pos", id)
	var under: Vector3 = p + Vector3.DOWN * 34.0
	fly_to(Vector3(under.x, under.y, under.z), 40.0, 60.0)
	var warn := 1.0
	rage_goal = 1.0
	glow_goal = 1.0
	# 缝里的光：裂纹 + 从下往上透的几道细光
	if id >= 0:
		var ids: Array = [id]
		var near: Array[int] = []
		near.assign(deck().call("cells_in", float(deck().get("s0")) + (deck().get("cells") as Array)[id]["mid"].x, (deck().get("cells") as Array)[id]["mid"].y, 9.5))
		for c: int in near:
			if c != id and ids.size() < 2 and randf() < 0.7:
				ids.append(c)
		_crack(ids, warn, 10.0)
	_live(Fx.tele(p + Vector3.UP * 0.2, 5.5, warn))
	_live(Fx.orb(muzzle, 7.0, warn))
	_at(warn, func() -> void:
		_release(0.6)
		var top := p + Vector3.UP * 70.0
		Fx.ray(muzzle, func() -> Vector3: return top, 2.3, 0.55, {"mouth": 3.2})
		Fx.Nv.explosion(p, 8.0, true, {"smoke": not mobile})
		_cam(p, 0.7)
		if _hd(player.global_position, p) < 5.6 and player.global_position.y > p.y - 6.0:
			_hit(tag, {"dmg": 20.0, "heavy": true, "kb": 14.0, "launch": "up", "brk": true}, p))


## 穿桥：沉到桥底，从你脚下整个撞穿桥面冲上来
func _a_ram() -> void:
	if _floor_under(tgt_pos()) < 0:
		_a_hurl()
		return
	_begin("ram", 16.0)
	_play(A_CLAMP, 1.0)
	var q: Vector2 = deck().call("su", tgt_pos())
	var y0: float = deck().call("deck_y", q.x)
	var a := global_position
	var m: Vector3 = deck().call("at", q.x, _side * 50.0)
	m.y = y0 - 24.0
	var b: Vector3 = deck().call("at", q.x, 0.0)
	b.y = 12.0
	fly_track(func(u: float) -> Vector3: return a.lerp(m, u).lerp(m.lerp(b, u), u), 1.3)
	Sfx.play("warp", 0.0, 0.4)
	follow_pitch = 0.9
	var st := {"p": Vector3.ZERO}
	_at(1.35, func() -> void:
		var p := _ground(tgt_pos())
		p.y = maxf(p.y, y0 - 2.0)
		st["p"] = p
		rage_goal = 1.0
		glow_goal = 1.0
		fly_to(Vector3(p.x, 14.0, p.z), 60.0, 120.0)
		_live(Fx.tele(p + Vector3.UP * 0.3, 13.0, 1.35))
		var cs: Array = deck().call("cells_in", deck().call("su", p).x, deck().call("su", p).y, 10.0)
		_crack(cs.slice(0, 5), 1.38, -6.0, true)
		Sfx.play("quake", 3.0, 0.6)
		for j in 6:
			_at(0.2 * float(j), func() -> void: _shake(0.16)))
	_at(2.7 - 0.28, func() -> void:
		var p: Vector3 = st["p"]
		var lo := Vector3(p.x, 10.0, p.z)
		var hi := p + Vector3.UP * 42.0
		fly_track(func(u: float) -> Vector3: return lo.lerp(hi, u), 0.62, 2))
	_at(2.7, func() -> void:
		var p: Vector3 = st["p"]
		_play(A_SPREAD, 1.6, 0.05)
		Combat.hitstop(0.12, 0.0)
		Fx.Nv.explosion(p, 17.0, true, {"smoke": not mobile})
		Fx.Nv.ring(p + Vector3.UP, 6.0, 46.0, 0.7, 8.0)
		Vf.space_ring(p, 30.0, Color(0.72, 0.86, 1.0), 0.6, 0.08)
		ComicSfx.pop(p + Vector3.UP * 12.0, "CRASH!", {"size": 1.8, "tilt": -0.1})
		Sfx.play("slam", 5.0, 0.45)
		Sfx.play("rock_break", 4.0, 0.5)
		_shake(1.0, 6.0)
		_blast(p + Vector3.UP * 3.0, 13.0, 3.0, Vector3.UP, false)
		if _hd(player.global_position, p) < 13.5 and player.global_position.y > p.y - 12.0 and player.global_position.y < p.y + 40.0:
			_hit("ram%d" % _n, {"dmg": 26.0, "heavy": true, "kb": 30.0, "launch": "up", "brk": true}, p))
	# 冲到顶上收不住：晃神一小会儿（贴近主角头顶，够得着）
	_at(3.5, func() -> void:
		follow_pitch = 0.55
		_calm()
		_down(3.2))


## 折光晶网：四块碎晶飞到桥面四周当棱镜，光从一块折到下一块，整张网慢慢转。打碎哪一块，光就断在那里
func _a_web() -> void:
	var ks := sh_list(4)
	if ks.size() < 3:
		_a_chain()
		return
	_begin("web", 14.0)
	var tp := _ground(tgt_pos())
	var fly := 1.1
	var warn := 1.0
	var hold := 3.4
	var tot := fly + warn + hold
	var spin := 0.34 * (1.0 if randf() < 0.5 else -1.0)
	var a0 := randf() * TAU
	glow_goal = 0.8
	rage_goal = 0.6
	_play(A_SPREAD, 1.0)
	Sfx.play("ascend", -2.0, 0.9)
	var order: Array[int] = [0, 2, 1, 3]
	if ks.size() == 3:
		order = [0, 1, 2]
	for i in ks.size():
		sh_free(ks[i])
		sh[ks[i]]["p0"] = sh[ks[i]]["p"]
	var pos_of := func(i: int, t: float) -> Vector3:
		var an := a0 + TAU * float(i) / float(ks.size()) + spin * maxf(t - fly - warn, 0.0)
		var p := tp + Vector3(cos(an), 0.0, sin(an)) * 17.0
		p.y = tp.y + 2.2
		return p
	_live(Fx.Nv.run(tot, func(_nd: Node3D, t: float, dt: float) -> void:
		for i in ks.size():
			var k := ks[i]
			if not sh_alive(k) or not bool(sh[k]["free"]):
				continue
			var g: Vector3 = pos_of.call(i, t)
			var u := clampf(t / fly, 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			sh[k]["p"] = (sh[k]["p0"] as Vector3).lerp(g, u) + Vector3.UP * sin(u * PI) * 10.0
			sh[k]["q"] = (Quaternion(Vector3.UP, 1.6 * dt) * (sh[k]["q"] as Quaternion)).normalized(), tp))
	# 从眼睛出来，依次过每一块；某块碎了就到它为止
	var node_at := func(j: int) -> Vector3:
		return muzzle() if j == 0 else sh_pos(ks[order[j - 1]])
	var reach := func() -> int:
		var n := 0
		for j in order.size():
			if not sh_alive(ks[order[j]]):
				break
			n += 1
		return n
	_at(fly, func() -> void:
		_live(Fx.orb(muzzle, 7.0, warn))
		director.call("dim_to", 0.55)
		for j in order.size():
			var a: Vector3 = node_at.call(j)
			var b: Vector3 = pos_of.call(order[j], fly + warn)
			_live(Fx.aim(a, b, warn, 1.3, 0.08)))
	_at(fly + warn, func() -> void:
		_release(0.6)
		var tag := "web%d" % _n
		for j in order.size():
			_at(0.07 * float(j), func() -> void:
				var h := {}
				h["r"] = Fx.ray(func() -> Vector3: return node_at.call(j), func() -> Vector3: return node_at.call(j + 1) if int(reach.call()) > j else node_at.call(j) + Vector3.UP * 0.5,
						0.95, hold - 0.07 * float(j), {"slim": true, "mouth": 3.4})
				_live(h["r"])
				Fx.Nv.glints(node_at.call(j + 1), 4.0, 5, 1.8, 0.5, Fx.ICE)
				Sfx.play_at("perfect", node_at.call(j + 1), 0.0, 1.0 + 0.12 * float(j), 45.0, 250.0)
				_live(Fx.Nv.run(hold - 0.07 * float(j), func(nd: Node3D, _t2: float, _dt: float) -> void:
					if int(reach.call()) <= j:
						if is_instance_valid(h["r"]):
							(h["r"] as Node).set_meta("stop", true)
						nd.queue_free()
						return
					_ray_hit("%s_%d_%d" % [tag, j, int(_t / 0.8)], node_at.call(j), node_at.call(j + 1), 0.95, 8.0, false)))))
	_at(tot, func() -> void:
		for k: String in ks:
			sh_home(k, 1.0)
		_calm())
	_end_at(tot + 0.6)


## 掀桥石：把掉下去的桥面从海里拽上来，绕着它转一圈，一块接一块砸过来
func _a_hurl() -> void:
	_begin("hurl", 10.0)
	glow_goal = 0.9
	rage_goal = 0.5
	_play(A_SPREAD, 0.9)
	Sfx.play("rock_break", 2.0, 0.5)
	Sfx.play("ascend", -2.0, 0.6)
	var cs: Array = []
	for c: Dictionary in (deck().get("cells") as Array):
		if not bool(c["void"]):
			cs.append(c)
	var n: int = [4, 4, 6][phase]
	for i in n:
		var c: Dictionary = cs[randi() % cs.size()]
		deck().call("_ensure_mesh", c)      # 桥面格子用到才建网格，没被踩过的这时还是空的
		var nd0 := Node3D.new()
		for mk: String in ["rim", "top"]:
			var mi := MeshInstance3D.new()
			mi.mesh = (c[mk] as MeshInstance3D).mesh
			mi.material_override = (c[mk] as MeshInstance3D).material_override
			nd0.add_child(mi)
		Fx.Nv.root.add_child(nd0)
		_live(nd0)
		_hurl_one(nd0, i, n, "hurl%d_%d" % [_n, i])
	_at(1.5 + 0.5 * float(n), _calm)
	_end_at(1.5 + 0.5 * float(n) + 0.8)


func _hurl_one(nd0: Node3D, i: int, n: int, tag: String) -> void:
	var a0 := TAU * float(i) / float(n)
	var from := global_position + Vector3(cos(a0) * 30.0, 0.0, sin(a0) * 30.0)
	from.y = -6.0
	var go := 1.45 + 0.5 * float(i)        # 第几秒扔
	var ft := 0.5
	var st := {"a": Vector3.ZERO, "b": Vector3.INF, "done": false, "n": nd0}      # 节点放字典里：lambda 直接抓节点，它被收掉以后引擎会报错
	nd0.scale = Vector3.ONE * 0.85
	Fx.Nv.run(go + ft + 0.1, func(_nd: Node3D, t: float, dt: float) -> void:
		if bool(st["done"]) or not is_instance_valid(st["n"]):
			return
		var nd1 := st["n"] as Node3D
		var an := a0 + t * 0.9
		var ring := global_position + _m.global_basis.orthonormalized() * Vector3(cos(an) * 29.0, sin(an) * 22.0, 6.0)
		if t < go:
			var u := clampf(t / 1.2, 0.0, 1.0)
			u = 1.0 - pow(1.0 - u, 3.0)
			nd1.global_position = from.lerp(ring, u)
			nd1.rotate(Vector3(0.5, 0.7, 0.2).normalized(), dt * 1.4)
			if t > go - 0.55 and not (st["b"] as Vector3).is_finite():
				var b := _ground(tgt_pos() + tgt_vel().limit_length(12.0) * 0.5)
				if tgt_center().y - b.y > 9.0:
					b = tgt_center()                  # 人在天上：直接砸人
				st["b"] = b
				_live(Fx.tele(b + Vector3.UP * 0.2, 6.5, 0.55 + ft))
			return
		if not bool(st.get("go", false)):
			st["go"] = true
			st["a"] = nd1.global_position
			Sfx.play_at("swing_heavy", nd1.global_position, 4.0, 0.5, 45.0, 300.0)
		var k := clampf((t - go) / ft, 0.0, 1.0)
		var b2: Vector3 = st["b"]
		nd1.global_position = (st["a"] as Vector3).lerp(b2, k * k * 0.6 + k * 0.4)
		nd1.rotate(Vector3(0.9, 0.3, 0.2).normalized(), dt * 9.0)
		if k >= 1.0:
			st["done"] = true
			nd1.queue_free()
			_thump(b2, 3.6, 0.6)
			_chunks(b2)
			if player.center().distance_to(b2) < 7.4:
				_hit(tag, {"dmg": 16.0, "heavy": true, "kb": 20.0, "launch": "up"}, b2)
			if phase == 1 and i % 2 == 0:
				_crack([_floor_under(b2)], 0.8, 4.0))


func _chunks(p: Vector3) -> void:
	var dk: Node = level.get("dk")
	var db: Node = dk.get("debris") if dk != null else null
	if db == null:
		return
	for i in (6 if mobile else 14):
		db.call("chip", p + Vector3.UP, Vector3(randf_range(-1.0, 1.0), randf_range(0.5, 1.4), randf_range(-1.0, 1.0)) * 11.0, randf_range(0.5, 1.5), randf_range(1.2, 2.2),
				p.y, Color(0.6, 0.59, 0.6), false)


# ====================================================================
# 三阶
# ====================================================================

## 连环凝视：三束，一束接一束，每束都往你要去的地方打
func _a_chain() -> void:
	_begin("chain", 8.0)
	_side_fix()
	var n: int = [2, 3, 4][phase]
	var step := 1.15
	director.call("dim_to", 0.6)
	for i in n:
		_at(step * float(i), func() -> void: _snipe(0.85, "chain%d_%d" % [_n, i], phase == 1))
	_at(step * float(n) + 0.2, func() -> void:
		look_pt = Vector3.INF
		_calm())
	_end_at(step * float(n) + 0.7)


func _snipe(ch: float, tag: String, crack: bool) -> void:
	rage_goal = 1.0
	glow_goal = 1.0
	_play(A_ATK, 2.6 / ch, 0.1)
	_live(Fx.orb(muzzle, 7.5, ch))
	Sfx.play("fj_warn", -4.0, 0.9)
	var st := {"p": tgt_center()}
	# 瞄准线跟着你走，最后 0.36 秒锁死
	_at(maxf(ch - 0.36, 0.05), func() -> void:
		var p := tgt_center() + tgt_vel().limit_length(16.0) * 0.32
		st["p"] = p
		look_pt = p
		var a := muzzle()
		_live(Fx.aim(a, p + (p - a).normalized() * 30.0, 0.36, 2.0, 0.1)))
	_at(ch, func() -> void:
		_release(0.55)
		var p: Vector3 = st["p"]
		var a := muzzle()
		var b := p + (p - a).normalized() * 60.0
		# 打穿人之后落到桥面 / 海面
		var g := _ground(p)
		var dy := a.y - g.y
		if dy > 4.0 and b.y < g.y:
			b = a + (b - a) * (dy / (a.y - b.y))
		var bl := _blocked(a, b)
		if not bl.is_empty():
			b = bl[1]
			_burn_shard(str(bl[0]), 0.6)
		Fx.ray(func() -> Vector3: return a, func() -> Vector3: return b, 1.8, 0.45, {"mouth": 4.0})
		_ray_hit(tag, a, b, 1.8, 17.0)
		if b.distance_to(g) < 40.0:
			Fx.blast(b, 4.0)
			_blast(b + Vector3.UP, 5.0, 2.0, _flat(b - a), false)
			_cam(b, 0.4)
			if crack and bl.is_empty():
				_crack([_floor_under(b)], 0.8, 4.0))


## 天目：天上的眼开火。二阶段只有那一只，连看两次；三阶段八只里随机挑，一只红完下一只红，四次。
## 地上先亮一只瞳印跟着你，最后 0.45 秒停住 —— 看准了走开，或者躲到碎晶后面（从哪只眼来就背着哪只）
func _a_sky() -> void:
	_begin("sky", 11.0)
	var n := 2 if phase < 2 else 4
	var step := 1.75 if phase < 2 else 1.45
	_draw_eyes(n)
	director.call("dim_to", 0.55)
	halo_open = 0.9
	glow_goal = 0.6
	_play(A_SPREAD, 0.9)
	Sfx.play("horn", 1.0, 0.55)
	for j in n:
		_at(0.35 + step * float(j), func() -> void: _sky_shot(_eye_n(j), "sky%d_%d" % [_n, j], step - 0.1))
	_at(0.35 + step * float(n) + 0.5, _calm)
	_end_at(0.35 + step * float(n) + 0.9)


func _sky_shot(e: int, tag: String, ch: float) -> void:
	director.call("rift_gaze", e, ch)
	Sfx.play("whoosh_fist", 1.0, 0.45)
	Sfx.play("fj_warn", -3.0, 0.7)
	var src: Vector3 = director.call("eye_src", e)
	var st := {"p": _ground(tgt_pos())}
	var lock := 0.45
	# 在地上：照脚下那块地；飞起来了：直接照人
	var aim := func() -> Vector3:
		var q := tgt_pos() + tgt_vel().limit_length(14.0) * 0.25
		var g := _ground(q)
		return g if q.y - g.y < 5.0 else q + Vector3.UP
	st["p"] = aim.call()
	# 跟着走的那道细光：从哪只眼来，一眼看得到
	_live(Fx.Nv.beam(func() -> Vector3: return director.call("rift_pupil", e), func() -> Vector3: return st["p"], 0.15, ch, {"pal": Fx.PAL_LOOK, "mouth": false}))
	_live(Fx.Nv.run(ch - lock, func(_nd: Node3D, _t2: float, dt: float) -> void:
		var to: Vector3 = aim.call()
		st["p"] = (st["p"] as Vector3).lerp(to, 1.0 - exp(-7.0 * dt))))
	_at(ch - lock, func() -> void:
		var q: Vector3 = st["p"]
		st["air"] = q.y - _ground(q).y > 2.0
		if bool(st["air"]):
			_live(Fx.aim(src, q + (q - src).normalized() * 60.0, lock, 4.0, 0.14))
		else:
			_live(Fx.mark(q, 7.5, lock)))
	_at(ch, func() -> void:
		var p: Vector3 = st["p"]
		var pu: Vector3 = director.call("rift_pupil", e)
		var bl := _blocked(src, p + Vector3.UP)
		var air := bool(st.get("air", false))
		var end: Vector3 = bl[1] if not bl.is_empty() else (p + (p - src).normalized() * 160.0 if air else p)
		director.call("rift_fire", e)
		Combat.hitstop(0.05, 0.0)
		Sfx.play("ult", 2.0, 0.75)
		Sfx.play("thunder", 3.0, 0.6)
		Sfx.play("fist_boom", 2.0, 0.55)
		_shake(0.7, 6.0)
		Fx.ray(func() -> Vector3: return pu, func() -> Vector3: return end, 3.0, 0.6, {"mouth": 6.0})
		if not bl.is_empty():
			_burn_shard(str(bl[0]), 1.0)
			_live(Fx.Nv.run(0.6, func(_nd: Node3D, _t2: float, _dt: float) -> void: Fx.sear(end, (pu - end).normalized(), 2.4)))
			return
		if air:
			_ray_hit(tag, src, end, 4.2, 22.0)
			return
		Fx.blast(p, 7.5)
		var pc := player.center()
		# 光柱从天上斜着下来：站在圈里的、或者飞在光柱里的都算
		if _hd(pc, p) < 7.0 and absf(pc.y - p.y) < 6.0:
			_hit(tag, {"dmg": 22.0, "heavy": true, "kb": 24.0, "launch": "up", "ranged": true, "brk": true, "dir": (_flat(pc - src) + Vector3.UP * 0.5).normalized()}, p)
		else:
			_ray_hit(tag, src, p, 4.2, 22.0)
		if phase == 1:
			_crack([_floor_under(p)], 1.0, 4.0))


## 三目：左右各睁开一只一模一样的眼，三只轮着看你、最后一起看
func _a_triple() -> void:
	_begin("triple", 11.0)
	director.call("dim_to", 0.75)
	glow_goal = 0.7
	halo_open = 0.8
	_play(A_SPREAD, 1.0)
	Sfx.play("portal", 0.0, 0.8)
	var c := tgt_pos()
	var base := _flat(global_position - c)
	var y := global_position.y
	var posn: Array[Vector3] = []
	_fakes.clear()
	for k: float in [-1.9, 1.9]:
		var d := base.rotated(Vector3.UP, k)
		var p := Vector3(c.x + d.x * 46.0, y + 4.0, c.z + d.z * 46.0)
		posn.append(p)
		var ir := Fx.iris(p, 15.0)
		_live(ir)
		_fakes.append(ir)
		Fx.Nv.flare(p, 26.0, 0.5, {"rays": 1.0, "ring": 0.8, "power": 0.6})
	_live(Fx.Nv.run(6.0, func(nd: Node3D, t: float, _dt: float) -> void:
		for ir: Variant in _fakes:
			if is_instance_valid(ir):
				(ir as Node3D).set_meta("open", smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(5.2, 5.6, t)))
				(ir as Node3D).set_meta("look", tgt_center())
		if t > 5.7:
			for ir: Variant in _fakes:
				if is_instance_valid(ir):
					(ir as Node3D).queue_free()
			nd.queue_free()))
	var seq := [0, 1, 2, 0, 1, 2]
	for i in seq.size():
		var w := 0.8 + (0.62 * float(i) if i < 3 else 0.62 * 3.0 + 0.5)
		_at(w, func() -> void: _tri_shot(int(seq[i]), posn, "tri%d_%d" % [_n, i if i < 3 else 9], 0.8 if i < 3 else 1.0))
	_at(5.0, _calm)
	_end_at(5.4)


func _tri_shot(who: int, posn: Array[Vector3], tag: String, ch: float) -> void:
	var from := muzzle() if who == 2 else posn[who]
	var tp := tgt_center() + tgt_vel().limit_length(14.0) * 0.4
	if who < 2 and who < _fakes.size() and is_instance_valid(_fakes[who]):
		(_fakes[who] as Node3D).set_meta("rage", 1.0)
	elif who == 2:
		rage_goal = 1.0
	var to := tp + (tp - from).normalized() * 50.0
	_live(Fx.orb(func() -> Vector3: return from, 6.0, ch))
	_live(Fx.aim(from, to, ch, 1.8, 0.1))
	_at(ch, func() -> void:
		Fx.ray(func() -> Vector3: return from, func() -> Vector3: return to, 1.5, 0.45, {"slim": true, "mouth": 4.5})
		Sfx.play("thunder", 0.0, 1.0)
		Sfx.play("fist_boom", 0.0, 0.8)
		_shake(0.4, 3.0)
		_ray_hit(tag, from, to, 1.5, 16.0)
		if who < 2 and who < _fakes.size() and is_instance_valid(_fakes[who]):
			(_fakes[who] as Node3D).set_meta("rage", 0.0))


# ====================================================================
# 大招「万目」
# ====================================================================
## 时间线（秒）：0 升到桥正上方、桥面从断口往两头裂开 → 2.6 整段塌掉 → 3.4 时间一顿：剩下的几块悬在半空、海里又浮上来几块 →
## 3.9 裂缝撑开、把整片天连海一起吞掉，换到另一个空间，七只火眼从深处冲过来 → 6.8 全看着你 → 7.4 起每次凝视 6.4 秒：碎晶钉到桥块上（影子里画着「这里安全」）→ 八只眼里随机一只烧旺、扑到跟前（别的都暗下去）→ 从它瞳孔里打下来。第三次从脚底下的虚空里浮上来一只 → 脱力 8 秒。

const ULT_T0 := 7.4
const ULT_STEP := 6.4
const ULT_WARN := 4.6             # 每一轮从「说清楚从哪看过来」到打下来

func _ult_begin() -> void:
	ult_done = true
	_unnail_all()
	sh_home_all()
	_shut = false
	open_goal = 1.0
	rage_goal = 0.4
	glow_goal = 1.0
	halo_open = 1.0
	_loop_play(A_SPREAD, 0.5)
	var dk := deck()
	var sm := (float(dk.get("s0")) + float(dk.get("s1"))) * 0.5
	var c: Vector3 = dk.call("at", sm, 0.0)
	_u = {"c": c, "sm": sm, "i": -1, "keep": [], "src": Vector3.ZERO, "t": 0.0, "safe": []}
	ult_left = ULT_T0 + ULT_WARN
	fly_to(c + Vector3.UP * 44.0, 46.0, 40.0)
	follow_pitch = 0.8
	ult_state.emit(true)
	Sfx.play(snd_roar, 3.0, 0.7)
	director.call("cine_ult", c)
	_ult_collapse()
	_draw_eyes(2)
	_at(3.9, func() -> void:
		director.call("rift_more")            # 裂缝撑开，把整片天吞掉
		director.call("dim_to", 0.5)
		Sfx.play("thunder", 5.0, 0.36)
		Sfx.play("rock_break", 4.0, 0.3)
		_shake(1.0, 5.0)
		Sfx.play(snd_roar, 4.0, 0.42))
	_at(4.5, func() -> void:
		Sfx.play("slam", 5.0, 0.3)
		Sfx.play("quake", 3.0, 0.36)
		_shake(0.8, 5.0))
	for j in Rift.EYES.size() - 1:            # 火眼一只接一只从深处冲到跟前
		_at(5.3 + 0.16 * float(j), func() -> void:
			Sfx.play("whoosh_fist", 2.0, 0.5 - 0.03 * float(j))
			_shake(0.3, 5.0))
	_at(6.8, func() -> void:                  # 全看着你了
		director.call("rift_gaze", 99, 0.0)
		Sfx.play("horn", 4.0, 0.42)
		_shake(0.9, 5.0))
	for i in 3:
		_at(ULT_T0 + ULT_STEP * float(i), func() -> void: _ult_round(i))
	_at(ULT_T0 + ULT_STEP * 2.0 + ULT_WARN + 1.4, func() -> void:
		if not puppet:
			net_event.emit("ue", [])
		_ult_end(false))


func _tick_ult(dt: float) -> void:
	Sfx.loop("boss_ult", snd_ult, 1.0, 1.0, 0.8)
	ult_left = maxf(ult_left - dt, 0.0)
	if float(_u.get("grow", -1.0)) >= 0.0:
		_shake(dt * 1.2)


func _ult_collapse() -> void:
	var dk := deck()
	var cells: Array = dk.get("cells")
	var mine := _floor_under(tgt_pos())
	var keep: Array = []
	var rows := {}
	for id in cells.size():
		var c: Dictionary = cells[id]
		if bool(c["void"]) or int(c["st"]) != 0:
			continue
		var i := int(c["i"])
		if id == mine or (i * 2 + int(c["j"])) % 5 == 0:
			keep.append(id)
			continue
		rows[id] = absf((c["mid"] as Vector2).x + float(dk.get("s0")) - 1386.0)
	_u["keep"] = keep
	var down: Array = rows.keys()
	down.sort_custom(func(a: int, b: int) -> bool: return float(rows[a]) < float(rows[b]))
	# 从断口往两头一排排塌过去
	for id: int in down:
		_crack([id], 1.3 + float(rows[id]) * 0.017 + randf() * 0.25, 3.0, true)
	for j in 14:
		_at(0.3 + 0.2 * float(j), func() -> void:
			_shake(0.22)
			if j % 3 == 0:
				Sfx.play("quake", 1.0, randf_range(0.5, 0.7)))
	_at(1.4, func() -> void:
		Sfx.play("slam", 5.0, 0.4)
		Sfx.play("rock_break", 4.0, 0.45)
		_shake(0.9, 5.0))
	# 定：慢一拍，剩下的悬住；先塌下去的浮几块上来当落脚点
	_at(3.4, func() -> void:
		Combat.slowmo(0.25, 0.35, 0.5)
		Sfx.play("perfect", 2.0, 0.5)
		Vf.space_ring(eye(), 70.0, Color(0.7, 0.6, 1.0), 1.0, 0.05)
		for id: int in keep:
			var p: Vector3 = dk.call("cell_pos", id)
			Fx.Nv.ring(p + Vector3.DOWN * 1.2, 2.0, 8.0, 0.8, 2.0, 0.9)
		if puppet:
			return
		var ups := [[-52.0, 13.0, 5.0], [-27.0, -15.0, 9.0], [4.0, 7.0, 6.5], [30.0, -13.0, 10.0], [54.0, 12.0, 5.5]]
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for k in ups.size():
			if k < down.size():
				var e: Array = ups[k]
				dk.call("float_up", int(down[k]), float(_u["sm"]) + float(e[0]), float(e[1]), float(e[2]), 2.2 + 0.2 * float(k), rng.randf_range(-0.5, 0.5)))


## 一次凝视。i = 0、1 天上随机一只 · 2 脚底下
func _ult_round(i: int) -> void:
	_u["i"] = i
	ult_left = ULT_WARN
	var dk := deck()
	var c: Vector3 = _u["c"]
	var d: Vector3 = dk.get("dir")
	var r: Vector3 = dk.get("rgt")
	if i == 2:
		_ult_sea()
		return
	var e := _eye_n(i)
	var src: Vector3 = director.call("eye_src", e)
	var hd := _flat(src - c)
	_u["src"] = src
	director.call("rift_gaze", e, ULT_WARN, true)
	# 它自己悬到裂缝底下：镜头锁着它，抬头就是那只眼
	var t0 := tgt_pos()
	fly_to(Vector3(t0.x, c.y + 12.0, t0.z) + hd * 80.0, 60.0, 50.0)
	Sfx.play("whoosh_fist", 3.0, 0.4)
	(director.get("hud") as Node).call("part", "ult%d" % i)
	look_pt = Vector3.INF
	# 碎晶钉到离人最近的几块桥上，偏向光来的那一边，影子就落在同一块上
	for k: String in _nail.keys():
		_nail.erase(k)
		_unbox(k)
	var tp := tgt_pos()
	var spots: Array = []
	for id: int in (_u["keep"] as Array):
		if int((dk.get("cells") as Array)[id]["st"]) == 0:
			var p: Vector3 = dk.call("cell_pos", id)
			spots.append([_hd(p, tp), p])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var ks: Array[String] = []
	for k: String in KEYS:
		if sh_alive(k) and ks.size() < 4:
			ks.append(k)
	var safe: Array = []
	for j in mini(ks.size(), spots.size()):
		# 近的眼就在两百多米外：每块晶各按自己那儿算光从哪来
		hd = _flat(src - ((spots[j] as Array)[1] as Vector3))
		var p2: Vector3 = (spots[j] as Array)[1] + hd * 1.6
		p2.y = _flr(p2 + Vector3.UP * 2.0)
		(parts["sh_" + ks[j]] as BkPart).set_foe(false)        # 大招里的掩体打不碎
		_drop_shard(ks[j], p2, 1.3 + 0.12 * float(j), 0.0, 30.0)
		var sp := p2 - hd * 4.4
		safe.append(sp)
		_at(1.5 + 0.12 * float(j), func() -> void: _live(Fx.Nv.sigil(_ground(sp) + Vector3.UP * 0.15, 2.8, ULT_WARN - 1.6, {"pal": Fx.Nv.PAL_SAFE, "hold": 0.1, "kind": 1})))
	_u["safe"] = safe
	_at(ULT_WARN - 1.9, func() -> void:
		rage_goal = 1.0
		_u["grow"] = 1.0
		director.call("dim_to", 0.85)
		Sfx.play("horn", 2.0, 0.6)
		_live(Fx.Nv.gather(director.call("rift_pupil", e), 230.0, 1.9, Fx.ICE, false)))
	_at(ULT_WARN, func() -> void: _ult_fire(i, src, e))


func _ult_fire(i: int, src: Vector3, e: int) -> void:
	_u["grow"] = -1.0
	var pc := player.center()
	var bl := _blocked(src, pc)
	var lit := bl.is_empty()
	var end: Vector3 = pc if lit else bl[1]
	Combat.hitstop(0.1, 0.0)
	Sfx.play("ult", 5.0, 0.55)
	Sfx.play("thunder", 4.0, 0.5)
	Sfx.play("fist_boom", 4.0, 0.4)
	_shake(1.0, 10.0)
	director.call("rift_fire", e)
	var pu: Vector3 = director.call("rift_pupil", e)        # 看到的光从瞳孔出来；挡不挡得住按 src 算
	Fx.ray(func() -> Vector3: return pu, func() -> Vector3: return end, 4.6, 1.2, {"mouth": 5.5})
	if lit:
		Fx.blast(_ground(end), 12.0)
		_hit("ult%d" % i, {"dmg": 44.0, "heavy": true, "kb": 40.0, "launch": "fwd", "brk": true, "dir": (_flat(pc - src) + Vector3.UP * 0.5).normalized()}, pc - (pc - src).normalized() * 6.0)
	else:
		# 光撞在挡着你的那块晶上，从两边劈开
		Sfx.play("clash", 4.0, 0.6)
		var dn := (end - src).normalized()
		var sd := dn.cross(Vector3.UP).normalized()
		for k: float in [-1.0, 1.0]:
			var a := end + sd * k * 3.0
			var b := end + (dn + sd * k * 0.55).normalized() * 130.0
			Fx.ray(func() -> Vector3: return a, func() -> Vector3: return b, 2.6, 1.1, {"slim": true, "mouth": 0.0})
		_live(Fx.Nv.run(1.1, func(_nd: Node3D, _t2: float, _dt: float) -> void: Fx.sear(end, -dn, 3.4)))
	# 满场都在被照：别的眼也往别处各打一束
	for k2 in (2 if mobile else 5):
		var q: Vector3 = (_u["c"] as Vector3) + Vector3(randf_range(-60.0, 60.0), 0.0, randf_range(-60.0, 60.0))
		if _hd(q, pc) > 16.0:
			q.y = 0.0
			_at(0.1 + 0.12 * float(k2), func() -> void:
				var e2 := (e + 1 + k2) % Rift.EYES.size()
				var p3: Vector3 = director.call("rift_pupil", e2)
				director.call("rift_fire", e2)
				Fx.ray(func() -> Vector3: return p3, func() -> Vector3: return q, 3.0, 0.8, {"slim": true, "mouth": 0.0})
				Fx.splash(Vector3(q.x, 0.2, q.z), 9.0))
	_at(1.3, func() -> void:
		rage_goal = 0.4
		director.call("dim_to", 0.5))


## 第三次：脚底下的虚空里浮上来一只眼，从下往上看；脚底下有桥块就没事
func _ult_sea() -> void:
	var c: Vector3 = _u["c"]
	(director.get("hud") as Node).call("part", "ult2")
	_unnail_all()
	director.call("rift_sea", Vector3(c.x, 1.2, c.z), ULT_WARN)
	fly_to(c + Vector3.UP * 44.0, 46.0, 40.0)
	Sfx.play("quake", 4.0, 0.4)
	# 亮着的桥块 = 安全
	for id: int in (_u["keep"] as Array):
		if int((deck().get("cells") as Array)[id]["st"]) == 0:
			_live(Fx.Nv.sigil((deck().call("cell_pos", id) as Vector3) + Vector3.UP * 0.2, 3.4, ULT_WARN, {"pal": Fx.Nv.PAL_SAFE, "hold": 0.1, "kind": 1}))
	_at(ULT_WARN - 1.9, func() -> void:
		rage_goal = 1.0
		_u["grow"] = 1.0
		director.call("dim_to", 0.8)
		Sfx.play("horn", 2.0, 0.5)
		_live(Fx.Nv.gather(Vector3(c.x, 4.0, c.z), 90.0, 1.9, Fx.ICE, false)))
	_at(ULT_WARN, func() -> void:
		_u["grow"] = -1.0
		Combat.hitstop(0.1, 0.0)
		Sfx.play("ult", 5.0, 0.5)
		Sfx.play("thunder", 4.0, 0.45)
		_shake(1.0, 10.0)
		director.call("rift_fire", -1)
		var src := Vector3(c.x, 2.0, c.z)
		Fx.ray(func() -> Vector3: return src, func() -> Vector3: return src + Vector3.UP * 420.0, 11.0, 1.3, {"mouth": 5.0})
		for k in (4 if mobile else 9):
			var a := TAU * float(k) / 9.0 + randf() * 0.4
			var q := src + Vector3(cos(a), 0.0, sin(a)) * randf_range(22.0, 62.0)
			_at(0.05 * float(k), func() -> void:
				Fx.ray(func() -> Vector3: return q, func() -> Vector3: return q + Vector3.UP * 300.0, 3.0, 0.9, {"slim": true, "mouth": 0.0})
				Fx.splash(q, 8.0))
		var pp := player.global_position
		var fy := _flr(pp + Vector3.UP * 0.5)
		if fy < 25.0:
			_hit("ult2", {"dmg": 44.0, "heavy": true, "kb": 34.0, "launch": "up", "brk": true}, pp + Vector3.DOWN * 4.0)
		else:
			var gp := Vector3(pp.x, fy - 2.5, pp.z)
			_live(Fx.Nv.run(1.0, func(_nd: Node3D, _t2: float, _dt: float) -> void: Fx.sear(gp, Vector3.DOWN, 3.2))))


func _ult_end(_cleared: bool) -> void:
	if state != S.ULT:
		return
	ult_left = -1.0
	_u.erase("grow")
	ult_state.emit(false)
	director.call("rift_sea_shut")
	_calm()
	follow_pitch = 0.55
	look_pt = Vector3.INF
	for k: String in KEYS:
		if sh_alive(k):
			(parts["sh_" + k] as BkPart).set_foe(true)
	_unnail_all()
	_down(8.0)


# ====================================================================
# 挨打 / 破绽 / 转阶段 / 倒下
# ====================================================================

func _dmg_k() -> float:
	if _shut:
		return 0.3
	match state:
		S.DOWN:
			return 1.6
		S.ULT:
			return 0.5
		S.ATTACK:
			return 1.2 if _rage > 0.6 else 1.0
	return 1.0


func _break_part(p: BkPart) -> void:
	if not puppet:
		net_event.emit("pb", [str(p.name)])
	p.broken = true
	p.set_foe(false)
	var k := p.part.substr(3)
	var c := p.global_position
	sh[k]["broken"] = true
	sh[k]["free"] = false
	sh[k]["hk"] = 1.0
	_unbox(k)
	_nail.erase(k)
	Fx.Nv.explosion(c, 7.0, false, {"smoke": false})
	Fx.Nv.shards(c, 10 if mobile else 22, 26.0, 1.1, 1.0, Fx.ICE)
	Fx.Nv.glints(c, 7.0, 8, 2.0, 0.6, Fx.ICE)
	Vf.space_ring(c, 11.0, col_main, 0.45, 0.06)
	Sfx.play("shatter", 4.0, 0.7)
	Sfx.play("ice_shatter", 2.0, 0.7)
	_cam(c, 0.5)
	Combat.hitstop(0.12, 0.0)
	part_broken.emit(p.part)
	_broken_n += 1
	# 一阶段里敲掉四块：护不住了，晃神
	if not puppet and _broken_n == 4 and state != S.ULT and state != S.DOWN and state != S.SHIFT:
		_at(0.1, func() -> void: _down(6.0))


## 破绽：歪着往下坠、悬在桥边够得着的高度，晶全垂着
func _down(sec: float) -> void:
	_cancel()
	_reset_moves()
	_downs += 1
	state = S.DOWN
	down_left = sec
	open_goal = 0.75
	look_k = 0.15
	roll_goal = 0.28 * _side
	pitch_goal = -0.18
	halo_open = 0.06
	_play(A_HURT, 1.0, 0.1)
	Sfx.play("guard_break", 2.0, 0.6)
	downed.emit(sec)
	var p := _duel_pt(22.0, 12.0, 29.0)          # 歪在栏杆上
	fly_to(p, 30.0, 30.0)
	f_bob = 0.5
	for i in int(sec / 1.67):
		_at(1.6 + 1.67 * float(i), func() -> void:
			if state == S.DOWN:
				_play(A_HURT, 0.55, 0.3))
	_at(sec, func() -> void:
		look_k = 1.0
		roll_goal = 0.0
		pitch_goal = 0.0
		open_goal = 1.0
		halo_open = 0.35
		state = S.IDLE
		_gap = 0.7
		_loop_play(A_IDLE, 1.0, 0.3)
		Vf.space_ring(eye(), 22.0, col_main, 0.5, 0.05))


## 打断一招时把它改过的东西都放回去
func _reset_moves() -> void:
	_shut = false
	_queue = ""
	_trk = Callable()
	_trk_done = Callable()
	look_pt = Vector3.INF
	look_k = 1.0
	follow_pitch = 0.55
	pitch_goal = 0.0
	roll_goal = 0.0
	open_goal = 1.0
	_fakes.clear()
	_nail.clear()
	sh_home_all(1.0)
	_calm()


func _shift(to: int) -> void:
	if not puppet:
		net_event.emit("ph", [to])
	_cancel()
	_reset_moves()
	state = S.SHIFT
	phase = to
	_broken_n = 0
	phase_changed.emit(to)
	Combat.hitstop(0.14, 0.0)
	Combat.slowmo(0.3, 0.35, 0.4)
	Sfx.play(snd_roar, 3.0, 0.75)
	_loop_play(A_SPREAD, 0.9)
	halo_open = 1.0
	rage_goal = 1.0
	glow_goal = 1.0
	for i in 3:
		_at(0.25 * float(i), func() -> void:
			Vf.space_ring(eye(), 26.0 + 14.0 * float(i), col_main, 0.7, 0.07)
			_shake(0.4))
	_at(0.8, sh_regrow)
	if to == 1:
		_shift_split()
	else:
		_at(1.5, func() -> void:
			rage_goal = 0.3
			attack("ult"))
		if puppet:
			_at(3.0, func() -> void:
				if state == S.SHIFT:
					state = S.IDLE)


## 进二阶：升到断口上空，一道光把断口南边的桥面横着切断 —— 桥第一次塌给你看
func _shift_split() -> void:
	var dk := deck()
	var q: Vector2 = dk.call("su", tgt_pos())
	var s_cut := 1416.0 if q.x < 1408.0 else 1356.0
	if absf(q.x - s_cut) < 14.0:
		s_cut += 22.0 * (1.0 if s_cut > 1386.0 else -1.0)
	var c: Vector3 = dk.call("at", s_cut, 0.0)
	var up: Vector3 = dk.call("at", 1386.0, -30.0, 26.0)
	fly_to(up, 40.0, 36.0)
	look_pt = dk.call("at", s_cut, -22.0)
	director.call("cine_shift", c)
	_at(0.9, func() -> void: _charge(1.5, 13.0, 0.85))
	_at(2.4, func() -> void:
		_release()
		var st := {"p": dk.call("at", s_cut, -24.0), "n": 0}
		_live(Fx.ray(muzzle, func() -> Vector3: return st["p"], 2.8, 1.35))
		_live(Fx.Nv.run(1.1, func(_nd: Node3D, t: float, dt: float) -> void:
			var p: Vector3 = dk.call("at", s_cut, lerpf(-24.0, 24.0, t / 1.1))
			st["p"] = p
			look_pt = p
			Fx.sear(p, (muzzle() - p).normalized(), 2.6)
			_shake(dt * 3.0)
			var id := _floor_under(p)
			if id >= 0:
				var m: Vector2 = (dk.get("cells") as Array)[id]["mid"]
				_crack(dk.call("cells_in", float(dk.get("s0")) + m.x, m.y, 8.0), 0.7, 5.0, true)
			_ray_hit("split", muzzle(), p, 2.8, 24.0))))
	# 桥断了，天跟着裂：一道长缝，里面睁开一只眼
	_at(4.5, func() -> void:
		look_pt = Vector3.INF
		_calm()
		director.call("rift_open")
		director.call("dim_to", 0.45)
		Sfx.play("thunder", 5.0, 0.4)
		Sfx.play("rock_break", 4.0, 0.32)
		_shake(0.8, 5.0))
	_at(5.3, func() -> void:                  # 撕到头，张开
		Sfx.play("slam", 5.0, 0.32)
		Sfx.play("quake", 3.0, 0.4)
		_shake(1.0, 5.0))
	_at(5.9, func() -> void:
		director.call("rift_wake")
		Sfx.play(snd_roar, 5.0, 0.42))
	_at(6.5, func() -> void: Sfx.play("whoosh_fist", 2.0, 0.4))       # 左
	_at(7.3, func() -> void: Sfx.play("whoosh_fist", 2.0, 0.34))      # 右
	_at(8.4, func() -> void:                  # 看到你了
		Sfx.play("horn", 3.0, 0.45)
		_shake(0.5, 5.0))
	_at(8.7, func() -> void:
		_calm()
		state = S.IDLE
		_gap = 0.8
		_queue = "sky"
		_loop_play(A_IDLE, 1.0, 0.3))


func _die() -> void:
	if not puppet:
		net_event.emit("die", [])
	_cancel()
	_reset_moves()
	state = S.DYING
	hp = 0.0
	for p: BkPart in parts.values():
		p.set_foe(false)
	Combat.hitstop(0.28, 0.0)
	Combat.slowmo(0.2, 0.6, 0.7)
	Sfx.play(snd_roar, 3.0, 0.6)
	director.call("cine_die")
	open_goal = 1.0
	rage_goal = 1.0
	glow_goal = 1.0
	halo_open = 1.0
	look_k = 0.2
	f_bob = 0.2
	fly_to(global_position + Vector3.UP * 8.0, 8.0, 8.0)
	_play(A_DIE, 0.55, 0.1)
	# 光从眼里漏出来，一道接一道往四面八方刺
	for i in 8:
		_at(0.5 + 0.26 * float(i), func() -> void:
			var d := Fx.Nv.rand_dir()
			d.y = absf(d.y) * 0.8 + 0.1 if i % 2 == 0 else d.y
			var a := eye()
			Fx.ray(eye, func() -> Vector3: return eye() + d.normalized() * 150.0, 0.8 + 0.12 * float(i), 2.9 - 0.26 * float(i), {"slim": true, "mouth": 0.0})
			Fx.Nv.shards(a, 8, 24.0, 1.0, 1.0, Fx.ICE)
			Sfx.play("ice_shatter", 2.0, 0.6 + 0.08 * float(i))
			_shake(0.35, -1.0))
	_at(2.5, func() -> void:
		# 往里一塌
		halo_goal = 0.0
		_live(Fx.orb(eye, 30.0, 0.9))
		Sfx.play("warp", 3.0, 0.5))
	_at(3.4, func() -> void:
		_on_shatter(eye())
		died.emit())
	_at(4.2, func() -> void:
		state = S.DEAD
		set_physics_process(false))


func _on_shatter(c: Vector3) -> void:
	if not Vf.glitch_death(_m, {"big": true, "dur": 1.2}):
		Fx.Nv.shards(c, 40, 40.0, 1.6, 1.0, Fx.ICE)
	_m.visible = false
	Fx.Nv.explosion(c, 11.0, false, {"smoke": false})
	Fx.Nv.ring(c, 8.0, 70.0, 0.9, 4.0)
	Fx.Nv.sparks(c, 60, 60.0, 0.9, Vector3.ZERO, 3.2, 1.2, -14.0, Fx.ICE)
	Fx.Nv.shards(c, 24 if mobile else 60, 46.0, 1.5, 1.0, Fx.ICE)
	Vf.space_ring(c, 60.0, Color(0.8, 0.9, 1.0), 1.0, 0.08)
	ComicSfx.pop(c + Vector3.UP * 4.0, "DEFEAT!", {"size": 2.2, "tilt": -0.06})
	Sfx.play(snd_die, 4.0)
	Sfx.play("shatter", 5.0, 0.5)
	_shake(1.0, 9.0)


func _cancel() -> void:
	super()
	_beam_on = false
	for k: String in _nail:
		_unbox(k)


func _tick_attack(_dt: float) -> void:
	_tick_nails()


## 钉着的碎晶：到点收回；脚下的桥塌了跟着收回
func _tick_nails() -> void:
	for k: String in _nail.keys():
		var p: Vector3 = sh[k]["p"]
		if _t > float(_nail[k]["until"]) or _flr(Vector3(p.x + 4.5, float(_nail[k]["y"]) + 1.0, p.z)) < float(_nail[k]["y"]) - 6.0 \
				and _flr(Vector3(p.x - 4.5, float(_nail[k]["y"]) + 1.0, p.z)) < float(_nail[k]["y"]) - 6.0:
			_nail.erase(k)
			sh_home(k, 1.0)


func _process(delta: float) -> void:
	super(delta)
	if state == S.IDLE and not _nail.is_empty():
		_tick_nails()


# ====================================================================
# 登场
# ====================================================================

## 从断口下面的海里升上来；碎晶先散在外面转，最后一块块扣回晶框。track 走完导演收镜头
var _rising := false              # 登场飞出来的那一段还在演（中途加入会直接掐掉，别让它再改大小）


func rise(at: Vector3) -> void:
	_rising = true
	home = Vector3(at.x, 0.0, at.z)
	_side = -1.0
	visible = true
	set_physics_process(true)
	state = S.RISE
	phase = 0
	ult_done = false
	open_goal = 0.0
	_open = 0.0
	halo_goal = 0.0
	halo_open = 0.1
	_loop_play(A_IDLE, 1.0)
	# 从天上那道裂口里出来：先是深处一团剪影，一边飞近一边长大，最后悬到桥外侧
	var lo: Vector3 = director.call("gate_at") if director != null and director.has_method("gate_at") else at + Vector3.UP * 60.0
	var mid := lo.lerp(at, 0.45) + Vector3.UP * 16.0
	global_position = lo
	grow = 0.12
	_dimk = 1.0
	dim_goal = 1.0
	_yaw_goal = atan2(-(tgt_pos() - at).x, -(tgt_pos() - at).z)
	_yaw = _yaw_goal
	fly_track(func(u: float) -> Vector3: return lo.lerp(mid, u).lerp(mid.lerp(at, u), u), 2.3, 1)
	_at(0.75, func() -> void: dim_goal = 0.0)
	# 碎晶在外面绕着它，两只手碎成的晶块飞到了就一块块扣回去
	for k: String in KEYS:
		sh_free(k)
	_live(Fx.Nv.run(3.4, func(_nd: Node3D, t: float, dt: float) -> void:
		if not _rising:
			return
		grow = lerpf(0.12, 1.0, 1.0 - pow(1.0 - clampf(t / 1.25, 0.0, 1.0), 2.6))
		for i in KEYS.size():
			var k := KEYS[i]
			if not bool(sh[k]["free"]):
				continue
			var an := TAU * float(i) / 7.0 + t * 2.1
			var rr := lerpf(46.0, 30.0, clampf(t / 2.4, 0.0, 1.0)) * grow
			sh[k]["p"] = global_position + Vector3(cos(an) * rr, (sin(t * 1.3 + float(i)) * 8.0 - 2.0) * grow, sin(an) * rr)
			sh[k]["q"] = (Quaternion(Vector3(0.3, 1.0, 0.2).normalized(), dt * 2.4) * (sh[k]["q"] as Quaternion)).normalized()
			sh[k]["sc"] = grow
			if t > 1.55 + 0.11 * float(i):
				sh_home(k, 0.3)
				_at(0.28, func() -> void:
					Sfx.play("clash", -1.0, 0.6 + 0.05 * float(i))
					Fx.Nv.glints(sh_pos(k), 3.0, 4, 1.8, 0.4, Fx.ICE)
					_shake(0.16))))


## 睁眼（登场演出调）
func wake() -> void:
	open_goal = 1.0
	halo_goal = 1.0
	halo_open = 1.0
	rage_goal = 1.0
	_play(A_BULGE, 0.8)
	Sfx.play(snd_roar, 4.0, 0.7)
	Sfx.play("horn", 2.0, 0.5)
	Fx.Nv.flare(muzzle(), 24.0, 0.5, {"rays": 0.5, "spikes": 1.0, "spike_n": 8.0, "streak": 2.4, "ring": 0.6, "power": 0.45})
	for i in 3:
		_at(0.16 * float(i), func() -> void: Vf.space_ring(eye(), 30.0 + 20.0 * float(i), col_main, 0.8, 0.07))
	_shake(0.9, 5.0)
	_at(1.6, func() -> void:
		rage_goal = 0.0
		halo_open = 0.35
		_loop_play(A_IDLE, 1.0, 0.3))


func finish_rise() -> void:
	_cancel()
	_rising = false
	grow = 1.0
	dim_goal = 0.0
	_dimk = 0.0
	_trk = Callable()
	open_goal = 1.0
	halo_goal = 1.0
	halo_open = 0.35
	sh_home_all(0.1)
	global_position = Vector3(home.x, _duel_pt().y, home.z)
	f_goal = global_position
	_loop_play(A_IDLE, 1.0, 0.1)


func _tick_rise(_dt: float) -> void:
	pass


# ====================================================================
# HUD
# ====================================================================

func hud_info() -> Dictionary:
	var d := super()
	if state == S.ULT:
		var i := int(_u.get("i", -1))
		d["counter"] = "桥要塌了" if i < 0 else ("找碎晶的影子" if i < 2 else "站到桥块上")
	return d


func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"phase":
			return [phase_names[clampi(int(arg), 0, 2)], col_main if int(arg) < 2 else Color(1.0, 0.3, 0.35), ["", "它会切开桥面", "整座桥都在它眼里"][clampi(int(arg), 0, 2)], ""]
		"part":
			match str(arg):
				"shut":
					return ["闭目", Color(0.7, 0.6, 1.0), "停手，等它睁眼", "静"]
				"ult0", "ult1":
					return ["万目凝视", Color(1.0, 0.35, 0.35), "哪只眼扑过来，就背着它躲到碎晶后面", "躲"]
				"ult2":
					return ["渊底之目", Color(1.0, 0.35, 0.35), "它在你脚底下往上看，站到桥块上", "上"]
			return ["护瞳晶 · 碎", Color(0.75, 0.85, 1.0), "", ""]
		"ult":
			return ["万目", Color(1.0, 0.3, 0.35), "", "劫"]
		"down":
			return ["破绽", Color(0.75, 1.0, 0.3), "伤害提升", "破"]
		"lost":
			return ["败退", col_main, "", ""]
	return super(ev, arg)

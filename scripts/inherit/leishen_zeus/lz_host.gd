extends RefCounted
## 雷神宙斯 ·「千矛」矛阵（2026-12-15，DESIGN_v3_ranged.md 第九节）：招与招之间的联动都走这里。
## 打出去的雷矢不再一碰就没：打中人的穿过去、插在他身边的地上；落矢插在落点。场上最多 IDS.HX_MAX 支，留 IDS.HX_LIFE 秒，矛与矛之间一直拉着电。
## 后面的招拿它们做文章：
##   共振 resonate（普攻第五段 / 蓄力飞矛落地）：一支接一支炸一圈，矛还在
##   导电 conduct（天雷阵的每一道雷）：就近的矛跟着放电
##   归矛 recall（雷遁 · 散华）：全部拔起、悬在半空转头、依次追射目标
##   升天 ascend（万矛 · 神罚）：全部化光冲上天，喂给巨矛
## 人背后的矛轮 = 攒了多少支（一支矛亮 = 场上两支）；攒满了转得快、往外窜电。
## 本机的由 lz_m1r 持有并逐帧 tick；远端的矛阵是同一套摆法（static remote_*），位置从命中 / 落点的画面号推出来，不另发包。
## 判定全走 kit.hit，只画的部分不碰数值。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Nvc := preload("res://scripts/nova_fx/nvc.gd")
const G := preload("res://scripts/inherit/leishen_zeus/lz_grand.gd")

enum { STUCK, LIFT, RISE, FADE }
const LEN := 2.5                 # 插着的矛多长
const DEPTH := 0.5               # 扎进地里多深
const AIR_H := 5.0               # 命中点离地超过这么高：矛悬在半空（不落到地上）
const LIFT_T := 0.34             # 拔起来悬到位用多久
const WHEEL_N := 8

var kit: Variant = null
var player: Variant = null
var shots: Variant = null
var stat := {"stick": 0, "res": 0, "res_hit": 0, "cond": 0, "cond_hit": 0, "recall": 0, "rise": 0}

var _f: Array = []               # 场上的矛（entry 见 _entry）
var _jobs: Array = []            # {t, fn}
var _arc_t := 0.0
var _floor_i := 0
var _wheel: Array = []
var _wheel_a := 0.0
var _wheel_k := 0.0              # 矛轮亮了几支（平滑）
var _wheel_hide := 0.0
var _full := false


func _init(k: Variant = null, p: Variant = null, s: Variant = null) -> void:
	kit = k
	player = p
	shots = s


func begin() -> void:
	clear()
	for k: String in stat:
		stat[k] = 0


func clear() -> void:
	for e: Dictionary in _f:
		G.sp_free(int(e["h"]))
	_f.clear()
	_jobs.clear()
	for h: int in _wheel:
		G.sp_free(h)
	_wheel.clear()
	_wheel_k = 0.0
	_wheel_hide = 0.0
	_full = false


# ================================================================ 一支矛的摆法（本机 / 远端共用）

static func _rnd(p: Vector3, s: float) -> float:
	var q := (p * 4.0).round()
	return fposmod(sin(q.x * 12.9898 + q.y * 78.233 + q.z * 37.719 + s * 4.7) * 43758.5453, 1.0)


## 命中点 → 矛插在哪：穿过去、落在他身后 / 身边一圈。fy = 地面高度。返回 [矛尖, 朝向]
static func hit_slot(p: Vector3, d: Vector3, fy: float) -> Array:
	var f := Vector3(d.x, 0.0, d.z)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	var ang := _rnd(p, 1.0) * TAU
	var rad := 1.3 + 2.6 * _rnd(p, 2.0)
	var off := f * 1.3 + Vector3(cos(ang), 0.0, sin(ang)) * rad
	var lean := (Vector3.DOWN + f * (0.25 + 0.3 * _rnd(p, 3.0)) + f.cross(Vector3.UP) * (_rnd(p, 4.0) - 0.5) * 0.7).normalized()
	if p.y - fy > AIR_H:
		var hp := p + off * 1.2 + Vector3.UP * (_rnd(p, 5.0) * 2.4 - 1.0)
		return [hp, (p - hp + Vector3.DOWN * 0.4).normalized()]      # 悬在他周围，矛尖对着他
	return [Vector3(p.x + off.x, fy - DEPTH, p.z + off.z), lean]


static func land_slot(p: Vector3, d: Vector3) -> Array:
	var f := Vector3(d.x, 0.0, d.z).limit_length(0.5)
	var lean := (Vector3.DOWN + f + Vector3(_rnd(p, 6.0) - 0.5, 0.0, _rnd(p, 7.0) - 0.5) * 0.5).normalized()
	return [p + Vector3.DOWN * DEPTH, lean]


static func _entry(slot: Array, aw: bool, life: float) -> Dictionary:
	return {"h": G.sp_new(), "tip": slot[0], "dir": slot[1], "t": 0.0, "life": life, "aw": aw, "st": STUCK, "glow": 1.8, "st_t": 0.0,
			"wait": 0.0, "to": Vector3.ZERO, "from": slot[0], "dir0": slot[1], "aim": Vector3.ZERO}


static func _top(e: Dictionary) -> Vector3:
	return (e["tip"] as Vector3) - (e["dir"] as Vector3) * LEN * 0.94


## 摆一帧。返回 true = 这支演完了（调用方收）
static func _step(e: Dictionary, dt: float) -> bool:
	e["t"] = float(e["t"]) + dt
	e["st_t"] = float(e["st_t"]) + dt
	var t := float(e["t"])
	var s := float(e["st_t"])
	e["glow"] = lerpf(float(e["glow"]), 0.42, clampf(dt * 5.0, 0.0, 1.0))
	var h := int(e["h"])
	var tip: Vector3 = e["tip"]
	var dir: Vector3 = e["dir"]
	var aw := bool(e["aw"])
	match int(e["st"]):
		STUCK:
			if t >= float(e["life"]):
				e["st"] = FADE
				e["st_t"] = 0.0
			# 扎进去那一下还在颤
			var q := sin(t * 62.0) * exp(-t * 9.0) * 0.12
			var wob := dir.rotated(dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized(), q)
			G.sp_put(h, tip - dir * maxf(0.06 - t, 0.0) * 40.0, wob, LEN, 1.0, float(e["glow"]) + 0.1 * sin(t * 4.0 + float(h)), aw)
		LIFT:
			var w := s - float(e["wait"])
			if w <= 0.0:
				# 还没轮到：原地抖
				G.sp_put(h, tip + Vector3(randf_range(-0.03, 0.03), 0.0, randf_range(-0.03, 0.03)), dir, LEN, 1.0, 0.9, aw)
				return false
			var k := clampf(w / LIFT_T, 0.0, 1.0)
			var ek := 1.0 - pow(1.0 - k, 3.0)
			var to: Vector3 = e["to"]
			var p := (e["from"] as Vector3).lerp(to, ek)
			var want: Vector3 = (e["aim"] as Vector3) - p
			want = want.normalized() if want.length_squared() > 0.01 else dir
			var d0: Vector3 = e["dir0"]
			var axis := d0.cross(want)
			axis = axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT
			var d := d0.rotated(axis, (d0.angle_to(want) + TAU) * ek)
			e["tip"] = p + d * LEN * 0.5 * ek
			e["dir"] = d
			G.sp_put(h, e["tip"], d, LEN, 1.0, 0.7 + 0.8 * k, aw, 1.0, w * 9.0)
			return s >= float(e["life"])
		RISE:
			var w2 := s - float(e["wait"])
			if w2 <= 0.0:
				G.sp_put(h, tip, dir, LEN, 1.0, 1.1, aw)
				return false
			var k2 := clampf(w2 / 0.42, 0.0, 1.0)
			var to2: Vector3 = e["to"]
			var f2: Vector3 = e["from"]
			var p2 := f2.lerp(to2, k2 * k2)
			var side := (to2 - f2).cross(Vector3.UP)
			if side.length_squared() > 0.01:
				p2 += side.normalized().rotated((to2 - f2).normalized(), float(h) * 1.3) * sin(PI * k2) * 2.4
			var d2 := (p2 - (e["tip"] as Vector3))
			d2 = d2.normalized() if d2.length_squared() > 0.0001 else Vector3.UP
			e["tip"] = p2
			e["dir"] = d2
			G.sp_put(h, p2, d2, LEN * (1.0 + 0.8 * k2), 1.0, 1.5, aw)
			return k2 >= 1.0
		FADE:
			var k3 := clampf(s / 0.4, 0.0, 1.0)
			G.sp_put(h, tip, dir, LEN, 1.0 - k3, 0.9, aw)
			return k3 >= 1.0
	return false


static func _land_fx(slot: Array, aw: bool, air: bool) -> void:
	var tip: Vector3 = slot[0]
	if air:
		G.bloom(tip, 1.2, 0.3, aw, false, {"core": 0.6})
		return
	var gp := tip + Vector3.UP * DEPTH
	G.bloom(gp, 2.3, 0.42, aw, true, {"lobes": 7.0})
	G.sparks(gp + Vector3.UP * 0.2, 5, 11.0, Vector3.UP, 1.2, 0.07)


# ================================================================ 插矛

func count() -> int:
	var n := 0
	for e: Dictionary in _f:
		if int(e["st"]) == STUCK:
			n += 1
	return n


func list() -> Array:
	var out: Array = []
	for e: Dictionary in _f:
		if int(e["st"]) == STUCK:
			out.append(e)
	return out


func _stick(slot: Array, aw: bool, air: bool) -> void:
	var st := list()
	if st.size() >= IDS.HX_MAX:
		var old: Dictionary = st[0]
		old["st"] = FADE
		old["st_t"] = 0.0
	_f.append(_entry(slot, aw, IDS.HX_LIFE))
	stat["stick"] = int(stat["stick"]) + 1
	_land_fx(slot, aw, air)


## 雷矢的去处（lz_shots 每次命中 / 落地都报一声）。kind："hit" 打中人 / "land" 落到地上（p = 那一点）
func on_shot(kind: String, p: Vector3, d: Vector3, tag: String, aw: bool) -> void:
	if tag == "recall":
		return
	var fy := float(kit.floor_y(p))
	if kind == "hit":
		_stick(hit_slot(p, d, fy), aw, p.y - fy > AIR_H)
	elif p.y - fy < 1.3:
		_stick(land_slot(Vector3(p.x, fy, p.z), d), aw, false)


# ================================================================ 联动

func _later(t: float, fn: Callable) -> void:
	_jobs.append({"t": t, "fn": fn})


## 以 gp 为心的小范围判定（caps = 这一轮每人最多几下）。返回打中几个
func _zap(gp: Vector3, r: float, key: String, caps: Dictionary, cap: int) -> int:
	var got := 0
	for e: Variant in kit.seg_targets(gp, gp + Vector3.UP * 2.0, r):
		if not IDS.ok(e):
			continue
		var id := int((e as Object).get_instance_id())
		if int(caps.get(id, 0)) >= cap:
			continue
		if int(kit.hit(e, (IDS.RHIT[key] as Dictionary).duplicate())) >= 0:
			caps[id] = int(caps.get(id, 0)) + 1
			got += 1
	return got


static func _pulse_fx(p: Vector3, r: float, aw: bool, next: Vector3) -> void:
	G.sigil(p + Vector3.UP * 0.12, Vector3.UP, r * 2.2, 0.55, aw, {"open": 0.12, "thin": 1.5, "veil": 0.1, "power": 1.2})
	G.bloom(p + Vector3.UP * 0.9, r * 2.0, 0.4, aw, false, {"fan": Vector3.UP * 0.5})
	G.beam(p, p + Vector3.UP * 7.0, 0.3, 0.3, aw, 0.05)
	if next.is_finite():
		G.arc(p + Vector3.UP * 1.6, next + Vector3.UP * 1.6, 0.26, aw, {"lw": 0.05})


## 共振：c 周围 r 米内的矛由近到远一支接一支炸一圈。矛不消耗，寿命续满。返回几支
func resonate(c: Vector3, r: float, aw: bool) -> int:
	var st := list()
	st = st.filter(func(e: Dictionary) -> bool: return (e["tip"] as Vector3).distance_to(c) <= r)
	if st.is_empty():
		return 0
	st.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["tip"] as Vector3).distance_squared_to(c) < (b["tip"] as Vector3).distance_squared_to(c))
	var caps := {}
	var n := mini(st.size(), IDS.HX_RES_MAX)
	for i in n:
		var e: Dictionary = st[i]
		e["life"] = float(e["t"]) + IDS.HX_LIFE
		var nx: Vector3 = (st[i + 1] as Dictionary)["tip"] if i + 1 < n else Vector3.INF
		_later(IDS.HX_RES_LEAD + IDS.HX_RES_GAP * float(i), func() -> void:
			e["glow"] = 2.2
			var gp := (e["tip"] as Vector3) + Vector3.UP * DEPTH
			_pulse_fx(gp, IDS.HX_RES_R, aw, nx + Vector3.UP * DEPTH if nx.is_finite() else nx)
			stat["res_hit"] = int(stat["res_hit"]) + _zap(gp, IDS.HX_RES_R, "hx_res", caps, IDS.HX_RES_CAP)
			Sfx.play("thunder", -15.0, 1.7 + 0.05 * float(i)))
	stat["res"] = int(stat["res"]) + n
	kit.fx_send(IDS.FX_SPARE1, c, Vector3.UP, IDS.roll(IDS.HXF_RES, int(r), aw))
	return n


## 导电：一道雷劈在 p，离它最近的 n 支矛跟着放电（电从落点窜过去）
func conduct(p: Vector3, n: int, caps: Dictionary, aw: bool) -> int:
	var st := list()
	st = st.filter(func(e: Dictionary) -> bool: return (e["tip"] as Vector3).distance_to(p) <= IDS.HX_COND_RANGE)
	if st.is_empty():
		return 0
	st.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["glow"]) + (a["tip"] as Vector3).distance_to(p) * 0.1 < float(b["glow"]) + (b["tip"] as Vector3).distance_to(p) * 0.1)
	var got := 0
	for i in mini(n, st.size()):
		var e: Dictionary = st[i]
		e["glow"] = 2.0
		var gp := (e["tip"] as Vector3) + Vector3.UP * DEPTH
		G.arc(p + Vector3.UP * 0.6, _top(e), 0.24, aw, {"lw": 0.055})
		G.bloom(gp + Vector3.UP * 1.4, IDS.HX_RES_R * 1.5, 0.32, aw)
		got += _zap(gp, IDS.HX_RES_R, "hx_cond", caps, IDS.HX_COND_CAP)
		stat["cond"] = int(stat["cond"]) + 1
	stat["cond_hit"] = int(stat["cond_hit"]) + got
	return got


## 归矛：场上的矛全部拔起，悬在半空转头对准目标，依次追射；最后一支到了在他身上炸一圈。返回几支
func recall(tg: Variant, point: Vector3, aw: bool) -> int:
	var st := list()
	if st.is_empty():
		return 0
	var n := st.size()
	var key := str(shots.group("recall"))
	var tw: WeakRef = weakref(tg) if IDS.ok(tg) else null
	var real: bool = shots.real_near(tg)
	var aim: Vector3 = Proj.aim_of(tg) if IDS.ok(tg) else point
	var c := Vector3.ZERO
	for e: Dictionary in st:
		c += e["tip"]
	c /= float(n)
	var base := LIFT_T + IDS.HX_CALL_HANG
	for i in n:
		var e: Dictionary = st[i]
		var ang := TAU * float(i) / float(n)
		# 悬成一圈矛环：以目标上方为心，矛尖全朝里
		var ring := Vector3(cos(ang), 0.0, sin(ang)) * IDS.HX_CALL_R
		e["st"] = LIFT
		e["st_t"] = 0.0
		e["from"] = e["tip"]
		e["dir0"] = e["dir"]
		e["wait"] = 0.012 * float(i)
		e["to"] = aim + ring + Vector3.UP * (IDS.HX_CALL_UP + (0.7 if i % 2 == 0 else -0.5))
		e["aim"] = aim
		e["life"] = 9.0
		G.bloom((e["tip"] as Vector3) + Vector3.UP * DEPTH, 1.8, 0.3, aw, true)
		_later(base + IDS.HX_CALL_GAP * float(i), func() -> void:
			var t: Node3D = null
			if tw != null and IDS.ok(tw.get_ref()) and Proj.alive(tw.get_ref()):
				t = tw.get_ref() as Node3D
			var from: Vector3 = e["tip"]
			var ap := Proj.aim_of(t) if t != null else aim
			var d := ap - from
			e["gone"] = true
			shots.fire({"from": from, "dir": d.normalized() if d.length_squared() > 0.01 else Vector3.DOWN, "target": t, "speed": IDS.HX_CALL_SPD, "turn": IDS.RN_TURN_REAL if real else IDS.RN_TURN,
					"turn_max": IDS.RN_TURN_MAX_REAL if real else 0.0, "hit": "hx_call", "key": key, "cap": IDS.HX_CALL_CAP_REAL if real else IDS.HX_CALL_CAP, "tag": "recall", "aw": aw, "quiet": true})
			Sfx.play("swing", -9.0, 1.4 + 0.03 * float(i)))
	G.sigil(aim + Vector3.UP * (IDS.HX_CALL_UP + 1.6), Vector3.UP, IDS.HX_CALL_R * 2.3, base + IDS.HX_CALL_GAP * float(n) + 0.5, aw, {"open": 0.3, "spin": 4.0, "veil": 0.12})
	kit.fx_send(IDS.FX_SPARE1, aim, Vector3.UP, IDS.roll(IDS.HXF_CALL, n, aw))
	_later(base + IDS.HX_CALL_GAP * float(n) + 0.12, func() -> void:
		var t2: Node3D = null
		if tw != null and IDS.ok(tw.get_ref()) and Proj.alive(tw.get_ref()):
			t2 = tw.get_ref() as Node3D
		# 真人：收尾炸在拔矛那一刻定下的地方，走开就躲掉
		var p := Proj.aim_of(t2) if t2 != null and not real else aim
		_call_end(p, aw))
	stat["recall"] = int(stat["recall"]) + n
	Sfx.play("inh_leishen_zeus_sig", -5.0, 1.15)
	return n


func _call_end(p: Vector3, aw: bool) -> void:
	call_end_fx(p, aw)
	kit.fx_send(IDS.FX_SPARE1, p, Vector3.UP, IDS.roll(IDS.HXF_CALL_END, 0, aw))
	var got: Array = kit.area(p, IDS.HX_CALL_BURST_R, (IDS.RHIT["hx_burst"] as Dictionary).duplicate())
	if not got.is_empty():
		Combat.hitstop(0.07)
	if player.cam != null:
		player.cam.add_trauma(0.28)
		player.cam.fov_punch(2.5)


static func call_end_fx(p: Vector3, aw: bool) -> void:
	G.bloom(p, 10.5, 0.62, aw, false, {"lobes": 13.0})
	G.bloom(p, 6.5, 0.45, aw, false, {"lobes": 9.0, "pal": Nvc.PAL_WIND, "core": 0.0})
	G.beam(p + Vector3.UP * 24.0, p + Vector3.DOWN * 1.0, 1.3, 0.55, aw, 0.05)
	for i in Nvc.cnt(9):
		G.arc(p, p + Nvc.rand_dir() * randf_range(3.0, 5.5), 0.3, aw, {"lw": 0.05, "pin": 0.0})
	G.sparks(p, 26, 34.0)
	Sfx.play("fist_boom", -5.0, 1.1)
	Sfx.play("thunder", -6.0, 1.05)


## 升天：全部化光冲向 sky。返回几支（巨矛按这个数变大、加伤害）
func ascend(sky: Vector3, aw: bool) -> int:
	var st := list()
	for i in st.size():
		var e: Dictionary = st[i]
		e["st"] = RISE
		e["st_t"] = 0.0
		e["from"] = e["tip"]
		e["to"] = sky
		e["wait"] = 0.02 * float(i)
		var gp := (e["tip"] as Vector3) + Vector3.UP * DEPTH
		G.bloom(gp, 2.6, 0.36, aw, true)
		if i < 8:
			G.beam(gp, sky, 0.16, 0.5, aw, 0.36, 0.6)
	if not st.is_empty():
		kit.fx_send(IDS.FX_SPARE1, sky, Vector3.UP, IDS.roll(IDS.HXF_RISE, 0, aw))
		Sfx.play("elem_light_cast", -6.0, 1.2)
	stat["rise"] = int(stat["rise"]) + st.size()
	return st.size()


## 矛轮先藏 sec 秒（矛翼展开时不重着）
func wheel_hide(sec: float) -> void:
	_wheel_hide = maxf(_wheel_hide, sec)


# ================================================================ 每帧

func tick(cdt: float, rdt: float) -> void:
	var i := 0
	while i < _f.size():
		var e: Dictionary = _f[i]
		if bool(e.get("gone", false)) or _step(e, cdt):
			G.sp_free(int(e["h"]))
			_f.remove_at(i)
		else:
			i += 1
	if not _jobs.is_empty() and cdt > 0.0:
		var due: Array = []
		var j := 0
		while j < _jobs.size():
			var jb: Dictionary = _jobs[j]
			jb["t"] = float(jb["t"]) - cdt
			if float(jb["t"]) <= 0.0:
				due.append(jb["fn"])
				_jobs.remove_at(j)
			else:
				j += 1
		for fn: Callable in due:
			fn.call()
	var st := list()
	_arc_t = _net(st, _arc_t - cdt)
	# 地面被炸低了：矛跟着落下去（一帧查一支）
	if not st.is_empty():
		_floor_i = (_floor_i + 1) % st.size()
		var e2: Dictionary = st[_floor_i]
		var tp: Vector3 = e2["tip"]
		var fy := float(kit.floor_y(tp + Vector3.UP * 1.5))
		if tp.y > fy - DEPTH + 0.1 and tp.y < fy + AIR_H * 0.6:
			tp.y = fy - DEPTH
			e2["tip"] = tp
	_tick_wheel(st.size(), rdt)


## 矛与矛之间拉电：返回下一次还有多久
static func _net(st: Array, left: float) -> float:
	if left > 0.0 or st.size() < 2:
		return left if st.size() >= 2 else 0.0
	var a: Dictionary = st[randi() % st.size()]
	var best: Dictionary = {}
	var bd := 8.0
	for _i in 4:
		var b: Dictionary = st[randi() % st.size()]
		var d := (a["tip"] as Vector3).distance_to(b["tip"])
		if b != a and d < bd:
			bd = d
			best = b
	if not best.is_empty():
		G.arc(_top(a), _top(best), 0.22, bool(a["aw"]), {"lw": 0.026})
		a["glow"] = maxf(float(a["glow"]), 0.95)
		best["glow"] = maxf(float(best["glow"]), 0.95)
	return randf_range(0.07, 0.16) * (2.0 if G.lite() else 1.0)


func _tick_wheel(n: int, rdt: float) -> void:
	_wheel_hide = maxf(_wheel_hide - rdt, 0.0)
	var want := 0.0 if _wheel_hide > 0.0 else minf(ceilf(float(n) * 0.5), float(WHEEL_N))
	_wheel_k = move_toward(_wheel_k, want, rdt * 14.0)
	var full := n >= IDS.HX_FULL
	var aw := bool(kit.aw())
	var c: Vector3 = player.center()
	var f: Vector3 = player.air._fwd()
	f = Vector3(f.x, 0.0, f.z).normalized() if Vector3(f.x, 0.0, f.z).length_squared() > 0.001 else Vector3.FORWARD
	var hub := c - f * 0.75 + Vector3.UP * 0.55
	var right := f.cross(Vector3.UP).normalized()
	if full and not _full:
		G.bloom(hub, 4.2, 0.5, aw, false, {"core": 0.0, "lobes": 11.0})
		Sfx.play("elem_light_cast", -9.0, 1.4)
	_full = full
	_wheel_a += rdt * (2.6 if full else 0.7)
	while _wheel.size() < WHEEL_N and _wheel_k > float(_wheel.size()) + 0.01:
		var h := G.sp_new()
		if h < 0:
			break
		_wheel.append(h)
	for i in range(_wheel.size() - 1, -1, -1):
		var show := clampf(_wheel_k - float(i), 0.0, 1.0)
		if show <= 0.0:
			G.sp_free(int(_wheel[i]))
			_wheel.remove_at(i)
			continue
		var ang := TAU * float(i) / float(WHEEL_N) + _wheel_a
		var rad := (right * cos(ang) + Vector3.UP * sin(ang)).normalized()
		var rr := 1.15 + (0.12 * sin(_wheel_a * 5.0 + float(i)) if full else 0.0)
		G.sp_put(int(_wheel[i]), hub + rad * (rr + 0.55), rad, 1.05, show, 1.0 if full else 0.5, aw, 1.25, ang)
	if full and randf() < rdt * 7.0:
		var a1 := randf() * TAU
		var p1 := hub + (right * cos(a1) + Vector3.UP * sin(a1)) * 1.6
		G.arc(p1, p1 + Nvc.rand_dir() * 1.3, 0.16, aw, {"lw": 0.022, "pin": 0.0})


# ================================================================ 远端：照画面号自己攒一份矛阵（只画）

static var _rf: Array = []
static var _rnode: WeakRef = null
static var _rarc := 0.0


static func _rfloor(p: Vector3) -> float:
	if not Nvc.ok():
		return p.y
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 40.0, 1)
	var h: Dictionary = Nvc.root.get_world_3d().direct_space_state.intersect_ray(q)
	return float((h["position"] as Vector3).y) if not h.is_empty() else p.y


static func remote_shot(kind: String, p: Vector3, d: Vector3, aw: bool) -> void:
	if not G.ready():
		return
	var fy := _rfloor(p)
	var air := p.y - fy > AIR_H
	if kind != "hit" and p.y - fy > 1.3:
		return
	var slot := hit_slot(p, d, fy) if kind == "hit" else land_slot(Vector3(p.x, fy, p.z), d)
	if _rf.size() >= IDS.HX_MAX:
		(_rf[0] as Dictionary)["life"] = minf(float((_rf[0] as Dictionary)["life"]), float((_rf[0] as Dictionary)["t"]))
	_rf.append(_entry(slot, aw, IDS.HX_LIFE))
	_land_fx(slot, aw, air)
	if _rnode == null or not IDS.ok(_rnode.get_ref()):
		_rnode = weakref(Nvc.run(-1.0, func(nd: Node3D, _t: float, dt: float) -> void:
			var i := 0
			while i < _rf.size():
				if _step(_rf[i], dt):
					G.sp_free(int((_rf[i] as Dictionary)["h"]))
					_rf.remove_at(i)
				else:
					i += 1
			_rarc = _net(_rf.filter(func(e: Dictionary) -> bool: return int(e["st"]) == STUCK), _rarc - dt)
			if _rf.is_empty():
				nd.queue_free()))


static func remote_fx(pos: Vector3, _dir: Vector3, roll: float) -> bool:
	if not G.ready():
		return false
	var r := IDS.unroll(roll)
	var aw := bool(r["aw"])
	match int(r["sub"]):
		IDS.HXF_RES:
			for e: Dictionary in _rf:
				if int(e["st"]) == STUCK and (e["tip"] as Vector3).distance_to(pos) <= float(r["val"]):
					e["glow"] = 2.2
					_pulse_fx((e["tip"] as Vector3) + Vector3.UP * DEPTH, IDS.HX_RES_R, aw, Vector3.INF)
		IDS.HXF_CALL:
			var n := _rf.size()
			for i in n:
				var e2: Dictionary = _rf[i]
				if int(e2["st"]) != STUCK or (e2["tip"] as Vector3).distance_to(pos) > 60.0:
					continue
				var ang := TAU * float(i) / float(n)
				e2["st"] = LIFT
				e2["st_t"] = 0.0
				e2["from"] = e2["tip"]
				e2["dir0"] = e2["dir"]
				e2["wait"] = 0.012 * float(i)
				e2["to"] = pos + Vector3(cos(ang), 0.0, sin(ang)) * IDS.HX_CALL_R + Vector3.UP * IDS.HX_CALL_UP
				e2["aim"] = pos
				e2["life"] = LIFT_T + IDS.HX_CALL_HANG + IDS.HX_CALL_GAP * float(i)
			G.sigil(pos + Vector3.UP * (IDS.HX_CALL_UP + 1.6), Vector3.UP, IDS.HX_CALL_R * 2.3, 1.6, aw, {"open": 0.3, "spin": 4.0, "veil": 0.12})
		IDS.HXF_CALL_END:
			call_end_fx(pos, aw)
		IDS.HXF_RISE:
			for e3: Dictionary in _rf:
				if int(e3["st"]) == STUCK and (e3["tip"] as Vector3).distance_to(pos) < 70.0:
					e3["st"] = RISE
					e3["st_t"] = 0.0
					e3["from"] = e3["tip"]
					e3["to"] = pos
		_:
			return false
	return true

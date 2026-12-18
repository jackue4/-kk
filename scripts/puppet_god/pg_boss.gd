extends "res://scripts/boss_kit/bk_boss.gd"
## 「牵丝之神」（神格者段位 81~90 的收官战，2026-12-16 原型）。设计、招式和破法表：_tasks/puppet_god/DESIGN.md。
## 一句话：傀儡打不死，线才是命门；线只有使劲的时候才绷紧、才显形、才斩得断。
##   第一幕 悬丝·独舞   晶渊巨像一具，教会「看绷线、斩线」
##   第二幕 双偶·合奏   渊瞳（画面左手）+ 烛阴（画面右手），诱它们撞在一起、线缠死
##   拽神               线全断了，百线缠人 → 抓住最后一根，把神从天上拽下来
##   第三幕 天坠·本相   手、丝线、整座倒吊的城；神的手腕上也有线
##   大招 天罗地网      三重丝笼；终结 = 神后颈那根通天的线
## 三具傀儡 / 两只长爪 / 天上的法相 / 台上的真身全是这一场 Boss 战里的部件：只有一个 Boss 实例、一套特效根、一个导演。
## 判定都走 director.hit_player（同一个 tag 只中一次）；线的耐久按「砍了几下」算，不按伤害算（数值高也不能无脑秒）。故意不写 class_name。

const Puppet := preload("res://scripts/puppet_god/pg_puppet.gd")
const Hand := preload("res://scripts/puppet_god/pg_hand.gd")
const Idol := preload("res://scripts/puppet_god/pg_idol.gd")
const GodBody := preload("res://scripts/puppet_god/pg_body.gd")
const Pf := preload("res://scripts/puppet_god/pg_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")

const R_STAGE := 104.0
const NORTH := -54.0                                   # 傀儡和本相最北站到哪
const GOD := Vector3(0.0, 84.0, -190.0)
const CUT_K: Array[float] = [0.030, 0.022, 0.032]      # 断一根线掉多少血（占总血）
const TANGLE_K := 0.02                                 # 诱它们对撞那一下
const WRAP_FULL := 4.0                                 # 白打几下，散丝就缠满拳头
const CITY_K := 0.055                                  # 楼荡回去砸中神
const ULT_AT := 0.17
const SNARE_HITS := 11                                 # 连着打傀儡身子几下，金丝爬上拳头

enum L { SLACK, TAUT, CUT }


## 不挂在傀儡身上的线：神手腕上的、吊楼的、丝笼里那根、后颈那根。字段和 pg_puppet.Line 一样，多两头的取点函数和回调
class Cord extends RefCounted:
	var key := ""
	var shown := ""
	var st := 0
	var th: RefCounted = null
	var part: Node3D = null
	var left := 0.0
	var dur := 1.0
	var hits := 0
	var need := 2
	var last_hit := -9.0
	var cut_t := 0.3
	var cut_p := Vector3.ZERO
	var regrow := 1.0
	var a_fn := Callable()      # 上头
	var b_fn := Callable()      # 下头
	var lo := 0.08              # 斩点夹在从下头数 lo ~ hi 之间
	var hi := 0.62
	var on_cut := Callable()
	var on_miss := Callable()
	var w := 0.10


# ---------- 部件 ----------
var threads: Node3D
var idol: Node3D
var hands: Array = []
var body: Node3D = null
var pups := {}                       # golem / eye / dragon
var act: Array[String] = []          # 现在上场的
var out_left := {}                   # 垮掉的傀儡还剩多久接回去
var cords: Array = []
var mats: Array = []                 # 受击参数写给它们（bk_boss._hit_mats 认这个名字）
var marks: Array = []
var _hl: Array[float] = [0.0, 0.0]   # 手被招式借走到什么时候
var _open_left: Array[float] = [0.0, 0.0]      # 手被拽下来露破绽还剩多久
var _dead_hand: Array[float] = [0.0, 0.0]      # 第三幕：腕线断了、这只手瘫多久
var _mode := ""                      # pull / final / cage
var _mt := 0.0
var _pull := 0.0
var _presses := 0
var _snare_n := 0.0
var _wrap := 0.0                     # 白打攒下的散丝缠了几圈（只算本机主角）；满了斩线会打滑，闪一下抖掉
var _wrap_t := 0.0                   # 距上一次白打多久
var _wrap_th: Array = []
var _slip_t := -9.0
var _taut_seen := 0
var _free_fx: Array = []             # 招式自己造的节点（楼、丝笼的线……），被打断时一起收
var _cage := {}
var _last_focus := Vector3.ZERO
var _combo_out := 0.0
var _god_mult := 0.35
var _box: AudioStreamPlayer = null
var _p3_at := Vector3(0.0, 0.0, -30.0)
var _step_side := 1.0
var stats2 := {"cuts": 0, "taut": 0, "body_hits": 0, "tangles": 0, "collapses": 0, "snares": 0, "slips": 0, "city": 0, "cage": 0}
## 给自检的「会打」脚本看的提示：这一招怎么躲 —— {how: side / jump / ground / late / cut, at: 判定时刻, p: 危险中心, dir: 躲的方向}
var hint := {}


func _init() -> void:
	boss_name = "牵丝之神"
	boss_title = "万般皆是提线"
	eng_tag = "THE PUPPETEER"
	height = 24.0
	s = 8.0
	hp_base = 30000.0
	phase_at = [0.69, 0.37]
	phase_names = ["悬丝 · 独舞", "双偶 · 合奏", "天坠 · 本相"]
	gap = [1.3, 1.0, 0.95]
	speed = [1.0, 1.0, 1.0]
	roam = 400.0
	col_main = Color(1.0, 0.76, 0.28)
	col_alt = Color(0.90, 0.20, 0.36)
	hit_tone = Color(1.0, 0.62, 0.20)
	snd_die = "elem_light_cast"


func _ready() -> void:
	BkFx.setup(self, fx_palette, mobile)
	Pf.reset()
	Nv.setup(self, mobile, Pf.PAL_SILK)
	threads = level.get("threads")
	_m = Node3D.new()
	_m.name = "Model"
	add_child(_m)
	_ov = ShaderMaterial.new()
	_ov.shader = OVERLAY
	_build()
	visible = false
	set_physics_process(false)


func _build() -> void:
	idol = Idol.new()
	idol.set("level", level)
	add_child(idol)
	for h in 2:
		var hd: Node3D = Hand.new()
		hd.set("side", h)
		hd.set("level", level)
		add_child(hd)
		hands.append(hd)
	for k: String in ["golem", "eye", "dragon"]:
		var p: Node3D = Puppet.new()
		p.set("kind", k)
		p.set("level", level)
		p.set("mobile", mobile)
		p.set("hands", hands)
		p.visible = false
		add_child(p)
		pups[k] = p
		var bp := add_part("body_" + k, {"golem": 1.05, "eye": 0.85, "dragon": 1.0}[k], 0.035, 0.0, str((p.get("cfg") as Dictionary)["name"]))
		bp.set_meta("pup", k)
		bp.chips = [Color(1.0, 0.95, 0.98), Color(1.0, 0.78, 0.30), Color(0.85, 0.80, 0.95), Color(0.30, 0.14, 0.36)]
		for l: RefCounted in p.get("lines"):
			var lp := add_part("ln_%s_%s" % [k, l.get("key")], 0.22, 1.0, 0.0, str(l.get("shown")))
			lp.set_meta("ln", l)
			lp.set_meta("pup", k)
			l.set("part", lp)
	for h in 2:
		add_part("hand_%d" % h, 1.0, 1.0, 0.0, "牵丝之手")
	add_part("god", 0.62, 0.35, 0.0, "牵丝之神")
	for i in 4:
		var cp := add_part("cord_%d" % i, 0.22, 1.0, 0.0, "绷紧的线")
		cp.set_meta("free", true)
	for i in 6:
		var mk := Pf.mark()
		add_child(mk)
		marks.append(mk)
	for p: BkPart in parts.values():
		p.set_foe(false)
	_collect_mats()


func _collect_mats() -> void:
	mats = []
	for k: String in pups:
		mats.append_array((pups[k] as Node3D).get("mats"))
	for h: Node3D in hands:
		mats.append((h.get("doll") as RefCounted).get("mat"))
	mats.append((idol.get("doll") as RefCounted).get("mat"))
	if body != null:
		mats.append((body.get("doll") as RefCounted).get("mat"))
	_near_mats = []
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("bh_col", hit_tone)
		_near_mats.append(m)
		if m.next_pass is ShaderMaterial and not _near_mats.has(m.next_pass):
			_near_mats.append(m.next_pass)


var _near_mats: Array = []
var _near := 0.0


## 近处网点化的参数：平时开打才开，演出时收掉
func near_tick(cam3: Camera3D, on: bool, dt: float) -> void:
	_near = move_toward(_near, 1.0 if on else 0.0, dt * 4.0)
	var pc: Vector3 = player.center()
	var d := cam3.global_position.distance_to(pc)
	var uv := Vector2(0.5, 0.6)
	if not cam3.is_position_behind(pc):
		uv = cam3.unproject_position(pc) / Vector2(cam3.get_viewport().get_visible_rect().size)
	for m: ShaderMaterial in _near_mats:
		m.set_shader_parameter("near_on", _near)
		m.set_shader_parameter("near_d", d)
		m.set_shader_parameter("near_p", uv)


func make_body() -> void:
	if body != null:
		return
	body = GodBody.new()
	body.set("level", level)
	body.visible = false
	add_child(body)
	_collect_mats()


func moves() -> Array[String]:
	return ["slam", "sweep", "stomp", "swing", "web", "cross", "duet", "gaze", "guillotine", "breath", "dive", "palm", "clap", "flick", "needle", "harp"]


## 哪一招属于哪一幕（测试用）
static func act_of(mv: String) -> int:
	if mv in ["slam", "sweep", "stomp", "swing", "web"]:
		return 0
	if mv in ["cross", "duet", "gaze", "guillotine", "breath", "dive"]:
		return 1
	return 2


## 演出 / 大招每帧（pg_acts.gd 覆盖）
func _tick_mode(_dt: float) -> void:
	pass


# ====================================================================
# 取点
# ====================================================================

func pup(k: String) -> Node3D:
	return pups[k]


func alive_pups() -> Array[String]:
	var r: Array[String] = []
	for k in act:
		if not bool(pup(k).get("out")):
			r.append(k)
	return r


## 镜头盯哪：在动手的那一个
func aim_point() -> Vector3:
	return _last_focus


func pt(_key: String) -> Vector3:
	return _last_focus


func body_mid() -> Vector3:
	return _last_focus


func _focus_goal() -> Vector3:
	if phase >= 2 and body != null and body.visible:
		return (body.call("chest_pos") as Vector3).lerp(Vector3(0.0, 22.0, -170.0), 0.28)
	var c := Vector3.ZERO
	var n := 0.0
	for k in act:
		var w := 0.35 if bool(pup(k).get("out")) else 1.0
		c += pup(k).global_position * w
		n += w
	if n <= 0.0:
		return Vector3(0.0, 24.0, -60.0)
	c /= n
	for h in 2:
		if _open_left[h] > 0.0:
			c = c.lerp((hands[h] as Node3D).call("palm_pos"), 0.6)
	return (c + Vector3.UP * 4.0).lerp(Vector3(0.0, 26.0, -170.0), 0.28)


## 从主角看向神的方向（水平）：傀儡一律被荡到这一侧来，神永远在它背后
func _to_god(p: Vector3) -> Vector3:
	return Vector3(-p.x * 0.35, 0.0, GOD.z - p.z).normalized()


## 主角前头 d 米、往右 side 米的那一点（不出台子；台子边上放不下就往台心那边挪）
func _front(d: float, side := 0.0, y := 0.0) -> Vector3:
	var p := tgt_pos()
	var f := _to_god(p)
	var rt := f.cross(Vector3.UP)
	var q := Vector3(p.x, 0.0, p.z) + f * d + rt * side
	if Vector2(q.x, q.z).length() > R_STAGE:
		var sh := Vector2(q.x, q.z).limit_length(R_STAGE)
		q = Vector3(sh.x, 0.0, sh.y)
		if _hd(q, p) < d * 0.7:
			var sd := -1.0 if p.x > 0.0 else 1.0
			q = Vector3(p.x, 0.0, p.z) + Vector3(sd, 0.0, 0.15).normalized() * d
	# 别一路往北漂到台边（脸会大得出画）：太靠神那边就往台心一侧绕
	if q.z < NORTH:
		q.z = NORTH
		if _hd(q, p) < d * 0.8:
			q.x = p.x + (-1.0 if p.x > 0.0 else 1.0) * d * 0.85
	q.y = y
	return q


func _ground_tgt(lead := 0.0) -> Vector3:
	var p := tgt_pos() + tgt_vel() * lead
	var f := Vector2(p.x, p.z).limit_length(R_STAGE + 10.0)
	return Vector3(f.x, 0.0, f.y)


# ====================================================================
# 每帧
# ====================================================================

func _tick_body(dt: float) -> void:
	var pc := player.center() if player != null else Vector3.ZERO
	_tick_rig(dt)
	idol.set("look", pc)
	idol.call("tick", dt)
	for h: Node3D in hands:
		h.call("tick", dt)
	for k: String in pups:
		if (pups[k] as Node3D).visible:
			(pups[k] as Node3D).call("tick", dt, pc)
	if body != null and body.visible:
		body.call("tick", dt)
	_tick_cords(dt, pc)
	_tick_out(dt)
	_tick_marks(dt)
	_tick_mode(dt)
	_snare_n = maxf(_snare_n - dt * 4.0, 0.0)
	_tick_wrap(dt)
	var g := _focus_goal()
	_last_focus = g if _last_focus == Vector3.ZERO else _last_focus.lerp(g, 1.0 - exp(-5.0 * dt))
	global_position = Vector3(_last_focus.x, 0.0, _last_focus.z)
	rotation.y = _yaw


func _tick_lean(_dt: float) -> void:
	_lean = Vector2.ZERO
	_lean_v = Vector2.ZERO


func _tick_rise(_dt: float) -> void:
	pass


func _physics_process(_dt: float) -> void:
	# 主角别站进巨像 / 本相的身子里
	if player == null or not alive() or _mode != "":
		return
	var p := player.global_position
	for k in act:
		var q := pup(k)
		if bool(q.get("out")) or p.y > q.global_position.y + 8.0 or q.global_position.y - float(q.call("low")) > 6.0:
			continue
		_push(q.global_position, 5.4 if k == "golem" else 5.0)
	if body != null and body.visible and p.y < body.global_position.y + 22.0 and p.y > body.global_position.y - 4.0:
		_push(body.global_position, 4.5)


func _push(c: Vector3, r: float) -> void:
	var dv := Vector2(player.global_position.x - c.x, player.global_position.z - c.z)
	var dl := dv.length()
	if dl < r and dl > 0.01:
		player.global_position.x = c.x + dv.x / dl * r
		player.global_position.z = c.z + dv.y / dl * r


func _place_parts() -> void:
	var any := not _taut_all().is_empty()
	var ok := alive() and not invuln() and _mode == ""
	for k: String in pups:
		var bp: BkPart = parts["body_" + k]
		bp.global_position = pup(k).global_position
		_foe(bp, ok and act.has(k) and not any and not bool(pup(k).get("out")) and _open_left[0] <= 0.0 and _open_left[1] <= 0.0)
	for h in 2:
		var hp_: BkPart = parts["hand_%d" % h]
		hp_.global_position = (hands[h] as Node3D).call("palm_pos")
		hp_.body_r = float((hands[h] as Node3D).get("unit")) * 0.8
		_foe(hp_, ok and not any and (_open_left[h] > 0.0))
		hp_.mult = 1.0 if act.size() < 2 or alive_pups().size() > 0 else 1.35
	var gp: BkPart = parts["god"]
	if body != null and body.visible:
		gp.global_position = body.call("chest_pos")
	gp.mult = _god_mult
	_foe(gp, ok and phase >= 2 and body != null and body.visible and not any)


func _foe(p: BkPart, on: bool) -> void:
	if p.is_foe() != on:
		p.set_foe(on)


# ---------- 手的家 ----------

func hand(h: int) -> Node3D:
	return hands[h]


## 借一只手 sec 秒：去哪、朝哪、什么手势
func _hand(h: int, p: Vector3, b: Basis, ps: String, sec: float, om := 5.0, pose_sec := 0.3) -> void:
	_hl[h] = _t + sec
	hand(h).call("go", p, b, om)
	if ps != "":
		hand(h).call("pose", ps, pose_sec)


func _hand_home(h: int) -> Array:
	var sd := -1.0 if h == 0 else 1.0
	if phase >= 2 and body != null and body.visible:
		var f := _flat(tgt_pos() - body.global_position)
		var rt := Vector3.UP.cross(f)
		var p := body.global_position + rt * sd * 19.0 + Vector3.UP * (9.0 + 1.2 * sin(_t * 1.1 + float(h) * 2.0)) + f * 5.0
		return [p, Hand.facing(Vector3.UP * 0.9 + rt * sd * 0.35 + f * 0.3, f + rt * -sd * 0.5), "hold"]
	var k := ""
	if act.size() == 1:
		k = act[0]
	elif act.size() == 2:
		k = act[h]
	if k == "":
		return [Vector3(sd * 62.0, 74.0, -150.0), Hand.facing(Vector3(-sd * 0.25, -0.30, 1.0), Vector3(0.0, -1.0, -0.1)), "rest"]
	var q := pup(k).global_position
	var off := Vector3(sd * 30.0, 42.0, -46.0) if act.size() == 1 else Vector3(sd * 12.0, 42.0, -46.0)
	var w := q + off
	w.y = maxf(w.y, 52.0)
	w.y += 1.8 * sin(_t * 0.9 + float(h) * 2.1)
	return [w, Hand.facing(Vector3(-sd * 0.30, -0.16, 1.0), Vector3(-sd * 0.15, -1.0, 0.1)), "hold"]


func _tick_rig(dt: float) -> void:
	for h in 2:
		if _hl[h] > _t or _open_left[h] > 0.0 or _dead_hand[h] > 0.0:
			continue
		hand(h).set("power_goal", 0.0)
		if phase >= 2 and body != null and body.visible:
			hand(h).call("attach", body)      # 没在出招：扣回胳膊上，跟着身子的动作走
			continue
		var e := _hand_home(h)
		hand(h).call("go", e[0], e[1], 3.0)
		hand(h).call("pose", e[2], 0.5)
	_tick_arms(dt)
	for h in 2:
		if _open_left[h] > 0.0:
			_open_left[h] -= dt
		if _dead_hand[h] > 0.0:
			_dead_hand[h] -= dt
			if _dead_hand[h] <= 0.0:
				_restring_wrist(h)
	_god_mult = 0.15
	if phase >= 2:
		var dn := (1 if _dead_hand[0] > 0.0 else 0) + (1 if _dead_hand[1] > 0.0 else 0)
		_god_mult = [0.15, 0.75, 1.1][dn]
		if state == S.DOWN:
			_god_mult = 1.25


var _arm_th: Array = []      # 胳膊和脱手的长爪之间那几股丝：[第几只手, 偏多少, 线]


## 长爪脱开身子的时候，上臂一直指着它，断口和断口之间牵着几股丝
func _tick_arms(dt: float) -> void:
	var own: Node3D = body if phase >= 2 and body != null and body.visible else idol
	var on := own.visible and (own == body or not bool(idol.get("husk")))
	if _arm_th.is_empty():
		for h in 2:
			for i in 3:
				var a := TAU * float(i) / 3.0
				var th: RefCounted = threads.call("make", Vector3.ZERO, Vector3.ZERO, 0.10)
				th.set("al", 0.0)
				_arm_th.append([h, Vector3(cos(a), sin(a), 0.0), th])
	for h in 2:
		var off := on and float(hand(h).get("att")) < 0.95 and _mode != "final_fall"
		(own.get("reach") as Array)[hand(h).call("side_bone")] = hand(h).call("elbow_pt") if off else Vector3.INF
	for e: Array in _arm_th:
		var h: int = e[0]
		var th: RefCounted = e[2]
		var hd := hand(h)
		var away := on and float(hd.get("att")) < 0.95 and _mode != "final_fall" and _dead_hand[h] <= 0.0
		th.set("al", move_toward(float(th.get("al")), 1.0 if away else 0.0, dt * 5.0))
		var p0: Vector3 = own.call("elbow", hd.call("side_bone"))
		var p1: Vector3 = hd.call("elbow_pt")
		th.set("a", p0 + (e[1] as Vector3) * float(own.get("unit")) * 0.16)
		th.set("b", p1 + (e[1] as Vector3) * float(hd.get("unit")) * 0.16)
		th.set("heat", 0.25 + 0.75 * float(hd.get("power")))
		th.set("taut", 0.5 + 0.5 * float(hd.get("power")))


# ====================================================================
# 线：绷 / 斩 / 断
# ====================================================================

func _taut_all() -> Array:
	var r: Array = []
	for k in act:
		r.append_array(pup(k).call("taut_lines"))
	for c: Cord in cords:
		if c.st == L.TAUT:
			r.append(c)
	return r


## 把傀儡的线绷起来 sec 秒：手跟着使劲、弦响、斩点亮出来
func _tense(k: String, keys: Array, sec: float) -> void:
	var p := pup(k)
	if bool(p.get("out")):
		return
	var did := false
	for l: RefCounted in p.get("lines"):
		if (keys.is_empty() or keys.has(l.get("key"))) and bool(p.call("tense", l, sec)):
			did = true
			_arm(l)
			hand(int(l.get("hand"))).set("power_goal", 1.0)
			hand(int(l.get("hand"))).set("shake", 0.5)
			_at(sec, func() -> void: hand(int(l.get("hand"))).set("power_goal", 0.0))
	# 指定的那根已经断了：换一根还在的（不然这一招就没有破绽）
	if not did and not keys.is_empty():
		var al: Array = p.call("alive_lines")
		if not al.is_empty():
			_tense(k, [(al[0] as RefCounted).get("key")], sec)
		return
	if did:
		Pf.snd("pg_tense", 1.0, 1.0)
		stats2["taut"] = int(stats2["taut"]) + 1


func _arm(l: RefCounted) -> void:
	var pa: BkPart = l.get("part")
	if pa == null:
		return
	pa.broken = false
	pa.body_r = 2.4
	pa.global_position = l.get("cut_p")
	_foe(pa, true)
	hint["cut"] = _t


func cord(key: String, a_fn: Callable, b_fn: Callable, shown := "绷紧的线") -> Cord:
	var c := Cord.new()
	c.key = key
	c.shown = shown
	c.a_fn = a_fn
	c.b_fn = b_fn
	c.th = threads.call("make", a_fn.call(), b_fn.call(), c.w)
	for i in 4:
		var pa: BkPart = parts["cord_%d" % i]
		if not cords.any(func(x: Cord) -> bool: return x.part == pa):
			c.part = pa
			pa.display_name = shown
			break
	if c.part != null:
		c.part.set_meta("ln", c)
	cords.append(c)
	return c


func cord_tense(c: Cord, sec: float) -> void:
	if c.st == L.CUT or c.th == null:
		return
	c.st = L.TAUT
	c.left = sec
	c.dur = sec
	c.hits = 0
	_arm(c)
	Pf.snd("pg_tense", 1.0, 0.94)
	stats2["taut"] = int(stats2["taut"]) + 1


func cord_relax(c: Cord) -> void:
	if c.st == L.TAUT:
		c.st = L.SLACK
	if c.part != null:
		_foe(c.part as BkPart, false)


func cord_drop(c: Cord) -> void:
	if c.part != null:
		_foe(c.part as BkPart, false)
		c.part.remove_meta("ln")
		c.part = null
	if c.th != null:
		threads.call("fade", c.th, 0.5)
		c.th = null
	c.st = L.CUT
	cords.erase(c)


func _tick_cords(dt: float, pc: Vector3) -> void:
	for c: Cord in cords.duplicate():
		if c.th == null or not c.a_fn.is_valid():
			continue
		var a: Vector3 = c.a_fn.call()
		var b: Vector3 = c.b_fn.call()
		var th := c.th
		th.set("a", a)
		th.set("b", b)
		if c.st == L.TAUT:
			c.left -= dt
			th.set("taut", move_toward(float(th.get("taut")), 1.0, dt * 14.0))
			th.set("heat", 1.0)
			th.set("sag", 0.0)
			var ab := a - b
			var want := clampf((pc - b).dot(ab) / maxf(ab.length_squared(), 1.0), c.lo, c.hi)
			c.cut_t = lerpf(c.cut_t, want, 1.0 - exp(-12.0 * dt))
			c.cut_p = b.lerp(a, c.cut_t)
			if c.part != null:
				c.part.global_position = c.cut_p
			if c.left <= 0.0:
				cord_relax(c)
				if c.on_miss.is_valid():
					c.on_miss.call()
		else:
			c.regrow = minf(c.regrow + dt * 1.2, 1.0)
			th.set("grow", c.regrow)
			th.set("taut", move_toward(float(th.get("taut")), 0.0, dt * 4.0))
			th.set("heat", move_toward(float(th.get("heat")), 0.0, dt * 2.5))
			th.set("sag", 1.2)


func _tick_marks(_dt: float) -> void:
	var tl := _taut_all()
	var cam3 := get_viewport().get_camera_3d()
	for i in marks.size():
		var mk: MeshInstance3D = marks[i]
		if i >= tl.size() or state == S.DYING and _mode != "final":
			mk.visible = false
			continue
		var l: RefCounted = tl[i]
		var sm := mk.material_override as ShaderMaterial
		mk.visible = true
		mk.global_position = l.get("cut_p")
		var left := clampf(float(l.get("left")) / maxf(float(l.get("dur")), 0.1), 0.0, 1.0)
		sm.set_shader_parameter("left", left)
		sm.set_shader_parameter("t", _t)
		var age := float(l.get("dur")) - float(l.get("left"))
		sm.set_shader_parameter("k", clampf(age / 0.12, 0.0, 1.0))
		sm.set_shader_parameter("size", 3.4 + 4.0 * maxf(1.0 - age / 0.18, 0.0))
		if cam3 != null:
			var th: RefCounted = l.get("th")
			if th != null:
				var d: Vector3 = cam3.global_basis.inverse() * ((th.get("a") as Vector3) - (th.get("b") as Vector3))
				sm.set_shader_parameter("rot", atan2(-d.x, -d.y) + 0.35)


func _line_hit(p: BkPart, l: RefCounted, info: Dictionary, from: Node) -> int:
	if int(l.get("st")) != L.TAUT:
		return -1
	if _t - float(l.get("last_hit")) < 0.09:
		return 0
	if _wrap >= WRAP_FULL and _is_local(from):
		_slip(l)
		return 0
	l.set("last_hit", _t)
	var n := int(l.get("hits")) + (2 if bool(info.get("heavy", false)) else 1)
	l.set("hits", n)
	# 宽容：只要开始砍了，这根线就再绷一会儿，不会差半下
	l.set("left", maxf(float(l.get("left")), 0.45))
	if n < int(l.get("need")):
		Pf.pluck(l.get("cut_p"), n)
		return 0
	_cut(l, from)
	return 0


func _is_local(from: Node) -> bool:
	return from == player or (from != null and not (from is Node3D))


## 白打一下：一圈散丝缠到拳上
func _wrap_add(k := 1.0) -> void:
	if _mode != "":
		return
	var was := _wrap
	_wrap = minf(_wrap + k, WRAP_FULL + 1.5)
	_wrap_t = 0.0
	if was < WRAP_FULL and _wrap >= WRAP_FULL:
		Pf.snd("pg_tense", -8.0, 0.6)


## 斩上去打滑：闷响、散丝、线不掉一点
func _slip(l: RefCounted) -> void:
	if _t - _slip_t < 0.35:
		return
	_slip_t = _t
	stats2["slips"] = int(stats2["slips"]) + 1
	var p: Vector3 = l.get("cut_p")
	Nv.sparks(p, 6, 9.0, 0.3, Vector3.ZERO, 2.0, 0.35, -14.0, Color(0.75, 0.62, 0.9))
	Pf.snd("pg_click", 0.0, 0.5)


func _tick_wrap(dt: float) -> void:
	_wrap_t += dt
	if _wrap_t > 2.2 or _mode != "":
		_wrap = maxf(_wrap - dt * 4.0, 0.0)
	if _wrap > 0.0 and (player.dodge_iframes() or player.is_dashing()):
		# 闪一下，散丝全抖掉
		_wrap = 0.0
		if not _wrap_th.is_empty():
			for e: Array in _wrap_th:
				threads.call("cut", e[0], 0.9, 0.5)
			_wrap_th.clear()
			Pf.snd("pg_snap", -8.0, 1.5)
			Nv.flare(player.center(), 2.4, 0.18, {"spikes": 0.8, "rays": 0.3, "ring": 1.0, "power": 0.45})
	if _wrap >= WRAP_FULL and _wrap_th.is_empty():
		for i in 4:
			var th: RefCounted = threads.call("make", player.center(), player.center(), 0.035)
			th.set("red", 0.8)
			th.set("taut", 0.35)
			th.set("heat", 0.5)
			_wrap_th.append([th, Vector3(cos(1.7 * i) * 0.4, -0.2 + 0.2 * i, sin(1.7 * i) * 0.4), i % 2])
	elif _wrap < WRAP_FULL * 0.5 and not _wrap_th.is_empty():
		for e: Array in _wrap_th:
			threads.call("fade", e[0], 0.25)
		_wrap_th.clear()
	for e: Array in _wrap_th:
		(e[0] as RefCounted).set("a", hand(e[2]).call("tip", 1))
		(e[0] as RefCounted).set("b", player.center() + (e[1] as Vector3))


func wrapped() -> bool:
	return _wrap >= WRAP_FULL


func _cut(l: RefCounted, _from: Node) -> void:
	var p: Vector3 = l.get("cut_p")
	var th: RefCounted = l.get("th")
	var d := Vector3.UP
	if th != null:
		d = ((th.get("a") as Vector3) - (th.get("b") as Vector3)).normalized()
	Pf.snap(p, d, 1.0)
	_cam(p, 0.45)
	Combat.hitstop(0.085, 0.0)
	stats2["cuts"] = int(stats2["cuts"]) + 1
	if phase < 2:
		idol.call("flinch")
	if l is Cord:
		var c := l as Cord
		if c.th != null:
			threads.call("cut", c.th, 1.0 - c.cut_t)
			c.th = null
		c.st = L.CUT
		if c.part != null:
			_foe(c.part as BkPart, false)
			c.part.remove_meta("ln")
			c.part = null
		cords.erase(c)
		if c.on_cut.is_valid():
			c.on_cut.call()
		return
	var k := str((l.get("part") as Node).get_meta("pup"))
	var q := pup(k)
	q.call("sever", l, threads)
	_lose(CUT_K[mini(phase, 2)] * max_hp, p)
	if not alive() or state == S.SHIFT:
		return
	# 当场断招：这具傀儡正在放的招停下
	if atk != "" and _busy.has(k):
		_stop_pup(k)
	if (q.call("alive_lines") as Array).is_empty():
		_collapse(k, int(l.get("hand")))


## 直接扣血（断线 / 撞车 / 楼砸自己）：照阶段血线锁血
func _lose(v: float, p: Vector3) -> void:
	var floor_hp := phase_at[phase] * max_hp if phase < phase_at.size() else (0.0 if ult_done else ULT_AT * max_hp)
	if puppet:
		return
	hp = maxf(hp - v, floor_hp)
	dmg_taken += v
	my_dmg += v
	Vfx.damage_number(p + Vector3.UP * 2.0, EnemyDummy.shown_dmg(self, v), Color(1.0, 0.86, 0.36), {"heavy": true})
	_after_dmg(floor_hp)


func _after_dmg(floor_hp: float) -> void:
	if hp > floor_hp or not alive() or state == S.SHIFT:
		return
	if phase < phase_at.size():
		_shift(phase + 1)
	elif not ult_done:
		attack("ult")
	elif hp <= 0.0:
		_die()


# ====================================================================
# 挨打
# ====================================================================

func part_hit(p: BkPart, info: Dictionary, from: Node) -> int:
	if not alive():
		return -1
	if p.has_meta("ln"):
		if puppet:
			net_hit.emit(str(p.name), 0.0, float(info.get("dmg", 0.0)))      # 镜像：断不断由权威那份说（联机没测）
			return 0
		return _line_hit(p, p.get_meta("ln"), info, from)
	if p.has_meta("free") or not p.is_foe():
		return -1
	if phase == 2 and not ult_done and state != S.ULT and not puppet:
		# 大招的血线：基类只认 phase_at，这里先夹住
		var lim := ULT_AT * max_hp
		var k := p.mult * _dmg_k()
		if hp - float(info.get("dmg", 0.0)) * k <= lim:
			var inf := info.duplicate()
			inf["dmg"] = maxf((hp - lim) / maxf(k, 0.01), 0.1)
			var r := super(p, inf, from)
			hp = maxf(hp, lim)
			if hp <= lim * 1.002 and state != S.ULT and alive():
				attack("ult")
			return r
	var r2 := super(p, info, from)
	if p.has_meta("pup"):
		stats2["body_hits"] = int(stats2["body_hits"]) + 1
		# 打傀儡身子：当的一声瓷响，金丝顺着拳头爬上来
		Nv.sparks(p.global_position + (player.center() - p.global_position).normalized() * p.body_r * 0.8, 5, 8.0, 0.3, Vector3.ZERO, 2.0, 0.3)
		if _is_local(from):
			_wrap_add()
			_snare_n += 1.4
			if _snare_n >= float(SNARE_HITS) and _mode == "":
				_snare_n = 0.0
				stats2["snares"] = int(stats2["snares"]) + 1
				director.call("snare", 1.5, p.global_position)
	elif phase == 2 and p.mult < 0.5 and _is_local(from):
		_wrap_add()
	return r2


## 镜像打在线上：权威收到后按一下算
func net_damage(part_nm: String, eff: float, raw: float) -> void:
	var p := get_node_or_null(part_nm) as BkPart if part_nm != "" else null
	if p != null and p.has_meta("ln") and not puppet and alive():
		_line_hit(p, p.get_meta("ln"), {"dmg": raw}, null)
		return
	super(part_nm, eff, raw)


func _dmg_k() -> float:
	return 0.5 if state == S.ULT else 1.0


func hud_info() -> Dictionary:
	var n := 0
	var lf := 0
	if phase < 2:
		for k in act:
			for l: RefCounted in pup(k).get("lines"):
				n += 1
				if int(l.get("st")) != L.CUT:
					lf += 1
	return {"phase": phase, "phase_name": phase_names[mini(phase, 2)], "pips": n, "pips_left": lf,
			"countdown": float(_cage.get("left", -1.0)) if _mode == "cage" else -1.0, "counter": "第 %d 重" % (int(_cage.get("i", 0)) + 1) if _mode == "cage" else ""}


func hud_text(ev: String, arg: Variant = null) -> Array:
	match ev:
		"intro":
			return [boss_name, Color(1.0, 0.80, 0.32), boss_title, "神"]
		"phase":
			return [phase_names[clampi(int(arg), 0, 2)], Color(1.0, 0.80, 0.32) if int(arg) < 2 else Color(1.0, 0.36, 0.42), "", ""]
		"down":
			return ["线断偶垮", Color(1.0, 0.86, 0.36), "提线的爪子被拽下来了 · 快打", "破"] if phase < 2 else ["神坠", Color(1.0, 0.86, 0.36), "线断了 · 快打", "破"]
		"ult":
			return ["天罗地网", Color(1.0, 0.30, 0.40), "只有绷紧的金线斩得断", ""]
		"won":
			return ["线断 · 人醒", Color(1.0, 0.88, 0.40), "再没有谁提着谁", "胜"]
		"lost":
			return ["败退", Color(1.0, 0.36, 0.42), "幕落片刻，再来", ""]
		"flee":
			return ["离场", Color.WHITE, "", ""]
	return []


# ====================================================================
# 傀儡：上场 / 断招 / 垮 / 接回去
# ====================================================================

var _busy: Array[String] = []


func _stop_pup(k: String) -> void:
	var q := pup(k)
	q.call("untrack")
	q.set("tilt", Vector3.ZERO)
	q.call("loop", "idle")
	q.call("yank", 1.0)
	_cancel_move()


## 断招：还没打出来的全收掉，喘口气
func _cancel_move() -> void:
	_cancel()
	_clear_free()
	for k in act:
		if not bool(pup(k).get("out")):
			pup(k).call("untrack")
			pup(k).set("tilt", Vector3.ZERO)
			pup(k).call("loop", "idle")
	_busy.clear()
	if state == S.ATTACK:
		state = S.IDLE
		_gap = 0.9


func _clear_free() -> void:
	for n in _free_fx:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_free_fx.clear()
	for c: Cord in cords.duplicate():
		if c.key.begins_with("tmp"):
			cord_drop(c)


func _collapse(k: String, h: int) -> void:
	var q := pup(k)
	q.set("out", true)
	q.set("limp_goal", 1.0)
	q.call("go", Vector3(q.global_position.x, float(q.call("low")) * 0.66, q.global_position.z), 5.0)
	q.call("hold", "100100", 0.4)
	stats2["collapses"] = int(stats2["collapses"]) + 1
	Pf.snd("pg_click", 4.0, 0.6)
	_at(0.45, func() -> void:
		Pf.slam(Vector3(q.global_position.x, 0.0, q.global_position.z), 8.0, 0.8)
		_cam(q.global_position, 0.5))
	var sec := 7.0
	out_left[k] = sec + 1.2
	# 没了配重，那只手被自己的力气拽下来，砸在台上
	var f := _to_god(tgt_pos())
	var at := q.global_position - f * 4.0 + f.cross(Vector3.UP) * (-17.0 if h == 0 else 17.0)
	at = Vector3(at.x, 0.0, at.z)
	var hd := hand(h)
	_hl[h] = _t + sec
	hd.set("shake", 1.0)
	hd.call("pose", "claw", 0.2)
	hd.call("go", at + f * 26.0 + Vector3.UP * 25.0, Hand.facing(-f * 1.0 - Vector3.UP * 0.62, -Vector3.UP), 5.5)
	_at(0.5, func() -> void:
		Pf.slam(at, 9.0, 1.0)
		_cam(at, 0.7)
		hd.set("shake", 0.6)
		hd.call("pose", "limp", 0.5)
		_open_left[h] = sec - 0.5)
	if alive_pups().is_empty():
		_cancel()
		_busy.clear()
		_clear_free()
		state = S.DOWN
		down_left = sec
		downed.emit(sec)
		if act.size() >= 2:
			# 两具同时垮：另一只手也拽下来
			var h2 := 1 - h
			if _open_left[h2] <= 0.0:
				var at2 := at + f.cross(Vector3.UP) * (34.0 if h == 0 else -34.0)
				hand(h2).call("go", at2 + f * 26.0 + Vector3.UP * 25.0, Hand.facing(-f - Vector3.UP * 0.62, -Vector3.UP), 5.0)
				hand(h2).call("pose", "limp", 0.5)
			_open_left[h2] = sec
			_hl[h2] = _t + sec
			for kk in act:
				out_left[kk] = sec + 1.2
		idol.set("shake", 1.0)
		idol.set("tilt", 0.16)


func _tick_out(dt: float) -> void:
	if not alive() or _mode != "" or state == S.SHIFT:
		return
	for k in act:
		if not out_left.has(k):
			continue
		out_left[k] = float(out_left[k]) - dt
		if float(out_left[k]) <= 0.0:
			out_left.erase(k)
			_restring(k)


## 金线重新垂下来一根根接上，傀儡被提起来
func _restring(k: String) -> void:
	var q := pup(k)
	idol.set("tilt", 0.0)
	for h in 2:
		if act.size() == 1 or act[h] == k:
			_open_left[h] = 0.0
			_hl[h] = 0.0
	q.call("string_up", threads)
	Pf.snd("pg_harp", -4.0, 0.9)
	q.call("loop", "idle")
	q.call("go", _front(34.0, 0.0, float(q.call("low")) + 3.0), 2.2)
	_at(1.3, func() -> void: q.call("yank", 1.0))
	if state == S.DOWN:
		_at(1.5, func() -> void:
			if state == S.DOWN:
				state = S.IDLE
				_gap = 0.5)


# ====================================================================
# 想下一招
# ====================================================================

func _tick_brain(dt: float) -> void:
	if tgt() == null:
		return
	_idle_place()
	_gap -= dt
	if _gap <= 0.0:
		var one := str(director.call("force_move")) if director != null and director.has_method("force_move") else ""
		if one == "":
			_choose()
		elif one == "none":
			_gap = 1.0
		elif _ready_for(one):
			attack(one)
		else:
			_gap = 0.3


## 两招之间：傀儡荡回主角和神之间
func _idle_place() -> void:
	for i in act.size():
		var k := act[i]
		var q := pup(k)
		if bool(q.get("out")):
			continue
		var sd := (15.0 * _step_side) if act.size() == 1 else (-19.0 if i == 0 else 19.0)
		if act.size() == 2 and alive_pups().size() == 1:
			sd *= 0.4
		var y: float = {"golem": float(q.call("low")) + 1.6, "eye": 15.0, "dragon": 16.0}[k]
		q.call("go", _front(33.0, sd, y), 1.7)
		_face(q, tgt_pos())
	if phase >= 2 and body != null:
		body.set("gpos", _front(24.0, 6.0 + 6.0 * _step_side, 3.5))
		body.call("face", _flat(tgt_pos() - body.global_position))


func _face(q: Node3D, p: Vector3) -> void:
	var d := _flat(p - q.global_position)
	q.set("yaw_goal", atan2(-d.x, -d.z))


## 这一招现在放得出来吗（要用的傀儡 / 手还在）
func _ready_for(nm: String) -> bool:
	if act_of(nm) != phase:
		return false
	var al := alive_pups()
	match nm:
		"cross", "duet":
			return al.size() >= 2
		"gaze", "guillotine":
			return al.has("eye")
		"breath", "dive":
			return al.has("dragon")
		"clap":
			return _dead_hand[0] <= 0.0 and _dead_hand[1] <= 0.0
		"palm", "flick", "needle", "harp":
			return _dead_hand[0] <= 0.0 or _dead_hand[1] <= 0.0
	return not al.is_empty()


func _weights(_d: float, _alt: float) -> Dictionary:
	if phase == 0:
		var g := pup("golem")
		var w := {"swing": 2.2, "web": 1.3}
		if _has(g, "arm_l") or _has(g, "arm_r"):
			w["slam"] = 3.4
		if _has(g, "back"):
			w["sweep"] = 2.6
		if _has(g, "knee"):
			w["stomp"] = 2.6
		return w
	if phase == 1:
		var al := alive_pups()
		if al.size() >= 2:
			return {"cross": 3.4, "duet": 2.2, "gaze": 1.3, "breath": 1.3, "dive": 1.2, "guillotine": 1.4}
		if al.is_empty():
			return {}
		return {"gaze": 1.5, "guillotine": 2.0} if al[0] == "eye" else {"breath": 1.6, "dive": 2.0}
	var d0 := _dead_hand[0] > 0.0
	var d1 := _dead_hand[1] > 0.0
	if d0 and d1:
		return {}
	var w2 := {"palm": 2.6, "flick": 2.2, "needle": 1.6, "harp": 1.6}
	if not d0 and not d1:
		w2["clap"] = 3.0
	return w2


func _has(q: Node3D, key: String) -> bool:
	return int((q.call("line", key) as RefCounted).get("st")) != L.CUT


func _start(nm: String, cd: float, who: Array) -> String:
	_begin(nm, cd)
	_busy.assign(who)
	var tag := "%s%d" % [nm, _n]
	return tag


func _finish(sec: float) -> void:
	var n := _n
	_at(sec, func() -> void:
		if state == S.ATTACK and _n == n:
			state = S.IDLE
			atk = ""
			_busy.clear()
			_step_side = -_step_side
			_gap = gap[mini(phase, 2)] * randf_range(0.8, 1.2) * (0.6 if phase == 1 and alive_pups().size() < 2 else 1.0)
			for k in act:
				if not bool(pup(k).get("out")):
					pup(k).call("loop", "idle")
					pup(k).set("tilt", Vector3.ZERO))


var ring_hint := {}      # 最近一圈贴地波（自检的会打玩家看它）

func _say(how: String, at: float, p: Vector3, r: float, dir := Vector3.ZERO) -> void:
	hint = {"how": how, "at": _t + at, "p": p, "r": r, "dir": dir, "cut": hint.get("cut", -9.0)}


# ---------- 判定 ----------

func _in_disc(c: Vector3, r: float, y0: float, y1: float) -> bool:
	var p := player.global_position
	return _hd(p, c) < r and p.y >= y0 - 1.0 and p.y < y1


func _seg_d(p: Vector3, a: Vector3, b: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p)


## 贴地的环（跳起来躲）
func _ring(c: Vector3, r0: float, v: float, tag: String, dmg := 12.0, life := 1.2) -> void:
	c.y = 0.0
	ring_hint = {"c": c, "r0": r0, "v": v, "t": _t, "life": life}
	var w := Pf.shock(c, r0, v, 1.6, life)
	BkFx.run(life, func(_nd: Node3D, t: float, _dt: float) -> void:
		var pp := player.global_position
		if absf(_hd(pp, c) - (r0 + v * t)) < 1.5 and pp.y < 1.9:
			_hit(tag, {"dmg": dmg, "heavy": false, "kb": 12.0, "launch": "up", "jump": true}, Vector3(c.x, pp.y, c.z)))
	if w == null:
		return


func _sigil(p: Vector3, r: float, dur: float, opts := {}) -> void:
	_live(Nv.sigil(Vector3(p.x, 0.0, p.z), r, dur, opts))


# ====================================================================
# 第一幕：晶渊巨像 —— 一具傀儡，把「看绷线」教会
# ====================================================================

## 提腕砸：手先把它的胳膊高高提起来（手势「提」），再砸；拳头卡在台面里拔不出来 —— 腕上那根线绷得笔直
func _a_slam() -> void:
	var tag := _start("slam", 3.0, ["golem"])
	var g := pup("golem")
	var h := 1 if (_has(g, "arm_r") and (_n % 2 == 0 or not _has(g, "arm_l"))) else 0
	var key := "arm_l" if h == 0 else "arm_r"
	var tp := _ground_tgt(0.12)
	var f := _flat(tp - g.global_position)
	var t_imp := 1.15
	var home := _hand_home(h)
	_hand(h, (home[0] as Vector3) + Vector3(0, 20.0, 6.0), home[1], "lift", t_imp - 0.18, 7.0, 0.2)
	_at(t_imp - 0.2, func() -> void:
		hand(h).call("go", (home[0] as Vector3) + Vector3(0, -16.0, 22.0), home[1], 11.0)
		hand(h).call("pose", "grab", 0.1)
		_hl[h] = _t + 1.9)
	g.set("yaw_goal", atan2(-f.x, -f.z))
	g.set("yaw_rate", 7.0)
	var gp := tp - f * 17.0 - f.cross(Vector3.UP) * 3.2
	g.call("go", Vector3(gp.x, float(g.call("low")) + 5.0, gp.z), 4.2)
	g.call("play", "110390", 0.93, 1.28 - 0.93 * t_imp)
	g.call("yank", 0.8)
	_sigil(tp, 9.0, t_imp)
	_say("side", t_imp, tp, 9.0)
	_at(t_imp - 0.40, func() -> void: _tense("golem", [key], 0.40 + 1.65))
	_at(t_imp - 0.18, func() -> void: g.call("go", Vector3(gp.x, float(g.call("low")), gp.z), 12.0))
	_at(t_imp, func() -> void:
		Pf.slam(tp, 9.0)
		_cam(tp, 0.6)
		if _in_disc(tp, 9.0, 0.0, 10.0):
			_hit(tag, {"dmg": 22.0, "heavy": true, "kb": 26.0, "launch": "up"}, tp)
		_ring(tp, 1.0, 26.0, tag + "r", 10.0, 1.3)
		g.call("hold", "110390", 1.34)
		g.set("tilt", Vector3(-0.14, 0.0, 0.0)))
	_at(t_imp + 1.3, func() -> void:
		g.call("play", "110390", 1.0, 1.4)
		g.set("tilt", Vector3.ZERO)
		g.set("yaw_rate", 3.0))
	_finish(t_imp + 2.0)


## 拨身旋扫：两根指头一拨，整个身子陀螺一样转两圈 —— 第一圈弯着腰贴地扫（跳），第二圈被拎起来高高地扫（站着别动）；脊背的线从头绷到尾
func _a_sweep() -> void:
	var tag := _start("sweep", 5.0, ["golem"])
	var g := pup("golem")
	var c := _front(13.0)
	var t0 := 1.05
	var t1 := 1.95
	var R := 27.0
	for h in 2:
		var home := _hand_home(h)
		_hand(h, (home[0] as Vector3) + Vector3(0, 6.0, 12.0), home[1], "pluck", t1 + 1.2, 6.0, 0.25)
	g.call("go", Vector3(c.x, float(g.call("low")), c.z), 3.6)
	g.call("hold", "100105", 0.45)
	g.set("tilt", Vector3(-0.42, 0.0, 0.0))
	_sigil(c, R, t0, {"kind": 1})
	_say("jump", t0, c, R)
	_at(t0 - 0.45, func() -> void: _tense("golem", ["back"], 0.45 + (t1 - t0) + 1.35))
	var spin := func(dur: float) -> void:
		var y0 := float(g.get("yaw"))
		g.set("yaw_rate", TAU / dur)
		for i in 3:
			_at(dur * float(i) / 3.0, func() -> void: g.set("yaw_goal", y0 + TAU * float(i + 1) / 3.0 - 0.01))
		Pf.snd("pg_harp", -5.0, 1.2)
	_at(t0 - 0.05, func() -> void:
		g.call("play", "100105", 1.4, 0.8)
		spin.call(0.42))
	_at(t0, func() -> void:
		_slash_ring(c, R, 1.5)
		Sfx.play("boss_cg_sweep", 0.0, 1.1)
		_cam(c, 0.35)
		if _in_disc(c, R, 0.0, 2.6):
			_hit(tag + "a", {"dmg": 16.0, "heavy": true, "kb": 26.0, "launch": "fwd"}, c))
	_at(t0 + 0.1, func() -> void:
		if _in_disc(c, R, 0.0, 2.4):
			_hit(tag + "a", {"dmg": 16.0, "heavy": true, "kb": 26.0, "launch": "fwd"}, c)
		g.call("go", Vector3(c.x, float(g.call("low")) + 7.0, c.z), 6.0)
		g.set("tilt", Vector3(0.22, 0.0, 0.0))
		_live(Nv.warn_cyl(c, R, 6.0, 9.5, t1 - t0 - 0.1))
		_say("ground", t1 - t0 - 0.1, c, R))
	_at(t1 - 0.05, func() -> void:
		g.call("play", "100105", 1.4, 0.8)
		spin.call(0.42))
	_at(t1, func() -> void:
		_slash_ring(c, R, 12.0)
		_slash_ring(c, R * 0.86, 17.0)
		Sfx.play("boss_cg_sweep", 0.0, 1.25)
		if _in_disc(c, R, 5.5, 27.0):
			_hit(tag + "b", {"dmg": 18.0, "heavy": true, "kb": 28.0, "launch": "fwd"}, c + Vector3.UP * 10.0))
	_at(t1 + 0.35, func() -> void:
		g.call("go", Vector3(c.x, float(g.call("low")), c.z), 5.0)
		g.call("hold", "100105", 1.5))
	_at(t1 + 1.3, func() -> void: g.set("yaw_rate", 3.0))
	_finish(t1 + 1.5)


func _slash_ring(c: Vector3, r: float, y: float) -> void:
	for i in 2:
		var a := _t * 3.0 + PI * float(i)
		Nv.slash(Vector3(c.x, y, c.z), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, randf_range(-0.04, 0.04)), r, PI * 1.05, 0.16, 0.30, 0.10)
	Nv.ring(Vector3(c.x, 0.1, c.z), r * 0.5, r * 1.1, 0.45, 3.0, 0.7)


## 连跺：提起来、砸下去，三连；前两脚各推一圈贴地环，第三脚陷进台面 —— 膝上的线绷着往外拔
func _a_stomp() -> void:
	var tag := _start("stomp", 6.0, ["golem"])
	var g := pup("golem")
	var lo := float(g.call("low"))
	for h in 2:
		var home := _hand_home(h)
		_hand(h, home[0], home[1], "lift", 4.6, 5.0, 0.3)
	g.call("play", "100109", 0.8)
	var t := 0.95
	for i in 3:
		var T := t + 0.98 * float(i)
		_at(T - 0.95 if i > 0 else 0.0, func() -> void:
			# 双手一提，巨像被拎上半空
			var from := g.global_position
			var tp := _ground_tgt(0.10)
			var f := _flat(tp - from)
			var d := minf(_hd(tp, from), 60.0)
			var to := Vector3(from.x, 0.0, from.z) + f * d
			if i == 0:
				to = _front(9.0)
			g.call("yank", 0.8)
			g.set("yaw_goal", atan2(-f.x, -f.z))
			Pf.snd("pg_click", 0.0, 0.8)
			_sigil(to, 8.0, 0.93)
			_say("side" if i < 2 else "side", 0.95, to, 8.0)
			for h in 2:
				hand(h).call("go", (_hand_home(h)[0] as Vector3) + Vector3(0, 18.0, 0), _hand_home(h)[1], 7.0)
			g.call("track", func(u: float) -> Vector3:
				var e := u * u * (3.0 - 2.0 * u)
				var y := lo + 20.0 * (sin(minf(u / 0.62, 1.0) * PI * 0.5) if u < 0.62 else 1.0 - pow((u - 0.62) / 0.38, 2.4))
				return Vector3(lerpf(from.x, to.x, e), y, lerpf(from.z, to.z, e)), 0.95)
			_at(0.95, func() -> void:
				var c := Vector3(to.x, 0.0, to.z)
				Pf.slam(c, 8.0, 0.9)
				_cam(c, 0.55)
				if _in_disc(c, 8.0, 0.0, 12.0):
					_hit(tag + "s%d" % i, {"dmg": 18.0, "heavy": true, "kb": 22.0, "launch": "up"}, c)
				if i < 2:      # 第三脚陷进台面，不推波：正好凑上去斩
					_ring(c, 1.0, 26.0, tag + "r%d" % i, 9.0, 1.2)
				for h in 2:
					hand(h).call("go", (_hand_home(h)[0] as Vector3) - Vector3(0, 10.0, 0), _hand_home(h)[1], 9.0)
				if i == 2:
					g.set("tilt", Vector3(-0.20, 0.0, 0.10))
					for h in 2:
						hand(h).call("pose", "grab", 0.2)))
	_at(t + 1.96 - 0.35, func() -> void: _tense("golem", ["knee"], 0.35 + 1.75))
	_finish(t + 1.96 + 2.0)


## 悬摆：拽到一边、松手 —— 整具巨像当摆锤扫过全场；到头猛地一顿，身上剩下的线全绷直
func _a_swing() -> void:
	var tag := _start("swing", 7.0, ["golem"])
	var g := pup("golem")
	var lo := float(g.call("low"))
	var sd := 1.0 if _n % 2 == 0 else -1.0
	var side := _to_god(tgt_pos()).cross(Vector3.UP) * sd
	var a := _ground_tgt() + side * 46.0 + _to_god(tgt_pos()) * 10.0
	a = Vector3(clampf(a.x, -R_STAGE, R_STAGE), lo + 24.0, clampf(a.z, -R_STAGE, R_STAGE))
	g.call("go", a, 3.4)
	g.call("hold", "100105", 0.35)
	g.set("tilt", Vector3(0.0, 0.0, 0.5 * sd))
	for h in 2:
		var home := _hand_home(h)
		_hand(h, (home[0] as Vector3) + side * 40.0 + Vector3(0, 8, 0), home[1], "grab", 1.2, 5.0, 0.3)
	var st := {}
	_at(0.85, func() -> void:
		var tp := _ground_tgt(0.15)
		var f := _flat(tp - a)
		var b := tp + f * 34.0
		var bl := Vector2(b.x, b.z).limit_length(R_STAGE)
		b = Vector3(bl.x, 0.0, bl.y)
		st["b"] = b
		st["f"] = f
		var a0 := Vector3(a.x, 0.0, a.z)
		var sx := f.cross(Vector3.UP) * 8.0
		_live(Nv.line(a0 + sx + Vector3.UP * 0.4, b + sx + Vector3.UP * 0.4, 0.62, 0.30, 0.3))
		_live(Nv.line(a0 - sx + Vector3.UP * 0.4, b - sx + Vector3.UP * 0.4, 0.62, 0.30, 0.3))
		_sigil(tp, 9.0, 0.62, {"kind": 2})
		_say("side", 0.72, tp, 9.0, f.cross(Vector3.UP)))
	_at(1.25, func() -> void:
		var b: Vector3 = st["b"]
		var f: Vector3 = st["f"]
		var p0 := g.global_position
		Sfx.play("fist_rush", 1.0, 0.6)
		for h in 2:
			_hand(h, (_hand_home(h)[0] as Vector3) - side * 46.0, _hand_home(h)[1], "pluck", 2.4, 4.6, 0.15)
		g.set("yaw_goal", atan2(-f.x, -f.z))
		g.set("yaw_rate", 9.0)
		g.set("tilt", Vector3(-0.5, 0.0, 0.0))
		g.call("track", func(u: float) -> Vector3:
			var e := u * u * (3.0 - 2.0 * u)
			var y := lo - 2.0 + (p0.y - lo + 2.0) * pow(absf(1.0 - u * 1.6) if u < 0.625 else 0.0, 2.0) + 12.0 * pow(maxf((u - 0.625) / 0.375, 0.0), 2.0)
			return Vector3(lerpf(p0.x, b.x, e), y, lerpf(p0.z, b.z, e)), 0.95, func() -> void:
				g.call("yank", 1.6)
				_cam(g.global_position, 0.5))
		_run_hit(0.95, func() -> void:
			if _hd(player.global_position, g.global_position) < 8.5 and player.global_position.y < g.global_position.y + 10.0:
				_hit(tag, {"dmg": 24.0, "heavy": true, "kb": 36.0, "launch": "fwd", "dir": (f + Vector3.UP * 0.5).normalized()}, g.global_position)
			Nv.embers(g.global_position, 5.0, 2, 0.5, 1.0, 0.8)))
	_at(2.02, func() -> void: _tense("golem", [], 1.75))
	_at(3.3, func() -> void:
		g.set("tilt", Vector3.ZERO)
		g.set("yaw_rate", 3.0))
	_finish(3.95)


## 一段时间里每帧判（挂在 Boss 时钟上，断招时一起停）
func _run_hit(sec: float, fn: Callable) -> Node3D:
	var n := Nv.run(sec, func(_nd: Node3D, _t2: float, _dt: float) -> void: fn.call())
	_live(n)
	return n


## 缠丝：五指一弹，五根红丝钉向主角脚下；中了就缠身（减速，攻三下 / 闪开挣脱）。收丝时傀儡背上那根也跟着绷一下
func _a_web() -> void:
	var tag := _start("web", 8.0, ["golem"])
	_web_cast(tag, _n % 2)
	_at(1.0, func() -> void: _tense("golem", ["back"] if _n % 3 == 0 else [], 1.35))
	_finish(2.5)


func _web_cast(tag: String, h: int) -> void:
	var home := _hand_home(h)
	_hand(h, (home[0] as Vector3) + Vector3(0, 0, 18.0), home[1], "flick0", 2.2, 6.0, 0.2)
	var tp := _ground_tgt(0.2)
	var rt := _to_god(tp).cross(Vector3.UP)
	_say("side", 0.8, tp, 9.0, rt)
	for i in 5:
		var q := tp + rt * (float(i) - 2.0) * 4.2 + _to_god(tp) * (randf_range(-3.0, 3.0) if i != 2 else 0.0)
		var a: Vector3 = hand(h).call("tip", i)
		_live(Nv.line(a, q, 0.75, 0.22, 0.06, Pf.PAL_GOD))
		_at(0.75 + 0.03 * float(i), func() -> void:
			var th: RefCounted = threads.call("make", q, hand(h).call("tip", i), 0.05)
			th.set("red", 1.0)
			th.set("taut", 1.0)
			th.set("heat", 1.0)
			th.set("life", 1.1)
			Nv.flare(q + Vector3.UP * 0.4, 2.0, 0.2, {"spikes": 1.0, "rays": 0.3, "power": 0.5})
			_run_hit(0.12, func() -> void:
				if _seg_d(player.center(), q, hand(h).call("tip", i)) < 1.4 and _hit(tag, {"dmg": 5.0, "heavy": false, "kb": 2.0}, q):
					director.call("snare", 1.9, q)))
	_at(0.72, func() -> void:
		hand(h).call("pose", "flick1", 0.08)
		Pf.snd("pg_harp_dn", -2.0, 1.3))


# ====================================================================
# 第二幕：渊瞳（左手）+ 烛阴（右手）
# ====================================================================

## 交错对撞：两只手把两具傀儡拉到两边，对准你一合 —— 最后一刻躲开，它们撞在一起，线缠成死结，全都能斩
func _a_cross() -> void:
	var tag := _start("cross", 7.0, ["eye", "dragon"])
	var e := pup("eye")
	var d := pup("dragon")
	var f := _to_god(tgt_pos())
	var rt := f.cross(Vector3.UP)
	var base := _ground_tgt()
	var pa := base - rt * 44.0 + f * 12.0 + Vector3.UP * 15.0
	var pb := base + rt * 44.0 + f * 12.0 + Vector3.UP * 15.0
	e.call("go", _clamp3(pa), 3.2)
	d.call("go", _clamp3(pb), 3.2)
	d.call("loop", "100101", 1.2)
	e.call("hold", "110308", 1.0)
	for h in 2:
		var home := _hand_home(h)
		var sd := -1.0 if h == 0 else 1.0
		_hand(h, (home[0] as Vector3) + Vector3(sd * 30.0, 4.0, 10.0), Hand.facing(Vector3(-sd * 0.5, -0.1, 1.0), Vector3(-sd, -0.4, 0.0)), "press", 1.15, 4.5, 0.3)
	Sfx.play("fj_warn", -6.0, 0.8)
	var st := {}
	_at(0.92, func() -> void:
		var tp := _ground_tgt(0.06)
		st["p"] = tp
		_sigil(tp, 9.5, 0.62)
		_live(Nv.line(Vector3(e.global_position.x, 1.0, e.global_position.z), tp + Vector3.UP, 0.6, 0.35, 0.1, Pf.PAL_ICE))
		_live(Nv.line(Vector3(d.global_position.x, 1.0, d.global_position.z), tp + Vector3.UP, 0.6, 0.35, 0.1))
		_say("late", 0.60, tp, 9.5))
	_at(1.16, func() -> void:
		var tp: Vector3 = st["p"]
		for h in 2:
			var home := _hand_home(h)
			var sd := -1.0 if h == 0 else 1.0
			_hand(h, Vector3(tp.x + sd * 9.0, maxf((home[0] as Vector3).y - 6.0, 44.0), tp.z - 62.0), Hand.facing(Vector3(-sd * 0.2, -0.2, 1.0), Vector3(-sd, -0.2, 0.0)), "clap", 3.6, 8.0, 0.1)
		for q: Node3D in [e, d]:
			var p0 := q.global_position
			var sgn := -1.0 if q == e else 1.0
			var to := tp + rt * sgn * 3.8 + Vector3.UP * (7.6 if q == e else 11.5)
			_face(q, tp)
			q.set("yaw_rate", 12.0)
			q.call("track", func(u: float) -> Vector3: return p0.lerp(to, u * u), 0.36)
		Sfx.play("fist_rush", 2.0, 0.8))
	_at(1.52, func() -> void:
		var tp: Vector3 = st["p"]
		var dist := _hd(player.global_position, tp)
		# 用闪避的无敌穿过去也算躲开（地面闪只有三米，出不了圈）
		if dist < 9.0 and player.global_position.y < 22.0 and _hit(tag, {"dmg": 26.0, "heavy": true, "kb": 30.0, "launch": "up"}, tp):
			Pf.slam(tp, 9.0)
			_cam(tp, 0.6)
			_finish(1.0)
		elif dist < 34.0:
			_tangle(tp)
		else:
			# 躲得太早：两具从对方身边滑过去
			for q: Node3D in [e, d]:
				q.call("go", _clamp3(q.global_position + (rt if q == e else -rt) * 34.0), 3.0)
			_finish(0.9))


func _tangle(tp: Vector3) -> void:
	stats2["tangles"] = int(stats2["tangles"]) + 1
	var c := tp + Vector3.UP * 9.5
	Pf.slam(tp, 10.0, 1.2)
	Pf.porcelain(c, 22, 26.0, 1.1)
	Pf.burst(c, 12.0, 34)
	Nv.flare(c, 15.0, 0.32, {"rays": 1.2, "spikes": 1.0, "streak": 0.9, "power": 0.8})
	Sfx.play("guard_break", 3.0, 0.8)
	Sfx.play("shatter", 0.0, 0.7)
	ComicSfx.pop(c + Vector3.UP * 8.0, "CRASH!", {"size": 1.6, "tilt": -0.12})
	Combat.hitstop(0.12, 0.0)
	_cam(tp, 0.9)
	_lose(TANGLE_K * max_hp, c)
	if not alive() or state == S.SHIFT:
		return
	var e := pup("eye")
	var d := pup("dragon")
	e.call("go", c + Vector3(-5.0, -1.0, 0.0), 5.0)
	d.call("go", c + Vector3(5.0, 1.0, 1.0), 5.0)
	e.set("tilt", Vector3(0.3, 0.0, 0.6))
	d.set("tilt", Vector3(-0.2, 0.0, -0.5))
	d.call("play", "100107", 0.7)
	# 线缠成一团：两只手交叉着扯，怎么也扯不开
	for h in 2:
		var sd := -1.0 if h == 0 else 1.0
		_hand(h, Vector3(tp.x - sd * 14.0, 54.0 + 6.0 * float(h), tp.z - 66.0), Hand.facing(Vector3(sd * 0.35, -0.2, 1.0), Vector3(sd * 0.3, -1.0, 0.0)), "grab", 3.6, 6.0, 0.2)
	_at(0.12, func() -> void: _tense("eye", [], 3.3))
	_at(0.18, func() -> void: _tense("dragon", [], 3.3))
	for i in 4:
		_at(0.5 + 0.7 * float(i), func() -> void:
			e.call("yank", 0.9, Vector3(-0.6, 0.6, -0.3))
			d.call("yank", 0.9, Vector3(0.6, 0.6, -0.3))
			for h in 2:
				hand(h).set("shake", 0.8)
			Pf.snd("pg_click", -2.0, randf_range(0.8, 1.1)))
	_finish(3.7)


static func _clamp3(p: Vector3) -> Vector3:
	var f := Vector2(p.x, p.z).limit_length(R_STAGE)
	return Vector3(f.x, p.y, f.y)


## 上下手：左手让渊瞳一下一下砸地推环（跳），右手让烛阴甩尾横扫半空（别跳）—— 跳、站、跳、站，踩着节拍
func _a_duet() -> void:
	var tag := _start("duet", 8.0, ["eye", "dragon"])
	var e := pup("eye")
	var d := pup("dragon")
	var ce := _front(20.0, -13.0)
	var cd2 := _front(17.0, 12.0)
	e.call("go", ce + Vector3.UP * 24.0, 3.0)
	d.call("go", cd2 + Vector3.UP * 17.0, 3.0)
	e.call("hold", "110308", 1.0)
	var beat := 0.86
	for i in 2:
		var T := 1.1 + beat * 2.0 * float(i)
		_at(T - 0.55, func() -> void:
			_sigil(ce, 7.5, 0.55)
			_hand(0, (_hand_home(0)[0] as Vector3) + Vector3(0, 12, 0), _hand_home(0)[1], "lift", 0.4, 8.0, 0.15)
			_say("jump", 0.55 + 0.32, ce, 60.0))
		_at(T - 0.16, func() -> void:
			e.call("go", ce + Vector3.UP * float(e.call("low")), 16.0)
			_hand(0, (_hand_home(0)[0] as Vector3) - Vector3(0, 12, 0), _hand_home(0)[1], "press", 0.5, 12.0, 0.08))
		_at(T, func() -> void:
			Pf.slam(ce, 7.5, 0.8)
			_cam(ce, 0.4)
			_ring(ce, 3.0, 32.0, tag + "r%d" % i, 11.0, 1.2)
			if _in_disc(ce, 7.5, 0.0, 14.0):
				_hit(tag + "s%d" % i, {"dmg": 16.0, "heavy": true, "kb": 20.0, "launch": "up"}, ce)
			e.call("go", ce + Vector3.UP * 22.0, 4.0))
		var T2 := T + beat
		_at(T2 - 0.6, func() -> void:
			_live(Nv.warn_cyl(cd2, 30.0, 5.5, 9.0, 0.6))
			_hand(1, (_hand_home(1)[0] as Vector3) + Vector3(14, 0, 8), _hand_home(1)[1], "pluck", 0.9, 8.0, 0.15)
			_say("ground", 0.6, cd2, 30.0))
		_at(T2 - 0.06, func() -> void:
			d.call("play", "110056", 1.4, 2.9)
			d.set("yaw_rate", 16.0)
			d.set("yaw_goal", float(d.get("yaw")) + PI * 0.98)
			_at(0.2, func() -> void: d.set("yaw_goal", float(d.get("yaw")) + PI * 0.98)))
		_at(T2, func() -> void:
			_slash_ring(cd2, 30.0, 10.0)
			_slash_ring(cd2, 25.0, 15.0)
			Sfx.play("boss_td_tail", 0.0, 1.1)
			if _in_disc(cd2, 30.0, 5.0, 27.0):
				_hit(tag + "t%d" % i, {"dmg": 16.0, "heavy": true, "kb": 24.0, "launch": "fwd"}, cd2 + Vector3.UP * 10.0))
	var tl := 1.1 + beat * 3.0
	_at(tl + 0.05, func() -> void:
		e.call("go", ce + Vector3.UP * float(e.call("low")), 9.0)
		_tense("eye", ["top" if _n % 2 == 0 else "side"], 1.8)
		_tense("dragon", ["tail" if _n % 2 == 0 else "head"], 1.8))
	_at(tl + 1.6, func() -> void: d.set("yaw_rate", 3.0))
	_finish(tl + 2.0)


## 凝视：眼被线扯开，一道光从左扫到右，扫过你站的地方；扫的时候眼后那根线一直绷着 —— 斩了它，光当场灭
func _a_gaze() -> void:
	var tag := _start("gaze", 7.0, ["eye"])
	var e := pup("eye")
	var p := _front(34.0, -8.0, 15.0)
	e.call("go", p, 3.6)
	e.call("play", "100105", 2.1 / 1.0, 0.0)
	_hand(0, _hand_home(0)[0], _hand_home(0)[1], "flick1", 3.4, 5.0, 0.3)
	var sd := 1.0 if _n % 2 == 0 else -1.0
	var st := {"a": 0.0}
	var t0 := 1.05
	var dur := 1.35
	var aim := func(u: float) -> Vector3:
		var b: Vector3 = st["b"]
		var f := _flat(b - e.global_position)
		var rr := _hd(b, e.global_position)
		var ang := lerpf(-0.75, 0.75, u) * sd
		return Vector3(e.global_position.x, 0.0, e.global_position.z) + f.rotated(Vector3.UP, ang) * (rr + 2.0) + Vector3.UP * 0.6
	_at(0.35, func() -> void:
		st["b"] = _ground_tgt()
		var m := e.call("muzzle") as Vector3
		_live(Nv.gather(m, 9.0, t0 - 0.35))
		_live(Nv.line(m, aim.call(0.0), t0 - 0.35, 0.4, 0.05, Pf.PAL_ICE))
		# 扫过的弧线先画在地上
		for i in 7:
			_live(Nv.line((aim.call(float(i) / 7.0) as Vector3), (aim.call(float(i + 1) / 7.0) as Vector3), t0 - 0.35 + dur * float(i) / 7.0, 0.30, 0.1, Pf.PAL_ICE))
		_say("beam", t0 - 0.35 + dur * 0.5, st["b"], 5.0, Vector3.UP))
	_at(t0, func() -> void:
		Sfx.play("boss_td_laser", 0.0, 1.1)
		var bm := Nv.beam(func() -> Vector3: return e.call("muzzle"), func() -> Vector3: return aim.call(float(st["a"])), 1.5, dur, {"pal": Pf.PAL_ICE, "mouth": true})
		_live(bm)
		bm.tree_exiting.connect(func() -> void: st["off"] = true)
		_tense("eye", ["low"], dur + 1.25)
		var acc := {"t": 0.0}
		var rn := Nv.run(dur, func(_nd: Node3D, t: float, dt: float) -> void:
			st["a"] = clampf(t / dur, 0.0, 1.0)
			var q: Vector3 = aim.call(float(st["a"]))
			_face(e, q)
			e.set("yaw_rate", 8.0)
			acc["t"] = float(acc["t"]) + dt
			if float(acc["t"]) > 0.05:
				acc["t"] = 0.0
				Nv.sparks(q, 5, 16.0, 0.5, Vector3.UP, 0.9, 0.5, -20.0)
				Nv.emit(Nv.FLAME, q, Vector3.UP * 3.0, 0.5, 2.0, 3.0, 0.6, 1.0, 2.0)
			if _seg_d(player.center(), e.call("muzzle"), q) < 2.3:
				_hit(tag, {"dmg": 16.0, "heavy": true, "kb": 16.0, "launch": "up"}, e.global_position))
		_live(rn))
	_finish(t0 + dur + 1.4)


## 铡刀：碎晶合拢成一把铡刀，提到你头顶，连落三刀；第三刀卡在台面里
func _a_guillotine() -> void:
	var tag := _start("guillotine", 6.0, ["eye"])
	var e := pup("eye")
	e.call("play", "110308", 1.3)
	var T := 0.95
	for i in 3:
		_at(T - 0.95 + 0.82 * float(i), func() -> void:
			var lead := 0.95 if i == 0 else 0.82
			var tp := _ground_tgt(0.18)
			_sigil(tp, 6.5, lead)
			_say("side", lead, tp, 6.5)
			e.call("go", tp + Vector3.UP * 33.0, 7.0)
			e.call("hold", "110308", 1.0)
			_hand(0, tp + Vector3(-8.0, 78.0, -62.0), Hand.facing(Vector3(0, -0.45, 1), Vector3.DOWN), "lift", lead, 6.0, 0.15)
			_at(lead - 0.17, func() -> void:
				var p0 := e.global_position
				var to := tp + Vector3.UP * float(e.call("low"))
				_hand(0, tp + Vector3(-8.0, 52.0, -62.0), Hand.facing(Vector3(0, -0.45, 1), Vector3.DOWN), "press", 1.6, 12.0, 0.06)
				e.call("track", func(u: float) -> Vector3: return p0.lerp(to, u * u), 0.17))
			_at(lead, func() -> void:
				Pf.slam(tp, 6.5, 0.8)
				_cam(tp, 0.45)
				Sfx.play("ice_spike", 2.0, 0.6)
				if _in_disc(tp, 6.5, 0.0, 16.0):
					_hit(tag + str(i), {"dmg": 17.0, "heavy": true, "kb": 20.0, "launch": "up"}, tp)))
	var tl := T + 1.64
	_at(tl - 0.3, func() -> void: _tense("eye", ["top"] if _n % 2 == 0 else ["side"], 0.3 + 1.7))
	_at(tl + 0.3, func() -> void: e.call("yank", 0.8))
	_at(tl + 0.9, func() -> void: e.call("yank", 1.0))
	_finish(tl + 1.9)


## 吐息：龙头被线扯着从一边甩到另一边，火跟着扫过去；龙首那根线全程绷着
func _a_breath() -> void:
	var tag := _start("breath", 7.0, ["dragon"])
	var d := pup("dragon")
	var sd := 1.0 if _n % 2 == 0 else -1.0
	var p := _front(30.0, 6.0, 16.0)
	d.call("go", p, 3.6)
	d.call("play", "110056", 1.0, 0.5)
	_hand(1, _hand_home(1)[0], _hand_home(1)[1], "pluck", 3.6, 5.0, 0.3)
	var t0 := 1.05
	var dur := 1.5
	var st := {"u": 0.0, "b": _ground_tgt()}
	var aim := func(u: float) -> Vector3:
		var b: Vector3 = st["b"]
		var f := _flat(b - d.global_position)
		return Vector3(d.global_position.x, 0.0, d.global_position.z) + f.rotated(Vector3.UP, lerpf(-0.85, 0.85, u) * sd) * (_hd(b, d.global_position) + 3.0) + Vector3.UP * 0.8
	_at(0.35, func() -> void:
		st["b"] = _ground_tgt()
		_live(Nv.gather(d.call("muzzle"), 8.0, t0 - 0.35))
		var m := d.global_position
		_live(Nv.line(Vector3(m.x, 1.0, m.z), aim.call(0.0), t0 - 0.35, 0.5, 0.1))
		_live(Nv.line(Vector3(m.x, 1.0, m.z), aim.call(1.0), t0 - 0.35 + dur, 0.35, 0.1))
		_say("beam", t0 - 0.35 + dur * 0.5, st["b"], 6.0, Vector3.UP))
	_at(t0, func() -> void:
		Sfx.play("boss_td_fireball", 0.0, 0.8)
		_live(Nv.beam(func() -> Vector3: return d.call("muzzle"), func() -> Vector3: return aim.call(float(st["u"])), 3.0, dur, {"taper": 0.25, "heat": 0.75}))
		_tense("dragon", ["head"], dur + 1.25)
		_live(Nv.run(dur, func(_nd: Node3D, t: float, _dt: float) -> void:
			st["u"] = clampf(t / dur, 0.0, 1.0)
			var q: Vector3 = aim.call(float(st["u"]))
			_face(d, q)
			d.set("yaw_rate", 8.0)
			Sfx.loop("pg_breath", "boss_td_breath_loop", -2.0)
			if randf() < 0.5:
				var r0 := (d.call("muzzle") as Vector3).lerp(q, randf_range(0.3, 1.0))
				Nv.puff(r0, Vector3.UP * 4.0, 0.6, 2.0, 3.6, 0.6)
			if _seg_d(player.center(), d.call("muzzle"), q) < 2.6:
				_hit(tag, {"dmg": 16.0, "heavy": true, "kb": 18.0, "launch": "fwd"}, d.global_position))))
	_finish(t0 + dur + 1.45)


## 俯冲：拉到高处，斜着穿过你站的地方，落地拖出一道；两片翅膀的线全绷着往回拽
func _a_dive() -> void:
	var tag := _start("dive", 7.0, ["dragon"])
	var d := pup("dragon")
	var sd := 1.0 if _n % 2 == 0 else -1.0
	var f0 := _to_god(tgt_pos())
	var rt := f0.cross(Vector3.UP) * sd
	var up := _clamp3(_ground_tgt() + rt * 42.0 + f0 * 26.0) + Vector3.UP * 46.0
	d.call("go", up, 3.4)
	d.call("loop", "100101", 1.4)
	_hand(1, (_hand_home(1)[0] as Vector3) + Vector3(0, 22, 0), _hand_home(1)[1], "lift", 1.0, 6.0, 0.25)
	var st := {}
	_at(0.75, func() -> void:
		var tp := _ground_tgt(0.15)
		var f := _flat(tp - up)
		var b := _clamp3(tp + f * 32.0)
		st["tp"] = tp
		st["f"] = f
		st["b"] = b
		var sx := f.cross(Vector3.UP) * 6.5
		_live(Nv.line(tp - f * 24.0 + sx + Vector3.UP * 0.5, b + sx + Vector3.UP * 0.5, 0.62, 0.35, 0.2))
		_live(Nv.line(tp - f * 24.0 - sx + Vector3.UP * 0.5, b - sx + Vector3.UP * 0.5, 0.62, 0.35, 0.2))
		_sigil(tp, 7.5, 0.62, {"kind": 2})
		_say("side", 0.70, tp, 8.0, f.cross(Vector3.UP)))
	_at(1.12, func() -> void:
		var p0 := d.global_position
		var tp: Vector3 = st["tp"]
		var b: Vector3 = st["b"]
		var f: Vector3 = st["f"]
		var lo := float(d.call("low"))
		Sfx.play("boss_td_dive", 2.0)
		d.set("yaw_goal", atan2(-f.x, -f.z))
		d.set("yaw_rate", 12.0)
		d.set("tilt", Vector3(-0.55, 0.0, 0.0))
		_hand(1, (_hand_home(1)[0] as Vector3) - Vector3(0, 10, -10), _hand_home(1)[1], "grab", 2.6, 9.0, 0.1)
		d.call("track", func(u: float) -> Vector3:
			if u < 0.5:
				var e := u / 0.5
				return p0.lerp(tp + Vector3.UP * lo, e * e * 0.5 + e * 0.5)
			var e2 := (u - 0.5) / 0.5
			return (tp + Vector3.UP * lo).lerp(b + Vector3.UP * lo, 1.0 - (1.0 - e2) * (1.0 - e2)), 0.72)
		_at(0.36, func() -> void:
			Pf.slam(tp, 8.0)
			_cam(tp, 0.55))
		_run_hit(0.72, func() -> void:
			if _hd(player.global_position, d.global_position) < 7.5 and absf(player.center().y - d.global_position.y) < 12.0:
				_hit(tag, {"dmg": 22.0, "heavy": true, "kb": 30.0, "launch": "fwd", "dir": (f + Vector3.UP * 0.5).normalized()}, d.global_position)
			if d.global_position.y < lo + 2.0:
				var gp := Vector3(d.global_position.x, 0.2, d.global_position.z)
				Nv.sparks(gp, 4, 18.0, 0.5, -f + Vector3.UP, 0.6, 0.5)))
	_at(1.55, func() -> void: _tense("dragon", ["wing_l", "wing_r"], 0.3 + 1.75))
	_at(1.95, func() -> void: d.set("tilt", Vector3(0.1, 0.0, 0.2)))
	_at(2.4, func() -> void: d.call("yank", 1.0))
	_at(3.4, func() -> void:
		d.set("tilt", Vector3.ZERO)
		d.set("yaw_rate", 3.0))
	_finish(3.75)


# ====================================================================
# 第三幕：本相 —— 手、线、城
# ====================================================================

func _live_hand() -> int:
	if _dead_hand[0] > 0.0:
		return 1
	if _dead_hand[1] > 0.0:
		return 0
	return _n % 2


func _wrist(h: int) -> Cord:
	for c: Cord in cords:
		if c.key == "wrist%d" % h:
			return c
	return null


func _restring_wrist(h: int) -> void:
	if phase < 2 or _wrist(h) != null or not alive():
		return
	var hd := hand(h)
	var sd := -1.0 if h == 0 else 1.0
	var c := cord("wrist%d" % h, func() -> Vector3: return hd.global_position * Vector3(0.7, 0.0, 0.7) + Vector3(sd * 8.0, 190.0, -20.0), func() -> Vector3: return hd.call("wrist_pos"), "神腕上的线")
	c.w = 0.14
	c.lo = 0.03
	c.hi = 0.40
	c.regrow = 0.0
	c.th.set("w", 0.13)
	c.th.set("red", 0.75)
	c.on_cut = func() -> void: _hand_cut(h)
	hd.call("pose", "hold", 0.6)
	hd.set("wave", 1.0)


func _hand_cut(h: int) -> void:
	_lose(CUT_K[2] * max_hp, hand(h).global_position)
	if not alive() or state == S.ULT:
		return
	_dead_hand[h] = 5.2
	_open_left[h] = 0.0
	_cancel_move()
	_gap = 1.6
	var hd := hand(h)
	var p := hd.global_position
	hd.call("pose", "limp", 0.25)
	hd.set("shake", 0.8)
	hd.set("wave", 0.3)
	hd.call("go", Vector3(p.x, 3.4, p.z), Hand.facing(_flat(tgt_pos() - p) + Vector3.DOWN * 0.12, Vector3.DOWN), 4.0)
	body.call("pose", "limp" if _dead_hand[1 - h] > 0.0 else "hurt", 0.1)
	body.set("shake", 1.0)
	if _dead_hand[1 - h] > 0.0:
		_god_down(6.5)


## 双手都废了：神跪下来
func _god_down(sec: float) -> void:
	_cancel()
	_clear_free()
	_busy.clear()
	state = S.DOWN
	down_left = sec
	downed.emit(sec)
	for h in 2:
		_dead_hand[h] = maxf(_dead_hand[h], sec)
	body.call("pose", "kneel", 0.4)
	body.set("gpos", Vector3(body.global_position.x, 0.0, body.global_position.z))
	body.set("om", 4.0)
	body.set("bob", 0.0)
	_at(0.5, func() -> void:
		Pf.slam(Vector3(body.global_position.x, 0.0, body.global_position.z), 7.0, 0.8)
		_cam(body.global_position, 0.5))
	_at(sec, func() -> void:
		if state == S.DOWN:
			state = S.IDLE
			_gap = 0.9
			body.call("pose", "idle", 0.6)
			body.set("om", 2.6)
			body.set("bob", 1.0)
			Nv.ring(Vector3(body.global_position.x, 0.2, body.global_position.z), 4.0, 34.0, 0.7, 6.0)
			Pf.snd("pg_harp", -2.0, 0.8))


## 掌压：一只手掌悬到你头顶压下来；按在台面上拔不起来的那一会儿，腕上的线绷着
func _a_palm() -> void:
	var tag := _start("palm", 4.0, [])
	var h := _live_hand()
	var hd := hand(h)
	var u := float(hd.get("unit"))
	var T := 1.0
	body.call("pose", "lift_l" if h == 1 else "lift_r", 0.35)
	var n := 2 if hp_ratio() < 0.24 else 1
	for i in n:
		var t0 := 1.25 * float(i)
		_at(t0, func() -> void:
			var tp := _ground_tgt(0.12)
			var f := _flat(tp - body.global_position)
			_sigil(tp, 10.0, T, {"pal": Pf.PAL_GOD})
			_say("side", T, tp, 10.0)
			var w := tp - f * u * 1.5
			_hand(h, w + Vector3.UP * 34.0, Hand.facing(f + Vector3.UP * 0.25, Vector3.DOWN), "press", T, 6.5, 0.2)
			_at(T - 0.16, func() -> void:
				body.call("pose", "down", 0.12)
				_hand(h, w + Vector3.UP * 1.2, Hand.facing(f, Vector3.DOWN), "press", 2.0, 22.0, 0.05))
			_at(T, func() -> void:
				Pf.slam(tp, 10.0, 1.1)
				_cam(tp, 0.65)
				hd.set("shake", 0.5)
				if _in_disc(tp, 10.0, 0.0, 9.0):
					_hit(tag + str(i), {"dmg": 24.0, "heavy": true, "kb": 26.0, "launch": "up"}, tp)
				_ring(tp, 1.0, 27.0, tag + "r%d" % i, 10.0, 1.0)))
	var tl := T + 1.25 * float(n - 1)
	_at(tl - 0.25, func() -> void:
		var c := _wrist(h)
		if c != null:
			hd.set("power_goal", 1.0)
			cord_tense(c, 0.25 + 1.8))
	_at(tl + 1.7, func() -> void:
		hd.set("power_goal", 0.0)
		body.call("pose", "idle", 0.5))
	_finish(tl + 1.9)


## 合掌：两只手从两边拍过来；最后一刻脱身，两掌粘在一起、两根腕线一起绷（躲早了只是空拍一下，开一条小缝）
func _a_clap() -> void:
	var tag := _start("clap", 6.0, [])
	body.call("pose", "wide", 0.35)
	var st := {}
	var f := _flat(tgt_pos() - body.global_position)
	var rt := Vector3.UP.cross(f)
	var put := func(tp: Vector3, gap2: float, om: float, sec: float) -> void:
		for h in 2:
			var sd := -1.0 if h == 0 else 1.0
			_hand(h, tp + rt * sd * gap2 - f * 5.0 + Vector3.UP * 2.0, Hand.facing(Vector3.UP + f * 0.55, -rt * sd), "clap", sec, om, 0.2)
	put.call(_ground_tgt(), 34.0, 4.5, 0.95)
	_at(0.88, func() -> void:
		var tp := _ground_tgt(0.06)
		st["p"] = tp
		_sigil(tp, 8.5, 0.60, {"pal": Pf.PAL_GOD})
		_live(Nv.line(tp - rt * 32.0 + Vector3.UP, tp + Vector3.UP, 0.58, 0.35, 0.1, Pf.PAL_GOD))
		_live(Nv.line(tp + rt * 32.0 + Vector3.UP, tp + Vector3.UP, 0.58, 0.35, 0.1, Pf.PAL_GOD))
		put.call(tp, 34.0, 6.0, 0.5)
		_say("late", 0.58, tp, 8.5))
	_at(1.26, func() -> void:
		body.call("pose", "close", 0.12)
		Sfx.play("fist_rush", 2.0, 0.9)
		put.call(st["p"], 1.5, 17.0, 3.4))
	_at(1.46, func() -> void:
		var tp: Vector3 = st["p"]
		var dist := _hd(player.global_position, tp)
		var c := tp + Vector3.UP * 11.0
		Sfx.play("fist_clap", 5.0, 0.8)
		Nv.flare(c, 13.0, 0.3, {"rays": 1.0, "spikes": 0.8, "streak": 1.2, "power": 0.7})
		Pf.burst(c, 10.0, 26)
		Nv.ring(tp, 5.0, 30.0, 0.5, 6.0)
		_cam(tp, 0.7)
		if dist < 7.5 and player.global_position.y < 22.0 and _hit(tag, {"dmg": 28.0, "heavy": true, "kb": 34.0, "launch": "up"}, tp):
			_at(0.9, func() -> void: body.call("pose", "idle", 0.5))
			_finish(1.3)
			return
		var good := dist < 34.0
		ComicSfx.pop(c + Vector3.UP * 6.0, "CLAP!", {"size": 1.5, "tilt": 0.1})
		if good:
			stats2["tangles"] = int(stats2["tangles"]) + 1
			Combat.hitstop(0.08, 0.0)
		for h in 2:
			hand(h).set("shake", 1.0)
			hand(h).set("power_goal", 1.0)
			var w := _wrist(h)
			if w != null:
				_at(0.1 + 0.08 * float(h), func() -> void: cord_tense(w, 2.9 if good else 1.2))
		var hold := 2.9 if good else 1.3
		for i in 4:
			_at(0.5 + 0.55 * float(i), func() -> void:
				for h in 2:
					if _dead_hand[h] <= 0.0:
						hand(h).set("shake", 0.7))
		_at(hold, func() -> void:
			for h in 2:
				hand(h).set("power_goal", 0.0)
			body.call("pose", "idle", 0.5))
		_finish(hold + 0.3))


## 弹指飞楼：从倒吊的城里摘下一栋楼弹过来，连着三栋；第三栋砸进台面卡住 —— 斩断拴楼的线，楼弹回去砸神
func _a_flick() -> void:
	var tag := _start("flick", 8.0, [])
	var h := _live_hand()
	var hd := hand(h)
	body.call("pose", "lift_l" if h == 1 else "lift_r", 0.4)
	var T := 1.15
	for i in 3:
		_at(0.95 * float(i), func() -> void:
			var sz := Vector3(9.0, 20.0, 9.0) if i < 2 else Vector3(12.0, 26.0, 12.0)
			var b := Pf.building(sz, randf())
			add_child(b)
			_free_fx.append(b)
			var f := _flat(tgt_pos() - body.global_position)
			var rt := Vector3.UP.cross(f)
			var sd := [-1.0, 1.0, 0.2][i] as float
			var p0 := body.global_position + rt * sd * 30.0 + Vector3.UP * 44.0 + f * 4.0
			b.global_position = p0 + Vector3.UP * 60.0
			_hand(h, body.global_position + rt * (-17.0 if h == 0 else 17.0) + Vector3.UP * 16.0, Hand.facing(f + Vector3.UP * 0.4, Vector3.DOWN + f * 0.2), "flick0", 1.2, 6.0, 0.2)
			var key := "tmp%d_%d" % [_n, i]
			var cc := cord(key, func() -> Vector3: return Vector3(p0.x * 0.6, 230.0, p0.z - 20.0), func() -> Vector3: return (b.global_transform * Vector3(0.0, sz.y * 0.5, 0.0)) if is_instance_valid(b) else p0, "拴楼的线")
			cc.lo = 0.02
			cc.hi = 0.45
			var st := {"tp": _ground_tgt(0.25), "back": false}
			_at(0.30, func() -> void:
				st["tp"] = _ground_tgt(0.25)
				_sigil(st["tp"], 8.0 if i < 2 else 10.0, T - 0.30, {"pal": Pf.PAL_GOD})
				_say("side", T - 0.30, st["tp"], 10.0))
			_at(0.62, func() -> void:
				hd.call("pose", "flick1", 0.06)
				Sfx.play("fist_sonic_dash", -2.0, 0.8)
				Nv.flare(hd.call("tip", 0), 4.0, 0.25, {"spikes": 1.0, "ring": 1.0}))
			var run := Nv.run(T + (0.35 if i < 2 else 2.08), func(_nd: Node3D, t: float, _dt: float) -> void:
				if not is_instance_valid(b):
					return
				var tp: Vector3 = st["tp"]
				var land := tp + Vector3.UP * (sz.y * 0.5 - 2.0)
				if t < 0.62:
					var e := 1.0 - pow(1.0 - t / 0.62, 3.0)
					b.global_position = (p0 + Vector3.UP * 60.0).lerp(p0, e)
					b.rotation = Vector3(0.0, sd, 0.16 * sd * sin(t * 6.0))
				elif t < T:
					var e2 := pow((t - 0.62) / (T - 0.62), 1.7)
					b.global_position = p0.lerp(land, e2) + Vector3.UP * 5.0 * sin(e2 * PI)
					b.rotation = Vector3(0.0, sd + e2 * 1.2, 0.5 * sd * (1.0 - e2) + 0.14)
				else:
					b.global_position = land
			)
			_live(run)
			_at(T, func() -> void:
				var tp: Vector3 = st["tp"]
				Pf.slam(tp, 8.0 if i < 2 else 10.0, 0.9)
				_cam(tp, 0.55)
				Sfx.play("brk_concrete_l", 2.0, 0.8)
				if _in_disc(tp, 8.0 if i < 2 else 9.5, 0.0, 18.0):
					_hit(tag + str(i), {"dmg": 20.0, "heavy": true, "kb": 26.0, "launch": "up"}, tp)
				if i < 2:
					Pf.porcelain(tp + Vector3.UP * 6.0, 16, 22.0, 1.4)
					b.visible = false
					cord_drop(cc)
				else:
					_ring(tp, 1.0, 28.0, tag + "r", 10.0, 1.2)
					cc.on_cut = func() -> void: _city_back(b)
					cord_tense(cc, 2.0)))
	var tl := 1.9 + T
	_at(tl + 2.15, func() -> void:
		_clear_free()
		body.call("pose", "idle", 0.5))
	_finish(tl + 2.3)


## 楼荡回去
func _city_back(b: Node3D) -> void:
	_free_fx.erase(b)
	_cancel_move()
	state = S.ATTACK
	var p0 := b.global_position
	Sfx.play("fist_sonic_dash", 3.0, 0.6)
	Nv.run(0.40, func(_nd: Node3D, t: float, _dt: float) -> void:
		if not is_instance_valid(b):
			return
		var to: Vector3 = body.call("chest_pos")
		var u := clampf(t / 0.42, 0.0, 1.0)
		b.global_position = p0.lerp(to, u * u) + Vector3.UP * 7.0 * sin(u * PI)
		b.rotation.x += 0.18)
	_at(0.42, func() -> void:
		var c: Vector3 = body.call("chest_pos")
		if is_instance_valid(b):
			b.queue_free()
		_city_hit(c, 1.0)
		_lose(CITY_K * max_hp, c)
		if alive() and state != S.ULT:
			_god_down(4.6))


func _city_hit(c: Vector3, k: float) -> void:
	stats2["city"] = int(stats2["city"]) + 1
	Pf.porcelain(c, int(34.0 * k), 30.0 * k, 1.8)
	Pf.burst(c, 16.0 * k, 40)
	Nv.flare(c, 22.0 * k, 0.36, {"rays": 1.2, "spikes": 1.0, "streak": 1.0, "power": 0.8})
	for i in Nv.cnt(10):
		var d := Nv.rand_dir()
		Nv.emit(Nv.SMOKE, c + d * 5.0, d * 16.0, randf_range(0.8, 1.3), 6.0, 12.0 * k, 0.0, 2.2, 0.5, 0.0, 0.3, Pf.pale())
	Sfx.play("brk_collapse", 4.0, 0.9)
	Sfx.play("shatter", 2.0, 0.7)
	ComicSfx.pop(c + Vector3.UP * 10.0, "BOOM!", {"size": 1.9, "tilt": -0.1})
	Combat.hitstop(0.14, 0.0)
	_cam(c, 1.0)
	body.set("shake", 1.0)
	body.set("crack_goal", minf(float(body.get("crack_goal")) + 0.22, 0.85))


## 天女散针：一把把金针扇形撒下来，针路先画成线，站到线和线之间；收针的时候两只腕子都要使劲
func _a_needle() -> void:
	var tag := _start("needle", 6.0, [])
	body.call("pose", "raise", 0.4)
	var waves := 3
	for i in waves:
		var T := 0.9 + 0.75 * float(i)
		_at(T - 0.72 if i > 0 else 0.15, func() -> void:
			var o := (body.call("chest_pos") as Vector3) + Vector3.UP * 4.0
			var tp := _ground_tgt(0.1)
			var f := _flat(tp - o)
			var dist := _hd(tp, o)
			var n := 9
			var lead := T - (T - 0.72 if i > 0 else 0.15)
			_say("needle", lead, tp, 3.0, f.cross(Vector3.UP))
			Pf.snd("pg_harp_dn", -5.0, 1.0 + 0.12 * float(i))
			for j in n:
				var off := (float(j) - float(n - 1) * 0.5 + (0.5 if i % 2 == 1 else 0.0)) * 0.155
				var q := Vector3(o.x, 0.0, o.z) + f.rotated(Vector3.UP, off) * (dist + 3.0)
				_live(Nv.line(o, q, lead, 0.16, 0.05, Pf.PAL_GOD))
				_at(lead, func() -> void:
					var bt := Nv.bolt(6.0, 0.26)
					bt.global_position = o
					var dir := (q - o).normalized()
					bt.global_basis = Basis.looking_at(dir, Vector3.UP)
					var L2 := o.distance_to(q)
					var d2 := {"hit": false}
					BkFx.run(1.5, func(nd: Node3D, t: float, _dt: float) -> void:
						if not is_instance_valid(bt):
							nd.queue_free()
							return
						var s0 := minf(t * 170.0, L2)
						var pp := o + dir * s0
						if not bool(d2["hit"]) and t * 170.0 < L2 + 8.0 and pp.distance_to(player.center()) < 2.5 + 170.0 * 0.016:
							if _seg_d(player.center(), o, q) < 1.6:
								d2["hit"] = true
								_hit(tag + str(i), {"dmg": 9.0, "heavy": false, "ranged": true, "kb": 8.0, "dir": dir}, o)
						bt.global_position = pp - dir * 1.5
						if t > 1.1:
							nd.queue_free()
							bt.queue_free()))
			_at(lead, func() -> void: Sfx.play("boss_td_feather", 0.0, 1.2)))
	var tl := 0.9 + 0.75 * float(waves - 1)
	_at(tl + 0.2, func() -> void:
		body.call("pose", "wide", 0.3)
		for h in 2:
			var c := _wrist(h)
			if c != null:
				hand(h).call("pose", "grab", 0.2)
				hand(h).set("power_goal", 1.0)
				cord_tense(c, 1.7))
	_at(tl + 1.9, func() -> void:
		for h in 2:
			hand(h).set("power_goal", 0.0)
		body.call("pose", "idle", 0.5))
	_finish(tl + 2.1)


## 抚琴：整座台子就是神的琴 —— 一根根横贯全场的红弦推过来：贴地的跳、半空的别跳
func _a_harp() -> void:
	var tag := _start("harp", 8.0, [])
	body.call("pose", "strum", 0.3)      # 两只爪子一左一右轮着拨
	level.set("weave_goal", 1.0)
	var f := _flat(tgt_pos() - body.global_position)
	var rt := f.cross(Vector3.UP)
	var seq := [0, 1, 0, 0, 1] if hp_ratio() < 0.25 else [0, 1, 0, 1]
	for i in seq.size():
		var low := int(seq[i]) == 0
		_at(0.55 + 0.80 * float(i), func() -> void:
			Pf.snd("pg_harp" if low else "pg_harp_dn", -2.0, 0.85 if low else 1.2)
			var ths: Array = []
			for y: float in ([1.1, 1.7] if low else [6.2, 8.8, 12.0, 16.0, 21.0]):
				var th: RefCounted = threads.call("make", Vector3.ZERO, Vector3.ZERO, 0.12)
				th.set("red", 1.0)
				th.set("taut", 1.0)
				th.set("heat", 1.0)
				ths.append([th, y])
			var c0 := Vector3(body.global_position.x, 0.0, body.global_position.z) + f * 3.0
			var v := 44.0
			var d0 := _hd(tgt_pos(), c0)
			_say("jump" if low else "ground", d0 / v + 0.35, tgt_pos(), 90.0)
			var nd0 := Nv.run(2.6, func(_nd: Node3D, t: float, _dt: float) -> void:
				var s0 := maxf(t - 0.35, 0.0) * v
				var c := c0 + f * s0
				var half := 70.0 * clampf(t / 0.3, 0.02, 1.0)
				for e: Array in ths:
					(e[0] as RefCounted).set("a", c + rt * half + Vector3.UP * float(e[1]))
					(e[0] as RefCounted).set("b", c - rt * half + Vector3.UP * float(e[1]))
					(e[0] as RefCounted).set("al", clampf((2.6 - t) / 0.3, 0.0, 1.0))
				var pp := player.global_position
				var rel := (pp - c).dot(f)
				if absf(rel) < 1.1 and t > 0.35:
					if (low and pp.y < 1.7) or (not low and pp.y > 5.0 and pp.y < 23.0):
						_hit(tag + str(i), {"dmg": 13.0, "heavy": true, "kb": 16.0, "launch": "up", "jump": false}, c)
				if randf() < 0.5:
					Nv.emit(Nv.SPARK, c + rt * randf_range(-1.0, 1.0) * 50.0 + Vector3.UP * (1.2 if low else 8.0), -f * 12.0 + Vector3.UP * 3.0, 0.4, 0.4, 0.1, 1.0, 1.0, 0.0, 1.5))
			nd0.tree_exiting.connect(func() -> void:
				for e: Array in ths:
					if is_instance_valid(threads):
						threads.call("drop", e[0])))
	var tl := 0.55 + 0.80 * float(seq.size())
	_at(tl + 0.25, func() -> void:
		level.set("weave_goal", 0.0)
		body.call("pose", "raise", 0.25)
		for h in 2:
			var c := _wrist(h)
			if c != null:
				hand(h).set("power_goal", 1.0)
				hand(h).call("pose", "grab", 0.2)
				cord_tense(c, 1.6))
	_at(tl + 1.8, func() -> void:
		for h in 2:
			hand(h).set("power_goal", 0.0)
		body.call("pose", "idle", 0.5))
	_finish(tl + 2.0)

extends Node3D
## 弹幕：一颗颗能量球，都沿一条弧线飞，画面全在显卡里走（弹头 sg_orb、能量尾迹 sg_comet），这里按同一条弧线判命中；
## 也管「弹反」：Boss 丢出来的飞剑、光波都登记在这里，快打到身上那一刻主角按攻击 = 弹回去。挂在 sg_boss 下。故意不写 class_name。
##
## 弹反的规矩：
## · 能弹的东西飞到跟前 CUE 秒，身上会套一圈黄圈往里缩；圈里变白 = 窗口开了，白着的时候按都接得住；缩到底 = 到跟前（离身子 REACH 米）= 完美；
## · 窗口：到跟前之前 LATE + EARLY 秒起（早按缓冲着），到碰到身上以后 GRACE 秒止（碰到了先不扣血、定在身上，等这一下）；
##   一次按键把这一瞬间到跟前的全弹掉；
## · 按下那一刻离到跟前前后差 PERFECT 秒以内 = 完美弹反：飞回去更快、更疼；
## · 红招（brk）弹不掉，只能躲。
## · 2026-12-18 负责人：「命中的时机不好定，扩大一点点范围」—— 原来圈缩到底那一刻就是最后一刻（再晚一帧就挨打），
##   现在缩到底在窗口中间偏后，碰到身上后还有 GRACE；REACH 1.5 → 2.0，擦身而过的算到 SIDE 米。
##   弹成功 = 振刀演出（sg_zhen.gd）：动作定住一瞬（0.15 秒）、老电视黑白一闪、紫色爆闪；镜头不做特殊处理。
## · 2026-12-22 负责人：「命中的时机不好定，扩大一点点范围；命中的判定时机」——
##   ① 原来圈变白在窗口正中，人看见变白再按（反应 0.2 秒左右）正好踩在最晚的边上：现在窗口一开圈就变白、世界同时一慢，白圈一直亮到窗口关；
##   ② 「还有多久到跟前」原来拿当前这一帧的方向直着往前估，走弧线的飞弹要拐到快到了才认得出来，黄圈出得忽早忽晚：现在沿着它自己那条弧线算（_tta）；
##   ③ 防连点按真实时间算、连着快点三下才算乱点：原来先早按一下、再按准的那一下会被吞，定住 / 变慢时尤其容易；
##   ④ LATE 0.18 → 0.26、GRACE 0.12 → 0.20、REACH 2.0 → 2.4、SIDE 2.7 → 3.2。
## · 2026-12-17 负责人：判定要明显 —— 金圈换成粗黄圈套在飞来的东西上，缩到「现在！」那一刻整个世界略微一慢（SLOW_AT），
##   按下去剑明确被弹飞，一串里一下比一下脆。可弹反时按攻击锁的是身前的「弹道」（sg_lure），不锁 Boss。
##   （12-18 做过一版推近特写，同日负责人定：越肩特殊视角不要，已删；12-22 要回「振刀的卡顿感」，做成原位的顿挫，见 sg_zhen.gd。）

const SgFx := preload("res://scripts/sword_god/sg_fx.gd")
const Nv := preload("res://scripts/nova_fx/nv.gd")
const Rig := preload("res://scripts/sword_god/sg_rig.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const ComicSfx := preload("res://scripts/comic_sfx.gd")
const SH_COMET := preload("res://shaders/sword_god/sg_comet.gdshader")
const SH_ORB := preload("res://shaders/sword_god/sg_orb.gdshader")
const Lure := preload("res://scripts/sword_god/sg_lure.gd")
const Zhen := preload("res://scripts/sword_god/sg_zhen.gd")

const CAP := 160
const EARLY := 0.13                # 提前这么久按，它进了窗口也算（按键缓冲）
const LATE := 0.26                 # 还差这么久到跟前，窗口就开了（同一刻黄圈里变白、世界一慢）
const GRACE := 0.20                # 碰到身上以后还留这么久（先不扣血、定在身上），这时按也算
const MASH := 0.24                 # 和上一次按攻击隔得比这近（真实时间）= 快点；连着快点 SPAM 下起不算弹反
const SPAM := 2
const PERFECT := 0.08              # 按下那一刻离「到跟前」前后差这么多以内
const CUE := 0.62                  # 黄圈从多早开始缩（早一点出来，看得清）
const CUE_WIN := LATE              # 黄圈缩过这条线（还差这么久到跟前）里圈变白 = 能按了；一直白到 GRACE 用完
const SLOW_AT := LATE              # 还差这么久到跟前：略微一慢（只慢一下，0.3 秒内不重复）
const SLOW_LOW := 0.38             # 慢到多少
const SLOW_HOLD := 0.10            # 真实时间多久
const REACH := 2.4                 # 离身子中心这么近 = 到了（1.5 → 2.0 → 2.4）
const SIDE := 3.2                  # 擦着身边这么远飞过去也算冲着人来的、能弹（2.3 → 2.7 → 3.2）
const LOOK := 1.05                 # 沿弧线往前看多久（秒）
const GOLD := {"c_core": Color(1.0, 1.0, 0.96), "c_hot": Color(1.0, 0.95, 0.66), "c_body": Color(1.0, 0.74, 0.24), "c_deep": Color(0.78, 0.36, 0.06), "c_dark": Color(0.20, 0.07, 0.04), "band": 0.55}
const CYAN := Color(0.22, 0.66, 1.0)
const VIOLET := Color(0.66, 0.26, 1.0)
const RED := Color(1.0, 0.14, 0.22)

var b: Node3D = null               # sg_boss
var now := 0.0
var eta := 9.0                     # 最近的一个能弹的东西还有几秒到跟前（自检 / 自动对打看）
var n_back := 0                    # 弹回去几次
var n_perfect := 0
var _mm: Array[MultiMesh] = []
var _ms: Array[ShaderMaterial] = []
var _head := 0
var _it: Array = []                # 在飞的：Dictionary
var _reg: Array = []               # 登记进来的别的东西（月牙、掷出来的名剑）：Dictionary
var _press := -9.0
var _raw := -9.0                   # 上一次按攻击（不管算不算数；真实时间）
var _spam := 0                     # 连着快点了几下
var _combo := 0
var _combo_t := -9.0
var _slow_t := -9.0                # 上一次「略微一慢」（真实时钟）
var lure: Node3D = null            # 弹道目标（sg_lure）：可弹反时按攻击锁它，不锁 Boss
var zhen: Node = null              # 振刀演出（sg_zhen）
var n_late := 0                    # 碰到身上以后才按、被宽限接住的次数（自检看）


func _ready() -> void:
	top_level = true
	lure = Lure.new()
	lure.name = "SgLure"
	lure.top_level = true
	add_child(lure)
	zhen = Zhen.new()
	zhen.name = "SgZhen"
	add_child(zhen)
	var sh: Array[Shader] = [SH_COMET, SH_ORB]
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _ribbon() if k == 0 else Nv.quad2()
		mm.instance_count = CAP
		for i in CAP:
			mm.set_instance_custom_data(i, Color(-99.0, 0.1, 0.1, 0.1))
		var m := ShaderMaterial.new()
		m.shader = sh[k]
		m.set_shader_parameter("nz_a", Nv.NZ_A)
		if k == 0:
			m.set_shader_parameter("nz_b", Nv.NZ_B)
			m.set_shader_parameter("frags", float(_frags()))
		m.render_priority = 2 + k
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3.ONE * -1.0e5, Vector3.ONE * 2.0e5)
		add_child(mi)
		_mm.append(mm)
		_ms.append(m)


static func _frags() -> int:
	return 5 if Nv.lite else 10


## 尾迹网格（sg_comet.gdshader）：UV.x 头 → 尾，VERTEX.z = 哪一层（0 / 1 羽状流光，2 / 3 / 4 能量丝，≥ 10 碎片）
static func _ribbon() -> ArrayMesh:
	var st: Array[float] = [0.0, 2.0, 3.0]
	if not Nv.lite:
		st = [1.0, 0.0, 2.0, 3.0, 4.0]
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for s: float in st:
		var seg := (10 if Nv.lite else 16) if s < 1.5 else (18 if Nv.lite else 30)      # 丝要拧得圆，段数多一点
		var k0 := vs.size()
		for i in seg + 1:
			var u := float(i) / float(seg)
			for y in 2:
				vs.append(Vector3(u, float(y), s))
				uv.append(Vector2(u, float(y)))
		for i in seg:
			var k := k0 + i * 2
			idx.append_array(PackedInt32Array([k, k + 2, k + 3, k, k + 3, k + 1]))
	for i in _frags():
		var k := vs.size()
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			vs.append(Vector3(c.x, c.y, 10.0 + float(i)))
			uv.append(c)
		idx.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


static func _bz(a: Vector3, c: Vector3, e: Vector3, u: float) -> Vector3:
	return a.lerp(c, u).lerp(c.lerp(e, u), u)


## 放一颗。kind 0 彗星 / 1 飞剑；from → ctl → to 的弧线；wait 秒后出发、飞 sec 秒。
## o：info 打中的伤害、col 颜色、w 粗细（米）、tail 尾长（占全程）、tag、aim（出发前那一刻再算落点的函数）、boom 落地炸多大（0 不炸）、back 是弹回去的（打 Boss）
func fire(kind: int, from: Vector3, ctl: Vector3, to: Vector3, wait: float, sec: float, o: Dictionary) -> Dictionary:
	var e := {"k": kind, "a": from, "c": ctl, "e": to, "t": now + wait, "d": maxf(sec, 0.05), "i": _head, "o": o, "last": from, "cue": false, "go": false, "n": int(o.get("n", 0))}
	_head = (_head + 1) % CAP
	_put(e)
	_it.append(e)
	return e


func _put(e: Dictionary) -> void:
	var o: Dictionary = e["o"]
	var a: Vector3 = e["a"]
	var org := a - Vector3(0.0, 200.0, 0.0)                 # 三根轴都不为零、不共线：有的后端会丢掉退化的变换
	var xf := Transform3D(Basis(a - org, (e["c"] as Vector3) - org, (e["e"] as Vector3) - org), org)
	var i := int(e["i"])
	var col: Color = o.get("col", CYAN)
	for k in 2:
		_mm[k].set_instance_transform(i, xf)
		_mm[k].set_instance_color(i, Color(col.r, col.g, col.b, fmod(float(i) * 0.618, 1.0)))
		var w := float(o.get("w", 0.5))
		_mm[k].set_instance_custom_data(i, Color(float(e["t"]) if k == 0 or int(e["k"]) == 1 else -99.0, float(e["d"]), w, float(o.get("tail", 0.35))))


func _drop(e: Dictionary) -> void:
	var i := int(e["i"])
	for k in 2:
		_mm[k].set_instance_custom_data(i, Color(-99.0, 0.1, 0.1, 0.1))


## 飞到 u 就停在这儿了（打中人 / 被弹飞）：弹头没了，后面那条尾迹截在这里自己散掉，不是整条一下子消失
func _cut(e: Dictionary, u0: float) -> void:
	var u := clampf(u0, 0.05, 1.0)
	var a: Vector3 = e["a"]
	var c: Vector3 = e["c"]
	var p := _bz(a, c, e["e"], u)
	var o: Dictionary = (e["o"] as Dictionary).duplicate()
	o["tail"] = clampf(float(o.get("tail", 0.35)) / u, 0.05, 0.95)
	_put({"k": e["k"], "a": a, "c": a.lerp(c, u), "e": p, "t": now - float(e["d"]) * u - 0.001, "d": float(e["d"]) * u, "i": e["i"], "o": o})


func clear() -> void:
	for e: Dictionary in _it:
		_drop(e)
	_it.clear()
	_reg.clear()


func live() -> int:
	return _it.size()


## 登记一个能弹的东西：pos() 现在在哪；spd() 朝主角每秒多少米；back(完美吗) 弹掉时干什么；alive() 还在不在。
## 返回登记条目：它自己判伤害（月牙、掷出的剑），碰到人的那一刻先问 hold(条目)
func register(pos: Callable, spd: float, back: Callable, alive: Callable, rad := 2.0) -> Dictionary:
	var r := {"p": pos, "v": spd, "b": back, "l": alive, "r": rad, "cue": false}
	_reg.append(r)
	return r


## 登记过的东西碰到人了：GRACE 秒内返回 true = 先别扣血（定住它等一下，晚按的也接得住）；过了宽限 / 已经弹掉了返回 false
func hold(r: Dictionary) -> bool:
	if not _reg.has(r) or bool(b.call("just_pending")):
		return false
	if not r.has("touch"):
		r["touch"] = now
	return now - float(r["touch"]) < GRACE


func _process(delta: float) -> void:
	var dt: float = Combat.cdt(delta)
	now += dt
	for m in _ms:
		m.set_shader_parameter("now", now)
	var pl: Player = b.get("player")
	if pl == null:
		return
	if Input.is_action_just_pressed("attack") and not pl.dead:
		var rt := Combat.now()
		_spam = _spam + 1 if rt - _raw < MASH else 0      # 一直狂点的不算；早按了一下、紧跟着再按准的那一下算
		if _spam < SPAM:
			_press = now
		_raw = rt
	var pc := pl.center()
	var got: Array[Callable] = []
	var best := 9.0
	var best_p := Vector3.INF
	var dev := 9.0                                         # 接住的那一下：按键离「到跟前」差多少秒（定完不完美）
	var i := 0
	while i < _it.size():
		var e: Dictionary = _it[i]
		var o: Dictionary = e["o"]
		var u := (now - float(e["t"])) / float(e["d"])
		if u < 0.0:
			i += 1
			continue
		if not bool(e["go"]):
			e["go"] = true
			if o.has("aim"):                                  # 出发的一刻再定落点
				e["e"] = (o["aim"] as Callable).call()
				_put(e)
			if o.has("snd") and now - _snd_t > 0.05:
				_snd_t = now
				b.call("_snd", str(o["snd"]), -7.0, float(o.get("pitch", 1.3)))
		var p := _bz(e["a"], e["c"], e["e"], minf(u, 1.0))
		var last: Vector3 = e["last"]
		e["last"] = p
		if o.has("back"):
			if u >= 1.0 or p.distance_to(b.call("aim_point")) < 2.4:
				_drop(e)
				_it.remove_at(i)
				(o["back"] as Callable).call(p)
				continue
			if u < 1.0:
				e["e"] = b.call("aim_point")
				_put(e)
			i += 1
			continue
		var can := not bool((o.get("info", {}) as Dictionary).get("brk", false))
		var hr := 0.75 + minf(float(o.get("w", 0.5)), 0.6)
		if e.has("touch"):
			# 碰到身上了、还没按：定在那儿等 GRACE 秒（时间轴往后挪，画面停住）；这时按 = 照样弹回去
			var tp: Vector3 = e["touch_p"]
			if now - _press < EARLY:
				_unring(e)
				got.append(_back_shot.bind(e, tp))
				dev = minf(dev, absf(_press - float(e["touch"])))
				n_late += 1 if _press > float(e["touch"]) else 0
				best = 0.0
				best_p = tp
				i += 1
				continue
			if now - float(e["touch"]) < GRACE and not pl.dead and not bool(b.call("just_pending")):
				e["t"] = float(e["t"]) + dt
				_put(e)
				e["last"] = tp
				best = 0.0
				best_p = tp                                     # 弹道目标留在它身上：这时按攻击是弹反，不是冲向 Boss
				i += 1
				continue
			e.erase("touch")
			last = tp - (e["touch_d"] as Vector3) * 1.5
			p = tp
			if pc.distance_to(tp) > hr + 0.8:                  # 宽限里瞬移走了：放它接着飞
				e["last"] = tp
				i += 1
				continue
		var q := Geometry3D.get_closest_point_to_segment(pc, last, p)
		var hit := q.distance_to(pc) < hr
		var v := (p - last).length() / maxf(dt, 0.001)
		if can and not hit and v > 1.0:
			var tta := _tta(e, minf(u, 1.0), pc)
			if tta < LOOK:
				if tta < best:
					best = tta
					best_p = p
				_cue(e, tta, func() -> Vector3: return e["last"])
				_slow(e, tta)
				if _catch(tta):
					_unring(e)
					got.append(_back_shot.bind(e, p))
					dev = minf(dev, tta + now - _press)
		if can and hit and now - _press < EARLY:
			_unring(e)
			got.append(_back_shot.bind(e, p))
			dev = minf(dev, now - _press)
			best = 0.0
			i += 1
			continue
		if can and hit and not e.has("touch_d") and not pl.dead and not bool(b.call("just_pending")):
			# 碰到了、没按：先不扣血，定住 GRACE 秒
			e["touch"] = now
			e["touch_p"] = p
			e["touch_d"] = (p - last).normalized() if (p - last).length_squared() > 1e-6 else (pc - p).normalized()
			best = 0.0
			best_p = p
			i += 1
			continue
		if not hit and v > 1.0:
			# 人已经瞬移走了、原来站的地方挨了这一颗：也算卡准
			var lq := last
			b.call("_test", str(o.get("tag", "vo_%d" % int(e["i"]))) + "g", o.get("info", {}), last, func(c2: Vector3) -> bool:
				return c2 != pc and Geometry3D.get_closest_point_to_segment(c2, lq, p).distance_to(c2) < 0.75 + minf(float(o.get("w", 0.5)), 0.6))
		if hit:
			_unring(e)
			var tg := str(o.get("tag", "vo_%d" % int(e["i"])))
			if b.call("_hit", tg, o.get("info", {}), last - (p - last)):
				var hd := p - last if p.distance_squared_to(last) > 1e-6 else pc - p
				var hc: Color = o.get("col", CYAN)
				SgFx.smash(pc - hd.normalized() * 0.35, hd, 0.75 + 0.45 * float(o.get("w", 0.5)), hc)
				Sfx.play("ice_shatter", -3.0, 1.15)
				b.call("_cam", pc, 0.28)
			_cut(e, u)
			_it.remove_at(i)
			continue
		if u >= 1.0:
			_boom(p, o, 1.0)
			_it.remove_at(i)                                    # 尾巴留着自己收（着色器里收完）
			continue
		i += 1
	i = 0
	while i < _reg.size():
		var r: Dictionary = _reg[i]
		if not bool((r["l"] as Callable).call()):
			_unring(r)
			_reg.remove_at(i)
			continue
		var p: Vector3 = (r["p"] as Callable).call()
		var lp: Vector3 = r.get("last", p)
		r["last"] = p
		if r.has("touch") and now - float(r["touch"]) < GRACE + 0.05 and now - _press < EARLY:
			# 已经碰到身上、主人还压着没扣血（hold）：这时按也接得住
			var dv := absf(_press - float(r["touch"]))
			_unring(r)
			got.append((r["b"] as Callable).bind(dv < PERFECT))
			dev = minf(dev, dv)
			n_late += 1 if _press > float(r["touch"]) else 0
			best = 0.0
			best_p = p
			_reg.remove_at(i)
			continue
		if r.has("touch") and now - float(r["touch"]) < GRACE:
			best = 0.0                                          # 定在身上等弹反：弹道目标留在它身上
			best_p = p
		elif p.distance_squared_to(lp) > 1e-6:
			var aw := _miss(p, (p - lp).normalized(), pc)
			if aw.y < float(r["r"]) + SIDE - 1.3 and aw.x > -1.2:
				var tta := maxf(aw.x - REACH, 0.0) / float(r["v"])
				if tta < best:
					best = tta
					best_p = p
				_cue(r, tta, r["p"])
				_slow(r, tta)
				if _catch(tta):
					_unring(r)
					got.append((r["b"] as Callable).bind(tta + now - _press < PERFECT))
					dev = minf(dev, tta + now - _press)
					_reg.remove_at(i)
					continue
		i += 1
	eta = best
	_tick_lure(pl, best_p)
	if not got.is_empty():
		_parry(got, pl, dev)


var _snd_t := -9.0


## 弹幕里的一颗还有几秒到跟前（离身子 REACH 米）：沿它自己那条弧线往前看 LOOK 秒。擦身而过的算到最近那一刻；够不着 / 已经飞过去了 = 9
static func _tta(e: Dictionary, u0: float, pc: Vector3) -> float:
	var a: Vector3 = e["a"]
	var c: Vector3 = e["c"]
	var z: Vector3 = e["e"]
	var d := float(e["d"])
	var d0 := _bz(a, c, z, u0).distance_to(pc)
	var vmax := 2.0 * maxf(a.distance_to(c), c.distance_to(z)) / d
	if d0 > vmax * LOOK + SIDE:
		return 9.0                                          # 飞到顶也够不着：不细算
	var u1 := minf(1.0, u0 + LOOK / d)
	var n := 12
	var step := (u1 - u0) / float(n)
	var near := d0
	var near_i := 0
	var prev := d0
	for i in range(1, n + 1):
		var q := _bz(a, c, z, u0 + step * float(i)).distance_to(pc)
		if d0 > REACH and q <= REACH:
			return (float(i - 1) + (prev - REACH) / maxf(prev - q, 0.001)) * step * d
		if q < near:
			near = q
			near_i = i
		prev = q
	if near_i == 0 or near > SIDE or (near_i == n and u1 < 1.0 and near > REACH):
		return 9.0                                          # 在远离 / 差得太远 / 还没到最近的地方
	return 0.0 if d0 <= REACH else maxf(float(near_i) * step * d - REACH / maxf(vmax, 1.0), 0.0)


## 沿它飞的方向：x = 还有多少米到跟前，y = 会差多远擦过去
static func _miss(p: Vector3, d: Vector3, c: Vector3) -> Vector2:
	var v := c - p
	var x := v.dot(d)
	return Vector2(x, (v - d * x).length())


## 弹道目标：可弹反模式里有东西正朝人飞来 → 摆到人身前、朝着它，进敌人组；否则退组
func _tick_lure(pl: Player, at: Vector3) -> void:
	var ok := at.is_finite() and eta < 0.9 and bool(b.call("stealthed")) and not pl.dead
	if ok:
		var pc := pl.center()
		var d := at - pc
		lure.global_position = pc + (d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD) * 2.2
	lure.call("set_on", ok)


func _catch(tta: float) -> bool:
	var ago := now - _press
	return ago < EARLY and tta < LATE


func _cue(e: Dictionary, tta: float, at: Callable) -> void:
	if tta > CUE or bool(e["cue"]) or now - _cue_t < 0.09:
		return
	_cue_t = now
	e["cue"] = true
	var lead := maxf(tta, 0.08)
	var n := SgFx.tell(at, lead, false, 2.3, GRACE)      # 缩到底以后白圈再亮 GRACE 秒：还亮着 = 还按得住
	e["ring"] = weakref(n)
	var m: ShaderMaterial = (n.get_child(0) as MeshInstance3D).material_override
	m.set_shader_parameter("col", Color(1.0, 0.84, 0.08))
	m.set_shader_parameter("hot", Color(1.0, 1.0, 0.86))
	m.set_shader_parameter("gold", 1.0)
	m.set_shader_parameter("win", clampf(1.0 - CUE_WIN / lead, 0.05, 0.95))      # 缩过这里 = 窗口开了


## 接住了：黄圈当场收掉（不然它停在接住的地方再亮一会儿，挡着主角）
func _unring(e: Dictionary) -> void:
	if e.has("ring"):
		var n := (e["ring"] as WeakRef).get_ref() as Node
		if n != null:
			n.queue_free()


## 快到跟前那一下世界略微一慢：看得清、按得准（不是长慢放；串里每一下都慢一点，节奏就出来了）
func _slow(e: Dictionary, tta: float) -> void:
	if tta > SLOW_AT or bool(e.get("slow", false)):
		return
	e["slow"] = true
	var rt := Time.get_ticks_msec() * 0.001
	if rt - _slow_t < 0.3 or Engine.time_scale < 0.9:
		return
	_slow_t = rt
	Combat.slowmo(SLOW_LOW, SLOW_HOLD, 0.10)


var _cue_t := -9.0


func _boom(p: Vector3, o: Dictionary, k: float) -> void:
	var r := float(o.get("boom", 0.0))
	var col: Color = o.get("col", CYAN)
	Nv.emit(Nv.GLOW, p, Vector3.ZERO, 0.22, 2.2, 3.4, 0.8, 0.0, 0.0, 0.0, 0.0, col)
	Nv.sparks(p, 5, 11.0, 0.24, Vector3.UP, 1.2, 0.4, -18.0, col.lerp(Color.WHITE, 0.4))
	if r > 0.0:
		Nv.ring(p, 0.3, r * 1.3, 0.35, r * 0.5)
		Nv.emit(Nv.STAR, p, Vector3.ZERO, 0.25, r * 1.6, r * 0.4, 1.0, 0.0, 0.0, 0.0, 0.0, col.lerp(Color.WHITE, 0.6))
		if k >= 1.0:
			b.call("_ring_hit", str(o["tag"]) if o.has("tag") else b.call("_tag", "vb"), p, r, 2.6, o.get("info", {}))
			if randf() < 0.35:
				SgFx.burst_rocks(p, 5, 9.0, 0.15, 0.5)
				(b.get("wreck") as Node).call("hit", p, 3.4, 2.4, Vector3.DOWN, true)


# ====================================================================
# 弹反
# ====================================================================

## 弹掉了：振刀演出（定住一瞬 + 黑白电视一闪 + 紫色爆闪，见 sg_zhen.gd）、一记金光、空间抖开；连着弹音高一路往上走
## dev = 按键离「到跟前」差几秒（前后都算）
func _parry(got: Array[Callable], pl: Player, dev: float) -> void:
	var perfect := dev < PERFECT
	_press = -9.0
	_raw = -9.0
	_spam = 0
	_combo = _combo + 1 if now - _combo_t < 2.6 else 1
	_combo_t = now
	n_back += got.size()
	n_perfect += 1 if perfect else 0
	var boss_p: Vector3 = b.call("aim_point")
	var d := (boss_p - pl.center()).normalized()
	var c := pl.center() + d * 1.15 + Vector3.UP * 0.15
	var k := 1.0 if perfect else 0.6
	# 亮核 / 横光 / 放射光丝是 sg_zhen 的紫色爆闪（图一）；这里只留金色火星（定住时停在半空，像定格）
	Nv.sparks(c, int(14 + 16 * k), 20.0 + 8.0 * k, 0.30, d, 0.6, 0.5, -16.0, GOLD["c_hot"])
	Nv.sparks(c, 10, 13.0, 0.22, -d, 1.0, 0.35, -16.0, GOLD["c_hot"])
	var up := pow(1.06, float(mini(_combo - 1, 7)))
	Sfx.play("clash", 3.0 + 2.0 * k, 1.15 * up)
	Sfx.play("sword_counter", 0.0 + 2.0 * k, 1.25 * up)
	Sfx.play("fj_parry", 1.0 + 2.0 * k, up)
	# 「PARRY!」字等定住放开那一刻再弹出来：定住时出会挡住爆闪
	var txt := ("PARRY!!" if perfect else "PARRY!") if _combo < 2 else "PARRY ×%d" % _combo
	var tsz := 0.7 + 0.06 * float(mini(_combo, 6)) + 0.12 * k
	var sgn := 1.0 if _combo % 2 == 1 else -1.0
	zhen.call("play", pl, c, d, perfect, func() -> void:
		if not is_instance_valid(pl) or pl.dead:
			return
		# 放开的那一下：一道横的金色剑光从主角手边扫出去（和黄圈同色，一眼知道是「接住了」）；定住时就出的话会和爆闪糊成一团金色
		var d2 := (b.call("aim_point") - pl.center()).normalized() as Vector3
		SgFx.arc(pl.center() + d2 * 0.9, SgFx.plane(d2, randf_range(-25, 25)), 1.5, deg_to_rad(120.0), 0.03, 0.16, GOLD, sgn, 0.9)
		var vc := get_viewport().get_camera_3d()
		var cx := vc.global_transform.basis.x if vc != null else d.cross(Vector3.UP)
		ComicSfx.pop(pl.center() + cx * 0.4 + Vector3.UP * 2.1, txt, {"size": tsz, "tilt": randf_range(-0.15, 0.15)}))
	for f in got:
		f.call()


## 弹幕里的一颗弹回去
func _back_shot(e: Dictionary, p: Vector3) -> void:
	if not _it.has(e):
		return
	_it.erase(e)
	_cut(e, (now - float(e["t"])) / float(e["d"]))
	var o: Dictionary = e["o"]
	var k := float(o.get("back_k", 0.6))
	ret(p, 1, 1.0, func(q: Vector3) -> void:
		b.call("_got_back", q, k, 1)
		if o.has("on_back"):
			(o["on_back"] as Callable).call(q), float(o.get("back_spd", 62.0)))


## 从 p 飞回 Boss 身上的一发金色的；到了调 done(位置)。
## 2026-12-17 负责人：弹回去的弹道要明显 —— 一柄放大的金色晶剑 + 粗亮的金色尾迹（tail > 1 = 着色器里的金色模式）
## + 一路往后撒的金星 + 出手瞬间一道金线直指它；打中再一团金光
func ret(p0: Vector3, kind: int, w: float, done: Callable, spd := 62.0) -> void:
	var to: Vector3 = b.call("aim_point")
	# 从主角身前 2.5 米起飞：镜头在肩后，起点贴着主角的话那柄剑一出手就糊满镜头
	var p := p0.move_toward(to, 2.5)
	var l := p.distance_to(to)
	# 弯一道大弧飞回去，弯向镜头的另一侧：镜头在肩后、视线几乎就是这条线，直着飞回去在画面上只是一个原地缩小的点
	var rt := (to - p).cross(Vector3.UP).normalized()
	var vc := get_viewport().get_camera_3d()
	var sgn := -1.0 if vc != null and (vc.global_position - p).dot(rt) > 0.0 else 1.0
	var ctl := (p + to) * 0.5 + rt * sgn * l * randf_range(0.30, 0.38) + Vector3.UP * l * randf_range(0.10, 0.18)
	var sec := clampf(l / minf(spd, 40.0), 0.32, 0.85)      # 飞回去不能一闪就到：留 0.3~0.85 秒让人看清那道金线一路钉回它身上
	var e := fire(kind, p, ctl, to, 0.0, sec, {"col": Color(1.0, 0.62, 0.10), "w": w * 0.6, "tail": 1.0 + 0.85, "back": func(q: Vector3) -> void:
		Nv.flare(q, 3.2, 0.3, {"power": 0.6, "pal": GOLD, "spike_n": 4.0, "streak": 1.8, "ring": 0.6, "rays": 0.5})
		Nv.sparks(q, 14, 16.0, 0.32, (q - p).normalized(), 0.8, 0.5, -14.0, GOLD["c_hot"])
		done.call(q)})
	SgFx.streak(p.lerp(to, minf(3.0 / maxf(l, 3.0), 0.5)), to, {"c_hot": Color(1.0, 0.72, 0.18)})
	var t0 := now
	Nv.run(sec + 0.05, func(_nd: Node3D, _t: float, _dt: float) -> void:
		if not _it.has(e):
			return
		var u := clampf((now - t0) / sec, 0.0, 1.0)
		var q := _bz(p, ctl, e["e"], u)
		if randf() < 0.7:
			Nv.emit(Nv.STAR, q + Nv.rand_dir() * 0.3, Vector3.ZERO, 0.4, 0.6, 0.15, 1.0, 0.0, 0.0, 0.0, 3.0, Color(1.0, 0.70, 0.16)))

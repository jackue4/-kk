extends Node
## 法诀 · 元素状态（毒 / 灼 / 感电）—— 寒意和冻住在 fj_chill.gd，这里管另外三样，外加「挨打的字是什么颜色」：
##   毒（修饰「蚀毒」）：命中叠层，每层每秒掉 POISON_U 个招式单位，叠满 POISON_MAX 层；每次叠都把时长刷满 POISON_T 秒。多段 / 高频的打法越叠越疼。
##   灼（修饰「离火」）：命中点燃 BURN_T 秒，每秒再烧掉「这一下」BURN_K 倍；不叠层，新的一下比正在烧的狠就换成新的。大的单发越烧越疼。
##   感电（修饰「引雷」劈中）：SHOCK_T 秒里受到的法诀伤害 ×SHOCK_K，身上一直窜小电弧。
## 持续伤害每 TICK 秒跳一下，走各种目标「只扣血、不打断」的那条路（木人 take_hit、野怪 / 修士 _take……），不会把怪打成硬直。
## 斗法对手（真人 / AI 修士）走射手的 ctx.hit（chip：只扣血不打断，过网、有封顶）；联机里别人的怪（木偶）不吃（扣血归主人那台机器）。
## 挨打的飘字按目标身上的状态上色（DmgPop.tint_at → color_at）：冻住 / 寒 = 冰蓝、毒 = 绿、灼 = 赤、感电 = 紫；
## 身上好几样时看最近挂上的那一样（冻住最优先）。持续伤害自己跳的字也是这个颜色、字号压到最小一档。
## 挂在 Vfx.root 下（全场一个），按目标实例号查；目标没了自己清。故意不写 class_name。

const FjChill := preload("res://scripts/fajue/fj_chill.gd")
const FjBolt := preload("res://scripts/fajue/fj_bolt.gd")
const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const STATUS := preload("res://shaders/fj_status.gdshader")

const NODE_NAME := "FjElem"
const TICK := 0.5
const POISON_U := 0.06
const POISON_MAX := 12
const POISON_T := 4.0
const BURN_T := 3.0
const BURN_K := 0.3
const SHOCK_T := 3.0
const SHOCK_K := 1.2

## 每种元素：[飘字填色, 飘字描边, 特效亮色, 特效本色, 特效暗色]
const PAL := {
	"ice": [Color(0.62, 0.9, 1.0), Color(0.02, 0.12, 0.3), Color(0.94, 1.0, 1.0), Color(0.36, 0.84, 1.0), Color(0.03, 0.12, 0.36)],
	"poison": [Color(0.62, 1.0, 0.38), Color(0.04, 0.2, 0.04), Color(0.86, 1.0, 0.6), Color(0.45, 0.9, 0.25), Color(0.05, 0.2, 0.04)],
	"burn": [Color(1.0, 0.36, 0.24), Color(0.28, 0.03, 0.0), Color(1.0, 0.92, 0.55), Color(1.0, 0.46, 0.12), Color(0.36, 0.04, 0.0)],
	"shock": [Color(0.82, 0.66, 1.0), Color(0.16, 0.05, 0.32), Color(1.0, 0.98, 1.0), Color(0.64, 0.58, 1.0), Color(0.1, 0.04, 0.28)],
}

var _st := {}          # 实例号 → {e, base, ctx, pn, pt, bt, bu, st, last, last_t, tick, btick, bubbles, flames, arc_t}
var _clock := 0.0
var _seq := 0          # 挂状态的先后（同一帧挂的两样也分得出谁后挂）
var _mats := {}


static func inst() -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = (load("res://scripts/fajue/fj_elem.gd") as GDScript).new()
		n.name = NODE_NAME
		n.process_mode = Node.PROCESS_MODE_ALWAYS
		Vfx.root.add_child(n)
		DmgPop.tint_at = Callable(n, "color_at")
	return n


static func pal(elem: String) -> Array:
	return PAL.get(elem, PAL["shock"])


static func _state(e: Node) -> Dictionary:
	var c := inst()
	if c == null or not is_instance_valid(e):
		return {}
	var s: Variant = (c.get("_st") as Dictionary).get(e.get_instance_id())
	return s if s is Dictionary else {}


## 叠毒。ctx 用来算伤害底数、记试诀台的实测
static func add_poison(ctx: RefCounted, e: Node3D, n: int) -> void:
	var c := inst()
	if c != null and is_instance_valid(e) and n > 0:
		c.call("_poison", ctx, e, n)


## 点燃：units = 这一下打了几个招式单位（之后每秒再烧它的 BURN_K 倍）
static func ignite(ctx: RefCounted, e: Node3D, units: float, k := 1.0) -> void:
	var c := inst()
	if c != null and is_instance_valid(e) and units > 0.0:
		c.call("_ignite", ctx, e, units * BURN_K * k)


static func shock(e: Node3D, t := SHOCK_T) -> void:
	var c := inst()
	if c != null and is_instance_valid(e):
		c.call("_shock", e, t)


## 感电的人受法诀伤害的倍数
static func shock_k(e: Node) -> float:
	return SHOCK_K if float(_state(e).get("st", 0.0)) > 0.0 else 1.0


static func poison_n(e: Node) -> int:
	return int(_state(e).get("pn", 0)) if float(_state(e).get("pt", 0.0)) > 0.0 else 0


static func burning(e: Node) -> bool:
	return float(_state(e).get("bt", 0.0)) > 0.0


## 这个目标现在挨打该用什么颜色的字（"" = 照常）
static func elem_of(e: Node3D) -> String:
	if not is_instance_valid(e):
		return ""
	if FjChill.is_frozen(e):
		return "ice"
	var s := _state(e)
	var best := ""
	var bt := -1.0
	if float(s.get("pt", 0.0)) > 0.0 and float(s.get("p_at", -1.0)) > bt:
		best = "poison"
		bt = float(s["p_at"])
	if float(s.get("bt", 0.0)) > 0.0 and float(s.get("b_at", -1.0)) > bt:
		best = "burn"
		bt = float(s["b_at"])
	if float(s.get("st", 0.0)) > 0.0 and float(s.get("s_at", -1.0)) > bt:
		best = "shock"
		bt = float(s["s_at"])
	if best == "" and FjChill.stacks(e) > 0:
		best = "ice"
	return best


static func clear_all() -> void:
	var c := inst()
	if c != null:
		c.call("_clear_all")


# ------------------------------------------------------------------ 实例

func _entry(e: Node3D) -> Dictionary:
	var id := e.get_instance_id()
	if not _st.has(id):
		_st[id] = {"e": e, "base": 0.0, "ctx": null, "pn": 0, "pt": 0.0, "bt": 0.0, "bu": 0.0, "st": 0.0,
				"tick": TICK, "btick": TICK * 0.5, "bubbles": [], "flames": [], "arc_t": 0.0, "ring": null, "ring_el": ""}
	return _st[id]


func _remember(s: Dictionary, ctx: RefCounted) -> void:
	if ctx == null:
		return
	s["ctx"] = weakref(ctx)
	s["base"] = float(ctx.call("base"))


func _poison(ctx: RefCounted, e: Node3D, n: int) -> void:
	var s := _entry(e)
	_remember(s, ctx)
	s["pn"] = mini((int(s["pn"]) if float(s["pt"]) > 0.0 else 0) + n, POISON_MAX)
	s["pt"] = POISON_T + 0.05      # 多留一点：最后一跳正好落在到点那一帧，别因为浮点误差漏掉
	_seq += 1
	s["p_at"] = _seq
	_sync_bubbles(s)


func _ignite(ctx: RefCounted, e: Node3D, ups: float) -> void:
	var s := _entry(e)
	_remember(s, ctx)
	if float(s["bt"]) <= 0.0 or ups >= float(s["bu"]):
		s["bu"] = ups
	s["bt"] = BURN_T + 0.05
	_seq += 1
	s["b_at"] = _seq
	_sync_flames(s)


func _shock(e: Node3D, t: float) -> void:
	var s := _entry(e)
	s["st"] = maxf(float(s["st"]), t)
	_seq += 1
	s["s_at"] = _seq


## 飘字上色：在 pos 附近（这个字是飘在谁头上的）找一个身上有状态的目标
func color_at(pos: Vector3) -> Array:
	var best: Dictionary = {}
	var bd := 9.0
	for id: int in _st.keys():
		var s: Dictionary = _st[id]
		var e: Variant = s["e"]
		if not is_instance_valid(e):
			continue
		var c := Proj.aim_of(e as Node3D)
		var dh := Vector2(c.x - pos.x, c.z - pos.z).length()
		var dv := pos.y - c.y
		if dh > 1.3 + Proj.body_r(e as Node3D) or dv < -1.5 or dv > 3.5 + Proj.body_r(e as Node3D):
			continue
		if dh < bd:
			bd = dh
			best = s
	var el := ""
	if not best.is_empty():
		el = elem_of(best["e"] as Node3D)
	else:
		# 只挂了寒意 / 冻住的（不在这张表里）：问 fj_chill
		var ch := FjChill.inst()
		if ch != null:
			for id: int in (ch.get("_st") as Dictionary).keys():
				var cs: Dictionary = (ch.get("_st") as Dictionary)[id]
				var ce: Variant = cs.get("e")
				if not is_instance_valid(ce):
					continue
				var c2 := Proj.aim_of(ce as Node3D)
				if Vector2(c2.x - pos.x, c2.z - pos.z).length() <= 1.3 + Proj.body_r(ce as Node3D) and pos.y - c2.y > -1.5 and pos.y - c2.y < 3.5 + Proj.body_r(ce as Node3D):
					el = elem_of(ce as Node3D)
					break
	if el == "":
		return []
	var p: Array = PAL[el]
	return [p[0], p[1]]


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_clock += dt
	for id: int in _st.keys():
		var s: Dictionary = _st[id]
		var e: Variant = s["e"]
		if not is_instance_valid(e) or not Proj.alive(e):
			_drop(s)
			_st.erase(id)
			continue
		var en := e as Node3D
		# 毒
		if float(s["pt"]) > 0.0:
			s["pt"] = float(s["pt"]) - dt
			s["tick"] = float(s["tick"]) - dt
			if float(s["tick"]) <= 0.0:
				s["tick"] = TICK
				_dot(s, en, float(s["base"]) * POISON_U * float(int(s["pn"])) * TICK, "poison")
			if float(s["pt"]) <= 0.0:
				s["pn"] = 0
				_sync_bubbles(s)
		# 灼（和毒错开半拍跳，两种字不叠在一起）
		if float(s["bt"]) > 0.0:
			s["bt"] = float(s["bt"]) - dt
			s["btick"] = float(s["btick"]) - dt
			if float(s["btick"]) <= 0.0:
				s["btick"] = TICK
				_dot(s, en, float(s["base"]) * float(s["bu"]) * TICK, "burn")
			if float(s["bt"]) <= 0.0:
				_sync_flames(s)
		if float(s["st"]) > 0.0:
			s["st"] = float(s["st"]) - dt
		_tick_vis(s, en, dt)
		if float(s["pt"]) <= 0.0 and float(s["bt"]) <= 0.0 and float(s["st"]) <= 0.0:
			_drop(s)
			_st.erase(id)


## 只扣血、不打断的那一下
func _dot(s: Dictionary, e: Node3D, raw: float, elem: String) -> void:
	if raw <= 0.0 or not Proj.alive(e):
		return
	if e.get("puppet") == true:
		return
	var p: Array = PAL[elem]
	if FjChill.is_duelist(e):
		# 斗法（真人 / AI 修士一个规矩，2026-12-01 斗法会话定的）：走射手的 ctx.hit，带 chip = 只扣血、不打断，
		# 过网到对面的 air_melee._hurt，擂台 / PvP 的余量封顶照样生效。不带 fj：对面按住「御」挡不掉毒 / 火的跳伤
		var cw: Variant = s.get("ctx")
		var c: Variant = (cw as WeakRef).get_ref() if cw is WeakRef else null
		if c == null:
			return
		DmgPop.push_tint(p[0], p[1], 0)
		c.call("hit", e, {"dmg": raw, "dir": Vector3.ZERO, "chip": true, "stun": 0.0, "kb": 0.0, "heavy": false})
		DmgPop.pop_tint()
		return
	DmgPop.push_tint(p[0], p[1], 0)
	if e is EnemyDummy:
		(e as EnemyDummy).take_hit(raw, Vector3.ZERO, p[0])
	elif e.has_method("_take_raw"):
		e.call("_take", raw, Vector3.ZERO, false)
	elif e.has_method("_shown_dmg"):
		e.call("_take", raw, Vector3.ZERO, false)
	elif e.has_method("_take_damage"):
		e.call("_take_damage", {"dmg": raw, "pst": 0.0})
	elif e.has_method("_take"):
		e.call("_take", {"dmg": raw}, null)
	DmgPop.pop_tint()
	var cw: Variant = s.get("ctx")
	if cw is WeakRef:
		var c: Variant = (cw as WeakRef).get_ref()
		if c != null:
			var stg: Variant = c.get("stage")
			if stg is Node and is_instance_valid(stg) and (stg as Node).has_method("on_dot") and float(s["base"]) > 0.0:
				stg.call("on_dot", raw / float(s["base"]))


# ------------------------------------------------------------------ 身上的样子

func _mat(mode: int, elem: String) -> ShaderMaterial:
	var key := "%d_%s" % [mode, elem]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = STATUS
		m.render_priority = 3
		var p: Array = PAL[elem]
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("col_hi", p[2])
		m.set_shader_parameter("col_body", p[3])
		m.set_shader_parameter("col_dark", p[4])
		m.set_shader_parameter("alpha", 1.0)
		_mats[key] = m
	return _mats[key]


func _quad(mode: int, elem: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = FjMesh.quad()
	mi.material_override = _mat(mode, elem)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	return mi


## 毒泡：层数越多泡越多（最多 6 个），绕着身子往上冒
func _sync_bubbles(s: Dictionary) -> void:
	var arr: Array = s["bubbles"]
	var want := 0 if float(s["pt"]) <= 0.0 else clampi(1 + int(s["pn"]) / 2, 1, 6 if not Vfx.lite else 3)
	while arr.size() > want:
		var b: Variant = arr.pop_back()
		if is_instance_valid(b):
			(b as Node).queue_free()
	while arr.size() < want:
		var q := _quad(0, "poison")
		q.set_meta("ph", randf())
		q.set_meta("ang", randf() * TAU)
		arr.append(q)


## 火舌：一圈 5 簇（手机 3 簇）
func _sync_flames(s: Dictionary) -> void:
	var arr: Array = s["flames"]
	var want := 0 if float(s["bt"]) <= 0.0 else (5 if not Vfx.lite else 3)
	while arr.size() > want:
		var f: Variant = arr.pop_back()
		if is_instance_valid(f):
			(f as Node).queue_free()
	while arr.size() < want:
		var q := _quad(1, "burn")
		q.set_meta("ang", TAU * float(arr.size()) / float(maxi(want, 1)) + randf() * 0.4)
		q.set_meta("h", randf_range(0.85, 1.25))
		arr.append(q)


func _tick_vis(s: Dictionary, e: Node3D, dt: float) -> void:
	var c := Proj.aim_of(e)
	var br := Proj.body_r(e)
	var rad := 0.55 + br * 0.9
	var low := c.y - 0.95 - br * 0.5
	for b: Variant in (s["bubbles"] as Array):
		if not is_instance_valid(b):
			continue
		var q := b as MeshInstance3D
		var ph := fmod(float(q.get_meta("ph")) + dt * 0.7, 1.0)
		q.set_meta("ph", ph)
		var ang := float(q.get_meta("ang")) + dt * 0.8
		q.set_meta("ang", ang)
		var rr := rad * (0.8 + 0.25 * sin(ph * PI))
		q.global_position = Vector3(c.x + cos(ang) * rr, low + ph * (2.2 + br), c.z + sin(ang) * rr)
		var sz := 0.46 * (0.55 + 0.6 * sin(ph * PI)) * (1.0 + 0.3 * br)
		q.scale = Vector3.ONE * maxf(sz, 0.02)
	var fl: Array = s["flames"]
	for i in fl.size():
		var f: Variant = fl[i]
		if not is_instance_valid(f):
			continue
		var q2 := f as MeshInstance3D
		var a2 := float(q2.get_meta("ang")) + _clock * 0.6
		var h := float(q2.get_meta("h")) * (0.85 + 0.2 * sin(_clock * 11.0 + float(i) * 2.1))
		q2.global_position = Vector3(c.x + cos(a2) * rad * 0.85, low + 0.35 * h + 0.15, c.z + sin(a2) * rad * 0.85)
		q2.scale = Vector3(0.95, 1.45 * h, 0.95) * (1.0 + 0.4 * br)
	# 脚下一圈「状态阵」：颜色 = 现在挨打的字的颜色（身上好几样时看最近挂上的），慢慢转
	var el := elem_of(e)
	var ring: Variant = s.get("ring")
	if el != "" and str(s.get("ring_el", "")) != el:
		if is_instance_valid(ring):
			(ring as Node).queue_free()
		var p: Array = PAL[el]
		var mi := FjFx.rune(Vector3(c.x, low + 0.06, c.z), Vector3.UP, rad * 1.25, "sword",
				{"taiji": 0.0, "fill": 0.18, "line": p[2], "alpha": 0.8, "prio": 1})
		(mi.get_meta("mat") as ShaderMaterial).set_shader_parameter("col_glow", p[3])
		s["ring"] = mi
		s["ring_el"] = el
		ring = mi
	if is_instance_valid(ring):
		var rm := ring as MeshInstance3D
		rm.global_position = Vector3(c.x, low + 0.06, c.z)
		(rm.get_meta("mat") as ShaderMaterial).set_shader_parameter("spin", _clock * 0.8)
	# 感电：身上隔一会儿窜一道小电弧
	if float(s["st"]) > 0.0:
		s["arc_t"] = float(s["arc_t"]) - dt
		if float(s["arc_t"]) <= 0.0:
			s["arc_t"] = randf_range(0.1, 0.18) * (1.6 if Vfx.lite else 1.0)
			var u := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)).normalized()
			var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 0.6), randf_range(-1.0, 1.0)).normalized()
			FjBolt.arc(c + u * rad, c + v * rad, 0.13, 0.09, 0.3)


func _drop(s: Dictionary) -> void:
	var ring: Variant = s.get("ring")
	if is_instance_valid(ring):
		(ring as Node).queue_free()
	s["ring"] = null
	for k: String in ["bubbles", "flames"]:
		for n: Variant in (s[k] as Array):
			if is_instance_valid(n):
				(n as Node).queue_free()
		(s[k] as Array).clear()


func _clear_all() -> void:
	for id: int in _st.keys():
		_drop(_st[id])
	_st.clear()


func _exit_tree() -> void:
	_clear_all()
	if DmgPop.tint_at.is_valid() and DmgPop.tint_at.get_object() == self:
		DmgPop.tint_at = Callable()

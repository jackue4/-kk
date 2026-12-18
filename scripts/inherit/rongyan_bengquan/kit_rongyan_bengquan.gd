extends "res://scripts/inherit/kit_inherit.gd"
## 上古传承「熔岩崩拳」的技能脚本（2026-12-02，玄阶 · 元素；设计 _tasks/inherit/rongyan_bengquan/DESIGN.md）。
## fruit_layer 吃下去时把 player.kit 换成它（节点名 RongyanBengquanKit），air_melee._layer_moves = def_rongyan_bengquan.DEF.moves。
## 核心：熔池（_pools）—— E / Z / 觉醒 E / 吃下去 / Q 的出入口在地上留熔池 / 熔脉；熔池烫人（每 0.5 秒 0.08，chip 不打断）、
##   站在自己池里受伤 −20% / 击退 −40%（熔躯，hurt_hook）；Q 从熔池钻地冒出（熔池 = 传送网），R 把熔池全部引爆成喷泉。
##   E 熔岩崩拳（巨拳飞 26 米 → 留池）· Z 地脉崩（18 米地裂挑空 → 熔脉）· Q 熔遁（钻地 → 冒出上勾）· R 火山崩（身周一圈 + 所有熔池喷发）
##   觉醒：熔岩流星（6 颗陨石）· 熔河决（26 米熔岩河 + 浪）· 地涌巨拳（5 米巨拳）· 火山降世（终结，放完 finish_all）
## 招式表里全是 "show"：判定在 _layer_fx 的 hit 那一下（以及之后 _tick 里按时间表走的飞拳 / 地裂 / 钻地 / 喷发 / 陨石 / 火山）。
## 延时的东西一律认 _gen（结束 / 再吃后过期的不再判伤）；画面节点只拿 weakref。号段 2140~2169。故意不写 class_name。

const Def := preload("res://scripts/inherit/rongyan_bengquan/def_rongyan_bengquan.gd")
const Look := preload("res://scripts/inherit/rongyan_bengquan/look_rongyan_bengquan.gd")
const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")
const RbPool := preload("res://scripts/inherit/rongyan_bengquan/rb_pool.gd")
const RbRock := preload("res://scripts/inherit/rongyan_bengquan/rb_rock.gd")
const RbVolcano := preload("res://scripts/inherit/rongyan_bengquan/rb_volcano.gd")
const RbBody := preload("res://scripts/inherit/rongyan_bengquan/rb_body.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const InheritCine := preload("res://scripts/inherit/inherit_cine.gd")
const AwakenCineS := preload("res://scripts/awaken_cine.gd")

# ---------- 联机画面号段（inherit_defs.fx_range：1000 + 30 × 38）----------
const FX0 := 2140
const FX_EAT := FX0 + 0       # 吃下去：pos 人，roll 1000 = 觉醒色
const FX_END := FX0 + 1       # 结束：pos 人
const FX_POOL := FX0 + 2      # 熔池：pos 池心（地面），dir = (半径, 寿命, 0)，roll 1000 = 觉醒池
const FX_STRIP := FX0 + 3     # 熔脉 / 熔河：pos 起点，dir = 终点 − 起点，roll = 宽 × 10 + 寿命 × 100 + 10000 × 觉醒
const FX_FIST := FX0 + 4      # 巨拳飞出：pos 起点，dir = 方向 × 射程
const FX_BOOM := FX0 + 5      # 巨拳炸开：pos 爆点，dir 方向
const FX_CRACK := FX0 + 6     # 地裂前锋：pos 起点，dir = 终点 − 起点，roll = 画面宽
const FX_DIVE := FX0 + 7      # 钻地：pos 入口（地面），dir = 出口 − 入口，roll 1000 = 觉醒
const FX_WARN := FX0 + 8      # 出口冒泡预警：pos 出口，roll 半径
const FX_RISE := FX0 + 9      # 冒出来：pos 出口，roll = 半径 + 1000 × 觉醒（觉醒 = 地涌巨拳）
const FX_SLAM := FX0 + 10     # 火山崩砸地：pos 地面
const FX_GEYSER := FX0 + 11   # 喷泉：pos 地面，dir = (半径, 0, 0)，roll 1000 = 觉醒
const FX_METEOR := FX0 + 12   # 陨石：pos 落点，dir = 起点 − 落点
const FX_RIVER := FX0 + 13    # 熔河浪头：pos 起点，dir = 终点 − 起点，roll 宽
const FX_VOLC := FX0 + 14     # 火山降世：pos 火山中心（地面）
const FX_AWK := FX0 + 15      # 觉醒开场：pos 人
const FX_BOIL := FX0 + 16     # 熔池冒泡（R 的预警）：pos 池心，dir = (半径, 0, 0)

const FORM_BIT := 1 << 17     # 通用形态位 = 钻地中（远端 look.set_form 把木偶藏起来）

# ---------- 熔池 ----------
const POOL_LIFE := 6.0
const STRIP_LIFE := 5.0
const RIVER_LIFE := 7.0
const POOL_MAX := 8
const BURN_GAP := 0.5
const BURN_U := 0.08
const BURN_U_AW := 0.1
const BURN_H := 4.5           # 离池面多高还算站在池里（敌人）：熔池上方一柱热浪。12-02 双开实测：空战里人常年浮在离地 3 米上下，2.6 米烫不着
const SELF_H := 4.5           # 自己：离池面这么高以内算站在池里（熔躯），同上
const SELF_TAKE := 0.8
const SELF_KB := 0.6
const EAT_POOL_R := 2.6
# ---------- E 熔岩崩拳 ----------
const E_SPD := 40.0
const E_RANGE := 26.0
const E_W := 1.5              # 判定半宽
const E_U := 1.0
const E_SPLASH_R := 3.0
const E_SPLASH_U := 0.3
const E_POOL_R := 3.0
const E_SIZE := 2.2
const E_KB := 3.5               # 砸中只轻推（人要留在脚下这滩池里，给 R / Q 接）
const E_DROP := 0.085         # 没目标：略往下扎（约 20 米处砸进地里）
const POOL_DROP := 8.0        # 炸点离地这么高以内，熔岩落到地上成池
# ---------- Z 地脉崩 ----------
const Z_LEN := 18.0
const Z_SPD := 36.0
const Z_W := 2.0
const Z_H := 4.5               # 地裂 / 熔河够得着离地多高（12-02 双开实测：浮空 3 米的人 3.0 打不着；破法改成「飞高 5 米以上」）
const Z_U := 0.9
const Z_STRIP_W := 2.4
# ---------- Q 熔遁 ----------
const Q_DIVE_T := 0.45
const Q_WARN := 0.3
const Q_POOL_SEEK := 30.0
const Q_POOL_NEAR := 9.0      # 熔池离目标这么远以内才拿它当出口
const Q_FREE := 14.0
const Q_STOP := 2.5
const Q_R := 2.8
const Q_U := 0.7
const Q_R_POOL := 3.6
const Q_U_POOL := 0.9
const Q_IN_R := 2.0           # 入口留的小池
const Q_OUT_R := 2.2          # 出口留的池
# ---------- R 火山崩 ----------
const R_RING := 5.0
const R_RING_U := 0.5
const R_SEEK := 30.0
const R_BOIL := 0.35
const R_GEY_U := 0.8
const R_GEY_H := 7.0
const R_STRIP_GAP := 3.0
# ---------- 觉醒 E 熔岩流星 ----------
const AE_N := 6
const AE_GAP := 0.2           # 一颗接一颗（6 颗 1.2 秒）
const AE_WARN := 0.5
const AE_R := 2.6
const AE_U := 0.32            # 6 颗全中 1.92 = 化龙觉醒招（焚天 2.4，不含觉醒 ×1.3）的八成
const AE_SEEK := 26.0
const AE_FWD := 14.0
const AE_POOL_R := 2.4
const AE_SCATTER := 2.2
# ---------- 觉醒 Z 熔河决 ----------
const AZ_LEN := 26.0
const AZ_SPD := 26.0
const AZ_W := 4.0
const AZ_U := 1.6
# ---------- 觉醒 Q 地涌巨拳 ----------
const AQ_FREE := 22.0
const AQ_R := 4.0
const AQ_U := 1.6
const AQ_POOL_R := 3.2
# ---------- 觉醒 R 火山降世（终结）----------
const AR_SEEK := 40.0
const AR_FWD := 18.0
const AR_R := 9.0
const AR_U := 2.4             # 化龙神龙降世 SL_DMG 3.0（不含觉醒 ×1.3）的八成；佛掌如来神掌 3.0
const AR_OTHER_U := 0.8
const AR_FIN := 2.45          # 判定后多久 finish_all（喷发在 RbVolcano.ERUPT = 1.55）
const VCAM_K := 0.72

var _clock := 0.0
var _pools: Array = []        # {id, shape, c, r, a, b, w, life, t, rev, aw, node: WeakRef}
var _pool_id := 0
var _burn_next := {}          # 实例 id → 下一跳的时刻
var _fists: Array = []        # 飞着的巨拳
var _cracks: Array = []       # 跑着的地裂 / 熔河
var _dive := {}               # 钻地中：{t, from, to, exit, r, u, from_pool, aw, gen, warned, tgt}
var _rise := {}               # 刚冒出来、等 rise 招的判定：{exit, r, u, from_pool, aw}
var _erupts: Array = []       # 排着的喷泉：{t, pts, r, u, aw, node, hit: Array, gen, kind}
var _meteors: Array = []      # 排着的陨石
var _volc := {}               # 火山降世：{t0, c, gen, hit, fin, node}
var _vcam_k := 0.0
var _vcam_own := false
var _look: Node3D = null
## 12-02 双开实测：判定在本机、按落后 0.1~0.2 秒的木偶算 —— E / Z 起手那一下就把方向定死（不在出手那一刻重新瞄），
## 前摇 0.3 秒 + 飞行才是对面「看见收拳 → 闪开」的窗口；在出手那一刻重新瞄，闪现等于白闪
var _aim_lock := {}


func _st_add(k: String, v := 1) -> void:
	stat[k] = int(stat.get(k, 0)) + v


# ---------- 出招 ----------

func _cast(i: int, aw: bool) -> bool:
	if _locked() or i < 0 or i > 3 or not _dive.is_empty():
		return false
	var air := player.air
	match i:
		0:
			return air.kit_move("rb38_ae" if aw else "rb38_e", air.pick_target(), false, true)
		1:
			return air.kit_move("rb38_az" if aw else "rb38_z", air.pick_target(), false, true)
		2:
			return air.kit_move("rb38_aq" if aw else "rb38_q", air.pick_target(), false, true)
		3:
			if aw:
				return air.kit_move("rb38_ar", _volc_target(), false, false)
			return air.kit_move("rb38_r", air.pick_target(), false, true)
	return false


func blink_locked() -> bool:
	return not _dive.is_empty()


func net_bits() -> int:
	return FORM_BIT if not _dive.is_empty() else 0


# ---------- 吃下去 / 散去 / 觉醒 ----------

func on_fruit_begin() -> void:
	super.on_fruit_begin()
	_st_add("eat")
	_clear_all(false)
	player.air.kit_move("rb38_eat", null, false, false)
	_look = Look.attach_half(player.hero, _look_aw())
	Vfx.cast_charge(player.center(), Color.WHITE.lerp(Def.LAVA, 0.5), 0.28)
	Sfx.play("elem_fire_cast", -5.0, 0.94)


func on_fruit_end() -> void:
	super.on_fruit_end()
	var c := player.center()
	var aw := _look_aw()
	_clear_all(true)
	Look.detach_half(player.hero, 0.3)
	_look = null
	RbFx.end_fx(c, aw)
	HeroFx.send(player, FX_END, c, Vector3.UP, 1000.0 if aw else 0.0)
	Sfx.play("elem_earth_rise", -8.0, 0.97)


func _layer_awaken() -> void:
	if not _fruit_on():
		return
	Look.set_half_aw(player.hero, _look_aw())


func _layer_awake_end() -> void:
	Look.set_half_aw(player.hero, false)


## 全收：飞着的炸掉（只画）、钻地中的就地冒出来（不判伤）、熔池淡掉、排着的喷发 / 陨石作废、镜头还回去
func _clear_all(visual_out: bool) -> void:
	for f: Dictionary in _fists:
		var n := _wr_node(f.get("node"))
		if n != null:
			n.call("explode")
	_fists.clear()
	_cracks.clear()
	if not _dive.is_empty():
		var to: Vector3 = _dive["to"]
		player.global_position = to + Vector3.UP * 0.6
		player.velocity = Vector3.ZERO
		if player.hero != null:
			player.hero.visible = true
		_dive = {}
	_rise = {}
	for p: Dictionary in _pools:
		var n := _wr_node(p.get("node"))
		if n != null and visual_out:
			n.call("erupt", 0.6)
	_pools.clear()
	for e: Dictionary in _erupts:
		for nv: Variant in (e.get("nodes", []) as Array):
			var n := _wr_node(nv)
			if n != null:
				n.call("erupt", 0.4)
	_erupts.clear()
	for m: Dictionary in _meteors:
		var n := _wr_node(m.get("rock"))
		if n != null:
			n.call("explode")
	_meteors.clear()
	_burn_next.clear()
	_volc = {}
	_vcam_release()


static func _wr_node(v: Variant) -> Node3D:
	if v is WeakRef:
		var o: Variant = (v as WeakRef).get_ref()
		if o != null and is_instance_valid(o) and o is Node3D:
			return o as Node3D
	return null


# ---------- 每帧 ----------

func _tick(dt: float) -> void:
	_clock += dt
	_pools_tick(dt)
	if not _fruit_on():
		_vcam_release()
		return
	_burn_tick()
	_fists_tick()
	_cracks_tick()
	_dive_tick(dt)
	_erupts_tick()
	_meteors_tick()
	_volc_tick()
	_vcam_tick(dt)


# ---------- 熔池 ----------

## 一滩圆熔池（c = 地面上的池心）。新池盖住老池的中心就把老的顶掉（不叠两层）；满了顶掉最老的
func spawn_pool(c: Vector3, r: float, life := POOL_LIFE, aw := false) -> Dictionary:
	for i in range(_pools.size() - 1, -1, -1):
		var o: Dictionary = _pools[i]
		if int(o["shape"]) == 0 and _flat_d(o["c"], c) < r * 0.7:
			_pool_drop(i, 0.3)
	while _pools.size() >= POOL_MAX:
		_pool_drop(0, 0.5)
	_pool_id += 1
	var node := RbPool.make_pool(c, r, life, aw)
	var d := {"id": _pool_id, "shape": 0, "c": c, "r": r, "a": c, "b": c, "w": r * 2.0, "life": life, "t": 0.0, "rev": 0.0,
		"aw": aw, "node": weakref(node) if node != null else null}
	_pools.append(d)
	_st_add("pools_made")
	HeroFx.send(player, FX_POOL, c, Vector3(r, life, 0.0), 1000.0 if aw else 0.0)
	return d


## 一条熔脉（a → b，地面）：rev 秒里沿长度铺开（跟着地裂前锋），没铺到的那段不烫人、不算池
func spawn_strip(a: Vector3, b: Vector3, w: float, life: float, aw: bool, rev: float) -> Dictionary:
	while _pools.size() >= POOL_MAX:
		_pool_drop(0, 0.5)
	_pool_id += 1
	var node := RbPool.make_strip(a, b, w, life, aw, rev)
	var d := {"id": _pool_id, "shape": 1, "c": (a + b) * 0.5, "r": a.distance_to(b) * 0.5, "a": a, "b": b, "w": w, "life": life, "t": 0.0, "rev": rev,
		"aw": aw, "node": weakref(node) if node != null else null}
	_pools.append(d)
	_st_add("pools_made")
	var roll := roundf(w * 10.0) + floorf(life) * 100.0 + (10000.0 if aw else 0.0)
	HeroFx.send(player, FX_STRIP, a, b - a, roll)
	return d


func _pool_drop(i: int, fade: float) -> void:
	var p: Dictionary = _pools[i]
	var n := _wr_node(p.get("node"))
	if n != null:
		n.call("erupt", fade)
	_pools.remove_at(i)


func _pools_tick(dt: float) -> void:
	for i in range(_pools.size() - 1, -1, -1):
		var p: Dictionary = _pools[i]
		p["t"] = float(p["t"]) + dt
		if float(p["t"]) >= float(p["life"]):
			_pools.remove_at(i)


static func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## 点 p 在不在这滩池的地面范围里（pad = 额外放宽；熔脉只算已铺开的那段）
func _in_pool(p: Dictionary, at: Vector3, pad: float) -> bool:
	if int(p["shape"]) == 0:
		return _flat_d(p["c"], at) <= float(p["r"]) + pad
	var a: Vector3 = p["a"]
	var b: Vector3 = p["b"]
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var L := ab.length()
	if L < 0.01:
		return _flat_d(a, at) <= float(p["w"]) * 0.5 + pad
	var u := ab / L
	var ap := Vector2(at.x - a.x, at.z - a.z)
	var along := ap.dot(u)
	var shown := L * clampf(float(p["t"]) / maxf(float(p["rev"]), 0.01), 0.0, 1.0)
	if along < -pad or along > shown + pad:
		return false
	return absf(ap.dot(Vector2(-u.y, u.x))) <= float(p["w"]) * 0.5 + pad


## 池面多高（圆池 = 池心的地面；熔脉 = 两头的低处）
static func _pool_y(p: Dictionary) -> float:
	if int(p["shape"]) == 0:
		return (p["c"] as Vector3).y
	return minf((p["a"] as Vector3).y, (p["b"] as Vector3).y)


## at 站在哪滩池里（离池面 h 以内）；没有返回 {}
func pool_at(at: Vector3, h: float, pad := 0.0) -> Dictionary:
	for i in range(_pools.size() - 1, -1, -1):
		var p: Dictionary = _pools[i]
		if at.y - _pool_y(p) <= h and at.y - _pool_y(p) >= -1.5 and _in_pool(p, at, pad):
			return p
	return {}


func pools_n() -> int:
	return _pools.size()


func pool_list() -> Array:
	return _pools


func self_in_pool() -> bool:
	return not pool_at(player.global_position, SELF_H).is_empty()


## 灼烧：脚下在熔池里的敌人每 0.5 秒烫一下（几滩叠着也只算一下）；chip = 只扣血不打断
func _burn_tick() -> void:
	if _pools.is_empty():
		return
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var br := Proj.body_r(e)
		var foot := ec - Vector3.UP * minf(br, 1.0)
		var p := pool_at(foot, BURN_H, br * 0.5)
		if p.is_empty():
			continue
		var key := e.get_instance_id()
		if _clock < float(_burn_next.get(key, -1.0)):
			continue
		_burn_next[key] = _clock + BURN_GAP
		var u := BURN_U_AW if bool(p["aw"]) else BURN_U
		var info := {"dmg": units(u), "kb": 0.0, "stun": 0.0, "pstun": 0.0, "heavy": false, "launch": "", "chip": true, "ranged": true,
			"dir": Vector3.UP, "contact": ec}
		if _hit_one(e, info) >= 0:
			_st_add("burn")


## 熔躯：自己站在自己的熔池里 —— 受到伤害 −20%、击退 −40%
func hurt_hook(_src: Node3D, info: Dictionary) -> Dictionary:
	if not _fruit_on() or not self_in_pool():
		return {}
	var one := info.duplicate()
	one["dmg"] = float(info.get("dmg", 8.0)) * SELF_TAKE
	one["kb"] = float(info.get("kb", 6.0)) * SELF_KB
	_st_add("self_cut")
	return {"info": one}


# ---------- 判定小工具 ----------

## 一根竖着的圆柱（地面 g、半径 r、高 h）里的敌人各挨一下；返回打中的。info 里 dir 缺省 = 往外 + 往上（launch up）
func _col_hit(g: Vector3, r: float, h: float, info: Dictionary, skip: Array = []) -> Array:
	var out: Array = []
	for e in Proj.targets(player.get_tree()):
		if skip.has(e) or not Proj.alive(e):
			continue
		var ec := Proj.aim_of(e)
		var br := Proj.body_r(e)
		if _flat_d(ec, g) > r + br:
			continue
		if ec.y < g.y - 1.5 - br or ec.y > g.y + h + br:
			continue
		var one := info.duplicate()
		if not one.has("dir"):
			var o := Vector3(ec.x - g.x, 0.0, ec.z - g.z)
			o = o.normalized() if o.length_squared() > 0.01 else Vector3.ZERO
			one["dir"] = (o * 0.35 + Vector3.UP).normalized()
		one["contact"] = ec - (one["dir"] as Vector3) * minf(br, 0.8)
		if _hit_one(e, one) >= 0:
			out.append(e)
	return out


func _launch_info(u: float, kb := 14.0, stun := 0.8, pstun := 0.6, heavy := true, brk := false) -> Dictionary:
	return {"dmg": units(u), "kb": kb, "stun": stun, "pstun": pstun, "heavy": heavy, "brk": brk, "launch": "up"}


func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-4 else fb


func _fwd_flat() -> Vector3:
	return _flat(player.air._fwd(), Vector3.FORWARD)


func _cam() -> Node:
	return player.cam


func _flare(v := 1.0) -> void:
	var b := RbBody.of(player.hero)
	if b != null:
		b.call("flare", v)


func _hand() -> Vector3:
	var b := RbBody.of(player.hero)
	if b != null:
		return b.call("hand_pos", true)
	return player.center() + Vector3.UP * 0.3


# ---------- 画面标签（招式的 start / hit）----------

func _layer_fx(tag: String, phase: String, id: String, _data: Dictionary) -> void:
	var aw := move_aw(id)
	var c := player.center()
	if phase == "start":
		match tag:
			"fist":
				_lock_aim(id, false)
				Vfx.cast_charge(_hand(), Color.WHITE.lerp(Def.LAVA, 0.5), 0.3)
				QiFx.wave(c - Vector3.UP * 0.6, 3.2, RbFx.PAL["main"], 0.3, true, 0.035)
				_flare(1.0)
				Sfx.play("elem_fire_cast", -6.0, 0.93)
			"quake", "river", "erupt", "volcano":
				if tag == "quake" or tag == "river":
					_lock_aim(id, true)
				QiFx.wave(c - Vector3.UP * 0.6, 4.5 if tag == "quake" else 7.0, RbFx.pal(aw)["main"], 0.35, true, 0.05)
				_flare(1.0)
				Sfx.play("elem_fire_cast", -6.0, 0.88)
			"storm":
				Vfx.cast_charge(_hand() + Vector3.UP * 0.6, Color.WHITE.lerp(Def.GOLD, 0.5), 0.3)
				_flare(1.0)
			"dive":
				_flare(0.6)
		return
	if phase != "hit":
		return
	match tag:
		"eat":
			_eat_hit()
		"awk":
			_awk_hit()
		"fist":
			_fire_fist()
		"quake":
			_start_crack(false)
		"river":
			_start_crack(true)
		"dive":
			_dive_begin(aw)
		"rise":
			_rise_hit()
		"erupt":
			_erupt_hit()
		"storm":
			_storm_hit()
		"volcano":
			_volcano_hit()


## 起手那一刻定方向（E 带俯仰对准目标、没目标略往下扎；Z 只要水平方向）
func _lock_aim(id: String, flat: bool) -> void:
	var air := player.air
	var t: Node3D = air.target if air._alive(air.target) else null
	var d := aim_dir(t)
	if flat:
		d = _flat(d, _fwd_flat())
	elif t == null:
		d = (_fwd_flat() + Vector3.DOWN * E_DROP).normalized()
	_aim_lock = {"id": id, "d": d, "t": _clock}


## 取起手时定的方向（同一招、1.5 秒内）；没有就现算
func _locked_dir(id: String, fallback: Vector3) -> Vector3:
	if not _aim_lock.is_empty() and str(_aim_lock["id"]) == id and _clock - float(_aim_lock["t"]) < 1.5:
		var d: Vector3 = _aim_lock["d"]
		_aim_lock = {}
		return d
	return fallback


func _eat_hit() -> void:
	var c := player.center()
	var aw := _look_aw()
	RbFx.burst(c, aw)
	var g := RbFx.ground(c)
	if c.y - g.y < 5.0:
		spawn_pool(g, EAT_POOL_R, POOL_LIFE, aw)
		blast(g, 1.6, 0.4)
	HeroFx.send(player, FX_EAT, c, Vector3.UP, 1000.0 if aw else 0.0)
	_cam().add_trauma(0.25)
	Sfx.play("fist_boom", -6.0, 0.7)


func _awk_hit() -> void:
	var c := player.center()
	RbFx.burst(c, true, true)
	var g := RbFx.ground(c)
	if c.y - g.y < 5.0:
		spawn_pool(g, 3.4, POOL_LIFE, true)
	HeroFx.send(player, FX_AWK, c, Vector3.UP, 1000.0)
	_cam().add_trauma(0.35)
	Sfx.play("awaken", -5.0, 0.75)
	Sfx.play("quake", -8.0, 0.8)


# ---------- E 熔岩崩拳：巨拳 ----------

func _fire_fist() -> void:
	var air := player.air
	var t: Node3D = air.target if air._alive(air.target) else null
	var d0 := aim_dir(t)
	if t == null:
		d0 = (_fwd_flat() + Vector3.DOWN * E_DROP).normalized()
	var d := _locked_dir(str(air.move_id), d0)
	var o := player.center() + _flat(d) * 1.1 + Vector3.UP * 0.2
	var node := RbRock.make(0, o, d, false, E_SIZE)
	_fists.append({"o": o, "d": d, "dist": 0.0, "t0": _clock, "gen": _gen, "node": weakref(node) if node != null else null})
	_st_add("fist")
	HeroFx.send(player, FX_FIST, o, d * E_RANGE, 0.0)
	var cam := _cam()
	cam.fov_punch(7.0)
	cam.add_trauma(0.25)
	cam.kick_rush(0.5)
	Combat.hitstop(0.05)
	air._warp(o + d * 3.0, 1.3)
	_flare(1.0)
	Sfx.play("inh_rongyan_bengquan_sig", 1.0)


func _fists_tick() -> void:
	if _fists.is_empty():
		return
	var tgs := Proj.targets(player.get_tree())
	for i in range(_fists.size() - 1, -1, -1):
		var f: Dictionary = _fists[i]
		if int(f["gen"]) != _gen:
			_fists.remove_at(i)
			continue
		var prev := float(f["dist"])
		var dist := minf((_clock - float(f["t0"])) * E_SPD, E_RANGE)
		f["dist"] = dist
		var o: Vector3 = f["o"]
		var d: Vector3 = f["d"]
		var pos := o + d * dist
		var node := _wr_node(f.get("node"))
		if node != null:
			node.call("move_to", pos, d)
		# 砸中第一个人
		var hit_e: Node3D = null
		var best := INF
		for e in tgs:
			if not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var br := Proj.body_r(e)
			var along := (ec - o).dot(d)
			if along < prev - 1.5 or along > dist + br:
				continue
			if ((ec - o) - d * along).length() > E_W + br:
				continue
			if along < best:
				best = along
				hit_e = e
		if hit_e != null:
			var ec2 := Proj.aim_of(hit_e)
			var cp := ec2 - d * minf(Proj.body_r(hit_e), 0.8)
			# 12-02 双开实测：击退 10 会把人推出巨拳自己砸出的熔池（推开 3.7 米，池 3 米）→ E 接 R 的喷泉落空。改成轻推，人留在池里
			var info := {"dmg": units(E_U), "kb": E_KB, "stun": 0.6, "pstun": 0.45, "heavy": true, "ranged": true, "launch": "", "dir": d, "contact": cp}
			if _hit_one(hit_e, info) >= 0:
				_st_add("fist_hits")
				Combat.hitstop(0.07)
				_cam().add_trauma(0.3)
				Sfx.play("fist_boom", -2.0, 0.7)
			_fist_boom(f, cp, [hit_e])
			_fists.remove_at(i)
			continue
		# 撞地 / 飞到头
		var gy := floor_y(pos)
		if pos.y <= gy + 0.35 or dist >= E_RANGE:
			_fist_boom(f, Vector3(pos.x, maxf(pos.y, gy + 0.2), pos.z), [])
			_fists.remove_at(i)


## 巨拳炸开：波及一圈、落点留熔池、炸一个浅坑（平时的招：浅、半径小）
func _fist_boom(f: Dictionary, at: Vector3, skip: Array) -> void:
	var d: Vector3 = f["d"]
	var node := _wr_node(f.get("node"))
	if node != null:
		node.call("explode", at)
	else:
		RbFx.boom(at, d, E_SPLASH_R, false, true)
	HeroFx.send(player, FX_BOOM, at, d, 0.0)
	var n := hit_area(at, E_SPLASH_R, {"dmg": units(E_SPLASH_U), "kb": 6.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "ranged": true}, skip)
	if n > 0:
		_st_add("splash_hits", n)
	var g := Vector3(at.x, floor_y(at), at.z)
	if at.y - g.y <= POOL_DROP:
		var p := spawn_pool(g, E_POOL_R, POOL_LIFE, false)
		stat["last_fist_pool"] = p["c"]
		if at.y - g.y < 3.0:
			blast(g, 1.8, 0.5, d)
	_st_add("boom")
	_cam().add_trauma(0.15)
	Sfx.play("elem_earth_rise", -5.0, 0.94)


# ---------- Z 地脉崩 / 觉醒 Z 熔河决：地裂 ----------

func _start_crack(wave: bool) -> void:
	var air := player.air
	var t: Node3D = air.target if air._alive(air.target) else null
	var f := _flat(_locked_dir(str(air.move_id), aim_dir(t)), _fwd_flat())
	var c := player.center()
	var a := c + f * 1.5
	a.y = floor_y(a)
	var L := AZ_LEN if wave else Z_LEN
	var spd := AZ_SPD if wave else Z_SPD
	var b := a + f * L
	b.y = floor_y(b)
	var w_hit := AZ_W * 0.5 if wave else Z_W
	var info := {"dmg": units(AZ_U), "kb": 24.0, "stun": 1.0, "pstun": 0.8, "heavy": true, "brk": true, "launch": "fwd", "dir": (f + Vector3.UP * 0.45).normalized()} if wave \
		else {"dmg": units(Z_U), "kb": 14.0, "stun": 0.8, "pstun": 0.6, "heavy": true, "brk": false, "launch": "up", "dir": (f * 0.25 + Vector3.UP).normalized()}
	_cracks.append({"a": a, "f": f, "len": L, "spd": spd, "w": w_hit, "info": info, "hit": [], "t0": _clock, "gen": _gen, "aw": wave, "tr": 0.0, "wave": wave})
	var vis_w := AZ_W if wave else Z_STRIP_W
	RbFx.crack_run(a, b, vis_w, wave, spd, wave)
	HeroFx.send(player, FX_RIVER if wave else FX_CRACK, a, b - a, vis_w + (1000.0 if wave else 0.0))
	var strip := spawn_strip(a, b, vis_w, RIVER_LIFE if wave else STRIP_LIFE, wave, L / spd)
	stat["last_strip_len"] = a.distance_to(b)
	stat["last_strip_w"] = float(strip["w"])
	_st_add("river" if wave else "crack")
	var g := Vector3(c.x, floor_y(c), c.z)
	QiFx.wave(g + Vector3.UP * 0.2, 4.0 if not wave else 6.0, RbFx.pal(wave)["main"], 0.4, false, 0.06)
	if RbFx.ok():
		RbFx.rocks(a, Vector3.UP + f * 0.5, 8 if not wave else 12, 6.0, 1.0, wave)
	var cam := _cam()
	cam.add_trauma(0.35 if not wave else 0.5)
	cam.fov_punch(5.0 if not wave else 8.0)
	Combat.hitstop(0.05)
	Sfx.play("quake", -3.0, 0.9 if not wave else 0.7)
	Sfx.play("slam", -5.0, 0.8)


func _cracks_tick() -> void:
	if _cracks.is_empty():
		return
	var tgs := Proj.targets(player.get_tree())
	for i in range(_cracks.size() - 1, -1, -1):
		var k: Dictionary = _cracks[i]
		if int(k["gen"]) != _gen:
			_cracks.remove_at(i)
			continue
		var a: Vector3 = k["a"]
		var f: Vector3 = k["f"]
		var L := float(k["len"])
		var s := minf((_clock - float(k["t0"])) * float(k["spd"]), L)
		var wave := bool(k["wave"])
		# 一路真犁沟（每 3 米一段，跟着前锋）
		while float(k["tr"]) + 3.0 <= s + 0.01 or (s >= L and float(k["tr"]) < L - 0.01):
			var s0 := float(k["tr"])
			var s1 := minf(s0 + 3.0, L)
			var p0 := a + f * s0
			var p1 := a + f * s1
			p0.y = floor_y(p0)
			p1.y = floor_y(p1)
			trench(p0, p1, 3.2 if wave else 1.6, 1.0 if wave else 0.55)
			_st_add("trench")
			k["tr"] = s1
		var done: Array = k["hit"]
		var w := float(k["w"])
		for e in tgs:
			if done.has(e) or not Proj.alive(e):
				continue
			var ec := Proj.aim_of(e)
			var br := Proj.body_r(e)
			var rel := Vector3(ec.x - a.x, 0.0, ec.z - a.z)
			var along := rel.dot(f)
			if along < -1.0 or along > s + br:
				continue
			if (rel - f * along).length() > w + br:
				continue
			var gy := floor_y(ec)
			if ec.y - gy > Z_H + br:
				continue      # 飞高了：地裂够不着
			done.append(e)
			var one: Dictionary = (k["info"] as Dictionary).duplicate()
			one["contact"] = ec
			if _hit_one(e, one) >= 0:
				_st_add("river_hits" if wave else "crack_hits")
				if not wave:
					_st_add("launch_up")
				RbFx.geyser(Vector3(ec.x, gy, ec.z), 1.4 if not wave else 2.0, 5.0, wave)
				Combat.hitstop(0.05 if not wave else 0.08)
				_cam().add_trauma(0.2 if not wave else 0.32)
				Sfx.play("elem_fire_hit", -2.0, 0.93)
		if s >= L:
			_cracks.remove_at(i)


# ---------- Q 熔遁 / 觉醒 Q 地涌巨拳：钻地 ----------

## 出口：离目标最近的那滩熔池（离我 30 米内、离目标 9 米内）里离目标最近的一点；没有就朝目标钻 free 米（停在他身前 2.5 米）；没目标往前钻 12 米
func _dive_exit(aw: bool) -> Dictionary:
	var air := player.air
	var t: Node3D = air.target if air._alive(air.target) else null
	var from := player.global_position
	var free := AQ_FREE if aw else Q_FREE
	if t != null:
		var tp := Proj.aim_of(t)
		var best := {}
		var bd := INF
		var bp := Vector3.ZERO
		for p: Dictionary in _pools:
			if _flat_d(p["c"], from) > Q_POOL_SEEK + float(p["r"]):
				continue
			var q := _pool_point_near(p, tp)
			var dq := _flat_d(q, tp)
			if dq > Q_POOL_NEAR or _flat_d(q, from) > Q_POOL_SEEK:
				continue
			if dq < bd:
				bd = dq
				best = p
				bp = q
		if not best.is_empty():
			return {"to": Vector3(bp.x, floor_y(bp), bp.z), "pool": true, "tgt": t}
		var dir := _flat(tp - from, _fwd_flat())
		var dist := minf(maxf(_flat_d(tp, from) - Q_STOP, 0.0), free)
		var to := from + dir * dist
		return {"to": Vector3(to.x, floor_y(to), to.z), "pool": false, "tgt": t}
	var to2 := from + _fwd_flat() * minf(12.0, free)
	return {"to": Vector3(to2.x, floor_y(to2), to2.z), "pool": false, "tgt": null}


## 这滩池里离 tp 最近的一点（圆池：池心朝 tp 方向、不出池边的八成；熔脉：线段上最近点）
func _pool_point_near(p: Dictionary, tp: Vector3) -> Vector3:
	if int(p["shape"]) == 0:
		var c: Vector3 = p["c"]
		var d := Vector3(tp.x - c.x, 0.0, tp.z - c.z)
		var L := d.length()
		var r := float(p["r"]) * 0.8
		return c + (d / L * minf(L, r) if L > 0.01 else Vector3.ZERO)
	var a: Vector3 = p["a"]
	var b: Vector3 = p["b"]
	var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var t := clampf(Vector3(tp.x - a.x, 0.0, tp.z - a.z).dot(ab) / maxf(ab.length_squared(), 1e-4), 0.0, 1.0)
	return a.lerp(b, t)


func _dive_begin(aw: bool) -> void:
	var from := player.global_position
	var g_from := Vector3(from.x, floor_y(from), from.z)
	var ex := _dive_exit(aw)
	var to: Vector3 = ex["to"]
	var in_pool := not pool_at(from, SELF_H + 2.0).is_empty()
	var from_pool := bool(ex["pool"])
	_dive = {"t": 0.0, "from": from, "to": to, "aw": aw, "gen": _gen, "warned": false, "pool": from_pool,
		"r": AQ_R if aw else (Q_R_POOL if from_pool else Q_R), "u": AQ_U if aw else (Q_U_POOL if from_pool else Q_U),
		"tgt": weakref(ex["tgt"]) if ex["tgt"] != null else null}
	stat["dive_from"] = from
	stat["dive_to"] = to
	stat["dive_dist"] = _flat_d(from, to)
	stat["dive_from_pool"] = from_pool
	stat["dive_warn_t"] = -1.0
	stat["dive_hit_t"] = -1.0
	stat["dive_t0"] = _clock
	_st_add("dive")
	if player.hero != null:
		player.hero.visible = false
	player.air._iframe = maxf(float(player.air._iframe), Q_DIVE_T + 0.15)
	if not in_pool and from.y - g_from.y < 5.0:
		spawn_pool(g_from, Q_IN_R, POOL_LIFE, aw)
	RbFx.dive(g_from, aw)
	HeroFx.send(player, FX_DIVE, g_from, to - g_from, 1000.0 if aw else 0.0)
	Sfx.play("elem_fire_cast", -5.0, 0.88)
	Sfx.play("elem_earth_rise", -8.0, 1.03)


func _dive_tick(dt: float) -> void:
	if _dive.is_empty():
		return
	if int(_dive["gen"]) != _gen:
		_dive = {}
		return
	_dive["t"] = float(_dive["t"]) + dt
	var t := float(_dive["t"])
	var from: Vector3 = _dive["from"]
	var to: Vector3 = _dive["to"]
	var aw := bool(_dive["aw"])
	var r := float(_dive["r"])
	# 地底下走（人藏着；镜头跟着走过去）
	var k := clampf(t / Q_DIVE_T, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var at := from.lerp(to + Vector3.UP * 0.6, e)
	at.y = maxf(floor_y(at) + 0.3, at.y - 0.4)
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.air._iframe = maxf(float(player.air._iframe), 0.12)
	# 出口提前冒泡发亮（PvP 的读招）
	if not bool(_dive["warned"]) and t >= Q_DIVE_T - Q_WARN:
		_dive["warned"] = true
		stat["dive_warn_t"] = _clock
		RbFx.warn(to, r, Q_WARN, aw)
		for p: Dictionary in _pools:
			if _in_pool(p, to, 0.5):
				var n := _wr_node(p.get("node"))
				if n != null:
					n.call("boil_for", Q_WARN)
		HeroFx.send(player, FX_WARN, to, Vector3.UP, r)
		Sfx.play("elem_fire_cast", -8.0, 0.85)
	if t >= Q_DIVE_T:
		_dive_emerge()


func _dive_emerge() -> void:
	var to: Vector3 = _dive["to"]
	var aw := bool(_dive["aw"])
	var tn: Node3D = null
	var tw: Variant = _dive.get("tgt")
	if tw is WeakRef:
		var o: Variant = (tw as WeakRef).get_ref()
		if o != null and is_instance_valid(o) and Proj.alive(o as Node3D):
			tn = o as Node3D
	_rise = {"exit": to, "r": float(_dive["r"]), "u": float(_dive["u"]), "pool": bool(_dive["pool"]), "aw": aw, "gen": _gen}
	_dive = {}
	var old := player.global_position
	player.global_position = to + Vector3.UP * 0.6
	player.velocity = Vector3.ZERO
	if tn != null:
		var d := Proj.aim_of(tn) - player.global_position
		player.face_now(atan2(-d.x, -d.z))
	if player.cam != null and player.cam.has_method("warp_follow"):
		player.cam.warp_follow(old - player.global_position)
	if player.hero != null:
		player.hero.visible = true
	if not player.air.kit_move("rb38_aq2" if aw else "rb38_q2", tn, false, false):
		_rise_hit()      # 出不了招（被控住了之类）：上勾照样出来


func _rise_hit() -> void:
	if _rise.is_empty() or int(_rise["gen"]) != _gen:
		_rise = {}
		return
	var ex: Vector3 = _rise["exit"]
	var r := float(_rise["r"])
	var u := float(_rise["u"])
	var aw := bool(_rise["aw"])
	var from_pool := bool(_rise["pool"])
	_rise = {}
	var info := _launch_info(u, 18.0 if aw else 14.0, 1.0 if aw else 0.8, 0.8 if aw else 0.6, true, aw)
	var hits := _col_hit(ex, r, 6.0, info)
	stat["dive_hit_t"] = _clock
	stat["rise_hits"] = hits.size()
	if hits.size() > 0:
		_st_add("rise_hit_n", hits.size())
		Combat.hitstop(0.07 if not aw else 0.1)
	RbFx.emerge(ex, r, aw, aw)
	HeroFx.send(player, FX_RISE, ex, Vector3.UP, r + (1000.0 if aw else 0.0))
	if not from_pool:
		spawn_pool(ex, AQ_POOL_R if aw else Q_OUT_R, POOL_LIFE, aw)
	blast(ex, 2.4 if aw else 1.6, 0.9 if aw else 0.5)
	var cam := _cam()
	cam.add_trauma(0.35 if not aw else 0.55)
	cam.fov_punch(6.0 if not aw else 10.0)
	cam.kick_rush(0.4)
	_flare(1.0)
	Sfx.play("elem_fire_hit", -1.0, 0.91)
	Sfx.play("quake", -6.0, 0.9 if not aw else 0.7)


# ---------- R 火山崩：身周一圈 + 所有熔池喷发 ----------

func _erupt_hit() -> void:
	var c := player.center()
	var g := Vector3(c.x, floor_y(c), c.z)
	var near := c.y - g.y < 5.0
	var hit: Array = []
	# 身周一圈（挑空）
	var ring := _col_hit(g if near else c - Vector3.UP * 2.0, R_RING, 6.0, _launch_info(R_RING_U, 12.0, 0.7, 0.5))
	stat["ring_hits"] = ring.size()
	RbFx.slam(g if near else c, R_RING, false)
	HeroFx.send(player, FX_SLAM, g if near else c, Vector3.UP, 0.0)
	if near:
		blast(g, 1.4, 0.5)      # 自己脚下：浅、小（试剑台的「翻石板」圈太大会糊满镜头前）
	# 30 米内自己所有的熔池：先冒泡 0.35 秒，再按远近接连喷（池用掉）
	var n_pools := 0
	for i in range(_pools.size() - 1, -1, -1):
		var p: Dictionary = _pools[i]
		var pd := _flat_d(_pool_point_near(p, c), c)
		if pd > R_SEEK:
			continue
		n_pools += 1
		_pools.remove_at(i)
		_schedule_pool_erupt(p, R_BOIL + pd / 60.0, R_GEY_U, false, hit)
	stat["erupt_pools"] = n_pools
	stat["erupt_t0"] = _clock
	_st_add("erupt")
	var cam := _cam()
	cam.add_trauma(0.45)
	cam.fov_punch(8.0)
	cam.impact(0.2)
	Combat.hitstop(0.06)
	_flare(1.0)
	Sfx.play("fist_boom", -2.0, 0.55)
	Sfx.play("quake", -3.0, 0.75)


## 一滩池排进喷发表：冒泡 boil 秒（池面变亮、翻泡），然后喷（圆池一柱；熔脉每 3 米一柱，按离起点远近错开）
func _schedule_pool_erupt(p: Dictionary, delay: float, u: float, aw_fx: bool, hit: Array) -> void:
	var pts: Array = []
	var rr := float(p["r"])
	if int(p["shape"]) == 0:
		pts.append([p["c"], 0.0])
	else:
		var a: Vector3 = p["a"]
		var b: Vector3 = p["b"]
		var L := a.distance_to(b)
		var shown := L * clampf(float(p["t"]) / maxf(float(p["rev"]), 0.01), 0.0, 1.0)
		var n := maxi(int(shown / R_STRIP_GAP), 0) + 1
		for k in n:
			var s := minf(float(k) * R_STRIP_GAP, shown)
			pts.append([a.lerp(b, s / maxf(L, 0.01)), float(k) * 0.03])
		rr = float(p["w"]) * 0.5 + 0.6
	var node := _wr_node(p.get("node"))
	var boil := minf(delay, R_BOIL)
	if node != null:
		node.call("boil_for", boil)
	HeroFx.send(player, FX_BOIL, p["c"], Vector3(float(p["r"]), 0.0, 0.0), 0.0)
	_erupts.append({"t": _clock + delay, "pts": pts, "r": rr, "u": u, "aw": aw_fx or bool(p["aw"]), "nodes": [p.get("node")], "hit": hit, "gen": _gen,
		"shape": int(p["shape"]), "t_boil": _clock})


func _erupts_tick() -> void:
	if _erupts.is_empty():
		return
	for i in range(_erupts.size() - 1, -1, -1):
		var e: Dictionary = _erupts[i]
		if int(e["gen"]) != _gen:
			_erupts.remove_at(i)
			continue
		var pts: Array = e["pts"]
		var t0 := float(e["t"])
		var left := false
		for k in pts.size():
			var pk: Array = pts[k]
			if pk.size() > 2:
				continue
			if _clock < t0 + float(pk[1]):
				left = true
				continue
			pk.append(true)
			var g: Vector3 = pk[0]
			var r := float(e["r"])
			var aw := bool(e["aw"])
			var hit: Array = e["hit"]
			var got := _col_hit(g, r + 0.6, R_GEY_H, _launch_info(float(e["u"]), 14.0, 0.8, 0.6), hit)
			hit.append_array(got)
			if got.size() > 0:
				_st_add("geyser_hits", got.size())
				Combat.hitstop(0.05)
				Sfx.play("elem_fire_hit", -3.0, 0.94)
			RbFx.geyser(g, r, R_GEY_H, aw, int(e["shape"]) == 0)
			HeroFx.send(player, FX_GEYSER, g, Vector3(r, 0.0, 0.0), 1000.0 if aw else 0.0)
			blast(g, minf(r * 0.6, 2.2), 0.6)
			_st_add("geysers")
			if float(stat.get("first_geyser_t", -1.0)) < float(stat.get("erupt_t0", 0.0)):
				stat["first_geyser_t"] = _clock
			_cam().add_trauma(0.18)
			Sfx.play("quake", -7.0, 1.0)
		if not left:
			for nv: Variant in (e["nodes"] as Array):
				var n := _wr_node(nv)
				if n != null:
					n.call("erupt", 0.35)
			_erupts.remove_at(i)


# ---------- 觉醒 E 熔岩流星 ----------

func _storm_hit() -> void:
	var air := player.air
	var t: Node3D = air.target if air._alive(air.target) else null
	if t != null and Proj.aim_of(t).distance_to(player.center()) > AE_SEEK + Proj.body_r(t):
		t = null
	var base := player.center() + _fwd_flat() * AE_FWD
	if t != null:
		base = Proj.aim_of(t)
	var back := -_fwd_flat()
	for i in AE_N:
		_meteors.append({"lock": _clock + 0.05 + float(i) * AE_GAP, "land": _clock + 0.05 + float(i) * AE_GAP + AE_WARN, "tgt": weakref(t) if t != null else null,
			"base": base, "i": i, "gen": _gen, "pos": Vector3.INF, "rock": null, "from": Vector3.ZERO, "back": back})
	_st_add("storm")
	_cam().add_trauma(0.2)
	Sfx.play("ult", -8.0, 1.1)


func _meteors_tick() -> void:
	if _meteors.is_empty():
		return
	for i in range(_meteors.size() - 1, -1, -1):
		var m: Dictionary = _meteors[i]
		if int(m["gen"]) != _gen:
			_meteors.remove_at(i)
			continue
		if (m["pos"] as Vector3) == Vector3.INF:
			if _clock < float(m["lock"]):
				continue
			# 锁落点：目标这一刻在哪（第一颗正砸脚下，后面的散一点）；没目标砸在原定的那片
			var bp: Vector3 = m["base"]
			var tw: Variant = m.get("tgt")
			if tw is WeakRef:
				var o: Variant = (tw as WeakRef).get_ref()
				if o != null and is_instance_valid(o) and Proj.alive(o as Node3D):
					bp = Proj.aim_of(o as Node3D)
			var ii := int(m["i"])
			if ii > 0:
				var a := randf() * TAU
				bp += Vector3(cos(a), 0.0, sin(a)) * AE_SCATTER * randf_range(0.3, 1.0)
			var pos := Vector3(bp.x, floor_y(bp), bp.z)
			m["pos"] = pos
			var back: Vector3 = m["back"]
			var from := pos + Vector3.UP * 22.0 + back * 8.0 + back.cross(Vector3.UP) * randf_range(-4.0, 4.0)
			m["from"] = from
			RbFx.warn(pos, AE_R, AE_WARN, true)
			var rk := RbRock.make(1, from, pos - from, true, 1.6)
			m["rock"] = weakref(rk) if rk != null else null
			HeroFx.send(player, FX_METEOR, pos, from - pos, 1000.0)
			Sfx.play("elem_fire_cast", -9.0, 0.85)
			continue
		var pos2: Vector3 = m["pos"]
		var from2: Vector3 = m["from"]
		var k := clampf((_clock - float(m["lock"])) / AE_WARN, 0.0, 1.0)
		var rk2 := _wr_node(m.get("rock"))
		if rk2 != null:
			rk2.call("move_to", from2.lerp(pos2, k * k), pos2 - from2)
		if _clock < float(m["land"]):
			continue
		# 砸下来
		if rk2 != null:
			rk2.call("explode", pos2 + Vector3.UP * 0.3)
		else:
			RbFx.boom(pos2 + Vector3.UP * 0.3, Vector3.DOWN, AE_R, true)
		# 一柱（不是贴地一个球）：浮在离地 3 米上下的人也砸得着（12-02 双开实测）
		var n := _col_hit(pos2, AE_R, 5.0, {"dmg": units(AE_U), "kb": 5.0, "stun": 0.4, "pstun": 0.3, "heavy": false, "ranged": true, "launch": ""}).size()
		if n > 0:
			_st_add("meteor_hits", n)
		spawn_pool(pos2, AE_POOL_R, POOL_LIFE, true)
		blast(pos2, 1.6, 0.6)
		_st_add("meteor")
		_cam().add_trauma(0.15)
		Sfx.play("fist_boom", -5.0, 0.75)
		_meteors.remove_at(i)


# ---------- 觉醒 R 火山降世（终结）----------

## 锁定：40 米内最近的敌人（锁着的那个在范围里就是它）
func _volc_target() -> Node3D:
	var air := player.air
	var c := player.center()
	if air._alive(air.target) and Proj.aim_of(air.target).distance_to(c) <= AR_SEEK:
		return air.target
	var best: Node3D = null
	var bd := AR_SEEK
	for e in Proj.targets(player.get_tree()):
		if not Proj.alive(e):
			continue
		var d := Proj.aim_of(e).distance_to(c)
		if d < bd:
			bd = d
			best = e
	return best


func _volcano_hit() -> void:
	var t := _volc_target()
	var c := player.center()
	var at := c + _fwd_flat() * AR_FWD
	if t != null:
		at = Proj.aim_of(t)
	var g := Vector3(at.x, floor_y(at), at.z)
	var bombs: Array = []
	for i in 6:
		var a := TAU * float(i) / 6.0 + randf() * 0.5
		bombs.append(g + Vector3(cos(a), 0.0, sin(a)) * randf_range(9.0, 16.0))
	var node := RbVolcano.make(g, true, bombs)
	_volc = {"t0": _clock, "c": g, "gen": _gen, "hit": false, "fin": false, "node": weakref(node) if node != null else null}
	stat["volc_t0"] = _clock
	stat["volc_hit_t"] = -1.0
	stat["volc_c"] = g
	_st_add("volc")
	player.air._iframe = maxf(float(player.air._iframe), AR_FIN + 0.2)
	HeroFx.send(player, FX_VOLC, g, Vector3.UP, 1000.0)
	var cam := _cam()
	cam.add_trauma(0.4)
	Combat.hitstop(0.06)
	Sfx.play("quake", -2.0, 0.55)
	Sfx.fin("rongyan_bengquan", 1.55)


func _volc_tick() -> void:
	if _volc.is_empty():
		return
	if int(_volc["gen"]) != _gen:
		_volc = {}
		return
	var el := _clock - float(_volc["t0"])
	var g: Vector3 = _volc["c"]
	if not bool(_volc["hit"]) and el >= RbVolcano.ERUPT:
		_volc["hit"] = true
		stat["volc_hit_t"] = _clock
		var core := _col_hit(g, AR_R, 14.0, _launch_info(AR_U, 22.0, 1.4, 1.0, true, true))
		stat["volc_hits"] = core.size()
		# 场上其余熔池同时喷（没被主喷打中的 0.8）
		var hit: Array = core.duplicate()
		for i in range(_pools.size() - 1, -1, -1):
			var p: Dictionary = _pools[i]
			if _flat_d(p["c"], g) > AR_SEEK + 10.0:
				continue
			_pools.remove_at(i)
			_schedule_pool_erupt(p, 0.1, AR_OTHER_U, true, hit)
		blast(g, AR_R, 2.2)
		var cam := _cam()
		cam.slam(1.4)
		cam.fov_punch(14.0)
		cam.add_trauma(0.8)
		cam.impact(0.45)
		Combat.hitstop(0.13)
		Sfx.play("fist_boom", 3.0, 0.5)
		Sfx.play("quake", 0.0, 0.6)
		Sfx.play("elem_earth_rise", -2.0, 0.91)
	if not bool(_volc["fin"]) and el >= AR_FIN:
		_volc["fin"] = true
		finish_all()
		_st_add("volc_fin")
	if el > RbVolcano.END:
		_volc = {}


## 火山降世：镜头平滑往后上拉看全景（cine_k ≤ 0.72，不切镜头；觉醒 / 登场演出在用时让开）
func _vcam_tick(dt: float) -> void:
	var cam := _cam()
	if cam == null:
		return
	var busy := false
	for n: Node in player.get_children():
		if n.get_script() == AwakenCineS:
			busy = true
			break
	if busy or InheritCine.node_of(player) != null or (not _vcam_own and float(cam.get("cine_k")) > 0.001):
		if _vcam_own:
			_vcam_release()
		return
	var on := not _volc.is_empty() and _clock - float(_volc["t0"]) < RbVolcano.COLLAPSE
	_vcam_k = move_toward(_vcam_k, 1.0 if on else 0.0, dt / (0.45 if on else 0.6))
	if _vcam_k <= 0.0:
		_vcam_release()
		return
	var g: Vector3 = _volc["c"] if not _volc.is_empty() else player.center()
	var c := player.center()
	var fw := _flat(g - c, _fwd_flat())
	var side := fw.cross(Vector3.UP).normalized()
	var e2 := c - fw * 15.0 + Vector3.UP * 9.0 + side * 3.0
	var look := g + Vector3.UP * 4.5
	# 拉的路上有墙（试剑台的台阶 / 柱子）就停在墙前（同佛掌法相的远景）
	var w3 := player.get_world_3d()
	if w3 != null:
		var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 1.2, e2)
		q.exclude = [player.get_rid()]
		var hit := w3.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			e2 = (c + Vector3.UP * 1.2).lerp(hit["position"] as Vector3, 0.85)
	var f := look - e2
	if f.length_squared() < 1.0:
		return
	cam.set("cine_xf", Transform3D(Basis.looking_at(f.normalized(), Vector3.UP), e2))
	cam.set("cine_fov", float(cam.get("_fov")) + 6.0)
	var e := _vcam_k * _vcam_k * (3.0 - 2.0 * _vcam_k)
	cam.set("cine_k", e * VCAM_K)
	_vcam_own = true
	stat["vcam_max"] = maxf(float(stat.get("vcam_max", 0.0)), e * VCAM_K)


func _vcam_release() -> void:
	if _vcam_own and player != null and player.cam != null:
		player.cam.cine_k = 0.0
	_vcam_own = false
	_vcam_k = 0.0


# ---------- 联机画面（远端只画不判）----------

static func _rpools_add(n: Node3D) -> void:
	if n == null or Vfx.root == null:
		return
	var arr: Array = Vfx.root.get_meta("rb38_rpools") if Vfx.root.has_meta("rb38_rpools") else []
	var keep: Array = []
	for wr: Variant in arr:
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o != null and is_instance_valid(o):
			keep.append(wr)
	keep.append(weakref(n))
	Vfx.root.set_meta("rb38_rpools", keep)


static func _rpools_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	if Vfx.root == null or not Vfx.root.has_meta("rb38_rpools"):
		return out
	for wr: Variant in (Vfx.root.get_meta("rb38_rpools") as Array):
		var o: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
		if o == null or not is_instance_valid(o) or not bool((o as Node).call("alive")):
			continue
		if _flat_d((o as Node3D).get("c") as Vector3, p) <= r:
			out.append(o)
	return out


static func remote_fx(kind: int, pos: Vector3, dir: Vector3, roll: float, _col: Color) -> void:
	if not RbFx.ok():
		return
	var aw := roll >= 1000.0 and kind != FX_STRIP
	match kind:
		FX_EAT:
			RbFx.burst(pos, aw)
		FX_END:
			RbFx.end_fx(pos, aw)
		FX_AWK:
			RbFx.burst(pos, true, true)
		FX_POOL:
			_rpools_add(RbPool.make_pool(pos, clampf(dir.x, 0.5, 8.0), clampf(dir.y, 0.5, 12.0), aw))
		FX_STRIP:
			var saw := roll >= 10000.0
			var v := roll - (10000.0 if saw else 0.0)
			var life := floorf(v / 100.0)
			var w := (v - life * 100.0) / 10.0
			var L := dir.length()
			_rpools_add(RbPool.make_strip(pos, pos + dir, clampf(w, 0.5, 8.0), clampf(life, 0.5, 12.0), saw, L / (AZ_SPD if saw else Z_SPD)))
		FX_FIST:
			var L2 := dir.length()
			if L2 < 0.1:
				return
			var n := RbRock.make(0, pos, dir, aw, E_SIZE)
			if n != null:
				n.set("self_drive", true)
				n.set("vel", dir / L2 * E_SPD)
				n.set("max_t", L2 / E_SPD)
				RbRock.remember(n)
		FX_BOOM:
			var f := RbRock.nearest(pos, 9.0)
			if f != null:
				f.call("explode", pos)
			else:
				RbFx.boom(pos, dir, E_SPLASH_R, aw, true)
		FX_CRACK:
			RbFx.crack_run(pos, pos + dir, fmod(roll, 1000.0), false, Z_SPD, false)
		FX_RIVER:
			RbFx.crack_run(pos, pos + dir, fmod(roll, 1000.0), true, AZ_SPD, true)
		FX_DIVE:
			RbFx.dive(pos, aw)
		FX_WARN:
			RbFx.warn(pos, clampf(roll, 0.5, 8.0), Q_WARN, false)
			for p: Variant in _rpools_near(pos, 4.0):
				(p as Node).call("boil_for", Q_WARN)
		FX_RISE:
			RbFx.emerge(pos, roll - (1000.0 if aw else 0.0), aw, aw)
		FX_SLAM:
			RbFx.slam(pos, R_RING, aw)
		FX_BOIL:
			for p: Variant in _rpools_near(pos, maxf(dir.x, 1.0) + 1.0):
				(p as Node).call("boil_for", R_BOIL)
		FX_GEYSER:
			RbFx.geyser(pos, clampf(dir.x, 0.5, 6.0), R_GEY_H, aw)
			for p: Variant in _rpools_near(pos, maxf(dir.x, 1.0) + 0.5):
				if int((p as Node).get("shape")) == 0:
					(p as Node).call("erupt", 0.35)
		FX_METEOR:
			RbFx.warn(pos, AE_R, AE_WARN, true)
			var rk := RbRock.make(1, pos + dir, -dir, true, 1.6)
			if rk != null:
				rk.set("self_drive", true)
				rk.set("vel", -dir / AE_WARN)
				rk.set("max_t", AE_WARN)
				rk.set("boom_r", AE_R)
		FX_VOLC:
			RbVolcano.make(pos, true)


## 预热（hero_fx.warm 按号段自动调）：熔岩贴花（普通 / MultiMesh）、岩块（普通 / MultiMesh）、换色的火团 / 焦痕、拳甲
static func warm_nodes() -> Array:
	var out: Array = RbFx.warm_nodes()
	out.append_array(RbBody.warm_nodes())
	return out

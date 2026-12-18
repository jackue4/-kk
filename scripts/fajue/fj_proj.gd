extends Node3D
## 法诀 · 飞行物：一道飞剑 / 玄冰锥。十二条修饰的行为全在这一个管线里，哪几条在就走哪几段：
##   WAIT（九道一道接一道）→ ORBIT 环身 → RISE / HANG / FALL 天降 → FLY 直飞（追魂拐弯、穿云续飞）→ BACK 回旋
##   → 收尾：迸裂（每次命中炸一圈）、驻阵（原地留一面阵）、化巨（砸实了）。
## 用真实时间推进（自己引起的顿帧不把后面的法术卡在半空）。世界相关的事全问 ctx（fj_ctx.gd）。
## 故意不写 class_name：fj_cast.gd 里 preload。

const FjFx := preload("res://scripts/fajue/fj_fx.gd")
const FjChill := preload("res://scripts/fajue/fj_chill.gd")
const FjField := preload("res://scripts/fajue/fj_field.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const FjClash := preload("res://scripts/fajue/fj_clash.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjElem := preload("res://scripts/fajue/fj_elem.gd")
const FjBolt := preload("res://scripts/fajue/fj_bolt.gd")
const FjArray := preload("res://scripts/fajue/fj_array.gd")

enum Ph { WAIT, ARRAY, ORBIT, RISE, HANG, FALL, FLY, BACK, DEAD }

const ORBIT_R := 2.4
const ORBIT_TURNS := 1.6        # 每秒绕几圈
const ORBIT_DMG := 0.5
const SKY_H := 6.5
const SPLASH_DMG := 0.5
## 2026-12-02 用户：「冰锥……没有打到人，丢到场景地形，也可以破坏场景方块，但是力度不用太大」——
## 玄冰锥（不带化巨；化巨照原来的大坑）撞地 / 撞墙 / 天降落地：凿一个小浅坑（Destruct.blast 最小那一档，fj_ctx.blast 已经是浅坑），
## 同一时间连着落的只凿一次（一化三、九霄冰陨一把落好几根，别凿成一个大窟窿）
const ICE_CHIP_R := 1.1
const ICE_CHIP_POW := 0.35
const ICE_CHIP_GAP := 0.15        # 秒：这么短的时间里再落的，离上一个坑 2.5 米内就不再凿
static var _chip_t := -1.0
static var _chip_at := Vector3.INF
const BURST_MAX := 3
const LIFE_MAX := 9.0
## 斗法（打真人 / AI 修士）：心法倍率最多 ×1.5、神通伤害七折、碎冰 ×1.5（平时 ×2）
const PVP_MULT_CAP := 1.5
const PVP_ART_K := 0.7
const PVP_CRUSH := 1.5
## 斗法里的追魂（打真人 / AI 修士）：要躲得掉 ——
##   弧线段落点每秒最多挪 SEEK_SHIFT 米（不再一直咬着人）；直飞段每秒最多转 SEEK_TURN 度；
##   人一下闪出去（落点和人差出 SEEK_LOSE 米、或者人跑到身后 SEEK_LOSE_ANG 度以外）就失锁，之后照直飞；追满 SEEK_TIME 秒也不再追
const SEEK_SHIFT := 9.0
const SEEK_SHIFT_LV := 5.0
const SEEK_TURN := 110.0
const SEEK_TURN_LV := 45.0
const SEEK_LOSE := 4.5
const SEEK_LOSE_ANG := 70.0
const SEEK_TIME := 1.6
## 斗法里的天降：前摇拉长到 0.82 秒（看见红圈来得及闪），落的时候不再横着跟人
const SKY_LEAD_DUEL := 0.82
## 斗法里不带追魂的法术也有一点「手感辅助」：出手时按对手的速度提前量瞄（LEAD_K × 飞行时间），飞的时候落点每秒挪 ASSIST_SHIFT 米、
## 直飞段每秒转 ASSIST_TURN 度 —— 对手一直在游走时不至于每一道都打空（组合矩阵里两边左右游走，十几发只中一两发）；
## 闪一下照样甩掉（同追魂的失锁规则）
const LEAD_K := 0.75
const ASSIST_SHIFT := 3.5
const ASSIST_TURN := 32.0

var ctx: RefCounted
var spec: Dictionary = {}
var idx := 0
var count := 1
var aim := Vector3.FORWARD
var target: Node3D
var aim_pt := Vector3.ZERO
var has_pt := false
var side := 1.0
var fan := 0.0                  # −1 … 1：这一道在扇面里的位置
var refund := 0.0               # 回旋接住返多少灵力
var spread := true              # 多道天降：围着同一个落点排开（false = 各有各的目标，各落各的）
var straight := false           # 不走弧，照直飞（对射：朝着对面飞来的法术放）

var _spell := "sword"
var _ph := Ph.WAIT
var _next := Ph.FLY
var _t := 0.0
var _age := 0.0
var _dir := Vector3.FORWARD
var _dist := 0.0
var _legs := 0
var _hit_leg := {}
var _pierce := 0
var _decay := 1.0
var _bursts := 0
var _body: MeshInstance3D
var _mat: ShaderMaterial
var _trail: Trail3D
var _roll := 0.0
var _scale := 1.0
var _hr := 1.0
var _oa := 0.0
var _orbit_dur := 1.0
var _orbit_hit := {}
var _ring_d := 0.0
var _ghost_t := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _ground := Vector3.ZERO
var _has_ground := false
var _lead := 0.0
var _boom_left := 0
var _p0 := Vector3.ZERO
var _p1 := Vector3.ZERO
var _p2 := Vector3.ZERO
var _u := 0.0
var _len := 1.0
var _start := Vector3.ZERO
var _right := Vector3.RIGHT
var _planted := false
var _art := ""
var _hit_at := {}            # 剑轮：目标实例号 → 上一次斩到它的时刻
var _hold := 0.0            # 剑阵：从出来算起，过多久放出去
var rig: Node3D             # 万剑归宗：身后那把伞形剑阵（fj_array.gd；fj_cast 建好了传进来）
var _ak := 0                # 剑阵：第几对出来（正中 0，往两边数）
var _seated := false        # 剑阵：已经坐到自己的位子上了
var _off0 := Vector3.ZERO   # 剑阵：出盘口那一点相对人在哪（入阵的路从这儿起）
var _comp: Array = []       # 合璧：绕着剑身旋的两枚玄冰
var _comp_trails: Array = []
var _comp_a := 0.0
var _halos: Array = []      # 凝神：套在身上的聚灵环（叠一层多一道）
var _halo_a := 0.0
var _glow_min := 0.0        # 淬锋：剑身一直带着一层亮
var _bounce := 0            # 折光：还能折几次
var _hop := false           # 正在折向下一个目标（直奔、更快）
var _drift_hits := 0        # 滞空：已经磨了几下
var _last_hit_t := -9.0
var _tip: MeshInstance3D    # 凝芒：尖上那一点寒芒
var _dwell := 0.0           # 剑轮：还要在目标身上磨多久
var _dwelt := false
var _body_k := 1.0
var _arc := false           # 直飞的前半程走一道弧（御剑的路线）；到了落点再照直飞
var _grow := 0.0            # 出盘口时从小长到全尺寸（化巨：飞出去才胀大）
var _grow_dur := 0.14
var _stuck := 0.0
var cprev := Vector3.ZERO      # 对撞用：上一帧在哪（fj_clash 每帧末尾写）
var _w := -1.0                # 对撞用的重量（第一次问的时候算；撞过会扣）
var reflected := false        # 被弹反过（换了主人）
var born := Vector3.ZERO      # 从哪儿放出来的（驻阵不拦在阵里出生的：阵插在对面身上时不该把他的出手口堵死）
var seek_off := false         # 斗法里追魂失锁了（被闪掉 / 追够了）
var warn := false             # 天降：这道是冲着本机来的（地上画红圈）
var _duel_sky := false
var _air_burst := false       # 斗法里打的是半空中的人：在他脚下那个高度炸开（红圈也画在那个高度）


func _ready() -> void:
	_spell = str(spec["spell"])
	_scale = float(spec["scale"])
	_hr = float(spec["hit_r"])
	_pierce = int(spec["pierce"])
	_boom_left = int(spec["boomer"])
	_dir = aim
	cprev = global_position
	born = global_position
	FjClash.add(self)
	# 画多大和规则里的体型分开：化巨叠多了，画出来的个头有上限（vis_scale）；万剑归宗阵上的剑画小一号（十五柄摆出来才不显得太大）
	var in_array := bool(spec.get("array", false)) and is_instance_valid(rig)
	_body = FjFx.body(_spell, vis_scale(_scale) * (FjArray.BLADE_K if in_array else 1.0))
	_body_k = _body.scale.x
	add_child(_body)
	_mat = _body.get_meta("mat")
	_mat.set_shader_parameter("glow", 1.0)
	_grow_dur = 0.12 + 0.2 * float(int(spec["giant"]))
	var w := (0.42 if _spell == "sword" else 0.55) * sqrt(_scale) * (1.0 if not ctx.call("lite") else 0.85)
	if in_array:
		w *= 0.8
	var life := 0.3 + 0.14 * float(int(spec["seek"])) + 0.1 * float(int(spec["swift"]))
	_art = str(spec.get("art", ""))
	_trail = FjFx.trail(_head, _spell, w * (1.2 if _art != "" else 1.0), life, _art != "")
	if int(spec["seek"]) > 0:
		_trail.smooth = 2
	_bounce = int(spec.get("bounce", 0))
	if int(spec.get("temper", 0)) > 0:
		_glow_min = 0.3            # 淬锋：通体带亮、拖尾更粗
		_trail.width *= 1.3
	if int(spec.get("extend", 0)) > 0:
		_trail.lifetime *= 1.7     # 绵延：拖尾拉得老长
	if int(spec.get("dense", 0)) > 0:
		# 凝芒：身子小了，尖上一点亮得扎眼的寒芒 + 一条细而长的线
		_trail.width *= 0.6
		_trail.lifetime *= 1.4
		_tip = Vfx.persistent_sprite(FjFx.pal(_spell)["hi"] as Color, 0)
		if _tip.get_parent() != null:
			_tip.get_parent().remove_child(_tip)
		add_child(_tip)
		_tip.scale = Vector3.ONE * 1.5
	if _spell == "sword" and int(spec["chill"]) > 0:
		# 凝霜：飞剑身后多一道冰青的细线
		_comp_trails.append(FjFx.trail(_head, "ice", w * 0.5, life * 1.3))
	# 元素纹：身后多一道那个元素颜色的线（毒绿 / 火橙 / 雷紫）
	for el: Array in [["venom", "poison"], ["flame", "burn"], ["thunder", "shock"]]:
		if int(spec.get(str(el[0]), 0)) > 0:
			var ep := FjElem.pal(str(el[1]))
			_comp_trails.append(FjFx.trail_col(_head, ep[2] as Color, ep[3] as Color, w * 0.55, life * 1.35))
	if str(spec.get("companion", "")) != "":
		_build_companions()
	if int(spec["focus"]) > 0:
		# 凝神：腰上套聚灵环，拖尾收细（凝而不散）
		_trail.width *= 0.72
		for i in mini(int(spec["focus"]), 2):
			var h := FjFx.halo_ring(_spell)
			add_child(h)
			_halos.append(h)
	var wait := 0.0
	if count > 3:
		# 九道：从中间往两边一道接一道绽开
		wait = 0.03 * absf(fan) * float(count - 1) * 0.5
	if int(spec["orbit"]) > 0:
		_next = Ph.ORBIT
	elif int(spec["sky"]) > 0:
		_next = Ph.RISE
	else:
		_next = Ph.FLY
	if bool(spec.get("array", false)):
		# 万剑归宗：先到身后拼成一把伞形剑阵再放（fj_array.gd）—— 从正中往两边一对接一对出来、各就各位，拼齐了再一对对放出去。
		# 没有阵（不该发生）= 不亮相，照寻常的一把剑直接放
		wait = 0.0
		_next = Ph.ARRAY
		_hold = 0.0
		if is_instance_valid(rig):
			_ak = int(rig.call("order", idx))
			wait = float(rig.call("emerge_t", _ak))
			_hold = float(rig.call("fire_t", _ak)) - wait
			_grow_dur = 0.2
			_off0 = global_position - (ctx.call("center") as Vector3)
	if wait > 0.0:
		_ph = Ph.WAIT
		_t = wait
		_body.visible = false
		_trail.emitting = false
	else:
		_enter(_next)


func _exit_tree() -> void:
	FjClash.remove(self)
	if is_instance_valid(_trail):
		_trail.queue_free()
	for t: Variant in _comp_trails:
		if is_instance_valid(t):
			(t as Node).queue_free()


func _head() -> Vector3:
	return global_position


func _process(dt: float) -> void:
	if _ph == Ph.DEAD:
		return
	dt = minf(dt, 1.0 / 30.0)
	_age += dt
	if _age > LIFE_MAX or ctx == null or not bool(ctx.call("ok")):
		_kill()
		return
	if _mat != null:
		var g := float(_mat.get_shader_parameter("glow"))
		if g > 0.0:
			_mat.set_shader_parameter("glow", maxf(g - dt * 4.0, _glow_min))
	if _ph != Ph.WAIT and _ph != Ph.HANG:
		_grow += dt
	_tick_companions(dt)
	_tick_halos(dt)
	match _ph:
		Ph.WAIT:
			_t -= dt
			if _t <= 0.0:
				_body.visible = true
				_trail.emitting = true
				_enter(_next)
		Ph.ARRAY:
			_tick_array(dt)
		Ph.ORBIT:
			_tick_orbit(dt)
		Ph.RISE:
			_tick_rise(dt)
		Ph.HANG:
			_t -= dt
			if _t <= 0.0:
				_begin_fall()
		Ph.FALL:
			_tick_fall(dt)
		Ph.FLY:
			if int(spec["boomer"]) > 0:
				_tick_boom(dt)
			else:
				_tick_fly(dt)
		Ph.BACK:
			_tick_boom(dt)


func _enter(ph: int) -> void:
	_ph = ph as Ph
	_t = 0.0
	match _ph:
		Ph.ORBIT:
			_oa = TAU * float(idx) / float(maxi(count, 1))
			_orbit_dur = float(spec.get("orbit_dur", 0.95 + 0.55 * float(int(spec["orbit"]) - 1))) * pow(1.6, float(int(spec.get("extend", 0))))
		Ph.RISE:
			_begin_sky()
		Ph.FLY:
			_start = global_position
			_dist = 0.0
			if int(spec["boomer"]) > 0:
				_begin_boom_out()
			else:
				_begin_arc()
			_face(_dir)


# ------------------------------------------------------------------ 伞形剑阵（万剑归宗；阵本身在 fj_array.gd）

## 三段：入阵（从盘口出来，擦着伞心绕到自己的位子上，冲过头一点再坐回去）→ 就位（剑柄朝伞心、剑尖朝外，剑面对着身后的镜头，不动）
## → 出手前一小会儿剑尖拧向目标、剑身往后一缩 → 放。位子 / 时刻都问阵要（阵跟着人走）。
func _tick_array(dt: float) -> void:
	_t += dt
	if not bool(ctx.call("live")):
		_finish(global_position, false)
		return
	if not is_instance_valid(rig):
		_array_fire()
		return
	var slot: Vector3 = rig.call("slot", idx)
	var rib: Vector3 = rig.call("rib", idx)
	var face: Vector3 = rig.call("facing")
	var b0 := _look(rib, face)
	var b := b0
	var u := clampf(_t / FjArray.TRAVEL, 0.0, 1.0)
	if u < 1.0:
		# 入阵 = 撑伞：头三成时间从盘口飞到伞顶那一小把里，之后跟着阵给的路绕伞心扫到自己的角度上（剑尖一直顺着伞骨朝外，像扇骨一根根打开）
		var k := smoothstep(0.0, 0.3, u)
		var cur := ((ctx.call("center") as Vector3) + _off0).lerp(rig.call("enter_at", idx, u) as Vector3, k)
		var br := _look(rig.call("enter_rib", idx, u) as Vector3, face)
		var v := cur - global_position
		b = _look(v.normalized(), face).slerp(br, k) if (k < 1.0 and v.length_squared() > 1e-6) else br
		global_position = cur
	else:
		if not _seated:
			_seated = true
			rig.call("docked", _ak)
			_mat.set_shader_parameter("glow", 1.0)       # 坐实的那一下剑身一亮（自己会退）
		var w := smoothstep(_hold - FjArray.TURN, _hold, _t)
		if w > 0.0:
			var to := aim
			if is_instance_valid(target) and bool(ctx.call("alive", target)):
				var tv: Vector3 = (ctx.call("aim_of", target) as Vector3) - slot
				if tv.length_squared() > 0.25:
					to = tv.normalized()
			b = b0.slerp(_look(to, Vector3.UP), w)
			slot -= to * 0.35 * w
		global_position = slot
	_dir = -b.z
	_body.basis = b.scaled(Vector3.ONE * _k())
	if _t >= _hold:
		_array_fire()


## 从阵上放出去：重新对准目标，之后就是一道寻常的追魂飞剑
func _array_fire() -> void:
	if is_instance_valid(target) and bool(ctx.call("alive", target)):
		var to: Vector3 = (ctx.call("aim_of", target) as Vector3) - global_position
		if to.length_squared() > 0.25:
			aim = to.normalized()
	_dir = aim
	fan *= 0.35
	if FjFx.ok() and idx % 3 == 0:
		CgFx.needles(global_position, aim, 3, FjFx.pal(_spell)["col"] as Color, false, 1.6, 0.2, 0.05, 6)
	if count <= 15 or idx % 2 == 0:      # 柄数多了隔一柄响一声（三十三声叠在零点二秒里只剩一片噪音）
		ctx.call("sfx", "skill_sword", -12.0, 1.1 + 0.4 * absf(fan))
	_enter(Ph.FLY)


## 剑尖对着 d、剑面对着 n 的一组基（不带自转：阵上的剑是静的）。d 和 n 快平行时换一根参考轴
func _look(d: Vector3, n: Vector3) -> Basis:
	var up := n
	if absf(d.dot(up)) > 0.9:
		up = Vector3.UP if absf(d.y) < 0.9 else Vector3.FORWARD
	return Basis.looking_at(d, up)


# ------------------------------------------------------------------ 合璧：剑身上旋着两枚玄冰

func _build_companions() -> void:
	for i in 2:
		var m := FjFx.body("ice", 0.42 * _scale)
		add_child(m)
		_comp.append(m)
		var t := FjFx.trail(_comp_pos.bind(i), "ice", 0.3, 0.26)
		_comp_trails.append(t)


func _comp_pos(i: int) -> Vector3:
	if i < _comp.size() and is_instance_valid(_comp[i]):
		return (_comp[i] as Node3D).global_position
	return global_position


func _tick_companions(dt: float) -> void:
	if _comp.is_empty():
		return
	_comp_a += dt * 13.0
	var d := _dir if _dir.length_squared() > 1e-6 else Vector3.FORWARD
	var u := d.cross(Vector3.UP)
	u = u.normalized() if u.length_squared() > 1e-4 else Vector3.RIGHT
	var v := d.cross(u).normalized()
	for i in _comp.size():
		var m: MeshInstance3D = _comp[i]
		var a := _comp_a + PI * float(i)
		m.position = (u * cos(a) + v * sin(a)) * 0.8 * sqrt(_scale)
		var s := m.scale.x
		m.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.92 else Vector3.FORWARD).scaled(Vector3.ONE * s)
		m.visible = _body.visible


## 凝神的聚灵环：套在身子中段，环面垂直于去向，一路自转；后一道比前一道大一圈、靠后一点
func _tick_halos(dt: float) -> void:
	if _halos.is_empty():
		return
	_halo_a += dt * 5.0
	var d := _dir if _dir.length_squared() > 1e-6 else Vector3.FORWARD
	var b := FjFx.face_basis(d)
	var kk := sqrt(_scale) * (1.0 if _spell == "sword" else 1.15)
	for i in _halos.size():
		var h: MeshInstance3D = _halos[i]
		var r := (0.52 + 0.2 * float(i)) * kk * clampf(_grow / maxf(_grow_dur, 0.01), 0.3, 1.0)
		h.position = -d * (0.15 + 0.55 * float(i)) * kk
		h.basis = b.scaled(Vector3.ONE * r * 2.0)
		h.visible = _body.visible and _ph != Ph.DEAD
		(h.get_meta("mat") as ShaderMaterial).set_shader_parameter("spin", _halo_a * (1.0 if i == 0 else -1.0))


# ------------------------------------------------------------------ 环身

func _tick_orbit(dt: float) -> void:
	_t += dt
	if not bool(ctx.call("live")):
		_finish(global_position, false)
		return
	_oa += dt * TAU * float(spec.get("orbit_turns", ORBIT_TURNS))
	var c: Vector3 = ctx.call("center")
	var r := (ORBIT_R + 0.5 * (_scale - 1.0)) * smoothstep(0.0, 0.22, _t)
	var prev := global_position
	var p := c + Vector3(cos(_oa) * r, 0.1 + 0.22 * sin(_oa * 2.0 + float(idx)), sin(_oa) * r)
	global_position = p
	var tg := Vector3(-sin(_oa), 0.0, cos(_oa))
	_dir = tg
	_face(tg)
	# 蹭到谁打谁（半伤，同一个目标隔一会儿才再打）
	for e: Node3D in (ctx.call("targets") as Array):
		var ec: Vector3 = ctx.call("aim_of", e)
		if _seg_dist(prev, p, ec) > _hr * 0.95 + float(ctx.call("body_r", e)):
			continue
		var id := e.get_instance_id()
		if _age - float(_orbit_hit.get(id, -10.0)) < 0.55:
			continue
		_orbit_hit[id] = _age
		_strike(e, ec, float(spec.get("orbit_dmg", ORBIT_DMG)), true)
	if _t >= _orbit_dur:
		# 转完了：重新对准目标出手
		if is_instance_valid(target) and bool(ctx.call("alive", target)):
			var to: Vector3 = ctx.call("aim_of", target)
			if to.distance_squared_to(p) > 0.25:
				aim = (to - p).normalized()
		_dir = aim
		FjFx.muzzle(p, aim, _spell, sqrt(_scale) * 0.8, int(spec["swift"]) > 0)
		_enter(Ph.RISE if int(spec["sky"]) > 0 else Ph.FLY)


# ------------------------------------------------------------------ 天降

func _begin_sky() -> void:
	var c: Vector3 = ctx.call("center")
	var flat := Vector3(aim.x, 0.0, aim.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
	var pt := c + flat * 14.0
	if is_instance_valid(target) and bool(ctx.call("alive", target)):
		pt = ctx.call("aim_of", target)
	elif has_pt:
		pt = aim_pt
	var gy := float(ctx.call("floor_y", pt))
	_has_ground = gy > -1e5 and pt.y - gy < 9.0 and pt.y - gy > -3.0
	# 斗法：对手飞在半空（脚离地 1.5 米以上）→ 红圈画在他脚下那个高度、法术落到那儿就炸，不砸到地上去（不然圈在地上、人在天上，躲没躲看不出来）
	_air_burst = is_instance_valid(target) and FjChill.is_duelist(target) and (gy < -1e5 or pt.y - 0.95 - gy > 1.5)
	if _air_burst:
		_has_ground = false
		gy = pt.y - 0.95
	var land := Vector3(pt.x, gy, pt.z) if (_has_ground or _air_burst) else pt
	# 多道：围着落点排开
	var off := Vector3.ZERO
	var rain := bool(spec.get("rain", false))
	if rain:
		# 九霄冰陨：按黄金角撒开，一枚接一枚落，盖住一片
		var ga := 2.39996 * float(idx)
		off = Vector3(cos(ga), 0.0, sin(ga)) * 4.6 * sqrt((float(idx) + 0.5) / float(count))
	elif count > 1 and spread:
		var rr := (1.9 if count <= 3 else 3.0) * sqrt(_scale)
		if count > 3 and idx % 3 == 0:
			rr *= 0.45
		var a := TAU * float(idx) / float(count) + 0.6
		off = Vector3(cos(a), 0.0, sin(a)) * rr
	var h := SKY_H + 3.0 * float(int(spec["sky"]) - 1)
	_ground = land + off
	_to = _ground if (_has_ground or _air_burst) else (pt + off - Vector3(0.0, 6.0, 0.0))
	_from = land + off + Vector3(0.0, h, 0.0) - flat * h * 0.16
	_lead = 0.36 + (0.06 if count <= 3 else 0.03) * float(idx)
	if rain:
		_lead = 0.4 + 0.13 * float(idx)
	# 斗法：前摇拉长、落的时候不跟人；冲着本机来的（敌方的）地上画红圈 + 一道光柱
	_duel_sky = is_instance_valid(target) and FjChill.is_duelist(target)
	if _duel_sky:
		_lead += SKY_LEAD_DUEL - 0.36
	warn = _duel_sky and team() != 0 and team() >= 0
	if idx == 0 or (not spread and not rain):
		var gr := 2.3 * sqrt(_scale)
		if rain:
			gr = 6.2
		elif count > 1 and spread:
			gr = (3.2 if count <= 3 else 4.6) * sqrt(_scale)
		# 预警圈要画成真的判定范围（落地溅射 2.5 × √体型；多道的外面再放一点）
		var ring_r := gr * 0.9
		if _duel_sky:
			ring_r = maxf(gr * 0.9, 2.5 * sqrt(_scale)) + (1.0 if count > 1 else 0.0)
		FjFx.sky_gate(land + Vector3(0.0, h, 0.0) - flat * h * 0.16, land, gr, _spell, _lead + 0.2, _has_ground or _air_burst, warn, ring_r)
		ctx.call("sfx", "mag_sky", -9.0 if not warn else -4.0, 1.25 if not warn else 0.9)
	_t = 0.0


## 先往上一窜、没入虚空
func _tick_rise(dt: float) -> void:
	_t += dt
	global_position += Vector3.UP * 60.0 * dt
	_face(Vector3.UP)
	if _t >= 0.11:
		_body.visible = false
		_trail.emitting = false
		_ph = Ph.HANG
		_t = maxf(_lead - 0.11, 0.02)


func _begin_fall() -> void:
	global_position = _from
	cprev = _from
	_dir = (_to - _from).normalized()
	_trail.clear()
	_trail.emitting = true
	_body.visible = true
	_mat.set_shader_parameter("glow", 1.0)
	_grow = 0.0
	_legs += 1
	_ph = Ph.FALL
	_face(_dir)


func _tick_fall(dt: float) -> void:
	var spd := clampf(float(spec["speed"]) * 0.62, 24.0, 40.0)      # 落得比平飞慢：从头顶到地上就几米，太快看不见
	var prev := global_position
	if int(spec["seek"]) > 0 and not _duel_sky and is_instance_valid(target) and bool(ctx.call("alive", target)):
		# 追魂：落的时候横向跟着人（斗法里不跟：红圈画在哪就落在哪）
		var tp: Vector3 = ctx.call("aim_of", target)
		var want := (tp - prev).normalized()
		if want.y < -0.2:
			_dir = _turn(_dir, want, deg_to_rad(160.0) * dt)
	var cur := prev + _dir * spd * dt
	global_position = cur
	_face(_dir)
	if _sweep(prev, cur):
		return
	var gy := float(ctx.call("floor_y", cur)) if _has_ground else -1e6
	if _has_ground and cur.y <= gy + 0.2:
		_land(Vector3(cur.x, gy, cur.z))
	elif _air_burst and cur.y <= _to.y:
		_burst_air(Vector3(cur.x, _to.y, cur.z))
	elif not _has_ground and cur.y <= _to.y:
		_finish(cur, false)


## 斗法里打半空中的人：落到红圈那个高度就炸开（判定 = 红圈）
func _burst_air(at: Vector3) -> void:
	global_position = at
	var r := 2.5 * sqrt(_scale) * pow(1.3, float(int(spec.get("extend", 0))))
	if FjFx.ok():
		var col: Color = FjFx.pal(_spell)["col"]
		CgFx.ring_warp(at, Vector3.UP, r * 1.1, col, 0.4, 0.05)
		CgFx.needles(at, Vector3.UP, 2, col, false, r * 0.9, 0.32, 0.07, 12)
		if _spell == "ice":
			fragments_air(at)
		else:
			CgFx.needles(at, Vector3.DOWN, 0, col, false, r, 0.3, 0.07, 10)
	ctx.call("sfx", "ice_spike" if _spell == "ice" else "hit_heavy", -6.0, 1.1)
	ctx.call("trauma", 0.12)
	_area(at, r, SPLASH_DMG, null)
	_finish(at, false)


func fragments_air(at: Vector3) -> void:
	FjFx.fragments(at, "ice", 5 if Vfx.lite else 8, 8.0, 0.32, Vector3.ZERO, 0.42, true)


## 落地：溅射 + 要不要弹起来再落一次（回旋）
func _land(at: Vector3) -> void:
	global_position = at
	var r := 2.5 * sqrt(_scale) * pow(1.3, float(int(spec.get("extend", 0))))
	FjFx.splash(at, r, _spell)
	ctx.call("sfx", "slam" if int(spec["giant"]) > 0 else ("ice_spike" if _spell == "ice" else "mag_hit"), -6.0, 1.1)
	ctx.call("trauma", 0.12 + 0.2 * float(int(spec["giant"])))
	_area(at, r, SPLASH_DMG, null)
	if int(spec["giant"]) > 0:
		FjFx.heavy_impact(at, Vector3.DOWN, _spell, sqrt(_scale), true)
		ctx.call("blast", at, 1.6 * sqrt(_scale), 0.6)
	else:
		_ice_chip(at)
	if bool(spec.get("quake", false)):
		# 天剑：落地这一下是整套里最重的
		FjFx.quake_fx(at, r * 1.5, _spell)
		ctx.call("trauma", 0.55)
		ctx.call("punch", 5.0)
		ctx.call("hitstop", 0.06)
		ctx.call("warp", at + Vector3(0.0, 1.0, 0.0), 1.0)
		ctx.call("sfx", "slam", -1.0, 0.7)
	if _boom_left > 0:
		# 回旋：弹回天上，换一个最近的目标再落一次
		_boom_left -= 1
		var nt := _nearest(at, 14.0, target)
		if nt != null:
			target = nt
		var np := at
		if is_instance_valid(target) and bool(ctx.call("alive", target)):
			np = ctx.call("aim_of", target)
			var gy2 := float(ctx.call("floor_y", np))
			if gy2 > -1e5:
				np.y = gy2
		_to = np
		_ground = np
		_from = np + Vector3(0.0, SKY_H * 0.8, 0.0)
		_p0 = at
		_p1 = at.lerp(_from, 0.5) + Vector3(0.0, 4.0, 0.0)
		_p2 = _from
		_u = 0.0
		_ph = Ph.BACK
		_len = -1.0          # 记号：这是「弹回天上」的那一程
		return
	_finish(at, false)


# ------------------------------------------------------------------ 直飞

## 御剑的路线：从盘口划一道弧到落点（目标出手那一刻在的地方 / 没目标就是前方一点），不是一条直线 ——
## 镜头在人身后，照直飞出去的东西只看得到一个截面；带弧度的路线才看得到剑身和整条拖尾。
## 化巨走高抛（砸下来那一段整柄都在画面里）；疾光不走弧，一线直穿（那是它的样子）。
func _begin_arc() -> void:
	_arc = false
	if straight or int(spec["swift"]) > 0 or bool(spec.get("needle", false)):
		return
	if int(spec["pierce"]) > 0 and int(spec["seek"]) == 0:
		return      # 穿云（不带追魂）：一线贯穿。走弧线的话穿过头一个之后方向是歪的，后面排着的打不着
	var to := _start + aim * minf(float(spec["reach"]), 22.0)
	var locked := is_instance_valid(target) and bool(ctx.call("alive", target))
	if locked:
		to = ctx.call("aim_of", target)
		if FjChill.is_duelist(target):
			to += _lead_off(target, _start.distance_to(to))
	var l := _start.distance_to(to)
	if l < 3.5:
		return
	var flat := Vector3(to.x - _start.x, 0.0, to.z - _start.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
	_right = flat.cross(Vector3.UP).normalized()
	var lc := minf(l, 18.0)
	var giant := int(spec["giant"]) > 0
	# 斗法（打真人 / AI 修士）：弧只往上拱、不往侧面甩 —— 两边对着放的时候，路线在中间交得上（不然一左一右擦肩而过，撞不起来）
	var duel := locked and FjChill.is_duelist(target)
	var lat := ((0.0 if duel else side * 0.13) + fan * 0.3) * lc
	var up := (0.07 + 0.06 * absf(fan) + ((0.1 if duel else 0.34) if giant else 0.0)) * lc      # 斗法里化巨也走低一点：要能撞上对面的弹幕
	if duel:
		# 斗法：每一道的弧往旁边 / 往上随一点（按出手点和第几道算，联机两边算出来一样）——
		# 两边同一条诀链站着对放时不至于每一道都正好撞上、谁也打不着谁（组合矩阵里三才对三才 12 秒双方都是 0 血）
		var h := absi(hash(Vector3i(roundi(_start.x * 4.0), roundi(_start.y * 4.0), roundi(_start.z * 4.0))) + idx * 7919)
		var j1 := float(h % 1000) / 1000.0
		var j2 := float((h / 1000) % 1000) / 1000.0
		lat += (j1 * 2.0 - 1.0) * 0.09 * lc
		up += j2 * 0.07 * lc
	_p0 = _start
	_p2 = to
	_p1 = _start.lerp(to, 0.38) + _right * lat + Vector3.UP * up
	_len = _bez_len()
	_u = 0.0
	_arc = true
	_dir = (_p1 - _p0).normalized()


func _bez_len() -> float:
	var l := 0.0
	var prev := _p0
	for i in 8:
		var q := _bez(float(i + 1) / 8.0)
		l += prev.distance_to(q)
		prev = q
	return maxf(l, 1.0)


## 出鞘先缓后疾：头两成时间慢一点（看得清它出来了），随后提到全速
func _speed() -> float:
	if _hop:
		return float(spec["speed"]) * 1.9          # 折光：折过去那一段更快
	var k := 1.0 if int(spec["swift"]) > 0 else lerpf(0.5, 1.0, smoothstep(0.0, 0.2, _t))
	if int(spec.get("drift", 0)) > 0 and _age - _last_hit_t < 0.42:
		k *= 0.04                                   # 滞空：贴上敌人就黏住慢慢磨
	return float(spec["speed"]) * k


func _tick_fly(dt: float) -> void:
	_t += dt
	var spd := _speed()
	var prev := global_position
	var step := spd * dt
	var cur := prev
	var locked := is_instance_valid(target) and bool(ctx.call("alive", target))
	var lv := int(spec["seek"])
	var duel := locked and FjChill.is_duelist(target)
	if duel and lv > 0 and not seek_off and _age > SEEK_TIME:
		_lose_lock(prev)
	var assist := duel and lv == 0 and not _hop
	if _arc:
		if (lv > 0 or assist) and locked and not seek_off:
			var tp0: Vector3 = ctx.call("aim_of", target)
			if duel:
				# 斗法：落点慢慢挪过去（追魂快、平常的慢）；人一下闪开（差出 SEEK_LOSE 米）就失锁
				var want_p := tp0 + _lead_off(target, tp0.distance_to(prev)) * 0.6
				if want_p.distance_to(_p2) > SEEK_LOSE:
					_lose_lock(prev)
				else:
					var sh := ASSIST_SHIFT if assist else (SEEK_SHIFT + SEEK_SHIFT_LV * float(lv - 1))
					_p2 = _p2.move_toward(want_p, sh * dt)
			else:
				_p2 = tp0      # 追魂：弧的落点一直咬着人
		_u += step / _len
		cur = _bez(minf(_u, 1.0))
		if cur.distance_squared_to(prev) > 1e-6:
			_dir = (cur - prev).normalized()
		if _u >= 1.0:
			_arc = false
	else:
		if _hop:
			# 折光：直奔下一个目标
			if locked:
				var hp: Vector3 = ctx.call("aim_of", target)
				if hp.distance_squared_to(prev) > 0.04:
					_dir = (hp - prev).normalized()
			else:
				_hop = false
		elif assist and locked and not seek_off and _age > 0.07:
			var tpa: Vector3 = ctx.call("aim_of", target)
			var wa := (tpa - prev).normalized()
			if _dir.angle_to(wa) > deg_to_rad(SEEK_LOSE_ANG):
				_lose_lock(prev)
			else:
				_dir = _turn(_dir, wa, deg_to_rad(ASSIST_TURN) * dt)
		elif lv > 0 and _age > 0.07 and not seek_off:
			if not locked:
				target = _nearest(prev + _dir * 8.0, 22.0, null)
				locked = is_instance_valid(target)
				duel = locked and FjChill.is_duelist(target)
			if locked:
				var tp: Vector3 = ctx.call("aim_of", target)
				var want := (tp - prev).normalized()
				if duel and _dir.angle_to(want) > deg_to_rad(SEEK_LOSE_ANG):
					_lose_lock(prev)
				else:
					var rate := deg_to_rad((SEEK_TURN + SEEK_TURN_LV * float(lv - 1)) if duel else (250.0 + 170.0 * float(lv - 1)))
					_dir = _turn(_dir, want, rate * dt)
		cur = prev + _dir * step
	_dist += step
	global_position = cur
	_face(_dir)
	_path_fx(prev, cur, step, dt)
	if _sweep(prev, cur):
		return
	if _blocked(prev, cur):
		return
	if _dist >= float(spec["reach"]) * (1.25 if _arc else 1.0):
		_finish(cur, false)


## 按对手现在的速度，飞到那儿时他大概挪了多少（只要水平的、竖直减半）
func _lead_off(e: Node3D, dist: float) -> Vector3:
	var v := Vector3.ZERO
	if e.has_method("velocity"):
		v = e.call("velocity")
	elif e is CharacterBody3D:
		v = (e as CharacterBody3D).velocity
	if v.length() > 40.0:
		v = v.normalized() * 40.0      # 闪现的那一帧速度很大：别瞄到天边去
	var t := dist / maxf(float(spec["speed"]), 1.0)
	return Vector3(v.x, v.y * 0.5, v.z) * t * LEAD_K


## 斗法里追魂失锁：之后照直飞（不再找新目标）；身上冒一点散掉的灵光
func _lose_lock(at: Vector3) -> void:
	if seek_off:
		return
	seek_off = true
	if _arc:
		# 弧走到一半：顺着现在的方向照直飞出去
		_arc = false
	if FjFx.ok():
		Vfx.glint(at, FjFx.pal(_spell)["col"] as Color, 0.6)


## 撞地 / 撞墙
func _blocked(prev: Vector3, cur: Vector3) -> bool:
	var gy := float(ctx.call("floor_y", cur))
	if gy > -1e5 and cur.y <= gy + 0.12:
		var at := Vector3(cur.x, gy, cur.z)
		_ground_hit(at)
		_finish(at, false)
		return true
	var w: Vector3 = ctx.call("wall", prev, cur)
	if w != Vector3.INF:
		_ground_hit(w)
		_finish(w, false)
		return true
	return false


func _ground_hit(at: Vector3) -> void:
	if _spell == "ice":
		FjFx.hit_ice(at, _dir, sqrt(_scale))
		FjFx.frost(at, 1.1 * sqrt(_scale), 0.8)
	else:
		FjFx.hit_sword(at, _dir, sqrt(_scale))
	if int(spec["giant"]) > 0:
		FjFx.heavy_impact(at, _dir, _spell, sqrt(_scale), true)
		ctx.call("blast", at, 1.6 * sqrt(_scale), 0.6)
		ctx.call("trauma", 0.3)
		ctx.call("sfx", "slam", -5.0, 1.0)
	else:
		_ice_chip(at)


## 玄冰锥没打到人、扎进地形：凿一个小浅坑（见 ICE_CHIP_R）
func _ice_chip(at: Vector3) -> void:
	if _spell != "ice":
		return
	var now := float(Time.get_ticks_msec()) * 0.001
	if now - _chip_t < ICE_CHIP_GAP and _chip_at.is_finite() and _chip_at.distance_to(at) < 2.5:
		return
	_chip_t = now
	_chip_at = at
	ctx.call("blast", at, ICE_CHIP_R * sqrt(_scale), ICE_CHIP_POW)


## 沿路的东西：疾光拖残影、化巨 / 穿云 / 疾光每隔几米劈开一圈空气
func _path_fx(_prev: Vector3, cur: Vector3, step: float, dt: float) -> void:
	var lite := bool(ctx.call("lite"))
	var rich := int(spec["giant"]) > 0 or int(spec["swift"]) > 0 or int(spec["pierce"]) > 0
	if rich and FjFx.ok():
		_ring_d += step
		var gap := (7.0 if int(spec["giant"]) > 0 else 9.0) * (1.7 if lite else 1.0)
		if _ring_d >= gap:
			_ring_d = 0.0
			var col: Color = FjFx.pal(_spell)["col"]
			CgFx.ring_warp(cur, _dir, (0.75 + 0.5 * float(int(spec["pierce"] > 0))) * sqrt(_scale) * 1.3, col, 0.34, 0.035)
	if int(spec["swift"]) > 0 and FjFx.ok():
		_ghost_t -= dt
		if _ghost_t <= 0.0:
			_ghost_t = 0.03 if not lite else 0.06
			Vfx.blade_ghost(_body.global_transform, _body.mesh, FjFx.pal(_spell)["col"] as Color, 0.3, 0.14)


# ------------------------------------------------------------------ 回旋

func _begin_boom_out() -> void:
	var flat := Vector3(aim.x, 0.0, aim.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
	_right = flat.cross(Vector3.UP).normalized()
	var reach := minf(float(spec["reach"]) * 0.55, 26.0)
	var far := _start + aim * reach
	if is_instance_valid(target) and bool(ctx.call("alive", target)):
		var tp: Vector3 = ctx.call("aim_of", target)
		var d := tp.distance_to(_start)
		if d < reach + 6.0:
			# 弧线的尽头就落在目标身上（略过一点）：去程在这儿打一次，掉头回程从这儿出发再打一次
			far = _start + (tp - _start).normalized() * (d + 0.5)
	_p0 = _start
	_p2 = far
	var l := _p0.distance_to(_p2)
	_p1 = _p0.lerp(_p2, 0.55) + _right * side * l * 0.42
	_len = maxf(l * 1.2, 4.0)
	_u = 0.0


func _tick_boom(dt: float) -> void:
	var spd := float(spec["speed"]) * 1.15
	if _len < 0.0:
		# 天降 + 回旋：弹回天上
		_u += dt / 0.3
		global_position = _bez(minf(_u, 1.0))
		_roll += dt * 26.0
		_spin_face()
		if _u >= 1.0:
			_len = 1.0
			FjFx.rune_flash(_from, Vector3.DOWN, 1.4 * sqrt(_scale), _spell, 0.1, {"taiji": 0.0, "hole": 1.0, "fill": 0.4})
			_begin_fall()
		return
	if _ph == Ph.FLY and int(spec["seek"]) > 0 and is_instance_valid(target) and bool(ctx.call("alive", target)) and _u < 0.7:
		_p2 = _p2.lerp(ctx.call("aim_of", target) as Vector3, clampf(dt * 6.0, 0.0, 1.0))
	if _ph == Ph.BACK and bool(ctx.call("live")):
		_p2 = ctx.call("center")
	# 两头慢中间快：像抡出去的轮子
	var ez := 0.55 + 0.9 * sin(clampf(_u, 0.0, 1.0) * PI)
	_u += spd * ez * dt / _len
	var prev := global_position
	var cur := _bez(minf(_u, 1.0))
	global_position = cur
	if cur.distance_squared_to(prev) > 1e-6:
		_dir = (cur - prev).normalized()
	_roll += dt * 30.0
	_spin_face()
	if FjFx.ok() and not bool(ctx.call("lite")):
		_ghost_t -= dt
		if _ghost_t <= 0.0:
			_ghost_t = 0.05
			Vfx.blade_ghost(_body.global_transform, _body.mesh, FjFx.pal(_spell)["col"] as Color, 0.22, 0.12)
	if _sweep(prev, cur):
		return
	if _u >= 1.0 and _ph == Ph.FLY and spec.has("dwell") and not _dwelt:
		# 剑轮：钉在这儿原地飞转，一圈圈斩（每隔一会儿迸一圈刀光）
		if _dwell <= 0.0:
			_dwell = float(spec["dwell"])
		_dwell -= dt
		_ring_d += dt
		if _ring_d >= 0.26 and FjFx.ok():
			_ring_d = 0.0
			var cc: Color = FjFx.pal(_spell)["col"]
			var a := randf() * TAU
			var fw := Vector3(cos(a), 0.0, sin(a))
			CgFx.slash(cur, fw, fw.cross(Vector3.UP), _hr * 1.25, 160, cc, false, 0.22)
			ctx.call("trauma", 0.06)
		if _dwell > 0.0:
			return
		_dwelt = true
	if _u >= 1.0:
		if _ph == Ph.FLY:
			# 到头了：掉头。驻阵就留在最远这一点
			if int(spec["linger"]) > 0 and not _planted:
				_plant(cur)
			_legs += 1
			_p0 = cur
			_p2 = ctx.call("center") if bool(ctx.call("live")) else _start
			var l := _p0.distance_to(_p2)
			_p1 = _p0.lerp(_p2, 0.45) - _right * side * l * 0.42
			_len = maxf(l * 1.2, 4.0)
			_u = 0.0
			_ph = Ph.BACK
			if FjFx.ok():
				CgFx.ring_warp(cur, _dir, 1.1 * sqrt(_scale), FjFx.pal(_spell)["col"] as Color, 0.3, 0.04)
		else:
			_boom_left -= 1
			if _boom_left > 0 and bool(ctx.call("live")):
				# 叠了两层回旋：再出去一趟
				_legs += 1
				_start = cur
				side = -side
				_ph = Ph.FLY
				_begin_boom_out()
			else:
				_catch()


func _bez(u: float) -> Vector3:
	var a := _p0.lerp(_p1, u)
	var b := _p1.lerp(_p2, u)
	return a.lerp(b, u)


## 接回手里：返灵力、诀盘亮一下
func _catch() -> void:
	if FjFx.ok():
		Vfx.glint(global_position, FjFx.pal(_spell)["hi"] as Color, 0.9)
	ctx.call("refund", refund)
	ctx.call("note", "caught")
	ctx.call("sfx", "sheath", -9.0, 1.3)
	_kill()


# ------------------------------------------------------------------ 命中

## 这一帧扫过的线段碰到谁。返回 true = 飞行物到此为止
func _sweep(a: Vector3, b: Vector3) -> bool:
	for e: Node3D in (ctx.call("targets") as Array):
		var id := e.get_instance_id()
		var rehit := float(spec.get("rehit", 0.0))
		if rehit > 0.0:
			if _age - float(_hit_at.get(id, -10.0)) < rehit:
				continue
		elif int(_hit_leg.get(id, -1)) == _legs:
			continue
		var ec: Vector3 = ctx.call("aim_of", e)
		if _seg_dist(a, b, ec) > _hr + float(ctx.call("body_r", e)):
			continue
		if bool(ctx.get("ghost")) and _age < 0.06:
			continue
		_hit_leg[id] = _legs
		_hit_at[id] = _age
		var cp := _seg_point(a, b, ec)
		if _strike(e, cp, 1.0, false):
			return true
	return false


## 打一下。graze = 环身蹭到（不触发穿云 / 收尾）。返回 true = 飞行物到此为止
func _strike(e: Node3D, cp: Vector3, k: float, graze: bool) -> bool:
	var ghost := bool(ctx.get("ghost"))
	var giant := int(spec["giant"]) > 0
	var dmg := float(ctx.call("base")) * float(spec["dmg"]) * _decay * k * FjElem.shock_k(e)
	var duel := FjChill.is_duelist(e)
	if duel:
		var mult := float(spec.get("x_mult", 1.0))
		if mult > PVP_MULT_CAP:
			dmg *= PVP_MULT_CAP / mult
		if _art != "":
			dmg *= PVP_ART_K
	var crush_k := PVP_CRUSH if duel else 2.0
	var hd := _dir
	if graze:
		var away: Vector3 = (ctx.call("aim_of", e) as Vector3) - (ctx.call("center") as Vector3)
		away.y = 0.0
		if away.length_squared() > 1e-4:
			hd = away.normalized()
	var col: Color = FjFx.pal(_spell)["col"]
	var info := {"dmg": dmg, "dir": hd, "kb": float(spec["kb"]) * (0.6 if graze else 1.0), "stun": float(spec["stun"]),
			"heavy": giant, "contact": cp, "col": col, "fj": true}
	var crush := false
	var will_freeze := false
	var fake_crush := false
	var both := bool(spec.get("shatter_hit", false))      # 剑冰合璧：即冻即碎
	if not ghost:
		if both:
			info["stun"] = 0.9
			info["pstun"] = 0.9
			info["heavy"] = true
			if FjChill.is_frozen(e):
				crush = true
				info["dmg"] = dmg * crush_k
		elif _spell == "sword" and FjChill.is_frozen(e):
			crush = true
			info["dmg"] = dmg * crush_k
			info["heavy"] = true
			info["elem"] = "ice"
		elif _spell == "sword" and bool(spec.get("x_crush", false)) and not graze:
			# 心法「三才剑意」：这一道不用等冻住，自带碎冰之势
			fake_crush = true
			info["dmg"] = dmg * crush_k
			info["heavy"] = true
		elif FjChill.is_frozen(e) and spec.has("x_frozen_k"):
			info["dmg"] = dmg * float(spec["x_frozen_k"])      # 心法「冰魄」
		elif int(spec["chill"]) > 0 and FjChill.would_freeze(e, int(spec["chill"])):
			will_freeze = true
			var ft := FjChill.freeze_t(e)
			info["stun"] = ft
			info["freeze"] = ft
			info["pstun"] = ft
			info["kb"] = 0.0
	var res := int(ctx.call("hit", e, info))
	if res < 0:
		return false
	var fxk := sqrt(_scale)
	if res != 0:
		# 被挡 / 被弹开：一点火星，飞行物没了
		if FjFx.ok():
			Vfx.glint(cp, Color.WHITE, 0.8)
			Vfx.line_sparks(cp, -_dir, Color.WHITE, 6, 8.0, 60.0, 0.25)
		ctx.call("sfx", "block", -6.0, 1.1)
		if graze:
			return false
		_finish(cp, false)
		return true
	_mat.set_shader_parameter("glow", 1.0)
	if _spell == "ice":
		FjFx.hit_ice(cp, _dir, fxk, giant)
		ctx.call("sfx", "ice_shatter", -9.0 if not giant else -5.0, 1.25 if not giant else 0.9)
		if not ghost and not will_freeze:
			FjChill.add(e, int(spec["chill"]))
		elif will_freeze:
			FjChill.add(e, int(spec["chill"]))
	else:
		FjFx.hit_sword(cp, _dir, fxk, giant or crush)
		ctx.call("sfx", "blade_cut" if not giant else "hit_heavy", -7.0 if not giant else -3.0, randf_range(1.05, 1.2) if not giant else 0.85)
		if int(spec["chill"]) > 0 and not crush and not both:
			# 凝霜：飞剑带寒，命中结一把霜针
			if FjFx.ok():
				CgFx.needles(cp, -_dir, 1, FjFx.pal("ice")["col"] as Color, false, 1.6 * fxk, 0.26, 0.06, 7)
			if not ghost:
				FjChill.add(e, int(spec["chill"]))
	if both and not ghost:
		if not crush:
			FjChill.force_freeze(e)
		crush = true
		_chill_around(cp, 4.2, e)
	if crush:
		FjChill.shatter(e, _dir)
		if bool(spec.get("x_rechill", false)):
			FjChill.rechill(e)       # 心法「剑心」
		ctx.call("hitstop", 0.07)
		ctx.call("trauma", 0.34)
		ctx.call("punch", 3.0)
		ctx.call("warp", cp, 0.8)
	elif fake_crush:
		FjFx.fragments(cp, "ice", 5, 9.0, 0.34, _dir * 0.4 + Vector3.UP * 0.2, 0.42)
		FjFx.hit_sword(cp, _dir, fxk * 1.15, true)
		ctx.call("sfx", "cut_burst", -5.0, 1.1)
		ctx.call("trauma", 0.22)
	elif giant:
		FjFx.heavy_impact(cp, _dir, _spell, fxk, false)
		ctx.call("hitstop", 0.05)
		ctx.call("trauma", 0.3)
		ctx.call("warp", cp, 0.6)
	else:
		ctx.call("trauma", 0.05 if count > 3 else 0.09)
	if int(spec["burst"]) > 0:
		_burst(cp, e)
	_elements(e, cp, float(info["dmg"]), 1.0 if not graze else 0.5)
	if int(spec.get("drift", 0)) > 0 and not graze:
		# 滞空：不停，黏在他身上接着磨（磨够五下才散）
		_last_hit_t = _age
		_drift_hits += 1
		if _drift_hits >= 5:
			_finish(cp, true)
			return true
		return false
	if graze or int(spec["boomer"]) > 0 or _ph == Ph.BACK:
		_decay *= 0.92 if _pierce <= 0 else 1.0
		return false
	if _ph == Ph.FALL and _has_ground and int(spec["pierce"]) > 0:
		return false          # 天降 + 穿云：穿过去接着砸地
	if _bounce > 0:
		# 折光（先于穿云）：折向最近的、还没打过的另一个目标
		var bt := _next_unhit(cp, 12.0)
		if bt != null:
			_bounce -= 1
			_decay *= 0.8
			target = bt
			_arc = false
			_hop = true
			var bp: Vector3 = ctx.call("aim_of", bt)
			if bp.distance_squared_to(cp) > 0.04:
				_dir = (bp - cp).normalized()
			FjFx.hop_fx(cp, bp, _spell)
			ctx.call("sfx", "blade_cut", -10.0, 1.45)
			return false
	if _pierce > 0:
		_pierce -= 1
		_decay *= float(spec.get("x_pierce_k", 0.88))
		if FjFx.ok():
			CgFx.ring_warp(cp, _dir, 1.5 * fxk, col, 0.36, 0.055)
		_arc = false
		if int(spec["seek"]) > 0:
			# 穿云 + 追魂：穿过去接着找下一个没打过的
			var nt := _next_unhit(cp, 16.0)
			if nt != null:
				target = nt
		elif bool(ctx.call("live")):
			# 穿过去以后顺着「人 → 这个目标」的方向平着飞：打的是从人这边看、排在它身后的那些
			# （法术是从肩侧的诀盘斜着出来的，照原方向走会越偏越远）
			var c0: Vector3 = ctx.call("center")
			var ax := Vector3(cp.x - c0.x, 0.0, cp.z - c0.z)
			if ax.length_squared() > 1.0:
				_dir = ax.normalized()
		return false
	_finish(cp, true)
	return true


## 迸裂：以命中点为心炸一圈
func _burst(at: Vector3, skip: Node3D) -> void:
	if _bursts >= BURST_MAX:
		return
	_bursts += 1
	var lv := int(spec["burst"])
	var r := 3.9 * (1.0 + 0.35 * float(lv - 1)) * sqrt(_scale) * pow(1.3, float(int(spec.get("extend", 0))))
	var lite := bool(ctx.call("lite"))
	FjFx.fragments(at, _spell, (6 if lite else 9) + 2 * (lv - 1), r * 4.2, 0.36 if _spell == "sword" else 0.3, Vector3.ZERO, 0.42, true)
	if FjFx.ok():
		Vfx.space_ring(at, r * 0.55, FjFx.pal(_spell)["col"] as Color, 0.32, 0.045)
	ctx.call("sfx", "mag_burst" if _spell == "sword" else "ice_shatter", -6.0, 1.05)
	_area(at, r, 0.5 + 0.25 * float(lv - 1), skip)


## 只叠寒意、不结算伤害（合璧炸开的那一圈）
func _chill_around(at: Vector3, r: float, skip: Node3D) -> void:
	for e: Node3D in (ctx.call("targets") as Array):
		if e == skip:
			continue
		if (ctx.call("aim_of", e) as Vector3).distance_to(at) <= r + float(ctx.call("body_r", e)):
			FjChill.add(e, 1)
	if FjFx.ok():
		FjFx.frost(at - Vector3(0.0, 1.0, 0.0), r * 0.7, 0.8)


## 范围伤害（溅射 / 迸裂）
func _area(at: Vector3, r: float, k: float, skip: Node3D) -> void:
	var ghost := bool(ctx.get("ghost"))
	if ghost:
		return
	var col: Color = FjFx.pal(_spell)["col"]
	for e: Node3D in (ctx.call("targets") as Array):
		if e == skip:
			continue
		var ec: Vector3 = ctx.call("aim_of", e)
		if ec.distance_to(at) > r + float(ctx.call("body_r", e)):
			continue
		if int(_hit_leg.get(e.get_instance_id(), -1)) == _legs and skip == null:
			continue          # 溅射：这一程已经直接打中过的不再吃
		var away := ec - at
		away = away.normalized() if away.length_squared() > 1e-4 else _dir
		var info := {"dmg": float(ctx.call("base")) * float(spec["dmg"]) * k, "dir": away, "kb": 2.0, "stun": 0.2,
				"heavy": false, "contact": ec, "col": col}
		var fz := _spell == "ice" and FjChill.would_freeze(e, 1)
		if fz:
			var ft := FjChill.freeze_t(e)
			info["stun"] = ft
			info["freeze"] = ft
			info["pstun"] = ft
			info["kb"] = 0.0
		if int(ctx.call("hit", e, info)) == 0:
			if _spell == "ice":
				FjChill.add(e, 1)
			if int(spec.get("venom", 0)) > 0:
				FjElem.add_poison(ctx, e, 1)


# ------------------------------------------------------------------ 收尾

func _plant(at: Vector3) -> void:
	_planted = true
	var gy := float(ctx.call("floor_y", at))
	var grounded := gy > -1e5 and at.y - gy < 3.2 and at.y - gy > -2.0
	var p := Vector3(at.x, gy, at.z) if grounded else at
	var f := FjField.new()
	f.ctx = ctx
	f.spec = spec
	f.grounded = grounded
	f.position = Vfx.root.to_local(p)
	Vfx.root.add_child(f)


## 引雷：落点劈一道雷（先导 0.11 秒后主击），溅到一圈（连刚打中的那个也吃），劈中的人「感电」三秒
func _thunder(at: Vector3) -> void:
	var lv := int(spec["thunder"])
	var r := 2.4 * (1.0 + 0.25 * float(lv - 1)) * pow(1.3, float(int(spec.get("extend", 0))))
	var gy := float(ctx.call("floor_y", at))
	var hit_at := Vector3(at.x, gy, at.z) if gy > -1e5 and at.y - gy < 4.0 else at - Vector3(0.0, 0.9, 0.0)
	FjBolt.strike(ctx, hit_at, r, float(spec["dmg"]) * (0.7 + 0.5 * float(lv - 1)) * _decay)


## 元素纹：命中挂毒 / 点燃（k = 蹭到的只算一半）
func _elements(e: Node3D, cp: Vector3, dmg_raw: float, k: float) -> void:
	if bool(ctx.get("ghost")):
		return
	var vn := int(spec.get("venom", 0))
	var fl := int(spec.get("flame", 0))
	if vn <= 0 and fl <= 0:
		return
	if vn > 0:
		FjElem.add_poison(ctx, e, maxi(int(round(2.0 * float(vn) * k)), 1))
		if FjFx.ok():
			ctx.call("sfx", "mag_venom", -8.0, 1.0)
			var pp := FjElem.pal("poison")
			CgFx.needles(cp, Vector3.UP, 1, pp[3] as Color, false, 1.3, 0.3, 0.06, 7)
			Vfx.glint(cp, pp[2] as Color, 0.6)
	if fl > 0:
		var base := float(ctx.call("base"))
		if base > 0.0:
			FjElem.ignite(ctx, e, dmg_raw / base * k, float(fl))
		if FjFx.ok():
			ctx.call("sfx", "mag_flame", -8.0, 1.0)
			var fp := FjElem.pal("burn")
			CgFx.needles(cp, Vector3.UP, 0, fp[3] as Color, false, 1.6, 0.32, 0.08, 9)
			Vfx.flash_light(cp, fp[3] as Color, 1.2, 6.0, 0.15)


## 飞行物到此为止（打中了 / 飞到头 / 撞地）
func _finish(at: Vector3, hit: bool) -> void:
	if _ph == Ph.DEAD:
		return
	if int(spec.get("thunder", 0)) > 0:
		_thunder(at)
	if int(spec.get("blink", 0)) > 0 and idx == 0:
		ctx.call("blink_to", at, _dir)       # 移形：一批里只有头一道带人过去
	var planted_now := false
	if int(spec["linger"]) > 0 and not _planted:
		_plant(at)
		planted_now = true
	elif not hit and FjFx.ok() and _ph != Ph.ORBIT:
		# 飞到头没打中：淡淡地散掉
		Vfx.glint(at, FjFx.pal(_spell)["col"] as Color, 0.45 * sqrt(_scale))
	if _spell == "sword" and not planted_now and is_instance_valid(_body):
		# 飞剑：钉在命中点一瞬再化掉（这一下「吃到了」的手感）
		_ph = Ph.DEAD
		global_position = at - _dir * 0.5 * _body_k
		if is_instance_valid(_trail):
			_trail.emitting = false
		var tw := create_tween()
		tw.tween_interval(0.07)
		tw.tween_property(_mat, "shader_parameter/fade", 0.0, 0.12)
		tw.tween_callback(_kill_now)
		return
	_kill()


func _kill_now() -> void:
	_ph = Ph.FLY          # 让 _kill 走一遍收尾
	_kill()


func _kill() -> void:
	if _ph == Ph.DEAD:
		return
	_ph = Ph.DEAD
	if is_instance_valid(_trail):
		_trail.emitting = false
		var t := _trail
		_trail = null
		var tw := t.create_tween()
		tw.tween_interval(t.lifetime + 0.05)
		tw.tween_callback(t.queue_free)
	queue_free()


# ------------------------------------------------------------------ 小工具

## 画出来的个头上限。规则里的体型（spec.scale：化巨 ×2.4、再叠每层 ×1.35、天剑再 ×1.5，最大 4）照旧管判定 / 重量 / 溅射 / 落地的动静，
## 但本体不照着它等比放大（4 倍 = 一柄 12 米的剑，连人带目标一起盖住）：超过 1 的那部分只画六成，再大也不超过 VIS_MAX 倍。
## 现在：单层化巨 ≈ 1.84 倍（剑长约 5.5 米）、叠两层 ≈ 2.34 倍、天剑 / 叠三层 = 2.4 倍封顶（约 7.2 米，也就是原先单层化巨的个头）。
const VIS_MAX := 2.4

static func vis_scale(s: float) -> float:
	return s if s <= 1.0 else minf(1.0 + (s - 1.0) * 0.6, VIS_MAX)


## 现在画多大：刚出盘口时小，一小段时间里长到全尺寸
func _k() -> float:
	if _grow >= _grow_dur:
		return _body_k
	var u := clampf(_grow / _grow_dur, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	return _body_k * lerpf(0.3 / maxf(sqrt(_scale), 1.0), 1.0, e) * (1.0 + 0.12 * sin(u * PI))


func _face(d: Vector3) -> void:
	if d.length_squared() < 1e-8:
		return
	var up := Vector3.UP if absf(d.y) < 0.92 else Vector3.FORWARD
	var b := Basis.looking_at(d, up)
	_roll += get_process_delta_time() * (5.0 if _spell == "sword" else 7.5)
	b = b * Basis(Vector3(0, 0, 1), _roll if _ph != Ph.ORBIT else 0.0)
	_body.basis = b.scaled(Vector3.ONE * _k())


## 回旋：整柄平着自旋成轮
func _spin_face() -> void:
	var b := Basis(Vector3.UP, _roll) * Basis(Vector3.RIGHT, 0.18)
	_body.basis = b.scaled(Vector3.ONE * _k())


static func _turn(from: Vector3, to: Vector3, max_ang: float) -> Vector3:
	var ang := from.angle_to(to)
	if ang < 1e-4:
		return to
	var axis := from.cross(to)
	if axis.length_squared() < 1e-10:
		return to
	return from.rotated(axis.normalized(), minf(ang, max_ang)).normalized()


static func _seg_point(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-10:
		return a
	return a + ab * clampf((p - a).dot(ab) / l2, 0.0, 1.0)


static func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	return _seg_point(a, b, p).distance_to(p)


func _next_unhit(at: Vector3, r: float) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in (ctx.call("targets") as Array):
		if _hit_leg.has(e.get_instance_id()):
			continue
		var d: float = (ctx.call("aim_of", e) as Vector3).distance_to(at)
		if d < bd:
			bd = d
			best = e
	return best


func _nearest(at: Vector3, r: float, skip: Node3D) -> Node3D:
	var best: Node3D = null
	var bd := r
	for e: Node3D in (ctx.call("targets") as Array):
		if e == skip:
			continue
		var d: float = (ctx.call("aim_of", e) as Vector3).distance_to(at)
		if d < bd:
			bd = d
			best = e
	return best if best != null else (skip if is_instance_valid(skip) else null)



# ------------------------------------------------------------------ 对撞 / 破法（fj_clash.gd、fj_guard.gd 来调）

func team() -> int:
	return int(ctx.get("team")) if ctx != null else -1


func spell() -> String:
	return _spell


## 这会儿能不能被撞（在半路上、看得见）。环身 / 剑屏也算：绕在身边的剑就是一面盾
func clashable() -> bool:
	if _ph == Ph.DEAD or _body == null or not _body.visible:
		return false
	return _ph == Ph.FLY or _ph == Ph.BACK or _ph == Ph.FALL or _ph == Ph.ORBIT or _ph == Ph.ARRAY


## 重量 = 法术底重 × 这一道的伤害比例 × √体型；神通的剑轮 / 天剑 / 合璧再重一截
func weight() -> float:
	if _w < 0.0:
		# 重量看「这一道有多大块」：法术底重 × √体型 ÷ √分出去几道 × 化巨每层 ×1.6 —— 不看伤害倍率
		# （2026-12-01 组合矩阵：按伤害算的时候淬锋 / 心法加伤害的那一边对撞全赢，对面一下都打不过来）
		var n := float(maxi(int(spec["count"]), 1))
		var w := (1.35 if _spell == "ice" else 1.0) * sqrt(_scale) / sqrt(n) * pow(1.6, float(int(spec["giant"])))
		if _art == "jianlun" or _art == "tianjian" or _art == "hebi":
			w *= 1.8
		_w = maxf(w, 0.15)
	return _w * _decay_w()


func _decay_w() -> float:
	return 1.0


## 绕在身边当盾的（环身 / 剑屏）和剑轮：碎弹撞上来也照样挡
func shielding() -> bool:
	return _ph == Ph.ORBIT or _ph == Ph.ARRAY or anchored()


func clash_r() -> float:
	return (0.5 if _spell == "sword" else 0.62) * sqrt(_scale) + 0.22


func pierces() -> int:
	return _pierce


## 撞上轻的只掉一点重量的（剑轮这种会走的盾）
func anchored() -> bool:
	return float(spec.get("rehit", 0.0)) > 0.0


## 是本机主角真放出去的（不是画面、不是 AI、不是试诀台）
func local_owned() -> bool:
	return ctx != null and not bool(ctx.get("ghost")) and int(ctx.get("team")) == 0 and ctx.get("stage") == null


## 被撞碎
func clash_break(at: Vector3, push: Vector3) -> void:
	if _ph == Ph.DEAD:
		return
	FjFx.clash_shards(at, _spell, push, sqrt(_scale))
	_kill()


## 撞赢了但掉了重量：伤害跟着按比例降；掉到快没了就也碎
func clash_weaken(amount: float, at: Vector3) -> void:
	if _ph == Ph.DEAD:
		return
	var w0 := weight()
	var w1 := w0 - amount
	if w1 <= 0.12:
		clash_break(at, _dir)
		return
	_w = w1
	_decay *= w1 / maxf(w0, 0.01)
	_mat.set_shader_parameter("glow", 1.0)
	# 被撞得一偏
	var kick := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.6), randf_range(-1, 1)).normalized() * 0.14
	_dir = (_dir + kick).normalized()


## 穿云穿过一道法术
func clash_pierce(wl: float, at: Vector3) -> void:
	_pierce -= 1
	_w = maxf(weight() - wl * 0.3, 0.15)
	_mat.set_shader_parameter("glow", 1.0)
	if FjFx.ok():
		CgFx.ring_warp(at, _dir, 1.2 * sqrt(_scale), FjFx.pal(_spell)["col"] as Color, 0.3, 0.045)


## 被玄冰冻住：剑身裹一层冰、翻着坠下去碎掉
func clash_freeze_drop(at: Vector3) -> void:
	if _ph == Ph.DEAD:
		return
	FjFx.frozen_drop(_body.global_transform, _body.mesh, float(ctx.call("floor_y", at)) if ctx != null else -1e6)
	_kill()


## 弹反：换主人、掉头飞回去。new_ctx = 弹反那一方的；to = 飞向谁（原来放它的人）
func convert_to(new_ctx: RefCounted, to: Node3D, dir: Vector3) -> void:
	if _ph == Ph.DEAD:
		return
	ctx = new_ctx
	reflected = true
	born = global_position
	target = to
	_hit_leg.clear()
	_hit_at.clear()
	_legs += 1
	_boom_left = 0
	_arc = false
	_has_ground = false
	aim = dir.normalized() if dir.length_squared() > 1e-6 else -_dir
	_dir = aim
	_decay *= 1.15          # 弹回去的更狠一点
	_age = minf(_age, 1.0)
	_mat.set_shader_parameter("glow", 1.0)
	if is_instance_valid(_trail):
		_trail.material_override = MeshLib.trail_material(Color(1.0, 0.95, 0.75), FjFx.GOLD, 0, 1.4)
	_ph = Ph.FLY
	_start = global_position
	_dist = 0.0
	cprev = global_position
	_face(_dir)

extends RefCounted
## 雷神宙斯走查分片 lz48_x3（2026-12-07）：验「架子」本身 —— kit 的分发器、主矛状态机、两本账、延时队列、联机画面分发、结束后的清理。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_x3 --v2 -- --tsb-show=yujian --tsb-only=lz48_x3 --touch
## 不依赖任何模块的招式内容（模块还是空壳也全过；模块写完以后这一片应该照样过 —— 过不了说明谁动了架子的约定）。
## 量的东西：
##   一、吃下去：主矛在手、背后有矛节点、账本和模块都建好了
##   二、转移表：表外的转移被拒、FLYING / IN_FOE / HAND、FORM 位、STICK 包、anchors()
##   三、插地 / 悬空：离地近贴地、离地高钉在半空
##   四、自动回手：离手 5 秒 · 太远 · 宿主没了 · FLYING 没人管 · spear_keep · hold_life
##   五、真人确认（PENDING）：扮真人的木桩，先打后插 / 先插后打都能确认；没证据 0.35 秒掉在脚下；插真人 3.5 秒上限
##   六、回手路上的轻击 0.4
##   七、两本账：麻痹三档递减 + 窗口过期 · 真人伤害超 3.0 后减半 + 窗口过期 · 打怪不减 · 真人最小 0.05 · 地面真人 chip 限流
##   七点五、目标：target_or_aim（锁定目标 / 纯准星 / 打真人的收窄锥）· seg_targets 的先后 · area / sweep · reals_near
##   八、分发器（把两个模块换成探针）：帧序 · 主矛事件 · 镜头 / 位移 / 受击 / 换字 / 锁 / 闪现 / 攻键 / 技能键 · 重吃的 begin / clear · 觉醒
##   九、3C：闪现回充 ×1.25 · 觉醒第三格 · 「飞」键改跳、短升 3 米
##   十、after()：到点触发；传承结束后不再触发
##   十一、结束后：主矛 / 雷桩 / 特效根 / 慢动作 / 冻结全收，场景里没有这枚传承的常驻节点
##   十二、remote_fx：30 个号各调一遍（平时 / 觉醒 × 两个子类型）；远端的主矛和雷桩在 EAT_END 时收掉
## 每条一行 `lz48 x3-<名> PASS/FAIL：量到的数`。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const KIT_PATH := "res://scripts/inherit/leishen_zeus/kit_leishen_zeus.gd"
const Proj := preload("res://scripts/spell_projectile.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const FORM_BIT := 1 << 17

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var _extra: Array = []      # 这一片自己加的木桩（WeakRef），最后收掉


## 探针：顶替一个模块，把 kit 调过来的每一下记到共用的流水里
class Probe extends RefCounted:
	var tag := ""
	var log: Array
	var on := {}

	func _init(t: String, l: Array) -> void:
		tag = t
		log = l

	func _w(what: String) -> void:
		log.append([tag, what, Engine.get_process_frames()])

	func begin() -> void:
		_w("begin")

	func tick(_dt: float, _rdt: float) -> void:
		_w("tick")

	func clear() -> void:
		_w("clear")

	func cancel() -> void:
		_w("cancel")

	func awaken(v: bool) -> void:
		_w("awaken_%s" % str(v))

	func on_event(ev: String, d: Dictionary) -> void:
		_w("ev_%s_%d" % [ev, int(d.get("to", -1))])

	func on_fx(t: String, phase: String, id: String, _d: Dictionary) -> void:
		_w("fx_%s_%s_%s" % [t, phase, id])

	func on_proj(kind: String, id: String, _t: Variant) -> bool:
		_w("proj_%s_%s" % [kind, id])
		return bool(on.get("proj", false))

	func cam() -> Dictionary:
		return {"fov": 3.0} if bool(on.get("cam", false)) else {}

	func drive(_dt: float, _want: Vector3) -> Variant:
		return Vector3(0.0, 7.0, 0.0) if bool(on.get("drive", false)) else null

	func hurt(_src: Variant, _info: Dictionary) -> Variant:
		return {"res": 0} if bool(on.get("hurt", false)) else null

	func btn_text(id: String) -> String:
		return "探" if bool(on.get("btn", false)) and id == "guard" else ""

	func btn_ring(id: String) -> Array:
		return [0.5, Color.WHITE] if bool(on.get("btn", false)) and id == "guard" else []

	func touch_text(i: int) -> String:
		return "探" if bool(on.get("btn", false)) and i == 0 else ""

	func locked_attack() -> bool:
		return bool(on.get("lock", false))

	func locked_blink() -> bool:
		return bool(on.get("lock", false))

	func move_k() -> float:
		return 0.5 if bool(on.get("slow", false)) else 1.0

	func blink_press() -> bool:
		_w("blink")
		return bool(on.get("blink", false))

	func m1_press() -> bool:
		_w("m1")
		return bool(on.get("m1", false))

	func press(i: int) -> bool:
		_w("press_%d" % i)
		return bool(on.get("press", false))


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 x3-%s %s：%s" % [name, w._pf(ok), got])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now())


## 等到 cond 成立（最多 max_sec 秒，按 kit 的真实时钟）；返回等了多久
func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _now()
	while not bool(cond.call()) and _now() - t0 < max_sec:
		await s.get_tree().process_frame
	return _now() - t0


func _sleep(sec: float) -> void:
	var t0 := _now()
	while _now() - t0 < sec:
		await s.get_tree().process_frame


func _st() -> int:
	return int(kit.spear_state())


func _stn() -> String:
	return str(IDS.SP_NAMES[_st()])


func _hold() -> void:
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))


## 回到干净的起点：传承开着（aw = 觉醒着）、站在中间木桩前 4 米、主矛在手
func _fresh(aw := false) -> bool:
	s.call("_reset")
	if not await w._keep(aw):
		return false
	kit = w.kit
	_hold()
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	# 登场招（2.2 秒）可能还没收完：等它过了判定点
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK) or str(player.air.move_id) != IDS.MV_EAT, 3.0)
	if _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND)
	kit.hold_life(false)
	await _frames(2)
	return true


func _dummy(pos: Vector3, as_player: bool, ground := false) -> Node3D:
	var d: Node3D = s.call("_gulp_dummy", pos, as_player)
	if ground:
		d.set_meta("lz48_ground", true)
	_extra.append(weakref(d))
	return d


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _fwd() -> Vector3:
	var f: Vector3 = Proj.aim_of(w._d(1)) - player.center()
	f.y = 0.0
	return f.normalized()


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _fly(to: Vector3) -> bool:
	var from: Vector3 = kit.hand_pos()
	return bool(kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": to, "speed": IDS.S1_SPEED}))


func _sent(off: int) -> int:
	return int((kit.sent as Dictionary).get(off, 0))


func _has(log: Array, tag: String, what: String, from := 0) -> int:
	for i in range(from, log.size()):
		var e: Array = log[i]
		if str(e[0]) == tag and str(e[1]) == what:
			return i
	return -1


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	if not await _fresh(false):
		return
	await _t_hand()
	await _t_table()
	await _t_ground()
	await _t_auto()
	await _t_pending()
	await _t_recall_hit()
	await _t_ledger()
	await _t_target()
	await _t_dispatch()
	await _t_3c()
	await _t_after_end()
	await _t_remote()
	_free_extra()
	s.call("flush")


# ---------------------------------------------------------------- 一、吃下去

func _t_hand() -> void:
	var node: Variant = kit.spear_node()
	var mods: Dictionary = kit._mods
	var built: Array = []
	for n: String in IDS.MODS:
		if mods.get(n) != null:
			built.append(n)
	var lazy_ok := true
	for n: String in IDS.MODS:
		if not IDS.MODS_LAZY.has(n) and mods.get(n) == null:
			lazy_ok = false
	_a("吃下去", _st() == IDS.SP_HAND and IDS.ok(node) and kit.ledger != null and lazy_ok and (int(kit.net_bits()) & FORM_BIT) == 0,
		"主矛 %s，背后的矛节点 %s，账本 %s，模块 %s，FORM 位 %d，这一局第 %d 次吃" % [_stn(), str(IDS.ok(node)), str(kit.ledger != null), ",".join(built),
		int(kit.net_bits()) & FORM_BIT, int(kit.eats)])
	await s.call("snap", "lz48_x3_0")


# ---------------------------------------------------------------- 二、转移表

func _t_table() -> void:
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var bad1 := bool(kit.spear_set(IDS.SP_IN_FOE, d1, aim))          # HAND → IN_FOE：表外
	var bad2 := bool(kit.spear_set(IDS.SP_RETURNING))                # HAND → RETURNING：表外
	var stick0 := _sent(IDS.FX_STICK)
	var serial0 := int(kit.spear_info()["serial"])
	var ok_fly := _fly(aim)
	var st_fly := _st()
	var mid: Vector3 = player.center() + _fwd() * 2.0
	kit.spear_set(IDS.SP_FLYING, null, mid)
	var pos_ok: bool = (kit.spear_pos() as Vector3).distance_to(mid) < 0.01
	var bits_fly := int(kit.net_bits()) & FORM_BIT
	var node_fly: Variant = kit.spear_node()
	_a("转移-离手", not bad1 and not bad2 and ok_fly and st_fly == IDS.SP_FLYING and pos_ok and bits_fly != 0,
		"HAND→IN_FOE 被拒 %s，HAND→RETURNING 被拒 %s，HAND→FLYING %s，位置跟着报的走 %s，FORM 位 %d，世界里的矛节点 %s" % [
		str(not bad1), str(not bad2), str(ok_fly), str(pos_ok), bits_fly, str(IDS.ok(node_fly))])
	var ok_foe := bool(kit.spear_set(IDS.SP_IN_FOE, d1, aim, {"para": 0.9, "dir": _fwd()}))
	var info: Dictionary = kit.spear_info()
	var anc: Array = kit.anchors()
	var anc_ok := anc.size() >= 1 and str((anc[0] as Dictionary)["kind"]) == "spear" and bool((anc[0] as Dictionary)["foe"])
	var bad3 := bool(kit.spear_set(IDS.SP_FLYING, null, aim))        # IN_FOE → FLYING：表外
	await _frames(2)
	var follow: bool = (kit.spear_pos() as Vector3).distance_to(Proj.aim_of(d1)) < 0.05
	_a("转移-插敌", ok_foe and _st() == IDS.SP_IN_FOE and int(info["serial"]) == serial0 + 1 and anc_ok and not bad3 and _sent(IDS.FX_STICK) == stick0 + 1 and follow,
		"FLYING→IN_FOE %s（%s），第几次插 %d→%d，anchors 第一项是插敌的矛 %s，IN_FOE→FLYING 被拒 %s，STICK 包 +%d，矛的位置跟着宿主 %s" % [
		str(ok_foe), _stn(), serial0, int(info["serial"]), str(anc_ok), str(not bad3), _sent(IDS.FX_STICK) - stick0, str(follow)])
	await s.call("snap", "lz48_x3_1")
	var ok_hand := bool(kit.spear_set(IDS.SP_HAND))
	await _frames(3)
	var node_hand: Variant = kit.spear_node()
	_a("转移-回手", ok_hand and _st() == IDS.SP_HAND and (int(kit.net_bits()) & FORM_BIT) == 0 and (kit.anchors() as Array).is_empty() and _sent(IDS.FX_STICK) == stick0 + 2,
		"IN_FOE→HAND %s，FORM 位 %d，anchors %d 项，STICK 包共 +%d（插 + 回手），背后的矛节点 %s" % [
		str(ok_hand), int(kit.net_bits()) & FORM_BIT, (kit.anchors() as Array).size(), _sent(IDS.FX_STICK) - stick0, str(IDS.ok(node_hand))])


# ---------------------------------------------------------------- 三、插地 / 悬空

func _t_ground() -> void:
	var base: Vector3 = player.center() + _fwd() * 5.0 + _side() * 5.0
	var fy := float(kit.floor_y(base))
	_fly(base)
	var low := Vector3(base.x, fy + 1.2, base.z)
	var ok1 := bool(kit.spear_set(IDS.SP_IN_GROUND, null, low, {"dir": Vector3(0.3, -1.0, 0.0)}))
	var i1: Dictionary = kit.spear_info()
	var y1 := (i1["pos"] as Vector3).y
	kit.spear_set(IDS.SP_HAND)
	await _frames(2)
	_fly(base)
	var high := Vector3(base.x, fy + 6.0, base.z)
	var ok2 := bool(kit.spear_set(IDS.SP_IN_GROUND, null, high, {"dir": Vector3(0.3, -1.0, 0.0)}))
	var i2: Dictionary = kit.spear_info()
	var y2 := (i2["pos"] as Vector3).y
	var anc: Array = kit.anchors()
	var anc_ok := anc.size() == 1 and not bool((anc[0] as Dictionary)["foe"])
	_a("插地", ok1 and not bool(i1["hang"]) and absf(y1 - fy) < 0.01 and ok2 and bool(i2["hang"]) and absf(y2 - (fy + 6.0)) < 0.01 and anc_ok,
		"离地 1.2 米 → 贴地（悬空 %s，高出地面 %.2f）；离地 6 米 → 钉在半空（悬空 %s，高出地面 %.2f）；anchors 里是插地的矛 %s" % [
		str(bool(i1["hang"])), y1 - fy, str(bool(i2["hang"])), y2 - fy, str(anc_ok)])
	await _frames(4)
	await s.call("snap", "lz48_x3_2")
	kit.spear_set(IDS.SP_HAND)
	await _frames(2)


# ---------------------------------------------------------------- 四、自动回手

func _home() -> bool:
	return _st() == IDS.SP_HAND


func _t_auto() -> void:
	var near: Vector3 = player.center() + _fwd() * 5.0 + _side() * 5.0
	near.y = float(kit.floor_y(near))
	# ① 离手 5 秒
	_fly(near)
	kit.spear_set(IDS.SP_IN_GROUND, null, near)
	kit._sp_away = IDS.SPEAR_AWAY_MAX - 0.3
	var throw0 := _sent(IDS.FX_THROW)
	await _frames(3)
	var still := _st() == IDS.SP_IN_GROUND
	var t1 := await _until(_home, 2.0)
	_a("回手-离手五秒", still and _home() and t1 > 0.15 and t1 < 0.3 + IDS.RET_AUTO_MAX + 0.25 and _sent(IDS.FX_THROW) == throw0 + 1,
		"离手 4.7 秒时还插着 %s；再过 %.2f 秒回到手里（应 ≈ 0.3 + 飞行 ≤ %.2f），回手的 THROW 包 +%d" % [str(still), t1, IDS.RET_AUTO_MAX, _sent(IDS.FX_THROW) - throw0])
	# ② 太远
	var far: Vector3 = player.center() + _fwd() * (IDS.SPEAR_FAR + 6.0)
	far.y = float(kit.floor_y(far))
	_fly(far)
	kit.spear_set(IDS.SP_IN_GROUND, null, far)
	await _frames(2)
	var st2 := _stn()
	var t2 := await _until(_home, 2.0)
	_a("回手-太远", st2 == "RETURNING" and _home() and t2 <= IDS.RET_AUTO_MAX + 0.2,
		"插在 %.0f 米外：下一帧 %s，%.2f 秒后在手（飞行上限 %.2f）" % [IDS.SPEAR_FAR + 6.0, st2, t2, IDS.RET_AUTO_MAX])
	# ③ 宿主没了（大世界小怪死了当帧释放）
	var dx := _dummy(player.center() + _side() * 7.0, false)
	await _frames(2)
	_fly(Proj.aim_of(dx))
	var ok3 := bool(kit.spear_set(IDS.SP_IN_FOE, dx, Proj.aim_of(dx)))
	dx.queue_free()
	var t3 := await _until(_home, 2.0)
	_a("回手-宿主没了", ok3 and _home(), "插上 %s → 宿主当帧释放 → %.2f 秒后在手（没有报错见 _err.txt）" % [str(ok3), t3])
	# ④ FLYING 没人管
	_fly(near)
	kit._sp_idle = IDS.SPEAR_FLY_MAX - 0.2
	var t4 := await _until(_home, 2.0)
	_a("回手-飞丢了", _home() and t4 > 0.15, "FLYING 没人更新位置：%.2f 秒后在手（应 ≈ 0.2 + 飞行）" % t4)
	# ⑤ spear_keep：这段时间里不自动回手
	_fly(near)
	kit.spear_set(IDS.SP_IN_GROUND, null, near)
	kit._sp_away = IDS.SPEAR_AWAY_MAX + 1.0
	kit.spear_keep(0.5)
	await _sleep(0.3)
	var kept := _st() == IDS.SP_IN_GROUND
	var t5 := await _until(_home, 2.0)
	_a("回手-keep", kept and _home(), "spear_keep(0.5)：0.3 秒时还插着 %s，之后 %.2f 秒回到手里" % [str(kept), t5])
	# ⑥ hold_life：终结冻结期间不回手、离手时间不走
	_fly(near)
	kit.spear_set(IDS.SP_IN_GROUND, null, near)
	kit._sp_away = IDS.SPEAR_AWAY_MAX - 0.1
	kit.hold_life(true)
	await _sleep(0.4)
	var held := _st() == IDS.SP_IN_GROUND and absf(float(kit._sp_away) - (IDS.SPEAR_AWAY_MAX - 0.1)) < 0.001
	kit.hold_life(false)
	var t6 := await _until(_home, 2.0)
	_a("回手-冻结", held and _home(), "hold_life(true) 0.4 秒：还插着、离手时间没走 %s；放开后 %.2f 秒回到手里" % [str(held), t6])


# ---------------------------------------------------------------- 五、真人确认

func _t_pending() -> void:
	var p0: Vector3 = player.center() + _side() * -7.0 + _fwd() * 3.0
	p0.y = float(kit.floor_y(p0))
	var r1 := _dummy(p0, true)
	await _frames(2)
	var real_ok := bool(kit.is_real(r1)) and not bool(kit.is_real(w._d(1)))
	# ① 先打后插（同一帧）
	_fly(Proj.aim_of(r1))
	var res := int(kit.hit(r1, IDS.HIT["s1"]))
	kit.spear_set(IDS.SP_IN_FOE, r1, Proj.aim_of(r1), {"para": 0.7})
	var st_a := _stn()
	var anc_a := (kit.anchors() as Array).size()
	var ta := await _until(func() -> bool: return _st() != IDS.SP_PENDING, 1.0)
	var end_a := _stn()
	_a("确认-先打后插", real_ok and res >= 0 and st_a == "PENDING" and anc_a == 0 and end_a == "IN_FOE" and ta < 0.15,
		"扮真人的木桩认成真人 %s；命中返回 %d；spear_set(IN_FOE) → %s（anchors %d 项）→ %.2f 秒后 %s" % [str(real_ok), res, st_a, anc_a, ta, end_a])
	kit.spear_set(IDS.SP_HAND)
	await _frames(2)
	# ② 先插后打
	_fly(Proj.aim_of(r1))
	kit.spear_set(IDS.SP_IN_FOE, r1, Proj.aim_of(r1))
	var st_b := _stn()
	await _frames(2)
	kit.hit(r1, {"u": 0.2, "kb": 1.0})
	var tb := await _until(func() -> bool: return _st() != IDS.SP_PENDING, 1.0)
	var end_b := _stn()
	_a("确认-先插后打", st_b == "PENDING" and end_b == "IN_FOE", "PENDING 两帧后才掉血 → %.2f 秒后 %s" % [tb, end_b])
	# ③ 插真人 3.5 秒上限
	kit._sp_t = IDS.SPEAR_REAL_MAX - 0.2
	kit._sp_away = 1.0
	var tc := await _until(_home, 2.0)
	_a("确认-真人上限", _home() and tc > 0.15 and tc < 0.2 + IDS.RET_AUTO_MAX + 0.25, "插在真人身上到 3.5 秒：%.2f 秒后回到手里（应 ≈ 0.2 + 飞行）" % tc)
	# ④ 没证据：0.35 秒掉在脚下
	_fly(Proj.aim_of(r1))
	kit.spear_set(IDS.SP_IN_FOE, r1, Proj.aim_of(r1))
	var stick0 := _sent(IDS.FX_STICK)
	var td := await _until(func() -> bool: return _st() != IDS.SP_PENDING, 1.0)
	var info: Dictionary = kit.spear_info()
	var feet := (info["pos"] as Vector3).distance_to(Vector3(r1.global_position.x, float(kit.floor_y(r1.global_position)), r1.global_position.z))
	_a("确认-没中", _stn() == "IN_GROUND" and absf(td - IDS.PENDING_MAX) < 0.08 and feet < 1.5 and not bool(info["hang"]) and _sent(IDS.FX_STICK) == stick0 + 1,
		"没有任何证据：%.2f 秒后 %s（应 %.2f），离他脚下 %.2f 米，STICK(掉落) 包 +%d" % [td, _stn(), IDS.PENDING_MAX, feet, _sent(IDS.FX_STICK) - stick0])
	kit.spear_set(IDS.SP_HAND)
	await _frames(2)


# ---------------------------------------------------------------- 六、回手路上的轻击

func _t_recall_hit() -> void:
	s.call("_reset")
	_hold()
	await _frames(2)
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var hand: Vector3 = kit.hand_pos()
	var g := aim + (aim - hand).normalized() * 6.0
	_fly(g)
	kit.spear_set(IDS.SP_IN_GROUND, null, g, {"hang": true})
	var before := _lost(d1)
	var dk := float(player.fruit.call("dmg_k", false))
	kit.spear_set(IDS.SP_RETURNING, null, Vector3.INF, {"kind": IDS.THROW_LINE, "u": IDS.RET_U})
	var t := await _until(_home, 2.0)
	var got := _lost(d1) - before
	var want := IDS.RET_U * dk
	_a("归矛轻击", _home() and absf(got - want) <= want * 0.12 and t >= IDS.RET_MIN - 0.03 and t <= IDS.RET_MAX + 0.1,
		"矛从木桩身后直线飞回：木桩掉 %.3f 单位（应 %.3f = %.1f × 熟练 %.2f，只算一次），飞了 %.2f 秒（%.2f~%.2f）" % [got, want, IDS.RET_U, dk, t, IDS.RET_MIN, IDS.RET_MAX])


# ---------------------------------------------------------------- 七、两本账

func _t_ledger() -> void:
	s.call("_reset")
	_hold()
	var led: Variant = kit.ledger
	led.clear()
	var d0: Node3D = w._d(0)
	# ① 麻痹三档
	var ps: Array = []
	for i in 3:
		kit.hit(d0, {"u": 0.05, "kb": 0.0, "para": [0.9, 0.7]})
		ps.append(float((kit.last_hit as Dictionary).get("para", -1.0)))
	var id0 := d0.get_instance_id()
	var n3 := int(led.para_n(id0))
	led.tick(IDS.PARA_WIN + 0.1)
	var k_after := float(led.para_k(id0))
	_a("账本-麻痹", absf(float(ps[0]) - 0.9) < 0.001 and absf(float(ps[1]) - 0.45) < 0.001 and absf(float(ps[2])) < 0.001 and n3 == 3 and absf(k_after - 1.0) < 0.001,
		"同一个怪连吃三次 0.9 秒麻痹：%.2f / %.2f / %.2f 秒（应 0.90 / 0.45 / 0），窗里记了 %d 次；过 6.1 秒后倍率回到 %.1f" % [float(ps[0]), float(ps[1]), float(ps[2]), n3, k_after])
	var pd := float(kit.para(d0, 0.9, 0.7, "x3"))
	var pd2 := float(kit.para(d0, 0.9, 0.7, "x3"))
	_a("账本-para()", absf(pd - 0.9) < 0.001 and absf(pd2 - 0.45) < 0.001, "kit.para 直接调：%.2f → %.2f 秒" % [pd, pd2])
	# ② 真人伤害账本
	var p1: Vector3 = player.center() + _side() * 7.0 + _fwd() * 3.0
	p1.y = float(kit.floor_y(p1))
	var r := _dummy(p1, true)
	await _frames(2)
	var rid := r.get_instance_id()
	var drops: Array = []
	var ks: Array = []
	for i in 4:
		var b := _lost(r)
		kit.hit(r, {"u": 1.1, "kb": 0.0, "heavy": true})
		drops.append(_lost(r) - b)
		ks.append(float((kit.last_hit as Dictionary).get("k", -1.0)))
	var ratio := float(drops[3]) / maxf(float(drops[0]), 0.0001)
	var sum4 := float(led.dmg_sum(rid))
	led.tick(IDS.DMG_WIN + 0.1)
	var k_back := float(led.dmg_k(rid))
	_a("账本-伤害", absf(float(ks[2]) - 1.0) < 0.001 and absf(float(ks[3]) - IDS.DMG_K) < 0.001 and absf(ratio - IDS.DMG_K) < 0.02 and absf(sum4 - 4.4) < 0.001 and absf(k_back - 1.0) < 0.001,
		"扮真人的木桩连吃四下 1.1：掉 %.2f / %.2f / %.2f / %.2f 单位（第四下 ÷ 第一下 = %.2f，应 %.1f：累计 3.3 > 3.0），窗里累计 %.1f；过 3.3 秒后倍率 %.1f" % [
		float(drops[0]), float(drops[1]), float(drops[2]), float(drops[3]), ratio, IDS.DMG_K, sum4, k_back])
	# ③ 打怪不减
	var d2: Node3D = w._d(2)
	var md: Array = []
	for i in 4:
		var b2 := _lost(d2)
		kit.hit(d2, {"u": 1.1, "kb": 0.0, "heavy": true})
		md.append(_lost(d2) - b2)
	_a("账本-打怪不减", absf(float(md[3]) - float(md[0])) < float(md[0]) * 0.02, "怪连吃四下 1.1：第一下 %.2f、第四下 %.2f 单位" % [float(md[0]), float(md[3])])
	# ④ 真人最小 0.05
	led.clear()
	kit.hit(r, {"u": 0.01, "kb": 0.0})
	var u2 := float((kit.last_hit as Dictionary).get("u2", 0.0))
	_a("账本-最小伤害", absf(u2 - IDS.REAL_MIN_U) < 0.0001, "打真人 0.01 单位 → 按 %.2f 算（应 %.2f）" % [u2, IDS.REAL_MIN_U])
	# ⑤ chip 限流：只管地面状态的真人
	var p2: Vector3 = player.center() + _side() * 7.0 - _fwd() * 2.0
	p2.y = float(kit.floor_y(p2))
	var rg := _dummy(p2, true, true)
	await _frames(2)
	var c1 := int(kit.hit(rg, IDS.HIT["smite"]))
	var c2 := int(kit.hit(rg, IDS.HIT["volley_real"]))
	var why := str((kit.last_hit as Dictionary).get("why", ""))
	var left := float(led.chip_left(rg.get_instance_id()))
	led.tick(IDS.CHIP_GAP + 0.05)
	var c3 := int(kit.hit(rg, IDS.HIT["smite"]))
	var a1 := int(kit.hit(r, IDS.HIT["smite"]))
	var a2 := int(kit.hit(r, IDS.HIT["smite"]))
	var m1 := int(kit.hit(d2, IDS.HIT["smite"]))
	var m2 := int(kit.hit(d2, IDS.HIT["smite"]))
	_a("账本-chip限流", c1 >= 0 and c2 == -1 and why == "chip" and absf(left - IDS.CHIP_GAP) < 0.01 and c3 >= 0 and a1 >= 0 and a2 >= 0 and m1 >= 0 and m2 >= 0,
		"地面真人连吃两跳 chip：%d / %d（第二跳被限流，还要等 %.1f 秒）；过 1.55 秒后 %d；空中的真人两跳 %d / %d、怪两跳 %d / %d 都不限" % [c1, c2, left, c3, a1, a2, m1, m2])
	led.clear()
	_free_extra()
	await _frames(2)


# ---------------------------------------------------------------- 七点五、目标 / 范围命中

func _t_target() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var f := _fwd()
	# ① 锁定目标无条件取；no_snap = 纯准星落点
	var r1: Dictionary = kit.target_or_aim()
	var ok1: bool = r1.get("target") == d1 and (r1["point"] as Vector3).distance_to(aim) < 0.01 and absf((r1["dir"] as Vector3).length() - 1.0) < 0.001
	var r2: Dictionary = kit.target_or_aim({"no_snap": true, "range": 40.0})
	var p2: Vector3 = r2["point"]
	var ok2: bool = r2.get("target") == null and p2.is_finite() and absf((r2["dir"] as Vector3).length() - 1.0) < 0.001
	# ② 打真人的收窄锥：锁着的真人在侧面 90°，带 cone_real 就不吸附
	var side_p: Vector3 = player.center() + _side() * 8.0
	side_p.y = float(kit.floor_y(side_p))
	var rr := _dummy(side_p, true)
	var back_p: Vector3 = d1.global_position + f * 3.0
	var rb := _dummy(back_p, true)
	await _frames(2)
	player.air.target = rr
	var r3: Dictionary = kit.target_or_aim({"cone_real": 12.0})
	var r4: Dictionary = kit.target_or_aim()
	player.air.target = d1
	_a("目标-准星", ok1 and ok2 and r3.get("target") == null and r4.get("target") == rr,
		"锁着木桩 → 取它 %s；no_snap → 没有目标、落点离人 %.1f 米 %s；锁着侧面的真人：带 12° 收窄锥不吸附 %s、不带照取 %s" % [
		str(ok1), p2.distance_to(player.center()), str(ok2), str(r3.get("target") == null), str(r4.get("target") == rr)])
	# ③ 线段找人按沿线远近排；area / sweep 返回打中的
	var from: Vector3 = player.center()
	var seg: Array = kit.seg_targets(from, Proj.aim_of(rb) + f * 2.0, 0.8)
	var order_ok: bool = seg.size() >= 2 and seg[0] == d1 and seg[1] == rb
	var b1 := _lost(d1)
	var hit_a: Array = kit.area(aim, 1.0, {"u": 0.1, "kb": 0.0})
	var hit_s: Array = kit.sweep(from, Proj.aim_of(rb) + f * 2.0, 0.8, {"u": 0.1, "kb": 0.0}, [], true)
	var hit_s2: Array = kit.sweep(from, Proj.aim_of(rb) + f * 2.0, 0.8, {"u": 0.1, "kb": 0.0}, [d1])
	var dk := float(player.fruit.call("dmg_k", false))
	var got := _lost(d1) - b1
	var reals: Array = kit.reals_near(40.0)
	_a("目标-范围", order_ok and hit_a.has(d1) and hit_s.size() == 1 and hit_s[0] == d1 and hit_s2.size() == 1 and hit_s2[0] == rb and absf(got - 0.2 * dk) < 0.02 * dk 		and reals.has(rr) and reals.has(rb) and not reals.has(d1),
		"线段上先木桩后真人 %s；area 打中木桩 %s；sweep 只打第一个 = 木桩 %s，跳过木桩 = 真人 %s；木桩共掉 %.3f 单位（应 %.3f）；reals_near 找到 %d 个真人、不含木桩 %s" % [
		str(order_ok), str(hit_a.has(d1)), str(hit_s.size() == 1 and hit_s[0] == d1), str(hit_s2.size() == 1 and hit_s2[0] == rb), got, 0.2 * dk, reals.size(), str(not reals.has(d1))])
	_free_extra()
	await _frames(2)


# ---------------------------------------------------------------- 八、分发器

func _t_dispatch() -> void:
	if not await _fresh(false):
		return
	var mods: Dictionary = kit._mods
	var old_blink: Variant = mods.get("blink")
	var old_sky: Variant = mods.get("sky")
	var log: Array = []
	var pa := Probe.new("A", log)      # 顶替 blink：每帧最先 tick
	var pb := Probe.new("B", log)      # 顶替 sky：主矛状态机之后 tick
	mods["blink"] = pa
	mods["sky"] = pb
	# ① 帧序 + 主矛事件
	var near: Vector3 = player.center() + _fwd() * 5.0 + _side() * 5.0
	near.y = float(kit.floor_y(near))
	_fly(near)
	kit.spear_set(IDS.SP_IN_GROUND, null, near)
	await _frames(2)
	log.clear()
	kit._sp_away = IDS.SPEAR_AWAY_MAX + 1.0
	await _frames(2)
	var i_ev := _has(log, "A", "ev_spear_%d" % IDS.SP_RETURNING)
	var order_ok := false
	var f_ev := -1
	if i_ev >= 0:
		f_ev = int((log[i_ev] as Array)[2])
		var ia := -1
		var ib := -1
		for i in log.size():
			var e: Array = log[i]
			if int(e[2]) == f_ev and str(e[1]) == "tick":
				if str(e[0]) == "A":
					ia = i
				else:
					ib = i
		order_ok = ia >= 0 and ib >= 0 and ia < i_ev and i_ev < ib
	_a("分发-帧序", order_ok, "同一帧里：blink.tick → 主矛状态机（超时发 spear 事件）→ 后面模块的 tick %s（事件在第 %d 帧）" % [str(order_ok), f_ev])
	await _until(_home, 2.0)
	var ev_home := _has(log, "B", "ev_spear_%d" % IDS.SP_HAND) >= 0
	# ② 各个钩子
	pb.on = {"cam": true, "drive": true, "hurt": true, "btn": true, "lock": true, "slow": true, "blink": true, "m1": true}
	var cam: Dictionary = kit.cam_req()
	var drv: Variant = kit.drive_move(0.016, Vector3.ZERO)
	var hurt: Dictionary = kit.hurt_hook(null, {"dmg": 1.0})
	var bt := str(kit.btn_text("guard"))
	var br: Array = kit.btn_ring("guard")
	var tt := str(kit.touch_text(0))
	var la := bool(kit.attack_locked())
	var lb := bool(kit.blink_locked())
	var mk := float(kit.move_k())
	var bp := bool(kit.blink_press())
	var mp := bool(kit.m1_press())
	pb.on = {}
	var cam0: Dictionary = kit.cam_req()
	var hurt0: Dictionary = kit.hurt_hook(null, {"dmg": 1.0})
	var la0 := bool(kit.attack_locked())
	var mk0 := float(kit.move_k())
	var bp0 := bool(kit.blink_press())
	var mp0 := bool(kit.m1_press())
	var m1_has := bool(kit._m1_has)
	var hooks_on := float(cam.get("fov", 0.0)) == 3.0 and drv is Vector3 and (drv as Vector3).y == 7.0 and int(hurt.get("res", -1)) == 0 and bt == "探" and br.size() == 2 \
		and tt == "探" and la and lb and absf(mk - 0.5) < 0.001 and bp and mp
	var hooks_off := cam0.is_empty() and hurt0.is_empty() and not la0 and absf(mk0 - 1.0) < 0.001 and not bp0 and mp0 == m1_has
	_a("分发-钩子", hooks_on and hooks_off and ev_home,
		"探针开：镜头 %s 位移 %s 受击 %s 换字 %s 量条 %d 项 技能字 %s 锁攻 %s 锁闪 %s 移速 %.1f 闪现归它 %s 攻键归它 %s；探针关：全部回原样 %s（攻键 %s，lz_m1 %s写 m1_press）；回手事件收到 %s" % [
		str(cam), str(drv), str(hurt), bt, br.size(), tt, str(la), str(lb), mk, str(bp), str(mp), str(hooks_off), str(mp0), "已" if m1_has else "还没", str(ev_home)])
	# ③ 缺省：「飞」= 跳、「攻」的字
	var jt := str(kit.btn_text("move"))
	var ja := str(kit.btn_act("move"))
	var at := str(kit.btn_text("attack"))
	var chain: Array = kit.m1_chain()
	_a("分发-缺省", jt == IDS.BTN_JUMP and ja == "jump" and (at == str(IDS.BTN_TEXT[IDS.SP_HAND]) if m1_has else at == "") and (not chain.is_empty() if m1_has else chain.is_empty()),
		"「飞」键的字 %s、动作 %s；「攻」的字 「%s」；m1_chain %s（lz_m1 %s接管 M1）" % [jt, ja, at, str(chain), "已" if m1_has else "还没"])
	# ④ 招式回调：归属模块先收
	log.clear()
	kit.on_move_fx("x3", "probe", IDS.MV_AWK, {})
	var fb := _has(log, "B", "fx_x3_probe_" + IDS.MV_AWK)
	var fa := _has(log, "A", "fx_x3_probe_" + IDS.MV_AWK)
	log.clear()
	kit.on_proj("x3", IDS.MV_AWK, null)
	var pj_b := _has(log, "B", "proj_x3_" + IDS.MV_AWK)
	var pj_a := _has(log, "A", "proj_x3_" + IDS.MV_AWK)
	log.clear()
	pb.on = {"proj": true}
	kit.on_proj("x3", IDS.MV_AWK, null)
	var pj_a2 := _has(log, "A", "proj_x3_" + IDS.MV_AWK)
	pb.on = {}
	_a("分发-招式回调", fb >= 0 and fa > fb and pj_b >= 0 and pj_a > pj_b and pj_a2 < 0,
		"lz48_awk 的 on_fx：归属模块（sky）第 %d 个收到、别的模块第 %d 个；on_proj 没人接时两个都问到 %s，归属模块接了就不再往下问 %s" % [fb, fa, str(pj_b >= 0 and pj_a > pj_b), str(pj_a2 < 0)])
	# ⑤ 技能键被模块吞掉
	log.clear()
	pb.on = {"press": true}
	(kit.get("cds") as Array)[2] = 0.0
	kit.call("press", 2)
	await _frames(2)
	var swallowed := _has(log, "B", "press_2") >= 0 and str(player.air.move_id) != IDS.MV_Q and float((kit.get("cds") as Array)[2]) <= 0.0 and int(kit.get("_buf_i")) == -1
	pb.on = {}
	_a("分发-吞键", swallowed, "模块的 press(2) 返回 true：Q 没放出去、没进冷却、没进缓冲 %s" % str(swallowed))
	# ⑥ 重吃：clear → begin
	log.clear()
	player.fruit.call("end", "reset")
	await s.call("wait", 0.3)
	var cl := _has(log, "B", "clear")
	if not await _fresh(false):
		mods["blink"] = old_blink
		mods["sky"] = old_sky
		return
	var bg := _has(log, "B", "begin")
	_a("分发-重吃", cl >= 0 and bg > cl and kit._mods.get("sky") == pb, "结束时 clear（流水第 %d 条）→ 再吃 begin（第 %d 条），模块对象是同一个 %s" % [cl, bg, str(kit._mods.get("sky") == pb)])
	# ⑦ 觉醒：sky 先收到
	log.clear()
	await w._keep(true)
	kit = w.kit
	_hold()
	var aw_b := _has(log, "B", "awaken_true")
	var aw_a := _has(log, "A", "awaken_true")
	var is_aw := bool(kit.aw())
	# 觉醒第三格闪现（趁现在觉醒着）
	player.dash_n = Player.DASH_MAX
	kit._dash_bonus = 0.95
	await _sleep(0.35)
	var tot := float(kit.dash_total())
	player.dash_n -= 1.0
	await _frames(2)
	var refill := float(player.dash_n)
	var bonus_left := float(kit._dash_bonus)
	_a("觉醒-第三格", is_aw and absf(tot - IDS.DASH_CAP_AW) < 0.01 and absf(refill - Player.DASH_MAX) < 0.02 and bonus_left < 0.05,
		"觉醒中攒满 = %.2f 次（应 %.0f）；用掉一次后下一帧 player.dash_n 补回 %.2f、多出来的那格剩 %.2f" % [tot, IDS.DASH_CAP_AW, refill, bonus_left])
	log.clear()
	player.air.end_awaken()
	await _until(func() -> bool: return not bool(kit.aw()), 3.0)
	await _frames(3)
	var off_b := _has(log, "B", "awaken_false")
	_a("分发-觉醒", aw_b >= 0 and aw_a > aw_b and off_b >= 0 and float(kit._dash_bonus) <= 0.0,
		"觉醒开：sky 第 %d 条收到、别的模块第 %d 条；觉醒关收到 %s，第三格清零 %s" % [aw_b, aw_a, str(off_b >= 0), str(float(kit._dash_bonus) <= 0.0)])
	mods["blink"] = old_blink
	mods["sky"] = old_sky


# ---------------------------------------------------------------- 九、3C

func _t_3c() -> void:
	if not await _fresh(false):
		return
	# ① 闪现回充 ×1.25
	player.dash_n = 0.2
	await _frames(1)
	var d0 := float(player.dash_n)
	var t0 := _now()
	await _sleep(1.0)
	var gain := float(player.dash_n) - d0
	var dtm := _now() - t0
	var k := gain * Player.DASH_REGEN / maxf(dtm, 0.001)
	player.dash_n = Player.DASH_MAX
	await _sleep(0.3)
	var cap := float(kit.dash_total())
	_a("闪现回充", absf(k - IDS.DASH_REGEN_K) < 0.07 and absf(cap - IDS.DASH_CAP) < 0.01,
		"%.2f 秒里回了 %.3f 次 = 原速的 %.2f 倍（应 %.2f）；没觉醒时攒满 = %.2f 次（应 %.0f）" % [dtm, gain, k, IDS.DASH_REGEN_K, cap, IDS.DASH_CAP])
	# ② 「飞」键改跳：空战里短升 3 米
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	var y0 := float(player.global_position.y)
	var took := bool(kit.jump_press())
	await _sleep(IDS.JUMP_T + 0.25)
	var rise := float(player.global_position.y) - y0
	_a("跳", took and rise > IDS.JUMP_RISE - 0.8 and rise < IDS.JUMP_RISE + 0.8, "空战里按跳归 kit %s，%.2f 秒后升了 %.2f 米（应 ≈ %.1f）" % [str(took), IDS.JUMP_T + 0.25, rise, IDS.JUMP_RISE])
	await s.call("snap", "lz48_x3_3")


# ---------------------------------------------------------------- 十、十一：after() + 结束后的清理

func _scan(root: Node, out: Dictionary) -> void:
	for c: Node in root.get_children():
		if c == kit:
			continue
		var sc: Variant = c.get_script()
		var path := (sc as Script).resource_path if sc is Script else ""
		var nm := str(c.name)
		if path.contains("leishen_zeus") or nm.begins_with("Lz48") or c.is_in_group("lz48_fx"):
			var key := path.get_file() if path != "" else nm
			out[key] = int(out.get(key, 0)) + 1
			continue
		_scan(c, out)


## 常驻物件（主矛 / 雷桩 / 裂隙 / 雷影 / 外形 / 特效根）还剩几个；lz_post 的全屏层是常驻单例（平时隐藏、不算）
func _persist(found: Dictionary) -> int:
	var n := 0
	for key: String in found:
		if key == "lz_post.gd":
			continue
		if key in ["lz_spear.gd", "lz_rod.gd", "lz_tear.gd", "lz_shade.gd", "look_leishen_zeus.gd"] or key.begins_with("Lz48"):
			n += int(found[key])
	return n


func _transient(found: Dictionary) -> int:
	var n := 0
	for key: String in found:
		if key != "lz_post.gd":
			n += int(found[key])
	return n - _persist(found)


func _t_after_end() -> void:
	if not await _fresh(false):
		return
	var box := {"a": 0, "b": 0, "c": 0}
	var fa := func() -> void: box["a"] = int(box["a"]) + 1
	var fb := func() -> void: box["b"] = int(box["b"]) + 1
	var fc := func() -> void: box["c"] = int(box["c"]) + 1
	kit.after(0.15, fa)
	kit.after(2.5, fb)
	kit.after(2.5, fc, true)
	await _sleep(0.4)
	var a_ok := int(box["a"]) == 1 and int(box["b"]) == 0 and int(box["c"]) == 0
	# 场上摆满：悬空的主矛 + 两根雷桩 + 慢动作 + 冻结
	var hi: Vector3 = player.center() + _fwd() * 6.0 + _side() * 4.0 + Vector3.UP * 5.0
	_fly(hi)
	kit.spear_set(IDS.SP_IN_GROUND, null, hi)
	var g1: Vector3 = player.center() + _fwd() * 5.0 - _side() * 3.0
	g1.y = float(kit.floor_y(g1))
	var g2: Vector3 = g1 + _fwd() * 3.0
	var id1 := int(kit.add_rod(g1))
	var id2 := int(kit.add_rod(g2, 6.0, 6.0))
	var anc := (kit.anchors() as Array).size()
	kit.slowmo(0.5, 5.0, 0.05)
	kit.hold_life(true)
	await s.call("wait", 0.4)
	var slow := Engine.time_scale < 0.95
	var root_on: bool = kit._fx_root != null and is_instance_valid(kit._fx_root)
	await s.call("snap", "lz48_x3_4")
	_a("结束前", a_ok and id1 > 0 and id2 > id1 and anc == 3 and slow,
		"after(0.15) 触发 %d 次、after(2.5) 的两个还没到；场上：悬空的主矛 + 雷桩 #%d #%d = anchors %d 项；慢动作开着 %s（time_scale %.2f）；特效根在 %s" % [
		int(box["a"]), id1, id2, anc, str(slow), Engine.time_scale, str(root_on)])
	# 第 4 根桩把最老的挤掉
	var id3 := int(kit.add_rod(g2 + _fwd() * 3.0))
	var id4 := int(kit.add_rod(g2 + _fwd() * 6.0))
	var rods: Array = kit.ask("anchor", "list")
	var ids: Array = []
	for r: Dictionary in rods:
		ids.append(int(r["id"]))
	_a("雷桩上限", rods.size() == IDS.ROD_MAX and not ids.has(id1) and ids.has(id4), "再立两根（#%d #%d）：场上 %d 根 %s（上限 %d，最老的 #%d 被挤掉）" % [id3, id4, rods.size(), str(ids), IDS.ROD_MAX, id1])
	# 结束
	var gen0 := int(kit.get("_gen"))
	player.fruit.call("end", "reset")
	await s.call("wait", 1.5)
	var found := {}
	_scan(s.get_tree().root, found)
	var rest := _persist(found)
	var ts := Engine.time_scale
	var clean: bool = int(kit.spear_state()) == IDS.SP_HAND and (kit.anchors() as Array).is_empty() and (kit._evs as Array).is_empty() and not bool(kit.life_held()) \
		and kit._fx_root == null and (int(kit.net_bits()) & FORM_BIT) == 0
	_a("结束后-清理", clean and absf(ts - 1.0) < 0.01 and rest == 0,
		"主矛在手 / anchors 空 / 延时队列空 / 冻结放开 / 特效根收了 / FORM 位清了 %s；time_scale %.2f；场景里这枚传承的常驻节点 %d 个 %s" % [str(clean), ts, rest, str(found)])
	await s.call("snap", "lz48_x3_5")
	# 再吃一次、等过了原定的 2.5 秒：上一次排的延时不许再触发
	var gen1 := int(kit.get("_gen"))
	if not await _fresh(false):
		return
	await _sleep(2.7)
	var fired_late := int(box["b"]) + int(box["c"])
	_a("结束后-after", fired_late == 0 and gen1 > gen0, "结束 → 再吃 → 又过 2.7 秒：上一次排的 after(2.5) 两个回调触发 %d 次（应 0），_gen %d → %d → %d" % [fired_late, gen0, gen1, int(kit.get("_gen"))])
	player.fruit.call("end", "reset")
	await s.call("wait", 0.6)


# ---------------------------------------------------------------- 十二、remote_fx

func _group_n(g: String) -> int:
	var n := 0
	for x: Node in s.get_tree().get_nodes_in_group(g):
		if not x.is_queued_for_deletion():
			n += 1
	return n


func _t_remote() -> void:
	var ks: GDScript = load(KIT_PATH)
	var base: Vector3 = player.global_position + _fwd() * 12.0
	base.y = float(HeroFx.floor_y(player, base))
	var n := 0
	for off in IDS.FX_N:
		for a in 2:
			for sub in 2:
				var pos := base + _side() * (float(off % 6) * 3.0 - 7.5) + _fwd() * float(int(off / 6.0)) * 3.0
				ks.call("remote_fx", IDS.FX0 + off, pos, Vector3(0.0, 0.0, 1.0) * 4.0 + Vector3.UP * (2.4 if off == IDS.FX_ROD else 0.0), IDS.roll(sub, 30, a == 1), Color.WHITE)
				n += 1
		await _frames(1)
	ks.call("remote_fx", IDS.FX0 - 1, base, Vector3.UP, 0.0, Color.WHITE)          # 号段外：不理
	ks.call("remote_fx", IDS.FX0 + IDS.FX_N, base, Vector3.UP, 0.0, Color.WHITE)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_STICK, base, Vector3.DOWN, 99999.0, Color.WHITE)      # 乱 roll：clamp
	await s.call("snap", "lz48_x3_6")
	_a("remote_fx", true, "%d 个号 × 平时 / 觉醒 × 两个子类型 = 调了 %d 次 + 号段外两次 + 乱 roll 一次（有没有报错看 _err.txt）" % [IDS.FX_N, n])
	# 远端常驻物件：主矛（kit 画）+ 雷桩（lz_anchor 画），EAT_END 时收掉
	var p1 := base + _side() * 12.0
	ks.call("remote_fx", IDS.FX0 + IDS.FX_STICK, p1, Vector3(0.3, -1.0, 0.0), IDS.roll(IDS.STICK_GROUND, 0, false), Color.WHITE)
	ks.call("remote_fx", IDS.FX0 + IDS.FX_ROD, p1 + _fwd() * 4.0, Vector3.UP * 2.4, IDS.roll(IDS.ROD_UP, 60, false), Color.WHITE)
	await _frames(2)
	var sp_n := _group_n(IDS.REMOTE_SPEAR_GROUP)
	var rod_n := _group_n(IDS.REMOTE_ROD_GROUP)
	var has_vis := IDS.scr("spear") != null and IDS.scr("rod") != null
	ks.call("remote_fx", IDS.FX0 + IDS.FX_EAT, p1, Vector3.UP, IDS.roll(IDS.EAT_END, 0, false), Color.WHITE)
	await s.call("wait", 2.0)
	var sp_left := _group_n(IDS.REMOTE_SPEAR_GROUP)
	var rod_left := _group_n(IDS.REMOTE_ROD_GROUP)
	_a("远端清场", (sp_n >= 1 and rod_n >= 1 or not has_vis) and sp_left == 0 and rod_left == 0,
		"STICK / ROD 之后远端的主矛 %d 把、雷桩 %d 根（画面脚本能用 %s）；EAT_END 两秒后剩 %d / %d" % [sp_n, rod_n, str(has_vis), sp_left, rod_left])
	await s.call("wait", 6.0)
	var found := {}
	_scan(s.get_tree().root, found)
	var rest := _persist(found)
	var tr := _transient(found)
	_a("收尾-无残留", rest == 0, "全部做完 8 秒后：这枚传承的常驻节点 %d 个；一次性特效还剩 %d 个%s %s" % [rest, tr, "（WARN：有特效 8 秒还没收，找画面的人看）" if tr > 0 else "", str(found)])

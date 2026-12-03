extends RefCounted
## 上古传承「熔岩崩拳」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=rb38_e,rb38_z,rb38_q,rb38_r,rb38_aw,rb38_end（加项 rb38_chain,rb38_pool,rb38_net,rb38_fly,rb38_look）
## 试剑台、面前三个木桩（tsb_show 摆的：中间那根正前方，两边各偏 3.4 米、远 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_rb38_*.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的常量 × 熟练倍率 dk（满级）。
## 熔池会一直烫站在里面的木桩（每 0.5 秒 0.08）：伤害断言一律是下限。招式改了就跟着改断言，别删断言。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/rongyan_bengquan/kit_rongyan_bengquan.gd")
const Look := preload("res://scripts/inherit/rongyan_bengquan/look_rongyan_bengquan.gd")
const RbVolcano := preload("res://scripts/inherit/rongyan_bengquan/rb_volcano.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "rongyan_bengquan"
const ST_ATTACK := 2
const TAGS := ["rb38_e", "rb38_z", "rb38_q", "rb38_r", "rb38_aw", "rb38_end", "rb38_chain", "rb38_pool", "rb38_net", "rb38_fly", "rb38_look", "rb38_strip"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u(i: int) -> float:
	var d := _d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _st(k: String, dv: Variant = 0) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, dv)


func _fwd() -> Vector3:
	return player.get("cam").call("flat_forward")


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("rb38_strip"):
		await _strip()
	if only.has("rb38_look"):
		await _look()
	if only.has("rb38_e"):
		await _e()
	if only.has("rb38_z"):
		await _z()
	if only.has("rb38_q"):
		await _q()
	if only.has("rb38_r"):
		await _r()
	if only.has("rb38_chain"):
		await _chain()
	if only.has("rb38_pool"):
		await _pool()
	if only.has("rb38_fly"):
		await _fly()
	if only.has("rb38_aw"):
		await _aw()
	if only.has("rb38_net"):
		await _net()
	if only.has("rb38_end"):
		await _finisher()
	_say("rb38 总 %s" % ("PASS" if all_ok else "FAIL"))


## 测试存档里把这枚摆成 Lv lv、觉醒 aw，设成本命
func _equip(lv: int, aw: int) -> void:
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = clampi(lv, 1, InhDefs.MAX_LV)
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	InhStore.data()["bound"] = ID
	InhStore.data()["eq"] = ID
	fr.call("equipped_id", true)
	fr.call("refresh", ID)
	await s.call("wait", 0.2)


## 保证在本传承中（aw = 觉醒中）、木桩 / 冷却复位、熔池 / 排着的东西清掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	if kit == null or str(kit.name) != "RongyanBengquanKit":
		_say("rb38 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		return false
	s.call("_reset")
	s.call("_keep_fruit_t")
	kit.call("_clear_all", true)
	(kit.get("stat") as Dictionary).clear()
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	s.call("_park", dist)
	if aw:
		player.get("air").set("awake_t", maxf(float(player.get("air").get("awake_t")), 8.0))
	await s.call("wait", 0.4)
	return true


func _wait_move_done(limit := 4.0) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) == ST_ATTACK and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


## 等 stat[k] ≥ want（最多 limit 秒）
func _wait_stat(k: String, want: int, limit: float) -> void:
	var t0 := Time.get_ticks_msec()
	while int(_st(k, 0)) < want and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, float(kit.call("floor_y", p)), p.z)


# ---------- rb38_e：巨拳命中 / 冷却 / 落点留池 / 灼烧 / 没目标也留池 ----------

func _e() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	var u0 := _u(1)
	kit.call("press", 0)
	var cd := float((kit.get("cds") as Array)[0])
	await _wait_stat("fist", 1, 1.5)      # 等巨拳真的扔出去再连拍（隐藏窗口慢时按时间掐会拍早）
	await _snaps("rb38_e", 6, 0.04)
	await _wait_stat("fist_hits", 1, 1.5)
	var got := _u(1) - u0
	var hits := int(_st("fist_hits"))
	var pc: Variant = _st("last_fist_pool", null)
	var pool_d := _flat_d(pc as Vector3, _d(1).global_position) if pc is Vector3 else 99.0
	_say("rb38 E 熔岩崩拳 %s：9 米外木桩 %.2f 单位（应 ≥ %.2f）· 命中 %d · 冷却 %.1f（应 7）· 落点熔池离木桩 %.1f 米（应 ≤ 3.5）· 熔池 %d 滩" % [
		_pf(got >= Kit.E_U * dk * 0.95 and hits >= 1 and absf(cd - 7.0) < 0.05 and pool_d <= 3.5 and int(kit.call("pools_n")) >= 1),
		got, Kit.E_U * dk * 0.95, hits, cd, pool_d, int(kit.call("pools_n"))])
	# 灼烧：木桩站在池里，1.6 秒里至少烫 2 跳（chip）
	var b0 := _u(1)
	var n0 := int(_st("burn"))
	await s.call("wait", 1.6)
	var burn := _u(1) - b0
	var ticks := int(_st("burn")) - n0
	_say("rb38 E 灼烧 %s：池里的木桩 1.6 秒又掉 %.2f 单位（应 ≥ %.2f）· %d 跳（应 ≥ 2）" % [
		_pf(burn >= 2.0 * Kit.BURN_U * dk * 0.9 and ticks >= 2), burn, 2.0 * Kit.BURN_U * dk * 0.9, ticks])
	await _wait_move_done()
	# 没目标：木桩挪到 80 米外、不锁人 —— 巨拳往前下扎，落在 14 ~ 27 米处，也留池
	if not await _prep(9.0):
		return
	for i in 3:
		_d(i).position = _d(i).home + _fwd() * 80.0
	player.get("air").set("target", null)
	await s.call("wait", 0.2)
	var p0: Vector3 = player.get("global_position")
	kit.call("press", 0)
	await _wait_stat("boom", 1, 2.0)
	var pc2: Variant = _st("last_fist_pool", null)
	var far := _flat_d(pc2 as Vector3, p0) if pc2 is Vector3 else -1.0
	_say("rb38 E 扔空 %s：巨拳落地炸开 %d 次 · 落点离人 %.1f 米（应 12 ~ 27.5）· 留池 %s" % [
		_pf(int(_st("boom")) >= 1 and far >= 12.0 and far <= 27.5), int(_st("boom")), far, str(pc2 is Vector3)])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_z：地裂挑空 / 熔脉 / 犁沟 / 飞高了躲得开 ----------

func _z() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var u0 := [_u(0), _u(1), _u(2)]
	kit.call("press", 1)
	var cd := float((kit.get("cds") as Array)[1])
	await s.call("wait", 0.3)
	await _snaps("rb38_z", 7, 0.05)
	await _wait_stat("crack_hits", 1, 1.5)
	await s.call("wait", 0.5)
	var got := _u(1) - float(u0[1])
	var side := maxf(_u(0) - float(u0[0]), _u(2) - float(u0[2]))
	var L := float(_st("last_strip_len", 0.0))
	_say("rb38 Z 地脉崩 %s：线上木桩 %.2f 单位（应 ≥ %.2f）· 挑空 %d · 两侧 3.4 米外的木桩 %.2f（只有熔脉没到的烫，应 < 0.3）· 熔脉 %.1f 米（应 ≥ 16）· 犁沟 %d 段（应 ≥ 5）· 冷却 %.1f（应 10）" % [
		_pf(got >= Kit.Z_U * dk * 0.95 and int(_st("launch_up")) >= 1 and side < 0.3 and L >= 16.0 and int(_st("trench")) >= 5 and absf(cd - 10.0) < 0.05),
		got, Kit.Z_U * dk * 0.95, int(_st("launch_up")), side, L, int(_st("trench")), cd])
	await _wait_move_done()
	# 飞高了躲得开：木桩抬到离地 5 米
	if not await _prep(6.0):
		return
	_d(1).position = _d(1).home + Vector3.UP * 5.0
	await s.call("wait", 0.2)
	var a0 := _u(1)
	kit.call("press", 1)
	await s.call("wait", 1.3)
	var air_got := _u(1) - a0
	_d(1).position = _d(1).home
	_say("rb38 Z 飞高躲 %s：离地 5 米的木桩掉 %.2f（应 0）· 地裂打中 %d" % [_pf(air_got < 0.01 and int(_st("crack_hits")) == 0), air_got, int(_st("crack_hits"))])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_q：钻地（无敌 / 藏身 / 形态位）→ 预警 → 上勾；熔池网（从池里冒出走得更远、更疼）----------

func _q() -> void:
	if not await _prep(12.0):
		return
	var dk := _dk()
	var u0 := _u(1)
	var p0: Vector3 = player.get("global_position")
	kit.call("press", 2)
	await _wait_stat("dive", 1, 1.5)      # 等真的钻下去（隐藏窗口慢的时候按时间掐会掐早）
	await s.get_tree().process_frame
	await s.get_tree().process_frame
	var air: Node = player.get("air")
	var hero: Node3D = player.get("hero")
	var hidden := not hero.visible
	var ifr := float(air.get("_iframe")) > 0.0
	var form := (int(kit.call("net_bits")) & Kit.FORM_BIT) != 0
	var nob := bool(kit.call("blink_locked"))
	await _snaps("rb38_q", 6, 0.06)
	await _wait_stat("rise_hit_n", 1, 1.5)
	await s.call("wait", 0.15)
	var got := _u(1) - u0
	var p1: Vector3 = player.get("global_position")
	var gap := _flat_d(p1, _d(1).global_position)
	var warn_t := float(_st("dive_warn_t", -1.0))
	var hit_t := float(_st("dive_hit_t", -1.0))
	var lead := hit_t - warn_t
	_say("rb38 Q 熔遁 %s：钻地中 藏身 %s · 无敌 %s · 形态位 %s · 禁闪现 %s · 走了 %.1f 米（没熔池，应 ≤ 14.2）· 冒出离木桩 %.1f 米（应 ≤ 4）· 预警领先 %.2f 秒（应 ≥ 0.25）· 上勾 %.2f 单位（应 ≥ %.2f）· 出来后现身 %s · 出口留池 %d" % [
		_pf(hidden and ifr and form and nob and _flat_d(p0, p1) <= 14.2 and gap <= 4.0 and lead >= 0.25 and got >= Kit.Q_U * dk * 0.95 and hero.visible and int(kit.call("pools_n")) >= 2),
		str(hidden), str(ifr), str(form), str(nob), _flat_d(p0, p1), gap, lead, got, Kit.Q_U * dk * 0.95, str(hero.visible), int(kit.call("pools_n"))])
	await _wait_move_done()
	# 熔池网：木桩旁边一滩池、人站在 25 米外自己的池里 —— 从木桩旁那滩冒出来（走 ≥ 20 米），从池里冒 = 0.9
	if not await _prep(25.0):
		return
	var dpos := _ground(_d(1).global_position)
	kit.call("spawn_pool", dpos + _fwd().cross(Vector3.UP).normalized() * 1.5, 3.0, 6.0, false)
	kit.call("spawn_pool", _ground(player.get("global_position")), 2.5, 6.0, false)
	await s.call("wait", 0.2)
	var v0 := _u(1)
	var q0: Vector3 = player.get("global_position")
	kit.call("press", 2)
	await s.call("wait", 0.3)
	await _snaps("rb38_qnet", 5, 0.06)
	await _wait_stat("rise_hit_n", 1, 1.5)
	await s.call("wait", 0.15)
	var got2 := _u(1) - v0
	var dist := float(_st("dive_dist", 0.0))
	_say("rb38 Q 熔池网 %s：从池里冒出 %s · 钻了 %.1f 米（应 ≥ 20）· 上勾 %.2f 单位（应 ≥ %.2f）· 人离起点 %.1f 米" % [
		_pf(bool(_st("dive_from_pool", false)) and dist >= 20.0 and got2 >= Kit.Q_U_POOL * dk * 0.95), str(_st("dive_from_pool", false)), dist, got2,
		Kit.Q_U_POOL * dk * 0.95, _flat_d(q0, player.get("global_position"))])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_r：熔池冒泡预警 → 接连喷发（池里的木桩 0.8）；没池的木桩不挨；身周 5 米一圈 ----------

func _r() -> void:
	if not await _prep(12.0):
		return
	var dk := _dk()
	kit.call("spawn_pool", _ground(_d(0).global_position), 2.5, 6.0, false)
	kit.call("spawn_pool", _ground(_d(2).global_position), 2.5, 6.0, false)
	await s.call("wait", 0.1)
	var u0 := [_u(0), _u(1), _u(2)]
	kit.call("press", 3)
	var cd := float((kit.get("cds") as Array)[3])
	await s.call("wait", 0.45)
	await _snaps("rb38_r", 8, 0.07)
	await _wait_stat("geyser_hits", 2, 2.0)
	await s.call("wait", 0.3)
	var g0 := _u(0) - float(u0[0])
	var g2 := _u(2) - float(u0[2])
	var g1 := _u(1) - float(u0[1])
	var lead := float(_st("first_geyser_t", -1.0)) - float(_st("erupt_t0", 0.0))
	var want := Kit.R_GEY_U * dk * 0.95
	_say("rb38 R 火山崩 %s：池里的两根木桩 %.2f / %.2f 单位（应各 ≥ %.2f）· 没池、12 米外的木桩 %.2f（应 0）· 冒泡领先 %.2f 秒（应 ≥ 0.3）· 喷了 %d 柱 · 熔池用掉剩 %d（应 0）· 冷却 %.1f（应 16）" % [
		_pf(g0 >= want and g2 >= want and g1 < 0.01 and lead >= 0.3 and int(kit.call("pools_n")) == 0 and absf(cd - 16.0) < 0.05), g0, g2, want, g1, lead,
		int(_st("geysers")), int(kit.call("pools_n")), cd])
	await _wait_move_done()
	# 身周一圈：3 米外、没布池
	if not await _prep(3.0):
		return
	var r0 := _u(1)
	kit.call("press", 3)
	await s.call("wait", 0.9)
	var ring := _u(1) - r0
	_say("rb38 R 身周一圈 %s：3 米外木桩 %.2f 单位（应 ≥ %.2f）· 圈里打中 %d · 没熔池时喷泉 %d（应 0）" % [
		_pf(ring >= Kit.R_RING_U * dk * 0.95 and int(_st("ring_hits", 0)) >= 1 and int(_st("geysers")) == 0), ring, Kit.R_RING_U * dk * 0.95,
		int(_st("ring_hits", 0)), int(_st("geysers"))])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_chain：E 砸中留池 → R 把那滩池喷了 ----------

func _chain() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	var u0 := _u(1)
	kit.call("press", 0)
	await _wait_stat("fist_hits", 1, 1.5)
	await _wait_move_done()
	await s.call("wait", 0.1)
	kit.call("press", 3)
	await s.call("wait", 0.5)
	await _snaps("rb38_chain", 6, 0.07)
	await _wait_stat("geyser_hits", 1, 2.0)
	await s.call("wait", 0.2)
	var got := _u(1) - u0
	var want := (Kit.E_U + Kit.R_GEY_U) * dk * 0.95
	_say("rb38 串联 E → R %s：木桩合计 %.2f 单位（应 ≥ %.2f = 巨拳 + 喷泉）· 喷泉打中 %d" % [_pf(got >= want and int(_st("geyser_hits")) >= 1), got, want, int(_st("geyser_hits"))])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_pool：熔躯（站池里减伤 / 减击退）、熔池上限、寿命 ----------

func _pool() -> void:
	if not await _prep(6.0):
		return
	kit.call("spawn_pool", _ground(player.get("global_position")), 3.0, 6.0, false)
	await s.call("wait", 0.1)
	var in_pool := bool(kit.call("self_in_pool"))
	var r1: Dictionary = kit.call("hurt_hook", null, {"dmg": 100.0, "kb": 10.0})
	var one: Dictionary = r1.get("info", {})
	var cut := absf(float(one.get("dmg", 0.0)) - 100.0 * Kit.SELF_TAKE) < 0.01 and absf(float(one.get("kb", 0.0)) - 10.0 * Kit.SELF_KB) < 0.01
	kit.call("_clear_all", true)
	await s.call("wait", 0.05)
	var r2: Dictionary = kit.call("hurt_hook", null, {"dmg": 100.0, "kb": 10.0})
	_say("rb38 熔躯 %s：站在自己池里 %s · 伤害 100 → %.0f、击退 10 → %.1f · 出了池照常 %s" % [
		_pf(in_pool and cut and r2.is_empty()), str(in_pool), float(one.get("dmg", -1.0)), float(one.get("kb", -1.0)), str(r2.is_empty())])
	# 上限 8 滩（多了顶掉最老的）、到寿命自己没
	var c: Vector3 = _ground(player.get("global_position"))
	var side := _fwd().cross(Vector3.UP).normalized()
	for i in 10:
		kit.call("spawn_pool", c + side * (float(i) - 4.5) * 7.0 + _fwd() * 30.0, 2.0, 6.0, false)
	var capped := int(kit.call("pools_n"))
	await s.call("wait", 0.3)
	await s.call("snap", "rb38_pool_cap")
	for p: Dictionary in (kit.call("pool_list") as Array):
		p["t"] = float(p["life"]) - 0.2
	await s.call("wait", 0.4)
	var left := int(kit.call("pools_n"))
	_say("rb38 熔池 %s：一口气放 10 滩剩 %d（上限 8）· 到寿命后剩 %d（应 0）" % [_pf(capped == Kit.POOL_MAX and left == 0), capped, left])
	s.call("flush")


# ---------- rb38_aw：觉醒 E 熔岩流星 / 觉醒 Z 熔河决 / 觉醒 Q 地涌巨拳 ----------

func _aw() -> void:
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var u0 := _u(1)
	kit.call("press", 0)
	await s.call("wait", 0.3)
	await _snaps("rb38_ae", 8, 0.12)
	await _wait_stat("meteor", Kit.AE_N, 2.5)
	await s.call("wait", 0.1)
	var got := _u(1) - u0
	_say("rb38 觉醒 E 熔岩流星 %s：落了 %d 颗（应 6）· 打中木桩 %d 下（应 ≥ 3）· 木桩 %.2f 单位（应 ≥ %.2f）· 留池 %d 次（应 ≥ 3）" % [
		_pf(int(_st("meteor")) >= Kit.AE_N and int(_st("meteor_hits")) >= 3 and got >= 3.0 * Kit.AE_U * dk * 0.95 and int(_st("pools_made")) >= 3),
		int(_st("meteor")), int(_st("meteor_hits")), got, 3.0 * Kit.AE_U * dk * 0.95, int(_st("pools_made"))])
	await _wait_move_done()
	if not await _prep(6.0, true):
		return
	var z0 := _u(1)
	kit.call("press", 1)
	await s.call("wait", 0.3)
	await _snaps("rb38_az", 8, 0.06)
	await _wait_stat("river_hits", 1, 1.5)
	await s.call("wait", 0.2)
	var zg := _u(1) - z0
	_say("rb38 觉醒 Z 熔河决 %s：浪头 %.2f 单位（应 ≥ %.2f）· 河宽 %.1f（应 4）· 河长 %.1f（应 ≥ 24）" % [
		_pf(zg >= Kit.AZ_U * dk * 0.95 and absf(float(_st("last_strip_w", 0.0)) - Kit.AZ_W) < 0.01 and float(_st("last_strip_len", 0.0)) >= 24.0),
		zg, Kit.AZ_U * dk * 0.95, float(_st("last_strip_w", 0.0)), float(_st("last_strip_len", 0.0))])
	await _wait_move_done()
	if not await _prep(20.0, true):
		return
	var q0 := _u(1)
	kit.call("press", 2)
	await s.call("wait", 0.3)
	await _snaps("rb38_aq", 7, 0.06)
	await _wait_stat("rise_hit_n", 1, 1.5)
	await s.call("wait", 0.15)
	var qg := _u(1) - q0
	_say("rb38 觉醒 Q 地涌巨拳 %s：钻了 %.1f 米（没池，应 ≥ 17）· 巨拳 %.2f 单位（应 ≥ %.2f）" % [
		_pf(float(_st("dive_dist", 0.0)) >= 17.0 and qg >= Kit.AQ_U * dk * 0.95), float(_st("dive_dist", 0.0)), qg, Kit.AQ_U * dk * 0.95])
	await _wait_move_done()
	s.call("flush")


# ---------- rb38_end：火山降世 —— 预警期不伤人、喷发 3.1、放完传承收掉、火山节点清掉 ----------

func _finisher() -> void:
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var u0 := _u(1)
	kit.call("press", 3)
	await s.call("wait", 0.5)
	await _snaps("rb38_end", 6, 0.15)
	var early := _u(1) - u0      # 预警还没完（判定后约 0.6 秒）：不该掉血
	var fr: Node = player.get("fruit")
	var t := 0.0
	var max_dmg := 0.0
	while t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
		max_dmg = maxf(max_dmg, _u(1) - u0)
		if t > 0.6 and t < 2.4:
			await s.call("snap", "rb38_end_b%d" % int(t * 10.0))
		if not bool(fr.get("active")):
			break
	var lead := float(_st("volc_hit_t", -1.0)) - float(_st("volc_t0", 0.0))
	var vcam := float(_st("vcam_max", 0.0))
	await s.call("wait", 4.0)
	var left := 0
	for n: Node in Vfx.root.get_children():
		if n.get_script() == RbVolcano:
			left += 1
	s.call("flush")
	_say("rb38 终结 火山降世 %s：预警期木桩掉 %.2f（应 0）· 预警 %.2f 秒后喷发（应 ≥ 1.5）· 木桩 %.2f 单位（应 ≥ %.2f）· 镜头后拉 %.2f · %.1f 秒后传承收掉 %s · 4 秒后火山节点剩 %d（应 0）" % [
		_pf(early < 0.01 and lead >= 1.5 and max_dmg >= Kit.AR_U * dk * 0.95 and not bool(fr.get("active")) and left == 0 and vcam > 0.3),
		early, lead, max_dmg, Kit.AR_U * dk * 0.95, vcam, t, str(not bool(fr.get("active"))), left])


# ---------- rb38_net：远端画面每个号放一遍 + 木偶挂外形 / 形态位藏身，8.5 秒后节点清零 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var ks: GDScript = load("res://scripts/inherit/rongyan_bengquan/kit_rongyan_bengquan.gd")
	var cm: Dictionary = ks.get_script_constant_map()
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f := _fwd()
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var g := _ground(c)
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = g + f * 4.0 + side * 5.0
	Look.attach_half(vh, false)
	await s.call("wait", 0.6)
	var body_ok := vh.get_node_or_null("RbBody") != null
	Look.set_form(vh, true, false)
	var hid := not vh.visible
	Look.set_form(vh, false, false)
	var back := vh.visible
	var seq: Array = [
		[0.0, "FX_EAT", c - side * 3.5, Vector3.UP, 0.0],
		[0.2, "FX_POOL", g - side * 4.0, Vector3(3.0, 5.0, 0.0), 0.0],
		[0.2, "FX_STRIP", g + side * 4.0 - f * 6.0, f * 14.0, 24.0 + 500.0],
		[0.3, "FX_FIST", c - f * 7.0, f * 20.0, 0.0],
		[0.25, "FX_BOOM", c - f * 1.5, f, 0.0],
		[0.3, "FX_CRACK", g - f * 6.0 - side * 2.0, f * 14.0, 2.4],
		[0.4, "FX_DIVE", g - f * 4.0, f * 6.0, 0.0],
		[0.15, "FX_WARN", g + f * 2.0, Vector3.UP, 2.8],
		[0.3, "FX_RISE", g + f * 2.0, Vector3.UP, 2.8],
		[0.4, "FX_SLAM", g - side * 3.0, Vector3.UP, 0.0],
		[0.2, "FX_BOIL", g - side * 4.0, Vector3(3.0, 0.0, 0.0), 0.0],
		[0.35, "FX_GEYSER", g - side * 4.0, Vector3(3.0, 0.0, 0.0), 0.0],
		[0.3, "FX_METEOR", g + side * 2.0, Vector3.UP * 20.0 - f * 6.0, 1000.0],
		[0.6, "FX_RISE", g - f * 2.0, Vector3.UP, 1004.0],
		[0.4, "FX_RIVER", g - f * 8.0 + side * 6.0, f * 20.0, 4.0 + 1000.0],
		[0.5, "FX_AWK", c + side * 3.0, Vector3.UP, 1000.0],
		[0.3, "FX_VOLC", g + f * 14.0, Vector3.UP, 1000.0],
		[0.3, "FX_END", c - side * 3.5, Vector3.UP, 0.0],
	]
	var shot := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(cm[str(e[1])]), e[2], e[3], float(e[4]), Color.WHITE)
		if str(e[1]) in ["FX_POOL", "FX_BOOM", "FX_CRACK", "FX_RISE", "FX_GEYSER", "FX_RIVER", "FX_VOLC"]:
			await s.call("wait", 0.08)
			await s.call("snap", "rb38_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 1.2)
	await s.call("snap", "rb38_net_volc")
	Look.detach_half(vh, 0.3)
	await s.call("wait", 8.5)
	var left := 0
	var names := {}
	for n: Node in Vfx.root.get_children():
		var sc: Variant = n.get_script()
		if sc is Script and str((sc as Script).resource_path).contains("rongyan_bengquan"):
			left += 1
			names[str((sc as Script).resource_path).get_file()] = true
	var gone := vh.get_node_or_null("RbBody") == null and vh.get_node_or_null("RbBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("rb38 net %s：木偶外形 %s · 形态位藏身 %s / 现身 %s · 远端画面 %d 种放完 · 8.5 秒后剩下的节点 %d（应 0）%s · 外形摘干净 %s" % [
		_pf(body_ok and hid and back and left == 0 and gone), str(body_ok), str(hid), str(back), seq.size(), left, str(names.keys()), str(gone)])


# ---------- rb38_fly：空地上往远处扔巨拳，拍飞行段 ----------

func _fly() -> void:
	if not await _prep(30.0):
		return
	for i in 3:
		_d(i).position = _d(i).home + _fwd() * 60.0
	player.get("air").set("target", null)
	await s.call("wait", 0.3)
	kit.call("press", 0)
	await _wait_stat("fist", 1, 1.5)
	await _snaps("rb38_fly", 10, 0.04)
	await _wait_move_done()
	await s.call("wait", 0.6)
	s.call("flush")
	_say("rb38 fly 拍完（只看图）：落地炸开 %d · 帧率 %.0f" % [int(_st("boom")), Engine.get_frames_per_second()])


# ---------- rb38_look：平时外形（拳甲件数、脚印、描边），斜着拍一张走动的 ----------

func _look() -> void:
	if not await _prep(8.0):
		return
	var hero: Node3D = player.get("hero")
	var body: Node = hero.get_node_or_null("RbBody")
	var parts := int(body.call("parts_n")) if body != null else 0
	# 走几步：往侧面平移（脚印）
	var side := _fwd().cross(Vector3.UP).normalized()
	var p0: Vector3 = player.get("global_position")
	var feet := 0
	for k in 40:
		player.set("global_position", p0 + side * 0.12 * float(k))
		await s.get_tree().process_frame
		if body != null:
			feet = maxi(feet, int(body.call("feet_live")))
	await s.call("snap", "rb38_look_walk")
	await s.call("snap", "rb38_look_idle")
	await s.call("wait", 0.2)
	await s.call("snap", "rb38_look_idle2")
	s.call("flush")
	_say("rb38 外形 %s：拳甲件数 %d（应 4）· 走动留下的熔岩脚印 %d（应 ≥ 2）" % [_pf(parts == 4 and feet >= 2), parts, feet])


# ---------- rb38_strip：熔脉 / 熔池摆在眼前拍一张（看长条画没画出来）----------

func _strip() -> void:
	if not await _prep(14.0):
		return
	var f := _fwd()
	var side := f.cross(Vector3.UP).normalized()
	var c: Vector3 = _ground(player.get("global_position"))
	var a := c + f * 4.0 - side * 3.0
	var b := a + f * 14.0
	a.y = float(kit.call("floor_y", a))
	b.y = float(kit.call("floor_y", b))
	var sd: Dictionary = kit.call("spawn_strip", a, b, 2.4, 5.0, false, 0.4)
	kit.call("spawn_pool", c + f * 8.0 + side * 3.5, 2.5, 6.0, false)
	await s.call("wait", 0.8)
	await s.call("snap", "rb38_strip")
	var n: Variant = (sd.get("node") as WeakRef).get_ref() if sd.get("node") is WeakRef else null
	var info := "节点 null"
	if n != null:
		var mi: MeshInstance3D = (n as Node).get("_mi")
		var m: ShaderMaterial = (n as Node).get("_mat")
		info = "mi %s 可见 %s xf %s · reveal %s age %s alpha %s size %s shape %s" % [str(mi != null), str(mi.is_visible_in_tree() if mi != null else false),
			str(mi.global_transform if mi != null else Transform3D()), str(m.get_shader_parameter("reveal")), str(m.get_shader_parameter("age")),
			str(m.get_shader_parameter("alpha")), str(m.get_shader_parameter("size_m")), str(m.get_shader_parameter("shape"))]
	s.call("flush")
	_say("rb38 strip 调试：a %s b %s · %s" % [str(a), str(b), info])

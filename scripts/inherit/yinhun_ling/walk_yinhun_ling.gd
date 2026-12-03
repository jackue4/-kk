extends RefCounted
## 上古传承「引魂铃」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=yl5_look,yl5_e,yl5_z,yl5_q,yl5_r,yl5_aw,yl5_end,yl5_combo,yl5_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间一根，两侧各一根靠后 1.5 米、左右 3.4 米；地上的木桩 kind 0）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_yl5_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak（ak = air._base / hero_base，平时 ≈ 1）。
## 断言量的是机制本身：声浪按波前延时到、锥外不中；索的射程 / 拽人 / 躲开 = 打空收索；钟的预警 / 两响 / 走出钟只吃落地；
## R 按印数、印清零、离魂拽人；觉醒三招；终结收掉传承；E → Z → Q → R 实战串；远端画面不报错、节点收干净。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/yinhun_ling/kit_yinhun_ling.gd")
const Def := preload("res://scripts/inherit/yinhun_ling/def_yinhun_ling.gd")
const Combat := preload("res://scripts/combat.gd")
const YlFx := preload("res://scripts/inherit/yinhun_ling/yl_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "yinhun_ling"
const TAGS := ["yl5_look", "yl5_e", "yl5_z", "yl5_q", "yl5_r", "yl5_aw", "yl5_end", "yl5_combo", "yl5_net"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _h0: Array = []
var npass := 0
var nfail := 0


## 等 sec 秒「战斗时间」（12-02 晚）：招式的前摇 / 延时判定走战斗时钟（Combat.cdt：每帧最多推 1/30 秒）。
## 显卡被并行的测试占着、帧率掉到十几帧时，墙上时钟等 1 秒战斗里才过 0.5 秒 —— 照墙上时钟等会量早（钟还没落就去看血）。
## 兜底：最多等 sec × 8 + 2 秒墙上时间
func _cw(sec: float) -> void:
	var t := 0.0
	var until := Time.get_ticks_msec() + int(sec * 8000.0) + 2000
	while t < sec and Time.get_ticks_msec() < until:
		await s.get_tree().process_frame
		t += Combat.cdt(s.get_process_delta_time())


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if ok:
		npass += 1
	else:
		nfail += 1
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _hb() -> float:
	return float(player.call("hero_base"))


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _ak() -> float:
	return float(player.get("air").call("_base")) / _hb()


func _near(v: float, want: float, tol := 0.15) -> bool:
	return absf(v - want) <= maxf(want * tol, 0.03)


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


## 第 i 根木桩从 _base_hp 起掉了几个单位
func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _marks(i: int) -> int:
	return int(kit.call("_mark_n", _d(i)))


func _pdist(i: int) -> float:
	var p: Vector3 = player.call("center")
	var a := Proj.aim_of(_d(i))
	return Vector2(a.x - p.x, a.z - p.z).length()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("yl5_look"):
		await _look()
	if only.has("yl5_e"):
		await _e()
	if only.has("yl5_z"):
		await _z()
	if only.has("yl5_q"):
		await _q()
	if only.has("yl5_r"):
		await _r()
	if only.has("yl5_combo"):
		await _combo()
	if only.has("yl5_aw"):
		await _aw()
	if only.has("yl5_end"):
		await _finisher()
	if only.has("yl5_net"):
		await _net()
	_say("yl5 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	await _cw(0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "YinhunLingKit"
	if not ok:
		_say("yl5 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却 / 魂印 / 收索清掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false) -> bool:
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")      # 上一条留下的觉醒收掉（不然按出来的是觉醒版）
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await _cw(0.2)
		kit = player.get("kit")
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		player.get("air").set("awake_t", maxf(float(player.get("air").get("awake_t")), 8.0))
	kit.call("_marks_clear_all")
	kit.set("_miss_t", 0.0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	s.call("_park", dist)
	_align(dist)
	await _cw(0.45)
	_base_hp()
	return true


## 人和镜头摆正到木桩那一排的正前方（12-02 晚）：_park 按「当前镜头朝向」往后退 dist 米摆人 —— 上一条把被锁定的木桩横挪过
## （走出钟 / 锁方向 / 锁落点那几条），锁定镜头跟着转了，下一条人就站偏了（侧面那根反而最近，自动瞄 / 罩钟会挑到它）。
## 这里按三根木桩的原位（两侧那两根靠后 1.5 米）重新算「正前方」
func _align(dist: float) -> void:
	var h0: Vector3 = _d(0).get("home")
	var h1: Vector3 = _d(1).get("home")
	var h2: Vector3 = _d(2).get("home")
	var f := (h0 + h2) * 0.5 - h1
	f.y = 0.0
	if f.length() < 0.3:
		return
	f = f.normalized()
	player.global_position = h1 - f * dist + Vector3(0.0, 0.6, 0.0)
	player.set("velocity", Vector3.ZERO)
	var yaw := atan2(-f.x, -f.z)
	player.call("face_now", yaw)
	player.get("air").set("target", _d(1))
	var cam: Node = player.get("cam")
	var cm: Dictionary = (cam.get_script() as Script).get_script_constant_map()
	cam.call("snap", yaw, float(cm.get("PITCH_DEFAULT", -0.26)), float(cam.get("zoom")))


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await _cw(gap)


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


# ---------- 常驻外形：平时 / 觉醒各拍几张 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await _cw(0.6)
	await _snaps("yl5_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("YlBody")
	var bell := (hero.get("hand_r") as Node3D).get_node_or_null("YlBell") if hero.get("hand_r") != null else null
	var wisps := 0
	if body != null:
		for c: Node in body.get_children():
			if c is MeshInstance3D:
				wisps += 1
	var bp: Vector3 = body.call("bell_pos") if body != null else Vector3.ZERO
	var bell_ok := bell != null and bp.distance_to(player.call("center")) < 2.0
	_say("yl5_look 平时 %s：外形 %s · 手铃 %s（铃口离人 %.2f 米）· 魂火 %d 团（应 3）" % [_pf(body != null and bell_ok and wisps == 3),
			str(body != null), str(bell != null), bp.distance_to(player.call("center")), wisps])
	# 觉醒：冥紫、六团（手机四团）
	await _keep(true)
	await _cw(0.5)
	s.call("_park", 6.0)
	await _cw(0.4)
	await _snaps("yl5_look_aw", 2, 0.25)
	body = hero.get_node_or_null("YlBody")
	var wa := 0
	if body != null:
		for c2: Node in body.get_children():
			if c2 is MeshInstance3D:
				wa += 1
	var want := 4 if Vfx.lite else 6
	_say("yl5_look 觉醒 %s：外形换觉醒 %s · 魂火 %d 团（应 %d）" % [_pf(body != null and bool(body.get("aw")) and wa == want), str(body.get("aw") if body != null else false), wa, want])
	s.call("flush")


# ---------- E 震魂铃：延时到达、锥外不中、0.7、挂 1 枚、冷却 6 ----------

func _e() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	var ak := _ak()
	# 左边那根木桩挪到人的正侧面 6 米（90°，锥外）
	var d0 := _d(0)
	d0.position = player.call("center") - _side() * 6.0 - Vector3.UP * 1.15
	await _cw(0.1)
	_base_hp()
	kit.call("press", 0)
	await _cw(0.36)
	var early := _got(1)
	await _snaps("yl5_e", 4, 0.1)
	await _cw(0.8)
	var g1 := _got(1)
	var g0 := _got(0)
	var g2 := _got(2)
	var cds: Array = kit.get("cds")
	var cd_full := float(kit.call("_cd_full", 0, false))
	var ok := early < 0.01 and _near(g1, Kit.E_U * dk * ak) and g0 < 0.01 and g2 > 0.3 * dk and _marks(1) == 1 and absf(cd_full - 6.0) < 0.01 and float(cds[0]) > 0.5
	_say("yl5_e 震魂铃 %s：0.36 秒时中间木桩 %.2f（声浪还没到，应 0）→ %.2f（应 %.2f）· 侧面 90° 的 %.2f（应 0）· 右前的 %.2f（锥里）· 印 %d（应 1）· 冷却 %.1f / %.1f" % [
			_pf(ok), early, g1, Kit.E_U * dk * ak, g0, g2, _marks(1), float(cds[0]), cd_full])
	s.call("flush")
	# ② 锁方向（12-02 晚）：按下 0.1 秒（还没摇出）中间木桩横闪 8 米 → 声浪照按下时的方向推、它不挨（以前摇出那一下重新瞄，会追着它推）
	if not await _prep(9.0):
		return
	kit.call("press", 0)
	await _cw(0.1)
	_d(1).position += _side() * 8.0
	await _cw(1.0)
	var ok_l := _got(1) < 0.01 and _marks(1) == 0
	_say("yl5_e ② 锁方向 %s：按下 0.1 秒后中间木桩横闪 8 米 → %.2f（应 0）· 印 %d（应 0）" % [_pf(ok_l), _got(1), _marks(1)])
	s.call("flush")


# ---------- Z 引魂索：勾中拽回 / 躲开 = 打空收索 / 2 枚印 22 米 + 勾魂 ----------

func _z() -> void:
	# ① 14 米勾中：0.8、拽近、挂 1 枚
	if not await _prep(14.0):
		return
	var dk := _dk()
	var dist0 := _pdist(1)
	kit.call("press", 1)
	await _cw(0.3)
	await _snaps("yl5_z", 4, 0.08)
	await _cw(0.7)
	var g1 := _got(1)
	var dist1 := _pdist(1)
	# 出手到判定 ≥ 0.4 秒（framework 第十三节：写了「闪现躲」的招）：设计值（def 的 hit + 最短飞行）和这一下量到的都要够
	var mv: Dictionary = (Def.DEF["moves"] as Dictionary)["yl5_z"]
	var hit_t := float(mv["hit"])
	var judge := float(_st("z_judge"))
	var t_ok := absf(hit_t - Kit.Z_HIT) < 0.001 and hit_t + Kit.Z_FLY_MIN >= 0.4 and judge >= 0.4
	var ok1 := _near(g1, Kit.Z_U * dk) and dist0 - dist1 >= 6.0 and _marks(1) == 1 and t_ok
	_say("yl5_z ① 勾中 %s：中间木桩 %.2f（应 %.2f）· 离人 %.1f → %.1f 米（拽近 ≥ 6）· 印 %d · 出手到判定 %.2f 秒（设计最短 %.2f，都应 ≥ 0.4）" % [
			_pf(ok1), g1, Kit.Z_U * dk, dist0, dist1, _marks(1), judge, hit_t + Kit.Z_FLY_MIN])
	s.call("flush")
	# ② 躲开：索飞出去的时候木桩往上闪 6 米 → 打空：0.5 秒收索（attack_locked、移动 ×0.4、技能按不出），冷却照进
	if not await _prep(14.0):
		return
	var miss0 := int(_st("z_miss"))
	var cast0 := int(_st("z_cast"))
	kit.call("press", 1)
	# 等索真的甩出去（出手那一帧），再让木桩往上闪 6 米：索飞到时人已经不在线上
	var tc := Time.get_ticks_msec()
	while int(_st("z_cast")) == cast0 and Time.get_ticks_msec() - tc < 3000:
		await s.get_tree().process_frame
	_d(1).position += Vector3.UP * 6.0
	var t0 := Time.get_ticks_msec()
	var locked := false
	var mk := 1.0
	while Time.get_ticks_msec() - t0 < 2500:
		if bool(kit.call("attack_locked")):
			locked = true
			mk = float(kit.call("move_k"))
			break
		await s.get_tree().process_frame
	await s.call("snap", "yl5_z_miss")
	var e_ok := not bool(kit.call("_cast", 0, false)) if locked else false
	await _cw(0.7)
	var unlocked := not bool(kit.call("attack_locked"))
	var ok2 := locked and absf(mk - Kit.Z_MISS_MOVE) < 0.01 and e_ok and unlocked and _got(1) < 0.01 and int(_st("z_miss")) == miss0 + 1 \
			and float((kit.get("cds") as Array)[1]) > 0.0
	_say("yl5_z ② 躲开 %s：打空 %d 次 · 收索中 %s（移动 ×%.2f、出招被拒 %s）· 0.7 秒后解除 %s · 木桩 %.2f（应 0）· 冷却 %.1f" % [_pf(ok2),
			int(_st("z_miss")) - miss0, str(locked), mk, str(e_ok), str(unlocked), _got(1), float((kit.get("cds") as Array)[1])])
	s.call("flush")
	# ③ 2 枚印：20 米外也勾得到、+0.25
	if not await _prep(20.0):
		return
	kit.call("_mark_add", _d(1), 2)
	await _cw(0.1)
	_base_hp()
	var dist2 := _pdist(1)
	kit.call("press", 1)
	await _cw(0.35)
	await s.call("snap", "yl5_z_mark")
	await _cw(0.8)
	var g3 := _got(1)
	var want3 := (Kit.Z_U + Kit.Z_BONUS) * dk
	var ok3 := _near(g3, want3) and absf(float(_st("z_bonus")) - Kit.Z_BONUS) < 0.01 and dist2 - _pdist(1) >= 8.0 and _marks(1) == 3
	_say("yl5_z ③ 勾魂 %s：%.1f 米外 · 木桩 %.2f（应 %.2f）· 拽到 %.1f 米 · 印 %d（2 + 1 = 3，离魂）" % [_pf(ok3), dist2, g3, want3, _pdist(1), _marks(1)])
	s.call("flush")
	# ④ 锁方向：按下 0.1 秒（还没甩出）木桩就横闪 4 米 → 索照按下时的方向飞、勾空（12-02 晚之前在甩出那一下重新瞄，会追着人勾中）
	if not await _prep(14.0):
		return
	var miss4 := int(_st("z_miss"))
	var f4: Vector3 = player.get("cam").call("flat_forward")
	kit.call("press", 1)
	await _cw(0.1)
	var lock4: Variant = _st("z_lock_dir")
	_d(1).position += _side() * 4.0
	await s.call("snap", "yl5_z_aim")      # 预告线（亮到 0.24 秒甩出）
	await _cw(0.2)
	await s.call("snap", "yl5_z_lock")
	await _cw(0.6)
	var dir_ok := lock4 is Vector3 and Vector3(lock4.x, 0.0, lock4.z).normalized().dot(f4) > 0.97
	var ok4 := dir_ok and _got(1) < 0.01 and int(_st("z_miss")) == miss4 + 1 and float(_st("z_judge")) >= 0.4
	_say("yl5_z ④ 锁方向 %s：按下 0.1 秒后木桩横闪 4 米 → 木桩 %.2f（应 0）· 打空 %d 次 · 锁的方向朝正前 %s · 出手到判定 %.2f 秒" % [
			_pf(ok4), _got(1), int(_st("z_miss")) - miss4, str(dir_ok), float(_st("z_judge"))])
	await _cw(0.3)
	s.call("flush")


# ---------- Q 镇魂钟：预警期不掉血、落在最近的人身上、两响合计 0.9、印 3；走出钟只吃落地 ----------

func _q() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	kit.call("press", 2)
	await _cw(0.5)
	var early := _got(1)
	await s.call("snap", "yl5_q_warn")
	await _cw(0.35)
	await _snaps("yl5_q", 3, 0.12)
	await _cw(0.6)
	await s.call("snap", "yl5_q_toll")
	await _cw(1.3)
	var g1 := _got(1)
	var base: Variant = _st("q_base")
	var on_target := base is Vector3 and Vector2((base as Vector3).x - _d(1).global_position.x, (base as Vector3).z - _d(1).global_position.z).length() < 1.0
	var want := (Kit.Q_LAND_U + Kit.Q_TOLL_U * 2.0) * dk
	var ok1 := early < 0.01 and on_target and _near(g1, want) and _marks(1) == 3
	_say("yl5_q ① 罩满 %s：0.5 秒时 %.2f（预警中，应 0）· 落在中间木桩上 %s · 合计 %.2f（应 %.2f）· 印 %d（应 3）· 落地 / 响 %d / %d" % [_pf(ok1), early,
			str(on_target), g1, want, _marks(1), int(_st("q_land")), int(_st("q_toll"))])
	s.call("flush")
	# ② 落地后走出钟：只吃落地那一下
	if not await _prep(9.0):
		return
	kit.call("press", 2)
	await _cw(1.05)
	var after_land := _got(1)
	_d(1).position += _side() * 9.0
	await _cw(2.0)
	var g2 := _got(1)
	var ok2 := _near(after_land, Kit.Q_LAND_U * dk) and _near(g2, Kit.Q_LAND_U * dk) and _marks(1) == 1
	_say("yl5_q ② 走出钟 %s：落地后 %.2f → 两响过后 %.2f（应都是 %.2f）· 印 %d（应 1）" % [_pf(ok2), after_land, g2, Kit.Q_LAND_U * dk, _marks(1)])
	s.call("flush")
	# ③ 锁落点（12-02 晚）：按下 0.1 秒（预警圈还没出）中间木桩横闪 8 米 → 钟照按下时它站的地方罩、它不挨（以前出手那一下重新挑最近的人）
	if not await _prep(9.0):
		return
	# 两侧木桩挪到 30 米外：14 米内只剩中间这一根（不然人站偏一点，最近的就是侧面那根）
	_d(0).position -= _side() * 30.0
	_d(2).position += _side() * 30.0
	await _cw(0.1)
	var p3: Vector3 = _d(1).global_position
	kit.call("press", 2)
	await _cw(0.1)
	_d(1).position += _side() * 8.0
	await _cw(2.6)
	var base3: Variant = _st("q_base")
	var at_old := base3 is Vector3 and Vector2((base3 as Vector3).x - p3.x, (base3 as Vector3).z - p3.z).length() < 1.0
	var ok3 := at_old and _got(1) < 0.01
	_say("yl5_q ③ 锁落点 %s：钟落在按下时的位置 %s · 闪开的木桩 %.2f（应 0）" % [_pf(ok3), str(at_old), _got(1)])


# ---------- R 摄魂：按印数（3 枚 1.1 / 1 枚 0.6）、印清零、离魂拽近、远处没印的不中 ----------

func _r() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	kit.call("_mark_add", _d(1), 3)
	kit.call("_mark_add", _d(0), 1)
	await _cw(0.3)
	await s.call("snap", "yl5_r_marks")
	_base_hp()
	var dist0 := _pdist(1)
	kit.call("press", 3)
	await _cw(0.15)
	await _snaps("yl5_r", 4, 0.1)
	await _cw(0.8)
	var g1 := _got(1)
	var g0 := _got(0)
	var g2 := _got(2)
	var w1 := (Kit.R_BASE + Kit.R_PER * 3.0) * dk
	var w0 := (Kit.R_BASE + Kit.R_PER * 1.0) * dk
	var ok := _near(g1, w1) and _near(g0, w0) and g2 < 0.01 and _marks(1) == 0 and _marks(0) == 0 and dist0 - _pdist(1) >= 2.0
	_say("yl5_r 摄魂 %s：3 枚的 %.2f（应 %.2f）· 1 枚的 %.2f（应 %.2f）· 没印的远处 %.2f（应 0）· 印清零 %s · 离魂拽近 %.1f → %.1f 米" % [_pf(ok),
			g1, w1, g0, w0, g2, str(_marks(1) == 0 and _marks(0) == 0), dist0, _pdist(1)])
	s.call("flush")


# ---------- E → Z → Q → R 实战串：R 那一下吃满 3 枚 ----------

func _combo() -> void:
	if not await _prep(12.0):
		return
	var dk := _dk()
	kit.call("press", 0)
	await _cw(0.9)
	var m_e := _marks(1)
	kit.call("press", 1)
	await _cw(0.9)
	var m_z := _marks(1)
	await s.call("snap", "yl5_combo_0")
	kit.call("press", 2)
	await _cw(1.4)
	await s.call("snap", "yl5_combo_1")
	await _cw(1.7)
	var m_q := _marks(1)
	_base_hp()
	kit.call("press", 3)
	await _cw(0.42)
	await s.call("snap", "yl5_combo_2")
	await _cw(0.7)
	var gr := _got(1)
	var w := (Kit.R_BASE + Kit.R_PER * 3.0) * dk
	var ok := m_e == 1 and m_z == 2 and m_q == 3 and _near(gr, w) and _marks(1) == 0
	_say("yl5_combo E→Z→Q→R %s：印 E 后 %d · Z 后 %d · Q 后 %d · R 打 %.2f（应 %.2f）· 印清零 %s" % [_pf(ok), m_e, m_z, m_q, gr, w, str(_marks(1) == 0)])
	s.call("flush")


# ---------- 觉醒：三清铃（三道都中 = 印 3、1.2）/ 万魂索（≥2 人、各 2 枚）/ 九幽钟狱（三响 + 炸 1.6）----------

func _aw() -> void:
	# E 三清铃
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("press", 0)
	await _cw(0.3)
	await _snaps("yl5_ae", 4, 0.14)
	await _cw(0.9)
	var ge := _got(1)
	var we := Kit.AE_U * 3.0 * dk * ak
	var ok_e := _near(ge, we) and _marks(1) == 3
	_say("yl5_aw E 三清铃 %s：中间木桩 %.2f（应 %.2f，ak %.2f）· 印 %d（三道都中 = 3）" % [_pf(ok_e), ge, we, ak, _marks(1)])
	s.call("flush")
	# Z 万魂索
	if not await _prep(12.0, true):
		return
	ak = _ak()
	var hook0 := int(_st("z_hook"))
	kit.call("press", 1)
	await _cw(0.32)
	await _snaps("yl5_az", 3, 0.08)
	await _cw(0.8)
	var hooked := int(_st("z_hook")) - hook0
	var m2 := 0
	for i in 3:
		if _marks(i) == Kit.AZ_MARKS:
			m2 += 1
	var ok_z := hooked >= 2 and m2 >= 2 and _near(_got(1), Kit.AZ_U * dk * ak)
	_say("yl5_aw Z 万魂索 %s：勾中 %d 个（应 ≥ 2）· 挂了 2 枚的 %d 个 · 中间木桩 %.2f（应 %.2f）" % [_pf(ok_z), hooked, m2, _got(1), Kit.AZ_U * dk * ak])
	s.call("flush")
	# Q 九幽钟狱
	if not await _prep(9.0, true):
		return
	ak = _ak()
	var burst0 := int(_st("q_burst"))
	kit.call("press", 2)
	await _cw(0.85)
	await _snaps("yl5_aq", 3, 0.15)
	await _cw(2.2)
	await s.call("snap", "yl5_aq_burst")
	await _cw(0.5)
	var gq := _got(1)
	var wq := (Kit.AQ_LAND_U + Kit.AQ_TOLL_U * 3.0 + Kit.AQ_BURST_U) * dk * ak
	var ok_q := _near(gq, wq) and int(_st("q_burst")) == burst0 + 1
	_say("yl5_aw Q 九幽钟狱 %s：中间木桩 %.2f（应 %.2f）· 炸开 %d 次" % [_pf(ok_q), gq, wq, int(_st("q_burst")) - burst0])
	s.call("flush")


# ---------- 觉醒 R 万魂归铃 = 终结：砸下、传承收掉 ----------

func _finisher() -> void:
	if not await _prep(8.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await _cw(0.45)
	await _snaps("yl5_fin", 6, 0.16)
	var t := 1.4
	while bool(fr.get("active")) and t < 6.0:
		await _cw(0.1)
		t += 0.1
	await s.call("snap", "yl5_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and int(_st("fin_land")) >= 1
	_say("yl5_end 万魂归铃 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≥ %.2f）· 砸中 %d 个" % [_pf(ok), t, str(fr.get("last_end")), g1, want,
			int(_st("fin_hits"))])
	s.call("flush")


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 换色 / 摘掉；不报错，3.5 秒后节点收干净 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/yinhun_ling/look_yinhun_ling.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await _cw(0.6)
	var body_ok := vh.get_node_or_null("YlBody") != null
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var seq: Array = [
		[0.0, Kit.FX_EAT, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_WAVE, c - f * 8.0, f, 12.0],
		[0.3, Kit.FX_AIM, c - f * 8.0, f, 9.5],
		[0.24, Kit.FX_THREAD, c - f * 8.0, f, 7.0],
		[0.2, Kit.FX_HOOK, c, -f, 4.0],
		[0.3, Kit.FX_MARK, dm, Vector3.UP, 3.0],
		[0.3, Kit.FX_BELL_WARN, g + side * 3.0, Vector3.UP, 4.5],
		[0.45, Kit.FX_BELL_LAND, g + side * 3.0, Vector3.UP, 4.5],
		[0.6, Kit.FX_TOLL, g + side * 3.0, Vector3.UP, 4.5],
		[0.6, Kit.FX_TOLL, g + side * 3.0, Vector3.UP, 504.5],
		[0.3, Kit.FX_SOUL, dm, -f, 507.0],
		[0.3, Kit.FX_SOUL, dm, -f, 7.0],
		[0.1, Kit.FX_REND, c - f * 7.0, Vector3.UP, 16.0],
		[0.3, Kit.FX_AWK, g - side * 3.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIN_UP, g + f * 3.0, Vector3.UP, 0.0],
		[0.9, Kit.FX_FIN_SLAM, g + f * 3.0, Vector3.UP, 6.5],
		[0.3, Kit.FX_MISS, c - f * 3.0, f, 0.0],
		[0.2, Kit.FX_MARK, dm, Vector3.UP, 0.0],
		[0.1, Kit.FX_END, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	var mark_seen := false
	for e: Array in seq:
		await _cw(float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_MARK and float(e[4]) > 0.0:
			await _cw(0.05)
			mark_seen = YlFx.mark_count(_d(1)) == 3
		if int(e[1]) in [Kit.FX_WAVE, Kit.FX_THREAD, Kit.FX_BELL_LAND, Kit.FX_SOUL, Kit.FX_FIN_SLAM]:
			await _cw(0.12)
			await s.call("snap", "yl5_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await _cw(0.3)
	var aw_ok := vh.get_node_or_null("YlBody") != null and bool(vh.get_node("YlBody").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _cw(3.5)
	var left := s.get_tree().get_nodes_in_group(YlFx.GROUP).size() + s.get_tree().get_nodes_in_group(YlFx.CAGE_GROUP).size()
	var gone := vh.get_node_or_null("YlBody") == null and vh.get_node_or_null("YlBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("yl5_net %s：木偶外形 %s · 换觉醒 %s · 远端魂印挂上 %s · 远端画面 %d 条放完 · 3.5 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and aw_ok and mark_seen and left == 0 and gone), str(body_ok), str(aw_ok), str(mark_seen), seq.size(), left, str(gone)])

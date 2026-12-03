extends RefCounted
## 上古传承「镇岳山印」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=zs41_look,zs41_m1,zs41_3c,zs41_e,zs41_z,zs41_q,zs41_r,zs41_chain,zs41_aw,zs41_end,zs41_net --touch
## 试剑台、面前三个木桩（中间一根，两侧各一根靠后 1.5 米、左右 3.4 米）。每条打一行 PASS / FAIL + 量到的数；连拍 _shots/preview/tsb_yujian_zs41_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak。
## 断言量的是机制本身：全身没有金色；M1 换成三盖（范围：身前两根一起吃）；重身（起步慢、滑停、会往下掉、山跃 ≈ 8 米、3 米以上落地着地震、击退 ×0.3）；
## 立山（裂圈 0.5 秒后才拱、顶飞、山是实心的：射线打得到山的碰撞）；地裂（浮空 3.5 米的不中、碰到山 → 山倒砸人）；站桩减伤 + 山震；
## 镇岳巨印 + 四角四座山（缝 ≈ 2.6 米）；觉醒群峰 / 山河崩 / 万仞；终结收掉传承；远端山峰带碰撞、到时清掉。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/zhenyue_shanyin/kit_zhenyue_shanyin.gd")
const SyFx := preload("res://scripts/inherit/zhenyue_shanyin/sy_fx.gd")
const SyPeak := preload("res://scripts/inherit/zhenyue_shanyin/sy_peak.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "zhenyue_shanyin"
const TAGS := ["zs41_look", "zs41_m1", "zs41_3c", "zs41_e", "zs41_z", "zs41_q", "zs41_r", "zs41_chain", "zs41_aw", "zs41_end", "zs41_net"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _h0: Array = []
var npass := 0
var nfail := 0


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


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


func _sti(k: String) -> int:
	return int(_st(k))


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


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "ZhenyueShanyinKit"
	if not ok:
		_say("zs41 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却 / 雷印清掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false) -> bool:
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await s.call("wait", 0.2)
		kit = player.get("kit")
	if int(air.state) == int(air.A.ATTACK):
		air.call("_to_idle")
	s.call("_reset")
	s.call("_keep_fruit_t")
	air.set("combo", 0)
	air.set("_string_n", 0)
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 9.0))
	kit.call("_reset_state")
	kit.call("_peaks_clear")
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	# 镜头先摆回木桩阵的正面（_park 按「现在的镜头朝向」往后退：上一条把镜头转歪了，人就站到侧面去了）
	var far: Vector3 = (_d(0).get("home") + _d(2).get("home")) * 0.5 - _d(1).get("home")
	far.y = 0.0
	var cam: Node = player.get("cam")
	if far.length_squared() > 0.01:
		far = far.normalized()
		cam.call("snap", atan2(-far.x, -far.z), float(cam.PITCH_DEFAULT), float(cam.get("zoom")))
	s.call("_park", dist)
	await s.call("wait", 0.45)
	_base_hp()
	return true


## 等到 fn() 为真（真实时间最多 limit 秒）：机器忙、帧掉得厉害时按游戏里的进度等，不按死时间（死时间等会在掉帧时拍早、量早）
func _until(fn: Callable, limit := 5.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if bool(fn.call()):
			return true
		await s.get_tree().process_frame
	return false


func _rn_reset() -> void:
	(kit.get("stat") as Dictionary)["r_n"] = -1


## 按下第 i 招后，等到出手那一刻（kit 的 stat[key] 变了）再按节拍拍 n 张
func _snap_after(key: String, v0: int, tag: String, n: int, gap: float, limit := 1.5) -> void:
	var t := 0.0
	while t < limit and _sti(key) == v0:
		await s.get_tree().process_frame
		t += s.get_process_delta_time()
	await _snaps(tag, n, gap)


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func _idle() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.IDLE)


func _attacking() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.ATTACK)




func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for t: String in TAGS:
		if only.has(t):
			await call("_" + t.substr(5))
	s.call("flush")
	_say("zs41 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])



func _peaks() -> Array:
	return kit.call("_my_peaks")


func _fwd_flat() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.normalized()


## 打一套三盖：判定后马上按下一下
func _m1_combo(snap_tag := "") -> void:
	var air: Node = player.get("air")
	air.call("press_attack")
	var pressed := {}
	var t0 := Time.get_ticks_msec()
	var shot := 0
	while Time.get_ticks_msec() - t0 < 6000:
		await s.get_tree().process_frame
		if _attacking() and bool(kit.call("_is_m1", str(air.get("move_id")))):
			var id := str(air.get("move_id"))
			if snap_tag != "" and not pressed.has(id + "_s") and float(air.get("_t")) >= float((air.call("_mv", id) as Dictionary)["hit"]):
				pressed[id + "_s"] = true
				await s.call("snap", "%s_%d" % [snap_tag, shot])
				shot += 1
			if pressed.has(id) or id.ends_with("c"):
				continue
			if float(air.get("_t")) >= float((air.call("_mv", id) as Dictionary)["hit"]) - 0.02:
				pressed[id] = true
				air.call("press_attack")
		elif _idle() and pressed.size() >= 2:
			break


## 外形材质里有没有「金」：色相 35°~55° 且饱和度 > 0.5 的颜色
func _gold_in(n: Node) -> Array:
	var bad: Array = []
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		var m: Variant = (mi as MeshInstance3D).material_override
		if not (m is ShaderMaterial):
			continue
		for k: String in ["col_hi", "col_lo", "col_glow", "col_accent"]:
			var c: Variant = (m as ShaderMaterial).get_shader_parameter(k)
			if c is Color:
				var cc := c as Color
				var hd := cc.h * 360.0
				if hd >= 35.0 and hd <= 55.0 and cc.s > 0.5:
					bad.append("%s %s" % [k, str(cc)])
	return bad


# ---------- 常驻外形 + 没有金 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.6)
	await _snaps("zs41_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("SySeal")
	var hr := hero.get("hand_r") as Node3D
	var piv := hr.get_node_or_null("SySealPivot") if hr != null else null
	var bad: Array = []
	if body != null:
		bad.append_array(_gold_in(body))
	if piv != null:
		bad.append_array(_gold_in(piv))
	for pd: Variant in (body.get("_pads") as Array if body != null else []):
		if is_instance_valid(pd):
			bad.append_array(_gold_in(pd as Node))
	var ok1 := body != null and piv != null and (body.get("_pads") as Array).size() == 2 and (body.get("_stones") as Array).size() == 6 and bad.is_empty()
	_say("zs41_look 平时 %s：山印在右手 %s · 护肩 %d · 浮石 %d · 金色 %d 处%s" % [_pf(ok1), str(piv != null), (body.get("_pads") as Array).size() if body != null else 0,
			(body.get("_stones") as Array).size() if body != null else 0, bad.size(), (" " + str(bad.slice(0, 3))) if not bad.is_empty() else ""])
	if not await _prep(6.0, true):
		return
	await s.call("wait", 0.3)
	body = hero.get_node_or_null("SySeal")
	await _snaps("zs41_look_aw", 2, 0.25)
	var bad2: Array = _gold_in(body) if body != null else ["-"]
	var ok2 := body != null and bool(body.get("aw")) and bad2.is_empty()
	_say("zs41_look 觉醒 %s：墨岳 %s · 金色 %d 处" % [_pf(ok2), str(body.get("aw") if body != null else "-"), bad2.size()])


# ---------- M1 山印三盖（范围）----------

func _m1() -> void:
	if not await _prep(2.8):
		return
	var air: Node = player.get("air")
	air.call("_m1_sync")
	var ok0 := bool(air.call("m1_override")) and (air.get("ATK") as Array) == Kit.M1
	var dk := _dk()
	var ak := _ak()
	# 左边那根挪到中间那根旁边 1.8 米（范围：两根一起吃）
	var side := _side()
	_d(0).position = (_d(1).get("home") as Vector3) - side * 1.8
	await s.call("wait", 0.1)
	_base_hp()
	await _m1_combo("zs41_m1")
	await s.call("wait", 0.6)
	var g1 := _got(1)
	var g0 := _got(0)
	var want := 3.1 * dk * ak
	var armor := bool((air.call("_mv", "zs41_m1c") as Dictionary).get("armor", false))
	var ok1 := ok0 and absf(g1 - want) <= want * 0.12 and g0 > want * 0.4 and armor
	_say("zs41_m1 三盖 %s：M1 换成山印三盖 %s · 中间木桩 %.2f（应 ≈ %.2f）· 旁边 1.8 米那根 %.2f（范围一起吃）· 第三下霸体 %s" % [_pf(ok1), str(ok0), g1, want, g0, str(armor)])


# ---------- 3C 重身 ----------

func _3c() -> void:
	if not await _prep(10.0):
		return
	var air: Node = player.get("air")
	# 起步：按住前 0.4 秒看到速没有
	Input.action_press("move_forward")
	var t0 := Time.get_ticks_msec()
	var v_at := 0.0
	var v_max := 0.0
	while Time.get_ticks_msec() - t0 < 900:
		await s.get_tree().process_frame
		var hv := Vector3((player.get("velocity") as Vector3).x, 0.0, (player.get("velocity") as Vector3).z).length()
		v_max = maxf(v_max, hv)
		if Time.get_ticks_msec() - t0 < 120:
			v_at = hv
	Input.action_release("move_forward")
	var p_rel: Vector3 = player.get("global_position")
	await s.call("wait", 0.6)
	var slide := Vector2((player.get("global_position") as Vector3).x - p_rel.x, (player.get("global_position") as Vector3).z - p_rel.z).length()
	# 往下掉：抬到离地 5 米，1 秒里掉多少；落地着地震
	var lq0: int = _sti("land_quake")
	var p := player.get("global_position") as Vector3
	player.set("global_position", p + Vector3.UP * 4.5)
	player.set("velocity", Vector3.ZERO)
	var y0 := (player.get("global_position") as Vector3).y
	await s.call("wait", 0.5)
	var fell := y0 - (player.get("global_position") as Vector3).y
	await _until(func() -> bool: return _sti("land_quake") > lq0, 3.0)
	await s.call("snap", "zs41_3c_land")
	# 山跃：最高升多少
	await s.call("wait", 0.4)
	var yb := (player.get("global_position") as Vector3).y
	kit.call("jump_press")
	var top := yb
	var t1 := Time.get_ticks_msec()
	var shot := false
	while Time.get_ticks_msec() - t1 < 2600:
		await s.get_tree().process_frame
		top = maxf(top, (player.get("global_position") as Vector3).y)
		if not shot and Time.get_ticks_msec() - t1 > 700:
			shot = true
			await s.call("snap", "zs41_3c_jump")
	var rise := top - yb
	var lq1 := _sti("land_quake")
	# 击退 ×0.3
	var hk: Dictionary = kit.call("hurt_hook", null, {"dmg": 10.0, "kb": 10.0, "dir": Vector3.FORWARD})
	var kb := float((hk.get("info", {}) as Dictionary).get("kb", -1.0))
	var full := 1.0
	var ok := v_at < v_max * 0.6 and slide >= 0.5 and fell >= 1.0 and lq1 > lq0 and absf(rise - 8.0) <= 1.6 and absf(kb - 3.0) < 0.01
	_say("zs41_3c 重身 %s：起步 0.12 秒 %.1f / 最高 %.1f 米每秒 · 松手滑 %.2f 米 · 抬高 4.5 米后 0.5 秒掉了 %.1f 米 · 着地震 %d · 山跃升 %.1f 米（应 ≈ 8）· 击退 10 → %.1f" % [_pf(ok),
			v_at, v_max, slide, fell, lq1 - lq0, rise, kb])


# ---------- E 立山 ----------

func _e() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var ak := _ak()
	var e0: int = _sti("e_cast")
	kit.call("press", 0)
	await _until(func() -> bool: return _sti("e_cast") > e0, 2.0)
	await s.call("snap", "zs41_e_warn")
	var h_at_warn := _got(1)
	await _until(func() -> bool: return _peaks().size() > 0, 2.0)
	await _snaps("zs41_e", 3, 0.15)
	await s.call("wait", 0.4)
	var ps := _peaks()
	var g1 := _got(1)
	var solid := false
	var blocked := false
	if ps.size() > 0:
		var pk := ps[0] as Node3D
		solid = bool(pk.call("solid"))
		var c: Vector3 = pk.call("center")
		var sp: PhysicsDirectSpaceState3D = (player as Node3D).get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(c - _side() * 6.0, c + _side() * 6.0, 1)
		var hit: Dictionary = sp.intersect_ray(q)
		blocked = not hit.is_empty() and hit.get("collider") == pk
	var life := float((ps[0] as Node).get("life")) if ps.size() > 0 else -1.0
	var ok := ps.size() == 1 and h_at_warn < 0.01 and absf(g1 - Kit.E_U * dk * ak) <= Kit.E_U * dk * ak * 0.15 and solid and blocked and absf(life - 6.0) < 0.01
	_say("zs41_e 立山 %s：裂圈时木桩 %.2f（应 0：0.5 秒后才拱）· 拱起后 %.2f（应 %.2f）· 山 %d 座 · 碰撞开了 %s · 射线打在山上 %s · 存在 %.0f 秒" % [_pf(ok), h_at_warn, g1,
			Kit.E_U * dk * ak, ps.size(), str(solid), str(blocked), life])
	# 人被摆进山体里（复位 / 瞬移）：抬到山顶站着，不被物理挤进地里（2026-12-03 双开实测查出来的）
	if ps.size() > 0 and is_instance_valid(ps[0]):
		var pk2 := ps[0] as Node3D
		var pb: Vector3 = pk2.get("base")
		var top_y := pb.y + float(pk2.get("height"))
		(player as Node3D).global_position = pb + Vector3(0.6, 0.6, 0.0)
		(player as CharacterBody3D).velocity = Vector3.ZERO
		await s.call("wait", 0.2)
		var py := (player as Node3D).global_position.y
		var ok2 := py >= top_y - 0.3 and py <= top_y + 1.5
		_say("zs41_e 卡在山里 %s：摆进山体（脚底离地 0.6）→ 脚底 %.2f（山顶 %.2f，应站在山顶上，不挤进地里）" % [_pf(ok2), py, top_y])


# ---------- Z 山崩：地裂 / 离地躲 / 推倒 ----------

func _z() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var ak := _ak()
	# 左边那根挪到线上、抬高 3.5 米（离地躲）
	var f := _fwd_flat()
	_d(0).position = (_d(1).get("home") as Vector3) - f * 2.0 + Vector3.UP * 3.5
	await s.call("wait", 0.1)
	_base_hp()
	var z0: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", z0, "zs41_z", 4, 0.1)
	await _until(func() -> bool: return (kit.get("_fis") as Array).is_empty(), 3.0)
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var g0 := _got(0)
	var ok1 := absf(g1 - Kit.Z_U * dk * ak) <= Kit.Z_U * dk * ak * 0.15 and g0 < 0.01
	_say("zs41_z 地裂 %s：中间 %.2f（应 %.2f）· 线上浮空 3.5 米那根 %.2f（应 0）" % [_pf(ok1), g1, Kit.Z_U * dk * ak, g0])
	# 推倒：线上 5 米处一座山，中间那根在山后（倒下那片里）
	if not await _prep(9.0):
		return
	var c := player.call("center") as Vector3
	var t1 := Proj.aim_of(_d(1))
	var dir := Vector3(t1.x - c.x, 0.0, t1.z - c.z).normalized()
	var pp := c + dir * 4.5
	kit.call("_peak_new", Vector3(pp.x, float(kit.call("floor_y", pp)), pp.z), Kit.PEAK_H, 6.0, false)
	await s.call("wait", 0.7)
	_base_hp()
	var tp0: int = _sti("topples")
	var th0: int = _sti("topple_hits")
	var z1: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", z1, "zs41_topple", 5, 0.12)
	await _until(func() -> bool: return (kit.get("_fis") as Array).is_empty() and _sti("topples") > tp0, 3.0)
	await s.call("wait", 0.6)
	var g2 := _got(1)
	var ok2 := _sti("topples") > tp0 and _sti("topple_hits") > th0 and g2 >= (Kit.Z_U + Kit.TOPPLE_U) * dk * ak * 0.85
	_say("zs41_z 推倒 %s：山倒 %d · 倒下砸中 %d · 中间 %.2f（地裂 + 山倒 应 ≈ %.2f）" % [_pf(ok2), _sti("topples") - tp0, _sti("topple_hits") - th0, g2,
			(Kit.Z_U + Kit.TOPPLE_U) * dk * ak])


# ---------- Q 不动如山 ----------

func _q() -> void:
	if not await _prep(6.0):
		return
	var c := player.call("center") as Vector3
	var t1 := Proj.aim_of(_d(1))
	kit.call("_peak_new", Vector3(t1.x, float(kit.call("floor_y", t1)), t1.z) + _side() * 2.6, Kit.PEAK_H, 6.0, false)
	await s.call("wait", 0.7)
	_base_hp()
	var q0: int = _sti("q_cast")
	var qh0: int = _sti("q_hits")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > q0, 2.0)
	await s.call("wait", 0.2)
	await s.call("snap", "zs41_q")
	var bits := int(kit.call("net_bits"))
	var mk := float(kit.call("move_k"))
	var hk: Dictionary = kit.call("hurt_hook", null, {"dmg": 10.0, "kb": 10.0, "dir": Vector3.FORWARD})
	var inf: Dictionary = hk.get("info", {})
	var ok := (bits & (1 << 17)) != 0 and mk == 0.0 and absf(float(inf.get("dmg", -1.0)) - 6.0) < 0.01 and float(inf.get("kb", -1.0)) == 0.0 and _sti("q_hits") > qh0
	_say("zs41_q 不动如山 %s：第 17 位 %s · 移速 %.1f · 挨 10 → %.1f、击退 %.1f · 山震打中 %d（中间木桩 %.2f）" % [_pf(ok), str((bits & (1 << 17)) != 0), mk,
			float(inf.get("dmg", -1.0)), float(inf.get("kb", -1.0)), _sti("q_hits") - qh0, _got(1)])


# ---------- R 镇岳 ----------

func _r() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	var ak := _ak()
	var rl0: int = _sti("r_land")
	var rc0: int = _sti("r_cast")
	var y0 := (player.get("global_position") as Vector3).y
	kit.call("press", 3)
	await _snap_after("r_cast", rc0, "zs41_r", 5, 0.14)
	var ymax := y0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500 and _sti("r_land") <= rl0:
		await s.get_tree().process_frame
		ymax = maxf(ymax, (player.get("global_position") as Vector3).y)
	await s.call("wait", 0.3)
	await s.call("snap", "zs41_r_after")
	var corners: Array = []
	for pk: Node in _peaks():
		if not bool(pk.get_meta("zs41_capped", true)):
			corners.append(pk)
	var gap := 99.0
	for i in corners.size():
		for j in range(i + 1, corners.size()):
			var d := ((corners[i] as Node3D).get("base") as Vector3).distance_to((corners[j] as Node3D).get("base") as Vector3)
			gap = minf(gap, d - 2.0 * SyPeak.RADIUS)
	var g1 := _got(1)
	ymax = maxf(ymax, y0 + float(_st("leap_rise")))
	var ok := _sti("r_land") > rl0 and absf(g1 - Kit.R_U * dk * ak) <= Kit.R_U * dk * ak * 0.15 and corners.size() == 4 and absf(gap - 2.6) < 0.4 and ymax - y0 >= 7.0
	_say("zs41_r 镇岳 %s：跃起 %.1f 米 · 巨印砸中间 %.2f（应 %.2f）· 四角山 %d 座 · 最窄的缝 %.1f 米（应 ≈ 2.6）" % [_pf(ok), ymax - y0, g1, Kit.R_U * dk * ak,
			corners.size(), gap])


# ---------- 实战串：E 立山（木桩前）→ Z 地裂推倒 ----------

func _chain() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	var ak := _ak()
	var e0: int = _sti("e_cast")
	kit.call("press", 0)
	await _until(func() -> bool: return _peaks().size() > 0, 2.5)
	await s.call("wait", 0.7)
	var tp0: int = _sti("topples")
	kit.call("press", 1)
	await _snaps("zs41_chain", 4, 0.15)
	await _until(func() -> bool: return (kit.get("_fis") as Array).is_empty(), 3.0)
	await s.call("wait", 0.6)
	var tot := _got(0) + _got(1) + _got(2)
	var ok := _sti("e_cast") > e0 and _sti("topples") > tp0 and tot >= (Kit.E_U + Kit.Z_U) * dk * ak
	_say("zs41_chain E → Z %s：立山 → 地裂推倒 %d 座 · 合计 %.2f 单位（应 ≥ %.2f）" % [_pf(ok), _sti("topples") - tp0, tot, (Kit.E_U + Kit.Z_U) * dk * ak])


# ---------- 觉醒三招 ----------

func _aw() -> void:
	if not await _prep(4.0, true):
		return
	kit.call("press", 0)
	await _until(func() -> bool: return _peaks().size() >= 3, 2.5)
	await _snaps("zs41_ae", 2, 0.2)
	var n1 := _peaks().size()
	var ok1 := n1 == 3
	_say("zs41_aw 群峰 %s：一排 %d 座（应 3）" % [_pf(ok1), n1])
	await s.call("wait", 0.3)
	# 山河崩：推倒两边的山
	(kit.get("cds_aw") as Array)[1] = 0.0
	var tp0: int = _sti("topples")
	kit.call("press", 1)
	await _snaps("zs41_az", 3, 0.2)
	await _until(func() -> bool: return (kit.get("_fis") as Array).is_empty(), 3.0)
	await s.call("wait", 0.5)
	var ok2 := _sti("topples") - tp0 >= 2
	_say("zs41_aw 山河崩 %s：推倒 %d 座 · 中间木桩 %.2f" % [_pf(ok2), _sti("topples") - tp0, _got(1)])
	# 站在山顶上的人：中间木桩脚下一座山、木桩站在山顶（离地 5 米，地裂够不着）→ 山河崩推倒 → 跟着摔下来挨山倒
	if not await _prep(6.0, true):
		return
	var hm: Vector3 = _d(1).get("home")
	kit.call("_peak_new", Vector3(hm.x, float(kit.call("floor_y", hm)), hm.z), Kit.PEAK_H, 6.0, true)
	_d(1).position = hm + Vector3.UP * Kit.PEAK_H
	await s.call("wait", 0.6)
	_base_hp()
	var tt0: int = _sti("topple_top")
	var tp1: int = _sti("topples")
	kit.call("press", 1)
	await _snap_after("topples", tp1, "zs41_aztop", 3, 0.15)
	await _until(func() -> bool: return (kit.get("_fis") as Array).is_empty() and _sti("topple_top") > tt0, 3.0)
	await s.call("wait", 0.5)
	var gt := _got(1)
	var want := Kit.TOPPLE_U * _dk() * _ak()
	var ok4 := _sti("topple_top") > tt0 and absf(gt - want) <= want * 0.15
	_say("zs41_aw 山顶上的人 %s：跟着摔下来 %d 个 · 山顶木桩 %.2f（只挨山倒 应 %.2f，地裂够不着）" % [_pf(ok4), _sti("topple_top") - tt0, gt, want])
	# 万仞：先立一座，再开 Q —— 山长到 8 米
	if not await _prep(6.0, true):
		return
	var c := player.call("center") as Vector3
	var pp := c + _fwd_flat() * 4.0
	var pk: Node3D = kit.call("_peak_new", Vector3(pp.x, float(kit.call("floor_y", pp)), pp.z), Kit.PEAK_H, 6.0, true)
	await s.call("wait", 0.6)
	kit.call("press", 2)
	await s.call("wait", 0.9)
	await s.call("snap", "zs41_aq")
	var h := float(pk.get("height")) if is_instance_valid(pk) else -1.0
	var ok3 := absf(h - Kit.PEAK_H_AW) < 0.01 and absf(float(kit.get("_root_t")) - 2.1) < 0.6
	_say("zs41_aw 万仞 %s：山长到 %.1f 米（应 8）· 站桩还剩 %.1f 秒" % [_pf(ok3), h, float(kit.get("_root_t"))])


# ---------- 终结 ----------

func _end() -> void:
	var dk := _dk()
	if not await _prep(8.0, true):
		return
	var ak := _ak()
	var fr: Node = player.get("fruit")
	kit.call("press", 3)
	var t := 0.0
	var shot := 0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.15)
		t += 0.15
		if shot < 12:
			await s.call("snap", "zs41_fin_%d" % shot)
			shot += 1
	await s.call("wait", 0.2)
	await s.call("snap", "zs41_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var ring := 0
	for n: Node in s.get_tree().get_nodes_in_group(SyPeak.GROUP):
		if bool(n.get("mini")):
			ring += 1
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and int(_st("fin_land")) >= 1
	_say("zs41_end 泰山压顶 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 %.2f）· 一圈小山 %d 座" % [_pf(ok), t, str(fr.get("last_end")), g1, want, ring])


# ---------- 远端 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/zhenyue_shanyin/look_zhenyue_shanyin.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.6)
	var body_ok := vh.get_node_or_null("SySeal") != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 0.3)
	var root_ok := vh.get_node_or_null("SySeal") != null and bool(vh.get_node("SySeal").get("_root_on"))
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vh.global_position, Vector3.UP, 0.0],
		[0.3, Kit.FX_STAMP, g - f * 3.0, f, 1.0],
		[0.2, Kit.FX_PEAK_WARN, g + side * 4.0, Vector3.UP, 3.0 + 500.0],
		[0.5, Kit.FX_PEAK, g + side * 4.0, Vector3.UP, 5.0 + 600.0 + 10000.0 * 7.0],
		[0.8, Kit.FX_QUAKE, g + side * 4.0, Vector3.UP, 4.0 + 1000.0],
		[0.3, Kit.FX_FISSURE, g - f * 6.0, f, 12.0],
		[0.3, Kit.FX_TOPPLE, g + side * 4.0, f, 7.0],
		[0.6, Kit.FX_ROOT, g - side * 3.0, Vector3.UP, 2.0],
		[0.2, Kit.FX_SEAL_SHADOW, g + f * 3.0, Vector3(0, 0, 1), 8.0 + 600.0],
		[0.65, Kit.FX_SEAL_SLAM, g + f * 3.0, Vector3(0, 0, 1), 8.0],
		[0.3, Kit.FX_LAND, g - side * 2.0, Vector3.UP, 2.5],
		[0.2, Kit.FX_AWK, g - side * 3.0, Vector3.UP, 8.0],
		[0.2, Kit.FX_JUMP, g - side * 2.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_FIN_MOUNT, g + f * 6.0, Vector3.UP, 1.2],
		[1.4, Kit.FX_FIN_CRUSH, g + f * 6.0, Vector3.UP, 9.0],
		[0.2, Kit.FX_PEAK, g - side * 6.0, Vector3.UP, 4.0 + 300.0 + 10000.0 * 9.0],
		[0.7, Kit.FX_PEAK_END, g - side * 6.0, Vector3.UP, 9.0],
		[0.1, Kit.FX_END, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var solid_seen := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_QUAKE:
			var pk := SyPeak.find_near(g + side * 4.0, 0, 3.0)
			solid_seen = pk != null and bool(pk.call("solid"))
		if int(e[1]) in [Kit.FX_PEAK, Kit.FX_FISSURE, Kit.FX_TOPPLE, Kit.FX_SEAL_SLAM, Kit.FX_FIN_CRUSH]:
			await s.call("wait", 0.15)
			await s.call("snap", "zs41_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := vh.get_node_or_null("SySeal") != null and bool(vh.get_node("SySeal").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _until(func() -> bool: return s.get_tree().get_nodes_in_group(SyFx.GROUP).is_empty(), 9.0)
	await s.call("wait", 0.3)
	var left := s.get_tree().get_nodes_in_group(SyFx.GROUP).size() + s.get_tree().get_nodes_in_group(SyPeak.GROUP).size()
	var gone := vh.get_node_or_null("SySeal") == null and vh.get_node_or_null("SySeal_out") == null
	vh.queue_free()
	_say("zs41_net %s：木偶外形 %s · 站桩石笋 %s · 远端山峰带碰撞 %s · 换觉醒 %s · 远端画面 %d 条放完 · 收完后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and root_ok and solid_seen and aw_ok and left == 0 and gone), str(body_ok), str(root_ok), str(solid_seen), str(aw_ok), seq.size(), left, str(gone)])

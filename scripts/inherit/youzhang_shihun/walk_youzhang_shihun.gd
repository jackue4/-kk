extends RefCounted
## 上古传承「幽瘴噬魂」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=ys8_look,ys8_e,ys8_z,ys8_q,ys8_3c,ys8_r,ys8_chain,ys8_aw,ys8_end,ys8_net --touch
## 试剑台、面前三个木桩（中间一根，两侧各一根靠后 1.5 米、左右 3.4 米；地上的木桩 kind 0）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_ys8_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak。
## 断言量的是机制本身：瘴弹的弧线飞行（出手 0.3 秒时还没到）、直接砸中 0.6、落地炸雾 4.5 米 5 秒、瘴蚀每秒一下封顶 5 下；
##   噬魂爪雾外 0.65 / 雾里 0.85 + 魂 + 偷冷却、方向出手就定死（侧移躲开 = 扑空）；瘴域里的移速 / 透视 / 镜头 / 第 17 位 / 淡紫、雾外的不透视、
##   瘴蚀封顶 6 下只扣血；远端雾罩在本机主角身上 → 遮眼开、走开 0.5 秒内关；魂潮按魂数放鬼头、追侧移的木桩、回血、魂清零；
##   E → Z → Z → R 实战串；觉醒三招；终结 2.1 + 魂、传承收掉；远端画面 12 个号都放一遍、节点收干净。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/youzhang_shihun/kit_youzhang_shihun.gd")
const YsFx := preload("res://scripts/inherit/youzhang_shihun/ys_fx.gd")
const YsCloud := preload("res://scripts/inherit/youzhang_shihun/ys_cloud.gd")
const YsVeil := preload("res://scripts/inherit/youzhang_shihun/ys_veil.gd")
const YsHead := preload("res://scripts/inherit/youzhang_shihun/ys_head.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const ID := "youzhang_shihun"
const TAGS := ["ys8_look", "ys8_e", "ys8_z", "ys8_q", "ys8_3c", "ys8_r", "ys8_chain", "ys8_aw", "ys8_end", "ys8_net"]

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


func _near(v: float, want: float, tol := 0.15) -> bool:
	return absf(v - want) <= maxf(want * tol, 0.03)


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


## 木桩挨了击退之后放回原位（_park 按原位站人）
func _home(i: int) -> void:
	_d(i).position = _d(i).get("home")
	_d(i).set("_kv", Vector3.ZERO)
	_d(i).set("_koff", Vector3.ZERO)


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func _local_clouds() -> Array:
	return YsCloud.all(s.get_tree(), true)


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("ys8_look"):
		await _look()
	if only.has("ys8_e"):
		await _e()
	if only.has("ys8_z"):
		await _z()
	if only.has("ys8_q") or only.has("ys8_3c"):
		await _q3c()
	if only.has("ys8_r"):
		await _r()
	if only.has("ys8_chain"):
		await _chain()
	if only.has("ys8_aw"):
		await _aw()
	if only.has("ys8_end"):
		await _finisher()
	if only.has("ys8_net"):
		await _net()
	_say("ys8 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	await _cwait(0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "YouzhangShihunKit"
	if not ok:
		_say("ys8 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却 / 雾 / 魂清掉、站到中间木桩前 dist 米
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
		await _cwait(0.2)
		kit = player.get("kit")
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 8.0))
	kit.call("_clouds_end_all")
	for oc: Node in YsCloud.all(s.get_tree(), false):
		oc.call("end_now")      # 上一次传承留下的雾（传承收掉后雾不收，到时自己散）+ 遮眼那条放的远端雾（不收的话下一条的截图带着遮眼）
	kit.call("_set_souls", 0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	s.call("_park", dist)
	_face_dummy()
	await _cwait(0.6)
	_base_hp()
	return true


## 镜头对准中间木桩（tsb_show._park 只在它认出这是传承走查时才 snap 镜头 —— 别的会话的走查文件解析失败时它认不出，这里自己对一下）
func _face_dummy() -> void:
	var cam: Node = player.get("cam")
	var d: Vector3 = (_d(1).get("home") as Vector3) - (player.get("global_position") as Vector3)
	d.y = 0.0
	if cam == null or d.length_squared() < 0.01:
		return
	cam.call("snap", atan2(-d.x, -d.z), float(cam.get("PITCH_DEFAULT")), float(cam.get("zoom")))
	cam.set("lock", null)      # 上一条留下的镜头锁定会让 pick_target 先认它（锁定还会把镜头拉远到 15 米）：清掉，目标交给 air.target
	player.get("air").set("target", _d(1))
	var th: Variant = player.get("threat")
	if th is Dictionary:
		(th as Dictionary).clear()      # 「最近打过我的」优先：上一条挨过打的侧边木桩别抢目标


## 等到条件成立（最多 max_s 秒真实时间）：机器忙、帧率低的时候按条件等，别按时间掐
func _until(cond: Callable, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		if bool(cond.call()):
			return true
		await s.get_tree().process_frame
	return false


## 按战斗时间等（战斗时钟每帧最多走 1/30 秒：机器忙、帧率低时比真实时间慢 —— 招式 / 雾 / 池都按它走，量的时候也按它等）
func _cwait(sec: float) -> void:
	var acc := 0.0
	while acc < sec:
		await s.get_tree().process_frame
		acc += Combat.cdt(s.get_process_delta_time())


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await _cwait(gap)


# ---------- 常驻外形：瘴气带 + 0 / 3 颗骷髅 + 觉醒换色 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await _cwait(0.6)
	await _snaps("ys8_look", 2, 0.3)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("YsBody")
	var bands := (body.get("_bands") as Array).size() if body != null else 0
	var sk0 := (body.get("_skulls") as Array).size() if body != null else -1
	kit.call("_set_souls", 3)
	await _cwait(0.5)
	await _snaps("ys8_look_souls", 2, 0.3)
	var sk3 := (body.get("_skulls") as Array).size() if body != null else -1
	_say("ys8_look 平时 %s：外形 %s · 瘴气带 %d 条（应 2）· 骷髅 %d → 魂 3 后 %d" % [_pf(body != null and bands == 2 and sk0 == 0 and sk3 == 3),
			str(body != null), bands, sk0, sk3])
	await _keep(true)
	await _cwait(0.5)
	s.call("_park", 6.0)
	_face_dummy()
	kit.call("_set_souls", 5)
	await _cwait(0.5)
	await _snaps("ys8_look_aw", 2, 0.3)
	body = hero.get_node_or_null("YsBody")
	_say("ys8_look 觉醒 %s：换噬魂配色 %s · 骷髅 %d（应 5）" % [_pf(body != null and bool(body.get("aw")) and (body.get("_skulls") as Array).size() == 5),
			str(body.get("aw") if body != null else false), (body.get("_skulls") as Array).size() if body != null else -1])
	kit.call("_set_souls", 0)
	s.call("flush")


# ---------- E 瘴弹：弧线、直接砸中 0.6、炸雾 4.5 米 5 秒、瘴蚀封顶 5 下 ----------

func _e() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	var ak := _ak()
	var b0 := int(_st("e_burst"))
	kit.call("press", 0)
	await _cwait(0.3)
	var early := _got(1)
	await _snaps("ys8_e", 4, 0.08)
	await _until(func() -> bool: return int(_st("e_burst")) > b0, 3.0)
	var g1 := _got(1)
	var cl := _local_clouds()
	var r := float(cl[0].get("r")) if not cl.is_empty() else 0.0
	var inside := not cl.is_empty() and bool(cl[0].call("contains", Proj.aim_of(_d(1)), 0.3))
	await _snaps("ys8_e_cloud", 3, 0.4)
	await _until(func() -> bool: return _local_clouds().is_empty(), 9.0)      # 机器忙时游戏时间比真实时间慢：等雾真的散了再量
	await _cwait(0.2)
	var g_end := _got(1)
	var chips := g_end - g1
	var gone := _local_clouds().is_empty()
	var cds: Array = kit.get("cds")
	var ok := early < 0.01 and _near(g1, Kit.E_U * dk * ak) and cl.size() == 1 and absf(r - Kit.E_R) < 0.01 and inside \
			and _near(chips, Kit.CHIP_U * float(Kit.E_CHIPS) * dk * ak, 0.25) and gone and int(_st("e_direct")) >= 1
	_say("ys8_e 瘴弹 %s：0.3 秒时 %.2f（还在飞，应 0）→ 砸中 %.2f（应 %.2f）· 雾 %d 团、半径 %.1f、木桩在雾里 %s · 5 秒瘴蚀 %.3f（应 %.3f，5 下）· 雾散了 %s · 冷却 %.1f" % [
			_pf(ok), early, g1, Kit.E_U * dk * ak, cl.size(), r, str(inside), chips, Kit.CHIP_U * 5.0 * dk * ak, str(gone), float(cds[0])])
	s.call("flush")


# ---------- Z 噬魂爪：雾外 0.65 / 雾里 0.85 + 魂 + 偷冷却；出手后侧移 = 扑空 ----------

func _z() -> void:
	# ① 雾外
	if not await _prep(6.5):
		return
	var dk := _dk()
	var from: Vector3 = player.call("center")
	kit.call("press", 1)
	await _cwait(0.2)
	await _snaps("ys8_z", 5, 0.06)
	await _cwait(0.3)
	var g1 := _got(1)
	var moved := (player.call("center") as Vector3).distance_to(from)
	var ok1 := _near(g1, Kit.Z_U * dk) and int(kit.get("souls")) == 0 and moved > 3.0
	_say("ys8_z ① 雾外 %s：%.2f（应 %.2f）· 魂 %d（应 0）· 扑了 %.1f 米" % [_pf(ok1), g1, Kit.Z_U * dk, int(kit.get("souls")), moved])
	s.call("flush")
	# ② 雾里：+0.2、魂 +1、E / Q 冷却 −1.5
	if not await _prep(6.5):
		return
	kit.call("_spawn_cloud", Proj.aim_of(_d(1)), 4.5, 5.0, false, false, Kit.CHIP_U, 5, false)
	var cds: Array = kit.get("cds")
	cds[0] = 5.0
	cds[2] = 5.0
	await _cwait(0.1)
	_base_hp()
	kit.call("press", 1)
	await _cwait(0.25)
	await _snaps("ys8_z_fog", 4, 0.06)
	await _cwait(0.25)
	var g2 := _got(1)
	var want2 := (Kit.Z_U + Kit.Z_FOG_BONUS) * dk
	var stolen := float(cds[0]) < 5.0 - 1.5 - 0.3 and float(cds[2]) < 5.0 - 1.5 - 0.3
	var ok2 := _near(g2, want2) and int(kit.get("souls")) == 1 and stolen
	_say("ys8_z ② 雾里 %s：%.2f（应 %.2f）· 魂 %d（应 1）· E / Q 冷却 5 → %.1f / %.1f（偷 1.5）" % [_pf(ok2), g2, want2, int(kit.get("souls")), float(cds[0]), float(cds[2])])
	s.call("flush")
	# ③ 出手 0.05 秒后木桩横移 4 米：方向定死 → 扑空
	if not await _prep(6.5):
		return
	var miss0 := int(_st("z_miss"))
	var zc0 := int(_st("z_cast"))
	kit.call("press", 1)
	await _until(func() -> bool: return int(_st("z_cast")) > zc0, 1.0)      # 方向在出手那一刻定死，之后才横移
	await _cwait(0.05)
	_d(1).position += _side() * 4.0
	await _cwait(0.55)
	await s.call("snap", "ys8_z_dodge")
	var ok3 := _got(1) < 0.01 and int(_st("z_miss")) == miss0 + 1
	_say("ys8_z ③ 侧移躲 %s：木桩 %.2f（应 0）· 扑空 %d 次" % [_pf(ok3), _got(1), int(_st("z_miss")) - miss0])
	s.call("flush")


# ---------- Q 瘴域 / 3C 瘴中透视 + 遮眼 ----------

func _q3c() -> void:
	if not await _prep(4.0):
		return
	var dk := _dk()
	var ak := _ak()
	# 右边那根挪到 20 米外（雾外）
	var far := _d(2)
	far.position = far.position + _side() * 16.0
	await _cwait(0.1)
	_base_hp()
	kit.call("press", 2)
	await _cwait(0.25)
	await s.call("snap", "ys8_q_wind")
	await _cwait(0.35)
	await _snaps("ys8_q", 3, 0.15)
	var cl := _local_clouds()
	var r := float(cl[0].get("r")) if not cl.is_empty() else 0.0
	await _cwait(0.4)
	var fog := bool(kit.get("self_fog"))
	var mk := float(kit.call("move_k"))
	var bits := int(kit.call("net_bits"))
	var cam: Node = player.get("cam")
	var fov := float((cam.get("req") as Dictionary).get("fov", 0.0))
	var hunt := YsVeil.hunt_level()
	var x_in := YsFx.xray_on(_d(1))
	var x_out := YsFx.xray_on(far)
	await s.call("snap", "ys8_3c_xray")
	# 带着魂：移速再快
	kit.call("_set_souls", 4)
	await _cwait(0.1)
	var mk4 := float(kit.call("move_k"))
	kit.call("_set_souls", 0)
	var ok_3c := fog and _near(mk, Kit.FOG_MOVE, 0.02) and _near(mk4, Kit.FOG_MOVE * 1.2, 0.02) and (bits & (1 << 17)) != 0 and fov < -1.5 and hunt > 0.5 and x_in and not x_out
	_say("ys8_3c 瘴中透视 %s：自己在雾里 %s · 移速 ×%.2f（应 1.25）· 4 魂 ×%.2f（应 1.5）· 第 17 位 %s · 镜头 fov %.1f · 淡紫 %.2f · 雾里木桩透视 %s · 雾外的 %s（应 false）" % [
			_pf(ok_3c), str(fog), mk, mk4, str((bits & (1 << 17)) != 0), fov, hunt, str(x_in), str(x_out)])
	await _until(func() -> bool: return _local_clouds().is_empty(), 10.0)
	await _cwait(0.2)
	var g1 := _got(1)
	var chips_n := int(_st("chip_n"))
	var ok_q := absf(r - Kit.Q_R) < 0.01 and _near(g1, Kit.CHIP_U * float(Kit.Q_CHIPS) * dk * ak, 0.2) and _got(2) < 0.01 and _local_clouds().is_empty()
	_say("ys8_q 瘴域 %s：半径 %.1f（应 8）· 6 秒瘴蚀 %.3f（应 %.3f，封顶 6 下）· 雾外木桩 %.2f（应 0）· 瘴蚀共 %d 下 · 到时散了 %s" % [_pf(ok_q), r,
			g1, Kit.CHIP_U * 6.0 * dk * ak, _got(2), chips_n, str(_local_clouds().is_empty())])
	s.call("flush")
	# 遮眼：一团「远端」雾罩在本机主角身上（remote_fx FX_CLOUD）→ ys_veil 开；人挪出去 → 0.5 秒内关
	if not await _prep(6.0):
		return
	var pc: Vector3 = player.call("center")
	var roll := 45.0 + 1000.0 * 4.0 + 100000.0 * 77.0
	Kit.remote_fx(Kit.FX_CLOUD, pc, Vector3.UP, roll, Color.WHITE)
	await _until(func() -> bool: return YsVeil.level() > 0.95, 2.0)      # 渐入 0.4 秒（真实时间；第一次建屏幕层那一帧会卡一下）
	var lv_in := YsVeil.level()
	var vn: Node = YsVeil.node(false)
	_say("ys8_3c 遮眼诊断：节点 %s · kb %.2f · _b_t %.2f · kh %.2f · 同名 %s" % [str(vn.get_path()) if vn != null else "-", float(vn.get("kb")) if vn != null else -1.0,
			float(vn.get("_b_t")) if vn != null else -1.0, float(vn.get("kh")) if vn != null else -1.0,
			str(Vfx.root.get_children().filter(func(c: Node) -> bool: return str(c.name).begins_with("YsVeil")).map(func(c: Node) -> String: return str(c.name)))])
	await _snaps("ys8_3c_veil", 2, 0.2)
	player.set("global_position", (player.get("global_position") as Vector3) - _side() * 14.0)
	await _cwait(0.5)
	var lv_out := YsVeil.level()
	var rc := YsCloud.find(s.get_tree(), 77, false)
	var ok_v := lv_in > 0.9 and lv_out < 0.05 and rc != null and float(rc.get("veiled")) > 0.3
	_say("ys8_3c 遮眼 %s：远端雾罩在身上 0.55 秒 %.2f（应 > 0.9）· 走出去 0.5 秒 %.2f（应 < 0.05）· 远端雾遮了 %.2f 秒" % [_pf(ok_v), lv_in, lv_out,
			float(rc.get("veiled")) if rc != null else -1.0])
	s.call("flush")


# ---------- R 魂潮：5 魂 = 5 只鬼头、追侧移 4 米的木桩、1.1、回血、魂清零；0 魂一只 0.3 ----------

func _r() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	kit.call("_set_souls", 5)
	var mel: Node = player.get("melee")
	mel.set("hp", 50.0)
	await _cwait(0.3)
	await s.call("snap", "ys8_r_souls")
	_base_hp()
	var rc0 := int(_st("r_cast"))
	kit.call("press", 3)
	await _cwait(0.35)
	# 横移（0.45 秒走 4 米，不是闪现：闪现 = 6 米外的鬼头丢目标，那条在 PvP 剧本 r5_blink 里验）。走查的木桩是静止的（kind 0），直接补间 position
	var d1 := _d(1)
	var p0: Vector3 = d1.position
	var tw := d1.create_tween()
	tw.tween_property(d1, "position", p0 + _side() * 4.0, 0.45)
	# 一边拍一边记每只鬼头：追谁、离中间木桩最近多少、丢没丢目标（诊断）
	var seen := {}
	var snap_i := 0
	var tc0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tc0 < 5000:
		for hd: Dictionary in (kit.get("_heads") as Array):
			var h: Node3D = (hd["wr"] as WeakRef).get_ref() as Node3D
			if h == null or not is_instance_valid(h):
				continue
			var tg: Variant = h.call("target")
			var rec: Array = seen.get(h.get_instance_id(), [INF, "-", false, 0.0])
			rec[0] = minf(float(rec[0]), h.global_position.distance_to(Proj.aim_of(d1)))
			rec[1] = str((tg as Node).name) if tg is Node and is_instance_valid(tg) else "-"
			rec[2] = bool(h.get("lost"))
			rec[3] = snappedf(float(h.get("age")), 0.01)
			seen[h.get_instance_id()] = rec
		if snap_i < 5 and Time.get_ticks_msec() - tc0 >= snap_i * 120:
			await s.call("snap", "ys8_r_%d" % snap_i)
			snap_i += 1
		else:
			await s.get_tree().process_frame
		if int(_st("r_cast")) > rc0 and (kit.get("_heads") as Array).is_empty() and Time.get_ticks_msec() - tc0 > 700:
			break
	_say("ys8_r 诊断：鬼头 [离中间木桩最近, 追谁, 丢目标, 飞了几秒] %s · r_hits %d · r_blocked %d · 中间木桩 %s" % [str(seen.values()), int(_st("r_hits")), int(_st("r_blocked")), str(d1.name)])
	await _cwait(0.1)
	# 鬼头路上碰到谁打谁（两侧木桩也可能挡一只）：按三根合计量，另看中间那根吃了几只
	var g1 := _got(1)
	var gt := _got(0) + _got(1) + _got(2)
	var want := Kit.R_U * 5.0 * dk
	var heal := float(_st("r_heal"))
	var ok := int(_st("r_heads")) == 5 and _near(gt, want, 0.15) and g1 >= want * 0.55 and int(kit.get("souls")) == 0 and heal > 9.0
	_say("ys8_r 魂潮 %s：鬼头 %d 只（应 5）· 合计 %.2f（应 %.2f）· 侧移 4 米的中间木桩 %.2f · 回血 %.1f 点（应 10）· 魂清零 %s" % [_pf(ok), int(_st("r_heads")), gt, want, g1, heal,
			str(int(kit.get("souls")) == 0)])
	mel.set("hp", float(mel.get("HP_MAX")))
	tw.kill()
	d1.position = p0      # 木桩挪回原位（下一条要用）
	s.call("flush")
	if not await _prep(10.0):
		return
	var rc1 := int(_st("r_cast"))
	kit.call("press", 3)
	await _cwait(0.4)
	await _until(func() -> bool: return int(_st("r_cast")) > rc1 and (kit.get("_heads") as Array).is_empty(), 4.0)
	await _cwait(0.1)
	var g0 := _got(1)
	var ok0 := int(_st("r_heads")) == 1 and _near(g0, Kit.R_EMPTY_U * dk, 0.2)
	_say("ys8_r 没魂 %s：鬼头 %d 只（应 1）· %.2f（应 %.2f）" % [_pf(ok0), int(_st("r_heads")), g0, Kit.R_EMPTY_U * dk])
	s.call("flush")


# ---------- E → Z（雾里）→ Z（雾里）→ R：魂 2、R 0.44 ----------

func _chain() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	kit.call("press", 0)
	await _cwait(1.0)
	await s.call("snap", "ys8_chain_0")
	var in_fog := bool(kit.call("foe_in_fog", _d(1)))
	_home(1)
	s.call("_park", 6.0)
	_face_dummy()
	await _cwait(0.15)
	kit.call("press", 1)
	await _cwait(0.95)
	await s.call("snap", "ys8_chain_1")
	(kit.get("cds") as Array)[1] = 0.0
	_home(1)
	s.call("_park", 6.0)
	_face_dummy()
	await _cwait(0.15)
	kit.call("press", 1)
	await _cwait(0.95)
	var m2 := int(kit.get("souls"))
	# 英雄 M1 在雾里打两下：再 +1 魂
	_home(1)
	s.call("_park", 2.6)
	_face_dummy()
	await _cwait(0.15)
	var air: Node = player.get("air")
	for k in 2:
		if player.get("st") != Player.St.AIR:
			player.call("enter_air_combat")
			air.set("target", _d(1))
		air.call("press_attack")
		await _cwait(0.4)
	await _cwait(0.3)
	var m3 := int(kit.get("souls"))
	_base_hp()
	_home(1)
	s.call("_park", 9.0)
	_face_dummy()
	await _cwait(0.2)
	var hits0 := int(_st("r_hits"))
	var rc1 := int(_st("r_cast"))
	kit.call("press", 3)
	await _cwait(0.3)
	await s.call("snap", "ys8_chain_2")
	await _until(func() -> bool: return int(_st("r_cast")) > rc1 and (kit.get("_heads") as Array).is_empty(), 5.0)
	await _cwait(0.1)
	# 鬼头分给雾里的人（三根木桩都在 4.5 米的雾里）：按三根合计量
	var gr := _got(0) + _got(1) + _got(2)
	var w := Kit.R_U * float(m3) * dk
	var ok := in_fog and m2 == 2 and m3 == 3 and _near(gr, w, 0.25) and int(_st("r_hits")) - hits0 == m3 and int(kit.get("souls")) == 0
	_say("ys8_chain E→Z→Z→M1×2→R %s：木桩在雾里 %s · 两爪后魂 %d（应 2）· M1 两下后 %d（应 3）· R 三只鬼头中 %d · 雾里三根合计 %.2f（应 %.2f）" % [_pf(ok), str(in_fog), m2, m3,
			int(_st("r_hits")) - hits0, gr, w])
	s.call("flush")


# ---------- 觉醒：万瘴弹（三团连片）/ 噬魂连爪（两下 1.2、魂 +2）/ 瘴海（12 米、遮眼加重）----------

func _aw() -> void:
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	var eb0 := int(_st("e_burst"))
	kit.call("press", 0)
	await _cwait(0.35)
	await _snaps("ys8_ae", 4, 0.12)
	await _until(func() -> bool: return int(_st("e_burst")) >= eb0 + 3, 4.0)
	await _cwait(0.1)
	var cl := _local_clouds()
	var ge := _got(1)
	var linked := cl.size() == 3
	if linked:
		# 连成一片：每一团都和另一团挨着（两团雾心距离 < 两个半径）
		for a: Node in cl:
			var near := false
			for b: Node in cl:
				if a != b and (a.get("center") as Vector3).distance_to(b.get("center")) < 2.0 * Kit.AE_R + 0.5:
					near = true
			linked = linked and near
	var ok_e := linked and _near(ge, Kit.AE_U * dk * ak, 0.3)
	_say("ys8_aw E 万瘴弹 %s：雾 %d 团（应 3、连成一片 %s）· 中间木桩 %.2f（应 %.2f）" % [_pf(ok_e), cl.size(), str(linked), ge, Kit.AE_U * dk * ak])
	s.call("flush")
	if not await _prep(6.5, true):
		return
	ak = _ak()
	kit.call("press", 1)
	await _cwait(0.3)
	await _snaps("ys8_az", 5, 0.1)
	await _cwait(0.6)
	var gz := _got(1)
	var ok_z := _near(gz, Kit.AZ_U * 2.0 * dk * ak, 0.2) and int(kit.get("souls")) == 2
	_say("ys8_aw Z 噬魂连爪 %s：%.2f（应 %.2f）· 魂 %d（应 2）" % [_pf(ok_z), gz, Kit.AZ_U * 2.0 * dk * ak, int(kit.get("souls"))])
	s.call("flush")
	if not await _prep(5.0, true):
		return
	kit.call("press", 2)
	await _cwait(0.8)
	await _snaps("ys8_aq", 3, 0.2)
	var cl2 := _local_clouds()
	var ok_q := cl2.size() == 1 and absf(float(cl2[0].get("r")) - Kit.AQ_R) < 0.01 and bool(cl2[0].get("heavy"))
	_say("ys8_aw Q 瘴海 %s：雾 %d 团、半径 %.1f（应 12）、遮眼加重 %s" % [_pf(ok_q), cl2.size(), float(cl2[0].get("r")) if not cl2.is_empty() else 0.0,
			str(bool(cl2[0].get("heavy"))) if not cl2.is_empty() else "-"])
	s.call("flush")


# ---------- 觉醒 R 百鬼夜噬 = 终结：2.1 + 魂 × 0.1、传承收掉、原地 10 米雾 ----------

func _finisher() -> void:
	if not await _prep(9.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("_set_souls", 3)
	await _cwait(0.1)
	_base_hp()
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await _cwait(0.25)
	await _snaps("ys8_fin", 8, 0.13)
	var t := 1.3
	var cloud_r := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await _cwait(0.1)
		t += 0.1
		for c: Node in YsCloud.all(s.get_tree(), true):
			cloud_r = maxf(cloud_r, float(c.get("r")))
	await s.call("snap", "ys8_fin_after")
	cloud_r = maxf(cloud_r, float(_st("fin_cloud_r")))
	for c2: Node in YsCloud.all(s.get_tree(), true):
		cloud_r = maxf(cloud_r, float(c2.get("r")))
	var g1 := _got(1)
	var want := (Kit.F_U + Kit.F_PER * 3.0) * dk * ak
	var vis_ok := true
	var vis: Variant = player.get("visual")
	if vis is GeometryInstance3D:
		vis_ok = (vis as GeometryInstance3D).transparency < 0.05
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and int(_st("fin_land")) >= 1 and cloud_r >= Kit.F_CLOUD_R - 0.01
	_say("ys8_end 百鬼夜噬 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≥ %.2f，3 魂）· 咬中 %d 个 · 留雾 %.0f 米 · 人淡回 %s" % [_pf(ok), t,
			str(fr.get("last_end")), g1, want, int(_st("fin_hits")), cloud_r, str(vis_ok)])
	s.call("flush")


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 换色 / 魂 / 形态 / 摘掉；不报错，节点收干净 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/youzhang_shihun/look_youzhang_shihun.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await _cwait(0.6)
	var body_ok := vh.get_node_or_null("YsBody") != null
	look.call("set_souls", vh, 4)
	look.call("set_form", vh, true, false)
	await _cwait(0.4)
	await s.call("snap", "ys8_net_puppet")
	var souls_ok := vh.get_node_or_null("YsBody") != null and (vh.get_node("YsBody").get("_skulls") as Array).size() == 4
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var cloud_roll := 45.0 + 1000.0 * 3.0 + 100000.0 * 55.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_LOB, c - f * 9.0 + Vector3.UP, f, 90.0],
		[0.4, Kit.FX_CLOUD, g + side * 3.0 + Vector3.UP * 2.0, Vector3.UP, cloud_roll],
		[0.3, Kit.FX_CLAW, c - f * 5.0, f, 60.0],
		[0.45, Kit.FX_REND, dm, -f, 0.0],
		[0.2, Kit.FX_SOULS, c - side * 4.0, Vector3.UP, 2.0],
		[0.2, Kit.FX_SKULL, c - f * 6.0 + Vector3.UP, f, 0.0],
		[0.0, Kit.FX_SKULL, c - f * 6.0 + Vector3.UP, (f + side * 0.3).normalized(), 1.0],
		[0.5, Kit.FX_REND, dm, -f, 1.0],
		[0.3, Kit.FX_AWK, g - side * 3.0 + Vector3.UP, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIN_GATHER, c - f * 6.0, f, 6.0],
		[0.95, Kit.FX_FIN_BITE, c, Vector3.UP, Kit.F_R],
		[0.3, Kit.FX_CLOUD_END, g, Vector3.UP, 55.0],
		[0.2, Kit.FX_END, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	var kinds := {}
	for e: Array in seq:
		await _cwait(float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		kinds[int(e[1])] = true
		if int(e[1]) in [Kit.FX_LOB, Kit.FX_CLOUD, Kit.FX_CLAW, Kit.FX_SKULL, Kit.FX_FIN_GATHER, Kit.FX_FIN_BITE]:
			await _cwait(0.12)
			await s.call("snap", "ys8_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await _cwait(0.3)
	var aw_ok := vh.get_node_or_null("YsBody") != null and bool(vh.get_node("YsBody").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _cwait(4.5)
	var left := 0
	for grp: String in [YsFx.GROUP, YsCloud.GROUP, YsHead.GROUP]:
		for n: Node in s.get_tree().get_nodes_in_group(grp):
			if not n.has_meta("ys8_body"):      # 本机主角外形的雾丝（传承还在）不算
				left += 1
	if left > 0:
		var names: Array = []
		for grp: String in [YsFx.GROUP, YsCloud.GROUP, YsHead.GROUP]:
			for n: Node in s.get_tree().get_nodes_in_group(grp):
				if n.has_meta("ys8_body"):
					continue
				var sc: Variant = n.get_script()
				names.append("%s:%s(%s %s 子%d %s)" % [grp, str(n.name), n.get_class(), (sc as Script).resource_path.get_file() if sc is Script else "-",
						n.get_child_count(), str(n.get_meta_list())])
		_say("ys8_net 剩下的：%s" % str(names))
	var gone := vh.get_node_or_null("YsBody") == null and vh.get_node_or_null("YsBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("ys8_net %s：木偶外形 %s · 远端 4 魂 %s · 换觉醒 %s · 远端画面 %d 种号放完 · 4.5 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and souls_ok and aw_ok and left == 0 and gone and kinds.size() == 12), str(body_ok), str(souls_ok), str(aw_ok), kinds.size(), left, str(gone)])

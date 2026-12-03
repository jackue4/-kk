extends RefCounted
## 上古传承「沧海明珠」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=cm4_look,cm4_e,cm4_z,cm4_q,cm4_3c,cm4_m1,cm4_r,cm4_chain,cm4_aw,cm4_end,cm4_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米；地上的木桩能直接挪 = 能被推远 / 拉近）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_cm4_<条>_<n>.jpg。伤害按「单位」量（木桩掉的血 ÷ 英雄基数）；期望 = 单位 × 熟练倍率（觉醒再 ×1.3）。
## 潮相用 kit.set_tide(相, 这一相已过秒) 拨好再放，断言的是机制：涨推落拉、潮转双浪、明珠一分三 / 弹地、珠中游（m1 换表 / 浮力 / 撞墙弹 / 轻击减伤 / 重击破泡）、
## 浪墙 / 漩涡三拍 + 水柱、串联（落潮 E 拉 → 落潮 R）、觉醒、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/canghai_mingzhu/kit_canghai_mingzhu.gd")
const Look := preload("res://scripts/inherit/canghai_mingzhu/look_canghai_mingzhu.gd")
const CmBody := preload("res://scripts/inherit/canghai_mingzhu/cm_body.gd")
const ID := "canghai_mingzhu"
const TAGS := ["cm4_look", "cm4_e", "cm4_z", "cm4_q", "cm4_3c", "cm4_m1", "cm4_r", "cm4_chain", "cm4_aw", "cm4_end", "cm4_net"]
const AWK := 1.3
const FOLDER := "canghai_mingzhu"
const REUSED := ["canghai_mingzhu", "fn_water", "fn_drop", "fn_spray"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _pass := 0
var _fail := 0


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
		_fail += 1
	else:
		_pass += 1
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u(i: int) -> float:
	var d := _d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _u_all() -> float:
	var t := 0.0
	for i in (s.get("dummies") as Array).size():
		t += _u(i)
	return t


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _stat(k: String) -> float:
	return float((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func _near(got: float, want: float, tol := 0.15) -> bool:
	return absf(got - want) <= maxf(want * tol, 0.03)


func _shots(tag: String, n: int, gap: float, k0 := 0) -> void:
	for k in n:
		await _snap("%s_%d" % [tag, k0 + k])
		await s.call("wait", gap)


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("cm4_look"):
		await _look()
	if only.has("cm4_e"):
		await _e()
	if only.has("cm4_z"):
		await _z()
	if only.has("cm4_q") or only.has("cm4_3c"):
		await _q3c()
	if only.has("cm4_m1"):
		await _m1()
	if only.has("cm4_r"):
		await _r()
	if only.has("cm4_chain"):
		await _chain()
	if only.has("cm4_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("cm4_end"):
		await _finisher()
	if only.has("cm4_net"):
		await _net()
	s.call("flush")
	_say("cm4 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "CanghaiMingzhuKit"
	if not ok:
		_say("cm4 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	var air0 = player.get("air")
	if not aw and float(air0.get("awake_t")) > 0.0:
		air0.set("awake_t", 0.001)      # 上一条（可能是别的传承的走查）留下的觉醒：这一条要平时版
		await s.call("wait", 0.45)
		await _keep(false)
	kit.call("_clear_all")
	s.call("_reset")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
	await s.call("wait", 0.35)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	return true


func _press(i: int, limit := 0.6) -> bool:
	var lines: Array = kit.get("log_lines")
	var last0: Variant = lines.back() if not lines.is_empty() else null
	kit.call("press", i)
	var t := 0.0
	var tp := 0.0
	while t < limit:
		var l2: Array = kit.get("log_lines")
		if not l2.is_empty() and l2.back() != last0:
			return true
		if t - tp >= 0.1:
			kit.call("press", i)
			tp = t
		await s.call("wait", 0.02)
		t += 0.02
	return false


func _air_idle(limit := 2.5) -> void:
	var t := 0.0
	var air = player.get("air")
	while t < limit and int(air.state) != int(air.A.IDLE):
		await s.call("wait", 0.05)
		t += 0.05


# ---------- 外形 / 潮汐 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	var body := CmBody.of(player.get("hero"))
	kit.call("set_tide", 0, 1.0)
	await s.call("wait", 0.8)
	await _shots("cm4_look_up", 2, 0.25)
	var k_up := float(body.get("_k_out")) if body != null else 0.0
	kit.call("set_tide", 0, 2.55)
	await s.call("wait", 0.2)
	await _snap("cm4_look_turn")      # 潮转前 0.3 秒：潮环一闪
	await s.call("wait", 0.9)
	var ph := int(kit.call("tide"))
	await _shots("cm4_look_down", 2, 0.25)
	var k_dn := float(body.get("_k_out")) if body != null else 0.0
	var bubbles := int(body.get("bubbles_n")) if body != null else 0
	player.get("cam").call("snap", float(player.get("cam").get("yaw")) + 1.3, -0.2, float(player.get("cam").get("zoom")))
	await s.call("wait", 0.3)
	await _snap("cm4_look_side")
	_say("cm4 外形 %s：明珠 + 潮环 %s · 涨潮环 %.2f → 落潮环 %.2f（落潮往里收）· 3 秒后潮相翻到 %d · 冒过 %d 个水泡 · 潮转发了 %d 次" % [
			_pf(body != null and k_up > 1.05 and k_dn < 0.85 and ph == 1 and bubbles >= 2), str(body != null), k_up, k_dn, ph, bubbles, int(_stat("tide_flips"))])
	s.call("flush")


# ---------- E 沧浪 ----------

func _e() -> void:
	# 涨潮：推远
	if not await _begin(false, 8.0):
		return
	kit.call("set_tide", 0, 0.8)
	var home: Vector3 = _d(1).global_position
	var b0 := _u(1)
	var ok := await _press(0)
	await _shots("cm4_e_push", 7, 0.09)
	await s.call("wait", 0.5)
	var got := _u(1) - b0
	var pushed := _flat_d(_d(1).global_position, home)
	_say("cm4 E 涨潮推 %s：木桩 %.2f（应 %.2f）· 被推远 %.1f 米（应 ≥ 4）" % [_pf(ok and _near(got, float(Kit.E_PUSH_U) * _dk()) and pushed >= 4.0), got, float(Kit.E_PUSH_U) * _dk(), pushed])
	# 落潮：拉近（拉到身前 4 米）
	if not await _begin(false, 12.0):
		return
	kit.call("set_tide", 1, 0.8)
	var pp: Vector3 = player.get("global_position")
	var d0 := _flat_d(_d(1).global_position, pp)
	var b1 := _u(1)
	ok = await _press(0)
	await _shots("cm4_e_pull", 7, 0.09)
	await s.call("wait", 0.6)
	var got2 := _u(1) - b1
	var d1 := _flat_d(_d(1).global_position, player.get("global_position") as Vector3)
	_say("cm4 E 落潮拉 %s：木桩 %.2f（应 %.2f）· 离我 %.1f → %.1f 米（拉近 ≥ 4）" % [_pf(ok and _near(got2, float(Kit.E_PULL_U) * _dk()) and d0 - d1 >= 4.0), got2, float(Kit.E_PULL_U) * _dk(), d0, d1])
	# 潮转：双浪（落潮尾巴上放：先拉 0.8 后推 0.2）
	if not await _begin(false, 8.0):
		return
	kit.call("set_tide", 1, 2.55)
	var b2 := _u(1)
	ok = await _press(0)
	await _shots("cm4_e_turn", 6, 0.1)
	await s.call("wait", 0.7)
	var got3 := _u(1) - b2
	var want3 := (float(Kit.E_PULL_U) + float(Kit.E_TURN_U)) * _dk()
	_say("cm4 E 潮转双浪 %s：双浪 %d · 木桩 %.2f（应 %.2f）" % [_pf(ok and _stat("e_double") >= 1 and _near(got3, want3)), int(_stat("e_double")), got3, want3])
	s.call("flush")


# ---------- Z 明珠弹 ----------

func _z() -> void:
	if not await _begin(false, 8.0):
		return
	kit.call("set_tide", 0, 0.8)
	var b0 := _u(1)
	var ok := await _press(1)
	await _shots("cm4_z_big", 6, 0.08)
	await s.call("wait", 1.2)
	var got := _u(1) - b0
	_say("cm4 Z 涨潮大珠 %s：木桩 %.2f（应 %.2f）· 弹了 %d 下" % [_pf(ok and _near(got, float(Kit.Z_BIG_U) * _dk())), got, float(Kit.Z_BIG_U) * _dk(), int(_stat("pearl_bounces"))])
	if not await _begin(false, 3.0):
		return
	kit.call("set_tide", 1, 0.8)
	var b1 := _u(1)
	ok = await _press(1)
	await _shots("cm4_z_three", 6, 0.08)
	await s.call("wait", 1.2)
	var got2 := _u(1) - b1
	var cap := 3.0 * float(Kit.Z_SMALL_U) * _dk()
	_say("cm4 Z 落潮三珠 %s：近处木桩 %.2f（三颗都中 = %.2f）· 明珠命中 %d" % [_pf(ok and got2 <= cap + 0.05 and got2 >= cap * 0.6), got2, cap, int(_stat("pearl_hits"))])
	# 弹地：没目标往前扔，珠子落地弹起来
	if not await _begin(false, 8.0):
		return
	player.get("air").set("target", null)
	for i in 3:
		_d(i).set("alive", false)
	kit.call("set_tide", 0, 0.8)
	ok = await _press(1)
	await s.call("wait", 1.6)
	for i in 3:
		_d(i).set("alive", true)
	_say("cm4 Z 弹地 %s：明珠弹了 %d 下（应 ≥ 1）" % [_pf(ok and _stat("pearl_bounces") >= 1), int(_stat("pearl_bounces"))])
	s.call("flush")


# ---------- Q 珠中游（3C）----------

func _q3c() -> void:
	if not await _begin(false, 7.0):
		return
	var b0 := _u(1)
	var ok := await _press(2, 1.2)
	var tw0 := 0.0
	while tw0 < 1.5 and not bool(kit.call("bubbled")):
		await s.call("wait", 0.05)
		tw0 += 0.05
	await s.call("wait", 0.1)
	var air = player.get("air")
	var on := bool(kit.call("bubbled"))
	var m1o := bool(air.call("m1_override"))
	var atk: Array = air.get("ATK")
	var form := (int(kit.call("net_bits")) & (1 << 17)) != 0
	await _shots("cm4_q", 3, 0.15)
	# 浮力：按住跳 2 秒往上浮，松开慢慢沉
	var y0 := float((player.get("global_position") as Vector3).y)
	Input.action_press("jump")
	await s.call("wait", 2.0)
	Input.action_release("jump")
	var up := float((player.get("global_position") as Vector3).y) - y0
	await _snap("cm4_3c_up")
	var y1 := float((player.get("global_position") as Vector3).y)
	await s.call("wait", 2.0)
	var sink := y1 - float((player.get("global_position") as Vector3).y)
	var req: Dictionary = (player.get("cam").get("req") as Dictionary).duplicate()
	# 轻击：×0.6、不硬直不击退；重击：破泡
	var light: Dictionary = kit.call("hurt_hook", null, {"dmg": 10.0, "kb": 6.0, "stun": 0.5, "heavy": false})
	var li: Dictionary = light.get("info", {})
	var soak := absf(float(li.get("dmg", 0.0)) - 6.0) < 0.01 and float(li.get("kb", 1.0)) == 0.0 and float(li.get("stun", 1.0)) == 0.0
	await _snap("cm4_3c_hit")
	var heavy: Dictionary = kit.call("hurt_hook", null, {"dmg": 10.0, "kb": 6.0, "stun": 0.5, "heavy": true})
	var popped := not bool(kit.call("bubbled")) and _stat("pops") >= 1
	var hi: Dictionary = heavy.get("info", {})
	await _shots("cm4_3c_pop", 2, 0.08)
	_say("cm4 Q 珠中游 %s：进珠 %s · 起手水花中 %.2f · M1 换表 %s（%s）· 第 17 位 %s" % [_pf(ok and on and m1o and atk.size() == 3 and str(atk[0]) == "cm4_p1" and form), str(on),
			_u(1) - b0, str(m1o), str(atk), str(form)])
	_say("cm4 3C 浮力 %s：按跳 2 秒上浮 %.1f 米（应 ≥ 8）· 松手 2 秒下沉 %.1f 米 · 镜头 lag %.2f roll %.3f · 轻击减到 0.6 倍不硬直 %s · 重击破泡 %s（硬直 +0.4 = %.1f）" % [
			_pf(up >= 8.0 and sink > 0.5 and float(req["lag"]) > 0.2 and soak and popped), up, sink, float(req["lag"]), float(req["roll"]), str(soak), str(popped), float(hi.get("stun", 0.0))])
	# 撞墙弹：前面立一堵墙，往墙漂
	if not await _begin(false, 7.0):
		return
	var cam: Node = player.get("cam")
	var f: Vector3 = cam.call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var p0: Vector3 = player.get("global_position")
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 8.0, 8.0)
	cs.shape = bs
	wall.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	mi.mesh = bm
	wall.add_child(mi)
	_d(1).get_parent().add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(side, Vector3.UP), p0 - side * 4.0 + Vector3.UP * 2.0)
	ok = await _press(2)
	await s.call("wait", 0.4)
	Input.action_press("move_left")
	var t := 0.0
	while t < 3.0 and _stat("bub_walls") < 1:
		await s.call("wait", 0.05)
		t += 0.05
	Input.action_release("move_left")
	await _shots("cm4_3c_wall", 3, 0.1)
	_say("cm4 3C 撞墙 %s：撞墙 %d 次 · 弹回来的水平速度 %.1f 米/秒（朝外）" % [_pf(ok and _stat("bub_walls") >= 1 and _stat("bub_bounce_v") > 0.3), int(_stat("bub_walls")), _stat("bub_bounce_v")])
	wall.queue_free()
	kit.call("press", 2)
	await s.call("wait", 0.3)
	s.call("flush")


func _m1() -> void:
	if not await _begin(false, 7.0):
		return
	var ok := await _press(2, 1.2)
	var tw1 := 0.0
	while tw1 < 1.5 and not bool(kit.call("bubbled")):
		await s.call("wait", 0.05)
		tw1 += 0.05
	await s.call("wait", 0.1)
	var b0 := _u(1)
	var air = player.get("air")
	for k in 3:
		air.call("press_attack")
		await s.call("wait", 0.34)
	await _shots("cm4_m1", 4, 0.08)
	await s.call("wait", 1.0)
	var got := _u(1) - b0
	var want := (0.3 + 0.3 + 0.5) * _dk()
	var shots := int(_stat("m1_shots"))
	_say("cm4 M1 珠弹 %s：珠中连按三下 → 出了 %d 发（应 3）· 木桩 %.2f（应 %.2f）· 出珠后还原英雄 M1 %s" % [_pf(ok and shots == 3 and _near(got, want, 0.2)), shots, got, want, "（看下一行）"])
	kit.call("press", 2)
	await s.call("wait", 0.4)
	var back := not bool(air.call("m1_override"))
	_say("cm4 M1 还原 %s：出了珠子 m1_override = %s（应 false）" % [_pf(back), str(not back)])
	s.call("flush")


# ---------- R 潮汐 ----------

func _r() -> void:
	if not await _begin(false, 6.0):
		return
	kit.call("set_tide", 0, 0.5)
	var home: Vector3 = _d(1).global_position
	var b0 := _u(1)
	var ok := await _press(3)
	await _shots("cm4_r_wall", 8, 0.1)
	await s.call("wait", 0.5)
	var got := _u(1) - b0
	var pushed := _flat_d(_d(1).global_position, home)
	_say("cm4 R 涨潮浪墙 %s：木桩 %.2f（应 %.2f）· 推远 %.1f 米" % [_pf(ok and _near(got, float(Kit.R_WALL_U) * _dk()) and pushed >= 3.0), got, float(Kit.R_WALL_U) * _dk(), pushed])
	if not await _begin(false, 5.0):
		return
	kit.call("set_tide", 1, 0.3)
	var pp: Vector3 = player.get("global_position")
	var d0 := _flat_d(_d(1).global_position, pp)
	var b1 := _u(1)
	ok = await _press(3)
	await _shots("cm4_r_vortex", 10, 0.15)
	await s.call("wait", 0.6)
	var got2 := _u(1) - b1
	var want2 := (3.0 * float(Kit.R_BEAT_U) + float(Kit.R_SPOUT_U)) * _dk()
	var d1 := _flat_d(_d(1).global_position, pp)
	_say("cm4 R 落潮漩涡 %s：三拍 %d 下 + 水柱 %d · 木桩 %.2f（应 %.2f）· 离漩涡心 %.1f → %.1f 米" % [_pf(ok and _near(got2, want2) and d1 < d0), int(_stat("vortex_hits")),
			int(_stat("spout_hits")), got2, want2, d0, d1])
	s.call("flush")


# ---------- 串联：落潮 E 拉 → 落潮 R 漩涡 ----------

func _chain() -> void:
	if not await _begin(false, 11.0):
		return
	kit.call("set_tide", 1, 0.2)
	var b0 := _u(1)
	var ok := await _press(0)
	await s.call("wait", 0.85)
	await _air_idle()
	var ok2 := await _press(3)
	await _shots("cm4_chain", 6, 0.18)
	await s.call("wait", 0.8)
	var got := _u(1) - b0
	var want := 1.7 * _dk()
	_say("cm4 串联 %s：落潮 E 拉过来 → 落潮 R 漩涡：木桩 %.2f（应 ≥ %.2f）· R 时潮相 %d" % [_pf(ok and ok2 and got >= want * 0.95 and _stat("r_tide") == 1), got, want, int(_stat("r_tide"))])
	s.call("flush")


# ---------- 觉醒 ----------

func _ae() -> void:
	if not await _begin(true, 9.0):
		return
	var b0 := _u(1)
	var ok := await _press(0)
	await _shots("cm4_ae", 8, 0.1)
	await s.call("wait", 0.8)
	var got := _u(1) - b0
	var want := (float(Kit.AE_PULL_U) + float(Kit.AE_PUSH_U)) * _dk() * AWK
	_say("cm4 觉醒 E %s：怒涛先拉后推 · 拉 %d 推 %d · 木桩 %.2f（应 %.2f）" % [_pf(ok and _stat("pull_hits") >= 1 and _stat("push_hits") >= 1 and _near(got, want)), int(_stat("pull_hits")),
			int(_stat("push_hits")), got, want])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 4.0):
		return
	var b0 := _u(1)
	var ok := await _press(1)
	await _shots("cm4_az", 8, 0.1)
	await s.call("wait", 1.6)
	var got := _u(1) - b0
	var cap := float(Kit.AZ_CAP) * float(Kit.AZ_U) * _dk() * AWK
	_say("cm4 觉醒 Z %s：九珠命中 %d · 中间木桩 %.2f（≤ %.2f = 8 颗封顶）" % [_pf(ok and int(_stat("az_hits")) >= 3 and got <= cap + 0.05), int(_stat("az_hits")), got, cap])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 1.5):
		return
	var b0 := _u(1)
	var ok := await _press(2, 1.2)
	await _shots("cm4_aq", 5, 0.4)
	await s.call("wait", 1.5)
	var got := _u(1) - b0
	var touch := int(_stat("bub_touch"))
	_say("cm4 觉醒 Q %s：沧海遗珠碰人 %d 下（应 ≥ 3、≤ 5）· 木桩 %.2f" % [_pf(ok and touch >= 3 and touch <= 5 * 3), touch, got])
	kit.call("press", 2)
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 9.0):
		return
	var b0 := _u(1)
	var ok := await _press(3)
	var fr: Node = player.get("fruit")
	var t := 0.0
	var k := 0
	while bool(fr.get("active")) and t < 5.0:
		if k < 14 and fmod(t, 0.22) < 0.06:
			await _snap("cm4_end_%d" % k)
			k += 1
		await s.call("wait", 0.05)
		t += 0.05
	var got := _u(1) - b0
	var want := (float(Kit.FIN_U) + 3.0 * float(Kit.FIN_BEAT_U)) * _dk() * AWK
	_say("cm4 终结 %s：木桩 %.2f（应 %.2f = 2.1 + 三拍 0.15）· 传承收掉 %s" % [_pf(ok and _near(got, want, 0.2) and not bool(fr.get("active"))), got, want, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端 ----------

func _mine(n: Node, depth := 0) -> bool:
	var sc: Variant = n.get_script()
	if sc is Script:
		var sp := str((sc as Script).resource_path)
		if sp.contains(FOLDER) or sp.contains("fn_spray"):
			return true
	if n is GeometryInstance3D:
		var m: Variant = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
			var pth := str((m as ShaderMaterial).shader.resource_path)
			for key: String in REUSED:
				if pth.contains(key):
					return true
	if depth < 3:
		for c in n.get_children():
			if _mine(c, depth + 1):
				return true
	return false


func _count_nodes() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and _mine(c):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	await s.call("wait", 0.5)
	var base := _count_nodes()
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var holder := Node3D.new()
	_d(1).get_parent().add_child(holder)
	holder.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	holder.add_child(vh)
	Look.attach_half(vh, false)
	await s.call("wait", 0.6)
	var body := CmBody.of(vh)
	var body_ok := body != null
	await _snap("cm4_net_look")
	Look.set_form(vh, true, false)
	await s.call("wait", 0.5)
	var form_ok := Look.bubble_of(vh) != null
	await _snap("cm4_net_form")
	Look.set_form(vh, false, false)
	await s.call("wait", 0.3)
	var unform_ok := Look.bubble_of(vh) == null
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.2, Kit.FX_TIDE, vc, Vector3.UP, 1.0 + 2.0 * 5.0],
		[0.2, Kit.FX_SURGE, vc, -f, 0.0],
		[0.2, Kit.FX_WAVE, vc, f, 14.0],
		[0.5, Kit.FX_WAVE, vc, f, 14.0 + 100.0],
		[0.4, Kit.FX_PEARL, vc, f * 30.0, 12.0],
		[0.3, Kit.FX_PEARL_BOUNCE, vc + f * 5.0, -f * 20.0, 0.0],
		[0.3, Kit.FX_PEARL_SHOT, vc, f * 30.0, 2.0],
		[0.2, Kit.FX_BUBBLE_ON, vc, Vector3.UP, 5.0],
		[0.2, Kit.FX_BUBBLE_POP, vc, Vector3.UP, 0.0],
		[0.2, Kit.FX_SPLASH, g + side * 3.0, Vector3.UP, 2.0],
		[0.3, Kit.FX_WALL, vc, f, 12.0],
		[0.5, Kit.FX_VORTEX, g + f * 6.0, Vector3.UP, 10.0],
		[0.45, Kit.FX_VORTEX, g + f * 6.0, Vector3.UP, 10.0 + 100.0],
		[0.45, Kit.FX_SPOUT, g + f * 6.0, Vector3.UP, 9.0],
		[0.3, Kit.FX_AWK, vc, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIN_MOON, g + f * 4.0 + Vector3.UP * 6.0, Vector3.UP, 1.2],
		[1.2, Kit.FX_FIN_TSUNAMI, g + f * 4.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	var kinds := {}
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		kinds[int(e[1])] = true
		peak = maxi(peak, _count_nodes())
		if int(e[1]) in [Kit.FX_WAVE, Kit.FX_PEARL, Kit.FX_WALL, Kit.FX_VORTEX, Kit.FX_SPOUT, Kit.FX_FIN_TSUNAMI, Kit.FX_FIN_MOON]:
			await s.call("wait", 0.1)
			await _snap("cm4_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.5)
	var left := _count_nodes() - base
	var gone := CmBody.of(vh) == null
	holder.queue_free()
	_say("cm4 远端 %s：木偶外形 %s · 第 17 位水珠 %s / 收回 %s · 远端画面 %d 种 %d 条放完（同时最多 %d 个节点）· 3.5 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and unform_ok and kinds.size() >= 16 and peak >= 3 and left <= 0 and gone), str(body_ok), str(form_ok), str(unform_ok), kinds.size(), seq.size(), peak, left, str(gone)])
	s.call("flush")

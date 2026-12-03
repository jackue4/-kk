extends RefCounted
## 上古传承「飞瀑凝霜」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=fn29_look,fn29_e,fn29_z,fn29_q,fn29_r,fn29_3c,fn29_chain,fn29_aw,fn29_end,fn29_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_fn29_<条>_<n>.jpg。
## 断言量的是机制本身：湿了没有、不湿不冻 / 湿了冻、水道铺了多长、冲浪的速度 / 惯性 / 腾跃 / 镜头 / 触屏字、冰墙实心（射线打得到）+ 到时消失、
## 觉醒霜浪沿水道冻人、怒涛卷着走、终结收尾 + 水道冰墙清掉、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/feipu_ningshuang/kit_feipu_ningshuang.gd")
const Look := preload("res://scripts/inherit/feipu_ningshuang/look_feipu_ningshuang.gd")
const ID := "feipu_ningshuang"
const TAGS := ["fn29_look", "fn29_fall", "fn29_e", "fn29_z", "fn29_q", "fn29_r", "fn29_3c", "fn29_chain", "fn29_aw", "fn29_end", "fn29_net", "fn29_airsurf"]
const AWK := 1.3
const FOLDER := "feipu_ningshuang"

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


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _stat(k: String) -> int:
	return int((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func _fy(p: Vector3) -> float:
	return float(kit.call("floor_y", p))


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("fn29_look"):
		await _look()
	if only.has("fn29_fall"):
		await _fall_frames()
	if only.has("fn29_e"):
		await _e()
	if only.has("fn29_z"):
		await _z()
	if only.has("fn29_q"):
		await _q()
	if only.has("fn29_r"):
		await _r()
	if only.has("fn29_3c"):
		await _3c()
	if only.has("fn29_chain"):
		await _chain()
	if only.has("fn29_aw"):
		await _ae_az()
		await _aq()
	if only.has("fn29_end"):
		await _finisher()
	if only.has("fn29_net"):
		await _net()
	if only.has("fn29_airsurf"):
		await _airsurf(false)
		await _airsurf(true)
	s.call("flush")
	_say("fn29 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "FeipuNingshuangKit"
	if not ok:
		_say("fn29 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("_reset_state")
	if bool(kit.call("surf_q")):
		kit.call("_surf_end")
	(kit.get("stat") as Dictionary).clear()
	for k in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(k)
	s.call("_park", dist)
	await s.call("wait", 0.4)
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


func _lane_len() -> float:
	var t := 0.0
	for n in kit.call("lanes"):
		var a: Vector3 = n.get("a")
		var b: Vector3 = n.get("b")
		t += _flat_d(a, b)
	return t


# ---------- 空中冲浪（12-03 用户：飞天的时候放踏浪 = 特效巨大糊满屏；人在空中也要能冲浪）----------

## 飞瀑的着色器（水 / 冰 / 水珠）挂着的网格里最大的一个（世界包围盒最长边，米）；变换不是有限数记 999
func _fn_max(n: Node) -> float:
	var best := 0.0
	for ch in n.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).is_visible_in_tree():
			var mi := ch as MeshInstance3D
			var m: Variant = mi.material_override
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.resource_path.contains("feipu_ningshuang"):
				var gt := mi.global_transform
				if not (gt.origin.is_finite() and gt.basis.x.is_finite() and gt.basis.y.is_finite() and gt.basis.z.is_finite()):
					best = 999.0
				else:
					var ab := gt * mi.get_aabb()
					best = maxf(best, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)))
		best = maxf(best, _fn_max(ch))
	return best


func _airsurf(aw: bool) -> void:
	if not await _begin(aw, 14.0):
		return
	var p := player as Node3D
	var tag := "fn29_airsurf%s" % ("_aw" if aw else "")
	p.global_position += Vector3.UP * 18.0
	p.set("velocity", Vector3.ZERO)
	await s.call("wait", 0.35)
	var fy := _fy(p.global_position)
	var alt0 := p.global_position.y - fy
	player.get("air").set("target", null)
	await _press(2)
	Input.action_press("move_forward")
	var cam: Node3D = (player.get("cam") as Node).get("cam")
	var t := 0.0
	var alt_min := 999.0
	var alt_leap_top := 0.0
	var alt_after := 999.0
	var leaped := false
	var fn_big := 0.0
	var cam_low := 999.0
	var cam_near := 999.0
	var shots := {0.3: "0", 0.9: "1", 1.4: "leap", 2.2: "2", 3.0: "3"}
	var dur := 4.8 if aw else 2.9
	while t < dur:
		await s.call("wait", 0.05)
		t += 0.05
		var alt := p.global_position.y - _fy(p.global_position)
		if t > 0.3:
			alt_min = minf(alt_min, alt)
		if leaped:
			alt_leap_top = maxf(alt_leap_top, alt)
			if t > 2.2:
				alt_after = minf(alt_after, alt)
		if not leaped and t >= 1.2:
			leaped = bool(kit.call("jump_press"))
		if t >= 0.5 and Input.is_action_pressed("move_forward"):
			# 往一边打方向兜圈（怒涛 22 米/秒冲 5 秒会冲出试剑台、被放回地上）
			Input.action_release("move_forward")
			Input.action_press("move_left")
		fn_big = maxf(fn_big, maxf(_fn_max(Vfx.root), _fn_max(player.get("hero") as Node)))
		if cam != null:
			cam_low = minf(cam_low, cam.global_position.y - _fy(cam.global_position))
			cam_near = minf(cam_near, cam.global_position.distance_to(p.global_position + Vector3.UP * 0.9))
		for k: float in shots.keys():
			if absf(t - k) < 0.026:
				await _snap("%s_%s" % [tag, str(shots[k])])
	Input.action_release("move_forward")
	Input.action_release("move_left")
	var still := bool(kit.call("surf_q"))
	await s.call("wait", 0.6)
	var ok := alt_min >= alt0 - 2.0 and leaped and alt_leap_top >= alt_min + 1.0 and alt_after >= alt0 - 2.0 and fn_big < 25.0 and cam_low > 0.5
	_say("fn29 空中冲浪%s %s：起点离地 %.1f 米 · 冲浪中最低 %.1f（应 ≥ %.1f）· 跃起 %s 最高 %.1f（应比冲浪那层高 1 米以上）、落回后最低 %.1f · 最大的飞瀑网格 %.1f 米（应 < 25）· 镜头最低离地 %.1f、离人最近 %.1f · 结束时还在冲浪 %s" % [
			"（觉醒怒涛）" if aw else "", _pf(ok), alt0, alt_min, alt0 - 2.0, str(leaped), alt_leap_top, alt_after, fn_big, cam_low, cam_near, str(still)])
	s.call("flush")


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("FnBody")
	var parts := int(body.call("parts_n")) if body != null else -1
	for k in 3:
		await _snap("fn29_look_%d" % k)
		await s.call("wait", 0.25)
	_say("fn29 外形 %s：水环 + 霜晶 %d 件（应 3）" % [_pf(body != null and parts == 3), parts])
	s.call("flush")


# ---------- 飞瀑逐帧（动漫版打磨用：每 0.06 秒一张，看落下 → 砸地 → 浪花冠 → 水珠 → 剥落）----------

func _fall_frames() -> void:
	if not await _begin(false, 9.0):
		return
	await _press(0)
	# 侧面机位（tsb_show 的 _side_cam：每帧把镜头按在人侧面）：看得到整根水柱 + 落点
	var y0 := float(s.get("_yaw0"))
	s.set("_yaw0", y0 - 2.1)      # 侧面机位放到另一边（右边是触屏键，会挡住落点）
	s.set("_side_cam", true)
	var hit := false
	for k in 20:
		await s.call("wait", 0.06)
		await _snap("fn29_fall_%02d" % k)
		if _stat("fall_n") >= 1:
			hit = true
	s.set("_side_cam", false)
	s.set("_yaw0", y0)
	_say("fn29 飞瀑逐帧 %s：20 张、落地 %s" % [_pf(hit), str(hit)])
	s.call("flush")


# ---------- E 飞瀑：湿 + 水道 ----------

func _e() -> void:
	if not await _begin(false, 10.0):
		return
	var d := _d(1)
	var b1 := _u(1)
	var p0 := (player as Node3D).global_position
	await _press(0)
	await s.call("wait", 0.12)
	await _snap("fn29_e_warn")
	await s.call("wait", 0.28)
	await _snap("fn29_e_fall")
	await s.call("wait", 0.15)
	await _snap("fn29_e_land")
	await s.call("wait", 0.3)
	await _snap("fn29_e_lane")
	var got := _u(1) - b1
	var wet := bool(kit.call("is_wet", d))
	var ll := _lane_len()
	var want_len := _flat_d(p0, d.global_position)
	var want := Kit.E_U * _dk()
	_say("fn29 E %s：木桩 %.2f 单位（应 %.2f）、湿 %s、水道 %d 段共 %.1f 米（应 ≈ %.1f ± 1.5）" % [
			_pf(got >= want * 0.9 and got <= want * 1.1 and wet and absf(ll - want_len) <= 1.5), got, want, str(wet), (kit.call("lanes") as Array).size(), ll, want_len])
	s.call("flush")


# ---------- Z 凝霜刺：不湿不冻、湿了冻 ----------

func _z() -> void:
	if not await _begin(false, 5.0):
		return
	var d := _d(1)
	var b1 := _u(1)
	await _press(1)
	await s.call("wait", 0.1)
	await _snap("fn29_z_dry")
	await s.call("wait", 0.6)
	var dry := _u(1) - b1
	var dry_frz := float(kit.call("frozen_left", d))
	# 再来一遍：先 E 弄湿，再 Z
	s.call("_reset")
	kit.call("_reset_state")
	(kit.get("stat") as Dictionary).clear()
	await s.call("wait", 0.2)
	await _press(0)
	await s.call("wait", 0.8)
	var wet := bool(kit.call("is_wet", d))
	var b2 := _u(1)
	(kit.get("cds") as Array)[1] = 0.0
	await _press(1)
	await s.call("wait", 0.15)
	await _snap("fn29_z_warn")
	# 结霜 0.3 秒后才冻：等它真的冻上（最多 0.8 秒）
	var frz := 0.0
	var tz := 0.0
	while tz < 0.8 and frz <= 0.0:
		await s.call("wait", 0.05)
		tz += 0.05
		frz = float(kit.call("frozen_left", d))
	await _snap("fn29_z_frozen")
	await s.call("wait", 0.4)
	var got := _u(1) - b2
	var want := (Kit.Z_U + Kit.FRZ_U) * _dk()
	_say("fn29 Z %s：不湿 %.2f 单位（应 %.2f）、冻 %.2f 秒（应 0）· 先 E 湿 %s 再 Z：结霜后冻住 %.2f 秒（应 > 0.5）、%.2f 单位（应 %.2f）" % [
			_pf(dry >= Kit.Z_U * _dk() * 0.9 and dry <= Kit.Z_U * _dk() * 1.1 and dry_frz <= 0.0 and wet and frz > 0.5 and got >= want * 0.9 and got <= want * 1.1),
			dry, Kit.Z_U * _dk(), dry_frz, str(wet), frz, got, want])
	s.call("flush")


# ---------- Q 踏浪：冲 3 秒、撞中、身后水道 ----------

func _q() -> void:
	if not await _begin(false, 6.0):
		return
	var p := player as Node3D
	var p0 := p.global_position
	var b1 := _u(1)
	await _press(2)
	Input.action_press("move_forward")
	# 走过的路长（锁着木桩时镜头会跟着转，推「前」= 绕着木桩冲：量路长不量位移）
	var moved := 0.0
	var last := p0
	for k in 6:
		for j in 9:
			await s.call("wait", 0.05)
			moved += _flat_d(last, p.global_position)
			last = p.global_position
		await _snap("fn29_q_%d" % k)
	Input.action_release("move_forward")
	await s.call("wait", 0.5)
	var got := _u(1) - b1
	var segs := (kit.call("lanes") as Array).size()
	var wet := bool(kit.call("is_wet", _d(1)))
	_say("fn29 Q %s：冲浪 3 秒冲了 %.1f 米路（应 ≥ 30）、撞中木桩 %.2f 单位（应 %.2f）湿 %s、身后水道 %d 段（应 ≥ 10）、踏浪收了 %s" % [
			_pf(moved >= 30.0 and got >= Kit.Q_U * _dk() * 0.9 and wet and segs >= 10 and not bool(kit.call("surf_q"))), moved, got, Kit.Q_U * _dk(), str(wet), segs, str(not bool(kit.call("surf_q")))])
	s.call("flush")


# ---------- R 冰瀑天垂：冰墙实心、帘里的人湿 + 冻、4 秒后没了 ----------

func _r() -> void:
	if not await _begin(false, 6.0):
		return
	var d := _d(1)
	var b1 := _u(1)
	var p := player as Node3D
	await _press(3)
	await s.call("wait", 0.3)
	await _snap("fn29_r_0")
	await s.call("wait", 0.35)
	await _snap("fn29_r_1")
	await s.call("wait", 0.15)
	var walls: Array = kit.call("walls")
	var frz := float(kit.call("frozen_left", d))
	var got := _u(1) - b1
	# 实心：从人这边往墙那边打一条射线（层 1 = 飞行物的射线），打得到墙
	var from := p.global_position + Vector3.UP * 1.0
	var w0: Node3D = walls[0] if not walls.is_empty() else null
	var solid := false
	if w0 != null:
		var to := w0.global_position + Vector3.UP * 1.5 + (w0.global_position + Vector3.UP * 1.5 - from).normalized() * 3.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		solid = not hit.is_empty() and hit.get("collider") == w0
	await _snap("fn29_r_wall")
	await s.call("wait", 4.2)
	var gone := (kit.call("walls") as Array).is_empty()
	var want := (Kit.R_U + Kit.FRZ_U) * _dk()
	_say("fn29 R %s：冰墙 %d 堵、射线打得到 %s、帘里的木桩 %.2f 单位（应 %.2f）冻 %.2f 秒、4.2 秒后墙没了 %s" % [
			_pf(walls.size() == 1 and solid and got >= want * 0.9 and frz > 0.5 and gone), walls.size(), str(solid), got, want, frz, str(gone)])
	s.call("flush")


# ---------- 3C：踏浪冲浪 ----------

func _3c() -> void:
	if not await _begin(false, 14.0):
		return
	var cam: Node = player.get("cam")
	var p := player as Node3D
	# 背对木桩、铺一条 45 米的水道；松开锁定（锁着木桩时空战镜头会慢慢转回去，冲浪按镜头朝向走 = 跑出水道）
	player.get("air").set("target", null)
	var yaw := float(cam.get("yaw")) + PI
	cam.call("snap", yaw, CameraRig.PITCH_DEFAULT, float(cam.get("zoom")))
	await s.call("wait", 0.2)
	var f: Vector3 = cam.call("flat_forward")
	kit.call("lay_lane", p.global_position - f * 1.0, p.global_position + f * 45.0, 0, false)
	await s.call("wait", 0.15)
	var h0 := float((cam.get("req") as Dictionary)["height"])
	Input.action_press("move_forward")
	await s.call("wait", 1.0)
	var si: Dictionary = kit.call("surf_info")
	var spd := float(si["v"])
	var on := bool(si["on"])
	var alt := p.global_position.y - _fy(p.global_position)
	var hreq := float((cam.get("req") as Dictionary)["height"])
	var txt := str(kit.call("btn_text", "move"))
	var act := str(kit.call("btn_act", "move"))
	var bits := int(kit.call("net_bits"))
	await _snap("fn29_3c_run")
	# 浪尖腾跃
	kit.call("jump_press")
	var top := 0.0
	for k in 20:
		await s.call("wait", 0.05)
		top = maxf(top, p.global_position.y - _fy(p.global_position))
		if k == 6:
			await _snap("fn29_3c_jump")
	await s.call("wait", 0.25)
	var still := bool((kit.call("surf_info") as Dictionary)["on"]) and not bool((kit.call("surf_info") as Dictionary)["air"])
	# 打 90°：0.3 秒只转一点（惯性）、镜头侧倾
	var h_a := float((kit.call("surf_info") as Dictionary)["h"])
	Input.action_release("move_forward")
	Input.action_press("move_right")
	var t_a := Time.get_ticks_msec()
	var rmax := 0.0
	for k in 6:
		await s.call("wait", 0.05)
		rmax = maxf(rmax, absf(float((cam.get("req") as Dictionary)["roll"])))
	var h_b := float((kit.call("surf_info") as Dictionary)["h"])
	var el := float(Time.get_ticks_msec() - t_a) * 0.001
	await _snap("fn29_3c_turn")
	Input.action_release("move_right")
	var turned := rad_to_deg(absf(wrapf(h_b - h_a, -PI, PI)))
	# 离开水道：转出去、等冲浪收掉
	Input.action_press("move_right")
	var t := 0.0
	while bool((kit.call("surf_info") as Dictionary)["on"]) and t < 3.0:
		await s.call("wait", 0.05)
		t += 0.05
	Input.action_release("move_right")
	await s.call("wait", 0.5)
	var off := not bool((kit.call("surf_info") as Dictionary)["on"]) and int(kit.call("net_bits")) == 0
	var hv := Vector2(p.get("velocity").x, p.get("velocity").z).length()
	await _snap("fn29_3c_off")
	_say("fn29 3C 冲浪 %s：上水道推 1 秒 %.1f 米/秒（应 ≥ 12）、贴水面 %.2f 米（应 0.35 ± 0.25）、状态位 %d（应含第 17 位）" % [
			_pf(on and spd >= 12.0 and absf(alt - Kit.S_H) <= 0.25 and (bits & (1 << 17)) != 0), spd, alt, bits])
	_say("fn29 3C 腾跃 %s：跳起 %.2f 米（应 ≥ 1.5）、落回还在冲浪 %s" % [_pf(top >= 1.5 and still), top, str(still)])
	var lim := rad_to_deg(Kit.S_TURN * 1.1) * el
	_say("fn29 3C 惯性 %s：打 90° 后 %.2f 秒只转了 %.0f°（应 15° ~ 转向上限 %.0f°，2.2 弧度/秒）、镜头侧倾最大 %.3f（应 > 0.02）" % [_pf(turned >= 15.0 and turned <= lim and turned < 80.0 and rmax > 0.02), el, turned, lim, rmax])
	_say("fn29 3C 镜头 %s：取景高度 %.2f → %.2f（应压低 ≤ −0.2）" % [_pf(hreq <= -0.2 and h0 > -0.05), h0, hreq])
	_say("fn29 3C 触屏 %s：「飞」写「%s」发「%s」（应 跃 / jump）" % [_pf(txt == "跃" and act == "jump"), txt, act])
	_say("fn29 3C 离道 %s：离开水道 %.2f 秒后冲浪收掉 %s、0.5 秒后横向速度 %.1f（正常空战 ≤ 11）" % [_pf(off and t < 2.5 and hv <= 11.5), t, str(off), hv])
	s.call("flush")


# ---------- 串联：E 湿 + 水道 → 顺着水道冲过去 → Z 冻住 ----------

func _chain() -> void:
	if not await _begin(false, 11.0):
		return
	var d := _d(1)
	var b1 := _u(1)
	await _press(0)
	await s.call("wait", 0.65)
	Input.action_press("move_forward")
	await s.call("wait", 0.55)
	var surfed := bool((kit.call("surf_info") as Dictionary)["on"])
	await _snap("fn29_chain_0")
	Input.action_release("move_forward")
	await _press(1)
	await s.call("wait", 0.1)
	await _snap("fn29_chain_1")
	var frz := 0.0
	var tz := 0.0
	while tz < 0.8 and frz <= 0.0:
		await s.call("wait", 0.05)
		tz += 0.05
		frz = float(kit.call("frozen_left", d))
	await _snap("fn29_chain_2")
	await s.call("wait", 0.5)
	var got := _u(1) - b1
	var want := (Kit.E_U + Kit.Z_U + Kit.FRZ_U) * _dk()
	_say("fn29 串联 %s：E 后顺水道冲浪 %s、Z 冻住 %.2f 秒、合计 %.2f 单位（应 ≥ %.2f）、冰道 %d 段" % [
			_pf(surfed and frz > 0.4 and got >= want * 0.9), str(surfed), frz, got, want, _stat("iced")])
	s.call("flush")


# ---------- 觉醒 E 天河倒悬 + 觉醒 Z 万里凝霜（沿水道冻人）----------

func _ae_az() -> void:
	if not await _begin(true, 9.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	await _press(0)
	for k in 3:
		await s.call("wait", 0.18)
		await _snap("fn29_ae_%d" % k)
	await s.call("wait", 0.5)
	var mx := 0.0
	var wet_n := 0
	for i in 3:
		mx = maxf(mx, _u(i) - float(bs[i]))
		if bool(kit.call("is_wet", _d(i))):
			wet_n += 1
	var segs := (kit.call("lanes") as Array).size()
	var cap := Kit.AE_CAP * AWK * _dk()
	_say("fn29 觉醒 E %s：三道瀑布（间隔 4 米，站着不动的人吃一道）、挨得最多的一根 %.2f 单位（应 ≥ %.2f、≤ 封顶 %.2f）、湿了 %d 根、水道 %d 段（应 ≥ 3）、瀑布落地 %d 次（应 3）" % [
			_pf(mx >= Kit.AE_U * AWK * _dk() * 0.9 and mx <= cap + 0.02 and wet_n >= 1 and segs >= 3 and _stat("fall_n") == 3), mx, Kit.AE_U * AWK * _dk(), cap, wet_n, segs, _stat("fall_n")])
	s.call("flush")
	# 觉醒 Z：霜浪沿这些水道跑一遍
	(kit.get("stat") as Dictionary).clear()
	var bz := [_u(0), _u(1), _u(2)]
	await _press(1)
	for k in 3:
		await s.call("wait", 0.15)
		await _snap("fn29_az_%d" % k)
	await s.call("wait", 0.5)
	var ice := 0
	var all_n := 0
	for n in kit.call("lanes"):
		all_n += 1
		if int(n.get("kind")) == 1:
			ice += 1
	var frz_n := 0
	var zmx := 0.0
	for i in 3:
		if float(kit.call("frozen_left", _d(i))) > 0.0:
			frz_n += 1
		zmx = maxf(zmx, _u(i) - float(bz[i]))
	_say("fn29 觉醒 Z %s：水道 %d 段全变冰 %d、沿道冻住 %d 根（应 ≥ 1）、挨得最多的一根 %.2f 单位（应 ≥ %.2f）" % [
			_pf(all_n > 0 and ice == all_n and frz_n >= 1 and zmx >= Kit.AZ_U * AWK * _dk() * 0.85), all_n, ice, frz_n, zmx, Kit.AZ_U * AWK * _dk()])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 6.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	var homes := [_d(0).global_position, _d(1).global_position, _d(2).global_position]
	await _press(2)
	Input.action_press("move_forward")
	for k in 6:
		await s.call("wait", 0.5)
		await _snap("fn29_aq_%d" % k)
	Input.action_release("move_forward")
	await s.call("wait", 2.4)
	var mx := 0.0
	var carried := 0.0
	for i in 3:
		mx = maxf(mx, _u(i) - float(bs[i]))
		carried = maxf(carried, _flat_d(homes[i], _d(i).global_position))
	var cap := (Kit.AQ_TU * float(Kit.AQ_MAX) + Kit.AQ_CRASH_U + Kit.Q_U) * AWK * _dk()
	_say("fn29 觉醒 Q %s：怒涛把木桩卷着走了 %.1f 米（应 ≥ 5）、挨得最多的一根 %.2f 单位（应 > 0、≤ %.2f）、收尾大浪 %d" % [
			_pf(carried >= 5.0 and mx > 0.1 and mx <= cap + 0.02 and _stat("aq_crash") == 1), carried, mx, cap, _stat("aq_crash")])
	s.call("flush")


# ---------- 觉醒 R 冰河纪 = 终结 ----------

## 用某个脚本的节点还有几个（按脚本数，不按名字：同名兄弟会被改名）
func _count(script_file: String) -> int:
	var n := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc is Script and str((sc as Script).resource_path).ends_with(script_file) and not (c as Node).is_queued_for_deletion():
			n += 1
	return n


func _finisher() -> void:
	if not await _begin(true, 6.0):
		return
	kit.call("lay_lane", (player as Node3D).global_position, _d(1).global_position, 0, true)
	var b1 := _u(1)
	await _press(3)
	await s.call("wait", 0.4)
	await _snap("fn29_end_0")
	await s.call("wait", 0.35)
	var frz := float(kit.call("frozen_left", _d(1)))
	await _snap("fn29_end_1")
	var t := 0.0
	while _stat("ar_hit") + _stat("ar_miss") < 1 and t < 2.0:
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.03)
	await _snap("fn29_end_hit")
	await s.call("wait", 0.25)
	await _snap("fn29_end_after")
	var got := _u(1) - b1
	var fr: Node = player.get("fruit")
	t = 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 0.8)
	var lanes_left := _count("fn_lane.gd")
	var want := Kit.AR_U * AWK * _dk()
	_say("fn29 终结 %s：水漫后冻住 %.2f 秒、中间木桩 %.2f 单位（应 ≥ %.2f）、传承收掉 %s、水道剩 %d（应 0）" % [
			_pf(frz > 0.5 and got >= want * 0.9 and not bool(fr.get("active")) and lanes_left == 0), frz, got, want, str(not bool(fr.get("active"))), lanes_left])
	s.call("flush")


# ---------- 远端视角 ----------

## 远端画面留下的节点（FnSpray 不算：本机自己腰上的水环一直在滴水，滴下的水珠 0.9 秒内自己没）
func _count_fn() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and not (c is MultiMeshInstance3D) and _mine(c):
			n += 1
	return n

## 这一枚自己的特效节点（Vfx.root 下的直接子节点）：脚本在本传承的文件夹里、或者（往下三层内）有网格用了本传承的着色器。
## 不按名字数：同名的兄弟节点会被 Godot 改名成 @MeshInstance3D@123 这种
func _mine(n: Node, depth := 0) -> bool:
	var sc: Variant = n.get_script()
	if sc is Script and str((sc as Script).resource_path).contains(FOLDER):
		return true
	if n is GeometryInstance3D:
		var m: Variant = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null and str((m as ShaderMaterial).shader.resource_path).contains(FOLDER):
			return true
	if depth < 3:
		for c in n.get_children():
			if _mine(c, depth + 1):
				return true
	return false



func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := _fy(c)
	var g := Vector3(c.x, gy, c.z)
	var holder := Node3D.new()
	_d(1).get_parent().add_child(holder)
	holder.global_position = g - side * 4.0
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	holder.add_child(vh)
	Look.attach_half(vh, false)
	await s.call("wait", 0.6)
	var body := vh.get_node_or_null("FnBody")
	var body_ok := body != null and int(body.call("parts_n")) == 3
	Look.set_form(vh, true, false)
	await s.call("wait", 0.3)
	var form_ok := bool(body.call("surfing")) if body != null else false
	await _snap("fn29_net_form")
	Look.set_form(vh, false, false)
	var vc := vh.global_position + Vector3.UP * 1.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_FALL, g + side * 3.0, Vector3.UP, 26.0 + 100.0 * 7.0],
		[0.5, Kit.FX_LANE, g - side * 4.0, side * 3.0, 0.0 + 10.0 * 2.0],
		[0.2, Kit.FX_LANE, g - side * 4.0, side * 3.0, 1.0 + 10.0 * 2.0],
		[0.3, Kit.FX_WET, c, Vector3.UP, 0.0 + 10.0 * 15.0],
		[0.3, Kit.FX_FROST, vc, f * 9.0, 25.0],
		[0.2, Kit.FX_WET, c, Vector3.UP, 1.0 + 10.0 * 3.0],
		[0.3, Kit.FX_WET, c, Vector3.UP, 2.0 + 10.0 * 10.0],
		[0.3, Kit.FX_RAISE, vc, f, 0.0],
		[0.3, Kit.FX_CURTAIN, g + f * 3.0, f, 12.0 + 100.0 * 5.0],
		[0.5, Kit.FX_WALL, g + f * 3.0, f, 12.0 + 100.0 * 2.0],
		[0.3, Kit.FX_WAVE, vc, f, 2.0 + 10.0 * 2.0],
		[0.3, Kit.FX_SPLASH, g - side * 2.0, Vector3.UP, 2.5],
		[0.4, Kit.FX_FLOOD, g + f * 6.0, Vector3.UP, 8.0],
		[1.2, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count_fn())
		if int(e[1]) in [Kit.FX_FALL, Kit.FX_FROST, Kit.FX_WALL, Kit.FX_WAVE, Kit.FX_FLOOD, Kit.FX_WET]:
			await s.call("wait", 0.1)
			await _snap("fn29_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.5)
	var left := _count_fn()
	if left > 0:
		var names: Array = []
		for cn in Vfx.root.get_children():
			if not (cn as Node).is_queued_for_deletion() and not (cn is MultiMeshInstance3D) and _mine(cn):
				var info := str(cn.name)
				if cn is MeshInstance3D:
					var mm: Variant = (cn as MeshInstance3D).material_override
					var sh := str((mm as ShaderMaterial).shader.resource_path) if mm is ShaderMaterial and (mm as ShaderMaterial).shader != null else "-"
					var age: Variant = (mm as ShaderMaterial).get_shader_parameter("age") if mm is ShaderMaterial else null
					var foam: Variant = (mm as ShaderMaterial).get_shader_parameter("foam") if mm is ShaderMaterial else null
					info += " %s mesh=%s age=%s foam=%s pos=%s scale=%s" % [sh.get_file(), str((cn as MeshInstance3D).mesh.get_class() if (cn as MeshInstance3D).mesh != null else "-"), str(age), str(foam), str((cn as Node3D).global_position), str((cn as Node3D).scale)]
				names.append(info)
		_say("fn29 远端 还剩：%s" % str(names))
	var gone := vh.get_node_or_null("FnBody") == null
	holder.queue_free()
	_say("fn29 远端 %s：木偶外形 %s · 冲浪浪板 %s · 远端画面 %d 条放完（同时最多 %d 个节点）· 3.5 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and peak >= 3 and left == 0 and gone), str(body_ok), str(form_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")

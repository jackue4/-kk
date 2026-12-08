extends RefCounted
## 雷神宙斯走查分片 lz48_m1（2026-12-07）：普攻「雷霆五式」S1~S5 + 输入缓冲（模块 lz_m1.gd；DESIGN 第四节）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_m1 --v2 -- --tsb-show=yujian --tsb-only=lz48_m1 --touch
## 全部走真实输入口：点按 = player.air.press_attack()；按住 = Input.action_press("attack") + press_attack()，松手 = action_release + kit.m1_release()；
## 摇杆 = Input.action_press("move_*", 力度)。时刻读模块的 marks（[名字, kit.now() 真实秒, air._t, 附带]），伤害量木桩掉的血 ÷ 英雄基数。
## 量的东西（每条一行 `lz48 m1-<名> PASS/FAIL：量到的数`）：
##   一、整套（12 米、不截图，量时刻）：点按离脚 · S1 命中 / 插矛 · S2 蓄 / 冲 / 位移 · S3 五下的时刻和单位 · S4 缺省方向 / 后撤 ·
##       S5 真实 0.26 秒 / 慢动作 / 命中 / 链电 · 整套时长 · 按钮换字和镜头请求
##   二、沉身停留（按住 0.20 秒松手）· 按满 0.24 秒转蓄力
##   三、连拍 + 飞行中锁存（矛还在飞就按第二下）
##   四、短版 S2（4 米）+ S4 窗口内（S3 收完 0.15 秒按）· 窗口外（0.45 秒按 = 新的一轮 S1）
##   五、S4 摇杆方向（左）+ S5 悬矛 0.5 秒松手 · S4 回拉 = 上挑 + 自己后翻
##   六、S5 悬到自动出手 + 推摇杆换靶 + 链电
##   七、打真人（扮真人的木桩）：不动时间、S4 仰角夹住、S5 不链电 · 到位时不在硬直 = 补架势 · 架势中目标跑了 = 拔空
##   八、S5 凝矛被打断：慢动作当场放掉
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const STICKS := ["move_left", "move_right", "move_forward", "move_back"]
const TOL := 0.12              # 伤害的相对误差

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var m: Variant                 # lz_m1 模块对象
var dk := 1.0
var f0 := Vector3.FORWARD      # 场地的「前」（玩家出生点 → 中间木桩）
var s0 := Vector3.RIGHT
var _extra: Array = []


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 m1-%s %s：%s" % [name, w._pf(ok), got])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now())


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


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _near(a: float, b: float, tol := TOL) -> bool:
	return absf(a - b) <= maxf(absf(b) * tol, 0.004)


func _in(v: float, lo: float, hi: float) -> bool:
	return v >= lo and v <= hi


func _mi(name: String, from := 0) -> int:
	var mk: Array = m.marks
	for i in range(from, mk.size()):
		if str((mk[i] as Array)[0]) == name:
			return i
	return -1


func _mk(name: String, from := 0) -> Array:
	var i := _mi(name, from)
	return (m.marks[i] as Array) if i >= 0 else []


func _wait_mark(name: String, max_sec: float, from := 0) -> Array:
	await _until(func() -> bool: return _mi(name, from) >= 0, max_sec)
	return _mk(name, from)


func _t(mark: Array) -> float:
	return float(mark[1]) if mark.size() >= 2 else -1.0


func _d(mark: Array) -> Dictionary:
	return (mark[3] as Dictionary) if mark.size() >= 4 else {}


func _tap() -> void:
	player.air.press_attack()


func _press_hold() -> void:
	Input.action_press("attack")
	player.air.press_attack()


func _let_go() -> void:
	if Input.is_action_pressed("attack"):
		Input.action_release("attack")
		kit.call("m1_release")


func _stick(v: Vector2) -> void:
	_stick_off()
	if v.x < -0.01:
		Input.action_press("move_left", minf(-v.x, 1.0))
	elif v.x > 0.01:
		Input.action_press("move_right", minf(v.x, 1.0))
	if v.y < -0.01:
		Input.action_press("move_forward", minf(-v.y, 1.0))
	elif v.y > 0.01:
		Input.action_press("move_back", minf(v.y, 1.0))


## 把摇杆推向世界方向 dir（按镜头偏航换算）
func _stick_world(dir: Vector3) -> void:
	var b := Basis(Vector3.UP, float(player.cam.yaw))
	var loc := b.inverse() * Vector3(dir.x, 0.0, dir.z).normalized()
	_stick(Vector2(loc.x, loc.z))


func _stick_off() -> void:
	for a: String in STICKS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _chg() -> Variant:
	return (kit._mods as Dictionary).get("charge")


func _chg_busy() -> bool:
	var c: Variant = _chg()
	return c != null and c.has_method("busy") and bool(c.busy())


func _dummy(pos: Vector3, as_player: bool) -> Node3D:
	var d: Node3D = s.call("_gulp_dummy", pos, as_player)
	_extra.append(weakref(d))
	return d


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


## 回到干净的起点：传承开着、主矛在手、站在中间木桩正前方 dist 米（沿场地的前后方向，镜头也摆正）、锁着它
func _setup(dist: float) -> bool:
	_let_go()
	_stick_off()
	s.call("_reset")
	if not await w._keep(false):
		return false
	kit = w.kit
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	m = (kit._mods as Dictionary).get("m1")
	if m == null:
		_a("模块", false, "kit._mods 里没有 m1")
		return false
	await _until(func() -> bool: return not _chg_busy(), 4.0)
	await _until(func() -> bool: return Engine.time_scale > 0.99, 1.5)
	s.call("_park", dist)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK) or str(player.air.move_id) != IDS.MV_EAT, 3.0)
	if int(player.air.state) == int(player.air.A.ATTACK):
		player.air._to_idle()
	if _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	if kit.ledger != null:
		kit.ledger.clear()
	kit.hold_life(false)
	var d1: Node3D = w._d(1)
	var yaw := atan2(-f0.x, -f0.z)
	player.global_position = (d1.get("home") as Vector3) - f0 * dist + Vector3(0.0, 0.6, 0.0)
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	player.air.target = d1
	await _frames(3)
	m.clear()
	m.marks.clear()
	dk = float(fr.call("dmg_k", false))
	return true


# ================================================================ 一整套的驱动

## o：dist 起手距离 · tgt 打谁（缺省中间木桩）· early 矛还在飞就按第二下 · late 插上后等这么久再按第二下 ·
##    stop = "s3"（不按 S4，等 S3 收完就返回）· stick = "left" / "back"（S4 判定前推着摇杆）· hold = S5 起按住多久（秒；99 = 一直按到自动出手；缺省点按）·
##    retarget 悬矛时把摇杆推向这个节点 · abort_s5 凝矛到一半打断 · flee 补架势时把目标挪走 · snap 连拍的名字前缀（空 = 不拍，量时刻的那几趟都不拍）
func _combo(o: Dictionary) -> Dictionary:
	var r := {"ok": false, "why": ""}
	var dist := float(o.get("dist", 12.0))
	if not await _setup(dist):
		r["why"] = "setup"
		return r
	var ds: Array = [w._d(0), w._d(1), w._d(2)]
	var tgt: Node3D = o.get("tgt", ds[1])
	var tag := str(o.get("snap", ""))
	if tgt != ds[1]:
		var tp := tgt.global_position - f0 * dist
		player.global_position = Vector3(tp.x, player.global_position.y, tp.z)
		player.air.target = tgt
		await _frames(2)
	var l0: Array = [_lost(ds[0]), _lost(ds[1]), _lost(ds[2])]
	var lt0 := _lost(tgt)
	r["d_start"] = Proj.aim_of(tgt).distance_to(player.center())
	# ---- S1
	_tap()
	var lv := await _wait_mark("s1_leave", 1.0)
	if lv.is_empty():
		r["why"] = "S1 没离脚"
		return r
	if bool(o.get("early", false)):
		_tap()
	var h1 := await _wait_mark("s1_hit", 1.5)
	if h1.is_empty():
		r["why"] = "S1 没命中（主矛 %s）" % _stn()
		return r
	await _until(func() -> bool: return _st() == IDS.SP_IN_FOE, 1.0)
	r["st_s1"] = _stn()
	r["host_ok"] = kit.spear_info().get("host") == tgt
	r["u_s1"] = _lost(tgt) - lt0
	if tag != "":
		await s.call("snap", tag + "_1")
	if float(o.get("late", 0.0)) > 0.0:
		await _sleep(float(o["late"]))
	# ---- S2
	if not bool(o.get("early", false)):
		_tap()
	var st2 := await _wait_mark("s2_start", 1.0)
	if st2.is_empty():
		r["why"] = "S2 没起手（主矛 %s）" % _stn()
		return r
	await _frames(4)
	r["cam_s2"] = (m.cam() as Dictionary).duplicate()
	if tag != "":
		await s.call("snap", tag + "_2")
	var go := await _wait_mark("s2_go", 1.0)
	await _frames(1)
	r["cam_rush"] = (m.cam() as Dictionary).duplicate()
	if tag != "":
		await s.call("snap", tag + "_3")
	var ar := await _wait_mark("s2_arrive", 1.0)
	if go.is_empty() or ar.is_empty():
		r["why"] = "S2 没到位"
		return r
	if tag != "":
		await s.call("snap", tag + "_4")
	if bool(o.get("flee", false)):
		await _wait_mark("s2_stance", 0.5)
		tgt.position += s0 * -9.0
		await _wait_mark("pull_miss", 1.0)
		r["ok"] = true
		return r
	# ---- S3
	var k1 := await _wait_mark("s3_1", 1.5)
	r["st_s3"] = _stn()
	r["btn_s3"] = str(m.btn_text("attack"))
	r["ring_s3"] = (m.btn_ring("attack") as Array).size()
	if tag != "":
		await s.call("snap", tag + "_5")
	var k2 := await _wait_mark("s3_2", 1.0)
	if k1.is_empty() or k2.is_empty():
		r["why"] = "S3 没打出来"
		return r
	if str(o.get("stop", "")) == "s3":
		await _wait_mark("s3_end", 1.5)
		r["u_tgt"] = _lost(tgt) - lt0
		r["ok"] = _mi("s3_end") >= 0
		return r
	# ---- S4（S3 里就按：锁存到取消点）
	match str(o.get("stick", "")):
		"left":
			_stick(Vector2(-1.0, 0.0))
		"back":
			_stick(Vector2(0.0, 1.0))
	var hold := float(o.get("hold", -1.0))
	if hold > 0.0:
		_press_hold()
	else:
		_tap()
	var k4 := await _wait_mark("s3_4", 1.5)
	if tag != "":
		await s.call("snap", tag + "_6")
	var kick := await _wait_mark("s4_kick", 1.5)
	r["stick_wd"] = kit.stick_dir(true)
	_stick_off()
	if k4.is_empty() or kick.is_empty():
		r["why"] = "S4 没踢出来"
		_let_go()
		return r
	if tag != "":
		await s.call("snap", tag + "_7")
	var bk := await _wait_mark("s4_back", 1.0)
	var s5 := await _wait_mark("s5_start", 0.5)
	if bk.is_empty() or s5.is_empty():
		r["why"] = "S5 没起手"
		_let_go()
		return r
	if tag != "":
		await s.call("snap", tag + "_8")
	# ---- S5：凝矛 / 悬矛
	var t5 := _t(s5)
	var ts_min := 9.0
	var rt_node: Variant = o.get("retarget")
	var rt_done := false
	var aborted := false
	var shot := false
	while _mi("s5_fire") < 0 and _now() - t5 < 2.0:
		ts_min = minf(ts_min, Engine.time_scale)
		var el := _now() - t5
		if not r.has("btn_s5") and el > 0.1:
			r["btn_s5"] = str(m.btn_text("attack"))
			r["ring_s5"] = (m.btn_ring("attack") as Array).size()
			r["cam_s5"] = (m.cam() as Dictionary).duplicate()
		if bool(o.get("abort_s5", false)) and el >= 0.12 and not aborted:
			aborted = true
			r["ts_abort"] = Engine.time_scale
			player.air._to_idle()
			break
		if rt_node != null and not rt_done and _mi("s5_hover") >= 0:
			if _mi("s5_retarget") >= 0:
				rt_done = true
				_stick_off()
			else:
				_stick_world(Proj.aim_of(rt_node as Node3D) - player.center())
		if hold > 0.0 and hold < 9.0 and el >= hold:
			_let_go()
		if tag != "" and not shot and el >= 0.16:
			shot = true
			await s.call("snap", tag + "_9")
		await s.get_tree().process_frame
	_stick_off()
	r["ts_min"] = ts_min
	if aborted:
		var t_ab := _now()
		await _until(func() -> bool: return Engine.time_scale > 0.99, 1.0)
		r["ts_back"] = _now() - t_ab
		await _frames(2)
		r["ph_after"] = int(m._ph)
		r["fired"] = _mi("s5_fire") >= 0
		r["ok"] = true
		return r
	var fire := _mk("s5_fire")
	_let_go()
	if fire.is_empty():
		r["why"] = "S5 没出手"
		return r
	if tag != "":
		await s.call("snap", tag + "_10")
	var t_f := _now()
	await _until(func() -> bool: return _mi("s5_hit") >= 0 or _mi("s5_miss") >= 0, 1.5)
	# 雷矛命中的这一刻先量一次：S4 留下的雷影（lz_blink）跟着掷的影矛要出手后 VOLLEY_T 秒才到，另算
	r["u_hit"] = _lost(tgt) - lt0
	r["u_d_hit"] = [_lost(ds[0]) - float(l0[0]), _lost(ds[1]) - float(l0[1]), _lost(ds[2]) - float(l0[2])]
	if tag != "":
		await s.call("snap", tag + "_11")
	await _until(func() -> bool: return Engine.time_scale > 0.99, 1.0)
	r["ts_back"] = _now() - t_f
	await _until(func() -> bool: return _now() - t_f >= IDS.VOLLEY_T + 0.25, 1.5)
	r["u_tgt"] = _lost(tgt) - lt0
	r["u_vol"] = float(r["u_tgt"]) - float(r["u_hit"])
	r["u_d"] = [_lost(ds[0]) - float(l0[0]), _lost(ds[1]) - float(l0[1]), _lost(ds[2]) - float(l0[2])]
	r["ok"] = true
	return r


func _fail(name: String, r: Dictionary) -> bool:
	if bool(r.get("ok", false)):
		return false
	_a(name, false, "这一趟没走完：%s" % str(r.get("why", "")))
	return true


## 命中之后多掉的血是不是整数道影矛（0~3 道，每道 VOLLEY_U × 熟练；打真人是 VOLLEY_U_REAL）
func _vol_ok(extra: float) -> bool:
	for n in 4:
		if absf(extra - float(n) * IDS.VOLLEY_U * dk) < 0.02 * dk:
			return true
	return false


func _chain_n() -> int:
	var n := 0
	for e: Array in m.marks:
		if str(e[0]) == "s5_chain" and int((e[3] as Dictionary).get("res", -1)) >= 0:
			n += 1
	return n


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	var d0: Node3D = w._d(0)
	var d2: Node3D = w._d(2)
	s0 = ((d2.get("home") as Vector3) - (d0.get("home") as Vector3))
	s0.y = 0.0
	s0 = s0.normalized()
	f0 = Vector3.UP.cross(s0).normalized()
	await _t_full()
	await _t_hold()
	await _t_to_charge()
	await _t_film()
	await _t_short()
	await _t_window_out()
	await _t_stick()
	await _t_up()
	await _t_hover()
	await _t_real()
	await _t_stance()
	await _t_abort()
	_let_go()
	_stick_off()
	_free_extra()
	# 12-08 回归（用户：「移动端背后的闪电装饰会突然扭曲一下然后恢复」）：整套普攻打下来，雷冠落后头部的最大角度 / 距离
	var rig: Variant = (load("res://scripts/inherit/leishen_zeus/look_leishen_zeus.gd") as GDScript).call("_rig_of", player)
	if rig != null:
		var lp: Vector2 = rig.get("lag_peak")
		_a("雷冠跟头", lp.x <= 9.0 and lp.y <= 0.13, "整套普攻里雷冠朝向最多落后 %.1f°（≤ 9，原来 100° 多）、位置最多落后 %.2f 米（≤ 0.13，原来 0.7）" % [lp.x, lp.y])
	if kit != null and _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	s.call("flush")


# ---------------------------------------------------------------- 一、整套（量时刻，不截图）

func _t_full() -> void:
	var r := await _combo({"dist": 12.0})
	if _fail("整套", r):
		return
	var press := _mk("press")
	var lv := _mk("s1_leave")
	var h1 := _mk("s1_hit")
	var d1: Node3D = w._d(1)
	# 点按离脚
	var t_lv := _t(lv) - _t(press)
	_a("点按离脚", _in(t_lv, 0.25, IDS.S1_LEAVE + 0.06) and float(lv[2]) >= IDS.S1_LEAVE - 0.001 and float(lv[2]) <= IDS.S1_LEAVE + 0.06,
		"按下 → 矛离脚 真实 %.3f 秒（应 %.2f，没有输入延迟），离脚时招式时间轴 %.3f" % [t_lv, IDS.S1_LEAVE, float(lv[2])])
	# S1 命中
	var fly_t := _t(h1) - _t(lv)
	var fly_d := (_d(lv)["from"] as Vector3).distance_to(_d(h1)["pos"] as Vector3)
	_a("S1命中", _near(float(r["u_s1"]), IDS.S1_U * dk) and str(r["st_s1"]) == "IN_FOE" and bool(r["host_ok"]) and _in(fly_t, fly_d / IDS.S1_SPEED - 0.04, fly_d / IDS.S1_SPEED + 0.06),
		"木桩掉 %.3f 单位（应 %.3f = %.2f × 熟练 %.2f），主矛 %s、宿主是它 %s；飞 %.1f 米用了 %.3f 秒（%.0f 米 / 秒应 %.3f），麻痹 %.2f 秒" % [
		float(r["u_s1"]), IDS.S1_U * dk, IDS.S1_U, dk, str(r["st_s1"]), str(r["host_ok"]), fly_d, fly_t, IDS.S1_SPEED, fly_d / IDS.S1_SPEED, float(_d(h1)["para"])])
	# S2
	var st2 := _mk("s2_start")
	var go := _mk("s2_go")
	var ar := _mk("s2_arrive")
	var sd := _d(st2)
	var chg_t := _t(go) - _t(st2)
	var rush_t := _t(ar) - _t(go)
	var want_rush := clampf(float(sd["dist"]) / IDS.S2_SPEED, IDS.S2_MIN, IDS.S2_MAX)
	var moved := float(_d(ar)["moved"])
	var gap := float(_d(ar)["gap"])
	_a("S2蓄冲", not bool(sd["short"]) and _in(chg_t, IDS.S2_CHARGE - 0.04, IDS.S2_CHARGE + 0.06 + IDS.S1_HIT_STOP)      # 12-07：S1 命中顿帧会落在蓄的那段里（真实时间多出来）
		 and _in(rush_t, want_rush - 0.03, want_rush + 0.06)
		and absf(moved - (float(sd["dist"]) - IDS.S2_STOP_DIST)) < 0.6 and _in(gap, IDS.S2_STOP_DIST - 0.3, IDS.S2_STOP_DIST + 0.3),
		"起手距离 %.1f 米（完整版）：蓄 %.3f 秒（应 %.2f），冲 %.3f 秒（应 %.3f），位移 %.2f 米（应 ≈ %.2f），到位时离他 %.2f 米（应 %.1f）" % [
		float(sd["dist"]), chg_t, IDS.S2_CHARGE, rush_t, want_rush, moved, float(sd["dist"]) - IDS.S2_STOP_DIST, gap, IDS.S2_STOP_DIST])
	var c2: Dictionary = r["cam_s2"]
	var c3: Dictionary = r["cam_rush"]
	_a("S2镜头", c2.has("fov") and float(c2["fov"]) < 0.0 and c2.has("dist") and c3.has("fov") and float(c3["fov"]) > 0.0 and c3.has("lag") and not c2.has("focus"),
		"蓄 %s；冲 %s（不带 focus）" % [str(c2), str(c3)])
	# S3
	var ts: Array = []
	var us: Array = []
	var s3_ok := true
	var u3 := 0.0
	for i in IDS.S3_T.size():
		var k := _mk("s3_%d" % i)
		if k.is_empty():
			s3_ok = false
			break
		ts.append("%.3f" % float(k[2]))
		us.append("%.2f" % float(_d(k)["u"]))
		u3 += float(_d(k)["u"])
		if float(k[2]) < float(IDS.S3_T[i]) - 0.001 or float(k[2]) > float(IDS.S3_T[i]) + 0.055 or not _near(float(_d(k)["u"]), float(IDS.S3_U[i]), 0.02):
			s3_ok = false
	var k0 := _mk("s3_0")
	var k4 := _mk("s3_4")
	var real3 := _t(k4) - _t(k0) if not k0.is_empty() and not k4.is_empty() else -1.0
	_a("S3五下", s3_ok and str(r["st_s3"]) == "HAND" and _near(u3, 1.25, 0.02),
		"招式时间轴 %s（应 %s），每下单位 %s（应 %s，合计 %.2f），第一下拔出后主矛 %s；第一下到第五下真实 %.3f 秒（含顿帧）" % [
		" / ".join(ts), str(IDS.S3_T), " / ".join(us), str(IDS.S3_U), u3, str(r["st_s3"]), real3])
	# S4
	var s4 := _mk("s4_start")
	var kick := _mk("s4_kick")
	var bk := _mk("s4_back")
	var kd := _d(kick)
	var dir: Vector3 = kd["dir"]
	var bf: Vector3 = kd["bf"]
	var off := rad_to_deg(Vector3(dir.x, 0.0, dir.z).normalized().angle_to(bf))
	var want_y := IDS.S4_UP / sqrt(1.0 + IDS.S4_UP * IDS.S4_UP)
	var back_dir: Vector3 = ((_d(bk)["at"] as Vector3) - (_d(bk)["from"] as Vector3))
	var back_dot := Vector3(back_dir.x, 0.0, back_dir.z).normalized().dot(-Vector3(dir.x, 0.0, dir.z).normalized())
	_a("S4缺省", _in(float(_d(s4)["at"]), IDS.S3_CANCEL - 0.001, IDS.S3_CANCEL + 0.06) and not bool(kd["pushed"]) and not bool(kd["up"]) and off < 25.0
		and absf(dir.y - want_y) < 0.01 and _near(float(kd["u"]), IDS.S4_U, 0.02) and _in(float(_d(bk)["moved"]), IDS.S4_BACK - 0.5, IDS.S4_BACK + 0.3) and back_dot > 0.98,
		"S3 里按的攻锁存到 %.3f 出手（取消点 %.2f）；没推摇杆：方向 = 镜头水平前方（和「我→他」差 %.1f°）+ 上扬 y %.3f（应 %.3f），%.2f 单位；自己朝反方向后撤 %.2f 米（应 %.1f，方向点积 %.3f）" % [
		float(_d(s4)["at"]), IDS.S3_CANCEL, off, dir.y, want_y, float(kd["u"]), float(_d(bk)["moved"]), IDS.S4_BACK, back_dot])
	# S5
	var s5 := _mk("s5_start")
	var fire := _mk("s5_fire")
	var hit := _mk("s5_hit")
	var form_t := _t(fire) - _t(s5)
	_a("S5凝矛", bool(_d(s5)["slow"]) and _in(form_t, IDS.S5_FORM - 0.03, IDS.S5_FORM + 0.05) and float(r["ts_min"]) <= float(IDS.S5_SLOW[0]) + 0.05 and float(r["ts_back"]) <= 0.4
		and not bool(_d(fire)["hover"]),
		"凝矛真实 %.3f 秒（应 %.2f；模块自己记的 %.3f）；期间世界最慢 %.2f 倍（应 %.2f），出手后 %.2f 秒内回到 1 倍" % [
		form_t, IDS.S5_FORM, float(_d(fire)["rt"]), float(r["ts_min"]), float(IDS.S5_SLOW[0]), float(r["ts_back"])])
	var ud: Array = r["u_d"]
	var hit_ok := not hit.is_empty() and _near(float(_d(hit).get("u", 0.0)), IDS.S5_U, 0.02)
	_a("S5链电", hit_ok and int(_d(hit).get("chain", 0)) == IDS.S5_CHAIN_N and _chain_n() == IDS.S5_CHAIN_N and _near(float(ud[0]), IDS.S5_CHAIN_U * dk) and _near(float(ud[2]), IDS.S5_CHAIN_U * dk),
		"雷矛命中 %.2f 单位（应 %.1f）；链电弹了 %d 个（应 %d）：左桩掉 %.3f、右桩掉 %.3f（各应 %.3f = %.1f × 熟练）" % [
		float(_d(hit).get("u", 0.0)) if not hit.is_empty() else -1.0, IDS.S5_U, _chain_n(), IDS.S5_CHAIN_N, float(ud[0]), float(ud[2]), IDS.S5_CHAIN_U * dk, IDS.S5_CHAIN_U])
	var all_u := IDS.S1_U + 1.25 + IDS.S4_U + IDS.S5_U
	var total := (_t(hit) if not hit.is_empty() else _t(fire)) - _t(press)
	_a("整套", _near(float(r["u_hit"]), all_u * dk) and _vol_ok(float(r["u_vol"])) and _in(total, 2.2, 3.7),
		"到 S5 命中为止中间木桩合计掉 %.3f 单位（应 %.3f = %.2f × 熟练 %.2f）；第一下按下 → S5 命中 真实 %.2f 秒；之后雷影的影矛另补 %.3f（每道 %.2f × 熟练，归 lz_blink）" % [
		float(r["u_hit"]), all_u * dk, all_u, dk, total, float(r["u_vol"]), IDS.VOLLEY_U])
	_a("按钮", str(r["btn_s3"]) == IDS.BTN_KICK and int(r["ring_s3"]) == 2 and str(r.get("btn_s5", "")) == IDS.BTN_FIRE and int(r.get("ring_s5", 0)) == 2
		and (r.get("cam_s5", {}) as Dictionary).has("dist"),
		"S3 里「攻」换字「%s」+ 外圈倒计时 %s；S5 凝矛「%s」+ 外圈读条 %s；S5 镜头 %s" % [
		str(r["btn_s3"]), str(int(r["ring_s3"]) == 2), str(r.get("btn_s5", "")), str(int(r.get("ring_s5", 0)) == 2), str(r.get("cam_s5", {}))])


# ---------------------------------------------------------------- 二、沉身停留 / 转蓄力

func _t_hold() -> void:
	if not await _setup(8.0):
		return
	_press_hold()
	var t0 := _now()
	await _until(func() -> bool: return _now() - t0 >= 0.19, 1.0)
	var at := float(player.air._t)
	var left := _mi("s1_leave") >= 0
	_let_go()                   # 量时刻的这一趟不截图（截图要多等一帧，24 帧下就按过 0.24 秒了）
	var t_rel := _now() - t0
	var lv := await _wait_mark("s1_leave", 1.0)
	var t_lv := (_t(lv) - _t(_mk("press"))) if not lv.is_empty() else -1.0
	var want := t_rel + (IDS.S1_LEAVE - IDS.S1_SINK)
	_a("沉身停留", not left and absf(at - IDS.S1_SINK) < 0.004 and not lv.is_empty() and _in(t_lv, want - 0.05, want + 0.07),
		"按住：招式时间轴停在 %.3f（应 %.2f）、矛还没离脚 %s；%.3f 秒松手 → %.3f 秒离脚（应 ≈ 松手 + %.2f = %.3f）" % [
		at, IDS.S1_SINK, str(not left), t_rel, t_lv, IDS.S1_LEAVE - IDS.S1_SINK, want])
	await _wait_mark("s1_hit", 1.0)
	await _sleep(0.3)


func _t_to_charge() -> void:
	if not await _setup(8.0):
		return
	_press_hold()
	var t0 := _now()
	await _until(func() -> bool: return _now() - t0 >= 0.15, 1.0)
	await s.call("snap", "lz48_m1_hold")
	await _until(func() -> bool: return _mi("s1_to_chg") >= 0 or _mi("s1_nochg") >= 0 or _mi("s1_leave") >= 0, 1.0)
	var mk := _mk("s1_to_chg")
	var t_c := (_t(mk) - _t(_mk("press"))) if not mk.is_empty() else -1.0
	await _frames(2)
	var c: Variant = _chg()
	var active: bool = c != null and c.has_method("active") and bool(c.active())
	var mv := str(player.air.move_id)
	var sp := _stn()
	await s.call("snap", "lz48_m1_chg")
	_a("按满转蓄力", not mk.is_empty() and _in(t_c, IDS.HOLD_T - 0.02, IDS.HOLD_T + 0.06) and active and _mi("s1_leave") < 0 and sp == "HAND",
		"按住真实 %.3f 秒（应 %.2f）把控制权交给 lz_charge：它在凝结 %s，手上的招 %s，矛没被踢出去 %s，主矛 %s%s" % [
		t_c, IDS.HOLD_T, str(active), mv, str(_mi("s1_leave") < 0), sp, "" if not mk.is_empty() else "（lz_charge.start 没接：这一下照常翻踢）"])
	_let_go()
	await _until(func() -> bool: return not _chg_busy(), 4.0)
	await _sleep(0.4)


# ---------------------------------------------------------------- 三、连拍 + 飞行中锁存

func _t_film() -> void:
	var r := await _combo({"dist": 12.0, "early": true, "snap": "lz48_m1_f"})
	if _fail("飞行中锁存", r):
		return
	var h1 := _mk("s1_hit")
	var st2 := _mk("s2_start")
	var n_press := 0
	for e: Array in m.marks:
		if str(e[0]) == "press":
			n_press += 1
	_a("飞行中锁存", _t(st2) - _t(h1) <= 0.2 and _mi("s5_fire") >= 0,
		"矛还在飞就按了第二下（锁存）：插上后 %.3f 秒 S2 起手（应 ≤ 0.2：等 S1 过 %.2f 取消点）；这一趟一共按了 %d 下、打到了 S5" % [
		_t(st2) - _t(h1), IDS.S1_CANCEL, n_press])


# ---------------------------------------------------------------- 四、短版 + 窗口

func _t_short() -> void:
	var r := await _combo({"dist": 4.4, "stop": "s3"})
	if _fail("S2短版", r):
		return
	var st2 := _mk("s2_start")
	var go := _mk("s2_go")
	var ar := _mk("s2_arrive")
	var sd := _d(st2)
	var chg_t := _t(go) - _t(st2)
	var rush_t := _t(ar) - _t(go)
	var cam2: Dictionary = r["cam_s2"]
	_a("S2短版", bool(sd["short"]) and _in(chg_t, IDS.S2_SHORT_CHARGE - 0.04, IDS.S2_SHORT_CHARGE + 0.06) and _in(rush_t, IDS.S2_SHORT_RUSH - 0.045, IDS.S2_SHORT_RUSH + 0.06)
		and absf(float(_d(ar)["moved"]) - (float(sd["dist"]) - IDS.S2_STOP_DIST)) < 0.6 and absf(float(cam2.get("fov", 0.0))) < 0.5,
		"起手距离 %.1f 米（< %.0f = 短版）：蓄 %.3f 秒（应 %.2f），冲 %.3f 秒（应 %.2f），位移 %.2f 米（应 ≈ %.2f）；镜头不越肩（请求 %s）" % [
		float(sd["dist"]), IDS.S2_SHORT_DIST, chg_t, IDS.S2_SHORT_CHARGE, rush_t, IDS.S2_SHORT_RUSH, float(_d(ar)["moved"]), float(sd["dist"]) - IDS.S2_STOP_DIST, str(cam2)])
	# S3 收完 0.15 秒按：还在窗口里 → S4
	var e3 := _mk("s3_end")
	await _until(func() -> bool: return _now() - _t(e3) >= 0.15, 1.0)
	var btn := str(m.btn_text("attack"))
	_tap()
	var s4 := await _wait_mark("s4_start", 0.5)
	_a("S4窗口内", not s4.is_empty() and bool(_d(s4).get("win", false)) and btn == IDS.BTN_KICK,
		"S3 收完 %.3f 秒按攻（窗口 %.2f 秒，按钮上是「%s」）→ 出了 S4 %s" % [(_t(s4) - _t(e3)) if not s4.is_empty() else -1.0, IDS.S4_WINDOW, btn, str(not s4.is_empty())])
	await _until(func() -> bool: return _mi("s5_hit") >= 0 or _mi("s5_miss") >= 0, 2.5)
	await _until(func() -> bool: return Engine.time_scale > 0.99, 1.0)
	await _sleep(0.4)


func _t_window_out() -> void:
	var r := await _combo({"dist": 4.4, "stop": "s3"})
	if _fail("S4窗口外", r):
		return
	var e3 := _mk("s3_end")
	await _until(func() -> bool: return _now() - _t(e3) >= IDS.S4_WINDOW + 0.15, 1.0)
	var i0: int = (m.marks as Array).size()
	var btn := str(m.btn_text("attack"))
	_tap()
	await _until(func() -> bool: return _mi("s1_start", i0) >= 0 or _mi("s4_start", i0) >= 0, 0.5)
	_a("S4窗口外", _mi("s4_start", i0) < 0 and _mi("s1_start", i0) >= 0 and btn == "",
		"S3 收完 %.2f 秒才按（窗口已关，按钮换字已撤 %s）：没出 S4 %s，是新的一轮 S1 %s" % [IDS.S4_WINDOW + 0.15, str(btn == ""), str(_mi("s4_start", i0) < 0), str(_mi("s1_start", i0) >= 0)])
	await _wait_mark("s1_hit", 1.0, i0)
	await _sleep(0.3)


# ---------------------------------------------------------------- 五、S4 方向

func _t_stick() -> void:
	var r := await _combo({"dist": 10.0, "stick": "left", "hold": 0.5})
	if _fail("S4摇杆", r):
		return
	var kd := _d(_mk("s4_kick"))
	var dir: Vector3 = kd["dir"]
	var wd: Vector3 = r["stick_wd"]
	var off := rad_to_deg(Vector3(dir.x, 0.0, dir.z).normalized().angle_to(wd.normalized())) if wd.length() > 0.1 else 999.0
	_a("S4摇杆", bool(kd["pushed"]) and not bool(kd["up"]) and off < 3.0 and _in(absf(float(kd["ang"])), 60.0, IDS.S4_CLAMP_DEG),
		"判定前摇杆推左：踢的水平方向和摇杆的世界方向差 %.1f°（应 0），相对「我→他」偏 %.1f°（±%.0f° 内不夹），不是上挑 %s" % [
		off, float(kd["ang"]), IDS.S4_CLAMP_DEG, str(not bool(kd["up"]))])
	var fire := _mk("s5_fire")
	var rt := float(_d(fire)["rt"])
	_a("S5悬矛松手", _mi("s5_hover") >= 0 and bool(_d(fire)["hover"]) and _in(rt, 0.5, 0.5 + 0.07) and float(_d(fire)["ts"]) <= 0.5,
		"按住攻：凝好后悬在掌前，真实 0.50 秒松手 → %.3f 秒出手；出手那一帧世界还是 %.2f 倍（慢动作跟着延长）" % [rt, float(_d(fire)["ts"])])


func _t_up() -> void:
	var r := await _combo({"dist": 10.0, "stick": "back"})
	if _fail("S4回拉上挑", r):
		return
	var kd := _d(_mk("s4_kick"))
	var bk := _d(_mk("s4_back"))
	var dir: Vector3 = kd["dir"]
	var bf: Vector3 = kd["bf"]
	var back_dir: Vector3 = (bk["at"] as Vector3) - (bk["from"] as Vector3)
	var back_dot := Vector3(back_dir.x, 0.0, back_dir.z).normalized().dot(-bf)
	_a("S4回拉上挑", bool(kd["pushed"]) and bool(kd["up"]) and dir.y > 0.9 and _in(float(bk["moved"]), IDS.S4_FLIP - 0.4, IDS.S4_FLIP + 0.3) and back_dot > 0.98,
		"判定前摇杆往回拉（偏 %.0f° > %.0f°）= 上挑：方向 y %.3f；自己后翻 %.2f 米（应 %.1f，朝「他→我」点积 %.3f）" % [
		float(kd["ang"]), IDS.S4_CLAMP_DEG, dir.y, float(bk["moved"]), IDS.S4_FLIP, back_dot])


# ---------------------------------------------------------------- 六、悬矛到自动出手 + 换靶

func _t_hover() -> void:
	var d0: Node3D = w._d(0)
	var r := await _combo({"dist": 12.0, "hold": 99.0, "retarget": d0, "snap": "lz48_m1_h"})
	if _fail("S5悬矛换靶", r):
		return
	var fire := _mk("s5_fire")
	var rt := float(_d(fire)["rt"])
	var hit := _mk("s5_hit")
	var ud: Array = r["u_d"]
	var u0_hit := float((r["u_d_hit"] as Array)[0])      # 雷矛命中那一刻左桩掉了多少
	var u0_vol := float(ud[0]) - u0_hit                  # 之后雷影的影矛补的
	var want_rt := IDS.S5_FORM + IDS.S5_HOLD_MAX
	_a("S5悬矛换靶", _mi("s5_retarget") >= 0 and int(_d(fire)["swaps"]) == 1 and _in(rt, want_rt - 0.01, minf(want_rt + 0.06, IDS.S5_REAL_MAX + 0.05)) and float(_d(fire)["ts"]) <= 0.5
		and not hit.is_empty() and _near(u0_hit, IDS.S5_U * dk) and _vol_ok(u0_vol) and _chain_n() == IDS.S5_CHAIN_N and float(r["ts_back"]) <= 0.4,
		"一直按着：真实 %.3f 秒自动出手（应 %.2f = %.2f + 最多悬 %.1f，封顶 %.1f）；悬着时推摇杆换到左桩（换了 %d 次，夹角 %.1f°）；左桩吃雷矛 %.3f 单位（应 %.3f；雷影的影矛另补 %.3f），链电 %d 个；出手后 %.2f 秒回到 1 倍" % [
		rt, want_rt, IDS.S5_FORM, IDS.S5_HOLD_MAX, IDS.S5_REAL_MAX, int(_d(fire)["swaps"]), float(_d(_mk("s5_retarget")).get("ang", -1.0)), u0_hit, IDS.S5_U * dk, u0_vol, _chain_n(), float(r["ts_back"])])


# ---------------------------------------------------------------- 七、打真人

func _real_dummy() -> Node3D:
	var d1: Node3D = w._d(1)
	return _dummy((d1.get("home") as Vector3) - s0 * 14.0, true)


func _t_real() -> void:
	var p := _real_dummy()
	await _frames(3)
	var r := await _combo({"dist": 10.0, "tgt": p})
	if _fail("打真人", r):
		_free_extra()
		return
	var kd := _d(_mk("s4_kick"))
	var dir: Vector3 = kd["dir"]
	var s5 := _d(_mk("s5_start"))
	var hit := _mk("s5_hit")
	var us: Array = []
	for n: String in ["s3_0", "s3_1", "s3_2", "s3_3", "s3_4", "s4_kick", "s5_hit"]:
		var k := _mk(n)
		us.append("%.2f" % float(_d(k).get("u", -1.0)) if not k.is_empty() else "-")
	_a("打真人", _mi("s2_stance") < 0 and bool(kd["real"]) and _in(dir.y, IDS.S4_REAL_Y_MIN - 0.001, IDS.S4_REAL_Y_MAX + 0.001) and not bool(s5["slow"]) and float(r["ts_min"]) > 0.99
		and not hit.is_empty() and int(_d(hit)["chain"]) == 0 and _chain_n() == 0,
		"扮真人的木桩：到位时他还在麻痹里 → 不补架势 %s；S4 方向 y %.3f（夹在 %.2f~%.2f）；S5 不动时间（世界最慢 %.2f 倍）、不链电 %s；每下过账本后的单位 %s（合计超 %.1f 后减半），到 S5 命中他一共掉 %.3f" % [
		str(_mi("s2_stance") < 0), dir.y, IDS.S4_REAL_Y_MIN, IDS.S4_REAL_Y_MAX, float(r["ts_min"]), str(_chain_n() == 0), " / ".join(us), 3.0, float(r["u_hit"])])
	_free_extra()
	await _frames(2)


func _t_stance() -> void:
	var p := _real_dummy()
	await _frames(3)
	var r := await _combo({"dist": 10.0, "tgt": p, "late": 1.1, "flee": true})
	if _fail("补架势拔空", r):
		_free_extra()
		return
	var ar := _mk("s2_arrive")
	var stn := _mk("s2_stance")
	var pm := _mk("pull_miss")
	var u_before := _lost(p)
	var t_pm := _now()
	var t_idle := await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK), 1.5)
	var t_home := await _until(func() -> bool: return _st() == IDS.SP_HAND, 1.5)
	var stance_t := (_t(pm) - _t(ar)) if not pm.is_empty() and not ar.is_empty() else -1.0
	var rec := (_now() - _t(pm)) - t_home if not pm.is_empty() else -1.0
	_a("补架势拔空", not stn.is_empty() and not pm.is_empty() and _mi("s3_0") < 0 and _in(stance_t, IDS.S2_STANCE - 0.02, IDS.S2_STANCE + 0.17)
		and _in(t_pm - _t(pm) + t_idle, IDS.S3_MISS_END - 0.08, IDS.S3_MISS_END + 0.1) and _st() == IDS.SP_HAND and absf(_lost(p) - u_before) < 0.001,
		"麻痹过了才按第二下：到位时他不在硬直 → 摆 %.3f 秒架势（应 %.2f + 到位顿帧）；架势里把他挪走 9 米 → 拔空：没出 S3 %s，收招 %.3f 秒（应 %.1f），矛飞回手 %s，没伤害 %s（收招起算到矛回手 %.2f 秒）" % [
		stance_t, IDS.S2_STANCE, str(_mi("s3_0") < 0), t_pm - _t(pm) + t_idle, IDS.S3_MISS_END, _stn(), str(absf(_lost(p) - u_before) < 0.001), rec])
	_free_extra()
	await _frames(2)


# ---------------------------------------------------------------- 八、S5 被打断

func _t_abort() -> void:
	var off0 := int((kit.sent as Dictionary).get(IDS.FX_FORM, 0)) if kit != null else 0
	var r := await _combo({"dist": 10.0, "abort_s5": true})
	if _fail("S5被打断", r):
		return
	var sent := int((kit.sent as Dictionary).get(IDS.FX_FORM, 0))
	_a("S5被打断", float(r["ts_abort"]) <= 0.5 and float(r["ts_back"]) <= 0.4 and int(r["ph_after"]) == 0 and not bool(r["fired"]) and sent - off0 >= 2,
		"凝矛到 0.12 秒被换掉（世界 %.2f 倍）：%.2f 秒内回到 1 倍，模块回到空闲 %s，没有出手 %s，FORM 包 %d 个（起 + 散）" % [
		float(r["ts_abort"]), float(r["ts_back"]), str(int(r["ph_after"]) == 0), str(not bool(r["fired"])), sent - off0])

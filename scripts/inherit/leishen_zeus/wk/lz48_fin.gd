extends RefCounted
## 雷神宙斯走查分片 lz48_fin（2026-12-07）：终结「神王裁决」—— lz_final.gd 的真机制。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_fin --v2 -- --tsb-show=yujian --tsb-only=lz48_fin --touch
## 五趟（每趟重新吃 + 觉醒，终结放完传承就收了）：
##   A 不碰键（0 个节点、到时自动掷）：升空高度 · 全程无敌 / 寿命冻结 / lock_turn · 操控 2.0 秒到时 · 锁定 → 裁决 ≥ 0.5 秒 · 矛体 1.4 / 之后 = 落地 1.0 + 黑洞拉 0.05 × 拍数 + 合拢 0.3
##     （木桩掉血按阶段拆开量）· 炸坑 / 卫星落雷 / trench 调到了（Destruct 的计数）· 2026-12-09：长裂缝划开了、黑洞开 / 拉人 / 挖地 / 合拢、吞了方块碎块、人留在空中 ·
##     传承最后收掉 · 镜头 / 界面 / 冻结全还原
##   B 推摇杆（2 根雷桩、按 R 提前掷）：圈按 16 米 / 秒走、方向 = 起手朝向 · 圈在 0 / 13 / 26 米时人和圈心都在画面里（投影世界坐标）· 最远 26 米夹住 ·
##     提前掷 · 连锁 2 个节点 = +0.6（圈心放一个木桩量）· 雷桩被引爆
##   C 连锁封顶（3 根雷桩 + 插地的主矛 + 3 个假雷影 = 7 个节点）：7 道电、只有 5 道带伤害 = +1.5 · 按攻提前掷 · 雷影收到 stomp
##     （lz_blink 还是空壳时雷影用一个只会 list() / stomp() 的替身顶上：量的是这个模块的封顶逻辑）
##   D 中途被外部结束：操控到一半 fruit.end("reset") → 镜头 / lock_turn / 寿命冻结 / 落点圈 / 巨矛 / 天色 / 冲击帧全收干净；
##     再来一次只把招打断（air._to_idle）→ 同样收干净、传承还在
##   E 附近有真人（扮真人的木桩）：操控上限 1.6 秒、圈速 9 米 / 秒
## 每条一行 `lz48 fin_<名> PASS/FAIL：量到的数`。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Destruct := preload("res://scripts/destruct.gd")
const LzRift := preload("res://scripts/inherit/leishen_zeus/lz_rift.gd")
const PH_RISE := 1
const PH_CTRL := 2
const PH_LOCK := 3
const PH_POST := 4

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var _extra: Array = []
var _k0 := 1.0      # _fresh 时（觉醒着）记下的单位折算：收尾后觉醒没了，kit.units() 会少掉觉醒那一成


## 假雷影：只会 list() / stomp()，顶替 lz_blink 量连锁封顶
class FakeBlink extends RefCounted:
	var pts: Array = []
	var stomps := 0

	func list() -> Array:
		var out: Array = []
		for i in pts.size():
			out.append({"pos": pts[i], "ref": null, "left": 3.0, "id": 100 + i})
		return out

	func stomp(_c: Vector3, _r: float) -> void:
		stomps += 1


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 fin_%s %s：%s" % [name, w._pf(ok), got])


## 黑洞对 e 打了多少单位：每拍拉 FIN_U_PULL + 合拢 FIN_U_CLOSE（合拢只打圈心 0.6 × 拉人范围以内，走查的木桩都在圈心）
func _hole_u(st: Dictionary, e: Node3D) -> float:
	var pn := int((st.get("pull_by", {}) as Dictionary).get(e.get_instance_id(), 0))
	return IDS.FIN_U_PULL * float(pn) + (IDS.FIN_U_CLOSE if int(st.get("close_hits", 0)) > 0 else 0.0)


func _ms() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


## 等到 cond 成立（最多 max_sec 真实秒）；返回等了多久
func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _ms()
	while not bool(cond.call()) and _ms() - t0 < max_sec:
		await s.get_tree().process_frame
	return _ms() - t0


func _hold() -> void:
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))


func _pr() -> Dictionary:
	var r: Variant = kit.ask("final", "probe")
	return r if r is Dictionary else {}


func _stat() -> Dictionary:
	var m: Variant = (kit.get("_mods") as Dictionary).get("final")
	return m.get("stat") if m != null else {}


func _ph() -> int:
	return int(_pr().get("ph", 0))


func _active() -> bool:
	return bool(player.fruit.get("active"))


## 回到干净的起点：传承开着、觉醒着、站在中间木桩前 4 米、主矛在手、R 没在冷却
func _fresh() -> bool:
	_stick_off()
	s.call("_reset")
	if not await w._keep(true):
		return false
	kit = w.kit
	_hold()
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK), 3.0)
	if int(kit.spear_state()) != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND)
	kit.hold_life(false)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	player.air.awake_t = maxf(float(player.air.awake_t), 12.0)
	await _frames(2)
	_k0 = _k()
	return bool(kit.aw())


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


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


## 一个招式单位合多少「木桩掉血 ÷ 英雄基数」（含觉醒加成和熟练倍率）
func _k() -> float:
	return float(kit.units(1.0)) / float(player.call("hero_base")) * float(player.fruit.call("dmg_k", false))


func _stick_off() -> void:
	for a: String in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)


## 这个世界坐标在不在画面里：[在不在, 屏幕 x 0~1, 屏幕 y 0~1]
func _screen(p: Vector3) -> Array:
	var vp: Viewport = s.get_viewport()
	var cam3: Camera3D = vp.get_camera_3d()
	if cam3 == null or cam3.is_position_behind(p):
		return [false, 9.0, 9.0]
	var q: Vector2 = cam3.unproject_position(p) / vp.get_visible_rect().size
	return [q.x > 0.03 and q.x < 0.97 and q.y > 0.03 and q.y < 0.97, q.x, q.y]


func _both(tag: String) -> void:
	var pr := _pr()
	var ret: Vector3 = pr["ret"]
	var a := _screen(player.center())
	var b := _screen(ret)
	var d := Vector2(ret.x - player.global_position.x, ret.z - player.global_position.z).length()
	_a(tag, bool(a[0]) and bool(b[0]), "圈离人 %.1f 米：人在屏幕 (%.2f, %.2f)、圈心 (%.2f, %.2f)，演出机位 %s k=%.2f" % [
		d, float(a[1]), float(a[2]), float(b[1]), float(b[2]), str(pr.get("cine")), float(player.cam.cine_k)])


func _cast() -> bool:
	kit.call("press", 3)
	await _frames(2)
	return _ph() == PH_RISE and str(player.air.move_id) == IDS.MV_AR


func _groups() -> String:
	var t: SceneTree = s.get_tree()
	return "天色节点 %d · 冲击帧 %d" % [t.get_nodes_in_group("lz48_sky").size(), t.get_nodes_in_group("lz48_cine").size()]


func _ui_hidden() -> int:
	var n := 0
	var scene: Node = s.get_tree().current_scene
	for k: String in ["hud", "touch", "level_ui"]:
		var nd: Variant = scene.get(k) if scene != null else null
		if nd is Node and is_instance_valid(nd) and (nd as Node).has_meta("cine_hide_n"):
			n += 1
	return n


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	await _run_a()
	await _run_b()
	await _run_c()
	await _run_d()
	await _run_e()
	_stick_off()
	_free_extra()
	s.call("flush")


# ---------------------------------------------------------------- A：不碰键

func _run_a() -> void:
	if not await _fresh():
		_a("a_fresh", false, "没进觉醒")
		return
	var d1: Node3D = w._d(1)
	var cam: Variant = player.cam
	var lock0 := bool(cam.lock_turn)
	var b0 := int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"])
	var tr0 := int(Destruct.stat["trenches"])
	var y0: float = player.global_position.y
	var t_cast := _ms()
	var ok := await _cast()
	_a("cast", ok, "按 R：阶段 %d 招 %s 寿命冻结 %s lock_turn %s → %s" % [_ph(), str(player.air.move_id), str(kit.life_held()), str(lock0), str(cam.lock_turn)])
	if not ok:
		return
	await s.call("snap", "lz48_fin_a0")
	var t_rise: float = await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	var st := _stat()
	var rise := float(st.get("rise_h", 0.0))
	_a("rise", absf(rise - IDS.FIN_RISE_H) <= 0.6 and absf(float(player.global_position.y - y0) - IDS.FIN_RISE_H) <= 0.6,
		"升了 %.2f 米（应 %.1f），真实用时 %.2f 秒（招式时间轴 %.1f + 冲击帧停 ~%.2f）冲击帧 1 %s" % [rise, IDS.FIN_RISE_H, t_rise, IDS.FIN_RISE_T, IDS.FIN_FRAME1 * 0.8, str(st.get("frame1"))])
	await s.call("snap", "lz48_fin_a1")
	var pr := _pr()
	_a("guard", player.is_invuln() and bool(kit.life_held()) and not bool(cam.lock_turn) and float(player.air.awake_t) >= 2.0,
		"操控中：无敌 %s 寿命冻结 %s lock_turn %s awake_t %.2f 落点圈画面 %s 巨矛画面 %s" % [
			str(player.is_invuln()), str(kit.life_held()), str(cam.lock_turn), float(player.air.awake_t), str(pr.get("warn")), str(pr.get("giant"))])
	await _both("cam0")
	# 操控段：逐帧记木桩掉血，按阶段拆开
	var l_lock := 0.0
	var l_spear := -1.0
	var t_lock := -1.0
	var t_judge := -1.0
	var t0 := _ms()
	var shot := 0
	var thr_snap := false
	var hole_snaps := 0
	while _active() and _ms() - t0 < 14.0:
		var ph := _ph()
		if ph == PH_CTRL:
			l_lock = _lost(d1)
			if shot == 0 and float(_pr().get("t", 0.0)) > 1.0:
				shot = 1
				await s.call("snap", "lz48_fin_a2")
		if ph == PH_LOCK and t_lock < 0.0:
			t_lock = _ms()
			await s.call("snap", "lz48_fin_a3")
		if ph == PH_LOCK and t_lock >= 0.0 and not thr_snap and float(_pr().get("t", 0.0)) >= 0.27:
			thr_snap = true
			await s.call("snap", "lz48_fin_a3_throw")      # 2026-12-07：离手后的强后处理 + 镜头前冲 + 雷龙扑下去
		if ph >= PH_POST and t_judge < 0.0:
			t_judge = _ms()
			l_spear = _lost(d1)
			await s.call("snap", "lz48_fin_a4")
		if ph == PH_POST:
			# 2026-12-09 黑洞：十字细线 / 刚炸开 / 吸着 / 合拢各拍一张
			var pt := float(_pr().get("t", 0.0))
			var t_open := IDS.FIN_HOLE_AT + LzRift.CROSS
			var marks := [IDS.FIN_HOLE_AT + LzRift.CROSS * 0.6, t_open + 0.12, t_open + 1.3, t_open + IDS.FIN_HOLE_HOLD + LzRift.SHUT * 0.5]
			if hole_snaps < marks.size() and pt >= float(marks[hole_snaps]):
				await s.call("snap", "lz48_fin_a5%s" % ["a", "b", "c", "d"][hole_snaps])
				hole_snaps += 1
		await s.get_tree().process_frame
	var t_end := _ms()
	var l_end := _lost(d1)
	st = _stat()
	var k := _k0
	_a("auto", not bool(st.get("early")) and absf(float(st.get("ctrl_t", 0.0)) - IDS.FIN_CTRL) <= 0.12,
		"没按键：操控了 %.2f 秒自动掷（应 %.1f），小雷 %d 道（打中 %d 人次）" % [float(st.get("ctrl_t", 0.0)), IDS.FIN_CTRL, int(st.get("zaps", 0)), int(st.get("zap_hits", 0))])
	var lock_real := float(st.get("lock_real", 0.0))
	_a("lock", lock_real >= IDS.FIN_LOCK_T - 0.02 and lock_real <= IDS.FIN_LOCK_T + 0.3,
		"锁定 → 裁决真实 %.3f 秒（招式时间轴 %.1f；24 帧下战斗时钟每帧封顶 1/30 秒，真实会长到约 0.63）" % [lock_real, IDS.FIN_LOCK_T])
	var u_spear := (l_spear - l_lock) / k
	var u_ground := (l_end - l_spear) / k
	_a("spear", absf(u_spear - IDS.FIN_U_SPEAR) <= 0.06, "矛体：木桩掉 %.3f 单位（应 %.1f；打中 %d 个）" % [u_spear, IDS.FIN_U_SPEAR, int(st.get("spear_hits", 0))])
	var want_g := IDS.FIN_U_GROUND + _hole_u(st, d1)
	_a("ground", absf(u_ground - want_g) <= 0.08 and int(st.get("chain", 0)) == 0,
		"落地 + 黑洞：木桩再掉 %.3f 单位（应 落地 %.1f + 黑洞 %.2f = %.2f；落地打中 %d 个；节点 %d 个、连锁 +%.2f）" % [u_ground, IDS.FIN_U_GROUND, _hole_u(st, d1), want_g,
			int(st.get("ground_hits", 0)), int(st.get("nodes", 0)), 0.3 * float(st.get("chain_dmg", 0))])
	var min_pull := int(IDS.FIN_HOLE_HOLD / IDS.FIN_HOLE_PULL_GAP)
	_a("hole", bool(st.get("slash")) and bool(st.get("hole")) and float(st.get("hole_open_t", -1.0)) > 0.0 and int(st.get("pull_n", 0)) >= min_pull
			and int(st.get("close_hits", 0)) >= 1 and (not Destruct.on or int(st.get("dig", 0)) >= 4),
		"长裂缝 %s · 黑洞 %s（裁决后 %.2f 秒炸开）· 拉了 %d 拍（应 ≥ %d，打中 %d 人次）· 挖地 %d 下（Destruct 开着 %s）· 合拢弹出 %d 人" % [
			str(st.get("slash")), str(st.get("hole")), float(st.get("hole_open_t", -1.0)), int(st.get("pull_n", 0)), min_pull, int(st.get("pull_hits", 0)),
			int(st.get("dig", 0)), str(Destruct.on), int(st.get("close_hits", 0))])
	_a("swallow", int(st.get("hole_eaten", 0)) >= 5, "黑洞开着的时候吞掉方块碎块 %d 块（应 ≥ 5）" % int(st.get("hole_eaten", 0)))
	var land_st: Vector3 = st.get("land", Vector3.ZERO)
	var ret_st: Vector3 = st.get("ret", Vector3.ZERO)
	_a("stay", land_st.y - y0 >= IDS.FIN_RISE_H - 1.0 and Vector2(land_st.x - ret_st.x, land_st.z - ret_st.z).length() > 2.0,
		"人留在空中：收尾时比起手高 %.2f 米（升空 %.1f），离落点水平 %.2f 米" % [land_st.y - y0, IDS.FIN_RISE_H, Vector2(land_st.x - ret_st.x, land_st.z - ret_st.z).length()])
	var blasts := int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"]) - b0
	var trs := int(Destruct.stat["trenches"]) - tr0
	_a("blast", int(st.get("sat", 0)) == IDS.FIN_SAT and int(st.get("trench", 0)) == IDS.FIN_TRENCH_N and (not Destruct.on or (blasts >= 1 + IDS.FIN_SAT and trs >= IDS.FIN_TRENCH_N)),
		"炸坑：模块调了主坑 1 + 卫星 %d + trench %d；Destruct（开着 %s）记到 blast %d 次、trench %d 条" % [int(st.get("sat", 0)), int(st.get("trench", 0)), str(Destruct.on), blasts, trs])
	_a("end", not _active() and bool(st.get("done")) and not bool(st.get("aborted")) and t_judge > 0.0,
		"传承收掉 %s：起手到结束真实 %.2f 秒（裁决后 %.2f 秒），觉醒剩 %.2f" % [str(not _active()), t_end - t_cast, t_end - t_judge, float(player.air.awake_t)])
	await _frames(3)
	_a("restore", bool(cam.lock_turn) == lock0 and float(cam.cine_k) <= 0.001 and not bool(kit.life_held()) and _ph() == 0,
		"收尾后：lock_turn %s（原 %s）cine_k %.3f 寿命冻结 %s 阶段 %d" % [str(cam.lock_turn), str(lock0), float(cam.cine_k), str(kit.life_held()), _ph()])
	# 巨矛（画面，挂 Vfx.root 自带寿命）应该还立着；天色 / 冲击帧 / 界面一秒内收完
	var giants := 0
	for n: Node in s.get_tree().get_nodes_in_group("lz48_fx"):
		var sz: Variant = n.get("size") if is_instance_valid(n) else null
		if (sz is float or sz is int) and absf(float(sz) - IDS.FIN_SPEAR) < 0.5:
			giants += 1
	await s.call("snap", "lz48_fin_a6")
	await s.call("wait", 1.0)
	_a("clean", s.get_tree().get_nodes_in_group("lz48_sky").is_empty() and s.get_tree().get_nodes_in_group("lz48_cine").is_empty() and _ui_hidden() == 0 and not player.is_invuln(),
		"结束 1 秒后：%s · 还藏着的界面 %d 个 · 无敌 %s · 结束那一刻立着的巨矛 %d 把" % [_groups(), _ui_hidden(), str(player.is_invuln()), giants])


# ---------------------------------------------------------------- B：推摇杆 + 2 根雷桩 + 按 R 提前掷

func _run_b() -> void:
	if not await _fresh():
		_a("b_fresh", false, "没进觉醒")
		return
	var d1: Node3D = w._d(1)
	var p0: Vector3 = player.global_position
	var f: Vector3 = d1.global_position - p0
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	# 圈最远处（26 米）放一个木桩量连锁；两根雷桩立在它两侧 5 米
	var far: Vector3 = p0 + f * IDS.FIN_REACH
	far.y = d1.global_position.y
	var e := _dummy(far, false)
	await _frames(2)
	var g_far := Vector3(far.x, float(kit.floor_y(far)), far.z)
	var id1 := int(kit.add_rod(g_far + side * 5.0))
	var id2 := int(kit.add_rod(g_far - side * 5.0))
	var rods0 := int(kit.ask("anchor", "count"))
	if not await _cast():
		_a("b_cast", false, "终结没起来：阶段 %d" % _ph())
		return
	await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	var pr := _pr()
	var fwd0: Vector3 = pr["fwd"]
	var r0: Vector3 = pr["ret"]
	var t0 := float(kit.now())
	Input.action_press("move_forward")
	await _until(func() -> bool: return float(kit.now()) - t0 >= 0.4, 2.0)
	var r1: Vector3 = _pr()["ret"]
	var dt := float(kit.now()) - t0
	var mv := Vector3(r1.x - r0.x, 0.0, r1.z - r0.z)
	var spd := mv.length() / maxf(dt, 0.001)
	_a("stick", absf(spd - IDS.FIN_MOVE) <= 1.6 and mv.normalized().dot(fwd0) >= 0.98,
		"推前 %.2f 秒：圈走了 %.2f 米 = %.1f 米 / 秒（应 %.0f），方向和起手朝向的点积 %.3f" % [dt, mv.length(), spd, IDS.FIN_MOVE, mv.normalized().dot(fwd0)])
	# 推到 13 米、26 米各看一眼人和圈在不在画面里
	var dist := func() -> float:
		var r: Vector3 = _pr()["ret"]
		return Vector2(r.x - p0.x, r.z - p0.z).length()
	await _until(func() -> bool: return float(dist.call()) >= 13.0 or _ph() != PH_CTRL, 2.0)
	await _both("cam13")
	await s.call("snap", "lz48_fin_b13")
	await _until(func() -> bool: return float(dist.call()) >= IDS.FIN_REACH - 0.05 or _ph() != PH_CTRL, 2.0)
	await _frames(4)      # 再推几帧：应该夹在 26 米不动
	var dmax := float(dist.call())
	_a("reach", _ph() == PH_CTRL and absf(dmax - IDS.FIN_REACH) <= 0.15, "一直推前：圈停在离人 %.2f 米（上限 %.0f），阶段 %d、操控过了 %.2f 秒" % [dmax, IDS.FIN_REACH, _ph(), float(_pr().get("t", 0.0))])
	await _both("cam26")
	await s.call("snap", "lz48_fin_b26")
	_stick_off()
	# 往右推一下：圈应该沿起手朝向的右手边走（不跟镜头）
	var r2: Vector3 = _pr()["ret"]
	Input.action_press("move_right")
	await _frames(6)
	_stick_off()
	var r3: Vector3 = _pr()["ret"]
	var mv2 := Vector3(r3.x - r2.x, 0.0, r3.z - r2.z)
	var right0 := fwd0.cross(Vector3.UP).normalized()
	_a("side", _ph() != PH_CTRL or (mv2.length() > 0.3 and mv2.normalized().dot(right0) > 0.5), "推右 6 帧：圈走了 %.2f 米，和起手右手边的点积 %.2f（贴着 26 米的圆弧滑）" % [mv2.length(), mv2.normalized().dot(right0) if mv2.length() > 0.001 else 0.0])
	# 推回木桩头上，按 R 提前掷
	Input.action_press("move_left")
	await _frames(6)
	_stick_off()
	var l_lock := _lost(e)
	var ct := float(_pr().get("t", 0.0))
	var was_ctrl := _ph() == PH_CTRL
	kit.call("press", 3)
	var ph_now := _ph()
	var st := _stat()
	_a("early", was_ctrl and ph_now == PH_LOCK and bool(st.get("early")) and float(st.get("ctrl_t", 9.0)) < float(st.get("ctrl_max", 0.0)) - 0.05,
		"操控 %.2f 秒时再按 R：当帧进锁定（阶段 %d），记了提前掷 %s（上限 %.1f）" % [ct, ph_now, str(st.get("early")), float(st.get("ctrl_max", 0.0))])
	var l_spear := -1.0
	var rods_mid := -1
	var t1 := _ms()
	var b_snaps := 0
	while _active() and _ms() - t1 < 9.0:
		if _ph() >= PH_POST and l_spear < 0.0:
			l_spear = _lost(e)
			await s.call("snap", "lz48_fin_b_hit")
		if _ph() >= PH_POST and b_snaps < 3:
			# 2026-12-09 圈推远了（26 米）看长裂缝 / 黑洞
			var bt := float(_pr().get("t", 0.0))
			var bm := [0.05, IDS.FIN_HOLE_AT + LzRift.CROSS + 0.5, IDS.FIN_HOLE_AT + LzRift.CROSS + 1.6][b_snaps] as float
			if bt >= bm:
				await s.call("snap", "lz48_fin_b_rift%d" % b_snaps)
				b_snaps += 1
		if int(_stat().get("chain", 0)) >= 2 and rods_mid < 0:
			rods_mid = int(kit.ask("anchor", "count"))
		await s.get_tree().process_frame
	var l_end := _lost(e)
	st = _stat()
	var k := _k0
	var u_spear := (l_spear - l_lock) / k
	var u_rest := (l_end - l_spear) / k
	var want := IDS.FIN_U_GROUND + 2.0 * float(IDS.HIT_FIN_CHAIN["u"]) + _hole_u(st, e)
	_a("chain2", int(st.get("nodes", 0)) == 2 and int(st.get("chain", 0)) == 2 and int(st.get("chain_dmg", 0)) == 2 and absf(u_spear - IDS.FIN_U_SPEAR) <= 0.06 and absf(u_rest - want) <= 0.08,
		"2 根雷桩（id %d %d）：节点 %d、补雷 %d 道（带伤害 %d）；圈心木桩 矛体 %.3f + 之后 %.3f 单位（应 落地 %.1f + 黑洞 %.2f + 2 × %.1f = %.2f）" % [
			id1, id2, int(st.get("nodes", 0)), int(st.get("chain", 0)), int(st.get("chain_dmg", 0)), u_spear, u_rest, IDS.FIN_U_GROUND, _hole_u(st, e), float(IDS.HIT_FIN_CHAIN["u"]), want])
	_a("rodpop", rods0 == 2 and rods_mid == 0, "雷桩：起手前 %d 根，两道补雷后剩 %d 根（应 0：被引爆）" % [rods0, rods_mid])
	_a("b_end", not _active() and bool(st.get("done")), "传承收掉 %s，收尾时人离落点 %.2f 米（留在空中）" % [str(not _active()), (st.get("land", Vector3.ZERO) as Vector3).distance_to(st.get("ret", Vector3.ZERO) as Vector3)])
	_free_extra()


# ---------------------------------------------------------------- C：连锁封顶

func _run_c() -> void:
	if not await _fresh():
		_a("c_fresh", false, "没进觉醒")
		return
	var d1: Node3D = w._d(1)
	var p0: Vector3 = player.global_position
	var f: Vector3 = d1.global_position - p0
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	var c: Vector3 = d1.global_position
	var g := Vector3(c.x, float(kit.floor_y(c)), c.z)
	# 3 根雷桩 + 插地的主矛 + 3 个雷影（替身）= 7 个节点
	kit.add_rod(g + side * 10.0)
	kit.add_rod(g - side * 10.0)
	kit.add_rod(g + f * 10.0)
	var from: Vector3 = kit.hand_pos()
	kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": g - f * 12.0 + side * 6.0, "speed": IDS.S1_SPEED})
	kit.spear_set(IDS.SP_IN_GROUND, null, g - f * 12.0 + side * 6.0, {"dir": Vector3.DOWN})
	var mods: Dictionary = kit.get("_mods")
	var blink0: Variant = mods.get("blink")
	var fake := FakeBlink.new()
	fake.pts = [p0 + side * 8.0, p0 - side * 8.0, p0 - f * 6.0]
	mods["blink"] = fake
	var n_live := (kit.anchors() as Array).size() + (kit.shades() as Array).size()
	var l0 := _lost(d1)
	if not await _cast():
		mods["blink"] = blink0
		_a("c_cast", false, "终结没起来：阶段 %d" % _ph())
		return
	await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	await _until(func() -> bool: return float(_pr().get("t", 0.0)) >= 0.45 or _ph() != PH_CTRL, 2.0)
	await s.call("snap", "lz48_fin_c_wire")
	var sp_state := int(kit.spear_state())
	var l_lock := _lost(d1)
	player.air.press_attack()      # 按攻 = 提前掷
	var ph_now := _ph()
	var l_spear := -1.0
	var t1 := _ms()
	while _active() and _ms() - t1 < 9.0:
		if _ph() >= PH_POST and l_spear < 0.0:
			l_spear = _lost(d1)
		if _ph() == PH_POST and int(_stat().get("chain", 0)) == 4:
			await s.call("snap", "lz48_fin_c_chain")
		await s.get_tree().process_frame
	mods["blink"] = blink0
	var l_end := _lost(d1)
	var st := _stat()
	var k := _k0
	var cap_n := int(floor(IDS.FIN_CHAIN_CAP / float(IDS.HIT_FIN_CHAIN["u"]) + 0.0001))
	var u_rest := (l_end - l_spear) / k
	var want := IDS.FIN_U_GROUND + IDS.FIN_CHAIN_CAP + _hole_u(st, d1)
	_a("atk", ph_now == PH_LOCK and bool(st.get("early")), "按攻提前掷：当帧阶段 %d，提前掷 %s（操控 %.2f 秒；操控里木桩吃小雷 %.2f 单位）" % [ph_now, str(st.get("early")), float(st.get("ctrl_t", 0.0)), (l_lock - l0) / k])
	_a("cap", n_live == 7 and int(st.get("nodes", 0)) == 7 and int(st.get("chain", 0)) == 7 and int(st.get("chain_dmg", 0)) == cap_n and absf(u_rest - want) <= 0.1,
		"7 个节点（3 桩 + 主矛 + 3 雷影替身，起手前数到 %d）：补雷 %d 道、带伤害 %d 道（封顶 %d）；木桩裁决后掉 %.3f 单位（应 落地 %.1f + 封顶 %.1f + 黑洞 %.2f = %.2f）" % [
			n_live, int(st.get("chain", 0)), int(st.get("chain_dmg", 0)), cap_n, u_rest, IDS.FIN_U_GROUND, IDS.FIN_CHAIN_CAP, _hole_u(st, d1), want])
	_a("stomp", fake.stomps == 3 and sp_state == IDS.SP_IN_GROUND, "雷影收到 stomp %d 次（应 3）；终结期间主矛状态 %s（造物不改主矛）" % [fake.stomps, str(IDS.SP_NAMES[sp_state])])
	_a("c_end", not _active() and bool(st.get("done")), "传承收掉 %s" % str(not _active()))


# ---------------------------------------------------------------- D：中途被外部结束

func _run_d() -> void:
	if not await _fresh():
		_a("d_fresh", false, "没进觉醒")
		return
	var cam: Variant = player.cam
	var lock0 := bool(cam.lock_turn)
	if not await _cast():
		_a("d_cast", false, "终结没起来：阶段 %d" % _ph())
		return
	await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	await _until(func() -> bool: return float(_pr().get("t", 0.0)) >= 0.5 or _ph() != PH_CTRL, 2.0)
	var pr := _pr()
	var mid := "阶段 %d 演出机位 %s cine_k %.2f lock_turn %s 寿命冻结 %s 圈 %s 巨矛 %s %s" % [_ph(), str(pr.get("cine")), float(cam.cine_k), str(cam.lock_turn),
		str(kit.life_held()), str(pr.get("warn")), str(pr.get("giant")), _groups()]
	var mid_ok := _ph() == PH_CTRL and bool(pr.get("cine")) and float(cam.cine_k) > 0.9 and not bool(cam.lock_turn) and bool(kit.life_held())
	player.fruit.call("end", "reset")
	await _frames(3)
	pr = _pr()
	var st := _stat()
	_a("abort", mid_ok and _ph() == 0 and bool(st.get("aborted")) and float(cam.cine_k) <= 0.001 and bool(cam.lock_turn) == lock0 and not bool(kit.life_held())
			and not bool(pr.get("warn")) and int(player.air.state) != int(player.air.A.ATTACK),
		"操控中 fruit.end：之前［%s］→ 之后 阶段 %d 中止 %s cine_k %.3f lock_turn %s（原 %s）寿命冻结 %s 圈 %s 招 %s" % [
			mid, _ph(), str(st.get("aborted")), float(cam.cine_k), str(cam.lock_turn), str(lock0), str(kit.life_held()), str(pr.get("warn")), str(player.air.move_id)])
	await s.call("wait", 0.7)
	pr = _pr()
	_a("abort_clean", s.get_tree().get_nodes_in_group("lz48_sky").is_empty() and s.get_tree().get_nodes_in_group("lz48_cine").is_empty() and _ui_hidden() == 0
			and not bool(pr.get("giant")) and not player.is_invuln() and is_equal_approx(Engine.time_scale, 1.0),
		"0.7 秒后：%s · 巨矛 %s · 还藏着的界面 %d · 无敌 %s · time_scale %.2f" % [_groups(), str(pr.get("giant")), _ui_hidden(), str(player.is_invuln()), Engine.time_scale])
	# 只把招打断（传承还在）：同样走 abort
	if not await _fresh():
		_a("d2_fresh", false, "没进觉醒")
		return
	if not await _cast():
		_a("d2_cast", false, "终结没起来：阶段 %d" % _ph())
		return
	await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	await _frames(10)
	player.air._to_idle()
	await _frames(3)
	pr = _pr()
	st = _stat()
	_a("cut", _ph() == 0 and bool(st.get("aborted")) and _active() and float(cam.cine_k) <= 0.001 and bool(cam.lock_turn) == lock0 and not bool(kit.life_held()) and not bool(pr.get("warn")),
		"操控中招被打断：阶段 %d 中止 %s 传承还在 %s cine_k %.3f lock_turn %s 寿命冻结 %s 圈 %s" % [
			_ph(), str(st.get("aborted")), str(_active()), float(cam.cine_k), str(cam.lock_turn), str(kit.life_held()), str(pr.get("warn"))])


# ---------------------------------------------------------------- E：附近有真人

func _run_e() -> void:
	if not await _fresh():
		_a("e_fresh", false, "没进觉醒")
		return
	var d1: Node3D = w._d(1)
	var p0: Vector3 = player.global_position
	var f: Vector3 = d1.global_position - p0
	f.y = 0.0
	f = f.normalized()
	var rp: Vector3 = p0 + f * 18.0 + f.cross(Vector3.UP).normalized() * 6.0
	rp.y = d1.global_position.y
	_dummy(rp, true)
	await _frames(2)
	if not await _cast():
		_a("e_cast", false, "终结没起来：阶段 %d" % _ph())
		return
	await _until(func() -> bool: return _ph() != PH_RISE, 3.0)
	var pr := _pr()
	var r0: Vector3 = pr["ret"]
	var t0 := float(kit.now())
	Input.action_press("move_forward")
	await _until(func() -> bool: return float(kit.now()) - t0 >= 0.5, 2.0)
	_stick_off()
	var r1: Vector3 = _pr()["ret"]
	var spd := Vector2(r1.x - r0.x, r1.z - r0.z).length() / maxf(float(kit.now()) - t0, 0.001)
	await _until(func() -> bool: return _ph() != PH_CTRL, 3.0)
	var st := _stat()
	_a("real", bool(pr.get("real")) and is_equal_approx(float(pr.get("ctrl_max", 0.0)), IDS.FIN_CTRL_REAL) and absf(spd - IDS.FIN_MOVE_REAL) <= 1.0
			and absf(float(st.get("ctrl_t", 0.0)) - IDS.FIN_CTRL_REAL) <= 0.12,
		"18 米外有真人：收紧 %s，操控上限 %.1f 秒（实际 %.2f 秒自动掷），圈速 %.1f 米 / 秒（应 %.0f）" % [str(pr.get("real")), float(pr.get("ctrl_max", 0.0)), float(st.get("ctrl_t", 0.0)), spd, IDS.FIN_MOVE_REAL])
	await _until(func() -> bool: return not _active(), 8.0)      # 2026-12-09 黑洞撑满才收（裁决后 3.65 秒）
	_a("e_end", not _active(), "传承收掉 %s" % str(not _active()))
	_free_extra()

extends RefCounted
## 雷神宙斯走查分片 lz48_x2（2026-12-07）：觉醒「雷暴天穹」—— lz_sky.gd（天色 + 自动天罚）和觉醒的规则加成。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_x2 --v2 -- --tsb-show=yujian --tsb-only=lz48_x2 --touch
## 量的东西：
##   一、觉醒一开：压暗球在（半径 46、淡到 0.62）、雷云开着、发了 FX_AW_SKY
##   二、自动天罚：间隔 2.5 秒（相邻两道落雷的真实间隔）· 预警 0.45 秒 · chip 0.4 · 优先级 锁定目标 < 最近的雷桩 < 身上插着主矛的敌人（三种情况各等一道）·
##       打真人首跳带 pstun 记了账 · 终结冻结（hold_life）时停表
##   三、规则加成：闪现上限 3（kit.dash_total）· 雷影 3 个 3.5 秒（归 lz_blink：它还没写 leave_shade 就打 SKIP）· S1 打空自回 / S5 追加落雷（归 lz_m1：没写打 SKIP）
##   四、觉醒结束：天色 / 雷云收掉、发了关的包、天罚停、闪现上限回 2
##   五、远端：FX_AW_SKY 开 / 关、FX_SMITE 预警 / 落雷都认领，远端的天色能收掉
## 每条一行 `lz48 x2_<名> PASS/FAIL：量到的数`（SKIP = 依赖的模块还是空壳，不算过也不算挂）。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var _extra: Array = []


func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 x2_%s %s：%s" % [name, w._pf(ok), got])


func _skip(name: String, why: String) -> void:
	w._say("lz48 x2_%s SKIP：%s" % [name, why])


func _ms() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _ms()
	while not bool(cond.call()) and _ms() - t0 < max_sec:
		await s.get_tree().process_frame
	return _ms() - t0


func _sky() -> Dictionary:
	var r: Variant = kit.ask("sky", "probe")
	return r if r is Dictionary else {}


func _n_smite() -> int:
	return (_sky().get("smites", []) as Array).size()


func _sent(off: int) -> int:
	return int((kit.sent as Dictionary).get(off, 0))


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _k() -> float:
	return float(kit.units(1.0)) / float(player.call("hero_base")) * float(player.fruit.call("dmg_k", false))


func _keep_on() -> void:
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	player.air.awake_t = maxf(float(player.air.awake_t), 30.0)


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


## 等下一道天罚落下。返回 {ok, warn_at, hit_at（真实秒）, rec（这一道的记录）}
func _next_smite(max_sec: float) -> Dictionary:
	var n0 := _n_smite()
	var w0 := int(_sky().get("warn_n", 0))
	var warn_at := -1.0
	var t0 := _ms()
	while _ms() - t0 < max_sec:
		var sk := _sky()
		if warn_at < 0.0 and int(sk.get("warn_n", 0)) > w0:
			warn_at = _ms()
			await s.call("snap", "lz48_x2_warn%d" % n0)
		if (sk.get("smites", []) as Array).size() > n0:
			var rec: Dictionary = (sk["smites"] as Array)[n0]
			return {"ok": true, "warn_at": warn_at, "hit_at": _ms(), "rec": rec}
		await s.get_tree().process_frame
	return {"ok": false, "warn_at": warn_at, "hit_at": -1.0, "rec": {}}


func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	s.call("_reset")
	if not await w._keep(true):
		return
	kit = w.kit
	_keep_on()
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK), 3.0)
	if int(kit.spear_state()) != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND)
	kit.hold_life(false)
	_keep_on()
	await _t_sky()
	await _t_smite()
	await _t_rules()
	await _t_off()
	await _t_remote()
	_free_extra()
	s.call("flush")


# ---------------------------------------------------------------- 一、天色

func _t_sky() -> void:
	await _until(func() -> bool: return float(_sky().get("alpha", 0.0)) >= IDS.SKY_DIM - 0.01, 2.0)
	var sk := _sky()
	var domes: Array = s.get_tree().get_nodes_in_group("lz48_sky")
	var rad := 0.0
	var dist := 99.0
	if domes.size() > 0:
		var d: Node3D = domes[0]
		dist = d.global_position.distance_to(player.global_position)
		for c: Node in d.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).mesh is SphereMesh:
				rad = ((c as MeshInstance3D).mesh as SphereMesh).radius
	_a("sky", bool(kit.aw()) and bool(sk.get("on")) and bool(sk.get("dome")) and domes.size() == 1 and absf(float(sk.get("alpha", 0.0)) - IDS.SKY_DIM) <= 0.02
			and is_equal_approx(rad, IDS.SKY_R) and dist < 1.0 and bool(sk.get("cloud")),
		"觉醒中：天色开 %s、压暗球 %d 个（半径 %.0f，不透明度 %.3f，应 %.2f；离人 %.2f 米）、雷云 %s" % [
			str(sk.get("on")), domes.size(), rad, float(sk.get("alpha", 0.0)), IDS.SKY_DIM, dist, str(sk.get("cloud"))])
	_a("sky_fx", _sent(IDS.FX_AW_SKY) >= 1, "FX_AW_SKY 发了 %d 次" % _sent(IDS.FX_AW_SKY))
	await s.call("wait", 1.2)      # 等雷云攒两团再拍
	await s.call("snap", "lz48_x2_sky")


# ---------------------------------------------------------------- 二、自动天罚

func _t_smite() -> void:
	var d1: Node3D = w._d(1)
	var d2: Node3D = w._d(2)
	player.air.target = d1
	# ① 只有锁定目标
	var l0 := _lost(d1)
	var a := await _next_smite(4.0)
	if not bool(a["ok"]):
		_a("smite", false, "4 秒没等到天罚（%s）" % str(_sky()))
		return
	var fx_a := _sent(IDS.FX_SMITE)      # kit.sent 是整局累计的：从第一道落下这一刻起按增量比
	var n_a := _n_smite()
	await s.call("snap", "lz48_x2_hit0")
	var u := (_lost(d1) - l0) / _k()
	var ra: Dictionary = a["rec"]
	var lead := float(a["hit_at"]) - float(a["warn_at"])
	_a("smite_lock", str(ra.get("kind")) == "lock" and int(ra.get("hits", 0)) >= 1 and absf(u - IDS.SMITE_U) <= 0.03 and (ra["pos"] as Vector3).distance_to(d1.global_position) < 3.5,
		"只有锁定目标：劈「%s」，落点离中间木桩 %.2f 米，打中 %d 个，木桩掉 %.3f 单位（应 %.1f）" % [
			str(ra.get("kind")), (ra["pos"] as Vector3).distance_to(d1.global_position), int(ra.get("hits", 0)), u, IDS.SMITE_U])
	_a("smite_warn", lead >= IDS.SMITE_WARN - 0.06 and lead <= IDS.SMITE_WARN + 0.1, "预警圈亮起到落雷真实 %.3f 秒（应 %.2f）" % [lead, IDS.SMITE_WARN])
	# ② 立一根雷桩（离木桩远远的）：下一道劈雷桩
	var f: Vector3 = d1.global_position - player.global_position
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	var rp: Vector3 = player.global_position + side * 12.0 - f * 3.0
	rp.y = float(kit.floor_y(rp))
	var rid := int(kit.add_rod(rp))
	l0 = _lost(d1)
	var b := await _next_smite(4.0)
	var rb: Dictionary = b.get("rec", {})
	var gap1 := float(rb.get("at", 0.0)) - float(ra.get("at", 0.0))
	_a("smite_rod", bool(b["ok"]) and str(rb.get("kind")) == "rod" and (rb["pos"] as Vector3).distance_to(rp) < 0.5 and absf(_lost(d1) - l0) < 0.001,
		"场上有雷桩（id %d）：劈「%s」，落点离雷桩 %.2f 米，木桩这回没掉血 %s" % [rid, str(rb.get("kind")), (rb["pos"] as Vector3).distance_to(rp) if bool(b["ok"]) else -1.0, str(absf(_lost(d1) - l0) < 0.001)])
	# ③ 主矛插在右边木桩身上：下一道劈他（雷桩还在）
	var from: Vector3 = kit.hand_pos()
	kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": d2.global_position, "speed": IDS.S1_SPEED})
	kit.spear_set(IDS.SP_IN_FOE, d2, d2.global_position, {"para": 0.0, "dir": f})
	kit.spear_keep(6.0)
	var l2 := _lost(d2)
	var c := await _next_smite(4.0)
	var rc: Dictionary = c.get("rec", {})
	var gap2 := float(rc.get("at", 0.0)) - float(rb.get("at", 0.0))
	var fx_n := _sent(IDS.FX_SMITE) - fx_a
	var sm_n := _n_smite() - n_a
	await s.call("snap", "lz48_x2_hit2")
	_a("smite_spear", bool(c["ok"]) and str(rc.get("kind")) == "spear" and int(rc.get("hits", 0)) >= 1 and _lost(d2) - l2 > 0.3 * _k(),
		"主矛插在右边木桩身上（状态 %s，雷桩还在 %d 根）：劈「%s」，他掉 %.3f 单位" % [
			str(IDS.SP_NAMES[int(kit.spear_state())]), int(kit.ask("anchor", "count")), str(rc.get("kind")), (_lost(d2) - l2) / _k()])
	_a("smite_gap", absf(gap1 - IDS.SMITE_GAP) <= 0.08 and absf(gap2 - IDS.SMITE_GAP) <= 0.08 and sm_n == 2 and fx_n == 2 * sm_n,
		"相邻两道落雷间隔 %.3f / %.3f 秒（应 %.1f）；后两道期间 FX_SMITE 发了 %d 次 = （预警 + 落雷）× %d 道" % [gap1, gap2, IDS.SMITE_GAP, fx_n, sm_n])
	kit.spear_set(IDS.SP_HAND)
	kit.ask("anchor", "pop", [rid])
	# ④ 锁定的是真人（扮真人的木桩）：首跳带 pstun 记了账
	var hp: Vector3 = d1.global_position + side * 9.0
	var real := _dummy(hp, true)
	await _frames(2)
	player.air.target = real
	var d := await _next_smite(4.0)
	var rd: Dictionary = d.get("rec", {})
	var sky_mod: Variant = (kit.get("_mods") as Dictionary).get("sky")
	var stunned: Dictionary = sky_mod.get("_stunned")
	var lh: Dictionary = kit.last_hit
	_a("smite_real", bool(d["ok"]) and str(rd.get("kind")) == "lock" and int(rd.get("hits", 0)) >= 1 and stunned.has(real.get_instance_id()) and bool(lh.get("real", false)),
		"锁定真人：劈「%s」打中 %d 个，首跳 pstun 记账 %s（账上 %d 人），kit.last_hit %s" % [str(rd.get("kind")), int(rd.get("hits", 0)), str(stunned.has(real.get_instance_id())), stunned.size(), str(lh)])
	player.air.target = d1
	# ⑤ 终结冻结时停表
	kit.hold_life(true)
	var cd0 := float(_sky().get("cd", 0.0))
	await s.call("wait", 0.4)
	var cd1 := float(_sky().get("cd", 0.0))
	kit.hold_life(false)
	await s.call("wait", 0.3)
	var cd2 := float(_sky().get("cd", 0.0))
	_a("smite_hold", absf(cd1 - cd0) < 0.001 and cd2 < cd1 - 0.2, "hold_life 中倒计时 %.3f → %.3f（不走）；放开 0.3 秒后 %.3f（接着走）" % [cd0, cd1, cd2])
	_free_extra()


# ---------------------------------------------------------------- 三、规则加成

func _t_rules() -> void:
	# 闪现 3 次上限：player.dash_n 满 2 以后回充流进 kit 的第三格
	player.dash_n = Player.DASH_MAX
	kit.set("_dash_bonus", 0.0)      # 第三格清空，量它回满要多久
	var want_t: float = Player.DASH_REGEN / IDS.DASH_REGEN_K
	var t := await _until(func() -> bool: return float(kit.dash_total()) >= IDS.DASH_CAP_AW - 0.001, 4.0)
	await s.call("wait", 0.5)
	var tot := float(kit.dash_total())
	_a("dash3", absf(tot - IDS.DASH_CAP_AW) <= 0.001 and absf(t - want_t) <= 0.3, "觉醒中闪现攒到 %.3f 次（上限 %.0f；第三格用了 %.2f 秒回满，应约 %.2f）" % [tot, IDS.DASH_CAP_AW, t, Player.DASH_REGEN / IDS.DASH_REGEN_K])
	# 雷影 3 个 3.5 秒：归 lz_blink
	var bl: Variant = (kit.get("_mods") as Dictionary).get("blink")
	if bl != null and (bl as Object).has_method("leave_shade"):
		for i in 4:
			kit.ask("blink", "leave_shade", [player.global_position + Vector3(float(i) * 3.0 + 3.0, 0.0, 6.0)])
			await _frames(2)
		var sh: Array = kit.shades()
		var left_max := 0.0
		for e: Variant in sh:
			left_max = maxf(left_max, float((e as Dictionary).get("left", 0.0)))
		_a("shade3", sh.size() == IDS.SHADE_MAX_AW and left_max <= IDS.SHADE_LIFE_AW + 0.01 and left_max >= IDS.SHADE_LIFE_AW - 0.3,
			"连留 4 个雷影：场上 %d 个（上限 %d），最长还剩 %.2f 秒（应 %.1f）" % [sh.size(), IDS.SHADE_MAX_AW, left_max, IDS.SHADE_LIFE_AW])
	else:
		_skip("shade3", "lz_blink 还没写 leave_shade（空壳）：觉醒 3 个 / 3.5 秒量不了，数在 IDS.SHADE_MAX_AW / SHADE_LIFE_AW")
	var m1: Variant = (kit.get("_mods") as Dictionary).get("m1")
	if m1 == null or not (m1 as Object).has_method("m1_press"):
		_skip("s1_return", "lz_m1 还没写（空壳）：觉醒 S1 打空 %.1f 秒自回、S5 追加落雷 %.1f 量不了" % [IDS.S1_AW_RETURN, IDS.S5_AW_U])
	else:
		_skip("s1_return", "lz_m1 写了：觉醒 S1 打空自回 / S5 追加落雷归 lz48_m1 分片量")


# ---------------------------------------------------------------- 四、觉醒结束

func _t_off() -> void:
	var n0 := _n_smite()
	var sent0 := _sent(IDS.FX_AW_SKY)
	player.air.end_awaken()
	await _until(func() -> bool: return not bool(kit.aw()), 1.0)
	await _frames(3)
	var sk := _sky()
	var tot := float(kit.dash_total())
	var on_after := bool(sk.get("on"))
	await s.call("wait", IDS.SKY_OUT + 0.4)
	await s.call("snap", "lz48_x2_off")
	var domes: int = s.get_tree().get_nodes_in_group("lz48_sky").size()
	await s.call("wait", IDS.SMITE_GAP + 0.6)
	_a("off", not bool(kit.aw()) and not on_after and domes == 0 and _sent(IDS.FX_AW_SKY) == sent0 + 1 and _n_smite() == n0 and tot <= IDS.DASH_CAP + 0.001
			and bool(player.fruit.get("active")),
		"觉醒结束：天色开 %s、%.1f 秒后压暗球 %d 个、关的包发了 %d 次、之后 %.1f 秒里天罚 +%d 道、闪现池 %.2f（上限回 %.0f）、传承还在 %s" % [
			str(on_after), IDS.SKY_OUT + 0.4, domes, _sent(IDS.FX_AW_SKY) - sent0, IDS.SMITE_GAP + 0.6, _n_smite() - n0, tot, IDS.DASH_CAP, str(player.fruit.get("active"))])


# ---------------------------------------------------------------- 五、远端

func _t_remote() -> void:
	var t: SceneTree = s.get_tree()
	var p: Vector3 = player.global_position + Vector3(0.0, 0.0, 30.0)
	var r1: Variant = IDS.soft("sky", "remote_fx", [IDS.FX_AW_SKY, p, Vector3.UP, IDS.roll(1, 0, true), Color.WHITE])
	await _frames(3)
	var n1: int = t.get_nodes_in_group("lz48_rsky").size()
	var r2: Variant = IDS.soft("sky", "remote_fx", [IDS.FX_AW_SKY, p, Vector3.UP, IDS.roll(0, 0, true), Color.WHITE])
	await s.call("wait", IDS.SKY_OUT + 0.4)
	var n2: int = t.get_nodes_in_group("lz48_rsky").size()
	var r3: Variant = IDS.soft("sky", "remote_fx", [IDS.FX_SMITE, p, Vector3.UP * 6.0, IDS.roll(0, 26, true), Color.WHITE])
	var r4: Variant = IDS.soft("sky", "remote_fx", [IDS.FX_SMITE, p, Vector3.UP * 6.0, IDS.roll(1, 26, true), Color.WHITE])
	_a("remote", r1 is bool and bool(r1) and r2 is bool and bool(r2) and n1 == 1 and n2 == 0 and r3 is bool and bool(r3) and r4 is bool and bool(r4),
		"远端：FX_AW_SKY 开 %s（天色节点 %d）→ 关 %s（%.1f 秒后 %d 个）；FX_SMITE 预警 %s / 落雷 %s" % [str(r1), n1, str(r2), IDS.SKY_OUT + 0.4, n2, str(r3), str(r4)])

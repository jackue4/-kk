extends RefCounted
## 雷神宙斯走查分片 lz48_intro（2026-12-07）：登场演出的自定义画面 —— lz_final.cine_fx（DESIGN 第八节）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_intro --v2 -- --tsb-show=yujian --tsb-only=lz48_intro --touch
## 三趟：
##   一、完整演一遍：时长 2.2 秒 · 0.35 秒雷柱（炸地调到了、Destruct 记到）· 天色暗到觉醒时的 0.75 成、演完收掉 · 雷冠光弧凝了几段 ·
##       从天而降的矛交还肩后、演完主矛在手（状态 HAND + 肩后有矛节点）· 通用登场镜头演了、演完镜头 / 界面还回来 · 远端简化版认领 EAT_BEGIN
##   二、演到一半主矛被真的用掉（spear_set FLYING）：演出用的那把当场不演了（记 used），主矛照常能回手
##   三、演到矛插在面前时传承被结束：天色 / 演出用的矛都收干净
## 每条一行 `lz48 intro_<名> PASS/FAIL：量到的数`。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Destruct := preload("res://scripts/destruct.gd")
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")

var w: Variant
var s: Variant
var player: Variant
var kit: Variant


func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 intro_%s %s：%s" % [name, w._pf(ok), got])


func _ms() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _pr() -> Dictionary:
	var r: Variant = kit.ask("final", "probe")
	return r if r is Dictionary else {}


func _stat() -> Dictionary:
	var m: Variant = (kit.get("_mods") as Dictionary).get("final")
	return m.get("stat") if m != null else {}


func _sky() -> Dictionary:
	var r: Variant = kit.ask("sky", "probe")
	return r if r is Dictionary else {}


## 场上还有几把矛节点（lz_spear 的节点都在组 lz48_fx 里、有 stick_ground 方法）
func _spears() -> int:
	var n := 0
	for nd: Node in s.get_tree().get_nodes_in_group("lz48_fx"):
		if is_instance_valid(nd) and not nd.is_queued_for_deletion() and nd.has_method("stick_ground"):
			n += 1
	return n


## 各把矛的长度（查是谁的矛没收）
func _spear_sizes() -> String:
	var out: Array = []
	for nd: Node in s.get_tree().get_nodes_in_group("lz48_fx"):
		if is_instance_valid(nd) and not nd.is_queued_for_deletion() and nd.has_method("stick_ground"):
			var sz := "%.1f" % float(nd.get("size")) if (nd.get("size") is float or nd.get("size") is int) else "?"
			out.append("%s 米 · 状态 %s · %s · 挂在 %s" % [sz, str(nd.get("state")), "显示" if (nd as Node3D).visible else "藏着", str(nd.get_parent().name) if nd.get_parent() != null else "-"])
	return " | ".join(out)


func _ui_hidden() -> int:
	var n := 0
	var scene: Node = s.get_tree().current_scene
	for k: String in ["hud", "touch", "level_ui"]:
		var nd: Variant = scene.get(k) if scene != null else null
		if nd is Node and is_instance_valid(nd) and (nd as Node).has_meta("cine_hide_n"):
			n += 1
	return n


## 传承收掉、站好、吃下去。返回吃没吃成（吃成了 kit 已经换成本传承的）
func _eat() -> bool:
	var fr: Node = player.fruit
	s.call("_reset")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	await s.call("wait", 0.8)      # 上一趟的特效根 / 天色收完
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	if int(player.air.state) == int(player.air.A.ATTACK):
		player.air._to_idle()
	var ok := bool(fr.call("eat"))
	kit = player.get("kit")
	w.kit = kit
	return ok and kit != null and str(kit.name) == IDS.NODE


func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	await _full()
	await _used()
	await _cut()
	player.fruit.set("fruit_t", maxf(float(player.fruit.get("fruit_t")), 12.0))
	s.call("flush")


# ---------------------------------------------------------------- 一、完整演一遍

func _full() -> void:
	var b0 := int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"])
	var sp0 := 0
	if not await _eat():
		_a("eat", false, "吃不了")
		return
	sp0 = _spears()
	var t0 := _ms()
	var cine_seen := false
	var a_max := 0.0
	var hand_all := true
	var back_hidden := false
	var shots := [0.45, 0.9, 1.36, 1.72, 2.05]
	var si := 0
	var blast_at := -1.0
	while bool(_pr().get("intro")) and _ms() - t0 < 5.0:
		var t := float(_pr().get("intro_t", 0.0))
		if InhCine.node_of(player) != null:
			cine_seen = true
		a_max = maxf(a_max, float(_sky().get("alpha", 0.0)))
		if int(kit.spear_state()) != IDS.SP_HAND:
			hand_all = false
		if t > 0.6 and t < 1.0:
			var bs: Variant = IDS.soft("look", "spear_of", [player])
			if bs == null or (IDS.ok(bs) and not bool((bs as Object).call("shown"))):
				back_hidden = true
		if blast_at < 0.0 and int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"]) > b0:
			blast_at = t
		if si < shots.size() and t >= float(shots[si]):
			await s.call("snap", "lz48_intro_%d" % si)
			si += 1
		await s.get_tree().process_frame
	var real := _ms() - t0
	var st := _stat()
	var it := float(st.get("intro_t", 0.0))
	_a("dur", it >= IDS.INTRO_DUR and it <= IDS.INTRO_DUR + 0.12, "演出时间线走了 %.3f 秒（应 %.1f），从吃下去到收尾真实 %.2f 秒" % [it, IDS.INTRO_DUR, real])
	var pa := float(st.get("intro_pillar_at", -1.0))
	_a("pillar", pa >= IDS.INTRO_PILLAR_AT - 0.03 and pa <= IDS.INTRO_PILLAR_AT + 0.12, "贯天雷柱在 %.3f 秒（应 %.2f）" % [pa, IDS.INTRO_PILLAR_AT])
	var blasts := int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"]) - b0
	_a("blast", int(st.get("intro_blast", 0)) == 1 and (not Destruct.on or blasts >= 1),
		"炸地：模块调了 %d 次（半径 %.1f 力度 %.1f），Destruct（开着 %s）记到 %d 次、第一次在 %.2f 秒" % [
			int(st.get("intro_blast", 0)), float(IDS.INTRO_BLAST[0]), float(IDS.INTRO_BLAST[1]), str(Destruct.on), blasts, blast_at])
	var want_a := IDS.SKY_DIM * IDS.SKY_INTRO
	_a("sky", absf(a_max - want_a) <= 0.05, "天色最暗到 %.3f（应 %.2f × %.2f = %.3f）" % [a_max, IDS.SKY_DIM, IDS.SKY_INTRO, want_a])
	_a("arcs", int(st.get("intro_arcs", 0)) >= 6, "雷冠光弧凝了 %d 段（%.2f ~ %.1f 秒每 %.2f 秒一段）" % [int(st.get("intro_arcs", 0)), IDS.INTRO_PILLAR_AT, IDS.INTRO_SPEAR_AT, IDS.INTRO_CROWN_GAP])
	await _frames(4)
	var sn: Variant = kit.spear_node()
	var shown := IDS.ok(sn) and bool((sn as Object).call("shown"))
	_a("spear", hand_all and int(kit.spear_state()) == IDS.SP_HAND and str(st.get("intro_spear")) == "adopt" and shown and back_hidden,
		"主矛状态全程在手 %s、演完 %s；从天而降的那把：%s；演出中肩后的矛收起过 %s；演完肩后有矛且显示着 %s" % [
			str(hand_all), str(IDS.SP_NAMES[int(kit.spear_state())]), str(st.get("intro_spear")), str(back_hidden), str(shown)])
	await s.call("snap", "lz48_intro_end")
	# 通用登场镜头演完：镜头 / 界面还回来；天色收掉；场上只剩肩后那一把矛
	var g := 0
	while g < 120 and InhCine.node_of(player) != null:
		g += 1
		await s.get_tree().process_frame
	await s.call("wait", 0.7)
	_a("cine", (cine_seen or not InhCine.enabled) and float(player.cam.cine_k) <= 0.001 and _ui_hidden() == 0 and s.get_tree().get_nodes_in_group("lz48_sky").is_empty() and _spears() <= maxi(sp0, 1),
		"通用登场镜头演了 %s（开着 %s）；演完 cine_k %.3f、还藏着的界面 %d、天色节点 %d、矛节点 %d（吃下去时 %d）；预热摆了 %d 个节点" % [
			str(cine_seen), str(InhCine.enabled), float(player.cam.cine_k), _ui_hidden(), s.get_tree().get_nodes_in_group("lz48_sky").size(), _spears(), sp0, int(st.get("warm_n", 0))])
	var p: Vector3 = player.global_position + Vector3(40.0, 0.0, 0.0)
	var r1: Variant = IDS.soft("final", "remote_fx", [IDS.FX_EAT, p, Vector3.UP, IDS.roll(IDS.EAT_BEGIN, 0, false), Color.WHITE])
	var r2: Variant = IDS.soft("final", "remote_fx", [IDS.FX_EAT, p, Vector3.UP, IDS.roll(IDS.EAT_END, 0, false), Color.WHITE])
	_a("remote", r1 is bool and bool(r1) and r2 is bool and not bool(r2), "远端：EAT_BEGIN 认领 %s（简化版雷柱）、EAT_END 认领 %s（留给 kit 清场）" % [str(r1), str(r2)])


# ---------------------------------------------------------------- 二、演到一半主矛被真的用掉

func _used() -> void:
	if not await _eat():
		_a("eat2", false, "吃不了")
		return
	var sp0 := _spears()
	var t0 := _ms()
	while float(_pr().get("intro_t", 0.0)) < 0.7 and _ms() - t0 < 3.0:
		await s.get_tree().process_frame
	var from: Vector3 = kit.hand_pos()
	var to: Vector3 = from + (player.air._fwd() as Vector3) * 12.0
	var flew := bool(kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": to, "speed": IDS.S1_SPEED}))
	await _frames(3)
	var why := str(_stat().get("intro_spear"))
	kit.spear_set(IDS.SP_IN_GROUND, null, to, {"dir": player.air._fwd()})
	await _frames(2)
	kit.spear_set(IDS.SP_HAND)
	while bool(_pr().get("intro")) and _ms() - t0 < 5.0:
		await s.get_tree().process_frame
	await _frames(6)
	var sn: Variant = kit.spear_node()
	_a("used", flew and why == "used" and str(_stat().get("intro_spear")) == "used" and int(kit.spear_state()) == IDS.SP_HAND and IDS.ok(sn) and _spears() <= sp0,
		"0.7 秒时主矛掷出去 %s：演出用的那把记 %s；演完主矛 %s、肩后有矛 %s、场上矛节点 %d（吃下去时 %d）" % [str(flew), why, str(IDS.SP_NAMES[int(kit.spear_state())]), str(IDS.ok(sn)), _spears(), sp0])


# ---------------------------------------------------------------- 三、矛插在面前时传承被结束

func _cut() -> void:
	if not await _eat():
		_a("eat3", false, "吃不了")
		return
	var sp0 := _spears()
	var t0 := _ms()
	while float(_pr().get("intro_t", 0.0)) < IDS.INTRO_SPEAR_AT + 0.1 and _ms() - t0 < 4.0:
		await s.get_tree().process_frame
	var sp_mid := _spears()
	var mid := "演到 %.2f 秒：矛节点 %d（吃下去时 %d）、天色 %.2f" % [float(_pr().get("intro_t", 0.0)), sp_mid, sp0, float(_sky().get("alpha", 0.0))]
	player.fruit.call("end", "reset")
	await _frames(2)
	var on := bool(_pr().get("intro"))
	await s.call("wait", 1.2)
	_a("cut", not on and sp_mid == sp0 + 1 and _spears() <= sp0 and s.get_tree().get_nodes_in_group("lz48_sky").is_empty() and _ui_hidden() == 0 and float(player.cam.cine_k) <= 0.001,
		"%s → 传承被结束：演出还在走 %s；1.2 秒后矛节点 %d（演出那把收了；剩下的：%s）、天色节点 %d、还藏着的界面 %d、cine_k %.3f" % [
			mid, str(on), _spears(), _spear_sizes(), s.get_tree().get_nodes_in_group("lz48_sky").size(), _ui_hidden(), float(player.cam.cine_k)])
	# 给后面的分片留一个开着的传承
	await _eat()
	var g := 0
	while g < 240 and (bool(_pr().get("intro")) or InhCine.node_of(player) != null):
		g += 1
		await s.get_tree().process_frame

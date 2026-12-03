extends Node
## 万仙乱斗（2026-12-03）：把每枚可玩上古传承的真实出招录成「联机画面」片段，给乱斗场（scripts/brawl/）的 AI 回放。
## 录的就是联机时别人那边看得到的东西（net.gd 每包发的那些 + 英雄技能画面号），所以 AI 回放出来和真人联机一模一样：
##   · 每帧：位置 / 朝向 / 速度（相对出手那一刻的站位和朝向）、状态（st）、状态位（pvp_flags：传承外形 / 觉醒 / 形态 / 隐身……）
##   · 姿势：rig.play_n 变了就记一条（姿势名 = 远端木偶 rig.play 的那个名字）
##   · 画面：kit 调 HeroFx.send → player 的 meta "net" → 这里的 send_hero_fx（号 / 位置 / 方向 / roll，位置方向转成相对的）
##   · 命中：木桩挨的每一下（多少个单位 = 伤害 ÷ hero_base、方向、击退、挑飞）
## 跑法（隐藏窗口，--rec-ids 逗号分开，不给就全部可玩的；--rec-out 输出文件，默认 _shots/brawl/clips_<tag>.res）：
##   python -I _tasks/trailer/run_hidden.py . _shots/brawl_rec_a --resolution 640x360 -- --hub-shot --brawl-rec --rec-ids=a,b,c --rec-out=...
## 几份输出再用 --brawl-merge 合成 scripts/brawl/brawl_clips.res（_tasks/brawl/run_rec.py 全包了）。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const HZ := 30.0
const ACTS := [
	# [名字, 动作, 槽, 觉醒, 终结, 站位距离, 最长录多久]
	["m1", "m1", -1, false, false, 3.0, 3.2],
	["e", "skill", 0, false, false, 7.0, 3.6],
	["z", "skill", 1, false, false, 7.0, 3.6],
	["q", "skill", 2, false, false, 7.0, 3.6],
	["r", "skill", 3, false, false, 7.0, 4.2],
	["ae", "skill", 0, true, false, 7.0, 3.6],
	["az", "skill", 1, true, false, 7.0, 3.6],
	["aq", "skill", 2, true, false, 7.0, 3.6],
	["am1", "m1", -1, true, false, 3.0, 3.2],
	["fin", "skill", 3, true, true, 8.0, 8.0],
]

## 2026-12-03 第二轮：英雄本身的招也录（用户：「所有角色的技能也要用起来，近身格斗攻击，蓄力飞剑光刃，英雄技能，这些都要触发」）。
## --rec-heroes=yujian,canghong,shuanghua：每位英雄录一套，片段 id = "hero:<英雄id>"
const HERO_ACTS := [
	# [名字, 动作, 参数（m1 按几下 / 蓄力方向 / 技能槽 / 飞剑连发几柄）, 觉醒, 终结, 站位距离, 最长录多久]
	["m1a", "m1", 2, false, false, 3.0, 1.9],
	["m1b", "m1", 3, false, false, 3.0, 2.5],
	["m1c", "m1", 6, false, false, 3.0, 3.6],
	["m1r", "m1", 4, false, false, 12.0, 3.4],      # 远处起手：冲过去接连段
	["hv_fwd", "heavy", "fwd", false, false, 7.0, 2.8],
	["hv_up", "heavy", "up", false, false, 6.0, 2.8],
	["hv_down", "heavy", "down", false, false, 7.0, 2.8],
	["shot", "shot", 5, false, false, 15.0, 2.6],
	["e", "skill", 0, false, false, 7.0, 3.6],
	["z", "skill", 1, false, false, 7.0, 3.6],
	["q", "skill", 2, false, false, 7.0, 3.6],
	["r", "skill", 3, false, false, 7.0, 4.2],
	["ae", "skill", 0, true, false, 7.0, 3.6],
	["az", "skill", 1, true, false, 7.0, 3.6],
	["aq", "skill", 2, true, false, 7.0, 3.6],
	["am1", "m1", 6, true, false, 3.0, 3.6],
	["ahv", "heavy", "fwd", true, false, 7.0, 2.8],
	["ashot", "shot", 6, true, false, 15.0, 2.6],
	["fin", "skill", 3, true, true, 8.0, 8.0],
]
## 联机那边能画出来的战斗事件（net.gd FX_KINDS 那一套）：录下来，回放时照着画火星 / 冲击波 / 砸地
const EV_KINDS := ["air_hit", "air_blocked", "air_launch", "air_crash", "air_vanish", "air_guard", "air_skill", "air_parry", "air_break"]

var m: Node
var arg := ""
var _proj: Array = []
var _ev: Array = []
var _sink_prev := Callable()
var player: Player
var dummy: Node3D
var _rec := false
var _t0 := 0.0
var _p0 := Vector3.ZERO
var _yaw0 := 0.0
var _b := Basis.IDENTITY          # 世界 → 相对（绕 Y 转 -yaw0）
var _ts: PackedFloat32Array
var _ps: PackedVector3Array
var _ys: PackedFloat32Array
var _vs: PackedVector3Array
var _ss: PackedInt32Array
var _fs: PackedInt32Array
var _poses: Array = []
var _fx: Array = []
var _hits: Array = []
var _pose_n := -1
var _last_evt := 0.0
var _clips: Array = []
var _sink: Node


class FxSink extends Node:
	var rec: Node
	var active := false      # combat_registry.net_of / dragon_summon 这些看它：当成没联网（只有 HeroFx.send 不看它，照样发过来）
	func send_hero_fx(kind: int, pos: Vector3, dir: Vector3, roll: float) -> void:
		rec.call("on_fx", kind, pos, dir, roll)


class RecDummy extends EnemyDummy:
	var rec: Node
	var _kb := 0.0
	var _lift := 0.0
	func air_hit(a: Node3D, info: Dictionary) -> int:
		_kb = float(info.get("kb", 3.0))
		var lk: Variant = info.get("launch", "")
		_lift = 1.0 if (lk is String and ["fwd", "up", "down"].has(lk)) else (float(lk) if (lk is float or lk is int) else 0.0)
		var r := super(a, info)
		_kb = 0.0
		_lift = 0.0
		return r
	func take_hit(dmg: float, dir: Vector3, color: Color) -> void:
		if rec != null and alive:
			rec.call("on_hit", dmg, dir, _kb, _lift)
		super(dmg, dir, color)
		if not alive:
			alive = true      # 录的时候不许打死（碎掉再长回来那 2.5 秒里打不着）
			hp = max_hp
			_model.visible = true
			_bar.visible = true


func _ready() -> void:
	get_viewport().gui_disable_input = true
	_run.call_deferred()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()


func _opt(prefix: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _wait(sec: float) -> void:
	var t1 := _now() + sec
	while _now() < t1:
		_keep()
		await get_tree().process_frame


func _keep() -> void:
	if player == null:
		return
	if player.melee.hp < 60.0:
		player.melee.hp = 100.0
	var fr: Node = player.fruit
	if fr != null and bool(fr.get("active")):
		fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 8.0))
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _run() -> void:
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Engine.max_fps = 60
	await _wait(1.5)
	await m.call("_goto_test_hall")
	await _wait(1.0)
	var host: Node3D = m.get("_hall_root")
	player.set_realm(int(_opt("--rec-realm=", "5")), false)
	var fwd: Vector3 = player.cam.flat_forward()
	var d := RecDummy.new()
	d.rec = self
	d.kind = 1
	d.max_hp = 1.0e9
	d.hp = d.max_hp
	d.position = player.global_position + fwd * 16.0 + Vector3(0.0, 3.0, 0.0)
	host.add_child(d)
	dummy = d
	_sink = FxSink.new()
	(_sink as FxSink).rec = self
	add_child(_sink)
	var ids: Array = []
	var want := _opt("--rec-ids=")
	var heroes := _opt("--rec-heroes=")
	if want != "":
		ids = Array(want.split(","))
	elif heroes == "":
		for e: Dictionary in InhDefs.ROSTER:
			if InhDefs.playable(str(e["id"])):
				ids.append(str(e["id"]))
	print("[brawl-rec] 开始：%d 枚 %s · 英雄 %s" % [ids.size(), str(ids), heroes])
	var t_all := _now()
	for id: String in ids:
		if not InhDefs.has(id) or not InhDefs.playable(id):
			print("[brawl-rec] 跳过 %s（不能装配）" % id)
			continue
		await _record_inherit(id)
	if heroes != "":
		for hid: String in heroes.split(","):
			await _record_hero(hid)
	var out := _opt("--rec-out=", "res://_shots/brawl/clips_%s.res" % _opt("--rec-tag=", "all"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var res := Resource.new()
	res.set_meta("clips", _clips)
	var err := ResourceSaver.save(res, out)
	print("[brawl-rec] 存 %d 段 → %s（%s）· 用时 %.0f 秒" % [_clips.size(), out, error_string(err), _now() - t_all])
	print("[brawl-rec] RESULT %s" % ("PASS" if err == OK and not _clips.is_empty() else "FAIL"))
	await _wait(0.3)
	get_tree().quit()


func _eat(id: String) -> bool:
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.set("autosave", false)
	store.call("grant", id, 1, 0, true)
	var data: Dictionary = store.call("data")
	var e: Dictionary = (data["owned"] as Dictionary)[id]
	e["lv"] = InhDefs.MAX_LV
	e["aw"] = 4
	e["cnt"] = 99
	data["bound"] = id
	data["eq"] = id
	var fr: Node = player.fruit
	fr.call("equipped_id", true)
	fr.call("refresh", id)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	_place(6.0)
	await _wait(0.3)
	_place(6.0)
	# 吃下去那一下（登场演出）也录一段：AI 出场 / 复活时放
	_begin()
	var ok := bool(fr.call("eat"))
	var t1 := _now() + 1.9
	while _now() < t1:
		_keep()
		await get_tree().process_frame
		_sample()
	_end()
	if ok:
		_clips.append(_pack(id, ["eat", "eat", -1, false, false, 6.0, 1.9]))
	return ok


## 觉醒那一下（远端看到的：状态位 32 + 各 kit 自己发的觉醒画面）录一段
func _awaken_rec(id: String) -> void:
	_place(6.0)
	_begin()
	player.air.awaken = 100.0
	player.air.press_awaken()
	var t1 := _now() + 2.2
	while _now() < t1:
		_keep()
		await get_tree().process_frame
		_sample()
	_end()
	_clips.append(_pack(id, ["awaken", "awaken", -1, true, false, 6.0, 2.2]))


func _clean() -> void:
	var fr: Node = player.fruit
	if bool(fr.get("active")):
		fr.call("end", "reset")
	if player.air.awake_t > 0.0:
		player.air.awake_t = 0.0
	await _wait(0.5)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)


func _place(dist: float) -> void:
	var dd := dummy as EnemyDummy
	dd.hp = dd.max_hp
	dd.alive = true
	dd.set("_kv", Vector3.ZERO)
	dd.set("_koff", Vector3.ZERO)
	var bc: Vector3 = dd.home
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	player.air._to_idle()
	var fwd: Vector3 = player.cam.flat_forward()
	var to := bc - fwd * dist
	player.global_position = to
	player.velocity = Vector3.ZERO
	var dv := bc - to
	var yaw := atan2(-dv.x, -dv.z)
	player.face_now(yaw)
	player.air.face_yaw = yaw
	player.air.has_face = true
	player.air.target = dummy
	player.cam.snap(yaw, -0.12, float(player.cam.get("zoom")))


func _reset_cds() -> void:
	var k: Node = player.kit
	if k == null:
		return
	for i in 4:
		(k.get("cds") as Array)[i] = 0.0
		(k.get("cds_aw") as Array)[i] = 0.0
	if k.has_method("breath_refill"):
		k.call("breath_refill")
	player.mp = player.mp_max()
	player.dash_n = Player.DASH_MAX


func _record_inherit(id: String) -> void:
	var t_id := _now()
	var ok := await _eat(id)
	if not ok:
		print("[brawl-rec] %s 吃不下去，跳过" % id)
		await _clean()
		return
	var got := 0
	for a: Array in ACTS:
		var fr: Node = player.fruit
		if not bool(fr.get("active")):
			fr.set("cd_t", 0.0)
			fr.set("weak_t", 0.0)
			_place(6.0)
			fr.call("eat")
			await _wait(1.9)
		var aw: bool = a[3]
		if aw and player.air.awake_t <= 0.0:
			if not _has_clip(id, "awaken"):
				await _awaken_rec(id)
			else:
				player.air.awaken = 100.0
				player.air.press_awaken()
				await _wait(2.2)
		elif not aw and player.air.awake_t > 0.0:
			player.air.awake_t = 0.001
			await _wait(0.4)
		_reset_cds()
		_place(float(a[5]))
		await _wait(0.35)
		_place(float(a[5]))
		var c := await _record_act(id, a)
		if not c.is_empty():
			_clips.append(c)
			got += 1
		if bool(a[4]):
			await _wait(0.8)      # 终结放完传承收掉了：下一枚重新吃
	print("[brawl-rec] %s：录了 %d 段（%.0f 秒）" % [id, got, _now() - t_id])
	await _clean()


## 一位英雄的整套：拳脚连段（短 / 中 / 满 / 远处冲过去接）、蓄力三式（苍鸿是光刀）、飞剑连发、四技能、觉醒、觉醒后的几招、终结
func _record_hero(hid: String) -> void:
	var t_id := _now()
	await _clean()
	player.set_hero(hid)
	player.set_realm(int(_opt("--rec-realm=", "5")), false)
	await _wait(0.6)
	var id := "hero:" + hid
	var got := 0
	for a: Array in HERO_ACTS:
		var aw: bool = a[3]
		if aw and player.air.awake_t <= 0.0:
			_reset_cds()
			if not _has_clip(id, "awaken"):
				await _awaken_rec(id)
			else:
				player.air.awaken = 100.0
				player.air.press_awaken()
				await _wait(2.2)
		elif not aw and player.air.awake_t > 0.0:
			player.air.awake_t = 0.001
			await _wait(0.4)
		if aw:
			player.air.awake_t = maxf(player.air.awake_t, 9.0)      # 觉醒那几招录完之前别掉
		_reset_cds()
		player.air.set("_shot_cd", 0.0)
		_place(float(a[5]))
		await _wait(0.35)
		_place(float(a[5]))
		var c := await _record_act(id, a)
		if not c.is_empty():
			_clips.append(c)
			got += 1
		if bool(a[4]):
			await _wait(0.8)
	print("[brawl-rec] %s：录了 %d 段（%.0f 秒）" % [id, got, _now() - t_id])
	player.air.awake_t = 0.0
	await _wait(0.5)


func _has_clip(id: String, act: String) -> bool:
	for c: Dictionary in _clips:
		if str(c["id"]) == id and str(c["act"]) == act:
			return true
	return false


func _begin() -> void:
	_t0 = _now()
	_p0 = player.global_position
	_yaw0 = player.visual.rotation.y
	_b = Basis(Vector3.UP, -_yaw0)
	_ts = PackedFloat32Array()
	_ps = PackedVector3Array()
	_ys = PackedFloat32Array()
	_vs = PackedVector3Array()
	_ss = PackedInt32Array()
	_fs = PackedInt32Array()
	_poses = []
	_fx = []
	_hits = []
	_pose_n = -1
	_last_evt = 0.0
	_proj = []
	_ev = []
	player.set_meta("net", _sink)
	# 飞剑 / 光刀 / 法术（spell_projectile 的 net_sink）和战斗事件（命中火星、挑飞、砸地……）也录
	_sink_prev = Proj.net_sink
	Proj.net_sink = on_proj
	if not player.melee.combat_event.is_connected(on_ev):
		player.melee.combat_event.connect(on_ev)
	_rec = true
	_sample()


func _end() -> void:
	_rec = false
	if player.has_meta("net"):
		player.remove_meta("net")
	if Proj.net_sink == Callable(self, "on_proj"):
		Proj.net_sink = _sink_prev
	if player.melee.combat_event.is_connected(on_ev):
		player.melee.combat_event.disconnect(on_ev)


## 放了一柄飞剑 / 一道光刀：起点 / 瞄准点转成相对的，参数只留能存的（伤害不要：回放只是画面）
func on_proj(k: int, from: Vector3, tgt: Variant, aim: Vector3, opts: Dictionary) -> void:
	if not _rec:
		return
	_last_evt = _now() - _t0
	var o := {}
	for key: Variant in opts.keys():
		var v: Variant = opts[key]
		var ks := str(key)
		if ks == "dmg" or ks == "remote" or ks == "ghost" or ks == "trauma":
			continue
		if v is Vector3:
			o[ks] = (_b * (v as Vector3)) if ks == "dir0" else (_b * ((v as Vector3) - _p0))
		elif v is bool or v is int or v is float or v is String or v is Color:
			o[ks] = v
	var at_dummy: bool = tgt != null and is_instance_valid(tgt) and tgt == dummy
	_proj.append([_last_evt, k, _b * (from - _p0), _b * (aim - _p0), at_dummy, o])


func on_ev(kind: String, info: Dictionary) -> void:
	if not _rec or not EV_KINDS.has(kind):
		return
	var pos: Vector3 = info.get("pos", info.get("contact", player.center()))
	var heavy := bool(info.get("heavy", false)) or bool(info.get("ground", false))
	_ev.append([_now() - _t0, kind, _b * (pos - _p0), heavy])


func _sample() -> void:
	var t := _now() - _t0
	var rig = player.melee.rig
	var pn := int(rig.play_n)
	if pn != _pose_n:
		_pose_n = pn
		var nm := str(rig.last_name)
		if nm != "":
			_poses.append([t, nm])
	_ts.append(t)
	_ps.append(_b * (player.global_position - _p0))
	_ys.append(wrapf(player.visual.rotation.y - _yaw0, -PI, PI))
	_vs.append(_b * player.velocity)
	_ss.append(int(player.st))
	_fs.append(int(player.air.pvp_flags()))


func on_fx(kind: int, pos: Vector3, dir: Vector3, roll: float) -> void:
	if not _rec:
		return
	_last_evt = _now() - _t0
	_fx.append([_last_evt, kind, _b * (pos - _p0), _b * dir, roll])


func on_hit(dmg: float, dir: Vector3, kb: float, lift: float) -> void:
	if not _rec:
		return
	var base := maxf(player.hero_base(), 1.0)
	_last_evt = _now() - _t0
	_hits.append([_last_evt, dmg / base, _b * dir, kb, lift])


func _record_act(id: String, a: Array) -> Dictionary:
	var name: String = a[0]
	var how := str(a[1])
	var fin: bool = a[4]
	var max_t: float = a[6]
	var kit0: Node = player.kit
	var log0 := (kit0.get("log_lines") as Array).size() if kit0 != null and kit0.get("log_lines") is Array else 0
	_begin()
	if how == "m1" or how == "shot":
		# 传承那套 ACTS 的 m1 第三项是 -1（老规矩按 5 下）；英雄那套是按几下
		var want_n := int(a[2]) if int(a[2]) > 0 else 5
		var gap := 0.27 if how == "m1" else 0.2
		var min_t := 1.7 if want_n >= 5 else 0.9
		var presses := 0
		var next := 0.0
		while _now() - _t0 < max_t:
			_keep()
			if presses < want_n and _now() - _t0 >= next:
				player.air.target = dummy
				if how == "m1":
					player.air.press_attack()
				else:
					player.air.set("_shot_cd", 0.0)
					player.mp = player.mp_max()
					player.air.press_shot()
				presses += 1
				next = _now() - _t0 + gap
			await get_tree().process_frame
			_sample()
			if presses >= want_n and _now() - _t0 > min_t and player.air.state == player.air.A.IDLE and _now() - _t0 - _last_evt > 0.4:
				break
	elif how == "heavy":
		player.air.target = dummy
		player.air.demo_heavy(str(a[2]), 0.55)
		var idle_t := 0.0
		while _now() - _t0 < max_t:
			_keep()
			await get_tree().process_frame
			_sample()
			var idle: bool = player.air.state == player.air.A.IDLE
			idle_t = idle_t + get_process_delta_time() if idle else 0.0
			if _now() - _t0 > 1.0 and idle_t > 0.3 and _now() - _t0 - _last_evt > 0.5:
				break
	else:
		var slot := int(a[2])
		player.kit.call("press", slot)
		var idle_t := 0.0
		while _now() - _t0 < max_t:
			_keep()
			await get_tree().process_frame
			_sample()
			var idle: bool = player.air.state == player.air.A.IDLE
			idle_t = idle_t + get_process_delta_time() if idle else 0.0
			# 人收招了、而且画面 / 命中也停了一阵（飞出去的东西还在飞的不算完）才收
			var t := _now() - _t0
			var quiet := t - _last_evt
			if fin:
				if t > 2.0 and idle_t > 0.4 and quiet > 1.0 and (int(player.air.pvp_flags()) & 128) == 0:
					break
			elif t > 1.2 and idle_t > 0.4 and quiet > 0.7:
				break
	_end()
	var casts := 1
	if str(a[1]) == "skill" and kit0 != null and is_instance_valid(kit0) and kit0.get("log_lines") is Array:
		casts = (kit0.get("log_lines") as Array).size() - log0
	if (casts < 1 and _fx.is_empty()) or (_fx.is_empty() and _hits.is_empty() and _proj.is_empty() and _ev.is_empty()):
		print("[brawl-rec]   %s %s：没放出来（跳过）" % [id, name])
		return {}
	var c := _pack(id, a)
	var units := 0.0
	for h: Array in _hits:
		units += float(h[1])
	print("[brawl-rec]   %s %s：%.2f 秒 · 画面 %d · 飞剑 %d · 事件 %d · 姿势 %d · 命中 %d（%.2f 单位）· 位移 %.1f 米" % [id, name, float(c["dur"]),
			_fx.size(), _proj.size(), _ev.size(), _poses.size(), _hits.size(), units, _max_disp()])
	return c


func _max_disp() -> float:
	var mx := 0.0
	for p: Vector3 in _ps:
		mx = maxf(mx, p.length())
	return mx


## 按 HZ 重采样（线性插值；朝向按角度插值，st / flags 取最近的那一帧）
func _pack(id: String, a: Array) -> Dictionary:
	var dur := _ts[_ts.size() - 1] if _ts.size() > 0 else 0.0
	var n := int(ceil(dur * HZ)) + 1
	var P := PackedVector3Array()
	var Y := PackedFloat32Array()
	var V := PackedVector3Array()
	var S := PackedInt32Array()
	var F := PackedInt32Array()
	var j := 0
	for i in n:
		var t := float(i) / HZ
		while j + 1 < _ts.size() and _ts[j + 1] < t:
			j += 1
		var j1 := mini(j + 1, _ts.size() - 1)
		var span := _ts[j1] - _ts[j]
		var k := clampf((t - _ts[j]) / span, 0.0, 1.0) if span > 1e-5 else 0.0
		P.append(_ps[j].lerp(_ps[j1], k))
		Y.append(lerp_angle(_ys[j], _ys[j1], k))
		V.append(_vs[j].lerp(_vs[j1], k))
		var jn := j1 if k > 0.5 else j
		S.append(_ss[jn])
		F.append(_fs[jn])
	return {"id": id, "act": str(a[0]), "aw": bool(a[3]), "fin": bool(a[4]), "dist": float(a[5]), "dur": dur, "hz": HZ,
			"p": P, "y": Y, "v": V, "s": S, "f": F, "poses": _poses.duplicate(), "fx": _fx.duplicate(), "hits": _hits.duplicate(),
			"proj": _proj.duplicate(), "ev": _ev.duplicate()}

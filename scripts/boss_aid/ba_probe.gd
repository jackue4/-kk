extends Node
## Boss 助战自检（BA-01）：命令行带 --aid-probe[=秒] 时由 ba_squad 挂上，任何一场 Boss 战都能用。
## 每 2 秒打印一行（到场几人 / 各在干什么 / Boss 血 / 躲了几次挨了几下 / 帧耗时），到点打印 [aid-probe] 总结并退出。
##   --aid-shot=2,5,9   开打后第几秒各拍一张 _shots/preview/aid_<key>_<秒>.jpg
##   --aid-kill=25      开打后第几秒把 Boss 打死，接着看散场（人什么时候走、走之前在干什么；散场后第 2 / 8 秒各拍一张）
##   --aid-heal         主角每帧回满（量 AI 自己打得怎么样）
## 故意不写 class_name。

var squad: Node = null
var secs := 60.0

var _t := 0.0
var _log := 0.0
var _shots: Array = []
var _heal := false
var _acc := {}                 # 状态 → 待了多少人·秒
var _still := {}               # 谁 → 连续没动多久
var _still_max := 0.0
var _ms := 0.0
var _ms_n := 0
var _ms_max := 0.0
var _arrived := {}
var _max_here := 0
var _hp0 := -1.0
var _tag := ""
var _skip := 0
var _kill := -1.0
var _end_at := -1.0
var _left := {}                # 谁 → 散场后第几秒走的
var _end_shots: Array = [2.0, 8.0]


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--aid-probe="):
			secs = float(a.substr(12))
		elif a.begins_with("--aid-shot="):
			for s: String in a.substr(11).split(","):
				_shots.append(float(s))
		elif a.begins_with("--aid-kill="):
			_kill = float(a.substr(11))
		elif a.begins_with("--aid-tag="):
			_tag = a.substr(10) + "_"
		elif a == "--aid-heal":
			_heal = true


func _main() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("_shot"):
			return n
		n = n.get_parent()
	for c: Node in get_tree().root.get_children():
		if c.has_method("_shot"):
			return c
		for d: Node in c.get_children():
			if d.has_method("_shot"):
				return d
	return null


func _hp_k() -> float:
	var b: Variant = (squad.get("spec") as Dictionary).get("boss")
	if b == null or not is_instance_valid(b):
		return -1.0
	var mx: Variant = b.get("max_hp") if b.get("max_hp") != null else b.get("hp_max")
	return float(b.get("hp")) / maxf(float(mx), 1.0)


func _process(dt: float) -> void:
	if squad == null or not is_instance_valid(squad):
		return
	_t += dt
	if _skip > 0:
		_skip -= 1
	elif _t > 1.0:
		_ms += dt
		_ms_n += 1
		_ms_max = maxf(_ms_max, dt)
	var pl: Player = squad.get("player")
	if _heal and pl != null and not pl.dead:
		pl.melee.hp = 100.0
	var here := 0
	var modes := {}
	for f: Node3D in squad.get("fighters"):
		var m := _name_of(int(f.get("mode")))
		modes[m] = int(modes.get(m, 0)) + 1
		_acc[m] = float(_acc.get(m, 0.0)) + dt
		if bool(f.call("is_alive")):
			here += 1
			if not _arrived.has(f.name):
				_arrived[f.name] = snappedf(_t, 0.1)
			var v := (f.get("sv") as Vector3).length()
			_still[f.name] = float(_still.get(f.name, 0.0)) + dt if v < 0.6 and m != "CAST" and m != "LEAVE" else 0.0
			_still_max = maxf(_still_max, float(_still[f.name]))
	_max_here = maxi(_max_here, here)
	if _hp0 < 0.0:
		_hp0 = _hp_k()
	_log -= dt
	if _log <= 0.0:
		_log = 2.0
		print("[aid] %5.1fs 到场 %d %s Boss %.1f%% AI 打掉 %.1f%% 挨 %d 仇恨 %s 危险区 %d" % [_t, here, str(modes), _hp_k() * 100.0, float(squad.get("dealt")) * 100.0,
				int(squad.get("boss_hits")), "AI" if squad.get("_taunter") != null else "人", (squad.Threat.zones as Array).size()])
	if not _shots.is_empty() and _t >= float(_shots[0]):
		var s: float = _shots.pop_front()
		var mn := _main()
		_skip = 4
		if mn != null:
			_snap(mn, "aid_%s%s_%02d" % [_tag, str(squad.get("key")).replace(":", "_"), int(s)])
	var over := bool(squad.get("ended"))
	if _kill > 0.0 and _t >= _kill and not over:
		_kill = 0.0
		var b: Variant = (squad.get("spec") as Dictionary).get("boss")
		if b != null and is_instance_valid(b) and (b as Node).has_method("_die"):
			(b as Node).call("_die")
	if over and _kill >= 0.0:
		_tick_end()
	elif _t >= secs or over:
		_done()


## 散场：谁第几秒起飞走的
func _tick_end() -> void:
	if _end_at < 0.0:
		_end_at = _t
	var te := _t - _end_at
	var fs: Array = squad.get("fighters")
	for f: Node3D in fs:
		if not _left.has(f.name) and (int(f.get("mode")) != 22 or float(f.get("_rest_t")) <= 0.0):
			_left[f.name] = snappedf(te, 0.1)
	if not _end_shots.is_empty() and te >= float(_end_shots[0]):
		var s: float = _end_shots.pop_front()
		var mn := _main()
		if mn != null:
			_snap(mn, "aid_%send_%02d" % [_tag, int(s)])
	var gone := fs.all(func(f: Node3D) -> bool: return int(f.get("mode")) == 0 or not f.visible)
	if _left.size() >= fs.size() and (te > 9.5 or gone):      # 全走光小队就自己删了，得赶在前头
		print("[aid-probe] 散场后各人离开的时刻 %s" % str(_left.values()))
		_done()


## 拍一张主角的画面；带 --aid-close 再借一台镜头凑到一位 AI 跟前拍一张
func _snap(mn: Node, nm: String) -> void:
	await mn.call("_shot", nm)
	if not OS.get_cmdline_user_args().has("--aid-close"):
		return
	var who: Node3D = null
	for f: Node3D in squad.get("fighters"):
		if bool(f.call("is_alive")) and (who == null or int(f.get("mode")) == 5):
			who = f
	if who == null:
		return
	var old := get_viewport().get_camera_3d()
	var c := Camera3D.new()
	c.fov = 60.0
	add_child(c)
	var p: Vector3 = who.get("sp")
	var out := p - (squad.call("boss_pos") as Vector3)
	out.y = 0.0
	out = out.normalized().rotated(Vector3.UP, 0.9) if out.length() > 0.1 else Vector3.BACK
	c.look_at_from_position(p + out * 13.0 + Vector3(0.0, 4.0, 0.0), p + Vector3.UP, Vector3.UP)
	c.make_current()
	_skip = 6
	await get_tree().process_frame
	await get_tree().process_frame
	await mn.call("_shot", nm + "_close")
	if old != null and is_instance_valid(old):
		old.make_current()
	c.queue_free()


func _name_of(m: int) -> String:
	const N := ["ENTER", "SEEK", "CHASE", "DUEL", "STEP", "CAST", "HURT", "BLOWN", "GUARD", "DEAD", "GONE", "CLASH"]
	return N[m] if m < N.size() else ({20: "EVADE", 21: "REST", 22: "LEAVE"}.get(m, str(m)) as String)


func _done() -> void:
	set_process(false)
	var fs: Array = squad.get("fighters")
	var inh := {}
	var dod := 0
	for f: Node3D in fs:
		inh[str(f.get("inh"))] = true
		dod += int(f.get("dodged"))
	var tot := 0.0
	for v: float in _acc.values():
		tot += v
	var pct := {}
	for k: String in _acc:
		pct[k] = "%.0f%%" % (float(_acc[k]) / maxf(tot, 0.01) * 100.0)
	var st: Dictionary = squad.get("stat")
	print("[aid-probe] 结束：%.1f 秒 散场 %s 赢 %s" % [_t, str(squad.get("ended")), str(squad.get("won"))])
	print("[aid-probe] 人数 %d 最多同时在场 %d 传承种数 %d 到场时刻 %s" % [fs.size(), _max_here, inh.size(), str(_arrived.values())])
	print("[aid-probe] 各状态占时 %s 最久站着没动 %.1f 秒" % [str(pct), _still_max])
	print("[aid-probe] 出招 %d 打中 %d 打空 %d 躲 %d 挨 %d 倒下 %d AI 打掉 %.1f%%" % [int(st.get("casts", 0)), int(st.get("land", 0)), int(st.get("miss", 0)), dod,
			int(squad.get("boss_hits")), int(st.get("deaths", 0)), float(squad.get("dealt")) * 100.0])
	print("[aid-probe] 平均帧 %.1f ms 最长 %.1f ms 建一个人最长 %.1f ms 特效 %d 跳过 %d" % [_ms / maxf(float(_ms_n), 1.0) * 1000.0, _ms_max * 1000.0,
			float(squad.get("slice_max_us")) / 1000.0, int(st.get("fx", 0)), int(st.get("fx_skip", 0))])
	var br := ""
	for k: String in ["us_fx", "us_pup", "us_body", "us_skin", "us_kit"]:
		br += " %s %.2f" % [k, float(st.get(k, 0)) / 1000.0 / maxf(float(_ms_n), 1.0)]
	print("[aid-probe] 细分（每帧毫秒）%s" % br)
	print("[aid-probe] 每帧大脑 %.2f ms 全部 %.2f ms" % [float(st.get("us_brain", 0)) / 1000.0 / maxf(float(_ms_n), 1.0), float(st.get("us_f", 0)) / 1000.0 / maxf(float(_ms_n), 1.0)])
	var bad := fs.size() < 10 or inh.size() < fs.size() or _max_here < 8
	print("[aid-probe] %s" % ("不通过" if bad else "通过"))
	get_tree().create_timer(0.5).timeout.connect(func() -> void: get_tree().quit(1 if bad else 0))

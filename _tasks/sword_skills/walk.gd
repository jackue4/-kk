extends RefCounted
## 苍鸿四个技能重做（2026-12-14，kit_canghong3.gd）的走查：tsb_show.gd 在 `--tsb-only=` 里有 s3 开头的条目时调 run(show)。
##   python -I _tasks/trailer/run_hidden.py . _shots/s3 --resolution 1280x720 -- --tsb-show=canghong --tsb-only=s3r,s3e,s3z,s3q,s3ae,s3az,s3aq,s3ax,s3ar
##   （s3ax = 开天门起手到一半被打断：核对巨剑收掉、镜头还回来、觉醒不结束）
## 每招按游戏时间连拍（_shots/preview/tsb_canghong_<招>_<nn>.jpg），打印打掉多少单位、判了几下、最慢一帧多少毫秒。
##   s3cs / s3acs = 真的按住「攻」蓄力再松手：平时的光刀 / 觉醒的阴魔斩；顺带查点按不蓄、蓄到一半被打断画面收得掉
##   --cg3-lv=N    当成 N 级放（剑海的柄数、剑气的时长随等级；不写 = 练功房里当满级）
##   --s3-boss     正中的木桩标成首领（剑海应该全落在它身上）
##   --s3-fast     不截图（截图一张要一百多毫秒），只量帧时间
##   --s3-far      木桩离远一点放（看远处的落点）；--s3-far=90 = 再远 90 米（看飞远了以后剑海的命中还看不看得见）
##   --s3-side=40  配 --s3-far：人再往右横挪 40 米、转过去对着木桩（试剑台正后方四十来米是传送门，会挡住）
##   --s3-wall     配 --tsb-level=city：木桩挪到一栋楼跟前再放（看开天门把楼劈开、炸塌；打印场景破坏那边记的数）
##   s3wk（标签，配 --tsb-level=city）：E 的场景破坏单独查 —— 对着一栋楼按固定方向放平时 / 觉醒的剑气各一轮（不靠锁定：城里有野怪会把准星带走），
##                 量各打到楼几次、洞打进去多深，再放收势的那一道
##   --s3-slow     整个游戏放慢到 0.2 倍再连拍（看劈落 / 射出去每个时刻的样子；这时不量节奏）
## 故意不写 class_name。

const DmgPop := preload("res://scripts/dmg_pop.gd")
const Destruct := preload("res://scripts/destruct.gd")
const Bk := preload("res://scripts/breakable/bk.gd")
const K3 := preload("res://scripts/heroes/kit_canghong3.gd")

var show: Node
var fails := 0
var fast := false
var slow := false
var far := false
var far_m := 14.0
var side_m := 0.0


func run(s: Node) -> void:
	show = s
	(load("res://_tasks/weapon_skin/use.gd") as GDScript).call("from_args")
	var args := OS.get_cmdline_user_args()
	var only: Array = s.get("_only")
	fast = args.has("--s3-fast")
	slow = args.has("--s3-slow")
	far = args.has("--s3-far")
	for a: String in args:
		if a.begins_with("--s3-far="):
			far = true
			far_m = maxf(float(a.get_slice("=", 1)), 1.0)
		if a.begins_with("--s3-side="):
			side_m = float(a.get_slice("=", 1))
	var dummies: Array = s.get("dummies")
	if args.has("--s3-boss"):
		(dummies[1] as Node).set_meta("boss", true)
	if only.has("s3r"):
		await _sea()
	if only.has("s3rd"):
		await _sea_dash("s3rd", [0.7])               # 剑阵还在凝（1.5 秒开射之前）就闪走
	if only.has("s3rb"):
		await _sea_dash("s3rb", [1.9, 2.4, 2.9])     # 开射之后连闪三下（人一路闪开，剑阵跟着走、照射）
	if only.has("s3e"):
		await _qi("s3e", false)
	if only.has("s3z"):
		await _shield("s3z", false)
	if only.has("s3q"):
		await _drop("s3q", false)
	if only.has("s3wk"):
		await _wreck()
	if only.has("s3cs"):
		await _charge("s3cs", false)
	(load("res://_tasks/perf/pf184_pipe.gd") as GDScript).call("attach", Engine.get_main_loop())      # 只有带 --pf184-pipe 才挂
	if only.has("s3ae") or only.has("s3az") or only.has("s3aq") or only.has("s3ar") or only.has("s3ax") or only.has("s3acs"):
		await s.call("_awaken")
		await s.call("wait", 1.2)
		if only.has("s3acs"):
			await _charge("s3acs", true)
		if only.has("s3ae"):
			await _qi("s3ae", true)
		if only.has("s3az"):
			await _shield("s3az", true)
		if only.has("s3aq"):
			await _drop("s3aq", true)
		if only.has("s3ax"):
			await _gate_abort()
		if only.has("s3ar"):
			await _gate()
	show.call("say", "s3 走查 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])


func _check(what: String, ok: bool, detail: String) -> void:
	if not ok:
		fails += 1
	show.call("say", "%s %s：%s" % ["ok  " if ok else "FAIL", what, detail])


func _begin(dist: float, aw: bool) -> Player:
	var player: Player = show.get("player")
	show.call("_reset")
	show.call("_park", dist + (far_m if far else 0.0))
	if far and side_m != 0.0:
		var d1: Node3D = (show.get("dummies") as Array)[1]
		player.global_position += (player.cam.flat_forward() as Vector3).cross(Vector3.UP).normalized() * side_m
		var to: Vector3 = d1.global_position - player.global_position
		var yaw := atan2(-to.x, -to.z)
		player.face_now(yaw)
		player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	return player


## 按游戏时间连拍：到 times 里的时刻各截一张，跑满 total 秒；each(gt) 每帧调一次。返回 [最慢一帧毫秒, 平均毫秒, 帧数]
## move = 这一招的名字：招还放着的时候按招式时钟（air._t）算时间 —— 截图那一帧一百多毫秒，战斗时钟每帧走得有上限，按真实时间掐会对不上招式
func _shots(tag: String, times: Array, total: float, each := Callable(), move := "") -> Array:
	var tree := show.get_tree()
	var air: Node = (show.get("player") as Player).air
	var gt := 0.0
	var k := 0
	var worst := 0.0
	var worst_at := 0.0
	var sum := 0.0
	var cnt := 0
	var last := Time.get_ticks_usec()
	var guard := 0
	if slow:
		Engine.time_scale = 0.2      # 放慢了拍：截图那一百多毫秒就不怎么吃招式时间了（看劈落 / 射出去每个时刻的样子用；这时不量节奏）
	while gt < total and guard < 20000:
		guard += 1
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var real := float(now - last) * 0.001
		last = now
		if move != "" and air.state == air.A.ATTACK and air.move_id == move:
			gt = maxf(gt, float(air.get("_t")))
		else:
			gt += show.get_process_delta_time()
		if each.is_valid():
			each.call(gt)
		if not fast and k < times.size() and gt >= float(times[k]):
			k += 1
			await show.call("snap", "%s_%02d" % [tag, k])
			last = Time.get_ticks_usec()
		elif cnt > 0 or gt > 0.05:
			if real > worst:
				worst_at = gt
			worst = maxf(worst, real)
			sum += real
			cnt += 1
	if slow:
		Engine.time_scale = 1.0
	if not fast:
		show.call("flush")
	return [worst, sum / float(maxi(cnt, 1)), cnt, worst_at]


## 2026-12-15 负责人：「放技能后冲刺，就会导致技能失效」—— 放无量剑海，到 at 里的时刻（招式时钟 / 之后按游戏时间）闪现一下，
## 核对：闪现真打断了招式、人真闪走了，但剑照样一柄柄射出去、每柄结算，伤害和不闪的时候一样多
func _sea_dash(tag: String, at: Array) -> void:
	var player := _begin(7.0, false)
	await show.call("wait", 0.5)
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var h0 := int(st.get("sea_hits", 0))
	kit.call("press", 3)
	var n := int(st.get("sea_n", 0))
	var p0 := player.global_position
	var state := {"k": 0, "ok": 0, "broke": 0}
	var each := func(gt: float) -> void:
		if int(state["k"]) < at.size() and gt >= float(at[int(state["k"])]):
			state["k"] = int(state["k"]) + 1
			var was: bool = player.air.state == player.air.A.ATTACK and player.air.move_id == "cg_sea"
			player.set("dash_n", 9.0)
			player.set("_blink_cd", 0.0)
			if player.blink():
				state["ok"] = int(state["ok"]) + 1
				if was and not (player.air.state == player.air.A.ATTACK and player.air.move_id == "cg_sea"):
					state["broke"] = int(state["broke"]) + 1
		# 闪走之后 0.9 秒：演出镜头应该已经混回跟随机位、自己释放了（原来定在起手那一刻的机位上，人闪走了画面里就没人）
		if not state.has("cine") and int(state["k"]) >= 1 and gt >= float(at[0]) + 0.9:
			state["cine"] = is_instance_valid(kit.get("_cine"))
	var times := [0.4, 0.8, 1.2, 1.6, 2.0, 2.4, 2.8, 3.2, 3.6, 4.0, 4.6, 5.4]
	var r: Array = await _shots(tag, times, 6.6, each, "cg_sea")
	var u := _units(player)
	var tot := float(u[0]) + float(u[1]) + float(u[2])
	var hits := int(st.get("sea_hits", 0)) - h0
	var moved := player.global_position.distance_to(p0)
	show.call("say", "%s 无量剑海 + 闪现 %s：闪出去 %d 次（打断招式 %d 次），人挪了 %.0f 米；%d 柄，命中 %d 柄，打掉 %s 单位（合计 %.2f）；剑海还在放：%s；最慢一帧 %.1f ms" % [
			tag, str(at), int(state["ok"]), int(state["broke"]), moved, n, hits, _fmt(u), tot, str(kit.get("_sea_on")), float(r[0])])
	_check("闪现真闪出去了", int(state["ok"]) == at.size() and moved > 8.0, "%d / %d 次，%.0f 米" % [int(state["ok"]), at.size(), moved])
	_check("闪现打断了招式", int(state["broke"]) >= 1, "%d 次" % int(state["broke"]))
	_check("闪现之后剑照样每柄结算", hits >= int(float(n) * 0.8), "%d / %d" % [hits, n])
	_check("伤害没少（满级合计 6 个单位上下）", tot >= 5.0, "%.2f" % tot)
	_check("剑海收完了", not bool(kit.get("_sea_on")), str(kit.get("_sea_on")))
	_check("闪走之后演出镜头马上还回来", not bool(state.get("cine", true)), "闪走 0.9 秒后演出镜头还在：%s" % str(state.get("cine", "没量到")))


func _units(player: Player) -> Array:
	var out: Array = []
	for d: EnemyDummy in show.get("dummies"):
		out.append((d.max_hp - d.hp) / player.hero_base())
	return out


func _fmt(u: Array) -> String:
	return "%.2f / %.2f / %.2f" % [float(u[0]), float(u[1]), float(u[2])]


func _sea() -> void:
	var player := _begin(7.0, false)
	await show.call("wait", 0.5)
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var pop0: int = DmgPop.n_spawned
	kit.call("press", 3)
	var n := int(st.get("sea_n", 0))
	show.call("say", "s3r 无量剑海起手：招 %s，%d 柄（等级系数 %.2f），状态 %s" % [player.air.move_id, n, float(kit.call("lvk")), player.air.state_name()])
	if far:
		# 飞远了放：这一回算进来的都是谁、各离多远（近处有别的东西时，远处的杂兵不分剑 —— 见 kit 的 _sea_refresh）
		var names: Array = []
		for e: Node3D in kit.get("_sea_pool"):
			names.append("%s %.0f 米" % [e.name, e.global_position.distance_to(player.global_position)])
		show.call("say", "s3r 离木桩 %.0f 米放；算进来 %d 个：%s" % [((show.get("dummies") as Array)[1] as Node3D).global_position.distance_to(player.global_position), names.size(), ", ".join(names)])
	var times := [0.12, 0.3, 0.46, 0.62, 0.8, 1.0, 1.2, 1.42, 1.56, 1.7, 1.85, 2.0, 2.2, 2.45, 2.7, 3.0, 3.3, 3.6, 3.9, 4.2, 4.5, 4.9, 5.4, 5.9]
	var r: Array = await _shots("s3r", times, 6.6, Callable(), "cg_sea")
	var u := _units(player)
	var tot := float(u[0]) + float(u[1]) + float(u[2])
	show.call("say", "s3r 无量剑海：%d 柄，命中 %d 柄，打掉 %s 单位（合计 %.2f），伤害飘字 %d 个；最慢一帧 %.1f ms，平均 %.1f ms（%d 帧）" % [
			n, int(st.get("sea_hits", 0)), _fmt(u), tot, DmgPop.n_spawned - pop0, float(r[0]), float(r[1]), int(r[2])])
	_check("剑海放出来了", n >= 22 and player.air.move_id == "cg_sea", "%d 柄" % n)
	_check("每柄单独结算", int(st.get("sea_hits", 0)) >= int(float(n) * 0.8), "%d / %d" % [int(st.get("sea_hits", 0)), n])
	if (show.get("dummies")[1] as Node).has_meta("boss"):
		_check("有首领时全落在首领身上", float(u[0]) < 0.3 and float(u[2]) < 0.3 and float(u[1]) > 2.0, _fmt(u))
	_check("冷却转了", float(kit.call("cd_ratio", 3)) > 0.3, "%.2f" % float(kit.call("cd_ratio", 3)))


func _qi(tag: String, aw: bool) -> void:
	if OS.get_cmdline_user_args().has("--s3-wall"):
		_to_wall(6, 16)      # 剑气只飞三十来米：楼要近
	var dx0 := int((Destruct.stat as Dictionary)["blasts"]) + int((Destruct.stat as Dictionary)["trenches"])
	var player := _begin(11.0, aw)
	await show.call("wait", 0.5)
	if aw:
		show.call("_keep_awake")
		player.air.awake_t = 20.0
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var w0 := int(st.get("qi_waves", 0))
	var h0 := int(st.get("qi_hits", 0))
	var q0 := int(st.get("qi", 0))
	var k0 := int(st.get("qi_wrecks", 0))
	var lv0: Node = (show.get("m") as Node).get("level")
	var dk0: Variant = lv0.get("dk") if lv0 != null else null
	var bh0 := int(((dk0 as Node).get("stats") as Dictionary).get("hit", 0)) if dk0 != null and is_instance_valid(dk0) else 0
	kit.call("press", 0)
	kit.call("release", 0)
	# 上一招的收招还没完的话，这一下是先记着、过几帧才放出来的：等状态真开了再读
	var g2 := 0
	while float(kit.get("_qi_t")) <= 0.0 and g2 < 60:
		g2 += 1
		await show.get_tree().process_frame
	var dur := float(kit.get("_qi_t"))
	show.call("say", "%s 无限剑气起手：状态 %.1f 秒，招 %s" % [tag, dur, player.air.move_id])
	_check(tag + " 进了剑气状态", dur > 2.5 and dur < 8.0, "%.1f 秒" % dur)
	_check(tag + " 脚下有量表", is_instance_valid(kit.get("_qi_ring")) or fast, str(kit.get("_qi_ring")))
	var press_at := [0.0]
	var mash := func(gt: float) -> void:
		if gt - float(press_at[0]) >= 0.1:      # 状态结束了也照按不误：核对不会重开
			press_at[0] = gt
			kit.call("press", 0)
			kit.call("release", 0)
	var times := [0.07, 0.14, 0.2, 0.27, 0.34, 0.42, 0.5, 0.6, 0.75, 0.9, 1.2, 1.6, 2.2, dur - 0.3, dur + 0.15, dur + 0.3, dur + 0.42, dur + 0.55, dur + 0.75]
	var r: Array = await _shots(tag, times, dur + 2.0, mash)
	var u := _units(player)
	var waves := int(st.get("qi_waves", 0)) - w0
	show.call("say", "%s 无限剑气：%.1f 秒里出了 %d 道（每秒 %.1f 道），命中 %d 下，打掉 %s 单位；最慢一帧 %.1f ms（第 %.2f 秒），平均 %.1f ms" % [
			tag, dur, waves, float(waves) / dur, int(st.get("qi_hits", 0)) - h0, _fmt(u), float(r[0]), float(r[3]), float(r[1])])
	var lv: Node = (show.get("m") as Node).get("level")
	var dkw: Variant = lv.get("dk") if lv != null else null
	var dks := ""
	var bh := 0
	if dkw != null and is_instance_valid(dkw):
		var dst: Dictionary = (dkw as Node).get("stats")
		bh = int(dst.get("hit", 0)) - bh0
		dks = "；拆楼那边：这一回打到楼 %d 次，单次同步最长 %.1f ms" % [bh, float(dst.get("sync_max_us", 0)) * 0.001]
	var wk := int(st.get("qi_wrecks", 0)) - k0
	show.call("say", "%s 场景破坏：技能这边下手 %d 处，Destruct 收到 %d 次（破坏模式 %d）%s" % [tag, wk,
			int((Destruct.stat as Dictionary)["blasts"]) + int((Destruct.stat as Dictionary)["trenches"]) - dx0, Destruct.mode(), dks])
	if OS.get_cmdline_user_args().has("--s3-wall") and dkw != null:
		_check(tag + " 对着楼放：把楼打坏了", bh > 0, "打到楼 %d 次" % bh)
	_check(tag + " 不限次数", waves > 12, "%d 道" % waves)
	_check(tag + " 状态结束冷却才转", float(kit.call("cd_ratio", 0)) > 0.5, "%.2f" % float(kit.call("cd_ratio", 0)))
	_check(tag + " 到点就停、接着按也不重开", int(st.get("qi", 0)) - q0 == 1 and float(kit.get("_qi_t")) <= 0.0, "开了 %d 回状态" % (int(st.get("qi", 0)) - q0))
	var cds: Array = kit.get("cds")
	var cds_aw: Array = kit.get("cds_aw")
	_check(tag + " 平时版和觉醒版一起进冷却", float(cds[0]) > 1.0 and float(cds_aw[0]) > 1.0, "%.1f / %.1f" % [float(cds[0]), float(cds_aw[0])])


func _shield(tag: String, aw: bool) -> void:
	var player := _begin(3.0, aw)
	await show.call("wait", 0.5)
	if aw:
		show.call("_keep_awake")
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var h0 := int(st.get("sh_hits", 0))
	kit.call("press", 1)
	show.call("say", "%s 剑盾起手：状态 %s，招架 %.2f 秒" % [tag, player.air.state_name(), float(player.air.parry_t)])
	var e := 1.8 if aw else 1.0
	var times := [0.06, 0.14, 0.25, 0.4, 0.6, e - 0.1, e + 0.04, e + 0.1, e + 0.17, e + 0.26, e + 0.4, e + 0.7, e + 1.1, e + 1.5]
	var r: Array = await _shots(tag, times, e + 2.2)
	var u := _units(player)
	show.call("say", "%s 剑盾：判了 %d 下，打掉 %s 单位；最慢一帧 %.1f ms" % [tag, int(st.get("sh_hits", 0)) - h0, _fmt(u), float(r[0])])
	_check(tag + " 收势迸出去打到人", float(u[1]) > 0.3, _fmt(u))


func _drop(tag: String, aw: bool) -> void:
	var player := _begin(9.0, aw)
	await show.call("wait", 0.5)
	if aw:
		show.call("_keep_awake")
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var h0 := int(st.get("drop_hits", 0))
	kit.call("press", 2)
	show.call("say", "%s 断空起手：招 %s" % [tag, player.air.move_id])
	var times := [0.1, 0.22, 0.34, 0.46, 0.56, 0.62, 0.68, 0.74, 0.8, 0.86, 0.93, 1.0, 1.08, 1.16, 1.24, 1.34, 1.5, 1.8, 2.2, 2.6]
	var r: Array = await _shots(tag, times, 3.2)
	var u := _units(player)
	show.call("say", "%s 断空：判了 %d 下，打掉 %s 单位；最慢一帧 %.1f ms" % [tag, int(st.get("drop_hits", 0)) - h0, _fmt(u), float(r[0])])
	_check(tag + " 打到正中的人", float(u[1]) > 1.2, _fmt(u))


## 开天门起手到一半被打断（这里直接把招式收掉）：巨剑当场消融、镜头马上还回来、觉醒照旧
## 按下 / 松开「攻」绑的那个键（走真的输入事件）
func _key(down: bool) -> void:
	for e: InputEvent in InputMap.action_get_events("attack"):
		if e is InputEventKey:      # 鼠标没被抓住时左键不算出手
			var ev: InputEvent = e.duplicate()
			ev.set("pressed", down)
			Input.parse_input_event(ev)
			# 走查里 viewport 不往下发按键事件（见 tsb_show），这里替它递一次
			(show.get("player") as Player).air.call("_unhandled_input", ev)
			return


func _charge(tag: String, aw: bool) -> void:
	var player := _begin(12.0, aw)
	await show.call("wait", 0.5)
	if aw:
		show.call("_keep_awake")
	var air: Node = player.air
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var n0 := int(st["cs"])
	var h0 := int(st["cs_hits"])
	var top := [0.0]
	var up := [false]
	var eye := [false]
	var watch := func(gt: float) -> void:
		top[0] = maxf(top[0], float(air.call("charge_k")))
		eye[0] = eye[0] or is_instance_valid(kit.get("_yin"))
		if gt >= 1.25 and not up[0]:
			up[0] = true
			_key(false)
	_key(true)
	var times := [0.35, 0.6, 0.9, 1.2, 1.32, 1.38, 1.44, 1.52, 1.6, 1.68, 1.76, 1.84, 1.92, 2.05, 2.2, 2.45, 2.8, 3.3]
	var r: Array = await _shots(tag, times, 4.4, watch)
	var u := _units(player)
	show.call("say", "%s 最慢一帧 %.1f ms（第 %.2f 秒），平均 %.1f ms" % [tag, float(r[0]), float(r[3]), float(r[1])])
	_check("按住蓄满了", float(top[0]) > 0.99, "%.2f" % float(top[0]))
	_check("松手放出去一道、打中了", int(st["cs"]) == n0 + 1 and int(st["cs_hits"]) > h0, "放 %d 道，中 %d 个，%s" % [int(st["cs"]) - n0, int(st["cs_hits"]) - h0, _fmt(u)])
	_check("觉醒才有血瞳", bool(eye[0]) == aw, str(eye[0]))
	# 点一下：照常出剑，不蓄
	n0 = int(st["cs"])
	player = _begin(3.0, aw)
	await show.call("wait", 0.4)
	top[0] = 0.0
	_key(true)
	var hit := false
	var path := ""
	var gt := 0.0
	while gt < 0.8:
		await show.get_tree().process_frame
		gt += show.get_process_delta_time()
		if gt > 0.1 and Input.is_action_pressed("attack"):
			_key(false)
		top[0] = maxf(top[0], float(air.call("charge_k")))
		hit = hit or air.state == air.A.ATTACK
		var nm := str(air.call("state_name"))
		if not path.ends_with(nm + ">"):
			path += nm + ">"
	_check("点一下还是平砍", hit and float(top[0]) == 0.0 and int(st["cs"]) == n0, "%s，蓄力 %.2f" % [path, float(top[0])])
	# 蓄到一半被打断
	player = _begin(12.0, aw)
	await show.call("wait", 0.8)
	if aw:
		show.call("_keep_awake")
	_key(true)
	await show.call("wait", 0.6)
	var mid := float(air.call("charge_k"))
	air.set("_hold_used", true)
	air.call("_to_idle")
	await show.call("wait", 0.5)
	_check("蓄到一半被打断：没放出去、画面收了", mid > 0.1 and int(st["cs"]) == n0 and not is_instance_valid(kit.get("_yin")), "蓄了 %.2f" % mid)
	_key(false)
	await show.call("wait", 0.5)


func _gate_abort() -> void:
	var player := _begin(10.0, true)
	await show.call("wait", 0.5)
	show.call("_keep_awake")
	var kit: Node = player.kit
	kit.call("press", 3)
	var seen := [false]
	var cut := [false]
	var watch := func(gt: float) -> void:
		if player.cam.cine_k > 0.5:
			seen[0] = true
		if gt >= 0.36 and not cut[0]:
			cut[0] = true
			player.air.call("_to_idle")
	await _shots("s3ax", [0.2, 0.34, 0.44, 0.6, 0.9, 1.4], 1.8, watch, "cg_tm")
	var u := _units(player)
	_check("打断：镜头还回来了", player.cam.cine_k <= 0.001 and (seen[0] or fast), "cine_k %.2f，中途接管过 %s" % [float(player.cam.cine_k), str(seen[0])])
	_check("打断：巨剑收掉了", not is_instance_valid(kit.get("_gate")), str(kit.get("_gate")))
	_check("打断：没劈出去、觉醒还在", float(u[1]) < 0.01 and float(player.air.awake_t) > 0.0, "%s，觉醒还剩 %.1f 秒" % [_fmt(u), float(player.air.awake_t)])
	# 等这一格的冷却转完再放下一招
	var guard := 0
	while not bool(kit.call("skill_ready", 3)) and guard < 900:
		guard += 1
		await show.get_tree().process_frame


## 从 from 顺着 d 看过去，多远碰到能拆的东西（60 = 没有）
func _wall_at(from: Vector3, d: Vector3) -> float:
	var hit: Dictionary = Bk.probe(from, from + d * 60.0, 0.6, 0.5)
	return 60.0 if hit.is_empty() else (hit["pos"] as Vector3).distance_to(from)


## s3wk：E 的场景破坏（见文件头）
func _wreck() -> void:
	_to_wall(6, 16)
	var player := _begin(11.0, false)
	await show.call("wait", 0.4)
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var lv: Node = (show.get("m") as Node).get("level")
	var dkw: Variant = lv.get("dk") if lv != null else null
	if dkw == null or not is_instance_valid(dkw):
		show.call("say", "s3wk：这一关没有能拆的楼（要配 --tsb-level=city），跳过")
		return
	var ds: Dictionary = (dkw as Node).get("stats")
	var d0: Node3D = (show.get("dummies") as Array)[1]
	var c := player.center()
	var d := (d0.get("home") as Vector3) - player.global_position
	d = Vector3(d.x, 0.0, d.z).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var res: Array = []
	for aw: bool in [false, true]:
		# 平时的打正前方那一处，觉醒的往旁边挪开打另一处（那边没有墙就还打正前方）
		var from := c
		if aw:
			for off: float in [8.0, -8.0, 12.0, -12.0]:
				if _wall_at(c + side * off, d) < 30.0:
					from = c + side * off
					break
		var w0 := _wall_at(from, d)
		var h0 := int(ds.get("hit", 0))
		var k0 := int(st.get("qi_wrecks", 0))
		for i in 16:
			var big := i % 4 == 3
			K3.qi_fx(from + d * 1.6, d, 0.3 + 0.7 * float(i), aw, big, Color(0.45, 0.85, 1.0))
			kit.call("_qi_wreck_add", from + d * 1.6, d, aw, big)
			await show.call("wait", 0.14)
			if i == 9 and not fast:
				await show.call("snap", "s3wk_%s_a" % ("aw" if aw else "n"))
		await show.call("wait", 1.2)
		if not fast:
			await show.call("snap", "s3wk_%s_b" % ("aw" if aw else "n"))
		var w1 := _wall_at(from, d)
		res.append([int(ds.get("hit", 0)) - h0, int(st.get("qi_wrecks", 0)) - k0, w0, w1])
		show.call("say", "s3wk %s 剑气 16 道：技能这边下手 %d 处，打到楼 %d 次；墙原来在 %.1f 米，现在最近的实心在 %.1f 米（打进去 %.1f 米）；单次同步最长 %.1f ms" % [
				"觉醒" if aw else "平时", int(res[-1][1]), int(res[-1][0]), w0, w1, w1 - w0, float(ds.get("sync_max_us", 0)) * 0.001])
	_check("s3wk 平时的剑气把楼打坏了", int(res[0][0]) > 0, "打到楼 %d 次" % int(res[0][0]))
	_check("s3wk 觉醒的剑气把楼打坏了", int(res[1][0]) > 0, "打到楼 %d 次" % int(res[1][0]))
	# 「更强」看的是：同样 16 道，觉醒的打到楼的次数更多（一道一路切进去好几处），每处的洞也更大（半径 3.6 比 2.2 米，见 QI_WK_R）；
	# 打进去多深只打印不比（楼有薄有厚，薄的两种都能打穿）
	_check("s3wk 觉醒的破坏更强", int(res[1][0]) > int(res[0][0]), "同样 16 道，打到楼 %d 比 %d 次" % [int(res[1][0]), int(res[0][0])])
	# 收势：觉醒的沿整条线犁一道
	var t0 := int((Destruct.stat as Dictionary)["trenches"])
	var h1 := int(ds.get("hit", 0))
	kit.call("_qi_wreck_cross", c + side * 4.0, d, true, 42.0)
	await show.call("wait", 1.0)
	_check("s3wk 觉醒的收势沿线犁了一道沟", int((Destruct.stat as Dictionary)["trenches"]) - t0 == 1 and int(ds.get("hit", 0)) > h1,
			"沟 %d 道，打到楼 %d 次" % [int((Destruct.stat as Dictionary)["trenches"]) - t0, int(ds.get("hit", 0)) - h1])
	if not fast:
		await show.call("snap", "s3wk_x")
		show.call("flush")


## --s3-wall：在能拆楼的关卡里，把三个木桩挪到「顺着镜头方向往前 w0 ~ w1 米就是一栋楼」的地方
func _to_wall(w0 := 20, w1 := 40) -> void:
	var lv: Node = (show.get("m") as Node).get("level")
	if lv == null or not lv.has_method("solid_at") or not lv.has_method("ground"):
		show.call("say", "s3 --s3-wall：这一关没有能拆的楼，原地放")
		return
	var player: Player = show.get("player")
	var dummies: Array = show.get("dummies")
	var d0: Node3D = dummies[1]
	var fwd: Vector3 = player.cam.flat_forward()
	var side := fwd.cross(Vector3.UP).normalized()
	var base: Vector3 = d0.get("home")
	var best := Vector3.INF
	var data: Object = lv.get("data")      # 涩谷：只有核心区的楼能拆（外圈的是摆设）
	var core := func(x: float, z: float) -> bool:
		if data == null or not data.has_method("bid_at"):
			return true
		var bid := int(data.call("bid_at", x, z))
		return bid != 0 and bool(data.call("is_core", bid))
	for ring in range(0, 30):
		for k in range(-ring, ring + 1):
			for q: Vector2 in [Vector2(k, ring), Vector2(k, -ring), Vector2(ring, k), Vector2(-ring, k)]:
				var p := base + side * q.x * 8.0 + fwd * q.y * 8.0
				var gy := float(lv.call("ground", p.x, p.z))
				var open := true
				for step in range(-12, w0 - 3, 3):
					var a := p + fwd * float(step)
					if bool(lv.call("solid_at", Vector3(a.x, gy + 4.0, a.z))) or absf(float(lv.call("ground", a.x, a.z)) - gy) > 1.0:
						open = false
						break
				if not open:
					continue
				var wall := 0
				for step2 in range(w0, w1, 4):
					var b := p + fwd * float(step2)
					if bool(lv.call("solid_at", Vector3(b.x, gy + 6.0, b.z))) and bool(lv.call("solid_at", Vector3(b.x, gy + 1.6, b.z))) and bool(core.call(b.x, b.z)):
						wall += 1
				if wall >= 2:
					best = Vector3(p.x, gy, p.z)
					break
			if best != Vector3.INF:
				break
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		show.call("say", "s3 --s3-wall：附近没找到合适的楼，原地放")
		return
	for i in dummies.size():
		var d: Node3D = dummies[i]
		var rel: Vector3 = (d.get("home") as Vector3) - base
		var to := best + Vector3(rel.x, 0.0, rel.z)
		to.y = float(lv.call("ground", to.x, to.z)) + (rel.y if i != 1 else 0.0)
		d.set("home", to)
		d.global_position = to
	show.call("say", "s3 --s3-wall：木桩挪到 (%.0f, %.0f, %.0f)，前面是楼" % [best.x, best.y, best.z])


func _gate() -> void:
	if OS.get_cmdline_user_args().has("--s3-wall"):
		_to_wall()
	var dx0: Dictionary = (Destruct.stat as Dictionary).duplicate()
	var player := _begin(10.0, true)
	await show.call("wait", 0.5)
	show.call("_keep_awake")
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	kit.call("press", 3)
	show.call("say", "s3ar 一剑开天门起手：招 %s，状态 %s" % [player.air.move_id, player.air.state_name()])
	# 三段蓄力（0.2 / 0.58 / 0.98）→ 一段喷射 1.36 → 二段喷射 2.16 → 长光波冲上天 3.0、举住 → 甩 3.34 ~ 3.54 → 一静 3.9 → 地爆天星 4.3 → 镜头还回来
	var times := [0.26, 0.64, 1.02, 1.42, 2.22, 2.6, 2.9, 3.04, 3.12, 3.24, 3.32, 3.4, 3.46, 3.5, 3.53, 3.57, 3.62, 3.7, 3.8, 3.92, 4.04, 4.14, 4.22, 4.27,
			4.31, 4.34, 4.38, 4.44, 4.52, 4.64, 4.8, 5.0, 5.3, 5.7, 6.3, 6.9, 7.6, 8.3]
	var cine_seen := [false]
	var watch := func(_gt: float) -> void:
		if player.cam.cine_k > 0.5:
			cine_seen[0] = true
	var r: Array = await _shots("s3ar", times, 8.6, watch, "cg_tm")
	var dx1: Dictionary = Destruct.stat
	var lv: Node = (show.get("m") as Node).get("level")
	var dkw: Variant = lv.get("dk") if lv != null else null
	var dks := ""
	if dkw != null and is_instance_valid(dkw):
		var ds: Dictionary = (dkw as Node).get("stats")
		dks = "；拆楼那边：爆破 %d 次、打到楼 %d 次、单次同步最长 %.1f ms" % [int(ds.get("blasts", 0)), int(ds.get("hit", 0)), float(ds.get("sync_max_us", 0)) * 0.001]
	show.call("say", "s3ar 场景破坏：爆破 %d 处、犁沟 %d 道（破坏模式 %d）%s" % [int(dx1["blasts"]) - int(dx0["blasts"]), int(dx1["trenches"]) - int(dx0["trenches"]), Destruct.mode(), dks])
	_check("开天门：大面积的场景破坏放出去了", int(dx1["blasts"]) - int(dx0["blasts"]) >= 40 and int(dx1["trenches"]) - int(dx0["trenches"]) >= 5,
			"爆破 %d 处、犁沟 %d 道" % [int(dx1["blasts"]) - int(dx0["blasts"]), int(dx1["trenches"]) - int(dx0["trenches"])])
	var u := _units(player)
	show.call("say", "s3ar 一剑开天门：打中 %d 个，打掉 %s 单位，觉醒还剩 %.1f 秒；最慢一帧 %.1f ms（招式第 %.2f 秒），平均 %.1f ms" % [
			int(st.get("gate_hits", 0)), _fmt(u), float(player.air.awake_t), float(r[0]), float(r[3]), float(r[1])])
	_check("开天门劈到了正中的人", float(u[1]) > 2.5, _fmt(u))
	_check("开天门是大范围：两边的也挨着", float(u[0]) > 2.5 and float(u[2]) > 2.5, _fmt(u))
	_check("放完镜头还回来了", player.cam.cine_k <= 0.001 and (cine_seen[0] or fast), "cine_k %.2f，中途接管过 %s" % [float(player.cam.cine_k), str(cine_seen[0])])
	_check("放完觉醒结束", float(player.air.awake_t) <= 0.01, "%.2f" % float(player.air.awake_t))

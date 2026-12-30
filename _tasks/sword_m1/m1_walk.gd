extends RefCounted
## 苍鸿 M1 四段（2026-12-14 重做）的走查：tsb_show.gd 在 `--tsb-only=m1x`（觉醒 `am1x`）时调 run(show)。
##   python -I _tasks/trailer/run_hidden.py . _shots/m1x --resolution 1280x720 -- --tsb-show=canghong --tsb-only=m1x[,am1x] [--tsb-air] [--m1x-high] [--tsb-side]
## 一直连点把四段打完：每段在几个招式时刻各截一张（_shots/preview/tsb_canghong_m1x_<段>_<n>.jpg），
## 打印每段打掉正中木桩多少单位、飞剑 / 剑雨判了几下、留了几道痕、归剑炸了几道，最后核对总量。
## `--tsb-only=m1fx`：特效近景对照表 —— 把每种刀光放慢摆在镜头前 6 米，各截四个时刻（_shots/preview/tsb_canghong_fx_<名>_<n>.jpg），调刀光的层次用。
## --m1x-slow：整个游戏放慢到 0.25 倍再连拍（截图那一百多毫秒就不怎么吃招式时间了，看刀光每个时刻的样子用；这时不量节奏）。
## --m1x-high：木桩抬到半空（看四段「以阵为地」的那一版）。--m1x-fast：不截图（截图一张要一百多毫秒，会把节奏拖慢），只量真实用时。
## 故意不写 class_name。

const Proj := preload("res://scripts/spell_projectile.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const CgM1 := preload("res://scripts/heroes/cg_m1.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Fx := preload("res://scripts/heroes/cg_m1_fx.gd")

## 每段在这些招式时刻（air._t）各截一张
const SHOTS := {
	1: [0.1, 0.17, 0.26, 0.31],
	2: [0.11, 0.17, 0.22, 0.3, 0.38, 0.44],
	3: [0.11, 0.2, 0.3, 0.39, 0.45, 0.52, 0.6, 0.7, 0.8, 0.86, 0.92, 0.98],
	4: [0.11, 0.2, 0.3, 0.39, 0.45, 0.5, 0.55, 0.6, 0.68, 0.76, 0.86, 0.96, 1.04, 1.09, 1.16, 1.3, 1.44],
}

## --m1x-slow 时一二段多拍几张（刀光一道只有 0.3 秒）
const SHOTS_SLOW := {
	1: [0.1, 0.12, 0.15, 0.19, 0.23, 0.25, 0.28, 0.32, 0.38, 0.46],
	2: [0.11, 0.13, 0.16, 0.19, 0.21, 0.24, 0.28, 0.33, 0.37, 0.4, 0.44, 0.5, 0.58],
}

var show: Node
var fails := 0
var fast := false
var slow := false


func run(s: Node) -> void:
	show = s
	(load("res://_tasks/weapon_skin/use.gd") as GDScript).call("from_args")
	var args := OS.get_cmdline_user_args()
	var only: Array = s.get("_only")
	fast = args.has("--m1x-fast")
	slow = args.has("--m1x-slow")
	if args.has("--m1x-high"):
		for d: EnemyDummy in s.get("dummies"):
			d.home.y += 9.0
			d.position = d.home
	if only.has("m1fx") and args.has("--m1x-remote"):
		await _remote_sheet()
	elif only.has("m1fx"):
		await _fx_sheet(args.has("--m1x-aw"))
		return
	if only.has("m1x"):
		if fast:
			await _one("m1x_warm", false)      # 头一遍在现编着色器，节奏不准：不截图量用时的时候多打一遍
		await _one("m1x", false)
	if only.has("am1x"):
		await s.call("_awaken")
		await _one("am1x", true)
	show.call("say", "m1x 走查 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])


func _units(d: EnemyDummy, player: Player) -> float:
	return (d.max_hp - d.hp) / player.hero_base()


func _check(what: String, ok: bool, detail: String) -> void:
	if not ok:
		fails += 1
	show.call("say", "%s %s：%s" % ["ok  " if ok else "FAIL", what, detail])


func _one(tag: String, aw: bool) -> void:
	var player: Player = show.get("player")
	var dummies: Array = show.get("dummies")
	var mid: EnemyDummy = dummies[1]
	var tree := show.get_tree()
	show.call("_reset")
	show.call("_park", 3.0)
	await show.call("wait", 0.5)
	# 上一遍的连段要先断干净：连段不断的话伤害衰减（Moves.dmg_scale）接着算，这一遍量出来的单位数就少了
	var wg := 0
	while int(player.air.get("_string_n")) > 0 and wg < 400:
		wg += 1
		await show.get_tree().process_frame
	if aw:
		show.call("_keep_awake")
	var air := player.air
	var kit: Node = player.kit
	var st: Dictionary = kit.get("stat")
	var chain: Array = air.ATK
	var ticks0 := int(st.get("m1_ticks", 0))
	var marks0 := int(st.get("marks", 0))
	var det0 := int(st.get("det", 0))
	var detd0 := float(st.get("det_dmg", 0.0))
	var stops := 0.0
	var k := 0                    # 已经按出去几段
	var shot_i := 0
	var stage_at: Array = [0.0, 0.0, 0.0, 0.0, 0.0]      # 每段开始时正中木桩已经掉了多少
	var low_y := 99.0             # 全程人离地最低多少
	var landed := false           # 中途掉出空战（落地了）
	var began := -1.0             # 第一段真正开始出招的时刻（之前是追身）
	# 镜头要跟着人走、又不能晃（负责人 12-16：「跟拳武器统一一点……不要那么晃动」）：出招 0.3 秒后记下机位，之后量最大偏了多少、
	# 一共走了多少路（来回）、加速度多大（越大越晃）。`--m1x-raw` = 关掉稳跟，照 camera_rig 原样硬跟，拿来对照
	(kit.get("_glide") as Object).set("off", OS.get_cmdline_user_args().has("--m1x-raw"))
	var cpath := 0.0
	var hpath := 0.0
	var vmax := 0.0
	var acc := 0.0
	var turns := 0
	var vsm := Vector3.ZERO
	var gap_hi := 0.0             # 取景中心最多落后人多少米
	var clast := Vector3.INF
	var dt_last := 0.016
	var hlast := Vector3.ZERO
	var vlast := Vector3.ZERO
	var off_hi := 0.0             # 人离画面正中最远多少（0 ~ 1，1 = 到边）
	var cam0 := Vector3.INF
	var yaw0 := 0.0
	var pitch0 := 0.0
	var cam_move := 0.0
	var yaw_move := 0.0
	var pitch_move := 0.0
	var hero_move := 0.0
	var hero0 := Vector3.ZERO
	var gt := 0.0                 # 出招之后过了多少游戏时间（慢放时和真实时间不一样）
	var dist_lo := 99.0           # 镜头离取景锚点最近 / 最远（看镜头有没有一进一出）
	var dist_hi := 0.0
	var sep_lo := 99.0
	var sep_hi := 0.0
	var log_at := 0.0
	var camlog := OS.get_cmdline_user_args().has("--m1x-camlog")
	var lag := OS.get_cmdline_user_args().has("--m1x-lag")      # 随机卡顿着跑一遍（每帧两成机会卡 0.1 ~ 0.6 秒）：找只在大帧间隔下才出的毛病
	var bad_seen := {}
	var stall := OS.get_cmdline_user_args().has("--m1x-stall")  # 每段中途整个卡住 8 秒一次：看大到离谱的帧间隔会不会把什么算崩
	var stalled := {}
	if slow:
		Engine.time_scale = 0.25
	var t0 := Time.get_ticks_msec()
	var done_at := -1.0
	air.press_attack()
	show.call("say", "%s 按第 1 段，招式表 %s" % [tag, str(chain)])
	k = 1
	var guard := 0
	while guard < (9000 if slow else 1500):
		guard += 1
		await tree.process_frame
		var el := (Time.get_ticks_msec() - t0) * 0.001
		var t := float(air.get("_t"))
		var cur := str(chain[k - 1])
		var on := air.state == air.A.ATTACK and air.move_id == cur
		low_y = minf(low_y, player.global_position.y - HeroFx.floor_y(player, player.global_position))
		if player.st != Player.St.AIR and done_at < 0.0:
			landed = true
		if on and began < 0.0:
			began = el - t
		if began >= 0.0 and done_at < 0.0:
			gt += show.get_process_delta_time()
			if lag:
				_scan_bad(player.get_tree().root, bad_seen, "段%d t=%.2f" % [k, t])
				if stall:
					if t > 0.25 and not stalled.has(k):
						stalled[k] = true
						OS.delay_msec(8000)
				elif randf() < 0.2:
					OS.delay_msec(randi_range(100, 600))
			var anc: Variant = kit.get("_m1_anchor")
			if camlog and gt >= log_at and is_instance_valid(anc):
				log_at = gt + 0.15
				var ap: Vector3 = (anc as Node3D).global_position
				print("[cam] %.2f 段%d t=%.2f 人 %s 锚 %s 目标点 %s 机位 %s 距 %.2f req_piv %s" % [gt, k, t, str(player.global_position.snapped(Vector3.ONE * 0.01)), str(ap.snapped(Vector3.ONE * 0.01)), str((kit.get("_m1_goal") as Vector3).snapped(Vector3.ONE * 0.01)), str(player.cam.global_position.snapped(Vector3.ONE * 0.01)), player.cam.global_position.distance_to(ap + Vector3(0.0, 1.45, 0.0)), str((player.cam.get("_req_piv") as Vector3).snapped(Vector3.ONE * 0.01))])
			if gt > 0.3 and is_instance_valid(anc):
				var dd: float = player.cam.global_position.distance_to((anc as Node3D).global_position + Vector3(0.0, 1.45, 0.0))
				dist_lo = minf(dist_lo, dd)
				dist_hi = maxf(dist_hi, dd)
				var sv: Variant = player.cam.get("_air_sep")
				if sv != null:
					sep_lo = minf(sep_lo, float(sv))
					sep_hi = maxf(sep_hi, float(sv))
			var cdt := dt_last       # 现在读到的位移是上一帧走出来的，要除以上一帧的时长
			dt_last = show.get_process_delta_time()
			var cnow: Vector3 = player.cam.get("_req_piv")       # 量取景中心：机位上还有震屏 / 前推，那是手感，不算晃
			if clast != Vector3.INF and gt > 0.3 and cdt > 0.001:
				cpath += cnow.distance_to(clast)
				hpath += player.global_position.distance_to(hlast)
				var vn := (cnow - clast) / cdt
				vmax = maxf(vmax, vn.length())
				if camlog and vn.length() > 9.0:
					print("[camv] %s %.2f 段%d t=%.2f 帧 %.0f ms 取景 %.1f 米/秒 %s | 人 %s 锚 %s 对手 %s 滑移 %s follow %.2f" % [tag, gt, k, t, cdt * 1000.0, vn.length(), str((cnow - clast).snapped(Vector3.ONE * 0.01)),
							str((player.global_position - hlast).snapped(Vector3.ONE * 0.01)), str(((anc as Node3D).global_position - clast).snapped(Vector3.ONE * 0.01)) if is_instance_valid(anc) else "-", str(mid.global_position.snapped(Vector3.ONE * 0.01)),
							str((player.cam.get("_warp_off") as Vector3).snapped(Vector3.ONE * 0.01)), float(player.cam.get("req_follow_k"))])
				acc += (vn - vlast).length()
				vlast = vn
				if vn.dot(vsm) < -1.0:
					turns += 1      # 镜头掉头：刚往一边走又往回走
					vsm = vn
				vsm = vsm.lerp(vn, 1.0 - exp(-8.0 * cdt))
				gap_hi = maxf(gap_hi, Vector2(cnow.x - player.global_position.x, cnow.z - player.global_position.z).length())
				var vp := show.get_viewport().get_visible_rect().size
				var sp: Vector2 = player.cam.cam.unproject_position(player.center())
				off_hi = maxf(off_hi, maxf(absf(sp.x / vp.x - 0.5), absf(sp.y / vp.y - 0.5)) * 2.0)
			clast = cnow
			hlast = player.global_position
			if cam0 == Vector3.INF:
				if gt > 0.3:
					cam0 = player.cam.global_position
					yaw0 = player.cam.yaw
					pitch0 = player.cam.pitch
					hero0 = player.global_position
			else:
				cam_move = maxf(cam_move, player.cam.global_position.distance_to(cam0))
				yaw_move = maxf(yaw_move, absf(wrapf(player.cam.yaw - yaw0, -PI, PI)))
				pitch_move = maxf(pitch_move, absf(player.cam.pitch - pitch0))
				hero_move = maxf(hero_move, player.global_position.distance_to(hero0))
		if on:
			var list: Array = SHOTS_SLOW[k] if slow and SHOTS_SLOW.has(k) else SHOTS[k]
			if not fast and shot_i < list.size() and t >= float(list[shot_i]):
				await show.call("snap", "%s_%d_%02d" % [tag, k, shot_i])
				shot_i += 1
			var mv: Dictionary = air._mv(cur)
			if k < chain.size() and t >= float(mv["chain"]) + 0.01:
				stage_at[k] = _units(mid, player)
				air.press_attack()
				await tree.process_frame
				show.call("say", "%s %.2f 秒 按第 %d 段（上一段打掉 %.2f 单位，状态 %s / %s）" % [tag, el, k + 1, float(stage_at[k]) - float(stage_at[k - 1]), air.state_name(), air.move_id])
				k += 1
				shot_i = 0
		elif k == chain.size():
			if done_at < 0.0:
				done_at = el
				stage_at[4] = _units(mid, player)
				show.call("say", "%s %.2f 秒 第四段收完（打掉 %.2f 单位），状态「%s」" % [tag, el, float(stage_at[4]) - float(stage_at[3]), air.state_name()])
			if el - done_at > (3.0 if slow else 0.9):
				break
		elif not on and el > 0.3 and air.state != air.A.ATTACK:
			show.call("say", "%s %.2f 秒 第 %d 段没接上：状态「%s」招 %s" % [tag, el, k, air.state_name(), air.move_id])
			fails += 1
			break
	Engine.time_scale = 1.0
	await show.call("snap", "%s_end" % tag)
	# 收手以后镜头回到人身后：要慢慢绕，不能一下甩过去（按 0.1 秒一段量）
	var spin := 0.0
	var y0: float = player.cam.yaw
	var ya := y0
	var ta := 0.0
	var tb := 0.0
	while tb < 3.0:
		await tree.process_frame
		ta += show.get_process_delta_time()
		tb += show.get_process_delta_time()
		if ta >= 0.1:
			spin = maxf(spin, rad_to_deg(absf(wrapf(player.cam.yaw - ya, -PI, PI))) / ta)
			if camlog:
				var gl: Object = kit.get("_glide")
				print("[camb] %s %.1f yaw %.0f st %d air %s 速 %.1f left %.2f back %.2f idle %.2f turn %s lock %s 眩 %.2f hold %.2f free %.2f yaw_v %.2f focus %.2f lock_turn %s" % [tag, tb, rad_to_deg(player.cam.yaw), int(player.st), air.state_name(), player.velocity.length(), float(gl.get("left")), float(gl.get("_back")), float(gl.get("_idle")), str(gl.get("_turn")),
						str(player.cam.lock), float(player.cam.get("_mouse_idle")), float(player.cam.get("_hold")), float(player.cam.get("_free_t")), float(player.cam.get("_yaw_v")), float(player.cam.get("_focus_k")), str(player.cam.lock_turn)])
			ya = player.cam.yaw
			ta = 0.0
	var back := player.cam.lock
	var bd: Vector3 = player.cam._aim_of(back) - player.center() if is_instance_valid(back) else Vector3.ZERO
	show.call("say", "%s 收手 3 秒：镜头转了 %.0f 度、最快 %.0f 度 / 秒，离对准对手还差 %.0f 度" % [tag, rad_to_deg(absf(wrapf(player.cam.yaw - y0, -PI, PI))), spin, rad_to_deg(absf(wrapf(atan2(-bd.x, -bd.z) - player.cam.yaw, -PI, PI)))])
	if not OS.get_cmdline_user_args().has("--m1x-raw"):
		_check(tag + " 收手不甩镜头", spin < 100.0, "最快 %.0f 度 / 秒" % spin)
	var total := _units(mid, player)
	var det_u := (float(st.get("det_dmg", 0.0)) - detd0) / player.hero_base()
	var direct := total - det_u
	var ticks := int(st.get("m1_ticks", 0)) - ticks0
	var marks := int(st.get("marks", 0)) - marks0
	var det := int(st.get("det", 0)) - det0
	var awk: float = air.AWAKE_DMG if aw else 1.0      # 觉醒的伤害加成（招式单位已含，见 kit_base.units）
	var want := HeroDefs.m1_units("canghong", aw) * awk
	var ks := kit.get_script() as GDScript
	var cm: Dictionary = ks.get_script_constant_map()
	while not cm.has("MARK_DMG") and ks.get_base_script() != null:      # 剑的技能脚本是子类（kit_canghong3），常量写在父类里，这张表不带父类的
		ks = ks.get_base_script() as GDScript
		cm = ks.get_script_constant_map()
	var det_want := (float(cm["MARK_DMG"]) * 5.0 + (float(cm["MARK_FULL"]) if int(kit.call("_mark_cap")) <= 5 else 0.0)) * awk      # 觉醒时上限 8 道，五道不算满痕
	var n3 := int(CgM1.volley_n(aw, Vfx.lite))
	var n4 := int(CgM1.rain_n(aw, Vfx.lite))
	show.call("say", "%s 四段直接伤害 %.2f 单位（表上 %.2f），加归剑一共 %.2f；左 / 中 / 右 %s；连击 %d；编排器判了 %d 下（另溅到旁边 %d 下）；留痕 %d 道、引爆 %d 道；全程离地最低 %.2f 米；用时 %.2f 秒" % [
			tag, direct, want, total, str(show.call("_dealt")), air.combo, ticks, int(st.get("m1_splash", 0)), marks, det, low_y, done_at])
	_check(tag + " 四段直接伤害", absf(direct - want) <= 0.08, "%.2f，应为 %.2f" % [direct, want])
	# 一二段的第一下走拳脚判定，不在编排器的计数里：编排器 = 1 + 2 +（飞剑 + 1）+（1 + 1 + 剑雨 + 1）
	_check(tag + " 多段判定下数", ticks == 7 + n3 + n4, "%d，应为 %d（飞剑 %d、剑雨 %d）" % [ticks, 7 + n3 + n4, n3, n4])
	_check(tag + " 留痕", marks == 5, "%d 道，应为 5" % marks)
	_check(tag + " 归剑引爆", det == 5, "%d 道，应为 5" % det)
	_check(tag + " 归剑伤害", absf(det_u - det_want) <= 0.08, "%.2f，应为 %.2f" % [det_u, det_want])
	_check(tag + " 全程不落地（一直在空战里）", not landed, "离地最低 %.2f 米" % low_y)
	show.call("say", "%s 镜头：整套里机位最多挪了 %.2f 米、转了 %.1f°、俯仰变了 %.1f°（人最多离开原位 %.1f 米）；离取景中心 %.2f ~ %.2f 米（相距伸缩量 %.3f ~ %.3f）" % [tag, cam_move, rad_to_deg(yaw_move), rad_to_deg(pitch_move), hero_move, dist_lo, dist_hi, sep_lo, sep_hi])
	var cs := "取景中心走了 %.1f 米（人走了 %.1f 米）、最快 %.1f 米 / 秒、晃动 %.1f 米 / 秒²、掉头 %d 次；最多落后人 %.1f 米；人离画面正中最远 %.0f%%" % [cpath, hpath, vmax,
			acc / maxf(gt - 0.3, 0.1), turns, gap_hi, off_hi * 100.0]
	show.call("say", "%s 镜头%s：%s" % [tag, "（硬跟对照）" if OS.get_cmdline_user_args().has("--m1x-raw") else "", cs])
	if not OS.get_cmdline_user_args().has("--m1x-raw"):
		_check(tag + " 镜头跟着人走", cam_move > hero_move * 0.25, "人挪 %.2f 米，机位挪 %.2f 米" % [hero_move, cam_move])
		_check(tag + " 跟得稳、人不出画", cpath < hpath * 0.75 and off_hi < 0.85 and yaw_move < 0.9, cs)
	show.call("say", "%s 节奏：按下到出招 %.2f 秒；从出招到第四段收完 %.2f 秒" % [tag, began, done_at - began])
	show.call("flush")
	await show.call("wait", 0.5)


## 特效近景对照表：每种刀光放慢到 2.4 秒一条，摆在镜头前 6 米（朝向和实战一样：朝镜头看过去的方向鼓出去），各截四个时刻
func _fx_sheet(aw: bool) -> void:
	var player: Player = show.get("player")
	show.call("_reset")
	show.call("_park", 3.0)
	await show.call("wait", 0.6)
	var cam := show.get_viewport().get_camera_3d()
	var cx := cam.global_transform
	var f := -cx.basis.z
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	var at := cam.global_position - cx.basis.z * 6.0
	var dur := 2.4
	var list: Array = [
		["rise", func() -> void: Fx.trail(at - f * 0.6, f, (side * -0.45 + Vector3.UP).normalized(), 2.2, 150, Fx.pal4(Fx.slash_col(1), aw), dur)],
		["steel", func() -> void: Fx.trail(at - f * 0.6, f, (side * 0.3 - Vector3.UP).normalized(), 2.4, 170, Fx.steel4(aw), dur, {"thick": 1.0})],
		["sweep", func() -> void: Fx.trail(at - Vector3.UP * 0.3, f, (side * -1.0 + Vector3.UP * 0.12).normalized(), 2.5, 210, Fx.pal4(Fx.slash_col(2), aw, 0.45), dur)],
		["ring", func() -> void: Fx.ring_slash(at - Vector3.UP * 0.5 + f * 1.0, f, 2.6, Fx.slash_col(3), aw, dur / 1.25)],
		["frost", func() -> void: Fx.ring_slash(at - Vector3.UP * 0.5 + f * 1.0, f, 2.6, Fx.slash_col(5), aw, dur / 1.25)],
		["fly", func() -> void: Fx.fly_trail(at - Vector3.UP * 1.2, Vector3.UP, side, 1.8, 150, Fx.pal4(Fx.slash_col(4), aw), 2.4, dur)],
	]
	for it: Array in list:
		(it[1] as Callable).call()
		var t0 := Time.get_ticks_msec()
		var i := 0
		for want: float in [0.08, 0.2, 0.4, 0.65]:
			while (Time.get_ticks_msec() - t0) * 0.001 < want * dur:
				await show.get_tree().process_frame
			await show.call("snap", "fx_%s_%d" % [str(it[0]), i])
			i += 1
		await show.call("wait", dur * 1.3)
	show.call("flush")
	show.call("say", "m1fx 对照表截完（%d 种 × 4）" % list.size())


## `--tsb-only=m1fx --m1x-remote`：别人机器上看到的那一份（联机对端只收到一条 FX_M1，整段演出自己照着时间表播）——
## 不开第二个实例，直接照网络那头的入口喂四段（普通 + 觉醒），再喂一条「被打断」，看有没有报错、演出的节点收不收得干净
func _remote_sheet() -> void:
	show.call("_reset")
	show.call("_park", 3.0)
	await show.call("wait", 0.6)
	var dummy: EnemyDummy = (show.get("dummies") as Array)[1]
	var tp := dummy.global_position + Vector3.UP
	var cam := show.get_viewport().get_camera_3d()
	var f := -cam.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var side := f.cross(Vector3.UP).normalized()
	var pos := tp - f * 2.4 + side * 3.5
	# 顶替「别人的木偶」的空节点：演出里要用它的位置（刀从谁手里出去）
	var puppet := Node3D.new()
	puppet.add_to_group("remote_players")
	show.add_child(puppet)
	puppet.global_position = pos - Vector3.UP
	var d := tp - pos
	var n0 := show.get_tree().get_nodes_in_group(CgM1.GROUP).size()
	for aw: int in [0, 1]:
		for st: int in [1, 2, 3, 4]:
			var roll := float(st) + 10.0 * float(aw) + 100.0 + 1000.0 * roundf(d.length() * 10.0)
			CgM1.remote_fx(CgM1.FX_M1, pos, d.normalized(), roll, Color.WHITE)
			var live := show.get_tree().get_nodes_in_group(CgM1.GROUP).size() - n0
			_check("对端 第 %d 段%s 开演" % [st, "（觉醒）" if aw == 1 else ""], live >= 1, "演出节点 %d 个" % live)
			await show.call("wait", 0.45 if st < 3 else 0.7)
			await show.call("snap", "rfx_%d_%d" % [aw, st])
			await show.call("wait", 1.0)
	# 打断：再开一段，0.2 秒后喂 FX_M1X，演出应当立刻收掉
	CgM1.remote_fx(CgM1.FX_M1, pos, d.normalized(), 3.0 + 100.0 + 1000.0 * roundf(d.length() * 10.0), Color.WHITE)
	await show.call("wait", 0.2)
	CgM1.remote_fx(CgM1.FX_M1X, pos + Vector3.UP, Vector3.UP, 3.0, Color.WHITE)
	await show.call("wait", 2.5)
	var left := show.get_tree().get_nodes_in_group(CgM1.GROUP).size() - n0
	_check("对端 演出节点收干净", left <= 0, "还剩 %d 个" % left)
	_check("对端 播放不动本机的血", absf(dummy.hp - dummy.max_hp) < 0.01, "中间木偶 %.1f / %.1f" % [dummy.hp, dummy.max_hp])
	puppet.queue_free()
	show.call("flush")
	show.call("say", "m1 对端播放 %s（%d 处不对）" % ["通过" if fails == 0 else "FAIL", fails])


## 找变换里有非有限数（NaN / 无穷）的节点，每个只报一次：名字、脚本、网格、着色器、父节点
func _scan_bad(n: Node, seen: Dictionary, at: String) -> void:
	if n is Node3D:
		var x := n as Node3D
		if not x.transform.is_finite() or (x.is_inside_tree() and not x.global_transform.is_finite()):
			var id := x.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				var scr: Script = x.get_script()
				var extra := ""
				if x is MeshInstance3D:
					var mi := x as MeshInstance3D
					var m := mi.material_override as ShaderMaterial
					extra = " 网格 %s 着色器 %s" % [mi.mesh.get_class() if mi.mesh != null else "无", m.shader.resource_path if m != null and m.shader != null else "-"]
				print("[bad] %s 节点 %s（%s）父 %s 脚本 %s%s 本地 %s" % [at, x.name, x.get_class(), x.get_parent().name if x.get_parent() != null else "-", scr.resource_path if scr != null else "-", extra, str(x.transform)])
	for c in n.get_children():
		_scan_bad(c, seen, at)


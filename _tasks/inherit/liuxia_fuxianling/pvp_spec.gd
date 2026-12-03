extends RefCounted
## 流霞缚仙绫（liuxia_fuxianling）的双开 PvP 实测剧本（2026-12-02，凡阶 A 批会话写）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py liuxia_fuxianling [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。
## 对照的「怎么破」：_tasks/inherit/liuxia_fuxianling/DESIGN.md 第三节表格。
## 画面号偏移（号段起点 1210）：2 绫鞭 · 3 缚仙索 · 4 流霞旋 · 5 飞天绫舞 · 6 缚层数 · 7 天女散花 · 8 绫舞蓄势
## 自定义字段：binds = 开拍前给 b 的木偶直接摆几层缚 · max_u = b 最多掉几个单位 · disp_max = b 最多被挪几米

const H := preload("res://_tasks/inherit/pvp/inh_pvp.gd")
const SP := preload("res://scripts/spell_projectile.gd")

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 霞绫鞭：前摇 0.2 秒，一条 11 米的线：0.5、+1 缚
	{"name": "e", "do": "skill", "slot": 0, "dist": 8.0, "expect": "hit", "u": 0.5, "stun": 0.15, "fx": [2, 6]},
	# 护体挡得住（远程轻击：正面单手一拨 = 不掉血），挡住不给缚（a 那边看他木偶在护体姿势）
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 8.0, "b": "fn", "b_fn": "b_guard_hold", "b_at": 0.0, "expect": "any", "max_u": 0.05, "no_bind": true},
	# 鞭长 11 米：拉开就打不着
	{"name": "e_far", "do": "skill", "slot": 0, "dist": 13.0, "expect": "miss"},
	# Z 缚仙索：直射 16 米（40 米/秒）缠住第一个人 0.4、+1 缚
	{"name": "z", "do": "skill", "slot": 1, "dist": 10.0, "expect": "hit", "u": 0.4, "fx": [3, 6]},
	# 远处（12 米外）看到绫射出来再闪（0.16 秒）；打空收绫 0.4 秒（attack_locked）
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 13.0, "b": "blink", "b_at": 0.16, "expect": "miss", "a_whiff": true},
	# 已有 1 层缚 + 护体：挡住不拽
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 10.0, "binds": 1, "b": "fn", "b_fn": "b_guard_hold", "b_at": 0.0, "expect": "any", "max_u": 0.05, "disp_max": 1.5, "no_pull": true},
	# 标准：E 抽中（1 缚）→ Z 再缠 = 拽到身前 3 米（+0.3）+ 第二层 = 定身
	{"name": "z_pull", "do": "seq", "seq": [["skill", 0], ["wait", 0.55], ["skill", 1]], "dist": 9.0, "expect": "hit", "u": 1.2, "lo": 0.5, "hi": 1.4,
		"pull": true, "pull_m": 3.0, "stun": 0.6, "fx": [2, 3, 6]},
	# Q 流霞旋：1.2 秒三下 0.15（4.5 米一圈，往外推）
	{"name": "q", "do": "skill", "slot": 2, "dist": 3.0, "expect": "hit", "u": 0.45, "lo": 0.5, "hi": 1.6, "fx": [4], "wait": 1.8},
	# 旋身里飞来的东西拨开：b 放飞剑法术打 a（a 不掉血、kit 记 parry）
	{"name": "q_parry", "do": "skill", "slot": 2, "dist": 8.0, "b": "fn", "b_fn": "b_shoot", "b_at": 0.2, "expect": "any", "wait": 1.8, "need_parry": true},
	# R 飞天绫舞：前摇 0.35 秒（方向在张绫时就定了）→ 18 米突进：0.75、+1 缚
	{"name": "r", "do": "skill", "slot": 3, "dist": 8.0, "expect": "hit", "u": 0.75, "fx": [8, 5], "wait": 2.0},
	# 两层缚：被拖着走到终点（+0.2）
	{"name": "r_drag", "do": "skill", "slot": 3, "dist": 8.0, "binds": 2, "expect": "hit", "u": 0.95, "lo": 0.5, "hi": 1.5, "disp": 5.0, "fx": [5], "wait": 2.0},
	# 前摇张绫看得见：闪开 / 侧移出那条线
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 8.0, "b": "blink", "b_at": 0.05, "expect": "miss", "wait": 2.0},
	# 护体正面挡得住（远程轻击一拨；挡住不给缚）
	{"name": "r_guard", "do": "skill", "slot": 3, "dist": 8.0, "b": "fn", "b_fn": "b_guard_hold", "b_at": 0.0, "expect": "any", "max_u": 0.05, "no_bind": true, "wait": 2.0},
	# 侧移（记数不判）：绫带 4.4 米宽、0.55 秒冲 18 米，13 米外横走也常吃到（12-02 实测两回都中）—— DESIGN 改成只写闪现 / 护体
	{"name": "r_move", "do": "skill", "slot": 3, "dist": 13.0, "b": "move", "b_at": 0.05, "expect": "any", "wait": 2.0},
	# 被缚的人闪现挣掉一层（a 那边按他木偶 0.2 秒挪 ≥ 5.5 米判）
	{"name": "slip", "do": "none", "dist": 9.0, "binds": 2, "b": "blink", "b_at": 0.3, "expect": "any", "wait": 1.2, "need_slip": true},
	# 标准连段：E（1）→ Z 拽过来（2 = 定身）→ Q 转一圈
	{"name": "chain", "do": "seq", "seq": [["skill", 0], ["wait", 0.55], ["skill", 1], ["wait", 0.6], ["skill", 2]], "dist": 9.0, "expect": "hit", "u": 1.65,
		"lo": 0.4, "hi": 1.35, "wait": 1.8},
	# 觉醒
	# 七彩霞绫：左 / 中 / 右三鞭（±16°）—— 近身（5 米）三鞭都抽得到同一个人；远了只中间那鞭
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 5.0, "expect": "hit", "u": 1.0, "lo": 0.5, "hi": 1.4, "fx": [2, 6], "wait": 2.0},
	# （隐藏窗口低帧时招式时间按 1/30 秒一帧封顶走，比墙上时钟慢：吊起 → 砸地、霞光万丈四下要多等）
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 10.0, "expect": "hit", "u": 1.1, "lo": 0.45, "hi": 1.4, "fx": [3], "wait": 3.6},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 4.0, "expect": "hit", "u": 1.02, "lo": 0.4, "hi": 1.4, "fx": [4], "wait": 4.2},
	# 天女散花：蓄力 1 秒（9 米预警圈）→ 圈里的全缚两层拉进圈心（真人带 0.05 才发得出命中包）→ 砸下 1.8
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 7.0, "expect": "hit", "u": 1.85, "lo": 0.45, "hi": 1.8, "stun": 0.6, "fx": [7], "wait": 3.4},
	# 终结的破法：蓄力 1 秒里闪出 9 米圈
	{"name": "fin_dodge", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 7.0, "b": "blink", "b_at": 0.2, "expect": "miss", "wait": 3.4},
	# 3C：御绫飞天（惯性滑翔）—— 对面看得见形态位
	{"name": "glide", "do": "fn", "fn": "a_glide", "dist": 14.0, "expect": "any", "form": true, "wait": 0.4},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _kit(ctx: Dictionary) -> Node:
	var k: Variant = ctx.get("kit")
	if k != null and is_instance_valid(k) and (k as Object).has_method("gliding"):
		return k as Node
	return null


## 每步开拍前：收滑翔、清缚 / 定身 / 绫；要摆缚的摆上
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k := _kit(ctx)
	if k == null:
		return
	if bool(k.call("gliding")):
		k.call("_glide_off")
	k.call("_reset_state")
	var n := int(s.get("binds", 0))
	var pup: Variant = ctx.get("pup")
	if n > 0 and pup != null and is_instance_valid(pup):
		k.call("set_binds", pup, n)


## 3C：进御绫飞天滑 1.6 秒（同飞天绫舞放完在空中自动接的那段）
static func a_glide(ctx: Dictionary) -> void:
	var k := _kit(ctx)
	if k == null:
		return
	k.set("_auto_glide", 1.6)
	await H._wait(ctx["hub"], 1.7)


## b：对着 a 的木偶连射三柄飞剑（远程；b 的英雄镇岳没有远程招，空战剑诀的 cast_skill 在英雄档下不出剑，这里直接放飞剑）
static func b_shoot(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	var pup: Variant = ctx.get("pup")
	if p == null or pup == null or not is_instance_valid(pup):
		return
	H._b_face(ctx["hub"], p, pup as Node3D)
	var pl := p as Node3D
	var tg := pup as Node3D
	for i in 3:
		if not is_instance_valid(tg):
			return
		var side := Vector3(0.0, 0.0, 0.6 * float(i - 1))
		SP.launch(pl as Player, SP.K.SWORD, (pl.call("center") as Vector3) + Vector3.UP * 0.8 + side, tg, tg.call("center") as Vector3,
				{"dmg": float((pl.get("realm") as Dictionary)["dmg"]) * 0.3})
		await H._wait(ctx["hub"], 0.12)


## b：松开锁定、往世界里的一侧一直横走（锁着 a 的时候「左移」会绕着 a 转圈，直冲过来的浪 / 旋风正好撞上）
static func b_side(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	if p == null:
		return
	(p as Object).get("air").set("target", null)
	Input.action_press("move_left")


## b：按住护体 1.6 秒，每帧把「按下的时刻」钉在 0.25 秒前（比瞬身窗口 0.22 晚 = 挨打算挡下；离松成聚气的 0.7 还差 0.45 秒 ——
## 机器忙时一帧能有 0.4 秒，harness 的「钉在 0.4 秒前」会被一帧顶过 0.7 松掉，12-03 实测一回护体没挡住绫舞）
static func b_guard_hold(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	var pup: Variant = ctx.get("pup")
	if p == null:
		return
	var air: Object = (p as Object).get("air")
	if pup != null and is_instance_valid(pup):
		H._b_face(ctx["hub"], p, pup as Node3D)
	Input.action_press("guard")
	air.call("press_guard")
	var t1 := H._now() + 1.6
	while H._now() < t1:
		if int(air.get("state")) == 0:      # A.IDLE（air_melee.gd 的 enum A 第一个）
			air.call("press_guard")
		air.set("_guard_at", float(air.get("_clock")) - 0.25)
		await ctx["hub"].get_tree().process_frame
	Input.action_release("guard")
	air.call("release_guard")


static func a_check(_ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	var ks: Dictionary = a_res.get("kit_stat", {})
	if bool(s.get("no_bind", false)) and float(ks.get("bind", 0.0)) > 0.0:
		return "护体挡住了还给了缚（kit %s）" % str(ks)
	if bool(s.get("no_pull", false)) and float(ks.get("z_pull", 0.0)) > 0.0:
		return "护体挡住了还拽（kit %s）" % str(ks)
	if bool(s.get("need_parry", false)) and float(ks.get("parry", 0.0)) < 1.0:
		return "旋身没拨开飞来的剑（kit %s · a 掉 %.1f）" % [str(ks), float(a_res.get("a_lost", 0.0))]
	if bool(s.get("need_slip", false)) and float(ks.get("slip", 0.0)) < 1.0:
		return "被缚的人闪现没挣掉一层（kit %s）" % str(ks)
	return ""


static func b_check(_ctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	if s.has("max_u") and float(b_res.get("units", 0.0)) > float(s["max_u"]):
		return "掉了 %.2f 单位（上限 %.2f）" % [float(b_res.get("units", 0.0)), float(s["max_u"])]
	if s.has("disp_max") and float(b_res.get("disp", 0.0)) > float(s["disp_max"]):
		return "被挪了 %.1f 米（上限 %.1f：挡住不该被拽）" % [float(b_res.get("disp", 0.0)), float(s["disp_max"])]
	return ""

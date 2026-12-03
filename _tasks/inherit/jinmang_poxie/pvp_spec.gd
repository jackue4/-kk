extends RefCounted
## 金芒破邪（jinmang_poxie）的双开 PvP 实测剧本（2026-12-02，灵阶批 A）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py jinmang_poxie [--only=e,e_guard,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。
## 对照 DESIGN 第十二节：破防在真人身上生效（护体照样打穿）/ 急闪甩掉追踪 / 被点的人看得见（FX_PAINT）/ 星链绊人、飞高不碰 / R 星阵能走 /
## 远端点星中第 17 位 / 觉醒 + 终结 / 乱打不锁死。第 5 条「破邪敲壳（b 也吃一枚有壳的传承）」工具不支持 b 侧吃传承（b_inh），没做，记在 DESIGN。
## 剧本函数：a_paint（按住 E、像玩家一样把镜头从眼睛对准 b 的木偶 0.5 秒、松手）· a_trap / a_trap_q（在 b 两边钉两枚星芒钉，链从 b 身上 / 身边 1.2 米过）。
## 本剧本自己多判的：b_check 的 "max_u" · "need_hurt"（护体中照样挨打：没走「护体挡下」air_guard、照样掉血 —— 破防走的是破架 air_crushed）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 星芒锁：点一枚 → 松手一道追踪星芒 0.3、破防；b 收到 FX_PAINT（头顶那颗星他自己看得见）；点星中木偶第 17 位
	{"name": "e", "do": "fn", "fn": "a_paint", "dist": 9.0, "expect": "hit", "u": 0.3, "lo": 0.55, "hi": 1.4, "fx": [2, 3], "form": true, "wait": 1.6},
	# 破邪：b 正面按着护体 → 照样打穿（和别的传承 e_guard → block 正好相反）
	{"name": "e_guard", "do": "fn", "fn": "a_paint", "dist": 9.0, "b": "guard", "expect": "hit", "u": 0.3, "lo": 0.55, "hi": 1.4, "wait": 1.6, "need_hurt": true},
	# 急闪甩掉追踪：星芒飞出去之后 b 横闪 → 追丢（拐弯 5 弧度/秒跟不上闪现）
	{"name": "e_blink", "do": "fn", "fn": "a_paint", "dist": 9.0, "b": "blink", "b_at": 0.66, "expect": "any", "wait": 1.8, "max_u": 0.15},
	# 星链：b 贴地站在两枚钉之间（链从他身上过）→ 0.15、破防；飞高 4 米 → 不碰
	{"name": "link", "do": "fn", "fn": "a_trap", "dist": 8.0, "b_h": 0.6, "expect": "hit", "u": 0.15, "lo": 0.6, "hi": 2.2, "wait": 1.4, "fx": [4, 6]},
	{"name": "link_fly", "do": "fn", "fn": "a_trap", "dist": 8.0, "b_h": 4.0, "expect": "miss", "wait": 1.4},
	# Q 星链：b 在链边 1.2 米 → 往链上拽 0.25 + 落在链上穿链 0.15、站着不动 1 秒后再 0.15（DESIGN 表：≤ 0.55）、破防
	{"name": "q", "do": "fn", "fn": "a_trap_q", "dist": 8.0, "b_h": 0.6, "expect": "hit", "u": 0.55, "lo": 0.55, "hi": 1.1, "wait": 1.4},
	# Z 破邪钉：落点先亮朱砂符阵（按键那一下定死、弧线 0.5 秒）→ 站着 0.6；0.2 秒横闪走出 3 米 = 空
	{"name": "z", "do": "skill", "slot": 1, "dist": 12.0, "b_h": 0.6, "expect": "hit", "u": 0.6, "lo": 0.55, "hi": 1.35, "fx": [7, 8, 13]},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 12.0, "b_h": 0.6, "b": "blink", "b_at": 0.2, "expect": "miss"},
	# R 天罡破邪：星阵预警 0.5 + 前摇 0.35 → 站着 1.0（护体也挡不住）；0.3 秒横闪走出 6 米 = 空
	{"name": "r", "do": "skill", "slot": 3, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 1.0, "lo": 0.55, "hi": 1.3, "wait": 2.4, "fx": [7, 8]},
	{"name": "r_guard", "do": "skill", "slot": 3, "dist": 10.0, "b_h": 0.6, "b": "guard", "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 1.3, "wait": 2.4, "need_hurt": true},
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 10.0, "b_h": 0.6, "b": "blink", "b_at": 0.3, "expect": "miss", "wait": 2.4},
	# 觉醒
	{"name": "aw_e", "do": "fn", "fn": "a_paint", "aw": true, "dist": 9.0, "expect": "hit", "u": 0.75, "lo": 0.3, "hi": 1.4, "wait": 1.8},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 0.9, "lo": 0.35, "hi": 1.4, "wait": 3.8},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.4, "wait": 4.0, "fx": [11, 12]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 5.0, "expect": "lock"},
]


static func _wait(ctx: Dictionary, sec: float, aim := false) -> void:
	var hub: Node = ctx["hub"]
	var p: Node = ctx["p"]
	var pup: Node3D = ctx["pup"]
	var t1 := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < t1:
		var fr: Node = p.get("fruit")
		if bool(fr.get("active")):
			fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 8.0))
		var duel: Variant = ctx.get("duel")
		if duel != null:
			(duel as Object).set("_t", 0.0)
		if aim and is_instance_valid(pup):
			# 像玩家一样拖镜头：从镜头眼睛对准 b 的木偶（锁定不回正）
			var cam: Node = p.get("cam")
			var c3 := (p as Node3D).get_viewport().get_camera_3d()
			if c3 != null:
				var aimp: Vector3 = (pup.call("center") as Vector3) if pup.has_method("center") else pup.global_position + Vector3.UP
				var v := aimp - c3.global_position
				cam.set("yaw", atan2(-v.x, -v.z))
				cam.set("pitch", atan2(v.y, Vector2(v.x, v.z).length()))
				cam.call("touch_look")
		await hub.get_tree().process_frame


static func a_prep(ctx: Dictionary, _step: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("jp_nails"):
		k.call("_clear_all")


## 按住 E、对准 b 0.5 秒（点一枚星）、松手
static func a_paint(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k):
		return
	k.call("press", 0)
	await _wait(ctx, 0.55, true)
	k.call("release", 0)


## b 两边各钉一枚（相距 6 米，链从 b 身上过）
static func a_trap(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var pup: Node3D = ctx["pup"]
	var p: Node3D = ctx["p"]
	if k == null or not is_instance_valid(k) or not is_instance_valid(pup):
		return
	var b := pup.global_position
	var f := (b - p.global_position)
	f.y = 0.0
	f = f.normalized()
	var s := f.cross(Vector3.UP).normalized()
	k.call("jp_nails", [b - s * 3.0, b + s * 3.0])
	await _wait(ctx, 0.2)


## 链在 b 身边 1.2 米（第三枚在远处）→ 拍手 Q：拽到链上
static func a_trap_q(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var pup: Node3D = ctx["pup"]
	var p: Node3D = ctx["p"]
	if k == null or not is_instance_valid(k) or not is_instance_valid(pup):
		return
	var b := pup.global_position
	var f := (b - p.global_position)
	f.y = 0.0
	f = f.normalized()
	var s := f.cross(Vector3.UP).normalized()
	k.call("jp_nails", [b + f * 1.2 - s * 3.5, b + f * 1.2 + s * 3.5])
	await _wait(ctx, 0.1)
	for i in 4:
		(k.get("cds") as Array)[i] = 0.0
	k.call("press", 2)
	await _wait(ctx, 0.2)


static func b_check(_ctx: Dictionary, step: Dictionary, b_res: Dictionary) -> String:
	if step.has("max_u"):
		var cap := float(step["max_u"]) * 1.3 * (1.3 if bool(step.get("aw", false)) else 1.0)
		if float(b_res.get("units", 0.0)) > cap + 0.02:
			return "掉了 %.2f 单位（最多 %.2f）" % [float(b_res.get("units", 0.0)), cap]
	if bool(step.get("need_hurt", false)):
		# 破防打在护体上走的是「破架」（air_crushed，扣满血），不是「护体挡下」（air_guard，只掉 15%）
		var ev: Dictionary = b_res.get("ev", {})
		if int(ev.get("air_guard", 0)) > 0 or float(b_res.get("units", 0.0)) < 0.05:
			return "护体挡下了（挡 %d · 掉 %.2f）" % [int(ev.get("air_guard", 0)), float(b_res.get("units", 0.0))]
	return ""

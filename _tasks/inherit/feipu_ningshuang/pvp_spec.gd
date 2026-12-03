extends RefCounted
## 飞瀑凝霜（feipu_ningshuang）的双开 PvP 实测剧本（2026-12-02，凡阶 A 批会话写）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py feipu_ningshuang [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。
## 对照的「怎么破」：_tasks/inherit/feipu_ningshuang/DESIGN.md 第三节表格。
## 画面号偏移（号段起点 1870）：2 瀑布 · 3 水道 / 冰道 · 4 凝霜扇面 · 5 湿 / 结霜 / 冻 · 6 冰墙 · 7 冰河纪 · 8 水帘 · 9 浪头 · 10 水花 · 11 冰瀑蓄势
## 自定义字段：d_min = b 往 a 走时离 a 最近不许小于这么多（冰墙挡路）

const H := preload("res://_tasks/inherit/pvp/inh_pvp.gd")
const HF := preload("res://scripts/hero_fx.gd")
const FX_WAVE := 1879      # 踏浪的浪头（号段 1870 + 9）

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 飞瀑：0.14 出手 + 0.35 预警圈（半径 2.6）→ 砸下 0.6、往外推、湿；脚下到落点一条水道
	{"name": "e", "do": "skill", "slot": 0, "dist": 8.0, "expect": "hit", "u": 0.6, "stun": 0.15, "fx": [2, 3, 5]},
	# 预警圈：走出去（一直横移）/ 闪出去
	{"name": "e_walk", "do": "skill", "slot": 0, "dist": 8.0, "b": "move", "b_at": 0.05, "expect": "miss"},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 8.0, "b": "blink", "b_at": 0.15, "expect": "miss"},
	# Z 凝霜刺：身前 9 米 50° 扇面，0.16 秒出手；不湿不冻（DESIGN 的破法「不湿就不冻」：这一步 b 是干的，a_check 看没冻）
	{"name": "z", "do": "skill", "slot": 1, "dist": 5.0, "expect": "hit", "u": 0.45, "lo": 0.7, "hi": 1.3, "fx": [4], "no_freeze": true},
	# 9 米外打不着（DESIGN：侧后方躲 = 别站进扇面）
	{"name": "z_far", "do": "skill", "slot": 1, "dist": 10.5, "expect": "miss"},
	# 湿 → 凝霜：E 砸中、贴近、Z → 结霜 0.3 秒 → 冻住（真人 0.6 秒）+0.25
	{"name": "e_z", "do": "seq", "seq": [["skill", 0], ["wait", 0.75], ["fn", "a_near"], ["skill", 1]], "dist": 7.0, "expect": "hit", "u": 1.3, "lo": 0.5, "hi": 1.4,
		"stun": 0.6, "fx": [2, 4, 5], "wait": 2.0, "need_freeze": true},
	# Q 踏浪：冲过去撞人 0.35 + 湿（贴地：b 离地 0.6）
	{"name": "q", "do": "skill", "slot": 2, "dist": 6.0, "b_h": 0.6, "expect": "hit", "u": 0.35, "lo": 0.5, "hi": 1.6, "form": true, "fx": [9, 5], "wait": 3.2},
	# 浪头看得见：侧移让开（冲浪转弯慢，a 不打方向；b 松开锁定往一侧横走，拍照放到最后免得又锁回去）
	{"name": "q_move", "do": "skill", "slot": 2, "dist": 10.0, "b_h": 0.6, "b": "fn", "b_fn": "b_side_react", "b_at": 0.0, "expect": "miss", "wait": 3.2, "shot_at": 3.0, "pre_wait": 1.2},
	# R 冰瀑天垂：0.22 出手 + 0.5 秒落帘（身前 6 米、12 米宽）→ 0.65 + 湿 → 冻成冰墙那一下直接冻住 +0.25
	{"name": "r", "do": "skill", "slot": 3, "dist": 6.0, "expect": "hit", "u": 0.9, "lo": 0.5, "hi": 1.4, "stun": 0.5, "fx": [11, 8, 6, 5], "wait": 2.4},
	# 帘子落下前：闪开 / 往后退
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 6.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 2.4},
	{"name": "r_back", "do": "skill", "slot": 3, "dist": 6.0, "b": "fn", "b_fn": "b_back", "b_at": 0.1, "expect": "miss", "wait": 2.4},
	# 冰墙挡人：墙立起来以后 b 往 a 走，被墙挡在 6 米外（远端也是一堵实心墙）
	# （pre_wait：上一步 b 退出去近 30 米，回家后 a 那一端的木偶要一会儿才落定 —— 机器忙时 a 会按还没落定的木偶站位，站到 b 身边去）
	{"name": "r_wall", "do": "skill", "slot": 3, "dist": 9.0, "b": "approach", "b_at": 1.0, "expect": "miss", "wait": 2.6, "d_min": 5.4, "pre_wait": 1.2},
	# 标准连段：E → 贴近 Z（冻）→ R 冰墙
	{"name": "chain", "do": "seq", "seq": [["skill", 0], ["wait", 0.75], ["fn", "a_near"], ["skill", 1], ["wait", 0.7], ["skill", 3]],
		"dist": 7.0, "expect": "hit", "u": 1.95, "lo": 0.4, "hi": 1.35, "wait": 2.4},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 0.45, "lo": 0.7, "hi": 2.4, "fx": [2], "wait": 2.4},
	# 万里凝霜：霜浪沿水道跑（先放天河倒悬铺水道）
	{"name": "aw_z", "do": "seq", "aw": true, "seq": [["skill", 0], ["wait", 0.95], ["skill", 1]], "dist": 8.0, "b_h": 0.6, "expect": "hit", "u": 1.3, "lo": 0.3, "hi": 1.6,
		"fx": [2, 3, 5], "wait": 2.4},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 6.0, "b_h": 0.6, "expect": "hit", "u": 0.45, "lo": 0.5, "hi": 2.2, "form": true, "fx": [9], "wait": 5.4},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 6.0, "expect": "hit", "u": 1.85, "lo": 0.45, "hi": 1.8, "stun": 0.6, "fx": [7], "wait": 3.6},
	# 终结的破法：水漫上来 0.6 秒看得见，闪出 10 米就冻不到、砸不到
	{"name": "fin_dodge", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 6.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 3.6},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _kit(ctx: Dictionary) -> Node:
	var k: Variant = ctx.get("kit")
	if k != null and is_instance_valid(k) and (k as Object).has_method("surfing"):
		return k as Node
	return null


## 每步开拍前：收浪、清水道 / 冰墙 / 湿 / 冻
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k := _kit(ctx)
	if k == null:
		return
	k.call("_surf_end")
	k.call("_reset_state")


## 贴到 b 前 5.5 米（被瀑布推开以后追上去 —— 真人里是顺着水道冲过去）
static func a_near(ctx: Dictionary) -> void:
	var pup: Variant = ctx.get("pup")
	if pup != null and is_instance_valid(pup):
		H._a_place(ctx["hub"], ctx["p"], pup as Node3D, 5.5, 0.0)


## b：松开锁定、往世界里的一侧一直横走（锁着 a 的时候「左移」会绕着 a 转圈，直冲过来的浪 / 旋风正好撞上）
static func b_side(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	if p == null:
		return
	(p as Object).get("air").set("target", null)
	Input.action_press("move_left")


## b：看到浪头（收到 a 的 FX_WAVE 画面号）再等 0.15 秒（真人反应）才松开锁定往一侧横走 ——
## 机器忙时两端步子起点能差半秒以上，按 b 自己的钟定时躲会躲早 / 躲晚（12-03 实测一回）
static func b_side_react(ctx: Dictionary) -> void:
	var t1 := H._now() + 1.5
	while H._now() < t1:
		if HF.recv_log.has(FX_WAVE):
			break
		await ctx["hub"].get_tree().process_frame
	await H._wait(ctx["hub"], 0.15)
	b_side(ctx)


## b：往后退（背对 a 一直走）
static func b_back(ctx: Dictionary) -> void:
	Input.action_press("move_back")


static func a_check(_ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	var ks: Dictionary = a_res.get("kit_stat", {})
	if bool(s.get("need_freeze", false)) and float(ks.get("freeze", 0.0)) < 1.0:
		return "湿了吃凝霜刺没冻住（kit %s）" % str(ks)
	if bool(s.get("no_freeze", false)) and float(ks.get("freeze", 0.0)) > 0.0:
		return "不湿也冻了（kit %s）" % str(ks)
	return ""


static func b_check(_ctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	if s.has("d_min") and float(b_res.get("d_a_min", 99.0)) < float(s["d_min"]):
		return "冰墙没挡住：b 走到离 a %.1f 米（应 ≥ %.1f）" % [float(b_res.get("d_a_min", 0.0)), float(s["d_min"])]
	return ""

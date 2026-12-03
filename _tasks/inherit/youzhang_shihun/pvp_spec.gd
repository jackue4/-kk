extends RefCounted
## 幽瘴噬魂（youzhang_shihun）的双开 PvP 实测剧本（2026-12-02，灵阶批 D）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py youzhang_shihun [--only=e,q,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 的说明；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 本剧本自己加的键（b_check / a_check 读）：
##   veil    b 自己的屏幕被遮眼了（ys_veil 浓于一半的时长这一步涨了 ≥ veil_s 秒，缺省 0.5）—— 遮眼只在 b 本机画，a 那边看不到
##   no_veil b 这一步没被遮眼（出了雾 / 没进雾）；veil_max 这一步遮眼最多几秒（擦着雾边走出去）
##   nostun  b 这一步一点硬直都没有（瘴蚀只扣血不打断）
##   souls   a 这一步噬到的魂 ≥ souls 颗（kit 的 stat.soul_gain）
## 对照的「怎么破」：_tasks/inherit/youzhang_shihun/DESIGN.md 第四节（出雾、横移躲弧线、侧移躲爪、急闪甩鬼头、护体拨远程）。

const VEIL := "res://scripts/inherit/youzhang_shihun/ys_veil.gd"
const PVP := "res://_tasks/inherit/pvp/inh_pvp.gd"

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 瘴弹：弧线 0.6 秒到、直接砸中 0.6，落地炸雾 —— b 那边建了雾（+3）、b 自己的屏幕被遮眼；站着吃两下瘴蚀
	{"name": "e", "shot_at": 1.70, "do": "skill", "slot": 0, "dist": 12.0, "expect": "hit", "u": 0.6, "lo": 0.6, "hi": 1.6, "wait": 2.6, "fx": [2, 3], "veil": true},
	# 护体正面拨开（远程）；雾照样炸在身上，瘴蚀被护体挡
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 12.0, "b": "guard", "expect": "block", "u": 0.6, "wait": 1.6},
	# 横移躲：弧线飞 0.6 秒 —— 出手 0.05 秒就横着走，弹没砸中、瘴蚀一下没吃；雾炸在原地、b 擦着雾边走出去，
	#   遮眼只有走出去那一小会儿（≤ 1.6 秒；站在雾里是整整 5 秒）
	{"name": "e_move", "do": "skill", "slot": 0, "dist": 16.0, "b": "move", "b_at": 0.05, "expect": "miss", "wait": 2.4, "veil_max": 1.6},
	# Z 噬魂爪：雾外 0.65（站着吃）；出手 0.05 秒横闪 = 扑空（方向出手就定死、0.42 秒才抓）
	{"name": "z", "do": "skill", "slot": 1, "dist": 6.0, "expect": "hit", "u": 0.65, "stun": 0.2, "fx": [5]},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 6.0, "b": "blink", "b_at": 0.05, "expect": "miss"},
	# 串联：E 把雾丢到 b 身上 → 贴近 → Z 在雾里抓（+0.2、扯魂 +1、偷冷却）
	{"name": "e_z_fog", "shot_at": 1.60, "do": "seq", "seq": [["skill", 0], ["wait", 0.9], ["fn", "a_close"], ["skill", 1]], "dist": 12.0, "expect": "hit", "u": 1.45,
		"lo": 0.6, "hi": 1.5, "wait": 2.0, "fx": [2, 3, 5, 6, 7], "souls": 1},
	# Q 瘴域：b 站在里面 6 秒 —— 只掉一点（≤ 0.3 × 1.3）、一点硬直都没有、被遮眼
	{"name": "q", "shot_at": 2.40, "do": "skill", "slot": 2, "dist": 5.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.3, "wait": 6.8, "fx": [3], "veil": true, "veil_s": 3.0, "nostun": true},
	# 出雾：瘴域放出来就横着走出去（5 米 → 8 米外要走 0.6 秒）—— 最多吃到第一跳瘴蚀，≤ 站着吃满 6 秒的 4 成
	{"name": "q_out", "do": "skill", "slot": 2, "dist": 5.0, "b": "move", "b_at": 0.45, "expect": "any", "wait": 3.0, "less": 0.4, "less_u": 0.3, "nostun": true},
	# 远端形态：a 站在自己的瘴域里 = 第 17 位（b 那边木偶冒雾）
	{"name": "form", "shot_at": 1.00, "do": "skill", "slot": 2, "dist": 14.0, "expect": "any", "form": true, "wait": 1.6},
	# R 魂潮：攒满 5 魂（a_prep 设）→ 五只鬼头 5 × 0.22 = 1.1；b 0.3 秒急闪 → 少吃（鬼头 14 米/秒、拐弯慢）
	{"name": "r5", "shot_at": 0.90, "do": "skill", "slot": 3, "dist": 12.0, "expect": "hit", "u": 1.1, "lo": 0.55, "hi": 1.4, "wait": 3.0, "fx": [8, 6]},
	{"name": "r5_blink", "do": "skill", "slot": 3, "dist": 14.0, "b": "blink", "b_at": 0.35, "expect": "any", "wait": 3.0, "less": 0.7, "less_u": 1.1},
	# 觉醒
	{"name": "aw_e", "shot_at": 1.60, "do": "skill", "slot": 0, "aw": true, "dist": 12.0, "expect": "hit", "u": 0.45, "lo": 0.6, "hi": 2.0, "wait": 2.4, "fx": [2, 3], "veil": true},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 6.0, "expect": "hit", "u": 1.2, "lo": 0.55, "hi": 1.4, "wait": 2.2, "fx": [5, 6], "souls": 2},
	{"name": "aw_q", "shot_at": 2.60, "do": "skill", "slot": 2, "aw": true, "dist": 6.0, "expect": "hit", "u": 0.48, "lo": 0.5, "hi": 1.3, "wait": 8.6, "veil": true, "veil_s": 4.0, "nostun": true},
	{"name": "fin", "shot_at": 1.30, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "expect": "hit", "u": 2.1, "lo": 0.5, "hi": 1.6, "wait": 4.0, "fx": [10, 11, 3]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## a 每步开拍前：r5 这几步先攒满 5 魂；别的步魂清零（免得上一步的魂混进来）
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("_set_souls"):
		return
	k.call("_clouds_end_all")
	k.call("_set_souls", 5 if str(s.get("name", "")).begins_with("r5") else 0)


## seq 里的 ["fn", "a_close"]：贴到 b 面前 6 米（丢完雾冲进去抓）
static func a_close(ctx: Dictionary) -> void:
	var pv: GDScript = load(PVP)
	pv.call("_a_place", ctx["hub"], ctx["p"], ctx["pup"], 6.0, 0.0)


static func a_check(_ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	if s.has("souls"):
		var ks: Dictionary = a_res.get("kit_stat", {})
		var got := int(ks.get("soul_gain", 0))
		if got < int(s["souls"]):
			return "噬魂 %d 颗 < %d" % [got, int(s["souls"])]
	return ""


static func b_check(bctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	var why: Array = []
	# 遮眼只在 b 本机：读 ys_veil 浓于一半的累计秒数，这一步涨了多少
	var vs: GDScript = load(VEIL)
	var vn: Node = vs.call("node", false) if vs != null else null
	var bt := float(vn.get("blind_time")) if vn != null else 0.0
	var d := bt - float(bctx.get("_veil0", 0.0))
	bctx["_veil0"] = bt
	print("[inhpvp] b    %s：遮眼 %.2f 秒（ys_veil 浓于一半）" % [str(s.get("name", "")), d])
	if bool(s.get("veil", false)) and d < float(s.get("veil_s", 0.5)):
		why.append("b 的屏幕没被遮眼（%.2f 秒）" % d)
	if bool(s.get("no_veil", false)) and d > 0.25:
		why.append("出了雾还被遮眼 %.2f 秒" % d)
	if s.has("veil_max") and d > float(s["veil_max"]):
		why.append("走出雾还被遮眼 %.2f 秒（应 ≤ %.1f）" % [d, float(s["veil_max"])])
	if bool(s.get("nostun", false)) and float(b_res.get("stun", 0.0)) > 0.05:
		why.append("瘴蚀打出了硬直 %.2f 秒" % float(b_res.get("stun", 0.0)))
	if s.has("less"):
		var cap := float(s["less"]) * float(s.get("less_u", 1.0)) * 1.3      # × PvP 熟练封顶 1.3（不是觉醒步）
		if float(b_res.get("units", 0.0)) > cap:
			why.append("急闪了还吃 %.2f 单位（应 ≤ %.2f）" % [float(b_res.get("units", 0.0)), cap])
	return "；".join(why)

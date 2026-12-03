extends RefCounted
## 天罗银丝（tianluo_yinsi）的双开 PvP 实测剧本（2026-12-02，实现会话 B）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py tianluo_yinsi [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。对照的「怎么破」：_tasks/inherit/tianluo_yinsi/DESIGN.md 第三节 / 第十四节。
## b 默认浮在离地 3 米（空战）：天罗网罩在他那个高度（PvP 实测后改的）；绊丝是地上的（离地 1 米），空战里浮着的人踩不到，这里不测。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# 3C：荡丝 —— 远端看得到挂点的丝（FX_SWING）、荡丝中第 17 位、荡的姿势
	{"name": "swing", "do": "fn", "fn": "a_swing", "dist": 10.0, "expect": "any", "fx": [6], "form": true, "pose": "ty33_", "wait": 1.8},
	# E 银丝射：一扇三根、50 米/秒；护体挡；出手那一刻就横移 = 出扇
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.22, "lo": 0.5, "hi": 2.6, "fx": [2]},
	# 护体：丝是飞来的东西，他那边单手打走（air_melee._swat，不掉血、不出 air_guard 事件）→ 判「没掉血」+ b_check 看打走 / 挡 / 瞬身次数；a_check 看这边没记层
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 9.0, "b": "guard", "expect": "miss", "u": 0.22},
	# 闪现挣掉一层缠：先挨一根（1 层），0.5 秒后闪现 —— a 那边记一次「挣掉」（放在 e_move 前：他横移 25 米后木偶还没归位就开拍会射空）
	{"name": "e_shake", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.5, "expect": "hit", "u": 0.22, "lo": 0.5, "hi": 2.6, "wait": 1.6},
	{"name": "e_move", "do": "skill", "slot": 0, "dist": 9.0, "b": "move", "b_at": 0.0, "expect": "any"},
	# Z 牵丝：钉住 → 拽自己过去 0.35 秒 → 一脚；钉住后闪开 2.4 米 = 踹空
	{"name": "z", "do": "skill", "slot": 1, "dist": 9.0, "expect": "hit", "u": 0.65, "stun": 0.25, "fx": [5], "pre_wait": 0.8},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 9.0, "b": "blink", "b_at": 0.2, "expect": "miss", "fx": [5]},
	# Z 对定身的人：反过来拽到身前（先缠两层定身）
	{"name": "z_pull", "do": "seq", "seq": [["fn", "a_root"], ["wait", 0.15], ["skill", 1]], "dist": 9.0, "expect": "hit", "u": 0.67, "lo": 0.5, "hi": 1.6,
		"pull": true, "pull_m": 2.0, "wait": 2.0},
	# Q 天罗网：0.4 秒后罩下（他在空中就罩在他那个高度）：0.35 + 两层 = 定身；落点圈里闪出去 = 空
	{"name": "q", "do": "skill", "slot": 2, "dist": 8.0, "expect": "hit", "u": 0.37, "lo": 0.5, "hi": 1.6, "stun": 0.4, "fx": [3, 4], "wait": 2.4},
	{"name": "q_blink", "do": "skill", "slot": 2, "dist": 8.0, "b": "blink", "b_at": 0.25, "expect": "miss", "fx": [3], "wait": 2.4},
	# R 收网（串联）：E 一层 → Q 两层定身 → R 按层数收（0.45 + 0.15 × 2）
	{"name": "r_combo", "do": "seq", "seq": [["skill", 0], ["wait", 0.5], ["skill", 2], ["wait", 0.9], ["skill", 3]], "dist": 8.0,
		"expect": "hit", "u": 1.34, "lo": 0.4, "hi": 1.4, "fx": [2, 3, 5], "wait": 2.6},
	# 没被缠就不受影响：干放 R
	{"name": "r_dry", "do": "skill", "slot": 3, "dist": 8.0, "expect": "miss", "pre_wait": 4.2},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 0.18, "lo": 0.5, "hi": 3.6, "fx": [2]},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.1, "lo": 0.4, "hi": 1.5, "wait": 2.4},
	# 天罗地网：9 米半球网扣下（落下 0.3）；网里往外跑撞网边 = 弹回去 + 两层
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 5.0, "b": "move", "b_at": 1.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 2.6, "fx": [3], "wait": 3.0},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 8.0, "expect": "hit", "u": 1.82, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [7]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放（定身之后 2 秒免疫，看会不会连锁）
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _sleep(ctx: Dictionary, sec: float) -> void:
	var hub: Node = ctx.get("hub")
	if hub != null and is_instance_valid(hub):
		await hub.get_tree().create_timer(sec).timeout


## 每一步开拍前：场上的丝 / 网收掉、缠清零、荡丝回满
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("ty_refill"):
		k.call("ty_refill")


## 荡丝：射丝挂上 → 荡 0.75 秒 → 再按跳松手甩出去
static func a_swing(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k):
		return
	k.call("jump_press")
	await _sleep(ctx, 0.75)
	if is_instance_valid(k) and bool(k.call("swinging")):
		k.call("jump_press")


## 直接给他缠两层（= 定身，走真的命中包）
static func a_root(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var pup: Variant = ctx.get("pup")
	if k != null and is_instance_valid(k) and pup != null and is_instance_valid(pup):
		k.call("ty_tangle", pup, 2)


## a 这边多判：e_shake 要记到一次「闪现挣掉一层」；e_guard 挡下的丝不许再记层
static func a_check(_ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var st: Dictionary = ar.get("kit_stat", {})      # 这一步的增量（框架按步算好）
	match str(s.get("name", "")):
		"e_shake":
			var n := int(st.get("escape", 0))
			return "" if n >= 1 else "闪现没挣掉缠（escape=%d）" % n
		"e_guard":
			var t := int(st.get("tangle", 0))
			return "" if t == 0 else "护体挡下的丝还缠了 %d 层（挡掉 %d）" % [t, int(st.get("tg_blocked", 0))]
	return ""


## b 这边多判：e_guard 要真的挡了（打走 / 护体挡 / 瞬身至少一次）。打走的次数 air_melee 只记在 _swat_n 上，每步结束记一下底数
static func b_check(ctx: Dictionary, s: Dictionary, br: Dictionary) -> String:
	var p: Variant = ctx.get("p")
	var air: Variant = (p as Object).get("air") if p is Object and is_instance_valid(p) else null
	var sw := int((air as Object).get("_swat_n")) if air is Object else 0
	var sw0 := int(ctx.get("_ty_swat0", sw))
	ctx["_ty_swat0"] = sw
	if str(s.get("name", "")) != "e_guard":
		return ""
	var ev: Dictionary = br.get("ev", {})
	var n := (sw - sw0) + int(ev.get("air_guard", 0)) + int(ev.get("air_vanish", 0))
	return "" if n >= 1 else "护体没挡下（打走 %d 挡 %d 瞬身 %d）" % [sw - sw0, int(ev.get("air_guard", 0)), int(ev.get("air_vanish", 0))]

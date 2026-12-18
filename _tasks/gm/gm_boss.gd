extends VBoxContainer
## GM「Boss」页（2026-12-18 用户：「boss 相关的 gm 指令，可以控制 boss 死亡，什么时候出现，第几阶段」）。
## 管这张图上所有 boss_kit 导演（scripts/boss_kit/bk_director.gd 的子类：涩谷 CityBoss、东京铁塔 TtBoss、金门大桥 SfBoss …，都挂在关卡下）：
##   · 出现：立刻开打 / 走预警 N 秒后降临（导演下的 bk_event）/ 自动出现开关 / 不看距离开打 / 退场后再来的间隔 / 传送到战场；
##   · 阶段：直接跳到第几阶（往后跳走 Boss 自己的转阶段演出，往回是直接改）；血量按比例设（不越过当前阶段的锁血线）；
##   · 死亡：「击杀」走 Boss 正常的倒下 → 导演 _on_won（掉落 / 遗藏照常结算），「撤走」走退场（不结算）。
## 另有「巢穴首领」一节（raid_manager._bosses：涩谷潮汐 / 疾风、金门守望 / 巨像、东京公牛 / 守卫、野外精英）：召唤 / 击杀 / 传送过去。
## 只在本机是 Boss 权威（单机，或房间里只有自己）时能点：镜像 Boss 的血 / 阶段 / 死都听权威的。故意不写 class_name。

const P := preload("res://_tasks/gm/gm_pages.gd")
const BkDir := preload("res://scripts/boss_kit/bk_director.gd")

const NAMES := {"CityBoss": "涩谷 · 晶渊巨像", "TtBoss": "东京铁塔 · 烛阴", "SfBoss": "金门大桥 · 渊瞳"}
const D_TXT := ["等待出现", "登场演出", "战斗中", "已击败", "已结束"]
const E_TXT := ["等下一次掷骰", "预警中", "已降临", "冷却中"]

var panel: Node
var host: Node
var level: Node
var dirs: Array[Node] = []
var cur: Node = null
var _pick := {}
var _info: Label
var _auto: CheckButton
var _far: CheckButton
var _phase_row: HFlowContainer
var _phase_sig := ""
var _wake_r0 := {}          # 导演 → [原来的 wake_r, flee_r]（「不看距离」关掉时还原）


static func find_dirs(lv: Node) -> Array[Node]:
	var out: Array[Node] = []
	if lv == null:
		return out
	for c: Node in lv.get_children():
		if c is BkDir:
			out.append(c)
	return out


static func lairs(lv: Node) -> Array:
	if lv == null or not ("raid" in lv):
		return []
	var rd: Variant = lv.get("raid")
	if rd == null or not is_instance_valid(rd) or not ("_bosses" in (rd as Object)):
		return []
	return (rd as Node).get("_bosses")


static func can(_h: Node, lv: Node) -> bool:
	return not find_dirs(lv).is_empty() or not lairs(lv).is_empty()


func setup(p: Node) -> void:
	panel = p
	host = p.get("_host")
	level = p.get("_level")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dirs = find_dirs(level)
	cur = dirs[0] if not dirs.is_empty() else null
	if cur == null:
		_build_lairs()
		return
	if dirs.size() > 1:
		P.note(self, "这张图上的 Boss")
		var r0 := P.row(self)
		for d: Node in dirs:
			_pick[d] = P.btn(r0, str(NAMES.get(str(d.name), str(d.name))), func() -> void:
				cur = d
				sync())
	_info = P.note(self, "")
	P.note(self, "什么时候出现（房间里有别人时不能用）")
	var r1 := P.row(self)
	P.btn(r1, "立刻开打", appear_now)
	P.btn(r1, "10 秒预警后降临", warn.bind(10.0))
	P.btn(r1, "60 秒预警后降临", warn.bind(60.0))
	P.btn(r1, "传送到 Boss 战场", go_arena)
	_auto = P.check(self, "自动出现（随机降临 / 人到场中就开打）", true, func(on: bool) -> void:
		if is_instance_valid(cur):
			cur.set("auto", on))
	_far = P.check(self, "不看距离：在哪都能开打", false, func(on: bool) -> void: set_far(on))
	P.note(self, "倒下 / 跑远退场后多久再来")
	var r2 := P.row(self)
	for s: float in [3.0, 8.0, 30.0, 120.0]:
		P.btn(r2, "%d 秒" % int(s), func() -> void:
			if is_instance_valid(cur):
				cur.set("retry", s))
	P.note(self, "阶段（往后跳放转阶段演出；往回直接改）")
	_phase_row = P.row(self)
	P.note(self, "血量（不越过当前阶段的锁血线）")
	var r3 := P.row(self)
	for k: float in [1.0, 0.5, 0.1, 0.0]:
		P.btn(r3, "1 点血" if k == 0.0 else "%d%%" % int(k * 100.0), set_hp.bind(k))
	P.note(self, "死亡")
	var r4 := P.row(self)
	P.btn(r4, "击杀（正常结算掉落）", kill)
	P.btn(r4, "撤走（不结算）", retreat)
	_build_lairs()
	sync()
	set_process(true)


# ---------------------------------------------------------------- 巢穴首领（raid_manager）

var _lair_l: Label


func _build_lairs() -> void:
	var list := lairs(level)
	if list.is_empty():
		return
	P.note(self, "巢穴首领 / 野外精英（打死照常爆遗藏；房间里有别人时不能用）")
	_lair_l = P.note(self, "")
	for b: Dictionary in list:
		var r := P.row(self)
		P.btn(r, "召唤 %s" % str(b.get("name", "?")), lair_spawn.bind(b))
		P.btn(r, "击杀", lair_kill.bind(b))
		P.btn(r, "过去", lair_go.bind(b))
	_lair_text()
	set_process(true)


func _lair_text() -> void:
	if _lair_l == null:
		return
	var rd: Node = level.get("raid")
	var parts: Array[String] = []
	for b: Dictionary in lairs(level):
		var st := int(b.get("state", 0))
		var t := ["未出现", "在场", "已击败"][clampi(st, 0, 2)] as String
		if st == 2 and rd != null:
			t += "（%d 秒后重生）" % maxi(int(float(b.get("back", 0.0)) - float(rd.call("world_t"))), 0)
		parts.append("%s：%s" % [str(b.get("name", "?")), t])
	var txt := "\n".join(parts)
	if _lair_l.text != txt:
		_lair_l.text = txt


func lair_spawn(b: Dictionary) -> void:
	var rd: Node = level.get("raid")
	if not P.alone(host) or rd == null or int(b.get("state", 0)) == 1:
		return
	rd.call("_xb_go", b, "GM")


func lair_kill(b: Dictionary) -> void:
	if not P.alone(host):
		return
	for k: String in ["node", "node2"]:
		var m: Variant = b.get(k)
		if m == null or not is_instance_valid(m) or not bool((m as Node).call("is_alive")):
			continue
		var mob := m as Node
		mob.set_meta("my_hit", true)      # 算本机打的：遗藏照常爆
		mob.set("hp", 1.0)
		mob.call("_take_raw", 1.0e9, Vector3.FORWARD, true, "me", false)


func lair_go(b: Dictionary) -> void:
	if not P.alone(host):
		return
	var m: Variant = b.get("node")
	var c: Vector3 = (m as Node3D).global_position if m != null and is_instance_valid(m) else b.get("pos", Vector3.ZERO)
	var pl := host.get("player") as Node3D
	var v: Variant = host.get("_veh")
	if is_instance_valid(v) and bool((v as Node).get("driving")):
		panel.call("close_panel")
		(v as Node).call("leave", true)
	var p := c + Vector3(0.0, 0.0, 25.0)
	var y := float(level.call("ground", p.x, p.z)) if level.has_method("ground") else c.y
	pl.global_position = Vector3(p.x, y + 1.0, p.z)
	pl.set("velocity", Vector3.ZERO)


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		if cur != null:
			_refresh_info()
		_lair_text()


func boss() -> Node:
	if not is_instance_valid(cur):
		return null
	var b: Variant = cur.get("boss")
	return b as Node if b != null and is_instance_valid(b) else null


## 本机是不是这只 Boss 的权威（镜像的血 / 阶段 / 死都听别人的）
func _authority() -> bool:
	if not P.alone(host) or not is_instance_valid(cur):
		return false
	var bn: Variant = cur.get("bn")
	return bn == null or not is_instance_valid(bn) or not bool((bn as Node).call("mirror"))


func _event() -> Node:
	if not is_instance_valid(cur):
		return null
	for c: Node in cur.get_children():
		if c.has_method("allows") and c.has_method("trigger"):
			return c
	return null


## 上一场打赢后导演停在 WON / OUT：收掉倒下的 Boss、放回 WAIT（同 bk_event._clear_old）
func _reset_won() -> void:
	var ds := int(cur.get("state"))
	if ds != BkDir.D.WON and ds != BkDir.D.OUT:
		return
	var ev := _event()
	if ev != null:
		ev.call("_clear_old")
		return
	var b := boss()
	if b != null:
		b.queue_free()
	cur.set("boss", null)
	cur.set("state", BkDir.D.WAIT)
	if cur.has_method("event_clear"):
		cur.call("event_clear")


func appear_now() -> void:
	if not _authority():
		return
	var ds := int(cur.get("state"))
	if ds == BkDir.D.INTRO or ds == BkDir.D.FIGHT:
		return
	_reset_won()
	var ev := _event()
	if ev != null and not bool(ev.call("allows")):
		ev.call("_begin_open")      # 开窗口：打完 / 退场后窗口内还会照常再来
	cur.call("start")
	panel.call("close_panel")
	sync()


func warn(sec: float) -> void:
	if not _authority():
		return
	var ev := _event()
	if ev == null:
		# 没有随机降临的 Boss：把「进图多久开打」改成 sec 秒后
		_reset_won()
		cur.set("auto", true)
		cur.set("_st", float(cur.get("wake_delay")) - sec)
	else:
		_reset_won()
		ev.call("trigger", sec)
	sync()


func go_arena() -> void:
	if not P.alone(host) or not is_instance_valid(cur):
		return
	var c: Vector3 = cur.get("center")
	var b := boss()
	if b != null:
		c = b.global_position
	var pl := host.get("player") as Node3D
	var v: Variant = host.get("_veh")
	if is_instance_valid(v) and bool((v as Node).get("driving")):
		panel.call("close_panel")
		(v as Node).call("leave", true)
	var p := c + Vector3(0.0, 0.0, 70.0)
	var y := float(level.call("ground", p.x, p.z)) if level.has_method("ground") else c.y
	# 金门大桥的战场在桥面上：地面高度取到海面，按战场中心的高度兜底
	y = maxf(y, (cur.get("center") as Vector3).y)
	pl.global_position = Vector3(p.x, y + 1.0, p.z)
	pl.set("velocity", Vector3.ZERO)


func set_far(on: bool) -> void:
	if not is_instance_valid(cur):
		return
	if on:
		if not _wake_r0.has(cur):
			_wake_r0[cur] = [float(cur.get("wake_r")), float(cur.get("flee_r"))]
			cur.set("wake_r", 1.0e7)
			cur.set("flee_r", 1.0e7)      # 不然开打后人离得远立刻算脱战
	elif _wake_r0.has(cur):
		var r0: Array = _wake_r0[cur]
		cur.set("wake_r", float(r0[0]))
		cur.set("flee_r", float(r0[1]))
		_wake_r0.erase(cur)


func _fighting() -> Node:
	var b := boss()
	if b == null or not _authority() or not bool(b.call("alive")) or bool(b.get("puppet")):
		return null
	return b


func set_phase(to: int) -> void:
	var b := _fighting()
	if b == null:
		return
	var ph := int(b.get("phase"))
	var at: Array = b.get("phase_at")
	var mx := float(b.get("max_hp"))
	if to > ph:
		b.set("hp", minf(float(b.get("hp")), float(at[to - 1]) * mx))
		b.call("_shift", to)
	elif to < ph:
		b.set("phase", to)
		b.set("hp", mx if to == 0 else float(at[to - 1]) * mx)
		b.emit_signal("phase_changed", to)
	sync()


func set_hp(k: float) -> void:
	var b := _fighting()
	if b == null:
		return
	var ph := int(b.get("phase"))
	var at: Array = b.get("phase_at")
	var mx := float(b.get("max_hp"))
	var floor_hp := float(at[ph]) * mx if ph < at.size() else 0.0
	var top := mx if ph == 0 else float(at[ph - 1]) * mx
	b.set("hp", clampf(k * mx, floor_hp + 1.0, maxf(top, floor_hp + 1.0)))


func kill() -> void:
	var b := _fighting()
	if b == null:
		return
	b.set("phase", (b.get("phase_at") as Array).size())
	b.set("my_dmg", maxf(float(b.get("my_dmg")), 1.0))      # 掉落要本机打过（participated）
	b.call("_die")
	sync()


func retreat() -> void:
	if not _authority() or boss() == null:
		return
	var ds := int(cur.get("state"))
	if ds == BkDir.D.INTRO or ds == BkDir.D.FIGHT:
		cur.call("_retreat", "debug")
	sync()


func sync() -> void:
	if not is_instance_valid(cur):
		return
	for d: Variant in _pick:
		P.mark(_pick[d], d == cur)
	_auto.set_pressed_no_signal(bool(cur.get("auto")))
	_far.set_pressed_no_signal(_wake_r0.has(cur))
	_refresh_info()


func _refresh_info() -> void:
	if not is_instance_valid(cur):
		_info.text = "Boss 不在了"
		return
	var ds := int(cur.get("state"))
	var t := "%s：%s" % [NAMES.get(str(cur.name), str(cur.name)), D_TXT[clampi(ds, 0, D_TXT.size() - 1)]]
	var ev := _event()
	if ev != null:
		var lf := float(ev.call("left"))
		t += "　降临：%s" % E_TXT[clampi(int(ev.get("phase")), 0, E_TXT.size() - 1)]
		if lf >= 0.0:
			t += " 还剩 %d 秒" % int(ceilf(lf))
	var b := boss()
	var names: Array = []
	if b != null:
		names = b.get("phase_names")
		t += "\n%s　%s　血 %d / %d（%d%%）" % [str(b.get("boss_name")), str(b.call("phase_title")), int(float(b.get("hp"))), int(float(b.get("max_hp"))),
				int(round(float(b.call("hp_ratio")) * 100.0))]
	if not _authority():
		t += "\n（联机中 / 本机不是 Boss 权威：只能看）"
	if _info.text != t:
		_info.text = t
	# 阶段按钮跟着当前 Boss 的阶段数搭（没开打时先不出）
	var sig := "%d|%d" % [names.size(), int(b.get("phase")) if b != null else -1]
	if sig == _phase_sig:
		return
	_phase_sig = sig
	for c: Node in _phase_row.get_children():
		c.queue_free()
	if names.is_empty():
		P.note(_phase_row, "开打后出现")
		return
	for i in names.size():
		P.mark(P.btn(_phase_row, "%d · %s" % [i + 1, str(names[i])], set_phase.bind(i)), i == int(b.get("phase")))

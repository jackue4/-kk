extends Node
## 通用暴击的自检（2026-12-14，scripts/crit.gd）：`-- --crit-test`。
## 一、模块本身：一定暴 / 一定不暴 / 取走就清 / 同帧同 key 只掷一次 / 自检里默认不掷 / 按率掷出来的频率对得上 / 身上装备的暴击属性读得到。
## 二、试剑台里真打：木人、刀客、陪练修士各挨两下（一下一定暴、一下一定不暴），看扣的血差不差一个暴击倍数、飘字带没带「暴击」签。
## 三、暴击的那一下截一张 _shots/preview/crit_hall.jpg。末行「总计 失败 N 项」。故意不写 class_name。

const Crit := preload("res://scripts/crit.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")
const Gear := preload("res://scripts/gear/gear.gd")

var m: Node
var arg := ""
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func say(s: String) -> void:
	print("[crit-test] ", s)


func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
	say("%s %s" % ["OK  " if c else "FAIL", what])


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _run() -> void:
	var cam0: Node = m.get("cam")
	if cam0 != null:
		cam0.set("capture_mouse", false)
	await wait(2.0)
	_unit()
	await m.call("_goto_test_hall")
	await wait(6.0)
	await _hall()
	say("总计 失败 %d 项" % fails)
	get_tree().quit(0 if fails == 0 else 1)


func _unit() -> void:
	var st: Array = Crit.stats()
	var rate: float = st[0]
	var mult: float = st[1]
	say("身上装备：暴击率 %.1f%% 暴击伤害 %.0f%%" % [rate * 100.0, mult * 100.0])
	ok(rate >= 0.05 - 1e-6 and mult >= 0.5 - 1e-6, "读得到暴击属性（至少是人人都有的 5% / 50%）")
	Crit._mode()
	ok(Crit.quiet, "带自检开关跑：默认不掷")
	ok(is_equal_approx(Crit.hit(100.0), 100.0) and not Crit.take(), "不掷时伤害原样、旗不置")
	Crit.quiet = false
	Crit.mode = 1
	var v := Crit.hit(100.0)
	ok(is_equal_approx(v, 100.0 * (1.0 + mult)), "一定暴：100 → %.1f" % v)
	ok(Crit.take() and not Crit.take(), "取走就清")
	Crit.mode = 0
	ok(is_equal_approx(Crit.hit(100.0), 100.0) and not Crit.take(), "一定不暴：100 → 100")
	# 同帧同 key：第一下暴了，后面改成一定不暴也还是沿用第一下的结果
	Crit.mode = 1
	Crit.hit(100.0, 77)
	Crit.mode = 0
	var v2 := Crit.hit(100.0, 77)
	ok(is_equal_approx(v2, 100.0 * (1.0 + mult)) and Crit.take(), "同帧同 key 只掷一次")
	ok(is_equal_approx(Crit.hit(100.0, 78), 100.0), "换一个 key 重新掷")
	# 按率掷
	Crit.mode = -1
	var n := 0
	for i in 4000:
		Gear.crit_flag = false
		if Crit.roll(0.3, 0.5) > 1.0:
			n += 1
	ok(absf(float(n) / 4000.0 - 0.3) < 0.035, "按 30%% 掷 4000 次：%.1f%%" % (float(n) / 40.0))
	Crit.take()
	ok(Crit.mine(null) and Crit.mine(m.get("player")), "本机主角 / 认不出来的出手方算主角")


## 一下一定暴、一下一定不暴：返回 [暴的那下扣的血, 不暴的那下扣的血, 多出来几个带签的飘字]
func _pair(n: Node, hit: Callable) -> Array:
	var c0 := DmgPop.n_crit
	Crit.mode = 1
	var h0 := float(n.get("hp"))
	hit.call()
	var d1 := h0 - float(n.get("hp"))
	Crit.mode = 0
	h0 = float(n.get("hp"))
	hit.call()
	var d2 := h0 - float(n.get("hp"))
	return [d1, d2, DmgPop.n_crit - c0]


func _check(name_: String, r: Array, mult: float) -> void:
	var d1: float = r[0]
	var d2: float = r[1]
	ok(d2 > 0.0 and absf(d1 / maxf(d2, 1e-6) - (1.0 + mult)) < 0.02 and int(r[2]) == 1,
			"%s：暴击扣 %.2f / 不暴扣 %.2f（倍数 %.2f，应 %.2f），带签的飘字 %d 个（应 1）" % [name_, d1, d2, d1 / maxf(d2, 1e-6), 1.0 + mult, int(r[2])])


func _hall() -> void:
	var mult: float = Crit.stats()[1]
	var player: Node3D = m.get("player")
	var tree := get_tree()
	var seen := {}
	var shot_at := Vector3.ZERO
	# 试剑台里现在只有陪练修士：木人 / 刀客自己摆（摆在主角前面，打完收走）
	var cam := get_viewport().get_camera_3d()
	var fwd := -cam.global_basis.z if cam != null else Vector3.FORWARD
	fwd.y = 0.0
	fwd = fwd.normalized()
	var dummy := EnemyDummy.new()
	dummy.max_hp = 100000.0
	dummy.hp = dummy.max_hp
	m.add_child(dummy)
	dummy.global_position = player.global_position + fwd * 5.0
	seen["dummy"] = true
	_check("木人", _pair(dummy, func() -> void: dummy.take_hit(500.0, fwd, Color.WHITE)), mult)
	var sw: Node3D = (load("res://scripts/swordsman.gd") as GDScript).new()
	sw.set("player", player)
	m.add_child(sw)
	sw.global_position = player.global_position + fwd * 5.0 + fwd.cross(Vector3.UP) * 4.0
	await wait(0.3)
	if is_instance_valid(sw) and float(sw.get("hp")) > 0.0:
		seen["sword"] = true
		var dmg2 := float(sw.get("hp")) * 0.05
		_check("刀客", _pair(sw, func() -> void: sw.call("_take_damage", {"dmg": dmg2, "pst": 0.0, "stop": 0.0})), mult)
	if is_instance_valid(sw):
		sw.queue_free()
	for n: Node in tree.get_nodes_in_group("air_foes"):
		if seen.has("foe") or float(n.get("hp")) <= 0.0 or n.get("armor") == null:
			continue
		seen["foe"] = true
		var dmg3 := float(n.get("hp")) * 0.03
		_check("陪练修士", _pair(n, func() -> void: n.call("_take", dmg3, Vector3.FORWARD, false)), mult)
	say("试剑台里打到的：%s" % str(seen.keys()))
	# 截一张：木人身上一下暴击
	Crit.mode = 1
	await wait(1.6)
	dummy.take_hit(7718.0 / (1.0 + mult) * dummy.max_hp / maxf(EnemyDummy.shown_dmg(dummy, dummy.max_hp), 1e-6), fwd, Color.WHITE)
	shot_at = dummy.aim_point()
	var t0 := Time.get_ticks_usec()
	while float(Time.get_ticks_usec() - t0) * 1e-6 < 0.32:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var cv := get_viewport().get_camera_3d()
	if cv != null and not cv.is_position_behind(shot_at):
		var sp := cv.unproject_position(shot_at)
		var r := Rect2i(int(sp.x) - 360, int(sp.y) - 300, 720, 420).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.size.x > 0 and r.size.y > 0:
			img = img.get_region(r)
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("res://_shots/preview/crit_hall.jpg", 0.88)
	say("截图 _shots/preview/crit_hall.jpg")
	Crit.mode = -1

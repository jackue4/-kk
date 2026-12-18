extends CanvasLayer
## boss_kit：Boss 战 HUD（2026-12-09 从涩谷 Boss 的 cb_hud.gd 抽出来；说明 _tasks/boss_kit/README.md）。只在 Boss 战里出现，打完 / 退场就收：
## · 顶部居中 Boss 血条（2026-12-17 负责人参考图重做，和底部状态条同款 slim_bar：胶囊、深色细描边、红 → 橙渐变、浅色掉血残影）：
##   条上方居中「Lv.N 名字」（白字墨描边，没有等级的大 Boss 只写名字）+ 名字右边几颗小圆点 = 弱点（碎了变空心）；
##   条上竖刻度 = 转阶段的血线（boss.phase_at）；下面缩进一根白色细条 = 这一阶段还剩多少（没有阶段的不显示）；
## · 大招时条下面一枚深色圆角胶囊：钟表图标 + 倒计时「00:07」+ 小签（boss.hud_info() 的 countdown / counter）；
## · 登场题名：屏幕正中的立体大字（vivid/boss_title.gd，2026-12-17 负责人给的参考图；Boss 一建出来就先备好网格）；
## · 色带大字（hud_kit_raid_nodes）：阶段名、破绽 / 空门 / 弱点碎裂、胜负 —— 字由 boss.hud_text(事件) 给。
## 对 Boss 的要求（接口）：boss_name / phase_at 两个属性（eng_tag 的英文小字 2026-12-17 起不显示了） + hp_ratio() / hud_info() / hud_text(ev, arg)（bk_boss.gd 都有默认实现）。
## 时间按真实时间走。故意不写 class_name：const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const HudPen := preload("res://scripts/vivid/hud_pen.gd")
const BAR_A := Color("e8323c")      # 血条左端红
const BAR_B := Color("ff8f2e")      # 右端橙
const BossTitle := preload("res://scripts/vivid/boss_title.gd")

var font: Font
var mobile := false
var boss: Node3D = null

var _c: Control
var _bar: Control
var _bar2: Control           # 本阶段剩余（白色细条）
var _lv := 0                 # Boss 等级（没有 = 0，只写名字）
var _banner: Control
var _phase_fx: Control
var _ev_fx: Control
var _res_fx: Control
var _on := false
var _alpha := 0.0
var _fill := 0.0
var _hit_t := 0.0
var _ult := false
# PF-52e：重画签名直接存原始量（原来每帧拼一次 "%.2f|%.2f|%d|%d|%s|…" 再比较字符串）。
# 两个小数按 0.01 取整比较，和原来 %.2f 的粒度一样；_sig_ok = false 时下一帧必重画
var _sig_ok := false
var _sig_alpha := 0
var _sig_hit := 0
var _sig_vs := Vector2i.ZERO
var _sig_ult := false
var _sig_alive := false
var _sig_phase := 0
var _sig_pips := 0
var _sig_cd := 0
var _sig_counter: Variant = null
var _pct := -1               # 条右边百分比上次写进去的整数（没变就不再格式化字符串）
var _intro_done := false
var _primed := false         # 登场题名的网格备过了
var _name := ""
var _col := Color(1.0, 0.24, 0.66)
var _notches: Array[float] = []
var _texts := {}             # 退场后还要播的字（boss 已经删了）：attach 时先存一份


func _ready() -> void:
	layer = 11
	add_to_group("boss_top_bar")      # raid_hud.title：地名提示排到血条下面
	_bar = SlimBar.new()
	_bar.set("col", BAR_A)
	_bar.set("col2", BAR_B)
	_bar.set("tips", false)
	_bar.set("lag_col", Color(1.0, 0.93, 0.86, 0.9))
	_bar.visible = false
	add_child(_bar)
	_bar2 = SlimBar.new()
	_bar2.set("col", Color(0.93, 0.94, 0.96))
	_bar2.set("tips", false)
	_bar2.set("gloss", false)
	_bar2.set("edge_tick", false)
	_bar2.set("lag_col", Color(1, 1, 1, 0.35))
	_bar2.visible = false
	add_child(_bar2)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	_c.visible = false
	add_child(_c)
	_banner = BossTitle.new()
	if mobile:
		_banner.set("size_k", BossTitle.TOUCH_K)
	add_child(_banner)
	_phase_fx = HKN.BandTitle.new()
	_phase_fx.set("y_frac", 0.27)
	_phase_fx.set("fs_base", 54.0)
	_phase_fx.set("hold", 1.5)
	_phase_fx.set("eng", "PHASE")
	add_child(_phase_fx)
	_ev_fx = HKN.BandTitle.new()
	_ev_fx.set("y_frac", 0.36)
	_ev_fx.set("fs_base", 50.0)
	_ev_fx.set("hold", 1.1)
	_ev_fx.set("eng", "CHANCE")
	add_child(_ev_fx)
	_res_fx = HKN.BandTitle.new()
	_res_fx.set("y_frac", 0.42)
	_res_fx.set("fs_base", 76.0)
	_res_fx.set("hold", 3.0)
	add_child(_res_fx)


# ---------- 导演调 ----------

func attach(b: Node3D) -> void:
	boss = b
	_on = true
	_fill = 0.0
	_intro_done = false
	_ult = false
	_bar.call("snap", 0.0)
	_name = str(b.get("boss_name"))
	_lv = _boss_lv(b)
	_col = b.get("col_main")
	_notches.clear()
	for v: float in b.get("phase_at"):
		_notches.append(v)
	_texts.clear()
	for ev: String in ["won", "lost", "flee"]:
		_texts[ev] = b.call("hud_text", ev, null)


func detach(why: String) -> void:
	_on = false
	_ult = false
	boss = null
	if why == "flee":
		_say(_res_fx, _texts.get("flee", []) as Array)


func intro() -> void:
	_intro_done = true
	var t := _ask("intro", null)
	if t.size() >= 4:
		_banner.call("show_realm", str(t[0]), t[1], str(t[2]), str(t[3]))


func phase(p: int) -> void:
	_say(_phase_fx, _ask("phase", p))


func part(nm: String) -> void:
	_say(_ev_fx, _ask("part", nm))


func ult(on: bool) -> void:
	_ult = on
	if on:
		_say(_ev_fx, _ask("ult", null))


func downed(sec: float) -> void:
	if sec < 0.0:
		_say(_ev_fx, _ask("gap", null))
	elif not bool(_ev_fx.call("busy")):
		_say(_ev_fx, _ask("down", null))


func player_hit() -> void:
	_hit_t = 1.0


func result(won: bool) -> void:
	var t: Array = _ask("won" if won else "lost", null)
	if t.is_empty():
		t = _texts.get("won" if won else "lost", []) as Array
	_say(_res_fx, t)
	_on = false


func _ask(ev: String, arg: Variant) -> Array:
	if boss == null or not is_instance_valid(boss):
		return []
	return boss.call("hud_text", ev, arg) as Array


func _say(n: Control, t: Array) -> void:
	if t.size() >= 4:
		n.call("play", str(t[0]), t[1], str(t[2]), str(t[3]))


## 顶部血条的下沿（没显示 = -1；有阶段细条时算到它）
func bar_bottom() -> float:
	if not (_on and _bar.visible):
		return -1.0
	return (_bar2.position.y + _bar2.size.y) if _bar2.visible else (_bar.position.y + _bar.size.y)


## Boss 的等级：自己有 lv 就用；野外精英 / 巢穴首领（rk_elite_bar 的 Proxy）取它挂的那只怪的；大 Boss 没有 = 0
static func _boss_lv(b: Node) -> int:
	var v: Variant = b.get("lv")
	if v is int or v is float:
		return int(v)
	var m: Variant = b.get("mob")
	if m is Node and is_instance_valid(m):
		var mv: Variant = (m as Node).get("lv")
		if mv is int or mv is float:
			return int(mv)
	return 0


## 这一阶段还剩多少（0..1）：在两道阶段血线之间按比例；没有阶段 = -1
func _phase_k(k_hp: float) -> float:
	if _notches.is_empty():
		return -1.0
	var hi := 1.0
	var lo := 0.0
	for t: float in _notches:
		if t >= k_hp and t < hi:
			hi = t
		if t < k_hp and t > lo:
			lo = t
	return clampf((k_hp - lo) / maxf(hi - lo, 0.001), 0.0, 1.0)


# ---------- 每帧 ----------

func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_alpha = move_toward(_alpha, 1.0 if _on else 0.0, dt * (2.5 if _on else 1.4))
	_hit_t = maxf(_hit_t - dt * 3.0, 0.0)
	var vis := _alpha > 0.001
	_c.visible = vis
	_bar.visible = vis
	_bar2.visible = vis and not _notches.is_empty()
	if not _primed:      # 有的导演 attach 和 intro 同一刻才调：看到它建出 Boss 就先备题名，起字那一帧不卡
		var b: Variant = boss if boss != null else get_parent().get("boss")
		if b != null and is_instance_valid(b):
			_primed = true
			_banner.call("prepare", str((b as Node).get("boss_name")))
	if not vis:
		return
	var alive := boss != null and is_instance_valid(boss)
	var k_hp := float(boss.call("hp_ratio")) if alive else 0.0
	_fill = move_toward(_fill, 1.0 if _intro_done else 0.0, dt / 1.3)
	var vs := _c.size
	var k := vs.y / 900.0
	var w := minf(660.0 * k, vs.x * 0.48)
	var h := maxf(roundf(10.0 * k), 7.0)
	_bar.size = Vector2(w, h)
	_bar.position = Vector2(roundf((vs.x - w) * 0.5), roundf(104.0 * k))
	_bar.modulate.a = _alpha
	_bar.call("set_value", k_hp * _fill)
	if _bar.get("notches") != _notches:
		_bar.set("notches", _notches.duplicate())
	_bar.set("pulse", 1.0 if k_hp < 0.2 and _fill >= 1.0 else 0.0)
	if _bar2.visible:
		var w2 := roundf(w * 0.9)
		_bar2.size = Vector2(w2, maxf(roundf(5.0 * k), 4.0))
		_bar2.position = Vector2(roundf((vs.x - w2) * 0.5), _bar.position.y + h + roundf(9.0 * k))
		_bar2.modulate.a = _alpha
		_bar2.call("set_value", maxf(_phase_k(k_hp), 0.0) * _fill, false)
	# PF-52e：比较原始量，不再每帧拼签名串；任一项变了就重画，时机和原来一致
	var a100 := roundi(_alpha * 100.0)
	var h100 := roundi(_hit_t * 100.0)
	var vsi := Vector2i(int(vs.x), int(vs.y))
	var dirty := not _sig_ok or a100 != _sig_alpha or h100 != _sig_hit or vsi != _sig_vs or _ult != _sig_ult or alive != _sig_alive
	_sig_ok = true
	_sig_alpha = a100
	_sig_hit = h100
	_sig_vs = vsi
	_sig_ult = _ult
	_sig_alive = alive
	if alive:
		var hi: Dictionary = boss.call("hud_info")
		var ph := int(hi["phase"])
		var pl := int(hi["pips_left"])
		var cd := int(ceil(float(hi["countdown"])))
		var ctr: Variant = hi["counter"]
		if ph != _sig_phase or pl != _sig_pips or cd != _sig_cd or typeof(ctr) != typeof(_sig_counter) or ctr != _sig_counter:
			dirty = true
		_sig_phase = ph
		_sig_pips = pl
		_sig_cd = cd
		_sig_counter = ctr
	if dirty:
		_c.queue_redraw()


func _draw() -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var vs := _c.size
	var k := vs.y / 900.0
	var r := Rect2(_bar.position, _bar.size)
	var pen := HudPen.Pen.new()
	var f := VK.title()
	# 「Lv.N 名字」：条上方居中，白字墨描边（得意黑本身是斜体）
	var fs := maxi(int(27.0 * k), 19)
	var nm := ("Lv.%d  %s" % [_lv, _name]) if _lv > 0 else _name
	var ny := r.position.y - float(fs) * 0.62 - 6.0 * k
	var nw := pen.text(SlimBar.name_font(), nm, vs.x * 0.5, ny, fs, Color(1, 1, 1, a), 1, maxi(int(6.0 * k), 4), Color(VK.INK, a))
	var alive := boss != null and is_instance_valid(boss)
	var hi: Dictionary = boss.call("hud_info") if alive else {}
	if alive:
		# 弱点：名字右边几颗小圆点（还在的 = 实心本色，碎了 = 空心）
		var left := int(hi["pips_left"])
		var pr := 5.0 * k
		for i in int(hi["pips"]):
			var c := Vector2(vs.x * 0.5 + nw * 0.5 + 16.0 * k + float(i) * 15.0 * k, ny)
			pen.circle(c, pr + 1.8, Color(SlimBar.EDGE, a))
			pen.circle(c, pr, Color(_col.lightened(0.25), a) if i < left else Color(0.1, 0.1, 0.14, 0.7 * a))
			if i >= left:
				pen.band(c, pr - 1.4, pr, 0.0, TAU, Color(1, 1, 1, 0.6 * a))
	# 大招：深色圆角胶囊 + 钟表图标 + 倒计时 + 小签
	if _ult and alive and float(hi["countdown"]) >= 0.0:
		var left_s := maxi(int(ceil(maxf(float(hi["countdown"]), 0.0))), 0)
		var hot := left_s < 5
		var ph := 38.0 * k
		var pw := 178.0 * k
		var top := bar_bottom() + 18.0 * k
		var pill := Rect2(vs.x * 0.5 - pw * 0.5, top, pw, ph)
		pen.poly(SlimBar.capsule(pill.grow(1.5)), Color(1, 1, 1, 0.14 * a))
		pen.poly(SlimBar.capsule(pill), Color(0.07, 0.075, 0.11, 0.72 * a))
		var cc := Vector2(pill.position.x + ph * 0.95, pill.get_center().y)
		var cr := ph * 0.26
		var ic := Color(VK.YELLOW if hot else Color.WHITE, a)
		pen.band(cc, cr - 1.8 * k, cr, 0.0, TAU, ic)
		pen.draw_line(cc, cc + Vector2(0.0, -cr * 0.62), ic, 1.8 * k)
		pen.draw_line(cc, cc + Vector2(cr * 0.5, 0.0), ic, 1.8 * k)
		for j in 3:      # 钟表左边三道速度线
			var yy := cc.y + (float(j) - 1.0) * cr * 0.55
			var ll := cr * (0.9 - 0.25 * absf(float(j) - 1.0))
			pen.draw_line(Vector2(cc.x - cr - 4.0 * k - ll, yy), Vector2(cc.x - cr - 4.0 * k, yy), ic, 1.6 * k)
		pen.text(f, "%02d:%02d" % [left_s / 60, left_s % 60], pill.position.x + pw * 0.6, pill.get_center().y, maxi(int(26.0 * k), 18),
				ic, 1, maxi(int(4.0 * k), 3), Color(VK.INK, a))
		var lab := str(hi["counter"])
		if lab != "":
			pen.text(f, lab, pill.end.x + 12.0 * k, pill.get_center().y, maxi(int(18.0 * k), 14), Color(VK.PINK.lightened(0.3), a), 0, 4, Color(VK.INK, a))
	pen.flush(_c)

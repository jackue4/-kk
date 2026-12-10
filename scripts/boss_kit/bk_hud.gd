extends CanvasLayer
## boss_kit：Boss 战 HUD（2026-12-09 从涩谷 Boss 的 cb_hud.gd 抽出来；说明 _tasks/boss_kit/README.md）。只在 Boss 战里出现，打完 / 退场就收：
## · 顶部居中 Boss 血条（vk_bar：斜切、粉色、白色掉血残影、黄绿前沿、10 格）+ 上面一枚黑底名签 + 阶段小签 + 弱点记号（碎了变空心）；
##   条上黄绿斜杠 = 转阶段的血线（boss.phase_at）。局内暗底、晴空漫画；
## · 大招时条下面一颗大倒计时数字 + 小签（boss.hud_info() 的 countdown / counter）；
## · 色带大字（hud_kit_raid_nodes）：登场题名、阶段名、破绽 / 空门 / 弱点碎裂、胜负 —— 字由 boss.hud_text(事件) 给。
## 对 Boss 的要求（接口）：boss_name / eng_tag / phase_at 三个属性 + hp_ratio() / hud_info() / hud_text(ev, arg)（bk_boss.gd 都有默认实现）。
## 时间按真实时间走。故意不写 class_name：const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")

var font: Font
var mobile := false
var boss: Node3D = null

var _c: Control
var _bar: Control
var _banner: Control
var _phase_fx: Control
var _ev_fx: Control
var _res_fx: Control
var _on := false
var _alpha := 0.0
var _fill := 0.0
var _hit_t := 0.0
var _ult := false
var _sig := ""
var _intro_done := false
var _name := ""
var _col := Color(1.0, 0.24, 0.66)
var _notches: Array[float] = []
var _texts := {}             # 退场后还要播的字（boss 已经删了）：attach 时先存一份


func _ready() -> void:
	layer = 11
	_bar = VKBar.new()
	_bar.set("col", VK.PINK)
	_bar.set("segs", 10)
	_bar.visible = false
	add_child(_bar)
	_c = Control.new()
	_c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c.draw.connect(_draw)
	_c.visible = false
	add_child(_c)
	_banner = HKN.AreaTitle.new()
	_banner.set("eng", "BOSS")
	_banner.set("y_frac", 0.34)
	_banner.set("hold", 2.2)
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
	_col = b.get("col_main")
	_notches.clear()
	for v: float in b.get("phase_at"):
		_notches.append(v)
	_banner.set("eng", str(b.get("eng_tag")))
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


# ---------- 每帧 ----------

func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_alpha = move_toward(_alpha, 1.0 if _on else 0.0, dt * (2.5 if _on else 1.4))
	_hit_t = maxf(_hit_t - dt * 3.0, 0.0)
	var vis := _alpha > 0.001
	_c.visible = vis
	_bar.visible = vis
	if not vis:
		return
	var alive := boss != null and is_instance_valid(boss)
	var k_hp := float(boss.call("hp_ratio")) if alive else 0.0
	_fill = move_toward(_fill, 1.0 if _intro_done else 0.0, dt / 1.3)
	var vs := _c.size
	var k := vs.y / 900.0
	var w := minf(640.0 * k, vs.x * 0.46)
	var h := maxf(22.0 * k, 16.0)
	_bar.size = Vector2(w, h)
	_bar.position = Vector2(roundf((vs.x - w) * 0.5), roundf(118.0 * k))
	_bar.modulate.a = _alpha
	_bar.call("set_value", k_hp * _fill)
	_bar.set("text_r", "%d%%" % int(ceil(k_hp * 100.0)))
	_bar.set("pulse", 1.0 if k_hp < 0.2 and _fill >= 1.0 else 0.0)
	var sig := "%.2f|%.2f|%d|%d|%s" % [_alpha, _hit_t, int(vs.x), int(vs.y), _ult]
	if alive:
		var hi: Dictionary = boss.call("hud_info")
		sig += "|%d|%d|%d|%s" % [int(hi["phase"]), int(hi["pips_left"]), int(ceil(float(hi["countdown"]))), str(hi["counter"])]
	if sig != _sig:
		_sig = sig
		_c.queue_redraw()


func _draw() -> void:
	var a := _alpha
	if a <= 0.0:
		return
	var vs := _c.size
	var k := vs.y / 900.0
	var r := Rect2(_bar.position, _bar.size)
	var fs := maxi(int(24.0 * k), 18)
	var th := float(fs) + 14.0 * k
	var x := r.position.x + 6.0 * k
	var y := r.position.y - th - 8.0 * k
	x += HK.name_tag(_c, Vector2(x, y), _name, fs, th, VK.INK, VK.WHITE, a) + 8.0 * k
	var alive := boss != null and is_instance_valid(boss)
	var cfs := maxi(int(17.0 * k), 14)
	var ch := float(cfs) + 10.0 * k
	var cy := y + (th - ch) * 0.5
	var hi: Dictionary = boss.call("hud_info") if alive else {}
	if alive:
		var p := int(hi["phase"])
		var last := p >= _notches.size()
		x += HK.chip(_c, Vector2(x, cy), str(hi["phase_name"]), HK.vivid(Color(1.0, 0.55, 0.2) if last else _col), cfs, ch, a) + 10.0 * k
		# 弱点记号：菱形，碎了变空心
		var left := int(hi["pips_left"])
		for i in int(hi["pips"]):
			var c := Vector2(x + 9.0 * k + float(i) * 22.0 * k, y + th * 0.5)
			var rr := 8.0 * k
			var dia := PackedVector2Array([c + Vector2(0, -rr * 1.25), c + Vector2(rr, 0), c + Vector2(0, rr * 1.25), c + Vector2(-rr, 0)])
			VK.fill(_c, dia, Color(VK.INK, 0.8 * a))
			if i < left:
				VK.fill(_c, PackedVector2Array([c + Vector2(0, -rr), c + Vector2(rr * 0.75, 0), c + Vector2(0, rr), c + Vector2(-rr * 0.75, 0)]), Color(_col.lightened(0.2), a))
			VK.outline(_c, dia, Color(1, 1, 1, 0.85 * a), maxf(1.5 * k, 1.0))
	# 阶段血线：黄绿斜杠 + 墨边
	for t: float in _notches:
		var tx := r.position.x + r.size.x * t
		var tr := Rect2(Vector2(tx - 3.0 * k, r.position.y - 5.0 * k), Vector2(6.0 * k, r.size.y + 10.0 * k))
		var pts := VK.para(tr, 0.3)
		VK.fill(_c, pts, Color(VK.LIME, a))
		VK.outline(_c, pts, Color(VK.INK, a), maxf(1.5 * k, 1.0))
	# 挨打：条左边一道粉色闪
	if _hit_t > 0.0:
		var hr := Rect2(r.position + Vector2(-14.0 * k, 0.0), Vector2(8.0 * k, r.size.y))
		VK.fill(_c, VK.para(hr), Color(VK.PINK, _hit_t * a))
	# 大招：倒计时大数字 + 小签
	if _ult and alive and float(hi["countdown"]) >= 0.0:
		var left_s := maxf(float(hi["countdown"]), 0.0)
		var nfs := maxi(int(54.0 * k), 34)
		var ny := r.end.y + 40.0 * k
		var hot := left_s < 5.0
		VK.text(_c, VK.title(), "%d" % int(ceil(left_s)), vs.x * 0.5, ny, nfs, Color(VK.YELLOW if hot else VK.WHITE, a), 1, maxi(int(7.0 * k), 4), Color(VK.INK, a))
		var lab := str(hi["counter"])
		if lab != "":
			HK.chip(_c, Vector2(vs.x * 0.5 + float(nfs) * 0.7, ny - ch * 0.5), lab, VK.PINK, cfs, ch, a)

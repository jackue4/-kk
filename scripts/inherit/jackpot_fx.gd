extends Control
## 神阶「中大奖」（2026-11-27，用户：「抽到神阶卡后的视觉效果还是不够爽，没有那种小丑牌跟老虎机结合在一起的爽感，强化一下获得神阶卡的视觉表现，多加入一些动效」）。
## 单抽 / 十连共用；挂在启灵页 _root 里、演出层（reveal_fx）上面、按钮层下面（跟着页一起震）。只在神阶时用，天阶及以下不碰。
## 一套东西（都是 CPU 画、一个画布项 + 一个加色子项，手机档减量）：
##   （同日用户看过第一版：「不要周围的跑马灯，太low了，也不要爆出来的金币，其它都还好」——四边跑马灯、金钱 / 元宝雨都删了，别再加回来）
##   slam(c, text)    大毛笔字砸下来（「神品降世」）：大 → 回弹、落下那一下墨点溅开 + 震；后面一串小牌一张张弹出来（连击感）
##   run_edge(card)   卡框「一笔描金」：两道流光从卡底分头窜到顶上相撞、整圈金线亮一下，再顺两边淌回去（第三轮重做，原来是一圈光点绕着跑）
##   sweep(card)      一道彩虹金的流光从卡面斜着扫过（按卡的矩形裁）
##   jiggle(card)     小丑牌式的压扁 / 拉长 / 乱晃（卡自己的 _zoom 弹簧 + ext_tilt / rotation）
## 不要闪电 / 裂纹（记忆：卡片相关的演出别用 reveal_fx.crack）；不闪全屏黑白。
## 故意不写 class_name。

const UiStyle := preload("res://scripts/ui_style.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const GLOW_PATH := "res://assets/inherit/glow.png"
const SPARK_PATH := "res://assets/inherit/sparkle.png"
const GOLD := Color(1.0, 0.8, 0.32)
const GOLD_HI := Color(1.0, 0.95, 0.68)
const GOLD_DK := Color(0.62, 0.36, 0.06)
const INK := Color(0.035, 0.025, 0.05)

var shell
var lite := false
var fx_src: Node                       # reveal_fx：读它的 time_k（神阶翻开时的慢动作）
var on_shake: Callable                 # 砸字时震屏（页里给 _rv.shake）

static var _tx_disc: Texture2D        # 运行时烘的实心圆（墨点）：整批画成同一张图的矩形 → 合批（不用一个个多边形）

var _t := 0.0
var _add: Control
var _glow: Texture2D
var _spark: Texture2D
var _inks: Array = []                  # [pos, r, age, dur]
var _titles: Array = []                # {c, text, age, life, k}
var _chips: Array = []                 # {c, text, col, age, delay}
var _edges: Array = []                 # {card, age, dur, k}
var _sweeps: Array = []                # {card, age, dur}
var _snd_at := {}
var _out := 1.0                        # fade_out：大字 / 小牌 / 墨点整体的不透明度
var _out_tw: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
	_spark = load(SPARK_PATH) as Texture2D if ResourceLoader.exists(SPARK_PATH) else null
	_add = Control.new()
	_add.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_add.material = m
	_add.draw.connect(_draw_add)
	add_child(_add)
	if _tx_disc == null:
		_bake()
	resized.connect(func() -> void: _add.size = size)


func busy() -> bool:
	return not _titles.is_empty() or not _edges.is_empty() or not _sweeps.is_empty()


## 全收掉（回到台子 / 再来一次）
func clear() -> void:
	if _out_tw != null and _out_tw.is_valid():
		_out_tw.kill()
	_out = 1.0
	_inks.clear()
	_titles.clear()
	_chips.clear()
	_edges.clear()
	_sweeps.clear()
	queue_redraw()
	_add.queue_redraw()


## 大字 / 小牌 / 墨点一起淡掉（十连神阶飞回格子时：「神品降世」别还压在格子上）。卡框火星 / 流光跟着卡走，不动
func fade_out(dur := 0.3) -> void:
	if _titles.is_empty() and _chips.is_empty() and _inks.is_empty():
		return
	if _out_tw != null and _out_tw.is_valid():
		return
	_out_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_out_tw.tween_method(func(v: float) -> void: _out = v, _out, 0.0, dur)
	_out_tw.tween_callback(_drop_titles)


func fading() -> bool:
	return _out < 0.999


## 自检：大字还在不在（淡完 / 没砸过 = false）
func title_shown() -> bool:
	return not _titles.is_empty() and _out > 0.01


func _drop_titles() -> void:
	_titles.clear()
	_chips.clear()
	_inks.clear()
	_out = 1.0
	queue_redraw()
	_add.queue_redraw()


## 大字砸下来 + 墨点 + 后面一串小牌（chips = [[字, 颜色] …]，一张张弹出来）
func slam(c: Vector2, text: String, chips: Array, k := 1.0) -> void:
	if _out_tw != null and _out_tw.is_valid():
		_out_tw.kill()
		_drop_titles()
	_titles.append({"c": c, "text": text, "age": 0.0, "life": 1.7 + 0.2 * k, "k": k, "hit": false})
	for i in chips.size():
		_chips.append({"i": i, "n": chips.size(), "c": c + Vector2(0, 92.0), "text": str(chips[i][0]), "col": chips[i][1], "age": -0.36 - 0.17 * float(i), "life": 1.45 + 0.2 * k, "hit": false})


func run_edge(card: Control, dur := 2.2, k := 1.0) -> void:
	_edges.append({"card": card, "age": 0.0, "dur": dur, "k": k})


func sweep(card: Control, dur := 0.65, delay := 0.0) -> void:
	_sweeps.append({"card": card, "age": -delay, "dur": dur})


## 小丑牌式：压扁 → 拉长 → 回弹（卡的 _zoom 弹簧），同时快速乱晃几下
func jiggle(card: Control, k := 1.0) -> void:
	if not is_instance_valid(card):
		return
	var seq := [[Vector2(1.22, 0.8), 0.0], [Vector2(0.84, 1.2), 0.09], [Vector2(1.12, 0.9), 0.2], [Vector2(0.95, 1.06), 0.32]]
	for s: Array in seq:
		var z: Vector2 = Vector2.ONE + ((s[0] as Vector2) - Vector2.ONE) * k
		var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_interval(float(s[1]))
		tw.tween_callback(func() -> void:
			if is_instance_valid(card):
				card.set("_zoom", z)
				card.set("_zv", Vector2.ZERO))
	var tw2 := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw2.tween_method(func(u: float) -> void:
		if not is_instance_valid(card):
			return
		var a := pow(1.0 - u, 1.4) * 0.11 * k
		card.rotation = sin(u * TAU * 4.5) * a
		card.set("ext_tilt", Vector2(sin(u * TAU * 3.7 + 1.0) * a * 2.4, cos(u * TAU * 3.1) * a * 1.6)), 0.0, 1.0, 0.75)


func _sfx(nm: String, db := 0.0, pitch := 1.0, gap := 0.06) -> void:
	if shell == null:
		return
	var now := Time.get_ticks_msec()
	if now - int(_snd_at.get(nm, -100000)) < int(gap * 1000.0):
		return
	_snd_at[nm] = now
	shell.sfx(nm, db, pitch)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	for i in range(_inks.size() - 1, -1, -1):
		var ik: Array = _inks[i]
		ik[2] = float(ik[2]) + dt
		if float(ik[2]) >= float(ik[3]):
			_inks.remove_at(i)
	for i in range(_titles.size() - 1, -1, -1):
		var tt: Dictionary = _titles[i]
		tt["age"] = float(tt["age"]) + dt
		if not bool(tt["hit"]) and float(tt["age"]) >= 0.15:
			tt["hit"] = true
			_title_hit(tt)
		if float(tt["age"]) >= float(tt["life"]):
			_titles.remove_at(i)
	for i in range(_chips.size() - 1, -1, -1):
		var ch: Dictionary = _chips[i]
		ch["age"] = float(ch["age"]) + dt
		if not bool(ch["hit"]) and float(ch["age"]) >= 0.0:
			ch["hit"] = true
			_sfx("card_flip", -6.0, 1.15 + 0.12 * float(ch["i"]), 0.03)
			_sfx("pickup", -10.0, 1.2 + 0.15 * float(ch["i"]), 0.03)
		if float(ch["age"]) >= float(ch["life"]):
			_chips.remove_at(i)
	for i in range(_edges.size() - 1, -1, -1):
		var e: Dictionary = _edges[i]
		e["age"] = float(e["age"]) + dt
		if float(e["age"]) >= float(e["dur"]) or not is_instance_valid(e["card"]):
			_edges.remove_at(i)
	for i in range(_sweeps.size() - 1, -1, -1):
		var s: Dictionary = _sweeps[i]
		s["age"] = float(s["age"]) + dt
		if float(s["age"]) >= float(s["dur"]) or not is_instance_valid(s["card"]):
			_sweeps.remove_at(i)
	queue_redraw()
	_add.queue_redraw()


## 字落地：墨点溅开 + 震 + 一声闷响
func _title_hit(tt: Dictionary) -> void:
	var c: Vector2 = tt["c"]
	var k := float(tt["k"])
	var life := float(tt["life"]) - 0.15
	# 字底下一笔浓墨（从左往右刷过去：一串大小不一的墨团连成一道，两头细）
	var half := 250.0 + 20.0 * k
	var steps := 12 if lite else 20
	for i in steps:
		var u := float(i) / float(steps - 1)
		var x := lerpf(-half, half, u)
		var taper := pow(sin(u * PI), 0.55)
		var y := sin(u * 5.3 + 0.7) * 7.0 + randf_range(-3.0, 3.0)
		_inks.append([c + Vector2(x, 8.0 + y), (20.0 + 22.0 * taper) * randf_range(0.85, 1.12), -0.1 * u, life])
	# 甩出去的墨点（两头多、往外飞得远）
	var n := 6 if lite else 12
	for i in n:
		var side := -1.0 if i % 2 == 0 else 1.0
		var d := randf_range(0.0, 140.0)
		_inks.append([c + Vector2(side * (half + d * 0.8), randf_range(-36.0, 46.0)), randf_range(3.5, 11.0) * (1.0 - d / 220.0), -0.05 - 0.002 * d, life])
	if on_shake.is_valid():
		on_shake.call(0.75 * k)
	_sfx("slam", -2.0, 0.7)
	_sfx("quake", -12.0, 1.1)


# ====================================================================
# 画
# ====================================================================

func _draw() -> void:
	# 墨点（字底下）
	for ik: Array in _inks:
		var u := float(ik[2]) / float(ik[3])
		if float(ik[2]) < 0.0:
			continue
		var grow := minf(float(ik[2]) / 0.06, 1.0)
		var r := float(ik[1]) * (0.3 + 0.7 * grow) * (1.0 + 0.08 * u)
		var a := (1.0 - smoothstep(0.6, 1.0, maxf(u, 0.0))) * 0.9 * _out
		var p: Vector2 = ik[0]
		draw_texture_rect(_tx_disc, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(INK, a))
	# 大字
	var bf := UiStyle.brush()
	for tt: Dictionary in _titles:
		var age := float(tt["age"])
		var life := float(tt["life"])
		var k := float(tt["k"])
		var sc := 1.0
		if age < 0.15:
			sc = lerpf(3.2, 1.0, pow(age / 0.15, 2.0))
		elif age < 0.45:
			var u := (age - 0.15) / 0.3
			sc = 1.0 + 0.16 * sin(u * PI) * (1.0 - u)
		sc *= (1.55 + 0.15 * k)
		var a := clampf(age / 0.06, 0.0, 1.0) * (1.0 - smoothstep(life - 0.4, life, age)) * _out
		var rise := -smoothstep(life - 0.5, life, age) * 40.0
		var txt := str(tt["text"])
		var fs := 52
		var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var c: Vector2 = tt["c"] + Vector2(0, rise)
		var rot := -0.06 * (1.0 - clampf(age / 0.15, 0.0, 1.0))
		draw_set_transform(c, rot, Vector2(sc, sc))
		var base := Vector2(-ts.x * 0.5, bf.get_ascent(fs) - ts.y * 0.5)
		draw_string_outline(bf, base + Vector2(0, 5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(0, 0, 0, 0.55 * a))
		draw_string_outline(bf, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(GOLD_DK.darkened(0.5), a))
		var sh := 0.5 + 0.5 * sin(_t * 9.0)
		draw_string(bf, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(GOLD.lerp(GOLD_HI, 0.35 + 0.4 * sh), a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 一串小牌
	var kf := UiStyle.kai()
	for ch: Dictionary in _chips:
		var age := float(ch["age"])
		if age < 0.0:
			continue
		var life := float(ch["life"])
		var n := int(ch["n"])
		var i := int(ch["i"])
		var col: Color = ch["col"]
		var txt := str(ch["text"])
		var fs := 28
		var tsz := kf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var w := tsz.x + 34.0
		var h := 48.0
		var gap := 14.0
		var total := 0.0
		for o: Dictionary in _chips:
			if int(o["n"]) == n and o["c"] == ch["c"]:
				total += kf.get_string_size(str(o["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 34.0 + gap
		var x0 := -total * 0.5 + gap * 0.5
		for o: Dictionary in _chips:
			if int(o["n"]) == n and o["c"] == ch["c"] and int(o["i"]) < i:
				x0 += kf.get_string_size(str(o["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 34.0 + gap
		var cc: Vector2 = (ch["c"] as Vector2) + Vector2(x0 + w * 0.5, 0.0)
		var sc := 1.0
		if age < 0.12:
			sc = lerpf(1.9, 0.92, age / 0.12)
		elif age < 0.3:
			sc = lerpf(0.92, 1.0, (age - 0.12) / 0.18)
		var a := clampf(age / 0.05, 0.0, 1.0) * (1.0 - smoothstep(life - 0.35, life, age)) * _out
		draw_set_transform(cc, sin(age * 30.0) * 0.08 * maxf(1.0 - age * 4.0, 0.0), Vector2(sc, sc))
		var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w, h))
		draw_style_box(UI.box(Color(0, 0, 0, 0.5 * a), 12.0), Rect2(r.position + Vector2(0, 5), r.size))
		draw_style_box(UI.box(Color(col.darkened(0.25), a), 12.0, 0.0, Color(0, 0, 0, 0), Color(col.lightened(0.45), a), 3), r)
		var tp := Vector2(-tsz.x * 0.5, kf.get_ascent(fs) - tsz.y * 0.5)
		draw_string_outline(kf, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.5 * a))
		draw_string(kf, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.98, 0.9, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_add() -> void:
	if _glow == null:
		return
	# 大字后面一团金光
	for tt: Dictionary in _titles:
		var age := float(tt["age"])
		var a := clampf((age - 0.1) / 0.1, 0.0, 1.0) * (1.0 - smoothstep(float(tt["life"]) - 0.5, float(tt["life"]), age)) * _out
		var c: Vector2 = tt["c"]
		var gw := 520.0 + 60.0 * sin(_t * 5.0)
		_add.draw_texture_rect(_glow, Rect2(c - Vector2(gw, gw * 0.32), Vector2(gw, gw * 0.32) * 2.0), false, Color(1.0, 0.7, 0.25, 0.5 * a))
		if age > 0.15 and age < 0.5:
			var u := (age - 0.15) / 0.35
			var rr := lerpf(80.0, 520.0, u)
			_add.draw_arc(c, rr, 0.0, TAU, 64, Color(GOLD_HI, (1.0 - u) * 0.7 * _out), 10.0 * (1.0 - u) + 2.0, true)
	# 卡框描金（第三轮重做，用户：「神品卡刚出现时的流光跑马灯效果……太丑了」——原来是七颗光点带着小尾巴绕框转圈，一看就是灯泡跑马灯）。
	# 现在是「一笔描金」：两道流光从卡底正中分头沿两边窜上去、在顶上正中相撞（一颗星芒 + 整圈金线亮一下），再顺着两边缓缓淌回去、淡掉。
	# 连续的光带（头亮尾淡、头粗尾细），没有一颗颗的点
	for e: Dictionary in _edges:
		var card: Control = e["card"]
		var pts := _card_quad(card)
		if pts.is_empty():
			continue
		var age := float(e["age"])
		var dur := float(e["dur"])
		var k := float(e["k"])
		var ts := dur / 2.6                      # 时间按总时长伸缩（2.6 秒那一版是原速）
		var w := pts[0].distance_to(pts[1])
		var h := pts[1].distance_to(pts[2])
		var per := 0.0
		for i in 4:
			per += pts[i].distance_to(pts[(i + 1) % 4])
		var half := per * 0.5
		var d_bot := w + h + pts[2].distance_to(pts[3]) * 0.5       # 卡底正中（从左上角顺时针量）
		var d_top := w * 0.5
		var px := w / 300.0 * k                   # 线宽跟着卡在画面上的大小走
		var t_up := 0.5 * ts
		var t_hold := 0.62 * ts
		var t_down := 1.75 * ts
		var seg := 12 if lite else 24
		# ① 窜上去 / ③ 淌回来：两道光带
		var runs: Array = []                     # [起点, 方向, 走了多远, 尾巴多长, 亮度]
		if age < t_up + 0.25 * ts:
			var u := clampf(age / t_up, 0.0, 1.0)
			var e_u := u * u * (3.0 - 2.0 * u)
			var fade := 1.0 - clampf((age - t_up) / (0.25 * ts), 0.0, 1.0)
			runs.append([d_bot, 1.0, e_u * half, half * 0.55, fade])
			runs.append([d_bot, -1.0, e_u * half, half * 0.55, fade])
		if age > t_hold and age < t_down + 0.35 * ts:
			var u2 := clampf((age - t_hold) / (t_down - t_hold), 0.0, 1.0)
			var e2 := 1.0 - pow(1.0 - u2, 2.2)
			var fade2 := (1.0 - clampf((age - t_down) / (0.35 * ts), 0.0, 1.0)) * (1.0 - 0.45 * u2)
			runs.append([d_top, 1.0, e2 * half, half * 0.8, fade2 * 0.8])
			runs.append([d_top, -1.0, e2 * half, half * 0.8, fade2 * 0.8])
		for rn: Array in runs:
			var d0 := float(rn[0])
			var dir := float(rn[1])
			var gone := float(rn[2])
			var tail := minf(float(rn[3]), gone)
			var br := float(rn[4])
			if br <= 0.01 or tail < 1.0:
				continue
			var prev := _quad_at(pts, fposmod(d0 + dir * gone, per))
			var head := prev
			for si in range(1, seg + 1):
				var f := float(si) / float(seg)
				var q := _quad_at(pts, fposmod(d0 + dir * (gone - tail * f), per))
				var fa := pow(1.0 - (f - 0.5 / float(seg)), 1.8) * br
				var col := GOLD_HI.lerp(Color(1.0, 0.62, 0.2), minf(f * 1.3, 1.0))
				_add.draw_line(prev, q, Color(col, fa * 0.3), (13.0 - 9.0 * f) * px, true)
				_add.draw_line(prev, q, Color(col.lerp(Color.WHITE, 0.45 * (1.0 - f)), fa), (4.6 - 3.4 * f) * px, true)
				prev = q
			var gs := 34.0 * px
			_add.draw_texture_rect(_glow, Rect2(head - Vector2(gs, gs), Vector2(gs, gs) * 2.0), false, Color(1.0, 0.78, 0.36, 0.55 * br))
			var gs2 := 13.0 * px
			_add.draw_texture_rect(_glow, Rect2(head - Vector2(gs2, gs2), Vector2(gs2, gs2) * 2.0), false, Color(1.0, 0.98, 0.9, br))
		# ② 顶上相撞：一颗星芒 + 整圈金线亮一下再暗下去
		if age > t_up * 0.92:
			var fu := (age - t_up * 0.92) / (0.75 * ts)
			if fu < 1.0:
				var top := _quad_at(pts, d_top)
				var fo := pow(1.0 - fu, 2.0)
				var loop := pts.duplicate()
				loop.append(pts[0])
				_add.draw_polyline(loop, Color(1.0, 0.7, 0.28, 0.32 * fo), 11.0 * px, true)
				_add.draw_polyline(loop, Color(GOLD_HI, 0.85 * fo), 2.6 * px, true)
				var fs := (30.0 + 70.0 * minf(fu * 3.0, 1.0)) * px * (1.0 - 0.35 * fu)
				_add.draw_texture_rect(_glow, Rect2(top - Vector2(fs, fs) * 1.5, Vector2(fs, fs) * 3.0), false, Color(1.0, 0.8, 0.4, 0.6 * fo))
				if _spark != null:
					_add.draw_texture_rect(_spark, Rect2(top - Vector2(fs, fs), Vector2(fs, fs) * 2.0), false, Color(1, 1, 0.92, fo))
					_add.draw_texture_rect(_spark, Rect2(top - Vector2(fs * 1.9, fs * 0.5), Vector2(fs * 3.8, fs)), false, Color(1, 0.95, 0.8, 0.7 * fo))
	# 卡面流光（彩虹金一道斜着扫过，按卡的四边形裁）
	for sw: Dictionary in _sweeps:
		var age := float(sw["age"])
		if age < 0.0:
			continue
		var pts := _card_quad(sw["card"])
		if pts.is_empty():
			continue
		var u := age / float(sw["dur"])
		var ax: Vector2 = pts[1] - pts[0]
		var ay: Vector2 = pts[3] - pts[0]
		var o: Vector2 = pts[0]
		var cpos := lerpf(-0.35, 1.35, u)
		var bw := 0.22
		var band := PackedVector2Array()
		# 斜带：在卡的 (s, t) 坐标里 s + 0.5 t = cpos ± bw
		for q: Vector2 in [Vector2(cpos - bw + 0.5, -0.2), Vector2(cpos + bw + 0.5, -0.2), Vector2(cpos + bw - 0.6, 1.2), Vector2(cpos - bw - 0.6, 1.2)]:
			band.append(o + ax * q.x + ay * q.y)
		var cut := Geometry2D.intersect_polygons(band, pts)
		for poly: PackedVector2Array in cut:
			var cols := PackedColorArray()
			for v: Vector2 in poly:
				# 反算到卡坐标，按离带中心多远取色（中间白金、两边带一点彩虹）
				var rel := v - o
				var det := ax.x * ay.y - ax.y * ay.x
				var s := (rel.x * ay.y - rel.y * ay.x) / det
				var t := (ax.x * rel.y - ax.y * rel.x) / det
				var dd := (s + 0.5 * t - 0.5 * 0.0 - cpos) / bw
				var hue := fposmod(0.12 + dd * 0.35 + _t * 0.3, 1.0)
				var cc := Color.from_hsv(fposmod(0.09 + (hue - 0.5) * 0.1, 1.0), 0.4, 1.0).lerp(GOLD_HI, 0.6)      # 第三轮：只在金 / 霞粉之间走，不转整圈彩虹
				cols.append(Color(cc, (1.0 - clampf(absf(dd), 0.0, 1.0)) * 0.55 * sin(clampf(u, 0.0, 1.0) * PI)))
			if poly.size() >= 3:
				_add.draw_polygon(poly, cols)


## 卡的四个角（本控件坐标；跟着卡的位置 / 缩放 / 转角）
func _card_quad(card: Variant) -> PackedVector2Array:
	if not is_instance_valid(card):
		return PackedVector2Array()
	var c := card as Control
	# 3D 卡的替身（启灵 3D 页）：直接要卡在页上的真四角——替身只跟着静置的框走，卡在弹 / 镜头在推的时候描金的线会和卡错开
	if c.has_meta("quad_fn"):
		var fq: PackedVector2Array = (c.get_meta("quad_fn") as Callable).call()
		if fq.size() == 4:
			return fq
	var xf := get_global_transform().affine_inverse() * c.get_global_transform()
	var z: Vector2 = c.get("_zoom") if c.get("_zoom") != null else Vector2.ONE
	var cs := c.size * 0.5
	var out := PackedVector2Array()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		out.append(xf * (cs + cs * q * z))
	return out


func _quad_at(pts: PackedVector2Array, d: float) -> Vector2:
	for i in 4:
		var a := pts[i]
		var b := pts[(i + 1) % 4]
		var l := a.distance_to(b)
		if d <= l:
			return a.lerp(b, d / maxf(l, 0.001))
		d -= l
	return pts[0]


## 烘一张实心圆（墨点）
static func _bake() -> void:
	var n := 64
	var disc := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) * 2.0 - Vector2.ONE
			disc.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - p.length()) * float(n) * 0.5, 0.0, 1.0)))
	_tx_disc = ImageTexture.create_from_image(disc)

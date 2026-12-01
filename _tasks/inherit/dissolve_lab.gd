extends SceneTree
## 卡片消融（scripts/inherit/dissolve_fx.gd + shaders/inherit_dissolve.gdshaderinc）的实验场：不开传承界面（别的会话正在改），
## 自己搭一块「虚化场景」的暗底 + 炼化台的面板 + 顶栏五个品阶碎片数量牌，摆真卡（inherit_card.gd，着色器换成带消融的副本
## _tasks/inherit/lab_card.gdshader），按真界面的大小烧，每 50 毫秒（--fixed-fps 60 下每 3 帧）存一张图。
## 跑法（真窗口，走 run_hidden；一次只跑一个隐藏窗口）：
##   python -I _tasks/trailer/run_hidden.py . _shots/dslv --resolution 1600x900 --fixed-fps 60 --audio-driver Dummy -s res://_tasks/inherit/dissolve_lab.gd -- --case=all --tag=d
##   兼容渲染器（网页 / 手机）：godot 参数加 --rendering-method gl_compatibility，--tag=c
##   档：t0..t4（五个品阶）/ seal（未开放的玄阶，带小锁）/ tap（天阶，点火点在点的地方）/ skip（神阶，0.7 秒时跳过）/ small（灵阶小卡：烧边宽度不随卡变）/ wave（五张小卡一波）/ all
##   --lite：手机档（Vfx.lite：粒子减半）；手机分辨率用 --resolution 740x360（画布照样按 1600×900 摆，拉伸缩小）
##   --perf：不截图，同一进程里交替量 消融开 / 关 的 GPU 帧时间（1 张大卡、12 张小卡）
## 截图 _shots/preview/dissolve_<档><tag>_<n>.jpg；拼图 python -I _tasks/inherit/dissolve_sheet.py <档+tag> [列] [宽] [每几张] [裁切 x0,y0,x1,y1]。
## 每行输出以 [dslv] 开头。故意不写 class_name。

const Card := preload("res://scripts/inherit/inherit_card.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Dissolve := preload("res://scripts/inherit/dissolve_fx.gd")
const LAB_SHADER := "res://_tasks/inherit/lab_card.gdshader"
const STAGE_C := Vector2(1010, 505)
const STAGE_S := 0.85

var ui: Control
var counters := {}
var counts := {}
var _dir := ""
var _tag := ""
var _every := 3
var _case := "all"
var _fails := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("--case="):
			_case = a.substr(7)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--every="):
			_every = maxi(int(a.substr(8)), 1)
	_dir = ProjectSettings.globalize_path("res://_shots/preview")
	if args.has("--lite"):
		Vfx.lite = true          # 手机档：火星 / 灰 / 烟 / 火舌减半
	Dissolve.card_shader = load(LAB_SHADER) as Shader
	_build.call_deferred(args.has("--perf"))


func say(s: String) -> void:
	print("[dslv] " + s)


func check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("[dslv] %s %s%s" % ["通过" if ok else "不通过", what, ("｜" + detail) if detail != "" else ""])


# ====================================================================
# 场景：虚化暗底 + 炼化台面板 + 顶栏数量牌
# ====================================================================

const BG_SHADER := """
shader_type canvas_item;
// 冒充「虚化的主城」：暗紫的底、几团糊开的彩光、四周压暗
float blob(vec2 uv, vec2 c, vec2 r) { vec2 d = (uv - c) / r; return exp(-dot(d, d)); }
void fragment() {
	vec2 uv = UV;
	vec3 col = mix(vec3(0.11, 0.09, 0.15), vec3(0.05, 0.045, 0.07), uv.y);
	col += vec3(0.42, 0.3, 0.55) * blob(uv, vec2(0.18, 0.3), vec2(0.28, 0.35)) * 0.35;
	col += vec3(0.2, 0.42, 0.5) * blob(uv, vec2(0.78, 0.22), vec2(0.3, 0.3)) * 0.28;
	col += vec3(0.6, 0.42, 0.25) * blob(uv, vec2(0.62, 0.85), vec2(0.35, 0.22)) * 0.22;
	col += vec3(0.3, 0.5, 0.35) * blob(uv, vec2(0.05, 0.85), vec2(0.25, 0.25)) * 0.2;
	vec2 v = uv - 0.5;
	col *= 1.0 - dot(v, v) * 0.9;
	COLOR = vec4(col, 1.0);
}
"""


func _build(perf: bool) -> void:
	var bgl := CanvasLayer.new()
	bgl.layer = 0
	root.add_child(bgl)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = BG_SHADER
	var bm := ShaderMaterial.new()
	bm.shader = sh
	bg.material = bm
	bgl.add_child(bg)
	var lay := CanvasLayer.new()
	lay.layer = 60
	root.add_child(lay)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(ui)
	# 左边一列格子的面板、右边炼化台
	_panel(Rect2(28, 120, 470, 700))
	_panel(Rect2(530, 120, 1042, 700))
	var ring := Control.new()
	ring.size = Vector2(1600, 900)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func() -> void:
		for i in 3:
			ring.draw_arc(STAGE_C, 230.0 + 34.0 * i, 0.0, TAU, 96, Color(1.0, 0.85, 0.55, 0.09 - 0.02 * i), 2.0, true)
		for k in 24:
			var a := TAU * k / 24.0
			ring.draw_line(STAGE_C + Vector2.from_angle(a) * 236.0, STAGE_C + Vector2.from_angle(a) * 258.0, Color(1.0, 0.85, 0.55, 0.07), 2.0, true))
	ui.add_child(ring)
	# 顶栏
	var bar := ColorRect.new()
	bar.color = Color(0.045, 0.04, 0.055, 0.92)
	bar.position = Vector2.ZERO
	bar.size = Vector2(1600, 96)
	ui.add_child(bar)
	var x := 1600.0 - 28.0
	for t in range(4, -1, -1):
		var box := Control.new()
		box.size = Vector2(118, 64)
		x -= 126.0
		box.position = Vector2(x, 16)
		ui.add_child(box)
		var pill := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.085, 0.11, 0.95)
		sb.set_corner_radius_all(32)
		sb.border_color = Color(Defs.tier_col(t), 0.5)
		sb.set_border_width_all(2)
		pill.add_theme_stylebox_override("panel", sb)
		pill.size = box.size
		box.add_child(pill)
		var ic := TextureRect.new()
		var tt := Defs.shard_tex_tier(t)
		ic.texture = tt[0] as Texture2D
		if not bool(tt[1]):
			ic.modulate = Defs.tier_col(t)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.size = Vector2(48, 48)
		ic.position = Vector2(8, 8)
		box.add_child(ic)
		var lab := Label.new()
		lab.add_theme_font_size_override("font_size", 28)
		lab.add_theme_color_override("font_color", Color(0.97, 0.95, 0.9))
		lab.position = Vector2(60, 12)
		lab.size = Vector2(56, 40)
		lab.text = "0"
		box.add_child(lab)
		box.pivot_offset = box.size * 0.5
		counters[t] = box
		counts[t] = 0
	await process_frame
	if perf:
		await _perf()
	else:
		await _run()
	say("结论：%s（不通过 %d 项）" % ["全部通过" if _fails == 0 else "有问题", _fails])
	quit(1 if _fails > 0 else 0)


func _panel(r: Rect2) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.07, 0.09, 0.84)
	sb.set_corner_radius_all(18)
	sb.border_color = Color(1, 1, 1, 0.06)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(p)


func _bump(t: int, amount: int) -> void:
	counts[t] = int(counts[t]) + amount
	var box: Control = counters[t]
	(box.get_child(2) as Label).text = str(counts[t])
	box.scale = Vector2(1.18, 1.18)
	var tw := box.create_tween()
	tw.tween_property(box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _card(id: String, s: float, c: Vector2) -> Control:
	var card: Control = Card.new()
	card.size = Vector2(Card.W0, Card.H0)
	card.set("hd", Defs.tier_of(id) >= 3)
	ui.add_child(card)
	card.call("set_card", id, false)
	card.call("set_state", false, 2, true, false, false)
	card.set("cnt", 3)
	card.queue_redraw()
	card.scale = Vector2(s, s)
	card.position = c - card.size * 0.5
	return card


func _id_of(t: int) -> String:
	if t == 4:
		return "hualong"
	return str(Defs.ids_by_tier(t)[0])


# ====================================================================
# 截图
# ====================================================================

func _shot(case: String, n: int) -> void:
	var img := root.get_texture().get_image()
	if img == null:
		return
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(_dir.path_join("dissolve_%s%s_%d.jpg" % [case, _tag, n]), 0.9)


## 跑到 fx.finished 之后再多 0.35 秒，每 _every 帧一张（第 0 张 = 点火前）
func _record(case: String, fx: Node, skip_at := -1.0, max_s := 4.0) -> Dictionary:
	var done := [false]
	var t_done := [0.0]
	var arrivals := [0]
	fx.connect("finished", func() -> void: done[0] = true)
	if not bool(fx.get("wave")):
		fx.connect("shard_arrived", func(_a: int, _g: int, _t: int) -> void: arrivals[0] += 1)
	var f := 0
	var n := 0
	var t := 0.0
	var tail := 0.0
	var max_e := 0
	var proc := 0.0
	var proc_n := 0
	var max_dc := 0
	var base_dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	await RenderingServer.frame_post_draw
	_shot(case, n)
	n += 1
	while t < max_s:
		await process_frame
		f += 1
		t += 1.0 / 60.0
		if skip_at > 0.0 and t >= skip_at and is_instance_valid(fx) and not done[0]:
			fx.call("skip")
			skip_at = -1.0
		if is_instance_valid(fx) and not bool(fx.get("wave")):
			max_e = maxi(max_e, (fx.get("_embers") as Array).size() + (fx.get("_ash") as Array).size())
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		proc_n += 1
		max_dc = maxi(max_dc, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if done[0]:
			if t_done[0] == 0.0:
				t_done[0] = t
			tail += 1.0 / 60.0
			if tail > 0.35:
				break
		if f % 3 == 0 and OS.get_cmdline_user_args().has("--snd") and is_instance_valid(fx) and not bool(fx.get("wave")):
			# --snd：烧的底噪响度跟着火的大小走（每 50 毫秒一行：时间、烧掉多少面积、底噪 dB、在不在放）
			var bed: AudioStreamPlayer = fx.get("_bed")
			say("声 %.2fs 烧掉 %3.0f%% 底噪 %5.1f dB %s" % [t, float(fx.get("_area")) * 100.0, bed.volume_db if bed != null else -99.0, "放" if bed != null and bed.playing else "—"])
		if f % _every == 0:
			await RenderingServer.frame_post_draw
			_shot(case, n)
			n += 1
	return {"frames": n, "t_done": t_done[0], "max_particles": max_e, "arrivals": arrivals[0], "proc_ms": proc / maxf(proc_n, 1) * 1000.0, "dc": max_dc, "dc0": base_dc}


func _run() -> void:
	var cases: Array = ["t0", "t1", "t2", "t3", "t4", "seal", "tap", "skip", "small", "wave"]
	if _case != "all":
		cases = Array(_case.split(","))
	for cs: String in cases:
		for t in 5:
			counts[t] = 0
			(counters[t].get_child(2) as Label).text = "0"
		await _one(cs)
		await create_timer(0.2).timeout


func _one(cs: String) -> void:
	say("档 %s" % cs)
	seed(hash(cs))          # 两个渲染器同一档烧法一样（噪声种子、点火点、火星都按档定），截图能逐帧对比
	if cs == "wave":
		var cards: Array = []
		for t in 5:
			var c := _card(_id_of(t), 0.42, Vector2(100 + 140 * t, 300))
			cards.append(c)
		for t in 5:
			var c2 := _card(_id_of(4 - t), 0.42, Vector2(100 + 140 * t, 520))
			cards.append(c2)
		await create_timer(0.5).timeout
		var tg := {}
		for t in 5:
			tg[t] = counters[t].get_child(1)
		var got := [0]
		var w: Node = Dissolve.decompose_all(cards, {"target": tg, "on_arrive": func(a: int, _g: int, _tt: int) -> void: got[0] += a})
		# 一波里每颗碎片各自 bump：按子消融的品阶
		for ch: Node in (w.get("_children") as Array):
			var tt := int(ch.get("tier"))
			ch.connect("shard_arrived", func(a: int, _g: int, _t: int) -> void: _bump(tt, a))
		Dissolve.snd_count.clear()
		var r: Dictionary = await _record(cs, w, -1.0, 6.0)
		var want := 0
		for c3: Control in cards:
			want += int(Defs.DUP_SHARDS[int(c3.get("tier"))])
		check("一波：全部碎片到齐（%d）" % want, got[0] == want, "到了 %d，%.2f 秒，%d 张图，绘制调用 静止 %d / 最多 %d，音效 %s" % [got[0], r["t_done"], r["frames"], r["dc0"], r["dc"], Dissolve.snd_count])
		for c4: Control in cards:
			c4.queue_free()
		return
	var t := 0
	var ign: Variant = null
	var skip_at := -1.0
	var s := STAGE_S
	var sealed := false
	match cs:
		"t0", "t1", "t2", "t3", "t4":
			t = int(cs.substr(1))
		"seal":
			t = 2
			sealed = true
		"tap":
			t = 3
			ign = Vector2(0.58, 0.32)
		"skip":
			t = 4
			skip_at = 0.7
		"small":
			t = 1
			s = 0.42
	var card := _card(_id_of(t) if not sealed else str(Defs.ids_by_tier(t)[1]), s, STAGE_C)
	card.set("sealed", sealed)
	if sealed:
		card.set("cnt", -1)          # 份数角标会盖住小锁：封印的卡不写份数，看小锁跟着一起烧
	card.queue_redraw()
	await create_timer(0.6).timeout
	var got := [0]
	var opts := {"tier": t, "shards": int(Defs.DUP_SHARDS[t]), "target": counters[t].get_child(1),
			"on_arrive": func(a: int, _g: int, _tt: int) -> void:
				got[0] += a
				_bump(t, a)}
	if ign != null:
		opts["ignite"] = ign
	Dissolve.snd_count.clear()
	var fx: Node = Dissolve.play(card, opts)
	var vis := (fx.get("_shards") as Array).size()
	if OS.get_cmdline_user_args().has("--field"):
		_dump_field(cs, fx)
	Dissolve.skip_log.clear()
	var r: Dictionary = await _record(cs, fx, skip_at)
	if not Dissolve.skip_log.is_empty():
		say("（%s 被输入事件跳过：%s）" % [cs, Dissolve.skip_log])
	var sc: Dictionary = Dissolve.snd_count
	if skip_at < 0.0:
		check("%s：音效 点火 1 / 烧 1 / 凝 1 / 叮 %d（实际 %s）" % [cs, vis, sc], int(sc.get("dissolve_ignite", 0)) == 1 and int(sc.get("dissolve_burn", 0)) == 1
				and int(sc.get("dissolve_form", 0)) == 1 and int(sc.get("dissolve_tink", 0)) == vis)
	check("%s：碎片全部到齐（%d）" % [cs, int(Defs.DUP_SHARDS[t])], got[0] == int(Defs.DUP_SHARDS[t]),
			"到了 %d，结束 %.2f 秒，%d 张图，粒子最多 %d，每帧处理 %.2f ms，绘制调用 静止 %d / 最多 %d" % [got[0], r["t_done"], r["frames"], r["max_particles"], r["proc_ms"], r["dc0"], r["dc"]])
	var m := card.material as ShaderMaterial
	check("%s：卡用的是带消融的着色器、烧完 dslv_t 推满" % cs, m.shader.resource_path == LAB_SHADER and float(m.get_shader_parameter("dslv_t")) > 1.5)
	if cs == "t1":
		# 还有份数、接着用这张卡：restore() 淡入 + 弹一下，消融关掉
		Dissolve.restore(card)
		await create_timer(0.45).timeout
		await RenderingServer.frame_post_draw
		_shot("restore", 1)
		check("restore：消融关掉、卡回来了", float(m.get_shader_parameter("dslv_on")) == 0.0 and card.modulate.a > 0.99 and bool(card.get("hover_tilt")))
	card.queue_free()


## --field：把这一档 CPU 上的遮罩 m（_field，和着色器同一个式子）画成一张图：灰度 = m，等值线每 0.05 一条（红 = 0.5 的整数倍），看火头会怎么走、哪里会剩细条
func _dump_field(cs: String, fx: Node) -> void:
	await process_frame
	var csz: Vector2 = fx.get("_cs")
	var w := 200
	var h := int(w * csz.y / csz.x)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var vals := PackedFloat32Array()
	vals.resize(w * h)
	var lo := 1e9
	var hi := -1e9
	for y in h:
		for x in w:
			var v := float(fx.call("_field", Vector2((x + 0.5) / w * csz.x, (y + 0.5) / h * csz.y)))
			vals[y * w + x] = v
			lo = minf(lo, v)
			hi = maxf(hi, v)
	for y in h:
		for x in w:
			var v := vals[y * w + x]
			var g := (v - lo) / maxf(hi - lo, 1e-4)
			var c := Color(g, g, g)
			var band := floori(v / 0.05)
			if x > 0 and floori(vals[y * w + x - 1] / 0.05) != band or y > 0 and floori(vals[(y - 1) * w + x] / 0.05) != band:
				c = Color(1, 0.2, 0.1) if band % 10 == 0 else Color(0.2, 0.7, 1.0)
			img.set_pixel(x, y, c)
	img.save_jpg(_dir.path_join("dslv_field_%s%s.jpg" % [cs, _tag]), 0.92)
	say("遮罩 %s：m %.3f ~ %.3f（点火点 %.3f）" % [cs, lo, hi, float(fx.get("_m_ign"))])


# ====================================================================
# 性能：同一进程里交替量（显卡常被别的窗口占着，跨进程比不可信）
# ====================================================================

func _perf() -> void:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for setup in ["big", "grid"]:
		var cards: Array = []
		if setup == "big":
			cards.append(_card("hualong", STAGE_S, STAGE_C))
		else:
			for i in 12:
				cards.append(_card(_id_of(i % 5), 0.42, Vector2(110 + 120 * (i % 4), 250 + 190 * (i / 4))))
		await create_timer(0.5).timeout
		var on := []
		var off := []
		for round_i in 6:
			for mode in [0, 1]:
				for c: Control in cards:
					var m := c.material as ShaderMaterial
					if m.shader != Dissolve.card_shader:
						Dissolve._swap_shader(m, Dissolve.card_shader)
					m.set_shader_parameter("dslv_on", float(mode))
					m.set_shader_parameter("dslv_card", c.size)
					m.set_shader_parameter("dslv_t", 0.7)
					m.set_shader_parameter("dslv_light", 0.6)
					m.set_shader_parameter("dslv_heat", 0.0)
				for k in 8:
					await process_frame
				var acc := []
				for k in 40:
					await process_frame
					acc.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				acc.sort()
				(on if mode == 1 else off).append(acc[acc.size() / 2])
		on.sort()
		off.sort()
		say("%s：GPU 帧时间中位数 关 %.3f ms / 开（烧到一半）%.3f ms，差 %.3f ms（%d 张卡）" % [setup, off[3], on[3], on[3] - off[3], cards.size()])
		if setup == "big":
			# CPU：驱动每帧多花多少（同一进程里：先量 60 帧空闲，再整段烧一遍；开场建遮罩表那一下单独量）
			var idle := []
			for k in 60:
				await process_frame
				idle.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			idle.sort()
			var c0: Control = cards[0]
			(c0.material as ShaderMaterial).set_shader_parameter("dslv_on", 0.0)
			var ts := Time.get_ticks_usec()
			Dissolve._load_statics()
			var t_stat := float(Time.get_ticks_usec() - ts) / 1000.0
			Dissolve.prof_us = 0
			Dissolve.prof_n = 0
			var t0 := Time.get_ticks_usec()
			var fx: Node = Dissolve.play(c0, {"tier": 4, "shards": 40, "target": counters[4].get_child(1)})
			var t_start := float(Time.get_ticks_usec() - t0) / 1000.0
			var busy := []
			var done := [false]
			fx.connect("finished", func() -> void: done[0] = true)
			while not done[0]:
				await process_frame
				busy.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			busy.sort()
			say("CPU：静态资源（读噪声 + 生成三张小图，开页时 prime 一次）%.2f ms；play() %.2f ms（其中建遮罩表 %.2f ms）；驱动每帧平均 %.3f ms（%d 帧）" % [
					t_stat, t_start, Dissolve.prof_grid_ms, float(Dissolve.prof_us) / 1000.0 / maxf(Dissolve.prof_n, 1), Dissolve.prof_n])
		for c: Control in cards:
			c.queue_free()
		await create_timer(0.2).timeout

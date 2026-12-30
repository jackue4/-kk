extends Node3D
## 学院大厅的两块 LED 大屏（2026-12-11）：西边「学院公告」（一张一张轮着放）、东边「学院排行榜」（前五名）。
## 普通档各一个按需重画的视口。低内存档两屏串行读回，只保留画好的贴图。走到跟前按键看完整的：ac_notice_ui.gd / ac_rank_ui.gd。
## 故意不写 class_name：用 preload 引用。

const Tier := preload("res://scripts/mem_tier.gd")
const SH := preload("res://shaders/academy/ac_screen.gdshader")
const VK := preload("res://scripts/vivid/vk.gd")
const Data := preload("res://scripts/academy/ac_data.gd")
# 与实际绘制共用起始字号，保证预排和显示选到同一距离场。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const TITLE_FS := 60
const W := 1120
const H := 480
const FLIP := 9.0                # 公告几秒换一张
const RANK_T := 4.0              # 排行榜几秒看一次有没有变

var hub: Node
var _vp: Array[SubViewport] = []
var _cv: Array[Control] = []
var _mats: Array[ShaderMaterial] = []
var _notes: Array = []
var _notice_log := OS.get_cmdline_user_args().has("--pf125-board-log")
var _ni := 0
var _t := 0.0
var _rt := 0.0
var _rows: Array = []
var _sig := ""
# 两块屏同时变动时也只允许一个临时视口，保留脏位以合并等待读回期间的新内容。
var _snapshot := false
var _pending := 0
var _capturing: SubViewport
var _boot := 4                   # 开头几帧字体 / 贴图才齐，多画几次


func _ready() -> void:
	_snapshot = Tier.low_mem
	if _snapshot:
		# 无显示设备时没有绘制完成信号，不分配空的渲染目标。
		_boot = 0
		_pending = 3 if DisplayServer.get_name() != "headless" else 0
	_notes = Data.notices()
	var camp: Node = hub.get("campus")
	var scr: Dictionary = (camp.get("info") as Dictionary)["screens"]
	for k: String in ["notice", "rank"]:
		var d: Dictionary = scr[k]
		var q := MeshInstance3D.new()
		q.name = "Screen_" + k
		var qm := QuadMesh.new()
		qm.size = Vector2(float(d["w"]), float(d["h"]))
		q.mesh = qm
		var m := ShaderMaterial.new()
		m.shader = SH
		if _snapshot:
			q.visible = false       # 初次读回前不要露出没有贴图的白板。
		else:
			var vp := _make_view(k == "notice")
			_vp.append(vp)
			_cv.append(vp.get_child(0) as Control)
			m.set_shader_parameter("pic", vp.get_texture())
		q.material_override = m
		var b := Basis(Vector3.UP, float(d["yaw"]))
		var p: Array = d["pos"]
		q.transform = Transform3D(b, Vector3(float(p[0]), float(p[1]), float(p[2])) + b.z * 0.1)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		(camp.get("night_mats") as Array).append(m)
		_mats.append(m)
	_rows = Data.ranking(hub)
	# 桌面原生不增开机工作；网页与显式模拟档共用，单项回退便于保留返厅缓存作同包对照。
	var args := OS.get_cmdline_user_args()
	if (OS.has_feature("web") or args.has("--web-tier")) and not args.has("--pf125-board-baseline") \
			and not PerfFlags.baseline("PF-125") and VK.pf10d_enabled() and DisplayServer.get_name() != "headless":
		_prime_notices()


# 只借用开机已有的盖场帧。翻页时玩家已能活动，届时再逐个生成距离场会造成整帧停顿。
func _prime_notices() -> void:
	# 联机入口会延迟调用开机预热；等首张按原流程绘制后再取其字体，不抢首帧。
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(hub):
		return
	var game := hub.get("main") as Node
	if game == null:
		return
	var ui := game.get("level_ui") as Node
	var cover: ColorRect = ui.get("_fade") as ColorRect if ui != null else null
	var ts := TextServerManager.get_primary_interface()
	var done := {}
	var total := 0
	var peak := 0
	var pages := 0
	# 本地公告只有五张，首张已随大屏绘制。限制标题和标签长度，日后加页、长文或动态榜单不扩大预排。
	for i in range(1, mini(5, _notes.size())):
		if not _covered(cover):
			break
		var note: Dictionary = _notes[i]
		var title := str(note.get("title", ""))
		var tag := str(note.get("tag", ""))
		if title.is_empty() or title.length() > 12 or tag.length() > 4:
			continue
		var start := Time.get_ticks_usec()
		var f := VK.title()
		var x := 60.0 + (VK.text_w(f, tag, 32) + 68.0 if tag != "" else 0.0)
		# 只处理原本就放得下的 60 号标题。需要逐号试宽的内容仍交给实际绘制，避免提前扩充位图缓存。
		if VK.text_w(f, title, TITLE_FS) > W - x - 50.0:
			continue
		var font := VK.msdf(f)
		var cost := Time.get_ticks_usec() - start
		total += cost
		peak = maxi(peak, cost)
		# 一次只排一个字，用文字服务实际选出的字库及字形，避免将后备字预排进错误的字体。
		for ch: String in title:
			if done.has(ch):
				continue
			await get_tree().process_frame
			if not _covered(cover):
				break
			start = Time.get_ticks_usec()
			var line := TextLine.new()
			line.add_string(ch, font, TITLE_FS)
			for g: Dictionary in ts.shaped_text_get_glyphs(line.get_rid()):
				var rid: RID = g["font_rid"]
				if rid.is_valid() and ts.font_is_multichannel_signed_distance_field(rid) and int(g["index"]) > 0:
					ts.font_render_glyph(rid, Vector2i(TITLE_FS, 0), int(g["index"]))
			done[ch] = true
			cost = Time.get_ticks_usec() - start
			total += cost
			peak = maxi(peak, cost)
		if not _covered(cover):
			break
		pages += 1
	if _notice_log:
		print("PF125BOARD prime t_ms=%d pages=%d chars=%d total_us=%d peak_us=%d" % [Time.get_ticks_msec(), pages, done.size(), total, peak])


func _covered(cover: ColorRect) -> bool:
	# 揭幕、离厅或控件离树即放弃剩余工作，不延长黑幕，也不在角色可操作时补做。
	return is_inside_tree() and is_instance_valid(cover) and cover.color.a >= 1.0 and is_instance_valid(hub) and bool(hub.get("active"))


# 使用同一套尺寸、字体和绘制函数，静态化只改变贴图的生存期。
func _make_view(notice: bool) -> SubViewport:
	var vp := SubViewport.new()
	var kk := 0.75 if bool(hub.get("mobile")) else 1.0
	vp.size = Vector2i(int(W * kk), int(H * kk))
	vp.size_2d_override = Vector2i(W, H)
	vp.size_2d_override_stretch = true
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var cv := Control.new()
	cv.size = Vector2(W, H)
	cv.draw.connect(_draw_notice.bind(cv) if notice else _draw_rank.bind(cv))
	vp.add_child(cv)
	return vp


func _capture(i: int, vp: SubViewport) -> void:
	# 只能在绘制完成后读回。后续轮播原位更新，防止不断创建贴图；失败时仍保留上一张。
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		var tex := _mats[i].get_shader_parameter("pic") as ImageTexture
		if tex == null:
			_mats[i].set_shader_parameter("pic", ImageTexture.create_from_image(img))
			get_node("Screen_notice" if i == 0 else "Screen_rank").show()
		else:
			tex.update(img)
	# 帧末才排队释放，下一次创建要等实例真正离树，否则两块屏仍会短暂叠占。
	vp.queue_free()


func _redraw(i: int) -> void:
	if _snapshot:
		if DisplayServer.get_name() != "headless":
			_pending |= 1 << i
		return
	_cv[i].queue_redraw()
	_vp[i].render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(dt: float) -> void:
	if hub == null or not bool(hub.get("active")):
		return
	if _boot > 0:
		_boot -= 1
		_redraw(0)
		_redraw(1)
	_t += dt
	if _t > FLIP:
		_t = 0.0
		_ni = (_ni + 1) % maxi(_notes.size(), 1)
		_redraw(0)
	_rt -= dt
	if _rt <= 0.0:
		_rt = RANK_T
		_rows = Data.ranking(hub)
		var sig := ""
		# 榜外的本人会替换第五行，也必须计入签名，否则这行在静态屏上可能永远不更新。
		for r: Dictionary in _rank_rows():
			sig += "%d/%s/%s/%s/%s/%s;" % [r["no"], r["name"], r["rank"], r["pw"], r.get("npc", false), r.get("me", false)]
		if sig != _sig:
			_sig = sig
			_redraw(1)

	if _pending != 0 and not is_instance_valid(_capturing):
		var i := 0 if (_pending & 1) != 0 else 1
		_pending &= ~(1 << i)
		_capturing = _make_view(i == 0)
		RenderingServer.frame_post_draw.connect(_capture.bind(i, _capturing), CONNECT_ONE_SHOT)


# ---------- 画 ----------

func _base(cv: Control, a: Color, b: Color, title: String, en: String, tint: Color) -> void:
	VK.fill_vgrad(cv, PackedVector2Array([Vector2.ZERO, Vector2(W, 0), Vector2(W, H), Vector2(0, H)]), a, b)
	# 斜着的大色带
	VK.fill(cv, PackedVector2Array([Vector2(W * 0.60, 0), Vector2(W * 0.86, 0), Vector2(W * 0.62, H), Vector2(W * 0.36, H)]), Color(1, 1, 1, 0.035))
	VK.fill(cv, PackedVector2Array([Vector2(W * 0.90, 0), Vector2(W * 0.94, 0), Vector2(W * 0.70, H), Vector2(W * 0.66, H)]), Color(1, 1, 1, 0.05))
	for x in range(0, W, 56):
		cv.draw_line(Vector2(x, 0), Vector2(x, H), Color(1, 1, 1, 0.03), 1.0)
	for y in range(0, H, 56):
		cv.draw_line(Vector2(0, y), Vector2(W, y), Color(1, 1, 1, 0.03), 1.0)
	# 顶条
	cv.draw_rect(Rect2(0, 0, W, 92), Color(0.03, 0.05, 0.14, 0.55))
	cv.draw_rect(Rect2(0, 92, W, 4), tint)
	VK.fill(cv, VK.para(Rect2(34, 24, 18, 46)), tint)
	VK.fill(cv, VK.para(Rect2(58, 24, 9, 46)), Color.WHITE)
	var w := VK.text(cv, VK.title(), title, 84, 48, 54, Color.WHITE)
	VK.text(cv, VK.title(), en, 84 + w + 20, 58, 24, Color(tint.lerp(Color.WHITE, 0.35), 0.95))
	for i in 3:
		VK.fill(cv, VK.para(Rect2(W - 130 + i * 32, 34, 24, 26)), tint if i == 0 else Color(1, 1, 1, 0.25))


func _draw_notice(cv: Control) -> void:
	_base(cv, Color("3a5bff"), Color("18237a"), "学院公告", "NOTICE", Color("36e4ff"))
	if _notes.is_empty():
		return
	var n: Dictionary = _notes[_ni % _notes.size()]
	var col := Color(str(n.get("col", "#2f6bff")))
	var f := VK.title()
	var tag := str(n.get("tag", ""))
	var x := 60.0
	if tag != "":
		var tw := VK.text_w(f, tag, 32) + 44.0
		VK.fill(cv, VK.para(Rect2(x, 130, tw, 50), 0.16), col)
		VK.text(cv, f, tag, x + tw * 0.5, 155, 32, Color.WHITE, 1)
		x += tw + 24.0
	# 只在指定日志模式计时，区分标题的同步开销与整帧中的正文、视口和其他任务。
	var start := Time.get_ticks_usec() if _notice_log else 0
	var title := str(n.get("title", ""))
	var fs := VK.fit_fs(f, title, TITLE_FS, W - x - 50.0)
	VK.text(cv, f, title, x, 156, fs, Color.WHITE)
	if _notice_log:
		print("PF125BOARD draw t_ms=%d page=%d fs=%d title_us=%d" % [Time.get_ticks_msec(), _ni + 1, fs, Time.get_ticks_usec() - start])
	var y := 246.0
	for s: Variant in (n.get("lines", []) as Array).slice(0, 3):
		var t := str(s)
		cv.draw_circle(Vector2(76, y), 8.0, col.lightened(0.25), true, -1.0, true)
		VK.text(cv, VK.body(), t, 104, y, VK.fit_fs(VK.body(), t, 38, W - 150.0, 20), Color(0.93, 0.96, 1.0))
		y += 66.0
	# 第几张
	var cx := W * 0.5 - float(_notes.size() - 1) * 17.0
	for i in _notes.size():
		var on := i == _ni % _notes.size()
		VK.fill(cv, VK.para(Rect2(cx + i * 34.0 - (16.0 if on else 10.0), H - 34, 32.0 if on else 20.0, 12)), Color("36e4ff") if on else Color(1, 1, 1, 0.35))


# 绘制和变更检测共用相同的五行，避免把未显示的选手计入重绘。
func _rank_rows() -> Array:
	for r: Dictionary in _rows:
		if bool(r.get("me", false)) and int(r["no"]) > 5:
			return _rows.slice(0, 4) + [r]
	return _rows.slice(0, 5)


func _draw_rank(cv: Control) -> void:
	_base(cv, Color("5a35d8"), Color("1c1666"), "学院排行榜", "RANKING", Color("ffd84a"))
	var f := VK.title()
	var y := 136.0
	var top := _rank_rows()
	for r2: Dictionary in top:
		var no := int(r2["no"])
		var mine := bool(r2.get("me", false))
		var bc: Color = [Color("ffd84a"), Color("cfe0ff"), Color("ffae6b")][no - 1] if no <= 3 else Color(1, 1, 1, 0.55)
		VK.fill(cv, VK.para(Rect2(40, y - 27, W - 80, 56), 0.16), Color(0.18, 0.42, 1.0, 0.8) if mine else Color(1, 1, 1, 0.09 if no % 2 == 1 else 0.05))
		VK.fill(cv, VK.para(Rect2(40, y - 27, 84, 56), 0.16), bc if no <= 3 else Color(1, 1, 1, 0.14))
		VK.text(cv, f, str(no), 82, y, 40, Color("1b1440") if no <= 3 else Color.WHITE, 1)
		var w := VK.text(cv, f, str(r2["name"]), 152, y, 38, Color.WHITE)
		if bool(r2.get("npc", false)):
			VK.text(cv, VK.body(), "学院 NPC", 152 + w + 16, y + 4, 20, Color(1, 1, 1, 0.5))
		VK.text(cv, VK.body(), str(r2["rank"]), 640, y, 28, Color(0.86, 0.90, 1.0))
		VK.text(cv, f, str(r2["pw"]), W - 64, y, 40, Color("ffe68a"), 2)
		y += 66.0

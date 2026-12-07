extends RefCounted
## 雷神宙斯 · lz_cine：冲击帧 + 题字（DESIGN 第十二节「文件」：CanvasLayer 套现成的 shaders/manga_frame.gdshader）。
## 用在终结「神王裁决」的冲击帧 1（升空题字）/ 2（裁决那一下）。觉醒起手「神王降世」的冲击帧和题字是框架的 AwakenCine 在演
##（def.awake_move = lz48_awk，题字取招式名），这里不再叠一张。
## 这不是模块（kit 不建它的对象、不 tick 它），是一个只有 static 函数的画面工具；懒加载（lz_ids.WARM_LAZY：登场演出期间 kit 才读，开机预热不读）。
## 规矩：普通技能不许用（memory：平时不闪屏、不切特写）—— 只有终结这种过场级演出用。一张帧里明暗只翻一次（黑底白线 → 白纸黑线），不连闪。
##   自己建的 CanvasLayer 进组 GROUP，clear() 能全收；时间全按真实时间走（节点自己的 _process，节点没了就什么都没了，不留延时回调）；
##   期间把界面藏掉（AwakenCine.ui_hide，计数式），帧收掉 / 被 clear 的那一下还回去（_exit_tree 兜底）。
##   `--no-awk-cine`（AwakenCine.enabled = false）/ 无头模式下 frame() 什么都不建、返回 null。
##
## 函数清单
##   static func frame(title: String, sub := "", aw := false, opts := {}) -> Variant
##       # 一张冲击帧：黑白漫画底 + 朝 focus 收拢的集中线 + 竖排题字（title 为空 = 只有帧）。
##       # opts：sec（停多久，真实秒，缺省 0.35）· focus（Vector3 世界坐标：集中线朝它，每帧重新投影）· neg（先黑底白线一拍再翻成白纸黑线；缺省只有白纸黑线）
##       #       · host（挂在哪个 Node 下，缺省 Vfx.root）· fade（收的时候淡出多久，缺省 0.1）· bars（上下黑边，缺省 0.06）· ui = false 不藏界面
##       # 返回建出来的 CanvasLayer（没建成 = null）；到时间自己淡出释放。
##   static func clear() -> void          # 立刻收掉所有还在的冲击帧（kit 在传承结束 / 被打断全清时调）
##   static func warm_nodes() -> Array    # manga_frame 的材质 AwakenCine.warm 开机时编过了，这里没有要摆的东西
## 自检：shown（建过几张）· last（最近一张 {title, sec, neg}）。
## 调用方式：IDS.soft("cine", "frame", ["神王裁决", "", true, {...}])，或 kit.node_script("cine") 拿到 GDScript 后 .call("frame", ...)。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const UiStyle := preload("res://scripts/ink_style.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const GROUP := "lz48_cine"
const LAYER := 30

static var shown := 0
static var last := {}


## 一张冲击帧（CanvasLayer）：建出来自己走完、自己释放
class Frame extends CanvasLayer:
	var title := ""
	var sub := ""
	var aw := false
	var sec := 0.35
	var fade := 0.1
	var neg := false
	var bars := 0.06
	var focus := Vector3.INF
	var hide_ui := true
	var _t0 := 0
	var _mat: ShaderMaterial = null
	var _rect: ColorRect = null
	var _lab: Label = null
	var _sub: Label = null
	var _ui: Array = []
	var _fs := 0

	func _ready() -> void:
		layer = LAYER
		process_mode = Node.PROCESS_MODE_ALWAYS
		_t0 = Time.get_ticks_msec()
		_mat = ShaderMaterial.new()
		_mat.shader = MANGA
		_mat.set_shader_parameter("sil", 0.0)
		_mat.set_shader_parameter("dim", 0.0)
		_mat.set_shader_parameter("tone", 0.7)
		_mat.set_shader_parameter("hole", 0.16)
		_mat.set_shader_parameter("seed", float(randi() % 64))
		_rect = ColorRect.new()
		_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rect.material = _mat
		add_child(_rect)
		if title != "":
			_lab = _label()
			_lab.text = "\n".join(title.split(""))
		if sub != "":
			_sub = _label()
			_sub.text = "\n".join(sub.split(""))
		if hide_ui:
			_ui = AwakenCine.ui_hide(get_tree())
		_apply(0.0)

	func _label() -> Label:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", UiStyle.brush())
		add_child(l)
		return l

	func _exit_tree() -> void:
		if not _ui.is_empty():
			AwakenCine.ui_restore(_ui)

	func _process(_dt: float) -> void:
		var t := float(Time.get_ticks_msec() - _t0) * 0.001
		if t >= sec + fade:
			queue_free()
			return
		_apply(t)

	func _apply(t: float) -> void:
		var vs := get_viewport().get_visible_rect().size
		var k := 1.0 if t < sec else clampf(1.0 - (t - sec) / maxf(fade, 0.01), 0.0, 1.0)
		# 明暗只翻一次：前四成黑底白线，之后白纸黑线
		var inv := 1.0 if neg and t < sec * 0.4 else 0.0
		var cp := Vector2(0.5, 0.52)
		if focus.is_finite():
			var cam := get_viewport().get_camera_3d()
			if cam != null and not cam.is_position_behind(focus):
				cp = (cam.unproject_position(focus) / vs).clamp(Vector2(0.12, 0.12), Vector2(0.88, 0.88))
		_mat.set_shader_parameter("k", k)
		_mat.set_shader_parameter("invert", inv)
		_mat.set_shader_parameter("lines", k)
		_mat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
		_mat.set_shader_parameter("bars", bars * k)
		_mat.set_shader_parameter("center", cp)
		# 题字：竖排、画面右侧（同觉醒演出 / 神龙降世 / 如来神掌）；小字在它左边低一点
		var ink := Color(0.04, 0.04, 0.05)
		var paper := Color(1.0, 0.99, 0.96) if not aw else Color(1.0, 0.97, 0.88)
		var fg := paper if inv > 0.5 else ink
		var bg := ink if inv > 0.5 else paper
		if _lab != null:
			var fs := int(vs.y * minf(0.2, 0.74 / float(maxi(title.length(), 1))))
			if fs != _fs:
				_fs = fs
				_lab.add_theme_font_size_override("font_size", fs)
				_lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
				_lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
				_lab.size = Vector2(float(fs) * 1.6, vs.y)
			# 落字：头 0.07 秒从大收到位（不是闪）
			var pop := 1.0 + 0.22 * clampf(1.0 - t / 0.07, 0.0, 1.0)
			_lab.pivot_offset = _lab.size * 0.5
			_lab.scale = Vector2.ONE * pop
			_lab.position = Vector2(vs.x * 0.8 - float(fs) * 0.8, 0.0)
			_lab.add_theme_color_override("font_color", Color(fg, k))
			_lab.add_theme_color_override("font_outline_color", Color(bg, k))
		if _sub != null:
			var fs2 := int(vs.y * 0.05)
			_sub.add_theme_font_size_override("font_size", fs2)
			_sub.add_theme_constant_override("line_spacing", -int(float(fs2) * 0.1))
			_sub.add_theme_constant_override("outline_size", maxi(int(float(fs2) * 0.2), 4))
			_sub.size = Vector2(float(fs2) * 1.6, vs.y * 0.5)
			_sub.position = Vector2(vs.x * 0.8 - float(_fs) * 1.5 - float(fs2), vs.y * 0.34)
			_sub.add_theme_color_override("font_color", Color(fg, k))
			_sub.add_theme_color_override("font_outline_color", Color(bg, k))


static func _ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


static func frame(title: String, sub := "", aw := false, opts := {}) -> Variant:
	if not AwakenCine.enabled or DisplayServer.get_name() == "headless" or not _ok():
		return null
	var host: Node = Vfx.root
	var hv: Variant = opts.get("host")
	if hv is Node and is_instance_valid(hv) and (hv as Node).is_inside_tree():
		host = hv
	var fr := Frame.new()
	fr.title = title
	fr.sub = sub
	fr.aw = aw
	fr.sec = maxf(float(opts.get("sec", 0.35)), 0.03)
	fr.fade = maxf(float(opts.get("fade", 0.1)), 0.0)
	fr.neg = bool(opts.get("neg", false))
	fr.bars = float(opts.get("bars", 0.06))
	fr.hide_ui = bool(opts.get("ui", true))
	if opts.get("focus") is Vector3:
		fr.focus = opts["focus"]
	fr.add_to_group(GROUP)
	host.add_child(fr)
	shown += 1
	last = {"title": title, "sec": fr.sec, "neg": fr.neg}
	return fr


static func clear() -> void:
	if not _ok():
		return
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.queue_free()


static func warm_nodes() -> Array:
	return []

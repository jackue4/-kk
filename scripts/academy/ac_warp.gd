extends CanvasLayer
## 穿过超能传送门的转场（2026-12-11）：门的能量一闪 → 载入页 → 载入好了揭开露出新世界。
## 2026-12-17 中间那段换成全游戏共用的关卡载入页（scripts/vivid/load_screen.gd：关卡截图 + 右侧设定讲解 + 右下角百分比），
## 原来的「超能跃迁」数据隧道（transit_scene.gd）和从门口吞满 / 正中开洞的遮罩一起删了（负责人：「参考图一的加载页面」）。整页淡入淡出。
## 盖在 main 的盖场层（level_select.gd，layer 60）上面：这段时间让它底下只垫一块黑（plain），别两层一起画；进度照抄它的（level_ui.progress）。
## 全程按真实时间走。cover(门, 下标) 等到盖满才返回；reveal(成没成) 等图载好、揭开才返回。
## 故意不写 class_name：用 preload 引用。

const SfxLib := preload("res://scripts/sfx.gd")
const LoadScreen := preload("res://scripts/vivid/load_screen.gd")
const T_IN := 0.42
const T_OUT := 0.6
const MIN_HOLD := 1.6          # 盖满后至少看这么久（载得再快也看得清背景和讲解）

var hub: Node
var _root: Control
var _sc: Control               # 载入页
var src: Label                 # 斗法场建场的进度写在这个（藏着的）Label 上（「群修汇聚 n / 36」）
var _load := ""
var _t0 := 0
var _a := 0.0


func _ready() -> void:
	layer = 66
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_sc = LoadScreen.new()
	_root.add_child(_sc)
	_sc.set_process(false)
	src = Label.new()
	src.visible = false
	_root.add_child(src)
	visible = false
	set_process(false)


func _tween() -> Tween:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_ignore_time_scale(true)
	return tw


func _set_a(v: float) -> void:
	_a = v
	_sc.set("cover_a", v)


func _level_ui() -> Node:
	var main: Node = hub.get("main") if hub != null else null
	var lu: Variant = main.get("level_ui") if main != null else null
	return lu as Node if lu is Node else null


## main 的盖场层：我盖着的时候它只垫一块黑
func _plain(on: bool) -> void:
	var lu := _level_ui()
	if lu != null:
		lu.set("plain", on)


func cover(g: Dictionary, i: int) -> void:
	_sc.call("setup", str(g.get("id", "")))
	_sc.set("content_k", 1.0)
	_set_a(0.0)
	_load = ""
	src.text = ""
	visible = true
	set_process(true)
	_sc.set_process(true)
	_plain(true)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := _tween()
	tw.tween_method(_set_a, 0.0, 1.0, T_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await tw.finished
	_t0 = Time.get_ticks_msec()


## ok = false：没进成，马上撤掉
func reveal(ok: bool) -> void:
	if ok:
		var main: Node = hub.get("main")
		var lu := _level_ui()
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 90000:
			await get_tree().process_frame
			var fade: Variant = lu.get("_fade") if lu != null else null
			# 图载好了：main 等帧稳了才开始撤盖场（level_select.settle），这边跟着揭
			var a := (fade as ColorRect).color.a if fade is ColorRect else 0.0
			var here := not bool(hub.get("active"))
			if here and _load == "" and (a < 0.98 or not bool(main.get("_switching"))) and Time.get_ticks_msec() - _t0 > int(MIN_HOLD * 1000.0):
				break
			# 已经确认失败或取消时人仍在大厅，不会满足上面的离厅条件。尽快撤掉门幕，避免盖住重试。
			if not here and _load == "" and main.get("level") == null and not bool(main.get("_switching")):
				break
			if not bool(main.get("_switching")) and Time.get_ticks_msec() - t1 > 4000:
				break
		_sc.set("target", 1.0)
	src.text = ""
	if ok:
		SfxLib.play("hub_warp_out", -5.0)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := _tween()
	tw.tween_method(_set_a, _a, 0.0, T_OUT if ok else 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	visible = false
	set_process(false)
	_sc.set_process(false)
	_sc.call("release")
	_plain(false)


func _process(_dt: float) -> void:
	# 载入那行字：斗法场的进度，或者 main 盖场层上的那行（只用来判断还在不在载）
	var lu := _level_ui()
	var lb: Variant = lu.get("_loading") if lu != null else null
	_load = src.text if src.text != "" else ((lb as Label).text if lb is Label else "")
	# 进度：main 进图时推 level_ui.progress；斗法场没有（负数 = 载入页自己按时间爬）
	if src.text == "" and lu != null:
		_sc.set("target", float(lu.get("progress")))

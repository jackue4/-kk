extends CanvasLayer
## 切关那一层（main.level_ui）：盖场 / 揭场（fade）、载入那行字（set_loading），
## 2026-12-17 起盖场画的是关卡载入页（scripts/vivid/load_screen.gd：关卡截图 + 右侧设定讲解 + 右下角百分比，整页淡入淡出），
## 替换 12-14 的「超能跃迁」数据隧道（负责人：「参考图一的加载页面……处于加载的时候，我不希望还有卡顿的表现」）。
## 接口：fade / set_loading / _fade.color.a 照旧；新增 set_level(图)（盖之前调：挑背景和讲解）、set_progress(0..1)、settle()（揭之前等帧稳）。
## 备战、商店、等级（open_abode）和抽传承、图鉴、魔法这些整屏页（hud.gd 开）都挂在这一层下面。
## 2026-12-10 老的择境卡片页 / 入境页（组队人数 / 携带 / 开始匹配、LEVELS 关卡表、英雄那一排）连代码删了：正式游戏从主城头顶的星球进图。
## mode / team_size 还留着：main._enter_level 读（world = 连常驻世界、solo = 单人进先散房），_join_world 按 team_size 入队。
## 故意不写 class_name：用 preload 引用。

## open_abode 开的两张整屏页，接口都是 closed / close() / _set_tab(页名) / next。页名归哪张见 page_of
const PAGES := {"prep": "res://scripts/loadout/lo_page.gd", "shop": "res://scripts/shop/sh_page.gd"}
const VK := preload("res://scripts/vivid/vk.gd")
const LoadScreen := preload("res://scripts/vivid/load_screen.gd")

var font: Font
var _abode: Control = null        # 开着的那张整屏页
## 进图方式（main._enter_level 读）：world 连常驻世界（进涩谷 / 旧金山时 main 自己设）/ solo 单人进（斗法场，先散房）
var mode := "solo"
var team_size := 1
var _menu: Control                # 2026-12-10 起没有东西再开全屏菜单了（老选关页删了），is_open() / close() 留给调用方
var _fade: ColorRect              # 盖了多少记在它的 color.a 上（main / 自检 / 传送门转场都读这个）；自己不画，画的是 _scene
var _loading: Label               # 载入那行字只存在这里（藏着）；传送门转场也来读它
var _scene: Control               # 关卡载入页（load_screen.gd）
var progress := -1.0              # 进度 0..1（main 进图时一段段推；负数 = 不知道，载入页按时间慢慢爬）。传送门转场（ac_warp）也读它
var progress_cap := -1.0          # 这一段最多能自己爬到哪（一段很长、进度给不细时，数字别停住不动）
var _lvl := ""                    # 这次盖场是进哪张图（set_level）；空 = 只是一块黑 + 右下角进度（再起 / 回学院 / 开机预热）
var _content := 0.0               # 背景 + 讲解显了多少
## 传送门转场（academy/ac_warp.gd）自己在上面盖了一整层同样的场景：这时底下只垫回一块黑，别两层一起画。置回 false 后要等这次盖场完全揭开才换回来
var plain := false
var _plain_on := false
var _prev_a := 0.0
var _last_us := 0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade = ColorRect.new()
	_fade.color = Color(0.035, 0.04, 0.07, 0.0)      # 黑场：压一点墨蓝（和晴空漫画的墨色同调），alpha 由 fade() / main.gd 管

	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.self_modulate.a = 0.0      # 不画（鼠标照挡）；画面交给 _scene
	add_child(_fade)
	_scene = LoadScreen.new()
	_scene.visible = false
	add_child(_scene)
	_scene.set_process(false)
	_loading = Label.new()
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.add_theme_font_override("font", VK.title())
	_loading.add_theme_font_size_override("font_size", 36)
	_loading.add_theme_color_override("font_color", VK.WHITE)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_loading.grow_vertical = Control.GROW_DIRECTION_BOTH
	_loading.visible = false      # 只当存字的地方（传送门转场 / 自检读它）；载入页不画这行字
	add_child(_loading)
	_last_us = Time.get_ticks_usec()


## 每帧把盖场的程度（_fade.color.a）翻成载入页的不透明度。main 有几处直接写 _fade.color.a（开机 / 新号直进涩谷），所以这里是读、不是在 fade() 里推
func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.25)
	_last_us = us
	var a := _fade.color.a
	if plain:
		_plain_on = true
	elif a <= 0.001:
		_plain_on = false
	_fade.self_modulate.a = 1.0 if _plain_on else 0.0
	# 全透明也会整屏混合一遍，手机上每帧白花 0.7 毫秒（2026-12-26 黑鲨 4S）。只让渲染端跳过，节点照样可见、照样挡鼠标
	RenderingServer.canvas_item_set_visible(_fade.get_canvas_item(), _plain_on)
	if a <= 0.001 and _prev_a > 0.001:
		_lvl = ""            # 揭完了：这次盖场结束，背景图放掉
		_content = 0.0
		progress = -1.0
		progress_cap = -1.0
		_scene.call("release")
	_prev_a = a
	# 盖着黑场（开机预热 / 从关卡回学院）又不是进图：顺手把下一次进图的载入页读好、画一遍（见 load_screen.prime）
	if a >= 0.99 and _lvl == "" and not _plain_on and not bool(_scene.call("primed")):
		_scene.call("prime")
	# 有图（set_level 过）才显背景 + 讲解；盖着期间一直显着（main 揭之前先把载入字收了，不能跟着字走）
	var want := 1.0 if _lvl != "" else 0.0
	_content = move_toward(_content, want, dt / 0.25)
	var show := not _plain_on and a > 0.001
	if show != _scene.visible:
		_scene.visible = show
		_scene.set_process(show)
	if not show:
		return
	_scene.set("cover_a", a)
	_scene.set("content_k", _content)
	_scene.set("target", progress)
	_scene.set("cap", progress_cap)


## 这次盖场是进哪张图（main._enter_level 在盖之前调）：挑背景、讲解
func set_level(id: String) -> void:
	_lvl = id
	progress = 0.0
	progress_cap = 0.04
	_scene.call("setup", id)


## p = 现在到哪了；cap = 这一段做完时到哪（载入页在 p 和 cap 之间按时间慢慢爬，下一段的 set_progress 再往前推）
func set_progress(p: float, cap := -1.0) -> void:
	progress = maxf(progress, clampf(p, 0.0, 1.0))
	progress_cap = maxf(progress, clampf(cap, 0.0, 1.0))


## 揭开之前：进度走满，再等新场景连着几帧不卡（第一次画到的着色器 / 贴图都压在盖场底下编完），最多等 max_s 秒。
## 盖着的时候 3D 照常在画，所以这几帧就是在盖场后面把要现编的东西先画一遍
func settle(max_s := 2.0) -> void:
	set_progress(1.0)
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var calm := 0
	# PF-182：弱机正常一帧就超过 40 毫秒，按绝对值永远等不到「不卡」，每次进图白等满 max_s。改成和这段里最快的一帧比。
	var best := 1 << 30
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		best = mini(best, now - last)
		calm = calm + 1 if now - last < maxi(40000, best * 5 / 4) else 0
		last = now
		if calm >= 6 and float(_scene.get("shown")) >= 0.999:
			return


func is_open() -> bool:
	return _menu != null


## 2026-11-24 F_ui：画面这会儿是亮的（没开选关、没在黑场里）—— hud.gd 在主城里排的提示（段位题字 / 离线结算 / 新号引导）等到这时才说
func is_clear() -> bool:
	return _menu == null and _fade.color.a < 0.05


func fade(to_alpha: float, dur: float) -> void:
	# 2026-11-21 QA BUG-01：黑场盖着的时候吃掉点击（以前一直是 IGNORE，载入黑场里点击会落到下面主城的洞府按钮上）
	if to_alpha > 0.0:
		_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade, "color:a", to_alpha, dur)
	await tw.finished
	if to_alpha <= 0.0:
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 进图时的那行载入字（「涩谷 · 正在接入世界 …」「涩谷 · 载入中」）。空 = 收起。
## 2026-12-17：载入页不画这行字（参考图的构图里没有），只存着给传送门转场 / 自检 / 日志读
func set_loading(text: String) -> void:
	_loading.text = text


func close() -> void:
	if _menu == null:
		return
	if is_instance_valid(_abode):
		_abode.queue_free()
	_menu.queue_free()
	_menu = null
	get_tree().paused = false


func _unhandled_input(e: InputEvent) -> void:
	if _menu == null or is_instance_valid(_abode):
		return
	if e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## 叫得出的页名归哪张：shop、shop:blade 是商店，别的（prep、stash、rank、grow:hualong…）都在备战
static func page_of(tab: String) -> String:
	return "shop" if tab.get_slice(":", 0) == "shop" else "prep"


## 右上角的备战 / 商店、学院里的摊位、手机里的等级都走这里（暂停、鼠标由 hud._open_abode 管）
func open_abode(tab := "prep") -> void:
	if is_instance_valid(_abode):
		return
	var k := page_of(tab)
	var scr: GDScript = load(str(PAGES[k]))
	set_meta("keep_" + k, scr)      # 脚本读过就一直留着，下次点不用再读
	_abode = scr.new()
	_abode.set("font", font)
	add_child(_abode)
	_abode.call("_set_tab", tab)

extends Control
## 上古传承（2026-11-26）：主城右上「传承」圆钮打开的全屏独立页（设计 / 接口：_tasks/inherit/DESIGN.md §七）。
## 用户原话：「果实在游戏内叫上古传承，单独新增一个 ui 入口系统，管理已有的传承」；参考图一（Roblox 武器页）
## 「背景是虚化的场景，中间是传承的 icon……写一些炫酷的 shader，参考小丑牌」「左侧是传承的类型……最右侧是传承的技能描述」。
##
## 这里是壳：虚化场景做底（开页那一下离屏拍一张主城、糊开，拍完主视口 disable_3d，照 hero_select_ui.gd）、暂停树、Esc / 返回关；
## 顶栏 = 返回 + 材料 / 碎片数量；底栏 = 图鉴 / 养成 / 启灵 / 炼化 四个页签（启灵、炼化有红点）；中间挂一张页。
## 页是独立脚本（PAGES），约定同 meta_ui：
##   var shell / var arg（开页时给的参数，一般是传承 id）/ func layout(us: Vector2) / func enter() / func refresh()（可选 goto(arg)）
## 页能用的壳接口：
##   toast(text, col) / warn(text) / confirm(text, yes, on_yes) / sfx(name, db, pitch) / click() / refresh_top(animate) / card_tex(id) /
##   open_page(key, arg) / content_rect() / ui_size() / set_focus(pos, col, rays, radius) / burst(pos, col, n, speed) / flash(col, a) /
##   shake(amp) / to_ui(ctrl, local) / ordered(filter) / new_card(w)，以及 sel_id（各页共用的「当前这一枚」）、filter（图鉴的类型筛选）、touch。
## 样式小函数（静态，页里 preload 这个脚本直接用）：btn(text, w, h, kind, fs) / box(...) / label(...) / outlined(...) /
##   copies_tag(id, fs) + update_copies_tag(p, id)（2026-11-27 消耗品：「灵丹 ×N」份数小牌，0 份发灰，DESIGN §十三）。
## 画面窄于 1500 宽 / 820 高时整块缩小（k = min(1, w/1500, h/820)），不放大；手机：字 ≥ 21、按钮 ≥ 58 高、能点的地方 ≥ 88。
## fix 轮：触屏时返回钮 / 页签 / 各页按钮都加高到 88（th()）；页忙着演出时（set_busy）返回钮锁住，Esc / 返回先问页的 on_back()
##   （启灵 / 炼化演出中 = 直接看结果，不关页）；全屏的几层底合并（压暗烘进虚化背景、两层暗角合成一张）；关页时放掉贴图 / 音效缓存；
##   开页时 Engine.time_scale 先拨回 1（暂停时 Combat.tick 不走，慢动作里开页整页会跟着慢）。
## 打开：open(host, pause := true, key := "codex", arg := "")（host 一般是 level_select.gd 那一层）。自检：_tasks/inherit/ui_test.gd。
## 故意不写 class_name。

signal closed

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Sfx := preload("res://scripts/sfx.gd")
# 2026-12-08 晴空漫画（_tasks/vivid/STYLE.md、ROSTER_PAGES.md）：顶栏 / 页签 / 提示条换新风格，养成页铺亮底
const VK := preload("res://scripts/vivid/vk.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKBg := preload("res://scripts/vivid/vk_bg.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
## 2026-12-08 晚：「质感不够，不要用这种直角，做点倒角，圆润一点……将整体质感提升一下」→ 顶栏 / 页签 / 数量牌 / 提示条换圆润画法（vk_soft.gd）
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")

const SELF_PATH := "res://scripts/inherit/inherit_ui.gd"
## 页：key → 脚本（启灵 / 炼化 由下一位做；现在是只摆一张正中卡的占位页）
const PAGES := {
	"codex": "res://scripts/inherit/page_codex3d.gd",    # 2026-11-30 起是一本 3D 的古卷；老的 2D 轮播页 page_codex.gd 带 --codex2d 还能开（见 open_page）
	"grow": "res://scripts/inherit/page_grow.gd",
	"draw": "res://scripts/inherit/page_draw3d.gd",      # 2026-11-30 起是 3D 星界版；老的 2D 立绘版 page_draw.gd 带 --draw2d 还能开（见 open_page）
	"forge": "res://scripts/inherit/page_forge.gd",
}
## 2026-11-30 第二轮：启灵不在页签里了（用户：「启灵作为一个单独的抽卡页进去，独立开」）——主城右上另有一颗「启灵」圆钮（open_draw），
## 图鉴 / 养成里的「去启灵」还是 open_page("draw")：开出来同样没有顶栏和页签，关掉回原来那页（leave_draw）
## 2026-11-30 第三轮：图鉴也不在页签里了（用户：「图鉴也作为一个独立的入口，未来会在这里新增其它类型的图鉴」）——主城右上另有一颗「图鉴」圆钮（open_codex）：
## 只有返回钮（没有材料牌和页签），书占满屏；书里点「养成」/「去启灵」照旧 open_page，返回 = 回到书。「传承」那颗开的是 养成 / 炼化。
const TABS := [["grow", "养成"], ["forge", "炼化"]]
const SND_DIR := "res://assets/audio/inherit/"
const BAR_H := 96.0              # 顶栏
## 2026-12-08 页签从底栏挪到顶栏（返回钮右边），底下不再占一整条：DOCK_H 只是内容区离屏幕底的留白。
## 用户：「将魔法界面，技能界面，也重构一下布局……」——参考图里页签都在顶上 / 侧边，底下留给内容
const DOCK_H := 22.0
const MARGIN := 28.0
const TAB := Vector2(178.0, 64.0)        # 顶栏里的斜块页签；触屏时高 84（_tab_sz，顶栏 96 高里放得下）
const BG_H := 216
const BG_PITCH := 7.0
const INK := Color(0.045, 0.04, 0.055)

# ---- 配色（小丑牌式的「厚」：实色块 + 底下一道深色唇边，按下去唇边变薄）----
const TEXT := Color(0.97, 0.95, 0.9)
const TEXT_DIM := Color(0.74, 0.72, 0.68)
const GOLD := Color(1.0, 0.8, 0.38)
const RED := Color(0.86, 0.26, 0.2)
const JADE := Color(0.25, 0.7, 0.56)
const SLATE := Color(0.17, 0.165, 0.2)
const PANEL := Color(0.075, 0.07, 0.09, 0.84)
const BAD := Color(1.0, 0.5, 0.42)

var manage_pause := true
var solo := false                # 只开启灵这一页（主城的「启灵」入口）：关页 = 关整个界面
var _prev_key := ""              # 进启灵页之前在哪一页（从传承里进去的，关掉回这儿）
var _stack: Array[String] = []   # 从哪几页一路进到启灵 / 图鉴这类单独的页的（关掉一层回一层）
var _returning := false
var _chrome := true              # 顶栏 / 页签在不在（启灵页自己管整屏）
var sel_id := ""                 # 各页共用的「当前这一枚」
var filter := "all"              # 图鉴的类型筛选（养成页左右翻也按这个顺序）
var touch := false
var lite := false
var page: Control
var _key := ""
var _start_key := "grow"
var _start_arg := ""
var _closing := false
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _hid_3d := false
var _bg_ready := false
var _t := 0.0

var _bg: TextureRect
var _mood: TextureRect
var _rays: TextureRect
var _motes: Control
var _ui: Control
var _host: Control
var _bar: Control
var _back: Button                # 老的圆返回钮：只给单开的图鉴（3D 古卷，不换皮）用
var _back_v: Button              # 晴空漫画的墨色斜切「返回」：养成 / 炼化
var _lite: Control               # 亮底（VKBg）：养成页开、别的页关（淡入淡出）
var _lite_on := false
var _counters: HBoxContainer
var _shard_box: PanelContainer      # 顶栏的五阶碎片牌（§十八）
var _apex_cells := {}             # 帝阶碎片格（品阶 → 那一格）：一颗都没有时不占顶栏（_sync_apex_cells）
var _mat_labs := {}              # 材料 / 碎片 → Label
var _mat_vals := {}
var _tabbar: Control
var _tabs: Array[Button] = []
var _fx: Control
var _flash: ColorRect
var _toast: PanelContainer
var _toast_lab: Label
var _toast_n := 0
var _modal: Control
var _modal_yes: Button
var _dots := {}                  # 页签红点（codex 有新得 / draw 够启灵），refresh_top 和每 0.7 秒刷一次
var _dots_t := 0.0
var _snd: Array[AudioStreamPlayer] = []
var _snd_i := 0
static var _snd_cache := {}
var _tab_sz := TAB
var _dock_h := DOCK_H
# 网络等待与可跳过的演出分开，避免等待时返回或重复操作。
var _waiting_inherit := false
var _busy := false               # 页在演出（启灵 / 炼化）：返回钮锁着、页签不让点
var _was_ts := 1.0
var _vig: TextureRect

var _focus := Vector2(800, 450)
var _focus_col := Color(0.6, 0.7, 0.9)
var _focus_col_t := Color(0.6, 0.7, 0.9)
var _focus_rays := 0.0
var _focus_rays_t := 0.0
var _focus_r := 560.0
var _par := Vector2.ZERO
var page_par := 0.0              # 页给的背景视差（图鉴：跟着轮播挪一点）
var _page_par := 0.0
var _shake := 0.0
var _parts: Array = []           # 粒子 [pos, vel, life, max, col, size, spin, kind]
var _mote_pts: Array = []


## 打开。host = 挂在谁下面（主城里是 level_select.gd 那一层）；pause = 自己暂停树、放鼠标，关掉时恢复；key / arg = 先开哪页、给它的参数
static func open(host: Node, pause := true, key := "grow", arg := "") -> Control:
	var scr: GDScript = load(SELF_PATH)
	var ui: Control = scr.new()
	ui.set("manage_pause", pause)
	ui.set("_start_key", key if PAGES.has(key) else "grow")
	ui.set("_start_arg", arg)
	host.add_child(ui)
	return ui


## 单开启灵页（主城右上的「启灵」圆钮）：没有顶栏 / 页签，页上自己的关闭钮 = 关整个界面
static func open_draw(host: Node, pause := true) -> Control:
	var scr: GDScript = load(SELF_PATH)
	var ui: Control = scr.new()
	ui.set("manage_pause", pause)
	ui.set("solo", true)
	ui.set("_start_key", "draw")
	host.add_child(ui)
	return ui


## 单开图鉴（主城右上的「图鉴」圆钮）：只有返回钮，书占满屏；返回 = 关整个界面（从书里去了养成 / 启灵的，返回先回到书）
static func open_codex(host: Node, pause := true, arg := "") -> Control:
	var scr: GDScript = load(SELF_PATH)
	var ui: Control = scr.new()
	ui.set("manage_pause", pause)
	ui.set("solo", true)
	ui.set("_start_key", "codex")
	ui.set("_start_arg", arg)
	host.add_child(ui)
	return ui


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("inherit_ui")      # 音频导演认它换抽卡 / 图鉴的曲子（audio_director.gd）
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	var th := Theme.new()
	th.default_font = UiStyle.kai()
	th.default_font_size = 22
	theme = th
	lite = Vfx.lite
	touch = OS.get_cmdline_user_args().has("--touch") or DisplayServer.is_touchscreen_available()
	Card.touch_mode = touch
	if touch:
		_tab_sz = Vector2(TAB.x, 84.0)
	if manage_pause:
		_was_paused = get_tree().paused
		_was_mouse = Input.mouse_mode
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# 树暂停时 Combat.tick（把 Engine.time_scale 拨回 1 的那个）不走：慢动作里开页，整页的补间 / 演出都会跟着慢
		_was_ts = Engine.time_scale
		Engine.time_scale = 1.0
	var prof := OS.get_cmdline_user_args().has("--inh-prof")
	var t0 := Time.get_ticks_usec()
	Store.data()            # 第一次读到时发见面礼（化龙 + 仙缘材料）
	sel_id = _start_arg if Defs.has(_start_arg) else Store.equipped()
	if sel_id == "":
		var o := ordered("all")
		sel_id = str(o[0]) if not o.is_empty() else ""
	_build_back()
	var t1 := Time.get_ticks_usec()
	_build_ui()
	var t2 := Time.get_ticks_usec()
	resized.connect(_layout)
	_layout()
	_capture_bg()
	refresh_top(false)
	var t3 := Time.get_ticks_usec()
	open_page(_start_key, _start_arg)
	if prof:
		print("[inh-prof] 底 %.1f ms  顶栏/底栏 %.1f ms  布局/拍背景 %.1f ms  开页 %.1f ms" % [float(t1 - t0) * 0.001, float(t2 - t1) * 0.001, float(t3 - t2) * 0.001, float(Time.get_ticks_usec() - t3) * 0.001])
	if OS.has_feature("web"):
		_register_samples.call_deferred()
	# 进场：整块淡入，顶栏从上落下、底栏从下升起
	modulate.a = 0.0
	MetaKit.tween(self).tween_property(self, "modulate:a", 1.0, 0.2)
	var by := _bar.position.y
	_bar.position.y = by - 70.0
	MetaKit.tween(_bar).tween_property(_bar, "position:y", by, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var ty := _tabbar.position.y
	_tabbar.position.y = ty - 90.0      # 页签在顶栏里了：跟着顶栏从上面落下来
	MetaKit.tween(_tabbar).tween_property(_tabbar, "position:y", ty, 0.42).set_delay(0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _exit_tree() -> void:
	_restore()
	# 关页：图标 / 卡背 / 音效的缓存放掉（网页上 wasm 堆只涨不缩；下次开页再读）
	_tex_cache.clear()
	_snd_cache.clear()
	Card.release_statics()


func _restore() -> void:
	if _hid_3d:
		_hid_3d = false
		var rv := get_viewport()
		if rv != null:
			rv.disable_3d = false
	if manage_pause:
		manage_pause = false
		var tree := get_tree()
		if tree != null:
			tree.paused = _was_paused
		Input.mouse_mode = _was_mouse
		if absf(Engine.time_scale - 1.0) < 1e-4:
			Engine.time_scale = _was_ts


func close() -> void:
	if _closing:
		return
	_closing = true
	var t := MetaKit.tween(self)
	t.tween_property(self, "modulate:a", 0.0, 0.14)
	t.tween_callback(func() -> void:
		_restore()
		closed.emit()
		queue_free())


# ====================================================================
# 底：虚化的场景 + 品阶色的一团光 + 放射光 + 暗角 + 浮尘
# ====================================================================

func _cover(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


## 全屏的底（fix 轮合并过：原来是 墨色底 + 虚化背景 + 压暗 + 两层暗角 七八层整屏混合）：
##   虚化背景（压暗直接烘进图里，不透明）→ 品阶色的一团光 → 放射光（看不见时不画）→ 一张合好的暗角 → 浮尘
func _build_back() -> void:
	_bg = _cover(MetaKit.grad_tex([[0.0, _dimmed(Color(0.14, 0.13, 0.22))], [0.6, _dimmed(Color(0.3, 0.26, 0.36))], [1.0, _dimmed(Color(0.12, 0.11, 0.14))]], Vector2(0.5, 0.0), Vector2(0.5, 1.0)))
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_mood = _cover(MetaKit.grad_tex([[0.0, Color(1, 1, 1, 0.62)], [0.35, Color(1, 1, 1, 0.22)], [1.0, Color(1, 1, 1, 0.0)]], Vector2(0.5, 0.5), Vector2(1.0, 0.5), true))
	_rays = _cover(load("res://assets/inherit/rays.png") as Texture2D if ResourceLoader.exists("res://assets/inherit/rays.png") else null)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_rays.material = add
	_rays.modulate.a = 0.0
	_rays.visible = false
	_vig = _cover(_vignette_tex())
	_vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motes = Control.new()
	_motes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_motes.material = add
	_motes.draw.connect(_draw_motes)
	add_child(_motes)
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	for i in (18 if Vfx.lite else 36):
		_mote_pts.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.6, 2.6), rng.randf_range(0.02, 0.06)))
	# 2026-12-08 亮底（晴空漫画）：浅灰蓝网格 + 一大块蓝斜块 + 水印，盖在虚化背景上（base_a 留一点透，主城的糊影隐约透出来）。
	# 养成页开（set_lite），炼化 / 图鉴照旧是暗的虚化底：换页时这一层淡入淡出，不跟着页滑
	_lite = VKBg.new()
	_lite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lite.set("base_a", 0.9)
	_lite.set("corner_deco", false)
	_lite.set("code", "LEGACY // GROWTH")
	_lite.modulate.a = 0.0
	_lite.visible = false
	add_child(_lite)
	_lite.set_process(false)


## 压暗（原来是盖在虚化背景上的一整屏 INK × 0.56）直接烘进颜色里
static func _dimmed(c: Color) -> Color:
	return c.lerp(INK, 0.56)


## 两层暗角（上下一道竖的 + 四角一圈）合成一张小图（拉伸铺满）：一整屏混合层就只剩一层
static func _vignette_tex() -> Texture2D:
	var w := 96
	var h := 54
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var vs := [[0.0, 0.78], [0.16, 0.12], [0.8, 0.12], [1.0, 0.86]]
	for y in h:
		var v := (float(y) + 0.5) / float(h)
		var a1 := 0.0
		for i in vs.size() - 1:
			var p0: Array = vs[i]
			var p1: Array = vs[i + 1]
			if v >= float(p0[0]) and v <= float(p1[0]):
				a1 = lerpf(float(p0[1]), float(p1[1]), (v - float(p0[0])) / maxf(float(p1[0]) - float(p0[0]), 1e-4))
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var d := Vector2(u - 0.5, v - 0.5).length() / 0.6727
			var a2 := 0.7 * clampf((d - 0.6) / 0.4, 0.0, 1.0)
			img.set_pixel(x, y, Color(INK, 1.0 - (1.0 - a1) * (1.0 - a2)))
	return ImageTexture.create_from_image(img)


## 拍一张当前场景糊开当背景，拍完把主视口的 3D 关掉（做法同 hero_select_ui.gd）
func _capture_bg() -> void:
	var rv := get_viewport()
	var cam := rv.get_camera_3d() if rv != null else null
	if cam == null or rv.disable_3d:
		_bg_ready = true
		return
	var vs := size
	var w := clampi(int(roundf(float(BG_H) * vs.x / maxf(vs.y, 1.0))), 64, 1024)
	var sv := SubViewport.new()
	sv.size = Vector2i(w, BG_H)
	sv.world_3d = rv.find_world_3d()
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(sv)
	var c := Camera3D.new()
	c.fov = cam.fov
	c.near = cam.near
	c.far = cam.far
	c.environment = cam.environment
	c.attributes = cam.attributes
	c.cull_mask = cam.cull_mask
	sv.add_child(c)
	var xf := cam.global_transform
	var fwd := -xf.basis.z
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
	xf.basis = Basis(Vector3.UP, atan2(-flat.x, -flat.z)) * Basis(Vector3.RIGHT, deg_to_rad(BG_PITCH))
	var scene := get_tree().current_scene
	var pv: Variant = scene.get("player") if scene != null else null
	if is_instance_valid(pv) and pv is Node3D:
		xf.origin = (pv as Node3D).global_position + Vector3(0.0, 3.2, 0.0) + flat * 1.2
	c.global_transform = xf
	c.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(sv) or _closing or not is_inside_tree():
		return
	var img := sv.get_texture().get_image()
	sv.queue_free()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		img.shrink_x2()
		img.shrink_x2()
		img.resize(w, BG_H, Image.INTERPOLATE_CUBIC)
		# 压暗烘进图里（原来那一整屏半透明的 INK 不要了）：盖一层 INK × 0.56（原生的 blend_rect，别在脚本里逐字节算）
		img.convert(Image.FORMAT_RGBA8)
		var ov := Image.create(w, BG_H, false, Image.FORMAT_RGBA8)
		ov.fill(Color(INK, 0.56))
		img.blend_rect(ov, Rect2i(0, 0, w, BG_H), Vector2i.ZERO)
		img.convert(Image.FORMAT_RGB8)
		_bg.texture = ImageTexture.create_from_image(img)
	_bg_ready = true
	if rv != null and not rv.disable_3d:
		rv.disable_3d = true
		_hid_3d = true


func _draw_motes() -> void:
	var vs := size
	var spr: Texture2D = _tex("res://assets/inherit/glow.png")
	for m: Vector4 in _mote_pts:
		var y := fposmod(m.y - _t * m.w, 1.0)
		var x := m.x + sin(_t * 0.4 + m.y * 9.0) * 0.012
		var p := Vector2(x * vs.x, y * vs.y)
		var a := 0.32 * sin(y * PI)
		var s := m.z * 7.0
		var col := Color(_focus_col.lerp(Color.WHITE, 0.5), a)
		if spr != null:
			_motes.draw_texture_rect(spr, Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), false, col)
		else:
			_motes.draw_circle(p, s * 0.3, col)


# ====================================================================
# 顶栏 / 底栏 / 页的容器 / 特效层
# ====================================================================

func _build_ui() -> void:
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_host = Control.new()
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_host)
	# ---- 顶栏：返回 + 材料 / 碎片 ----
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_bar)
	_back = MetaKit.round_button("meta_icon_back", 88.0 if touch else 68.0)
	_back.pressed.connect(func() -> void:
		click()
		if _page_back():
			return
		_go_back())
	_bar.add_child(_back)
	# 2026-12-08：养成 / 炼化用墨色斜切「返回」（和主城别的页同一颗）；单开的图鉴还用上面那颗老圆钮
	_back_v = VKSoftButton.make("返回", 156.0, 80.0 if touch else 62.0, "ink", 26)
	_back_v.set("icon_name", "back")
	_back_v.pressed.connect(func() -> void: _back.pressed.emit())
	_bar.add_child(_back_v)
	_counters = HBoxContainer.new()
	_counters.add_theme_constant_override("separation", 10)
	_counters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(_counters)
	for m: Array in Defs.MATS:
		_counters.add_child(_counter(str(m[0]), Defs.mat_tex(str(m[0])), Color(1, 1, 1), 46.0))
	# §十八：碎片回到五阶——顶栏一块碎片牌里并排五个（凡 灵 玄 天 神：本阶图标 + 本阶色的数），key s0..s4（页里飞碎片 / show_count 认这个）；
	# "shard" 指到整块牌子的中间（老调用方 / 不分阶的地方）。手机上图标和数都收窄一点
	var shard_box := PanelContainer.new()
	var sbs := _chip_box()
	sbs.content_margin_left = 12.0
	sbs.content_margin_right = 16.0
	sbs.content_margin_top = 2.0
	sbs.content_margin_bottom = 2.0
	shard_box.add_theme_stylebox_override("panel", sbs)
	shard_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 0 if touch else 4)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shard_box.add_child(sh)
	for t in Defs.TIERS.size():
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.tooltip_text = Defs.shard_name(t)
		cell.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				click()
				toast("%s ×%d　合成一份%s传承要 %d\n%s" % [Defs.shard_name(t), Store.shards(t), Defs.tier_name(t), int(Defs.SYNTH_COST[t]), shard_src(t)], Defs.shard_col(t)))
		sh.add_child(cell)
		if no_draw(t):
			_apex_cells[t] = cell
		var ic := TextureRect.new()
		ic.texture = Defs.shard_icon(t)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(34, 46) if touch else Vector2(38, 46)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(ic)
		var l := VK.label("0", 25 if touch else 26, _num_col(t), true)
		l.custom_minimum_size = Vector2(34 if touch else 40, 0)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(l)
		_mat_labs["s%d" % t] = l
	_shard_box = shard_box
	_counters.add_child(shard_box)
	_sync_apex_cells()
	# ---- 底栏：四个页签 ----
	_tabbar = Control.new()
	_tabbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_tabbar)
	for i in TABS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = _tab_sz
		b.size = _tab_sz
		for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		b.draw.connect(_draw_tab.bind(b, i))
		b.pressed.connect(func() -> void:
			if _busy:
				return
			click(1.1)
			open_page(str(TABS[i][0])))
		MetaKit.press_fx(b)
		b.set_meta("lift", 0.0)
		_tabbar.add_child(b)
		_tabs.append(b)
	# ---- 特效层（加色）/ 闪屏 / 提示条 ----
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = add
	_fx.draw.connect(_draw_fx)
	_ui.add_child(_fx)
	_flash = ColorRect.new()
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_flash.material = add
	_flash.visible = false            # 只在闪的那一下画（不然一整屏透明的混合层每帧白画）
	add_child(_flash)
	_toast = PanelContainer.new()
	# 2026-12-08 晚：墨色圆角条 + 左边一道黄绿 + 羽化软影（亮底 / 暗底上都看得清）
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color(VK.INK, 0.95)
	ts.set_corner_radius_all(20)
	ts.corner_detail = 8
	ts.anti_aliasing = true
	ts.border_color = VK.LIME
	ts.border_width_left = 6
	ts.shadow_color = Color(0.05, 0.07, 0.16, 0.32)
	ts.shadow_size = 16
	ts.shadow_offset = Vector2(0, 7)
	ts.content_margin_left = 32.0
	ts.content_margin_right = 30.0
	ts.content_margin_top = 10.0
	ts.content_margin_bottom = 12.0
	_toast.add_theme_stylebox_override("panel", ts)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast_lab = VK.label("", 25, VK.WHITE)
	_toast.add_child(_toast_lab)
	_ui.add_child(_toast)
	for i in 5:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_snd.append(p)


## 一块数量牌：图标 + 数字（材料）
func _counter(key: String, tex: Texture2D, tint: Color, ic_s: float) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _chip_box()
	s.content_margin_left = 12.0
	s.content_margin_right = 22.0
	s.content_margin_top = 2.0
	s.content_margin_bottom = 2.0
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.tooltip_text = Defs.mat_name(key)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var ic := TextureRect.new()
	ic.texture = tex
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(ic_s, ic_s)
	ic.modulate = tint
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := VK.label("0", 27, VK.INK, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.custom_minimum_size = Vector2(44, 0)
	h.add_child(l)
	_mat_labs[key] = l
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			click()
			toast("%s ×%d\n%s" % [Defs.mat_name(key), Store.mat(key), str(Defs.MAT_SRC.get(key, ""))]))
	return p


## 顶栏数量牌的底（12-08 晚圆润版）：白色胶囊 + 一圈淡边 + 羽化软影
func _chip_box() -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.bg_color = VK.WHITE
	sb.set_corner_radius_all(26)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	sb.border_color = VKSoft.EDGE
	sb.set_border_width_all(1)
	sb.shadow_color = VKSoft.SHADOW
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 5)
	return sb


## 顶栏碎片数的颜色：本阶色压深一点（白底上看得清）；凡阶本色近白 → 石板灰，帝阶 → 深粉
static func _num_col(t: int) -> Color:
	if t <= 0:
		return Color("5d6679")
	if no_draw(t):
		return VK.PINK_D
	return Defs.shard_col(t).darkened(0.3)


## 页签（顶栏里，返回钮右边；12-08 晚圆润版）：圆角胶囊。选中 = 墨色釉面白字 + 底下一颗黄绿小点 + 软影；没选中 = 白面淡边 + 软影
func _draw_tab(b: Button, i: int) -> void:
	var key := str(TABS[i][0])
	var sel := key == _key
	var mode := b.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	var u := clampf(float(b.get_meta("lift", 0.0)) / 10.0, 0.0, 1.0)      # 选中补间 0 → 1（_process 里滑）
	var k := VKSoft.K
	var r := Rect2(Vector2(4, 2), b.size - Vector2(8, 12))
	if down:
		r.position.y += 2.0
	var rad := minf(r.size.y * 0.5, 30.0)
	if sel:
		VKSoft.shadow(b, r, rad, k, 14.0, Color(0.05, 0.07, 0.16, 0.3 + 0.1 * u), Vector2(0, 6))
		VKSoft.face(b, r, rad, k, VK.INK2.lightened(0.06), VK.INK, 0.1)
		var dc := Vector2(r.get_center().x - r.size.y * k * 0.5, r.end.y - 8.0)
		VKSoft.soft(b, dc, Vector2(14, 8) * u, Color(VK.LIME, 0.6))
		b.draw_circle(dc, 3.5 * u, VK.LIME, true, -1.0, true)
	else:
		VKSoft.shadow(b, r, rad, k, 10.0, VKSoft.SHADOW, Vector2(0, 4))
		VKSoft.face(b, r, rad, k, VK.WHITE if not hot else Color("f3f6ff"), Color("eef1f7"), 0.0, VKSoft.EDGE)
	var f := VK.title()
	var fs := 30 if sel else 28
	var txt := str(TABS[i][1])
	var tw := VK.text_w(f, txt, fs)
	var isz := 34.0
	var x0 := r.get_center().x - (tw + isz + 8.0) * 0.5
	var cy := r.get_center().y - (2.0 if sel else 0.0)
	var fg := VK.WHITE if sel else VK.INK
	if key == "grow":
		VKIcons.draw(b, "up", Rect2(Vector2(x0, cy - isz * 0.5), Vector2(isz, isz)), fg, VK.LIME if sel else VK.PINK)
	else:
		_draw_tab_icon(b, key, Vector2(x0 + isz * 0.5, cy), isz, true)
	VK.text(b, f, txt, x0 + isz + 8.0, cy, fs, fg)
	# 红点：图鉴 = 有新得的；启灵 = 材料够抽
	if bool(_dots.get(key, false)):
		var c := Vector2(r.end.x - 10.0, r.position.y + 6.0)
		var pr := 9.0 + 1.6 * sin(_t * 6.0)
		b.draw_circle(c, pr + 2.5, VK.WHITE, true, -1.0, true)
		b.draw_circle(c, pr, VK.RED, true, -1.0, true)


func _draw_tab_icon(b: Button, key: String, c: Vector2, s: float, sel: bool) -> void:
	var a := 1.0 if sel else 0.75
	match key:
		"codex":
			var bk := _tex("res://assets/inherit/card_back.png")
			if bk != null:
				for k in 2:
					var rot := -0.28 + 0.3 * float(k)
					b.draw_set_transform(c + Vector2(-4.0 + 8.0 * float(k), 0.0), rot, Vector2.ONE)
					b.draw_texture_rect(bk, Rect2(Vector2(-s * 0.3, -s * 0.45), Vector2(s * 0.6, s * 0.9)), false, Color(1, 1, 1, a))
				b.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"grow":
			var col := Color(GOLD, a)
			b.draw_arc(c, s * 0.36, PI * 0.75, PI * 2.25, 24, Color(0, 0, 0, 0.5), 7.0, true)
			b.draw_arc(c, s * 0.36, PI * 0.75, PI * 2.25, 24, col, 4.0, true)
			b.draw_line(c + Vector2(0, s * 0.18), c + Vector2(0, -s * 0.2), col, 4.0, true)
			b.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.15, -s * 0.05), c + Vector2(0, -s * 0.22), c + Vector2(s * 0.15, -s * 0.05)]), col, 4.0, true)
		"draw":
			var t := _tex(str(Defs.MAT_ICON.get("lingjing", "")))
			if t != null:
				b.draw_texture_rect(t, Rect2(c - Vector2(s, s) * 0.55, Vector2(s, s) * 1.1), false, Color(1, 1, 1, a))
		"forge":
			var t2 := _tex("res://assets/inherit/mats/shard_4.png")
			if t2 == null:
				t2 = _tex(Defs.SHARD_ICON)
			if t2 != null:
				b.draw_texture_rect(t2, Rect2(c - Vector2(s, s) * 0.55, Vector2(s, s) * 1.1), false, Color(1, 1, 1, a))


func _draw_fx() -> void:
	var spr: Texture2D = _tex("res://assets/inherit/sparkle.png")
	var glw: Texture2D = _tex("res://assets/inherit/glow.png")
	for p: Array in _parts:
		var life := float(p[2]) / float(p[3])
		var a := clampf(life * 1.6, 0.0, 1.0)
		var s := float(p[5]) * (0.4 + 0.6 * life)
		var col: Color = p[4]
		var pos: Vector2 = p[0]
		if str(p[7]) == "glow" and glw != null:
			_fx.draw_texture_rect(glw, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(col, a * 0.7))
		elif spr != null:
			_fx.draw_set_transform(pos, float(p[6]) * (1.0 - life) * 3.0, Vector2.ONE)
			_fx.draw_texture_rect(spr, Rect2(-Vector2(s, s), Vector2(s, s) * 2.0), false, Color(col, a))
			_fx.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			_fx.draw_circle(pos, s * 0.3, Color(col, a))


## 界面自己的坐标里画面多大（窄于 1500 / 矮于 820 时整块缩小，这个数就比画面大）
func ui_size() -> Vector2:
	var k := _ui.scale.x if _ui != null else 1.0
	return size / maxf(k, 0.01)


## 页可以用的区域（顶栏下、底栏上；界面坐标）
func content_rect() -> Rect2:
	var us := ui_size()
	if not _chrome:
		return Rect2(Vector2.ZERO, us)
	if _key == "codex":
		# 图鉴：只有左上的返回钮，没有页签——书可以一直铺到底
		return Rect2(Vector2(0.0, 58.0 if touch else 66.0), Vector2(us.x, us.y - (64.0 if touch else 84.0)))
	return Rect2(Vector2(0.0, BAR_H), Vector2(us.x, us.y - BAR_H - _dock_h))


## 顶栏 / 页签在不在（启灵页没有：它自己管整屏）
func _set_chrome(on: bool) -> void:
	_chrome = on
	for c: Control in [_bar, _tabbar]:
		if c != null:
			c.visible = on
			c.modulate.a = 1.0
	# 图鉴：留着返回钮，材料牌和页签收起来
	var book := _key == "codex"
	if _tabbar != null and book:
		_tabbar.visible = false
	if _counters != null:
		_counters.visible = not book
	if _back_v != null:
		_back.visible = book
		_back_v.visible = not book


## 启灵页自己的关闭钮 / Esc：回进来之前那页；主城直接进来的 = 关整个界面
func leave_draw() -> void:
	leave_page()


## 启灵 / 图鉴这类单独的页关掉：一路是从哪页进来的就回哪页；没有（主城直接进来的）= 关整个界面
func leave_page() -> void:
	while not _stack.is_empty():
		var k := str(_stack.pop_back())
		if k != _key and PAGES.has(k):
			_returning = true
			open_page(k)
			_returning = false
			return
	close()


## 返回钮 / Esc（页自己没接的时候）
func _go_back() -> void:
	if _key == "draw" or _key == "codex":
		leave_page()
	elif solo and _start_key == "codex":
		# 从单开的图鉴里点「养成」过来的：返回 = 回到书
		_returning = true
		open_page("codex")
		_returning = false
	else:
		close()


func _layout() -> void:
	var vs := size
	if vs.x < 10.0 or vs.y < 10.0 or _ui == null:
		return
	var k := minf(1.0, minf(vs.x / 1500.0, vs.y / 820.0))
	_ui.scale = Vector2(k, k)
	var us := vs / k
	_ui.size = us
	_host.size = us
	_fx.size = us
	_flash.size = vs
	_back.position = Vector2(MARGIN, 6.0 if touch else 14.0)
	_back_v.position = Vector2(MARGIN, (BAR_H - _back_v.size.y) * 0.5)
	_counters.size = _counters.get_combined_minimum_size()
	_counters.position = Vector2(us.x - MARGIN - _counters.size.x, (BAR_H - _counters.size.y) * 0.5)
	# 2026-12-08 页签在顶栏里、返回钮右边（以前在底下正中占一整条）
	var tw := _tab_sz.x * TABS.size() + 10.0 * (TABS.size() - 1)
	_tabbar.size = Vector2(tw, _tab_sz.y)
	_tabbar.position = Vector2(MARGIN + _back_v.size.x + 24.0, (BAR_H - _tab_sz.y) * 0.5)
	for i in _tabs.size():
		_tabs[i].position = Vector2(float(i) * (_tab_sz.x + 10.0), 0.0)
	if _lite_on and is_instance_valid(page) and page.has_method("lite_block"):
		set_lite(true, page.call("lite_block"), str(page.call("lite_mark")) if page.has_method("lite_mark") else "")
	if is_instance_valid(page) and page.has_method("layout"):
		page.size = us
		page.call("layout", us)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var vs := size
	# 背景：略放大、跟着指针 / 页给的视差慢慢挪
	var mp := get_local_mouse_position() / maxf(vs.x, 1.0) - Vector2(0.5, 0.5)
	if touch:
		mp = Vector2.ZERO
	_par = _par.lerp(mp * Vector2(-22.0, -12.0), 1.0 - exp(-3.0 * dt))
	_page_par = lerpf(_page_par, clampf(page_par, -60.0, 60.0), 1.0 - exp(-4.0 * dt))
	var z := 1.12 + 0.012 * sin(_t * 0.3)
	_bg.size = vs * z
	_bg.position = -(z - 1.0) * 0.5 * vs + _par + Vector2(_page_par, 0.0)
	# 正中那张卡背后的一团光、放射光（品阶色）
	var k := _ui.scale.x
	_focus_col = _focus_col.lerp(_focus_col_t, 1.0 - exp(-5.0 * dt))
	_focus_rays = lerpf(_focus_rays, _focus_rays_t, 1.0 - exp(-4.0 * dt))
	var fr := _focus_r * k
	var fp := _focus * k + _par * 0.4
	_mood.size = Vector2(fr, fr) * 2.0
	_mood.position = fp - Vector2(fr, fr)
	_mood.modulate = Color(_focus_col, 0.42 + 0.06 * sin(_t * 1.3))
	var rs := fr * 1.6
	_rays.size = Vector2(rs, rs)
	_rays.pivot_offset = _rays.size * 0.5
	_rays.position = fp - _rays.size * 0.5
	_rays.rotation = _t * 0.08
	_rays.modulate = Color(_focus_col.lerp(Color.WHITE, 0.2), _focus_rays * (0.5 + 0.1 * sin(_t * 2.0)))
	_rays.visible = _rays.modulate.a > 0.004 and _rays.texture != null
	_motes.queue_redraw()
	# 粒子
	if not _parts.is_empty():
		for i in range(_parts.size() - 1, -1, -1):
			var p: Array = _parts[i]
			p[2] = float(p[2]) - dt
			if float(p[2]) <= 0.0:
				_parts.remove_at(i)
				continue
			var v: Vector2 = p[1]
			v *= exp(-2.6 * dt)
			v.y += 260.0 * dt if str(p[7]) == "spark" else -30.0 * dt
			p[1] = v
			p[0] = (p[0] as Vector2) + v * dt
		_fx.queue_redraw()
	elif _fx.get_meta("dirty", false):
		_fx.set_meta("dirty", false)
		_fx.queue_redraw()
	# 晃一下
	if _shake > 0.0:
		_shake = maxf(_shake - dt * 3.2, 0.0)
		var a := _shake * _shake * 22.0
		_ui.position = Vector2(randf_range(-a, a), randf_range(-a, a))
	elif _ui.position != Vector2.ZERO:
		_ui.position = Vector2.ZERO
	# 页签：选中的抬起来；红点跳
	for i in _tabs.size():
		var b := _tabs[i]
		var target := 10.0 if str(TABS[i][0]) == _key else 0.0
		var l := lerpf(float(b.get_meta("lift", 0.0)), target, 1.0 - exp(-14.0 * dt))
		b.set_meta("lift", l)
		b.queue_redraw()
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - dt * 2.4, 0.0)
	_flash.visible = _flash.color.a > 0.003
	_dots_t -= dt
	if _dots_t <= 0.0:
		_refresh_dots()


func _refresh_dots() -> void:
	_dots_t = 0.7
	_dots["codex"] = Store.any_new()
	_dots["draw"] = Store.draw_news()      # 上次看启灵页以后又攒了材料才亮（不然刷图的人一直亮着）


# ====================================================================
# 换页 / 开关
# ====================================================================

## 开某一页（key = codex / grow / draw / forge），arg 给页（一般是传承 id）。已经在这页：有 goto 就交给它
func open_page(key: String, arg := "") -> void:
	if not PAGES.has(key):
		return
	if arg != "" and Defs.has(arg):
		sel_id = arg
	if key == _key and is_instance_valid(page):
		if page.has_method("goto"):
			page.call("goto", arg if arg != "" else sel_id)
		return
	var old_i := _tab_index(_key)
	var new_i := _tab_index(key)
	var dir := 1.0 if new_i >= old_i else -1.0
	var old := page
	if is_instance_valid(old):
		old.process_mode = Node.PROCESS_MODE_DISABLED
		old.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := MetaKit.tween(self)
		t.set_parallel(true)
		t.tween_property(old, "modulate:a", 0.0, 0.16)
		t.tween_property(old, "position:x", old.position.x - 90.0 * dir, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.chain().tween_callback(old.queue_free)
	if (key == "draw" or key == "codex") and _key != key and _key != "" and not _returning:
		_prev_key = _key
		_stack.append(_key)
	_key = key
	_set_chrome(key != "draw")
	page_par = 0.0
	var path := str(PAGES[key])
	if key == "draw" and OS.get_cmdline_user_args().has("--draw2d"):
		path = "res://scripts/inherit/page_draw.gd"
	if key == "codex" and OS.get_cmdline_user_args().has("--codex2d"):
		path = "res://scripts/inherit/page_codex.gd"
	var scr: GDScript = load(path)
	page = scr.new()
	page.set("shell", self)
	page.set("arg", arg if arg != "" else sel_id)
	# 图鉴要分清「点名要看这一枚」/「从别的页回来」/「新开」（别的页没有这两个量，set 了也没事）
	page.set("arg_named", arg != "")
	page.set("came_back", _returning)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(page)
	if not page.has_method("lite_block"):
		set_lite(false)
	_layout()
	if is_instance_valid(old):
		page.position.x = 90.0 * dir
		page.modulate.a = 0.0
		var t2 := MetaKit.tween(page)
		t2.set_parallel(true)
		t2.tween_property(page, "position:x", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t2.tween_property(page, "modulate:a", 1.0, 0.18)
	if page.has_method("enter"):
		page.call("enter")
	for b in _tabs:
		b.queue_redraw()


func _tab_index(key: String) -> int:
	for i in TABS.size():
		if str(TABS[i][0]) == key:
			return i
	return 0


func tab_key() -> String:
	return _key


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		if modal_open():
			_modal.queue_free()
		elif not _page_back():
			_go_back()
		get_viewport().set_input_as_handled()


## Esc / 返回钮先问页（弹窗开着 = 关弹窗；演出中 = 直接看结果）：页处理了返回 true，壳就不关
func request_inherit(action: Dictionary) -> Dictionary:
	# 消费未确认时遮住操作区。重连或提交未知只刷新账本，不自动重发抽取消费。
	if _waiting_inherit or _closing:
		return {"ok": false}
	_waiting_inherit = true
	set_busy(true)
	var shield := Control.new()
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toast("正在确认传承…")
	var reply: Dictionary = await Store.request_remote(action)
	if not is_inside_tree():
		return {"ok": false}
	shield.queue_free()
	_waiting_inherit = false
	set_busy(false)
	_toast.visible = false
	if not reply.get("ok", false):
		var reason := str(reply.get("code", ""))
		var msg := "暂时无法操作，请确认已回到主城并解锁传承"
		match reason:
			"INSUFFICIENT_COPIES", "INSUFFICIENT_SHARDS", "INSUFFICIENT_INHERIT_MATS":
				msg = "材料或份数不足，请核对库存"
			"CONFIRM_REPLACE", "BINDING_CHANGED", "ACCOUNT_REFRESHED":
				msg = "传承记录已更新，请核对当前本命和库存"
			"COMMIT_UNKNOWN", "SAVE_UNCONFIRMED", "LEASE_LOST":
				msg = "尚未确认结果，请重连核对库存，勿重复操作"
			"BUSY", "RATE_LIMITED":
				msg = "操作太快，请稍后再试"
		refresh_top(false)
		if is_instance_valid(page) and page.has_method("refresh"):
			page.call("refresh")
		warn(msg)
	return reply


func _page_back() -> bool:
	if _waiting_inherit:
		return true
	if is_instance_valid(page) and page.has_method("on_back"):
		return bool(page.call("on_back"))
	return _busy


## 页在演出：返回钮锁上（还看得见、点了交给页的 on_back）、页签不让点
func set_busy(on: bool) -> void:
	_busy = on
	for bk: Button in [_back, _back_v]:
		if bk != null:
			bk.mouse_filter = Control.MOUSE_FILTER_STOP
			bk.modulate.a = 0.5 if on else 1.0


## 手机上能点的地方至少 88 高（DESIGN §七）：页里建按钮时 shell.th(高) 拿实际用的高度
func th(h: float) -> float:
	return maxf(h, 88.0) if touch else h


## 2026-12-08 亮底（晴空漫画）开 / 关。block = 蓝斜块（界面坐标；size 0 = 不画），wm = 块里的水印大字。
## 页有 lite_block()（返回 Rect2）就是亮页：壳在每次排版时再要一遍（窗口变了块跟着走）
func set_lite(on: bool, block := Rect2(), wm := "") -> void:
	if _lite == null:
		return
	var k := _ui.scale.x if _ui != null else 1.0
	_lite.set("block", Rect2(block.position * k, block.size * k))
	_lite.set("watermark", wm)
	if on == _lite_on:
		return
	_lite_on = on
	_lite.visible = true
	_lite.set_process(true)
	var t := MetaKit.tween(_lite)
	t.tween_property(_lite, "modulate:a", 1.0 if on else 0.0, 0.24)
	if not on:
		t.tween_callback(func() -> void:
			if not _lite_on:
				_lite.visible = false
				_lite.set_process(false))


func lite_on() -> bool:
	return _lite_on


## 立刻收掉提示条（养成页换一枚时，上一条别还挂着）
func hide_toast() -> void:
	_toast_n += 1
	if _toast != null:
		_toast.visible = false


# ====================================================================
# 页用得上的几样
# ====================================================================

## 材料 / 碎片的数（animate = 数字滚过去、弹一下）；页签红点跟着刷
func refresh_top(animate := true) -> void:
	for m: Array in Defs.MATS:
		_set_count(str(m[0]), Store.mat(str(m[0])), animate)
	for t in Defs.TIERS.size():
		_set_count("s%d" % t, Store.shards(t), animate)
	_sync_apex_cells()
	_refresh_dots()
	for b in _tabs:
		b.queue_redraw()
	if is_inside_tree():
		_relayout_counters.call_deferred()


func _set_count(key: String, v: int, animate: bool) -> void:
	var l: Label = _mat_labs.get(key)
	if l == null:
		return
	var old := int(_mat_vals.get(key, -1))
	_mat_vals[key] = v
	if animate and old >= 0 and old != v:
		MetaKit.roll(l, float(old), float(v), func(x: float) -> String: return Defs.short_n(int(roundf(x))))
	else:
		l.text = Defs.short_n(v)      # §二十五：9999 以内照写，上万缩成 12.3k（顶栏五阶碎片的牌别撑宽）


func _relayout_counters() -> void:
	if _counters == null:
		return
	_counters.size = _counters.get_combined_minimum_size()
	_counters.position.x = ui_size().x - MARGIN - _counters.size.x


## 帝阶碎片那一格（s5，2026-12-07）：帝阶碎片只有「分解帝阶传承」这一个来源，绝大多数玩家一直是 0——没有就不占顶栏（凡 → 神五格照旧），
## 有了才露出来。分解帝阶时 Store 先记账、页再来要落点（counter_label / counter_pos / show_count），所以这几处先同步一遍
func _sync_apex_cells() -> void:
	var changed := false
	for t: int in _apex_cells.keys():
		var c: Control = _apex_cells[t]
		var on := Store.shards(t) > 0
		if c.visible != on:
			c.visible = on
			changed = true
	if changed and _shard_box != null:
		_shard_box.reset_size()
		if is_inside_tree():
			_relayout_counters.call_deferred()


## 某材料 / 碎片数量牌在界面坐标里的位置（飞图标用；key = shougu / lingjing / guhun / s0..s4（§十八 各阶碎片）；"shard" = 整块碎片牌的中间）
func counter_pos(key: String) -> Vector2:
	_sync_apex_cells()
	var l: Label = _mat_labs.get(key)
	if l == null and key == "shard" and _shard_box != null:
		return to_ui(_shard_box, _shard_box.size * 0.5)
	if l == null:
		return Vector2(ui_size().x - 200.0, 50.0)
	return to_ui(l, l.size * 0.5)


## 某材料 / 碎片数量牌那个 Label（卡片消融的碎片直接认这个控件飞过去，不用换坐标系）
func counter_label(key: String) -> Label:
	_sync_apex_cells()
	return _mat_labs.get(key) as Label


## 数量牌直接写成 v（分解：碎片一颗颗到、数字跟着一格格往上跳；bump = 弹一下）。演出完照旧 refresh_top 对一遍账
func show_count(key: String, v: int, bump := true) -> void:
	_sync_apex_cells()
	var l: Label = _mat_labs.get(key)
	if l == null:
		return
	_mat_vals[key] = v
	l.text = Defs.short_n(v)
	if bump:
		MetaKit.pop(l, 1.22)
	if is_inside_tree():
		_relayout_counters.call_deferred()


## ctrl 里的一个点 → 界面坐标（粒子、飞图标用）
func to_ui(ctrl: CanvasItem, local: Vector2) -> Vector2:
	return _ui.get_global_transform().affine_inverse() * (ctrl.get_global_transform() * local)


## 正中那张卡背后的一团光（界面坐标）；rays = 放射光的浓淡（0 不要）
func set_focus(pos: Vector2, col: Color, rays := 0.0, radius := 560.0) -> void:
	_focus = pos
	_focus_col_t = col
	_focus_rays_t = rays
	_focus_r = radius


## 一把火星 / 金粉（界面坐标）。kind：spark 往外迸、往下落 / glow 一团团往上飘
func burst(pos: Vector2, col: Color, n := 26, speed := 620.0, kind := "spark", sz := 26.0) -> void:
	if lite:
		n = int(n * 0.5)
	for i in n:
		var a := randf() * TAU
		var v := Vector2.from_angle(a) * speed * randf_range(0.35, 1.0)
		if kind == "glow":
			v = Vector2(randf_range(-1.0, 1.0) * speed * 0.4, -randf_range(0.3, 1.0) * speed * 0.6)
		var life := randf_range(0.5, 1.1)
		_parts.append([pos + Vector2.from_angle(a) * randf_range(0.0, 30.0), v, life, life, col.lerp(Color.WHITE, randf() * 0.5), sz * randf_range(0.6, 1.3), randf_range(-2.0, 2.0), kind])
	_fx.set_meta("dirty", true)


## 一张小图从 from 飞到 to（界面坐标），沿一道弧线、边飞边缩，到了调 done（碎片 / 材料进卡、进槽）
func fly_tex(tex: Texture2D, from: Vector2, to: Vector2, done := Callable(), s0 := 64.0, s1 := 30.0, dur := 0.42) -> void:
	if tex == null:
		if done.is_valid():
			done.call()
		return
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = Vector2(s0, s0)
	r.pivot_offset = r.size * 0.5
	r.position = from - r.size * 0.5
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(r)
	var mid := (from + to) * 0.5 + Vector2(randf_range(-120.0, 120.0), -randf_range(80.0, 200.0))
	var t := MetaKit.tween(r)
	t.tween_method(func(u: float) -> void:
		var a := from.lerp(mid, u)
		var b := mid.lerp(to, u)
		var s := lerpf(s0, s1, u)
		r.size = Vector2(s, s)
		r.position = a.lerp(b, u) - r.size * 0.5
		r.rotation = u * 4.0, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		burst(to, Color(1, 0.92, 0.7), 6, 260.0, "spark", 18.0)
		r.queue_free()
		if done.is_valid():
			done.call())


## 整屏闪一下（加色，很快退；别当打击反馈天天用）
func flash(col := Color(1, 1, 1), a := 0.35) -> void:
	_flash.color = Color(col, a)


func shake(amp := 0.6) -> void:
	_shake = maxf(_shake, amp)


## 顶上正中滑下来一条提示，两秒后收走
func toast(text: String, col := TEXT) -> void:
	_toast_n += 1
	var n := _toast_n
	_toast_lab.text = text
	_toast_lab.add_theme_color_override("font_color", col)
	_toast.visible = true
	_toast.size = _toast.get_combined_minimum_size()
	var us := ui_size()
	_toast.pivot_offset = _toast.size * 0.5
	# fix2：页可以给一个横向中心（page.toast_x()：养成页 = 左边卡 + 环的正上方），别压住右栏顶上的传承名字
	var tcx := us.x * 0.5
	if is_instance_valid(page) and page.has_method("toast_x"):
		tcx = float(page.call("toast_x"))
	_toast.position = Vector2(clampf(tcx - _toast.size.x * 0.5, 16.0, maxf(us.x - 16.0 - _toast.size.x, 16.0)), BAR_H - 30.0)
	_toast.modulate.a = 0.0
	_toast.scale = Vector2(0.7, 0.7)
	var t := MetaKit.tween(_toast)
	t.set_parallel(true)
	t.tween_property(_toast, "modulate:a", 1.0, 0.12)
	t.tween_property(_toast, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_toast, "position:y", BAR_H + 8.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().tween_interval(1.8)
	t.chain().tween_callback(func() -> void:
		if n == _toast_n:
			MetaKit.tween(_toast).tween_property(_toast, "modulate:a", 0.0, 0.25))


func ok(text: String) -> void:
	toast(text, Color(0.6, 1.0, 0.82))


func warn(text: String) -> void:
	toast(text, BAD)
	Sfx.play("ui_deny", -9.0)


## 二次确认：正中一张厚卡片，text 一句话，yes 按钮上的字，点了调 on_yes
func confirm(text: String, yes: String, on_yes: Callable) -> void:
	if is_instance_valid(_modal):
		_modal.queue_free()
	var us := ui_size()
	_modal = Control.new()
	_modal.size = us
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_modal)
	Sfx.play("ui_popup", -9.0)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.025, 0.66)
	dim.size = us
	_modal.add_child(dim)
	var card := PanelContainer.new()
	var s := box(Color(0.1, 0.095, 0.12, 0.98), 24.0, 8.0, Color(0, 0, 0, 0.6), Color(GOLD, 0.5), 2).duplicate() as StyleBoxFlat
	s.set_content_margin_all(32.0)
	card.add_theme_stylebox_override("panel", s)
	_modal.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 26)
	card.add_child(v)
	var l := label(text, 27, TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(540, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	v.add_child(row)
	var m := _modal
	var no := btn("再想想", 210.0, th(68.0), "slate")      # 触屏 88 高（2026-11-27：用掉最后一份那几个确认在手机上常用到）
	no.pressed.connect(func() -> void:
		click()
		m.queue_free())
	row.add_child(no)
	var yb := btn(yes, 250.0, th(68.0), "red")
	yb.pressed.connect(func() -> void:
		m.queue_free()
		on_yes.call())
	row.add_child(yb)
	_modal_yes = yb
	card.size = card.get_combined_minimum_size()
	card.position = ((us - card.size) * 0.5).floor()
	MetaKit.fade_in(dim, 0.0, 0.12)
	MetaKit.pop(card, 0.86)
	MetaKit.fade_in(card, 0.0, 0.12)


func press_confirm() -> bool:
	if not modal_open() or not is_instance_valid(_modal_yes):
		return false
	_modal_yes.pressed.emit()
	return true


func modal_open() -> bool:
	return is_instance_valid(_modal) and not _modal.is_queued_for_deletion()


## 音效：先找 assets/audio/inherit/<name>.ogg（这套界面生成的），没有再找 sfx.gd 的库（ui_click / pickup / block …）。
## 树暂停时 sfx.gd 的播放池不走，这里自己开五个播放器轮着用
## 2026-12-15 换的新素材和老的响度差（补回原来的听感）
const OWN_GAIN := {"button": -4.0, "card_flip": -4.0, "reveal_4": 3.5, "reveal_3": 1.5, "awaken": 2.8, "fuse": 1.3, "reel_tick": -9.0}


func sfx(snd: String, db := 0.0, pitch := 1.0) -> void:
	var st: AudioStream = _snd_cache.get(snd)
	if st == null:
		var p := SND_DIR + snd + ".ogg"
		st = load(p) as AudioStream if ResourceLoader.exists(p) else Sfx.gen_stream(snd)
		if st == null:
			return
		_snd_cache[snd] = st
	var pl := _snd[_snd_i % _snd.size()]
	_snd_i += 1
	pl.stream = st
	# 这套界面自己的音效（assets/audio/inherit/）不吃 sfx.gd 的增益表：那张表是按全局同名音效配的（awaken 会被压 −5 dB）
	var own := st.resource_path.begins_with(SND_DIR)
	pl.volume_db = -5.0 + db + (float(OWN_GAIN.get(snd, 0.0)) if own else float(Sfx.GAIN.get(snd, 0.0)))
	pl.pitch_scale = pitch
	pl.play()


## 网页：这套界面的十几个音效开页时先注册成采样（开机的预注册只管 sfx.gd 的库）——不然第一次播放时同步解码，正好卡在神阶出卡那一下
const SND_LIST := ["awaken", "button", "card_flip", "fuse", "reel_slow", "reel_tick", "reveal_0", "reveal_1", "reveal_2", "reveal_3", "reveal_4", "reveal_build"]
func _register_samples() -> void:
	for nm: String in SND_LIST:
		var p := SND_DIR + nm + ".ogg"
		if not ResourceLoader.exists(p):
			continue
		var st: AudioStream = _snd_cache.get(nm)
		if st == null:
			st = load(p) as AudioStream
			_snd_cache[nm] = st
		if st != null and not AudioServer.is_stream_registered_as_sample(st):
			AudioServer.register_stream_as_sample(st)
		await get_tree().process_frame
		if not is_inside_tree():
			return


func click(pitch := 1.0) -> void:
	sfx("button", -7.0, pitch)


## 某枚传承的灵丹图标（缓存着：draw_texture_rect 只记贴图的 RID，不留引用——贴图没人拿着就会被放掉、画成白块）
func card_tex(id: String) -> Texture2D:
	return icon(id)


static func icon(id: String) -> Texture2D:
	return _tex(str(Defs.entry(id).get("icon", "")))


# ---- 帝阶（2026-12-07）：启灵抽不到、大世界不掉碎片的品阶（t > Defs.DRAW_TOP）。图鉴 / 养成 / 炼化里的「去启灵」和来源提示按这几个换词 ----

## 这一阶启灵抽不到
static func no_draw(t: int) -> bool:
	return t > Defs.DRAW_TOP


## 顶栏帝阶碎片那个数的颜色：帝阶的本阶色是近白的冰色，和凡阶的素白分不开——用棱彩里的绯（凡白 / 灵绿 / 玄蓝 / 天紫 / 神金之外的一个色）
const APEX_NUM := Color(1.0, 0.82, 0.95)


## 品阶小牌（养成页 / 老图鉴的「X阶」）换成帝阶的样子：别的阶是「本阶色压暗当底 + 米白字」，帝阶的本阶色近白、压暗了是一块托不住字的浅灰——
## 改成墨青底 + 霜白细边（和卡面左上角的帝阶章一个路数）。p = 那块 PanelContainer（它的 panel 样式是自己的一份 StyleBoxFlat）
static func apex_chip(p: Control) -> void:
	var s := p.get_theme_stylebox("panel") as StyleBoxFlat
	if s == null:
		return
	s.bg_color = Color(0.085, 0.095, 0.16, 0.96)
	s.border_color = Color(0.86, 0.9, 1.0, 0.95)


## 这一阶靠融合怎么得（短）：「神阶传承 ×3 融合」
static func fuse_src(t: int) -> String:
	return "%s传承 ×%d 融合" % [Defs.tier_name(t - 1), Defs.fuse_n(t - 1)]


## 这一阶的碎片哪里来（顶栏碎片牌 / 合成不够时的提示）
static func shard_src(t: int) -> String:
	if no_draw(t):
		return "%s只能靠分解%s传承得到（大世界不掉落）· %s可得一份" % [Defs.shard_name(t), Defs.tier_name(t), fuse_src(t)]
	return Defs.SHARD_SRC


## 没得到 / 没灵丹时说一句怎么得（老的那句「启灵或碎片合成」对帝阶不成立）
static func get_hint(t: int) -> String:
	return ("%s或碎片合成" % fuse_src(t)) if no_draw(t) else "启灵或碎片合成"


## 新建一张卡（宽 w，按 300 × 450 的比例），没挂到哪儿
func new_card(w := 300.0) -> Control:
	var c: Control = Card.new()
	c.size = Vector2(w, w * Card.H0 / Card.W0)
	return c


## 图鉴的排序 / 筛选：all 全部 / owned 已得 / 六种类型。神阶在前，同阶按名录顺序
static func ordered(f: String) -> Array:
	var rows: Array = []
	for i in Defs.ROSTER.size():
		var e: Dictionary = Defs.ROSTER[i]
		var id := str(e["id"])
		var ok := true
		if f == "owned":
			ok = Store.is_owned(id)
		elif f != "all" and f != "":
			ok = str(e["type"]) == f
		if ok:
			rows.append([int(e["tier"]), i, id])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) > int(b[0])
		return int(a[1]) < int(b[1]))
	var out: Array = []
	for r: Array in rows:
		out.append(r[2])
	return out


static var _tex_cache := {}

static func _tex(path: String) -> Texture2D:
	if path == "":
		return null
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _tex_cache[path]


# ====================================================================
# 样式小函数（静态：页里 const UI := preload("res://scripts/inherit/inherit_ui.gd") 直接用）
# ====================================================================

static var _sb := {}

## 圆角色块（缓存）：bg 底色、r 圆角、lip 底下唇边多厚（深色阴影往下错开）、edge 描边
static func box(bg: Color, r := 16.0, lip := 0.0, lip_col := Color(0, 0, 0, 0.55), edge := Color(0, 0, 0, 0), ew := 0) -> StyleBoxFlat:
	var key := "%s|%.1f|%.1f|%s|%s|%d" % [bg.to_html(), r, lip, lip_col.to_html(), edge.to_html(), ew]
	if not _sb.has(key):
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.set_corner_radius_all(int(r))
		s.corner_detail = 8
		s.anti_aliasing = true
		if ew > 0:
			s.border_color = edge
			s.set_border_width_all(ew)
		if lip > 0.0:
			s.shadow_color = lip_col
			s.shadow_size = 1
			s.shadow_offset = Vector2(0.0, lip)
		_sb[key] = s
	return _sb[key]


## 厚按钮：kind = red（主操作）/ gold / slate / jade。底下一道唇边，按下去唇边变薄、整颗缩一下
static func btn(text: String, w: float, h := 66.0, kind := "red", fs := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", UiStyle.brush())
	b.add_theme_font_size_override("font_size", fs)
	style_btn(b, kind)
	MetaKit.press_fx(b)
	return b


static func style_btn(b: Button, kind: String) -> void:
	var c := RED
	var fc := Color(1.0, 0.97, 0.9)
	match kind:
		"gold":
			c = Color(0.86, 0.62, 0.2)
			fc = Color(0.16, 0.08, 0.02)
		"slate":
			c = Color(0.22, 0.21, 0.27)
			fc = TEXT
		"jade":
			c = Color(0.16, 0.56, 0.45)
	var r := 16.0
	var lipc := c.darkened(0.55)
	var n := box(c, r, 7.0, lipc, c.lightened(0.25), 2).duplicate() as StyleBoxFlat
	var hv := box(c.lightened(0.12), r, 7.0, lipc, c.lightened(0.45), 2).duplicate() as StyleBoxFlat
	var pr := box(c.darkened(0.08), r, 2.0, lipc, c.lightened(0.2), 2).duplicate() as StyleBoxFlat
	pr.content_margin_top = 6.0
	var ds := box(Color(0.2, 0.19, 0.22, 0.85), r, 4.0, Color(0, 0, 0, 0.5), Color(1, 1, 1, 0.06), 2).duplicate() as StyleBoxFlat
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("hover_pressed", pr)
	b.add_theme_stylebox_override("disabled", ds)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(TEXT_DIM, 0.7))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35) if kind != "gold" else Color(1, 0.9, 0.6, 0.4))
	b.add_theme_constant_override("outline_size", 4)


static func label(text: String, fs: int, col := TEXT, brush := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiStyle.brush() if brush else UiStyle.kai())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func outlined(l: Label, w := 6) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.025, 0.035, 0.92))
	l.add_theme_constant_override("outline_size", w)
	return l


## 2026-11-27 消耗品（DESIGN §十三）：「这枚灵丹 ×N」份数小牌（图鉴右栏的标签行 / 养成页名字旁）：小灵丹图标 + ×N。
## 0 份：图标压灰、数字发灰、边框灰（进度照常显示，别的地方不变）；永久传承写「永久」。
## update_copies_tag 换数：同一枚份数变了 = 数字滚过去 + 整块弹一下（合成到手 +1 份）
static func copies_tag(id: String, fs := 24) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var ic := TextureRect.new()
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(fs + 8, fs + 8)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := outlined(label("", fs, GOLD), 4)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	p.set_meta("ic", ic)
	p.set_meta("lab", l)
	update_copies_tag(p, id, false)
	return p


static func update_copies_tag(p: PanelContainer, id: String, animate := true) -> void:
	var ic: TextureRect = p.get_meta("ic")
	var l: Label = p.get_meta("lab")
	var n := Store.cnt(id)
	var perm := Store.perm(id)
	var empty := n <= 0 and not perm
	var old := int(p.get_meta("n", -1)) if str(p.get_meta("id", "")) == id else -1
	p.set_meta("id", id)
	p.set_meta("n", n)
	p.set_meta("empty", empty)
	ic.texture = icon(id)
	ic.modulate = Color(1, 1, 1, 1) if not empty else Color(0.5, 0.5, 0.56, 0.75)
	l.add_theme_color_override("font_color", GOLD.lightened(0.18) if not empty else Color(TEXT_DIM, 0.8))
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.045, 0.06, 0.9) if not empty else Color(0.12, 0.115, 0.135, 0.75)
	s.border_color = Color(GOLD, 0.75) if not empty else Color(1, 1, 1, 0.22)
	s.set_border_width_all(2)
	s.set_corner_radius_all(10)
	s.content_margin_left = 6.0
	s.content_margin_right = 12.0
	s.content_margin_top = 0.0
	s.content_margin_bottom = 2.0
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, 3)
	p.add_theme_stylebox_override("panel", s)
	if perm:
		l.text = "永久"
	elif animate and old >= 0 and old != n:
		MetaKit.roll(l, float(old), float(n), func(x: float) -> String: return "×%d" % int(roundf(x)), 0.4)
		MetaKit.pop(p, 1.2)
	else:
		l.text = "×%d" % n

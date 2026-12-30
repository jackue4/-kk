extends Control
## 上古传承（2026-11-26）：抽传承 + 图鉴两张全屏独立页的壳（设计 / 接口：_tasks/inherit/DESIGN.md §七）。
## 2026-12-29 UI-01：养成搬去了备战（scripts/loadout），这里只剩两页。主界面「抽传承」开 draw，图鉴从它右上角翻。
##
## 壳管：虚化场景做底（开页那一下离屏拍一张主城、糊开，拍完主视口 disable_3d，照 hero_select_ui.gd）、暂停树、Esc / 返回关。
## 没有顶栏：两页各自管整屏，壳只给图鉴一颗返回钮。
## 页是独立脚本（PAGES）：
##   var shell / var arg（开页时给的参数，一般是传承 id）/ func layout(us: Vector2) / func enter() / func refresh()（可选 goto(arg)）
## 页能用的壳接口：
##   toast(text, col) / warn(text) / sfx(name, db, pitch) / click() /
##   open_page(key, arg) / content_rect() / ui_size() / burst(pos, col, n, speed) / flash(col, a) /
##   to_ui(ctrl, local) / request_inherit(action)，
##   以及 sel_id（两页共用的「当前这一枚」）、touch、next（关掉以后接着开的页，谁开的谁看）。
## 样式小函数（静态，页里 preload 这个脚本直接用）：box(...) / label(...) / outlined(...) /
##   copies_tag(id, fs)（「×N」可用份数小牌，0 份发灰）。
## 画面窄于 1500 宽 / 820 高时整块缩小（k = min(1, w/1500, h/820)），不放大；手机：字 ≥ 21、按钮 ≥ 58 高、能点的地方 ≥ 88。
## fix 轮：触屏时返回钮 / 各页按钮都加高到 88；页忙着演出时（set_busy）返回钮锁住，Esc / 返回先问页的 on_back()
##   （演出中 = 直接看结果，不关页）；全屏的几层底合并（压暗烘进虚化背景、两层暗角合成一张）；关页时放掉贴图 / 音效缓存；
##   开页时 Engine.time_scale 先拨回 1（暂停时 Combat.tick 不走，慢动作里开页整页会跟着慢）。
## 打开：open(host, pause := true, key := "draw", arg := "")（host 一般是 level_select.gd 那一层）。自检：_tasks/inherit/ui_test.gd。
## 故意不写 class_name。

signal closed

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Sfx := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")

const SELF_PATH := "res://scripts/inherit/inherit_ui.gd"
## 页：key → 脚本。两页可以互相翻，关掉回原来那页（leave_page）
const PAGES := {
	"codex": "res://scripts/inherit/page_codex3d.gd",
	"draw": "res://scripts/inherit/page_draw3d.gd",
}
## 服务端 / 传输层的错误码 → 给玩家看的话
const ERR_TEXT := {
	"INSUFFICIENT_DIAMONDS": "星钻不够，请核对余额",
	"POOL_EMPTY": "有品阶暂时没有开放的传承，这次没有扣星钻",
	"INHERIT_OVERFLOW": "这枚传承的份数已到上限",
	"IN_RAID": "先回大厅，局里不能抽",
	"ACCOUNT_REFRESHED": "传承记录已更新，请核对后再试",
	"ACCOUNT_CHECKING": "正在核对账号，请等待确认",
	"COMMIT_UNKNOWN": "尚未确认结果，请重连后核对，不要重复操作",
	"SAVE_UNCONFIRMED": "尚未确认结果，请重连后核对，不要重复操作",
	"LEASE_LOST": "尚未确认结果，请重连后核对，不要重复操作",
	"BUSY": "操作太快，请稍后再试",
	"RATE_LIMITED": "操作太快，请稍后再试",
}
const SND_DIR := "res://assets/audio/inherit/"
const BAR_H := 96.0              # 提示条从这个高度滑下来
const MARGIN := 28.0
const BG_H := 216
const BG_PITCH := 7.0
const INK := Color(0.045, 0.04, 0.055)

# ---- 配色（小丑牌式的「厚」：实色块 + 底下一道深色唇边，按下去唇边变薄）----
const TEXT := Color(0.97, 0.95, 0.9)
const TEXT_DIM := Color(0.74, 0.72, 0.68)
const GOLD := Color(1.0, 0.8, 0.38)
const BAD := Color(1.0, 0.5, 0.42)

var manage_pause := true
var next := ""                   # 关掉以后接着开哪页（图鉴里点「养成」= "grow:传承id"）
var _stack: Array[String] = []   # 从哪页翻过来的（关掉一层回一层）
var _returning := false
var sel_id := ""                 # 各页共用的「当前这一枚」
var touch := false
var lite := false
var page: Control
var _key := ""
var _start_key := "draw"
var _start_arg := ""
var _closing := false
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _hid_3d := false
var _bg_ready := false
var _t := 0.0

var _bg: TextureRect
var _mood: TextureRect
var _motes: Control
var _ui: Control
var _host: Control
var _bar: Control
var _back: Button                # 圆返回钮：图鉴用（抽传承有自己的关闭钮）
var _fx: Control
var _flash: ColorRect
var _toast: PanelContainer
var _toast_lab: Label
var _toast_n := 0
var _snd: Array[AudioStreamPlayer] = []
var _snd_i := 0
static var _snd_cache := {}
static var _cache_users := 0
# 网络等待与可跳过的演出分开，避免等待时返回或重复操作。
var _waiting_inherit := false
var _stale := false              # 上一笔没等到结果：账号核对完要把余额和份数重摆一遍
var _busy := false               # 页在演出：返回钮锁着
var _was_ts := 1.0
var _vig: TextureRect

const MOOD := Color(0.6, 0.7, 0.9)       # 背景正中那团光和浮尘的颜色
var _par := Vector2.ZERO
var _parts: Array = []           # 粒子 [pos, vel, life, max, col, size, spin, kind]
var _mote_pts: Array = []


## 打开。host = 挂在谁下面（主城里是 level_select.gd 那一层）；pause = 自己暂停树、放鼠标，关掉时恢复；key / arg = 先开哪页、给它的参数
static func open(host: Node, pause := true, key := "draw", arg := "") -> Control:
	var scr: GDScript = load(SELF_PATH)
	var ui: Control = scr.new()
	ui.set("manage_pause", pause)
	ui.set("_start_key", key)
	ui.set("_start_arg", arg)
	host.add_child(ui)
	return ui


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("inherit_ui")      # 音频导演认它换抽卡 / 图鉴的曲子（audio_director.gd）
	var actions := Profile.remote_actions()
	if actions != null:
		actions.refreshed.connect(_account_checked)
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
	Store.data()            # 第一次读到时发见面礼（化龙）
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
	var t3 := Time.get_ticks_usec()
	open_page(_start_key, _start_arg)
	if prof:
		print("[inh-prof] 底 %.1f ms  返回钮和特效层 %.1f ms  布局/拍背景 %.1f ms  开页 %.1f ms" % [float(t1 - t0) * 0.001, float(t2 - t1) * 0.001, float(t3 - t2) * 0.001, float(Time.get_ticks_usec() - t3) * 0.001])
	if OS.has_feature("web"):
		_register_samples.call_deferred()
	# 进场：整块淡入，顶栏从上落下
	modulate.a = 0.0
	MetaKit.tween(self).tween_property(self, "modulate:a", 1.0, 0.2)
	var by := _bar.position.y
	_bar.position.y = by - 70.0
	MetaKit.tween(_bar).tween_property(_bar, "position:y", by, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# 抽卡和图鉴切换时旧界面可能晚一帧退树，此时另一页仍在用相同图标、音效和卡背。
func _enter_tree() -> void:
	_cache_users += 1


func _exit_tree() -> void:
	_restore()
	_cache_users -= 1
	if _cache_users > 0:
		return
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
	if next != "":
		# 后面还接着开一页（去养成）：原样留着垫底，公用转场盖严了由 entry_gate.gd 收走；没人接就自己走
		_restore()
		closed.emit()
		if closed.get_connections().is_empty():
			queue_free()
		return
	var t := MetaKit.tween(self)
	t.tween_property(self, "modulate:a", 0.0, 0.14)
	t.tween_callback(func() -> void:
		_restore()
		closed.emit()
		queue_free())


# ====================================================================
# 底：虚化的场景 + 一团光 + 暗角 + 浮尘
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
##   虚化背景（压暗直接烘进图里，不透明）→ 一团光 → 一张合好的暗角 → 浮尘
func _build_back() -> void:
	_bg = _cover(MetaKit.grad_tex([[0.0, _dimmed(Color(0.14, 0.13, 0.22))], [0.6, _dimmed(Color(0.3, 0.26, 0.36))], [1.0, _dimmed(Color(0.12, 0.11, 0.14))]], Vector2(0.5, 0.0), Vector2(0.5, 1.0)))
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_mood = _cover(MetaKit.grad_tex([[0.0, Color(1, 1, 1, 0.62)], [0.35, Color(1, 1, 1, 0.22)], [1.0, Color(1, 1, 1, 0.0)]], Vector2(0.5, 0.5), Vector2(1.0, 0.5), true))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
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
		var col := Color(MOOD.lerp(Color.WHITE, 0.5), a)
		if spr != null:
			_motes.draw_texture_rect(spr, Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), false, col)
		else:
			_motes.draw_circle(p, s * 0.3, col)


# ====================================================================
# 返回钮 / 页的容器 / 特效层
# ====================================================================

func _build_ui() -> void:
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_host = Control.new()
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_host)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_bar)
	_back = MetaKit.round_button("meta_icon_back", 88.0 if touch else 68.0)
	_back.pressed.connect(func() -> void:
		click()
		if not _page_back():
			leave_page())
	_bar.add_child(_back)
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


## 页可以用的区域（界面坐标）：抽传承是整屏；图鉴让开左上的返回钮，书可以一直铺到底
func content_rect() -> Rect2:
	var us := ui_size()
	if _key == "codex":
		return Rect2(Vector2(0.0, 58.0 if touch else 66.0), Vector2(us.x, us.y - (64.0 if touch else 84.0)))
	return Rect2(Vector2.ZERO, us)


## 这一页关掉（返回钮、Esc、抽传承自己的关闭钮）：从另一页翻过来的就回那页，不然关整个界面
func leave_page() -> void:
	while not _stack.is_empty():
		var k := str(_stack.pop_back())
		if k != _key and PAGES.has(k):
			_returning = true
			open_page(k)
			_returning = false
			return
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
	var z := 1.12 + 0.012 * sin(_t * 0.3)
	_bg.size = vs * z
	_bg.position = -(z - 1.0) * 0.5 * vs + _par
	# 正中一团慢慢呼吸的光
	var fr := 560.0 * _ui.scale.x
	_mood.size = Vector2(fr, fr) * 2.0
	_mood.position = vs * 0.5 - Vector2(fr, fr) + _par * 0.4
	_mood.modulate = Color(MOOD, 0.42 + 0.06 * sin(_t * 1.3))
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
	if _flash.color.a > 0.0:
		_flash.color.a = maxf(_flash.color.a - dt * 2.4, 0.0)
	_flash.visible = _flash.color.a > 0.003


# ====================================================================
# 换页 / 开关
# ====================================================================

## 开某一页（key = codex / draw），arg 给页（一般是传承 id）。已经在这页：有 goto 就交给它
func open_page(key: String, arg := "") -> void:
	if _closing or not PAGES.has(key):
		return
	if arg != "" and Defs.has(arg):
		sel_id = arg
	if key == _key and is_instance_valid(page):
		if page.has_method("goto"):
			page.call("goto", arg if arg != "" else sel_id)
		return
	var dir := -1.0 if _returning else 1.0
	var old := page
	if is_instance_valid(old):
		old.process_mode = Node.PROCESS_MODE_DISABLED
		old.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := MetaKit.tween(self)
		t.set_parallel(true)
		t.tween_property(old, "modulate:a", 0.0, 0.16)
		t.tween_property(old, "position:x", old.position.x - 90.0 * dir, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.chain().tween_callback(old.queue_free)
	if _key != "" and not _returning:
		# 两页来回翻不越摞越深：要去的那页本来就在底下，等于退回去
		var at := _stack.find(key)
		if at >= 0:
			_stack.resize(at)
		else:
			_stack.append(_key)
	_key = key
	_back.visible = key == "codex"
	var scr: GDScript = load(str(PAGES[key]))
	page = scr.new()
	page.set("shell", self)
	page.set("arg", arg if arg != "" else sel_id)
	# 图鉴要分清「点名要看这一枚」/「从别的页回来」/「新开」（别的页没有这两个量，set 了也没事）
	page.set("arg_named", arg != "")
	page.set("came_back", _returning)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(page)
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


func tab_key() -> String:
	return _key


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		if not _page_back():
			leave_page()
		get_viewport().set_input_as_handled()


## 抽传承的请求：等服务端确认，不成就说明原因。返回服务端的回执（ok = false 时什么都没变）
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
		var msg := str(ERR_TEXT.get(reason, "暂时无法操作，请确认已回到主城，稍后再试"))
		var miss := Store.draw_short(int(action.n)) if action.op == "draw" else 0
		if reason == "INHERIT_LOCKED":
			msg = "%d 级开启传承" % int(Econ.COPIES.LEVEL)
		elif reason == "INSUFFICIENT_DIAMONDS" and miss > 0:
			msg = "还差 %s 星钻" % MetaKit.fmt_int(miss)
		_stale = reason in ["ACCOUNT_CHECKING", "COMMIT_UNKNOWN", "SAVE_UNCONFIRMED"]
		_show_account()
		warn(msg)
	return reply


func _show_account() -> void:
	if is_instance_valid(page) and page.has_method("refresh"):
		page.call("refresh")


## 迟到的结果随账号核对补到了：重摆余额和份数。正在等回执时由 request_inherit 自己摆
func _account_checked() -> void:
	if _stale and not _waiting_inherit and not _closing:
		_stale = false
		_show_account()


## Esc / 返回钮先问页（演出中 = 直接看结果）：页处理了返回 true，壳就不关
func _page_back() -> bool:
	if _waiting_inherit:
		return true
	if is_instance_valid(page) and page.has_method("on_back"):
		return bool(page.call("on_back"))
	return _busy


## 页在演出：返回钮锁上（还看得见、点了交给页的 on_back）
func set_busy(on: bool) -> void:
	_busy = on
	_back.modulate.a = 0.5 if on else 1.0


# ====================================================================
# 页用得上的几样
# ====================================================================

## 本周已带回几份 / 上限：["探索 1/5", "首领 0/2"]
static func week_counts() -> Array:
	var w := Profile.weekly()
	return ["本周探索 %d/%d" % [int(w[1]), int(Econ.COPIES.WEEK_FOUND)], "首领 %d/%d" % [int(w[2]), int(Econ.COPIES.WEEK_BOSS)]]


## ctrl 里的一个点 → 界面坐标（粒子、飞图标用）
func to_ui(ctrl: CanvasItem, local: Vector2) -> Vector2:
	return _ui.get_global_transform().affine_inverse() * (ctrl.get_global_transform() * local)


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


## 整屏闪一下（加色，很快退；别当打击反馈天天用）
func flash(col := Color(1, 1, 1), a := 0.35) -> void:
	_flash.color = Color(col, a)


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
	_toast.position = Vector2((us.x - _toast.size.x) * 0.5, BAR_H - 30.0)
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


func warn(text: String) -> void:
	toast(text, BAD)
	Sfx.play("ui_deny", -9.0)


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


## 某枚传承的图标（缓存着：draw_texture_rect 只记贴图的 RID，不留引用——贴图没人拿着就会被放掉、画成白块）
static func icon(id: String) -> Texture2D:
	return _tex(str(Defs.entry(id).get("icon", "")))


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


## 「×N」可用份数小牌（图鉴右栏的标签行）：小图标 + ×N；0 份 = 图标压灰、数字发灰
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
	var n := Store.cnt(id)
	var empty := n <= 0
	ic.texture = icon(id)
	ic.modulate = Color(1, 1, 1, 1) if not empty else Color(0.5, 0.5, 0.56, 0.75)
	l.text = "×%d" % n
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
	return p

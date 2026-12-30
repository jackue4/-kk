extends Control
## PF-182：界面页离屏缓存。整页代码画的界面（系统手机、储物袋）一帧两三百次绘制，打开以后大半时间一笔没变，却每帧重提交一遍。
## 这里把那一页画进一个透明的小视口，变了才重画一次，平时屏幕上只贴一张图。故意不写 class_name。
##   var _pg: Page = Page.wrap(_panel, 12.0) as Page      # 不启用时返回 null，页面照旧每帧画
##   _pg.watch()                                          # 页面里新加了控件以后再叫一次
##
## 为什么不把页面搬进 SubViewportContainer：搬了父节点，点击、触摸、悬停、焦点、滚动、拖出去都要转一道手。
##   这里页面还在原来的位置，只把它的画布项在渲染服务器里改挂到小视口的画布上（canvas_item_set_parent），输入和排版一点不受影响。
## 小视口照屏幕上真正的像素、整像素对齐建，贴回去一格对一格，字不会糊；字号缩放仍按主视口算（控件没离开它），字库也不会多一套。
## 透明视口里画出来的是预乘过透明度的颜色，所以用预乘混合贴，淡入淡出时颜色和透明度一起乘。
##
## 两种用法：
##   lite（弱显卡手机）：从打开起就一直贴图。开合动画只动贴图（move / fade），页面本身摆在最后的位置不动，动画里一笔都不用重画。
##   其余设备：页面在动的时候（开合、悬停、按下、扫光）照旧直接画，和原来是同一条路；静下来 QUIET 秒才换成贴图，一有变化当帧换回去。
## 怎么知道变了：页面里每个控件的 draw / item_rect_changed / visibility_changed 信号（queue_redraw、改字、缩放、挪位置、显隐都会走到）。
##   只改 modulate 的动画不发信号：现在用到的两种（格子错峰、题签擦入）都在 OPEN_HOLD 里放完，漏网的由 SAFE 秒一次的兜底重画补上。

const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

const QUIET := 0.25          # 直接画的页面静下来多久换成贴图
const OPEN_HOLD := 0.9       # 刚打开至少直接画这么久（格子一格格冒出来的错峰动画最长 0.75 秒）
const SAFE := 0.5            # 兜底：贴着图时隔多久重画一次
const SAFE_LITE := 2.0       # 弱显卡上重画一次要丢一帧，变化又都有信号，隔久一点
const LONG_RUN := 60         # 连着这么多帧都在变（手指停在按钮上时那颗按钮每帧要求重画）：弱显卡改成隔几帧跟一次
const LONG_EVERY := 4

static var _able := -1
static var _mat: CanvasItemMaterial = null      # 一直留着：没人用的话引擎会把编好的着色器丢掉

var page: Control                        # 被缓存的那一页
var pad := 12.0                          # 投影、描边伸出页面多少（页面自己的单位）
var lite := false
var shots := 0                           # 重画过几次（探针读）

## lite 用：贴图相对页面最终位置再挪 / 转 / 缩多少（页面父节点的坐标）
var move := Transform2D.IDENTITY:
	set(v):
		if v != move:
			move = v
			queue_redraw()
## lite 用：贴图整体的不透明度
var fade := 1.0:
	set(v):
		if v != fade:
			fade = v
			queue_redraw()

var _sv: SubViewport = null
var _on := false                         # 页面现在画在小视口里
var _m := Transform2D.IDENTITY           # 页面父节点坐标 → 屏幕像素
var _at := Vector2.ZERO                  # 贴图左上角在屏幕上的像素
var _px := Vector2.ZERO                  # 贴图多大（像素）
var _cur := Transform2D.IDENTITY         # 上一帧页面的摆位 / 调色：直接画的页面靠它看出还在动
var _mod := Color.WHITE
var _up := 1.0                           # 上面各级父节点调的不透明度
var _quiet := 0.0
var _safe := 0.0
var _seen := -10                         # 上一次收到变化是第几帧
var _run := 0
var _late := false                       # 隔帧跟的时候欠着一次
var _asked := false                      # 这一帧已经排了一次重画


## 能不能用：只有兼容渲染器（网页 / 手机）的绘制调用贵到值得这么做，电脑原生版不碰。--pf182-no-page 单独关掉
static func usable() -> bool:
	var args := OS.get_cmdline_user_args()
	if _able < 0:
		_able = int(RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless"
				and not args.has("--pf182-no-page"))
	return _able == 1 and not PerfFlags.baseline("PF-182", args)


## 给 c 这一页加上缓存。c 要已经挂在父节点下；不启用时返回 null
static func wrap(c: Control, margin := 12.0) -> Control:
	if c == null or c.get_parent() == null or not usable():
		return null
	var n: Control = (load("res://scripts/perf_kit/pk_page.gd") as GDScript).new()
	n.set("page", c)
	n.set("pad", margin)
	# 紧跟在页面后面，叠放次序和原来一样
	c.get_parent().add_child(n)
	c.get_parent().move_child(n, c.get_index() + 1)
	return n


## 贴图用的预乘混合材质
static func premult() -> CanvasItemMaterial:
	if _mat == null:
		_mat = CanvasItemMaterial.new()
		_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	return _mat


## 趁黑幕盖着画一个看不见的点，把上面那个材质的着色器先编好，不留到第一次开页面
static func prime(host: Node) -> void:
	if not usable():
		return
	var d := Control.new()
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.material = premult()
	d.draw.connect(func() -> void: d.draw_rect(Rect2(0.0, 0.0, 1.0, 1.0), Color(0, 0, 0, 0)))
	host.add_child(d)
	d.get_tree().create_timer(0.2).timeout.connect(d.queue_free)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	material = premult()
	visible = false
	page.visibility_changed.connect(_on_vis)
	page.resized.connect(mark)
	get_viewport().size_changed.connect(mark)
	watch()
	_on_vis()


func _exit_tree() -> void:
	_drop()


## 盯住页面里的每个控件：谁要重画、谁挪了地方都算变了。重复叫没关系
func watch(n: Node = null) -> void:
	if n == null:
		n = page
	if n is Viewport:
		return
	var ci := n as CanvasItem
	if ci != null:
		if not ci.draw.is_connected(mark):
			ci.draw.connect(mark)
		# 页面自己的摆位在 _process 里比，不走信号
		if n != page and not ci.item_rect_changed.is_connected(mark):
			ci.item_rect_changed.connect(mark)
			ci.visibility_changed.connect(mark)      # 藏起来的控件不会再发 draw
	for c: Node in n.get_children():
		watch(c)


## 页面内容变了
func mark() -> void:
	_quiet = minf(_quiet, 0.0)
	if not _on:
		return
	if not lite:
		_detach()
		return
	var f := Engine.get_process_frames()
	if f == _seen:
		# 同一帧里拍完又有变化（排版晚一步）：补一次，还是只画一遍
		if not _late:
			_ask()
		return
	_run = _run + 1 if f - _seen <= 2 else 0
	_seen = f
	if _run > LONG_RUN and f % LONG_EVERY != 0:
		_late = true
		return
	_ask()


## 排到这一帧排版和重画都做完以后再拍：先拍的话后面的控件还没画好、框也可能还是旧的
func _ask() -> void:
	if not _asked:
		_asked = true
		_shoot.call_deferred()


func _on_vis() -> void:
	if is_instance_valid(page) and page.is_visible_in_tree():
		if is_processing() and _sv != null:
			return
		lite = Beat.slow()
		set_process(true)
		_quiet = -OPEN_HOLD
		_run = 0
		if lite:
			_attach()
			_ask()
	else:
		_drop()
		set_process(false)


func _process(dt: float) -> void:
	if not is_instance_valid(page):
		_drop()
		set_process(false)
		return
	var up := _up_alpha()
	if up != _up:
		_up = up
		queue_redraw()
	var cur := page.get_transform()
	var moved := cur != _cur or page.modulate != _mod
	if moved:
		_cur = cur
		_mod = page.modulate
	if lite:
		_safe += dt
		if moved or _safe > SAFE_LITE or (_late and Engine.get_process_frames() - _seen >= 2):
			_ask()
		return
	if moved:
		mark()
	if _on:
		_safe += dt
		if _safe > SAFE:
			_ask()
		return
	_quiet += dt
	if _quiet >= QUIET:
		_attach()
		_ask()


func _up_alpha() -> float:
	var a := 1.0
	var n := get_parent() as CanvasItem
	while n != null:
		a *= n.modulate.a
		n = n.get_parent() as CanvasItem
	return a


## 页面改画到小视口里
func _attach() -> void:
	if _sv == null:
		var root := get_viewport()
		_sv = SubViewport.new()
		_sv.disable_3d = true
		_sv.transparent_bg = true
		_sv.gui_disable_input = true
		_sv.handle_input_locally = false
		_sv.positional_shadow_atlas_size = 0
		_sv.size = Vector2i(2, 2)
		_sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		# 2D 画法跟主视口走，贴回去才是一样的边缘和过滤
		_sv.msaa_2d = root.msaa_2d
		_sv.use_hdr_2d = root.use_hdr_2d
		_sv.snap_2d_transforms_to_pixel = root.snap_2d_transforms_to_pixel
		_sv.snap_2d_vertices_to_pixel = root.snap_2d_vertices_to_pixel
		_sv.canvas_item_default_texture_filter = root.canvas_item_default_texture_filter
		_sv.canvas_item_default_texture_repeat = root.canvas_item_default_texture_repeat
		add_child(_sv)
	if _on:
		return
	_on = true
	_up = _up_alpha()
	RenderingServer.canvas_item_set_parent(page.get_canvas_item(), _sv.world_2d.canvas)
	visible = true
	queue_redraw()


## 页面挂回原来的地方直接画
func _detach() -> void:
	if not _on:
		return
	_on = false
	visible = false
	if not is_instance_valid(page) or not page.is_inside_tree():
		return
	var up := page.get_parent() as CanvasItem
	RenderingServer.canvas_item_set_parent(page.get_canvas_item(), up.get_canvas_item() if up != null else page.get_canvas())
	RenderingServer.canvas_item_set_draw_index(page.get_canvas_item(), page.get_index(true))


## 页面关了：挂回去、放掉小视口的显存
func _drop() -> void:
	_detach()
	_late = false
	_px = Vector2.ZERO
	if is_instance_valid(_sv):
		_sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_sv.queue_free()
	_sv = null


## 小视口按页面在屏幕上占的整像素框定大小；屏幕外面的部分不要
func _fit() -> void:
	var vp := get_viewport()
	var f := vp.get_final_transform()
	var m := f * get_global_transform_with_canvas()
	var r := m * (page.get_transform() * Rect2(Vector2(-pad, -pad), page.size + Vector2(pad, pad) * 2.0))
	r = r.intersection(f * vp.get_visible_rect())
	var at := r.position.floor()
	var px := (r.end.ceil() - at).max(Vector2(2.0, 2.0))
	if m == _m and at == _at and px == _px:
		return
	_m = m
	_at = at
	_px = px
	_sv.size = Vector2i(px)
	queue_redraw()


func _shoot() -> void:
	_asked = false
	if not _on or _sv == null or not is_inside_tree():
		return
	_fit()
	_sv.canvas_transform = Transform2D(0.0, -_at) * _m
	_sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	_safe = 0.0
	_late = false
	shots += 1


func _draw() -> void:
	if not _on or _px == Vector2.ZERO or fade <= 0.0:
		return
	draw_set_transform_matrix(move * _m.affine_inverse())
	# 预乘的图：颜色也要跟着变淡。父节点调的那份引擎只会乘到透明度上，颜色这边补上
	var c := fade * _up
	draw_texture_rect(_sv.get_texture(), Rect2(_at, _px), false, Color(c, c, c, fade))

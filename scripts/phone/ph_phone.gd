extends Control
## PH-01 手机系统 · 手机本体（负责人 2026-12-17 参考图一：屏幕右侧一台深色半透明手机）。
## 从上到下：状态栏（时间 / 灵动岛 / 信号电量）→ 角色卡（唱片式圆头像、名字、境界、右上「…」）→ 黄绿等级条（修为 已攒/这一级要、右边「等级 N」大数字、底下一根细进度）
##   → 应用格（载具、画质，红点）→「我的座驾」小组件（点了也进车库）→ 页点 → 底栏（画质齿轮、关机键 = 收起）。
## 画质点开是手机里的二级页（从右边推进来，左上「‹」回去）。
## 唤起：整台手机从右下带一点转角弹上来（回弹缓动），屏幕里的东西按顺序进场（角色卡下落、黄绿条从左擦出来、图标依次弹出、组件上浮）；收起反着走、更快。
## 不暂停世界（参考视频里人照样在跑）：键盘照常走路，点手机外面 / Esc / 关机键收起。数据都问 ph_ctl.gd 的 info()。
## 只在动画、悬停变化时重画；静止时不每帧画。故意不写 class_name。

signal closed

const S := preload("res://scripts/phone/ph_style.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Sfx := preload("res://scripts/sfx.gd")
const PkPage := preload("res://scripts/perf_kit/pk_page.gd")

const OPEN_T := 0.95           # 进场动画全长（秒）：之后只在悬停 / 换页时重画
const Q_DESC := {"auto": "按设备自动挑选", "low": "最流畅 · 最省电", "mid": "均衡", "high": "画面更细 · 影子更远", "smooth": "电脑专用 · 画面接近极高", "ultra": "电脑专用 · 全部特效"}

var ctl: Node
var touch := false
var _phone: Control
var _scr: Control
var _dock: Control
var _ft: Font
var _fb: Font
var _info: Dictionary = {}
var W := 460.0
var H := 860.0
var _base := Vector2.ZERO
var _sr := Rect2()            # 屏幕（手机本地坐标）
var _cr := Rect2()            # 内容区（手机本地坐标；_scr 的位置和大小）
var _t := 0.0
var _closing := false
var _ct := 0.0
var _page := 0.0              # 0 = 首页，1 = 画质页
var _page_to := 0
var _hits: Dictionary = {}    # 名字 → Rect2（_scr 本地坐标；底栏的以 "d_" 开头，是 _dock 本地坐标）
var _hover := ""
var _press := ""
var _press_out := false       # 按下时在手机外面（松手也在外面 = 收起）
var _launch := ""             # 点了某个应用：图标缩一下再执行
var _launch_t := 0.0
var _note := ""
var _note_t := 0.0
var _clock_t := 0.0
var _dirty := true
var _ctex: Texture2D = null   # 「我的座驾」上的车图（ph_ctl.car_tex()，手机进场放完才要，渐显）
var _ctex_t := 0.0
var _pg: PkPage = null        # PF-182：整台手机画好存成一张图，没变化就只贴图（ph_ctl 开的手机、兼容渲染器才有）
var _lite := false            # PF-182 弱显卡：里面的东西直接画成进场完的样子，进场 / 收起只动那张图
var _at := 0.0                # 画里面的东西用的时间：平时就是 _t，弱显卡一上来就是进场完
var _mn := -1                 # 状态栏上现在写的是第几分钟
var _na := 0.0                # 底下那句提示现在画的是几分透明
var _car_asked := false
var _in_done := false         # 进场放完后补过最后一笔（帧率低时最后一帧可能停在半截）


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ft = VK.title()
	_fb = VK.body()
	_phone = Control.new()
	_phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone.draw.connect(_draw_phone)
	add_child(_phone)
	_scr = Control.new()
	_scr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scr.clip_contents = true
	_scr.draw.connect(_draw_screen)
	_phone.add_child(_scr)
	_dock = Control.new()
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.draw.connect(_draw_dock)
	_phone.add_child(_dock)
	refresh()
	_layout()
	resized.connect(_layout)
	# 黑幕底下先走一遍界面的那台（glyph_prime.gd）只为排字，不用缓存
	if ctl != null and is_instance_valid(ctl) and is_same(ctl.get("phone"), self):
		_pg = PkPage.wrap(_phone, 24.0) as PkPage
	_lite = _pg != null and _pg.lite
	_at = OPEN_T * 2.0 if _lite else _t
	if _lite:
		# 刚进树的控件自己会画第一遍：车图先拿到手、不再另外要求重画，免得打开那一帧把整页画两遍
		_car_lite()
		_dirty = false
	Sfx.play("ui_page_open", -9.0)


func refresh() -> void:
	if ctl != null and is_instance_valid(ctl):
		_info = ctl.call("info")
	_dirty = true


func _layout() -> void:
	var vs := size if size.x > 10.0 else get_viewport_rect().size
	H = clampf(vs.y * 0.9, 480.0, 900.0)
	W = roundf(H * 0.535)
	H = roundf(H)
	_base = Vector2(roundf(vs.x - W - maxf(vs.x * 0.05, 24.0)), roundf((vs.y - H) * 0.5))
	_phone.size = Vector2(W, H)
	_phone.pivot_offset = Vector2(W * 0.5, H * 0.62)
	var bez := roundf(W * 0.03)
	_sr = Rect2(Vector2(bez, bez), Vector2(W - bez * 2.0, H - bez * 2.0))
	var top := roundf(H * 0.062)
	var dock_h := roundf(H * 0.1)
	_cr = Rect2(_sr.position + Vector2(0.0, top), Vector2(_sr.size.x, _sr.size.y - top - dock_h))
	_scr.position = _cr.position
	_scr.size = _cr.size
	_dock.position = Vector2(_sr.position.x, _sr.end.y - dock_h)
	_dock.size = Vector2(_sr.size.x, dock_h)
	_dirty = true


func close() -> void:
	if _closing:
		return
	_closing = true
	_ct = 0.0
	Sfx.play("ui_page_close", -10.0)


func _process(dt: float) -> void:
	_t += dt
	_at = OPEN_T * 2.0 if _lite else _t
	if _closing:
		_ct += dt
	_note_t = maxf(_note_t - dt, 0.0)
	# 整台手机：进场回弹 / 收起下沉
	var k := S.out_back(S.seg(_t, 0.0, 0.5), 1.1)
	var a := S.out_cubic(S.seg(_t, 0.0, 0.18))
	var off := Vector2(56.0, H * 0.3) * (1.0 - k)
	var rot := deg_to_rad(8.0) * (1.0 - k)
	var sc := lerpf(0.9, 1.0, k)
	if _closing:
		var c := S.in_cubic(S.seg(_ct, 0.0, 0.24))
		off += Vector2(40.0, H * 0.34) * c
		rot += deg_to_rad(6.0) * c
		sc *= lerpf(1.0, 0.94, c)
		a *= 1.0 - S.seg(_ct, 0.08, 0.16)
		if _ct >= 0.26:
			closed.emit()
			queue_free()
			return
	if _lite:
		# 和下面摆控件是同一个位置：绕 pivot_offset 转和缩，再挪过去
		_phone.position = _base
		var pv := _base + _phone.pivot_offset
		_pg.move = Transform2D(rot, Vector2(sc, sc), 0.0, pv + off) * Transform2D(0.0, -pv)
		_pg.fade = a
	else:
		_phone.position = _base + off
		_phone.rotation = rot
		_phone.scale = Vector2(sc, sc)
		_phone.modulate.a = a
	# 换页
	var pg := move_toward(_page, float(_page_to), dt * 4.2)
	if pg != _page:
		_page = pg
		_dirty = true
	# 点应用：图标按下去再弹回来，0.16 秒后执行
	if _launch != "":
		_launch_t += dt
		_dirty = true
		if _launch_t >= 0.16:
			var what := _launch
			_launch = ""
			_run(what)
	_clock_t += dt
	if _clock_t > 5.0:
		_clock_t = 0.0
		if _pg == null or int(Time.get_time_dict_from_system()["minute"]) != _mn:
			_phone.queue_redraw()
	if _lite:
		_car_lite()
	elif _ctex == null and _t > OPEN_T * 0.8 and not _closing and ctl != null and is_instance_valid(ctl):
		_ctex = ctl.call("car_tex")
		_ctex_t = 0.0
	if _ctex != null and _ctex_t < 0.6:
		_ctex_t += dt
		_dirty = true
	if _pg != null:
		_redraw()
		return
	var anim := _t < OPEN_T or _closing or _note_t > 0.0
	if anim or _dirty:
		_dirty = false
		queue_redraw()
		_phone.queue_redraw()
		_scr.queue_redraw()
		_dock.queue_redraw()


## 有缓存时只重画真变了的那几块：右侧暗角只在开合时变；机身只有时间和提示会变（尺寸变了控件自己会重画）；里面和底栏看悬停、换页、数据
func _redraw() -> void:
	if _t < OPEN_T or _closing:
		queue_redraw()
	var na := clampf(_note_t * 3.0, 0.0, 1.0)
	if na != _na:
		_na = na
		_phone.queue_redraw()
	if not _in_done and _t >= OPEN_T:
		_in_done = true
		_dirty = _dirty or not _lite
	if _dirty or (_t < OPEN_T and not _lite):
		_dirty = false
		_scr.queue_redraw()
		_dock.queue_redraw()


## 弱显卡：车图早拍好了就直接用；没有就等进场放完再拍，拍完一次换上，不做渐显（渐显的每一帧都要重画整页）
func _car_lite() -> void:
	if _ctex != null or _closing or ctl == null or not is_instance_valid(ctl):
		return
	_ctex = ctl.call("car_ready")
	if _ctex != null:
		_ctex_t = 0.6
		_dirty = true
	elif _t > OPEN_T and not _car_asked:
		_car_asked = true
		ctl.call("car_tex")


# ====================================================================
# 画
# ====================================================================

## 手机后面压一层右侧暗角（世界照常走，只把手机托出来）
func _draw() -> void:
	var vs := size
	var a := S.out_cubic(S.seg(_t, 0.0, 0.3)) * (1.0 - (S.seg(_ct, 0.0, 0.22) if _closing else 0.0))
	if a <= 0.0:
		return
	var x0 := vs.x * 0.45
	var pts := PackedVector2Array([Vector2(x0, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(x0, vs.y)])
	var cols := PackedColorArray([Color(0, 0, 0, 0), Color(0.02, 0.02, 0.03, 0.42 * a), Color(0.02, 0.02, 0.03, 0.42 * a), Color(0, 0, 0, 0)])
	draw_polygon(pts, cols)


func _draw_phone() -> void:
	var ci := _phone
	var R := Rect2(Vector2.ZERO, Vector2(W, H))
	var rad := W * 0.12
	# 外壳：软影 + 深色机身 + 一圈亮边（金属中框）
	S.fill(ci, Rect2(R.position + Vector2(-2, 10), R.size + Vector2(4, 6)), rad + 2.0, Color(0, 0, 0, 0.32))
	S.fill(ci, R, rad, Color("2a2d32"), Color("15171a"))
	S.edge(ci, R.grow(-1.0), rad - 1.0, Color(1, 1, 1, 0.22), 1.6)
	S.edge(ci, R.grow(-3.5), rad - 3.5, Color(0, 0, 0, 0.5), 1.2)
	# 屏幕：深色半透明，下半偏暖（参考图里透着后面的街景）
	var srad := rad - _sr.position.x
	S.fill(ci, _sr, srad, S.SCREEN_T, S.SCREEN_B)
	# 屏幕顶上一层淡反光
	S.poly(ci, PackedVector2Array([_sr.position + Vector2(srad, 0), _sr.position + Vector2(_sr.size.x * 0.62, 0), _sr.position + Vector2(_sr.size.x * 0.30, _sr.size.y * 0.4), _sr.position + Vector2(0, _sr.size.y * 0.4), _sr.position + Vector2(0, srad)]), Color(1, 1, 1, 0.025))
	_draw_status(ci)
	if _note_t > 0.0:
		var na := clampf(_note_t * 3.0, 0.0, 1.0)
		var fs := int(H * 0.022)
		var tw := VK.text_w(_fb, _note, fs) + 36.0
		var nr := Rect2(Vector2((W - tw) * 0.5, _cr.end.y - H * 0.07), Vector2(tw, H * 0.045))
		S.fill(ci, nr, nr.size.y * 0.5, Color(0.05, 0.05, 0.06, 0.9 * na))
		VK.text(ci, _fb, _note, nr.get_center().x, nr.get_center().y, fs, Color(1, 1, 1, na), 1)


func _draw_status(ci: CanvasItem) -> void:
	var y := _sr.position.y + H * 0.032
	var fs := int(H * 0.021)
	var tm := Time.get_time_dict_from_system()
	_mn = int(tm["minute"])
	VK.text(ci, _ft, "%02d:%02d" % [int(tm["hour"]), int(tm["minute"])], _sr.position.x + W * 0.085, y, fs, S.TXT, 0)
	# 灵动岛
	var iw := W * 0.3
	S.fill(ci, Rect2(Vector2((W - iw) * 0.5, y - H * 0.0155), Vector2(iw, H * 0.031)), H * 0.0155, Color(0.02, 0.02, 0.025))
	# 信号四格 + 电池
	var x := _sr.end.x - W * 0.2
	for i in 4:
		var h := H * (0.006 + 0.0035 * float(i))
		S.fill(ci, Rect2(Vector2(x + float(i) * W * 0.014, y + H * 0.009 - h), Vector2(W * 0.009, h)), 1.0, Color(1, 1, 1, 0.92 if i < 3 else 0.35))
	var br := Rect2(Vector2(x + W * 0.075, y - H * 0.007), Vector2(W * 0.06, H * 0.015))
	S.edge(ci, br, 3.0, Color(1, 1, 1, 0.6), 1.2)
	S.fill(ci, Rect2(br.position + Vector2(2.5, 2.5), Vector2(br.size.x * 0.34, br.size.y - 5.0)), 1.5, Color("ff5a6b"))
	S.fill(ci, Rect2(Vector2(br.end.x + 1.5, y - H * 0.003), Vector2(2.0, H * 0.006)), 1.0, Color(1, 1, 1, 0.6))


## 内容区：首页和画质页并排，按 _page 滑
func _draw_screen() -> void:
	_hits.clear()
	var e := S.io(_page)
	var w := _cr.size.x
	if _page < 0.999:
		_draw_home(-w * 0.32 * e, 1.0 - e * 0.85)
	if _page > 0.001:
		_draw_quality(w * (1.0 - e), e)


func _draw_home(ox: float, al: float) -> void:
	var ci := _scr
	var w := _cr.size.x
	var h := _cr.size.y
	var t := _at
	# ---- 角色卡 ----
	var pa := S.out_cubic(S.seg(t, 0.10, 0.32)) * al
	var py := -14.0 * (1.0 - S.out_cubic(S.seg(t, 0.10, 0.32)))
	# 背后的大号淡字水印（参考图卡片里那几个大字母）
	VK.text(ci, _ft, "GO!", ox + w * 1.02, py + h * 0.105, int(h * 0.2), Color(1, 1, 1, 0.045 * pa), 2)
	var av_c := Vector2(ox + w * 0.205, py + h * 0.136)
	var av_r := w * 0.152
	var nm := str(_info.get("name", "同学"))
	var nfs := VK.fit_fs(_ft, nm, int(h * 0.047), w * 0.5, 14)
	VK.text(ci, _ft, nm, ox + w * 0.405, py + h * 0.078, nfs, Color(1, 1, 1, pa), 0)
	var lx := ox + w * 0.405
	var lfs := int(h * 0.026)
	lx += VK.text(ci, _fb, "段位", lx, py + h * 0.135, lfs, Color(1, 1, 1, 0.55 * pa), 0) + 8.0
	VK.text(ci, _ft, str(_info.get("realm", "")), lx, py + h * 0.135, int(h * 0.03), Color(S.LIME, pa), 0)
	var mc := Vector2(ox + w * 0.915, py + h * 0.038)
	S.dot(ci, mc, h * 0.024, Color(0, 0, 0, 0.28 * pa))
	S.icon(ci, "more", mc, h * 0.03, Color(1, 1, 1, 0.85 * pa))
	_hits["more"] = Rect2(mc - Vector2(24, 24), Vector2(48, 48))
	# ---- 黄绿等级条：从左擦出来 ----
	var bk := S.out_cubic(S.seg(t, 0.18, 0.34))
	var bar := Rect2(Vector2(ox, h * 0.215), Vector2(w, h * 0.088))
	if bk > 0.0:
		var bw := bar.size.x * bk
		S.poly(ci, PackedVector2Array([bar.position, bar.position + Vector2(bw, 0), bar.position + Vector2(bw - bar.size.y * 0.2 * (1.0 - bk), bar.size.y), bar.position + Vector2(0, bar.size.y)]), Color(S.LIME, al))
		S.poly(ci, PackedVector2Array([bar.position, bar.position + Vector2(bw, 0), bar.position + Vector2(bw, bar.size.y * 0.42), bar.position + Vector2(0, bar.size.y * 0.42)]), Color(1, 1, 1, 0.13 * al))
		var ta := S.seg(t, 0.32, 0.2) * al
		var lv := int(_info.get("lv", 1))
		var xp := float(_info.get("xp", 0.0))
		var need := maxf(float(_info.get("need", 1.0)), 1.0)
		var yk := bar.position.y + bar.size.y * 0.56
		var xs := "%s/%s" % [_short(xp * S.out_cubic(S.seg(t, 0.32, 0.5))), _short(need)]
		VK.text(ci, _ft, xs, bar.position.x + w * 0.045, yk + bar.size.y * 0.06, int(h * 0.03), Color(S.INK, ta), 0)
		var nfs2 := int(h * 0.064)
		var ex := bar.end.x - w * 0.1
		_chev(ci, Vector2(bar.end.x - w * 0.058, yk - bar.size.y * 0.04), h * 0.0085, Color(S.INK, ta))
		var nw := VK.text(ci, _ft, str(lv), ex, yk - bar.size.y * 0.02, nfs2, Color(S.INK, ta), 2)
		VK.text(ci, _fb, "等级", ex - nw - 8.0, yk + bar.size.y * 0.08, int(h * 0.024), Color(S.INK, ta), 2)
		# 底下一根细进度（黑槽 + 白条）
		var tr := Rect2(Vector2(bar.position.x + w * 0.04, bar.end.y - h * 0.0125), Vector2((w * 0.92) * bk, h * 0.0062))
		S.fill(ci, tr, tr.size.y * 0.5, Color(S.INK, 0.85 * al))
		var fk := clampf(xp / need, 0.0, 1.0) * S.out_cubic(S.seg(t, 0.36, 0.5))
		if fk > 0.002:
			S.fill(ci, Rect2(tr.position, Vector2(maxf(tr.size.x * fk, tr.size.y), tr.size.y)), tr.size.y * 0.5, Color(1, 1, 1, al))
	_hits["rank"] = bar      # 点等级条看每一级开放什么
	# 头像：唱片式（黑底 + 几道纹 + 里面一圈境界色 + 头像图），压在等级条上
	_draw_avatar(ci, av_c, av_r, pa)
	# ---- 应用格 ----
	var apps: Array = [["car", "载具", bool(_info.get("car_dot", false))], ["quality", "画质", false], ["quest", "任务", bool(_info.get("quest_dot", false))],
			["season", "计划", bool(_info.get("season_dot", false))]]
	var gy := h * 0.335
	var ir := w * 0.092
	for i in apps.size():
		var ap: Array = apps[i]
		var key := "app_" + str(ap[0])
		var k := S.out_back(S.seg(t, 0.26 + 0.05 * float(i), 0.34), 1.8)
		var ia := S.seg(t, 0.26 + 0.05 * float(i), 0.12) * al
		var c := Vector2(ox + w * (0.125 + 0.25 * float(i)), gy + ir)
		var sc := lerpf(0.4, 1.0, k)
		if _hover == key:
			sc *= 1.06
		if _press == key or _launch == key:
			sc *= 0.9 if _launch_t < 0.08 or _launch == "" else lerpf(0.9, 1.0, S.seg(_launch_t, 0.08, 0.08))
		_app_icon(ci, c, ir * sc, str(ap[0]), ia, bool(ap[2]))
		VK.text(ci, _fb, str(ap[1]), c.x, c.y + ir + h * 0.032, int(h * 0.026), Color(1, 1, 1, 0.92 * ia), 1)
		_hits[key] = Rect2(c - Vector2(ir, ir) * 1.1, Vector2(ir, ir) * 2.2 + Vector2(0, h * 0.04))
	# ---- 我的座驾 ----
	_draw_widget(ci, Rect2(Vector2(ox + w * 0.05, h * 0.5), Vector2(w * 0.9, h * 0.285)), al)
	# ---- 两张小卡：车库收集 / 画质 ----
	var mw := (w * 0.9 - w * 0.04) * 0.5
	_draw_mini(ci, Rect2(Vector2(ox + w * 0.05, h * 0.8), Vector2(mw, h * 0.105)), "garage", al, 0.46)
	_draw_mini(ci, Rect2(Vector2(ox + w * 0.05 + mw + w * 0.04, h * 0.8), Vector2(mw, h * 0.105)), "quality", al, 0.5)
	# 页点
	var da := S.seg(t, 0.5, 0.2) * al
	S.dot(ci, Vector2(ox + w * 0.5 - 7.0, h * 0.945), 3.2, Color(1, 1, 1, 0.95 * da))
	S.dot(ci, Vector2(ox + w * 0.5 + 7.0, h * 0.945), 3.2, Color(1, 1, 1, 0.32 * da))


func _draw_avatar(ci: CanvasItem, c: Vector2, r: float, a: float) -> void:
	S.dot(ci, c + Vector2(0, 5), r + 3.0, Color(0, 0, 0, 0.35 * a))
	S.dot(ci, c, r, Color(0.05, 0.055, 0.06, a))
	for k: float in [0.93, 0.86, 0.8]:
		S.ring(ci, c, r * k, 1.0, Color(1, 1, 1, 0.07 * a))
	S.ring(ci, c, r - 1.0, 1.5, Color(1, 1, 1, 0.16 * a))
	var ir := r * 0.72
	var col: Color = _info.get("realm_col", Color("7aa0ff"))
	S.dot(ci, c, ir + 2.0, Color(0, 0, 0, 0.6 * a))
	S.dot(ci, c, ir, Color(col.lerp(Color.WHITE, 0.55), a))
	S.dot(ci, c + Vector2(0, ir * 0.35), ir * 0.78, Color(col, 0.45 * a))
	var tex: Variant = _info.get("avatar")
	if tex is Texture2D:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 48:
			var d := Vector2.from_angle(TAU * float(i) / 48.0)
			pts.append(c + d * ir)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		ci.draw_colored_polygon(pts, Color(1, 1, 1, a), uvs, tex as Texture2D)
	S.ring(ci, c, ir, 2.0, Color(1, 1, 1, 0.5 * a))


func _app_icon(ci: CanvasItem, c: Vector2, r: float, nm: String, a: float, dot: bool) -> void:
	if a <= 0.0:
		return
	S.dot(ci, c + Vector2(0, 3), r + 1.0, Color(0, 0, 0, 0.3 * a))
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in 40:
		var d := Vector2.from_angle(TAU * float(i) / 40.0)
		pts.append(c + d * r)
		cols.append(S.ICON_T.lerp(S.ICON_B, d.y * 0.5 + 0.5) * Color(1, 1, 1, a))
	ci.draw_polygon(pts, cols)
	S.ring(ci, c, r - 0.8, 1.4, Color(1, 1, 1, 0.14 * a), PI * 1.1, PI * 1.9)
	S.icon(ci, nm, c, r * 1.02, Color(1, 1, 1, a))
	if dot:
		S.badge(ci, c + Vector2(r * 0.74, -r * 0.74), r * 0.24, a)


func _draw_widget(ci: CanvasItem, r: Rect2, al: float) -> void:
	var k := S.out_cubic(S.seg(_at, 0.38, 0.4))
	var a := k * al
	if a <= 0.0:
		return
	r.position.y += 26.0 * (1.0 - k)
	var hv := _hover == "widget"
	var rad := r.size.x * 0.07
	S.fill(ci, r, rad, Color(1, 1, 1, (0.085 if hv else 0.06) * a), Color(1, 1, 1, 0.025 * a))
	# 右半边一块斜切的亮面，托住车图（像参考图卡片的底纹）
	S.poly(ci, PackedVector2Array([Vector2(r.position.x + r.size.x * 0.5, r.position.y), Vector2(r.end.x - rad, r.position.y),
		Vector2(r.end.x, r.position.y + rad), Vector2(r.end.x, r.position.y + r.size.y * 0.66), Vector2(r.position.x + r.size.x * 0.36, r.position.y + r.size.y * 0.66)]),
		Color(1, 1, 1, 0.035 * a))
	S.edge(ci, r, rad, Color(1, 1, 1, 0.1 * a), 1.2)
	var car: Dictionary = _info.get("car", {})
	var h := _cr.size.y
	var x := r.position.x + r.size.x * 0.07
	# 粉色竖条 + 小标题
	S.fill(ci, Rect2(Vector2(x, r.position.y + h * 0.03), Vector2(4.0, h * 0.026)), 2.0, Color(S.PINK, a))
	VK.text(ci, _fb, "座驾预览" if _info.get("room", false) else "我的座驾", x + 12.0, r.position.y + h * 0.043, int(h * 0.024), Color(1, 1, 1, 0.62 * a), 0)
	# 车图（右边）：没渲好之前先放一个淡剪影
	var iw := r.size.x * 0.6
	var ir := Rect2(Vector2(r.end.x - iw - r.size.x * 0.01, r.position.y + h * 0.045), Vector2(iw, iw * 0.6))
	var ck := S.out_cubic(clampf(_ctex_t / 0.5, 0.0, 1.0)) if _ctex != null else 0.0
	if ck < 1.0:
		S.icon(ci, "car", ir.get_center() + Vector2(0, h * 0.01), r.size.x * 0.36, Color(1, 1, 1, 0.12 * a * (1.0 - ck)))
	if _ctex != null:
		ci.draw_texture_rect(_ctex, Rect2(ir.position + Vector2(14.0 * (1.0 - ck), 0), ir.size), false, Color(1, 1, 1, a * ck))
	VK.text(ci, _ft, str(car.get("name", "")), x, r.position.y + h * 0.1, int(h * 0.05), Color(1, 1, 1, a), 0)
	# 类型签（黄绿小签）+ 类型
	var tg := str(car.get("tag", ""))
	if tg != "":
		var tw := VK.text_w(_fb, tg, int(h * 0.019)) + 12.0
		var tr := Rect2(Vector2(x, r.position.y + h * 0.132), Vector2(tw, h * 0.028))
		S.fill(ci, tr, 3.0, Color(S.LIME, a))
		VK.text(ci, _fb, tg, tr.get_center().x, tr.get_center().y, int(h * 0.019), Color(S.INK, a), 1)
	VK.text(ci, _fb, str(car.get("kind", "")), x, r.position.y + h * 0.18, int(h * 0.022), Color(1, 1, 1, 0.55 * a), 0)
	# 三格数值（底下一排，中间细竖线隔开）
	var st: Array = [["极速", "%d" % int(car.get("top", 0)), "km/h"], ["加速", "%.1f" % float(car.get("acc", 0.0)), "秒"], ["操控", "%d" % int(car.get("handle", 0)), "/10"]]
	var cw := (r.size.x - r.size.x * 0.14) / 3.0
	var yy := r.position.y + h * 0.238
	ci.draw_line(Vector2(x, yy - h * 0.045), Vector2(r.end.x - r.size.x * 0.07, yy - h * 0.045), Color(1, 1, 1, 0.07 * a), 1.0)
	for i in 3:
		var cx := x + cw * float(i)
		if i > 0:
			ci.draw_line(Vector2(cx - cw * 0.08, yy - h * 0.025), Vector2(cx - cw * 0.08, yy + h * 0.028), Color(1, 1, 1, 0.08 * a), 1.0)
		VK.text(ci, _fb, str(st[i][0]), cx, yy - h * 0.02, int(h * 0.02), Color(1, 1, 1, 0.5 * a), 0)
		var vw := VK.text(ci, _ft, str(st[i][1]), cx, yy + h * 0.016, int(h * 0.036), Color(S.LIME if i == 0 else Color.WHITE, a), 0)
		VK.text(ci, _fb, str(st[i][2]), cx + vw + 4.0, yy + h * 0.02, int(h * 0.018), Color(1, 1, 1, 0.45 * a), 0)
	# 右上「车库」+ 小箭头
	var gx := r.end.x - r.size.x * 0.06
	_chev(ci, Vector2(gx - h * 0.006, r.position.y + h * 0.043), h * 0.009, Color(1, 1, 1, 0.75 * a))
	VK.text(ci, _fb, "车库", gx - h * 0.026, r.position.y + h * 0.043, int(h * 0.023), Color(1, 1, 1, 0.75 * a), 2)
	_hits["widget"] = r


## 小卡：garage = 车库收集（已拥有 n/总数 + 分段进度），quality = 当前画质档
func _draw_mini(ci: CanvasItem, r: Rect2, what: String, al: float, delay: float) -> void:
	var k := S.out_cubic(S.seg(_at, delay, 0.4))
	var a := k * al
	if a <= 0.0:
		return
	r.position.y += 20.0 * (1.0 - k)
	var key := "mini_" + what
	var h := _cr.size.y
	var rad := r.size.y * 0.24
	S.fill(ci, r, rad, Color(1, 1, 1, (0.085 if _hover == key else 0.06) * a), Color(1, 1, 1, 0.025 * a))
	S.edge(ci, r, rad, Color(1, 1, 1, 0.1 * a), 1.2)
	var ic := Vector2(r.position.x + r.size.y * 0.42, r.position.y + r.size.y * 0.5)
	var ir := r.size.y * 0.27
	S.dot(ci, ic, ir, Color(S.ICON_T, a))
	S.icon(ci, "car" if what == "garage" else "quality", ic, ir * 1.15, Color(1, 1, 1, a))
	var tx := ic.x + ir + r.size.x * 0.07
	if what == "garage":
		var n := int(_info.get("own_n", 0))
		var tot := maxi(int(_info.get("car_n", 1)), 1)
		VK.text(ci, _fb, "车库", tx, r.position.y + r.size.y * 0.3, int(h * 0.019), Color(1, 1, 1, 0.55 * a), 0)
		var vw := VK.text(ci, _ft, str(n), tx, r.position.y + r.size.y * 0.62, int(h * 0.036), Color(S.LIME, a), 0)
		VK.text(ci, _fb, "/%d 已拥有" % tot, tx + vw + 3.0, r.position.y + r.size.y * 0.65, int(h * 0.018), Color(1, 1, 1, 0.55 * a), 0)
		var sw := (r.end.x - tx - r.size.x * 0.08) / float(tot)
		for i in tot:
			S.fill(ci, Rect2(Vector2(tx + sw * float(i), r.position.y + r.size.y * 0.84), Vector2(sw - 3.0, 3.0)), 1.5, Color(S.LIME, a) if i < n else Color(1, 1, 1, 0.14 * a))
	else:
		VK.text(ci, _fb, "画质", tx, r.position.y + r.size.y * 0.3, int(h * 0.019), Color(1, 1, 1, 0.55 * a), 0)
		var ql := str(_info.get("q_label", ""))
		var qfs := VK.fit_fs(_ft, ql, int(h * 0.03), r.end.x - tx - r.size.x * 0.12, 10)
		VK.text(ci, _ft, ql, tx, r.position.y + r.size.y * 0.64, qfs, Color(1, 1, 1, a), 0)
		_chev(ci, Vector2(r.end.x - r.size.x * 0.08, r.position.y + r.size.y * 0.5), h * 0.01, Color(1, 1, 1, 0.5 * a))
	_hits[key] = r


## 小箭头（正文字体在网页上没有这个符号，画出来）
func _chev(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-0.45, -1.0) * s, c + Vector2(0.45, 0.0) * s, c + Vector2(-0.45, 1.0) * s]), col, maxf(s * 0.28, 1.5), true)


## 画质二级页
func _draw_quality(ox: float, al: float) -> void:
	var ci := _scr
	var w := _cr.size.x
	var h := _cr.size.y
	# 画质与帧率分别渲染选中态，避免让玩家误以为切换档位也会切换限帧。
	var bc := Vector2(ox + w * 0.075, h * 0.045)
	S.icon(ci, "back", bc, h * 0.032, Color(1, 1, 1, al))
	VK.text(ci, _ft, "画质与帧率", ox + w * 0.13, h * 0.045, int(h * 0.04), Color(1, 1, 1, al), 0)
	_hits["q_back"] = Rect2(Vector2(ox, 0), Vector2(w * 0.4, h * 0.09))
	VK.text(ci, _fb, "当前：" + str(_info.get("q_label", "")), ox + w * 0.075, h * 0.105, int(h * 0.022), Color(1, 1, 1, 0.5 * al), 0)
	var opts: Array = _info.get("q_opts", [])
	var cur := str(_info.get("q_cur", ""))
	var y := h * 0.15
	var rh := h * minf(0.094, 0.47 / maxf(float(opts.size()), 1.0))      # 电脑上有六档，挤一挤，下面的帧率才放得下
	for i in opts.size():
		var o: Array = opts[i]
		var id := str(o[0])
		var on := id == cur
		var rr := Rect2(Vector2(ox + w * 0.05, y), Vector2(w * 0.9, rh - h * 0.014))
		var key := "q_" + id
		var bg := Color(1, 1, 1, 0.1) if on else Color(1, 1, 1, 0.045 + (0.03 if _hover == key else 0.0))
		S.fill(ci, rr, rr.size.y * 0.28, Color(bg, bg.a * al))
		if on:
			S.fill(ci, Rect2(rr.position + Vector2(0, rr.size.y * 0.22), Vector2(5.0, rr.size.y * 0.56)), 2.5, Color(S.LIME, al))
			S.icon(ci, "check", Vector2(rr.end.x - rr.size.y * 0.5, rr.get_center().y), rr.size.y * 0.42, Color(S.LIME, al))
		VK.text(ci, _ft, str(o[1]), rr.position.x + w * 0.06, rr.position.y + rr.size.y * 0.36, int(h * 0.032), Color(1, 1, 1, al), 0)
		VK.text(ci, _fb, str(Q_DESC.get(id, "")), rr.position.x + w * 0.06, rr.position.y + rr.size.y * 0.72, int(h * 0.02), Color(1, 1, 1, 0.5 * al), 0)
		_hits[key] = rr
		y += rh
	VK.text(ci, _fb, "视距、远景这几项下次进图时生效", ox + w * 0.5, y + h * 0.035, int(h * 0.02), Color(1, 1, 1, 0.38 * al), 1)

	_draw_fps(ox, y + h * 0.11, al)


func _draw_fps(ox: float, y: float, al: float) -> void:
	var w := _cr.size.x
	var h := _cr.size.y
	var x := ox + w * 0.05
	var cur := int(_info.get("fps", 0))
	VK.text(_scr, _ft, "帧率上限", x + w * 0.025, y, int(h * 0.031), Color(1, 1, 1, al), 0)
	if bool(_info.get("fps_locked", false)):
		# 兼容模板始终封顶，只显示实际值，不提供点了也不会生效的选项。
		VK.text(_scr, _fb, "兼容版固定 30 帧", x + w * 0.025, y + h * 0.063, int(h * 0.026), Color(S.LIME, al), 0)
		return
	var opts: Array = _info.get("fps_opts", [])
	var step := w * 0.92 / maxf(1.0, float(opts.size()))
	for i in opts.size():
		var limit := int(opts[i])
		var key := "q_fps_" + str(limit)
		var r := Rect2(x + step * i, y + h * 0.041, step - w * 0.02, h * 0.081)
		var on := cur == limit
		var bg := Color(S.LIME, al) if on else Color(1, 1, 1, (0.16 if _hover == key else 0.08) * al)
		S.fill(_scr, r, r.size.y * 0.25, bg)
		var fg := Color(0.06, 0.09, 0.12, al) if on else Color(1, 1, 1, al)
		VK.text(_scr, _ft, "不限" if limit == 0 else str(limit), r.get_center().x, r.get_center().y, int(h * 0.031), fg, 1)
		_hits[key] = r


func _draw_dock() -> void:
	var ci := _dock
	var r := Rect2(Vector2.ZERO, _dock.size)
	var a := S.seg(_at, 0.3, 0.25)
	# 底栏：比屏幕再深一层，上沿一道细线
	var rad := W * 0.12 - _sr.position.x
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y)])
	for i in 9:
		var an := float(i) / 8.0 * PI * 0.5
		pts.append(Vector2(r.end.x - rad + cos(an) * rad, r.end.y - rad + sin(an) * rad))
	for i in 9:
		var an := PI * 0.5 + float(i) / 8.0 * PI * 0.5
		pts.append(Vector2(r.position.x + rad + cos(an) * rad, r.end.y - rad + sin(an) * rad))
	VK.fill(ci, pts, Color(0.06, 0.065, 0.075, 0.55))
	ci.draw_line(r.position + Vector2(rad * 0.5, 0), Vector2(r.end.x - rad * 0.5, r.position.y), Color(1, 1, 1, 0.07), 1.0)
	var items: Array = [["gear", "d_gear"], ["power", "d_power"]]
	for i in items.size():
		var c := Vector2(r.size.x * (0.3 + 0.4 * float(i)), r.size.y * 0.42)
		var key := str(items[i][1])
		var s := r.size.y * 0.36 * (1.08 if _hover == key else 1.0) * (0.9 if _press == key else 1.0)
		S.icon(ci, str(items[i][0]), c, s, Color(1, 1, 1, 0.9 * a))
		_hits[key] = Rect2(c - Vector2(r.size.y * 0.45, r.size.y * 0.4), Vector2(r.size.y * 0.9, r.size.y * 0.8))


static func _short(v: float) -> String:
	if v >= 1.0e8:
		return "%.1f亿" % (v / 1.0e8)
	if v >= 1.0e5:
		return "%.1f万" % (v / 1.0e4)
	return str(int(v))


# ====================================================================
# 输入
# ====================================================================

## 屏幕坐标 → 命中哪一块（"" = 手机上的空处，"@out" = 手机外面）
func _hit(p: Vector2) -> String:
	var tf := _phone.get_global_transform()
	if _lite:
		tf = get_global_transform() * _pg.move * _phone.get_transform()      # 按看见的位置算
	var lp := tf.affine_inverse() * p
	if not Rect2(Vector2.ZERO, Vector2(W, H)).has_point(lp):
		return "@out"
	var dp := lp - _dock.position
	for k: String in _hits:
		if k.begins_with("d_") and (_hits[k] as Rect2).has_point(dp):
			return k
	var sp := lp - _scr.position
	if Rect2(Vector2.ZERO, _scr.size).has_point(sp):
		for k: String in _hits:
			if not k.begins_with("d_") and (_hits[k] as Rect2).has_point(sp):
				if k.begins_with("q_") == (_page_to == 1):
					return k
	return ""


func _gui_input(e: InputEvent) -> void:
	if _closing:
		return
	if e is InputEventMouseMotion:
		var h := _hit((e as InputEventMouseMotion).position)
		if h == "@out":
			h = ""
		if h != _hover:
			_hover = h
			_dirty = true
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
		accept_event()
	elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		var h := _hit(mb.position)
		if mb.pressed:
			_press = h if h != "@out" else ""
			_press_out = h == "@out"
			_dirty = true
		else:
			if _press_out and h == "@out":
				ctl.call("close_phone")
			elif _press != "" and h == _press:
				tap(h)
			_press = ""
			_press_out = false
			_dirty = true
		accept_event()
	elif e is InputEventMouseButton:
		accept_event()      # 滚轮 / 右键：别漏到镜头上


## 点了某一块（自检也直接调这个）
func tap(k: String) -> void:
	if _closing or _launch != "":
		return
	match k:
		"app_car", "widget", "mini_garage":
			var why := str(ctl.call("garage_block"))
			if why != "":
				say(why)
				return
			Sfx.play("ui_click", -6.0)
			_launch = "app_car"
			_launch_t = 0.0
		"app_quest", "app_season":
			var no := str(ctl.call("quest_block"))
			if no != "":
				say(no)
				return
			Sfx.play("ui_click", -6.0)
			_launch = k
			_launch_t = 0.0
		"rank":
			var not_now := str(ctl.call("rank_block"))
			if not_now != "":
				say(not_now)
				return
			Sfx.play("ui_click", -6.0)
			ctl.call("open_rank")
		"app_quality", "d_gear", "mini_quality":
			Sfx.play("ui_click", -8.0)
			refresh()
			_page_to = 1
		"q_back":
			Sfx.play("ui_click", -10.0)
			_page_to = 0
		"d_power":
			ctl.call("close_phone")
		"more":
			say("更多功能敬请期待")
		_:
			if k.begins_with("q_fps_"):
				ctl.call("set_fps", int(k.trim_prefix("q_fps_")))
				Sfx.play("ui_click", -8.0)
				refresh()
			elif k.begins_with("q_"):
				var id := k.substr(2)
				if bool(ctl.call("set_quality", id)):
					Sfx.play("ui_equip", -8.0)
					refresh()
					say("画质已切到「%s」" % str(_info.get("q_label", "")))
				else:
					say("这一档现在用不了")


func say(s: String) -> void:
	_note = s
	_note_t = 1.8
	_na = -1.0      # 上一句还没淡完又来一句：字换了也要重画


func _run(what: String) -> void:
	if what == "app_car":
		ctl.call("open_garage")
	elif what == "app_quest":
		ctl.call("open_quests")
	elif what == "app_season":
		ctl.call("open_season")

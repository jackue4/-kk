extends CanvasLayer
## 撤离成功的结算页（2026-12-04，用户：「进入结算界面的时候，背景虚化，只需要展示玩家这一局获得了多少经验，一直有数值再跳。
## 经验条快速移动，然后经验条下方展示这一局获得的资源，一个一个跳出来，重复的资源叠放数字 x 数值即可，整个效果要卡通q弹，
## 跟你前面做的那个（杀怪修为飘字 xp_pop.gd）类似」）。
##
## 一页的时间线（秒，从背景拍好那一刻算）：
##   0      背景：把当前画面（界面先藏掉）拍一张、缩小再放大糊开，淡入 + 轻微推近；压暗 + 暗角
##   0.12   「撤离成功」大字弹进来（弹性放大 + 字一个个蹦 + 星星），身后一圈慢转的光芒
##   0.5    「本局修为」+ 数字弹出来
##   0.7 ~  数字从 0 一路滚上去（滚的时候字一个个跳），修为条同步快速往前冲（跨级：涨满 → 闪白 → 「升级！」弹出 → 等级牌蹦一下 → 从头涨）
##   之后    （这一局吃过传承、涨了熟练才有）一行传承熟练：头像 +「「化龙」熟练 +N」滚数 + 一条紫色熟练条（跨级闪、解锁新招弹「解锁「X」」）
##   之后    收获一个一个弹出来（同名同阶叠成一格，角上「×N」从 1 数上去）
##   最后    「点击继续」一闪一闪；AUTO_HOLD 秒后自己关。动画中途点一下 = 直接跳到放完
## 发出 closed 之后 raid_manager 才把人送回主城；藏掉的别的界面层在这一页被释放时（随关卡一起）还原。
## 一个 _process 推所有东西，按真实时间走（不受慢动作影响），不起 Tween。故意不写 class_name：用 preload 引用（raid_hud.gd）。

signal closed

const UiStyle := preload("res://scripts/ui_style.gd")
const Prog := preload("res://scripts/progression.gd")
const XpPop := preload("res://scripts/xp_pop.gd")
const Sfx := preload("res://scripts/sfx.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")

const T_TITLE := 0.12
const T_NUM := 0.5
const T_ROLL := 0.72
const AUTO_HOLD := 2.6
const CARD := 122.0          # 收获格子边长（900 高的屏幕上；按 _k 缩放）
const CARD_GAP := 22.0
const CARD_MIN := 76.0       # 两排放不下时最小缩到这么大
const NAME_H := 34.0         # 格子下面那行名字（含格子的粗边、投影）占的高
const ROW_GAP := 12.0
const HINT_HALF := 28.0       # 「点击继续」那一行半高（含描边、一呼一吸的放大）
const MAX_CARDS := 16        # 再多就最后一格写「+N」
## 数字 / 修为条的配色：和飘字的金档一样（亮、暖）；条身和左上角玩家牌的修为条同一套薄荷绿
const NUM_A := Color(1.0, 0.98, 0.62)
const NUM_B := Color(1.0, 0.66, 0.12)
const NUM_OUT := Color(0.32, 0.13, 0.0)
const BAR_A := Color(0.55, 1.0, 0.80)
const BAR_B := Color(0.16, 0.80, 0.62)
const BAR_GOLD_A := Color(1.0, 0.95, 0.55)
const BAR_GOLD_B := Color(1.0, 0.70, 0.18)
const INK := Color(0.10, 0.07, 0.12)

## 数据（open 之前填）
var ins := 0.0               # 本局修为
var lv1 := 1                 # 结算时的等级 / 本级修为（存档里的真数）
var xp1 := 0.0
var realm := 0
var res: Array = []          # [{icon: Texture2D, name, n, col: Color}]
## 传承熟练（2026-12-04 用户：「结算的时候加上传承的经验获取」）。inh_v <= 0.5 = 这一局没涨熟练，不出这一行
var inh_name := ""
var inh_icon: Texture2D
var inh_v := 0.0             # 本局实际涨上的熟练（满级截掉的不算）
var inh_lv0 := 1             # 结算前 / 后的熟练等级、本级经验
var inh_x0 := 0.0
var inh_lv1 := 1
var inh_x1 := 0.0
var inh_max := 30
var inh_unl: Array = []      # 这一局新解锁的招式名
var lite := false            # 手机档：粒子少一点
## 自检用
var t := -1.0                # 背景拍好以后开始走；< 0 = 还在拍
var done_t := 0.0            # 动画放完的时刻
var finished := false        # 动画放完了
var lvups_shown := 0
var cards_shown := 0
var shown_ins := 0.0
var bar_lv := 1
var bar_k := 0.0
var bg_ok := false           # 背景拍到了
var inh_shown := 0.0
var inh_lvups := 0
var inh_bar_lv := 1
var unl_shown := false

var _font: Font
var _k := 1.0
var _vs := Vector2.ZERO
var _last_us := 0
var _closing := false
var _close_t := 0.0
var _hidden: Array = []      # 拍背景时藏掉的别的界面层（还原用）

var _root: Control
var _bg: TextureRect
var _dim: ColorRect
var _vig: TextureRect
var _rays: Rays
var _title: Dictionary
var _lab: Dictionary
var _num: Dictionary
var _bar: Bar
var _badge: Badge
var _lvup: Dictionary
var _hint: Dictionary
var _fx: XpPop.FxDraw
var _cards: Array = []       # [{node: Card, t0}]
var _none: Dictionary
var _itxt: Dictionary        # 传承那一行的字
var _iicon: InhIcon
var _ibar: Bar
var _iunl: Dictionary        # 「解锁「X」」
var _inh_d := 0.9
var _inh_last := 1
var _iunl_t := -1.0

var _lv0 := 1                # 本局开始时（倒推出来的）等级 / 本级修为
var _x0 := 0.0
var _roll_d := 1.2
var _ups := 0
var _stuck := false
var _num_txt := ""
var _num_bump := 9.0
var _num_tick := 0.0
var _last_lv := 1
var _num_landed := false


static func _out_back(x: float, s := 2.2) -> float:
	var y := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (s + 1.0) * y * y * y + s * y * y


## 弹性：过冲两三下再停住（字弹进来用）
static func _elastic(x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return pow(2.0, -10.0 * x) * sin((x * 10.0 - 0.75) * TAU / 3.0) + 1.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var base := UiStyle.bundled(UiStyle.BODY_FILE)
	if base == null:
		base = ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_embolden = 0.85
	_font = fv
	_vs = get_viewport().get_visible_rect().size
	_k = clampf(_vs.y / 900.0, 0.75, 1.6)
	_plan()
	_build()
	visible = false
	_capture()


func _exit_tree() -> void:
	_restore_layers()


# ====================================================================
# 修为条怎么走：从结算时的真数往回倒推出本局开始时的等级 / 修为，再按 p（0~1）往前算
# ====================================================================

func _plan() -> void:
	_lv0 = lv1
	_x0 = xp1 - ins
	while _x0 < 0.0 and _lv0 > 1:
		_lv0 -= 1
		_x0 += Prog.xp_need(_lv0)
	_x0 = maxf(_x0, 0.0)
	_ups = lv1 - _lv0
	_roll_d = clampf(1.15 + 0.32 * float(_ups), 1.15, 2.6) if ins > 0.5 else 0.5
	_stuck = Prog.at_cap(lv1, xp1, realm)
	bar_lv = _lv0
	_inh_last = inh_lv0
	inh_bar_lv = inh_lv0
	_inh_d = clampf(0.85 + 0.25 * float(inh_lv1 - inh_lv0), 0.85, 1.8)
	bar_k = clampf(_x0 / maxf(Prog.xp_need(_lv0), 1.0), 0.0, 1.0)
	_last_lv = _lv0


## 修为走到 p（0~1）时条上的 [等级, 进度]
func _bar_at(p: float) -> Array:
	if p >= 1.0:
		return [lv1, clampf(xp1 / maxf(Prog.xp_need(lv1), 1.0), 0.0, 1.0)]
	var lv := _lv0
	var x := _x0 + ins * p
	while lv < lv1 and x >= Prog.xp_need(lv):
		x -= Prog.xp_need(lv)
		lv += 1
	return [lv, clampf(x / maxf(Prog.xp_need(lv), 1.0), 0.0, 1.0)]


func _has_inh() -> bool:
	return inh_v > 0.5


func _t_inh() -> float:
	return T_ROLL + _roll_d + 0.12


## 传承熟练滚到哪了（0~1）
func _inh_p() -> float:
	var u := clampf((t - (_t_inh() + 0.3)) / _inh_d, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, 2.4)


## 熟练走到 p 时条上的 [等级, 进度]
func _inh_at(p: float) -> Array:
	if p >= 1.0:
		return [inh_lv1, 1.0 if inh_lv1 >= inh_max else clampf(inh_x1 / maxf(float(InhDefs.xp_need(inh_lv1)), 1.0), 0.0, 1.0)]
	var lv := inh_lv0
	var x := inh_x0 + inh_v * p
	while lv < inh_lv1 and x >= float(InhDefs.xp_need(lv)):
		x -= float(InhDefs.xp_need(lv))
		lv += 1
	return [lv, 1.0 if lv >= inh_max else clampf(x / maxf(float(InhDefs.xp_need(lv)), 1.0), 0.0, 1.0)]


# ====================================================================
# 搭页面
# ====================================================================

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP      # 下面的界面都藏了，挡住点击别漏下去
	add_child(_root)
	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.size = _vs
	_bg.pivot_offset = _vs * 0.5
	_bg.modulate = Color(0.86, 0.86, 0.92, 0.0)
	_root.add_child(_bg)
	_dim = ColorRect.new()
	_dim.color = Color(0.06, 0.04, 0.10, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.size = _vs
	_root.add_child(_dim)
	_vig = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.01, 0.05, 0.0))
	g.set_color(1, Color(0.02, 0.01, 0.05, 0.62))
	g.add_point(0.55, Color(0.02, 0.01, 0.05, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.05, 1.05)
	gt.width = 256
	gt.height = 256
	_vig.texture = gt
	_vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vig.stretch_mode = TextureRect.STRETCH_SCALE
	_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vig.size = _vs
	_vig.modulate.a = 0.0
	_root.add_child(_vig)
	_rays = Rays.new()
	_root.add_child(_rays)
	# 字
	_title = _mk_text(88, Color(1, 1, 1), Color(1.0, 0.86, 0.36), Color(0.30, 0.12, 0.02), 18)
	_set_rich(_title, "撤离成功")
	_lab = _mk_text(34, Color(0.86, 1.0, 0.95), Color(0.45, 1.0, 0.85), Color(0.03, 0.22, 0.20), 11)
	_set_rich(_lab, "本局修为")
	_num = _mk_text(96, NUM_A, NUM_B, NUM_OUT, 18)
	(_num["fx"] as RollFx).roll = true
	_set_num(0.0)
	_bar = Bar.new()
	_bar.font = _font
	_root.add_child(_bar)
	_badge = Badge.new()
	_badge.font = _font
	_root.add_child(_badge)
	_lvup = _mk_text(46, Color(1, 1, 1), Color(1.0, 0.8, 0.25), Color(0.30, 0.10, 0.02), 13)
	(_lvup["fx"] as RollFx).rainbow = true
	_set_rich(_lvup, "升级！")
	_hint = _mk_text(32, Color(1, 1, 1), Color(1.0, 0.92, 0.6), Color(0.12, 0.07, 0.16), 11)
	_set_rich(_hint, "点击任意处继续")
	_none = _mk_text(32, Color(0.92, 0.92, 0.98), Color(0.75, 0.78, 0.9), Color(0.08, 0.06, 0.14), 10)
	_set_rich(_none, "这一趟空手而归")
	for d: Dictionary in [_title, _lab, _num, _lvup, _hint, _none]:
		(d["holder"] as Node2D).visible = false
	# 收获格子
	var shown := res.slice(0, MAX_CARDS if res.size() <= MAX_CARDS else MAX_CARDS - 1)
	for e: Dictionary in shown:
		var c := Card.new()
		c.font = _font
		c.icon = e.get("icon") as Texture2D
		c.title = str(e.get("name", ""))
		c.n = int(e.get("n", 1))
		c.col = e.get("col", Color(0.8, 0.82, 0.88)) as Color
		c.visible = false
		_root.add_child(c)
		_cards.append({"node": c, "t0": 0.0})
	if res.size() > MAX_CARDS:
		var more := 0
		for i in range(MAX_CARDS - 1, res.size()):
			more += 1
		var c2 := Card.new()
		c2.font = _font
		c2.more = more
		c2.col = Color(0.85, 0.86, 0.95)
		c2.visible = false
		_root.add_child(c2)
		_cards.append({"node": c2, "t0": 0.0})
	# 传承熟练一行
	_itxt = _mk_text(30, Color(1.0, 0.9, 1.0), Color(0.86, 0.55, 1.0), Color(0.20, 0.06, 0.30), 11)
	(_itxt["fx"] as RollFx).roll = true
	_set_inh_txt(0.0)
	_iicon = InhIcon.new()
	_iicon.tex = inh_icon
	_iicon.visible = false
	_root.add_child(_iicon)
	_ibar = Bar.new()
	_ibar.font = _font
	_ibar.ca = Color(0.95, 0.78, 1.0)
	_ibar.cb = Color(0.66, 0.38, 0.95)
	_ibar.visible = false
	_root.add_child(_ibar)
	_iunl = _mk_text(28, Color(1, 1, 1), Color(1.0, 0.85, 0.4), Color(0.28, 0.10, 0.04), 10)
	_set_rich(_iunl, "解锁「%s」" % "、".join(inh_unl) if not inh_unl.is_empty() else "")
	(_itxt["holder"] as Node2D).visible = false
	(_iunl["holder"] as Node2D).visible = false
	_fx = XpPop.FxDraw.new()
	_root.add_child(_fx)
	_layout()


## 一段卡通字：Node2D（缩放 / 旋转都绕中心）里一个 RichTextLabel + 逐字效果
func _mk_text(fs: int, ca: Color, cb: Color, outline: Color, osz: int) -> Dictionary:
	var holder := Node2D.new()
	var glow := XpPop.Glow.new()
	glow.col = cb
	glow.r = float(fs) * 1.1
	glow.a = 0.0
	holder.add_child(glow)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = false
	r.fit_content = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.clip_contents = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", _font)
	r.add_theme_font_size_override("normal_font_size", fs)
	r.add_theme_constant_override("outline_size", osz)
	r.add_theme_color_override("font_outline_color", outline)
	r.add_theme_color_override("default_color", ca)
	r.add_theme_color_override("font_shadow_color", Color(outline.darkened(0.4), 0.6))
	r.add_theme_constant_override("shadow_offset_x", 0)
	r.add_theme_constant_override("shadow_offset_y", 6)
	r.add_theme_constant_override("shadow_outline_size", osz)
	var fx := RollFx.new()
	fx.ca = ca
	fx.cb = cb
	r.install_effect(fx)
	holder.add_child(r)
	_root.add_child(holder)
	return {"holder": holder, "rtl": r, "fx": fx, "glow": glow, "fs": fs, "osz": osz}


func _set_rich(d: Dictionary, s: String) -> void:
	var r: RichTextLabel = d["rtl"]
	var fs: int = d["fs"]
	(d["fx"] as RollFx).n = s.length()
	r.text = "[center][rshop]%s[/rshop][/center]" % s
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + float(d["osz"]) * 2.0 + 40.0
	var h := float(fs) * 1.6
	r.size = Vector2(w, h)
	r.position = Vector2(-w * 0.5, -h * 0.5)
	(d["glow"] as XpPop.Glow).w = w - float(d["osz"]) * 2.0 - 40.0


func _set_inh_txt(v: float) -> void:
	_set_rich(_itxt, "「%s」熟练 +%s" % [inh_name, Prog.short_num(roundf(maxf(v, 0.0)))])


func _set_num(v: float) -> void:
	var s := "+" + Prog.short_num(roundf(maxf(v, 0.0)))
	if s == _num_txt:
		return
	_num_txt = s
	_set_rich(_num, s)


func _layout() -> void:
	var cx := _vs.x * 0.5
	var k := _k
	# 竖向：标题 / 数字 / 条 / 收获 / 提示，按屏幕高分配（手机横屏 900 高也放得下两排格子）
	# 有传承熟练那一行时上面整体往上收一点，收获格子的地方不变
	var hi := _has_inh()
	_title_y = _vs.y * (0.12 if hi else 0.165)
	(_title["holder"] as Node2D).position = Vector2(cx, _title_y)
	(_lab["holder"] as Node2D).position = Vector2(cx, _vs.y * (0.228 if hi else 0.295))
	(_num["holder"] as Node2D).position = Vector2(cx, _vs.y * (0.31 if hi else 0.39))
	_rays.position = Vector2(cx, _vs.y * (0.26 if hi else 0.33))
	_rays.r = 380.0 * k
	var bw := minf(_vs.x * 0.56, 860.0 * k)
	var bh := 38.0 * k
	_bar.position = Vector2(cx - bw * 0.5 + 30.0 * k, _vs.y * (0.4 if hi else 0.505))
	_bar.size = Vector2(bw - 30.0 * k, bh)
	_bar.k_ui = k
	_badge.position = Vector2(_bar.position.x - 6.0 * k, _bar.position.y + bh * 0.5)
	_badge.r = 40.0 * k
	_badge.k_ui = k
	(_lvup["holder"] as Node2D).position = _badge.position + Vector2(0.0, -78.0 * k)
	# 「点击继续」贴着屏幕底边；收获格子排在修为条下面到它上面这一段里，放不下两排就把格子缩小（2026-12-04 用户：点击继续跟资源图标重叠）
	var hy := _vs.y - 40.0 * k
	(_hint["holder"] as Node2D).position = Vector2(cx, hy)
	(_none["holder"] as Node2D).position = Vector2(cx, _vs.y * 0.69)
	var area_top := _bar.position.y + bh + 40.0 * k
	if hi:
		var bx := cx - bw * 0.5
		var ty := _bar.position.y + bh + 44.0 * k
		var ibh := 26.0 * k
		_ibar.position = Vector2(bx + 76.0 * k, ty + 26.0 * k)
		_ibar.size = Vector2(bw - 76.0 * k, ibh)
		_ibar.k_ui = k * 0.85
		_iicon.position = Vector2(bx + 30.0 * k, ty + 26.0 * k)
		_iicon.r = 34.0 * k
		_iicon.k_ui = k
		(_itxt["holder"] as Node2D).position = Vector2(_ibar.position.x + _ibar.size.x * 0.5, ty)
		(_iunl["holder"] as Node2D).position = Vector2(_ibar.position.x + _ibar.size.x - 90.0 * k, ty - 4.0 * k)
		area_top = _ibar.position.y + ibh + 36.0 * k
	var area_bot := hy - HINT_HALF * k - 16.0 * k
	var avail := area_bot - area_top
	var gap := CARD_GAP * k
	var n := _cards.size()
	var cs := CARD * k
	var per := 8
	var rows := 0
	for _pass in 3:
		per = clampi(int(floorf((_vs.x * 0.86 + gap) / (cs + gap))), 3, 10 if cs < CARD * k * 0.8 else 8)
		rows = int(ceilf(float(n) / float(per))) if n > 0 else 0
		if rows <= 0:
			break
		var fit := (avail - float(rows) * NAME_H * k - float(rows - 1) * ROW_GAP * k) / float(rows)
		if fit >= cs:
			break
		cs = maxf(fit, CARD_MIN * k)
	var row_h := cs + NAME_H * k + ROW_GAP * k
	var used := float(rows) * row_h - ROW_GAP * k
	var top := area_top + clampf((avail - used) * 0.3, 0.0, 30.0 * k)
	for i in n:
		var row := i / per
		var in_row := mini(per, n - row * per)
		var col := i % per
		var x0 := cx - (float(in_row) * cs + float(in_row - 1) * gap) * 0.5
		var c: Card = (_cards[i] as Dictionary)["node"]
		c.s = cs
		c.k_ui = k * clampf(cs / (CARD * k), 0.75, 1.0)
		c.position = Vector2(x0 + float(col) * (cs + gap) + cs * 0.5, top + float(row) * row_h + cs * 0.5)


## 自检用：「点击继续」那一行和收获格子（连下面的名字）最多叠了多少像素（0 = 没叠）
func layout_overlap() -> float:
	var hy := (_hint["holder"] as Node2D).position.y
	var hint_top := hy - HINT_HALF * _k
	var worst := 0.0
	for d: Dictionary in _cards:
		var c: Card = d["node"]
		var bottom := c.position.y + c.s * 0.5 + NAME_H * _k
		worst = maxf(worst, bottom - hint_top)
	return worst


# ====================================================================
# 背景：把别的界面层藏一帧，拍下当前画面，缩小再放大糊开
# ====================================================================

func _capture() -> void:
	var vp := get_viewport()
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl == null or cl == self or not cl.visible or cl.layer >= layer:
			continue
		cl.visible = false
		_hidden.append(cl)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img: Image = null
	if DisplayServer.get_name() != "headless" and vp != null:
		img = vp.get_texture().get_image()
	if img != null and not img.is_empty():
		img.convert(Image.FORMAT_RGB8)
		while img.get_width() > 150:
			img.shrink_x2()
		img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_CUBIC)
		_bg.texture = ImageTexture.create_from_image(img)
		bg_ok = true
	visible = true
	t = 0.0
	_last_us = Time.get_ticks_usec()


func _restore_layers() -> void:
	for cl: Variant in _hidden:
		if is_instance_valid(cl):
			(cl as CanvasLayer).visible = true
	_hidden.clear()


# ====================================================================
# 推动画
# ====================================================================

func _input(e: InputEvent) -> void:
	if t < 0.0 or _closing:
		return
	var tap := false
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
		tap = true
	elif e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed:
		tap = true
	elif e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo:
		tap = (e as InputEventKey).keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_E, KEY_F]
	if not tap:
		return
	get_viewport().set_input_as_handled()
	if not finished:
		skip()
	else:
		close()


## 跳到放完（数字、条、格子都直接到终点）
func skip() -> void:
	if finished or t < 0.0:
		return
	var end := _anim_end()
	if t < end:
		t = end
	_last_lv = lv1
	_inh_last = inh_lv1


func close() -> void:
	if _closing:
		return
	_closing = true
	_close_t = 0.0


func _card_t0(i: int) -> float:
	var gap := clampf(1.7 / maxf(float(_cards.size()), 1.0), 0.09, 0.16)
	return _t_res() + float(i) * gap


## 收获从什么时候开始出（有传承熟练那一行就等它滚完）
func _t_res() -> float:
	if _has_inh():
		return _t_inh() + 0.3 + _inh_d + (0.35 if not inh_unl.is_empty() else 0.15)
	return T_ROLL + _roll_d + 0.18


func _anim_end() -> float:
	if _cards.is_empty():
		return _t_res() + 0.35
	return _card_t0(_cards.size() - 1) + 0.45


func _process(_dt: float) -> void:
	if t < 0.0:
		return
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.1)
	_last_us = us
	t += dt
	# 背景淡入 + 推近
	var bi := clampf(t / 0.32, 0.0, 1.0)
	_bg.modulate.a = bi if bg_ok else 0.0
	_bg.scale = Vector2.ONE * lerpf(1.07, 1.0, 1.0 - pow(1.0 - clampf(t / 0.7, 0.0, 1.0), 3.0))
	_dim.color.a = (0.30 if bg_ok else 0.55) * bi
	_vig.modulate.a = bi
	# 光芒：跟着标题出来，慢慢转
	_rays.a = 0.16 * clampf((t - T_TITLE) / 0.4, 0.0, 1.0) * (1.0 - _close_k())
	_rays.rot += dt * 0.25
	_rays.s = _out_back(clampf((t - T_TITLE) / 0.5, 0.0, 1.0), 1.4)
	_rays.queue_redraw()
	_tick_title(dt)
	_tick_num(dt)
	_tick_bar(dt)
	_tick_inh(dt)
	_tick_cards(dt)
	if not finished and t >= _anim_end():
		finished = true
		done_t = t
	_tick_hint(dt)
	_fx.step(dt)
	if finished and not _closing and t - done_t >= AUTO_HOLD:
		close()
	if _closing:
		_close_t += dt
		_root.modulate.a = 1.0 - _close_k()
		if _close_t >= 0.28:
			set_process(false)
			set_process_input(false)
			closed.emit()


func _close_k() -> float:
	return clampf(_close_t / 0.28, 0.0, 1.0) if _closing else 0.0


func _pop_in(d: Dictionary, t0: float, base_s: float, wob := 1.0) -> void:
	var h: Node2D = d["holder"]
	var lt := t - t0
	h.visible = lt >= 0.0
	if lt < 0.0:
		return
	var e := clampf(lt / 0.55, 0.0, 1.0)
	var s := lerpf(0.2, 1.0, _elastic(e))
	h.scale = Vector2.ONE * s * base_s * _k
	h.rotation = deg_to_rad(-10.0 * wob) * (1.0 - _out_back(clampf(lt / 0.35, 0.0, 1.0), 1.8)) + deg_to_rad(sin(t * 2.2) * 0.8 * wob)
	h.modulate.a = clampf(lt / 0.08, 0.0, 1.0)
	(d["fx"] as RollFx).t0 = lt
	var g: XpPop.Glow = d["glow"]
	g.a = 0.5 * clampf(lt / 0.2, 0.0, 1.0)
	g.pulse = t
	g.queue_redraw()


func _tick_title(_dt: float) -> void:
	var was := (_title["holder"] as Node2D).visible
	_pop_in(_title, T_TITLE, 1.0)
	if not was and (_title["holder"] as Node2D).visible:
		_burst((_title["holder"] as Node2D).position, Color(1.0, 0.86, 0.36), 12, 1.4)
	# 悬停：轻轻上下浮
	if (_title["holder"] as Node2D).visible:
		(_title["holder"] as Node2D).position.y = _title_y + sin(t * 2.4) * 3.0 * _k


func _tick_num(dt: float) -> void:
	_pop_in(_lab, T_NUM, 1.0, 0.6)
	var was := (_num["holder"] as Node2D).visible
	_pop_in(_num, T_NUM + 0.06, 1.0, 0.0)
	var nh: Node2D = _num["holder"]
	if not nh.visible:
		return
	if not was:
		_burst(nh.position, NUM_B, 10, 1.2)
	var p := _roll_p()
	shown_ins = ins * p
	var prev := _num_txt
	_set_num(shown_ins)
	(_num["fx"] as RollFx).rolling = p > 0.0 and p < 1.0
	# 数一变就蹦一下（太密了就隔一会儿蹦一次）；滚完那一下蹦得最大
	_num_tick -= dt
	if _num_txt != prev and _num_tick <= 0.0 and p > 0.0 and p < 1.0:
		_num_bump = 0.0
		_num_tick = 0.075
	_num_bump += dt
	var bump := 0.0
	if _num_bump < 0.16:
		bump = 0.09 * sin(_num_bump / 0.16 * PI)
	# 滚到头：大大地蹦一下 + 星星
	var et := t - (T_ROLL + _roll_d)
	if p >= 1.0 and ins > 0.5:
		if not _num_landed:
			_num_landed = true
			_burst(nh.position, NUM_B, 12, 1.4)
		if et < 0.4:
			var q := clampf(et / 0.4, 0.0, 1.0)
			bump = maxf(bump, 0.3 * sin(q * PI) * (1.0 - q * 0.5))
	nh.scale *= 1.0 + bump


## 修为滚到哪了（0~1）：一开始就冲得快，快到头再慢下来
func _roll_p() -> float:
	var u := clampf((t - T_ROLL) / _roll_d, 0.0, 1.0)
	if ins <= 0.5:
		return 1.0 if u > 0.0 else 0.0
	return 1.0 - pow(1.0 - u, 2.4)


func _tick_bar(dt: float) -> void:
	var lt := t - (T_NUM + 0.1)
	_bar.visible = lt >= 0.0
	_badge.visible = lt >= 0.0
	if lt < 0.0:
		return
	var e := clampf(lt / 0.35, 0.0, 1.0)
	_bar.a = e
	_bar.grow = _out_back(e, 1.6)
	var p := _roll_p()
	var st := _bar_at(p)
	var lv := int(st[0])
	var kk := float(st[1])
	# 跨级：先把上一级涨满、闪一下，再从头涨
	while _last_lv < lv:
		_last_lv += 1
		lvups_shown += 1
		_bar.flash = 0.0
		_badge.bump = 0.0
		_lvup_t = t
		_burst(_badge.position, Color(1.0, 0.86, 0.36), 10, 1.2)
		_burst(_bar.position + Vector2(_bar.size.x, _bar.size.y * 0.5), BAR_A, 6, 1.0)
		Sfx.play("perfect", -10.0, 1.5 + 0.06 * float(mini(lvups_shown, 6)))
	bar_lv = lv
	bar_k = kk
	var full := p >= 1.0 and _stuck
	_bar.k = kk
	_bar.gold = full
	_bar.moving = p > 0.0 and p < 1.0
	_bar.txt = ("修为已满 · 回主城渡劫突破" if full else "%s / %s" % [Prog.short_num(roundf(kk * Prog.xp_need(lv))), Prog.short_num(Prog.xp_need(lv))])
	_bar.tick(dt)
	_badge.lv = lv
	_badge.a = e
	_badge.tick(dt)
	# 条头冲的时候带一串小亮点
	if _bar.moving:
		_edge_t += dt
		var gap := 0.05 if lite else 0.025
		while _edge_t >= gap:
			_edge_t -= gap
			var at := _bar.position + Vector2(_bar.size.x * maxf(kk, 0.02), _bar.size.y * (0.2 + 0.6 * randf()))
			_fx.parts.append({"kind": 1, "pos": at, "vel": Vector2(randf_range(-160.0, -60.0), randf_range(-90.0, 90.0)) * _k, "t": 0.0,
					"life": 0.32, "size": randf_range(5.0, 9.0) * _k, "col": BAR_A, "rot": 0.0, "spin": 0.0})
	# 「升级！」：在等级牌上方弹出来、往上飘、淡掉
	var lh: Node2D = _lvup["holder"]
	var ul := t - _lvup_t
	lh.visible = _lvup_t > 0.0 and ul < 0.9
	if lh.visible:
		var ee := clampf(ul / 0.3, 0.0, 1.0)
		lh.scale = Vector2.ONE * lerpf(0.3, 1.0, _out_back(ee, 2.6)) * _k
		lh.position = _badge.position + Vector2(0.0, (-70.0 - 34.0 * clampf(ul / 0.9, 0.0, 1.0)) * _k)
		lh.rotation = deg_to_rad(-6.0) * (1.0 - ee)
		lh.modulate.a = 1.0 - clampf((ul - 0.6) / 0.3, 0.0, 1.0)
		(_lvup["fx"] as RollFx).t0 = ul


var _lvup_t := -1.0
var _title_y := 0.0
var _edge_t := 0.0


func _tick_inh(dt: float) -> void:
	if not _has_inh():
		return
	var t0 := _t_inh()
	var lt := t - t0
	var on := lt >= 0.0
	var ih: Node2D = _itxt["holder"]
	var was := ih.visible
	_pop_in(_itxt, t0, 1.0, 0.4)
	_iicon.visible = on
	_ibar.visible = on
	if not on:
		return
	if not was:
		_burst(_iicon.position, Color(0.86, 0.55, 1.0), 8, 1.0)
	var e := clampf(lt / 0.35, 0.0, 1.0)
	_iicon.s = lerpf(0.2, 1.0, _elastic(clampf(lt / 0.5, 0.0, 1.0)))
	_iicon.rot = deg_to_rad(-14.0) * (1.0 - _out_back(clampf(lt / 0.4, 0.0, 1.0), 1.8))
	_iicon.queue_redraw()
	_ibar.a = e
	_ibar.grow = _out_back(e, 1.6)
	var p := _inh_p()
	inh_shown = inh_v * p
	_set_inh_txt(inh_shown)
	(_itxt["fx"] as RollFx).rolling = p > 0.0 and p < 1.0
	var st := _inh_at(p)
	var lv := int(st[0])
	while _inh_last < lv:
		_inh_last += 1
		inh_lvups += 1
		_ibar.flash = 0.0
		_iicon.bump = 0.0
		_burst(_iicon.position, Color(0.86, 0.55, 1.0), 9, 1.1)
		Sfx.play("perfect", -11.0, 1.35 + 0.05 * float(mini(inh_lvups, 6)))
	inh_bar_lv = lv
	_ibar.k = float(st[1])
	_ibar.moving = p > 0.0 and p < 1.0
	_ibar.txt = ("Lv.%d　圆满" % lv) if lv >= inh_max else ("Lv.%d　%s / %s" % [lv, Prog.short_num(roundf(float(st[1]) * float(InhDefs.xp_need(lv)))), Prog.short_num(float(InhDefs.xp_need(lv)))])
	_ibar.tick(dt)
	_iicon.tick(dt)
	if _ibar.moving:
		_iedge_t += dt
		var gap := 0.06 if lite else 0.03
		while _iedge_t >= gap:
			_iedge_t -= gap
			var at := _ibar.position + Vector2(_ibar.size.x * maxf(float(st[1]), 0.02), _ibar.size.y * (0.2 + 0.6 * randf()))
			_fx.parts.append({"kind": 1, "pos": at, "vel": Vector2(randf_range(-150.0, -50.0), randf_range(-80.0, 80.0)) * _k, "t": 0.0,
					"life": 0.3, "size": randf_range(4.0, 8.0) * _k, "col": Color(0.9, 0.7, 1.0), "rot": 0.0, "spin": 0.0})
	# 滚完了、解锁了新招：在条右上弹「解锁「X」」
	if p >= 1.0 and not inh_unl.is_empty():
		if _iunl_t < 0.0:
			_iunl_t = t
			unl_shown = true
			_burst((_iunl["holder"] as Node2D).position, Color(1.0, 0.85, 0.4), 10, 1.1)
			Sfx.play("perfect", -9.0, 1.7)
		_pop_in(_iunl, _iunl_t, 1.0, -0.8)


var _iedge_t := 0.0


func _tick_cards(dt: float) -> void:
	if _cards.is_empty():
		_pop_in(_none, _t_res(), 1.0, 0.5)
		return
	var n_on := 0
	for i in _cards.size():
		var d: Dictionary = _cards[i]
		var c: Card = d["node"]
		var t0 := _card_t0(i)
		var lt := t - t0
		if lt < 0.0:
			c.visible = false
			continue
		n_on += 1
		if not c.visible:
			c.visible = true
			if lt < 0.2:
				_burst(c.position, c.col.lightened(0.3), 7, 1.0)
				Sfx.play("perfect", -16.0, 1.2 + 0.035 * float(mini(i, 12)))
		c.lt = lt
		c.tick(dt)
	cards_shown = n_on


func _tick_hint(_dt: float) -> void:
	var h: Node2D = _hint["holder"]
	h.visible = finished
	if not finished:
		return
	var lt := t - done_t
	h.scale = Vector2.ONE * lerpf(0.6, 1.0, _out_back(clampf(lt / 0.3, 0.0, 1.0), 2.0)) * _k * (1.0 + 0.04 * sin(t * 5.0))
	h.modulate.a = clampf(lt / 0.2, 0.0, 1.0) * (0.8 + 0.2 * sin(t * 4.0))
	(_hint["fx"] as RollFx).t0 = lt


func _burst(at: Vector2, col: Color, count: int, size_k: float) -> void:
	var m := maxi(2, count / 2) if lite else count
	for j in m:
		var a := TAU * (float(j) + randf() * 0.6) / float(m)
		var sp := randf_range(170.0, 330.0) * _k * size_k
		_fx.parts.append({"kind": 0, "pos": at, "vel": Vector2.from_angle(a) * sp, "t": 0.0, "life": randf_range(0.4, 0.6),
				"size": randf_range(8.0, 13.0) * _k * size_k, "col": col, "rot": randf() * TAU, "spin": randf_range(-8.0, 8.0)})


# ====================================================================
# 逐字效果：出场一个个往上蹦；数字在滚的时候一直有个波浪在跳；渐变色 + 一道高光扫过；彩虹（「升级！」）
# ====================================================================
class RollFx extends RichTextEffect:
	var bbcode := "rshop"
	var t0 := 0.0
	var ca := Color.WHITE
	var cb := Color.WHITE
	var n := 1
	var roll := false        # 这一段是数字（滚的时候跳）
	var rolling := false
	var rainbow := false

	func _process_custom_fx(fx: CharFXTransform) -> bool:
		var i := float(fx.relative_index)
		var lt := t0 - 0.05 - i * 0.04
		var hop := 0.0
		if lt > 0.0 and lt < 0.24:
			hop = sin(lt / 0.24 * PI) * 14.0
		var wave := sin(t0 * 6.0 - i * 0.8) * 2.0
		if roll and rolling:
			wave = absf(sin(t0 * 16.0 - i * 0.9)) * -9.0      # 滚的时候一个个往上跳
		fx.offset = Vector2(0.0, -hop + wave)
		var u := clampf(i / maxf(float(n - 1), 1.0), 0.0, 1.0)
		var col := ca.lerp(cb, u)
		if rainbow:
			col = Color.from_hsv(fmod(t0 * 1.2 + i * 0.12, 1.0), 0.55, 1.0)
		var sw := (t0 - 0.35) * 16.0 - i
		col = col.lerp(Color.WHITE, exp(-sw * sw * 0.35) * 0.8)
		fx.color = Color(col, fx.color.a)
		return true


# ---------- 标题身后一圈慢转的光芒（扇形，淡金） ----------
class Rays extends Node2D:
	var r := 380.0
	var a := 0.0
	var rot := 0.0
	var s := 0.0

	func _draw() -> void:
		if a <= 0.005 or s <= 0.01:
			return
		var n := 14
		var rr := r * s
		for j in n:
			var a0 := rot + TAU * float(j) / float(n)
			var a1 := a0 + TAU / float(n) * 0.45
			var pts := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(a0) * rr, Vector2.from_angle((a0 + a1) * 0.5) * rr * 1.04, Vector2.from_angle(a1) * rr])
			var cols := PackedColorArray([Color(1.0, 0.93, 0.6, a), Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.85, 0.4, 0.0)])
			draw_polygon(pts, cols)
		draw_circle(Vector2.ZERO, rr * 0.36, Color(1.0, 0.92, 0.6, a * 0.55))


# ---------- 修为条：粗描边胶囊 + 两段色填充 + 高光 + 一道扫光；跨级时整条闪白 ----------
class Bar extends Node2D:
	var size := Vector2(600, 38)
	var ca := BAR_A
	var cb := BAR_B
	var k := 0.0
	var a := 1.0
	var grow := 1.0
	var gold := false
	var moving := false
	var flash := 9.0
	var txt := ""
	var font: Font
	var k_ui := 1.0
	var _shine := 0.0

	func tick(dt: float) -> void:
		flash += dt
		_shine = fmod(_shine + dt * (1.6 if moving else 0.55), 1.6)
		queue_redraw()

	func _cap(r: Rect2, col: Color, border := 0.0, bcol := Color.BLACK) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		var rad := int(r.size.y * 0.5)
		sb.set_corner_radius_all(rad)
		sb.corner_detail = 10
		sb.anti_aliasing = true
		if border > 0.0:
			sb.set_border_width_all(int(border))
			sb.border_color = bcol
		draw_style_box(sb, r)

	func _draw() -> void:
		if a <= 0.01:
			return
		var w := size.x * grow
		var h := size.y
		var o := 5.0 * k_ui
		# 投影 + 粗墨边 + 深色槽
		_cap(Rect2(Vector2(0, 6.0 * k_ui), Vector2(w, h)), Color(0.02, 0.0, 0.06, 0.45 * a))
		_cap(Rect2(Vector2(-o, -o), Vector2(w + o * 2.0, h + o * 2.0)), Color(0.10, 0.07, 0.12, a))
		_cap(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.20, 0.17, 0.26, a))
		var fa := BAR_GOLD_A if gold else ca
		var fb := BAR_GOLD_B if gold else cb
		if k > 0.0005:
			var fw := maxf(h, w * k)
			_cap(Rect2(Vector2.ZERO, Vector2(fw, h)), Color(fb, a))
			_cap(Rect2(Vector2(0, 0), Vector2(fw, h * 0.62)), Color(fa, a))
			# 高光细线
			_cap(Rect2(Vector2(h * 0.35, h * 0.14), Vector2(maxf(fw - h * 0.7, 0.0), h * 0.16)), Color(1, 1, 1, 0.55 * a))
			# 扫光
			var sx := (_shine - 0.3) * w
			if sx > 0.0 and sx < fw:
				var sw := h * 0.9
				var x0 := maxf(sx - sw * 0.5, 0.0)
				var x1 := minf(sx + sw * 0.5, fw)
				if x1 > x0 + 1.0:
					draw_rect(Rect2(Vector2(x0, h * 0.12), Vector2(x1 - x0, h * 0.76)), Color(1, 1, 1, 0.28 * a))
			# 条头的光
			if moving:
				draw_circle(Vector2(fw - h * 0.5, h * 0.5), h * 0.62, Color(1, 1, 1, 0.35 * a))
		# 刻度
		for j in range(1, 10):
			var x := w * float(j) / 10.0
			draw_line(Vector2(x, h * 0.7), Vector2(x, h * 0.92), Color(0.05, 0.03, 0.08, 0.35 * a), maxf(2.0 * k_ui, 1.0))
		# 跨级闪白
		if flash < 0.3:
			_cap(Rect2(Vector2.ZERO, Vector2(w, h)), Color(1, 1, 1, 0.85 * (1.0 - flash / 0.3) * a))
		# 字
		if font != null and txt != "":
			var fs := int(round(22.0 * k_ui))
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var p := Vector2((w - ts.x) * 0.5 + h * 0.3, h * 0.5 + fs * 0.36)
			draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(round(7.0 * k_ui)), Color(0.08, 0.05, 0.1, a))
			draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))


# ---------- 条左头的等级牌：金色圆章「Lv」+ 数字，跨级时蹦一下 ----------
class Badge extends Node2D:
	var r := 40.0
	var lv := 1
	var a := 1.0
	var bump := 9.0
	var font: Font
	var k_ui := 1.0

	func tick(dt: float) -> void:
		bump += dt
		var s := 1.0
		if bump < 0.45:
			s = 1.0 + 0.45 * sin(bump / 0.45 * PI) * (1.0 - bump / 0.45)
		scale = Vector2.ONE * s
		rotation = deg_to_rad(12.0) * sin(bump * 30.0) * maxf(1.0 - bump / 0.35, 0.0)
		queue_redraw()

	func _draw() -> void:
		if a <= 0.01:
			return
		draw_circle(Vector2(0, 5.0 * k_ui), r + 6.0 * k_ui, Color(0.02, 0.0, 0.06, 0.45 * a))
		draw_circle(Vector2.ZERO, r + 6.0 * k_ui, Color(0.10, 0.07, 0.12, a))
		draw_circle(Vector2.ZERO, r, Color(1.0, 0.66, 0.14, a))
		draw_circle(Vector2(0, -r * 0.12), r * 0.86, Color(1.0, 0.86, 0.36, a))
		draw_arc(Vector2(0, -r * 0.1), r * 0.62, deg_to_rad(200), deg_to_rad(250), 10, Color(1, 1, 1, 0.75 * a), maxf(4.0 * k_ui, 1.5), true)
		if font == null:
			return
		var oc := Color(0.30, 0.12, 0.02, a)
		var fs1 := int(round(r * 0.42))
		var t1 := "Lv"
		var s1 := font.get_string_size(t1, HORIZONTAL_ALIGNMENT_LEFT, -1, fs1)
		var p1 := Vector2(-s1.x * 0.5, -r * 0.2)
		draw_string_outline(font, p1, t1, HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, int(round(5.0 * k_ui)), oc)
		draw_string(font, p1, t1, HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, Color(1, 1, 1, a))
		var t2 := str(lv)
		var fs2 := int(round(r * (0.78 if t2.length() <= 2 else 0.6)))
		var s2 := font.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
		var p2 := Vector2(-s2.x * 0.5, r * 0.55)
		draw_string_outline(font, p2, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, int(round(7.0 * k_ui)), oc)
		draw_string(font, p2, t2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1, 1, 1, a))


# ---------- 收获格子：粗墨边圆角方块（品阶色描边 + 浅底）、图标、角上「×N」、下面一行名字 ----------
class Card extends Node2D:
	var s := 104.0
	var icon: Texture2D
	var title := ""
	var n := 1
	var more := 0             # > 0：这一格是「+N」（太多了放不下）
	var col := Color.WHITE
	var font: Font
	var k_ui := 1.0
	var lt := 0.0
	var _n_shown := 1
	var _n_bump := 9.0

	func tick(dt: float) -> void:
		# 弹进来：从小到大过冲两下、歪着转正，落定后轻轻浮
		var e := clampf(lt / 0.42, 0.0, 1.0)
		var sc := lerpf(0.15, 1.0, _elastic_s(e))
		var lift := -26.0 * k_ui * (1.0 - _out(clampf(lt / 0.3, 0.0, 1.0)))
		scale = Vector2(sc * (1.0 + 0.12 * (1.0 - e) * sin(lt * 30.0)), sc * (1.0 - 0.10 * (1.0 - e) * sin(lt * 30.0)))
		rotation = deg_to_rad(-16.0) * (1.0 - _out(clampf(lt / 0.36, 0.0, 1.0))) + deg_to_rad(sin(lt * 2.0 + position.x * 0.01) * 1.2)
		modulate.a = clampf(lt / 0.08, 0.0, 1.0)
		set_meta("lift", lift)
		# ×N：从 1 数上去，每跳一下数字蹦一下
		if n > 1:
			var want := clampi(1 + int(floorf(maxf(lt - 0.2, 0.0) / maxf(0.36 / float(n - 1), 0.02))), 1, n)
			if want != _n_shown:
				_n_shown = want
				_n_bump = 0.0
		_n_bump += dt
		queue_redraw()

	static func _out(x: float) -> float:
		return 1.0 - pow(1.0 - x, 3.0)

	static func _elastic_s(x: float) -> float:
		if x <= 0.0:
			return 0.0
		if x >= 1.0:
			return 1.0
		return pow(2.0, -9.0 * x) * sin((x * 9.0 - 0.75) * TAU / 3.0) + 1.0

	func _box(r: Rect2, c: Color, rad: float, border := 0.0, bc := Color.BLACK) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(int(rad))
		sb.corner_detail = 8
		sb.anti_aliasing = true
		if border > 0.0:
			sb.set_border_width_all(int(border))
			sb.border_color = bc
		draw_style_box(sb, r)

	func _draw() -> void:
		var lift: float = get_meta("lift", 0.0)
		var h := s * 0.5
		var rad := s * 0.2
		var o := Vector2(0.0, lift)
		var k := k_ui
		_box(Rect2(o + Vector2(-h, -h + 6.0 * k), Vector2(s, s)), Color(0.02, 0.0, 0.06, 0.45), rad)
		_box(Rect2(o + Vector2(-h - 4.0 * k, -h - 4.0 * k), Vector2(s + 8.0 * k, s + 8.0 * k)), Color(0.10, 0.07, 0.12), rad + 4.0 * k)
		_box(Rect2(o + Vector2(-h, -h), Vector2(s, s)), col.lerp(Color.WHITE, 0.08), rad)
		_box(Rect2(o + Vector2(-h + 6.0 * k, -h + 6.0 * k), Vector2(s - 12.0 * k, s - 12.0 * k)), col.lerp(Color(1.0, 0.98, 0.94), 0.78), rad * 0.7)
		# 上半一抹高光
		_box(Rect2(o + Vector2(-h + 10.0 * k, -h + 9.0 * k), Vector2(s - 20.0 * k, s * 0.2)), Color(1, 1, 1, 0.55), rad * 0.5)
		if more > 0:
			if font != null:
				var tm := "+%d" % more
				var fs := int(round(s * 0.34))
				var ts := font.get_string_size(tm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
				var p := o + Vector2(-ts.x * 0.5, fs * 0.36)
				draw_string_outline(font, p, tm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(round(8.0 * k)), Color(0.10, 0.07, 0.12))
				draw_string(font, p, tm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
			return
		if icon != null:
			var isz := s * 0.66
			draw_texture_rect(icon, Rect2(o + Vector2(-isz * 0.5, -isz * 0.5 - 2.0 * k), Vector2(isz, isz)), false)
		if font == null:
			return
		# 角上 ×N
		if n > 1 and _n_shown > 1:
			var tn := "×%d" % _n_shown
			var fs2 := int(round(s * 0.27))
			var bs := 1.0
			if _n_bump < 0.16:
				bs = 1.0 + 0.35 * sin(_n_bump / 0.16 * PI)
			var ts2 := font.get_string_size(tn, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
			var anchor := o + Vector2(h - 2.0 * k, h - 4.0 * k)
			draw_set_transform(anchor, -0.08, Vector2.ONE * bs)
			var p2 := Vector2(-ts2.x, 0.0)
			draw_string_outline(font, p2, tn, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, int(round(8.0 * k)), Color(0.10, 0.07, 0.12))
			draw_string(font, p2, tn, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(1.0, 0.95, 0.55))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 名字
		var nm := title
		var fs3 := int(round(17.0 * k))
		var maxw := s + 14.0 * k
		while nm.length() > 2 and font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3).x > maxw:
			nm = nm.substr(0, nm.length() - 2) + "…"
		var ts3 := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3)
		var p3 := o + Vector2(-ts3.x * 0.5, h + 10.0 * k + fs3 * 0.9)
		draw_string_outline(font, p3, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, int(round(6.0 * k)), Color(0.08, 0.05, 0.1, 0.95))
		draw_string(font, p3, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs3, Color(1, 1, 1))


# ---------- 传承那一行左头的圆章：粗墨边 + 紫色底 + 传承的灵丹图，跨级蹦一下 ----------
class InhIcon extends Node2D:
	var tex: Texture2D
	var r := 34.0
	var s := 1.0
	var rot := 0.0
	var bump := 9.0
	var k_ui := 1.0

	func tick(dt: float) -> void:
		bump += dt
		var b := 1.0
		if bump < 0.4:
			b = 1.0 + 0.4 * sin(bump / 0.4 * PI) * (1.0 - bump / 0.4)
		scale = Vector2.ONE * s * b
		rotation = rot + deg_to_rad(10.0) * sin(bump * 28.0) * maxf(1.0 - bump / 0.3, 0.0)
		queue_redraw()

	func _draw() -> void:
		draw_circle(Vector2(0, 5.0 * k_ui), r + 5.0 * k_ui, Color(0.02, 0.0, 0.06, 0.45))
		draw_circle(Vector2.ZERO, r + 5.0 * k_ui, Color(0.10, 0.07, 0.12))
		draw_circle(Vector2.ZERO, r, Color(0.62, 0.36, 0.92))
		draw_circle(Vector2(0, -r * 0.1), r * 0.86, Color(0.93, 0.82, 1.0))
		if tex != null:
			var q := r * 1.5
			draw_texture_rect(tex, Rect2(Vector2(-q * 0.5, -q * 0.5), Vector2(q, q)), false)
		draw_arc(Vector2(0, -r * 0.1), r * 0.66, deg_to_rad(200), deg_to_rad(250), 10, Color(1, 1, 1, 0.75), maxf(3.5 * k_ui, 1.5), true)

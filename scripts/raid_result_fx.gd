extends CanvasLayer
## 撤离成功的结算页。
## 2026-12-04 第一版（用户：「进入结算界面的时候，背景虚化，只需要展示玩家这一局获得了多少经验，一直有数值再跳。
## 经验条快速移动，然后经验条下方展示这一局获得的资源，一个一个跳出来，重复的资源叠放数字 x 数值即可，整个效果要卡通q弹」）。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md；用户点名要改的「撤离界面」），动效照远光 84 的结算：
##   菱形转场盖住场景 → 亮出结算页（浅灰蓝网格底）；左上一大块斜切皇家蓝（里面是拍下来的那一帧场景，压成蓝色双色调 + 斜纹 + 网点 + 大水印），
##   「撤离成功」四个大字逐个砸进来带黄绿描边残影，身后同心圆扩散 + 漫画放射线；右上白卡写本局修为（大号斜体数字滚上去 + 斜切分段修为条，
##   跨级时等级签蹦一下、粉色「升级！」签弹出）、（这一局涨了传承熟练才有）一行传承熟练；黄绿斜块擦出「本局收获」那一条，
##   奖励（淡彩品阶卡，同名同阶叠成一格「×N」从 1 数上去）一张张飞进来；放完右下角粉色主按钮「回到主城 →」滑上来。
##
## 一页的时间线（秒，从背景拍好那一刻算）：
##   0 ~ T_PAGE   菱形转场从中心炸开盖满（底下是藏掉界面层的实景）；盖满那一下换成结算页，再从中心掏空露出来
##   T_PAGE ~     蓝块从左边滑进来、白卡从右边滑进来（带回弹）
##   T_TITLE      「撤离成功」逐字砸下 + 圈 + 放射线 + 三色斜片
##   T_NUM        本局修为数字盖章出来、修为条长出来；T_ROLL 起数字滚、条往前冲（跨级：涨满 → 闪一下 → 「升级！」→ 从头涨）
##   之后          （有传承熟练）那一行滚数 + 熟练条（跨级闪、解锁新招弹「解锁「X」」）
##   之后          黄绿斜块擦出「本局收获」，格子一张张飞进来
##   放完          「回到主城 →」滑上来；AUTO_HOLD 秒后自己关。动画中途点一下 = 直接跳到放完，放完再点 = 关
## 发出 closed 之后 raid_manager 才把人送回主城；藏掉的别的界面层在这一页被释放时（随关卡一起）还原。
## 一个 _process 推所有东西，按真实时间走（不受慢动作影响）：转场 / 大字 / 圈都按这里的时钟画（点一下跳过能直接拨到终点），不起 Tween。
## 故意不写 class_name：用 preload 引用（raid_hud.gd）。自检 `-- --result-test`（raid_result_selftest.gd）读的字段名都保留。

signal closed

const Prog := preload("res://scripts/progression.gd")
const Sfx := preload("res://scripts/sfx.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")

const T_PAGE := 0.44         # 菱形盖满、换成结算页
const T_TITLE := 0.64
const T_NUM := 0.95
const T_ROLL := 1.15
const AUTO_HOLD := 2.6
const CARD := 122.0          # 收获格子边长（900 高的屏幕上；按 _k 缩放）
const CARD_GAP := 22.0
const CARD_MIN := 76.0       # 两排放不下时最小缩到这么大
const NAME_H := 36.0         # 格子下面那行名字（含投影）占的高
const ROW_GAP := 12.0
const BTN_W := 330.0
const BTN_H := 74.0
const MAX_CARDS := 16        # 再多就最后一格写「+N」
const TITLE := "撤离成功"
const VIOLET_L := Color("efe6ff")

## 数据（open 之前填）
var ins := 0.0               # 本局修为
var lv1 := 1                 # 结算时的等级 / 本级修为（存档里的真数）
var xp1 := 0.0
var realm := 0
var res: Array = []          # [{icon: Texture2D, name, n, col: Color, tier}]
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
var lite := false            # 手机档：粒子少一点、正文字号再大一点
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

var _font: Font              # 得意黑（标题 / 数字 / 签）
var _bfont: Font             # 粗黑体（正文 / 名字）
var _k := 1.0
var _vs := Vector2.ZERO
var _last_us := 0
var _closing := false
var _close_t := 0.0
var _hidden: Array = []      # 拍背景时藏掉的别的界面层（还原用）
var _shot: Texture2D         # 拍下来的场景（缩小再放大 = 糊开），压成蓝色双色调铺在蓝块里

var _root: Control
var _page: Control           # 结算页本体（转场盖满后才显示）
var _bgc: Control            # 网格底（静的，只画一次）
var _blk: Control            # 左上蓝块（静的，进场时整块滑进来）
var _hero: Control           # 「撤离成功」+ 圈 + 放射线
var _xpc: Control            # 右上白卡：本局修为 / 修为条 / 传承熟练
var _band: Control           # 「本局收获」那一条
var _fx: OKit.Confetti
var _dia: Control            # 菱形转场（vk_fx 的菱形，按这里的时钟推）
var _btn: Button
var _hint: Label
var _cards: Array = []       # [{node: Card, t0}]

# 排版（屏幕坐标，_layout 算）
var _blk_r := Rect2()
var _xp_r := Rect2()
var _title_c := Vector2.ZERO
var _num_p := Vector2.ZERO   # 数字左缘、竖直中线
var _badge_r := Rect2()
var _bar_r := Rect2()
var _ii_r := Rect2()         # 传承那一行：图标块 / 熟练条
var _ib_r := Rect2()
var _band_r := Rect2()
var _btn_r := Rect2()
var _cards_bot := 0.0

# 修为条 / 等级签的状态
var _lv0 := 1                # 本局开始时（倒推出来的）等级 / 本级修为
var _x0 := 0.0
var _roll_d := 1.2
var _ups := 0
var _stuck := false
var _num_txt := "+0"
var _num_bump := 9.0
var _num_tick := 0.0
var _last_lv := 1
var _num_landed := false
var _bar_flash := 9.0
var _bar_moving := false
var _bar_gold := false
var _bar_txt := ""
var _badge_bump := 9.0
var _lvup_t := -1.0
var _edge_t := 0.0
var _shine := 0.0
# 传承那一行
var _inh_d := 0.9
var _inh_last := 1
var _iunl_t := -1.0
var _itxt := ""
var _ibar_k := 0.0
var _ibar_txt := ""
var _ibar_flash := 9.0
var _ibar_moving := false
var _iicon_bump := 9.0
var _iedge_t := 0.0
var _title_hits := 0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = VK.title()
	_bfont = VK.body()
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

func _full(parent: Node, fn: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2.ZERO
	c.size = _vs
	if fn.is_valid():
		c.draw.connect(fn)
	parent.add_child(c)
	return c


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP      # 下面的界面都藏了，挡住点击别漏下去
	add_child(_root)
	_page = _full(_root, Callable())
	_page.visible = false
	_bgc = _full(_page, _draw_bg)
	_blk = _full(_page, _draw_blk)
	_hero = _full(_page, _draw_hero)
	_xpc = _full(_page, _draw_xp)
	_band = _full(_page, _draw_band)
	# 收获格子
	var shown := res.slice(0, MAX_CARDS if res.size() <= MAX_CARDS else MAX_CARDS - 1)
	for e: Dictionary in shown:
		var c := Card.new()
		c.font = _font
		c.nfont = _bfont
		c.icon = e.get("icon") as Texture2D
		c.title = str(e.get("name", ""))
		c.n = int(e.get("n", 1))
		c.col = e.get("col", Color(0.8, 0.82, 0.88)) as Color
		c.tier = int(e.get("tier", _tier_of(c.col)))
		c.name_fs = 21 if lite else 19
		c.visible = false
		_page.add_child(c)
		_cards.append({"node": c, "t0": 0.0})
	if res.size() > MAX_CARDS:
		var c2 := Card.new()
		c2.font = _font
		c2.nfont = _bfont
		c2.more = res.size() - (MAX_CARDS - 1)
		c2.visible = false
		_page.add_child(c2)
		_cards.append({"node": c2, "t0": 0.0})
	_fx = OKit.Confetti.new()
	_page.add_child(_fx)
	# 右下角主按钮 + 一行小字（点哪都行，按钮只是给个明确的落点）
	_btn = VKButton.make("回到主城", BTN_W * _k, BTN_H * _k, "pink", int(30.0 * _k))
	_btn.set("arrow", true)
	_btn.set("shine", true)
	_btn.set("sub", "BACK TO TOWN")
	_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE      # 点击由 _input 统一接（跳过 / 关）
	_btn.visible = false
	_page.add_child(_btn)
	_hint = VK.label("点击任意处继续", int((22.0 if lite else 20.0) * _k), VK.SOFT)
	_hint.visible = false
	_page.add_child(_hint)
	# 菱形转场：盖在最上面
	_dia = VKFx._Diamond.new()
	_dia.set("cols", [VK.LIME, VK.INK, VK.BLUE])
	_dia.position = Vector2.ZERO
	_dia.size = _vs
	_dia.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dia)
	_layout()


## 老数据只给了品阶色：按色相猜个品阶（淡彩卡的底色用）
func _tier_of(c: Color) -> int:
	if c.s < 0.25:
		return 0
	var h := c.h
	if h > 0.2 and h < 0.45:
		return 1
	if h >= 0.5 and h < 0.7:
		return 2
	if h >= 0.7 and h < 0.9:
		return 3
	return 4


func _set_num(v: float) -> void:
	var s := "+" + Prog.short_num(roundf(maxf(v, 0.0)))
	if s == _num_txt:
		return
	_num_txt = s


func _layout() -> void:
	var k := _k
	var W := _vs.x
	var H := _vs.y
	var hi := _has_inh()
	var top := 54.0 * k
	var hh := (322.0 if hi else 250.0) * k
	# 左上蓝块（伸出屏幕左边一截，斜边在右）、右上白卡，一样高
	_blk_r = Rect2(Vector2(-30.0 * k, top), Vector2(W * 0.575 + 30.0 * k, hh))
	_xp_r = Rect2(Vector2(W * 0.6, top), Vector2(W * 0.4 - 36.0 * k, hh))
	_title_c = Vector2(W * 0.29, top + hh * (0.46 if hi else 0.5))
	var xr := _xp_r
	_num_p = Vector2(xr.position.x + 38.0 * k, xr.position.y + 118.0 * k)
	_badge_r = Rect2(Vector2(xr.position.x + 30.0 * k, xr.position.y + 176.0 * k), Vector2(96.0 * k, 52.0 * k))
	_bar_r = Rect2(Vector2(_badge_r.end.x + 14.0 * k, _badge_r.position.y + 8.0 * k), Vector2(xr.end.x - _badge_r.end.x - 44.0 * k, 36.0 * k))
	if hi:
		_ii_r = Rect2(Vector2(xr.position.x + 34.0 * k, xr.position.y + 248.0 * k), Vector2(58.0 * k, 58.0 * k))
		_ib_r = Rect2(Vector2(_ii_r.end.x + 16.0 * k, _ii_r.position.y + 34.0 * k), Vector2(xr.end.x - _ii_r.end.x - 50.0 * k, 22.0 * k))
	# 「本局收获」那一条
	_band_r = Rect2(Vector2(36.0 * k, top + hh + 26.0 * k), Vector2(W - 72.0 * k, 44.0 * k))
	# 右下主按钮；格子排在那一条下面到按钮上面这一段里，放不下两排就把格子缩小（2026-12-04 用户：点击继续跟资源图标重叠）
	_btn_r = Rect2(Vector2(W - 40.0 * k - BTN_W * k, H - 28.0 * k - BTN_H * k), Vector2(BTN_W * k, BTN_H * k))
	_btn.position = _btn_r.position
	_btn.size = _btn_r.size
	_hint.size = _hint.get_minimum_size()
	_hint.position = Vector2(_btn_r.position.x - _hint.size.x - 26.0 * k, _btn_r.get_center().y - _hint.size.y * 0.5 - 4.0 * k)
	var area_top := _band_r.end.y + 22.0 * k
	var area_bot := _btn_r.position.y - 14.0 * k
	_cards_bot = area_bot
	var avail := area_bot - area_top
	var gap := CARD_GAP * k
	var n := _cards.size()
	var cs := CARD * k
	var per := 8
	var rows := 0
	for _pass in 3:
		per = clampi(int(floorf((W * 0.9 + gap) / (cs + gap))), 3, 10 if cs < CARD * k * 0.8 else 8)
		rows = int(ceilf(float(n) / float(per))) if n > 0 else 0
		if rows <= 0:
			break
		var fit := (avail - float(rows) * NAME_H * k - float(rows - 1) * ROW_GAP * k) / float(rows)
		if fit >= cs:
			break
		cs = maxf(fit, CARD_MIN * k)
	var row_h := cs + NAME_H * k + ROW_GAP * k
	var used := float(rows) * row_h - ROW_GAP * k
	var top2 := area_top + clampf((avail - used) * 0.3, 0.0, 30.0 * k)
	for i in n:
		var row := i / per
		var in_row := mini(per, n - row * per)
		var col := i % per
		var x0 := W * 0.5 - (float(in_row) * cs + float(in_row - 1) * gap) * 0.5
		var c: Card = (_cards[i] as Dictionary)["node"]
		c.s = cs
		c.k_ui = k * clampf(cs / (CARD * k), 0.75, 1.0)
		c.position = Vector2(x0 + float(col) * (cs + gap) + cs * 0.5, top2 + float(row) * row_h + cs * 0.5)


## 自检用：右下的主按钮 / 「点击任意处继续」和收获格子（连下面的名字）最多叠了多少像素（0 = 没叠）
func layout_overlap() -> float:
	var worst := 0.0
	var hint_r := Rect2(_hint.position, _hint.size)
	for d: Dictionary in _cards:
		var c: Card = d["node"]
		var cr := Rect2(c.position - Vector2(c.s * 0.5, c.s * 0.5), Vector2(c.s, c.s + NAME_H * _k))
		for r: Rect2 in [_btn_r, hint_r]:
			if cr.intersects(r):
				worst = maxf(worst, cr.end.y - r.position.y)
	return worst


# ====================================================================
# 背景：把别的界面层藏一帧，拍下当前画面，缩小再放大糊开（铺在蓝块里）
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
		_shot = ImageTexture.create_from_image(img)
		bg_ok = true
	visible = true
	t = 0.0
	_last_us = Time.get_ticks_usec()
	Sfx.play("dodge", -8.0, 0.8)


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
	if _btn.visible:
		VKFx.pop(_btn, 0.9, 0.18)
	Sfx.play("ui_click", -8.0)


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
	_shine += dt
	# 菱形转场：0 ~ T_PAGE 盖，停一拍，再掏空
	# 掏空用先快后慢（盖满后马上从中心破开，大字砸下来时已经看得见）
	var dp := 0.0
	if t < T_PAGE:
		dp = _ease_q(t / T_PAGE)
	elif t < T_PAGE + 0.04:
		dp = 1.0
	else:
		dp = 1.0 + OKit.out_cubic(clampf((t - T_PAGE - 0.04) / 0.5, 0.0, 1.0))
	_dia.visible = dp < 1.999
	if _dia.visible:
		_dia.call("set_p", dp)
	_dia.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.visible = t >= T_PAGE
	if not _page.visible:
		return
	# 蓝块从左、白卡从右滑进来（带回弹）
	var eb := clampf((t - T_PAGE) / 0.5, 0.0, 1.0)
	_blk.position.x = -_vs.x * 0.62 * (1.0 - OKit.out_back(eb, 1.4))
	var ex := clampf((t - T_PAGE - 0.16) / 0.5, 0.0, 1.0)
	_xpc.position.x = _vs.x * 0.48 * (1.0 - OKit.out_back(ex, 1.4))
	_xpc.modulate.a = clampf(ex * 3.0, 0.0, 1.0)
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
	if t < _anim_end() + 1.2:
		_hero.queue_redraw()
		_xpc.queue_redraw()
		_band.queue_redraw()
	if finished and not _closing and t - done_t >= AUTO_HOLD:
		close()
	if _closing:
		_close_t += dt
		_root.modulate.a = 1.0 - _close_k()
		_page.position.y = 26.0 * _k * _close_k()
		if _close_t >= 0.28:
			set_process(false)
			set_process_input(false)
			closed.emit()


static func _ease_q(x: float) -> float:
	# 四次方缓入缓出（菱形转场）
	var u := clampf(x, 0.0, 1.0)
	return 8.0 * u * u * u * u if u < 0.5 else 1.0 - pow(-2.0 * u + 2.0, 4.0) * 0.5


func _close_k() -> float:
	return clampf(_close_t / 0.28, 0.0, 1.0) if _closing else 0.0


func _tick_title(_dt: float) -> void:
	# 每砸下一个字「咚」一声；第一个字落下时圈 + 放射线，最后一个字落定时崩一把三色斜片
	var lt := t - T_TITLE
	while _title_hits < TITLE.length() and lt >= 0.08 * float(_title_hits) + 0.12:
		_title_hits += 1
		Sfx.play("thud", -9.0, 1.15 + 0.08 * float(_title_hits))
		if _title_hits == TITLE.length():
			_fx.chips(_title_c, 8 if lite else 18, 1.3 * _k)


func _tick_num(dt: float) -> void:
	var p := _roll_p()
	if t >= T_NUM:
		shown_ins = ins * p
		var prev := _num_txt
		_set_num(shown_ins)
		# 数一变就蹦一下（太密了就隔一会儿蹦一次）；滚完那一下蹦得最大
		_num_tick -= dt
		if _num_txt != prev and _num_tick <= 0.0 and p > 0.0 and p < 1.0:
			_num_bump = 0.0
			_num_tick = 0.075
		_num_bump += dt
		if p >= 1.0 and ins > 0.5 and not _num_landed:
			_num_landed = true
			_num_bump = -0.25      # 负数 = 落定的大蹦（见 _num_scale）
			_fx.sparks(_num_p + Vector2(110.0 * _k, 0.0), 4 if lite else 8, VK.LIME, _k)


func _num_scale() -> float:
	var lt := t - T_NUM
	if lt < 0.0:
		return 0.0
	var s := lerpf(1.9, 1.0, OKit.out_back(clampf(lt / 0.26, 0.0, 1.0), 2.2))
	if _num_bump < 0.0:
		var q := clampf((_num_bump + 0.25) / 0.4, 0.0, 1.0)
		s *= 1.0 + 0.26 * sin(q * PI) * (1.0 - q * 0.5)
	elif _num_bump < 0.16:
		s *= 1.0 + 0.08 * sin(_num_bump / 0.16 * PI)
	return s


## 修为滚到哪了（0~1）：一开始就冲得快，快到头再慢下来
func _roll_p() -> float:
	var u := clampf((t - T_ROLL) / _roll_d, 0.0, 1.0)
	if ins <= 0.5:
		return 1.0 if u > 0.0 else 0.0
	return 1.0 - pow(1.0 - u, 2.4)


func _tick_bar(dt: float) -> void:
	var lt := t - (T_NUM + 0.1)
	_bar_flash += dt
	_badge_bump += dt
	if lt < 0.0:
		return
	var p := _roll_p()
	var st := _bar_at(p)
	var lv := int(st[0])
	var kk := float(st[1])
	# 跨级：先把上一级涨满、闪一下，再从头涨
	while _last_lv < lv:
		_last_lv += 1
		lvups_shown += 1
		_bar_flash = 0.0
		_badge_bump = 0.0
		_lvup_t = t
		_fx.chips(_badge_r.get_center(), 4 if lite else 9, 0.8 * _k)
		Sfx.play("perfect", -10.0, 1.5 + 0.06 * float(mini(lvups_shown, 6)))
	bar_lv = lv
	bar_k = kk
	_bar_gold = p >= 1.0 and _stuck
	_bar_moving = p > 0.0 and p < 1.0
	_bar_txt = ("修为已满 · 回主城渡劫突破" if _bar_gold else "%s / %s" % [Prog.short_num(roundf(kk * Prog.xp_need(lv))), Prog.short_num(Prog.xp_need(lv))])
	# 条头冲的时候带一串小星
	if _bar_moving:
		_edge_t += dt
		var gap := 0.08 if lite else 0.04
		while _edge_t >= gap:
			_edge_t -= gap
			var at := _span_x(_bar_r, kk) + Vector2(0.0, _bar_r.size.y * randf_range(0.2, 0.8))
			_fx.sparks(at, 1, VK.LIME, 0.5 * _k)


## 条里 k 处（跟着斜边走）的上缘点
func _span_x(r: Rect2, k: float) -> Vector2:
	var d := r.size.y * VK.SKEW
	return Vector2(r.position.x + d + (r.size.x - d) * clampf(k, 0.0, 1.0), r.position.y)


func _tick_inh(dt: float) -> void:
	_ibar_flash += dt
	_iicon_bump += dt
	if not _has_inh():
		return
	var lt := t - _t_inh()
	if lt < 0.0:
		return
	var p := _inh_p()
	inh_shown = inh_v * p
	_itxt = "「%s」熟练 +%s" % [inh_name, Prog.short_num(roundf(maxf(inh_shown, 0.0)))]
	var st := _inh_at(p)
	var lv := int(st[0])
	while _inh_last < lv:
		_inh_last += 1
		inh_lvups += 1
		_ibar_flash = 0.0
		_iicon_bump = 0.0
		_fx.chips(_ii_r.get_center(), 3 if lite else 7, 0.7 * _k, [VK.VIOLET, VK.PINK, VK.LIME])
		Sfx.play("perfect", -11.0, 1.35 + 0.05 * float(mini(inh_lvups, 6)))
	inh_bar_lv = lv
	_ibar_k = float(st[1])
	_ibar_moving = p > 0.0 and p < 1.0
	_ibar_txt = ("Lv.%d　圆满" % lv) if lv >= inh_max else ("Lv.%d　%s / %s" % [lv, Prog.short_num(roundf(float(st[1]) * float(InhDefs.xp_need(lv)))), Prog.short_num(float(InhDefs.xp_need(lv)))])
	if _ibar_moving:
		_iedge_t += dt
		var gap := 0.09 if lite else 0.05
		while _iedge_t >= gap:
			_iedge_t -= gap
			_fx.sparks(_span_x(_ib_r, _ibar_k) + Vector2(0.0, _ib_r.size.y * 0.5), 1, VK.VIOLET, 0.45 * _k)
	# 滚完了、解锁了新招：条右上盖一枚「解锁「X」」黄绿签
	if p >= 1.0 and not inh_unl.is_empty() and _iunl_t < 0.0:
		_iunl_t = t
		unl_shown = true
		_fx.chips(Vector2(_ib_r.end.x - 90.0 * _k, _ib_r.position.y - 20.0 * _k), 4 if lite else 8, 0.8 * _k)
		Sfx.play("perfect", -9.0, 1.7)


func _tick_cards(dt: float) -> void:
	if _cards.is_empty():
		return
	var n_on := 0
	for i in _cards.size():
		var d: Dictionary = _cards[i]
		var c: Card = d["node"]
		var lt := t - _card_t0(i)
		if lt < 0.0:
			c.visible = false
			continue
		n_on += 1
		if not c.visible:
			c.visible = true
			if lt < 0.2:
				_fx.chips(c.position, 2 if lite else 5, 0.55 * _k, [VK.q_col(c.tier), VK.BLUE, VK.PINK, VK.LIME])
				Sfx.play("perfect", -16.0, 1.2 + 0.035 * float(mini(i, 12)))
		c.lt = lt
		c.tick(dt)
	cards_shown = n_on


func _tick_hint(_dt: float) -> void:
	_btn.visible = finished
	_hint.visible = finished
	if not finished:
		return
	var lt := t - done_t
	var e := clampf(lt / 0.36, 0.0, 1.0)
	_btn.position = _btn_r.position + Vector2(0.0, 120.0 * _k * (1.0 - OKit.out_back(e, 1.6)))
	_btn.modulate.a = clampf(lt / 0.12, 0.0, 1.0)
	_hint.modulate.a = clampf((lt - 0.2) / 0.3, 0.0, 1.0) * (0.75 + 0.25 * sin(t * 4.0))


# ====================================================================
# 画
# ====================================================================

## 网格底（静的）：浅灰蓝 + 顶上一抹白 + 网格 + 稀疏「+」+ 右上英文小字 + 左下 ///
func _draw_bg() -> void:
	var ci := _bgc
	var s := _vs
	ci.draw_rect(Rect2(Vector2.ZERO, s), VK.BG)
	VK.fill_vgrad(ci, PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0.0), Vector2(s.x, s.y * 0.5), Vector2(0.0, s.y * 0.5)]), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0))
	var g := 64.0 * _k
	var x := 0.0
	while x < s.x:
		ci.draw_line(Vector2(x, 0.0), Vector2(x, s.y), VK.GRID, 1.0)
		x += g
	var y := 0.0
	while y < s.y:
		ci.draw_line(Vector2(0.0, y), Vector2(s.x, y), VK.GRID, 1.0)
		y += g
	var cx := g * 2.0
	var ix := 0
	while cx < s.x:
		var cy := g * (2.0 if ix % 2 == 0 else 6.0)
		while cy < s.y:
			VK.cross(ci, Vector2(cx, cy), 7.0 * _k, Color(VK.INK, 0.2), 1.5)
			cy += g * 8.0
		cx += g * 4.0
		ix += 1
	var f := _font
	var tw := VK.text(ci, f, "XIUXIAN // RAID RESULT", s.x - 40.0 * _k, 28.0 * _k, int(15.0 * _k), Color(VK.INK, 0.35), 2)
	ci.draw_line(Vector2(s.x - 52.0 * _k - tw - 240.0 * _k, 28.0 * _k), Vector2(s.x - 52.0 * _k - tw, 28.0 * _k), Color(VK.INK, 0.15), 1.0)
	VK.slashes(ci, Vector2(40.0 * _k, s.y - 52.0 * _k), 26.0 * _k, 3, [VK.BLUE, VK.BLUE, VK.BLUE])
	VK.tri_squares(ci, Vector2(130.0 * _k, s.y - 44.0 * _k), 10.0 * _k)


## 左上蓝块（静的）：拍下来的场景压成蓝色双色调 + 左深右浅 + 斜纹 + 网点 + 大水印 + 右缘粉 / 黄绿两道
func _draw_blk() -> void:
	var ci := _blk
	var b := _blk_r
	var k := _k
	var d := b.size.y * 0.14
	var pts := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), Vector2(b.end.x - d, b.end.y), Vector2(b.position.x, b.end.y)])
	# 硬投影（实色深蓝，像贴纸）
	VK.fill(ci, VK.shift(pts, Vector2(8.0, 10.0) * k), Color(VK.BLUE_D, 0.9))
	VK.fill_vgrad(ci, pts, Color("5d8bff"), VK.BLUE)
	if _shot != null:
		OKit.photo(ci, _shot, pts, Color(0.75, 0.82, 1.0, 1.0))
		VK.fill(ci, pts, Color(VK.BLUE, 0.6), false)
	# 左边压深（字在那边），右边透出图
	VK.fill_hgrad(ci, pts, Color(VK.BLUE_D, 0.72), Color(VK.BLUE, 0.05))
	OKit.stripes(ci, pts, b, 26.0 * k, 0.0, Color(1, 1, 1, 0.06), 2.0 * k)
	# 右下网点（漫画半调）
	var hr := Rect2(b.position + Vector2(b.size.x * 0.55, b.size.y * 0.5), Vector2(b.size.x * 0.45, b.size.y * 0.5))
	var step := 16.0 * k
	var yy := hr.position.y
	var row := 0
	while yy < hr.end.y:
		var xx := hr.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
		while xx < hr.end.x:
			var u := ((xx - hr.position.x) / hr.size.x) * 0.6 + ((yy - hr.position.y) / hr.size.y) * 0.4
			var rad := step * 0.42 * u * u
			if rad > 0.6 and Geometry2D.is_point_in_polygon(Vector2(xx, yy), pts):
				ci.draw_circle(Vector2(xx, yy), rad, Color(1, 1, 1, 0.12))
			xx += step
		yy += step
		row += 1
	# 大水印
	VK.text(ci, _font, "EXTRACT", b.position.x + 50.0 * k, b.position.y + b.size.y * 0.2, int(clampf(b.size.y * 0.36, 70.0, 220.0)), Color(1, 1, 1, 0.11))
	# 顶边一道深蓝、右缘粉 + 黄绿
	ci.draw_line(b.position, Vector2(b.end.x, b.position.y), VK.BLUE_D, 3.0 * k)
	VK.fill(ci, PackedVector2Array([Vector2(b.end.x + 6.0 * k, b.position.y), Vector2(b.end.x + 22.0 * k, b.position.y),
			Vector2(b.end.x + 22.0 * k - d, b.end.y), Vector2(b.end.x + 6.0 * k - d, b.end.y)]), VK.PINK)
	VK.fill(ci, PackedVector2Array([Vector2(b.end.x + 28.0 * k, b.position.y), Vector2(b.end.x + 35.0 * k, b.position.y),
			Vector2(b.end.x + 35.0 * k - d * 0.35, b.position.y + b.size.y * 0.35), Vector2(b.end.x + 28.0 * k - d * 0.35, b.position.y + b.size.y * 0.35)]), VK.LIME)
	# 左上：黑底斜角题签 + 英文小字
	VK.head_tab(ci, b.position + Vector2(70.0 * k, 22.0 * k), "本局结算", int(22.0 * k), 40.0 * k)
	VK.text(ci, _font, "RAID // EXTRACTED", b.position.x + 74.0 * k, b.end.y - 26.0 * k, int(16.0 * k), Color(1, 1, 1, 0.6))


## 「撤离成功」：身后同心圆扩散 + 漫画放射线，字逐个砸下（黄绿描边残影）；落定后下面一行小字
func _draw_hero() -> void:
	var ci := _hero
	var k := _k
	var lt := t - T_TITLE
	if lt < -0.01:
		return
	var c := _title_c + Vector2(_blk.position.x, 0.0)
	OKit.burst_draw(ci, c, 70.0 * k, 470.0 * k, (lt - 0.12) / 0.75, Color(VK.YELLOW, 0.9), 26, 7)
	OKit.rings_draw(ci, c, 40.0 * k, 380.0 * k, (lt - 0.1) / 1.1, Color(1, 1, 1, 0.85), 7.0 * k, 3, 0.18)
	OKit.rings_draw(ci, c, 30.0 * k, 300.0 * k, (lt - 0.3) / 1.0, Color(VK.LIME, 0.9), 5.0 * k, 2, 0.25)
	var fs := int(clampf(_blk_r.size.x * 0.17, 80.0 * k, 132.0 * k))
	OKit.kinetic_draw(ci, _font, TITLE, c, fs, VK.WHITE, VK.INK, int(16.0 * k), lt, 0.08, VK.LIME, 2.3)
	var sa := clampf((lt - OKit.kinetic_len(TITLE, 0.08) - 0.05) / 0.3, 0.0, 1.0)
	if sa > 0.0:
		var y := c.y + float(fs) * 0.72
		var off := 18.0 * k * (1.0 - OKit.out_cubic(sa))
		var w := VK.text(ci, _bfont, "宝物已收入洞府", c.x + off, y, int(24.0 * k), Color(1, 1, 1, sa), 1, int(6.0 * k), Color(VK.BLUE_D, sa))
		VK.text(ci, _font, "EXTRACTION COMPLETE", c.x - w * 0.5 - 16.0 * k + off, y + 30.0 * k, int(15.0 * k), Color(1, 1, 1, 0.6 * sa))


## 右上白卡：本局修为（大数字 + 等级签 + 修为条）+ 传承熟练一行
func _draw_xp() -> void:
	var ci := _xpc
	var k := _k
	var r := _xp_r
	VK.card(ci, r, {"fill": VK.PAPER, "cut": 34.0 * k, "shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(7.0, 9.0) * k,
			"stripe": VK.BLUE, "stripe_w": 8.0 * k, "stripe2": VK.PINK})
	var tw := VK.head_tab(ci, r.position + Vector2(30.0 * k, 22.0 * k), "本局修为", int(22.0 * k), 40.0 * k)
	VK.text(ci, _font, "CULTIVATION // EXP", r.position.x + 30.0 * k + tw + 12.0 * k, r.position.y + 42.0 * k, int(15.0 * k), VK.MUTE)
	VK.dots(ci, Rect2(Vector2(r.end.x - 150.0 * k, r.position.y + 70.0 * k), Vector2(110.0 * k, 60.0 * k)), 12.0 * k, 1.6 * k, Color(VK.INK, 0.12))
	# 数字：盖章出来、滚的时候数一变蹦一下；底下压一道黄绿记号笔
	var ns := _num_scale()
	if ns > 0.0:
		var fs := int(84.0 * k)
		var nw := VK.text_w(_font, _num_txt, fs)
		var cpos := _num_p + Vector2(nw * 0.5, 0.0)
		var hl := Rect2(Vector2(_num_p.x - 6.0 * k, _num_p.y + 6.0 * k), Vector2(nw + 26.0 * k, 22.0 * k))
		VK.fill(ci, VK.para(hl), Color(VK.LIME, clampf((t - T_NUM) / 0.2, 0.0, 1.0)))
		ci.draw_set_transform(cpos, 0.0, Vector2(ns, ns))
		VK.text(ci, _font, _num_txt, -nw * 0.5 + 5.0 * k, 6.0 * k, fs, Color(VK.BLUE, 0.9))
		VK.text(ci, _font, _num_txt, -nw * 0.5, 0.0, fs, VK.INK)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		VK.tag(ci, Vector2(_num_p.x + nw + 22.0 * k, _num_p.y - 14.0 * k), "EXP", VK.BLUE, VK.WHITE, int(16.0 * k))
	var lt := t - (T_NUM + 0.1)
	if lt < 0.0:
		return
	var e := clampf(lt / 0.35, 0.0, 1.0)
	# 等级签：墨底斜块 + 蓝竖条，跨级蹦一下
	var bs := 1.0
	if _badge_bump < 0.45:
		bs = 1.0 + 0.4 * sin(_badge_bump / 0.45 * PI) * (1.0 - _badge_bump / 0.45)
	var bc := _badge_r.get_center()
	ci.draw_set_transform(bc, 0.0, Vector2(bs, bs) * OKit.out_back(e, 1.8))
	var br := Rect2(-_badge_r.size * 0.5, _badge_r.size)
	OKit.plate(ci, br, VK.INK, VK.BLUE, Vector2(4.0, 5.0) * k)
	ci.draw_rect(Rect2(br.position + Vector2(br.size.y * VK.SKEW, 0.0), Vector2(6.0 * k, br.size.y)), VK.BLUE)
	VK.text(ci, _font, "LV", br.position.x + 22.0 * k, br.position.y + 15.0 * k, int(15.0 * k), VK.LIME)
	VK.text(ci, _font, str(bar_lv), br.end.x - 14.0 * k, 4.0 * k, int((38.0 if bar_lv < 100 else 30.0) * k), VK.WHITE, 2)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 修为条（从左边长出来）
	var grow := OKit.out_cubic(e)
	var rr := Rect2(_bar_r.position, Vector2(_bar_r.size.x * grow, _bar_r.size.y))
	if rr.size.x > rr.size.y:
		_bar_draw(ci, rr, bar_k, VK.YELLOW if _bar_gold else VK.BLUE, _bar_flash, _bar_moving, _bar_txt, int((21.0 if lite else 20.0) * k), 10)
	# 「升级！」：卡片右边（数字那一行的空处）一枚粉色斜签砸出来、往上飘、淡掉
	var ul := t - _lvup_t
	if _lvup_t > 0.0 and ul < 0.95:
		var ee := clampf(ul / 0.26, 0.0, 1.0)
		# 不做半透明淡出（两层叠着发脏）：最后 0.2 秒缩没
		var sc := lerpf(1.8, 1.0, OKit.out_back(ee, 2.4)) * (1.0 - OKit.out_cubic(clampf((ul - 0.75) / 0.2, 0.0, 1.0)))
		var at := Vector2(_xp_r.end.x - 104.0 * k, _num_p.y - 4.0 * k - 26.0 * k * OKit.out_cubic(clampf((ul - 0.4) / 0.55, 0.0, 1.0)))
		var a := 1.0
		ci.draw_set_transform(at, -0.08, Vector2(sc, sc))
		var lfs := int(30.0 * k)
		var lw := VK.text_w(_font, "升级！", lfs) + 44.0 * k
		var lr := Rect2(Vector2(-lw * 0.5, -23.0 * k), Vector2(lw, 46.0 * k))
		OKit.plate(ci, lr, Color(VK.PINK, a), Color(VK.INK, a), Vector2(4.0, 5.0) * k)
		VK.text(ci, _font, "升级！", 0.0, 0.0, lfs, Color(1, 1, 1, a), 1)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _has_inh():
		_draw_inh(ci)


## 传承那一行：紫色斜块图标 + 「「化龙」熟练 +N」+ 紫色熟练条 + 解锁签
func _draw_inh(ci: CanvasItem) -> void:
	var k := _k
	var lt := t - _t_inh()
	if lt < 0.0:
		return
	var e := clampf(lt / 0.4, 0.0, 1.0)
	var b := 1.0
	if _iicon_bump < 0.4:
		b = 1.0 + 0.35 * sin(_iicon_bump / 0.4 * PI) * (1.0 - _iicon_bump / 0.4)
	var ic := _ii_r.get_center()
	ci.draw_set_transform(ic, -0.2 * (1.0 - OKit.out_back(e, 1.8)), Vector2.ONE * lerpf(0.3, 1.0, OKit.elastic(e)) * b)
	var r := Rect2(-_ii_r.size * 0.5, _ii_r.size)
	OKit.plate(ci, r, VIOLET_L, VK.VIOLET, Vector2(4.0, 5.0) * k)
	VK.outline(ci, VK.para(r), VK.VIOLET, 2.5 * k)
	if inh_icon != null:
		var q := r.size.x * 0.86
		ci.draw_texture_rect(inh_icon, Rect2(Vector2(-q * 0.5, -q * 0.5), Vector2(q, q)), false)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var a := clampf(lt / 0.15, 0.0, 1.0)
	VK.text(ci, _bfont, _itxt, _ib_r.position.x + 4.0 * k, _ii_r.position.y + 12.0 * k, int(22.0 * k), Color(VK.INK, a))
	var grow := OKit.out_cubic(e)
	var rr := Rect2(_ib_r.position, Vector2(_ib_r.size.x * grow, _ib_r.size.y))
	if rr.size.x > rr.size.y:
		_bar_draw(ci, rr, _ibar_k, VK.VIOLET, _ibar_flash, _ibar_moving, _ibar_txt, int(16.0 * k), 0)
	if _iunl_t > 0.0:
		var s := "解锁「%s」" % "、".join(inh_unl)
		var fs := int(20.0 * k)
		var w := VK.text_w(_bfont, s, fs) + 30.0 * k
		var cpos := Vector2(_ib_r.end.x - w * 0.5, _ii_r.position.y + 10.0 * k)
		var ul := t - _iunl_t
		var sc := lerpf(1.9, 1.0, OKit.out_back(clampf(ul / 0.26, 0.0, 1.0), 2.2))
		ci.draw_set_transform(cpos, -0.05, Vector2(sc, sc))
		var tr := Rect2(Vector2(-w * 0.5, -16.0 * k), Vector2(w, 32.0 * k))
		OKit.plate(ci, tr, VK.LIME, VK.INK, Vector2(3.0, 4.0) * k)
		VK.text(ci, _bfont, s, 0.0, 0.0, fs, VK.INK, 1)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 斜切分段条（格斗游戏血条那种）：粗墨边 + 深槽 + 上亮下暗两段填充 + 高光 + 黄绿前沿 + 分格；跨级时这一条闪白（只闪条，不闪屏）
func _bar_draw(ci: CanvasItem, r: Rect2, kk: float, col: Color, flash: float, moving: bool, txt: String, fs: int, segs: int) -> void:
	var k := _k
	var outer := VK.para(r)
	VK.fill(ci, VK.shift(outer, Vector2(4.0, 5.0) * k), Color(VK.INK, 0.16))
	VK.fill(ci, outer, VK.INK)
	var ew := maxf(3.0 * k, 2.0)
	var ir := r.grow(-ew)
	ir.position.x += ew * VK.SKEW * 0.5
	var inner := VK.para(ir)
	VK.fill(ci, inner, Color("2a3150"), false)
	kk = clampf(kk, 0.0, 1.0)
	if kk > 0.002:
		var fp := _span(ir, 0.0, kk)
		VK.fill(ci, fp, col, false)
		VK.fill_clip(ci, VK.para(Rect2(ir.position - Vector2(ir.size.y * VK.SKEW * 0.5, 0.0), Vector2(ir.size.x + ir.size.y, ir.size.y * 0.48))), fp, col.lightened(0.3))
		VK.fill_clip(ci, VK.para(Rect2(ir.position + Vector2(0.0, ir.size.y * 0.14), Vector2(ir.size.x + ir.size.y, maxf(ir.size.y * 0.12, 1.5)))), fp, Color(1, 1, 1, 0.45))
		var sx := fmod(_shine * (1.3 if moving else 0.45), 1.7) * (ir.size.x + 80.0) - 40.0 + ir.position.x
		var g := PackedVector2Array([Vector2(sx, ir.end.y), Vector2(sx + ir.size.y * 0.8, ir.position.y), Vector2(sx + ir.size.y * 0.8 + 14.0 * k, ir.position.y), Vector2(sx + 14.0 * k, ir.end.y)])
		VK.fill_clip(ci, g, fp, Color(1, 1, 1, 0.24))
		if kk < 0.998:
			var tw := clampf(ir.size.y * 0.3, 2.0, 6.0) / maxf(ir.size.x, 1.0)
			VK.fill(ci, _span(ir, maxf(kk - tw, 0.0), kk), VK.LIME, false)
	if segs > 1:
		for i in range(1, segs):
			var sp := _span(ir, float(i) / float(segs), float(i) / float(segs))
			ci.draw_line(sp[0], sp[3], Color(VK.INK, 0.55), maxf(2.0 * k, 1.0), true)
	if flash < 0.3:
		VK.fill(ci, inner, Color(1, 1, 1, 0.8 * (1.0 - flash / 0.3)), false)
	if txt != "":
		VK.text(ci, _font, txt, ir.end.x - 10.0 * k, r.get_center().y, fs, VK.WHITE, 2, maxi(int(5.0 * k), 3), VK.INK)


## 条里 [a, b] 这一段（0..1），跟着斜边走
static func _span(r: Rect2, a: float, b: float) -> PackedVector2Array:
	var d := r.size.y * VK.SKEW
	var w := r.size.x - d
	var xa := r.position.x + w * a
	var xb := r.position.x + w * b
	return PackedVector2Array([Vector2(xa + d, r.position.y), Vector2(xb + d, r.position.y), Vector2(xb, r.end.y), Vector2(xa, r.end.y)])


## 「本局收获」那一条：黄绿斜块从左扫过来盖住，盖满时题签出现，色块再往右缩走；空手而归写一行
func _draw_band() -> void:
	var ci := _band
	var k := _k
	var t0 := _t_res() - 0.3
	var lt := t - t0
	if lt < 0.0:
		return
	var r := _band_r
	var dur := 0.42
	var p := clampf(lt / dur, 0.0, 2.0)
	var show := p >= 0.45
	if show:
		var tw := VK.head_tab(ci, r.position, "本局收获", int(22.0 * k), r.size.y)
		var n := 0
		for e: Dictionary in res:
			n += int(e.get("n", 1))
		var info := ("%d 种 · %d 件" % [res.size(), n]) if not res.is_empty() else "空手而归"
		var x := r.position.x + tw + 10.0 * k
		x += VK.text(ci, _bfont, info, x, r.get_center().y, int(22.0 * k), VK.INK) + 16.0 * k
		x += VK.text(ci, _font, "LOOT // %02d" % mini(res.size(), 99), x, r.get_center().y + 2.0 * k, int(15.0 * k), VK.MUTE) + 18.0 * k
		VK.rule(ci, Vector2(x, r.get_center().y), Vector2(r.end.x, r.get_center().y), Color(VK.INK, 0.16), VK.PINK)
		if res.is_empty():
			# 空手而归：格子区正中一块白斜签
			var ns := "这一趟空手而归"
			var fs := int(28.0 * k)
			var w := VK.text_w(_bfont, ns, fs) + 70.0 * k
			var c := Vector2(_vs.x * 0.5, (r.end.y + _cards_bot) * 0.5)
			var sc := lerpf(1.6, 1.0, OKit.out_back(clampf((lt - 0.3) / 0.3, 0.0, 1.0), 2.0))
			ci.draw_set_transform(c, 0.0, Vector2(sc, sc))
			OKit.plate(ci, Rect2(Vector2(-w * 0.5, -32.0 * k), Vector2(w, 64.0 * k)), VK.WHITE, Color(VK.INK, 0.16), Vector2(6.0, 7.0) * k)
			VK.text(ci, _bfont, ns, 0.0, 0.0, fs, VK.SOFT, 1)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if p < 2.0:
		var a := 0.0
		var b := 0.0
		var q := p / 1.0
		if q <= 1.0:
			b = OKit.out_cubic(q)
		else:
			a = (q - 1.0) * (q - 1.0)
			b = 1.0
		var d := r.size.y * VK.SKEW
		var x0 := lerpf(r.position.x - d, r.end.x, a)
		var x1 := lerpf(r.position.x, r.end.x + d, b)
		if x1 - x0 > 1.0:
			VK.fill(ci, PackedVector2Array([Vector2(x0 + d, r.position.y), Vector2(x1, r.position.y), Vector2(x1 - d, r.end.y), Vector2(x0, r.end.y)]), VK.LIME)
			VK.fill(ci, PackedVector2Array([Vector2(x1 - 10.0 * k, r.position.y), Vector2(x1, r.position.y), Vector2(x1 - d, r.end.y), Vector2(x1 - d - 10.0 * k, r.end.y)]), VK.LIME_D)


# ---------- 收获格子：淡彩品阶卡（品阶淡色 → 白的渐变 + 品阶色描边 + 右上切角 + 硬投影）、图标、角上「×N」墨签、下面一行名字 ----------
class Card extends Node2D:
	var s := 104.0
	var icon: Texture2D
	var title := ""
	var n := 1
	var more := 0             # > 0：这一格是「+N」（太多了放不下）
	var col := Color.WHITE
	var tier := 0
	var font: Font
	var nfont: Font
	var name_fs := 19
	var k_ui := 1.0
	var lt := 0.0
	var _n_shown := 1
	var _n_bump := 9.0
	var _lift := 0.0

	func tick(dt: float) -> void:
		# 飞进来：从 0.55 倍弹到原样（过冲）、从上面落下来、歪着转正
		var e := clampf(lt / 0.34, 0.0, 1.0)
		var sc := lerpf(0.55, 1.0, OKit.out_back(e, 2.4))
		scale = Vector2(sc, sc)
		rotation = -0.14 * (1.0 - OKit.out_cubic(clampf(lt / 0.3, 0.0, 1.0)))
		modulate.a = clampf(lt / 0.1, 0.0, 1.0)
		_lift = -30.0 * k_ui * (1.0 - OKit.out_cubic(clampf(lt / 0.3, 0.0, 1.0)))
		# ×N：从 1 数上去，每跳一下数字蹦一下
		if n > 1:
			var want := clampi(1 + int(floorf(maxf(lt - 0.2, 0.0) / maxf(0.36 / float(n - 1), 0.02))), 1, n)
			if want != _n_shown:
				_n_shown = want
				_n_bump = 0.0
		_n_bump += dt
		if lt < 1.0 or _n_bump < 0.3:
			queue_redraw()

	func _draw() -> void:
		var h := s * 0.5
		var k := k_ui
		var o := Vector2(0.0, _lift)
		var r := Rect2(o + Vector2(-h, -h), Vector2(s, s))
		var pts := VK.cut(r, 0.0, s * 0.17, 0.0, 0.0)
		VK.fill(self, VK.shift(pts, Vector2(5.0, 6.0) * k), Color(VK.INK, 0.16))
		if more > 0:
			VK.fill(self, pts, VK.BG_DEEP)
			VK.outline(self, pts, Color(VK.INK, 0.35), 2.0 * k)
			VK.text(self, font, "+%d" % more, o.x, o.y, int(s * 0.34), VK.INK, 1)
			return
		var qc := VK.q_col(tier)
		VK.fill_vgrad(self, pts, VK.q_soft(tier), VK.WHITE)
		# 左上一枚品阶色小斜块（一眼看出品阶）
		VK.fill(self, VK.para(Rect2(r.position + Vector2(8.0, 8.0) * k, Vector2(30.0 * k, 9.0 * k))), qc)
		VK.outline(self, pts, qc, 3.0 * k)
		# 刚落下那一下：一圈黄绿描边往外扩散淡掉
		if lt > 0.18 and lt < 0.6:
			var g := (lt - 0.18) / 0.42
			draw_set_transform(o, 0.0, Vector2.ONE * (1.0 + 0.25 * OKit.out_cubic(g)))
			VK.outline(self, VK.cut(Rect2(Vector2(-h, -h), Vector2(s, s)), 0.0, s * 0.17, 0.0, 0.0), Color(VK.LIME, 0.9 * (1.0 - g)), 3.0 * k)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if icon != null:
			var isz := s * 0.64
			draw_texture_rect(icon, Rect2(o + Vector2(-isz * 0.5, -isz * 0.5 + 2.0 * k), Vector2(isz, isz)), false)
		if font == null:
			return
		# 角上 ×N：墨底斜签、白字，数上去时蹦一下
		if n > 1 and _n_shown > 1:
			var tn := "×%d" % _n_shown
			var fs2 := int(round(s * 0.24))
			var bs := 1.0
			if _n_bump < 0.16:
				bs = 1.0 + 0.35 * sin(_n_bump / 0.16 * PI)
			var tw := VK.text_w(font, tn, fs2) + 18.0 * k
			var th := float(fs2) + 8.0 * k
			var anchor := o + Vector2(h + 6.0 * k - tw * 0.5, h - th * 0.3)
			draw_set_transform(anchor, 0.0, Vector2.ONE * bs)
			var tr := Rect2(Vector2(-tw * 0.5, -th * 0.5), Vector2(tw, th))
			VK.fill(self, VK.shift(VK.para(tr), Vector2(3.0, 3.0) * k), Color(VK.PINK, 0.9))
			VK.fill(self, VK.para(tr), VK.INK)
			VK.text(self, font, tn, 0.0, 0.0, fs2, VK.WHITE, 1)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 名字
		var f2 := nfont if nfont != null else font
		var nm := title
		var fs3 := int(round(float(name_fs) * k))
		var maxw := s + 16.0 * k
		while nm.length() > 2 and VK.text_w(f2, nm, fs3) > maxw:
			nm = nm.substr(0, nm.length() - 2) + "…"
		VK.text(self, f2, nm, o.x, o.y + h + 8.0 * k + float(fs3) * 0.6, fs3, VK.INK, 1)

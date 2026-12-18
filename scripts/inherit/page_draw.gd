extends Control
## 上古传承 · 启灵页（抽卡，2026-11-26；壳 = inherit_ui.gd，设计 _tasks/inherit/DESIGN.md §二 / §七.3）。
## 用户原话：「在传承系统里一键添加材料 → 随机抽卡，表现类似 CS:GO 开箱，但整个交互体验做成小丑牌那种，让玩家看的很爽，刺激」。
##
## 版式（三栏）：
##   左：三个材料槽（兽骨 / 灵晶 / 古魂，「有的 / 要的」）+「一键放入」（放满能凑的最多抽数 ≤ 10 + 能放的古魂；满了变「清空」）。
##       点兽骨 / 灵晶槽 = 多放一抽；点古魂槽 = 加持数 +1（循环）。材料从顶栏数量牌一颗颗飞进槽里，槽里的数滚上去。
##   中：启灵台——慢转的卦盘（meta_ring）+ 呼吸的光 + 一叠卡背（顶上那张是小丑牌式的卡，跟指针倾斜）。
##   右：「启灵 ×N」（放了材料就一下下地呼吸、外圈一道光往外扩）+ 天灵加持 + 保底进度（天阶 n/20、神阶 n/80）+「概率」（公示弹窗）。
## 演出（结果在动画之前就由 InheritStore.draw 定好，动画只负责演）：
##   蓄力：槽里的材料一颗颗烧进台子、台子越抖越凶、光越聚越亮 → 一闪，两栏退场、台子炸开成一条卷轴；
##   ×1：CS:GO 横向卷轴（draw_reel.gd）——四十来张按品阶染色的卡背高速滚过中线，咔哒声 + 每张经过时中线指针被拨一下，
##       指数减速 4~5 秒；最后有时候停在前一张的边上、又慢慢蹭过去（creep），有时候冲过头再滚回来（rollback）。
##       落定 → 那张卡抬起来（换成真正的卡片控件）→ 小丑牌式揭晓（reveal_fx.gd：晃、天 / 神憋一下、翻面、按品阶爆光）→ 大名字 + 印章（新得 / 觉醒 n/4 / +1 份；2026-11-27 消耗品起没有「余份」）。
##   ×N（2026-11-27 重做，用户：「10连抽的抽卡界面，先做居中，抽完结束后，再调整布局到左侧，右侧展示信息，然后天阶卡不需要单独的翻卡特效，
##       我只需要神品有这个效果，然后十连抽的时候，我希望屏幕上多展示几个抽卡滚动的效果……不够爽」）：
##       老虎机（draw_bank.gd）——十个竖卷轴就排在最后那 2 × 5 的格子上（整块居中），差不多同时起转、一列接一列停下（左→右、上→下），
##       每列落定 = 咚一声 + 回弹 + 换成真卡（按品阶染色的卡背）；有神阶的那列最后停：别的都停了它还在长长地减速、整列发金光、停在前一格边上憋一下再蹭进来。
##       → 原地逐张翻（低阶快、玄停一拍、天阶原地翻 + 紫光，不挑出来；只有神阶挑出来、放大、憋劲、大翻 + 金光，神阶放到最后翻）
##       → 全部翻完，格子原地居中不动（2026-11-27 起不再滑到左边、没有右栏）。跳过 / 直接看结果都落到同一个最终版式。
##   跳过（fix 轮）：演出里点一下 = 快进这一段（蓄力直接炸开 / 卷轴一口气走完 / 憋劲马上收 / 十连剩下的一起翻），再点一下 = 直接看结果；
##       过一秒底下出一行淡淡的「点击跳过」。Esc / 返回键在演出里也当「直接看结果」（结果已经定了，别把人踢出去）。
##   最后只有右上角一个返回钮（淡进来；Esc / 返回键同样回启灵阁）。2026-11-27 用户：结果页不要右栏 / 再来一次 / 查看 / 吃下（吃下去图鉴 / 养成页）。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id)。自检开关见 _tasks/inherit/ui_test.gd（--inherit-ui-test=draw1 / draw10 …）。
## 故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Reel := preload("res://scripts/inherit/draw_reel.gd")
const Fx := preload("res://scripts/inherit/reveal_fx.gd")
const Bank := preload("res://scripts/inherit/draw_bank.gd")
const Jackpot := preload("res://scripts/inherit/jackpot_fx.gd")
const Scene := preload("res://scripts/inherit/draw_scene.gd")

const SLOT := Vector2(320, 116)
const KEYS := ["shougu", "lingjing", "guhun"]
const MAT_COL := {"shougu": Color(1.0, 0.86, 0.6), "lingjing": Color(0.42, 0.95, 1.0), "guhun": Color(0.8, 0.52, 1.0)}
const VIS_ODDS := [40.0, 28.0, 18.0, 10.0, 4.0]   # 卷轴上陪跑卡的品阶（比真概率多一点高阶，飞过去好看；结果不受它影响）
const BACK_PATH := "res://assets/inherit/card_back.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const GOLD := Color(1.0, 0.8, 0.38)
const BANK_CELL := 0.86            # 十连老虎机：窗里一格是最后那张卡的多大（落定换成真卡时「从窗里弹出来」；窗里上下还露出一点邻格）

var shell
var arg := ""

var _us := Vector2(1600, 900)
var _cr := Rect2(0, 96, 1600, 700)
var _ac := Vector2(800, 420)       # 启灵台中心（页坐标）
var _rc := Vector2(204, 306)       # 卷轴上一张卡多大（按画面高定）
var _rg := 24.0
var _gs := 1.0                     # 台子缩放
var _t := 0.0
var _n := 0                        # 放了几抽
var _boost := 0                    # 放了几个古魂
var _need_d := {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}   # 槽里显示的「要的」（滚动）
var _kick := {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}
var _state := "idle"               # idle / busy / result
var _charge := 0.0                 # 台子蓄力 0..1
var _ready_k := 0.0                # 放了材料：台子更亮
var _spin := 1.0
var _lite := false
var _last := [1, 0]                # 上一次的 [抽数, 古魂]（再来一次）
var _results: Array = []
var _cards: Array = []             # 翻的卡（×N）
var _reel_r := 0
var _flipping := false
var _drop := 0.0                   # 顶上那张卡进场时从上面落下来（抬起量）
var _pre := 0.0                    # 没放材料直接点启灵：先等自动放的那一抽飞进槽里
var _rng := RandomNumberGenerator.new()
var _phase := ""                   # 演出里的哪一段：charge / reel / show（单张揭晓）/ flip（十连翻牌）
var _phase_taps := 0               # 这一段点了几下（一下 = 快进这一段，两下 = 直接看结果）
var _busy_t := 0.0                 # 演出开始了多久（过 1 秒出「点击跳过」）
var _charge_cut := false           # 蓄力被点了：直接炸开
var _stake_d := 0.0                # 台子上放了多少（0..1，滚动）：卡叠多厚、光多亮、转多快
var _boost_d := 0.0                # 古魂加持（0..1，滚动）：台子上一团紫火
var _hint: Label                   # 「点击跳过」/「点卡查看」
var _snap := {}                    # 启灵前那一刻的材料数（蓄力时槽里照它显示：材料已经扣了，别闪成红的「余 0」）

var _root: Control
var _altar: Control
var _afx: Control                  # 台子的光（加色）：呼吸的光、绕着转的光点、光柱、往上飘的光点
var _top: Control
var _left: Control
var _slots := {}
var _btn_fill: Button
var _right: Control
var _btn_go: Button
var _go_glow: Control
var _boost_lab: Label
var _scene: Scene                  # 2026-11-27 启灵阁（3D 渲染的室内立绘做底）：一键放入 / 点槽 = 材料一颗颗掉到红木大案上；启灵 = 案上合成、光飞进机器的玻璃窗
var _lever: Button                 # 立绘里机器右边那根拉杆：点它也能启灵
var _win_clip: Control             # 单抽卷轴的裁剪框（立绘里的玻璃窗）
var _btn_odds: Button
var _rv: Fx
var _reel: Reel
var _bank: Bank                    # 十连的老虎机（演出时挂在 _rv 的压暗层上面）
var _tags: Array = []              # 十连：每张卡底下的印章（滑到左边时跟着走）
var _picked: Array = []            # 十连：这一次挑出来憋劲翻的卡（品阶；自检查「只有神阶」）
var _panel: Control                # 十连结果：右边一栏的底板（2026-11-27 起不要了，一直是 null；panel_shown 留给自检）
var _jp: Jackpot                   # 神阶「中大奖」：大字砸下来 + 墨 / 卡框火星 / 流光 / 压扁乱晃（单抽、十连共用；跑马灯、金钱雨用户否了）
var _jp_n := 0                     # 这一次演了几次中大奖（自检）
var _res: Control
var _catch: Control
var _pop: Control
var _back_tex: Texture2D
var _glow_tex: Texture2D
var _spark_tex: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_back_tex = load(BACK_PATH) as Texture2D if ResourceLoader.exists(BACK_PATH) else null
	_glow_tex = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
	_spark_tex = load("res://assets/inherit/sparkle.png") as Texture2D if ResourceLoader.exists("res://assets/inherit/sparkle.png") else null
	_lite = (shell != null and (bool(shell.lite) or bool(shell.touch))) or RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_build()
	Fx.prime(self)


func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_altar = Control.new()
	_altar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_altar.draw.connect(_draw_altar)
	_root.add_child(_altar)
	_afx = Control.new()
	_afx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_afx.material = add
	_afx.draw.connect(_draw_altar_fx)
	_root.add_child(_afx)
	_scene = Scene.new()
	_scene.shell = shell
	_scene.lite = _lite
	_root.add_child(_scene)
	_root.move_child(_scene, 0)          # 最底下：整页的底图
	_altar.visible = false               # 卦盘 / 台子的光：换成立绘了
	_afx.visible = false
	_lever = Button.new()
	_lever.flat = true
	_lever.focus_mode = Control.FOCUS_NONE
	for sk: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		_lever.add_theme_stylebox_override(sk, StyleBoxEmpty.new())
	_lever.pressed.connect(func() -> void:
		if _state == "idle":
			_sfx("card_flip", -6.0, 0.7)
			go())
	_root.add_child(_lever)
	_top = Card.new()
	_top.size = Vector2(Card.W0, Card.H0)
	_top.call("set_back", true)
	_top.visible = false          # 2026-11-27：台子上那叠卡换成丹炉了（这张卡留着只为老代码不用改，不显示）
	_root.add_child(_top)
	_top.connect("tapped", func() -> void:
		if _state != "idle":
			return
		_top.call("pop", 1.1)
		_top.call("kick_glow", 0.8)
		_sfx("card_flip", -6.0, 1.1)
		if _n > 0:
			go())
	# ---- 左：材料槽 + 一键放入 ----
	_left = Control.new()
	_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_left)
	for k: String in KEYS:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size = SLOT
		b.custom_minimum_size = SLOT
		for sk: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(sk, StyleBoxEmpty.new())
		b.draw.connect(_draw_slot.bind(b, k))
		b.pressed.connect(_tap_slot.bind(k))
		MetaKit.press_fx(b)
		_left.add_child(b)
		_slots[k] = b
	_btn_fill = UI.btn("一键放入", SLOT.x, _th(74.0), "gold", 32)
	_btn_fill.pressed.connect(fill)
	_left.add_child(_btn_fill)
	# ---- 右：启灵 ×N + 加持 + 保底 + 概率 ----
	_right = Control.new()
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_right)
	_go_glow = Control.new()
	_go_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_go_glow.draw.connect(_draw_go_glow)
	_right.add_child(_go_glow)
	_btn_go = UI.btn("启灵", 340.0, 108.0, "red", 40)
	_btn_go.pressed.connect(func() -> void: go())
	_right.add_child(_btn_go)
	_boost_lab = UI.outlined(UI.label("", 24, MAT_COL["guhun"]), 5)
	_boost_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right.add_child(_boost_lab)
	# 2026-11-27 用户：「也不需要看到保底还有多少」——保底进度条（天阶 n/20、神阶 n/80、首抽提示）删了；规则还在「概率公示」里
	_btn_odds = UI.btn("概率公示", 200.0, _th(62.0), "slate", 26)
	_btn_odds.pressed.connect(func() -> void:
		_click()
		_open_odds())
	_right.add_child(_btn_odds)
	# ---- 演出层 / 结果层 / 挡点击 ----
	_rv = Fx.new()
	_rv.shell = shell
	_rv.shake_root = _root
	_rv.lite = _lite
	_root.add_child(_rv)
	_jp = Jackpot.new()
	_jp.shell = shell
	_jp.lite = _lite
	_jp.fx_src = _rv
	_jp.on_shake = func(a: float) -> void: _rv.shake(a)
	_root.add_child(_jp)
	_rv.beat.connect(_on_beat)
	_res = Control.new()
	_res.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_res)
	_hint = UI.outlined(UI.label("点击跳过", 24, Color(1, 0.96, 0.88)), 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	add_child(_hint)
	_catch = Control.new()
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(_catch_input)
	add_child(_catch)


## 手机上能点的地方至少 88 高（DESIGN §七）
func _th(h: float) -> float:
	return maxf(h, 88.0) if shell != null and bool(shell.get("touch")) else h


func layout(us: Vector2) -> void:
	_us = us
	_cr = shell.content_rect() if shell != null else Rect2(0, 96, us.x, us.y - 200)
	_root.size = us
	_altar.size = us
	_afx.size = us
	_rv.size = us
	_jp.size = us
	_scene.layout_scene(us, _cr)
	_ac = _scene.win_rect().get_center()      # 机器玻璃窗的中心：单抽卷轴在窗里转
	var wh: float = _scene.win_rect().size.y
	_rc = Vector2(roundf(wh * 0.8 * 2.0 / 3.0), roundf(wh * 0.8))     # 窗里一张卡多大（窗多高定）
	_rg = roundf(_rc.y * 0.08)
	var lr: Rect2 = _scene.lever_rect()
	var lsz := Vector2(maxf(lr.size.x, _th(60.0)), maxf(lr.size.y, _th(60.0)))
	_lever.position = lr.get_center() - lsz * 0.5
	_lever.size = lsz
	_res.size = us
	_catch.size = us
	_gs = clampf(_cr.size.y / 720.0, 0.78, 1.1)
	var reel_h := clampf(us.y * 0.34, 250.0, 340.0)
	_rc = Vector2(roundf(reel_h * 2.0 / 3.0), roundf(reel_h))
	_rg = roundf(reel_h * 0.08)
	_ac = Vector2(us.x * 0.5, _cr.position.y + _cr.size.y * 0.37)      # 先给个默认；下面按立绘里玻璃窗的位置重设
	_top.scale = Vector2(0.8, 0.8) * _gs
	Fx.place(_top, _ac + Vector2(0, -8.0 * _gs))
	# 左栏
	var side := 330.0 * _gs + 40.0
	var lx := UI.MARGIN + 12.0 + 0.0 * side      # 2026-11-27 启灵阁：两栏贴着画面两边（中间让给立绘的机器和大案）
	var fh := _btn_fill.size.y
	var lh := SLOT.y * 3.0 + 16.0 * 2.0 + 24.0 + fh
	var ly := _cr.position.y + (_cr.size.y - lh) * 0.5
	_left.position = Vector2(lx, ly)
	_left.size = Vector2(SLOT.x, lh)
	for i in KEYS.size():
		(_slots[KEYS[i]] as Button).position = Vector2(0, float(i) * (SLOT.y + 16.0))
	_btn_fill.position = Vector2(0, lh - fh)
	# 右栏
	var rw := 340.0
	var rx := us.x - UI.MARGIN - 12.0 - rw
	var oh := _btn_odds.size.y
	var rh := 108.0 + 12.0 + 34.0 + 18.0 + oh
	var ry := _cr.position.y + (_cr.size.y - rh) * 0.5
	_right.position = Vector2(rx, ry)
	_right.size = Vector2(rw, rh)
	_btn_go.position = Vector2(0, 0)
	_go_glow.position = Vector2(-60, -60)
	_go_glow.size = _btn_go.size + Vector2(120, 120)
	_boost_lab.position = Vector2(0, 108.0 + 12.0)
	_boost_lab.size = Vector2(rw, 34)
	_btn_odds.position = Vector2((rw - _btn_odds.size.x) * 0.5, rh - oh)
	_hint.size = Vector2(us.x, 34)
	_hint.position = Vector2(0, us.y - 64.0)
	if shell != null and _state == "idle":
		shell.set_focus(_ac, Color(1.0, 0.78, 0.42), 0.15, 560.0 * _gs)
	_update()
	_relayout_show()


func enter() -> void:
	_state = "idle"
	Store.mark_seen()          # 看过启灵页了：红点等下次又攒了材料再亮
	MetaKit.slide_in(_left, Vector2(-110, 0), 0.04, 0.4)
	MetaKit.slide_in(_right, Vector2(110, 0), 0.08, 0.4)
	_top.modulate.a = 0.0
	_drop = 320.0
	var t := MetaKit.tween(_top)
	t.set_parallel(true)
	t.tween_property(_top, "modulate:a", 1.0, 0.2).set_delay(0.06)
	t.tween_method(func(v: float) -> void: _drop = v, 320.0, 0.0, 0.6).set_delay(0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_altar.modulate.a = 0.0
	MetaKit.tween(_altar).tween_property(_altar, "modulate:a", 1.0, 0.45)
	_scene.modulate.a = 0.0
	MetaKit.tween(_scene).tween_property(_scene, "modulate:a", 1.0, 0.35)


func refresh() -> void:
	_update()


func goto(_id: String) -> void:
	pass


## 自检用
func state() -> String:
	return _state


func placed() -> Array:
	return [_n, _boost]


## 自检：现在屏幕上有几条卷轴在演（十连老虎机 = 10、单抽 = 1）
func reel_count() -> int:
	if is_instance_valid(_bank):
		return int(_bank.call("count"))
	return 1 if is_instance_valid(_reel) else 0


## 自检：十连右边那一栏出来了没有
func panel_shown() -> bool:
	return is_instance_valid(_panel) and not _panel.is_queued_for_deletion() and _panel.visible


## 自检：这次挑出来憋劲翻的是哪几阶
func picked() -> Array:
	return _picked.duplicate()


## 自检：丹炉里现在有几颗材料（key 空 = 全部）/ 还在往下掉的几颗
func desk_items(key := "") -> int:
	return _scene.count_items(key)


func desk_falling() -> int:
	return _scene.falling()


## 自检：壳的顶栏（返回钮 + 材料 / 碎片数）现在多不透明
func bar_alpha() -> float:
	var bar: Control = shell.get("_bar") if shell != null else null
	if bar == null:
		return 1.0
	return bar.modulate.a if bar.visible else 0.0


## 自检：这次演了几次神阶「中大奖」
func jackpots() -> int:
	return _jp_n


## 自检（2026-11-27）：翻开之前有没有露出是哪枚传承——卷轴 / 老虎机格子印了灵丹、卡背印了灵丹、背面朝人的卡已经带着 id。没露 = ""
func identity_leak() -> String:
	if is_instance_valid(_reel) and not _reel.icons.is_empty():
		return "单抽卷轴的格子印了灵丹 %d 格" % _reel.icons.size()
	if is_instance_valid(_bank):
		for col: Variant in _bank.cols:
			if not (col.icons as Dictionary).is_empty():
				return "老虎机格子印了灵丹"
	for c in (_rv.stage as Control).get_children():
		if c.has_method("is_back") and bool(c.call("is_back")):
			if bool(c.get("back_icon")):
				return "卡背上印着灵丹（%s）" % str(c.get("id"))
			var ftw: Variant = c.get("_flip_tw")
			if str(c.get("id")) != "" and not (ftw is Tween and (ftw as Tween).is_valid()):
				return "背面朝人的卡已经带着 id（%s）" % str(c.get("id"))
	return ""


# ====================================================================
# 放材料
# ====================================================================

func _locked() -> bool:
	return Profile.in_raid()


func _click() -> void:
	if shell != null:
		shell.click()


func _sfx(nm: String, db := 0.0, pitch := 1.0) -> void:
	if shell != null:
		shell.sfx(nm, db, pitch)


## 一键放入：放满能凑的最多抽数（≤ 10）+ 能放的古魂；已经放满了 = 清空
func fill() -> void:
	if _state != "idle":
		return
	_click()
	if _locked():
		_scene.shake()
		shell.warn(Store.LOCK_DRAW)
		return
	var mx := Store.draw_max()
	var bmax := mini(Store.mat(Defs.BOOST_MAT), mx)
	if mx <= 0:
		_warn_short()
		return
	if _n == mx and _boost == bmax:
		_set_placed(0, 0, true)
		return
	_set_placed(mx, bmax, true)


func _warn_short() -> void:
	_scene.shake()
	if shell == null:
		return
	for k: String in Defs.DRAW_COST.keys():
		if Store.mat(k) < int(Defs.DRAW_COST[k]):
			shell.warn("%s不足（一抽要 %d）" % [Defs.mat_name(k), int(Defs.DRAW_COST[k])])
			_shake_slot(k)
			return
	shell.warn("材料不足")


func _shake_slot(k: String) -> void:
	var b: Button = _slots[k]
	var x0 := b.position.x
	var tw := MetaKit.tween(b)
	for i in 4:
		tw.tween_property(b, "position:x", x0 + (12.0 if i % 2 == 0 else -12.0) * (1.0 - float(i) * 0.2), 0.04)
	tw.tween_property(b, "position:x", x0, 0.05)


## 点槽：兽骨 / 灵晶 = 多放一抽；古魂 = 加持数 +1（循环）
func _tap_slot(k: String) -> void:
	if _state != "idle":
		return
	_click()
	if _locked():
		shell.warn(Store.LOCK_DRAW)
		return
	var mx := Store.draw_max()
	if k == Defs.BOOST_MAT:
		var have := Store.mat(k)
		if have <= 0:
			shell.warn("%s不足" % Defs.mat_name(k))
			_shake_slot(k)
			return
		var n := _n
		if n == 0:
			if mx <= 0:
				_warn_short()
				return
			n = 1
		var cap := mini(have, n)
		_set_placed(n, (_boost + 1) % (cap + 1), true)
		return
	if mx <= 0:
		_warn_short()
		return
	if _n >= mx:
		shell.toast("材料只够 %d 抽" % mx, UI.GOLD)
		_shake_slot(k)
		return
	_set_placed(_n + 1, _boost, true)


## 改放的数：数字滚过去；animate = 新放进去的材料从顶栏一颗颗飞进槽里
func _set_placed(n: int, b: int, animate: bool) -> void:
	var dn := n - _n
	var db := b - _boost
	_n = n
	_boost = b
	var want := {"shougu": float(int(Defs.DRAW_COST["shougu"]) * n), "lingjing": float(int(Defs.DRAW_COST["lingjing"]) * n), "guhun": float(b)}
	var delays := {"shougu": 0.0, "lingjing": 0.12, "guhun": 0.24}
	for k: String in KEYS:
		var more := (dn if k != Defs.BOOST_MAT else db)
		if animate and more > 0:
			# 2026-11-27：材料不再从顶栏飞进槽里——直接一颗颗掉进丹炉（_scene.set_counts），槽里的数跟着滚、槽跳一下
			var b2: Button = _slots[k]
			var key := k
			get_tree().create_timer(float(delays[k]) + 0.25, true, false, true).timeout.connect(func() -> void:
				if not is_instance_valid(b2):
					return
				_kick[key] = 1.0
				_roll_need(key, float(want[key]))
				MetaKit.pop(b2, 1.06))
		else:
			_roll_need(k, float(want[k]))
	# 丹炉：一抽一颗兽骨 + 一颗灵晶、一个古魂一颗；多了的从炉口上方一颗颗掉进来，少了的弹出去；炉下小牌写这次扔进去多少
	_scene.set_counts({"shougu": n, "lingjing": n, "guhun": b}, animate)
	_scene.placed_n = n
	_scene.set_badges({"shougu": int(want["shougu"]), "lingjing": int(want["lingjing"]), "guhun": b})
	if dn < 0 or db < 0:
		_sfx("card_flip", -8.0, 0.8)
	_update()
	if n > 0 and dn > 0 and animate:
		var tw := MetaKit.tween(self)
		tw.tween_interval(0.7)
		tw.tween_callback(func() -> void:
			MetaKit.pop(_btn_go, 1.1)
			_top.call("kick_glow", 0.9)
			_sfx("awaken", -16.0, 1.4))


func _roll_need(k: String, v: float) -> void:
	MetaKit.tween(self).tween_method(func(x: float) -> void: _need_d[k] = x, float(_need_d[k]), v, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 按钮字 / 加持行 / 灰不灰
func _update() -> void:
	if _btn_go == null:
		return
	var locked := _locked()
	var mx := Store.draw_max()
	if locked:
		_btn_go.text = "历练中"
		UI.style_btn(_btn_go, "slate")
	elif _n > 0:
		_btn_go.text = "启灵 ×%d" % _n
		UI.style_btn(_btn_go, "red")
	elif mx > 0:
		_btn_go.text = "启灵 ×1"
		UI.style_btn(_btn_go, "red")
	else:
		_btn_go.text = "材料不足"
		UI.style_btn(_btn_go, "slate")
	_btn_fill.text = "清空" if (_n > 0 and _n == mx and _boost == mini(Store.mat(Defs.BOOST_MAT), mx)) else "一键放入"
	UI.style_btn(_btn_fill, "slate" if _btn_fill.text == "清空" or mx <= 0 or locked else "gold")
	# fix2：古魂只给 _boost 抽加持（不是整批都不出凡阶）——字照实说
	var bt := ""
	if _boost > 0:
		if _boost >= _n:
			bt = "天灵加持 · 这一抽不出凡阶" if _n <= 1 else "天灵加持 · %d 抽都不出凡阶" % _n
		else:
			bt = "天灵加持 · 其中 %d 抽不出凡阶" % _boost
	_boost_lab.text = bt
	for k: String in KEYS:
		(_slots[k] as Button).queue_redraw()


# ====================================================================
# 每帧 / 画
# ====================================================================

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var rk := 1.0 if (_n > 0 and _state == "idle") else 0.0
	_ready_k = lerpf(_ready_k, rk, 1.0 - exp(-3.0 * dt))
	var sk := float(_n) / float(Defs.TEN) if _state == "idle" else 0.0
	_stake_d = lerpf(_stake_d, sk, 1.0 - exp(-4.0 * dt))
	_boost_d = lerpf(_boost_d, clampf(float(_boost) / 3.0, 0.0, 1.0) if _state == "idle" else 0.0, 1.0 - exp(-4.0 * dt))
	# 「点击跳过」：演出过了一秒才出、淡淡地一闪一闪；结果页上换成「点卡查看」（十连）
	var ha := 0.0
	if _state == "busy":
		_busy_t += dt
		if _busy_t > 1.0:
			ha = 0.42 + 0.18 * sin(_t * 3.0)
	elif _state == "result" and _hint.text != "点击跳过":
		ha = 0.55 + 0.15 * sin(_t * 2.4)
	_hint.modulate.a = lerpf(_hint.modulate.a, ha, 1.0 - exp(-6.0 * dt))
	for k: String in KEYS:
		if float(_kick[k]) > 0.0:
			_kick[k] = maxf(float(_kick[k]) - dt * 2.5, 0.0)
		(_slots[k] as Button).queue_redraw()
	_altar.queue_redraw()
	_afx.queue_redraw()
	_afx.modulate.a = _altar.modulate.a
	_go_glow.queue_redraw()
	# 启灵按钮：放了材料就一下下地呼吸
	if _state == "idle" and _n > 0 and not _btn_go.is_pressed():
		_btn_go.pivot_offset = _btn_go.size * 0.5
		var s := 1.0 + 0.035 * maxf(sin(_t * 4.2), 0.0)
		_btn_go.scale = Vector2(s, s)
	# 放了材料：顶上那张卡微微发光、浮起来一点
	if _state == "idle" and is_instance_valid(_top):
		_top.set("glow", _ready_k * (0.22 + 0.1 * sin(_t * 3.0)))
		_top.set("lift", _drop - 14.0 * _ready_k)
	# 台子蓄力：顶上那张卡抖、往上浮、发光
	if _state == "busy" and _charge > 0.0 and is_instance_valid(_top):
		var a := _charge * _charge * 7.0
		_top.set("ext_tilt", Vector2(randf_range(-1.0, 1.0) * 0.05 * _charge, randf_range(-1.0, 1.0) * 0.04 * _charge))
		_top.set("lift", -46.0 * _charge + randf_range(-a, a))
		_top.set("glow", 1.4 * _charge)


func _draw_altar() -> void:
	var c := _ac + Vector2(0, 30.0 * _gs)
	var g := _gs
	var ring := UiStyle.tex("meta_ring")
	var warm := Color(1.0, 0.78, 0.42)
	var ch := _charge
	var rk := _ready_k
	var sk := _stake_d
	var spin := _t * (0.07 + 0.12 * sk + 0.5 * ch * ch) * _spin
	# 卦盘：立着慢转（外圈）+ 反着转的内圈
	if ring != null:
		var s1 := 640.0 * g * (1.0 + 0.08 * ch)
		_altar.draw_set_transform(c, spin, Vector2.ONE)
		_altar.draw_texture_rect(ring, Rect2(-Vector2(s1, s1) * 0.5, Vector2(s1, s1)), false, Color(warm, 0.16 + 0.08 * rk + 0.16 * sk + 0.4 * ch))
		var s2 := 430.0 * g
		_altar.draw_set_transform(c, -spin * 1.6 + 0.4, Vector2.ONE)
		_altar.draw_texture_rect(ring, Rect2(-Vector2(s2, s2) * 0.5, Vector2(s2, s2)), false, Color(warm.lerp(Color(1, 0.5, 0.3), 0.3), 0.1 + 0.1 * rk + 0.35 * ch))
		_altar.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 2026-11-27：台座 + 一叠卡背换成丹炉（draw_scene.gd），这里只剩炉后面慢转的两圈卦盘
	_altar.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 台子的光（加色层，压在卡叠下面）：呼吸的光 + 放了材料时一圈绕着转的光点和一道光柱 + 往上飘的光点
func _draw_altar_fx() -> void:
	var c := _ac
	var g := _gs
	var warm := Color(1.0, 0.78, 0.42)
	var ch := _charge
	var rk := _ready_k
	var pc := c + Vector2(0, Card.H0 * 0.4 * g + 36.0 * g)
	if _glow_tex == null:
		return
	var sk := _stake_d
	var br := (330.0 + 20.0 * sin(_t * 1.6) + 70.0 * sk + 120.0 * ch) * g
	var ga := 0.12 + 0.05 * sin(_t * 1.6) + 0.08 * rk + 0.22 * sk + 0.45 * ch
	_afx.draw_texture_rect(_glow_tex, Rect2(c - Vector2(br, br), Vector2(br, br) * 2.0), false, Color(warm.lerp(Color.WHITE, 0.2 + 0.4 * ch), ga))
	var spark := _spark_tex
	if rk > 0.02 or ch > 0.0:
		var k := maxf(rk, ch)
		var oc := c + Vector2(0, 40.0 * g)
		var n2 := (10 if _lite else 16) + int(sk * 8.0)
		var sp := 0.9 + 1.4 * sk + 4.0 * ch
		for i in n2:
			var a := _t * sp + TAU * float(i) / float(n2)
			var p3 := oc + Vector2(cos(a) * 250.0 * g, sin(a) * 92.0 * g)
			var s4 := (14.0 + 7.0 * sin(_t * 5.0 + float(i))) * (1.0 + ch) * g
			var front := sin(a) > 0.0
			var col := Color(warm.lerp(Color.WHITE, 0.45), (0.95 if front else 0.45) * k)
			_afx.draw_texture_rect(_glow_tex, Rect2(p3 - Vector2(s4, s4) * 1.6, Vector2(s4, s4) * 3.2), false, Color(warm, 0.35 * k))
			if spark != null:
				_afx.draw_texture_rect(spark, Rect2(p3 - Vector2(s4, s4), Vector2(s4, s4) * 2.0), false, col)
		var cw := (200.0 + 90.0 * sk) * g
		_afx.draw_texture_rect(_glow_tex, Rect2(Vector2(c.x - cw * 0.5, c.y - 640.0 * g), Vector2(cw, 940.0 * g)), false, Color(warm, (0.16 + 0.14 * sk + 0.06 * sin(_t * 2.0)) * k))
	# 古魂加持：卡叠周围一团往上窜的紫火
	if _boost_d > 0.02:
		var pc0 := c + Vector2(0, 30.0 * g)
		var gc: Color = MAT_COL["guhun"]
		var nf := 10 if _lite else 18
		for i in nf:
			var ph := fposmod(_t * (0.9 + 0.13 * float(i % 4)) + float(i) * 0.173, 1.0)
			var x := sin(float(i) * 7.1 + _t * 1.3) * (110.0 + 40.0 * float(i % 3)) * g
			var p4 := pc0 + Vector2(x * (1.0 - ph * 0.5), -ph * (300.0 + 60.0 * float(i % 2)) * g)
			var s5 := (48.0 - 24.0 * ph) * g * (0.8 + 0.4 * _boost_d)
			_afx.draw_texture_rect(_glow_tex, Rect2(p4 - Vector2(s5, s5), Vector2(s5, s5) * 2.0), false, Color(gc.lerp(Color(1, 0.8, 1), ph * 0.4), sin(ph * PI) * 0.9 * _boost_d))
		var fr := (200.0 + 24.0 * sin(_t * 4.0)) * g
		_afx.draw_texture_rect(_glow_tex, Rect2(c - Vector2(fr, fr * 1.3), Vector2(fr, fr * 1.3) * 2.0), false, Color(gc, 0.34 * _boost_d))
	var n := 10 if _lite else 18
	for i in n:
		var ph := fposmod(_t * (0.18 + 0.05 * float(i % 3)) + float(i) * 0.137, 1.0)
		var x := sin(float(i) * 12.9 + _t * 0.7) * 190.0 * g
		var p2 := pc + Vector2(x, -ph * 420.0 * g)
		var s := (5.0 + 4.0 * float(i % 4)) * (1.0 + ch)
		_afx.draw_texture_rect(_glow_tex, Rect2(p2 - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(warm.lerp(Color.WHITE, 0.4), sin(ph * PI) * (0.35 + 0.4 * rk + 0.5 * ch)))


func _draw_slot(b: Button, k: String) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var mc: Color = MAT_COL[k]
	var have := Store.mat(k) if _state == "idle" else int(_snap.get(k, Store.mat(k)))
	var need_v := float(_need_d[k])
	var need := int(roundf(need_v))
	var placed := need > 0
	var kk := float(_kick[k])
	var hot := b.get_draw_mode() == BaseButton.DRAW_HOVER or b.get_draw_mode() == BaseButton.DRAW_HOVER_PRESSED
	b.draw_style_box(UI.box(Color(0, 0, 0, 0.55), 22.0), Rect2(r.position + Vector2(0, 7), r.size))
	var bg := Color(0.075, 0.07, 0.09, 0.9) if not placed else Color(mc.darkened(0.82), 0.95)
	if hot:
		bg = bg.lightened(0.06)
	b.draw_style_box(UI.box(bg, 22.0, 0.0, Color(0, 0, 0, 0), Color(mc, 0.85) if placed else Color(1, 1, 1, 0.1), 3 if placed else 1), r)
	if placed:
		b.draw_rect(Rect2(Vector2(22, 6), Vector2(r.size.x - 44, 3)), Color(1, 1, 1, 0.16))
	# 图标（放了就亮、背后一团光、跟着跳）
	var ic := Defs.mat_tex(k)
	var isz := 92.0 * (1.0 + 0.18 * kk)
	var icc := Vector2(64, r.size.y * 0.5 - 4.0 * kk)
	if placed and _glow_tex != null:
		var gr := 66.0 + 6.0 * sin(_t * 3.0) + 20.0 * kk
		b.draw_texture_rect(_glow_tex, Rect2(icc - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(mc, 0.5 + 0.3 * kk))
	if ic != null:
		b.draw_texture_rect(ic, Rect2(icc - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, Color(1, 1, 1, 1.0 if (placed or have > 0) else 0.35))
	# 名字 + 数（fix 轮：「144/8」像进度条。放了 = 大字写要扣多少「−16」+ 小字「余 128」、右边大大的 ×N；没放 = 大字写有多少 + 小字「每抽 8」）
	var f := UiStyle.kai()
	var bf := UiStyle.brush()
	var ink := Color(0.02, 0.02, 0.03, 0.9)
	b.draw_string(f, Vector2(122, 38), Defs.mat_name(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(UI.TEXT_DIM, 0.95))
	var per := int(Defs.DRAW_COST.get(k, 1)) if k != Defs.BOOST_MAT else 1
	var y := 90.0
	var fs := 40
	var big_s := ("−%d" % need) if placed else str(have)
	var short := (have < need) if placed else (have < per)
	var hc := Color(1.0, 0.5, 0.42) if short else (mc.lerp(Color.WHITE, 0.55) if placed else Color(1, 0.98, 0.94))
	b.draw_string_outline(f, Vector2(122, y), big_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, ink)
	b.draw_string(f, Vector2(122, y), big_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hc)
	var hw := f.get_string_size(big_s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ns := ("余 %d" % maxi(have - need, 0)) if placed else ("每抽 %d" % per)
	b.draw_string_outline(f, Vector2(134 + hw, y - 3.0), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 4, ink)
	b.draw_string(f, Vector2(134 + hw, y - 3.0), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 0.96, 0.9, 0.85) if placed else Color(UI.TEXT_DIM, 0.9))
	# 右边：放了几抽 / 加持（大字）
	if placed:
		var tag := "×%d" % (_n if k != Defs.BOOST_MAT else _boost)
		var tfs := 40
		var tw := bf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x
		var tp := Vector2(r.size.x - 18.0 - tw, 48.0)
		b.draw_string_outline(bf, tp, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, 5, ink)
		b.draw_string(bf, tp, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, mc.lerp(Color.WHITE, 0.5))


func _draw_go_glow() -> void:
	if _n <= 0 or _state != "idle" or _locked():
		return
	var r := Rect2(Vector2(60, 60), _btn_go.size)
	var ph := fposmod(_t * 0.9, 1.0)
	var grow := 6.0 + 34.0 * ph
	var a := (1.0 - ph) * 0.55
	_go_glow.draw_style_box(UI.box(Color(0, 0, 0, 0), 22.0 + grow * 0.5, 0.0, Color(0, 0, 0, 0), Color(1.0, 0.55, 0.4, a), 4), r.grow(grow))
	if _glow_tex != null:
		var gp := 0.3 + 0.12 * sin(_t * 4.2)
		_go_glow.draw_texture_rect(_glow_tex, r.grow(46.0), false, Color(1.0, 0.4, 0.28, gp))


# ====================================================================
# 概率公示
# ====================================================================

func _open_odds() -> void:
	if is_instance_valid(_pop):
		_pop.queue_free()
	_pop = Control.new()
	_pop.mouse_filter = Control.MOUSE_FILTER_STOP
	_pop.size = _us
	add_child(_pop)
	var dimr := ColorRect.new()
	dimr.color = Color(0.02, 0.02, 0.025, 0.62)
	dimr.size = _us
	dimr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(dimr)
	var panel := PanelContainer.new()
	var sb := UI.box(Color(0.09, 0.085, 0.11, 0.98), 24.0, 8.0, Color(0, 0, 0, 0.6), Color(UI.GOLD, 0.5), 2).duplicate() as StyleBoxFlat
	sb.set_content_margin_all(30.0)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var ttl := UI.outlined(UI.label("概率公示", 34, UI.GOLD, true), 6)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ttl)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 46)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grid)
	var now: Array = Store.odds_now(_boost > 0)
	var eff: Array = Store.effective_odds()["p"]
	for h: String in ["", "本抽", "长期"]:
		var hl := UI.label(h, 22, UI.TEXT_DIM)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(hl)
	for t in range(4, -1, -1):
		var tc := Defs.tier_col(t)
		var chip := PanelContainer.new()
		var cs := UI.box(Color(tc.darkened(0.45), 0.95), 10.0, 0.0, Color(0, 0, 0, 0), tc.lightened(0.2), 2).duplicate() as StyleBoxFlat
		cs.content_margin_left = 16.0
		cs.content_margin_right = 16.0
		chip.add_theme_stylebox_override("panel", cs)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(UI.label("%s · %d 枚" % [Defs.tier_name(t), Defs.ids_by_tier(t).size()], 24, Color(1, 0.98, 0.92), true))
		grid.add_child(chip)
		var a := UI.outlined(UI.label(_pct(float(now[t])), 30, tc.lerp(Color.WHITE, 0.45)), 5)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(a)
		var b := UI.label(_pct(float(eff[t])), 26, UI.TEXT_DIM)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(b)
	var p := Store.pity()
	var lines: Array = []
	if bool(p["first"]):
		lines.append("首次启灵必出天阶以上")
	lines.append("天阶保底：%d 抽内必出天阶以上" % Defs.PITY_HI)
	lines.append("神阶保底：%d 抽必出，第 %d 抽起每抽 +%d%%" % [Defs.PITY_TOP, Defs.SOFT_TOP, int(Defs.SOFT_STEP)])
	lines.append("十连必出玄阶以上 · 古魂加持：这一抽不出凡阶")
	var ru := Store.rate_up_id()
	if ru != "":
		var ru_p := Defs.RATE_UP + (1.0 - Defs.RATE_UP) / float(maxi(Defs.ids_by_tier(4).size(), 1))
		lines.append("神阶定向：抽中神阶时约 %d%% 是你的本命神阶「%s」" %[int(roundf(ru_p * 100.0)), Defs.name_of(ru)])
		lines.append("其余同品阶内各传承概率相同")
	else:
		lines.append("同品阶内各传承概率相同")
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 10)
	v.add_child(sep)
	for s: String in lines:
		v.add_child(UI.label(s, 22, Color(UI.TEXT, 0.86)))
	var tip := UI.label("点任意处关闭", 21, Color(UI.TEXT_DIM, 0.6))
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)
	panel.size = panel.get_combined_minimum_size()
	panel.position = ((_us - panel.size) * 0.5).floor()
	MetaKit.fade_in(dimr, 0.0, 0.12)
	MetaKit.pop(panel, 0.86)
	MetaKit.fade_in(panel, 0.0, 0.12)
	var pp := _pop
	_pop.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			_click()
			pp.queue_free())


func _pct(v: float) -> String:
	if v <= 0.0:
		return "—"
	if v >= 10.0:
		return "%.1f%%" % v
	return "%.2f%%" % v


# ====================================================================
# 启灵
# ====================================================================

## 启灵（n = -1：照放好的；没放就自动放一抽）。结果先由 InheritStore.draw 定好，再演。fast = 再来一次：不再蓄力
func go(n := -1, b := -1, fast := false) -> void:
	if _state != "idle":
		return
	if _locked():
		shell.warn(Store.LOCK_DRAW)
		return
	if n < 0:
		n = _n
		b = _boost
	if n <= 0:
		if Store.draw_max() <= 0:
			_click()
			_warn_short()
			return
		n = 1
		b = 0
		_set_placed(1, 0, true)
		_pre = 0.5
	b = clampi(b, 0, n)
	for k: String in KEYS:
		_snap[k] = Store.mat(k)
	var res: Array
	if Store.is_remote():
		# 服务端确认扣料和逐抽保底前，不开演出、不产生本地随机结果。
		var reply: Dictionary = await shell.request_inherit({"op": "draw", "n": n, "boost": b})
		if not is_inside_tree() or not reply.get("ok", false):
			return
		res = reply.items
	else:
		res = Store.draw(n, b)
	if res.is_empty():
		_click()
		shell.warn(Store.last_err if Store.last_err != "" else "启灵失败")
		return
	_sfx("button", -4.0, 0.8)
	_state = "busy"
	_busy_t = 0.0
	_hint.text = "点击跳过"
	_rv.ff = false
	_rv.skip = false
	_rv.hurry = false
	_rv.no_flash = false
	_last = [n, b]
	_results = res
	var best := _best(res)
	if shell != null:
		shell.sel_id = str(res[best]["id"])
		if Store.last_refund > 0:
			shell.toast("古魂 ×%d 落在保底抽上用不着，已退回" % Store.last_refund, MAT_COL["guhun"])
	_run(res, fast)


func _best(res: Array) -> int:
	var best := 0
	for i in res.size():
		if int(res[i]["tier"]) > int(res[best]["tier"]):
			best = i
	return best


func _run(res: Array, fast := false) -> void:
	if _pre > 0.0:
		_catch.visible = true
		await _rv.wait(_pre)
		_pre = 0.0
	_set_phase("charge")
	await _charge_up(fast)
	if res.size() == 1:
		_set_phase("reel")
		await _reel_one(res[0])
		_set_phase("show")
		await _reveal_one(res[0])
	else:
		_set_phase("reel")
		await _reel_bank(res)
		_set_phase("flip")
		await _flip_many(res)
		# 2026-11-27 用户：「抽完卡后，我不想要右侧的再来一次查看这个ui界面了，右上角提供一个返回的按钮即可」——格子不再滑到左边，原地居中
		if not _rv.ff:
			await _rv.wait(0.25)
	_show_result(res)


## 演出换一段：这一段点了几下清零；没点过「直接看结果」的话，上一段的快进也收掉
func _set_phase(p: String) -> void:
	_phase = p
	_phase_taps = 0
	if not _rv.ff:
		_rv.hurry = false


## 壳的顶栏淡下去、页签收起来、返回钮锁上（演出时不让切页 / 关页）；on = 收回来。tabs = 页签跟不跟着（结果页上不放页签：底下是按钮）
func _bars(on: bool, tabs_too := true) -> void:
	if shell == null:
		return
	if shell.has_method("set_busy"):
		shell.call("set_busy", not on)
	var bar: Control = shell.get("_bar")
	var tabs: Control = shell.get("_tabbar") if tabs_too else null
	if bar != null:
		# 2026-11-27 用户：「抽卡的时候，顶部的资源列表等不相干的ui隐藏，沉浸感更强一点」——演出时顶栏（返回钮 + 材料 / 碎片数）整条淡没，结果页再淡回来
		# 淡没后整条 visible = false：只把 alpha 调到 0 的话它照样吃点击，顶栏的碎片数量牌正好盖在结果页右上「返回」圆钮上（部署探针发现点圆心没反应）
		if on:
			bar.visible = true
		var btw := MetaKit.tween(bar)
		btw.tween_property(bar, "modulate:a", 1.0 if on else 0.0, 0.3)
		if not on:
			btw.tween_callback(func() -> void: bar.visible = false)
	if tabs != null:
		if on:
			tabs.visible = true
		var tw := MetaKit.tween(tabs)
		tw.tween_property(tabs, "modulate:a", 1.0 if on else 0.0, 0.25)
		if not on:
			tw.tween_callback(func() -> void: tabs.visible = false)


## 合成（原「蓄力」；2026-11-27 用户：「点击合成，所有资源合成在一起，做一个炫酷的shader效果」）：
## 两栏先退场（沉浸）→ 丹炉里的材料绕着炉心转着被吸进去、越转越小越亮，炉口里一炉漩涡液光（shaders/inherit_fuse.gdshader）、炉口上方冒一柱火，
## 古魂加持 = 紫火 → 一团光从炉口升起 → 一闪炸开，转进卷轴 / 老虎机。fast（再来一次）= 很快地合；点一下 = 马上合完炸开
func _charge_up(fast := false) -> void:
	_catch.visible = true
	_flipping = false
	_charge_cut = false
	if shell != null:
		shell.refresh_top(true)
	var ac_ui: Vector2 = shell.to_ui(_root, _ac) if shell != null else _ac
	var dur := 0.5 if fast else 1.35
	_bars(false)
	# 两栏先退场：只剩丹炉
	var out := MetaKit.tween(self)
	out.set_parallel(true)
	out.tween_property(_left, "modulate:a", 0.0, 0.25)
	out.tween_property(_left, "position:x", _left.position.x - 160.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	out.tween_property(_right, "modulate:a", 0.0, 0.25)
	out.tween_property(_right, "position:x", _right.position.x + 160.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	for k: String in KEYS:
		_roll_need(k, 0.0)
	MetaKit.tween(_scene).tween_property(_scene, "badge_a", 0.0, 0.25)
	_scene.busy = true          # 窗里的待机字淡掉、视差回正
	_scene.boost = 1.0 if _boost > 0 else 0.0
	_scene.set_counts({"shougu": _n, "lingjing": _n, "guhun": _boost}, false)      # 还在往下掉的直接落定
	_sfx("dissolve_ignite", -4.0, 0.85)
	if not fast:
		_sfx("fist_charge", -8.0, 0.8)
	var tw := MetaKit.tween(self)
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void: _charge = v, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_scene, "fuse_k", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var e := 0.0
	var acc := 0.0
	var burned := false
	var mouth: Vector2 = _scene.pool_pos()
	while e < dur and not _charge_cut and not _rv.ff:
		var d: float = await _rv.frame
		e += d
		acc += d
		if acc > 0.08:
			acc = 0.0
			_rv.converge(mouth, Color(1.0, 0.8, 0.45).lerp(MAT_COL["guhun"], _scene.boost * 0.7), 2, 420.0 * _gs)
		if not burned and e > dur * 0.35:
			burned = true
			_sfx("dissolve_burn", -6.0, 0.9)
		_rv.shake(0.22 * _charge)
	if tw.is_valid():
		tw.kill()
	_scene.fuse_k = 1.0
	_charge = 1.0
	_rv.clear_converge()     # 光团要升起来了：炉口还在绕圈的吸入光点收掉（以前停在案上成一个白点，一直挂到卷轴出来）
	# 一团光从液光池升起、划一道弧飞进机器的玻璃窗 → 窗里一闪炸开
	_sfx("fuse", -3.0, 1.1)
	if not (_charge_cut or _rv.ff):
		var ot := MetaKit.tween(_scene)
		ot.tween_property(_scene, "orb_k", 1.0, 0.4 if fast else 0.62).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_sfx("reel_slow", -8.0, 1.6)
		await _rv.wait(0.4 if fast else 0.62)
	_scene.orb_k = 1.0
	var op: Vector2 = _scene.orb_pos()
	var bc := Color(1.0, 0.85, 0.5).lerp(MAT_COL["guhun"], _scene.boost * 0.6)
	_sfx("warp", -5.0, 1.1)
	if shell != null:
		shell.flash(bc, 0.14)
		shell.burst(shell.to_ui(_root, op), bc, int(40 * _rv.cap()), 900.0, "spark", 26.0)
	_rv.ring(op, bc, 60.0, 900.0, 0.6, 22.0)
	_rv.bloom(op, bc, 80.0, 620.0, 0.5)
	_rv.shake(0.6)
	_scene.consume()        # 光团钻进窗里：案上的材料、液光池、光团都收掉
	# 顶栏这时一定已经藏好（掉帧 / 再来一次合得快时补间可能还没走完：借这一闪直接收掉）
	var bar: Control = shell.get("_bar") if shell != null else null
	if bar != null:
		bar.modulate.a = 0.0
	var vt := MetaKit.tween(self)
	vt.set_parallel(true)
	vt.tween_property(_altar, "modulate:a", 0.0, 0.35)
	_charge = 0.0
	_n = 0
	_boost = 0
	for k: String in KEYS:
		_need_d[k] = 0.0


func _vis_tier() -> int:
	var x := _rng.randf() * 100.0
	var acc := 0.0
	for t in VIS_ODDS.size():
		acc += float(VIS_ODDS[t])
		if x < acc:
			return t
	return 0


func _new_reel(n_after: int, first: int) -> Array:
	var p := _rc.x + _rg
	var lead := int(ceil(_scene.win_rect().size.x * 0.5 / p)) + 2
	var total := lead + first + n_after + lead + 2
	var tiers: Array = []
	for i in total:
		tiers.append(_vis_tier())
	_reel = Reel.new()
	_reel.shell = shell
	_reel.lite = _lite
	# 2026-11-27 启灵阁：单抽卷轴在立绘里那台机器的玻璃窗里转（窗外裁掉）
	if is_instance_valid(_win_clip):
		_win_clip.queue_free()
	_win_clip = Control.new()
	_win_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_clip.clip_contents = true
	_root.add_child(_win_clip)
	_root.move_child(_win_clip, _rv.get_index())
	_place_win_clip()
	_win_clip.add_child(_reel)
	_reel.size = _win_clip.size
	_reel.position = Vector2.ZERO
	_reel.pivot_offset = _reel.size * 0.5
	_reel.crossed.connect(_on_cross)
	return [tiers, lead]


## 卷轴本地坐标 → 页坐标（卷轴缩成底下一条以后也对）
func _reel_pt(local: Vector2) -> Vector2:
	return _root.get_global_transform().affine_inverse() * _reel.get_global_transform() * local


## 玻璃窗那块裁剪框摆到立绘的窗上（略往里收一点，别盖住窗框）
func _place_win_clip() -> void:
	if not is_instance_valid(_win_clip):
		return
	var wr: Rect2 = _scene.win_rect().grow(-6.0 * _scene.scale_px())
	_win_clip.position = wr.position
	_win_clip.size = wr.size


## 卷轴格子上的记号：只剩天灵加持的紫火章（fix2）。
## 2026-11-27 用户：「我不希望卡片没翻过来的时候，就看到是什么传承了，只展示品阶，不要展示详细的内容」——
## 天 / 神阶格子不再印灵丹（原来结果格印真的那枚、陪跑的神阶一半印装配中的），卡背上只看得出品阶（颜色 / 光 / 卡背特效）。
func _reel_marks(_tiers: Array, real: Dictionary, _show_real := true) -> void:
	if not is_instance_valid(_reel):
		return
	for i: int in real.keys():
		if bool((real[i] as Dictionary).get("boosted", false)):
			_reel.boosted[i] = true


func _on_cross(_i: int, tier: int, sp: float) -> void:
	if shell == null:
		return
	# 背景那团光跟着压在中线上的那张卡换色（快的时候糊成一片，慢下来一张张跳）
	var col := Defs.tier_col(tier)
	shell.set_focus(shell.to_ui(_root, _ac), col.lerp(Color(0.6, 0.6, 0.7), 0.35 if tier < 3 else 0.0), 0.3 if tier >= 3 else 0.05, 620.0)
	if tier >= 3 and sp < 6.0:
		_rv.sparks(_reel_pt(Vector2(_reel.size.x * 0.5, _reel.size.y * 0.5)), col, 6, 260.0, 12.0)


## 单抽的卷轴：结果在第 R 张；三种收尾（直接停 / 停在前一张边上再蹭过去 / 冲过头再滚回来）。
## fix 轮：减速段 4.2 秒 → 3.2 秒、停顿都压到 0.25 秒以内（以前最后两三秒几乎停着不动）
func _reel_one(r: Dictionary) -> void:
	var t := int(r["tier"])
	var made := _new_reel(8, 34)
	var tiers: Array = made[0]
	var lead := int(made[1])
	var R := lead + 34
	tiers[R] = t
	var pat := "plain"
	var roll := _rng.randf()
	if t >= 4:
		pat = "creep" if roll < 0.5 else ("back" if roll < 0.85 else "plain")
	elif t >= 3:
		pat = "creep" if roll < 0.45 else ("back" if roll < 0.7 else "plain")
	else:
		pat = "plain" if roll < 0.55 else ("creep" if roll < 0.8 else "back")
	# 擦肩而过：高阶结果的「差一点」是张凡卡；低阶结果有时旁边就是天 / 神
	if pat == "creep":
		tiers[R - 1] = 0 if t >= 3 else (4 if _rng.randf() < 0.35 else 3)
	elif pat == "back":
		tiers[R + 1] = 0 if t >= 3 else (4 if _rng.randf() < 0.35 else 3)
	elif t < 3 and _rng.randf() < 0.4:
		tiers[R + 1 if _rng.randf() < 0.5 else R - 1] = 3 + int(_rng.randf() < 0.3)
	_reel.setup(tiers, _rc, _rg)
	_reel_marks(tiers, {R: r})
	var p: float = _reel.pitch()
	_reel.jump_to(float(lead) * p)
	_reel_r = R
	var x0 := float(lead) * p
	var segs: Array = [{"to": x0 - 0.42 * p, "dur": 0.24, "ease": "inout"}]
	var rx := float(R) * p
	var cw := _rc.x
	match pat:
		"creep":
			segs.append({"to": rx - p * 0.5 - _rng.randf_range(4.0, 12.0), "dur": 3.2, "ease": "out", "p": 2.6})
			segs.append({"hold": 0.22})
			segs.append({"to": rx - p * 0.5 + _rng.randf_range(16.0, 42.0), "dur": 0.5, "ease": "inout"})
			segs.append({"hold": 0.12})
		"back":
			segs.append({"to": rx + p * 0.5 + _rng.randf_range(8.0, 26.0), "dur": 3.1, "ease": "out", "p": 2.5})
			segs.append({"hold": 0.24})
			segs.append({"to": rx + p * 0.5 - _rng.randf_range(18.0, 46.0), "dur": 0.5, "ease": "inout"})
			segs.append({"hold": 0.1})
		_:
			segs.append({"to": rx + _rng.randf_range(-0.36, 0.36) * cw, "dur": 3.2, "ease": "out", "p": 2.5})
			segs.append({"hold": 0.2})
	segs.append({"to": rx, "dur": 0.26, "ease": "inout"})
	# 进场：从台子中心横着拉开
	_reel.scale = Vector2(0.05, 0.6)
	_reel.modulate.a = 0.0
	var tw := MetaKit.tween(_reel)
	tw.set_parallel(true)
	tw.tween_property(_reel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_reel, "modulate:a", 1.0, 0.12)
	_rv.set_dim(0.1, 0.4)          # 卷轴在立绘的窗里：背景别压太暗
	_reel.run(segs)
	if _rv.ff:
		_reel.rush(0.15)
	await _reel.done
	_reel.land(R)
	_sfx("slam", -12.0, 1.5)
	_sfx("reel_slow", -4.0, 0.8)
	var cc: Vector2 = _reel_pt(_reel.card_center(R))
	_rv.ring(cc, Defs.tier_col(t), 40.0, 240.0, 0.45, 10.0)
	if t >= 3:
		_rv.sparks(cc, Defs.tier_col(t), 24, 520.0, 18.0)
		_rv.shake(0.35 if t >= 4 else 0.2)
	if t >= 4:
		_jp_lock(cc)
	await _rv.wait(0.3)


## 卷轴上那张换成真卡：抬起来 → 小丑牌式揭晓
func _reveal_one(r: Dictionary) -> void:
	var t := int(r["tier"])
	var cc: Vector2 = _reel_pt(_reel.card_center(_reel_r))
	var card := _make_card(r, _rc.x / Card.W0)
	Fx.place(card, cc)
	_reel.plucked[_reel_r] = true
	_fade_reel()
	var pose := _one_pose()
	var to: Vector2 = pose[0]
	var s: float = pose[1]
	if t >= 4:
		card.connect("flip_mid", func() -> void: _jackpot(card, r, s), CONNECT_ONE_SHOT)
	await _rv.present(card, r, to, s)
	if t >= 3:
		_rv.rays(to, t, 0.55 if t >= 4 else 0.4, 0.95, 1.0, 0.03)
	if shell != null:
		shell.set_focus(shell.to_ui(_root, to), Defs.tier_col(t), 0.7 if t >= 3 else 0.2, 640.0)


func _fade_reel() -> void:
	if not is_instance_valid(_reel):
		return
	var rl := _reel
	var tw := MetaKit.tween(rl)
	tw.set_parallel(true)
	tw.tween_property(rl, "modulate:a", 0.0, 0.5).set_delay(0.1)
	tw.tween_property(rl, "position:y", rl.position.y + 60.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(rl.queue_free)


## 一张演出用的卡（卡面状态按这次的结果先摆好：觉醒的珠先少亮一颗，揭晓后再点亮）。
## 卡背：单抽 = 按品阶染色（CS:GO 那种，落定就知道颜色）；十连（neutral）= 原来的靛蓝卡背 + 一圈很淡的品阶光，翻之前憋劲时才染上色
## small = 十连格子里的小卡（不用 384² 的大图标；卡背照样按品阶染色、天 / 神印灵丹）
func _make_card(r: Dictionary, s: float, neutral := false, small := false) -> Control:
	var t := int(r["tier"])
	var card: Control = Card.new()
	card.size = Vector2(Card.W0, Card.H0)
	(_rv.stage).add_child(card)
	card.call("set_card", "", false)
	var rid := str(r["id"])
	card.set("hd", not neutral and not small)        # 单抽那张是大卡：天 / 神阶用 384² 的图标（十连的小卡照旧 192）
	# 2026-11-27：卡背上不再印灵丹（翻开之前只看得出品阶）；id 留空，翻的时候 flip_to(id) 才换上真身
	card.set("tier", t)
	card.call("set_back", true)
	card.set("boosted", bool(r.get("boosted", false)))      # 天灵加持：卡背 / 卡面右上角一枚紫火章
	card.set("sealed", not Defs.playable(rid))              # 未开放：翻开后画窗右下角一把淡淡的小锁（不再另盖「未启」印章）
	if neutral:
		card.set("back_tint", Color(0, 0, 0, 0))
		card.set("glow", [0.0, 0.0, 0.07, 0.15, 0.24][clampi(t, 0, 4)])
	else:
		card.set("back_tint", Color(Defs.tier_col(t), 1.0))
		card.set("glow", [0.0, 0.05, 0.18, 0.4, 0.6][clampi(t, 0, 4)])
	if (neutral or small) and _lite and t <= 2:
		card.call("set_margin", 0.12)      # 手机档：十连小卡外圈少画一点、不要影子那块（填充率）
		card.set("shadow", 0.0)
	card.set("hover_tilt", false)
	card.set("idle", false)
	card.set("show_badges", false)
	card.scale = Vector2(s, s)
	var outcome := str(r["outcome"])
	var aw0 := 0
	if outcome == "awaken":
		aw0 = int(r["aw"]) - 1
	elif outcome == "copy" or outcome == "spare":      # 2026-11-27 消耗品：觉醒满了只加份数（"copy"，原来叫 "spare"）
		aw0 = 4
	card.call("set_state", false, aw0, false, false, false)
	card.set_meta("res", r)
	card.connect("tapped", func() -> void:
		if _state == "result":
			card.call("spin")
			_sfx("card_flip", -6.0)
			if shell != null and _results.size() > 1:
				var id := str(r["id"])
				var bits: Array = [Defs.name_of(id), Defs.tier_name(t)]
				# 2026-11-27 消耗品：结果标签只有 新得 / 觉醒 n/4 / +1 份（没有「余份」了），末尾带上这一抽之后手里几份
				var oc := str(r["outcome"])
				var awl := _aw_line(r)
				if oc == "new":
					bits.append("新得")
				elif oc == "awaken":
					bits.append(("觉醒 %d/4 " % int(r["aw"])) + awl if awl != "" else "觉醒 %d/4" % int(r["aw"]))
				else:
					bits.append("+1 份")
				if bool(r.get("boosted", false)):
					bits.append("天灵加持")
				if not Defs.playable(id):
					bits.append("传承未启")
				var n_have := int(r.get("cnt", r.get("spare", 0)))
				if n_have > 0:
					bits.append("共 %d 份" % n_have)
				shell.toast(" · ".join(bits), Defs.tier_col(t).lerp(Color.WHITE, 0.45)))
	return card


## 揭晓之后：觉醒的那颗珠点亮（卡上的珠也跟着亮）
func _after_flip(card: Control, r: Dictionary) -> void:
	if str(r["outcome"]) == "awaken":
		card.call("set_state", false, int(r["aw"]), false, false, false)


## ×10：老虎机（draw_bank.gd）——十个竖卷轴就排在最后那 2 × 5 的格子上（整块居中），差不多同时起转（错开一点点）、一列接一列停下（左→右、上→下）；
## 有神阶的那列最后停：别的都停了以后它还在长长地减速、整列发金光（别的列让位压暗）、停在前一格的边上憋一下再蹭进来。
## 每列落定 = 咚一声 + 回弹 + 结果那格换成真卡（按品阶染色的卡背，天 / 神印着这枚灵丹，从窗里弹出来一点）。全落定后窗框淡掉，只剩十张卡
func _reel_bank(res: Array) -> void:
	var nres := res.size()
	var slots := _grid(nres, -1.0, true)
	var s: float = slots[0][1]
	var cw := Card.W0 * s
	var ch := Card.H0 * s
	var cell := Vector2(roundf(cw * BANK_CELL), roundf(ch * BANK_CELL))
	_bank = Bank.new()
	_bank.shell = shell
	_bank.lite = _lite
	_rv.add_child(_bank)
	_rv.move_child(_bank, _rv.dim.get_index() + 1)      # 压暗层上面、放射光 / 卡下面（神阶那列转着时背景压暗，它自己不暗）
	_bank.size = _us
	_bank.setup(_bank_wins(slots), cell, roundf(cell.y * 0.09))
	# 停的顺序：左→右、上→下；神阶的挪到最后（第二张起短一点）
	var order: Array = []
	var tops: Array = []
	for j in nres:
		if int(res[j]["tier"]) >= 4:
			tops.append(j)
		else:
			order.append(j)
	var stop_at := {}
	var t := 1.05
	var last := t
	for j: int in order:
		if int(res[j]["tier"]) == 3:
			t += 0.1                       # 天阶那列晚一拍、减速长一点
		stop_at[j] = t
		last = t
		t += 0.15
	var plan := {}
	var dec0 := last + 0.22               # 神阶：别的都落定以后才开始长减速
	for k in tops.size():
		var tk := 1.0 if k == 0 else 0.7
		var j: int = tops[k]
		plan[j] = _bank.plan(j, 0.03 * float(j), dec0 + 1.9 * tk, "top", tk)
		dec0 += 1.9 * tk + 0.34 * tk + 0.6 + 0.14 + 0.3 + 0.25
	for j: int in order:
		plan[j] = _bank.plan(j, 0.03 * float(j), float(stop_at[j]), "hi" if int(res[j]["tier"]) == 3 else "plain")
	for j in nres:
		var R: int = plan[j]
		var r: Dictionary = res[j]
		var tr := int(r["tier"])
		var tiers: Array = []
		for i in R + 4:
			tiers.append(_vis_tier())
		tiers[R] = tr
		if tr >= 4:
			tiers[R - 1] = 0                   # 憋着停在前一格边上：那一格是张凡卡（「差一点」反过来）
			tiers[R + 1] = 0 if _rng.randf() < 0.5 else 1
		elif tr < 3 and _rng.randf() < 0.22:
			tiers[R + 1] = 3 + int(_rng.randf() < 0.3)     # 擦肩而过：落定后窗顶上露出一角天 / 神
		var mk := _strip_marks(tiers, R, r)
		_bank.set_col(j, tiers, mk[0], mk[1])
	_cards.clear()
	for j in nres:
		_cards.append(null)
	_bank.landed.connect(func(j: int) -> void: _on_bank_land(j, res, tops))
	_rv.set_dim(0.42, 0.4)
	# 进场：窗从各自的格子里一格格弹出来（错开）
	_bank.modulate.a = 0.0
	MetaKit.tween(_bank).tween_property(_bank, "modulate:a", 1.0, 0.18)
	_bank.start()
	if _rv.ff:
		_bank.rush(0.25)
	if _bank.running():
		await _bank.done
	# 兜底（不会）：没落定换卡的直接摆上
	for j in nres:
		if _cards[j] == null:
			var card := _make_card(res[j], float(slots[j][1]), false, true)
			Fx.place(card, slots[j][0])
			_cards[j] = card
	# 窗框淡掉，只剩十张卡
	var bk := _bank
	var tw := MetaKit.tween(bk)
	tw.set_parallel(true)
	tw.tween_property(bk, "modulate:a", 0.0, 0.35)
	tw.tween_property(bk, "frame_a", 0.0, 0.3)
	tw.chain().tween_callback(bk.queue_free)
	_bank = null
	await _rv.wait(0.3)


## 老虎机每格的窗：比卡左右宽一点、上下高一截（窗里露出一点上一格 / 下一格）
func _bank_wins(slots: Array) -> Array:
	var s: float = slots[0][1]
	var cw := Card.W0 * s
	var ch := Card.H0 * s
	var wins: Array = []
	for j in slots.size():
		var c: Vector2 = slots[j][0]
		wins.append(Rect2(c - Vector2(cw * 0.5 + 6.0, ch * 0.5 + 18.0), Vector2(cw + 12.0, ch + 36.0)))
	return wins


## 老虎机一列卡带上的记号：只有天灵加持那格的紫火章（2026-11-27：翻开之前看不出是哪枚传承，卡带上不印灵丹）
func _strip_marks(_tiers: Array, R: int, r: Dictionary) -> Array:
	var bst := {}
	if bool(r.get("boosted", false)):
		bst[R] = true
	return [{}, bst]


## 老虎机第 j 列落定：咚一声 + 那一格换成真卡（从窗里弹出来）+ 按品阶的一点光；神阶那列快落定前别的列让位、整列发金光
func _on_bank_land(j: int, res: Array, tops: Array) -> void:
	if not is_instance_valid(_bank) or j >= res.size():
		return
	var r: Dictionary = res[j]
	var t := int(r["tier"])
	var tc := Defs.tier_col(t)
	var slots := _grid(res.size(), -1.0, true)
	var c0: Vector2 = slots[j][0]
	var s: float = slots[j][1]
	var quiet := _rv.ff
	if not quiet or j == 0:
		_sfx("slam", -15.0 + 2.5 * float(t), 1.55 - 0.1 * float(t))
		_sfx("card_flip", -12.0, 0.8 + 0.04 * float(j % 5))
	if t >= 4 and not quiet:
		_sfx("quake", -12.0, 0.9)
		_sfx("reveal_build", -10.0, 1.6)
	var card := _make_card(r, s * BANK_CELL, false, true)
	Fx.place(card, c0)
	_cards[j] = card
	_bank.pluck(j)
	var tw := Fx.scale_tw(card)
	tw.tween_property(card, "scale", Vector2(s, s), 0.32 if not quiet else 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	card.call("kick_glow", 0.6 + 0.3 * float(t))
	if not quiet:
		_rv.ring(c0, tc.lerp(Color.WHITE, 0.2), 30.0 * s, (190.0 + 50.0 * float(t)) * s, 0.42, 8.0 + 2.0 * float(t))
		_rv.shake(0.06 + 0.05 * float(t) + (0.3 if t >= 4 else 0.0))
		if t >= 3:
			_rv.sparks(c0, tc.lerp(Color.WHITE, 0.3), int((10 + 10 * (t - 3)) * _rv.cap()) + 4, 380.0 + 200.0 * float(t - 3), 14.0)
		if t >= 4:
			_jp_lock(c0)
			_rv.ring(c0, Color(1.0, 0.5, 0.15), 40.0, 520.0, 0.6, 14.0, 0.08)
			_rv.dust(c0, Color(1.0, 0.84, 0.45), 40 if not _lite else 18, 260.0)
			if shell != null:
				shell.set_focus(shell.to_ui(_root, c0), tc, 0.5, 620.0)
	# 神阶：轮到它了（不是神阶的都停了、前面的神阶也落定了）→ 整列发金光、别的让位、背景压暗；它落定 → 收回来
	for k in tops.size():
		var tj: int = tops[k]
		if tj == j:
			_rv.set_dim(0.42, 0.4)
			for o: Variant in _cards:
				if is_instance_valid(o):
					MetaKit.tween(o as Control).tween_property(o as Control, "modulate", Color.WHITE, 0.3)
	var nxt := -1
	var all_lo := true
	for jj in res.size():
		if int(res[jj]["tier"]) < 4 and not _bank.is_landed(jj):
			all_lo = false
	if all_lo:
		for tj: int in tops:
			if not _bank.is_landed(tj):
				nxt = tj
				break
	if nxt >= 0 and not quiet:
		_bank.heat(nxt, 1.0)
		_rv.set_dim(0.72, 0.6)
		_sfx("reveal_build", -8.0, 0.8)
		for o: Variant in _cards:
			if is_instance_valid(o) and int(((o as Control).get_meta("res") as Dictionary)["tier"]) < 4:      # 先落定的神阶别压暗
				# 卡背上 dim 只压一部分（卡背那支不走面上的压暗）：整张卡用 modulate 压暗
				MetaKit.tween(o as Control).tween_property(o as Control, "modulate", Color(0.42, 0.42, 0.48), 0.45)
		if shell != null:
			shell.set_focus(shell.to_ui(_root, slots[nxt][0]), Defs.tier_col(4), 0.35, 620.0)


## 神阶卷轴 / 老虎机那列落定（锁住）：一声重的「咚」+ 整页一震 + 一圈金光推开（还没翻：只知道是神阶）
func _jp_lock(p: Vector2) -> void:
	if _rv.ff:
		return
	_sfx("slam", -2.0, 0.62)
	_sfx("quake", -8.0, 0.85)
	_rv.shake(0.7)
	_rv.ring(p, Color(1.0, 0.82, 0.4), 50.0, 900.0, 0.7, 18.0)
	_rv.bloom(p, Color(1.0, 0.7, 0.3), 80.0, 520.0, 0.6)


## 神阶憋劲到头、定格那一下：心跳一声、卡微微鼓一下（下一拍就翻）
func _on_beat(card: Control) -> void:
	if _rv.ff or not is_instance_valid(card):
		return
	_sfx("reveal_build", -6.0, 0.55)
	card.set("_zoom", Vector2(1.06, 1.06))


## 神阶翻开那一下：小丑牌 × 老虎机的「中大奖」——「神品降世」砸下来 + 一笔浓墨 + 一串小牌、卡压扁拉长乱晃、卡框上火星绕着跑、
## 两道彩虹金流光扫过、背后一圈圈金光往外推（跑马灯 / 金钱雨：用户「太low了」，删了）。新得 / 化龙 / 定向的那枚再加码。big = 卡这会儿的缩放
func _jackpot(card: Control, r: Dictionary, big: float) -> void:
	if _rv.ff or not is_instance_valid(card):
		return
	_jp_n += 1
	var id := str(r["id"])
	var k := 1.0
	if str(r["outcome"]) == "new":
		k += 0.25
	if id == Defs.STARTER_ID or id == Store.rate_up_id() or id == Store.equipped():
		k += 0.3
	var pos := Fx.center_of(card)
	var ch := Card.H0 * big
	_jp.jiggle(card, minf(k, 1.4))
	_jp.run_edge(card, 2.6, 1.0 + 0.2 * (k - 1.0))
	_jp.sweep(card, 0.6, 0.18)
	_jp.sweep(card, 0.7, 1.1)
	var chips: Array = [["神阶", Color(0.86, 0.6, 0.12)]]
	match str(r["outcome"]):
		"new":
			chips.append(["新得", Color(0.78, 0.2, 0.14)])
		"awaken":
			chips.append(["觉醒 %d/4" % int(r["aw"]), Color(0.86, 0.6, 0.12)])
		_:
			chips.append(["+1 份", Color(0.3, 0.33, 0.4)])
	if id == Store.rate_up_id() and id != "":
		chips.append(["定向", Color(0.55, 0.25, 0.8)])
	var tc := Vector2(pos.x, maxf(pos.y - ch * 0.5 + 24.0, 120.0))
	_jp.slam(tc, "神品降世", chips, k)
	for i in 3:
		_rv.bloom(pos, Color(1.0, 0.72, 0.3), 120.0, 760.0 + 120.0 * float(i), 0.7, 0.42 * float(i))
	_rv.ring(pos, Color(1.0, 0.9, 0.6), 60.0, 1200.0, 0.8, 16.0, 0.05)
	var tw := MetaKit.tween(self)
	tw.tween_interval(0.1)
	tw.tween_callback(func() -> void: _sfx("awaken", -2.0, 0.9))
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void: _sfx("fuse", -6.0, 1.2))
	if k > 1.2:
		tw.tween_interval(0.25)
		tw.tween_callback(func() -> void:
			if is_instance_valid(card) and not _rv.ff:
				_jp.jiggle(card, 0.7)
				_jp.run_edge(card, 1.6, 1.3)
				_rv.ring(Fx.center_of(card), Color(1.0, 0.85, 0.5), 60.0, 700.0, 0.6, 12.0)
				_sfx("reveal_4", -8.0, 1.25))


## 单抽揭晓后卡停在哪、多大：[中心, 缩放]（下面要留大名字、觉醒珠、按钮的地方）
func _one_pose() -> Array:
	var sc := clampf((_us.y * 0.5) / Card.H0, 0.84, 1.2)
	return [Vector2(_us.x * 0.5, _us.y * 0.4), sc]


## ×N 的格子：≤ 5 张一行，多了两行（上一行多一张）；结果页整块靠左，右边一栏留给小结和按钮。bottom = 最多到哪。
## centred = 演出时的版式（2026-11-27：老虎机 / 翻牌都在正中，翻完才滑到左边）：整块居中、能放大就略大一点。
## 返回 [[中心, 缩放] …]
func _grid(n: int, bottom := -1.0, centred := false) -> Array:
	var rows := 1 if n <= 5 else 2
	var top_n := n if rows == 1 else int(ceil(float(n) / 2.0))
	var yb := bottom if bottom > 0.0 else _us.y - 30.0
	# 2026-11-27：结果页不要右栏了（右上角一个返回钮），结果页和演出用同一套居中版式——centred 留着只为老调用不用改
	centred = true
	var area := Rect2(Vector2(36.0, 100.0), Vector2(_us.x - 72.0, yb - 100.0))
	var gx := 34.0
	var gy := 74.0
	var tag_h := 52.0
	var s_h := (area.size.y - float(rows - 1) * gy - tag_h) / float(rows) / Card.H0
	var s_w := (area.size.x - float(top_n - 1) * gx) / float(top_n) / Card.W0
	var s := minf(minf(s_h, s_w), (0.78 if rows == 1 else 0.66) * (1.07 if centred else 1.0))
	var cw := Card.W0 * s
	var ch := Card.H0 * s
	var total_h := float(rows) * ch + float(rows - 1) * gy + tag_h
	var y0 := area.position.y + (area.size.y - total_h) * 0.5 + ch * 0.5
	var out: Array = []
	for i in n:
		var row := 0 if i < top_n else 1
		var cnt := top_n if row == 0 else n - top_n
		var col := i if row == 0 else i - top_n
		var w := float(cnt) * cw + float(cnt - 1) * gx
		var x := area.position.x + area.size.x * 0.5 - w * 0.5 + cw * 0.5 + float(col) * (cw + gx)
		out.append([Vector2(x, y0 + float(row) * (ch + gy)), s])
	return out


## 慢慢给卡背染上品阶色（十连翻之前憋劲那一下）
func _tint_back(card: Control, tier: int, dur: float) -> void:
	var tc := Defs.tier_col(tier)
	MetaKit.tween(card).tween_method(func(a: float) -> void:
		if is_instance_valid(card):
			card.set("back_tint", Color(tc, a)), 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## ×N：原地逐张翻（格子居中；左→右、上→下，神阶的放到最后）。凡 / 灵快、玄停一拍、天阶原地翻（多一圈紫光、不挑出来、不憋、不放大）；
## 只有神阶挑出来：放大、别的压暗、憋劲、大翻 + 金光（2026-11-27 用户：「天阶卡不需要单独的翻卡特效，我只需要神品有这个效果」）。
## 点一下 = 剩下的一起翻。只有最好的那一张爆光时闪全屏
func _flip_many(res: Array) -> void:
	_flipping = true
	var slots := _grid(res.size(), -1.0, true)
	var best := _best(res)
	var seq: Array = []
	for j in res.size():
		if int(res[j]["tier"]) < 4:
			seq.append(j)
	for j in res.size():
		if int(res[j]["tier"]) >= 4:
			seq.append(j)
	for j: int in seq:
		var card: Control = _cards[j]
		var r: Dictionary = res[j]
		var t := int(r["tier"])
		var s: float = slots[j][1]
		var c0: Vector2 = slots[j][0]
		if bool(_rv.skip) or _rv.ff:
			break
		_rv.no_flash = j != best
		if t >= 4:
			_picked.append(t)
			# 挑出来憋：放大、别的压暗（别的卡底下的印章也淡下去，免得压在放大的卡上）
			for o: Variant in _cards:
				if o != card:
					MetaKit.tween(o as Control).tween_property(o as Control, "dim", 0.55, 0.25)
			_tags_alpha(0.12)
			card.move_to_front()
			# 2026-11-27 用户：「抽到的神阶卡也要居中展示，然后回去」——挑出来飞到画面正中、放大（卡高约占画面六成），演完中大奖再飞回自己那格
			var big := maxf(minf(_us.y * 0.6 / Card.H0, s * 2.0), s * 1.4)
			var cpos := Vector2(_us.x * 0.5, _us.y * 0.5)
			var tw := Fx.scale_tw(card)
			tw.set_parallel(true)
			tw.tween_property(card, "scale", Vector2(big, big), 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_method(func(p: Vector2) -> void: Fx.place(card, p), c0, cpos, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "lift", -20.0, 0.3)
			_sfx("card_flip", -8.0, 0.8)
			await _rv.wait(0.42)
			await _rv.build(card, t)
			card.connect("flip_mid", func() -> void: _jackpot(card, r, big), CONNECT_ONE_SHOT)
			await _rv.flip_reveal(card, r, -1.0, 0.75, big)
			_after_flip(card, r)
			await _rv.wait(1.35)      # 让「中大奖」（大字 / 小牌 / 金钱雨）演完再收回格子
			_jp.fade_out(0.3)         # 2026-11-27：卡飞回格子时「神品降世」和小牌一起淡掉（以前还压在格子上）
			_rv.set_dim(0.42, 0.4)
			_rv.rays(cpos, t, 0.0, 0.0, 0.5)
			_rv.pillar(cpos, Defs.tier_col(t), 0.0, 0.4)
			card.set_meta("rest_s", s)
			var tb := Fx.scale_tw(card)
			tb.set_parallel(true)
			tb.tween_property(card, "scale", Vector2(s, s), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tb.tween_method(func(p: Vector2) -> void: Fx.place(card, p), cpos, c0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tb.tween_property(card, "lift", 0.0, 0.45)
			_sfx("card_flip", -10.0, 1.2)
			var tc := MetaKit.tween(self)
			tc.tween_interval(0.4)
			var jj := j
			tc.tween_callback(func() -> void: _tag_small(c0 + Vector2(0, Card.H0 * s * 0.5 + 34.0), r, s, true, jj))
			for o: Variant in _cards:
				if o != card:
					MetaKit.tween(o as Control).tween_property(o as Control, "dim", 0.0, 0.25)
			_tags_alpha(1.0)
			await _rv.wait(0.48)
		elif t == 3:
			# 天阶：原地翻——先亮一下、弹一下，翻开时一圈紫光 + 一点放射光（小号，会自己退）；没有神阶时它是最好的那张：淡淡闪一下紫
			card.call("kick_glow", 1.5)
			card.call("pop", 1.07)
			_sfx("card_flip", -9.0, 0.9)
			await _rv.wait(0.16, true)
			_rv.flip_reveal(card, r, 0.36, 0.45, s)
			_rv.ring(c0, Defs.tier_col(3).lerp(Color.WHITE, 0.25), 30.0 * s, 340.0 * s, 0.5, 12.0, 0.18)
			if j == best and shell != null and not _rv.ff:
				shell.flash(Defs.tier_col(3), 0.14)
			await _rv.wait(0.22, true)
			_after_flip(card, r)
			_tag_small(c0 + Vector2(0, Card.H0 * s * 0.5 + 34.0), r, s, true, j)
			_rv.pillar(c0, Defs.tier_col(3), 0.0, 0.6)
			await _rv.wait(0.14, true)
		elif t == 2:
			card.call("kick_glow", 1.0)
			await _rv.wait(0.12, true)
			_rv.flip_reveal(card, r, 0.3, 0.5, s)
			await _rv.wait(0.18, true)
			_after_flip(card, r)
			_tag_small(c0 + Vector2(0, Card.H0 * s * 0.5 + 34.0), r, s, true, j)
			await _rv.wait(0.08, true)
		else:
			_rv.flip_reveal(card, r, 0.22, 0.32, s)
			await _rv.wait(0.11, true)
			_after_flip(card, r)
			_tag_small(c0 + Vector2(0, Card.H0 * s * 0.5 + 34.0), r, s, true, j)
			await _rv.wait(0.03, true)
	_rv.no_flash = false
	# 跳过：剩下的一起翻（只出一声最高阶的）
	if bool(_rv.skip) or _rv.ff:
		var top := -1
		var k := 0
		for j in res.size():
			var card: Control = _cards[j]
			if not bool(card.call("is_back")):
				continue
			var r: Dictionary = res[j]
			top = maxi(top, int(r["tier"]))
			card.call("set_state", false, int(r["aw"]) if str(r["outcome"]) == "awaken" else (4 if str(r["outcome"]) == "copy" or str(r["outcome"]) == "spare" else 0), false, false, false)
			var cardv := card
			var rv2 := r
			var s2: float = slots[j][1]
			var c2: Vector2 = slots[j][0]
			var j2 := j
			get_tree().create_timer(0.035 * float(k), true, false, true).timeout.connect(func() -> void:
				if not is_instance_valid(cardv) or _state != "busy":
					return      # 已经到结果页（直接看结果）：_settle_cards 翻过、印章也补过了
				cardv.call("flip_to", str(rv2["id"]), 0.26, false)
				_rv.sparks(Fx.center_of(cardv), Defs.tier_col(int(rv2["tier"])), 8, 300.0, 12.0)
				if _state == "busy":
					_tag_small(c2 + Vector2(0, Card.H0 * s2 * 0.5 + 34.0), rv2, s2, false, j2))
			k += 1
		if top >= 0:
			_rv.tier_burst(Vector2(_us.x * 0.5, _us.y * 0.45), top, 0.5)
			if top >= 3:
				_fade_fx_later(0.8)
		await _rv.wait(0.035 * float(k) + 0.4)
	_flipping = false


## 放射光 / 光柱过一会儿退掉（跳过时一起翻的那一下爆光）
func _fade_fx_later(delay: float) -> void:
	var tw := MetaKit.tween(self)
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_rv) and _state != "idle":
			_rv.rays(Vector2(_us.x * 0.5, _us.y * 0.45), 0, 0.0, 0.0, 0.5)
			_rv.pillar(Vector2(_us.x * 0.5, _us.y * 0.45), Color.WHITE, 0.0, 0.5))


## 演出层上挂着的印章 / 名字一起淡出淡入
func _tags_alpha(a: float) -> void:
	for c in _rv.get_children():
		if c != _rv.dim and c != _rv.back and c != _rv.stage and c != _rv.front and c != _bank:
			MetaKit.tween(c as Control).tween_property(c as Control, "modulate:a", a, 0.2)


## 十连卡底下的印章（只有 新得 / 觉醒 n/4 / +1 份 三种；2026-11-27 消耗品：「余份」改成「+1 份」，n = 手里的份数）。
## fix2：没开放的不再并排盖「未启」——卡上画窗角一把小锁、右边小结写一行「未启 ×n」
## j = 第几张（记下来：滑到左边时印章跟着卡走）
func _tag_small(c: Vector2, r: Dictionary, s: float, sound := true, j := -1) -> void:
	var outcome := str(r["outcome"])
	var n := int(r["aw"]) if outcome == "awaken" else int(r.get("cnt", r.get("spare", 0)))
	var sc := 0.62 * s / 0.6
	var st: Control = _rv.stamp(c, outcome, n, int(r["tier"]), sc, sound)
	if j >= 0:
		while _tags.size() <= j:
			_tags.append(null)
		if is_instance_valid(_tags[j]) and _tags[j] != st:
			(_tags[j] as Control).queue_free()
		_tags[j] = st


## 觉醒的是哪一招：「神龙摆尾 → 龙卷」（传承能用、结果是觉醒、def 里有觉醒名；否则 ""）
func _aw_line(r: Dictionary) -> String:
	if str(r.get("outcome", "")) != "awaken":
		return ""
	var id := str(r["id"])
	if not Defs.playable(id):
		return ""
	var row := Defs.skill_row(id, clampi(int(r["aw"]) - 1, 0, 3))
	if not bool(row["open"]) or str(row["awake_name"]) == "":
		return ""
	return "%s → %s" % [str(row["name"]), str(row["awake_name"])]


## 单抽结果名字底下的一行小字（淡入、往上浮一点）。segs = [[字, 颜色] …]（一行里几段不同颜色，中间「·」隔开）；
## gold = 觉醒那行：毛笔字、出来时两边冒金星
func _info_line(c: Vector2, segs: Array, fs: int, delay: float, gold := false) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	for i in segs.size():
		if i > 0:
			row.add_child(UI.outlined(UI.label("·", fs, Color(UI.TEXT_DIM, 0.8)), 5))
		row.add_child(UI.outlined(UI.label(str(segs[i][0]), fs, segs[i][1], gold), 6 if gold else 5))
	_rv.add_child(row)
	row.size = row.get_combined_minimum_size()
	row.position = Vector2(c.x - row.size.x * 0.5, c.y - row.size.y * 0.5)
	row.modulate.a = 0.0
	var y0 := row.position.y
	var w := row.size.x
	var tw := MetaKit.tween(row)
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if gold and is_instance_valid(_rv):
			_rv.sparks(c + Vector2(-w * 0.5 - 18.0, 0.0), GOLD, 10, 260.0, 14.0)
			_rv.sparks(c + Vector2(w * 0.5 + 18.0, 0.0), GOLD, 10, 260.0, 14.0)
			_sfx("awaken", -14.0, 1.5))
	tw.tween_property(row, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(row, "position:y", y0, 0.35).from(y0 + 14.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 直接看结果（点了两下 / Esc）以后：卡上还没走完的补间掐掉、摆到最终的位置和大小、还是背面的翻过来
func _settle_cards(res: Array) -> void:
	if res.size() == 1:
		var card: Control = (_rv.stage).get_child(0) if (_rv.stage).get_child_count() > 0 else null
		if card == null:
			return
		var pose := _one_pose()
		Fx.kill_tw(card)
		card.set_meta("rest_s", float(pose[1]))
		Fx.place(card, pose[0])
		card.scale = Vector2(float(pose[1]), float(pose[1]))
		card.rotation = 0.0
		card.set("lift", -26.0)
		card.set("idle", true)
		card.set("hover_tilt", true)
		if bool(card.call("is_back")):
			card.call("flip_to", str(res[0]["id"]), 0.22, false)
		return
	var slots := _grid(res.size())
	for j in mini(_cards.size(), res.size()):
		var card: Control = _cards[j]
		if not is_instance_valid(card):
			continue
		Fx.kill_tw(card)
		card.set_meta("rest_s", float(slots[j][1]))
		Fx.place(card, slots[j][0])
		card.scale = Vector2(float(slots[j][1]), float(slots[j][1]))
		card.rotation = 0.0
		card.set("lift", 0.0)
		card.set("dim", 0.0)
		if bool(card.call("is_back")):
			card.call("flip_to", str(res[j]["id"]), 0.22, false)
		# 印章跟着摆到最终的位置（没有的——画面大小变了被清掉 / 跳得太快还没盖——补一枚，不出声）
		var tp: Vector2 = (slots[j][0] as Vector2) + Vector2(0, Card.H0 * float(slots[j][1]) * 0.5 + 34.0)
		var tg: Variant = _tags[j] if j < _tags.size() else null
		if is_instance_valid(tg) and not (tg as Control).is_queued_for_deletion():
			var st := tg as Control
			var otw: Variant = st.get_meta("_mtw") if st.has_meta("_mtw") else null
			if otw is Tween and (otw as Tween).is_valid():
				(otw as Tween).kill()
			st.position = tp - st.size * 0.5
		else:
			_tag_small(tp, res[j], float(slots[j][1]), false, j)
	_tags_alpha(1.0)


## 结果：大名字 + 印章（单抽）/ 格子原地居中、卡底下各一枚印章（多抽）+ 右上角一个返回钮（2026-11-27 用户：不要右栏 / 再来一次 / 查看）。quiet = 画面大小变了、重摆一遍（不出声）
func _show_result(res: Array, quiet := false) -> void:
	var was_ff := _rv.ff
	_state = "result"
	_phase = ""
	_catch.visible = false
	_rv.ff = false
	_rv.skip = false
	_rv.hurry = false
	_rv.no_flash = false
	if was_ff:
		_rv.time_k = 1.0
	if was_ff or quiet:
		_settle_cards(res)
	_hint.text = "点卡查看" if res.size() > 1 else ""
	Store.mark_seen()
	for c in _res.get_children():
		c.queue_free()
	var best := _best(res)
	_jp.fade_out(0.35)      # 结果页上「神品降世」/ 小牌别再压着卡（单抽：卡顶上；十连：格子上）
	if res.size() == 1:
		var r: Dictionary = res[0]
		var t := int(r["tier"])
		var pose := _one_pose()
		var cc: Vector2 = pose[0]
		var s: float = pose[1]
		var card_h := Card.H0 * s
		var tc := Defs.tier_col(t)
		var nm := Defs.name_of(str(r["id"]))
		_rv.title(cc + Vector2(0, card_h * 0.5 + 50.0), nm, tc.lerp(Color.WHITE, 0.45), 58)
		var outcome := str(r["outcome"])
		var n := int(r["aw"]) if outcome == "awaken" else int(r.get("cnt", r.get("spare", 0)))
		var sp := cc + Vector2(Card.W0 * s * 0.5 + 10.0, -card_h * 0.5 + 70.0)
		var sealed := not Defs.playable(str(r["id"]))
		var tw := MetaKit.tween(self)
		tw.tween_interval(0.05 if quiet else 0.35)
		tw.tween_callback(func() -> void:
			_rv.stamp(sp, outcome, n, t, 1.0, not quiet)
			var y2 := 76.0
			var why := str(r.get("pity", ""))
			if why in ["hi", "top", "first", "ten"]:
				_rv.stamp(sp + Vector2(-8.0, y2), "pity", 0, t, 0.62, false))
		# 名字底下的小字（fix2）：觉醒了哪一招（金）/ 天灵加持（紫）/ 传承未启（淡）——代替以前的「未启」印章
		var ly := cc.y + card_h * 0.5 + (152.0 if outcome == "awaken" else 106.0)
		ly = minf(ly, _us.y - _th(80.0) - 34.0 - 26.0)
		# 只排一行（名字 + 觉醒珠底下到按钮之间只够一行）：觉醒那行带上「天灵加持」；能觉醒出招名的一定是开放了的，不会再有「未启」
		var lines: Array = []
		var awl := _aw_line(r)
		var boost_seg := ["天灵加持", (MAT_COL["guhun"] as Color).lerp(Color.WHITE, 0.25)]
		if awl != "":
			var a_segs: Array = [["觉醒", GOLD], [awl, GOLD.lerp(Color.WHITE, 0.3)]]
			if bool(r.get("boosted", false)):
				a_segs.append(boost_seg)
			# 2026-11-27 复核：重复的那份觉醒了一招，也照样进了份数（化龙吃的就是份数）——这行带上「+1 份」
			a_segs.append(["+1 份", Color(0.98, 0.9, 0.72)])
			lines.append([a_segs, 32, true])
		else:
			var sub: Array = []
			if outcome == "copy" or outcome == "spare":
				# 2026-11-27 消耗品：觉醒满了只加份数 → 印章「+1 份」，这里说手里一共几份
				sub.append(["灵丹 共 %d 份" % int(r.get("cnt", r.get("spare", 0))), GOLD.lerp(Color.WHITE, 0.25)])
			if bool(r.get("boosted", false)):
				sub.append(boost_seg)
			if sealed:
				sub.append(["传承未启 · 技能参悟中", Color(UI.TEXT_DIM, 0.95)])
			if not sub.is_empty():
				lines.append([sub, 26, false])
		for li in lines.size():
			var ln: Array = lines[li]
			_info_line(Vector2(cc.x, ly + float(li) * 42.0), ln[0], int(ln[1]), (0.1 if quiet else 1.0) + 0.15 * float(li), bool(ln[2]) and not quiet)
		if outcome == "awaken":
			var card: Control = (_rv.stage).get_child(0) if (_rv.stage).get_child_count() > 0 else null
			_rv.pips(cc + Vector2(0, card_h * 0.5 + 106.0), int(r["aw"]) - 1, int(r["aw"]), t, 1.0, 0.1 if quiet else 0.75)
			if card != null:
				var tw2 := MetaKit.tween(card)
				tw2.tween_interval(0.1 if quiet else 0.75)
				tw2.tween_callback(func() -> void: _after_flip(card, r))
	else:
		# 2026-11-27 用户：右边那一栏（小结印章 / 天灵加持·未启小字 / 再来一次·查看·返回）不要了——每张卡底下的印章已经说清楚了
		# 最好的那张亮一下
		if not quiet and best < _cards.size() and is_instance_valid(_cards[best]):
			(_cards[best] as Control).call("kick_glow", 1.6)
			(_cards[best] as Control).call("pop", 1.12)
		for c: Variant in _cards:
			if is_instance_valid(c):
				(c as Control).set("idle", true)
				(c as Control).set("hover_tilt", true)
		# 「点卡查看」放到顶上正中（底下一排卡的印章贴着画面底边，别压着）
		_hint.size = Vector2(_us.x, 34)
		_hint.position = Vector2(0, 24.0)
	# 只留右上角一个返回钮（和壳左上角的返回钮同一种圆钮；手机上 88 高），最后一张揭晓完才淡进来；Esc / 返回键也一样（on_back）
	var bs := _th(76.0)
	var back := MetaKit.round_button("meta_icon_back", bs, "返回")
	back.name = "ResultBack"
	back.tooltip_text = "返回"
	back.pressed.connect(func() -> void:
		_click()
		back_to_altar())
	_res.add_child(back)
	back.position = Vector2(_us.x - UI.MARGIN - back.size.x, 6.0 if bs >= 88.0 else 14.0)
	if not quiet:
		back.modulate.a = 0.0
		MetaKit.tween(back).tween_property(back, "modulate:a", 1.0, 0.35).set_delay(0.45)
	if shell != null:
		shell.refresh_top(false)


## 画面大小变了（手机浏览器的地址栏收起 / 展开）：演出中把卷轴按新画面重摆；结果页整页重摆一遍
func _relayout_show() -> void:
	if _state == "busy" and is_instance_valid(_bank) and not _results.is_empty():
		var sl := _grid(_results.size(), -1.0, true)
		var s0: float = sl[0][1]
		_bank.size = _us
		_bank.set_wins(_bank_wins(sl), Vector2(roundf(Card.W0 * s0 * BANK_CELL), roundf(Card.H0 * s0 * BANK_CELL)), roundf(Card.H0 * s0 * BANK_CELL * 0.09))
		return
	if _state == "busy" and is_instance_valid(_reel):
		_place_win_clip()
		_reel.size = _win_clip.size
		_reel.pivot_offset = _reel.size * 0.5
		_reel.position = Vector2.ZERO
		return
	if _state != "result" or _results.is_empty():
		return
	for c in _rv.get_children():
		if c != _rv.dim and c != _rv.back and c != _rv.stage and c != _rv.front:
			c.queue_free()
	if _results.size() == 1:
		# 放射光 / 光柱 / 背景那团光也跟着卡挪到新的正中
		var pc: Vector2 = _one_pose()[0]
		_rv.set("_rays_pos", pc)
		_rv.set("_pillar_pos", pc)
		if shell != null:
			shell.set_focus(shell.to_ui(_root, pc), Defs.tier_col(int(_results[0]["tier"])), 0.7 if int(_results[0]["tier"]) >= 3 else 0.2, 640.0)
	_show_result(_results, true)


func _clear_show() -> void:
	for c in _res.get_children():
		c.queue_free()
	var stage: Control = _rv.stage
	for c in stage.get_children():
		c.queue_free()
	for c in _rv.get_children():
		if c != _rv.dim and c != _rv.back and c != stage and c != _rv.front:
			c.queue_free()
	_cards.clear()
	_tags.clear()
	_picked.clear()
	_jp.clear()
	_scene.reset()
	if is_instance_valid(_win_clip):
		_win_clip.queue_free()
	_jp_n = 0
	_panel = null
	_bank = null
	_rv.rays(_ac, 0, 0.0, 0.0, 0.25)
	_rv.pillar(_ac, Color.WHITE, 0.0, 0.25)
	_rv.set_dim(0.0, 0.25)
	_rv.time_k = 1.0
	_hint.text = "点击跳过"
	_hint.modulate.a = 0.0
	if is_instance_valid(_reel):
		_reel.queue_free()


## 回到启灵台
func back_to_altar() -> void:
	if _state != "result":
		return
	_clear_show()
	_state = "idle"
	_n = 0
	_boost = 0
	_left.modulate.a = 1.0
	_right.modulate.a = 1.0
	_top.modulate.a = 1.0
	_top.set("ext_tilt", Vector2.ZERO)
	_top.set("glow", 0.0)
	layout(_us)
	enter()
	_bars(true)
	_update()


## 再来一次：同样的抽数（材料不够就按能凑的），台子上直接放好、马上启灵（不再蓄力）
func again_draw() -> void:
	if _state != "result":
		return
	var mx := Store.draw_max()
	var n := mini(int(_last[0]), mx)
	if n <= 0:
		_warn_short()
		return
	var b := mini(int(_last[1]), mini(Store.mat(Defs.BOOST_MAT), n))
	_clear_show()
	_state = "idle"
	_left.modulate.a = 1.0
	_right.modulate.a = 1.0
	_top.modulate.a = 1.0
	layout(_us)
	_altar.modulate.a = 1.0
	_n = 0
	_boost = 0
	_set_placed(n, b, false)
	go(-1, -1, true)


func _catch_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton) or not (e as InputEventMouseButton).pressed:
		return
	tap_skip()
	_catch.accept_event()


## 演出里点一下 = 快进这一段（蓄力直接炸开 / 卷轴一口气走完 / 揭晓的憋劲马上收 / 十连剩下的一起翻）；
## 同一段里再点一下 = 直接看结果（自检也调它）
func tap_skip() -> void:
	if _state != "busy":
		return
	_phase_taps += 1
	if _phase_taps >= 2:
		_ff_all()
		return
	match _phase:
		"charge":
			_charge_cut = true
		"reel":
			if is_instance_valid(_bank) and _bank.running():
				_bank.rush(1.0)
			elif is_instance_valid(_reel) and _reel.running():
				_reel.rush()
		"show":
			_rv.hurry = true
		"flip":
			_rv.skip = true
			_rv.hurry = true
		_:
			_rv.hurry = true


## 直接看结果：后面所有的等都不等了、卷轴马上停、憋劲 / 慢动作都不要（结果页里再把卡摆好）
func skip_all() -> void:
	if _state != "busy":
		return
	_ff_all()


func _ff_all() -> void:
	_rv.ff = true
	_rv.skip = true
	_rv.hurry = true
	_charge_cut = true
	_jp.clear()
	if is_instance_valid(_reel) and _reel.running():
		_reel.rush(0.15)
	if is_instance_valid(_bank) and _bank.running():
		_bank.rush(0.25)


func busy() -> bool:
	return _state == "busy"


## 壳的 Esc / 返回键先问页：概率弹窗开着 = 关弹窗；演出中 = 直接看结果（材料已经扣了、结果已经定了，别把人踢出去、什么都没看到）
func on_back() -> bool:
	if is_instance_valid(_pop) and not _pop.is_queued_for_deletion():
		_pop.queue_free()
		_click()
		return true
	if _state == "busy":
		skip_all()
		return true
	if _state == "result":
		# 结果页 = 右上角那个返回钮：回启灵阁（藏起来的顶栏 / 页签收回来），不关整页
		_click()
		back_to_altar()
		return true
	return false

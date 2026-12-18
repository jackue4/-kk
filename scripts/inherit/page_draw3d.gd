extends Control
## 上古传承 · 启灵页（3D 星界版，2026-11-30；壳 = inherit_ui.gd，3D 舞台 = draw_stage.gd）。
## 第一轮用户：「将抽卡做成3D场景，参考图一，简约繁星加一点银河，地面是一片平静的水面……从天上掉下卡片，卡片以3d形式呈现在玩家周围……
## 根据可能出现的卡片，天空有对应的异象表现，然后卡片自旋转，随机变化形态，直到最后确定结果，10连抽就是掉落10张卡片……抽到神卡的表现形式，你要保留」。
## 第二轮（同一天，这一版）用户：「场景远处有一道光柱，我不需要不好看，然后启灵作为一个单独的抽卡页进去，独立开，然后抽卡的界面，不要这么多UI，
## 简单一点，就保留一个单抽-10连抽的抽奖按钮即可，我希望游戏的ui按钮，你参考图123的风格（暖色国风：朱砂横幅、金线、祥云），现在的卡片背面也不好看，
## 我想你风格统一，都改成这样的。然后抽卡的时候，还是没有那种随机的爽感，可以做一个勾引人的感觉，卡片好像要随到金了，但是又慢慢转回去了，反之亦然，
## 然后抽到金卡的效果强化一点表现，类似小丑牌那种手感，我不要屏幕碎裂的效果了，不好」。
## 老的 2D 版 = page_draw.gd（命令行带 --draw2d 还能开出来对照）。
##
## 版式（待机）：整页是一片星界，主角站在阵盘正中、背对镜头。界面只有：左上小标题、右上「三样材料的数 / 概率 / 关闭」、
##   底下两颗横幅按钮「启灵一次」「启灵十次」（分在主角两边，各带一行花费）。没有材料槽了：点按钮直接扣材料、开演；古魂有就自动用上（天灵加持）。
##   按钮样式 = scripts/fest_kit.gd（国风那一套）。
## 演出（结果在动画之前就由 InheritStore.draw 定好，动画只负责演）：
##   祭献（charge）：界面退场、镜头压低仰头看天；材料光团卷进主角脚下涌起来的光里，主角浮起来
##   异象（omen）：天穹上的涡旋从低阶的颜色一阶阶升上去（凡 银白 / 灵 青色极光 / 玄 蓝色极光 / 天 紫色雷云 + 打雷 / 神 金色雷云里裂开一道天门）
##   降世（reel）：卡一颗颗流星似的从涡旋里砸下来，落在主角前方的弧上，悬在水面上自转、换形态
##   定（flip）：一张张「收速」——两面都换成卡背、每转半圈露出一阶的颜色（咔哒一声，品阶越高声越高），越转越慢，停在真品阶上，再翻到正面揭晓。
##       吊胃口（_make_plans 定哪张加什么戏；结果早就定了，这只是演法）：
##         miss       没随到的：停过了头，另一面的金色（或紫）露出来一大截、天色跟着变金，悬一下——又慢慢转回去了
##         flip       随到了的：先停在一面低阶的上，看着像完了，歇半秒又一点点蹭起来、很慢地蹭过侧面（金光从缝里透出来）、猛地翻过去
##         miss_flip  随到了的：金色先露一截又转回去（以为没了），歇一下到底还是翻过去了
##       天阶：停住后憋一下（抖、光往里吸）→ 天上一道雷劈到卡上 → 翻。
##       神阶（放到最后）：别的压暗、镜头推到它面前；一下下越来越快的心跳——每一下卡猛地弹一下（小丑牌记分那样一声比一声高）、推开一圈空间波动、
##           天门越裂越大 → 屏住、卡往下一蹲 → 翻开那一下：画面以卡为心一鼓、三圈空间波动、镜头猛推、金粉往上喷、慢动作（不碎屏了），
##           原来的「中大奖」照旧（「神品降世」砸下来 + 一串小牌一张张弹出来、卡跟着一下下弹）→ 镜头拉回去。
##   结果：单抽 = 越过主角的肩看那张卡，底下大名字 + 印章 + 觉醒珠；多抽 = 卡排成一道弧，每张底下一枚印章。
##       点卡 = 转一圈 + 一行说明；按着卡拖 = 卡跟着手指歪（松手弹回去，卡面的彩虹箔跟着走）。两颗启灵按钮还在（直接再来）；右上角 = 返回待机。
##   跳过：演出里点一下 = 快进这一段，同一段再点一下 = 直接看结果；Esc / 返回键在演出里也当「直接看结果」。
## 页约定：var shell / var arg / layout(us) / enter() / refresh() / goto(id)。自检开关见 _tasks/inherit/ui_test.gd（--inherit-ui-test=draw1 / draw10 …）。
## 这个文件最早是 _tasks/draw3d/assemble_page.py 拼出来的；第二轮起直接改它（改动经 _tasks/draw3d/splice.py + patch_page_r2.txt）。
## 故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Card := preload("res://scripts/inherit/inherit_card.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Fx := preload("res://scripts/inherit/reveal_fx.gd")
const Jackpot := preload("res://scripts/inherit/jackpot_fx.gd")
const Stage := preload("res://scripts/inherit/draw_stage.gd")
const Fest := preload("res://scripts/fest_kit.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")

const KEYS := ["shougu", "lingjing", "guhun"]
const MAT_COL := {"shougu": Color(1.0, 0.86, 0.6), "lingjing": Color(0.42, 0.95, 1.0), "guhun": Color(0.8, 0.52, 1.0)}
const GOLD := Color(1.0, 0.8, 0.38)
const GOD := Color(1.0, 0.8, 0.32)
const FLIP := [0.3, 0.32, 0.36, 0.45, 0.62]       # 各品阶翻面多久
const HOLD := [0.12, 0.12, 0.16, 0.0, 0.0]        # 低阶卡背朝人停多久再翻（天 / 神另有憋劲）
const BTN := Vector2(330.0, 96.0)


## 3D 卡在页上的替身（一块看不见的控件，跟着卡在画面上的框走）：原来给 2D 卡用的「中大奖」（卡框火星 / 流光 / 压扁乱晃）照旧认它，
## 它被压扁 / 晃了多少再传回 3D 卡
class Proxy extends Control:
	var _zoom := Vector2.ONE
	var _zv := Vector2.ZERO
	var ext_tilt := Vector2.ZERO

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		dt = minf(dt, 0.05)
		_zv += ((Vector2.ONE - _zoom) * 260.0 - _zv * 16.0) * dt
		_zoom += _zv * dt


var shell
var arg := ""
var force_tease := ""              # 自检：指定这一次加哪种戏（"none" = 都不加；"miss" / "flip" / "miss_flip"）

var _us := Vector2(1600, 900)
var _cr := Rect2(0, 0, 1600, 900)
var _t := 0.0
var _n := 0                        # 这一次抽几张
var _boost := 0                    # 这一次用了几个古魂（有就自动用上）
var _state := "idle"               # idle / busy / result
var _charge := 0.0
var _lite := false
var _results: Array = []
var _cards: Array = []             # 这一次的卡是第几张（0..n−1；自检数张数用）
var _flipping := false
var _rng := RandomNumberGenerator.new()
var _phase := ""                   # 演出里的哪一段：charge / omen / reel（降世 + 变形态）/ flip（定）
var _phase_taps := 0               # 这一段点了几下（一下 = 快进这一段，两下 = 直接看结果）
var _busy_t := 0.0
var _charge_cut := false
var _hint: Label                   # 「点击跳过」/「点卡查看」
var _manual := {}                  # 这张的「停 → 翻」由协程管（天 / 神），不走信号里的自动翻
var _done := {}                    # 这张翻完了
var _proxies := {}                 # 第几张 → Proxy（神阶）
var _slow := 1.0                   # 舞台的慢动作倍率
var _omen_shown := 0               # 天上现在亮到哪一阶
var _tick_at := 0
var _press_at := Vector2.ZERO
var _res_side := Rect2()          # 单抽结果右边那一栏（名字 / 印章 / 说明）占的框（自检：别压到卡和按钮）
var _drag_j := -1                  # 结果页：手指按着哪张卡在拖
var _max_reels := 0
var _combo := 0                    # 这一次已经揭晓了几张（揭晓的声音一张比一张高）
var _plans: Array = []             # 每张卡怎么收速（_make_plans）
var _teases: Array = []            # 这一次加了哪些戏 [[第几张, 哪种] …]（自检看）
var _tease_log: Array = []         # 加的戏走到过哪几步（自检看）
var _ui_on := true
var _ui_ready_at := 0             # 这个时刻之前底下两颗按钮不认点（防连点误触）

var _root: Control
var _scene: Stage                  # 3D 星界
var _ui: Control                   # 待机 / 结果时的界面（小标题、材料数、概率、关闭、两颗按钮）
var _title: Control
var _wallet: Control
var _btn_close: Button
var _btn_odds: Button
var _btn1: Button
var _btn10: Button
var _cost1: Control
var _cost10: Control
var _rv: Fx
var _tags: Array = []              # 多抽：每张卡底下的印章（每帧跟着卡走）
var _picked: Array = []            # 这一次挑出来憋劲的卡（品阶；自检查「只有神阶」）
var _jp: Jackpot                   # 神阶「中大奖」
var _jp_n := 0
var _res: Control
var _tap: Control                  # 结果页：点卡 / 拖卡
var _catch: Control
var _pop: Control
var _loading: Control              # 星界还没搭完时盖着的载入页（load_veil.gd）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	_lite = (shell != null and (bool(shell.lite) or bool(shell.touch))) or RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_build()
	# 放射光的着色器先画一下（网页上第一次用到才现编，别卡在揭晓那一下）
	_rv.rays(Vector2(8, 8), 0, 0.01, 0.1, 0.05)
	get_tree().create_timer(0.6, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(_rv) and _state == "idle":
			_rv.rays(Vector2(8, 8), 0, 0.0, 0.0, 0.1))


func _exit_tree() -> void:
	Fest.release()


func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_scene = Stage.new()
	_scene.shell = shell
	_scene.lite = _lite
	_scene.hold_build = 0.7      # 2026-12-14：载入页斜条扫入的那半秒先别搭（盖严了就放行，见下面 covered）
	_root.add_child(_scene)
	_scene.landed.connect(_on_landed)
	_scene.launched.connect(_on_launched)
	_scene.ticked.connect(_on_tick)
	_scene.teased.connect(_on_teased)
	_scene.held.connect(_on_held)
	_scene.flip_mid.connect(_on_flip_mid)
	_scene.flipped.connect(_on_flipped)
	# ---- 演出层（2D 的冲击波圈 / 火星 / 印章 / 名字，叠在 3D 上面）/ 中大奖 / 点卡 / 结果层 ----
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
	_tap = Control.new()
	_tap.mouse_filter = Control.MOUSE_FILTER_STOP
	_tap.visible = false
	_tap.gui_input.connect(_tap_input)
	_root.add_child(_tap)
	_res = Control.new()
	_res.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_res)
	# ---- 界面：就这几样（国风按钮，scripts/fest_kit.gd）----
	_ui = Control.new()
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_title = Fest.tag("启灵", 30)
	_ui.add_child(_title)
	_wallet = Control.new()
	_wallet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wallet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_wallet.draw.connect(_draw_wallet)
	_ui.add_child(_wallet)
	var rd := _th(72.0)
	_btn_odds = Fest.round_btn("概率", rd, "cream")
	_btn_odds.name = "DrawOdds"
	_btn_odds.pressed.connect(func() -> void:
		_click()
		_open_odds())
	_ui.add_child(_btn_odds)
	_btn_close = Fest.round_btn("close", rd, "red")
	_btn_close.name = "DrawClose"
	_btn_close.pressed.connect(func() -> void:
		_click()
		on_back())
	_ui.add_child(_btn_close)
	_btn1 = Fest.banner("启灵一次", BTN.x, BTN.y, "cream", 34)
	_btn1.name = "DrawOne"
	_btn1.pressed.connect(func() -> void: _press_go(1))
	_ui.add_child(_btn1)
	_btn10 = Fest.banner("启灵十次", BTN.x, BTN.y, "red", 34)
	_btn10.name = "DrawTen"
	_btn10.pressed.connect(func() -> void: _press_go(Defs.TEN))
	_ui.add_child(_btn10)
	_cost1 = Control.new()
	_cost1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost1.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cost1.draw.connect(_draw_cost.bind(_cost1, 1))
	_ui.add_child(_cost1)
	_cost10 = Control.new()
	_cost10.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost10.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cost10.draw.connect(_draw_cost.bind(_cost10, Defs.TEN))
	_ui.add_child(_cost10)
	_hint = UI.outlined(UI.label("点击跳过", 24, Color(1, 0.96, 0.88)), 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	add_child(_hint)
	_catch = Control.new()
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.visible = false
	_catch.gui_input.connect(_catch_input)
	add_child(_catch)


func layout(us: Vector2) -> void:
	_us = us
	_cr = Rect2(Vector2.ZERO, us)
	_root.size = us
	_ui.size = us
	_rv.size = us
	_jp.size = us
	_res.size = us
	_tap.size = us
	_catch.size = us
	_scene.layout_stage(us, _cr)
	var m := UI.MARGIN
	var rd := _btn_close.size.x
	var top := 8.0 if rd >= 88.0 else 16.0
	_title.position = Vector2(m, top + (rd - _title.size.y) * 0.5)
	_btn_close.position = Vector2(us.x - m - rd, top)
	_btn_odds.position = Vector2(us.x - m - rd * 2.0 - 14.0, top)
	_wallet.size = Vector2(420.0, rd)
	_wallet.position = Vector2(_btn_odds.position.x - 22.0 - _wallet.size.x, top)
	# 底下：两颗按钮分在主角两边，各自底下一行花费
	var gap := clampf(us.x * 0.2, 250.0, 360.0)
	var by := us.y - 22.0 - 34.0 - BTN.y
	_btn1.position = Vector2(us.x * 0.5 - gap * 0.5 - BTN.x, by)
	_btn10.position = Vector2(us.x * 0.5 + gap * 0.5, by)
	_cost1.size = Vector2(BTN.x, 34.0)
	_cost10.size = Vector2(BTN.x, 34.0)
	_cost1.position = _btn1.position + Vector2(0.0, BTN.y + 2.0)
	_cost10.position = _btn10.position + Vector2(0.0, BTN.y + 2.0)
	_hint.size = Vector2(us.x, 34)
	_hint.position = Vector2(0, 30.0)
	_update()
	_relayout_show()


func enter() -> void:
	_state = "idle"
	Store.mark_seen()          # 看过启灵页了：红点等下次又攒了材料再亮
	_scene.modulate.a = 0.0
	if _scene.built:
		_show_ui(true, true)
		MetaKit.tween(_scene).tween_property(_scene, "modulate:a", 1.0, 0.35)
	else:
		# 星界还在一步步搭（网页 / 手机上第一次进来要现编几个着色器、读主角模型）：整屏盖一张载入页（2026-12-03 用户：「跟图鉴界面一样，有一个loading的界面，避免卡顿」，
		# scripts/load_veil.gd：星空 + 题名 + 进度线），按钮先不出；搭完了载入页淡出，星界淡进来、按钮从底下升上来
		_ui.visible = false
		_ui_on = false
		_loading = LoadVeil.make(self, "启 灵", "引 星 入 界")
		if bool(_loading.call("is_covered")):
			_scene.hold_build = 0.0      # 从主城入口进来的：载入页是入口盖的（entry_gate.gd），早就盖严了，不用再等
		_loading.connect("covered", func() -> void:
			if is_instance_valid(_scene):
				_scene.hold_build = 0.0)
		_scene.built_done.connect(func() -> void:
			if is_instance_valid(_loading):
				_loading.call("finish")
				_loading.connect("gone", func() -> void:
					if _state == "idle":
						_show_ui(true, true))
			if is_instance_valid(_scene):
				_scene.layout_stage(_us, _cr)
				MetaKit.tween(_scene).tween_property(_scene, "modulate:a", 1.0, 0.45), CONNECT_ONE_SHOT)


## 点了底下的启灵按钮。界面刚放回来的头半秒多不认：演出里连点着跳过的人，最后一下可能正好落在刚冒出来的按钮上（那就白白又抽了一次）
func _press_go(n: int) -> void:
	if Time.get_ticks_msec() < _ui_ready_at:
		return
	go(n)


## 界面（小标题 / 材料数 / 概率 / 关闭 / 两颗按钮）整个收起来 / 放回来。演出时收起来——只剩星界和卡
func _show_ui(on: bool, slide := false) -> void:
	_ui_on = on
	if on:
		_ui.visible = true
		if slide:
			_ui_ready_at = Time.get_ticks_msec() + 650
		_update()
	var tw := MetaKit.tween(_ui)
	tw.tween_property(_ui, "modulate:a", 1.0 if on else 0.0, 0.3 if on else 0.2)
	if not on:
		tw.tween_callback(func() -> void:
			if not _ui_on:
				_ui.visible = false)
	elif slide:
		_ui.modulate.a = 0.0
		for b: Control in [_btn1, _btn10, _cost1, _cost10]:
			var y := b.position.y
			b.position.y = y + 60.0
			MetaKit.tween(b).tween_property(b, "position:y", y, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 右上角三样材料的数（图标 + 数，不带底板；靠右排）
func _draw_wallet() -> void:
	var f := UiStyle.kai()
	var fs := 26
	var x := _wallet.size.x
	var cy := _wallet.size.y * 0.5
	for i in range(Defs.MATS.size() - 1, -1, -1):
		var k := str(Defs.MATS[i][0])
		var txt := str(Store.mat(k))
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		x -= tw
		var p := Vector2(x, cy + f.get_ascent(fs) * 0.5 - 3.0)
		_wallet.draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.05, 0.03, 0.06, 0.85))
		_wallet.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.96, 0.88))
		x -= 44.0
		var ic := Defs.mat_tex(k)
		if ic != null:
			_wallet.draw_texture_rect(ic, Rect2(x, cy - 21.0, 42.0, 42.0), false)
		x -= 20.0


## 按钮底下那一行：这一下要花多少（不够的那样发红）；有古魂 = 再写「古魂 ×n 加持」
func _draw_cost(c: Control, n: int) -> void:
	var f := UiStyle.kai()
	var fs := 23
	var segs: Array = []
	for k: String in Defs.DRAW_COST.keys():
		var need := int(Defs.DRAW_COST[k]) * n
		segs.append([Defs.mat_tex(k), str(need), Color(1.0, 0.48, 0.4) if Store.mat(k) < need else Color(1.0, 0.95, 0.86)])
	var b := mini(Store.mat(Defs.BOOST_MAT), n)
	if b > 0:
		segs.append([Defs.mat_tex(Defs.BOOST_MAT), "×%d 加持" % b, (MAT_COL["guhun"] as Color).lerp(Color.WHITE, 0.35)])
	var w := 0.0
	for s: Array in segs:
		w += 32.0 + f.get_string_size(str(s[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 18.0
	var x := (c.size.x - (w - 18.0)) * 0.5
	var cy := c.size.y * 0.5
	for s: Array in segs:
		if s[0] != null:
			c.draw_texture_rect(s[0], Rect2(x, cy - 15.0, 30.0, 30.0), false)
		x += 32.0
		var p := Vector2(x, cy + f.get_ascent(fs) * 0.5 - 3.0)
		c.draw_string_outline(f, p, str(s[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0.05, 0.03, 0.06, 0.85))
		c.draw_string(f, p, str(s[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, s[2])
		x += f.get_string_size(str(s[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 18.0


## 自检：现在场上有几张卡还在落 / 在变形态（十连 = 10、单抽 = 1；原来数的是卷轴）
func reel_count() -> int:
	return _max_reels


## 自检：这次挑出来憋劲的是哪几阶
func picked() -> Array:
	return _picked.duplicate()


## 自检：绕着主角转的材料光团现在有几团（key 空 = 全部）
func desk_items(key := "") -> int:
	return _scene.count_items(key)


## 自检：这一次加了哪些戏 [[第几张, 哪种] …] / 加的戏走到过哪几步
func teases() -> Array:
	return _teases.duplicate(true)


func tease_log() -> Array:
	return _tease_log.duplicate()


## 自检：界面（按钮那一层）现在多不透明
func ui_alpha() -> float:
	return _ui.modulate.a if _ui.visible else 0.0


## 自检：两颗按钮（n = 1 / 10）
func btn(n: int) -> Button:
	return _btn1 if n <= 1 else _btn10


## 自检：翻开之前有没有露出是哪枚传承——3D 版里真身是在卡背朝人的那一刻才换上去的，翻面之前正面朝外的只有随机的形态
func identity_leak() -> String:
	return ""


## 自检：第 j 张卡在结果画面里的 [中心, 缩放]（缩放 = 卡宽 ÷ 300）
func card_pose(j: int) -> Array:
	var rc: Rect2 = _scene.card_rect_final(j)
	return [rc.get_center(), rc.size.x / Card.W0]


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	# 「点击跳过」：演出过了一秒才出、淡淡地一闪一闪；结果页上换成「点卡查看」（多抽）
	var ha := 0.0
	if _state == "busy":
		_busy_t += dt
		if _busy_t > 1.0:
			ha = 0.42 + 0.18 * sin(_t * 3.0)
	elif _state == "result" and _hint.text != "点击跳过":
		ha = 0.55 + 0.15 * sin(_t * 2.4)
	_hint.modulate.a = lerpf(_hint.modulate.a, ha, 1.0 - exp(-6.0 * dt))
	# 十连够抽的时候那颗按钮一下下地呼吸
	if _state != "busy" and not _btn10.is_pressed():
		_btn10.pivot_offset = _btn10.size * 0.5
		var s := 1.0 + (0.03 * maxf(sin(_t * 3.6), 0.0) if not bool(_btn10.get_meta("off", false)) else 0.0)
		_btn10.scale = Vector2(s, s)
	if is_instance_valid(_loading):
		_loading.set("progress", float(_scene.build_step) / float(Stage.BUILD_STEPS + 1))
	# 舞台：快进 = 三倍速
	_scene.speed = _slow * (3.0 if (_state == "busy" and (_rv.hurry or _rv.ff)) else 1.0)
	if _state == "busy":
		var live := 0
		for j in _scene.card_count():
			var md: String = _scene.card_mode(j)
			if md == "fall" or md == "morph":
				live += 1
		_max_reels = maxi(_max_reels, live)
	# 印章跟着卡走；神阶的替身跟着卡的框走，压扁 / 乱晃传回 3D 卡
	for j in _tags.size():
		var tg: Variant = _tags[j]
		if is_instance_valid(tg) and _results.size() > 1 and j < _scene.card_count():
			var st := tg as Control
			st.position = _tag_pos(j) - st.size * 0.5
	for j: int in _proxies.keys():
		var px: Variant = _proxies[j]
		if not is_instance_valid(px):
			continue
		var p := px as Proxy
		var rc: Rect2 = _scene.card_rect(j)
		p.size = rc.size
		p.pivot_offset = rc.size * 0.5
		p.position = rc.position
		_scene.set_squash(j, p._zoom, p.ext_tilt, -p.rotation)


## 手机上能点的地方至少 88 高（DESIGN §七）
func _th(h: float) -> float:
	return maxf(h, 88.0) if shell != null and bool(shell.get("touch")) else h


func refresh() -> void:
	_update()


func goto(_id: String) -> void:
	pass


## 自检用
func state() -> String:
	return _state


## 自检：这一次 [抽了几张, 用了几个古魂]
func placed() -> Array:
	return [_n, _boost]


## 自检：这次演了几次神阶「中大奖」
func jackpots() -> int:
	return _jp_n


func _locked() -> bool:
	return Profile.in_raid()


func _click() -> void:
	if shell != null:
		shell.click()


func _sfx(nm: String, db := 0.0, pitch := 1.0) -> void:
	if shell != null:
		shell.sfx(nm, db, pitch)


## 材料不够抽 n 次：晃一下、说缺哪样
func _warn_short(n := 1) -> void:
	_scene.shake()
	MetaKit.pop(_cost1 if n <= 1 else _cost10, 1.12)
	if shell == null:
		return
	for k: String in Defs.DRAW_COST.keys():
		var need := int(Defs.DRAW_COST[k]) * n
		if Store.mat(k) < need:
			shell.warn("%s不足（%s要 %d，现有 %d）" % [Defs.mat_name(k), "十次" if n > 1 else "一次", need, Store.mat(k)])
			return
	shell.warn("材料不足")


## 按钮灰不灰、花费那两行、右上角的数
func _update() -> void:
	if _btn1 == null:
		return
	var locked := _locked()
	var mx := Store.draw_max()
	Fest.set_off(_btn1, locked or mx < 1)
	Fest.set_off(_btn10, locked or mx < Defs.TEN)
	Fest.set_glyph(_btn_close, "back" if _state == "result" else "close")
	_cost1.queue_redraw()
	_cost10.queue_redraw()
	_wallet.queue_redraw()


func _open_odds() -> void:
	if is_instance_valid(_pop):
		_pop.queue_free()
	_pop = Control.new()
	_pop.mouse_filter = Control.MOUSE_FILTER_STOP
	_pop.size = _us
	add_child(_pop)
	var dimr := ColorRect.new()
	dimr.color = Color(0.04, 0.02, 0.03, 0.6)
	dimr.size = _us
	dimr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(dimr)
	# 米白纸面板（国风那一套）：朱砂标题、赭墨字
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Fest.paper(20.0, 32.0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var ttl := Fest.ink_label("概率公示", 36, Fest.RED_DK)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ttl)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 46)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grid)
	var nb := mini(Store.mat(Defs.BOOST_MAT), 1) > 0
	var now: Array = Store.odds_now(nb)
	var eff: Array = Store.effective_odds()["p"]
	for h: String in ["", "本抽", "长期"]:
		var hl := Fest.ink_label(h, 22, Fest.INK_DIM)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(hl)
	for t in range(4, -1, -1):
		var tc := Defs.tier_col(t)
		var chip := PanelContainer.new()
		var cs := UI.box(Color(tc.darkened(0.42), 1.0), 10.0, 0.0, Color(0, 0, 0, 0), tc.darkened(0.6), 2).duplicate() as StyleBoxFlat
		cs.content_margin_left = 16.0
		cs.content_margin_right = 16.0
		chip.add_theme_stylebox_override("panel", cs)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(UI.label("%s · %d 枚" % [Defs.tier_name(t), Defs.ids_by_tier(t).size()], 24, Color(1, 0.98, 0.92), true))
		grid.add_child(chip)
		var a := Fest.ink_label(_pct(float(now[t])), 30, Fest.INK)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(a)
		var b := Fest.ink_label(_pct(float(eff[t])), 26, Fest.INK_DIM)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(b)
	var p := Store.pity()
	var lines: Array = []
	if bool(p["first"]):
		lines.append("首次启灵必出天阶以上")
	lines.append("天阶保底：%d 抽内必出天阶以上" % Defs.PITY_HI)
	lines.append("神阶保底：%d 抽必出，第 %d 抽起每抽 +%d%%" % [Defs.PITY_TOP, Defs.SOFT_TOP, int(Defs.SOFT_STEP)])
	lines.append("十连必出玄阶以上 · 手里有古魂会自动用上（天灵加持：那一抽不出凡阶）")
	var ru := Store.rate_up_id()
	if ru != "":
		var ru_p := Defs.RATE_UP + (1.0 - Defs.RATE_UP) / float(maxi(Defs.ids_by_tier(4).size(), 1))
		lines.append("神阶定向：抽中神阶时约 %d%% 是你的本命神阶「%s」" %[int(roundf(ru_p * 100.0)), Defs.name_of(ru)])
		lines.append("其余同品阶内各传承概率相同")
	else:
		lines.append("同品阶内各传承概率相同")
	lines.append("转牌时的「差一点」只是演法，结果在启灵那一刻就定了")
	var sep := HSeparator.new()
	var sl := StyleBoxLine.new()
	sl.color = Color(0.82, 0.62, 0.32, 0.8)
	sl.thickness = 1
	sep.add_theme_stylebox_override("separator", sl)
	sep.add_theme_constant_override("separation", 10)
	v.add_child(sep)
	for s: String in lines:
		v.add_child(Fest.ink_label(s, 22, Fest.INK))
	var tip := Fest.ink_label("点任意处关闭", 21, Color(Fest.INK_DIM, 0.75))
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


## 启灵 n 次（1 / 10）。材料直接扣、古魂有就自动用上；结果先由 InheritStore.draw 定好，再演。
## 结果页上再点 = 直接再来（祭献那一段很快）。_b 没用了（老调用方的「放几个古魂」）；fast = 祭献从简
func go(n := 1, _b := -1, fast := false) -> void:
	if _state == "busy" or not _scene.built:
		return
	if _locked():
		_click()
		_scene.shake()
		shell.warn(Store.LOCK_DRAW)
		return
	n = clampi(n, 1, Defs.TEN)
	if Store.draw_max() < n:
		_click()
		_warn_short(n)
		return
	if _state == "result":
		_clear_show()
		_state = "idle"
		fast = true
	var b := mini(Store.mat(Defs.BOOST_MAT), n)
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
	_n = n
	_boost = b - Store.last_refund
	_state = "busy"
	_busy_t = 0.0
	_hint.text = "点击跳过"
	_rv.ff = false
	_rv.skip = false
	_rv.hurry = false
	_rv.no_flash = false
	_results = res
	var best := _best(res)
	if shell != null:
		shell.sel_id = str(res[best]["id"])
	_run(res, fast)


func _best(res: Array) -> int:
	var best := 0
	for i in res.size():
		if int(res[i]["tier"]) > int(res[best]["tier"]):
			best = i
	return best


## 演出换一段：这一段点了几下清零；没点过「直接看结果」的话，上一段的快进也收掉
func _set_phase(p: String) -> void:
	_phase = p
	_phase_taps = 0
	if not _rv.ff:
		_rv.hurry = false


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
func _info_line(c: Vector2, segs: Array, fs: int, delay: float, gold := false, left := false) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	for i in segs.size():
		if i > 0:
			row.add_child(UI.outlined(UI.label("·", fs, Color(UI.TEXT_DIM, 0.8)), 5))
		row.add_child(UI.outlined(UI.label(str(segs[i][0]), fs, segs[i][1], gold), 6 if gold else 5))
	_rv.add_child(row)
	row.size = row.get_combined_minimum_size()
	if left:
		c.x += row.size.x * 0.5      # c 给的是左边的中点（单抽结果右边那一栏靠左排）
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


func _catch_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton) or not (e as InputEventMouseButton).pressed:
		return
	tap_skip()
	_catch.accept_event()


## 直接看结果：后面所有的等都不等了、卷轴马上停、憋劲 / 慢动作都不要（结果页里再把卡摆好）
func skip_all() -> void:
	if _state != "busy":
		return
	_ff_all()


func busy() -> bool:
	return _state == "busy"


## 壳的 Esc / 返回键、右上角那颗圆钮都走这儿：概率弹窗开着 = 关弹窗；演出中 = 直接看结果（材料已经扣了、结果已经定了，别把人踢出去）；
## 结果页 = 回待机；待机 = 关掉启灵页（单开的 = 回主城，从传承里进来的 = 回原来那页）
func on_back() -> bool:
	if is_instance_valid(_pop) and not _pop.is_queued_for_deletion():
		_pop.queue_free()
		_click()
		return true
	if _state == "busy":
		skip_all()
		return true
	if _state == "result":
		_click()
		back_to_altar()
		return true
	if shell != null and shell.has_method("leave_draw"):
		shell.call("leave_draw")
		return true
	return false


func _run(res: Array, fast := false) -> void:
	_catch.visible = true
	_manual.clear()
	_done.clear()
	_picked.clear()
	_cards.clear()
	for j in res.size():
		_cards.append(j)
	_max_reels = 0
	_jp_n = 0
	_slow = 1.0
	_combo = 0
	_tease_log.clear()
	_plans = _make_plans(res)
	_show_ui(false)
	_set_phase("charge")
	await _charge_up(fast)
	_set_phase("omen")
	await _omen(res, fast)
	_set_phase("reel")
	await _drop(res, fast)
	_set_phase("flip")
	await _roll(res)
	if not _rv.ff:
		await _rv.wait(0.3)
	_show_result(res)


func _rand_tier(avoid: Array) -> int:
	for _i in 12:
		var x := _rng.randf() * 100.0
		var acc := 0.0
		for t in Stage.VIS_ODDS.size():
			acc += float(Stage.VIS_ODDS[t])
			if x < acc:
				if not avoid.has(t):
					return t
				break
	for t in 5:
		if not avoid.has(t):
			return t
	return 0


## 每张卡怎么收速、要不要吊胃口。结果早就定了，这儿只定演法：
##   单抽：没出金的四成「差点出金 / 差点出紫」（miss）；出了金的六成多先装没出（flip / miss_flip）；天阶的一半有戏
##   十连：戏不能多（一场最多两三张）：出了金的一半先装没出；没出金时六成给最好的那张加一段「差点出金」
func _make_plans(res: Array) -> Array:
	var n := res.size()
	var plans: Array = []
	_teases.clear()
	var miss_j := -1
	if n > 1:
		var has_god := false
		for r: Dictionary in res:
			if int(r["tier"]) >= 4:
				has_god = true
		if _rng.randf() < (0.25 if has_god else 0.6):
			var bt := -1
			for j in n:
				var tj := int(res[j]["tier"])
				if tj < 4 and (tj > bt or (tj == bt and _rng.randf() < 0.4)):
					bt = tj
					miss_j = j
	for j in n:
		var t := int(res[j]["tier"])
		var tease := ""
		var bait := 4
		var x := _rng.randf()
		if n == 1:
			if t >= 4:
				tease = "flip" if x < 0.45 else ("miss_flip" if x < 0.65 else "")
			elif t == 3:
				tease = "flip" if x < 0.28 else ("miss" if x < 0.55 else "")
			elif x < 0.42:
				tease = "miss"
				bait = 4 if _rng.randf() < 0.72 else 3
		elif t >= 4:
			tease = "flip" if x < 0.5 else ""
		elif j == miss_j:
			tease = "miss"
		if force_tease != "":
			# 自检指定：出金 / 出紫的只能演「先装没出」，没出的只能演「差点出」
			var want := "" if force_tease == "none" else force_tease
			if want == "miss" and t >= 4:
				want = ""
			if (want == "flip" or want == "miss_flip") and t < 3:
				want = ""
			if n > 1 and want == "miss" and j != _best(res):
				want = ""
			tease = want
			bait = 4
		if bait <= t:
			bait = 4
		plans.append(_plan(t, tease, bait, n))
		if tease != "":
			_teases.append([j, tease])
	return plans


## 一张卡的收速安排（交给 draw_stage.request_lock）：停稳之前转过几面、每面什么颜色；加戏的话露多少、歇多久
func _plan(t: int, tease: String, bait: int, n: int) -> Dictionary:
	var want_back := tease == "" or tease == "miss"
	var k := 3 if n > 1 else 5
	if n > 1 and (tease != "" or t >= 3):
		k += 1
	if (k % 2 == 1) != want_back:
		k += 1
	# 先停下来的那一面：老实停 / 差点出 = 真品阶；先装没出 = 比真品阶低一两阶的
	var station := t
	if not want_back:
		station = maxi(t - 1 - int(_rng.randf() < 0.35), 0)
	var faces: Array = [station]
	# 往前倒着排前面几面：别和后一面一样；加戏的话停稳前别先露出要吊的那一阶
	var hide := -1
	if tease == "miss":
		hide = bait
	elif tease != "":
		hide = t
	while faces.size() < k:
		faces.push_front(_rand_tier([int(faces[0]), hide] if faces.size() < 3 else [int(faces[0])]))
	var quick := 0.86 if n > 1 else 1.0
	return {"faces": faces, "tease": tease, "bait": bait, "peak": _rng.randf_range(1.95, 2.4), "hang": _rng.randf_range(0.22, 0.34) * quick,
			"back": _rng.randf_range(0.95, 1.2) * quick, "rest": _rng.randf_range(0.5, 0.8) * quick, "creep": _rng.randf_range(0.95, 1.2) * quick}


## 祭献：界面退场、镜头压低仰头看天；材料光团越转越快、卷进主角脚下涌起来的光里（古魂加持 = 带紫），主角浮起来。
## fast（结果页上直接再来）= 很快；点一下 = 马上收
func _charge_up(fast := false) -> void:
	_flipping = false
	_charge_cut = false
	var dur := 0.45 if fast else 1.1
	_scene.busy = true
	_scene.boost = 1.0 if _boost > 0 else 0.0
	_scene.set_counts({"shougu": _n, "lingjing": _n, "guhun": _boost}, false)
	_scene.placed_n = _n
	_scene.cam_shot("sky", dur + 0.55)
	# 第四轮（用户：「首先镜头fov迅速拉大，镜头左右晃动，模拟那种拍美剧直播的镜头拍摄手法」）：一按下去视角猛地拉开、机位手持着晃
	_scene.live_open(40.0, 1.0)       # 三改：24 → 40（视角到 96 度上下，机位同时后退四米多）
	_scene.set_sky("ring_k", 0.7)
	_scene.set_sky("night", 1.0)          # 天色暗下来
	_sfx("dissolve_ignite", -4.0, 0.85)
	if not fast:
		_sfx("fist_charge", -8.0, 0.8)
	var tw := MetaKit.tween(self)
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void: _charge = v, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_scene, "charge_k", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_scene, "beam_k", 1.0, dur * 0.8)
	var e := 0.0
	var burned := false
	while e < dur and not _charge_cut and not _rv.ff:
		var d: float = await _rv.frame
		e += d
		if not burned and e > dur * 0.35:
			burned = true
			_sfx("dissolve_burn", -6.0, 0.9)
		_rv.shake(0.14 * _charge)
	if tw.is_valid():
		tw.kill()
	_scene.charge_k = 1.0
	_scene.beam_k = 1.0
	_charge = 0.0
	# 材料化成一道光冲上天：一圈涟漪 + 一圈空间波动
	var bc := Color(0.85, 0.9, 1.0).lerp(MAT_COL["guhun"], _scene.boost * 0.6)
	_sfx("fuse", -3.0, 1.1)
	_sfx("warp", -5.0, 1.1)
	_scene.consume()
	if not _rv.ff:
		_scene.ripple(Vector2.ZERO, 1.6)
		_scene.burst3d(Vector3(0.0, 1.4, 0.0), bc, int(30 * _rv.cap()), 6.0, 0.2, 1, 0.5, Vector3(0.0, 12.0, 0.0))
		_scene.shock_at(Vector3(0.0, 1.2, 0.0), 0.018, 0.8, 0.9)
		_rv.shake(0.45)
	MetaKit.tween(_scene).tween_property(_scene, "charge_k", 0.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 异象：天穹上的涡旋从低阶的颜色一阶阶升上去，最高升到这次最好的那一阶（天 / 神有一半的时候先留一阶，等卡背亮出真颜色再升；
## 最好的那张要演「先装没出」的话一定留——天上先亮出金色就穿帮了）
func _omen(res: Array, fast := false) -> void:
	var bj := _best(res)
	var best := int(res[bj]["tier"])
	var top := best
	var sly := bj < _plans.size() and str((_plans[bj] as Dictionary)["tease"]) in ["flip", "miss_flip"]
	if best >= 3 and (sly or _rng.randf() < 0.5):
		top = best - 1
	var start := top if fast else maxi(top - 2, 0)
	_omen_shown = start
	# 第四轮：天门开了——镜头甩过去对正它，视角先收回一半（还在找），手上晃得小一点
	_scene.cam_shot("gate", 0.6)
	_scene.live_zoom(22.0, 0.8)
	_scene.set_omen(start, 0.72)
	_scene.omen_kick(0.8)
	_sfx("reel_slow", -8.0, 0.7)
	await _rv.wait(0.3 if fast else 0.75)
	for t in range(start + 1, top + 1):
		if _rv.ff:
			break
		_omen_step(t)
		await _rv.wait(0.55)
	if not _rv.ff:
		_scene.set_omen(top, 1.0)
		await _rv.wait(0.15 if fast else 0.3)


## 异象升一阶：涡旋猛转、天色一变、从涡旋那儿推开一圈空间波动；天阶起打雷，神阶天门裂开一道缝
func _omen_step(t: int) -> void:
	_omen_shown = maxi(_omen_shown, t)
	_scene.set_omen(t, 0.82 + 0.05 * float(t))
	_scene.omen_kick(1.0 + 0.2 * float(t))
	_scene.ripple(Vector2.ZERO, 1.0)
	_scene.shock_at(_scene.omen_world(), 0.01 + 0.004 * float(t), 0.8, 0.9)
	_sfx("reveal_%d" % mini(t, 4), -9.0, 0.8)
	_sfx("quake", -16.0 + 2.5 * float(t), 0.9)
	_rv.shake(0.1 + 0.08 * float(t))
	if t >= 3:
		_scene.thunder(true)
	if t >= 4:
		_scene.set_rift(0.38)
		_scene.wash(GOD, 0.1)


## 某张卡的卡背亮出了真品阶，比天上现在亮着的还高：天跟着变（打一道雷）
func _sky_upgrade(t: int) -> void:
	if t <= _omen_shown or t < 3:
		return
	_omen_step(t)


## 降世：卡一颗颗从涡旋里砸下来，落到主角前方的弧上，悬着自转、变形态
func _drop(res: Array, fast := false) -> void:
	var n := res.size()
	_scene.begin(res)
	_scene.drift = 0.0 if n == 1 else 0.5
	_scene.beam_k = 0.3
	_sfx("fist_charge", -11.0, 1.15)
	# 第三轮：跟拍长镜头（draw_stage.cam_follow）。卡先在天门里现身、冲出来、越飞越慢落到位；镜头从仰头看天一路咬着领头那张走到结果机位
	# 第四轮（用户：「聚焦黑洞中飞出来的卡片，卡片可以稍等1秒后飞出，镜头跟随卡片飞出来的轨迹慢慢恢复……卡片可以稍微飞一点距离」）：
	# 卡先在天门里亮一秒（镜头猛推过去对焦），再冲出来走一条更长的 S 形路线；连着再来（fast）时等半秒
	var d0 := 0.1 if fast else 0.15
	var hold := 0.5 if fast else 1.0
	var gap := 0.13
	var fly := (2.5 if fast else 3.5) if n == 1 else (2.1 if fast else 2.8)      # 三改：路又远了大半，再多飞一会儿
	for j in n:
		_scene.drop(j, d0 + gap * float(j), hold + fly, hold)
	_scene.cam_follow(d0 + hold + fly + gap * float(n - 1) * 0.5 + 0.12, 0, d0 + hold)
	while not _scene.all_landed():
		if _rv.ff:
			return
		await _rv.frame
	_scene.beam_k = 0.0
	_scene.set_omen(_omen_shown, 0.6)      # 卡都下来了：天上的异象收一收，把眼睛让给卡
	# 都落定了：再转一会儿（单抽多转一下，慢下来一点再收速）
	if n == 1:
		var tw := MetaKit.tween(self)
		tw.tween_method(func(w: float) -> void: _scene.set_spin(0, w), 15.0, 12.5, 0.5)
		await _rv.wait(0.5)
	else:
		await _rv.wait(0.6)


## 卡从天门里冲出来的那一下：呼的一声（领头那张最响，后面的一张比一张高一点）
func _on_launched(j: int) -> void:
	if _rv.ff or _state != "busy":
		return
	_sfx("warp", -5.0 if j == 0 else -13.0, 0.8 + 0.035 * float(j))
	if j == 0:
		_sfx("reveal_2", -10.0, 0.7)
		_rv.shake(0.3)


func _on_landed(j: int) -> void:
	if _rv.ff or _state != "busy":
		return
	_sfx("slam", -13.0, 1.25 + 0.05 * float(j % 5))
	_rv.ring(_scene.card_center(j), Color(0.85, 0.9, 1.0, 0.45), 14.0, 96.0, 0.35, 4.0)
	_rv.shake(0.1)
	_scene.omen_kick(0.25)


## 露出了新的一面 / 换了一次形态：咔哒一声，品阶越高声越高（闪过天 / 神时迸一点火星）
func _on_tick(j: int, tier: int) -> void:
	if _rv.ff or _state != "busy":
		return
	var now := Time.get_ticks_msec()
	var winding: bool = _scene.card_mode(j) == "wind"
	if now - _tick_at >= (40 if winding else 70):
		_tick_at = now
		_sfx("reel_tick", (-10.0 if winding else -15.0) + 1.5 * float(tier), 0.86 + 0.16 * float(tier))
	if tier >= 3:
		_rv.sparks(_scene.card_center(j), Defs.tier_col(tier), 4 if not winding else 8, 220.0, 11.0)


static func _tc(t: int) -> Color:
	return GOD if t >= 4 else Defs.tier_col(t)


## 收速时加的戏走到哪一步了（draw_stage 的 teased）：声音 / 天色 / 光跟着走
func _on_teased(j: int, what: String, tier: int) -> void:
	_tease_log.append(what)
	if _rv.ff or _state != "busy":
		return
	var w: Vector3 = _scene.card_world(j)
	var c: Vector2 = _scene.card_center(j)
	var tc := _tc(tier)
	match what:
		"peek":
			# 另一面的颜色露出来了（多半是金）：天色跟着变、光往里吸、声音往上提
			_sfx("reveal_build", -6.0, 0.95 + 0.12 * float(tier))
			_sfx("reel_slow", -9.0, 1.3)
			_scene.omen_kick(0.5)
			_scene.converge3d(w, tc, 12, 4.5)
			_scene.kick(j, 1.0 + 0.22 * float(tier), 0.5, 0.0)
			_rv.shake(0.12)
			if tier >= 4:
				_scene.set_rift(0.32)
				_scene.wash(GOD, 0.07)
				_scene.thunder(false)
		"peak":
			_sfx("reel_tick", -8.0, 1.8)
			_scene.juice(j, 0.05, 0.03)
			_scene.shock_at(w, 0.006, 0.5, 0.3)
			_scene.converge3d(w, tc, 6, 4.0)
		"back":
			# 慢慢转回去：光退了、声音往下掉
			_sfx("reel_slow", -6.0, 0.6)
			if _omen_shown < 4:
				_scene.set_rift(0.0)
			_scene.wash(GOD, 0.0)
		"rest":
			_sfx("card_flip", -12.0, 0.8)
			_scene.juice(j, 0.05, 0.0)
		"creep":
			# 又动了：一下比一下紧的咔哒声，跟到它翻过去 / 停住为止
			_creep_ticks(j)
		"edge":
			# 蹭到侧面：真颜色从缝里透出来
			_sfx("reveal_build", -5.0, 1.05 + 0.12 * float(tier))
			_scene.kick(j, 1.2 + 0.25 * float(tier), 0.6, 0.0)
			_scene.converge3d(w, tc, 10, 4.0)
			_scene.omen_kick(0.6)
			_rv.shake(0.15)
			if tier >= 4:
				_scene.set_rift(0.4)
				_scene.wash(GOD, 0.08)
		"tip":
			_sfx("warp", -6.0, 1.3)
		"land":
			_sfx("slam", -5.0, 0.85 + 0.1 * float(tier))
			_scene.juice(j, 0.2, 0.09)
			_scene.shock_at(w, 0.012 + 0.004 * float(tier), 0.6, 0.5)
			_scene.ripple(Vector2(w.x, w.z), 1.2)
			_scene.burst3d(w, tc, int(18.0 * _rv.cap()) + 2, 5.0, 0.18, 1, 1.5)
			_rv.ring(c, tc, 30.0, 300.0, 0.45, 8.0)
			_rv.shake(0.4)
			_scene.cam_punch(2.5)


func _creep_ticks(j: int) -> void:
	var gap := 0.22
	var pitch := 0.75
	var wait_t := 0.0
	var guard := 0.0
	while _state == "busy" and not _rv.ff and _scene.card_mode(j) == "wind" and guard < 4.0:
		var d: float = await _rv.frame
		guard += d
		wait_t -= d
		if wait_t <= 0.0:
			wait_t = gap
			gap = maxf(gap * 0.9, 0.09)
			pitch += 0.07
			_sfx("reel_tick", -12.0, pitch)


## 定：不加戏的低阶一张接一张收速、停、翻；有戏的 / 天阶 / 神阶放后面，一张一张单独演（神阶压轴）
func _roll(res: Array) -> void:
	_flipping = true
	var n := res.size()
	var best := _best(res)
	var plain: Array = []
	var feat: Array = []
	for j in n:
		if int(res[j]["tier"]) >= 3 or str((_plans[j] as Dictionary)["tease"]) != "":
			feat.append(j)
		else:
			plain.append(j)
	feat.sort_custom(func(a: int, b: int) -> bool:
		var ta := int(res[a]["tier"])
		var tb := int(res[b]["tier"])
		return ta < tb if ta != tb else a < b)
	for j: int in plain:
		if bool(_rv.skip) or _rv.ff:
			break
		_rv.no_flash = j != best
		_scene.request_lock(j, _plans[j])
		await _rv.wait(0.16 if n > 1 else 0.02, true)
	await _wait_done(plain, 6.0)
	for j: int in feat:
		if bool(_rv.skip) or _rv.ff:
			break
		_rv.no_flash = j != best
		await _feature(j, res[j], _plans[j])
	# 等还在翻的翻完
	var guard := 0.0
	while not (bool(_rv.skip) or _rv.ff) and guard < 6.0:
		var all := true
		for j in n:
			if not bool(_done.get(j, false)):
				all = false
		if all:
			break
		var gd: float = await _rv.frame
		guard += gd
	_rv.no_flash = false
	# 点了跳过：剩下的一起定（只爆一声最高阶的）
	if (bool(_rv.skip) or guard >= 6.0) and not _rv.ff:
		var top := -1
		for j in n:
			if not bool(_done.get(j, false)):
				top = maxi(top, int(res[j]["tier"]))
		_settle(res)
		if top >= 0:
			_burst2d(Vector2(_us.x * 0.5, _us.y * 0.45), top, 0.5)
		await _rv.wait(0.5)
	_flipping = false


## 一张有戏的 / 高阶的：镜头凑过去、别的压暗一点 → 收速（连同加的戏）→ 停稳 → 按品阶揭晓 → 镜头回来
func _feature(j: int, r: Dictionary, plan: Dictionary) -> void:
	var t := int(r["tier"])
	var n := _results.size()
	var lean := str(plan["tease"]) != "" or t >= 4
	_manual[j] = t >= 3
	if lean:
		if n > 1:
			_scene.focus_on(j, 0.5)
			_tags_alpha(0.25)
		_scene.cam_shot("lean", 1.0, j)
	_scene.request_lock(j, plan)
	await _wait_mode(j, "hold", 16.0)
	if _rv.ff or bool(_rv.skip):
		return
	if t >= 4:
		await _god(j, r)
	elif t == 3:
		await _lock_hi(j, r)
	else:
		await _wait_done([j], 3.0)
	if lean and t < 4 and not _rv.ff:
		if n > 1:
			_scene.focus_on(-1, 0.0)
			_tags_alpha(1.0)
		_scene.cam_shot("result", 0.7)
		await _rv.wait(0.3, true)


func _wait_done(list: Array, max_s := 5.0) -> void:
	var guard := 0.0
	while not (bool(_rv.skip) or _rv.ff) and guard < max_s:
		var all := true
		for j: int in list:
			if not bool(_done.get(j, false)):
				all = false
		if all:
			return
		var gd: float = await _rv.frame
		guard += gd


func _wait_mode(j: int, mode: String, max_s := 5.0) -> void:
	var guard := 0.0
	while _scene.card_mode(j) != mode and guard < max_s:
		if _rv.ff:
			return
		var gd: float = await _rv.frame
		guard += gd


## 卡背朝人停稳了（真品阶的颜色）：弹一下、闷响一声；低阶的停一下自己翻；天 / 神交给各自的协程
func _on_held(j: int) -> void:
	if _state != "busy" or _rv.ff or j >= _results.size():
		return
	var t := int(_results[j]["tier"])
	_sky_upgrade(t)
	_scene.kick(j, 0.8 + 0.25 * float(t), 0.3 + 0.2 * float(t), 0.0)
	_scene.juice(j, 0.07 + 0.03 * float(t), _rng.randf_range(-0.05, 0.05))
	_sfx("slam", -17.0 + 2.5 * float(t), 1.15 + 0.1 * float(t))
	if bool(_manual.get(j, false)):
		return
	var n := _results.size()
	var tw := MetaKit.tween(self)
	tw.tween_interval(float(HOLD[t]) * (2.2 if n == 1 else 1.0) * (0.3 if _rv.hurry else 1.0))
	tw.tween_callback(func() -> void:
		if _state == "busy" and not _rv.ff and _scene.card_mode(j) == "hold":
			_sfx("card_flip", -6.0 if n == 1 else -10.0, randf_range(0.95, 1.08))
			_scene.flip(j, float(FLIP[t])))


func _on_flip_mid(j: int) -> void:
	if _state != "busy" or _rv.ff or j >= _results.size():
		return
	_reveal_fx(j)


func _on_flipped(j: int) -> void:
	if _state != "busy" or _rv.ff or j >= _results.size():
		return
	_done[j] = true
	_scene.light_pip(j)
	if _results.size() > 1 and int(_results[j]["tier"]) < 4:
		_tag(j, true)


## 翻到正面那一下：原来 2D 的按品阶爆光（冲击波圈 / 火星 / 金粉）叠在 3D 上，3D 里卡闪白、猛地弹一下、光晕猛亮、水面一圈涟漪、
## 一把光点；玄阶起从卡那儿推开一圈空间波动，天阶带一点色散。一张比一张的声音高（小丑牌记分那样）
func _reveal_fx(j: int) -> void:
	var r: Dictionary = _results[j]
	var t := int(r["tier"])
	var n := _results.size()
	var c: Vector2 = _scene.card_center(j)
	var w: Vector3 = _scene.card_world(j)
	var k := 1.0 if (n == 1 or t >= 4) else 0.5
	var tc := Defs.tier_col(t) if t < 4 else GOD
	_burst2d(c, t, k)
	_combo += 1
	_scene.kick(j, 1.5 + 0.35 * float(t), 0.9 + 0.5 * float(t), 1.0, (0.5 + 0.3 * float(t)) * (1.0 if k >= 1.0 else 0.75))
	_scene.juice(j, 0.14 + 0.04 * float(t), (0.05 + 0.02 * float(t)) * (1.0 if _combo % 2 == 0 else -1.0))
	_scene.ripple(Vector2(w.x, w.z), 0.5 + 0.3 * float(t))
	_scene.burst3d(w, tc, int(float(6 + 6 * t) * _rv.cap()) + 2, 3.5 + float(t), 0.17, 1, 2.0)
	if t >= 2:
		_scene.shock_at(w, 0.006 + 0.004 * float(t), 0.6, 0.4 + 0.12 * float(t))
	if t == 3:
		_scene.chroma(0.01)
	if t >= 4:
		_god_burst(j, r)


## 这一次第几张揭晓了：声音跟着高一点（十连翻到后面越来越脆）
func _pitch() -> float:
	return pow(2.0, float(mini(_combo, 9)) * 0.55 / 12.0)


## 按品阶爆光的 2D 那一半（照 reveal_fx.tier_burst：冲击波圈 / 火星 / 光团 / 金粉 / 震 / 声音 / 神阶的慢动作），
## 但不要那一大圈放射光和光柱——它们是给 2D 卡垫在背后的，叠在 3D 卡上面会把卡盖住；3D 里卡背后另有放射光（draw_stage.kick）
func _burst2d(pos: Vector2, tier: int, k: float) -> void:
	var tc := Defs.tier_col(tier)
	var c2: Color = Defs.TIERS[clampi(tier, 0, 4)]["col2"]
	var up: Vector2 = shell.to_ui(_rv.stage, pos) if shell != null else pos
	var big := k >= 0.99
	var cap: float = _rv.cap()
	var pk := _pitch()
	match tier:
		0:
			if shell != null:
				shell.burst(up, Color(0.92, 0.94, 1.0), int(10.0 * k * cap) + 2, 240.0, "glow", 64.0 * k)
				shell.sfx("reveal_0", -4.0 if big else -10.0, pk)
			_rv.ring(pos, Color(0.9, 0.92, 1.0, 0.5), 60.0 * k, 260.0 * k, 0.45, 10.0)
		1:
			if shell != null:
				shell.burst(up, tc, int(28.0 * k * cap) + 4, 720.0 * k, "spark", 22.0)
				shell.burst(up, c2, int(8.0 * k * cap) + 2, 240.0, "glow", 50.0 * k)
				shell.sfx("reveal_1", -3.0 if big else -9.0, pk)
			_rv.sparks(pos, tc.lerp(Color.WHITE, 0.4), int(14.0 * k), 420.0 * k, 18.0)
			_rv.ring(pos, tc, 70.0 * k, 360.0 * k, 0.5, 12.0)
			_rv.shake(0.15 * k)
		2:
			if shell != null:
				shell.burst(up, tc.lerp(Color.WHITE, 0.35), int(40.0 * k * cap) + 4, 900.0 * k, "spark", 24.0)
				shell.burst(up, c2, int(10.0 * k * cap) + 2, 300.0, "glow", 56.0 * k)
				shell.sfx("reveal_2", -2.0 if big else -8.0, pk)
			_rv.ring(pos, c2, 80.0 * k, 480.0 * k, 0.55, 16.0)
			_rv.shake(0.3 * k)
		3:
			if shell != null:
				if big and not _rv.no_flash:
					shell.flash(tc, 0.16)
				shell.burst(up, tc.lerp(Color.WHITE, 0.3), int(60.0 * k * cap) + 6, 1100.0 * k, "spark", 26.0)
				shell.burst(up, c2, int(16.0 * k * cap) + 2, 360.0, "glow", 64.0 * k)
				shell.sfx("reveal_3", -1.0 if big else -6.0, pk)
			_rv.ring(pos, tc, 90.0 * k, 620.0 * k, 0.6, 20.0)
			_rv.ring(pos, c2, 60.0 * k, 420.0 * k, 0.5, 10.0, 0.1)
			_rv.shake(0.75 * k)
		_:
			var gold := Color(1.0, 0.8, 0.3)
			if shell != null:
				if not _rv.no_flash:
					shell.flash(Color(1.0, 0.85, 0.5), 0.2)
				shell.burst(up, gold.lerp(Color.WHITE, 0.3), int(80.0 * k * cap) + 8, 1300.0 * k, "spark", 30.0)
				shell.burst(up, Color(1.0, 0.5, 0.15), int(24.0 * k * cap) + 4, 420.0, "glow", 72.0 * k)
				shell.sfx("reveal_4", 0.0)
				shell.sfx("quake", -10.0, 0.8)
			_rv.ring(pos, gold, 100.0 * k, 760.0 * k, 0.7, 24.0)
			_rv.ring(pos, Color(1.0, 0.45, 0.15), 70.0 * k, 520.0 * k, 0.6, 12.0, 0.12)
			_rv.dust(pos, Color(1.0, 0.84, 0.45), 70, 360.0 * k)
			_rv.shake(1.15 * k)
			if not _rv.ff:
				# 慢动作：2D 这些特效（金粉 / 冲击波）先慢下来，再慢慢回到正常
				_rv.time_k = 0.22
				MetaKit.tween(_rv).tween_property(_rv, "time_k", 1.0, 1.1 if not _rv.hurry else 0.5).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## 天阶（已经停稳、紫的卡背朝人）：憋一下——抖、光往里吸 → 天上一道雷劈到卡上 → 翻
func _lock_hi(j: int, _r: Dictionary) -> void:
	var n := _results.size()
	var w: Vector3 = _scene.card_world(j)
	var tc := Defs.tier_col(3)
	_sfx("reveal_build", -4.0, 1.4)
	var dur := 0.9 if n == 1 else 0.65
	var e := 0.0
	var acc := 0.0
	while e < dur and not (_rv.hurry or _rv.ff or bool(_rv.skip)):
		var d: float = await _rv.frame
		e += d
		_scene.set_shake(j, e / dur)
		acc += d
		if acc > 0.07:
			acc = 0.0
			_scene.converge3d(w, tc, 2, 4.0)
	if _rv.ff or bool(_rv.skip):
		return
	_scene.set_shake(j, 0.0)
	_scene.bolt_to(j, tc.lerp(Color.WHITE, 0.3))
	_scene.thunder(false)
	_sfx("quake", -8.0, 1.2)
	_sfx("card_flip", -6.0, 0.9)
	_rv.shake(0.35)
	_scene.juice(j, 0.16, 0.06)
	_scene.flip(j, float(FLIP[3]))
	await _wait_mode(j, "rest")
	await _rv.wait(0.2, true)


## 神阶（已经停稳、金的卡背朝人；一张一整套）：别的都压暗、镜头推到它面前 → 一下下越来越快的心跳：每一下卡猛地弹一下
## （小丑牌记分那样一声比一声高）、推开一圈空间波动、金光往里吸、天门越裂越大、水面被照成金的
## → 屏住、卡往下一蹲 → 翻开（_god_burst）→ 「中大奖」→ 镜头拉回去
func _god(j: int, r: Dictionary) -> void:
	_picked.append(4)
	var w: Vector3 = _scene.card_world(j)
	_scene.focus_on(j, 1.0)
	_scene.cam_shot("god", 1.0, j)
	_tags_alpha(0.12)
	_sfx("reveal_build", -2.0, 1.0)
	var beats := 9
	var i := 0
	var acc := 0.0
	var wait_t := 0.25
	while i < beats and not (_rv.hurry or _rv.ff):
		var d: float = await _rv.frame
		wait_t -= d
		acc += d
		var u := float(i) / float(beats - 1)
		_scene.set_shake(j, 0.2 + 0.8 * u)
		_scene.set_rift(lerpf(0.4, 1.0, u))
		if acc > 0.05:
			acc = 0.0
			_scene.converge3d(w, GOD, 2, 5.0)
		if wait_t <= 0.0:
			wait_t = lerpf(0.4, 0.1, pow(u, 0.7))
			_scene.juice(j, 0.07 + 0.1 * u, (0.04 + 0.06 * u) * (1.0 if i % 2 == 0 else -1.0))
			_scene.shock_at(w, 0.006 + 0.012 * u, 0.5, 0.3 + 0.3 * u)
			_scene.kick(j, 1.0 + 0.9 * u, 0.5 + 0.8 * u, 0.0)
			_scene.ripple(Vector2(w.x, w.z), 0.5 + 0.6 * u)
			_scene.cam_punch(0.6 + 1.8 * u)
			_sfx("reel_tick", -7.0 + 3.0 * u, pow(2.0, float(i) * 1.5 / 12.0))
			_sfx("reveal_build", -13.0 + 5.0 * u, 0.6 + 0.35 * u)
			_rv.shake(0.1 + 0.22 * u)
			i += 1
	if _rv.ff:
		return
	# 屏住：一切停一下，卡往下一蹲
	_scene.set_shake(j, 0.0)
	_scene.set_squash(j, Vector2(1.14, 0.84), Vector2.ZERO, 0.0)
	_slow = 0.1
	_sfx("reveal_build", -6.0, 0.55)
	await _rv.wait(0.3)
	_slow = 1.0
	_scene.set_squash(j, Vector2.ONE, Vector2.ZERO, 0.0)
	_sfx("card_flip", -4.0, 0.8)
	_scene.juice(j, 0.24, 0.0)
	_scene.flip(j, float(FLIP[4]))
	await _wait_mode(j, "rest")
	if _rv.ff:
		return
	await _rv.wait(1.7)
	_jp.fade_out(0.3)
	_scene.focus_on(-1, 0.0)
	_scene.cam_shot("result", 0.9)
	_scene.set_rift(0.3)
	_scene.wash(GOD, 0.0)
	_tags_alpha(1.0)
	if _results.size() > 1:
		_tag(j, true)
	if not _rv.ff:
		await _rv.wait(0.6)


## 神阶翻到正面那一下的 3D 部分。第二轮：不碎屏了（用户：「我不要屏幕碎裂的效果了」）——换成画面以卡为心猛地一鼓、
## 三圈一圈比一圈大的空间波动、镜头猛推一下、金粉往上喷、色散、天门大开、慢动作；再接原来的「中大奖」
func _god_burst(j: int, r: Dictionary) -> void:
	var w: Vector3 = _scene.card_world(j)
	_scene.bulge_at(w, 0.16)
	_scene.shock_at(w, 0.05, 1.0, 1.3)
	_scene.shock_at(w, 0.03, 0.75, 0.85)
	var tw0 := MetaKit.tween(self)
	tw0.tween_interval(0.2)
	tw0.tween_callback(func() -> void:
		if _state == "busy" and not _rv.ff:
			_scene.shock_at(w, 0.034, 0.95, 1.6))
	_scene.chroma(0.02)
	_scene.cam_punch(5.0)
	_scene.thunder(false)
	_scene.set_rift(1.0)
	_scene.wash(GOD, 0.14)
	_scene.burst3d(w, GOD, int(60 * _rv.cap()), 10.0, 0.24, 1, 1.2)
	_scene.burst3d(w + Vector3(0.0, -0.7, 0.0), Color(1.0, 0.6, 0.22), int(26 * _rv.cap()), 5.0, 0.2, 0, 7.0, Vector3(0.0, 8.0, 0.0))
	_scene.kick(j, 2.6, 3.0, 1.0, 2.4)
	_scene.juice(j, 0.34, 0.12)
	_scene.ripple(Vector2(w.x, w.z), 2.2)
	if not _rv.hurry:
		_slow = 0.3
		MetaKit.tween(self).tween_property(self, "_slow", 1.0, 0.9).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_jackpot(j, r)


## 神阶「中大奖」（原来 2D 的那一套，照旧）：「神品降世」砸下来 + 一笔浓墨 + 一串小牌、卡压扁拉长乱晃、卡框上火星绕着跑、两道彩虹金流光扫过、
## 背后一圈圈金光往外推。新得 / 化龙 / 定向的那枚再加码。卡是 3D 的：这些认的是它在页上的替身。
## 第二轮：小牌一张张弹出来时卡跟着一下下弹（小丑牌记分的手感）
func _jackpot(j: int, r: Dictionary) -> void:
	if _rv.ff:
		return
	_jp_n += 1
	var id := str(r["id"])
	var k := 1.0
	if str(r["outcome"]) == "new":
		k += 0.25
	if id == Defs.STARTER_ID or id == Store.rate_up_id() or id == Store.equipped():
		k += 0.3
	var px := _proxy(j)
	var rc: Rect2 = _scene.card_rect(j)
	var pos := rc.get_center()
	_jp.jiggle(px, minf(k, 1.4))
	_jp.run_edge(px, 2.6, 1.0 + 0.2 * (k - 1.0))
	_jp.sweep(px, 0.6, 0.18)
	_jp.sweep(px, 0.7, 1.1)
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
	_jp.slam(Vector2(pos.x, maxf(pos.y - rc.size.y * 0.5 + 24.0, 120.0)), "神品降世", chips, k)
	_rv.bloom(pos, Color(1.0, 0.72, 0.3, 0.55), 100.0, 640.0, 0.7, 0.3)
	_rv.ring(pos, Color(1.0, 0.9, 0.6), 60.0, 1200.0, 0.8, 16.0, 0.05)
	# 大字落地、小牌一张张出来：卡各弹一下，一下比一下轻快
	for ci in chips.size() + 1:
		var ctw := MetaKit.tween(self)
		ctw.tween_interval(0.15 if ci == 0 else 0.36 + 0.17 * float(ci - 1))
		ctw.tween_callback(func() -> void:
			if _state == "busy" and not _rv.ff:
				_scene.juice(j, 0.16 if ci == 0 else 0.09, 0.05 * (1.0 if ci % 2 == 0 else -1.0))
				_scene.cam_punch(2.0 if ci == 0 else 0.8))
	var tw := MetaKit.tween(self)
	tw.tween_interval(0.1)
	tw.tween_callback(func() -> void: _sfx("awaken", -2.0, 0.9))
	tw.tween_interval(0.3)
	tw.tween_callback(func() -> void: _sfx("fuse", -6.0, 1.2))
	if k > 1.2:
		tw.tween_interval(0.25)
		tw.tween_callback(func() -> void:
			if is_instance_valid(px) and not _rv.ff:
				_jp.jiggle(px, 0.7)
				_jp.run_edge(px, 1.6, 1.3)
				_rv.ring(_scene.card_center(j), Color(1.0, 0.85, 0.5), 60.0, 700.0, 0.6, 12.0)
				_sfx("reveal_4", -8.0, 1.25))


func _proxy(j: int) -> Proxy:
	var old: Variant = _proxies.get(j)
	if is_instance_valid(old):
		return old as Proxy
	var p := Proxy.new()
	var rc: Rect2 = _scene.card_rect(j)
	p.size = rc.size
	p.pivot_offset = rc.size * 0.5
	p.position = rc.position
	p.set_meta("quad_fn", func() -> PackedVector2Array: return _scene.card_quad(j))      # 描金 / 流光按卡的真四角画（jackpot_fx._card_quad）
	(_rv.stage).add_child(p)
	_proxies[j] = p
	return p


## 第 j 张卡底下的印章该在哪（页坐标）
func _tag_pos(j: int) -> Vector2:
	var rc: Rect2 = _scene.card_rect(j)
	return Vector2(rc.get_center().x, rc.end.y + 34.0 * clampf(rc.size.x / 180.0, 0.6, 2.2))


func _tag(j: int, sound: bool) -> void:
	var rc: Rect2 = _scene.card_rect_final(j)      # 大小按结果画面里的卡算（镜头还在神阶特写上时卡在画面里大得多）
	_tag_small(_tag_pos(j), _results[j], rc.size.x / Card.W0, sound, j)


## 演出层上挂着的印章 / 名字一起淡出淡入
func _tags_alpha(a: float) -> void:
	for c in _rv.get_children():
		if c != _rv.dim and c != _rv.back and c != _rv.stage and c != _rv.front:
			MetaKit.tween(c as Control).tween_property(c as Control, "modulate:a", a, 0.2)


## 直接摆成最后的样子（点了跳过 / 直接看结果 / 画面大小变了）：卡都翻好、镜头到结果画面、天象定在这次最好的那一阶
func _settle(res: Array) -> void:
	var best := int(res[_best(res)]["tier"])
	if _scene.card_count() != res.size():
		_scene.begin(res)
	_scene.finish()
	_scene.drift = 0.0 if res.size() == 1 else 0.5
	_scene.cam_shot("result", 0.35)
	_scene.set_omen(best, 0.75)
	_scene.set_rift(0.3 if best >= 4 else 0.0)
	_scene.wash(GOD, 0.0)
	_omen_shown = best
	_slow = 1.0
	for j in res.size():
		_done[j] = true
	for px: Variant in _proxies.values():
		if is_instance_valid(px):
			(px as Node).queue_free()
	_proxies.clear()
	for j in res.size():
		_scene.set_squash(j, Vector2.ONE, Vector2.ZERO, 0.0)


## 结果：单抽 = 大名字 + 印章 + 小字 + 觉醒珠；多抽 = 每张底下一枚印章、点卡看说明。界面放回来（右上角那颗变成「返回」，两颗启灵按钮直接能再来）。
## quiet = 画面大小变了、重摆一遍（不出声）
func _show_result(res: Array, quiet := false) -> void:
	var was_ff := _rv.ff
	_state = "result"
	_phase = ""
	_catch.visible = false
	_tap.visible = true
	_rv.ff = false
	_rv.skip = false
	_rv.hurry = false
	_rv.no_flash = false
	_slow = 1.0
	if was_ff:
		_rv.time_k = 1.0
	if was_ff or quiet:
		_settle(res)
	else:
		_scene.set_omen(int(res[_best(res)]["tier"]), 0.75)
	_scene.beam_k = 0.0
	_hint.text = "点卡查看" if res.size() > 1 else ""
	Store.mark_seen()
	for c in _res.get_children():
		c.queue_free()
	_jp.fade_out(0.35)
	var n := res.size()
	if n == 1:
		# 第三轮（用户：「单抽卡片的时候，卡片要居中，描述文本可以放在侧面」）：卡在画面正中，右边一栏靠左排——
		#   印章（新得 / 觉醒 n/4 / +1 份，后面跟「保底」）→ 大名字 → 觉醒珠 → 一行行小字。卡面上什么都不压
		var r: Dictionary = res[0]
		var t := int(r["tier"])
		var rc: Rect2 = _scene.card_rect_final(0)
		var cc := rc.get_center()
		var tc := Defs.tier_col(t)
		var outcome := str(r["outcome"])
		var cnt := int(r["aw"]) if outcome == "awaken" else int(r.get("cnt", r.get("spare", 0)))
		var sealed := not Defs.playable(str(r["id"]))
		var awl := _aw_line(r)
		var boost_seg := ["天灵加持", (MAT_COL["guhun"] as Color).lerp(Color.WHITE, 0.25)]
		var lines: Array = []          # [[段 …], 字号, 金色那行]
		if awl != "":
			lines.append([[["觉醒", GOLD], [awl, GOLD.lerp(Color.WHITE, 0.3)]], 32, true])
			var ex: Array = []
			if bool(r.get("boosted", false)):
				ex.append(boost_seg)
			ex.append(["+1 份", Color(0.98, 0.9, 0.72)])
			lines.append([ex, 26, false])
		else:
			if outcome == "copy" or outcome == "spare":
				lines.append([[["灵丹 共 %d 份" % int(r.get("cnt", r.get("spare", 0))), GOLD.lerp(Color.WHITE, 0.25)]], 26, false])
			if bool(r.get("boosted", false)):
				lines.append([[boost_seg], 26, false])
			if sealed:
				lines.append([[["传承未启 · 技能参悟中", Color(UI.TEXT_DIM, 0.95)]], 26, false])
		var name_fs := 66
		var name_h := 52.0 * (float(name_fs) / 52.0) * 1.3
		var has_pips := outcome == "awaken"
		var total := 70.0 + 20.0 + name_h + (58.0 if has_pips else 0.0) + (10.0 + 42.0 * float(lines.size()) if not lines.is_empty() else 0.0)
		var x0 := rc.end.x + clampf(rc.size.x * 0.3, 64.0, 110.0)
		var y := cc.y - total * 0.5
		_res_side = Rect2(x0, y, maxf(_us.x - x0 - UI.MARGIN, 10.0), total)
		# 卡和右边那一栏之间一道细金线（两头淡出）
		var rule := ColorRect.new()
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rule.color = Color(tc.lerp(GOLD, 0.5), 0.0)
		rule.size = Vector2(2.0, total + 36.0)
		rule.position = Vector2(x0 - 28.0, y - 18.0)
		_rv.add_child(rule)
		MetaKit.tween(rule).tween_property(rule, "color:a", 0.55, 0.4).set_delay(0.05 if quiet else 0.3)
		var sy := y + 35.0
		var tw := MetaKit.tween(self)
		tw.tween_interval(0.05 if quiet else 0.35)
		tw.tween_callback(func() -> void:
			var st: Control = _rv.stamp(Vector2(x0, sy), outcome, cnt, t, 1.0, not quiet, "", true)
			var why := str(r.get("pity", ""))
			if why in ["hi", "top", "first", "ten"]:
				_rv.stamp(Vector2(x0 + float(st.get_meta("vis_w", 150.0)) + 16.0, sy + 6.0), "pity", 0, t, 0.62, false, "", true))
		y += 70.0 + 20.0
		var ttl: Control = _rv.title(Vector2(x0, y + name_h * 0.5), Defs.name_of(str(r["id"])), tc.lerp(Color.WHITE, 0.45), name_fs)
		ttl.position.x = x0
		y += name_h
		if has_pips:
			var pp: Control = _rv.pips(Vector2(x0, y + 29.0), int(r["aw"]) - 1, int(r["aw"]), t, 1.0, 0.1 if quiet else 0.75)
			pp.position.x = x0 - 10.0
			y += 58.0
		y += 10.0
		for li in lines.size():
			var ln: Array = lines[li]
			_info_line(Vector2(x0, y + 21.0 + float(li) * 42.0), ln[0], int(ln[1]), (0.1 if quiet else 1.0) + 0.15 * float(li), bool(ln[2]) and not quiet, true)
	else:
		# 没盖上印章的补上（跳过 / 重摆）；最好的那张亮一下
		while _tags.size() < n:
			_tags.append(null)
		for j in n:
			var tg: Variant = _tags[j]
			if not is_instance_valid(tg) or (tg as Node).is_queued_for_deletion():
				_tag(j, false)
		_tags_alpha(1.0)
		if not quiet:
			_scene.kick(_best(res), 1.6, 1.4, 0.0)
			_scene.juice(_best(res), 0.12, 0.0)
	_show_ui(true, not quiet)
	_update()


## 结果页：点卡 = 转一圈 + 一行说明；按着卡拖 = 卡跟着手指歪，松手弹回去
func _tap_input(e: InputEvent) -> void:
	if _state != "result":
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		if mb.pressed:
			_press_at = mb.position
			_drag_j = _scene.pick_card(mb.position)
			_drag_card(mb.position)
		else:
			var j := _drag_j
			_drag_j = -1
			_scene.tilt_card(-1)
			if mb.position.distance_to(_press_at) <= 14.0:
				tap_card(j if j >= 0 else _scene.pick_card(mb.position))
	elif e is InputEventMouseMotion and _drag_j >= 0:
		_drag_card((e as InputEventMouseMotion).position)


func _drag_card(p: Vector2) -> void:
	if _drag_j < 0:
		return
	var rc: Rect2 = _scene.card_rect(_drag_j)
	if rc.size.x < 1.0:
		return
	_scene.tilt_card(_drag_j, (p - rc.get_center()) / (rc.size * 0.5))


## 点第 j 张卡（自检也调）
func tap_card(j: int) -> void:
	if _state != "result" or j < 0 or j >= _results.size():
		return
	_scene.spin_card(j)
	_sfx("card_flip", -6.0)
	if shell == null or _results.size() <= 1:
		return
	var r: Dictionary = _results[j]
	var id := str(r["id"])
	var t := int(r["tier"])
	var bits: Array = [Defs.name_of(id), Defs.tier_name(t)]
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
	shell.toast(" · ".join(bits), Defs.tier_col(t).lerp(Color.WHITE, 0.45))


## 画面大小变了（手机浏览器的地址栏收起 / 展开）：结果页整页重摆一遍（演出中的卡 / 镜头舞台自己会跟）
func _relayout_show() -> void:
	if _state != "result" or _results.is_empty():
		return
	_drop_labels()
	_show_result(_results, true)


## 演出层上的印章 / 名字 / 觉醒珠都收掉
func _drop_labels() -> void:
	for c in _rv.get_children():
		if c != _rv.dim and c != _rv.back and c != _rv.stage and c != _rv.front:
			c.queue_free()
	_tags.clear()


func _clear_show() -> void:
	for c in _res.get_children():
		c.queue_free()
	_drop_labels()
	for px: Variant in _proxies.values():
		if is_instance_valid(px):
			(px as Node).queue_free()
	_proxies.clear()
	_cards.clear()
	_picked.clear()
	_manual.clear()
	_done.clear()
	_jp.clear()
	_jp_n = 0
	_drag_j = -1
	_tap.visible = false
	_scene.clear_cards()
	_scene.reset()
	_scene.set_omen(0, 0.0)
	_scene.wash(GOD, 0.0)
	_scene.set_sky("ring_k", 0.3)
	_scene.set_sky("night", Stage.NIGHT_IDLE)
	_rv.rays(Vector2.ZERO, 0, 0.0, 0.0, 0.25)
	_rv.pillar(Vector2.ZERO, Color.WHITE, 0.0, 0.25)
	_rv.set_dim(0.0, 0.25)
	_rv.time_k = 1.0
	_slow = 1.0
	_hint.text = "点击跳过"
	_hint.modulate.a = 0.0


## 回到待机
func back_to_altar() -> void:
	if _state != "result":
		return
	_clear_show()
	_scene.cam_shot("idle", 1.0)
	_state = "idle"
	_n = 0
	_boost = 0
	_show_ui(true)
	_update()


## 演出里点一下 = 快进这一段（祭献马上收 / 异象、降世三倍速 / 剩下的卡一起定）；同一段里再点一下 = 直接看结果（自检也调它）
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
		"flip":
			_rv.skip = true
			_rv.hurry = true
		_:
			_rv.hurry = true


func _ff_all() -> void:
	_rv.ff = true
	_rv.skip = true
	_rv.hurry = true
	_charge_cut = true
	_jp.clear()

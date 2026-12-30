extends Control
## 排魔法 · 界面（备战里魔法那一屏的「排魔法」/ 局内右上角 / 键盘 U）。中间那扇窗后面是试放台（fj_stage.gd，真 3D、真法术：
## 镜头在自己的小人身后，木人在前方），你排的魔法在台上循环放。
##   点手里的牌 = 落到第一个空格；拖 = 放到指定的格 / 两格互换；点格里的 = 取下；拖出去 = 取下。
##   格底下的横条 = 一发（哪几张修饰管哪张魔法）；台上放到哪一发，那几格跟着亮一圈。
##   左边一列现成的搭配和绝招，点一下套用。没开的格锁着，写着几级开。
## 版面（2026-12-29 UI-01，和备战一个套件，规范 docs/10 第 11 节）：上面一条黑（返回、名字、四个数、页签、叉），中间一整张浅灰纸挖一扇圆角的窗露出试放台，
##   纸上左边是现成的、右边是被动、下面是说明和十格，最底下一条黑是手里的牌。格子的样子照备战里那十格（lo_arms.gd 的 _paint_slot）。
##   右上的眼睛点一下（或按 H）= 界面整个让开，台子占满屏；再点恢复。Esc / 返回 = 退回来的那一页，叉 = 直接回大厅。
##   各块占的框在 ui_boxes()，自检（fj_show.gd、_tasks/metro/magic_test.gd）拿它查有没有互相压住；台子的取景框 view_box() 也由这里报。
## 画法：按 1600 × 900 的设计稿摆，整体跟着窗口缩放（_body / _over 两个底子带着缩放）。一块一个 Cell，用到的东西变了才重画（_repaint）；
##   进场、收起、抖、亮一圈都只挪位置和透明度。树暂停时照走：页是 PROCESS_MODE_ALWAYS，动效全部手写在 _process 里。
## 叫法（2026-12-29，玩家看见的字和代码里的老名字对着看）：法诀 = 魔法，一道法术 = 一张魔法，灵力 = 能量，诀位 = 格，
##   心法 = 被动，灵纹 = 进阶（进阶修饰），神通 = 绝招，残谱 = 半张配方。
## 少写字：只有名字、一句话、几个数。故意不写 class_name：const FjPage := preload(…)；开页用 FjPage.open(host)。

signal closed

const Profile := preload("res://scripts/raid_profile.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const FONT_GROUP := FontCache.REDRAW_GROUP      # 回大厅清字形以后，不是每帧重画的层要跟着重画一次
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjStage := preload("res://scripts/fajue/fj_stage.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const K := preload("res://scripts/metro/mt_kit.gd")
const M := preload("res://scripts/metro/mt_motion.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const Cap := preload("res://scripts/vivid/cap.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const SELF_PATH := "res://scripts/fajue/fj_page.gd"

const W := 1600.0
const H := 900.0
const HEAD_H := 96.0                # 上面那条黑、两边留的空、页签多宽：和 mt_page.gd 一样，从备战点过来东西不跳
const SIDE := 40.0
const TAB_W := 172.0
const DOCK_TOP := 540.0             # 窗的下沿：往下是说明和十格
const FOOT_TOP := 744.0             # 底下那条黑的上沿：手里的牌
const INFO_Y := 572.0               # 说明行的中线
const FEET_Y := 494.0               # 台上小人的脚落在画面的哪一行
const VIEW_UP := 30.0               # 台子取景的上沿比窗高这么多（天门上方 7.9 米那条线；天门本身落在窗里）
# ---- 左列：现成的搭配和绝招
const COL_W := 264.0
const COL_PAD := 20.0               # 两列离窗多远
const COL_HEAD := 74.0              # 列头（名字、翻页钮）占的高
const RIM := 8.0                    # 选中的那圈黄边比格子大这么多，裁剪框要留出来
const ROW_H := 58.0
const ROW_GAP := 10.0
const LAB_H := 34.0
# ---- 右列：被动
const XS_W := 176.0
const XS_H := 112.0
const XS_GAP := 12.0
# ---- 十格、手里的牌
const SLOT_H := 100.0
const SLOT_GAP := 13.0
const SLOT_Y := 650.0
const TRAY_H := 124.0
const TRAY_GAP := 8.0
const TRAY_SEP := 16.0              # 「魔法」页里两张魔法和修饰之间多空一截
const TRAY_Y := 822.0

const PAPER := Color("dfe2e9")      # 这三个颜色和 lo_arms.gd 里魔法那一屏是同一套
const MAGIC := Color("8a42f2")
const OFF := Color("d2d6e0")
const DIM := Color("10152a")        # 黑底上还没有的牌
## 左边那一列最上面两条入门的（不是绝招，给刚来的人一个起点）
const STARTERS := [["三才", ["tri", "sword", "ice"]], ["回风", ["pierce", "boomer", "sword"]]]

var next := ""                      # 关掉以后接着开哪一页：从备战来的，入口开页时就写好了；听 closed 的人也可以当场写，见 close()
var player: Player
var stage: Node3D
var chain: Array = []
var comp: Dictionary = {}
var n_slots := 3
var realm_idx := 0
var sel := ""
var ui_off := false                 # 界面收起来了（只留那只眼睛）
var built := false                  # 试放台搭好了、载入页撤了（自检等它）
var _first_fired := false           # 台子上第一道法术放出来了（载入页等它，见 _build_stage）

var _k := 1.0
var _off := Vector2.ZERO
var _x0 := 0.0                      # 屏幕真的左沿在设计稿里是多少
var _xl := 0.0                      # 内容从哪儿开始算边（宽屏往里让一点，躲刘海和圆角，和 mt_page 一样）
var _xr := W
var _yt := 0.0                      # 屏幕真的上沿
var _t := 0.0
var _age := -1.0                    # 载入页揭开以后过了几秒（各块的进场按它排）；-1 = 还盖着
var _ui := 1.0                      # 1 界面在 → 0 收起
var _closing := false
# 试诀台只展示确认装配，领悟提示按本人快照差值触发。
var _remote_known: Dictionary = {}
var _remote_waiting := false
var _pop: Array = []                # 每一格：刚换东西时弹一下
var _lit: Array = []                # 每一格：台上放到它那一发时亮一下
var _shake := 0.0                   # 满了 / 放不进：那一排抖一下
var _tray_t := 9.0                  # 换页签以后过了几秒（牌从右边推进来）
var _tab_v := 0.0                   # 页签上那块黄的滑到第几个
var _drag := {}                     # {id, from, pos, start, moved}
var _hover_slot := -1
var _down := ""                     # 正按着哪颗圆钮：back / shut
var _power := 0.0                   # 显示用（滚过去）
var _mp_show := 0.0
var _time_show := 0.0
var _real := -1.0                   # 台上实测的一轮伤害
var _real_show := 0.0
var _stat_pop: Array = [0.0, 0.0, 0.0, 0.0]
var _tray_ids: Array = []
var _tray_a: Array = []      # 「魔法」页：两张魔法 + 头十二张修饰
var _tray_b: Array = []      # 「进阶」页：第二批修饰
## 页签从左到右：魔法（tab 0）、进阶（tab 2）、被动（tab 1）——被动的编号沿用老的 1
const TAB_ORDER := [0, 2, 1]
const TAB_NAMES := {0: "魔法", 2: "进阶", 1: "被动"}
var _presets: Array = []
var rules: RefCounted
var xinfa: Array = []                # 装着的被动
var x_slots := 1
var _owned: Array = []
var tab := 0                        # 手里的牌：0 魔法 / 2 进阶 / 1 被动
var sel_art := ""                   # 左边点中的那道绝招
var _reveal := {}                   # 学会绝招的题字：{id, t}
## 2026-12-02 局内也能开（raid_hud 右上角 / 键盘 U）：联机时不暂停（no_pause），另外要藏的界面（extra_hide：局内那层 HUD）
var no_pause := false
var extra_hide: Array = []
var _note := ""                     # 说明行上临时冒的一句（缺哪几张 / 只有几张），_note_t 秒后消失
var _note_t := 0.0
var _note_ok := false               # 好消息用蓝的
# ---- 左列
var _scroll := 0.0                  # 往下滚了多少（设计稿像素，显示用，追着 _scroll_to）
var _scroll_to := 0.0
var _content_h := 0.0
var _rcur := {}                     # 每一条：上一帧算不算「套着的」（变成套着的那一下弹一下、滚到看得见）
var _rpop := {}
var _rdrag := {}                    # 在左列上按下：{start, s0, moved}（划了 = 滚，没划 = 松手时点）
var _pager_hot := -1
var _pager_t := 0.0
var _hidden: Array = []
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _was_ts := 1.0
var _veil: Control                  # 载入页（试放台搭好前盖着）
# ---- 一块一块（[[Cell, 依据, 上次的依据], …]，依据变了才重画）
var _bits: Array = []
var _rev := 0                       # 魔法重算 / 换账号 / 窗口变了：全部重画
var _body: Control                  # 收起时让开的都在它下面，分四组往四边走
var _over: Control                  # 眼睛、题字、拖着的那一张：不跟着让开
var _g_head: Control
var _g_left: Control
var _g_right: Control
var _g_dock: Control
var _back: Control                  # 上面两头的圆钮：返回和叉
var _mark: Control
var _rost: Control
var _row: Control                   # 十格那一排，抖的时候只挪它
var _tray: Control
var _glow: Array[Control] = []
var _eye: Control
var _word: Control
var _top: Control


static func open(host: Node, opts := {}) -> Control:
	var ui: Control = (load(SELF_PATH) as GDScript).new()
	ui.set("no_pause", bool(opts.get("no_pause", false)))
	ui.set("extra_hide", (opts.get("hide", []) as Array).duplicate())
	host.add_child(ui)
	return ui


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 牌的彩色图标 256 缩到几十像素：走多级渐远才不碎
	player = get_tree().get_first_node_in_group("player") as Player
	realm_idx = Profile.realm() if Profile.is_remote() else (player.realm_idx if player != null else 0)
	n_slots = FjStore.slots(realm_idx)
	chain = FjStore.chain(realm_idx)
	_tray_ids = FjDefs.SPELL_ORDER.duplicate()
	_tray_ids.append_array(FjDefs.MOD_ORDER)
	_tray_a = _tray_ids
	_tray_b = FjDefs.MOD_ORDER2.duplicate()
	for p: Array in STARTERS:
		if (p[1] as Array).size() <= n_slots:
			_presets.append(p)
	rules = FjRules.new()
	x_slots = FjStore.xinfa_slots(realm_idx)
	xinfa = FjStore.xinfa(realm_idx)
	_owned = FjStore.xinfa_owned()
	if Profile.is_remote():
		_remote_known = Profile.remote_fajue().get("arts", {})
		var actions := Profile.remote_actions()
		if actions != null:
			actions.refreshed.connect(_refresh_remote_selection)
			actions.fajue_confirmed.connect(_remote_action_confirmed)
			actions.failed.connect(_remote_action_failed)
	_pop.resize(FjDefs.SLOT_MAX)
	_pop.fill(0.0)
	_lit.resize(FjDefs.SLOT_MAX)
	_lit.fill(0.0)
	# 暂停、放鼠标、藏局内界面
	_was_paused = get_tree().paused
	_was_mouse = Input.mouse_mode
	_was_ts = Engine.time_scale
	if not no_pause:
		get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.time_scale = 1.0
	var scene := get_tree().current_scene
	if scene != null:
		for key: String in ["hud", "touch"]:
			var n: Variant = scene.get(key)
			if n is Node and is_instance_valid(n) and AwakenCine.hide_node(n as Node):
				_hidden.append(n)
	for n2: Variant in extra_hide:
		if n2 is Node and is_instance_valid(n2) and AwakenCine.hide_node(n2 as Node):
			_hidden.append(n2)
	_build_ui()
	resized.connect(_layout)
	_layout()
	_recompile(false)
	_init_roster()
	_mp_show = float(comp.get("mp", 0.0))
	_time_show = float(comp.get("time", 0.0))
	grab_focus()
	Sfx.play("ui_click", -6.0, 0.9)
	# 试放台不在这一帧搭（2026-12-03 用户：「进入法诀，启灵的界面，都会卡加载……跟图鉴界面一样，有一个loading的界面，避免卡顿」）：
	# 先整屏盖一张载入页（scripts/load_veil.gd），下一帧起在它后面搭台子、让天穹 / 水面 / 倒影 / 小人先真画几帧（网页上第一次画到才现编着色器），再撤
	_veil = LoadVeil.make(self, "魔 法", "搭 个 台 子")
	_build_stage()


## 摆好每一块。四组各往一边让，组里的东西都是设计稿坐标
func _build_ui() -> void:
	_body = _group(self)
	_over = _group(self)
	_g_left = _group(_body)
	_g_right = _group(_body)
	_g_dock = _group(_body)
	_g_head = _group(_body)
	_cell(_g_left, _draw_left, func() -> Variant: return [_scroll_to <= 0.5, _scroll_to >= _max_scroll() - 0.5, _pager_hot])
	_rost = _cell(_g_left, _draw_roster, func() -> Variant: return [snappedf(_scroll, 0.01), _rcur, _rpop, _known_marks()])
	_rost.clip_contents = true
	_cell(_g_left, _draw_fade, func() -> Variant: return [_scroll > 1.0, _scroll < _max_scroll() - 1.0])
	_cell(_g_right, _draw_right, func() -> Variant: return [xinfa, x_slots, sel])
	_cell(_g_dock, _draw_dock)
	_cell(_g_dock, _draw_info, _of_info)
	_row = _cell(_g_dock, _draw_chain, func() -> Variant: return [chain, _pop, _drag.get("from", -1), _slot_hov()])
	for i in FjDefs.SLOT_MAX:
		_glow.append(_cell(_row, _draw_glow))
	_tray = _cell(_g_dock, _draw_tray, _of_tray)
	_cell(_g_head, _draw_head)
	_cell(_g_head, _draw_stats, func() -> Variant: return [_stat_items(), _stat_pop])
	_mark = _cell(_g_head, _draw_mark)
	_cell(_g_head, _draw_tabs, func() -> Variant: return tab)
	_back = _cell(_g_head, _draw_ends, func() -> Variant: return _down)
	_word = _cell(_over, _draw_word, func() -> Variant: return _reveal.get("id", ""))
	_eye = _cell(_over, _draw_eye, func() -> Variant: return ui_off)
	_top = _cell(_over, _draw_top, func() -> Variant: return _drag.get("id", ""))


func _group(on: Control) -> Control:
	var g := Control.new()
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(g)
	return g


## 加一块：paint(笔, 尺寸, 块) 画它，of 返回它画的时候用到的会变的东西（不给 = 只跟着 _rev 重画）。加新画面时，用到的变量要写进依据里
func _cell(on: Control, paint: Callable, of := Callable()) -> K.Cell:
	var c := K.Cell.new()
	c.paint = paint
	c.size = Vector2(W, H)      # 引擎拿控件的大小当裁剪框：没大小的，进场冲过头那几帧位置一变负就整块不画
	c.add_to_group(FONT_GROUP)
	on.add_child(c)
	_bits.append([c, of, null])
	return c


func _build_stage() -> void:
	for _i in 2:
		await get_tree().process_frame
		if _closing or not is_inside_tree():
			return
	# 2026-12-14 载入页改成斜条扫入（load_veil.gd）：等它把整屏盖严了再搭台子——不然扫到一半卡一下、还会从缝里看见半搭好的台子
	while is_instance_valid(_veil) and not bool(_veil.call("is_covered")):
		await get_tree().process_frame
		if _closing or not is_inside_tree():
			return
	_veil.set("progress", 0.45)
	await get_tree().process_frame
	if _closing or not is_inside_tree():
		return
	stage = FjStage.new()
	stage.set("player", player)
	Vfx.root.add_child(stage)
	stage.connect("unit_fired", _on_unit)
	stage.connect("cycle_done", _on_cycle)
	_push_view(true)
	stage.call("set_chain", chain, xinfa)
	for i in 4:
		_veil.set("progress", 0.6 + 0.1 * float(i))
		await get_tree().process_frame
		if _closing or not is_inside_tree():
			return
	# 2026-12-14：第一道法术放出来的那一下（飞剑 / 冰锥的着色器第一次画到要现编，网页版一卡半秒）也压在载入页后面：
	# 等到台子上放出第一道、再多画几帧才开窗；最多等 1.2 秒（诀链是空的就不会放）
	var tf0 := Time.get_ticks_msec()
	while not _first_fired and Time.get_ticks_msec() - tf0 < 1200:
		_veil.set("progress", minf(0.9 + 0.08 * float(Time.get_ticks_msec() - tf0) / 1200.0, 0.98))
		await get_tree().process_frame
		if _closing or not is_inside_tree():
			return
	for _i in 3:
		await get_tree().process_frame
		if _closing or not is_inside_tree():
			return
	built = true
	_veil.call("finish")


func _layout() -> void:
	var vs := size
	_k = minf(vs.x / W, vs.y / H)
	_off = Vector2((vs.x - W * _k) * 0.5, vs.y - H * _k)
	_yt = -_off.y / _k
	_x0 = -_off.x / _k
	_xl = _x0 + clampf(-_x0, 0.0, 70.0)
	_xr = W - _xl
	for q: Control in [_body, _over]:
		q.position = _off
		q.scale = Vector2.ONE * _k
	var v := _col_view()
	_rost.position = v.position
	_rost.size = v.size
	for i in _glow.size():
		var r := _slot_rect(i)
		_glow[i].position = r.position
		_glow[i].size = r.size
	_mark.size = Vector2(TAB_W + 14.0, 68.0)
	_eye.position = _eye_c() - Vector2(32.0, 32.0)
	_eye.size = Vector2(64.0, 64.0)
	_top.size = Vector2(SLOT_H, SLOT_H)
	_place()
	_push_view(true)
	_rev += 1


## 每帧挪的都在这儿：各组的进场和让开、页签上那块黄、抖、亮一圈、题字、拖着的那一张。只动位置和透明度，不重画
func _place() -> void:
	var win := _win()
	var gone := 1.0 - M.oc(_ui)
	_g_head.position.y = (_ent(0.0) - 1.0) * 130.0 - gone * (win.position.y - _yt + 20.0)
	_g_left.position.x = (_ent(0.06) - 1.0) * 340.0 - gone * (win.position.x - _x0 + 20.0)
	_g_right.position.x = (1.0 - _ent(0.1)) * 260.0 + gone * (W - _x0 - win.end.x + 20.0)
	_g_dock.position.y = (1.0 - _ent(0.04)) * 380.0 + gone * (H - DOCK_TOP + 20.0)
	_body.modulate.a = M.oc(_ui)
	_body.visible = _ui > 0.02
	var seg := _tab_rect(0)
	_mark.position = seg.position + Vector2(TAB_W * _tab_v - 7.0, -5.0)
	_row.position.x = sin(_t * 60.0) * 7.0 * _shake
	_tray.position.x = (1.0 - M.oc(_tray_t / 0.26)) * 70.0
	_tray.modulate.a = clampf(_tray_t / 0.18, 0.0, 1.0)
	for i in _glow.size():
		_glow[i].modulate.a = float(_lit[i])      # 不用 visible：藏起来再露会重画
	_eye.modulate.a = clampf((_age - 0.2) / 0.3, 0.0, 1.0)
	_word.visible = not _reveal.is_empty() and not ui_off
	if _word.visible:
		var t := float(_reveal["t"])
		var r := _reveal_box()
		_word.position = r.position
		_word.size = r.size
		_word.pivot_offset = r.size * 0.5
		(_word as K.Cell).zoom = Vector2.ONE * (0.7 + 0.3 * M.ob(t / 0.32))
		_word.modulate.a = clampf(t / 0.12, 0.0, 1.0) * (1.0 - smoothstep(2.8, 3.2, t))
	_top.visible = bool(_drag.get("moved", false)) and not ui_off
	if _top.visible:
		_top.position = (_drag["pos"] as Vector2) - _top.size * 0.5


## 台子的取景框（设计稿坐标）：窗里、小人的脚往上。试放台把「小人 + 六个木人 + 天门」放进这里面；fj_show 的自检也拿它查
func view_box() -> Rect2:
	var v := _win()
	return Rect2(v.position.x + 12.0, v.position.y, v.size.x - 24.0, FEET_Y - v.position.y)


## 告诉试放台：没被界面挡住的是屏高的哪一截、屏宽的哪一段（它把「小人的脚 → 天门」正好放进去、左右居中）。snap = 直接到位，不缓动
func _push_view(snap := false) -> void:
	if not is_instance_valid(stage) or size.y < 1.0:
		return
	if ui_off:
		stage.call("set_view", 0.12, 0.84, true, snap, 0.04, 0.96)      # 顶上多留一点：露出地平线和一线星空
	else:
		var vb := view_box()
		stage.call("set_view", (_off.y + (vb.position.y - VIEW_UP) * _k) / size.y, (_off.y + FEET_Y * _k) / size.y, false, snap,
				(_off.x + vb.position.x * _k) / size.x, (_off.x + vb.end.x * _k) / size.x)


## 关页。暂停和鼠标先还回去再报 closed：大厅在暂停着的时候不肯开别的页。
## next 写了 = 接着还要开一页：整页原样垫在底下，公用转场盖严了由 entry_gate.gd 收走，中间不露大厅
func close() -> void:
	if _closing:
		return
	_closing = true
	# 远端每次改动已作为完整选择提交，关页不再重发或写本机档。
	if not Profile.is_remote():
		FjStore.set_xinfa(xinfa, false)
		FjStore.set_chain(chain, true)
	get_tree().paused = _was_paused
	Input.mouse_mode = _was_mouse
	Engine.time_scale = _was_ts
	if not Profile.is_remote() and player != null and is_instance_valid(player) and player.get("fajue") != null:
		(player.get("fajue") as Node).call("reload")
	Sfx.play("ui_page_close", -8.0)
	closed.emit()
	if next == "" or not is_instance_valid(LoadVeil.gate):      # 写了 next 却没人接着开，也别赖着不走
		_give_back()
		queue_free()


## 拆台子（镜头跟着还回去），藏起来的界面放出来。垫底的那种关法由收页的人直接删，所以退树时也走一遍
func _give_back() -> void:
	if is_instance_valid(stage):
		stage.queue_free()
	for n: Variant in _hidden:
		if is_instance_valid(n):
			AwakenCine.show_node(n as Node)
	_hidden.clear()


## 收起 / 恢复整页界面（眼睛，或按 H）
func _toggle_ui() -> void:
	ui_off = not ui_off
	_drag = {}
	_rdrag = {}
	_hover_slot = -1
	_reveal = {}
	_push_view(false)
	Sfx.play("ui_tab", -8.0, 0.9 if ui_off else 1.1)


# ------------------------------------------------------------------ 数据

func _load_remote_selection() -> void:
	realm_idx = Profile.realm()
	var new_slots := FjStore.slots(realm_idx)
	if new_slots != n_slots:
		n_slots = new_slots
		_presets.clear()
		for preset: Array in STARTERS:
			if (preset[1] as Array).size() <= n_slots:
				_presets.append(preset)
	chain = FjStore.chain(realm_idx)
	x_slots = FjStore.xinfa_slots(realm_idx)
	xinfa = FjStore.xinfa(realm_idx)
	_owned = FjStore.xinfa_owned()


func _refresh_remote_selection() -> void:
	if _closing:
		return
	var before := [realm_idx, chain, xinfa, _owned]
	var known: Dictionary = Profile.remote_fajue().get("arts", {})
	_load_remote_selection()
	if _remote_waiting:
		# 新轮次基线可能替换旧等待，快照恢复不能冒充这次请求的确认回执。
		_remote_waiting = false
		_say("账号连回来了，看看魔法排得对不对")
	if before != [realm_idx, chain, xinfa, _owned]:
		_recompile(false)
	for id: String in known:
		if not _remote_known.has(id):
			_show_learned(id)
	_remote_known = known
	_rev += 1


func _remote_action_confirmed() -> void:
	if not _closing and _remote_waiting:
		_remote_waiting = false
		_say("魔法存好了", true)


func _remote_action_failed(code: String) -> void:
	if _closing or not _remote_waiting:
		return
	_remote_waiting = false
	# 冻结或失去席位时继续展示原确认装配，拒绝结果不会在试诀台变成新神通。
	_load_remote_selection()
	_recompile(false)
	if code in ["COMMIT_UNKNOWN", "SAVE_UNCONFIRMED", "ACCOUNT_GAP", "NOT_READY", "LEASE_LOST"]:
		_say("还没存上，等账号连回来")
	elif code == "FAJUE_NOT_OWNED":
		_say("张数不够，或者还没有这条被动")
	else:
		_say("没存上，再试一次")


func _show_learned(id: String) -> void:
	_reveal = {"id": id, "t": 0.0}
	sel_art = id
	sel = ""
	Sfx.play("ui_unlock", -4.0)


func _recompile(save := true) -> void:
	if Profile.is_remote() and save:
		var accepted := FjStore.submit_configuration(chain, xinfa)
		_load_remote_selection()
		if accepted:
			_remote_waiting = true
			_say("正在存魔法…", true)
		else:
			_say("账号还没连好，等会儿再排")
	rules.call("set_xinfa", xinfa)
	if player != null and is_instance_valid(player):
		rules.set("mp_cap", player.mp_max())
		rules.set("mp_k", player.mp_max() / 90.0)      # 灵力消耗跟着灵力池放大（fj_rules.mp_k）
	var old := comp
	comp = rules.call("compile", chain)
	# 哪个数变了，哪个亮一下（滚动在 _process 里追）
	if not old.is_empty():
		var keys := ["power", "mp", "time"]
		for k in 3:
			if absf(float(comp.get(keys[k], 0.0)) - float(old.get(keys[k], 0.0))) > 0.001:
				_stat_pop[k] = 1.0
	if save and not Profile.is_remote():
		FjStore.set_chain(chain, false)
		FjStore.set_xinfa(xinfa, false)
	if is_instance_valid(stage):
		stage.call("set_chain", chain, xinfa)
	_real = -1.0
	# 本地试诀沿用当场领悟，远端只由确认档新增神通触发题字。
	if not Profile.is_remote():
		for id: Variant in (comp.get("arts", []) as Array):
			if FjStore.learn(str(id), save):
				_show_learned(str(id))
	_rev += 1


func _on_unit(_idx: int, slots: Array) -> void:
	_first_fired = true
	for s: int in slots:
		if s < _lit.size():
			_lit[s] = 1.0


func _on_cycle(dmg: float, _secs: float) -> void:
	if absf(dmg - _real) > 0.05:
		_stat_pop[3] = 1.0
	_real = dmg


func _first_empty() -> int:
	for i in n_slots:
		if str(chain[i]) == "":
			return i
	return -1


## 这一种手里还剩几枚能往诀链上放（入了库的 − 诀链上已经排着的）
func _avail(id: String) -> int:
	return FjStore.own_count(id) - FjStore.used_in(chain.slice(0, n_slots), id)


## 说明行上冒一句。ok = 好消息，蓝的，一闪就过，别老挡着说明
func _say(msg: String, ok := false) -> void:
	_note = msg
	_note_ok = ok
	_note_t = 0.9 if ok else 2.6


func _put(slot: int, id: String) -> void:
	if str(chain[slot]) != id and _avail(id) <= 0:
		_shake = 1.0
		sel = id
		var own := FjStore.own_count(id)
		_say("还没有「%s」：出去打怪、搜点都能捡到" % str(FjDefs.info(id).get("name", id)) if own <= 0
				else "「%s」只有 %d 张，都排上了" % [str(FjDefs.info(id).get("name", id)), own])
		Sfx.play("ui_deny", -10.0)
		return
	chain[slot] = id
	_pop[slot] = 1.0
	sel = id
	_recompile()
	Sfx.play("ui_slot_in", -8.0, 1.1 if FjDefs.is_mod(id) else 0.97)


func _take(slot: int) -> void:
	if str(chain[slot]) == "":
		return
	sel = str(chain[slot])
	chain[slot] = ""
	_pop[slot] = 0.6
	_recompile()
	Sfx.play("ui_slot_out", -8.0)


func _apply_preset(p: Array) -> void:
	sel_art = ""
	var src: Array = p[1]
	for i in n_slots:
		chain[i] = str(src[i]) if i < src.size() else ""
		_pop[i] = 1.0 - 0.08 * float(i)
	_fit_say()
	sel = ""
	_recompile()
	Sfx.play("ui_slot_in", -6.0, 0.9)


func _same_chain(src: Array) -> bool:
	for i in n_slots:
		if str(chain[i]) != (str(src[i]) if i < src.size() else ""):
			return false
	return true


## 一键排上的诀谱 / 神通配方里，手里没有（或枚数不够）的那几枚空出来，说一声缺哪些
func _fit_say() -> void:
	var want := chain.duplicate()
	chain = FjStore.fit(chain)
	var miss := {}
	for i in want.size():
		if str(want[i]) != "" and str(chain[i]) == "":
			miss[str(want[i])] = int(miss.get(str(want[i]), 0)) + 1
	if miss.is_empty():
		return
	var parts: Array = []
	for id: String in miss:
		var nm := str(FjDefs.info(id).get("name", id))
		parts.append(nm if int(miss[id]) == 1 else "%s ×%d" % [nm, int(miss[id])])
	_say("还缺 " + "、".join(parts) + "（那几格先空着）")


## 点托盘里的一条心法：装上（已经装着 = 卸下）
func _tap_xinfa(id: String) -> void:
	sel = "x:" + id
	if not _owned.has(id):
		_say("还没有被动「%s」：打精英、首领会掉，搜点也有" % str(FjRules.XINFA[id]["name"]))
		Sfx.play("ui_deny", -10.0)
		return
	if xinfa.has(id):
		xinfa.erase(id)
		Sfx.play("ui_slot_out", -8.0, 0.95)
	elif xinfa.size() < x_slots:
		xinfa.append(id)
		Sfx.play("ui_slot_in", -8.0, 0.92)
	else:
		_say("被动装满了，先卸下一张")
		Sfx.play("ui_deny", -10.0)
		return
	_recompile()


## 点左边的一道神通：悟了的 = 把配方排上去；没悟的 = 看残谱
func _tap_art(id: String) -> void:
	sel_art = id
	sel = ""
	if not FjStore.knows(id):
		Sfx.play("ui_click", -9.0, 0.85)
		return
	var src: Array = FjArts.pieces(id)
	for i in n_slots:
		chain[i] = str(src[i]) if i < src.size() else ""
		_pop[i] = 1.0 - 0.08 * float(i)
	_fit_say()
	_recompile()
	Sfx.play("ui_slot_in", -6.0, 0.9)


func _cost_text(id: String) -> String:
	if FjDefs.is_spell(id):
		var sp: Dictionary = FjDefs.SPELLS[id]
		return "伤害 %.1f · 能量 %.0f · 间隔 %.2f 秒" % [float(sp["dmg"]), float(sp["mp"]), float(sp["delay"])]
	var md: Dictionary = FjDefs.MODS[id]
	var parts: Array = []
	if md.has("mp_k"):
		parts.append("能量 ×%.1f" % float(md["mp_k"]))
	if md.has("mp_add"):
		parts.append("能量 +%.0f" % float(md["mp_add"]))
	if md.has("delay_k"):
		parts.append("间隔 ×%.1f" % float(md["delay_k"]))
	if md.has("delay_add"):
		parts.append("间隔 %+.2f 秒" % float(md["delay_add"]))
	return " · ".join(parts)


## 第 i 个心法位几级开：和备战里那几格一个写法
func _xinfa_realm(i: int) -> String:
	for r in FjRules.SLOTS.size():
		if int(FjRules.SLOTS[r]) > i:
			return "%d 级" % (r * 10 + 1)
	return ""


## 第 i 个诀位几级开
func _slot_realm(i: int) -> String:
	for r in FjDefs.SLOTS.size():
		if int(FjDefs.SLOTS[r]) > i:
			return "%d 级" % (r * 10 + 1)
	return ""


# ------------------------------------------------------------------ 左列

## 左列第 i 条是什么：["starter", 下标] / ["art", id]
func _left_entries() -> Array:
	var out: Array = []
	for i in _presets.size():
		out.append(["starter", i])
	for id: String in FjArts.ORDER:
		if FjArts.pieces(id).size() <= n_slots:
			out.append(["art", id])
	return out


## 第 i 条现在算不算「套着的」：入门诀谱 = 诀链和它一样；神通 = 左边点中的就是它（没点中别的时，诀链正好是它的配方也算）
func _entry_cur(left: Array, i: int) -> bool:
	var e: Array = left[i]
	if str(e[0]) == "starter":
		return _same_chain((_presets[int(e[1])] as Array)[1] as Array)
	var id := str(e[1])
	return sel_art == id or (sel_art == "" and FjStore.knows(id) and _same_chain(FjArts.pieces(id)))


## 左列的裁剪框（设计稿坐标）：条子在里面上下滚，超出的裁掉。四边各多留一圈黄边的地方
func _col_view() -> Rect2:
	var top := _band() + COL_HEAD
	return Rect2(_xl + SIDE - RIM, top, COL_W + RIM * 2.0, DOCK_TOP - 12.0 - top)


## 左列从上到下排的东西（内容坐标：y 从裁剪框上沿算、没减滚动）：小标题 + 条子
func _roster_items(left: Array) -> Array:
	var out: Array = []
	var y := 0.0
	var arts_seen := false
	for i in left.size():
		var art := str((left[i] as Array)[0]) == "art"
		if i == 0 or art and not arts_seen:
			out.append({"kind": "lab", "t": "绝招" if art else "入门", "y": y, "h": LAB_H})
			y += LAB_H
		arts_seen = arts_seen or art
		out.append({"kind": "card", "i": i, "y": y, "h": ROW_H})
		y += ROW_H + ROW_GAP
	_content_h = y
	return out


func _card_rect(it: Dictionary, v: Rect2) -> Rect2:
	return Rect2(v.position.x + RIM, v.position.y + float(it["y"]) - _scroll, COL_W, ROW_H)


## 左列第 i 条现在在哪（设计稿坐标，含滚动）：点它按这个判
func _preset_rect(i: int) -> Rect2:
	var v := _col_view()
	for it: Dictionary in _roster_items(_left_entries()):
		if str(it["kind"]) == "card" and int(it["i"]) == i:
			return _card_rect(it, v)
	return Rect2()


func _max_scroll() -> float:
	return maxf(_content_h - _col_view().size.y, 0.0)


## 列头右边的翻页钮：0 = 往上，1 = 往下
func _pager_rect(k: int) -> Rect2:
	return Rect2(_xl + SIDE + COL_W - 116.0 + 58.0 * float(k), _band() + 10.0, 58.0, 58.0)


func _init_roster() -> void:
	var left := _left_entries()
	var first := -1
	for i in left.size():
		var cur := _entry_cur(left, i)
		_rcur[i] = cur
		if cur and first < 0:
			first = i
	_roster_items(left)
	if first >= 0:
		_focus_entry(first)
		_scroll = _scroll_to


## 把第 i 条滚到看得见（连它上面的小标题一起）
func _focus_entry(i: int) -> void:
	var v := _col_view()
	for it: Dictionary in _roster_items(_left_entries()):
		if str(it["kind"]) == "card" and int(it["i"]) == i:
			var top := float(it["y"]) - LAB_H
			var bot := float(it["y"]) + ROW_H + ROW_GAP
			if top < _scroll_to:
				_scroll_to = top
			elif bot > _scroll_to + v.size.y:
				_scroll_to = bot - v.size.y
			_scroll_to = clampf(_scroll_to, 0.0, _max_scroll())
			return


func _page_roster(k: int) -> void:
	_scroll_to = clampf(_scroll_to + (ROW_H + ROW_GAP) * 3.0 * (1.0 if k == 1 else -1.0), 0.0, _max_scroll())
	_pager_hot = k
	_pager_t = 0.16
	Sfx.play("ui_click", -10.0, 1.15)


func _tap_roster(p: Vector2) -> void:
	var left := _left_entries()
	for i in left.size():
		if _preset_rect(i).has_point(p):
			var e: Array = left[i]
			if str(e[0]) == "starter":
				sel_art = ""
				_apply_preset(_presets[int(e[1])])
			else:
				_tap_art(str(e[1]))
			_rpop[i] = 1.0
			return


func _tick_roster(dt: float) -> void:
	var left := _left_entries()
	var newest := -1
	for i in left.size():
		var cur := _entry_cur(left, i)
		if cur and not bool(_rcur.get(i, false)):
			_rpop[i] = 1.0
			newest = i
		_rcur[i] = cur
	for k: Variant in _rpop.keys():
		_rpop[k] = maxf(float(_rpop[k]) - dt * 3.2, 0.0)
	_roster_items(left)
	if newest >= 0 and _rdrag.is_empty():
		_focus_entry(newest)
	var ms := _max_scroll()
	_scroll_to = clampf(_scroll_to, 0.0, ms)
	if _rdrag.is_empty() or not bool(_rdrag.get("moved", false)):
		_scroll = lerpf(_scroll, _scroll_to, 1.0 - exp(-14.0 * dt))
	_scroll = clampf(_scroll, 0.0, ms)
	if _pager_t > 0.0:
		_pager_t -= dt
		if _pager_t <= 0.0:
			_pager_hot = -1


# ------------------------------------------------------------------ 位置

## 上面那条黑的上沿：窗口比 16:9 高的时候往下让一点，和 mt_page 一样
func _head_y() -> float:
	return _yt * 0.88


## 中间那张纸从哪儿开始
func _band() -> float:
	return _head_y() + HEAD_H


## 露出台子的那扇窗
func _win() -> Rect2:
	var a := Vector2(_xl + SIDE + COL_W + COL_PAD, _band())
	return Rect2(a, Vector2(_xr - SIDE - XS_W - COL_PAD, DOCK_TOP) - a)


func _back_c() -> Vector2:
	return Vector2(_xl + SIDE + 28.0, _head_y() + 48.0)


func _shut_c() -> Vector2:
	return Vector2(_xr - SIDE - 28.0, _head_y() + 48.0)


## 按在哪颗圆钮上
func _end_at(p: Vector2) -> String:
	for q: Array in [["back", _back_c()], ["shut", _shut_c()]]:
		if Rect2((q[1] as Vector2) - Vector2(36.0, 36.0), Vector2(72.0, 72.0)).has_point(p):
			return q[0]
	return ""


func _title_box() -> Rect2:
	return Rect2(_xl + SIDE + 84.0, _head_y() + 30.0, K.width("排魔法", 28), 36.0)


func _tab_rect(i: int) -> Rect2:
	return Rect2(_xr - SIDE - 84.0 - TAB_W * float(3 - i), _head_y() + 19.0, TAB_W, 58.0)


## 四个数，夹在名字和页签中间
func _stat_rect(k: int) -> Rect2:
	var x := _title_box().end.x + 44.0
	var w := minf((_tab_rect(0).position.x - 24.0 - x) * 0.25, 190.0)
	return Rect2(x + w * float(k), _head_y() + 30.0, w - 14.0, 36.0)


## 右列列头上「界面让开」的眼睛，和左边的翻页钮一排
func _eye_c() -> Vector2:
	return Vector2(_xr - SIDE - 29.0, _band() + 39.0)


func _xslot_rect(i: int) -> Rect2:
	return Rect2(_xr - SIDE - XS_W, _band() + COL_HEAD + float(i) * (XS_H + XS_GAP), XS_W, XS_H)


func _xslot_c(i: int) -> Vector2:
	return _xslot_rect(i).get_center()


## 十格铺满两边留空之间：宽屏上跟着变宽
func _slot_rect(i: int) -> Rect2:
	var n := float(FjDefs.SLOT_MAX)
	var w := (_xr - _xl - SIDE * 2.0 - SLOT_GAP * (n - 1.0)) / n
	return Rect2(_xl + SIDE + (w + SLOT_GAP) * float(i), SLOT_Y - SLOT_H * 0.5, w, SLOT_H)


func _slot_c(i: int) -> Vector2:
	return _slot_rect(i).get_center()


func _tray_n() -> int:
	return FjRules.ORDER.size() if tab == 1 else _tray_ids.size()


## 手里的第 j 张。格子多宽按最满的「魔法」页算，换页签时大小不变
func _tray_rect(j: int) -> Rect2:
	var n := float(_tray_a.size())
	var w := (_xr - _xl - SIDE * 2.0 - TRAY_SEP - TRAY_GAP * (n - 1.0)) / n
	var x := _xl + SIDE + (w + TRAY_GAP) * float(j)
	if tab == 0 and j >= FjDefs.SPELL_ORDER.size():
		x += TRAY_SEP
	return Rect2(x, TRAY_Y - TRAY_H * 0.5, w, TRAY_H)


func _tray_c(j: int) -> Vector2:
	return _tray_rect(j).get_center()


func _to_design(p: Vector2) -> Vector2:
	return (p - _off) / _k


func _slot_at(p: Vector2) -> int:
	for i in FjDefs.SLOT_MAX:
		if _slot_rect(i).grow_individual(SLOT_GAP * 0.5, 10.0, SLOT_GAP * 0.5, 10.0).has_point(p):
			return i
	return -1


func _tray_at(p: Vector2) -> int:
	for j in _tray_n():
		if _tray_rect(j).grow_individual(TRAY_GAP * 0.5, 10.0, TRAY_GAP * 0.5, 10.0).has_point(p):
			return j
	return -1


## 学会绝招的题字：窗的左上，那儿是空水面，别盖住正在演的
func _reveal_box() -> Rect2:
	var v := _win()
	return Rect2(v.position + Vector2(28.0, 24.0), Vector2(maxf(K.width(FjArts.name_of(str(_reveal.get("id", ""))), 46), 150.0) + 84.0, 132.0))


# ------------------------------------------------------------------ 输入

func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _gui_input(e: InputEvent) -> void:
	if _closing:
		return
	if e is InputEventKey and e.is_pressed():
		var kc := (e as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			close()
			accept_event()
			return
		if kc == KEY_H and not e.is_echo():
			_toggle_ui()
			accept_event()
			return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		var p := _to_design(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			# 滚轮在名册上 = 翻一张
			if mb.pressed and not ui_off and _col_view().has_point(p):
				var dir := 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1.0
				_scroll_to = clampf(_scroll_to + (ROW_H + ROW_GAP) * dir, 0.0, _max_scroll())
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.canceled:      # 系统把这一下收走了（来电、切出去）：当没按过
			_drag = {}
			_rdrag = {}
			_down = ""
		elif mb.pressed:
			_press(p)
		else:
			_release(p)
		accept_event()
	elif e is InputEventMouseMotion:
		var p := _to_design((e as InputEventMouseMotion).position)
		if not ui_off:
			if not _rdrag.is_empty():
				# 在名册上划：过了 10 像素就算滚（松手不再当点）
				var dy := p.y - (_rdrag["start"] as Vector2).y
				if absf(dy) > 10.0:
					_rdrag["moved"] = true
				if bool(_rdrag["moved"]):
					_scroll = clampf(float(_rdrag["s0"]) - dy, 0.0, _max_scroll())
					_scroll_to = _scroll
			_hover_slot = _slot_at(p)
			if not _drag.is_empty():
				_drag["pos"] = p
				if p.distance_to(_drag["start"] as Vector2) > 12.0:
					_drag["moved"] = true
		accept_event()


func _press(p: Vector2) -> void:
	if p.distance_to(_eye_c()) <= 36.0:
		_toggle_ui()
		return
	if ui_off:
		return          # 界面收着：别的都点不着
	_reveal = {}
	_down = _end_at(p)
	if _down != "":
		return
	# 名册：翻页钮；卡片松手才算点（按下去还可能是在划）
	for k in 2:
		if _pager_rect(k).has_point(p):
			_page_roster(k)
			return
	if _col_view().has_point(p):
		_rdrag = {"start": p, "s0": _scroll, "moved": false}
		return
	for k in 3:
		if _tab_rect(k).has_point(p):
			var i := int(TAB_ORDER[k])
			if tab != i:
				tab = i
				_tray_ids = _tray_b if tab == 2 else _tray_a
				_tray_t = 0.0
				Sfx.play("ui_tab", -8.0)
			return
	for i in x_slots:
		if _xslot_rect(i).has_point(p):
			if i < xinfa.size():
				sel = "x:" + str(xinfa[i])
				sel_art = ""
				xinfa.remove_at(i)
				_recompile()
				Sfx.play("ui_slot_out", -8.0, 0.95)
			elif tab != 1:
				tab = 1
				_tray_t = 0.0
			return
	for i in range(x_slots, int(FjRules.SLOTS.max())):
		if _xslot_rect(i).has_point(p):
			_say("%s多给这一格" % _xinfa_realm(i))
			return
	var s := _slot_at(p)
	if s >= n_slots:
		_say("%s多给这一格" % _slot_realm(s))
		return
	if s >= 0 and str(chain[s]) != "":
		_drag = {"id": str(chain[s]), "from": s, "pos": p, "start": p, "moved": false}
		sel = str(chain[s])
		sel_art = ""
		return
	var j := _tray_at(p)
	if j >= 0:
		sel_art = ""
		if tab == 1:
			_tap_xinfa(str(FjRules.ORDER[j]))
			return
		_drag = {"id": str(_tray_ids[j]), "from": -1, "pos": p, "start": p, "moved": false}
		sel = str(_tray_ids[j])


func _release(p: Vector2) -> void:
	if _down != "":
		if _end_at(p) == _down:
			if _down == "shut":      # 叉 = 全关掉，直接回大厅；返回和 Esc 才退回来的那一页
				next = ""
			close()
		_down = ""
		return
	if not _rdrag.is_empty():
		var rd := _rdrag
		_rdrag = {}
		if not bool(rd["moved"]):
			_tap_roster(p)
		return
	if _drag.is_empty():
		return
	var d := _drag
	_drag = {}
	var id := str(d["id"])
	var from := int(d["from"])
	if not bool(d["moved"]):
		# 点一下
		if from >= 0:
			_take(from)
		else:
			var e := _first_empty()
			if e >= 0:
				_put(e, id)
			else:
				_shake = 1.0
				_say("格子满了，先取下一张")
				Sfx.play("ui_deny", -10.0)
		return
	var s := _slot_at(p)
	if s >= 0 and s < n_slots:
		if from >= 0:
			var other := str(chain[s])
			chain[s] = id
			chain[from] = other
			_pop[s] = 1.0
			_pop[from] = 0.6
			_recompile()
			Sfx.play("ui_slot_in", -8.0)
		else:
			_put(s, id)
	elif from >= 0:
		_take(from)       # 拖出去 = 取下


# ------------------------------------------------------------------ 每帧

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	# 进场从载入页开始收的那一刻算（盖着的时候演了也看不见）
	if _age < 0.0:
		if not is_instance_valid(_veil) or not bool(_veil.call("covering")):
			_age = 0.0
	else:
		_age += dt
	_tray_t += dt
	_ui = move_toward(_ui, 0.0 if ui_off else 1.0, dt * 3.6)
	_tab_v = lerpf(_tab_v, float(TAB_ORDER.find(tab)), 1.0 - exp(-22.0 * dt))
	for i in _pop.size():
		_pop[i] = maxf(float(_pop[i]) - dt * 4.0, 0.0)
		_lit[i] = maxf(float(_lit[i]) - dt * 2.2, 0.0)
	for k in 4:
		_stat_pop[k] = maxf(float(_stat_pop[k]) - dt * 3.4, 0.0)
	if not _reveal.is_empty():
		_reveal["t"] = float(_reveal["t"]) + dt
		if float(_reveal["t"]) > 3.2:
			_reveal = {}
	_shake = maxf(_shake - dt * 3.5, 0.0)
	if _note_t > 0.0:
		_note_t -= dt
		if _note_t <= 0.0:
			_note = ""
	# 数字滚过去
	var kk := 1.0 - exp(-10.0 * dt)
	_power = lerpf(_power, float(comp.get("power", 0.0)), kk)
	_mp_show = lerpf(_mp_show, float(comp.get("mp", 0.0)), kk)
	_time_show = lerpf(_time_show, float(comp.get("time", 0.0)), kk)
	if _real >= 0.0:
		_real_show = lerpf(_real_show, _real, 1.0 - exp(-8.0 * dt))
	_tick_roster(dt)
	_place()
	_repaint()


## 依据变了的块才重画
func _repaint() -> void:
	for b: Array in _bits:
		_touch(b, [_rev, (b[1] as Callable).call() if (b[1] as Callable).is_valid() else 0])


func _touch(b: Array, now: Array) -> void:
	var h := hash(now)
	if b[2] is int and int(b[2]) == h:
		return
	b[2] = h
	(b[0] as Control).queue_redraw()


## 说明行用到的
func _of_info() -> Variant:
	return [sel, sel_art, _note, _note_ok, FjStore.own_count(sel) if sel != "" and not sel.begins_with("x:") else 0, FjStore.own_all(),
			sel_art != "" and FjStore.knows(sel_art), sel_art != "" and FjStore.has_hint(sel_art)]


## 手里的牌用到的（张数会被联机快照改）
func _of_tray() -> Variant:
	var own: Array = []
	if tab != 1:
		for id: Variant in _tray_ids:
			own.append(FjStore.own_count(str(id)))
	return [tab, sel, xinfa, _owned, chain, own, FjStore.own_all()]


## 名册上每一道神通：悟了 / 有残谱 / 没见过
func _known_marks() -> Array:
	var out: Array = []
	for id: String in FjArts.ORDER:
		out.append(2 if FjStore.knows(id) else (1 if FjStore.has_hint(id) else 0))
	return out


## 进场：揭幕后 delay 秒开始、0.42 秒走完（0 → 1，带过冲）；还盖着 = 0
func _ent(delay: float) -> float:
	return M.ob((_age - delay) / 0.42, 1.2) if _age >= 0.0 else 0.0


# ------------------------------------------------------------------ 画

## 选中的格子外面那一圈
func _ring(pen: HK.Pen, r: Rect2) -> void:
	K.soft(pen, Rect2(r.position + Vector2(-3.0, -3.0), r.size + Vector2(10.0, 11.0)), K.HOT, K.SOFT + 5.0)
	K.soft(pen, r.grow(5.0), K.GO, K.SOFT + 5.0)


## 一格，和备战里那十格一个样：上面图、下面名字。st：have 有 / empty 空着 / lock 没开 / none 黑底上还没有的。art = 图多大，a = 图多淡
func _tile(pen: HK.Pen, r: Rect2, st: String, on: bool, id: String, nm: String, art: float, a := 1.0) -> void:
	if on:
		_ring(pen, r)
	var face: Color = MAGIC if on else {"have": K.PANEL, "empty": K.HEAD, "lock": OFF, "none": DIM}[st]
	K.soft(pen, r, face)
	var c := Vector2(r.get_center().x, r.position.y + (r.size.y - 26.0) * 0.5 + maxf(r.size.y - 112.0, 0.0) * 0.6)
	var ink := K.INK_SUB
	match st:
		"empty":
			for d: Vector2 in [Vector2(14.0, 0.0), Vector2(0.0, 14.0)]:
				pen.draw_line(c - d, c + d, K.GONE, 6.0)
		"lock":
			K.icon(pen, "lock", c, 32.0, K.GONE, face)
		_:
			_token(pen, c, art, id, a)
			ink = Color.WHITE if on or st == "have" else K.TXT_SUB
			if a < 1.0 and st == "have":
				ink = K.TXT_SUB
	K.fit(pen, nm, c.x, r.end.y - 19.0, 21, r.size.x - 10.0, ink, 1)


## 格子左上角的小牌子：第几格 / 还剩几张
func _chip(pen: HK.Pen, at: Vector2, s: String, face: Color, ink := K.INK) -> void:
	var w := maxf(K.width(s, 19) + 16.0, 28.0)
	K.soft(pen, Rect2(at, Vector2(w, 27.0)), face, 9.0)
	K.flat(pen, s, at.x + w * 0.5, at.y + 13.5, 19, ink, 1)


## 一张牌的图，s = 边长。魔法本身比修饰大一圈
func _token(pen: HK.Pen, c: Vector2, s: float, id: String, a := 1.0) -> void:
	pen.icon(_mod_tex(id), c, s * (1.08 if FjDefs.is_spell(id) else 1.0), Color(1.0, 1.0, 1.0, a))


static var _mod_texs := {}
static var _icon_users := 0


# 试诀台与背包过渡可以重叠，最后一张法诀页退树才卸下图标，不能把仍在绘制的另一页变成冷加载。
func _enter_tree() -> void:
	_icon_users += 1


func _exit_tree() -> void:
	_give_back()
	_icon_users -= 1
	if _icon_users == 0:
		_mod_texs.clear()


## 修饰的图标（没有图的退回圆钱 + 字）
static func _mod_tex(id: String) -> Texture2D:
	if not _mod_texs.has(id):
		var p := "res://assets/fajue/drops/%s.png" % id
		# 2026-12-09 美术交了法术（飞剑 / 玄冰锥）和十二条心法的图（同目录、同名），也走这里
		var ok := FjDefs.is_mod(id) or FjDefs.is_spell(id) or FjRules.XINFA.has(id)
		_mod_texs[id] = (load(p) as Texture2D) if (ok and ResourceLoader.exists(p)) else null
	return _mod_texs[id]


# ---------- 上面那条黑 ----------

func _draw_head(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	K.box(pen, Rect2(_x0 - 90.0, _yt - 400.0, W - _x0 * 2.0 + 180.0, _band() - _yt + 400.0), K.BLACK)
	var t := _title_box()
	K.flat(pen, "排魔法", t.position.x, t.get_center().y, 28)
	var seg := _tab_rect(0).merge(_tab_rect(2))
	pen.poly(Cap.rr(seg, 999.0), K.WIRE)
	pen.poly(Cap.rr(seg.grow(-2.0), 999.0), K.BLACK)


func _draw_mark(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	K.plate(pen, K.tilt(Rect2(6.0, 0.0, sz.x - 12.0, sz.y), 999.0, 0.16), K.GO, K.HOT, Vector2(4.0, 4.0))


func _draw_tabs(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	for k in 3:
		var i := int(TAB_ORDER[k])
		var c := _tab_rect(k).get_center()
		K.flat(pen, str(TAB_NAMES[i]), c.x, c.y, 25, K.INK if tab == i else K.TXT_SUB, 1)


func _draw_ends(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	for q: Array in [["back", _back_c()], ["shut", _shut_c()]]:
		pen.circle(q[1], 28.0, K.WIRE)
		pen.circle(q[1], 26.0, Color("2c2f38") if _down == q[0] else K.BLACK)
	var b := _back_c()
	pen.draw_polyline(PackedVector2Array([b + Vector2(5.0, -10.0), b + Vector2(-5.0, 0.0), b + Vector2(5.0, 10.0)]), Color.WHITE, 5.0)
	var x := _shut_c()
	pen.draw_line(x + Vector2(-8.0, -8.0), x + Vector2(8.0, 8.0), Color.WHITE, 4.5)
	pen.draw_line(x + Vector2(8.0, -8.0), x + Vector2(-8.0, 8.0), Color.WHITE, 4.5)


func _stat_items() -> Array:
	return [["威力", "%.1f" % _power, ""], ["能量", "%.0f" % _mp_show, ""], ["一轮", "%.1f" % _time_show, "秒"],
			["实测", ("%.1f" % _real_show) if _real >= 0.0 else "—", ""]]


## 四个数。变了的那个先亮成黄的再退回白
func _draw_stats(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var items := _stat_items()
	for k in 4:
		var it: Array = items[k]
		var r := _stat_rect(k)
		var y := r.get_center().y
		var x := r.position.x + K.flat(pen, it[0], r.position.x, y + 1.0, 21, K.TXT_SUB) + 10.0
		var uw := K.width(it[2], 21) + 6.0 if it[2] != "" else 0.0
		x += K.fit(pen, it[1], x, y, 28, r.end.x - x - uw, Color.WHITE.lerp(K.GO, float(_stat_pop[k])))
		K.flat(pen, it[2], x + 6.0, y + 1.0, 21, K.TXT_SUB)


## 右列列头上的眼睛；界面让开以后上面划一道
func _draw_eye(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	var c := sz * 0.5
	pen.circle(c, 24.0, K.WIRE)
	pen.circle(c, 22.0, K.BLACK)
	K.icon(pen, "eye", c, 30.0, Color.WHITE, K.BLACK)
	if ui_off:
		var d := Vector2(10.5, 10.5)
		pen.draw_line(c - d + Vector2(2.5, -2.5), c + d + Vector2(2.5, -2.5), K.BLACK, 4.0)
		pen.draw_line(c - d, c + d, Color.WHITE, 4.0)


# ---------- 左列 ----------

## 左边那片纸：列头、翻页钮；窗的左上角在这儿磨圆
func _draw_left(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var win := _win()
	var y := win.position.y
	K.box(pen, Rect2(_x0 - 90.0, y, win.position.x - _x0 + 90.0, DOCK_TOP - y + 40.0), PAPER)
	K.bite(pen, Vector2(_x0, y), 0, K.SHEET, K.BLACK)
	K.bite(pen, win.position, 0, K.SHEET, PAPER)
	K.flat(pen, "现成的", _xl + SIDE, y + 39.0, 26, K.INK)
	var ms := _max_scroll()
	for k in 2:
		var c := _pager_rect(k).get_center()
		var idle := _scroll_to <= 0.5 if k == 0 else _scroll_to >= ms - 0.5
		var h := Vector2(8.0, 4.5 if k == 0 else -4.5)
		pen.circle(c, 22.0, OFF if idle else (Color("2c2f38") if _pager_hot == k else K.BLACK))
		pen.draw_polyline(PackedVector2Array([c + Vector2(-h.x, h.y), c - Vector2(0.0, h.y), c + h]), K.GONE if idle else Color.WHITE, 4.5)


## 左列的条子（开着裁剪，坐标从裁剪框左上角算起）
func _draw_roster(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	var left := _left_entries()
	var v := Rect2(Vector2.ZERO, sz)
	for it: Dictionary in _roster_items(left):
		var r := _card_rect(it, v)
		if r.end.y < -RIM or r.position.y > sz.y + RIM:
			continue
		if str(it["kind"]) == "card":
			_draw_entry(pen, r, int(it["i"]), left[int(it["i"])])
			continue
		var y := r.position.y + LAB_H * 0.5
		K.flat(pen, str(it["t"]), r.position.x, y, 21, K.INK_SUB)
		if str(it["t"]) == "绝招":
			var ids := left.filter(func(e: Array) -> bool: return str(e[0]) == "art")
			K.flat(pen, "%d／%d" % [ids.filter(func(e: Array) -> bool: return FjStore.knows(str(e[1]))).size(), ids.size()], r.end.x, y, 21, K.INK_SUB, 2)


## 上下还有的那头，条子慢慢淡进纸里，别一刀切平
func _draw_fade(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var v := _col_view()
	if _scroll > 1.0:
		K.box(pen, Rect2(v.position, Vector2(v.size.x, 26.0)), PAPER, Color(PAPER, 0.01))
	if _scroll < _max_scroll() - 1.0:
		K.box(pen, Rect2(v.position.x, v.end.y - 26.0, v.size.x, 27.0), Color(PAPER, 0.0), PAPER)


## 一条：左边名字、右边这一套要的牌。没学会的只露出一半（问号），见都没见过的是灰的
func _draw_entry(pen: HK.Pen, r: Rect2, i: int, e: Array) -> void:
	var nm := "？？？"
	var ids: Array = []
	var hidden: Array = []
	var known := true
	if str(e[0]) == "starter":
		nm = str((_presets[int(e[1])] as Array)[0])
		ids = (_presets[int(e[1])] as Array)[1]
	else:
		var id := str(e[1])
		known = FjStore.knows(id)
		if known:
			nm = FjArts.name_of(id)
			ids = FjArts.pieces(id)
		elif FjStore.has_hint(id):
			nm = "半张配方"
			ids = FjArts.pieces(id)
			hidden = range(ids.size()).filter(func(k: int) -> bool: return not (FjArts.ARTS[id]["hint"] as Array).has(k))
	r = r.grow(-3.0 * sin(float(_rpop.get(i, 0.0)) * PI))
	var on := bool(_rcur.get(i, false))
	if on:
		_ring(pen, r)
	var y := r.get_center().y
	K.soft(pen, r, MAGIC if on else (OFF if ids.is_empty() else K.PANEL))
	if ids.is_empty():
		K.flat(pen, nm, r.position.x + 16.0, y, 23, Color.WHITE if on else K.INK_SUB)
		return
	var x := r.position.x + 16.0 + K.flat(pen, nm, r.position.x + 16.0, y, 23, Color.WHITE if known or on else K.TXT_SUB) + 10.0
	var s := minf((r.end.x - 10.0 - x) / float(ids.size()), 36.0)
	for k in ids.size():
		_piece(pen, Vector2(r.end.x - 10.0 - s * (float(ids.size() - k) - 0.5), y), s, "" if hidden.has(k) else str(ids[k]))


## 配方里的一张；id 空着 = 还没露出来
func _piece(pen: HK.Pen, c: Vector2, s: float, id: String) -> void:
	if id != "":
		_token(pen, c, s, id)
		return
	K.soft(pen, Rect2(c - Vector2(s, s) * 0.42, Vector2(s, s) * 0.84), K.WIRE, s * 0.24)
	K.flat(pen, "?", c.x, c.y, maxi(int(s * 0.62), 18), Color.WHITE, 1)


# ---------- 右列 ----------

## 右边那片纸：三格被动
func _draw_right(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var win := _win()
	var y := win.position.y
	var x1 := W - _x0
	K.box(pen, Rect2(win.end.x, y, x1 - win.end.x + 90.0, DOCK_TOP - y + 40.0), PAPER)
	K.bite(pen, Vector2(x1, y), 1, K.SHEET, K.BLACK)
	K.bite(pen, Vector2(win.end.x, y), 1, K.SHEET, PAPER)
	K.flat(pen, "被动", _xr - SIDE - XS_W, y + 39.0, 26, K.INK)
	for i in int(FjRules.SLOTS.max()):
		var r := _xslot_rect(i)
		if i < xinfa.size():
			_tile(pen, r, "have", sel == "x:" + str(xinfa[i]), str(xinfa[i]), str(FjRules.XINFA[xinfa[i]]["name"]), 66.0)
		elif i < x_slots:
			_tile(pen, r, "empty", false, "", "空着", 0.0)
		else:
			_tile(pen, r, "lock", false, "", _xinfa_realm(i), 0.0)


# ---------- 学会绝招 ----------

func _draw_word(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	K.plate(pen, Cap.rr(Rect2(0.0, 26.0, sz.x - 6.0, sz.y - 32.0), K.SHEET), K.BLACK, K.HOT, Vector2(6.0, 6.0))
	K.btn(pen, Rect2(26.0, 0.0, K.width("学会新绝招", 23) + 48.0, 46.0), "学会新绝招", 23, "go")
	K.flat(pen, FjArts.name_of(str(_reveal.get("id", ""))), (sz.x - 6.0) * 0.5, 84.0, 46, Color.WHITE, 1)


# ---------- 下面 ----------

## 说明和十格底下的纸、牌底下的黑；窗的两个下角、纸的两个下角在这儿磨圆
func _draw_dock(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var win := _win()
	var w := W - _x0 * 2.0
	K.box(pen, Rect2(_x0, DOCK_TOP, w, FOOT_TOP - DOCK_TOP), PAPER)
	K.box(pen, Rect2(_x0, FOOT_TOP, w, H - FOOT_TOP + 400.0), K.BLACK)
	K.bite(pen, Vector2(win.position.x, DOCK_TOP), 3, K.SHEET, PAPER)
	K.bite(pen, Vector2(win.end.x, DOCK_TOP), 2, K.SHEET, PAPER)
	K.bite(pen, Vector2(_x0, FOOT_TOP), 3, K.SHEET, K.BLACK)
	K.bite(pen, Vector2(_x0 + w, FOOT_TOP), 2, K.SHEET, K.BLACK)


## 说明行现在写什么：[[字, 字号, 颜色, 左缘, 宽], …] 和 [[配方里的第几张的中心, id], …]。名字、一句话从左往右排，数靠右
func _info_layout() -> Array:
	var x0 := _xl + SIDE
	var x1 := _xr - SIDE
	var nm := ""
	var tip := ""
	var cost := ""
	var ps: Array = []
	if _note != "":
		return [[[_note, 22, Color.WHITE if _note_ok else K.INK, x0 + 20.0, K.width(_note, 22)]], []]
	if sel_art != "":
		if FjStore.knows(sel_art):
			nm = FjArts.name_of(sel_art)
			tip = str(FjArts.ARTS[sel_art]["tip"])
		elif FjStore.has_hint(sel_art):
			nm = "半张配方"
			ps = FjArts.pieces(sel_art)
		else:
			tip = "这一招的配方还没找到"
	elif sel.begins_with("x:"):
		nm = str(FjRules.XINFA[sel.substr(2)]["name"])
		tip = str(FjRules.XINFA[sel.substr(2)]["tip"])
	elif sel == "":
		tip = "修饰只管它右边最近的那张魔法"
	else:
		nm = str(FjDefs.info(sel).get("name", ""))
		tip = str(FjDefs.info(sel).get("tip", ""))
		cost = _cost_text(sel)
		var own := FjStore.own_count(sel)
		if own <= 0:
			tip = "还没拿到：" + tip
		elif not FjStore.own_all():
			cost = "有 %d 张 · " % own + cost
	var runs: Array = []
	var x := x0
	if nm != "":
		runs.append([nm, 28, K.INK, x, K.width(nm, 28)])
		x += K.width(nm, 28) + 18.0
	if cost != "":
		x1 -= K.width(cost, 21)
		runs.append([cost, 21, K.INK_SUB, x1, K.width(cost, 21)])
	if tip != "":
		var fs := VK.fit_fs(Cap.font(), tip, 23, x1 - x - 24.0, 18)
		runs.append([tip, fs, K.INK_SUB, x, K.width(tip, fs)])
	var tokens: Array = []
	for k in ps.size():
		tokens.append([Vector2(x + 20.0 + 46.0 * float(k), INFO_Y), str(ps[k]) if (FjArts.ARTS[sel_art]["hint"] as Array).has(k) else ""])
	return [runs, tokens]


func _draw_info(pen: HK.Pen, _sz: Vector2, _c: K.Cell) -> void:
	var lay := _info_layout()
	for r: Array in lay[0]:
		if _note != "":
			K.soft(pen, Rect2(float(r[3]) - 20.0, INFO_Y - 20.0, float(r[4]) + 40.0, 40.0), K.ACC if _note_ok else K.HOT, 20.0)
		K.flat(pen, r[0], r[3], INFO_Y, r[1], r[2])
	for t: Array in lay[1]:
		if str(t[1]) != "":
			K.soft(pen, Rect2((t[0] as Vector2) - Vector2(20.0, 20.0), Vector2(40.0, 40.0)), K.PANEL, 10.0)
		_piece(pen, t[0], 40.0, t[1])


## 拖着东西悬在哪一格上
func _slot_hov() -> int:
	return _hover_slot if bool(_drag.get("moved", false)) and _hover_slot < n_slots else -1


## 十格 + 底下的横条：哪几格是一发。放得出绝招的那几格镶橙边，橙条上写着招名；能量不够的条是红的，写着差多少
func _draw_chain(pen: HK.Pen, _sz: Vector2, c: K.Cell) -> void:
	var dead: Dictionary = comp.get("dead", {})
	var over: Dictionary = comp.get("over", {})
	var units: Array = comp.get("units", [])
	var hov := _slot_hov()
	for un: Dictionary in units:
		if str(un.get("art", "")) != "":
			for i: int in un["slots"]:
				K.soft(pen, _slot_rect(i).grow(4.0), K.HOT, K.SOFT + 4.0)
	for i in FjDefs.SLOT_MAX:
		var r := _slot_rect(i)
		var id := str(chain[i]) if i < n_slots else ""
		if bool(_drag.get("moved", false)) and int(_drag["from"]) == i:
			id = ""      # 正拖着走的这一张不在原地画
		if i >= n_slots:
			_tile(pen, r, "lock", false, "", _slot_realm(i), 0.0)
		elif id == "":
			_tile(pen, r, "empty", i == hov, "", "空着", 0.0)
		else:
			_tile(pen, r, "have", i == hov, id, str(FjDefs.info(id).get("name", id)), 60.0 * (1.0 + 0.16 * sin(float(_pop[i]) * PI)),
					0.4 if dead.has(i) or over.has(i) else 1.0)
	pen.flush(c)      # 牌子要压在图上面
	for i in FjDefs.SLOT_MAX:
		_chip(pen, _slot_rect(i).position + Vector2(8.0, 8.0), str(i + 1), K.HEAD if i < n_slots and str(chain[i]) != "" else K.ROW_A)
	for k in units.size():
		var un: Dictionary = units[k]
		var art := str(un.get("art", ""))
		if not (un["slots"] as Array).is_empty():
			_unit(pen, un["slots"], FjArts.name_of(art) if art != "" else "第 %d 发" % (k + 1), K.HOT if art != "" else K.ACC, K.INK if art != "" else Color.WHITE)
	for oi: Dictionary in comp.get("over_info", []):
		if not (oi["slots"] as Array).is_empty():
			_unit(pen, oi["slots"], "差 %d 能量" % ceili(float(oi["mp"]) - float(rules.get("mp_cap"))), VK.RED, Color.WHITE)


## 一发底下的横条，中间一颗胶囊写字
func _unit(pen: HK.Pen, slots: Array, s: String, col: Color, ink: Color) -> void:
	var a := _slot_rect(int(slots[0]))
	var b := _slot_rect(int(slots[-1]))
	var y := a.end.y + 19.0
	K.soft(pen, Rect2(a.position.x + 8.0, y - 3.0, b.end.x - a.position.x - 16.0, 6.0), col, 3.0)
	var w := K.width(s, 20) + 28.0
	var cx := (a.position.x + b.end.x) * 0.5
	K.soft(pen, Rect2(cx - w * 0.5, y - 14.0, w, 28.0), col, 14.0)
	K.flat(pen, s, cx, y, 20, ink, 1)


## 台上放到这一格那一发：亮一圈（只改透明度）
func _draw_glow(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	pen.outline(Cap.rr(Rect2(Vector2.ZERO, sz).grow(2.0), K.SOFT + 2.0), K.ACC_L, 5.0)


## 手里的牌。选中的最后画：那圈黄边会压到旁边那张
func _draw_tray(pen: HK.Pen, _sz: Vector2, c: K.Cell) -> void:
	var ids: Array = FjRules.ORDER if tab == 1 else _tray_ids
	var at := ids.find(sel.trim_prefix("x:")) if (tab == 1) == sel.begins_with("x:") else -1
	var order := range(ids.size())
	if at >= 0:
		order.erase(at)
		order.append(at)
	for j: int in order:
		var id := str(ids[j])
		var have := _owned.has(id) if tab == 1 else FjStore.own_count(id) > 0
		var a := 1.0 if have else 0.35
		if have and tab != 1 and _avail(id) <= 0:
			a = 0.55      # 有，都排上了
		_tile(pen, _tray_rect(j), "have" if have else "none", j == at, id, str((FjRules.XINFA[id] if tab == 1 else FjDefs.info(id))["name"]), 68.0, a)
	pen.flush(c)
	for j in ids.size():
		var r := _tray_rect(j)
		if tab == 1:
			if xinfa.has(ids[j]):
				K.check(pen, Vector2(r.end.x - 18.0, r.position.y + 18.0), 11.0)
		elif FjStore.own_count(str(ids[j])) > 0 and not FjStore.own_all():
			var n := maxi(_avail(str(ids[j])), 0)
			_chip(pen, r.position + Vector2(6.0, 6.0), "×%d" % n, K.HEAD if n > 0 else K.WIRE, K.INK if n > 0 else K.TXT_SUB)


## 拖着走的那一张
func _draw_top(pen: HK.Pen, sz: Vector2, _c: K.Cell) -> void:
	var r := Rect2(Vector2.ZERO, sz)
	_ring(pen, r)
	K.soft(pen, r, MAGIC)
	_token(pen, sz * 0.5, 74.0, str(_drag.get("id", "")))


# ------------------------------------------------------------------ 自检：各块界面占的框

## 现在画面上每一块界面占的框（设计稿坐标，按落定以后的位置算）：[[标签, Rect2], …]。
## 自检拿它查「有没有两块压在一起 / 有没有哪块伸到屏幕外」。新加一块界面记得也登记到这儿
func ui_boxes() -> Array:
	var out: Array = []
	for q: Array in [["返回", _back_c(), 28.0], ["叉", _shut_c(), 28.0], ["眼睛", _eye_c(), 24.0]]:
		out.append([q[0], Rect2((q[1] as Vector2) - Vector2(q[2], q[2]), Vector2(q[2], q[2]) * 2.0)])
	out.append(["名字", _title_box()])
	for k in 4:
		out.append(["数值%d" % k, _stat_rect(k)])
	for i in 3:
		out.append(["页签%d" % i, _tab_rect(i)])
	out.append(["左列", _col_view()])
	for k in 2:
		out.append(["翻页%d" % k, _pager_rect(k)])
	for i in int(FjRules.SLOTS.max()):
		out.append(["被动%d" % i, _xslot_rect(i)])
	var lay := _info_layout()
	for r: Array in lay[0]:
		out.append(["说明%d" % out.size(), Rect2(float(r[3]), INFO_Y - 16.0, float(r[4]), 32.0)])
	for t: Array in lay[1]:
		out.append(["说明%d" % out.size(), Rect2((t[0] as Vector2) - Vector2(20.0, 20.0), Vector2(40.0, 40.0))])
	out.append(["十格", _slot_rect(0).merge(_slot_rect(FjDefs.SLOT_MAX - 1)).grow_individual(0.0, 0.0, 0.0, 33.0)])
	out.append(["牌", _tray_rect(0).merge(_tray_rect(_tray_n() - 1))])
	if not _reveal.is_empty():
		out.append(["题字", _reveal_box()])
	return out


## 哪些框互相压住 / 伸到屏幕外了（空 = 没问题）
func ui_overlaps() -> Array:
	var out: Array = []
	var boxes := ui_boxes()
	var screen := Rect2(_x0, _yt, W - _x0 * 2.0, H - _yt).grow(0.5)
	for i in boxes.size():
		var a: Rect2 = (boxes[i] as Array)[1]
		if not screen.encloses(a):
			out.append("%s 伸到屏幕外 %s" % [str((boxes[i] as Array)[0]), str(a)])
		for j in range(i + 1, boxes.size()):
			var b: Rect2 = (boxes[j] as Array)[1]
			if a.grow(-1.0).intersects(b.grow(-1.0)):
				out.append("%s × %s" % [str((boxes[i] as Array)[0]), str((boxes[j] as Array)[0])])
	return out

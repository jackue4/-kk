extends Control
## 备战页改版（2026-12-10）：流光星空总览 + 装备详情。挂在 ex/meta_ui.gd 的壳里（和 meta_prep.gd 同一套接口：shell / start / layout / enter / goto / refresh）。
## 用户原话（给了两张参考图：一张角色装备总览、一张装备详情）：
##   「玩家第一次进入备战页时，展示一个类似图一的流光星空背景，中间的空间漂浮并旋转五类装备，右上角显示玩家当前的所有属性数据，
##    左侧 table 列可以显示，仓库，装备（装备详情页，参考图二）这两类，后续再补充，当玩家点击其中一个悬浮武器时，就做一个动效，
##    镜头快速聚焦到点击的这个装备类型，左侧切换成图二的武器详情页」
##   「武器详情页左侧是仓库获取的所有武器类资源，顶部是快速的类型分类，右侧是装备的详细属性，中间是上下浮动的武器，点击其它武器类型时候，
##    中间快速切换成其它类型的武器，做一个切换动效，武器这里可以通过右下加快速装备或卸下，暂不提供强化的入口」
##   「武器系统应该还在重构，你可以先做界面，等他做好后你接入」
## 三个状态：
##   overview 总览：星空（bay_sky.gdshader）+ 中间人物（HeroDoll）+ 五个部位的装备光球绕着人沿椭圆慢慢转（可拖着转）+ 右上属性面板（战力 / 属性 / 生效套装）
##            + 左侧页签「装备 / 仓库」。点一颗球 → 聚焦：轨道把它转到正前方、镜头推上去（星空分层视差 + 星星拉线 + 按品质染色），
##            别的球和人淡出去，那颗球刚好落成详情页中间的大球。
##   detail 详情：左 = 玻璃面板（顶上五个部位剪影快速切换 + 这个部位的所有装备格）；中 = 上下浮动的那件；右 = 白卡详情 + 右下「装备 / 卸下」。
##            换部位：中间旧的往一边飞走、新的从另一边弹进来，星空跟着换色。返回（顶栏返回 / Esc）：镜头拉回总览。
##   stash 仓库：所有装备（按部位筛），点一件 → 飞进它的详情页。
## 数据全走 bay_data.gd（2026-12-10 晚接上真存档：raid_profile.gd + scripts/gear/gear.gd）。右下按钮：身上的 = 卸下、未鉴定 = 鉴定（花灵石）、别的 = 装备；
##   存档那边拦下来的（局内锁着、等级不够、仓库满了）原样弹提示。
## 2026-12-14 传承（用户：「备战这里，装备漏掉了传承，把传承也补进去，然后删掉旧版备战的逻辑」）：
##   传承当第六个部位（BayData.INH）：轨道上第六颗球 = 本命传承；详情页第六个页签列手里有灵丹的传承，右卡写熟练进度 + 四招；
##   右下按钮：本命 =「养成」（开 inherit_ui.gd 的养成页，盖在壳上面，关掉回来刷新）、别的 =「吃下」（替换本命先弹壳的确认框）；仓库多一个「传承」筛选。
##   12-10 那个「旧版备战」页签（在同一个壳里换成老页 meta_prep.gd）删掉了；壳要翻到「储物戒」（goto = ring）也只回总览。
## 2026-12-14 分解（用户：「装备这里加入一个分解 + 批量分解的流程，分解后获取的资源，你根据当前的游戏来判断给什么好」）：
##   装备 → 分五阶的传承碎片（BayData 的「分解」一节写了为什么、给多少）。
##   单件：详情页右下「装备」左边一颗「分解」（小字写分出来什么；穿着的、传承不出这颗；稀有起 / 强化过的先问一句）→ 碎片从大球飞进按钮、选中挪到下一件。
##   批量：仓库右上「批量分解」（详情页左边题头的「批量分解」= 回仓库、直接进批量、筛到这个部位）→ 格子点一下勾上 / 取消，
##         底栏左边按品质一键全选（普通 / 精良 / 稀有，再按一下全取消）、中间实时算得多少碎片、右边「退出 / 分解」，分解前一律问一句；
##         穿着的、传承不列，上了锁的压暗选不了。批量里按返回 = 退出批量。
## 顶栏的「返回」在详情页里改成「回总览」（运行时把壳的返回钮接到 _on_back，页面退出时接回去）。
## 2026-12-10 用户反馈「在这个页面呆久后，点击返回一直出不去」：动画进行中（_busy）按返回现在先记下、动画完了再回；
##   同一块面板的进出场动画新的顶掉旧的、收尾摆回 layout 算的位置；_busy 超过 3 秒没解开就强制收尾（_settle）。
## 自检接口：state() / busy() / focus(slot) / back() / show_tab(key) / select(uid) / sel_uid() / detail_slot() / action_text() / press_action() /
##   worn_uid(slot) / power_shown() / grow_ui() / ui_boxes() / ui_overlaps()；
##   分解：salvage_text() / press_salvage() / open_batch_from_detail() / enter_batch() / exit_batch() / batch_on() / toggle_pick(uid) /
##   quick_pick(q) / picked_uids() / press_batch()。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")
const BayData := preload("res://scripts/gear_bay/bay_data.gd")
const Parts := preload("res://scripts/gear_bay/bay_parts.gd")
const Dr := preload("res://scripts/gear_bay/bay_draw.gd")
const HeroDoll := preload("res://scripts/ex/hero_doll.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const GearUI := preload("res://scripts/net_v2/gear_ui.gd")
const INHERIT_UI := "res://scripts/inherit/inherit_ui.gd"

const BAR_H := 96.0               # 壳的顶栏高
const MARGIN := 28.0
const TOP := 112.0
const RAIL_W := 270.0
const TILE := Vector2(110, 132)
const GAP := 10.0
const COLS := 4
const LPAD := 18.0
const FOCUS_DUR := 0.8
const TABS := [["gear", "装备", "GEAR"], ["stash", "仓库", "STORAGE"]]
const BUSY_MAX := 3.0             # 动画锁最多锁这么久（秒），超了强制收尾
const ST_FILTERS := ["all", "badge", "glove", "watch", "core", "goggle", "inherit"]
const SBAR_H := 92.0              # 批量分解的底栏高
const QUICK_Q: Array[int] = [0, 1, 2]   # 底栏一键全选的品质：普通 / 精良 / 稀有（史诗起一件件点）

var shell: Control
var start := ""
var data: BayData

var _us := Vector2(1600, 900)
var _state := "overview"
var _busy := false
var _slot := "badge"
var _sel := ""
var _from := "overview"
var _power := -1
var _entered := false

var _sky: Parts.StarSky
var _stage: Parts.Stage
var _doll: Control
var _rail: Control
var _tabs := {}
var _stats: Parts.StatPanel
var _big: Parts.BigGear
var _left: Control
var _type_row: HBoxContainer
var _types := {}
var _scroll: ScrollContainer
var _grid: GridContainer
var _tiles: Array = []
var _card: Parts.Card
var _act: Button
var _salv: Button                 # 详情页右下「分解」（「装备」左边）
var _salv_show := false
var _lbulk: Button                # 详情页左边题头「批量分解」
var _stash: Control
var _chips := {}
var _st_filter := "all"
var _st_scroll: ScrollContainer
var _st_grid: GridContainer
var _st_tiles: Array = []
var _batch := false               # 仓库在批量分解
var _picked := {}                 # 批量分解选上的：uid → true
var _bulk_btn: Button             # 仓库右上「批量分解」
var _sbar: Control                # 批量分解底栏
var _qchips := {}                 # 品质 → 底栏一键全选
var _sb_go: Button                # 底栏「分解」
var _sb_quit: Button              # 底栏「退出」
var _sb_icons: Array = []         # 底栏每阶碎片的图标（TextureRect：这几张图 draw_texture_rect 会画成白块）
var _sb_sum: Array = []           # 底栏：选上的一共分出多少 [凡, 灵, 玄, 天, 神]
var _sb_cut := -1.0               # 底栏：排不下了，从这里写「…」
var _back_btn: Button
var _back_conns: Array = []
var _want_back := false           # 动画中按了返回：动画完了再回
var _busy_t := 0.0
var _inh_ui: Control              # 从「养成」开出来的传承界面（盖在壳上面）
var _tw := {}                     # Control → Tween：同一块的进出场动画，新的顶掉旧的
var _home := {}                   # Control → layout 算的位置（动画收尾摆回这里）
var _stage_tw: Tween
var _sky_tw: Tween
var _main_tw: Tween               # 聚焦 / 回去 / 从仓库飞进来（_busy 期间的那一段）
var _big_c := Vector2(800, 480)   # 大球在详情页的位置 / 半径（layout 算的）
var _big_r := 150.0

# 聚焦动画（_apply_focus 用）
var _fi := 0
var _fa0 := 0.0
var _fa1 := 0.0
var _fz := 2.0
var _fcol := Color.WHITE
var _fu := 0.0

# PF-36c：联机账号下穿脱、鉴定只发意图，和旧备战 / 坊市 / 洞府共用 gear_ui.gd 的单笔互斥；成功只认本页请求号的确认。
var _remote: GearUI
var _pend_power := -1             # 发出穿脱时的战力，确认后算飘字差值（只做表现）


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_remote = GearUI.new(self, shell)
	data = BayData.new()
	_sky = Parts.StarSky.new()
	_sky.lite(Vfx.lite)
	add_child(_sky)
	_stage = Parts.Stage.new()
	_stage.data = data
	_stage.picked.connect(func(s: String) -> void: focus(s))
	_stage.add_to_group("touch_ui")
	add_child(_stage)
	_doll = HeroDoll.new()
	_doll.set("hero_id", Profile.hero())
	_stage.set_doll(_doll)
	_doll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip_platform()
	_big = Parts.BigGear.new()
	_big.visible = false
	add_child(_big)
	_build_rail()
	_stats = Parts.StatPanel.new()
	add_child(_stats)
	_build_left()
	_card = Parts.Card.new()
	_card.visible = false
	add_child(_card)
	_act = VKSoftButton.make("装备", 200.0, 74.0, "pink", 30)
	_act.set("shine", true)
	_act.visible = false
	_act.pressed.connect(press_action)
	_act.add_to_group("touch_ui")
	add_child(_act)
	_salv = VKSoftButton.make("分解", 140.0, 74.0, "white", 28)
	_salv.visible = false
	_salv.pressed.connect(press_salvage)
	_salv.add_to_group("touch_ui")
	add_child(_salv)
	_build_stash()
	_refresh_stats(false)
	# 壳开备战页一律带 start = stash（老页的默认视图），这里一律先看总览
	_apply_state_now()


func _exit_tree() -> void:
	_unhook_back()


# ====================================================================
# 壳的接口
# ====================================================================

func enter() -> void:
	_hook_back()
	_entered = true
	# 进场：星空镜头从近处退回来、轨道从中心张开、左右两块滑进来
	var t := VKFx.tween(self)
	t.tween_method(func(u: float) -> void:
		_sky.cam(Vector2.ZERO, lerpf(1.45, 1.0, u), 0.0, _us * 0.5), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _state == "overview":
		var rx := _stage.rx
		var ry := _stage.ry
		_stage.rx = rx * 0.3
		_stage.ry = ry * 0.3
		_stage.modulate.a = 0.0
		var t2 := VKFx.tween(_stage)
		t2.set_parallel(true)
		t2.tween_property(_stage, "rx", rx, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t2.tween_property(_stage, "ry", ry, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t2.tween_property(_stage, "base", _stage.base + 1.4, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t2.tween_property(_stage, "modulate:a", 1.0, 0.35)
		_slide(_stats, Vector2(160, 0), 0.18, 0.42)
	elif _state == "stash":
		_slide(_stash, Vector2(160, 0), 0.12, 0.4)
	_slide(_rail, Vector2(-160, 0), 0.1, 0.4)


func layout(us: Vector2) -> void:
	_us = us
	size = us
	_sky.position = Vector2.ZERO
	_sky.size = us
	_stage.size = us
	var sw := clampf(us.x * 0.235, 360.0, 420.0)
	_stats.size = Vector2(sw, minf(_stats.need_h(sw), us.y - TOP - MARGIN))
	_stats.position = Vector2(us.x - MARGIN - sw, TOP)
	_home[_stats] = _stats.position
	# 舞台：左页签和属性面板中间
	var l := MARGIN + RAIL_W
	var r := _stats.position.x - 10.0
	var cx := (l + r) * 0.5
	var cy := TOP + (us.y - TOP) * 0.54
	_stage.center = Vector2(cx, cy)
	_stage.rx = minf(430.0, (r - l) * 0.5 - 96.0)
	_stage.ry = _stage.rx * 0.3
	var dh := (us.y - TOP) * 0.9
	var dw := minf(dh * 0.62, (r - l) * 0.6)
	_doll.size = Vector2(dw, dh)
	_doll.position = Vector2(cx - dw * 0.5, cy - dh * 0.6)
	_sky.glow(Vector2(cx, cy - 20.0), 1.0)
	_rail.position = Vector2(MARGIN - 6.0, TOP + 36.0)
	_home[_rail] = _rail.position
	# 详情页
	var lw := _left_w()
	_left.position = Vector2(MARGIN, TOP)
	_left.size = Vector2(lw, us.y - TOP - MARGIN)
	_home[_left] = _left.position
	_scroll.position = Vector2(LPAD, 136.0)
	_scroll.size = Vector2(lw - LPAD * 2.0 + 6.0, _left.size.y - 136.0 - 14.0)
	var cw := clampf(us.x * 0.26, 400.0, 450.0)
	_card.position = Vector2(us.x - MARGIN - cw, TOP)
	_card.size = Vector2(cw, us.y - TOP - MARGIN)
	_act.position = _card.position + _card.size - _act.size - Vector2(24.0, 22.0)
	_salv.position = _act.position - Vector2(_salv.size.x + 10.0, 0.0)
	_home[_card] = _card.position
	_home[_act] = _act.position
	_home[_salv] = _salv.position
	_lbulk.position = Vector2(lw - LPAD - _lbulk.size.x, 97.0)
	var gl := _left.position.x + _left.size.x
	var gr := _card.position.x
	_big.position = Vector2.ZERO
	_big.size = us
	_big.center = Vector2((gl + gr) * 0.5, TOP + (us.y - TOP) * 0.46)
	_big.r = minf(150.0, minf((gr - gl) * 0.5 - 70.0, (us.y - TOP) * 0.22))
	_big_c = _big.center
	_big_r = _big.r
	# 仓库
	var sx := MARGIN + RAIL_W + 6.0
	_stash.position = Vector2(sx, TOP)
	_stash.size = Vector2(us.x - sx - MARGIN, us.y - TOP - MARGIN)
	_home[_stash] = _stash.position
	var chip_w := 104.0
	var i := 0
	for k: String in ST_FILTERS:
		var b: Button = _chips[k]
		b.position = Vector2(LPAD + float(i) * (chip_w + 8.0), 74.0)
		i += 1
	_bulk_btn.position = Vector2(_stash.size.x - LPAD - _bulk_btn.size.x, 14.0)
	_sbar.position = Vector2(0.0, _stash.size.y - SBAR_H)
	_sbar.size = Vector2(_stash.size.x, SBAR_H)
	_home[_sbar] = _sbar.position
	var qx := LPAD
	for q: int in QUICK_Q:
		var qb: Button = _qchips[q]
		qb.position = Vector2(qx, (SBAR_H - qb.size.y) * 0.5)
		qx += qb.size.x + 8.0
	_sb_go.position = Vector2(_sbar.size.x - LPAD - _sb_go.size.x, (SBAR_H - _sb_go.size.y) * 0.5)
	_sb_quit.position = _sb_go.position - Vector2(_sb_quit.size.x + 10.0, 0.0)
	_st_scroll.position = Vector2(LPAD, 146.0)
	_stash_mode()
	_sync_bar()
	_st_grid.columns = maxi(1, int((_st_scroll.size.x - 8.0 + GAP) / (TILE.x + GAP)))
	if _state == "detail":
		_sky.glow(_big.center, 0.6)


## 壳翻页签（主城「仓库」、hud 开备战都是 stash = 老页的默认视图；ring = 老页的储物戒，新页没有）：一律回总览
func goto(_sub: String) -> void:
	if _busy:
		return
	show_tab("gear")


func refresh() -> void:
	if _doll.has_method("set_hero"):
		_doll.call("set_hero", Profile.hero())
		_strip_platform()
	_refresh_stats(false)
	_stage.queue_redraw()
	if _state == "detail" and not _busy:
		_fill_detail(false)
	elif _state == "stash" and not _busy:
		_fill_stash()


## 人物小像脚下那块深色石台在星空里太沉：只藏掉圆柱台子，留着地上那圈光环（浮在星空里像一圈光台）。
## 读的是 hero_doll.gd 的内部节点 _slot；它改了结构这里就什么都不做（不报错）
func _strip_platform() -> void:
	var slot := _doll.get("_slot") as Node3D
	if slot == null:
		return
	for c in slot.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh is CylinderMesh:
			mi.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if not e.is_action_pressed("ui_cancel") or not is_visible_in_tree():
		return
	if _state == "detail" or _busy or (_state == "stash" and _batch):
		_on_back()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	if not _busy:
		_busy_t = 0.0
		if _want_back:
			_want_back = false
			if _state == "detail":
				_click()
				back()
		return
	_busy_t += dt
	if _busy_t > BUSY_MAX:
		push_warning("[bay] 动画锁 %.1f 秒没解开（状态 %s），强制收尾" % [_busy_t, _state])
		_settle()


## 顶栏「返回」：详情页里 = 回总览（或回仓库）；别的时候照旧关掉界面
func _hook_back() -> void:
	if shell == null or not _back_conns.is_empty():
		return
	_back_btn = shell.get("_back") as Button
	if _back_btn == null:
		return
	for c: Dictionary in _back_btn.pressed.get_connections():
		var cb: Callable = c["callable"]
		_back_conns.append(cb)
		_back_btn.pressed.disconnect(cb)
	_back_btn.pressed.connect(_on_back)


func _unhook_back() -> void:
	if not is_instance_valid(_back_btn):
		return
	if _back_btn.pressed.is_connected(_on_back):
		_back_btn.pressed.disconnect(_on_back)
	for cb: Callable in _back_conns:
		if cb.is_valid() and not _back_btn.pressed.is_connected(cb):
			_back_btn.pressed.connect(cb)
	_back_conns.clear()


func _on_back() -> void:
	# 动画中（聚焦 / 回去 / 从仓库飞进来）：记下来，动画完了还在详情页就回去
	if _busy:
		_want_back = true
		return
	if _state == "detail":
		_click()
		back()
		return
	if _state == "stash" and _batch:
		_click()
		exit_batch()
		return
	for cb: Callable in _back_conns:
		if cb.is_valid():
			cb.call()


func _click(pitch := 1.0) -> void:
	if shell != null and shell.has_method("click"):
		shell.call("click", pitch)


func _sfx(s: String, db := -8.0, pitch := 1.0) -> void:
	if shell != null and shell.has_method("sfx"):
		shell.call("sfx", s, db, pitch)


func _warn(s: String) -> void:
	if shell != null and shell.has_method("warn"):
		shell.call("warn", s)


func _ok(s: String) -> void:
	if shell != null and shell.has_method("ok"):
		shell.call("ok", s)


# ====================================================================
# 搭
# ====================================================================

func _build_rail() -> void:
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rail)
	var y := 0.0
	for t: Array in TABS:
		var b := Parts.RailTab.new(str(t[1]), str(t[2]))
		b.position = Vector2(0, y)
		var key := str(t[0])
		b.pressed.connect(func() -> void:
			if _busy or _state == "detail":
				return
			_click()
			show_tab(key))
		b.add_to_group("touch_ui")
		_rail.add_child(b)
		_tabs[key] = b
		y += 74.0
	_rail.size = Vector2(RAIL_W, y)


func _build_left() -> void:
	_left = Control.new()
	_left.mouse_filter = Control.MOUSE_FILTER_STOP
	_left.visible = false
	_left.draw.connect(_draw_left)
	add_child(_left)
	_type_row = HBoxContainer.new()
	_type_row.add_theme_constant_override("separation", 6)
	_type_row.position = Vector2(LPAD - 4.0, 12.0)
	_left.add_child(_type_row)
	# 部位页签宽：六个（五个部位 + 传承）在面板里排得下
	var ns := data.slots().size()
	var tbw := minf(84.0, floorf((_left_w() - (LPAD - 4.0) * 2.0 - 6.0 * float(ns - 1)) / float(ns)))
	for s: String in data.slots():
		var b := Parts.TypeBtn.new(s, data.slot_tex(s), tbw)
		b.pressed.connect(func() -> void: _switch_slot(s))
		b.add_to_group("touch_ui")
		_type_row.add_child(b)
		_types[s] = b
	_lbulk = VKSoftButton.make("批量分解", 128.0, 38.0, "glass", 18)
	_lbulk.set("skew", 0.0)
	_lbulk.pressed.connect(open_batch_from_detail)
	_lbulk.add_to_group("touch_ui")
	_left.add_child(_lbulk)
	_scroll = _make_scroll()
	_left.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", int(GAP))
	_grid.add_theme_constant_override("v_separation", int(GAP))
	_scroll.add_child(_grid)


func _left_w() -> float:
	return float(COLS) * TILE.x + float(COLS - 1) * GAP + LPAD * 2.0 + 8.0


func _make_scroll() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_to_group("touch_ui")
	return sc


func _draw_left() -> void:
	var r := Rect2(Vector2.ZERO, _left.size)
	Dr.glass(_left, r, 24.0)
	var f := VK.title()
	var y := 112.0
	var nm := BayData.slot_name(_slot)
	var tw := VK.text(_left, f, nm, LPAD + 4.0, y, 28, Parts.TXT)
	VK.text(_left, f, BayData.slot_en(_slot), LPAD + 4.0 + tw + 10.0, y + 3.0, 15, Color(1, 1, 1, 0.35))
	# 数的是格子里现在有几格（吃下新本命后 0 份的老本命还留在格子里、不当场重排，题头别和格子对不上）
	var cx := (_lbulk.position.x - 14.0) if _lbulk.visible else _left.size.x - LPAD - 4.0
	VK.text(_left, VK.body(), ("%d 枚" if _slot == BayData.INH else "%d 件") % _tiles.size(), cx, y + 3.0 if _lbulk.visible else y, 21, Parts.TXT2, 2)
	_left.draw_line(Vector2(LPAD, 94.0), Vector2(_left.size.x - LPAD, 94.0), Color(1, 1, 1, 0.1), 1.5, true)


func _build_stash() -> void:
	_stash = Control.new()
	_stash.mouse_filter = Control.MOUSE_FILTER_STOP
	_stash.visible = false
	_stash.draw.connect(_draw_stash)
	add_child(_stash)
	for k: String in ST_FILTERS:
		var nm := "全部" if k == "all" else BayData.slot_name(k)
		var b := VKSoftButton.make(nm, 104.0, 56.0, "glass", 22)
		b.set("skew", 0.0)
		var key := k
		b.pressed.connect(func() -> void:
			_click()
			_set_st_filter(key))
		b.add_to_group("touch_ui")
		_stash.add_child(b)
		_chips[k] = b
	_st_scroll = _make_scroll()
	_stash.add_child(_st_scroll)
	_st_grid = GridContainer.new()
	_st_grid.add_theme_constant_override("h_separation", int(GAP))
	_st_grid.add_theme_constant_override("v_separation", int(GAP))
	_st_scroll.add_child(_st_grid)
	_bulk_btn = VKSoftButton.make("批量分解", 168.0, 52.0, "white", 22)
	_bulk_btn.set("skew", 0.0)
	_bulk_btn.pressed.connect(func() -> void:
		_click(1.1)
		enter_batch())
	_bulk_btn.add_to_group("touch_ui")
	_stash.add_child(_bulk_btn)
	_sbar = Control.new()
	_sbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_sbar.visible = false
	_sbar.draw.connect(_draw_sbar)
	_stash.add_child(_sbar)
	for q: int in QUICK_Q:
		var qb := VKSoftButton.make(BayData.q_name(q), 92.0, 56.0, "glass", 22)
		qb.set("skew", 0.0)
		var qq := q
		qb.pressed.connect(func() -> void: quick_pick(qq))
		qb.add_to_group("touch_ui")
		_sbar.add_child(qb)
		_qchips[q] = qb
	_sb_quit = VKSoftButton.make("退出", 112.0, 64.0, "white", 24)
	_sb_quit.pressed.connect(func() -> void:
		_click()
		exit_batch())
	_sb_quit.add_to_group("touch_ui")
	_sbar.add_child(_sb_quit)
	_sb_go = VKSoftButton.make("分解", 180.0, 64.0, "pink", 26)
	_sb_go.set("shine", true)
	_sb_go.pressed.connect(press_batch)
	_sb_go.add_to_group("touch_ui")
	_sbar.add_child(_sb_go)
	for t in BayData.SHARD_TIERS:
		var ic := TextureRect.new()
		ic.texture = BayData.shard_icon(t)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.size = Vector2(30, 30)
		ic.visible = false
		_sbar.add_child(ic)
		_sb_icons.append(ic)


func _draw_stash() -> void:
	var r := Rect2(Vector2.ZERO, _stash.size)
	Dr.glass(_stash, r, 24.0)
	var f := VK.title()
	var tw := VK.text(_stash, f, "批量分解" if _batch else "仓库", LPAD + 4.0, 40.0, 30, Parts.TXT)
	var ew := VK.text(_stash, f, "SALVAGE" if _batch else "STORAGE", LPAD + 4.0 + tw + 12.0, 44.0, 15, Color(1, 1, 1, 0.35))
	if not _batch:
		VK.text(_stash, VK.body(), ("%d 枚" if _st_filter == BayData.INH else "%d 件") % _st_tiles.size(), _bulk_btn.position.x - 16.0, 40.0, 21, Parts.TXT2, 2)
		return
	var can := 0
	for t: Parts.Tile in _st_tiles:
		if not t.dim:
			can += 1
	var rw := VK.text(_stash, VK.body(), "可分解 %d 件" % can, _stash.size.x - LPAD - 4.0, 40.0, 21, Parts.TXT2, 2)
	# 题头中间一句：分出来什么、哪些不列
	var hx := LPAD + 4.0 + tw + 12.0 + ew + 22.0
	var hint := "分解得传承碎片 · 穿着的不列 · 上锁的选不了"
	if hx + VK.text_w(VK.body(), hint, 17) < _stash.size.x - LPAD - rw - 24.0:
		VK.text(_stash, VK.body(), hint, hx, 42.0, 17, Parts.TXT2)
	if _st_tiles.is_empty():
		var c := _st_scroll.position + _st_scroll.size * 0.5
		VK.text(_stash, VK.body(), "这里没有能分解的装备", c.x, c.y, 22, Parts.TXT2, 1)


## 批量分解底栏：左边品质一键全选（按钮）、中间「已选 N 件」+ 每阶碎片几片、右边「退出 / 分解」（按钮）
func _draw_sbar() -> void:
	var r := Rect2(Vector2.ZERO, _sbar.size)
	VKSoft.fill_v(_sbar, VKSoft.rr(r, Vector4(0, 0, 24, 24)), Color(0.02, 0.03, 0.12, 0.42), Color(0.02, 0.03, 0.12, 0.62))
	_sbar.draw_line(Vector2(LPAD, 1.0), Vector2(r.size.x - LPAD, 1.0), Color(1, 1, 1, 0.14), 1.5, true)
	var x0 := _sb_x0()
	var cy := r.size.y * 0.5
	var f := VK.title()
	var n := _picked.size()
	if n == 0:
		VK.text(_sbar, VK.body(), "点格子选，或按左边品质全选", x0, cy, 19, Parts.TXT2)
		return
	VK.text(_sbar, f, "已选 %d 件" % n, x0, cy - 17.0, 20, Parts.TXT)
	# 每阶碎片：图标是 _sync_bar 摆好的 TextureRect，这里只写「×n」
	for t in _sb_icons.size():
		var ic: TextureRect = _sb_icons[t]
		if ic.visible and t < _sb_sum.size():
			VK.text(_sbar, f, "×%d" % int(_sb_sum[t]), ic.position.x + 32.0, cy + 17.0, 20, BayData.shard_col(t))
	if _sb_cut >= 0.0:
		VK.text(_sbar, f, "…", _sb_cut, cy + 17.0, 20, Parts.TXT2)


## 底栏中间那块从哪儿起（品质全选那几颗右边）
func _sb_x0() -> float:
	var last: Button = _qchips[QUICK_Q[QUICK_Q.size() - 1]]
	return last.position.x + last.size.x + 20.0


# ====================================================================
# 状态
# ====================================================================

func state() -> String:
	return _state


func busy() -> bool:
	return _busy


## 不带动画地把各块摆成当前状态（建好时 / 自检）
func _apply_state_now() -> void:
	var ov := _state == "overview"
	var de := _state == "detail"
	var st := _state == "stash"
	_stage.visible = ov
	_stage.modulate.a = 1.0
	_stage.scale = Vector2.ONE
	_stage.position = Vector2.ZERO
	_stage.focus_i = -1
	_stage.focus_k = 0.0
	_doll.modulate.a = 1.0
	_stats.visible = ov
	_stats.modulate.a = 1.0
	_rail.visible = not de
	_rail.modulate.a = 1.0
	_left.visible = de
	_card.visible = de
	_act.visible = de
	_salv.visible = de and _salv_show
	_big.visible = de
	_stash.visible = st
	_mark_tabs()
	if st:
		_fill_stash()
	_kill_sky()
	_set_sky(Vector2(120, 0) if st else Vector2.ZERO, 1.18 if st else 1.0, 0.0, _us * 0.5, Color.WHITE, 0.0)
	if de:
		_rail.modulate.a = 1.0
		_big.center = _big_c
		_big.r = _big_r
		_big.bob_on = true
		_big.modulate.a = 1.0
		_fill_detail(false)
		_act.visible = _act.text != ""
		_salv.visible = _salv_show
		_set_sky(Vector2.ZERO, 2.3, 0.0, _us * 0.5, _item_col(data.find(_sel)), 0.8)
		_sky.glow(_big_c, 0.6)
	else:
		_sky.glow(_stage.center, 1.0)


func _mark_tabs() -> void:
	for k: String in _tabs:
		var b: Parts.RailTab = _tabs[k]
		b.on = (k == "stash") if _state == "stash" else (k == "gear")
		b.queue_redraw()


## 动画锁卡住了（不该发生；兜底）：所有进出场动画停掉，各块按当前状态直接摆好
func _settle() -> void:
	for c: Variant in _tw.keys():
		_kill(c as Control)
	if _stage_tw != null and _stage_tw.is_valid():
		_stage_tw.kill()
	if _main_tw != null and _main_tw.is_valid():
		_main_tw.kill()
	_main_tw = null
	for c: Control in [_stats, _rail, _left, _card, _act, _salv, _stash, _sbar]:
		c.position = _home.get(c, c.position)
	_busy = false
	_busy_t = 0.0
	_apply_state_now()


## 左侧页签：gear = 总览，stash = 仓库
func show_tab(key: String) -> void:
	if _busy or _state == "detail":
		return
	var want := "stash" if key == "stash" else "overview"
	if want == _state:
		return
	# 选择变化使原确认失效，迟到回执仅更新账号快照。
	_remote.changed()
	_state = want
	_mark_tabs()
	if _stage_tw != null and _stage_tw.is_valid():
		_stage_tw.kill()
	if want == "stash":
		_fill_stash()
		_slide(_stash, Vector2(140, 0), 0.0, 0.36)
		_fade_out(_stats, Vector2(140, 0), 0.2)
		_stage_tw = VKFx.tween(_stage)
		_stage_tw.tween_property(_stage, "modulate:a", 0.0, 0.22)
		_stage_tw.tween_callback(func() -> void:
			if _state == "stash":
				_stage.visible = false)
		_sky_to(Vector2(120, 0), 1.18, Color.WHITE, 0.0, 0.5)
	else:
		# 回总览：批量分解作罢（下次开仓库是普通的）
		_batch = false
		_picked.clear()
		_refresh_stats(true)
		_reset_stage()
		_stage.visible = true
		_stage_tw = VKFx.tween(_stage)
		_stage_tw.tween_property(_stage, "modulate:a", 1.0, 0.3)
		_slide(_stats, Vector2(140, 0), 0.05, 0.36)
		_fade_out(_stash, Vector2(140, 0), 0.2)
		_sky_to(Vector2.ZERO, 1.0, Color.WHITE, 0.0, 0.5)


func _kill(c: Control) -> void:
	var t: Variant = _tw.get(c)
	if t is Tween and (t as Tween).is_valid():
		(t as Tween).kill()
	_tw.erase(c)


## 滑进来：从「layout 位置 + off」滑回 layout 位置并淡入。同一块上一段动画（滑进 / 淡出）直接顶掉
func _slide(c: Control, off: Vector2, delay := 0.0, dur := 0.36) -> void:
	_kill(c)
	var to: Vector2 = _home.get(c, c.position)
	c.visible = true
	c.position = to + off
	c.modulate.a = 0.0
	var t := VKFx.tween(c)
	t.set_parallel(true)
	t.tween_property(c, "position", to, dur).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, dur * 0.6).set_delay(delay)
	_tw[c] = t


## 淡出去：往 off 那边退、淡掉，然后藏起来、摆回 layout 位置
func _fade_out(c: Control, off: Vector2, dur: float) -> void:
	_kill(c)
	if not c.visible:
		return
	var home: Vector2 = _home.get(c, c.position)
	var t := VKFx.tween(c)
	t.set_parallel(true)
	t.tween_property(c, "modulate:a", 0.0, dur)
	t.tween_property(c, "position", home + off, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(func() -> void:
		c.visible = false
		c.modulate.a = 1.0
		c.position = home
		_tw.erase(c))
	_tw[c] = t


var _sky_pan := Vector2.ZERO
var _sky_zoom := 1.0
var _sky_tint := Color.WHITE
var _sky_tk := 0.0


func _sky_to(pan: Vector2, zoom: float, tint: Color, tk: float, dur: float) -> void:
	var p0 := _sky_pan
	var z0 := _sky_zoom
	var c0 := _sky_tint
	var k0 := _sky_tk
	_kill_sky()
	_sky_tw = VKFx.tween(_sky)
	_sky_tw.tween_method(func(u: float) -> void:
		_set_sky(p0.lerp(pan, u), lerpf(z0, zoom, u), 0.0, _us * 0.5, c0.lerp(tint, u), lerpf(k0, tk, u)), 0.0, 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _kill_sky() -> void:
	if _sky_tw != null and _sky_tw.is_valid():
		_sky_tw.kill()
	_sky_tw = null


func _set_sky(pan: Vector2, zoom: float, warp: float, wc: Vector2, tint: Color, tk: float) -> void:
	_sky_pan = pan
	_sky_zoom = zoom
	_sky_tint = tint
	_sky_tk = tk
	_sky.cam(pan, zoom, warp, wc)
	_sky.tint(tint, tk)


# ====================================================================
# 总览 → 详情：镜头聚焦
# ====================================================================

## 点了一颗球（或自检直接调）：聚焦到这个部位
func focus(slot: String) -> void:
	if _busy or _state != "overview":
		return
	var i := data.slots().find(slot)
	if i < 0:
		return
	_busy = true
	_want_back = false
	_kill(_rail)
	_kill(_stats)
	_kill_sky()
	_rail.visible = true
	_stats.visible = true
	_sfx("pickup", -9.0, 1.4)
	_slot = slot
	_from = "overview"
	_sel = _default_uid(slot)
	_remote.changed()
	_fi = i
	_fa0 = _stage.base
	var want := PI * 0.5 - TAU * float(i) / float(_stage.count())
	_fa1 = _fa0 + wrapf(want - _fa0, -PI, PI)
	_fz = _big.r / Parts.ORB_R
	_fcol = _item_col(data.find(_sel))
	_stage.focus_i = i
	_stage.hover_i = -1
	_fu = 0.0
	_apply_focus(0.0)
	var t := VKFx.tween(self)
	_main_tw = t
	t.tween_method(_apply_focus, 0.0, 1.0, FOCUS_DUR).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# 后三成：详情页的几块滑进来
	t.parallel().tween_callback(_detail_in).set_delay(FOCUS_DUR * 0.62)
	t.tween_callback(func() -> void:
		_stage.visible = false
		_big.visible = true
		_big.reset_bob()
		_busy = false)


## u：0 = 总览，1 = 聚焦到 _fi 那颗
func _apply_focus(u: float) -> void:
	_fu = u
	var s := clampf(u / 0.55, 0.0, 1.0)
	s = s * s * (3.0 - 2.0 * s)
	_stage.base = lerpf(_fa0, _fa1, s)
	var e := clampf((u - 0.16) / 0.84, 0.0, 1.0)
	e = e * e * (3.0 - 2.0 * e)
	_stage.focus_k = clampf(u * 1.4, 0.0, 1.0)
	var p := _stage.pos_of(_fi)
	var z := lerpf(1.0, _fz, e)
	var scr := p.lerp(_big.center, e)
	_stage.scale = Vector2(z, z)
	_stage.position = scr - p * z
	_doll.modulate.a = 1.0 - smoothstep(0.05, 0.42, e)
	_set_sky((p - _us * 0.5) * e * 0.5, lerpf(1.0, 2.3, e), sin(PI * e) * 0.55, _big.center, _fcol, e * 0.8)
	_sky.glow(_stage.center.lerp(_big.center, e), lerpf(1.0, 0.6, e))
	var a := clampf(1.0 - e * 2.4, 0.0, 1.0)
	_rail.modulate.a = a
	_rail.position.x = MARGIN - 6.0 - 140.0 * e
	_stats.modulate.a = a
	_stats.position.x = _us.x - MARGIN - _stats.size.x + 160.0 * e


## 轨道摆回总览的样子（不放大、不聚焦、人物不透明）
func _reset_stage() -> void:
	_stage.focus_i = -1
	_stage.focus_k = 0.0
	_stage.scale = Vector2.ONE
	_stage.position = Vector2.ZERO
	_doll.modulate.a = 1.0


func _detail_in() -> void:
	_state = "detail"
	_rail.visible = false
	_stats.visible = false
	_fill_detail(false)
	_left.visible = true
	_card.visible = true
	_act.visible = _act.text != ""
	_salv.visible = _salv_show
	_slide(_left, Vector2(-180, 0), 0.0, 0.38)
	_slide(_card, Vector2(200, 0), 0.04, 0.38)
	if _act.visible:
		_slide(_act, Vector2(200, 0), 0.08, 0.38)
	if _salv.visible:
		_slide(_salv, Vector2(200, 0), 0.1, 0.38)
	VKFx.cascade(_tiles, 0.02, 0.08)


## 详情 → 回去（总览：镜头拉回；仓库：大球缩回去、仓库滑回来）
func back() -> void:
	if _busy or _state != "detail":
		return
	_remote.changed()
	_busy = true
	_want_back = false
	_kill_sky()
	_fade_out(_left, Vector2(-160, 0), 0.22)
	_fade_out(_card, Vector2(180, 0), 0.22)
	_fade_out(_act, Vector2(180, 0), 0.22)
	_fade_out(_salv, Vector2(180, 0), 0.22)
	if _from == "stash":
		_state = "stash"
		var t0 := VKFx.tween(_big)
		_main_tw = t0
		t0.set_parallel(true)
		t0.tween_property(_big, "modulate:a", 0.0, 0.25)
		t0.chain().tween_callback(func() -> void:
			_big.visible = false
			_big.modulate.a = 1.0
			_busy = false)
		_mark_tabs()
		# 从总览聚焦进来的（详情「批量分解」走这条回仓库）：轨道还停在放大聚焦的样子，摆回原样（它藏着，回总览时才看得见）
		_reset_stage()
		_slide(_rail, Vector2(-140, 0), 0.08, 0.36)
		_fill_stash()
		_slide(_stash, Vector2(140, 0), 0.1, 0.36)
		_sky_to(Vector2(120, 0), 1.18, Color.WHITE, 0.0, 0.5)
		return
	_state = "overview"
	var i := data.slots().find(_slot)
	_fi = i
	_fa1 = PI * 0.5 - TAU * float(i) / float(_stage.count())
	_fa0 = _fa1
	_fz = _big.r / Parts.ORB_R
	_fcol = _item_col(data.find(_sel))
	_stage.focus_i = i
	_stage.visible = true
	_stage.modulate.a = 1.0
	_big.visible = false
	_refresh_stats(false)
	_kill(_rail)
	_kill(_stats)
	_rail.visible = true
	_stats.visible = true
	_mark_tabs()
	_apply_focus(1.0)
	var t := VKFx.tween(self)
	_main_tw = t
	t.tween_method(_apply_focus, 1.0, 0.0, FOCUS_DUR * 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		_stage.focus_i = -1
		_stage.focus_k = 0.0
		_stage.scale = Vector2.ONE
		_stage.position = Vector2.ZERO
		_doll.modulate.a = 1.0
		_busy = false
		_refresh_stats(true))


# ====================================================================
# 详情页
# ====================================================================

func detail_slot() -> String:
	return _slot


func sel_uid() -> String:
	return _sel


func _default_uid(slot: String) -> String:
	var w := data.worn_uid(slot)
	if w != "":
		return w
	var l := data.list(slot)
	return BayData.uid_of(l[0]) if not l.is_empty() else ""


func _item_col(it: Dictionary) -> Color:
	return BayData.col_of(it) if not it.is_empty() else Color(0.55, 0.65, 1.0)


## 中间大球换成这件（dir ≠ 0：旧的往一边飞走、新的从另一边进来）
func _show_big(it: Dictionary, dir: float) -> void:
	_big.show_item(data.icon(it) if not it.is_empty() else null, _item_col(it), data.slot_tex(_slot), dir, BayData.slot_icon(_slot))


## 把详情页的格子、卡、大球、按钮按 _slot / _sel 刷一遍。anim_dir ≠ 0：大球做换的动画
func _fill_detail(cascade := true, anim_dir := 0.0) -> void:
	for s: String in _types:
		var tb: Parts.TypeBtn = _types[s]
		tb.on = s == _slot
		tb.queue_redraw()
	for c in _grid.get_children():
		c.queue_free()
	_tiles.clear()
	for it: Dictionary in data.list(_slot):
		var t := Parts.Tile.new(it, data.icon(it), TILE.x, TILE.y)
		t.worn = data.is_worn(it)
		var uid := BayData.uid_of(it)
		t.sel = uid == _sel
		t.pressed.connect(func() -> void: select(uid))
		t.add_to_group("touch_ui")
		_grid.add_child(t)
		_tiles.append(t)
	_scroll.scroll_vertical = 0
	if cascade:
		VKFx.cascade(_tiles, 0.018, 0.0)
	_lbulk.visible = _slot != BayData.INH
	_left.queue_redraw()
	_fill_card()
	_big.en = BayData.slot_en(_slot)
	_show_big(data.find(_sel), anim_dir)


func _fill_card() -> void:
	var it := data.find(_sel)
	_card.set_item(data, it, _slot)
	var a := data.action_of(it)
	if Profile.is_remote() and str(a["act"]) == "identify":
		# 联机档不下发生成参数，本地公式会算错；只显示服务端确认档里的鉴定费，实际扣费仍由服务端算
		var c := int(it.get("ident_cost", 0))
		a["sub"] = "免费" if c <= 0 else "%s 灵石" % BayData.fmt_big(c)
	_act.text = str(a["text"])
	_act.set("sub", str(a["sub"]))
	# 「分解」分出来什么写在卡上（按钮上面一行，Card._draw_salv_line）；按钮小字太小，不写
	_salv_show = bool(data.salvage_view(it)["show"])
	_salv.visible = _salv_show and _state == "detail"
	_salv.queue_redraw()
	if _act.text == "":
		_act.visible = false
		return
	_act.set("kind", str(a["kind"]))
	_act.set("shine", str(a["act"]) != "unequip")
	_act.visible = _state == "detail"
	_act.queue_redraw()


## 换部位（顶上五个剪影）：大球按左右方向飞走 / 飞进来，星空换色
func _switch_slot(s: String) -> void:
	if _busy or _state != "detail" or s == _slot:
		return
	_click(1.1)
	var sl := data.slots()
	var dir := 1.0 if sl.find(s) > sl.find(_slot) else -1.0
	_slot = s
	_sel = _default_uid(s)
	_remote.changed()
	_fill_detail(true, dir)
	var col := _item_col(data.find(_sel))
	_sky_to(_sky_pan + Vector2(dir * 90.0, 0.0), _sky_zoom, col, 0.8, 0.45)
	VKFx.pop(_card, 1.03, 0.2)


## 点了一格
func select(uid: String) -> void:
	if _busy or _state != "detail":
		return
	var it := data.find(uid)
	if it.is_empty() or BayData.slot_of(it) != _slot or uid == _sel:
		return
	_click(1.2)
	var l := data.list(_slot)
	var oi := -1
	var ni := -1
	for k in l.size():
		var u := BayData.uid_of(l[k])
		if u == _sel:
			oi = k
		if u == uid:
			ni = k
	_sel = uid
	_remote.changed()  # 换了选择：之前那笔的确认不再按本次选择播成功表现
	for t: Parts.Tile in _tiles:
		t.set_sel(BayData.uid_of(t.it) == uid)
	_fill_card()
	_show_big(it, 1.0 if ni > oi else -1.0)
	_sky_to(_sky_pan, _sky_zoom, _item_col(it), 0.8, 0.35)


func action_text() -> String:
	return _act.text if _act.visible else ""


## 右下「装备 / 卸下 / 鉴定」（传承：「吃下 / 养成」）。存档那边拦下来的（局内锁着、等级不够、仓库满了、灵石不够、没灵丹）弹提示
func press_action() -> void:
	if _busy or _state != "detail":
		return
	var it := data.find(_sel)
	if it.is_empty():
		return
	var act := str(data.action_of(it)["act"])
	# 传承按钮沿用原确认框和养成入口，扣除灵丹只由账号事务处理。
	if Profile.is_remote() and act not in ["raid", "closed", "grow", "bind"]:
		_press_remote(act)
		return
	var res: Dictionary
	match act:
		"raid", "closed":
			_refuse(BayData.inh_block_reason(act))
			return
		"grow":
			_open_grow(BayData.inh_id(it))
			return
		"bind":
			_do_bind(_sel, false)
			return
		"unequip":
			res = data.unequip(_slot)
		"equip":
			res = data.equip(_sel)
		"identify":
			res = data.identify(_sel)
		_:
			return
	if not bool(res.get("ok", false)):
		_refuse(str(res.get("err", "不行")))
		return
	if act == "identify":
		var ml := data.main_line(it)
		_ok("鉴定出来了：%s %s" % [str(ml[1]), str(ml[2])] if ml.size() >= 3 else "鉴定出来了")
		if shell != null and shell.has_method("refresh_money"):
			shell.call("refresh_money", true)
	_act_fx(act)
	if res.has("to"):
		_float_delta(int(res["to"]) - int(res["from"]))


## 联机账号：只发操作和装备 UID，鉴定结果、扣费、等级和格子都由服务端裁定，回来的确认档再重画（见 _gear_redraw）
func _press_remote(act: String) -> void:
	var ok := false
	match act:
		"unequip":
			_pend_power = data.power()
			ok = _remote.request("unequip", [data.worn_uid(_slot)])
		"equip":
			_pend_power = data.power()
			ok = _remote.request("equip", [_sel])
		"identify":
			ok = _remote.request("identify", [_sel])
	if not ok:
		# 拒绝原因（核对中、库存已变、未连上）由适配器提示，这里只给按钮反馈
		_sfx("click", -10.0, 0.7)
		VKFx.pop(_act, 0.94, 0.18)
		return
	_click(1.0)
	VKFx.pop(_act, 0.96, 0.12)


## gear_ui.gd 回调：op 非空 = 本页请求已确认；op 为空 = 别处改了账号（其他入口、重连恢复），只重画
func _gear_redraw(op: String, args: Array) -> void:
	# 只有本人分解回执才能清选择和播放反馈，重连刷新只根据快照更新格子。
	if op == "salvage":
		_picked.clear()
		var credited := BayData.shards_text(args[1], "+", " · ")
		_sfx("pickup", -6.0, 0.7)
		_ok("分解了 %d 件 · %s" % [args[0].size(), credited if credited != "" else "碎片已达上限"])
	elif op == "submit_inherit":
		_sfx("awaken", -8.0, 1.15)
	if op in ["equip", "unequip", "identify"] and not args.is_empty():
		var uid := str(args[0])
		var it := data.find(uid)
		if not it.is_empty() and BayData.slot_of(it) == _slot:
			_sel = uid
	if data.find(_sel).is_empty():
		_sel = _default_uid(_slot)
	refresh()
	if shell != null and shell.has_method("refresh_money"):
		shell.call("refresh_money", true)
	if op in ["equip", "unequip", "identify"] and _state == "detail" and not _busy:
		_act_fx(op)
		if op != "identify" and _pend_power >= 0:
			_float_delta(data.power() - _pend_power)
	if op != "":
		_pend_power = -1


## shell 为空时（自检里单独挂页）的提示出口
func _gear_note(text: String, good: bool) -> void:
	if good:
		_ok(text)
	else:
		_warn(text)


## 穿 / 脱 / 鉴定成功后的表现（音效、光圈、格子角标、卡片）
func _act_fx(act: String) -> void:
	match act:
		"unequip":
			_sfx("ui_unequip", -6.0)
		"equip":
			_sfx("ui_equip", -6.0)
			VKFx.rings(_big, _big.center + Vector2(0, _big.bob()), Color(1, 1, 1, 0.9), _big.r * 0.9, _big.r * 1.9, 2, 0.12, 0.6, 4.0)
		"identify":
			_sfx("ui_confirm", -6.0, 1.1)
			VKFx.rings(_big, _big.center + Vector2(0, _big.bob()), VK.LIME, _big.r * 0.9, _big.r * 2.1, 2, 0.12, 0.6, 4.0)
	_after_change()


## 按钮按了不行：弹原因、按钮缩一下
func _refuse(why: String) -> void:
	_refuse_on(_act, why)


func _refuse_on(b: Control, why: String) -> void:
	_sfx("ui_deny", -8.0)
	_warn(why)
	VKFx.pop(b, 0.94, 0.18)


func salvage_text() -> String:
	return _salv.text if _salv.visible else ""


## 详情页「分解」：不能分的弹原因；稀有起 / 强化过的先问一句
func press_salvage() -> void:
	if _busy or _state != "detail" or not _salv.visible:
		return
	var it := data.find(_sel)
	if it.is_empty():
		return
	var why := data.salvage_block(it)
	if why != "":
		_refuse_on(_salv, why)
		return
	if data.salvage_needs_ask([_sel]) and Profile.is_remote() and (shell == null or not shell.has_method("confirm")):
		_refuse_on(_salv, "请先确认分解")
		return
	if data.salvage_needs_ask([_sel]) and shell != null and shell.has_method("confirm"):
		_click(0.9)
		# 等待弹窗时可能已切换物品或重登，旧确认不能再提交。
		var confirm := _do_salvage_one.bind(_sel)
		shell.call("confirm", data.salvage_confirm_text([_sel]), "分解", _remote.guard(confirm) if Profile.is_remote() else confirm)
		return
	_do_salvage_one(_sel)


## 分掉这件：碎片从大球迸出来飞进「分解」，选中挪到格子里的下一件（没有下一件挪上一件），格子不回到顶
func _do_salvage_one(uid: String) -> void:
	if _busy or _state != "detail" or uid != _sel:
		return
	# 单件也走批量事务；等待确认时原格子和碎片余额都不变。
	if Profile.is_remote():
		_remote.request("salvage", [[uid]])
		return
	var l := data.list(_slot)
	var idx := 0
	for k in l.size():
		if BayData.uid_of(l[k]) == uid:
			idx = k
	var y := BayData.salvage_yield(data.find(uid))
	var res := data.salvage([uid])
	if not bool(res["ok"]):
		_refuse_on(_salv, str(res["err"]))
		return
	_sfx("pickup", -7.0, 0.72)
	var at := _big.center + Vector2(0, _big.bob())
	var t := int(y[0])
	VKFx.rings(_big, at, BayData.shard_col(t), _big.r * 0.8, _big.r * 2.0, 2, 0.1, 0.55, 4.0)
	var to := _salv.position + _salv.size * 0.5
	for k in mini(int(y[1]), 4):
		_shard_fly(at, to, t, 0.05 * float(k), _salv)
	_ok("分解了 · %s" % BayData.shards_text(res["shards"], "+", " · "))
	var l2 := data.list(_slot)
	_sel = BayData.uid_of(l2[mini(idx, l2.size() - 1)]) if not l2.is_empty() else ""
	var sv := _scroll.scroll_vertical
	_fill_detail(false, 1.0)
	_scroll.set_deferred("scroll_vertical", sv)
	_sky_to(_sky_pan, _sky_zoom, _item_col(data.find(_sel)), 0.8, 0.35)


## 一颗碎片从 from 迸出去、拐个弯飞到 to（都是本页的坐标），到了让 hit 弹一下
func _shard_fly(from: Vector2, to: Vector2, t: int, delay: float, hit: Control) -> void:
	var tex := BayData.shard_icon(t)
	if tex == null:
		return
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size = Vector2(46, 46)
	r.pivot_offset = r.size * 0.5
	r.position = from - r.size * 0.5
	r.modulate.a = 0.0
	add_child(r)
	var mid := from + Vector2(randf_range(-110.0, 110.0), randf_range(-140.0, -50.0))
	var tw := VKFx.tween(r)
	tw.tween_interval(delay)
	tw.tween_property(r, "modulate:a", 1.0, 0.06)
	tw.tween_method(func(u: float) -> void:
		var a := from.lerp(mid, u)
		var b := mid.lerp(to, u)
		r.position = a.lerp(b, u) - r.size * 0.5
		r.scale = Vector2.ONE * lerpf(1.25, 0.55, u)
		r.rotation = u * PI, 0.0, 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		r.queue_free()
		if is_instance_valid(hit) and hit.is_visible_in_tree():
			VKFx.pop(hit, 1.08, 0.14))


## 一格在本页的中心（格子在滚动框里，壳可能整体缩放）
func _local_center(c: Control) -> Vector2:
	var p := c.global_position - global_position
	return p / maxf(get_global_transform().get_scale().x, 0.01) + c.size * 0.5


## 穿脱 / 鉴定 / 吃下之后：格子的角标、卡、按钮、轨道上的球跟着变（格子不重排，免得一按就跳）
func _after_change() -> void:
	for t: Parts.Tile in _tiles:
		t.worn = data.is_worn(t.it)
		t.queue_redraw()
	_left.queue_redraw()
	_fill_card()
	_stage.queue_redraw()
	VKFx.pop(_act, 1.1)


## 吃下一枚传承：花一份灵丹绑成本命；要替换别的本命时先弹壳的确认框（文案同老备战页 / 图鉴），点「吃下替换」再带 force 来一次
func _do_bind(uid: String, force := false) -> void:
	if _busy or _state != "detail" or uid != _sel:
		return
	# 确认框捕获替换前的本命编号，服务端核对旧绑定，不能只靠客户端的强制标记。
	if Profile.is_remote():
		var id := BayData.inh_id(data.find(uid))
		var old := BayData.Store.bound_id_raw()
		if id.is_empty() or old == id:
			return
		var intent := {"op": "bind", "id": id}
		if not old.is_empty():
			if shell == null or not shell.has_method("confirm"):
				_refuse("请先确认替换本命")
				return
			intent["replace"] = old
			shell.call("confirm", data.bind_confirm_text(uid), "吃下替换",
					_remote.guard(_remote.request.bind("submit_inherit", [intent])))
		else:
			_remote.request("submit_inherit", [intent])
		return
	var res := data.bind(uid, force)
	if not bool(res["ok"]):
		if bool(res["replace"]) and not force and shell != null and shell.has_method("confirm"):
			shell.call("confirm", data.bind_confirm_text(uid), "吃下替换", _do_bind.bind(uid, true))
			return
		_refuse(str(res["err"]))
		return
	var it := data.find(uid)
	_sfx("awaken", -8.0, 1.15)
	VKFx.rings(_big, _big.center + Vector2(0, _big.bob()), _item_col(it).lightened(0.3), _big.r * 0.9, _big.r * 2.2, 3, 0.14, 0.8, 5.0)
	_ok("本命传承：%s" % str(it.get("name", "")))
	_after_change()


## 养成：开传承界面的养成页（盖在壳上面，壳先藏起来；关掉回来刷新——熟练 / 觉醒 / 本命都可能变了）。照老备战页 _open_grow
func _open_grow(id: String) -> void:
	if is_instance_valid(_inh_ui) or not ResourceLoader.exists(INHERIT_UI) or shell == null:
		return
	var host := shell.get_parent()
	if host == null:
		return
	_click(1.1)
	var ui: Control = (load(INHERIT_UI) as GDScript).call("open", host, false, "grow", id)
	if ui == null:
		return
	_inh_ui = ui
	shell.visible = false
	shell.set_process_unhandled_input(false)
	shell.tree_exiting.connect(ui.queue_free)
	ui.connect("closed", func() -> void:
		if not is_instance_valid(shell):
			return
		_inh_ui = null
		shell.visible = true
		shell.set_process_unhandled_input(true)
		shell.modulate.a = 0.0
		VKFx.tween(shell).tween_property(shell, "modulate:a", 1.0, 0.18)
		if is_inside_tree():
			refresh())


func grow_ui() -> Control:
	return _inh_ui if is_instance_valid(_inh_ui) else null


## 按钮上面飘一行「战力 +123」
func _float_delta(d: int) -> void:
	if d == 0:
		return
	var l := VK.label("战力 %s%s" % ["+" if d > 0 else "-", BayData.fmt_big(absi(d))], 26, VK.LIME if d > 0 else VK.RED, true)
	VK.outlined(l, 6, Color(0.03, 0.04, 0.14, 0.8))
	add_child(l)
	l.size = l.get_minimum_size()
	var p := Vector2(_act.position.x + _act.size.x - l.size.x, _act.position.y - l.size.y - 4.0)
	l.position = p
	var t := VKFx.tween(l)
	t.set_parallel(true)
	t.tween_property(l, "position:y", p.y - 54.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.6)
	t.chain().tween_callback(l.queue_free)


func worn_uid(slot: String) -> String:
	return data.worn_uid(slot)


# ====================================================================
# 仓库
# ====================================================================

func _st_items() -> Array:
	if _batch:
		return data.salvage_list(_st_filter)
	var out: Array = []
	for it: Dictionary in data.items():
		if _st_filter == "all" or BayData.slot_of(it) == _st_filter:
			out.append(it)
	return out


func _set_st_filter(k: String) -> void:
	if _st_filter == k:
		return
	# 选择变化使原确认失效，迟到回执仅更新账号快照。
	_remote.changed()
	_st_filter = k
	_fill_stash()
	VKFx.cascade(_st_tiles, 0.012, 0.0)


func _fill_stash() -> void:
	if _batch and _st_filter == BayData.INH:
		_st_filter = "all"
	for k: String in _chips:
		var b: Button = _chips[k]
		b.set("kind", "white" if k == _st_filter else "glass")
		b.visible = not (_batch and k == BayData.INH)
		b.queue_redraw()
	for c in _st_grid.get_children():
		c.queue_free()
	_st_tiles.clear()
	var keep := {}
	for it: Dictionary in _st_items():
		var t := Parts.Tile.new(it, data.icon(it), TILE.x, TILE.y)
		t.worn = data.is_worn(it)
		var uid := BayData.uid_of(it)
		if _batch:
			t.picking = true
			t.dim = data.salvage_block(it) != ""
			t.picked = _picked.has(uid) and not t.dim
			if t.picked:
				keep[uid] = true
			t.pressed.connect(func() -> void: toggle_pick(uid))
		else:
			t.pressed.connect(func() -> void: _open_from_stash(uid, t))
		t.add_to_group("touch_ui")
		_st_grid.add_child(t)
		_st_tiles.append(t)
	# 选上的只留还在格子里、还能分的（换了筛选 / 分掉了的不算）
	_picked = keep
	_stash_mode()
	_sync_bar()
	_stash.queue_redraw()


## 仓库在不在批量分解：右上按钮 / 底栏 / 格子区的高
func _stash_mode() -> void:
	_bulk_btn.visible = not _batch
	if not _batch:
		_kill(_sbar)
		_sbar.position = _home.get(_sbar, _sbar.position)
		_sbar.modulate.a = 1.0
	_sbar.visible = _batch
	_st_scroll.size = Vector2(_stash.size.x - LPAD * 2.0 + 6.0, _stash.size.y - 146.0 - 14.0 - (SBAR_H - 6.0 if _batch else 0.0))


## 底栏跟着选择变：一键全选那几颗亮不亮、「分解」小字、中间的数
func _sync_bar() -> void:
	for q: int in QUICK_Q:
		var ids := _q_ids(q)
		var all_on := not ids.is_empty()
		for u: String in ids:
			if not _picked.has(u):
				all_on = false
				break
		var qb: Button = _qchips[q]
		qb.set("kind", "white" if all_on else "glass")
		qb.queue_redraw()
	_sb_go.text = ("分解 %d 件" % _picked.size()) if not _picked.is_empty() else "分解"
	_sb_go.queue_redraw()
	# 每阶碎片的图标排在「已选 N 件」下面，排不下的写「…」
	_sb_sum = data.salvage_sum(_picked.keys())
	_sb_cut = -1.0
	var f := VK.title()
	var x := _sb_x0()
	var x1 := _sb_quit.position.x - 16.0
	for t in _sb_icons.size():
		var ic: TextureRect = _sb_icons[t]
		ic.visible = false
		if _picked.is_empty() or _sb_cut >= 0.0 or int(_sb_sum[t]) <= 0:
			continue
		var w := 32.0 + VK.text_w(f, "×%d" % int(_sb_sum[t]), 20) + 14.0
		if x + w > x1:
			_sb_cut = x
			continue
		ic.visible = true
		ic.position = Vector2(x, SBAR_H * 0.5 + 2.0)
		x += w
	_sbar.queue_redraw()


## 当前格子里某个品质、能分的那几件
func _q_ids(q: int) -> Array:
	var out: Array = []
	for t: Parts.Tile in _st_tiles:
		if not t.dim and BayData.tier_of(t.it) == q:
			out.append(BayData.uid_of(t.it))
	return out


## 仓库右上「批量分解」
func enter_batch() -> void:
	if _busy or _state != "stash" or _batch:
		return
	_batch = true
	_picked.clear()
	_fill_stash()
	VKFx.cascade(_st_tiles, 0.008, 0.0)
	_slide(_sbar, Vector2(0, 70), 0.0, 0.3)


## 底栏「退出」/ 返回：回普通仓库
func exit_batch() -> void:
	if not _batch:
		return
	# 选择变化使原确认失效，迟到回执仅更新账号快照。
	_remote.changed()
	_batch = false
	_picked.clear()
	if _state == "stash":
		_fill_stash()


func batch_on() -> bool:
	return _batch


func picked_uids() -> Array:
	return _picked.keys()


## 详情页左边题头「批量分解」：回仓库、直接进批量分解，筛到这个部位（返回的动画照「从仓库点进来的」那条）
func open_batch_from_detail() -> void:
	if _busy or _state != "detail" or _slot == BayData.INH:
		return
	_click(1.1)
	_from = "stash"
	_st_filter = _slot
	_batch = true
	_picked.clear()
	back()


## 批量里点一格：勾上 / 取消（上了锁的弹原因）
func toggle_pick(uid: String) -> void:
	if _busy or _state != "stash" or not _batch:
		return
	var it := data.find(uid)
	if it.is_empty():
		return
	var why := data.salvage_block(it)
	if why != "":
		_sfx("ui_deny", -8.0)
		_warn(why)
		return
	# 选择变化使原确认失效，迟到回执仅更新账号快照。
	_remote.changed()
	if _picked.has(uid):
		_picked.erase(uid)
		_click(0.9)
	else:
		_picked[uid] = true
		_click(1.25)
	for t: Parts.Tile in _st_tiles:
		if BayData.uid_of(t.it) == uid:
			t.picked = _picked.has(uid)
			t.queue_redraw()
			VKFx.pop(t, 1.05, 0.14)
	_sync_bar()


## 底栏一键全选：这一档还有没勾的 → 全勾上；都勾了 → 全取消
func quick_pick(q: int) -> void:
	if _busy or _state != "stash" or not _batch:
		return
	var ids := _q_ids(q)
	if ids.is_empty():
		_refuse_on(_qchips[q] as Control, "这里没有能分解的%s装备" % BayData.q_name(q))
		return
	# 选择变化使原确认失效，迟到回执仅更新账号快照。
	_remote.changed()
	var all_on := true
	for u: String in ids:
		if not _picked.has(u):
			all_on = false
			break
	for u: String in ids:
		if all_on:
			_picked.erase(u)
		else:
			_picked[u] = true
	_click(0.9 if all_on else 1.3)
	for t: Parts.Tile in _st_tiles:
		var on := _picked.has(BayData.uid_of(t.it))
		if t.picked != on:
			t.picked = on
			t.queue_redraw()
	VKFx.pop(_qchips[q] as Control, 1.08, 0.16)
	_sync_bar()


## 底栏「分解」：一律先问一句（件数、得什么、含高品质 / 强化过的提醒）
func press_batch() -> void:
	if _busy or _state != "stash" or not _batch:
		return
	if _picked.is_empty():
		_refuse_on(_sb_go, "先点格子选要分解的装备，或按左边品质全选")
		return
	_click(0.9)
	if shell != null and shell.has_method("confirm"):
		# 批量操作必须按确认时的整组选项提交，不允许换页或仓库刷新后继续。
		var confirm := _do_batch.bind(_picked.keys())
		shell.call("confirm", data.salvage_confirm_text(_picked.keys()), "分解", _remote.guard(confirm) if Profile.is_remote() else confirm)
		return
	if Profile.is_remote():
		_refuse_on(_sb_go, "请先确认分解")
		return
	_do_batch(_picked.keys())


## 分掉问的时候选上的那些（ids）：选中的格子（看得见的、最多 14 格）各迸一颗碎片飞进「分解」，格子重排，留在批量里接着选
func _do_batch(ids: Array) -> void:
	if _busy or _state != "stash" or not _batch or ids.is_empty():
		return
	# 勾选变化时放弃这张确认单，禁止按剩余子集部分成交。
	if Profile.is_remote():
		if ids == _picked.keys():
			_remote.request("salvage", [ids])
		return
	var view := _st_scroll.get_global_rect()
	var from: Array = []
	for t: Parts.Tile in _st_tiles:
		if from.size() >= 14:
			break
		if ids.has(BayData.uid_of(t.it)) and view.intersects(t.get_global_rect()):
			from.append([_local_center(t), int(BayData.salvage_yield(t.it)[0])])
	var res := data.salvage(ids)
	if not bool(res["ok"]):
		_refuse_on(_sb_go, str(res["err"]))
		return
	_sfx("pickup", -6.0, 0.7)
	var to := _local_center(_sb_go)
	for k in from.size():
		var fr: Array = from[k]
		_shard_fly(fr[0] as Vector2, to, int(fr[1]), 0.025 * float(k), _sb_go)
	_ok("分解了 %d 件 · %s" % [int(res["n"]), BayData.shards_text(res["shards"], "+", " · ")])
	_picked.clear()
	_fill_stash()
	VKFx.cascade(_st_tiles, 0.006, 0.0)


## 仓库里点了一件：大球从那一格飞到中间，进它的详情页
func _open_from_stash(uid: String, tile: Control) -> void:
	if _busy or _state != "stash" or _batch:
		return
	var it := data.find(uid)
	if it.is_empty():
		return
	_busy = true
	_want_back = false
	_click(1.15)
	_from = "stash"
	_slot = BayData.slot_of(it)
	_sel = uid
	_remote.changed()
	var from := tile.global_position - global_position
	from = from / maxf(get_global_transform().get_scale().x, 0.01) + tile.size * 0.5
	var c1 := _big_c
	var r1 := _big_r
	_fade_out(_stash, Vector2(120, 0), 0.2)
	_fade_out(_rail, Vector2(-120, 0), 0.2)
	_big.en = BayData.slot_en(_slot)
	_show_big(it, 0.0)
	_big.center = from
	_big.r = TILE.x * 0.42
	_big.reset_bob()
	_big.bob_on = false
	_big.visible = true
	var col := _item_col(it)
	_sky_to(Vector2.ZERO, 1.9, col, 0.8, 0.55)
	var t := VKFx.tween(_big)
	_main_tw = t
	t.set_parallel(true)
	t.tween_property(_big, "center", c1, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_big, "r", r1, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.chain().tween_callback(func() -> void:
		_big.bob_on = true
		_big.reset_bob()
		_detail_in()
		_busy = false)


# ====================================================================
# 属性面板
# ====================================================================

func power_shown() -> int:
	return _power


func _refresh_stats(animate: bool) -> void:
	_stats.set_data(data.stats(), data.active_sets())
	var p := data.power()
	var fmt := func(v: float) -> String: return BayData.fmt_big(v)
	if animate and _power >= 0 and p != _power:
		VKFx.roll(_stats.pw, float(_power), float(p), fmt, 0.6)
		var d := p - _power
		_stats.pw_delta.text = "%s%s" % ["+" if d > 0 else "-", BayData.fmt_big(absi(d))]
		_stats.pw_delta.add_theme_color_override("font_color", VK.LIME if d > 0 else VK.RED)
		_stats.pw_delta.size = _stats.pw_delta.get_minimum_size()
		_stats.pw_delta.position = Vector2(_stats.size.x - Parts.StatPanel.PAD - _stats.pw_delta.size.x, 6.0)
		_stats.pw_delta.modulate.a = 1.0
		var t := VKFx.tween(_stats.pw_delta)
		t.tween_property(_stats.pw_delta, "modulate:a", 0.0, 0.5).set_delay(1.2)
	else:
		_stats.pw.text = str(fmt.call(float(p)))
	_power = p
	if _us.x > 10.0:
		var sw := _stats.size.x
		_stats.size = Vector2(sw, minf(_stats.need_h(sw), _us.y - TOP - MARGIN))


# ====================================================================
# 自检：各块占的框 + 两两重叠
# ====================================================================

func ui_boxes() -> Array:
	var out: Array = [["bar", Rect2(0, 0, _us.x, BAR_H)]]
	if _rail.visible:
		out.append(["rail", Rect2(_rail.position, _rail.size)])
	if _stats.visible:
		out.append(["stats", Rect2(_stats.position, _stats.size)])
	if _stage.visible and _state == "overview":
		for i in _stage.count():
			var r := _stage.radius_of(i) + 10.0
			out.append(["orb%d" % i, Rect2(_stage.pos_of(i) - Vector2(r, r), Vector2(r, r) * 2.0)])
	if _left.visible:
		out.append(["left", Rect2(_left.position, _left.size)])
	if _card.visible:
		out.append(["card", Rect2(_card.position, _card.size)])
	if _big.visible:
		var br := _big.r * 1.25
		out.append(["big", Rect2(_big.center - Vector2(br, br), Vector2(br, br) * 2.0)])
	if _stash.visible:
		out.append(["stash", Rect2(_stash.position, _stash.size)])
	return out


func ui_overlaps() -> Array:
	var b := ui_boxes()
	var out: Array = []
	for i in b.size():
		for j in range(i + 1, b.size()):
			var ra: Rect2 = b[i][1]
			var rb: Rect2 = b[j][1]
			var na := str(b[i][0])
			var nb := str(b[j][0])
			# 球和球之间（轨道两侧可能挨着）不算
			if na.begins_with("orb") and nb.begins_with("orb"):
				continue
			if ra.intersects(rb):
				out.append("%s × %s" % [na, nb])
	return out

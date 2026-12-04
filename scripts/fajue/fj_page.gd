extends Control
## 法诀 · 界面（主城右上「法诀」入口开的那一页）。整页背后是星界里的试诀台（fj_stage.gd，真 3D、真法术：
## 镜头在自己的小人身后，木人在前方），你排的诀链在台上循环演；页面只在底下占一截：一排诀位 + 一排托盘（两道法术、十二条修饰）。
##   点托盘里的 = 落到第一个空诀位；拖 = 放到指定诀位 / 两个诀位互换；点诀位里的 = 取下；拖出去 = 取下。
##   诀位底下的括线 = 一个出手单元（哪几条修饰管哪道法术）；台上放到哪个单元，那几个诀位跟着亮。
##   左边一列现成的诀谱，点一下套用。没到境界的诀位锁着，写着哪一境开。
## 版面（2026-12-01 重排，用户：「现在有些 ui 会重叠在一起，实测伤害，跟法诀，心法的描述可能会重叠」）：
##   顶栏：返回 + 题字｜正中一条数值（威力 / 灵力 / 一轮 / 实测）｜境界 · 诀位 + 右上角「隐藏界面」的眼睛；
##   左列诀谱 / 神通、右列心法位，都贴着真的屏幕边（宽屏上往两边让，中间留给台子）；
##   底栏：说明行（选中那一条的名字 + 一句话 + 耗费，单独一行，和数值不在一处）→ 诀位 → 托盘。
##   各块占的框在 ui_boxes()，自检（fj_show.gd）拿它查有没有互相压住。
##   眼睛点一下（或按 H）= 整页界面收起，只留它自己（小一号、半透），台子的取景放大到整屏；再点恢复。Esc / 返回键照旧是关页。
## 画法：所有东西在一个 _draw 里按 1600 × 900 的设计稿画，整体按窗口缩放（手机 / 窄屏整块缩，不重排）。
## 少写字：只有名字、一句话、几个数。故意不写 class_name：const FjPage := preload(…)；开页用 FjPage.open(host)。

signal closed

const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjStage := preload("res://scripts/fajue/fj_stage.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Fest := preload("res://scripts/fest_kit.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const SELF_PATH := "res://scripts/fajue/fj_page.gd"

const W := 1600.0
const H := 900.0
const DOCK_TOP := 548.0             # 底栏从这儿往下是实的（往上一小截淡出去）
const INFO_Y := 596.0               # 说明行的基线
const FEET_Y := 494.0               # 台上小人的脚落在画面的哪一行（底栏上沿再往上一点）
const VIEW_TOP := 58.0              # 台子的取景上沿（顶栏那条数值的位置：天门最高到这儿）
const EDGE_MAX := 140.0             # 宽屏上两列最多往外让多少（再往外是刘海 / 圆角）
const SLOT := 92.0
const SLOT_GAP := 12.0
const SLOT_Y := H - 236.0
const TRAY := 80.0
const TRAY_GAP := 11.0
const TRAY_Y := H - 86.0
const GOLD := Color(0.957, 0.769, 0.408)
const TEXT := Color(0.93, 0.9, 0.84)
const DIM := Color(0.62, 0.6, 0.62)
const CAT := {
	"tri": Color(1.0, 0.82, 0.42), "twin": Color(1.0, 0.82, 0.42), "giant": Color(1.0, 0.82, 0.42),
	"seek": Color(0.5, 0.92, 0.76), "pierce": Color(0.5, 0.92, 0.76), "boomer": Color(0.5, 0.92, 0.76),
	"swift": Color(0.5, 0.92, 0.76), "orbit": Color(0.5, 0.92, 0.76), "sky": Color(0.5, 0.92, 0.76),
	"linger": Color(1.0, 0.5, 0.38), "burst": Color(1.0, 0.5, 0.38), "focus": Color(0.72, 0.82, 1.0),
	"temper": Color(1.0, 0.82, 0.42), "dense": Color(1.0, 0.82, 0.42), "extend": Color(1.0, 0.82, 0.42),
	"bounce": Color(0.5, 0.92, 0.76), "drift": Color(0.5, 0.92, 0.76), "blink": Color(0.5, 0.92, 0.76),
	"thread": Color(0.78, 0.64, 1.0), "thunder": Color(0.78, 0.64, 1.0), "rime": Color(0.5, 0.88, 1.0),
	"venom": Color(0.6, 1.0, 0.4), "flame": Color(1.0, 0.5, 0.26),
}
const REALM_NAMES := ["炼气", "筑基", "结丹", "元婴", "化神", "炼虚", "合体", "大乘"]
## 左边那一列最上面两条入门诀谱（不是神通，给刚来的人一个起点）
const STARTERS := [["三才", ["tri", "sword", "ice"]], ["回风", ["pierce", "boomer", "sword"]]]
const XSLOT := 86.0
const ART_GOLD := Color(1.0, 0.86, 0.5)

var player: Player
var stage: Node3D
var chain: Array = []
var comp: Dictionary = {}
var n_slots := 3
var realm_idx := 0
var sel := ""
var ui_off := false                 # 界面收起来了（只留右上角那只眼睛）
var built := false                  # 试诀台搭好了、载入页撤了（自检等它）

var _k := 1.0
var _off := Vector2.ZERO
var _xl := 0.0                      # 这一屏在设计稿坐标里的左沿 / 右沿 / 上沿（窗口比 16:9 宽或高时在 0 ~ W 之外）
var _xr := W
var _yt := 0.0
var _t := 0.0
var _in := 0.0                      # 进场 0 → 1
var _ui := 1.0                      # 1 界面在 → 0 收起
var _closing := false
var _pop: Array = []                # 每个诀位：刚换东西时弹一下
var _lit: Array = []                # 每个诀位：台上放到它那个单元时亮一下
var _shake := 0.0                   # 满了 / 放不进：诀位那一排抖一下
var _tray_pop := {}
var _drag := {}                     # {id, from, pos, start, moved}
var _hover_slot := -1
var _power := 0.0                   # 显示用（滚过去）
var _real := -1.0                   # 台上实测的一轮伤害
var _real_show := 0.0
var _tray_ids: Array = []
var _tray_a: Array = []      # 「法诀」页：两道法术 + 头十二条修饰
var _tray_b: Array = []      # 「灵纹」页：第二批修饰
## 页签从上到下：法诀（tab 0）、灵纹（tab 2）、心法（tab 1）——心法的编号沿用老的 1
const TAB_ORDER := [0, 2, 1]
const TAB_NAMES := {0: "法诀", 2: "灵纹", 1: "心法"}
var _presets: Array = []
var rules: RefCounted
var xinfa: Array = []                # 装着的心法
var x_slots := 1
var _owned: Array = []
var tab := 0                        # 托盘：0 法诀 / 1 心法
var sel_art := ""                   # 左边点中的那道神通
var _reveal := {}                   # 悟得神通的题字演出：{id, t}
## 2026-12-02 大世界里也能开（raid_hud 右上角背包下面那颗「法诀」/ 键盘 U）：联机时不暂停（no_pause），另外要藏的界面（extra_hide：局内那层 HUD）
var no_pause := false
var extra_hide: Array = []
var _note := ""                     # 底栏说明行上临时冒的一句（缺哪几枚 / 只有几枚），_note_t 秒后消失
var _note_t := 0.0
var _xpop := {}
var _hidden: Array = []
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _was_ts := 1.0
var _back: Button
var _veil: Control                  # 载入页（试诀台搭好前盖着）
var _eye: Control
var _fb: Font
var _fk: Font
var _sb_slot: StyleBoxFlat
var _sb_tok: StyleBoxFlat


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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS      # 修饰的彩色图标 256 缩到几十像素：走多级渐远才不碎
	_fb = UiStyle.brush()
	_fk = UiStyle.kai()
	player = get_tree().get_first_node_in_group("player") as Player
	realm_idx = player.realm_idx if player != null else 0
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
	_pop.resize(FjDefs.SLOT_MAX)
	_pop.fill(0.0)
	_lit.resize(FjDefs.SLOT_MAX)
	_lit.fill(0.0)
	_sb_slot = StyleBoxFlat.new()
	_sb_slot.set_corner_radius_all(18)
	_sb_slot.anti_aliasing = true
	_sb_tok = StyleBoxFlat.new()
	_sb_tok.set_corner_radius_all(16)
	_sb_tok.anti_aliasing = true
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
		var pills := scene.get_node_or_null("HallPills")
		if pills != null and AwakenCine.hide_node(pills):
			_hidden.append(pills)
	for n2: Variant in extra_hide:
		if n2 is Node and is_instance_valid(n2) and AwakenCine.hide_node(n2 as Node):
			_hidden.append(n2)
	# 返回钮
	_back = Fest.round_btn("back", 76.0)
	_back.pressed.connect(close)
	add_child(_back)
	# 「隐藏界面」的眼睛：单独一个只管画的子节点（页自己画的东西收起时整体淡掉，它不跟着淡）；点没点中还是页的 _press 判
	_eye = Control.new()
	_eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye.size = Vector2(96.0, 96.0)
	_eye.draw.connect(_draw_eye)
	add_child(_eye)
	resized.connect(_layout)
	_layout()
	_recompile(false)
	grab_focus()
	Sfx.play("ui_click", -6.0, 0.9)
	# 试诀台不在这一帧搭（2026-12-03 用户：「进入法诀，启灵的界面，都会卡加载……跟图鉴界面一样，有一个loading的界面，避免卡顿」）：
	# 先整屏盖一张载入页（scripts/load_veil.gd，和图鉴同一片星空），下一帧起在它后面搭台子、让天穹 / 水面 / 倒影 / 小人先真画几帧（网页上第一次画到才现编着色器），再撤
	_veil = LoadVeil.make(self, "法 诀", "开 台 试 诀")
	_build_stage()


func _build_stage() -> void:
	for _i in 2:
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
	built = true
	_veil.call("finish")


func _layout() -> void:
	var vs := size
	_k = minf(vs.x / W, vs.y / H)
	_off = Vector2((vs.x - W * _k) * 0.5, vs.y - H * _k)
	# 两列贴着真的屏幕边（最多往外 EDGE_MAX），顶栏贴着真的顶
	_xl = maxf(-_off.x / _k, -EDGE_MAX)
	_xr = W - _xl
	_yt = -_off.y / _k
	if _back != null:
		_back.scale = Vector2.ONE * _k
		_back.position = _off + Vector2(_xl + 26.0, _yt + 22.0) * _k
	if _eye != null:
		_eye.scale = Vector2.ONE * _k
		_eye.position = _off + (_eye_c() - Vector2(48.0, 48.0)) * _k
	_push_view(true)
	queue_redraw()


## 告诉试诀台：没被界面挡住的是屏高的哪一截、屏宽的哪一段（它把「小人的脚 → 天门」正好放进去、左右居中）。snap = 直接到位，不缓动
func _push_view(snap := false) -> void:
	if not is_instance_valid(stage) or size.y < 1.0:
		return
	if ui_off:
		stage.call("set_view", 0.12, 0.84, true, snap, 0.04, 0.96)      # 顶上多留一点：露出地平线和一线星空
	else:
		# 左右：左列的右沿 ～ 右列（心法位 + 它左边的名字）的左沿
		stage.call("set_view", (_off.y + (_yt + VIEW_TOP) * _k) / size.y, (_off.y + FEET_Y * _k) / size.y, false, snap,
				(_off.x + (_xl + 216.0) * _k) / size.x, (_off.x + (_xr - 275.0) * _k) / size.x)


func close() -> void:
	if _closing:
		return
	_closing = true
	FjStore.set_xinfa(xinfa, false)
	FjStore.set_chain(chain, true)
	if is_instance_valid(stage):
		stage.queue_free()
	for n: Variant in _hidden:
		if is_instance_valid(n):
			AwakenCine.show_node(n as Node)
	_hidden.clear()
	get_tree().paused = _was_paused
	Input.mouse_mode = _was_mouse
	Engine.time_scale = _was_ts
	if player != null and is_instance_valid(player) and player.get("fajue") != null:
		(player.get("fajue") as Node).call("reload")
	Sfx.play("ui_click", -8.0, 0.8)
	closed.emit()
	queue_free()


## 收起 / 恢复整页界面（右上角那只眼睛）
func _toggle_ui() -> void:
	ui_off = not ui_off
	_drag = {}
	_hover_slot = -1
	_reveal = {}
	_push_view(false)
	Sfx.play("ui_click", -8.0, 0.9 if ui_off else 1.1)


# ------------------------------------------------------------------ 数据

func _recompile(save := true) -> void:
	rules.call("set_xinfa", xinfa)
	if player != null and is_instance_valid(player):
		rules.set("mp_cap", player.mp_max())
		rules.set("mp_k", player.mp_max() / 90.0)      # 灵力消耗跟着灵力池放大（fj_rules.mp_k）
	comp = rules.call("compile", chain)
	if save:
		FjStore.set_chain(chain, false)
		FjStore.set_xinfa(xinfa, false)
	if is_instance_valid(stage):
		stage.call("set_chain", chain, xinfa)
	_real = -1.0
	# 头一回排出某道神通：记下来，题字
	for id: Variant in (comp.get("arts", []) as Array):
		if FjStore.learn(str(id), save):
			_reveal = {"id": str(id), "t": 0.0}
			sel_art = str(id)
			sel = ""
			Sfx.play("portal", -4.0, 1.1)
			Sfx.play("pickup", -3.0, 0.7)
	queue_redraw()


func _on_unit(_idx: int, slots: Array) -> void:
	for s: int in slots:
		if s < _lit.size():
			_lit[s] = 1.0


func _on_cycle(dmg: float, _secs: float) -> void:
	_real = dmg


func _first_empty() -> int:
	for i in n_slots:
		if str(chain[i]) == "":
			return i
	return -1


## 这一种手里还剩几枚能往诀链上放（入了库的 − 诀链上已经排着的）
func _avail(id: String) -> int:
	return FjStore.own_count(id) - FjStore.used_in(chain.slice(0, n_slots), id)


func _say(msg: String) -> void:
	_note = msg
	_note_t = 2.6


func _put(slot: int, id: String) -> void:
	if str(chain[slot]) != id and _avail(id) <= 0:
		_shake = 1.0
		sel = id
		var own := FjStore.own_count(id)
		_say("还没寻到「%s」：去大世界里打怪、摸机缘" % str(FjDefs.info(id).get("name", id)) if own <= 0
				else "「%s」只有 %d 枚，都排上了" % [str(FjDefs.info(id).get("name", id)), own])
		Sfx.play("block", -12.0, 0.9)
		return
	chain[slot] = id
	_pop[slot] = 1.0
	sel = id
	_recompile()
	Sfx.play("pickup", -9.0, 1.15 if FjDefs.is_mod(id) else 0.95)


func _take(slot: int) -> void:
	if str(chain[slot]) == "":
		return
	sel = str(chain[slot])
	chain[slot] = ""
	_pop[slot] = 0.6
	_recompile()
	Sfx.play("ui_click", -8.0, 1.2)


func _apply_preset(p: Array) -> void:
	sel_art = ""
	var src: Array = p[1]
	for i in n_slots:
		chain[i] = str(src[i]) if i < src.size() else ""
		_pop[i] = 1.0 - 0.08 * float(i)
	_fit_say()
	sel = ""
	_recompile()
	Sfx.play("pickup", -7.0, 0.85)


# ------------------------------------------------------------------ 位置

func _slot_x0() -> float:
	var n := FjDefs.SLOT_MAX
	return (W - (float(n) * SLOT + float(n - 1) * SLOT_GAP)) * 0.5


func _slot_c(i: int) -> Vector2:
	return Vector2(_slot_x0() + SLOT * 0.5 + float(i) * (SLOT + SLOT_GAP), SLOT_Y)


func _tray_c(j: int) -> Vector2:
	var n := _tray_n()
	var sep := 30.0 if tab == 0 else 0.0
	var total := float(n) * TRAY + float(n - 1) * TRAY_GAP + sep
	var x := (W - total) * 0.5 + 40.0 + TRAY * 0.5 + float(j) * (TRAY + TRAY_GAP)
	if tab == 0 and j >= FjDefs.SPELL_ORDER.size():
		x += sep
	return Vector2(x, TRAY_Y)


func _preset_rect(i: int) -> Rect2:
	# 入门诀谱在上，隔一行小标题，下面是神通
	return Rect2(_xl + 30.0, 132.0 + 40.0 * float(i) + (36.0 if i >= _presets.size() else 0.0), 170.0, 34.0)


## 左列第 i 条是什么：["starter", 下标] / ["art", id]
func _left_entries() -> Array:
	var out: Array = []
	for i in _presets.size():
		out.append(["starter", i])
	for id: String in FjArts.ORDER:
		if FjArts.pieces(id).size() <= n_slots:
			out.append(["art", id])
	return out


func _xslot_c(i: int) -> Vector2:
	return Vector2(_xr - 96.0, 196.0 + 112.0 * float(i))


func _tab_rect(i: int) -> Rect2:
	return Rect2(_xl + 34.0, TRAY_Y - 56.0 + 38.0 * float(i), 92.0, 33.0)


## 右上角「隐藏界面」的眼睛
func _eye_c() -> Vector2:
	return Vector2(_xr - 62.0, _yt + 60.0)


func _tray_n() -> int:
	return FjRules.ORDER.size() if tab == 1 else _tray_ids.size()


func _to_design(p: Vector2) -> Vector2:
	return (p - _off) / _k


func _slot_at(p: Vector2) -> int:
	for i in FjDefs.SLOT_MAX:
		if absf(p.x - _slot_c(i).x) <= SLOT * 0.5 + SLOT_GAP * 0.5 and absf(p.y - SLOT_Y) <= SLOT * 0.5 + 10.0:
			return i
	return -1


func _tray_at(p: Vector2) -> int:
	for j in _tray_n():
		if p.distance_to(_tray_c(j)) <= TRAY * 0.5 + TRAY_GAP * 0.5:
			return j
	return -1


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
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var p := _to_design(mb.position)
		if mb.pressed:
			_press(p)
		else:
			_release(p)
		accept_event()
	elif e is InputEventMouseMotion:
		var p := _to_design((e as InputEventMouseMotion).position)
		if not ui_off:
			_hover_slot = _slot_at(p)
			if not _drag.is_empty():
				_drag["pos"] = p
				if p.distance_to(_drag["start"] as Vector2) > 12.0:
					_drag["moved"] = true
		accept_event()


func _press(p: Vector2) -> void:
	if p.distance_to(_eye_c()) <= 44.0:
		_toggle_ui()
		return
	if ui_off:
		return          # 界面收着：别的都点不着
	_reveal = {}
	var left := _left_entries()
	for i in left.size():
		if _preset_rect(i).has_point(p):
			var e: Array = left[i]
			if str(e[0]) == "starter":
				sel_art = ""
				_apply_preset(_presets[int(e[1])])
			else:
				_tap_art(str(e[1]))
			return
	for k in 3:
		if _tab_rect(k).has_point(p):
			var i := int(TAB_ORDER[k])
			if tab != i:
				tab = i
				_tray_ids = _tray_b if tab == 2 else _tray_a
				_in = minf(_in, 0.55)
				Sfx.play("ui_click", -8.0, 1.1)
			return
	for i in x_slots:
		if p.distance_to(_xslot_c(i)) <= XSLOT * 0.56:
			if i < xinfa.size():
				sel = "x:" + str(xinfa[i])
				sel_art = ""
				xinfa.remove_at(i)
				_recompile()
				Sfx.play("ui_click", -8.0, 1.2)
			else:
				tab = 1
			return
	var s := _slot_at(p)
	if s >= 0 and s < n_slots and str(chain[s]) != "":
		_drag = {"id": str(chain[s]), "from": s, "pos": p, "start": p, "moved": false}
		sel = str(chain[s])
		sel_art = ""
		return
	var j := _tray_at(p)
	if j >= 0:
		sel_art = ""
		if tab == 1:
			_tap_xinfa(str(FjRules.ORDER[j]), j)
			return
		_drag = {"id": str(_tray_ids[j]), "from": -1, "pos": p, "start": p, "moved": false}
		sel = str(_tray_ids[j])
		_tray_pop[j] = 1.0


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
	_say("还缺 " + "、".join(parts) + "（空着的诀位）")


## 点托盘里的一条心法：装上（已经装着 = 卸下）；心法位满了抖一下
func _tap_xinfa(id: String, j: int) -> void:
	sel = "x:" + id
	_tray_pop[j] = 1.0
	if not _owned.has(id):
		_say("心法「%s」还没寻到：大世界里的精英、首领、机缘点会掉" % str(FjRules.XINFA[id]["name"]))
		Sfx.play("block", -12.0, 0.9)
		return
	if xinfa.has(id):
		xinfa.erase(id)
		Sfx.play("ui_click", -8.0, 1.2)
	elif xinfa.size() < x_slots:
		xinfa.append(id)
		_xpop[xinfa.size() - 1] = 1.0
		Sfx.play("pickup", -8.0, 1.25)
	else:
		_shake = 1.0
		Sfx.play("block", -12.0, 0.9)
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
	Sfx.play("pickup", -7.0, 0.85)


func _release(p: Vector2) -> void:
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
				Sfx.play("block", -12.0, 0.9)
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
			Sfx.play("pickup", -9.0, 1.05)
		else:
			_put(s, id)
	elif from >= 0:
		_take(from)       # 拖出去 = 取下


# ------------------------------------------------------------------ 画

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_in = minf(_in + dt * 2.6, 1.0)
	_ui = move_toward(_ui, 0.0 if ui_off else 1.0, dt * 3.6)
	self_modulate.a = _ease(_ui)
	if _back != null:
		_back.modulate.a = self_modulate.a
		_back.visible = _ui > 0.02
	if _eye != null:
		_eye.queue_redraw()
	for i in _pop.size():
		_pop[i] = maxf(float(_pop[i]) - dt * 4.0, 0.0)
		_lit[i] = maxf(float(_lit[i]) - dt * 2.2, 0.0)
	for j: Variant in _tray_pop.keys():
		_tray_pop[j] = maxf(float(_tray_pop[j]) - dt * 5.0, 0.0)
	for j: Variant in _xpop.keys():
		_xpop[j] = maxf(float(_xpop[j]) - dt * 4.0, 0.0)
	if not _reveal.is_empty():
		_reveal["t"] = float(_reveal["t"]) + dt
		if float(_reveal["t"]) > 3.2:
			_reveal = {}
	_shake = maxf(_shake - dt * 3.5, 0.0)
	if _note_t > 0.0:
		_note_t -= dt
		if _note_t <= 0.0:
			_note = ""
	_power = lerpf(_power, float(comp.get("power", 0.0)), 1.0 - exp(-10.0 * dt))
	if _real >= 0.0:
		_real_show = lerpf(_real_show, _real, 1.0 - exp(-8.0 * dt))
	queue_redraw()


func _ease(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)


func _draw() -> void:
	# 收起时各块往自己那一边退出去（顶栏往上、两列往两边、底栏往下），同时整体淡掉（self_modulate）
	var gone := 1.0 - _ease(_ui)
	var slide := (1.0 - _ease(_in)) * 120.0 + gone * 420.0
	var sc := Vector2(_k, _k)
	# 底栏的底：往上淡出去的墨蓝，顶上一道金线
	draw_set_transform(_off + Vector2(0.0, slide) * _k, 0.0, sc)
	var c0 := Color(0.02, 0.022, 0.05, 0.0)
	var c1 := Color(0.02, 0.022, 0.05, 0.9)
	draw_polygon(PackedVector2Array([Vector2(-600, DOCK_TOP - 64.0), Vector2(W + 600, DOCK_TOP - 64.0), Vector2(W + 600, DOCK_TOP), Vector2(-600, DOCK_TOP)]),
			PackedColorArray([c0, c0, c1, c1]))
	draw_rect(Rect2(-600.0, DOCK_TOP, W + 1200.0, H - DOCK_TOP + 600.0), c1)
	_rule(Vector2(W * 0.5, DOCK_TOP + 2.0), 1180.0, 0.5)
	# 顶栏：题字｜数值｜境界 · 诀位
	draw_set_transform(_off + Vector2(0.0, -gone * 140.0) * _k, 0.0, sc)
	_str(_fb, Vector2(_xl + 122.0, _yt + 76.0), "法诀", 54, GOLD.lightened(0.2), 0, 8)
	_str(_fk, Vector2(_xr - 112.0, _yt + 70.0), _tag_text(), 28, TEXT, 2, 6)
	_draw_stats()
	draw_set_transform(_off + Vector2(-gone * 300.0, 0.0) * _k, 0.0, sc)
	_draw_presets()
	draw_set_transform(_off + Vector2(gone * 300.0, 0.0) * _k, 0.0, sc)
	_draw_xslots()
	draw_set_transform(_off, 0.0, sc)
	_draw_reveal()
	draw_set_transform(_off + Vector2(0.0, slide) * _k, 0.0, sc)
	_draw_info()
	_draw_chain()
	_draw_tabs()
	_draw_tray()
	_draw_drag()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _tag_text() -> String:
	return "%s · %d 诀位" % [REALM_NAMES[clampi(realm_idx, 0, 7)], n_slots]


## 一道两头收尖的金线，中间一颗小菱
func _rule(c: Vector2, w: float, a: float) -> void:
	var n := 24
	for i in n:
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var al := a * sin(u0 * PI)
		draw_line(c + Vector2((u0 - 0.5) * w, 0.0), c + Vector2((u1 - 0.5) * w, 0.0), Color(GOLD, al), 1.5, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 0), c + Vector2(0, -5), c + Vector2(7, 0), c + Vector2(0, 5)]), Color(GOLD, a * 1.6))


## align：0 左、1 中、2 右；ol = 墨色描边的粗细
func _str(f: Font, p: Vector2, s: String, fs: int, col: Color, align := 0, ol := 0) -> float:
	var ts := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var q := p
	if align == 1:
		q.x -= ts.x * 0.5
	elif align == 2:
		q.x -= ts.x
	if ol > 0:
		draw_string_outline(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ol, Color(0.02, 0.02, 0.05, 0.85 * col.a))
	draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return ts.x


func _sw(f: Font, s: String, fs: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## 一段字（先排后画：排出来的位置自检也要用）：左下基线 (x, y)
func _run(f: Font, s: String, fs: int, col: Color, x: float, y: float, ol := 0) -> Dictionary:
	return {"f": f, "s": s, "fs": fs, "c": col, "x": x, "y": y, "w": _sw(f, s, fs), "ol": ol}


func _run_box(r: Dictionary) -> Rect2:
	var fs := float(r["fs"])
	return Rect2(float(r["x"]), float(r["y"]) - fs * 0.92, minf(float(r["w"]), float(r.get("max", 1.0e6))), fs * 1.18)


func _draw_run(r: Dictionary) -> void:
	var f: Font = r["f"]
	var q := Vector2(float(r["x"]), float(r["y"]))
	var mw := float(r.get("max", -1.0))
	var col: Color = r["c"]
	if int(r["ol"]) > 0:
		draw_string_outline(f, q, str(r["s"]), HORIZONTAL_ALIGNMENT_LEFT, mw, int(r["fs"]), int(r["ol"]), Color(0.02, 0.02, 0.05, 0.85 * col.a))
	draw_string(f, q, str(r["s"]), HORIZONTAL_ALIGNMENT_LEFT, mw, int(r["fs"]), col)


# ---------- 顶栏正中：这一轮的数（威力 / 灵力 / 一轮 / 实测）----------

## 四个数排成一条，整条居中。每个数留一个最小宽度：数字滚动时整条不跟着左右挪
func _stat_layout() -> Dictionary:
	var items := [
		["威力", "%.1f" % _power, GOLD.lightened(0.25), 58.0],
		["灵力", "%.0f" % float(comp.get("mp", 0.0)), Color(0.6, 0.82, 1.0), 44.0],
		["一轮", "%.1f 秒" % float(comp.get("time", 0.0)), TEXT, 92.0],
		["实测", ("%.1f" % _real_show) if _real >= 0.0 else "—", Color(1.0, 0.62, 0.45), 72.0],
	]
	var lab_c := Color(0.74, 0.72, 0.74)
	var gap := 40.0
	var widths: Array = []
	var total := 0.0
	for it: Array in items:
		var w := _sw(_fk, str(it[0]), 22) + 10.0 + maxf(_sw(_fk, str(it[1]), 30), float(it[3]))
		widths.append(w)
		total += w
	total += gap * float(items.size() - 1)
	var y := _yt + 68.0
	var x := W * 0.5 - total * 0.5
	var runs: Array = []
	var ticks: Array = []
	for i in items.size():
		var it: Array = items[i]
		var r0 := _run(_fk, str(it[0]), 22, lab_c, x, y - 1.0, 5)
		runs.append(r0)
		runs.append(_run(_fk, str(it[1]), 30, it[2], x + float(r0["w"]) + 10.0, y, 6))
		x += float(widths[i])
		if i < items.size() - 1:
			ticks.append(Vector2(x + gap * 0.5, y - 10.0))
		x += gap
	return {"runs": runs, "ticks": ticks, "box": Rect2(W * 0.5 - total * 0.5 - 26.0, y - 37.0, total + 52.0, 52.0)}


func _draw_stats() -> void:
	var lay := _stat_layout()
	var box: Rect2 = lay["box"]
	# 一片半透的墨玉托着（底下是台子的天，法术的光会从后面过）
	_sb_tok.bg_color = Color(0.02, 0.022, 0.05, 0.5)
	_sb_tok.border_color = Color(GOLD, 0.22)
	_sb_tok.set_border_width_all(1)
	_sb_tok.set_corner_radius_all(26)
	draw_style_box(_sb_tok, box)
	for r: Dictionary in (lay["runs"] as Array):
		_draw_run(r)
	for p: Vector2 in (lay["ticks"] as Array):
		draw_colored_polygon(PackedVector2Array([p + Vector2(-4, 0), p + Vector2(0, -4), p + Vector2(4, 0), p + Vector2(0, 4)]), Color(GOLD, 0.45))


func _draw_presets() -> void:
	var left := _left_entries()
	var first_art := true
	for i in left.size():
		var e: Array = left[i]
		var u := _ease(_in * 1.6 - 0.05 * float(i))
		var r := _preset_rect(i)
		var hx := r.position.x + 6.0
		r.position.x -= (1.0 - u) * 60.0
		var txt := ""
		var cur := false
		var col := TEXT
		var line := Color(GOLD, 0.4)
		var bg := Color(0.05, 0.05, 0.1, 0.82)
		if str(e[0]) == "starter":
			var pr: Array = _presets[int(e[1])]
			txt = str(pr[0])
			cur = _same_chain(pr[1] as Array)
			if i == 0:
				_str(_fk, Vector2(hx, r.position.y - 10.0), "诀谱", 22, Color(DIM, u), 0, 4)
		else:
			var id := str(e[1])
			if first_art:
				first_art = false
				_str(_fk, Vector2(hx, r.position.y - 10.0), "神通", 22, Color(ART_GOLD.darkened(0.15), u), 0, 4)
			var known := FjStore.knows(id)
			var hint := FjStore.has_hint(id)
			cur = sel_art == id
			if known:
				txt = FjArts.name_of(id)
				col = ART_GOLD.lightened(0.15)
				line = Color(ART_GOLD, 0.75)
				bg = Color(0.16, 0.11, 0.04, 0.86)
			elif hint:
				txt = "残谱 · " + str(FjArts.pieces(id).size()) + " 枚"
				col = Color(0.82, 0.74, 0.6)
				line = Color(GOLD, 0.35)
			else:
				txt = "？？？"
				col = Color(DIM, 0.75)
				line = Color(DIM, 0.25)
		_sb_tok.bg_color = Color(bg, bg.a * u) if not cur else Color(0.32, 0.21, 0.08, 0.92 * u)
		_sb_tok.border_color = Color(line, (1.0 if cur else line.a) * u)
		_sb_tok.set_border_width_all(2)
		_sb_tok.set_corner_radius_all(17)
		draw_style_box(_sb_tok, r)
		_str(_fk if str(e[0]) == "starter" or not FjStore.knows(str(e[1])) else _fb, r.position + Vector2(r.size.x * 0.5, 25.0), txt, 22, Color(col, u), 1)


## 右边的心法位：一列六角玉印，装着的写名字，没到境界的锁着
func _draw_xslots() -> void:
	var max_n := int(FjRules.SLOTS[FjRules.SLOTS.size() - 1])
	_str(_fk, Vector2(_xr - 96.0, 128.0), "心法", 24, Color(DIM, _ease(_in)), 1, 4)
	for i in max_n:
		var u := _ease(_in * 1.6 - 0.08 * float(i))
		var c := _xslot_c(i) + Vector2((1.0 - u) * 60.0, 0.0)
		var locked := i >= x_slots
		var pop := float(_xpop.get(i, 0.0))
		if i < xinfa.size():
			var id := str(xinfa[i])
			_xtoken(c + Vector2(0.0, -8.0 * sin(pop * PI)), XSLOT * 0.5 * (1.0 + 0.2 * sin(pop * PI)), id, u, 0.6, true)
			_str(_fb, c + Vector2(-XSLOT * 0.5 - 16.0, 9.0), str(FjRules.XINFA[id]["name"]), 28, Color((FjRules.XINFA[id]["col"] as Color).lightened(0.2), u), 2, 6)
		else:
			_hex(c, XSLOT * 0.5, Color(0.04, 0.045, 0.085, (0.8 if not locked else 0.5) * u), Color(GOLD, (0.5 if not locked else 0.15) * u), 2.0)
			if locked:
				_lock_at(c, u, _xinfa_realm(i))
			else:
				draw_circle(c, 5.0, Color(GOLD, 0.3 * u), true, -1.0, true)


## 第 i 个心法位哪一境开
func _xinfa_realm(i: int) -> String:
	for r in FjRules.SLOTS.size():
		if int(FjRules.SLOTS[r]) > i:
			return REALM_NAMES[r]
	return ""


func _lock_at(c: Vector2, u: float, realm_name: String) -> void:
	var col := Color(0.55, 0.52, 0.5, 0.55 * u)
	draw_arc(c + Vector2(0.0, -14.0), 9.0, PI, TAU, 14, col, 3.0, true)
	draw_rect(Rect2(c + Vector2(-13.0, -14.0), Vector2(26.0, 20.0)), col)
	if realm_name != "":
		_str(_fk, c + Vector2(0.0, 33.0), realm_name, 21, Color(DIM, 0.8 * u), 1)


func _hex(c: Vector2, r: float, fill: Color, line: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 6:
		var a := TAU * float(k) / 6.0 + PI / 6.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, line, w, true)


## 一条心法：六角玉印（和圆的修饰、方的法术分得开）
func _xtoken(c: Vector2, r: float, id: String, a: float, glow: float, on: bool) -> void:
	var inf: Dictionary = FjRules.XINFA[id]
	var col: Color = inf["col"]
	var al := a * (1.0 if on else 0.42)
	if glow > 0.01 and on:
		_hex(c, r * 1.16, Color(col, 0.16 * glow * al), Color(col, 0.0), 1.0)
	_hex(c, r, Color(Color(0.05, 0.06, 0.09).lerp(col, 0.14), 0.97 * al), Color(col.lerp(Color.WHITE, 0.3 * glow), al), 3.0)
	_hex(c, r * 0.8, Color(0, 0, 0, 0), Color(GOLD, 0.22 * al), 1.0)
	var glyph := str(inf["glyph"])
	var fs := int(r * 1.05)
	var ts := _fb.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(_fb, c + Vector2(-ts.x * 0.5, fs * 0.36), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.lightened(0.35), al))


## 托盘左头的两个页签：法诀 / 心法
func _draw_tabs() -> void:
	for k in 3:
		var r := _tab_rect(k)
		var on := tab == int(TAB_ORDER[k])
		_sb_tok.bg_color = Color(0.3, 0.2, 0.08, 0.92) if on else Color(0.05, 0.05, 0.1, 0.8)
		_sb_tok.border_color = Color(GOLD, 0.9 if on else 0.35)
		_sb_tok.set_border_width_all(2)
		_sb_tok.set_corner_radius_all(20)
		draw_style_box(_sb_tok, r)
		_str(_fk, r.position + Vector2(r.size.x * 0.5, 24.0), str(TAB_NAMES[int(TAB_ORDER[k])]), 22, GOLD.lightened(0.3) if on else DIM, 1)


## 右上角那只眼睛（画在 _eye 这个子节点上，96 × 96、圆心在正中）：界面在 = 睁着的眼；收起后 = 小一号、半透、斜着划一道
func _draw_eye() -> void:
	var c := Vector2(48.0, 48.0)
	var u := _ease(_ui)
	var a := _ease(_in) * lerpf(0.6, 1.0, u)
	var r := lerpf(24.0, 30.0, u)
	_eye.draw_circle(c, r, Color(0.03, 0.035, 0.07, 0.74 * a), true, -1.0, true)
	_eye.draw_arc(c, r, 0.0, TAU, 44, Color(GOLD, 0.6 * a), 2.0, true)
	var w := r * 0.6
	var h := r * 0.34
	var pts := PackedVector2Array()
	for i in 13:
		var v := float(i) / 12.0
		pts.append(c + Vector2(lerpf(-w, w, v), -h * sin(v * PI)))
	for i in 13:
		var v := float(i) / 12.0
		pts.append(c + Vector2(lerpf(w, -w, v), h * sin(v * PI)))
	pts.append(pts[0])
	var ink := Color(GOLD.lightened(0.25), a)
	_eye.draw_polyline(pts, ink, 2.2, true)
	_eye.draw_circle(c, r * 0.15, ink, true, -1.0, true)
	if u < 0.98:
		var d := Vector2(w * 0.95, h + 5.0)
		_eye.draw_line(c - d, c + d, Color(0.03, 0.035, 0.07, a * (1.0 - u)), 6.0, true)
		_eye.draw_line(c - d, c + d, Color(ink, a * (1.0 - u)), 2.4, true)


func _reveal_c() -> Vector2:
	return Vector2(_xl + 432.0, 176.0)


## 悟得神通：一行大字（金、墨边），底下一道金线展开；点一下或三秒后散。
## 摆在左上那块空水面上（左列和木人之间）：斜俯视下木人占着画面中段到右上，题字别把正在演的这一道盖住
func _draw_reveal() -> void:
	if _reveal.is_empty():
		return
	var t := float(_reveal["t"])
	var id := str(_reveal["id"])
	var a := clampf(t / 0.18, 0.0, 1.0) * (1.0 - smoothstep(2.6, 3.2, t))
	var c := _reveal_c()
	var pop := 1.0 + 0.35 * pow(1.0 - clampf(t / 0.32, 0.0, 1.0), 3.0)
	var nm := FjArts.name_of(id)
	var fs := int(88.0 * pop)
	var ts := _fb.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	# 底下一片压暗：从左边铺过来、到木人那边淡没，上下两头也淡出去（不是一条横贯全屏的黑带）
	var k0 := Color(0.0, 0.0, 0.02, 0.0)
	var k1 := Color(0.0, 0.0, 0.02, 0.42 * a)
	var y0 := c.y - 84.0
	var y1 := c.y + 74.0
	var xa := -600.0
	var xb := c.x + 120.0
	var xc := c.x + 330.0
	for band: Array in [[y0 - 26.0, y0, 0.0, 1.0], [y0, y1, 1.0, 1.0], [y1, y1 + 26.0, 1.0, 0.0]]:
		var ct := k0.lerp(k1, float(band[2]))
		var cb := k0.lerp(k1, float(band[3]))
		draw_polygon(PackedVector2Array([Vector2(xa, band[0]), Vector2(xb, band[0]), Vector2(xb, band[1]), Vector2(xa, band[1])]), PackedColorArray([ct, ct, cb, cb]))
		draw_polygon(PackedVector2Array([Vector2(xb, band[0]), Vector2(xc, band[0]), Vector2(xc, band[1]), Vector2(xb, band[1])]), PackedColorArray([ct, k0, k0, cb]))
	_str(_fk, c + Vector2(0.0, -56.0), "悟 得 神 通", 26, Color(TEXT, a), 1, 6)
	var q := c + Vector2(-ts.x * 0.5, fs * 0.34 + 6.0)
	draw_string_outline(_fb, q, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 16, Color(0.05, 0.02, 0.0, 0.9 * a))
	draw_string(_fb, q, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ART_GOLD.lerp(Color.WHITE, 0.6 * (1.0 - clampf(t / 0.5, 0.0, 1.0))), a))
	# （那一句说明不在这儿再写一遍：悟得的同时它就选中了，底栏的说明行里正写着）
	_rule(c + Vector2(0.0, 60.0), 420.0 * _ease(t / 0.5), 0.9 * a)


func _same_chain(src: Array) -> bool:
	for i in n_slots:
		if str(chain[i]) != (str(src[i]) if i < src.size() else ""):
			return false
	return true


# ---------- 说明行：选中的那一条（神通 / 心法 / 法术 / 修饰）----------

## 诀位上面那一行现在该写什么：{"runs": [一段段字], "tokens": [[中心, id（"" = 还没露出来的那一枚）], …]}。
## 名字 + 一句话从左往右排，耗费靠右。一行摆不下：先把那句话的字缩到 21；还不行，耗费顶到上一行；再不行，那句话按宽度截断。
## （数值那几个数不在这一行了 —— 以前它们在左、说明在右，心法的说明一长就撞在一起）
func _info_layout() -> Dictionary:
	var x0 := _slot_x0() + 4.0
	var x1 := _slot_x0() + float(FjDefs.SLOT_MAX) * SLOT + float(FjDefs.SLOT_MAX - 1) * SLOT_GAP - 4.0
	var y := INFO_Y
	var runs: Array = []
	var tokens: Array = []
	var nm := ""
	var nm_col := GOLD
	var tip := ""
	var cost := ""
	if _note != "":
		var na := clampf(_note_t / 0.4, 0.0, 1.0)
		runs.append(_run(_fk, _note, 24, Color(1.0, 0.7, 0.55, na), x0, y))
		return {"runs": runs, "tokens": tokens}
	if sel_art != "":
		if FjStore.knows(sel_art):
			nm = FjArts.name_of(sel_art)
			nm_col = ART_GOLD.lightened(0.2)
			tip = str(FjArts.ARTS[sel_art]["tip"])
		elif FjStore.has_hint(sel_art):
			# 残谱：配方只露出一部分
			var r0 := _run(_fb, "残谱", 34, Color(0.82, 0.74, 0.6), x0, y + 2.0)
			runs.append(r0)
			var ps: Array = FjArts.pieces(sel_art)
			var shown: Array = FjArts.ARTS[sel_art]["hint"]
			var cx := x0 + float(r0["w"]) + 44.0
			for k in ps.size():
				tokens.append([Vector2(cx, y - 11.0), str(ps[k]) if shown.has(k) else ""])
				cx += 54.0
			return {"runs": runs, "tokens": tokens}
		else:
			runs.append(_run(_fk, "这道神通的残谱还没寻到", 24, DIM, x0, y))
			return {"runs": runs, "tokens": tokens}
	elif sel.begins_with("x:"):
		var xi: Dictionary = FjRules.XINFA[sel.substr(2)]
		nm = str(xi["name"])
		nm_col = (xi["col"] as Color).lightened(0.25)
		tip = str(xi["tip"])
	elif sel == "":
		runs.append(_run(_fk, "修饰只管它右边最近的那道法术", 24, DIM, x0, y))
		return {"runs": runs, "tokens": tokens}
	else:
		var inf := FjDefs.info(sel)
		nm = str(inf.get("name", ""))
		nm_col = ((inf["col"] as Color) if FjDefs.is_spell(sel) else (CAT.get(sel, GOLD) as Color)).lightened(0.25)
		tip = str(inf.get("tip", ""))
		cost = _cost_text(sel)
		var own := FjStore.own_count(sel)
		if own <= 0:
			tip = "还没寻到 —— " + tip
		elif not FjStore.own_all():
			cost = "有 %d 枚 · " % own + cost
	var r_nm := _run(_fb, nm, 36, nm_col, x0, y + 2.0)
	runs.append(r_nm)
	var tx := x0 + float(r_nm["w"]) + 18.0
	var tfs := 24
	var cw := _sw(_fk, cost, 22) if cost != "" else 0.0
	var room := x1 - tx - ((cw + 28.0) if cost != "" else 0.0)
	var cost_up := false
	if _sw(_fk, tip, tfs) > room:
		tfs = 21
		if _sw(_fk, tip, tfs) > room and cost != "":
			cost_up = true
			room = x1 - tx
	var r_tip := _run(_fk, tip, tfs, TEXT, tx, y)
	if float(r_tip["w"]) > room:
		r_tip["max"] = room
	runs.append(r_tip)
	if cost != "":
		runs.append(_run(_fk, cost, 22, DIM, x1 - cw, (y - 38.0) if cost_up else y))
	return {"runs": runs, "tokens": tokens}


func _draw_info() -> void:
	var lay := _info_layout()
	for r: Dictionary in (lay["runs"] as Array):
		_draw_run(r)
	for tk: Array in (lay["tokens"] as Array):
		var c: Vector2 = tk[0]
		if str(tk[1]) != "":
			_token(c, 22.0, str(tk[1]), 1.0, false, 0.0)
		else:
			draw_circle(c, 22.0, Color(0.07, 0.07, 0.1, 0.95), true, -1.0, true)
			draw_arc(c, 21.0, 0.0, TAU, 32, Color(GOLD, 0.4), 2.0, true)
			_str(_fk, c + Vector2(0.0, 10.0), "？", 28, Color(GOLD, 0.7), 1)


func _cost_text(id: String) -> String:
	if FjDefs.is_spell(id):
		var sp: Dictionary = FjDefs.SPELLS[id]
		return "伤害 %.1f · 灵力 %.0f · 间隔 %.2f 秒" % [float(sp["dmg"]), float(sp["mp"]), float(sp["delay"])]
	var md: Dictionary = FjDefs.MODS[id]
	var parts: Array = []
	if md.has("mp_k"):
		parts.append("灵力 ×%.1f" % float(md["mp_k"]))
	if md.has("mp_add"):
		parts.append("灵力 +%.0f" % float(md["mp_add"]))
	if md.has("delay_k"):
		parts.append("间隔 ×%.1f" % float(md["delay_k"]))
	if md.has("delay_add"):
		parts.append("间隔 %+.2f 秒" % float(md["delay_add"]))
	return " · ".join(parts)


# ---------- 自检：各块界面占的框 ----------

## 现在画面上每一块界面占的框（设计稿坐标，按落定以后的位置算，不算进场 / 弹一下的动画）：[[标签, Rect2], …]。
## fj_show.gd 拿它查「有没有两块压在一起 / 有没有哪块伸到屏幕外」。新加一块界面记得也登记到这儿
func ui_boxes() -> Array:
	var out: Array = []
	out.append(["返回", Rect2(_xl + 26.0, _yt + 22.0, 76.0, 76.0)])
	out.append(["题字", _run_box(_run(_fb, "法诀", 54, GOLD, _xl + 122.0, _yt + 76.0))])
	var tag := _tag_text()
	out.append(["境界", _run_box(_run(_fk, tag, 28, TEXT, _xr - 112.0 - _sw(_fk, tag, 28), _yt + 70.0))])
	out.append(["眼睛", Rect2(_eye_c() - Vector2(31.0, 31.0), Vector2(62.0, 62.0))])
	out.append(["数值", (_stat_layout()["box"] as Rect2)])
	# 左列
	var left := _left_entries()
	for i in left.size():
		out.append(["左列%d" % i, _preset_rect(i)])
	if not left.is_empty():
		out.append(["左列题", Rect2(_xl + 36.0, _preset_rect(0).position.y - 32.0, 48.0, 26.0)])
	# 右列
	out.append(["心法题", Rect2(_xr - 96.0 - 26.0, 128.0 - 23.0, 52.0, 29.0)])
	var max_n := int(FjRules.SLOTS[FjRules.SLOTS.size() - 1])
	for i in max_n:
		var c := _xslot_c(i)
		var r := Rect2(c - Vector2(XSLOT, XSLOT) * 0.5, Vector2(XSLOT, XSLOT))
		if i < xinfa.size():
			var nm := str(FjRules.XINFA[str(xinfa[i])]["name"])
			var nw := _sw(_fb, nm, 28)
			r = r.merge(_run_box(_run(_fb, nm, 28, TEXT, c.x - XSLOT * 0.5 - 16.0 - nw, c.y + 9.0)))
		out.append(["心法位%d" % i, r])
	# 底栏
	var lay := _info_layout()
	var k := 0
	for rn: Dictionary in (lay["runs"] as Array):
		out.append(["说明%d" % k, _run_box(rn)])
		k += 1
	for tk: Array in (lay["tokens"] as Array):
		out.append(["说明%d" % k, Rect2((tk[0] as Vector2) - Vector2(22.0, 22.0), Vector2(44.0, 44.0))])
		k += 1
	var sx0 := _slot_x0()
	out.append(["诀位", Rect2(sx0, SLOT_Y - SLOT * 0.5, _slot_c(FjDefs.SLOT_MAX - 1).x + SLOT * 0.5 - sx0, SLOT + 44.0)])
	for i in 3:
		out.append(["页签%d" % i, _tab_rect(i)])
	var ta := _tray_c(0)
	var tb := _tray_c(_tray_n() - 1)
	var widest := 0.0
	for j in _tray_n():
		var nm2 := str(FjRules.XINFA[str(FjRules.ORDER[j])]["name"]) if tab == 1 else str(FjDefs.info(str(_tray_ids[j])).get("name", ""))
		widest = maxf(widest, _sw(_fk, nm2, 21))
	var pad := maxf(TRAY * 0.5, widest * 0.5)
	out.append(["托盘", Rect2(ta.x - pad, TRAY_Y - TRAY * 0.5 - 6.0, tb.x - ta.x + pad * 2.0, TRAY + 6.0 + 30.0)])
	# 悟得神通的题字（演着的时候）
	if not _reveal.is_empty():
		var c2 := _reveal_c()
		var hw := maxf(_sw(_fb, FjArts.name_of(str(_reveal["id"])), 88), 320.0) * 0.5
		out.append(["题神通", Rect2(c2.x - hw, c2.y - 82.0, hw * 2.0, 150.0)])
	return out


## 哪些框互相压住 / 伸到屏幕外了（空 = 没问题）
func ui_overlaps() -> Array:
	var out: Array = []
	var boxes := ui_boxes()
	var screen := Rect2(-_off.x / _k, _yt, W + 2.0 * _off.x / _k, H - _yt).grow(0.5)
	for i in boxes.size():
		var a: Rect2 = (boxes[i] as Array)[1]
		if not screen.encloses(a):
			out.append("%s 伸到屏幕外 %s" % [str((boxes[i] as Array)[0]), str(a)])
		for j in range(i + 1, boxes.size()):
			var b: Rect2 = (boxes[j] as Array)[1]
			if a.grow(-1.0).intersects(b.grow(-1.0)):
				out.append("%s × %s" % [str((boxes[i] as Array)[0]), str((boxes[j] as Array)[0])])
	return out


func _draw_chain() -> void:
	var slot_unit: Array = comp.get("slot_unit", [])
	var dead: Dictionary = comp.get("dead", {})
	var over: Dictionary = comp.get("over", {})
	var units: Array = comp.get("units", [])
	var shake := sin(_t * 60.0) * 7.0 * _shake
	# 诀位之间一条流着光的线：出手的顺序从左往右
	var a := _slot_c(0) + Vector2(-SLOT * 0.5, 0.0)
	var b := _slot_c(n_slots - 1) + Vector2(SLOT * 0.5, 0.0)
	draw_line(a + Vector2(shake, 0), b + Vector2(shake, 0), Color(GOLD, 0.28), 2.0, true)
	var fu := fmod(_t * 0.35, 1.0)
	var fp := a.lerp(b, fu) + Vector2(shake, 0)
	draw_circle(fp, 4.0, Color(GOLD.lightened(0.4), 0.9 * sin(fu * PI)), true, -1.0, true)
	for i in FjDefs.SLOT_MAX:
		var u := _ease(_in * 1.8 - 0.05 * float(i))
		var c := _slot_c(i) + Vector2(shake if i < n_slots else 0.0, (1.0 - u) * 40.0)
		var locked := i >= n_slots
		var lit := float(_lit[i]) if i < _lit.size() else 0.0
		var hov := (not _drag.is_empty()) and bool(_drag["moved"]) and _hover_slot == i and not locked
		var sz := SLOT * (1.0 + 0.06 * lit + (0.08 if hov else 0.0))
		var rect := Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		var ucol := GOLD
		var in_art := false
		if i < slot_unit.size() and int(slot_unit[i]) >= 0:
			var un: Dictionary = units[int(slot_unit[i])]
			ucol = FjDefs.SPELLS[str((un["spells"] as Array)[0])]["col"]
			in_art = str(un.get("art", "")) != ""
		_sb_slot.bg_color = Color(0.045, 0.05, 0.095, 0.9 * u) if not locked else Color(0.03, 0.03, 0.05, 0.6 * u)
		_sb_slot.bg_color = _sb_slot.bg_color.lerp(Color(ucol, 0.9), 0.35 * lit)
		_sb_slot.border_color = Color(GOLD, (0.55 if not locked else 0.16) * u).lerp(Color(ucol.lightened(0.3), 1.0), maxf(lit, 0.8 if hov else 0.0))
		_sb_slot.set_border_width_all(3 if (lit > 0.05 or hov) else 2)
		if in_art:
			# 神通：这几个诀位镶一圈会呼吸的金边
			_sb_slot.border_color = _sb_slot.border_color.lerp(Color(ART_GOLD, u), 0.75 + 0.25 * sin(_t * 3.0))
			_sb_slot.set_border_width_all(3)
		draw_style_box(_sb_slot, rect)
		if locked:
			_lock(c, u)
			continue
		var id := str(chain[i])
		if id == "":
			draw_circle(c, 5.0, Color(GOLD, 0.25 * u), true, -1.0, true)
			continue
		if not _drag.is_empty() and bool(_drag["moved"]) and int(_drag["from"]) == i:
			continue      # 正拖着走的这一枚不在原地画
		var pop := float(_pop[i])
		_token(c + Vector2(0.0, -10.0 * sin(pop * PI) * pop), SLOT * 0.4 * (1.0 + 0.22 * sin(pop * PI)), id, u, dead.has(i) or over.has(i), lit)
	# 灵力池装不下的单元：红括线 + 写明要多少（它不会被放出来，后面的照常）
	for oi: Dictionary in (comp.get("over_info", []) as Array):
		var osl: Array = oi["slots"]
		if osl.is_empty():
			continue
		var oy := SLOT_Y + SLOT * 0.5 + 16.0
		var ox0 := _slot_c(int(osl[0])).x - SLOT * 0.5 + 8.0 + shake
		var ox1 := _slot_c(int(osl[osl.size() - 1])).x + SLOT * 0.5 - 8.0 + shake
		var oc := Color(1.0, 0.36, 0.3, 0.9 * _ease(_in))
		var seg := 14.0
		var ox := ox0
		while ox < ox1:
			draw_line(Vector2(ox, oy), Vector2(minf(ox + seg * 0.6, ox1), oy), oc, 2.5, true)
			ox += seg
		var omid := Vector2((ox0 + ox1) * 0.5, oy)
		var note := "要 %.0f 灵力 · 上限 %.0f" % [float(oi["mp"]), float(rules.get("mp_cap"))]
		var ow := _fk.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		draw_rect(Rect2(omid.x - ow * 0.5 - 8.0, oy - 6.0, ow + 16.0, 12.0), Color(0.02, 0.022, 0.05, 1.0))
		_str(_fk, omid + Vector2(0.0, 9.0), note, 21, oc, 1, 5)
	# 括线：一个出手单元
	for ui in units.size():
		var un: Dictionary = units[ui]
		var sl: Array = un["slots"]
		if sl.is_empty():
			continue
		var lo := int(sl[0])
		var hi := int(sl[sl.size() - 1])
		var col: Color = FjDefs.SPELLS[str((un["spells"] as Array)[0])]["col"]
		var lit := 0.0
		for s: int in sl:
			lit = maxf(lit, float(_lit[s]))
		var y := SLOT_Y + SLOT * 0.5 + 16.0
		var x0 := _slot_c(lo).x - SLOT * 0.5 + 8.0 + shake
		var x1 := _slot_c(hi).x + SLOT * 0.5 - 8.0 + shake
		var cc := Color(col.lightened(0.15 + 0.5 * lit), (0.7 + 0.3 * lit) * _ease(_in))
		var wd := 2.5 + 1.5 * lit
		draw_line(Vector2(x0, y - 8.0), Vector2(x0, y), cc, wd, true)
		draw_line(Vector2(x0, y), Vector2(x1, y), cc, wd, true)
		draw_line(Vector2(x1, y - 8.0), Vector2(x1, y), cc, wd, true)
		var mid := Vector2((x0 + x1) * 0.5, y)
		var art := str(un.get("art", ""))
		if art != "":
			# 神通：括线换成金的，底下写它的名字
			var gc := Color(ART_GOLD.lightened(0.3 * lit), _ease(_in))
			draw_line(Vector2(x0, y), Vector2(x1, y), gc, wd + 0.5, true)
			var nm2 := FjArts.name_of(art)
			var nw := _fb.get_string_size(nm2, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			draw_rect(Rect2(mid.x - nw * 0.5 - 10.0, y - 6.0, nw + 20.0, 12.0), Color(0.02, 0.022, 0.05, 1.0))
			_str(_fb, mid + Vector2(0.0, 11.0), nm2, 28, gc, 1, 6)
			continue
		draw_circle(mid, 13.0 + 3.0 * lit, Color(0.03, 0.03, 0.07, 0.95), true, -1.0, true)
		draw_arc(mid, 13.0 + 3.0 * lit, 0.0, TAU, 28, cc, 2.0, true)
		_str(_fk, mid + Vector2(0.0, 7.0), str(ui + 1), 21, cc.lightened(0.3), 1)


## 锁着的诀位：一把小锁 + 哪一境开
func _lock(c: Vector2, u: float) -> void:
	var col := Color(0.55, 0.52, 0.5, 0.55 * u)
	draw_arc(c + Vector2(0.0, -14.0), 9.0, PI, TAU, 14, col, 3.0, true)
	draw_rect(Rect2(c + Vector2(-13.0, -14.0), Vector2(26.0, 20.0)), col)
	var need := -1
	var idx := int(round((c.x - _slot_c(0).x) / (SLOT + SLOT_GAP)))
	for r in FjDefs.SLOTS.size():
		if int(FjDefs.SLOTS[r]) > idx:
			need = r
			break
	if need >= 0:
		_str(_fk, c + Vector2(0.0, 33.0), REALM_NAMES[need], 21, Color(DIM, 0.8 * u), 1)


func _draw_tray() -> void:
	if tab == 1:
		for j in FjRules.ORDER.size():
			var u := _ease(_in * 1.7 - 0.035 * float(j) - 0.15)
			var id := str(FjRules.ORDER[j])
			var pop := float(_tray_pop.get(j, 0.0))
			var c := _tray_c(j) + Vector2(0.0, (1.0 - u) * 50.0 - 6.0 * pop)
			var on := xinfa.has(id)
			_xtoken(c, TRAY * 0.48 * (1.0 + 0.1 * pop), id, u, 1.0 if on else 0.0, _owned.has(id))
			if on:
				draw_circle(c + Vector2(TRAY * 0.36, -TRAY * 0.36), 9.0, Color(1.0, 0.86, 0.5, u), true, -1.0, true)
			_str(_fk, c + Vector2(0.0, TRAY * 0.5 + 24.0), str(FjRules.XINFA[id]["name"]), 21, Color(TEXT if (on or sel == "x:" + id) else DIM, u), 1)
		return
	for j in _tray_ids.size():
		var u := _ease(_in * 1.7 - 0.035 * float(j) - 0.15)
		var id := str(_tray_ids[j])
		var pop := float(_tray_pop.get(j, 0.0))
		var c := _tray_c(j) + Vector2(0.0, (1.0 - u) * 50.0 - 6.0 * pop)
		var own := FjStore.own_count(id)
		var left := _avail(id)
		# 没有的：暗成一枚影子；有但都排上了：半暗
		var ua := u * (0.28 if own <= 0 else (0.55 if left <= 0 else 1.0))
		_token(c, TRAY * 0.44 * (1.0 + 0.1 * pop), id, ua, false, 0.5 if sel == id else 0.0)
		var nm := str(FjDefs.info(id).get("name", "")) if own > 0 else "未得"
		_str(_fk, c + Vector2(0.0, TRAY * 0.5 + 24.0), nm, 21, Color(TEXT if sel == id else DIM, u * (0.6 if own <= 0 else 1.0)), 1)
		if own > 0 and not FjStore.own_all():
			# 右上角一个小数：还能放几枚
			var bc := c + Vector2(TRAY * 0.34, -TRAY * 0.36)
			draw_circle(bc, 12.0, Color(0.06, 0.05, 0.05, 0.92 * u), true, -1.0, true)
			draw_arc(bc, 11.5, 0.0, TAU, 24, Color(GOLD, (0.7 if left > 0 else 0.3) * u), 1.5, true)
			_str(_fk, bc + Vector2(0.0, 7.0), str(maxi(left, 0)), 18, Color(TEXT if left > 0 else DIM, u), 1)
	if tab != 0:
		return
	# 法术和修饰之间一道小竖线
	var sx := (_tray_c(FjDefs.SPELL_ORDER.size() - 1).x + _tray_c(FjDefs.SPELL_ORDER.size()).x) * 0.5
	draw_line(Vector2(sx, TRAY_Y - 30.0), Vector2(sx, TRAY_Y + 30.0), Color(GOLD, 0.3 * _ease(_in)), 1.5, true)


func _draw_drag() -> void:
	if _drag.is_empty() or not bool(_drag["moved"]):
		return
	var p: Vector2 = _drag["pos"]
	draw_circle(p + Vector2(4.0, 10.0), SLOT * 0.46, Color(0, 0, 0, 0.35), true, -1.0, true)
	_token(p, SLOT * 0.46, str(_drag["id"]), 1.0, false, 0.6)


static var _mod_texs := {}


## 修饰的图标（没有图的退回老的圆钱 + 字）
static func _mod_tex(id: String) -> Texture2D:
	if not _mod_texs.has(id):
		var p := "res://assets/fajue/drops/%s.png" % id
		_mod_texs[id] = (load(p) as Texture2D) if (FjDefs.is_mod(id) and ResourceLoader.exists(p)) else null
	return _mod_texs[id]


## 一枚：法术 = 一块方玉牌（本色镶边、大字），修饰 = 一枚圆钱（按类别镶色边、金字）
func _token(c: Vector2, r: float, id: String, a: float, dead: bool, glow: float) -> void:
	var inf := FjDefs.info(id)
	var glyph := str(inf.get("glyph", "?"))
	var al := a * (0.38 if dead else 1.0)
	if FjDefs.is_spell(id):
		var col: Color = inf["col"]
		var dark: Color = inf["dark"]
		var hi: Color = inf["hi"]
		var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		if glow > 0.01:
			_sb_tok.bg_color = Color(col, 0.22 * glow * al)
			_sb_tok.border_color = Color(col, 0.0)
			_sb_tok.set_border_width_all(0)
			_sb_tok.set_corner_radius_all(int(r * 0.5))
			draw_style_box(_sb_tok, rect.grow(r * 0.2))
		_sb_tok.bg_color = Color(dark.lerp(col, 0.22), 0.96 * al)
		_sb_tok.border_color = Color(col.lerp(hi, 0.3 + 0.5 * glow), al)
		_sb_tok.set_border_width_all(3)
		_sb_tok.set_corner_radius_all(int(r * 0.36))
		draw_style_box(_sb_tok, rect)
		# 里面一道斜着的本色光：剑 = 一道斜锋，冰 = 一颗菱晶
		if id == "sword":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.7, r * 0.62), c + Vector2(-r * 0.55, r * 0.72),
					c + Vector2(r * 0.72, -r * 0.6), c + Vector2(r * 0.62, -r * 0.72)]), Color(col, 0.38 * al))
		else:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.78), c + Vector2(r * 0.5, 0), c + Vector2(0, r * 0.78), c + Vector2(-r * 0.5, 0)]), Color(col, 0.26 * al))
		var fs := int(r * 1.22)
		var ts := _fb.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var q := c + Vector2(-ts.x * 0.5, fs * 0.36)
		draw_string_outline(_fb, q, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(dark.darkened(0.3), al))
		draw_string(_fb, q, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(hi, al))
	elif _mod_tex(id) != null:
		# 2026-12-03 修饰有自己的彩色图标（assets/fajue/drops/<id>.png，用户做的 celestial 那套）：原色画，比老圆钱略大一圈；选中 / 点亮时背后一团类别色的光
		var col: Color = CAT.get(id, GOLD)
		if glow > 0.01:
			draw_circle(c, r * 1.25, Color(col, 0.2 * glow * al), true, -1.0, true)
			draw_circle(c, r * 0.95, Color(col, 0.14 * glow * al), true, -1.0, true)
		var hs := r * 1.2
		draw_texture_rect(_mod_tex(id), Rect2(c - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, Color(1.0, 1.0, 1.0, al))
	else:
		var col: Color = CAT.get(id, GOLD)
		if glow > 0.01:
			draw_circle(c, r * 1.2, Color(col, 0.2 * glow * al), true, -1.0, true)
		draw_circle(c, r, Color(0.085, 0.07, 0.065, 0.97 * al), true, -1.0, true)
		draw_arc(c, r - 1.5, 0.0, TAU, 48, Color(col.lerp(Color.WHITE, 0.35 * glow), al), 3.0, true)
		draw_arc(c, r * 0.8, 0.0, TAU, 40, Color(GOLD, 0.22 * al), 1.0, true)
		for q4 in 4:
			var ang := TAU * float(q4) / 4.0 + PI * 0.25
			var d := Vector2(cos(ang), sin(ang))
			draw_line(c + d * r * 0.8, c + d * r * 0.93, Color(col, 0.7 * al), 2.0, true)
		var fs := int(r * 1.12)
		var ts := _fb.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var q := c + Vector2(-ts.x * 0.5, fs * 0.36)
		draw_string(_fb, q, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(GOLD.lerp(col, 0.35).lightened(0.15), al))
	if dead:
		draw_line(c + Vector2(-r, r) * 0.6, c + Vector2(r, -r) * 0.6, Color(1.0, 0.35, 0.3, 0.8 * a), 3.0, true)

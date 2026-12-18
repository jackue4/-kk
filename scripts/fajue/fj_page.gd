extends Control
## 法诀 · 界面（主城右上「法诀」入口 / 大世界背包下面那颗「法诀」/ 键盘 U 开的那一页）。整页背后是星界里的试诀台（fj_stage.gd，真 3D、真法术：
## 镜头在自己的小人身后，木人在前方），你排的诀链在台上循环演。
##   点托盘里的 = 落到第一个空诀位；拖 = 放到指定诀位 / 两个诀位互换；点诀位里的 = 取下；拖出去 = 取下。
##   诀位底下的括线 = 一个出手单元（哪几条修饰管哪道法术）；台上放到哪个单元，那几个诀位跟着亮。
##   左边一列现成的诀谱 / 神通，点一下套用。没到境界的诀位锁着，写着哪一境开。
## 版面（2026-12-08 第二次重排：换成「晴空漫画」的暗版，规范 _tasks/vivid/STYLE.md、版式 _tasks/vivid/ROSTER_PAGES.md 第三节）：
##   用户原话：「将魔法界面，技能界面，也重构一下布局……你可以通过我发给你的参考图，去总结一下，找几个合适的选型，进行重构，发挥你的创意，全力以赴」。
##   顶栏：「◀ 返回」墨签 + 题签「法诀 //」｜正中四颗斜切玻璃数值签（威力 / 灵力 / 一轮 / 实测：小字签名 + 大号斜体得意黑数字，各一种点色）｜境界签 + 「隐藏界面」的玻璃圆眼睛；
##   左列：诀谱 / 神通的「胶片竖列」名册（vk_roster 暗版；参考图是闪域兔姬左边那列头像卡、绝区零式名册）：卡里写名字 + 这条诀链的小图标一排，
##         套着的那张大一号、往右探出、黄绿箭头指向台子；一屏 4~5 张，上下划 / 滚轮 / ▲▼ 翻；
##   右列：心法三格（暗玻璃斜片：装着的 = 六角牌 + 名字，空的 = 「装心法」，锁着的写哪一境开）；
##   底栏：一条深色玻璃带（中段凸起、两肩切角 + 一道黄绿细线）：说明行（名字 + 一句话 + 耗费签）→ 诀位（斜切方框、编号、单元括线黄绿）
##         → 托盘（左头三颗斜块页签：选中 = 白底墨字 + 黄绿角 + 蓝影；一排玻璃格，格底一道类别色）。
##   各块占的框在 ui_boxes()，自检（fj_show.gd）拿它查有没有互相压住；台子的取景框 view_box() 也由这里报（自检拿它查木人 / 天门在不在两列之间）。
##   眼睛点一下（或按 H）= 整页界面收起，只留它自己（小一号、半透），台子的取景放大到整屏；再点恢复。Esc / 返回键照旧是关页。
## 画法：按 1600 × 900 的设计稿画，整体按窗口缩放（手机 / 窄屏整块缩，不重排）；名册单独一个子节点 _rost（开裁剪：卡片滚出视口的那截不画），
##   拖着走的那一枚画在最上面的 _top 上（压过名册）。
## 动效（树暂停时照走：页是 PROCESS_MODE_ALWAYS，全部手写在 _process 里）：载入页一揭开，各块带过冲滑进来——顶栏往下、数值签依次落、
##   题签一道黄绿擦过、名册卡依次从左边视口里擦出来、心法从右、底栏往上、诀位 / 托盘格依次弹；数字滚动 + 变了弹一下；套用的名册卡弹一下、自动滚到看得见。
## 少写字：只有名字、一句话、几个数。故意不写 class_name：const FjPage := preload(…)；开页用 FjPage.open(host)。

signal closed

const Profile := preload("res://scripts/raid_profile.gd")
const FjDefs := preload("res://scripts/fajue/fj_defs.gd")
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjStage := preload("res://scripts/fajue/fj_stage.gd")
const FjArts := preload("res://scripts/fajue/fj_arts.gd")
const FjRules := preload("res://scripts/fajue/fj_rules.gd")
const AwakenCine := preload("res://scripts/awaken_cine.gd")
const Sfx := preload("res://scripts/sfx.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")
const VKRoster := preload("res://scripts/vivid/vk_roster.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const FjSkin := preload("res://scripts/vivid/fj_skin.gd")
const SELF_PATH := "res://scripts/fajue/fj_page.gd"

const W := 1600.0
const H := 900.0
const DOCK_TOP := 548.0             # 底栏凸起那段（说明行 + 诀位）的上沿；两肩低 DOCK_STEP
const DOCK_STEP := 20.0
const INFO_Y := 578.0               # 说明行的中线
const FEET_Y := 494.0               # 台上小人的脚落在画面的哪一行（底栏上沿再往上一点）
const VIEW_TOP := 66.0              # 台子取景的上沿（天门上方 7.9 米那条线；天门本身落在顶栏下面）
const BAR_H := 98.0                 # 顶栏（返回 / 题签 / 数值签 / 境界 / 眼睛）从 _yt 往下占这么高
const EDGE_MAX := 140.0             # 宽屏上两列最多往外让多少（再往外是刘海 / 圆角）
# ---- 顶栏
const BACK_W := 150.0
const BACK_H := 60.0
const STAT_W := 156.0
const STAT_H := 72.0
const STAT_GAP := 14.0
const EYE_R := 30.0
# ---- 左列名册（x 相对 _xl，上沿相对 _yt）
const COL_X := 20.0
const COL_W := 290.0                # 视口宽：含选中那张往右探出 + 箭头 + 粉色错位投影
const COL_TOP := 112.0
const COL_BOT := 482.0              # 卡片视口的下沿（底下是一排翻页钮，再往下是底栏）
const PAGER_H := 46.0
const CARD_X := 10.0                # 卡片离视口左沿（留给滚动条）
const CARD_W := 220.0
const CARD_H := 66.0
const SEL_W := 242.0
const SEL_H := 82.0
const SEL_DX := 14.0
const CARD_GAP := 8.0
const LAB_H := 36.0
# ---- 右列心法（x 相对 _xr，上沿相对 _yt）
const XS_W := 170.0
const XS_H := 84.0
const XS_GAP := 12.0
const XCOL_R := 24.0
const XCOL_TOP := 112.0
# ---- 底栏
const SLOT := 92.0
const SLOT_GAP := 12.0
const SLOT_Y := 652.0
const SLOT_RAD := 14.0               # 诀位框的圆角（12-08 晚圆润版）
const TILE_RAD := 12.0               # 托盘格的圆角
const TRAY := 74.0
const TRAY_GAP := 10.0
const TRAY_SEP := 24.0              # 「法诀」页里两道法术和修饰之间多空一截
const TRAY_Y := 800.0
const TAB_W := 84.0
const TAB_H := 60.0
const TAB_GAP := 6.0
const TAB_PAD := 30.0               # 页签组和托盘格之间

const TEXT := Color(1.0, 1.0, 1.0, 0.92)
const SUB := Color(1.0, 1.0, 1.0, 0.62)
const ART := Color("ff962a")        # 神通（VK.ORANGE）
const ART_HI := Color("ffc46b")
## 四颗数值签的点色：威力黄、灵力蓝、一轮黄绿、实测粉
const STAT_COL: Array[Color] = [Color("ffd23c"), Color("4fa8ff"), Color("d4f53c"), Color("ff3d8e")]
## 修饰按类别上色（格底那道色条 / 说明行的名字）：形（黄）/ 轨（青）/ 效（橙）/ 凝神（蓝）/ 雷丝（紫）/ 霜（天蓝）/ 毒（绿）
const CAT := {
	"tri": Color("ffd23c"), "twin": Color("ffd23c"), "giant": Color("ffd23c"),
	"temper": Color("ffd23c"), "dense": Color("ffd23c"), "extend": Color("ffd23c"),
	"seek": Color("17d7b6"), "pierce": Color("17d7b6"), "boomer": Color("17d7b6"), "swift": Color("17d7b6"),
	"orbit": Color("17d7b6"), "sky": Color("17d7b6"), "bounce": Color("17d7b6"), "drift": Color("17d7b6"), "blink": Color("17d7b6"),
	"linger": Color("ff962a"), "burst": Color("ff962a"), "flame": Color("ff962a"),
	"focus": Color("4fa8ff"), "rime": Color("6fd8ff"),
	"thread": Color("9a5cff"), "thunder": Color("9a5cff"), "venom": Color("22c57a"),
}
const REALM_NAMES := ["觉醒者", "掌控者", "共鸣者", "超限者", "领域者", "支配者", "规则者", "超越者", "神格者"]
## 左边那一列最上面两条入门诀谱（不是神通，给刚来的人一个起点）
const STARTERS := [["三才", ["tri", "sword", "ice"]], ["回风", ["pierce", "boomer", "sword"]]]

var player: Player
var stage: Node3D
var chain: Array = []
var comp: Dictionary = {}
var n_slots := 3
var realm_idx := 0
var sel := ""
var ui_off := false                 # 界面收起来了（只留右上角那只眼睛）
var built := false                  # 试诀台搭好了、载入页撤了（自检等它）
var _first_fired := false           # 台子上第一道法术放出来了（载入页等它，见 _build_stage）

var _k := 1.0
var _off := Vector2.ZERO
var _xl := 0.0                      # 这一屏在设计稿坐标里的左沿 / 右沿 / 上沿（窗口比 16:9 宽或高时在 0 ~ W 之外）
var _xr := W
var _yt := 0.0
var _t := 0.0
var _age := -1.0                    # 载入页揭开以后过了几秒（各块的进场按它排）；-1 = 还盖着
var _ui := 1.0                      # 1 界面在 → 0 收起
var _closing := false
# 试诀台只展示确认装配，领悟提示按本人快照差值触发。
var _remote_known: Dictionary = {}
var _remote_waiting := false
var _pop: Array = []                # 每个诀位：刚换东西时弹一下
var _lit: Array = []                # 每个诀位：台上放到它那个单元时亮一下
var _shake := 0.0                   # 满了 / 放不进：诀位那一排抖一下
var _tray_pop := {}
var _tray_t := 9.0                  # 换页签以后过了几秒（托盘格依次弹进来）
var _drag := {}                     # {id, from, pos, start, moved}
var _hover_slot := -1
var _power := 0.0                   # 显示用（滚过去）
var _mp_show := 0.0
var _time_show := 0.0
var _real := -1.0                   # 台上实测的一轮伤害
var _real_show := 0.0
var _stat_pop: Array = [0.0, 0.0, 0.0, 0.0]
var _tray_ids: Array = []
var _tray_a: Array = []      # 「法诀」页：两道法术 + 头十二条修饰
var _tray_b: Array = []      # 「灵纹」页：第二批修饰
## 页签从左到右：法诀（tab 0）、灵纹（tab 2）、心法（tab 1）——心法的编号沿用老的 1
const TAB_ORDER := [0, 2, 1]
const TAB_NAMES := {0: "法诀", 2: "灵纹", 1: "心法"}
var _presets: Array = []
var rules: RefCounted
var xinfa: Array = []                # 装着的心法
var x_slots := 1
var _owned: Array = []
var tab := 0                        # 托盘：0 法诀 / 2 灵纹 / 1 心法
var sel_art := ""                   # 左边点中的那道神通
var _reveal := {}                   # 悟得神通的题字演出：{id, t}
## 2026-12-02 大世界里也能开（raid_hud 右上角背包下面那颗「法诀」/ 键盘 U）：联机时不暂停（no_pause），另外要藏的界面（extra_hide：局内那层 HUD）
var no_pause := false
var extra_hide: Array = []
var _note := ""                     # 底栏说明行上临时冒的一句（缺哪几枚 / 只有几枚），_note_t 秒后消失
var _note_t := 0.0
var _xpop := {}
# ---- 名册
var _scroll := 0.0                  # 名册往下滚了多少（设计稿像素，显示用，追着 _scroll_to）
var _scroll_to := 0.0
var _content_h := 0.0
var _rsel := {}                     # 每一条：选中程度 0..1（补间）
var _rcur := {}                     # 每一条：上一帧算不算「套着的」（变成套着的那一下弹一下、滚到看得见）
var _rpop := {}
var _rdrag := {}                    # 在名册上按下：{start, s0, moved}（划了 = 滚，没划 = 松手时点卡）
var _pager_hot := -1
var _pager_t := 0.0
var _hidden: Array = []
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_VISIBLE
var _was_ts := 1.0
var _back: Button
var _veil: Control                  # 载入页（试诀台搭好前盖着）
var _eye: Control
var _rost: Control
var _top: Control
var _ft: Font                       # 得意黑（标题 / 数字 / 名字）
var _fb: Font                       # 粗黑体（正文）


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
	_ft = VK.title()
	_fb = VK.body()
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
	# 名册：单独一个子节点，开裁剪（卡片滚出视口的那截不画）；点 / 划还是页自己的 _gui_input 判
	_rost = Control.new()
	_rost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rost.clip_contents = true
	_rost.draw.connect(_draw_roster)
	add_child(_rost)
	# 返回：和别的页一样的墨色斜切钮（左边一个 ‹ 图标）；星空上看不出它的边，页自己在它底下垫一圈白边 + 蓝色硬影（_draw_back_rim）
	_back = VKSoftButton.make("返回", BACK_W, BACK_H, "ink", 26)
	_back.set("icon_name", "back")
	_back.pressed.connect(close)
	add_child(_back)
	# 「隐藏界面」的眼睛：单独一个只管画的子节点（页自己画的东西收起时整体淡掉，它不跟着淡）；点没点中还是页的 _press 判
	_eye = Control.new()
	_eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_eye.size = Vector2(96.0, 96.0)
	_eye.draw.connect(_draw_eye)
	add_child(_eye)
	# 最上面一层：拖着走的那一枚（要压过名册）
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.draw.connect(_draw_top)
	add_child(_top)
	resized.connect(_layout)
	_layout()
	_recompile(false)
	_init_roster()
	_mp_show = float(comp.get("mp", 0.0))
	_time_show = float(comp.get("time", 0.0))
	grab_focus()
	Sfx.play("ui_click", -6.0, 0.9)
	# 试诀台不在这一帧搭（2026-12-03 用户：「进入法诀，启灵的界面，都会卡加载……跟图鉴界面一样，有一个loading的界面，避免卡顿」）：
	# 先整屏盖一张载入页（scripts/load_veil.gd），下一帧起在它后面搭台子、让天穹 / 水面 / 倒影 / 小人先真画几帧（网页上第一次画到才现编着色器），再撤
	_veil = LoadVeil.make(self, "法 诀", "开 台 试 诀")
	_build_stage()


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
	# 两列贴着真的屏幕边（最多往外 EDGE_MAX），顶栏贴着真的顶
	_xl = maxf(-_off.x / _k, -EDGE_MAX)
	_xr = W - _xl
	_yt = -_off.y / _k
	_place_children()
	_push_view(true)
	queue_redraw()


## 子节点跟着各块的进场 / 收起挪（每帧调）
func _place_children() -> void:
	var gone := 1.0 - _ease(_ui)
	if _back != null:
		_back.scale = Vector2.ONE * _k
		_back.position = _off + (_back_rect().position + Vector2(0.0, _bar_dy() - gone * 140.0)) * _k
	if _eye != null:
		_eye.scale = Vector2.ONE * _k
		_eye.position = _off + (_eye_c() - Vector2(48.0, 48.0) + Vector2(0.0, _bar_dy())) * _k
	if _rost != null:
		var v := _col_view()
		_rost.scale = Vector2.ONE * _k
		_rost.position = _off + (v.position + Vector2(-gone * 380.0, 0.0)) * _k
		_rost.size = v.size
		_rost.modulate.a = self_modulate.a


## 台子的取景框（设计稿坐标）：左列名册的右沿 ～ 右列心法的左沿、顶栏之下 ～ 小人的脚。
## 试诀台把「小人 + 六个木人 + 天门」放进这里面；fj_show 的自检也拿它查（以前那边写死 _xl + 216 / _xr - 275 / _yt + 84，版面一改就对不上）
func view_box() -> Rect2:
	var x0 := _col_view().end.x + 12.0
	var x1 := _xcol_x() - 14.0
	var y0 := _yt + BAR_H
	return Rect2(x0, y0, x1 - x0, FEET_Y - y0)


## 告诉试诀台：没被界面挡住的是屏高的哪一截、屏宽的哪一段（它把「小人的脚 → 天门」正好放进去、左右居中）。snap = 直接到位，不缓动
func _push_view(snap := false) -> void:
	if not is_instance_valid(stage) or size.y < 1.0:
		return
	if ui_off:
		stage.call("set_view", 0.12, 0.84, true, snap, 0.04, 0.96)      # 顶上多留一点：露出地平线和一线星空
	else:
		var vb := view_box()
		stage.call("set_view", (_off.y + (_yt + VIEW_TOP) * _k) / size.y, (_off.y + FEET_Y * _k) / size.y, false, snap,
				(_off.x + vb.position.x * _k) / size.x, (_off.x + vb.end.x * _k) / size.x)


func close() -> void:
	if _closing:
		return
	_closing = true
	# 远端每次改动已作为完整选择提交，关页不再重发或写本机档。
	if not Profile.is_remote():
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
	if not Profile.is_remote() and player != null and is_instance_valid(player) and player.get("fajue") != null:
		(player.get("fajue") as Node).call("reload")
	Sfx.play("ui_page_close", -8.0)
	closed.emit()
	queue_free()


## 收起 / 恢复整页界面（右上角那只眼睛）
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
		_say("账号已恢复，请核对法诀")
	if before != [realm_idx, chain, xinfa, _owned]:
		_recompile(false)
	for id: String in known:
		if not _remote_known.has(id):
			_show_learned(id)
	_remote_known = known
	queue_redraw()


func _remote_action_confirmed() -> void:
	if not _closing and _remote_waiting:
		_remote_waiting = false
		_say("法诀已保存")


func _remote_action_failed(code: String) -> void:
	if _closing or not _remote_waiting:
		return
	_remote_waiting = false
	# 冻结或失去席位时继续展示原确认装配，拒绝结果不会在试诀台变成新神通。
	_load_remote_selection()
	_recompile(false)
	if code in ["COMMIT_UNKNOWN", "SAVE_UNCONFIRMED", "ACCOUNT_GAP", "NOT_READY", "LEASE_LOST"]:
		_say("法诀未确认，请等待账号恢复")
	elif code == "FAJUE_NOT_OWNED":
		_say("功法枚数或心法持有不足")
	else:
		_say("法诀未保存，请重试")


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
			_say("正在保存法诀…")
		else:
			_say("请等待账号就绪后再修改法诀")
	rules.call("set_xinfa", xinfa)
	if player != null and is_instance_valid(player):
		rules.set("mp_cap", player.mp_max())
		rules.set("mp_k", player.mp_max() / 90.0)      # 灵力消耗跟着灵力池放大（fj_rules.mp_k）
	var old := comp
	comp = rules.call("compile", chain)
	# 顶栏的数变了：那颗签上的数字弹一下（滚动在 _process 里追）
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
	queue_redraw()


func _on_unit(_idx: int, slots: Array) -> void:
	_first_fired = true
	for s: int in slots:
		if s < _lit.size():
			_lit[s] = 1.0


func _on_cycle(dmg: float, _secs: float) -> void:
	_real = dmg
	_stat_pop[3] = 1.0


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
	_say("还缺 " + "、".join(parts) + "（空着的诀位）")


## 点托盘里的一条心法：装上（已经装着 = 卸下）；心法位满了抖一下
func _tap_xinfa(id: String, j: int) -> void:
	sel = "x:" + id
	_tray_pop[j] = 1.0
	if not _owned.has(id):
		_say("心法「%s」还没寻到：大世界里的精英、首领、机缘点会掉" % str(FjRules.XINFA[id]["name"]))
		Sfx.play("ui_deny", -10.0)
		return
	if xinfa.has(id):
		xinfa.erase(id)
		Sfx.play("ui_slot_out", -8.0, 0.95)
	elif xinfa.size() < x_slots:
		xinfa.append(id)
		_xpop[xinfa.size() - 1] = 1.0
		Sfx.play("ui_slot_in", -8.0, 0.92)
	else:
		_shake = 1.0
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


func _cat(id: String) -> Color:
	var c: Color = CAT.get(id, Color("ffd23c"))
	return c


## 第 i 个心法位哪一境开
func _xinfa_realm(i: int) -> String:
	for r in FjRules.SLOTS.size():
		if int(FjRules.SLOTS[r]) > i:
			return REALM_NAMES[r]
	return ""


## 第 i 个诀位哪一境开
func _slot_realm(i: int) -> String:
	for r in FjDefs.SLOTS.size():
		if int(FjDefs.SLOTS[r]) > i:
			return REALM_NAMES[r]
	return ""


# ------------------------------------------------------------------ 名册（左列）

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


## 名册的视口（设计稿坐标）：卡片在里面上下滚，超出的裁掉
func _col_view() -> Rect2:
	var top := _yt + COL_TOP
	return Rect2(_xl + COL_X, top, COL_W, COL_BOT - top)


## 名册里从上到下排的东西（内容坐标：y 从视口上沿算、没减滚动）：小标题 + 卡片；选中的卡按补间高一点
func _roster_items(left: Array) -> Array:
	var out: Array = []
	var y := 2.0
	var arts_seen := false
	for i in left.size():
		var e: Array = left[i]
		if i == 0 and str(e[0]) == "starter":
			out.append({"kind": "lab", "t": "入门", "y": y, "h": LAB_H})
			y += LAB_H
		elif str(e[0]) == "art" and not arts_seen:
			if i > 0:
				y += 6.0
			out.append({"kind": "lab", "t": "神通", "y": y, "h": LAB_H})
			y += LAB_H
		if str(e[0]) == "art":
			arts_seen = true
		var s := float(_rsel.get(i, 0.0))
		var h := lerpf(CARD_H, SEL_H, s)
		out.append({"kind": "card", "i": i, "y": y, "h": h, "s": s})
		y += h + CARD_GAP
	_content_h = y + 2.0
	return out


func _card_rect(it: Dictionary, v: Rect2) -> Rect2:
	var s := float(it["s"])
	return Rect2(v.position.x + CARD_X + SEL_DX * s, v.position.y + float(it["y"]) - _scroll, lerpf(CARD_W, SEL_W, s), float(it["h"]))


## 左列第 i 条卡片现在在哪（设计稿坐标，含滚动和选中放大）：点名册按它判
func _preset_rect(i: int) -> Rect2:
	var v := _col_view()
	for it: Dictionary in _roster_items(_left_entries()):
		if str(it["kind"]) == "card" and int(it["i"]) == i:
			return _card_rect(it, v)
	return Rect2()


func _max_scroll() -> float:
	return maxf(_content_h - _col_view().size.y, 0.0)


## 名册底下的翻页钮：0 = ▲ 往上，1 = ▼ 往下
func _pager_rect(k: int) -> Rect2:
	return Rect2(_xl + COL_X + CARD_X + float(k) * 116.0, COL_BOT + 6.0, 108.0, PAGER_H)


func _init_roster() -> void:
	var left := _left_entries()
	var first := -1
	for i in left.size():
		var cur := _entry_cur(left, i)
		_rcur[i] = cur
		_rsel[i] = 1.0 if cur else 0.0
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
			var top := float(it["y"]) - LAB_H - 6.0
			var bot := float(it["y"]) + SEL_H + 10.0
			if top < _scroll_to:
				_scroll_to = top
			elif bot > _scroll_to + v.size.y:
				_scroll_to = bot - v.size.y
			_scroll_to = clampf(_scroll_to, 0.0, _max_scroll())
			return


func _page_roster(k: int) -> void:
	_scroll_to = clampf(_scroll_to + (CARD_H + CARD_GAP) * 3.0 * (1.0 if k == 1 else -1.0), 0.0, _max_scroll())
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
		_rsel[i] = move_toward(float(_rsel.get(i, 0.0)), 1.0 if cur else 0.0, dt * 6.0)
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

func _back_rect() -> Rect2:
	return Rect2(_xl + 24.0, _yt + 20.0, BACK_W, BACK_H)


func _head_pos() -> Vector2:
	return Vector2(_xl + 194.0, _yt + 24.0)


func _head_box() -> Rect2:
	var p := _head_pos()
	return Rect2(p, Vector2(FjSkin.ink_tab_w("法诀", 30, 52.0) + 4.0, 52.0)).merge(Rect2(p + Vector2(0.0, 58.0), Vector2(VK.text_w(_ft, "SPELLCRAFT // FJ-05", 14) + 6.0, 16.0)))


func _stat_rect(k: int) -> Rect2:
	var total := 4.0 * STAT_W + 3.0 * STAT_GAP
	return Rect2(W * 0.5 - total * 0.5 + float(k) * (STAT_W + STAT_GAP), _yt + 16.0, STAT_W, STAT_H)


## 右上角「隐藏界面」的眼睛
func _eye_c() -> Vector2:
	return Vector2(_xr - 60.0, _yt + 56.0)


## 境界签：左半实心境界色写境界，右半玻璃写诀位数
func _realm_parts() -> Array:
	var nm: String = REALM_NAMES[clampi(realm_idx, 0, REALM_NAMES.size() - 1)]
	var s2 := "%d 诀位" % n_slots
	return [nm, s2, VK.text_w(_ft, nm, 26) + 34.0, VK.text_w(_fb, s2, 22) + 40.0]


func _realm_rect() -> Rect2:
	var p := _realm_parts()
	var w := float(p[2]) + float(p[3]) - 8.0
	var x1 := _eye_c().x - EYE_R - 22.0
	return Rect2(x1 - w, _yt + 32.0, w, 48.0)


func _xcol_x() -> float:
	return _xr - XCOL_R - XS_W


func _xhead_box() -> Rect2:
	return Rect2(Vector2(_xcol_x(), _yt + XCOL_TOP), Vector2(FjSkin.ink_tab_w("心法", 22, 38.0) + 4.0, 38.0))


func _xslot_rect(i: int) -> Rect2:
	return Rect2(_xcol_x(), _yt + XCOL_TOP + 52.0 + float(i) * (XS_H + XS_GAP), XS_W, XS_H)


func _xslot_c(i: int) -> Vector2:
	return _xslot_rect(i).get_center()


func _slots_w() -> float:
	return float(FjDefs.SLOT_MAX) * SLOT + float(FjDefs.SLOT_MAX - 1) * SLOT_GAP


func _slot_x0() -> float:
	return (W - _slots_w()) * 0.5


func _slot_c(i: int) -> Vector2:
	return Vector2(_slot_x0() + SLOT * 0.5 + float(i) * (SLOT + SLOT_GAP), SLOT_Y)


func _chain_head_pos() -> Vector2:
	return Vector2(_xl + 26.0, SLOT_Y - 40.0)


func _chain_head_box() -> Rect2:
	var p := _chain_head_pos()
	return Rect2(p, Vector2(FjSkin.ink_tab_w("诀位", 22, 38.0) + 4.0, 38.0)).merge(Rect2(p + Vector2(0.0, 46.0), Vector2(VK.text_w(_ft, "CHAIN // 07", 14) + 6.0, 16.0)))


func _tray_n() -> int:
	return FjRules.ORDER.size() if tab == 1 else _tray_ids.size()


func _tray_w(n: int, sep: float) -> float:
	return float(n) * TRAY + float(n - 1) * TRAY_GAP + sep


## 页签组 + 托盘整排按最宽的「法诀」页居中；换页签时页签不动，托盘格从左头排
func _tabs_x0() -> float:
	var gw := 3.0 * TAB_W + 2.0 * TAB_GAP + TAB_PAD + _tray_w(_tray_a.size(), TRAY_SEP)
	return (W - gw) * 0.5


func _tab_rect(i: int) -> Rect2:
	return Rect2(_tabs_x0() + float(i) * (TAB_W + TAB_GAP), TRAY_Y - TAB_H * 0.5, TAB_W, TAB_H)


func _tray_c(j: int) -> Vector2:
	var x := _tabs_x0() + 3.0 * TAB_W + 2.0 * TAB_GAP + TAB_PAD + TRAY * 0.5 + float(j) * (TRAY + TRAY_GAP)
	if tab == 0 and j >= FjDefs.SPELL_ORDER.size():
		x += TRAY_SEP
	return Vector2(x, TRAY_Y)


func _tray_top() -> float:
	return TRAY_Y - TRAY * 0.5 - 18.0


func _tray_box() -> Rect2:
	var n := _tray_n()
	var ta := _tray_c(0)
	var tb := _tray_c(n - 1)
	var pad := (TRAY + TRAY_GAP + 16.0) * 0.5      # 名字最宽能比格子宽出这么多（_draw_tray 里 fit_fs 卡着）
	return Rect2(ta.x - pad, TRAY_Y - TRAY * 0.5 - 10.0, tb.x - ta.x + pad * 2.0, TRAY + 10.0 + 34.0)


func _to_design(p: Vector2) -> Vector2:
	return (p - _off) / _k


func _slot_at(p: Vector2) -> int:
	for i in FjDefs.SLOT_MAX:
		if absf(p.x - _slot_c(i).x) <= SLOT * 0.5 + SLOT_GAP * 0.5 and absf(p.y - SLOT_Y) <= SLOT * 0.5 + 10.0:
			return i
	return -1


## 托盘格的点按区连着底下的名字（整块 ≥ 100 像素高，手机上好点）
func _tray_at(p: Vector2) -> int:
	for j in _tray_n():
		var c := _tray_c(j)
		if absf(p.x - c.x) <= (TRAY + TRAY_GAP) * 0.5 and p.y >= TRAY_Y - TRAY * 0.5 - 8.0 and p.y <= TRAY_Y + TRAY * 0.5 + 30.0:
			return j
	return -1


func _reveal_c() -> Vector2:
	return Vector2(_xl + 548.0, 206.0)


func _reveal_hw() -> float:
	return maxf(VK.text_w(_ft, FjArts.name_of(str(_reveal.get("id", ""))), 84) * 0.5, 150.0)


func _reveal_box() -> Rect2:
	var c := _reveal_c()
	var hw := _reveal_hw()
	return Rect2(c.x - hw - 56.0, c.y - 88.0, hw * 2.0 + 124.0, 160.0)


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
				_scroll_to = clampf(_scroll_to + (CARD_H + CARD_GAP) * dir, 0.0, _max_scroll())
			accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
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
	if p.distance_to(_eye_c()) <= 44.0:
		_toggle_ui()
		return
	if ui_off:
		return          # 界面收着：别的都点不着
	_reveal = {}
	# 名册：翻页钮；卡片松手才算点（按下去还可能是在划）
	for k in 2:
		if _pager_rect(k).grow(6.0).has_point(p):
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


func _release(p: Vector2) -> void:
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
	self_modulate.a = _ease(_ui)
	if _back != null:
		_back.modulate.a = self_modulate.a * _ent_lin(0.0, 0.2)
		_back.visible = _ui > 0.02
	for i in _pop.size():
		_pop[i] = maxf(float(_pop[i]) - dt * 4.0, 0.0)
		_lit[i] = maxf(float(_lit[i]) - dt * 2.2, 0.0)
	for j: Variant in _tray_pop.keys():
		_tray_pop[j] = maxf(float(_tray_pop[j]) - dt * 5.0, 0.0)
	for j: Variant in _xpop.keys():
		_xpop[j] = maxf(float(_xpop[j]) - dt * 4.0, 0.0)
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
	_place_children()
	if _eye != null:
		_eye.queue_redraw()
	if _rost != null:
		_rost.queue_redraw()
	if _top != null:
		_top.queue_redraw()
	queue_redraw()


func _ease(u: float) -> float:
	return 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 3.0)


## 进场：揭幕后 delay 秒开始、dur 秒走完（0 → 1，带过冲）；还盖着 = 0
func _ent(delay: float, dur := 0.42) -> float:
	if _age < 0.0:
		return 0.0
	return HK.out_back((_age - delay) / dur, 1.5)


func _ent_lin(delay: float, dur := 0.3) -> float:
	if _age < 0.0:
		return 0.0
	return clampf((_age - delay) / dur, 0.0, 1.0)


## 顶栏进场：从上面落下来（带过冲）
func _bar_dy() -> float:
	return (1.0 - _ent(0.0, 0.4)) * -84.0


# ------------------------------------------------------------------ 画

func _xf(d: Vector2) -> void:
	draw_set_transform(_off + d * _k, 0.0, Vector2(_k, _k))


func _draw() -> void:
	# 收起时各块往自己那一边退出去（顶栏往上、两列往两边、底栏往下），同时整体淡掉（self_modulate）
	var gone := 1.0 - _ease(_ui)
	_xf(Vector2(0.0, (1.0 - _ent(0.05, 0.5)) * 160.0 + gone * 420.0))
	_draw_dock_band()
	_draw_info()
	_draw_chain()
	_draw_tabs()
	_draw_tray()
	_xf(Vector2(0.0, _bar_dy() - gone * 140.0))
	_draw_back_rim()
	_draw_head()
	_draw_stats()
	_draw_realm()
	_xf(Vector2(-gone * 380.0, 0.0))
	_draw_roster_chrome()
	_xf(Vector2(gone * 300.0, 0.0))
	_draw_xslots()
	_xf(Vector2.ZERO)
	_draw_reveal()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------- 顶栏 ----------

## 返回钮（VKSoftButton 墨色圆角）压在星空上看不太出边：页在它底下垫一圈很淡的细白边（白 0.18、1.5 像素）；12-08 晚起不再垫蓝色硬影
func _draw_back_rim() -> void:
	var r := _back_rect()
	var a := _ent_lin(0.0, 0.2)
	VK.fill(self, VKSoft.rr(r.grow(1.5), 17.5, VKSoft.K), Color(1.0, 1.0, 1.0, 0.18 * a))


## 题签「法诀 //」：进场一道黄绿擦过去；底下一行英文小字（只当装饰）
func _draw_head() -> void:
	var p := _head_pos()
	var rv := _ent_lin(0.04, 0.34)
	FjSkin.ink_tab(self, p, "法诀", 30, 52.0, 1.0, rv)
	VK.text(self, _ft, "SPELLCRAFT // FJ-05", p.x + 4.0, p.y + 66.0, 14, Color(VK.MUTE, 0.85 * rv))


func _stat_items() -> Array:
	return [
		["威力", "POWER", "%.1f" % _power, ""],
		["灵力", "MANA", "%.0f" % _mp_show, ""],
		["一轮", "CYCLE", "%.1f" % _time_show, "秒"],
		["实测", "REAL", ("%.1f" % _real_show) if _real >= 0.0 else "—", ""],
	]


## 四颗数值签：圆角深色玻璃 + 左边一颗点色圆头竖签 + 右上一颗点色圆点；左上小字签名 + 英文小字，下面大号斜体数字（底下一层淡字影）；数变了弹一下
func _draw_stats() -> void:
	var items := _stat_items()
	for k in 4:
		var it: Array = items[k]
		var u := _ent(0.08 + 0.05 * float(k), 0.42)
		var r := _stat_rect(k)
		r.position.y -= (1.0 - u) * 96.0
		var acc: Color = STAT_COL[k]
		FjSkin.glass(self, r, 1.0, acc)
		var d := r.size.y * FjSkin.K
		# 右上角一颗点色小圆点（数值签的角标；以前是尖角）
		draw_circle(Vector2(r.end.x - 17.0, r.position.y + 14.0), 4.0, acc, true, -1.0, true)
		var lx := r.position.x + d + 16.0
		var lw := VK.text(self, _fb, str(it[0]), lx, r.position.y + 19.0, 21, SUB)
		VK.text(self, _ft, str(it[1]), lx + lw + 8.0, r.position.y + 20.0, 13, Color(VK.MUTE, 0.9))
		var pop := float(_stat_pop[k])
		var unit := str(it[3])
		var uw := (VK.text_w(_fb, unit, 21) + 6.0) if unit != "" else 0.0
		var nx := r.position.x + d * 0.3 + 19.0
		var room := r.end.x - 14.0 - nx - uw
		var nfs := VK.fit_fs(_ft, str(it[2]), 42, room, 22)
		nfs = int(float(nfs) * (1.0 + 0.24 * sin(pop * PI)))
		var ny := r.position.y + 49.0
		# 数字底下一层淡黑字影（往下 3 像素），替掉以前错位的深色残影
		VK.text(self, _ft, str(it[2]), nx, ny + 3.0, nfs, Color(0.0, 0.0, 0.0, 0.38))
		var nw := VK.text(self, _ft, str(it[2]), nx, ny, nfs, acc.lightened(0.1))
		if unit != "":
			VK.text(self, _fb, unit, nx + nw + 5.0, ny + 5.0, 21, SUB)


func _draw_realm() -> void:
	var u := _ent(0.22, 0.42)
	var r := _realm_rect()
	r.position.y -= (1.0 - u) * 96.0
	var p := _realm_parts()
	var w1 := float(p[2])
	var k := VKSoft.K
	var rad := r.size.y * 0.5
	var d := r.size.y * k
	# 一整颗胶囊：先铺深色玻璃（软影 + 釉面 + 细白边），左段再盖境界色（左头圆、右边沿斜缝直切）
	FjSkin.glass(self, r, 1.0, Color(0, 0, 0, 0), k, VK.GLASS, FjSkin.EDGE_A, true, rad)
	var r1 := Rect2(r.position, Vector2(w1, r.size.y))
	var rc := VK.realm_col(realm_idx)
	VKSoft.face(self, r1, Vector4(rad, 0.0, 0.0, rad), k, rc.lightened(0.12), rc.darkened(0.1), 0.16)
	VK.text(self, _ft, str(p[0]), r1.position.x + (w1 - d) * 0.5 + d * 0.5 + 3.0, r1.get_center().y, 26, VK.INK if rc.get_luminance() > 0.55 else VK.WHITE, 1)
	VK.text(self, _fb, str(p[1]), (r.position.x + w1 + r.end.x) * 0.5 - d * 0.5, r.get_center().y, 22, TEXT, 1)


## 右上角那只眼睛（画在 _eye 这个子节点上，96 × 96、圆心在正中）：玻璃圆片（软影 + 釉面 + 淡白圈）+ 扁平眼睛；收起后 = 小一号、半透、斜着划一道圆头粉线
func _draw_eye() -> void:
	var c := Vector2(48.0, 48.0)
	var u := _ease(_ui)
	var a := _ent_lin(0.18, 0.3) * lerpf(0.7, 1.0, u)
	var r := lerpf(24.0, EYE_R, u)
	var box := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	VKSoft.shadow(_eye, box, r, 0.0, 12.0, Color(0.0, 0.0, 0.0, 0.4 * a), Vector2(0.0, 6.0))
	VKSoft.face(_eye, box, r, 0.0, Color(VK.GLASS.lightened(0.1), VK.GLASS.a * a), Color(VK.GLASS.darkened(0.25), VK.GLASS.a * a), 0.09 * a, Color(1.0, 1.0, 1.0, 0.22 * a), 1.2)
	var s := r * 1.12
	VKIcons.draw(_eye, "eye", Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), Color(1.0, 1.0, 1.0, a), Color(VK.INK, a))
	if u < 0.98:
		var dd := Vector2(r * 0.62, -r * 0.62)
		FjSkin.round_line(_eye, PackedVector2Array([c - dd, c + dd]), Color(VK.GLASS, a * (1.0 - u)), 7.0)
		FjSkin.round_line(_eye, PackedVector2Array([c - dd, c + dd]), Color(VK.PINK, a * (1.0 - u)), 3.5)


# ---------- 左列名册 ----------

## 名册本身（画在 _rost 上：局部坐标 = 设计稿坐标 − 视口左上角；开着裁剪）
func _draw_roster() -> void:
	var v := _col_view()
	var o := -v.position
	var left := _left_entries()
	var items := _roster_items(left)
	var n_arts := 0
	var n_known := 0
	for e: Array in left:
		if str(e[0]) == "art":
			n_arts += 1
			if FjStore.knows(str(e[1])):
				n_known += 1
	var vis := 0
	for it: Dictionary in items:
		var y := v.position.y + float(it["y"]) - _scroll
		var hh := float(it["h"])
		if y + hh < v.position.y - 2.0 or y > v.end.y + 2.0:
			continue
		# 进场：一张张从视口左沿里擦出来（带过冲）
		var u := _ent(0.1 + 0.05 * float(vis), 0.44)
		vis += 1
		var dx := (1.0 - u) * -150.0
		if str(it["kind"]) == "lab":
			_roster_label(o + Vector2(v.position.x + CARD_X + 2.0 + dx, y + hh * 0.5 + 1.0), str(it["t"]), n_known, n_arts)
			continue
		var i := int(it["i"])
		var r := _card_rect(it, v)
		r.position += o + Vector2(dx, 0.0)
		_roster_card(r, i, left[i] as Array, float(it["s"]))


## 名册里的小标题：「入门 //」「神通 //」+ 右头一个小数（悟了几道 / 一共几道）
func _roster_label(p: Vector2, t: String, known: int, total: int) -> void:
	var w := VK.text(_rost, _ft, t, p.x, p.y, 22, TEXT)
	FjSkin.ticks(_rost, Vector2(p.x + w + 8.0, p.y - 8.0), 16.0, [VK.LIME, VK.PINK])
	if t == "神通":
		VK.text(_rost, _ft, "%d / %d" % [known, total], p.x + CARD_W - 6.0, p.y, 21, Color(VK.MUTE, 0.95), 2)
	else:
		VK.text(_rost, _ft, "STARTER", p.x + CARD_W - 6.0, p.y + 1.0, 14, Color(VK.MUTE, 0.75), 2)


## 一张名册卡：入门诀谱 = 蓝；悟了的神通 = 橙；残谱 = 紫（没露出来的那几枚画成「?」）；没见过的 = 灰剪影「？？？」
func _roster_card(r: Rect2, i: int, e: Array, s: float) -> void:
	var nm := ""
	var glyph := ""
	var acc := VK.BLUE
	var dim := false
	var pieces: Array = []
	var hidden: Array = []
	var name_col := VK.WHITE
	if str(e[0]) == "starter":
		var pr: Array = _presets[int(e[1])]
		nm = str(pr[0])
		glyph = nm.left(1)
		pieces = pr[1]
	else:
		var id := str(e[1])
		if FjStore.knows(id):
			nm = FjArts.name_of(id)
			glyph = nm.left(1)
			acc = ART
			pieces = FjArts.pieces(id)
			name_col = ART_HI.lightened(0.35)
		elif FjStore.has_hint(id):
			nm = "残谱"
			glyph = "残"
			acc = VK.VIOLET
			pieces = FjArts.pieces(id)
			var shown: Array = FjArts.ARTS[id]["hint"]
			for k in pieces.size():
				if not shown.has(k):
					hidden.append(k)
			name_col = Color(0.88, 0.84, 1.0)
		else:
			nm = "？？？"
			glyph = "?"
			acc = Color(0.42, 0.46, 0.56)
			dim = true
			name_col = Color(1.0, 1.0, 1.0, 0.45)
	var pop := float(_rpop.get(i, 0.0))
	if pop > 0.0:
		var kp := 1.0 + 0.07 * sin(pop * PI)
		r = Rect2(r.get_center() - r.size * kp * 0.5, r.size * kp)
	var res: Dictionary = VKRoster.card(_rost, r, {"accent": acc, "sel": s, "dark": true, "dim": dim, "glyph": glyph})
	var tr: Rect2 = res["text"]
	var fs := VK.fit_fs(_ft, nm, int(lerpf(24.0, 28.0, s)), tr.size.x, 18)
	if pieces.is_empty():
		VK.text(_rost, _ft, nm, tr.position.x, tr.get_center().y, fs, name_col)
		return
	VK.text(_rost, _ft, nm, tr.position.x, tr.position.y + tr.size.y * 0.3, fs, name_col)
	# 这条诀链的小图标一排（从左到右就是诀位的顺序）
	var ts := lerpf(10.5, 12.5, s)
	var x := tr.position.x + ts
	var ty := tr.position.y + tr.size.y * 0.77
	for k in pieces.size():
		if x + ts > tr.end.x + 6.0:
			break
		if hidden.has(k):
			_qmark_on(_rost, Vector2(x, ty), ts, 1.0)
		else:
			_token_on(_rost, Vector2(x, ty), ts, str(pieces[k]), 1.0)
		x += ts * 2.0 + 4.0


## 名册视口外面的：左缘滚动条 + 底下 ▲▼ 翻页钮
func _draw_roster_chrome() -> void:
	var v := _col_view()
	var ms := _max_scroll()
	var u := _ent(0.32, 0.4)
	var a := _ent_lin(0.32, 0.2)
	if ms > 0.5:
		# 滚动条：一条圆头细槽 + 一颗圆头滑块
		var tx := v.position.x + 2.0
		VK.fill(self, VKSoft.rr(Rect2(tx - 1.5, v.position.y + 6.0, 3.0, v.size.y - 12.0), 1.5), Color(1.0, 1.0, 1.0, 0.1 * a))
		var vh := v.size.y - 12.0
		var th := maxf(vh * v.size.y / maxf(_content_h, 1.0), 36.0)
		var ty := v.position.y + 6.0 + (vh - th) * clampf(_scroll / ms, 0.0, 1.0)
		VK.fill(self, VKSoft.rr(Rect2(tx - 2.0, ty, 4.0, th), 2.0), Color(1.0, 1.0, 1.0, 0.62 * a))
	for k in 2:
		var r := _pager_rect(k)
		r.position.y += (1.0 - u) * 50.0
		var off := ms <= 0.5 or (k == 0 and _scroll_to <= 0.5) or (k == 1 and _scroll_to >= ms - 0.5)
		VKRoster.pager(self, r, k == 0, _pager_hot == k, off, true)


# ---------- 右列心法 ----------

## 右边的心法位：三块圆角暗玻璃。装着的 = 六角牌 + 名字（左边一颗本色圆头竖签；选中 = 身后一团本色软光 + 2 像素黄绿边）；空的 = 「装心法」（点了托盘切到心法页）；没到境界的 = 锁 + 哪一境开
func _draw_xslots() -> void:
	var x := _xcol_x()
	var top := _yt + XCOL_TOP
	FjSkin.ink_tab(self, Vector2(x, top), "心法", 22, 38.0, 1.0, _ent_lin(0.14, 0.3))
	var max_n := int(FjRules.SLOTS[FjRules.SLOTS.size() - 1])
	for i in max_n:
		var u := _ent(0.18 + 0.06 * float(i), 0.42)
		var r := _xslot_rect(i)
		r.position.x += (1.0 - u) * 170.0
		var locked := i >= x_slots
		var pop := float(_xpop.get(i, 0.0))
		var d := r.size.y * FjSkin.K
		var tc := Vector2(r.position.x + d * 0.5 + 44.0, r.get_center().y)
		var nx := r.position.x + d * 0.5 + 84.0
		if i < xinfa.size():
			var id := str(xinfa[i])
			var xc := HK.vivid(FjRules.XINFA[id]["col"] as Color, 0.5, 0.95)
			var is_sel := sel == "x:" + id
			if is_sel:
				VKSoft.soft(self, r.get_center() + Vector2(0.0, 4.0), r.size * Vector2(0.62, 0.9), Color(xc, 0.35))
			var pts := FjSkin.glass(self, r, 1.0, xc, FjSkin.K, VK.GLASS_HI if is_sel else VK.GLASS)
			if is_sel:
				VK.outline(self, pts, VK.LIME, 2.0)
			_xtoken_on(self, tc + Vector2(0.0, -6.0 * sin(pop * PI)), 27.0 * (1.0 + 0.16 * sin(pop * PI)), id, 1.0, true)
			var nm := str(FjRules.XINFA[id]["name"])
			VK.text(self, _ft, nm, nx, r.get_center().y, VK.fit_fs(_ft, nm, 26, r.end.x - nx - 12.0, 18), xc.lightened(0.4))
		elif not locked:
			FjSkin.glass(self, r, 1.0, Color(0, 0, 0, 0), FjSkin.K, Color(0.05, 0.06, 0.1, 0.62), 0.14)
			VK.outline(self, FjSkin.hex(tc, 25.0), Color(1.0, 1.0, 1.0, 0.22), 1.5)
			_plus(self, tc, 8.0, Color(VK.LIME, 0.8), 2.5)
			VK.text(self, _fb, "装心法", nx, r.get_center().y, 21, Color(1.0, 1.0, 1.0, 0.5))
		else:
			FjSkin.glass(self, r, 0.75, Color(0, 0, 0, 0), FjSkin.K, Color(0.03, 0.035, 0.06, 0.62), 0.08)
			FjSkin.lock(self, tc, 34.0, Color(1.0, 1.0, 1.0, 0.32))
			var rn := _xinfa_realm(i)
			if rn != "":
				var cw := VK.text_w(_fb, rn, 21) + 26.0
				FjSkin.chip(self, Rect2(nx - 4.0, r.get_center().y - 14.0, cw, 28.0), Color(1.0, 1.0, 1.0, 0.1), rn, 21, 1.0, _fb, Color(1.0, 1.0, 1.0, 0.62))


## 「＋」记号（两道圆头短线）
func _plus(ci: CanvasItem, c: Vector2, s: float, col: Color, w: float) -> void:
	FjSkin.round_line(ci, PackedVector2Array([c - Vector2(s, 0.0), c + Vector2(s, 0.0)]), col, w)
	FjSkin.round_line(ci, PackedVector2Array([c - Vector2(0.0, s), c + Vector2(0.0, s)]), col, w)


# ---------- 悟得神通 ----------

## 悟得神通：一条圆角墨带从左边擦进来（底下橙色软光 + 软影）、身后一团暖光、上面一颗黄绿胶囊签「悟得神通」，大字砸下来（底下一层淡字影 + 细墨边），
## 底下一道黄绿横线擦过；点一下或三秒后散。摆在左上那块空水面上（名册和木人之间）：斜俯视下木人占着画面中段到右上，题字别把正在演的这一道盖住
func _draw_reveal() -> void:
	if _reveal.is_empty():
		return
	var t := float(_reveal["t"])
	var id := str(_reveal["id"])
	var a := clampf(t / 0.16, 0.0, 1.0) * (1.0 - smoothstep(2.6, 3.2, t))
	var c := _reveal_c()
	var hw := _reveal_hw()
	# 身后：一大团暖光 + 一小团白心，跟着题字一起涨开（以前是漫画放射线，尖角多，换成软光）
	var gl := lerpf(0.65, 1.0, HK.out_cubic(t / 0.35))
	VKSoft.soft(self, c, Vector2(hw + 200.0, 160.0) * gl, Color(ART_HI, 0.36 * a))
	VKSoft.soft(self, c, Vector2(hw + 70.0, 76.0) * gl, Color(1.0, 0.95, 0.85, 0.14 * a))
	var wu := HK.out_cubic(t / 0.28)
	var band := Rect2(c.x - hw - 56.0, c.y - 50.0, (hw * 2.0 + 112.0) * wu, 108.0)
	if band.size.x > 40.0:
		var rad := minf(24.0, band.size.x * 0.5)
		# 底下一团橙色软光（替掉以前的橙色错位硬影）+ 黑色软影 + 墨色釉面 + 细白边
		VKSoft.soft(self, band.get_center() + Vector2(0.0, 14.0), band.size * Vector2(0.6, 0.78), Color(ART, 0.36 * a))
		VKSoft.shadow(self, band, rad, VKSoft.K, 16.0, Color(0.0, 0.0, 0.0, 0.45 * a), Vector2(0.0, 8.0))
		VKSoft.face(self, band, rad, VKSoft.K, Color(VK.INK2, 0.95 * a), Color(VK.INK, 0.95 * a), 0.08 * a, Color(1.0, 1.0, 1.0, 0.18 * a), 1.2)
	var tw := VK.text_w(_ft, "悟得神通", 22) + 34.0
	FjSkin.chip(self, Rect2(c.x - hw - 34.0, c.y - 84.0, tw, 32.0), VK.LIME, "悟得神通", 22, a, null, Color(0, 0, 0, 0), 0.0, true)
	var pop := 1.0 + 0.35 * pow(1.0 - clampf(t / 0.3, 0.0, 1.0), 3.0)
	var fs := int(84.0 * pop)
	var nm := FjArts.name_of(id)
	VK.text(self, _ft, nm, c.x, c.y + 9.0, fs, Color(0.0, 0.0, 0.0, 0.4 * a), 1)
	VK.text(self, _ft, nm, c.x, c.y + 4.0, fs, Color(VK.WHITE.lerp(ART_HI, clampf((t - 0.25) / 0.4, 0.0, 1.0)), a), 1, 4, Color(VK.INK, 0.7 * a))
	var lw := hw * 2.0 * HK.out_cubic((t - 0.15) / 0.4)
	if lw > 8.0:
		VK.fill(self, VKSoft.rr(Rect2(c.x - hw, c.y + 50.0, lw, 7.0), 3.5), Color(VK.LIME, a))


# ---------- 底栏 ----------

## 底栏的底：深色玻璃带，中段（说明行 + 诀位）凸起、两肩是圆滑的 S 形缓坡，凸起那段上沿一道黄绿（左头一颗粗一点的胶囊）；托盘那一层再沉一点
func _draw_dock_band() -> void:
	var lx := -_off.x / _k - 6.0
	var rx := W + _off.x / _k + 6.0
	var by := H + 460.0
	var x0 := _slot_x0() - 40.0
	var x1 := _slot_x0() + _slots_w() + 40.0
	var lo := DOCK_TOP + DOCK_STEP
	var ch := 40.0
	# 往上一截渐暗：台子的水面压暗一点再接底栏（给底栏垫底，不是发光）
	var g0 := Color(0.02, 0.025, 0.05, 0.0)
	var g1 := Color(0.02, 0.025, 0.05, 0.5)
	draw_polygon(PackedVector2Array([Vector2(lx, DOCK_TOP - 40.0), Vector2(rx, DOCK_TOP - 40.0), Vector2(rx, lo), Vector2(lx, lo)]), PackedColorArray([g0, g0, g1, g1]))
	# 台面轮廓：两肩是一段 S 形缓坡（三次曲线），不再是斜切的尖角
	var edge := PackedVector2Array([Vector2(lx, lo)])
	_s_curve(edge, Vector2(x0 - ch, lo), Vector2(x0, DOCK_TOP))
	_s_curve(edge, Vector2(x1, DOCK_TOP), Vector2(x1 + ch, lo))
	edge.append(Vector2(rx, lo))
	var pts := edge.duplicate()
	pts.append(Vector2(rx, by))
	pts.append(Vector2(lx, by))
	draw_colored_polygon(pts, FjSkin.DEEP)
	# 上沿往下一截很淡的釉光（上亮下暗）
	var gp := edge.duplicate()
	gp.append(Vector2(rx, lo + 80.0))
	gp.append(Vector2(lx, lo + 80.0))
	VKSoft.fill_v(self, gp, Color(1.0, 1.0, 1.0, 0.05), Color(1.0, 1.0, 1.0, 0.0))
	var ty := _tray_top()
	draw_rect(Rect2(lx, ty, rx - lx, by - ty), Color(0.0, 0.0, 0.0, 0.28))
	draw_line(Vector2(lx, ty), Vector2(rx, ty), Color(1.0, 1.0, 1.0, 0.06), 1.2)
	draw_polyline(edge, Color(1.0, 1.0, 1.0, 0.16), 1.2, true)
	FjSkin.round_line(self, PackedVector2Array([Vector2(x0 + 4.0, DOCK_TOP + 1.0), Vector2(x1 - 4.0, DOCK_TOP + 1.0)]), Color(VK.LIME, 0.6), 2.0)
	VK.fill(self, VKSoft.rr(Rect2(Vector2(x0 + 6.0, DOCK_TOP - 2.0), Vector2(74.0, 6.0)), 3.0), VK.LIME)
	# 右肩外头：三颗圆头小竖签 + 三色小圆点（装饰；放在台肩外，别挨着说明行右头的耗费签）
	FjSkin.ticks(self, Vector2(x1 + ch + 18.0, lo + 9.0), 12.0, [VK.PINK, VK.LIME, VK.SKY], 1.0, 5.0, 5.0)
	FjSkin.dots(self, Vector2(rx - 92.0, lo + 22.0), 4.5, [VK.BLUE, VK.PINK, VK.LIME], 6.0)


## 往 pts 后面接一段 S 形缓坡：从 p0 到 p3，两头都是水平切线（三次贝塞尔，控制点在中间横着拉）
static func _s_curve(pts: PackedVector2Array, p0: Vector2, p3: Vector2) -> void:
	var mx := (p0.x + p3.x) * 0.5
	var p1 := Vector2(mx, p0.y)
	var p2 := Vector2(mx, p3.y)
	for j in 13:
		var t := float(j) / 12.0
		var q := 1.0 - t
		pts.append(p0 * q * q * q + p1 * 3.0 * q * q * t + p2 * 3.0 * q * t * t + p3 * t * t * t)


## 说明行现在该写什么：{"runs": [一段段字], "chips": [[框, 字, 底色, 透明度]], "tokens": [[中心, id（"" = 还没露出来的那一枚）]]}。
## 名字 + 一句话从左往右排，耗费装进右头一枚玻璃签；摆不下先把那句话缩到 21 号，还不行从尾巴截掉补「…」
func _info_layout() -> Dictionary:
	var x0 := _slot_x0() + 4.0
	var x1 := _slot_x0() + _slots_w() - 4.0
	var y := INFO_Y
	var runs: Array = []
	var tokens: Array = []
	var chips: Array = []
	var nm := ""
	var nm_col := VK.WHITE
	var tip := ""
	var cost := ""
	if _note != "":
		var na := clampf(_note_t / 0.4, 0.0, 1.0)
		chips.append([Rect2(x0, y - 16.0, 36.0, 32.0), "!", VK.PINK, na])
		var room0 := x1 - x0 - 50.0
		var nfs := VK.fit_fs(_fb, _note, 24, room0, 21)
		runs.append(_run(_fb, FjSkin.clip_text(_fb, _note, nfs, room0), nfs, Color(1.0, 0.76, 0.84, na), x0 + 50.0, y))
		return {"runs": runs, "tokens": tokens, "chips": chips}
	if sel_art != "":
		if FjStore.knows(sel_art):
			nm = FjArts.name_of(sel_art)
			nm_col = ART_HI
			tip = str(FjArts.ARTS[sel_art]["tip"])
		elif FjStore.has_hint(sel_art):
			# 残谱：配方只露出一部分
			var r0 := _run(_ft, "残谱", 34, Color(0.88, 0.84, 1.0), x0, y)
			runs.append(r0)
			var ps: Array = FjArts.pieces(sel_art)
			var shown: Array = FjArts.ARTS[sel_art]["hint"]
			var cx := x0 + float(r0["w"]) + 42.0
			for k in ps.size():
				tokens.append([Vector2(cx, y), str(ps[k]) if shown.has(k) else ""])
				cx += 52.0
			return {"runs": runs, "tokens": tokens, "chips": chips}
		else:
			runs.append(_run(_fb, "这道神通的残谱还没寻到", 24, SUB, x0, y))
			return {"runs": runs, "tokens": tokens, "chips": chips}
	elif sel.begins_with("x:"):
		var xi: Dictionary = FjRules.XINFA[sel.substr(2)]
		nm = str(xi["name"])
		nm_col = HK.vivid(xi["col"] as Color, 0.5, 0.95).lightened(0.2)
		tip = str(xi["tip"])
	elif sel == "":
		runs.append(_run(_fb, "修饰只管它右边最近的那道法术", 24, SUB, x0, y))
		return {"runs": runs, "tokens": tokens, "chips": chips}
	else:
		var inf := FjDefs.info(sel)
		nm = str(inf.get("name", ""))
		nm_col = ((inf["col"] as Color).lightened(0.3) if FjDefs.is_spell(sel) else _cat(sel).lightened(0.15))
		tip = str(inf.get("tip", ""))
		cost = _cost_text(sel)
		var own := FjStore.own_count(sel)
		if own <= 0:
			tip = "还没寻到 —— " + tip
		elif not FjStore.own_all():
			cost = "有 %d 枚 · " % own + cost
	var r_nm := _run(_ft, nm, 34, nm_col, x0, y)
	runs.append(r_nm)
	var tx := x0 + float(r_nm["w"]) + 18.0
	var cw := (VK.text_w(_fb, cost, 21) + 32.0) if cost != "" else 0.0
	var room := x1 - tx - ((cw + 16.0) if cost != "" else 0.0)
	var tfs := 24
	if VK.text_w(_fb, tip, tfs) > room:
		tfs = 21
	runs.append(_run(_fb, FjSkin.clip_text(_fb, tip, tfs, room), tfs, TEXT, tx, y + 1.0))
	if cost != "":
		chips.append([Rect2(x1 - cw, y - 16.0, cw, 32.0), cost, Color(1.0, 1.0, 1.0, 0.09), 1.0])
	return {"runs": runs, "tokens": tokens, "chips": chips}


## 一段字（先排后画：排出来的位置自检也要用）：(x 左缘, y 中线)
func _run(f: Font, s: String, fs: int, col: Color, x: float, y: float) -> Dictionary:
	return {"f": f, "s": s, "fs": fs, "c": col, "x": x, "y": y, "w": VK.text_w(f, s, fs)}


func _run_box(r: Dictionary) -> Rect2:
	var fs := float(r["fs"])
	return Rect2(float(r["x"]), float(r["y"]) - fs * 0.62, float(r["w"]), fs * 1.24)


func _draw_info() -> void:
	var lay := _info_layout()
	var u := _ent_lin(0.2, 0.3)
	for r: Dictionary in (lay["runs"] as Array):
		var col: Color = r["c"]
		VK.text(self, r["f"] as Font, str(r["s"]), float(r["x"]), float(r["y"]), int(r["fs"]), Color(col, col.a * u))
	for ch: Array in (lay["chips"] as Array):
		var cr: Rect2 = ch[0]
		var bg: Color = ch[2]
		var ca := float(ch[3]) * u
		if str(ch[1]) == "!":
			FjSkin.chip(self, cr, bg, "!", 24, ca)
		else:
			FjSkin.chip(self, cr, bg, str(ch[1]), 21, ca, _fb, Color(1.0, 1.0, 1.0, 0.78))
	for tk: Array in (lay["tokens"] as Array):
		var c: Vector2 = tk[0]
		if str(tk[1]) != "":
			_token_on(self, c, 19.0, str(tk[1]), u)
		else:
			_qmark_on(self, c, 19.0, u)


## 诀位左头的题签「诀位 //」+ 英文小字
func _draw_chain_head() -> void:
	var p := _chain_head_pos()
	var u := _ent_lin(0.22, 0.3)
	FjSkin.ink_tab(self, p, "诀位", 22, 38.0, 1.0, u)
	VK.text(self, _ft, "CHAIN // %02d" % n_slots, p.x + 2.0, p.y + 54.0, 14, Color(VK.MUTE, 0.85 * u))


func _draw_chain() -> void:
	var slot_unit: Array = comp.get("slot_unit", [])
	var dead: Dictionary = comp.get("dead", {})
	var over: Dictionary = comp.get("over", {})
	var units: Array = comp.get("units", [])
	var shake := sin(_t * 60.0) * 7.0 * _shake
	_draw_chain_head()
	# 出手的顺序：诀位中线一道细线，一粒黄绿光点从左往右走
	var a := _slot_c(0) + Vector2(-SLOT * 0.5, 0.0)
	var b := _slot_c(n_slots - 1) + Vector2(SLOT * 0.5, 0.0)
	draw_line(a + Vector2(shake, 0), b + Vector2(shake, 0), Color(1.0, 1.0, 1.0, 0.14), 2.0, true)
	var fu := fmod(_t * 0.35, 1.0)
	draw_circle(a.lerp(b, fu) + Vector2(shake, 0), 4.0, Color(VK.LIME, 0.9 * sin(fu * PI)), true, -1.0, true)
	for i in FjDefs.SLOT_MAX:
		var u := _ent(0.1 + 0.03 * float(i), 0.36)
		var c := _slot_c(i) + Vector2(shake if i < n_slots else 0.0, (1.0 - u) * 50.0)
		var locked := i >= n_slots
		var lit := float(_lit[i]) if i < _lit.size() else 0.0
		var hov := (not _drag.is_empty()) and bool(_drag["moved"]) and _hover_slot == i and not locked
		var sz := SLOT * (1.0 + 0.05 * lit + (0.08 if hov else 0.0))
		var rect := Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
		if locked:
			VKSoft.face(self, rect, SLOT_RAD, VKSoft.K, Color(0.03, 0.036, 0.06, 0.62), Color(0.015, 0.02, 0.035, 0.62), 0.0, Color(1.0, 1.0, 1.0, 0.08), 1.2)
			_slot_lock(c, i)
			continue
		var ucol := VK.LIME
		var in_art := false
		if i < slot_unit.size() and int(slot_unit[i]) >= 0:
			var un: Dictionary = units[int(slot_unit[i])]
			ucol = FjDefs.SPELLS[str((un["spells"] as Array)[0])]["col"]
			in_art = str(un.get("art", "")) != ""
		if lit > 0.05:
			VKSoft.soft(self, c + Vector2(0.0, 3.0), Vector2(sz, sz) * 0.82, Color(ucol, 0.38 * lit))
		VKSoft.shadow(self, rect, SLOT_RAD, VKSoft.K, 12.0, Color(0.0, 0.0, 0.0, 0.4), Vector2(0.0, 6.0))
		var fc := FjSkin.FRAME.lerp(Color(ucol.darkened(0.2), 0.96), 0.42 * lit)
		var line := Color(1.0, 1.0, 1.0, 0.16)
		var lw := 1.2
		if in_art:
			# 神通：这几个诀位镶一圈会呼吸的橙边
			line = Color(ART, 0.65 + 0.35 * sin(_t * 3.0))
			lw = 2.0
		if lit > 0.05 or hov:
			line = line.lerp(VK.LIME, maxf(lit, 1.0 if hov else 0.0))
			lw = 2.0
		VKSoft.face(self, rect, SLOT_RAD, VKSoft.K, Color(fc.lightened(0.08), fc.a), Color(fc.darkened(0.25), fc.a), 0.07, line, lw)
		VK.text(self, _ft, "%02d" % (i + 1), rect.position.x + sz * 0.1 + 8.0, rect.position.y + 13.0, 15, Color(1.0, 1.0, 1.0, 0.36))
		var id := str(chain[i])
		if id == "":
			_plus(self, c, 9.0, Color(1.0, 1.0, 1.0, 0.24), 2.0)
			continue
		if not _drag.is_empty() and bool(_drag["moved"]) and int(_drag["from"]) == i:
			continue      # 正拖着走的这一枚不在原地画
		var pop := float(_pop[i])
		_token_on(self, c + Vector2(0.0, 3.0 - 10.0 * sin(pop * PI) * pop), SLOT * 0.34 * (1.0 + 0.22 * sin(pop * PI)), id, 1.0, dead.has(i) or over.has(i), lit)
	var by := SLOT_Y + SLOT * 0.5 + 16.0
	var ea := _ent_lin(0.3, 0.3)
	# 灵力池装不下的单元：红虚线 + 写明要多少（它不会被放出来，后面的照常）
	for oi: Dictionary in (comp.get("over_info", []) as Array):
		var osl: Array = oi["slots"]
		if osl.is_empty():
			continue
		var ox0 := _slot_c(int(osl[0])).x - SLOT * 0.5 + 8.0 + shake
		var ox1 := _slot_c(int(osl[osl.size() - 1])).x + SLOT * 0.5 - 8.0 + shake
		var oc := Color(VK.RED, ea)
		var ox := ox0 + 2.0
		while ox < ox1:
			draw_circle(Vector2(ox, by), 2.0, oc, true, -1.0, true)
			ox += 9.0
		var note := "要 %.0f 灵力 · 上限 %.0f" % [float(oi["mp"]), float(rules.get("mp_cap"))]
		var nw := VK.text_w(_fb, note, 21) + 28.0
		var nr := Rect2((ox0 + ox1) * 0.5 - nw * 0.5, by - 14.0, nw, 28.0)
		VKSoft.shadow(self, nr, 14.0, 0.0, 8.0, Color(0.0, 0.0, 0.0, 0.35 * ea), Vector2(0.0, 3.0))
		VKSoft.face(self, nr, 14.0, 0.0, Color(VK.INK2, ea), Color(VK.INK, ea), 0.0, oc, 1.2)
		VK.text(self, _fb, note, nr.get_center().x, nr.get_center().y, 21, Color(1.0, 0.62, 0.68, ea), 1)
	# 括线：一个出手单元（黄绿；神通 = 橙，底下写它的名字）
	for ui in units.size():
		var un: Dictionary = units[ui]
		var sl: Array = un["slots"]
		if sl.is_empty():
			continue
		var lo := int(sl[0])
		var hi := int(sl[sl.size() - 1])
		var lit2 := 0.0
		for s: int in sl:
			lit2 = maxf(lit2, float(_lit[s]))
		var x0 := _slot_c(lo).x - SLOT * 0.5 + 8.0 + shake
		var x1 := _slot_c(hi).x + SLOT * 0.5 - 8.0 + shake
		var art := str(un.get("art", ""))
		var base := ART if art != "" else VK.LIME
		var cc := Color(base.lerp(VK.WHITE, 0.55 * lit2), (0.82 + 0.18 * lit2) * ea)
		var wd := 3.0 + 1.5 * lit2
		FjSkin.bracket(self, x0, x1, by, 9.0, cc, wd, 5.0)
		var mid := Vector2((x0 + x1) * 0.5, by)
		if art != "":
			var an := FjArts.name_of(art)
			var aw := VK.text_w(_ft, an, 22) + 30.0
			FjSkin.chip(self, Rect2(mid.x - aw * 0.5, by - 14.0, aw, 28.0), Color(ART.lerp(VK.WHITE, 0.3 * lit2), ea), an, 22, 1.0, _ft, Color(VK.INK, ea))
			continue
		var cr := Rect2(mid.x - 18.0, by - 13.0, 36.0, 26.0)
		var on2 := lit2 > 0.3
		VKSoft.face(self, cr, 13.0, 0.0, Color(VK.LIME.lightened(0.1) if on2 else VK.INK2, ea), Color(VK.LIME.darkened(0.06) if on2 else VK.INK, ea), 0.14 * ea if on2 else 0.0, cc, 1.2)
		VK.text(self, _ft, str(ui + 1), cr.get_center().x, cr.get_center().y, 21, Color(VK.INK, ea) if lit2 > 0.3 else Color(VK.LIME, ea), 1)


## 锁着的诀位：一把小锁 + 哪一境开
func _slot_lock(c: Vector2, i: int) -> void:
	FjSkin.lock(self, c + Vector2(0.0, -12.0), 34.0, Color(1.0, 1.0, 1.0, 0.28))
	var rn := _slot_realm(i)
	if rn != "":
		var cw := VK.text_w(_fb, rn, 21) + 22.0
		FjSkin.chip(self, Rect2(c.x - cw * 0.5, c.y + 13.0, cw, 27.0), Color(1.0, 1.0, 1.0, 0.09), rn, 21, 1.0, _fb, Color(1.0, 1.0, 1.0, 0.55))


## 托盘左头的三颗页签：法诀 / 灵纹 / 心法，一律圆角签（选中 = 白色釉面墨字 + 底下一颗黄绿圆点 + 软影；没选 = 暗玻璃白字 + 细白边）
func _draw_tabs() -> void:
	var sk := VKSoft.K
	for k in 3:
		var r := _tab_rect(k)
		var u := _ent(0.2 + 0.04 * float(k), 0.4)
		r.position.y += (1.0 - u) * 70.0
		var on := tab == int(TAB_ORDER[k])
		var rad := 18.0          # 页签 84 × 60 接近方，满圆成了一颗颗圆团；圆角 18 才读得出是「签」
		var nm := str(TAB_NAMES[int(TAB_ORDER[k])])
		if on:
			VKSoft.shadow(self, r, rad, sk, 14.0, Color(0.0, 0.0, 0.0, 0.45), Vector2(0.0, 7.0))
			VKSoft.face(self, r, rad, sk, VK.WHITE, Color("e6ebf3"), 0.0)
			VK.text(self, _ft, nm, r.get_center().x, r.get_center().y - 3.0, 25, VK.INK, 1)
			# 底下一颗黄绿小圆点（墨圈托着，白底上才看得出），替掉以前的黄绿尖角
			var dc := Vector2(r.position.x + (r.size.x - r.size.y * sk) * 0.5 + 1.0, r.end.y - 10.0)
			draw_circle(dc, 5.5, VK.INK, true, -1.0, true)
			draw_circle(dc, 3.8, VK.LIME, true, -1.0, true)
		else:
			VKSoft.shadow(self, r, rad, sk, 10.0, Color(0.0, 0.0, 0.0, 0.38), Vector2(0.0, 5.0))
			VKSoft.face(self, r, rad, sk, Color(0.15, 0.165, 0.23, 0.94), Color(0.07, 0.08, 0.12, 0.94), 0.07, Color(1.0, 1.0, 1.0, 0.15), 1.2)
			VK.text(self, _ft, nm, r.get_center().x, r.get_center().y, 25, Color(1.0, 1.0, 1.0, 0.66), 1)


## 托盘格的进场：揭幕时依次弹进来；换页签时整排重新弹一遍
func _tray_u(j: int) -> float:
	var u := _ent(0.2 + 0.016 * float(j), 0.36)
	if _tray_t < 1.2:
		u = minf(u, HK.out_back((_tray_t - 0.02 * float(j)) / 0.3, 1.4))
	return u


## 一格的底：圆角暗玻璃（软影 + 釉面）+ 底下一道类别色（跟着圆角收）；选中 = 2 像素黄绿边 + 身后一团黄绿软光、抬起一点、影子更开
func _tile(r: Rect2, cat: Color, on: bool, have: bool) -> void:
	var k := VKSoft.K
	if on:
		VKSoft.soft(self, r.get_center() + Vector2(0.0, 4.0), r.size * 0.8, Color(VK.LIME, 0.32))
	VKSoft.shadow(self, r, TILE_RAD, k, 14.0 if on else 10.0, Color(0.0, 0.0, 0.0, 0.45 if on else 0.38), Vector2(0.0, 8.0 if on else 5.0))
	var fc := Color(0.11, 0.125, 0.19, 0.96) if have else Color(0.06, 0.066, 0.1, 0.88)
	var pts := VKSoft.face(self, r, TILE_RAD, k, Color(fc.lightened(0.08), fc.a), Color(fc.darkened(0.25), fc.a), 0.07 if have else 0.03)
	FjSkin.base_band(self, r, k, 5.0, Color(cat, 0.95 if have else 0.3), TILE_RAD)
	VK.outline(self, pts, VK.LIME if on else Color(1.0, 1.0, 1.0, 0.15), 2.0 if on else 1.2)


func _draw_tray() -> void:
	var name_y := TRAY_Y + TRAY * 0.5 + 20.0
	var name_w := TRAY + TRAY_GAP + 16.0
	if tab == 1:
		for j in FjRules.ORDER.size():
			var u := _tray_u(j)
			var id := str(FjRules.ORDER[j])
			var pop := float(_tray_pop.get(j, 0.0))
			var c := _tray_c(j) + Vector2(0.0, (1.0 - u) * 60.0)
			var on := xinfa.has(id)
			var have := _owned.has(id)
			var is_sel := sel == "x:" + id
			var lift := -4.0 if is_sel else 0.0
			var r := Rect2(c - Vector2(TRAY, TRAY) * 0.5 + Vector2(0.0, lift - 6.0 * pop), Vector2(TRAY, TRAY))
			_tile(r, HK.vivid(FjRules.XINFA[id]["col"] as Color, 0.5, 0.95), is_sel, have)
			_xtoken_on(self, r.get_center() + Vector2(0.0, -3.0), TRAY * 0.34 * (1.0 + 0.1 * pop), id, 1.0, have)
			if on:
				# 装着的：右上角一枚黄绿对勾签
				var bc := Vector2(r.end.x - 10.0, r.position.y + 3.0)
				VKSoft.soft(self, bc + Vector2(0.0, 3.0), Vector2(17.0, 17.0), Color(0.0, 0.0, 0.0, 0.45))
				draw_circle(bc, 13.0, VK.LIME, true, -1.0, true)
				VKIcons.draw(self, "check", Rect2(bc - Vector2(8.5, 8.5), Vector2(17.0, 17.0)), VK.INK, VK.INK)
			var nm := str(FjRules.XINFA[id]["name"])
			VK.text(self, _fb, nm, c.x, name_y + (1.0 - u) * 60.0, VK.fit_fs(_fb, nm, 21, name_w, 18),
					Color(1.0, 1.0, 1.0, (1.0 if (on or is_sel) else 0.62) * (1.0 if have else 0.6)), 1)
		return
	for j in _tray_ids.size():
		var u := _tray_u(j)
		var id := str(_tray_ids[j])
		var pop := float(_tray_pop.get(j, 0.0))
		var c := _tray_c(j) + Vector2(0.0, (1.0 - u) * 60.0)
		var own := FjStore.own_count(id)
		var left := _avail(id)
		var is_sel := sel == id
		var lift := -4.0 if is_sel else 0.0
		var r := Rect2(c - Vector2(TRAY, TRAY) * 0.5 + Vector2(0.0, lift - 6.0 * pop), Vector2(TRAY, TRAY))
		var cat: Color = (FjDefs.SPELLS[id]["col"] as Color) if FjDefs.is_spell(id) else _cat(id)
		_tile(r, cat, is_sel, own > 0)
		# 没有的：暗成一枚影子；有但都排上了：半暗
		var ua := 0.28 if own <= 0 else (0.55 if left <= 0 else 1.0)
		_token_on(self, r.get_center() + Vector2(0.0, -3.0), TRAY * 0.35 * (1.0 + 0.1 * pop), id, ua)
		var nm := str(FjDefs.info(id).get("name", "")) if own > 0 else "未得"
		VK.text(self, _fb, nm, c.x, name_y + (1.0 - u) * 60.0, VK.fit_fs(_fb, nm, 21, name_w, 18),
				Color(1.0, 1.0, 1.0, (1.0 if is_sel else 0.66) * (0.6 if own <= 0 else 1.0)), 1)
		if own > 0 and not FjStore.own_all():
			# 右上角一枚小签：还能放几枚
			var br := Rect2(r.end.x - 28.0, r.position.y - 10.0, 36.0, 26.0)
			var bf := VK.INK2 if left > 0 else Color(0.22, 0.23, 0.28)
			VKSoft.soft(self, br.get_center() + Vector2(0.0, 3.0), br.size * 0.62, Color(0.0, 0.0, 0.0, 0.4))
			VKSoft.face(self, br, 13.0, 0.0, bf, bf.darkened(0.3), 0.0, Color(VK.LIME, 0.85) if left > 0 else Color(1.0, 1.0, 1.0, 0.2), 1.2)
			VK.text(self, _ft, str(maxi(left, 0)), br.get_center().x, br.get_center().y, 21, VK.LIME if left > 0 else SUB, 1)
	if tab != 0:
		return
	# 法术和修饰之间一道圆头细竖签
	var sx := (_tray_c(FjDefs.SPELL_ORDER.size() - 1).x + _tray_c(FjDefs.SPELL_ORDER.size()).x) * 0.5
	var sa := _ent_lin(0.3, 0.3)
	VK.fill(self, VKSoft.rr(Rect2(Vector2(sx - 2.5, TRAY_Y - 28.0), Vector2(5.0 + 56.0 * VKSoft.K, 56.0)), 2.5, VKSoft.K), Color(1.0, 1.0, 1.0, 0.16 * sa))


## 最上面一层：拖着走的那一枚（圆角玻璃底 + 往下拉开的大软影 + 黄绿软光 + 黄绿边，像从格子里拎起来）
func _draw_top() -> void:
	if _drag.is_empty() or not bool(_drag["moved"]) or ui_off:
		return
	_top.draw_set_transform(_off, 0.0, Vector2(_k, _k))
	var p: Vector2 = _drag["pos"]
	var r := Rect2(p - Vector2(SLOT, SLOT) * 0.5, Vector2(SLOT, SLOT))
	VKSoft.soft(_top, p + Vector2(0.0, 6.0), Vector2(SLOT, SLOT) * 0.86, Color(VK.LIME, 0.3))
	VKSoft.shadow(_top, r, SLOT_RAD, VKSoft.K, 16.0, Color(0.0, 0.0, 0.0, 0.5), Vector2(0.0, 12.0))
	VKSoft.face(_top, r, SLOT_RAD, VKSoft.K, Color(0.15, 0.17, 0.25, 0.97), Color(0.08, 0.09, 0.14, 0.97), 0.08, VK.LIME, 2.0)
	_token_on(_top, p, SLOT * 0.36, str(_drag["id"]), 1.0)
	_top.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------- 一枚（法术 / 修饰 / 心法），画在任意 CanvasItem 上 ----------

static var _mod_texs := {}


## 修饰的图标（没有图的退回圆钱 + 字）
static func _mod_tex(id: String) -> Texture2D:
	if not _mod_texs.has(id):
		var p := "res://assets/fajue/drops/%s.png" % id
		# 2026-12-09 美术交了法术（飞剑 / 玄冰锥）和十二条心法的图（同目录、同名），也走这里
		var ok := FjDefs.is_mod(id) or FjDefs.is_spell(id) or FjRules.XINFA.has(id)
		_mod_texs[id] = (load(p) as Texture2D) if (ok and ResourceLoader.exists(p)) else null
	return _mod_texs[id]


## 一枚：法术 = 一块圆角方牌（本色竖渐变 + 上半釉光 + 细深边 + 白字，底下一团软影），修饰 = 它自己的彩色图标（2026-12-03 用户做的 celestial 那套；没有图的退回圆钱 + 字）。
## glow > 0（台上放到它那个单元）：背后一团本色软光
func _token_on(ci: CanvasItem, c: Vector2, r: float, id: String, a: float, dead := false, glow := 0.0) -> void:
	var inf := FjDefs.info(id)
	var glyph := str(inf.get("glyph", "?"))
	var al := a * (0.38 if dead else 1.0)
	if FjDefs.is_spell(id) and _mod_tex(id) != null:
		# 2026-12-09 美术的法术图：比修饰大一圈（诀链的主角），背后照旧一团本色软光
		if glow > 0.01:
			VKSoft.soft(ci, c, Vector2(r, r) * 1.75, Color(inf["col"] as Color, 0.45 * glow * al))
		var ss := r * 1.3
		ci.draw_texture_rect(_mod_tex(id), Rect2(c - Vector2(ss, ss), Vector2(ss, ss) * 2.0), false, Color(1.0, 1.0, 1.0, al))
	elif FjDefs.is_spell(id):
		var col: Color = inf["col"]
		var dark: Color = inf["dark"]
		var hi: Color = inf["hi"]
		var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
		var pts := VKSoft.rr(rect, r * 0.34, VKSoft.K)
		if glow > 0.01:
			VKSoft.soft(ci, c, Vector2(r, r) * 1.75, Color(col, 0.45 * glow * al))
		VKSoft.soft(ci, c + Vector2(0.0, r * 0.24), Vector2(r * 1.3, r * 1.2), Color(0.0, 0.0, 0.0, 0.5 * al))
		VKSoft.fill_v(ci, pts, Color(col.lightened(0.16), al), Color(col.darkened(0.45), al))
		_gloss(ci, rect, pts, 0.18 * al)
		VK.outline(ci, pts, Color(dark.darkened(0.45), 0.55 * al), maxf(1.0, r * 0.05))
		VK.text(ci, _ft, glyph, c.x + r * 0.05, c.y, maxi(int(r * 1.12), 9), Color(hi, al), 1, maxi(2, int(r * 0.14)), Color(dark.darkened(0.35), al))
	elif _mod_tex(id) != null:
		if glow > 0.01:
			VKSoft.soft(ci, c, Vector2(r, r) * 1.7, Color(_cat(id), 0.4 * glow * al))
		var hs := r * 1.2
		ci.draw_texture_rect(_mod_tex(id), Rect2(c - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, Color(1.0, 1.0, 1.0, al))
	else:
		var col2 := _cat(id)
		VKSoft.soft(ci, c + Vector2(0.0, r * 0.22), Vector2(r * 1.25, r * 1.2), Color(0.0, 0.0, 0.0, 0.5 * al))
		ci.draw_circle(c, r, Color(col2.darkened(0.55), 0.97 * al), true, -1.0, true)
		ci.draw_arc(c, r - 1.5, 0.0, TAU, 40, Color(col2, al), maxf(2.0, r * 0.1), true)
		VK.text(ci, _ft, glyph, c.x, c.y, maxi(int(r * 1.05), 9), Color(col2.lightened(0.5), al), 1)
	if dead:
		FjSkin.round_line(ci, PackedVector2Array([c + Vector2(-r, r) * 0.62, c + Vector2(r, -r) * 0.62]), Color(VK.RED, 0.9 * a), maxf(2.0, r * 0.1))


## 一块面的上半压一层釉光（按 rect 的上半截裁进 pts）
static func _gloss(ci: CanvasItem, rect: Rect2, pts: PackedVector2Array, a: float) -> void:
	var g := rect.grow(4.0)
	g.size.y = rect.size.y * 0.48 + 4.0
	VK.fill_clip(ci, PackedVector2Array([g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)]), pts, Color(1.0, 1.0, 1.0, a))


## 残谱里还没露出来的那一枚：暗色圆角小牌 + 黄绿「?」
func _qmark_on(ci: CanvasItem, c: Vector2, r: float, a: float) -> void:
	var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	var pts := VKSoft.rr(rect, r * 0.34, VKSoft.K)
	VKSoft.soft(ci, c + Vector2(0.0, r * 0.24), Vector2(r * 1.3, r * 1.2), Color(0.0, 0.0, 0.0, 0.45 * a))
	VKSoft.fill_v(ci, pts, Color(0.15, 0.165, 0.24, 0.95 * a), Color(0.08, 0.09, 0.14, 0.95 * a))
	VK.outline(ci, pts, Color(1.0, 1.0, 1.0, 0.24 * a), 1.2)
	VK.text(ci, _ft, "?", c.x, c.y, maxi(int(r * 1.2), 9), Color(VK.LIME, a), 1)


## 一条心法：圆角六角牌（本色竖渐变 + 上半釉光 + 细深边 + 白字，底下一团软影）；没寻到 = 灰掉
func _xtoken_on(ci: CanvasItem, c: Vector2, r: float, id: String, a: float, on := true) -> void:
	var inf: Dictionary = FjRules.XINFA[id]
	var col := HK.vivid(inf["col"] as Color, 0.5, 0.95) if on else Color(0.42, 0.45, 0.52)
	var al := a * (1.0 if on else 0.55)
	var art := _mod_tex(id)
	if art != null:
		# 2026-12-09 美术的心法印：没寻到的压成灰蓝半透
		var hs := r * 1.25
		ci.draw_texture_rect(art, Rect2(c - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, Color(1.0, 1.0, 1.0, al) if on else Color(0.55, 0.58, 0.66, al))
		return
	var pts := FjSkin.hex(c, r)
	VKSoft.soft(ci, c + Vector2(0.0, r * 0.22), Vector2(r * 1.3, r * 1.25), Color(0.0, 0.0, 0.0, 0.5 * al))
	VKSoft.fill_v(ci, pts, Color(col.lightened(0.12), al), Color(col.darkened(0.5), al))
	_gloss(ci, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), pts, 0.18 * al)
	VK.outline(ci, pts, Color(col.darkened(0.7), 0.6 * al), maxf(1.0, r * 0.05))
	VK.text(ci, _ft, str(inf["glyph"]), c.x, c.y, maxi(int(r * 1.0), 9), Color(1.0, 1.0, 1.0, al), 1, maxi(2, int(r * 0.12)), Color(col.darkened(0.6), al))


# ------------------------------------------------------------------ 自检：各块界面占的框

## 现在画面上每一块界面占的框（设计稿坐标，按落定以后的位置算，不算进场 / 弹一下的动画）：[[标签, Rect2], …]。
## fj_show.gd 拿它查「有没有两块压在一起 / 有没有哪块伸到屏幕外」。新加一块界面记得也登记到这儿
func ui_boxes() -> Array:
	var out: Array = []
	out.append(["返回", _back_rect()])
	out.append(["题签", _head_box()])
	for k in 4:
		out.append(["数值%d" % k, _stat_rect(k)])
	out.append(["境界", _realm_rect()])
	out.append(["眼睛", Rect2(_eye_c() - Vector2(EYE_R + 3.0, EYE_R + 3.0), Vector2(EYE_R + 3.0, EYE_R + 3.0) * 2.0)])
	# 左列：名册视口（卡片 / 小标题 / 滚动条都裁在里面）+ 翻页钮
	out.append(["名册", _col_view()])
	out.append(["翻页", _pager_rect(0).merge(_pager_rect(1))])
	# 右列
	out.append(["心法题", _xhead_box()])
	var max_n := int(FjRules.SLOTS[FjRules.SLOTS.size() - 1])
	for i in max_n:
		out.append(["心法位%d" % i, _xslot_rect(i)])
	# 底栏
	var lay := _info_layout()
	var k := 0
	for rn: Dictionary in (lay["runs"] as Array):
		out.append(["说明%d" % k, _run_box(rn)])
		k += 1
	for ch: Array in (lay["chips"] as Array):
		out.append(["说明%d" % k, ch[0] as Rect2])
		k += 1
	for tk: Array in (lay["tokens"] as Array):
		out.append(["说明%d" % k, Rect2((tk[0] as Vector2) - Vector2(21.0, 21.0), Vector2(42.0, 42.0))])
		k += 1
	out.append(["诀位题", _chain_head_box()])
	out.append(["诀位", Rect2(_slot_x0(), SLOT_Y - SLOT * 0.5, _slots_w(), SLOT + 42.0)])
	for i in 3:
		out.append(["页签%d" % i, _tab_rect(i)])
	out.append(["托盘", _tray_box()])
	# 悟得神通的题字（演着的时候）
	if not _reveal.is_empty():
		out.append(["题神通", _reveal_box()])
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

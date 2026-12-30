extends CanvasLayer
## 搜打撤的界面：右上角（背包圆按钮贴角、左边小地图、再左边一张小纸条写所在区域 / 禁地倒计时）、中上方区域与 Boss 横幅、
## 修为等级和进度在底部正中的玩家状态条上（player_plate.gd，hud.gd 建的；进图时把 mgr 交给它），
## 右侧拾取提示、Boss 血条、撤离 / 搜点 / 开箱读条、储物袋面板、结算面板。
## 储物袋面板（2026-11-20 改；同日晚按手机横屏重排，见 _build_panel）：左边背包格子（灵材占 2 格）+ 一排储物戒，右边一列佩戴的法宝（3 件）；
##   点一件 → 底下说明 + 能做的事（服用 / 使用 / 佩戴 / 收进储物戒 / 丢弃；法宝取下；储物戒取回），不再「一点就丢」。
##   题头右边「整理」按种类和每格价值排好，「关闭」在右上角；点面板外面的暗处也是关。B 键或画面右上角的背包按钮（触屏也是它）开关。
## 手机上各块怎么不打架（2026-11-20 晚，用户给了两张实机截图）：
##   · 拾取卡片整列放在右下角那簇战斗按钮的左边（LOOT_RIGHT_TOUCH），卡片收窄、最多露三张
##   · 拾取提示（toast）挪到左边玩家牌下面，不再压在右边的按钮和卡片上
##   · Boss 血条夹在玩家牌和右上角纸条之间，放不下就缩短
## 2026-12-08「晴空漫画」全游戏界面换风格（_tasks/vivid/STYLE.md；用户：「改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感……要有丰富的动效表现」）：
##   · 压在 3D 画面上的（信息牌、拾取卡、提示、播报、读条、Boss 条、「修为 +N」）= 暗：深色斜切片 + 细白边 + 白字，样式走 ink_style.gd / hud_kit_raid*.gd；
##     信息牌的禁地倒计时是粗斜体大数字 + 10 格分段条（最后三分钟变粉、最后 10 秒每秒跳一下）；读条是 slim_bar.gd（2026-12-17 圆润描边细条，老的顶上 Boss 条删了）
##   · 全屏打开的储物袋、身死结算 = 亮：场景压暗一层 + 白卡片面板（左蓝粉双色条、右上切角、硬投影）+ 淡彩品阶卡（item_view → vk_meta 的 Tile）+ 右侧详情栏，
##     按钮是 vk_button.gd；身死那页大字逐个砸进来（VKFx.kinetic）+ 斜块擦入
##   · 动效：拾取卡一张张从右边滑进来、获得提示从右边滑进来再往右上斜着收走、提示条从侧面滑进来、播报大字一个个砸下来、储物袋弹出 + 格子依次冒出来
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const SfxLib := preload("res://scripts/sfx.gd")
const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const UiStyle := preload("res://scripts/ink_style.gd")           # 暗：压在场景上的 HUD（接口同 ui_style.gd）
const VStyle := preload("res://scripts/vivid/vk_style.gd")        # 亮：储物袋面板 / 身死结算（接口同 ui_style.gd，字是墨色）
const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const VKButton := preload("res://scripts/vivid/vk_button.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const HKN := preload("res://scripts/vivid/hud_kit_raid_nodes.gd")
const AreaToast := preload("res://scripts/vivid/area_toast.gd")      # 2026-12-16 地名提示
const BossTitle := preload("res://scripts/vivid/boss_title.gd")      # 2026-12-17 遇到首领：屏幕正中的立体大字
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")      # 2026-11-26 上古传承：传承名 / 品阶色
const ItemView := preload("res://scripts/item_view.gd")
const Minimap := preload("res://scripts/minimap.gd")
const ScanButton := preload("res://scripts/worldmap/scan_button.gd")
const PkPage := preload("res://scripts/perf_kit/pk_page.gd")
const Prog := preload("res://scripts/progression.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")      # 2026-12-01 法诀的功法：结算页的一两行
const FjStore := preload("res://scripts/fajue/fj_store.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")      # 2026-12-04 结算页的传承熟练
const ResultFx := preload("res://scripts/raid_result_fx.gd")      # 2026-12-04 撤离成功的卡通结算页

const LOOT_SHOW := 4           # 拾取卡片的滚动容器最多露出几张，多的上下滑动看
const LOOT_SHOW_TOUCH := 3     # 触屏：三张（再多就伸到下面的按钮那儿去了）
const LOOT_RIGHT := 230.0      # 卡片那一列离屏幕右边缘多远（2026-11-20 用户嫌太靠右）
## 触屏：整列在右下角那簇战斗按钮的左边（touch_controls.gd 里最靠左的「诀」左缘在 -446、「罡」右缘在 -470）
const LOOT_RIGHT_TOUCH := 470.0
const LOOT_TOP_TOUCH := 270.0  # 触屏：卡片从这儿往下排（上面是空战目标面板，hud.gd 的 _tgt）
const LOOT_HOLD := 800         # 按着一张卡时重排最多等多少毫秒
## 储物袋面板的尺寸（1600×900 的界面单位）
## 2026-11-23 用户说手机上看不清：格子改成「大图标 + 一行名字」的方格（item_view.gd 的 tile），字号整体加大
const BAG_SLOT := Vector2(150, 122)    # 背包方格：6 列 2 行
const RING_SLOT := Vector2(118, 104)   # 储物戒：最多 4 格，排在背包格子下面
const GEAR_W := 150.0                  # 穿着的装备：中间一列 5 件（2026-12-10 起；原来 3 件法宝），高度凑到和左边一样
const DETAIL_W := 344.0                # 2026-12-08 右侧详情栏（大图标 + 名字 + 品阶 / 种类签 + 说明 + 价值 + 能做的事）
const PANEL_PAD := Vector2(24, 18)     # 面板离画面边缘至少留这么多（放不下就整块缩小）
## 2026-12-08 晚用户：「关卡内的探索时间那行顶部的 ui 提示可以去掉了，不需要，这样也不会遮挡其它有用的 ui」——
## 右上角信息牌（在哪 / 禁地倒计时 / 深度 / 本局修为 / 阵轮转 / 功法 / 天道压制）整块不显示；节点和 _info 的字照旧每帧算好，留给自检 / 以后要放回来
const SHOW_INFO := false
## 同晚用户：血条不放屏幕上，「做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」（scripts/vivid/target_tag.gd）——
## 顶上那条老 Boss / 精英血条 2026-12-17 连代码一起删了（Boss / 精英的顶条现在是 boss_kit/bk_hud.gd）；boss 属性留着给自检和调用方
const ACT_NAMES := {"use": "使用", "equip": "穿上", "ring": "收进储物戒", "drop": "丢弃", "unequip": "取下", "unring": "取回背包"}
const ACT_ICONS := {"use": "check", "equip": "shield", "ring": "lock", "drop": "close", "unequip": "up", "unring": "bag"}

var font: Font
var mgr: Node3D
var touch := false
## 2026-12-10 用户：关卡里左上角一律是小地图（电脑 / 手机一样），玩家牌在底部正中（hud.plate_bottom）；原来的 LEFT_MAP 开关和右上角布局删了
var boss: Node3D = null

var _root: Control
var _info: Label               # 信息牌的字（2026-12-08 起信息牌整块自己画：这个 Label 不显示，只留着同样的字备查）
var _bag_btn: Button
var _banner: Control           # 屏幕中上方的播报大字（hud_kit_raid_nodes.BandTitle）
var _toasts: VBoxContainer
var _prog_bg: Control          # 读条（slim_bar.gd）：撤离 / 搜点 / 开箱
var _prog_lab: Label           # 读条上面左边：在做什么（白字墨描边，没有底签）
var _prog_pct: Label           # 读条上面右边：百分比
var _panel: PanelContainer
var _pg: PkPage = null         # PF-182：面板画好存成一张图，没变化就只贴图（兼容渲染器才有）
var _dim: ColorRect            # 面板开着时压在后面的一层墨：把场景和别的界面压暗，点它 = 关闭
var _plate: Control            # 底部正中的玩家状态条（hud.gd 建的）
var _grid: GridContainer
var _gear_row: BoxContainer
var _ring_row: HBoxContainer
var _ring_lab: Label
var _detail: Label             # 详情栏里的说明那一段
var _det_icon: Control         # 详情栏左上的大图标（淡彩品阶斜片）
var _det_name: Label
var _det_tags: HBoxContainer
var _det_val: Label
var _det_item := {}
var _acts: BoxContainer
var _head_tab: Control
var _panel_title: Label
var _open_t := -1.0            # 储物袋打开的动画计时（-1 = 不在动）
var _cascade := false          # 打开后第一次排格子：格子依次冒出来
var _result: PanelContainer
var _rfx: CanvasLayer        # 2026-12-04 撤离成功的结算页（raid_result_fx.gd）
var _sig := ""
var _sel := {}                 # 选中的那件：{src: bag / gear / ring, i}
var _title_fx: Control         # 地名提示（vivid/area_toast.gd）：屏幕顶部正中，圆润富文本、没有底板
var _boss_fx: Control          # 遇到首领的立体大字（vivid/boss_title.gd）
var _title_wait := false       # 载入画面还盖着：地名先记着，揭开再放
var _title_low := false        # 地名起的时候顶上有播报 / 没空：播报走了就滑回顶上
var _toast_push := 0.0         # 提示条给地名让开多少
var _ban_under := 0.0          # 播报起的时候地名还亮着：这一条排到地名下面（整条放完前不变，免得半路往上跳）
var _info_bg: Control          # 右上角信息牌（hud_kit_raid_nodes.InfoCard）
var minimap: Control
var _scan_btn: Control
var _loot_wrap: VBoxContainer   # 拾取卡片那一列（滚动容器 + 底下一行提示）
var _loot_scroll: ScrollContainer
var _loot_box: VBoxContainer    # 卡片本身
var _loot_hint: Label
var _loot_ms := -LOOT_HOLD     # 按下一张卡的时刻
var _loot_seen := {}            # 正列着的拾取卡（重排时不再滑进来一遍）
var _t_total := 0.0             # 这一局禁地一共多长（信息牌分段条按它分 10 格）


## 亮面板（储物袋 / 身死结算）上的字：墨色、不描边。fj_world.result_lines 也借它往结算页里加行
func _mk_ink(text: String, size: int, col := VStyle.TEXT_INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 一枚签（Label 套斜切样式盒）：bg 底色、fg 字色；dark = 局内深色片（细白边 + 左色条 bg）
func _tag_label(text: String, size: int, bg: Color, fg := VK.WHITE, dark := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", VK.title())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", fg)
	l.add_theme_stylebox_override("normal", _tag_sb(bg, dark))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 细条上面的一行字：白字墨描边、没有底签（2026-12-17 同 Boss 条 / 底部状态条）
func _bar_label(f: Font, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", VK.WHITE)
	l.add_theme_color_override("font_outline_color", VK.INK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	return l


## 签的样式盒（VK.sbox 按参数缓存，同色的签共用一个）
static func _tag_sb(bg: Color, dark := false) -> StyleBox:
	if dark:
		return VK.sbox({"fill": VK.GLASS, "skew": HK.K, "line": Color(1, 1, 1, 0.2), "line_w": 1.5, "stripe": bg, "stripe_w": 6.0,
				"margin_h": 18.0, "margin_v": 4.0, "shadow": Color(0, 0, 0, 0.3), "shadow_off": Vector2(4, 5)})
	return VK.sbox({"fill": bg, "skew": VK.SKEW, "margin_h": 16.0, "margin_v": 3.0, "shadow": Color(0, 0, 0, 0.35), "shadow_off": Vector2(3, 4)})


func _ready() -> void:
	layer = 12
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	# 2026-12-08「晴空漫画」：局内字一律粗黑体（VK.body：桌面微软雅黑粗、网页 / 手机随包 Noto Sans 加粗），标题 / 数字另套得意黑；
	# 原来这里是楷体（font），小地图还是自己拿 font
	th.default_font = VK.body()
	th.default_font_size = 18
	_root.theme = th
	add_child(_root)

	# 右上角（位置每帧按画面宽度摆，见 _process）：背包圆按钮贴角，左边小地图，再左边一张小纸条（所在区域 / 禁地倒计时，墨字）。
	# 玩家状态条（hud.gd 建的）：把 mgr 交给它，修为等级 / 进度就按局内的算
	_plate = get_tree().get_first_node_in_group("player_plate") as Control
	if _plate != null:
		_plate.set("raid", mgr)
	minimap = Minimap.new()
	minimap.set("touch", touch)
	minimap.mgr = mgr
	minimap.font = font
	_root.add_child(minimap)
	# 信息牌：深色斜卡（在哪 · 妖兽几期 · 深度 / 禁地倒计时 + 分段条 / 本局修为），整块自己画，字变了才重画
	_info_bg = HKN.InfoCard.new()
	_info_bg.set("touch", touch)
	_info_bg.visible = SHOW_INFO
	_root.add_child(_info_bg)
	_info = _mk_ink("", 20)
	_info.visible = false
	_root.add_child(_info)
	# 背包圆钮：深色圆片 + 白圈 + 程序化背包图标（界面功能图标走 vk_icons），底边压一枚「3/12」小签
	_bag_btn = UiStyle.round_icon_button("bag")
	_bag_btn.pressed.connect(toggle_bag)
	_root.add_child(_bag_btn)
	# 神识一扫：2026-12-28 从小地图上拆出来的单独一颗（小地图现在点开世界地图）
	_scan_btn = ScanButton.new(SIDE_BTN)
	_scan_btn.set("mgr", mgr)
	_root.add_child(_scan_btn)
	# 触屏：手指按在这几块上时，触屏操作层（touch_controls.gd）不把它当成转镜头
	for c: Control in [_bag_btn, minimap]:
		c.add_to_group("touch_ui")
	_build_loot()
	# 2026-12-02 法诀在大世界里也能开（用户：「法诀的入口，在大世界内也需要打开，让玩家动态的配置技能以应对不同的战斗方式」）：
	# 背包下面一颗小一号的圆钮 + 键盘 U；按等级开放（Unl「fajue」）没开放就不露。12-08 起和背包钮同一身（深色圆片 + vk_icons 的法诀图标）
	if ResourceLoader.exists(FJ_PAGE):
		_fj_btn = UiStyle.round_icon_button("fajue", SIDE_BTN)
		_fj_btn.pressed.connect(open_fajue)
		_fj_btn.add_to_group("touch_ui")
		_fj_btn.visible = false
		_root.add_child(_fj_btn)
	_key_action("fajue_page", KEY_U)

	# 屏幕顶部正中的播报（击败 / 禁制……；首领现身 2026-12-17 起走 boss_card）：墨色斜带擦进来、大字一个个砸下来
	# 2026-12-08 用户：「boss出现的toast没有放在顶部的位置」——原来在画面三分之一高处，和进区域的题名挤在一起；
	# 现在贴屏幕顶部，夹在左上玩家牌和右上小地图之间（每帧 _place_banner 给位置），顶部「获得」提示让到它下面
	_banner = HKN.BandTitle.new()
	_banner.set("x_frac", 0.5)
	_banner.set("y_frac", 0.1)
	_banner.set("fs_base", 56.0)
	_banner.set("hold", 2.2)
	_root.add_child(_banner)

	_toasts = VBoxContainer.new()
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN if touch else BoxContainer.ALIGNMENT_END     # 触屏：接在右上角提示队列下面往下排
	_root.add_child(_toasts)

	# 2026-12-09 右上角提示队列（击败 / 获得）：富文本 + 图标、没有底图，一条条往上走掉（notify_feed.gd）
	_note = NoteFeed.new()
	_note.touch = touch
	_note.cap = NOTE_CAP_TOUCH if touch else NOTE_CAP
	_root.add_child(_note)

	# 读条（撤离 / 搜点 / 开箱）：上面一行字写在做什么，下面一根圆润描边细条（2026-12-17 同底部状态条），百分比压条正中
	var pb: Control = SlimBar.new()
	pb.set("tips", false)
	pb.size = Vector2(400, 10)
	pb.visible = false
	_root.add_child(pb)
	_prog_bg = pb
	_prog_lab = _bar_label(SlimBar.name_font(), 22 if touch else 20)
	_root.add_child(_prog_lab)
	_prog_pct = _bar_label(SlimBar.num_font(), 18 if touch else 16)
	_root.add_child(_prog_pct)

	_build_panel()
	_title_fx = AreaToast.new()
	_root.add_child(_title_fx)
	# 遇到巢穴首领 / 野外精英：和大 Boss 登场同一种立体大字，小一档、停得短（这时人已经在打了）
	_boss_fx = BossTitle.new()
	_boss_fx.set("size_k", 0.66 if touch else 0.76)
	_boss_fx.set("hold", 1.2)
	_root.add_child(_boss_fx)
	_boss_fx.call("prepare", "王")      # 载入画面底下先把字体读进来、着色器编好


## 地名提示（进关卡 / 走到新地方）：屏幕顶部正中一行地名 + 一行小字，弹进来、停两秒多、往上飘散（vivid/area_toast.gd）。
## text / sub 都能带 [color=#rrggbb]…[/color]；col = 分隔点「·」的颜色。顶上正有播报大字 / Boss 血条时排到它们下面
func title(text: String, sub: String, col: Color) -> void:
	if _covered():
		_title_fx.call("prime", text, sub, col)
		_title_wait = true
		return
	_title_wait = false
	var top := -1.0
	_title_low = bool(_banner.call("busy"))
	if _title_low:
		top = float(_banner.call("bottom")) + 12.0
	for n: Node in get_tree().get_nodes_in_group("boss_top_bar"):
		var by := float(n.call("bar_bottom"))
		if by > 0.0:
			top = maxf(top, by + 14.0)
	_title_fx.call("show_place", text, sub, col, top)


## 载入 / 转场画面还盖着（main 的 _switching：揭完才放下来）
func _covered() -> bool:
	var lv: Variant = mgr.get("level") if mgr != null else null
	if not (lv is Node) or (lv as Node).get_parent() == null:
		return false
	return (lv as Node).get_parent().get("_switching") == true


## 每帧：补放载入时记下的地名；播报走了就把地名滑回顶上；长提示条（右边那一列）够到地名时让到它下面，地名走了再滑回去。
## ty = 提示条原来的上沿，返回让过以后的
func _tick_title(dt: float, vs: Vector2, ty: float) -> float:
	var on := bool(_title_fx.call("busy"))
	if _title_wait and (on or not _covered()):      # on：太空跃迁落地时已经自己重放了
		_title_wait = false
		if not on:
			_title_fx.call("replay")
			on = true
	if _title_low and not bool(_banner.call("busy")):
		_title_low = false
		_title_fx.call("slide_to", -1.0)
	var want := 0.0
	if on:
		var w := 0.0
		for c: Node in _toasts.get_children():
			w = maxf(w, (c as Control).size.x)
		if w > 0.0 and _toasts.position.x + _toasts.size.x - w < vs.x * 0.5 + float(_title_fx.call("half_w")) + 16.0:
			want = maxf(float(_title_fx.call("bottom")) + 12.0 - ty, 0.0)
	_toast_push = want if want > _toast_push else move_toward(_toast_push, want, 420.0 * dt)
	return ty + _toast_push


## 储物袋 / 结算里的按钮：vk_button.gd（斜切立体色块，按下去卡面下沉）；primary = 粉色主按钮，否则白底墨边
func _small_btn(text: String, w := 150.0, primary := false, icon := "") -> Button:
	var b: Button = VKButton.make(text, w, 62.0, "pink" if primary else "white", 24)
	if icon != "":
		b.set("icon_name", icon)
	return b


## 储物袋面板（按手机横屏排的：宽而矮，不盖住上面的玩家牌 / 小地图）。2026-12-08 起是「亮」的一页（STYLE.md 的背包参考）：
##   场景压暗一层（点暗处 = 关）+ 白卡片面板（左蓝粉双色条、右上切角、硬投影），打开时弹出来、格子依次冒出来
##   题头：黑底斜角题签「储物袋」（打开时黄绿色块擦过）+ 英文小字 + 格数 / 信用点 + 「整理」「关闭」（关闭在右上角，拇指够得着）
##   中间：左边背包方格（6 列 2 行，淡彩品阶卡：大图标 + 名字）和它下面一排储物戒；中间一列佩戴的法宝（3 件，和左边等高）；
##         右边详情栏：大图标 + 名字 + 品阶 / 种类签 + 说明 + 价值 + 能做的事（竖排的大按钮，拇指在右边够得着）
## 按钮高 62、格子一百多像素；整块的大小和位置见 _place_panel
func _build_panel() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(VK.INK, 0.5)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and _panel.visible:
			toggle_bag())
	_root.add_child(_dim)
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", VStyle.scroll(18.0))
	_root.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	# 黑底斜角题签（「▌背包 //」：蓝竖条 + 粉 / 黄绿两道斜块）
	_head_tab = Control.new()
	_head_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head_tab.custom_minimum_size = Vector2(VK.text_w(VK.title(), "背包", 32) + 46.0 + 54.0 * VK.SKEW + 54.0 * 0.62, 54.0)
	_head_tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head_tab.draw.connect(func() -> void: VK.head_tab(_head_tab, Vector2.ZERO, "背包", 32, 54.0))
	head.add_child(_head_tab)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(gap)
	_panel_title = _mk_ink("", 24, VK.SOFT)
	_panel_title.add_theme_font_override("font", VK.title())
	_panel_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_panel_title)
	var sort := _small_btn("整理", 140.0, false, "list")
	sort.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort.pressed.connect(func() -> void:
		mgr.sort_bag()
		_sel = {})
	head.add_child(sort)
	var close: Button = VKButton.make("关闭", 140.0, 62.0, "ink", 24)
	close.set("icon_name", "close")
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(toggle_bag)
	head.add_child(close)
	# 中间：左（背包 + 储物戒）· 中（法宝）· 右（详情）
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	v.add_child(body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_grid.custom_minimum_size = Vector2(BAG_SLOT.x * 6.0 + 50.0, BAG_SLOT.y * 2.0 + 10.0)     # 格子少的时候面板也不缩
	left.add_child(_grid)
	var ring_line := HBoxContainer.new()
	ring_line.add_theme_constant_override("separation", 10)
	left.add_child(ring_line)
	_ring_lab = _tag_label("储物戒", 21, VK.INK)
	_ring_lab.custom_minimum_size = Vector2(150, 0)
	_ring_lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ring_line.add_child(_ring_lab)
	_ring_row = HBoxContainer.new()
	_ring_row.add_theme_constant_override("separation", 10)
	ring_line.add_child(_ring_row)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	body.add_child(mid)
	var gl := _tag_label("穿着的装备", 20, VK.BLUE)
	gl.custom_minimum_size = Vector2(GEAR_W, 0)
	mid.add_child(gl)
	_gear_row = VBoxContainer.new()
	_gear_row.add_theme_constant_override("separation", 6)
	mid.add_child(_gear_row)
	body.add_child(_build_detail())
	_pg = PkPage.wrap(_panel, 10.0) as PkPage


## 右侧详情栏：淡灰蓝底的切角卡（和白面板分开一层）
func _build_detail() -> Control:
	var box := PanelContainer.new()
	# 高度先占够「图标 + 三行说明 + 值 + 两排按钮」：选中 / 没选中时面板一样高，不跳
	box.custom_minimum_size = Vector2(DETAIL_W, 420)
	box.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.BG, "cut": 20.0, "line": Color(VK.INK, 0.1), "line_w": 2.0, "margin": 16.0}))
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	box.add_child(dv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	dv.add_child(top)
	_det_icon = Control.new()
	_det_icon.custom_minimum_size = Vector2(96, 96)
	_det_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_det_icon.draw.connect(_draw_det_icon)
	top.add_child(_det_icon)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	_det_name = _mk_ink("", 28)
	_det_name.add_theme_font_override("font", VK.title())
	_det_name.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_det_name.max_lines_visible = 2
	_det_name.custom_minimum_size = Vector2(DETAIL_W - 32.0 - 96.0 - 14.0, 0)
	tv.add_child(_det_name)
	_det_tags = HBoxContainer.new()
	_det_tags.add_theme_constant_override("separation", 6)
	tv.add_child(_det_tags)
	_detail = _mk_ink("点一件看看能做什么", 21, VK.SOFT)
	_detail.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_detail.max_lines_visible = 3
	_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_detail.custom_minimum_size = Vector2(DETAIL_W - 32.0, 84)
	dv.add_child(_detail)
	_det_val = _mk_ink("", 24, VK.BLUE)
	_det_val.add_theme_font_override("font", VK.title())
	dv.add_child(_det_val)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(fill)
	_acts = VBoxContainer.new()
	_acts.add_theme_constant_override("separation", 10)
	dv.add_child(_acts)
	return box


## 详情栏的大图标：淡彩品阶斜片（硬投影 + 墨边 + 底边品阶色）+ 图标；没选中时是一枚淡灰的背包图标
func _draw_det_icon() -> void:
	var c := _det_icon
	var r := Rect2(Vector2(4.0, 4.0), c.size - Vector2(12.0, 12.0))
	var pts := VK.cut(r, 0.0, 16.0, 0.0, 0.0)
	if _det_item.is_empty():
		VK.fill(c, pts, Color(VK.INK, 0.05))
		VK.outline(c, pts, Color(VK.INK, 0.15), 2.0)
		var s := r.size.x * 0.56
		VKIcons.draw(c, "bag", Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), Color(VK.INK, 0.18), Color(VK.INK, 0.12))
		return
	var qc := VK.q_col(int(_det_item.get("tier", 0)))
	VK.fill(c, VK.shift(pts, Vector2(5.0, 6.0)), VK.INK)
	VK.fill_vgrad(c, pts, qc.lerp(Color.WHITE, 0.55), Color.WHITE)
	c.draw_rect(Rect2(r.position.x, r.end.y - 7.0, r.size.x, 7.0), qc)
	VK.outline(c, pts, VK.INK, 2.5)
	var ic: Texture2D = UiStyle.icon(Items.icon_name(_det_item))
	if ic == null:
		ic = UiStyle.icon(str(_det_item.get("kind", "")))
	if ic != null:
		var s2 := r.size.x * 0.78
		c.draw_texture_rect(ic, Rect2(r.get_center() - Vector2(s2, s2) * 0.5 - Vector2(0.0, 3.0), Vector2(s2, s2)), false)


## 面板居中；画面放不下（四周各留 PANEL_PAD）就整块缩小，不放大。刚打开的 0.3 秒从 0.92 倍弹到原样、淡进来
func _place_panel(vs: Vector2) -> void:
	var ps := _panel.get_combined_minimum_size()
	_panel.size = ps
	var k := minf(1.0, minf((vs.x - PANEL_PAD.x * 2.0) / ps.x, (vs.y - PANEL_PAD.y * 2.0) / ps.y))
	var a := 1.0
	var kk := k
	var dy := 0.0
	if _open_t >= 0.0:
		var e := clampf(_open_t / 0.3, 0.0, 1.0)
		kk = k * lerpf(0.92, 1.0, HK.out_back(e, 2.4))
		dy = 26.0 * (1.0 - HK.out_cubic(e))
		a = clampf(_open_t / 0.12, 0.0, 1.0)
	var at := ((vs - ps * kk) * 0.5 + Vector2(0.0, dy)).round()
	if _pg != null and _pg.lite:
		# 弱显卡：面板直接摆在最后的位置，弹出来那一下只动贴图
		var rest := ((vs - ps * k) * 0.5).round()
		_panel.scale = Vector2(k, k)
		_panel.position = rest
		_pg.move = Transform2D(0.0, Vector2(kk, kk) / k, 0.0, at - rest * (kk / k))
		_pg.fade = a
	else:
		_panel.scale = Vector2(kk, kk)
		_panel.position = at
		_panel.modulate.a = a
	_dim.modulate.a = clampf(_open_t / 0.18, 0.0, 1.0) if _open_t >= 0.0 else 1.0


func bag_open() -> bool:
	return _panel.visible


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("bag"):
		toggle_bag()
	elif e.is_action_pressed("pickup"):
		mgr.pick_nearest()
	elif e.is_action_pressed("fajue_page"):
		open_fajue()


# ---------- 2026-12-02 局内开法诀页 ----------
const FJ_PAGE := "res://scripts/fajue/fj_page.gd"
const SIDE_BTN := 66.0           # 背包钮下面那几颗小一号的（神识、法诀）：三颗竖着排，正好和小地图一样高
var _fj_btn: Button = null
var _fj_open: Control = null


var _unl: GDScript = null      # 每帧要问，脚本拿着，不再每次查资源


func _fj_ok() -> bool:
	if _unl == null and ResourceLoader.exists("res://scripts/unlocks.gd"):
		_unl = load("res://scripts/unlocks.gd") as GDScript
	if _unl != null and not bool(_unl.call("has", "fajue")):
		return false
	var pl: Variant = mgr.get("player")
	return bool(mgr.get("running")) and pl != null and is_instance_valid(pl) and not bool((pl as Node).get("dead")) and (pl as Node).get("fajue") != null


## 开法诀页：单人局暂停（同主城）；联机时世界照走，不暂停（顶上说一声）。页挂在一层单独的界面层上，关了就删
func open_fajue() -> void:
	if _fj_open != null and is_instance_valid(_fj_open):
		return
	if not _fj_ok() or get_tree().paused or not ResourceLoader.exists(FJ_PAGE):
		return
	if _panel.visible:
		toggle_bag()
	var net := bool(mgr.call("net_on")) if mgr.has_method("net_on") else false
	var host := CanvasLayer.new()
	host.layer = 60
	host.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene.add_child(host)
	_fj_open = (load(FJ_PAGE) as GDScript).call("open", host, {"no_pause": net, "hide": [self]}) as Control
	if _fj_open == null:
		host.queue_free()
		return
	_fj_open.connect("closed", func() -> void:
		host.queue_free()
		_fj_open = null)
	if net:
		_fj_open.call("_say", "联机中：世界不会暂停，小心身边")


static func _key_action(act: String, key: Key) -> void:
	if not InputMap.has_action(act):
		InputMap.add_action(act)
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(act, ev)


## 拾取卡那一列的架子（联机的 net_v2/raid_bag.gd 也用）
func _build_loot() -> void:
	_loot_wrap = VBoxContainer.new()
	_loot_wrap.add_theme_constant_override("separation", 4)
	_loot_wrap.visible = false
	_loot_wrap.add_to_group("touch_ui")
	_root.add_child(_loot_wrap)
	_loot_scroll = ScrollContainer.new()
	_loot_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_loot_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER    # 不画滚动条（底下有「上下滑动」的字）
	_loot_scroll.scroll_deadzone = 8
	_loot_wrap.add_child(_loot_scroll)
	_loot_box = VBoxContainer.new()
	_loot_box.add_theme_constant_override("separation", 6)
	_loot_scroll.add_child(_loot_box)
	_loot_hint = _tag_label("", 16, VK.LIME, VK.WHITE, true)
	_loot_hint.add_theme_stylebox_override("normal", VK.sbox({"fill": VK.GLASS, "skew": HK.K, "margin_h": 16.0, "margin_v": 3.0}))      # 和拾取卡同一身：素的黑胶囊
	_loot_hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var hint_box := MarginContainer.new()      # 电脑左边有一条键位圆点的位置：提示对着胶囊居中，不对着整列
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.add_theme_constant_override("margin_left", 0 if touch else int(ItemView.LootCard.KEY_W))
	hint_box.add_child(_loot_hint)
	_loot_wrap.add_child(hint_box)
	_key_action("pickup", KEY_T)


## 屏幕右侧偏里（触屏：右下角那簇战斗按钮的左边，不压按钮）
func _place_loot(vs: Vector2) -> void:
	_loot_wrap.reset_size()
	if touch:
		_loot_wrap.position = Vector2(roundf(vs.x - LOOT_RIGHT_TOUCH - _loot_wrap.size.x), LOOT_TOP_TOUCH)
	else:
		_loot_wrap.position = Vector2(roundf(vs.x - LOOT_RIGHT - _loot_wrap.size.x), roundf(vs.y * 0.31))      # 四张 + 提示要停在右下「兵器」那行上面


## 附近的掉落物 → 屏幕右侧（离右边缘留出两百来像素）一列窄卡片，同样的并成一张写 ×N（12-29），点一下整叠拾取。
## 箱子里的东西也拆成一张张卡片（每件单拿；联机共享的箱子点哪张都是整箱向房主申请）。
## 卡片放在一个滚动容器里，最多露出 LOOT_SHOW 张，多的上下滑动看；超过时底下写「共 N 种 · 上下滑动」。
func _card_size() -> Vector2:
	# 2026-12-29 黑胶囊（item_view.gd 的 LootCard）：四周各含 4 像素暗边；电脑左边另有 38 给键位圆点。
	# 触屏别再加高：三张 + 底下的「上下滑动」签要落在战斗按钮的上沿之上（LOOT_TOP_TOUCH 上面是空战目标面板，没法往上挪）；
	# 也别收窄，2026-11-23 用户在手机上嫌过小
	return Vector2(252, 80) if touch else Vector2(276, 70)


func _loot_show() -> int:
	return LOOT_SHOW_TOUCH if touch else LOOT_SHOW


## 手指正按着一张卡：这会儿重排会把按着的那张换掉，走着点就点空了，松手再排。松开丢了的话最多等 LOOT_HOLD 毫秒
func _loot_held() -> bool:
	return Time.get_ticks_msec() - _loot_ms < LOOT_HOLD


func _rebuild_loot() -> void:
	for c in _loot_box.get_children():
		_loot_box.remove_child(c)      # 立刻拿掉（只 queue_free 的话这一帧量出来的高度还是旧的）
		c.queue_free()
	var size := _card_size()
	var es: Array = mgr.loot_stacks()
	var fresh := 0
	var seen := {}
	for i in es.size():
		var e: Dictionary = es[i]
		# 头一回露面的卡从右边滑进来（一张张错开 0.05 秒）；已经在列表里的（捡走一件重排、又多了一件同样的）直接在位
		var key := str(e["key"])
		seen[key] = true
		var delay := -1.0
		if not _loot_seen.has(key):
			delay = 0.05 * float(fresh)
			fresh += 1
		var card := ItemView.card(e["item"], size, "T" if i == 0 and not touch else "", delay, not touch, int(e["n"]), int(e["worth"]))
		card.mouse_filter = Control.MOUSE_FILTER_PASS      # 按在卡片上拖也能滚动（滚动容器要收到拖动）
		card.button_down.connect(func() -> void: _loot_ms = Time.get_ticks_msec())
		card.button_up.connect(func() -> void: _loot_ms = -LOOT_HOLD)
		card.pressed.connect(Callable(mgr, "pick_stack").bind(e["parts"]))
		_loot_box.add_child(card)
	_loot_seen = seen
	var n := es.size()
	var gap := float(_loot_box.get_theme_constant("separation"))
	_loot_scroll.custom_minimum_size = Vector2(size.x, float(mini(n, _loot_show())) * (size.y + gap) - gap)
	_loot_hint.visible = n > _loot_show()
	_loot_hint.text = "共 %d 种 · 上下滑动" % n


func toggle_bag() -> void:
	_panel.visible = not _panel.visible
	_sig = ""
	_sel = {}
	if _panel.visible:
		# 打开：面板弹出来、格子依次冒出来、题签黄绿色块擦过
		_open_t = 0.0
		# 弱显卡：这两样每动一下都要把整页重画一遍，只留整块弹出来
		_cascade = _pg == null or not _pg.lite
		if _cascade:
			VKFx.wipe(_head_tab, VK.LIME, 0.08, 0.4)
	else:
		_open_t = -1.0
	if not touch:
		if _panel.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif mgr.cam.capture_mouse:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _select(src: String, i: int) -> void:
	if not _sel.is_empty() and str(_sel["src"]) == src and int(_sel["i"]) == i:
		_sel = {}
	else:
		_sel = {"src": src, "i": i}
	_sig = ""


func _act(act: String) -> void:
	if _sel.is_empty():
		return
	var i := int(_sel["i"])
	match act:
		"unequip":
			mgr.unequip(i)
		"unring":
			mgr.from_ring(i)
		_:
			mgr.use_item(i, act)
	_sel = {}
	_sig = ""


func _is_sel(src: String, i: int) -> bool:
	return not _sel.is_empty() and str(_sel["src"]) == src and int(_sel["i"]) == i


func _rebuild_grid() -> void:
	# 旧的立刻拿掉（只 queue_free 的话这一帧新旧并排，面板会先撑大一下再缩回来）
	for box: Node in [_grid, _gear_row, _ring_row, _acts, _det_tags]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var tiles: Array = []
	var bag: Array = mgr.bag
	for i in bag.size():
		var b := ItemView.tile(bag[i], BAG_SLOT, _is_sel("bag", i), "2格" if Items.size_of(bag[i]) > 1 else "")
		b.pressed.connect(_select.bind("bag", i))
		_grid.add_child(b)
		tiles.append(b)
	var free: int = Data.BAG_SIZE - int(mgr.bag_used())
	for i in maxi(free, 0):
		var e := ItemView.tile({}, BAG_SLOT)
		_grid.add_child(e)
		tiles.append(e)
	var gear: Array = mgr.gear
	# 中间一列装备：五件的总高度 = 左边（背包格子 + 储物戒那一排）减掉「穿着的装备」那枚签；格子矮，只画图标 + 品质签（名字在右边详情里）
	var gear_h := floorf((BAG_SLOT.y * 2.0 + 10.0 + 10.0 + RING_SLOT.y - 36.0 - 8.0 - 6.0 * float(Profile.GEAR_SLOTS - 1)) / float(Profile.GEAR_SLOTS))
	for i in Profile.GEAR_SLOTS:
		var it: Dictionary = gear[i] if i < gear.size() else {}
		var b := ItemView.tile(it, Vector2(GEAR_W, gear_h), _is_sel("gear", i), "", "", "空")
		b.set("show_name", false)
		if not it.is_empty():
			b.pressed.connect(_select.bind("gear", i))
		_gear_row.add_child(b)
		tiles.append(b)
	var ring: Array = mgr.ring
	var cap := Profile.ring_cap()
	_ring_lab.text = "储物戒 %d/%d" % [Items.slots_used(ring), cap]
	for i in ring.size():
		var b := ItemView.tile(ring[i], RING_SLOT, _is_sel("ring", i), "2格" if Items.size_of(ring[i]) > 1 else "")
		b.pressed.connect(_select.bind("ring", i))
		_ring_row.add_child(b)
		tiles.append(b)
	for i in maxi(cap - Items.slots_used(ring), 0):
		var e2 := ItemView.tile({}, RING_SLOT, false, "", "", "空")
		_ring_row.add_child(e2)
		tiles.append(e2)
	if _cascade:
		# 刚打开：格子一格格冒出来（暂停时照走）
		_cascade = false
		VKFx.cascade(tiles, 0.018, 0.06)
	# 右侧详情栏
	var it_sel: Dictionary = {}
	var acts: Array = []
	var where_tag := ""
	if not _sel.is_empty():
		var src := str(_sel["src"])
		var i := int(_sel["i"])
		var list: Array = bag if src == "bag" else (gear if src == "gear" else ring)
		if i < list.size():
			it_sel = list[i]
			if src == "bag":
				acts = mgr.bag_actions(i)
			elif src == "gear":
				acts = ["unequip"]
				where_tag = "穿着"
			else:
				acts = ["unring"]
				where_tag = "储物戒"
		else:
			_sel = {}
	var was: Dictionary = _det_item
	_det_item = it_sel
	_det_icon.queue_redraw()
	if it_sel.is_empty():
		_det_name.text = "未选中"
		_det_name.add_theme_color_override("font_color", Color(VK.INK, 0.3))
		_detail.text = "点一件看看能做什么。没鉴定的装备，倒下会丢。"
		_detail.add_theme_color_override("font_color", VK.SOFT)
		_det_val.text = ""
	else:
		_det_name.text = str(it_sel.get("name", ""))
		_det_name.add_theme_color_override("font_color", VK.INK)
		var tw := Items.tier_word(it_sel)
		if tw != "":
			_det_tags.add_child(_tag_label(tw, 18, VK.q_col(int(it_sel.get("tier", 0)))))
		var kn := str(Items.KIND_NAMES.get(str(it_sel.get("kind", "")), ""))
		if kn != "":
			_det_tags.add_child(_tag_label(kn, 18, VK.INK))
		if where_tag != "":
			_det_tags.add_child(_tag_label(where_tag, 18, VK.BLUE))
		_detail.text = Items.desc(it_sel)
		_detail.add_theme_color_override("font_color", VK.SOFT)
		_det_val.text = "值 %s 信用点" % Prog.short_num(float(it_sel.get("value", 0)))
		if was.is_empty() or str(was.get("name", "")) != str(it_sel.get("name", "")):
			VKFx.pop(_det_icon, 1.14)
	# 能做的事：主操作（使用 / 佩戴）一整条粉色大按钮，其余两颗并排（白底）；只有一件事（取下 / 取回）就一整条蓝色
	var bw := DETAIL_W - 32.0
	var rest: Array = []
	for a: String in acts:
		var label: String = ACT_NAMES.get(a, a)
		if a == "use" or a == "equip":
			var pb := _small_btn(label, bw, true, str(ACT_ICONS.get(a, "")))
			pb.set("shine", true)
			pb.pressed.connect(_act.bind(a))
			_acts.add_child(pb)
		else:
			rest.append(a)
	if rest.size() == 1 and acts.size() == 1:
		var a1: String = rest[0]
		var ob: Button = VKButton.make(str(ACT_NAMES.get(a1, a1)), bw, 62.0, "blue", 24)
		ob.set("icon_name", str(ACT_ICONS.get(a1, "")))
		ob.pressed.connect(_act.bind(a1))
		_acts.add_child(ob)
	elif not rest.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_acts.add_child(row)
		var w2 := floorf((bw - 10.0 * float(rest.size() - 1)) / float(rest.size()))
		for a2: String in rest:
			var sb: Button = VKButton.make(str(ACT_NAMES.get(a2, a2)), w2, 62.0, "white", 21)
			sb.pressed.connect(_act.bind(a2))
			row.add_child(sb)
	if _pg != null:
		if _pg.lite:
			# 高品阶格子的扫光每帧都要求重画，开着的话整页永远静不下来；停在没有光的那一段
			for b: Control in tiles:
				if b.is_processing():
					b.set_process(false)
					b.set("_t", 1.0)
		_pg.watch()
		_pg.mark()


## 背包 / 法宝 / 储物戒 / 选中 有变化才重建
func _signature() -> String:
	var parts: Array = [str(_sel), str(_my_realm())]      # 境界变了（局内突破）也重建
	for list: Array in [mgr.bag, mgr.gear, mgr.ring]:
		var names: Array = []
		for it: Dictionary in list:
			names.append(str(it["name"]))
		parts.append(",".join(names))
	return "|".join(parts)


## 遇到首领：nm 名字（屏幕正中的立体大字）、sub 一行小字、col 本色（染字的侧面）
func boss_card(nm: String, sub: String, col: Color) -> void:
	_boss_fx.call("show_realm", nm, col, sub)


## 屏幕顶部的大字播报（击败 / 禁制……）：墨色斜带擦进来、大字一个个砸下来（实色硬投影 = col）、下面一枚副标题签
func banner(text: String, sub: String, col: Color) -> void:
	_ban_under = maxf(float(_title_fx.call("bottom")), 0.0)
	_banner.call("play", text, col, sub, "")


## 一条提示：深色斜条 + 左边一道 col 色条 + 白字，从侧面滑进来（桌面在右边、触屏在左边玩家牌下面），3 秒后滑走
func toast(text: String, col: Color) -> void:
	_push_strip(text, col, null)
	SfxLib.play("ui_toast", -13.0)


func _push_strip(text: String, col: Color, tex: Texture2D) -> void:
	var st: Control = HKN.Strip.new()
	st.call("setup", text, col, 21 if touch else 19, false, tex, 3.0)      # 2026-12-09 手机也放右边、从右边滑进来
	_toasts.add_child(st)
	if _toasts.get_child_count() > 5:
		_toasts.get_child(0).queue_free()


## 2026-11-26 上古传承：带图标的一行提示（传承熟练升级：raid_manager._inh_lv_watch）。图标照拾取卡片那样取（Items.icon_name → UiStyle.icon）
## icon = 图（Texture2D）或物品（Dictionary：照拾取卡片取图）
func toast_icon(text: String, col: Color, icon: Variant) -> void:
	var tex: Texture2D = icon as Texture2D if icon is Texture2D else (UiStyle.icon(Items.icon_name(icon)) if icon is Dictionary else null)
	_push_strip(text, col, tex)


# ---------- 右上角提示队列：击败 / 获得（2026-12-09） ----------
## 用户：「击败敌人，跟资源获取的提示，改为右上角显示，用富文本+icon的形式显示，不要底图，排成对列，显示完依次向上移动消失」。
## 原来顶部正中的「获得」深色卡（loot_feed_row.gd）和侧面那条「击败 X」深色条都改进这一列（notify_feed.gd）。
## 同一种东西亮着时再拿到：并成一条、×N 跳一下。
const NoteFeed := preload("res://scripts/vivid/notify_feed.gd")
const NOTE_CAP := 6
const NOTE_CAP_TOUCH := 4
const NOTE_RIGHT_TOUCH := 244.0      # 手机：提示队列 / 提示条的右沿离屏幕右边多远（让开 touch_controls 的「阵」-230 和「飞」-126）
var _note: Control
var n_feed := 0                # 自检用：「获得」一共起过几条（合并的不算）


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


## 「获得」：图标 + 「获得 名字 ×N」（名字品阶色、数字黄）
func feed(it: Dictionary, n := 1) -> void:
	if _note == null:
		return
	var nm := str(it.get("name", ""))
	var tier := clampi(int(it.get("tier", 0)), 0, 4)
	var kind := str(it.get("kind", ""))
	var col: Color = InhDefs.tier_col(tier) if kind == InhDefs.KIND_COPY else VK.q_col(tier).lightened(0.3)      # 压在街景上，提亮一档才读得清
	var ncol := _hex(VK.WHITE if tier < 1 else col)
	var head := "[color=%s]获得[/color] " % _hex(VK.LIME)
	var key := "%s|%d" % [nm, tier]
	var mk := func(k: int) -> String:
		return head + "[b][color=%s]%s[/color][/b] [color=%s][b]×%d[/b][/color]" % [ncol, nm, _hex(VK.YELLOW), k]
	var c0 := int(_note.get("n_pushed"))
	_note.call("push", key, mk, n, UiStyle.icon(Items.icon_name(it)))
	n_feed += int(_note.get("n_pushed")) - c0


## 「击败」：骷髅图标 + 「击败 名字 ×N」。kind 0 普通 / 1 精英 / 2 首领 / 3 修士（真人或 AI 道友）
func kill_note(nm: String, kind := 0, extra := "") -> void:
	if _note != null:
		_note.call("kill", nm, kind, extra)      # 写法在 notify_feed.kill（斗法场共用）


## 其它跟击败 / 掉落有关的一行（「X 掉落在地」「散落 N 件」）：图标 + 一段已经上好色的 bbcode
func note(bb: String, icon: Variant = "chest", col := VK.YELLOW) -> void:
	if _note == null:
		return
	_note.call("push", "", func(_k: int) -> String: return bb, 1, icon, [col, VK.INK])


## 左上角那块占到哪：[右沿 x, 下沿 y] = 小地图 + 右边那列背包 / 法诀按钮（2026-12-10 起电脑 / 手机一样，玩家牌在底部正中）
func _tl_block() -> Vector2:
	var side := _bag_btn.position + Vector2(0.0, UiStyle.CORNER_BTN + 2.0 * (SIDE_BTN + 4.0))
	return Vector2(_bag_btn.position.x + UiStyle.CORNER_BTN, maxf(minimap.position.y + minimap.size.y, side.y))


## 顶部播报的位置：上沿贴屏幕顶（有首领血条就排在血条下面），左右不压玩家牌 / 心得签 / 小地图；
## 两块中间放不下（窄屏 + 长副标题）就整块挪到玩家牌下面、画面正中
func _place_banner(vs: Vector2) -> void:
	if bool(_title_fx.call("busy")):      # 地名提示始终居中：左右留出小地图那块的宽度，放不下它自己缩
		_title_fx.set("max_w", vs.x - 2.0 * (_tl_block().x + 18.0))
	if not bool(_banner.call("busy")):
		return
	var top := 16.0
	for n: Node in get_tree().get_nodes_in_group("boss_top_bar"):      # 野外精英 / Boss 的顶部血条亮着：排到它下面
		var by := float(n.call("bar_bottom"))
		if by > 0.0:
			top = maxf(top, by + 12.0)
	if _ban_under > 0.0:
		top = maxf(top, _ban_under + 12.0)
	var tl := _tl_block()
	var lo := tl.x + 18.0 if tl.x > 0.0 else 12.0
	var pb := tl.y
	var hi := _top_right_edge(vs) - 18.0
	var ne: Rect2 = _note.call("extent")      # 右上角提示队列正亮着：别压上去
	if ne.size.x > 0.0:
		hi = minf(hi, ne.position.x - 12.0)
	if _ins_chip != null and _ins_chip.visible:
		hi = minf(hi, _ins_chip.position.x - 12.0)
	if float(_banner.call("extent_w")) > hi - lo:
		top = maxf(top, pb + 14.0)
		lo = 0.0
		hi = 0.0
	_banner.set("top_px", top)
	_banner.set("x_lo", lo)
	_banner.set("x_hi", hi)


## 2026-11-26 上古传承：结算页的一行熟练经验。inh = raid_manager._inh_settle 的返回
func _inh_lines(v: VBoxContainer, inh: Dictionary) -> void:
	if inh.is_empty():
		return
	var ex: Dictionary = inh.get("exp", {})
	var ev := float(inh.get("exp_v", 0.0))
	var eid := str(inh.get("exp_id", ""))
	if ev > 0.5 and eid != "":
		var lv0 := int(ex.get("lv0", 0))
		var lv1 := int(ex.get("lv1", 0))
		var t := "传承「%s」熟练 +%d" % [InhDefs.name_of(eid), roundi(ev)]
		if lv1 > lv0:
			t += "，%d 级 → %d 级" % [lv0, lv1]
			var un: Array = []
			for i: Variant in ex.get("unlocked", []):
				un.append(str(InhDefs.skill_row(eid, int(i)).get("name", "")))
			if not un.is_empty():
				t += "，解锁 %s" % "、".join(un)
		v.add_child(_mk_ink(t, _fs(20), VK.BLUE))


## 结算页上的正文字号：手机上至少 21（STYLE.md 第 5 节）
## 顶上一排（「获得」提示 / Boss 条）右边能用到哪：小地图在左上角，右上是空的（手机让开「飞 / 阵」那列按钮）
func _top_right_edge(vs: Vector2) -> float:
	if touch:
		return vs.x - NOTE_RIGHT_TOUCH + 14.0      # 手机：小地图挪到了左上角，右上只有背包按钮和下面那列「飞 / 阵」按钮
	return vs.x - 16.0


func _fs(desk: int) -> int:
	return maxi(desk, 21) if touch else desk


## 2026-12-10 装备：陨落结算页上「穿着的装备都在」那一行的名字
func gear_kept_names(_extra: Dictionary) -> Array:
	var out: Array = []
	if mgr != null:
		for it: Variant in mgr.gear:
			if it is Dictionary:
				out.append(str((it as Dictionary).get("name", "")))
	return out


## 结算。extra：{res: Profile.end_raid 的返回, lost_gear: 恒空（2026-12-10 起穿着的装备不丢）, ring: 储物戒}
## 撤离成功 → raid_result_fx.gd 那一页；身死 → 下面这页（2026-12-08「晴空漫画」亮面：浅底 + 斜色块擦进来 + 白卡 + 黑题签上的大字一个个砸下来）
func show_result(success: bool, items: Array, value: int, kills: int, stash: int, extra := {}) -> void:
	_panel.visible = false
	if success:
		_show_result_fx(items, extra)
		return
	var back: Control = HKN.ResultBack.new()
	_root.add_child(back)
	_result = PanelContainer.new()
	_result.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.PAPER, "cut": 22.0, "line": VK.INK, "line_w": 3.0,
			"shadow": Color(VK.INK, 0.92), "shadow_off": Vector2(10, 12), "margin_h": 40.0, "margin_v": 30.0}))
	_root.add_child(_result)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_result.add_child(v)
	# 题头：黑色斜题签（字等排好版再一个个砸上去）+ 一枚红色「倒」签
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	v.add_child(head)
	var tfs := 74
	var tw := VK.text_w(VK.title(), "下次一定", tfs)
	var tag := Control.new()
	tag.custom_minimum_size = Vector2(tw + 110.0, float(tfs) * 1.3)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.draw.connect(func() -> void:
		var pts := VK.para(Rect2(Vector2.ZERO, tag.size))
		VK.fill(tag, VK.shift(pts, Vector2(8, 9)), Color(VK.INK, 0.34))
		VK.fill(tag, pts, VK.INK))
	head.add_child(tag)
	var seal := _tag_label("倒", 40, VK.RED)
	seal.custom_minimum_size = Vector2(76, 70)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(seal)
	# 三枚数字签：丢了几件 / 值多少 / 击杀
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	v.add_child(stats)
	var st_l: Array = []
	for sp: Array in [["遗失 %d 件" % items.size(), VK.RED, VK.WHITE], ["%s 信用点" % Prog.short_num(value), VK.YELLOW, VK.INK], ["击杀 %d" % kills, VK.INK, VK.WHITE]]:
		var c := _tag_label(str(sp[0]), _fs(22), sp[1], sp[2])
		stats.add_child(c)
		st_l.append(c)
	var lines: Array = []
	var lost: Array = extra.get("lost_gear", [])
	var ring: Array = extra.get("ring", [])
	## 2026-12-04：杀怪的修为当场就进了存档（raid_manager.add_insight），这里只报本局一共涨了多少（陨落也不丢）
	var ins := float(extra.get("ins", 0.0))
	var n0 := v.get_child_count()
	v.add_child(_mk_ink("背包里的 %d 件（%s 信用点）全丢了　击杀 %d" % [items.size(), Prog.short_num(value), kills], _fs(22)))
	if ins > 0.5:
		v.add_child(_mk_ink("这局打怪的经验 +%s 已经到手，倒下也不丢" % Prog.short_num(ins), _fs(20), VStyle.JADE))
	if not lost.is_empty():
		var names: Array = []
		for it: Dictionary in lost:
			names.append(str(it["name"]))
		v.add_child(_mk_ink("穿着的装备也丢了：%s" % "、".join(names), _fs(20), VK.RED))
	# 2026-12-10 装备：鉴定过的不丢、未鉴定的丢
	var rs: Dictionary = extra.get("res", {})
	if int(rs.get("lost_unid", 0)) > 0:
		v.add_child(_mk_ink("其中 %d 件未鉴定的装备丢了" % int(rs.get("lost_unid", 0)), _fs(20), VK.RED))
	if int(rs.get("kept", 0)) > 0:
		v.add_child(_mk_ink("%d 件鉴定过的装备送回学院了" % int(rs.get("kept", 0)), _fs(20), VStyle.JADE))
	if not gear_kept_names(extra).is_empty():
		v.add_child(_mk_ink("穿着的装备都在：%s" % "、".join(gear_kept_names(extra)), _fs(20), VStyle.JADE))
	if not ring.is_empty():
		var rn: Array = []
		for it: Dictionary in ring:
			rn.append(str(it["name"]))
		v.add_child(_mk_ink("储物戒保住了：%s" % "、".join(rn), _fs(20), VStyle.JADE))
	_inh_lines(v, extra.get("inh", {}))
	FjWorld.result_lines(self, v, extra.get("fj", {}), false)
	v.add_child(_mk_ink("段位、经验都不掉，回主城收拾好再来", _fs(18), VK.SOFT))
	v.add_child(_mk_ink("信用点 %s　· 即将返回主城…" % Prog.short_num(stash), _fs(18), VK.SOFT))
	for i in range(n0, v.get_child_count()):
		lines.append(v.get_child(i))
	_result.modulate.a = 0.0
	await get_tree().process_frame
	if not is_instance_valid(_result):
		return
	var vs := get_viewport().get_visible_rect().size
	_result.reset_size()
	_result.position = ((vs - _result.size) * 0.5).round()
	# 动起来：白卡从下面弹上来 → 题签色块擦进来、大字一个个砸下来（粉色残影）→ 印签砸下 → 数字签、各行依次冒出来
	_result.modulate.a = 1.0
	_result.pivot_offset = _result.size * 0.5
	_result.scale = Vector2(0.9, 0.9)
	var to := _result.position
	_result.position = to + Vector2(0.0, 40.0)
	var tw2 := VKFx.tween(_result)
	tw2.set_parallel(true)
	tw2.tween_property(_result, "position", to, 0.4).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw2.tween_property(_result, "scale", Vector2.ONE, 0.4).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	VKFx.fade_in(_result, 0.12, 0.16)
	VKFx.wipe(tag, VK.RED, 0.3, 0.4)
	VKFx.kinetic(tag, "下次一定", tag.size * 0.5 + Vector2(-4.0, 0.0), tfs, VK.WHITE, VK.INK, 10, 0.09, 0.5, VK.RED)
	# 印签：容器里的孩子不能用 VKFx.stamp（它往父节点里塞残影，HBox 会把残影也排进去），这里只做放大砸下
	seal.modulate.a = 0.0
	var tw3 := VKFx.tween(seal)
	tw3.tween_interval(0.95)
	tw3.tween_callback(func() -> void:
		seal.modulate.a = 1.0
		VKFx.pop(seal, 2.0, 0.28))
	VKFx.cascade(st_l, 0.08, 1.05, 0.5)
	VKFx.cascade(lines, 0.05, 1.3, 0.85)


## 2026-12-04 撤离成功的结算页换成卡通的一页（raid_result_fx.gd）：虚化的背景 + 本局修为滚数 + 修为条快速涨 + 收获一格格弹出来（同名叠「×N」）。
## 身死那页还是上面的纸面板
func _show_result_fx(items: Array, extra: Dictionary) -> void:
	var fx: CanvasLayer = ResultFx.new()
	fx.set("ins", float(extra.get("ins", 0.0)))
	fx.set("lv1", int(extra.get("lv", 1)))
	fx.set("xp1", float(extra.get("xp", 0.0)))
	fx.set("realm", _my_realm())
	fx.set("res", result_res(items, extra.get("fj", {})))
	fx.set("lite", touch)
	if extra.get("pre_img") is Image:
		fx.set("pre_img", extra["pre_img"])      # 2026-12-14 撤离演出把场景消融掉了：用演出开头拍的那一帧当背景
	_result_inh(fx, extra.get("inh", {}))
	_rfx = fx
	var host: Node = get_parent() if get_parent() != null else self
	host.add_child(fx)


## 2026-12-04 用户：「结算的时候加上传承的经验获取」——这一局吃过传承、涨了熟练，结算页修为条下面多一行（头像 + 熟练滚数 + 熟练条 + 新解锁的招）。
## inh = raid_manager._inh_settle 的返回（exp = InhStore.add_exp 的结果：lv0 / lv1 / gained / unlocked），熟练已经写进存档
func _result_inh(fx: Node, inh: Variant) -> void:
	if not (inh is Dictionary):
		return
	var id := str((inh as Dictionary).get("exp_id", ""))
	var ex: Dictionary = (inh as Dictionary).get("exp", {})
	var g := float(ex.get("gained", 0.0))
	if id == "" or g <= 0.5:
		return
	var lv1 := InhStore.lv(id)
	var x1 := InhStore.xp(id) if lv1 < InhDefs.MAX_LV else 0.0
	var lv0 := int(ex.get("lv0", lv1))
	var x0 := maxf(float(InhDefs.xp_total(lv1)) + x1 - g - float(InhDefs.xp_total(lv0)), 0.0)
	var un: Array = []
	for i: Variant in ex.get("unlocked", []):
		var nm := str(InhDefs.skill_row(id, int(i)).get("name", ""))
		if nm != "":
			un.append(nm)
	fx.set("inh_name", InhDefs.name_of(id))
	fx.set("inh_icon", (load("res://scripts/inherit/inherit_ui.gd") as GDScript).call("icon", id) as Texture2D)
	fx.set("inh_v", g)
	fx.set("inh_lv0", lv0)
	fx.set("inh_x0", x0)
	fx.set("inh_lv1", lv1)
	fx.set("inh_x1", x1)
	fx.set("inh_max", InhDefs.MAX_LV)
	fx.set("inh_unl", un)


## 结算页等放完 / 玩家点掉（raid_manager._finish 在送回主城之前 await 这个）；老的纸面板照旧等 4.5 秒
func wait_result() -> void:
	if is_instance_valid(_rfx):
		await _rfx.closed
		return
	await get_tree().create_timer(4.5, true, false, true).timeout


## 本局收获，一格一种：背包里带出来的（同名同阶叠起来）、功法。[{icon, name, n, col}]
static func result_res(items: Array, fj: Variant) -> Array:
	var out: Array = []
	var by := {}
	for it: Dictionary in items:
		var tier := clampi(int(it.get("tier", 0)), 0, Data.TIER_COLORS.size() - 1)
		var key := "%s|%d|%s" % [str(it.get("name", "")), tier, str(it.get("kind", ""))]
		if by.has(key):
			by[key]["n"] = int(by[key]["n"]) + 1
			continue
		var ic := UiStyle.icon(Items.icon_name(it))
		if ic == null:
			ic = UiStyle.icon(str(it.get("kind", "")))
		var e := {"icon": ic, "name": str(it.get("name", "")), "n": 1, "col": VK.q_col(tier), "tier": tier}
		by[key] = e
		out.append(e)
	if fj is Dictionary:
		var fby := {}
		for g: Dictionary in ((fj as Dictionary).get("got", []) as Array):
			var key2 := str(g.get("k", "item")) + ":" + str(g.get("id", ""))
			if fby.has(key2):
				fby[key2]["n"] = int(fby[key2]["n"]) + 1
				continue
			var it2 := {"kind": FjWorld.PREFIX + str(g.get("k", "item")), "id": str(g.get("id", ""))}
			var tt := clampi(int(FjWorld.FjLoot.tier_of(it2)), 0, Data.TIER_COLORS.size() - 1)
			var e2 := {"icon": UiStyle.icon(FjWorld.icon_name(it2)), "name": FjWorld.FjLoot.name_of(it2), "n": 1, "col": VK.q_col(tt), "tier": tt}
			fby[key2] = e2
			out.append(e2)
	return out


## 脚下的妖兽是哪个境界档（raid_manager 维护 here_tag；老的 / 假的管理器没有就按区域 + 当地等级现算）
func _here_tag() -> int:
	var t: Variant = mgr.get("here_tag")
	if t is int or t is float:
		return int(t)
	return Prog.mob_tag(int(mgr.region), int(mgr.here_lv))


## 主角现在的境界
func _my_realm() -> int:
	var p: Variant = mgr.get("player")
	if p != null and is_instance_valid(p):
		return int((p as Object).get("realm_idx"))
	return Profile.realm()


## 修为「+N」：压在场景上（信息牌下沿右侧），黄绿得意黑 + 粗墨描边 + 墨色硬投影；1.1 秒内的合成一个数，每涨一下从右头鼓一下
var _ins_disp := 0.0
var _ins_seen := 0.0
var _ins_chip_v := 0.0
var _ins_chip_t := 0.0
var _ins_chip_pop := 0.0
var _ins_chip: Label = null


func _tick_ins_chip(dt: float) -> void:
	if _ins_chip == null:
		# 挂在 _root 下、紧跟信息牌：拿到界面主题里的随包字体（网页 / 手机上没有系统字体兜底），也压在背包面板、结算页下面
		_ins_chip = Label.new()
		_ins_chip.add_theme_font_override("font", VK.title())
		_ins_chip.add_theme_font_size_override("font_size", 31 if touch else 28)
		_ins_chip.add_theme_color_override("font_color", VK.LIME)
		_ins_chip.add_theme_color_override("font_outline_color", HK.OUT)
		_ins_chip.add_theme_constant_override("outline_size", 8)
		_ins_chip.add_theme_color_override("font_shadow_color", Color(VK.INK, 0.85))
		_ins_chip.add_theme_constant_override("shadow_offset_x", 3)
		_ins_chip.add_theme_constant_override("shadow_offset_y", 4)
		_ins_chip.add_theme_constant_override("shadow_outline_size", 8)
		_ins_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_root.add_child(_ins_chip)
		_root.move_child(_ins_chip, _info_bg.get_index() + 1)
		# 头一帧几乎透明地把要用到的字排一遍（字形第一次用要现画，别留到第一只怪倒下）
		_ins_chip.text = "经验 +0123456789.万亿"
		_ins_chip.modulate.a = 0.02
		_ins_chip.visible = true
		return
	if _ins_chip_t <= 0.0 or (_panel != null and _panel.visible):
		_ins_chip.visible = false
		_ins_chip_v = 0.0
		_ins_chip_t = 0.0
		_ins_chip_txt_v = -1.0
		return
	_ins_chip_t -= dt
	_ins_chip.visible = true
	# PF-14e：值变了当帧改字（即时），没变不重拼
	if _pf14e_base or _ins_chip_v != _ins_chip_txt_v:
		_ins_chip_txt_v = _ins_chip_v
		_pf14e_txt(_ins_chip, "经验 +%s" % Prog.short_num(maxf(_ins_chip_v, 1.0)))      # 2026-11-23：一万以下整数、往上短写，都走 short_num（最少写 1）
	var age := 1.1 - _ins_chip_t
	var sz := _ins_chip.get_minimum_size()
	_ins_chip.size = sz
	_ins_chip.pivot_offset = Vector2(sz.x, sz.y * 0.5)
	_ins_chip_pop = maxf(_ins_chip_pop - dt * 5.0, 0.0)
	_ins_chip.scale = Vector2.ONE * (1.0 + 0.32 * _ins_chip_pop * _ins_chip_pop)
	if _info_bg.visible:
		_ins_chip.position = Vector2(_info_bg.position.x + _info_bg.size.x - sz.x - 10.0, _info_bg.position.y + _info_bg.size.y + 6.0 - 10.0 * HK.out_back(age / 0.25))
	else:
		# 小地图在左上角 → 贴在它右边那列背包 / 法诀按钮的右边
		_ins_chip.position = Vector2(roundf(_bag_btn.position.x + UiStyle.CORNER_BTN + 16.0), roundf(minimap.position.y + 14.0 - 10.0 * HK.out_back(age / 0.25)))
	_ins_chip.modulate.a = clampf(_ins_chip_t / 0.35, 0.0, 1.0)


## PF-14e（R-21）：信息牌的字（在哪 / 妖兽几期 / 深度 / 本局修为 / 禁地倒计时 / 阵轮转 / 功法 / 天道压制 / 房间人数）不是战斗即时数值——
## 按 10 Hz 拼一次（信息牌显示着、最后 10 秒倒计时在跳时每帧，保住 InfoCard 的跳秒动画）；字没变不重设 text。
## 「修为 +N」小签、Boss 名字 / 等级、读条、拾取卡片、背包角标照旧每帧跟（值变了当帧改字，字没变不重设）。
## `--pf14e-baseline` 走改前逻辑（每帧拼、每帧赋值），给 _tasks/perf/pf14e_ui_cost.gd 对照。
const PF14E_TXT_MS := 100
# 总开关与单项对照需共用PF-14e 的取值。
var _pf14e_base := PerfFlags.baseline("PF-14e")
var _txt_next_ms := 0
var _ins_chip_txt_v := -1.0    # 「修为 +N」上次写进字里的值（-1 = 下次一定重写）
var pf14e_us := 0              # 探针读：_process 累计耗时（微秒）
var pf14e_sets := 0            # 探针读：经 _pf14e_txt 实际赋值 text 的次数


## 改字：字没变就不赋值（对照档照旧每次赋值），顺手记次数
func _pf14e_txt(l: Label, s: String) -> void:
	if _pf14e_base or l.text != s:
		l.text = s
		pf14e_sets += 1


## 信息牌的字（原来在 _process 里每帧拼，PF-14e 挪出来按 10 Hz 调）
func _refresh_info_text(tleft: float) -> void:
	# 右上角的区域纸条
	# 2026-11-25 W2a：地名问管理器（大世界 = 区域名；新两关 = 图名·层名，见 raid_manager.where_name / geo）
	var rname: String = str(mgr.call("where_name")) if mgr.has_method("where_name") else str(Data.REGIONS[int(mgr.region)]["name"])
	var left := int(ceilf(tleft))
	# 传送阵的方向和距离看小地图（贴边的青色圈 + 地图下面那行字），信息牌里不再重复
	var net_txt := ""
	if mgr.net_on():
		# 2026-11-20：回了主城看着房间的房主不算在禁地里的人
		net_txt = "\n房间 %d 人　本队 %d / %d" % [mgr.net.in_world_count(), mgr.net.team_count(), int(mgr.net.team_size)]
	# 修为等级 / 进度在左上角的玩家牌上，背包格数在背包按钮的纸签上，这里写「在哪、多凶、本局斩妖修为、还剩多久」
	## 2026-11-20 数值框架：怪的等级 / 深度按主角所在处（不再有随时间涨的难度名）；本局修为 当前 / 上限（2026-12-04 起杀怪当场进修为）；天道压制时多一行
	var cap: float = mgr.insight_cap()
	var ins: float = _ins_disp
	## 2026-11-23 数值重构：怪按「区域境界档」走（高一档就是 ×5），信息牌写「妖兽 X期」而不是等级；高过自己的境界就整块朱砂
	var tag := _here_tag()
	var danger := tag > _my_realm()
	var where := "%s · 怪物 %s级 · 深度 %d%%" % [rname, Realm.LIST[clampi(tag, 0, Realm.count() - 1)]["name"],
			roundi(float(mgr.here_depth) * 100.0)]
	var ins_txt := ("本局经验已满 %s" % Prog.short_num(cap)) if ins >= cap - 0.5 else ("本局经验 %s / %s" % [Prog.short_num(ins), Prog.short_num(cap)])
	var sup_txt := ""
	if int(mgr.sup_gap) > 0:
		sup_txt = "　段位高太多 经验×%d%%" % roundi(Prog.SUPPRESS_GAIN * 100.0)      # 2026-11-23：不再压伤害，只剩杀怪修为打折
	# 2026-11-20 七点之三：传送阵按房间时间轮换，写一下离下次轮换还有多久
	var rot := int(ceilf(float(mgr.rotation_left())))
	# 三行，每行都不长（一长纸条就顶到中上方的 Boss 血条和左边的玩家牌）：在哪 / 心得 + 禁地倒计时 / 阵轮转 + 天道压制
	# 2026-12-01 法诀：身上背着的功法（没入库，死了就掉）跟在第三行后面
	var fj_n := FjStore.bag_size()
	var fj_txt := ("　魔法 %d" % fj_n) if fj_n > 0 else ""
	_pf14e_txt(_info, "%s\n%s · 禁地 %02d:%02d\n阵轮转 %d:%02d%s%s%s" % [where, ins_txt, left / 60, left % 60, rot / 60, rot % 60, fj_txt, sup_txt, net_txt])
	# 2026-12-08 信息牌（hud_kit_raid_nodes.InfoCard）：字 / 秒数变了才重排重画；最后 10 秒倒计时在跳才每帧画
	var extras: Array = []
	if fj_n > 0:
		extras.append("魔法 %d" % fj_n)
	if int(mgr.sup_gap) > 0:
		extras.append("段位高太多 ×%d%%" % roundi(Prog.SUPPRESS_GAIN * 100.0))
	if mgr.net_on():
		extras.append("房间 %d 人 · 本队 %d/%d" % [mgr.net.in_world_count(), mgr.net.team_count(), int(mgr.net.team_size)])
	_info_bg.set("total", maxf(_t_total, 60.0))
	if SHOW_INFO:
		_info_bg.call("set_data", rname,
				"怪物 %s级" % str(Realm.LIST[clampi(tag, 0, Realm.count() - 1)]["name"]),
				danger,
				"深度 %d%%" % roundi(float(mgr.here_depth) * 100.0),
				tleft, "阵轮转 %d:%02d" % [rot / 60, rot % 60], ins_txt, "　".join(extras))


static var _light := OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _rest_t := 0.0             # 歇着时离上次摆过了多久
var _push_seen := 0.0          # 上次摆提示队列时让了多少
var _laid_vs := Vector2(-1.0, -1.0)      # 左上角那几颗按这个画面大小摆过了
var _loot_now := PackedInt64Array()      # 列着的拾取卡：每件 [编号, 里面几样, 是不是全队共享]
var _bag_n := -1


## 没有东西在动，也没有要马上冒出来的：卡片、读条、提示、播报、背包、「修为 +N」一样都没有。
## 有任何一样就回到每帧；歇着时没有计时在走，隔几帧摆一次不用补时间
func _resting() -> bool:
	if _panel.visible or _dim.visible or _loot_wrap.visible or _prog_bg.visible or _ins_chip == null or _ins_chip.visible or _ins_chip_t > 0.0:
		return false
	if _toast_push > 0.0 or _title_wait or _title_low or _toasts.get_child_count() > 0:
		return false
	var shown: float = mgr.insight_shown
	if shown > _ins_seen or shown != _ins_disp or mgr.extract_k > 0.0 or mgr.search_k > 0.0 or not (mgr.near_loot as Array).is_empty():
		return false
	return not bool(_title_fx.call("busy")) and not bool(_banner.call("busy")) and float(get_meta("top_right_push", 0.0)) == _push_seen


func _process(dt: float) -> void:
	# 网页 / 手机：歇着时三帧摆一次，一有动静当帧就摆
	if _light:
		_rest_t += dt
		if _rest_t < 0.045 and _resting():
			return
		_rest_t = 0.0
	var pf_t0 := Time.get_ticks_usec()
	var vs := get_viewport().get_visible_rect().size
	# 2026-11-20 夜：修为光点（insight_fx.gd）——显示的是飞到身上的那部分（insight_shown），再滚着追上去；涨了就在纸条下面冒一个「修为 +N」
	# （PF-14e：这段驱动「修为 +N」小签的出场和滚数，照旧每帧）
	var shown: float = mgr.insight_shown
	if shown < _ins_seen - 0.5:
		_ins_seen = shown      # 新的一局 / 结算清零
		_ins_disp = shown
		_ins_chip_t = 0.0
	elif shown > _ins_seen:
		_ins_chip_v += shown - _ins_seen
		_ins_chip_t = 1.1
		_ins_chip_pop = 1.0
		_ins_seen = shown
	if _ins_disp < shown:
		_ins_disp = minf(shown, _ins_disp + maxf((shown - _ins_disp) * minf(dt * 9.0, 1.0), 1.0))      # 滚着追上去（约 0.3 秒）
	else:
		_ins_disp = shown
	var tleft := float(mgr.time_left())
	_t_total = maxf(_t_total, tleft)
	# PF-14e：信息牌的字 10 Hz；信息牌显示着且最后 10 秒倒计时在跳时每帧（SHOW_INFO 现在是 false，这条不生效）
	var now_ms := Time.get_ticks_msec()
	if _pf14e_base or now_ms >= _txt_next_ms or (SHOW_INFO and tleft <= 10.5):
		_txt_next_ms = now_ms + (500 if _light and not SHOW_INFO else PF14E_TXT_MS)      # 牌子不显示，字只留着备查
		_refresh_info_text(tleft)
	# 2026-12-09 手机：小地图挪到左上角（玩家牌挪到底部正中，hud.gd）；背包 / 法诀两颗圆按钮也跟过去，竖着排在小地图右边
	# 2026-12-10 电脑端也一样（用户：「pc 端也是一样的，都要一样」）
	if _laid_vs != vs or SHOW_INFO:      # 位置只跟画面大小有关，没变不重摆
		_laid_vs = vs
		minimap.position = Vector2(16.0, 12.0)
		_bag_btn.position = Vector2(minimap.position.x + Minimap.SIZE + 14.0, 8.0)
		_scan_btn.position = _bag_btn.position + Vector2((UiStyle.CORNER_BTN - SIDE_BTN) * 0.5, UiStyle.CORNER_BTN + 4.0)
		if _fj_btn != null:
			_fj_btn.position = _scan_btn.position + Vector2(0.0, SIDE_BTN + 4.0)
		_info_bg.position = Vector2(roundf(minimap.position.x - 14.0 - _info_bg.size.x), 12.0)
	if _fj_btn != null:
		_fj_btn.visible = _fj_ok()
	_tick_ins_chip(dt)
	_place_banner(vs)
	# 右上角提示队列（小地图去了左上，右上角空出来了）
	_push_seen = float(get_meta("top_right_push", 0.0))
	if touch:
		# 手机：整列贴在「阵 / 飞」那列按钮和背包按钮的左边、从顶上排下来
		_note.set("anchor", Vector2(roundf(vs.x - NOTE_RIGHT_TOUCH), 14.0 + _push_seen))      # 2026-12-17 手机系统的性能卡展开时往下让（scripts/phone/ph_ctl.gd）
	else:
		_note.set("anchor", Vector2(roundf(vs.x - 28.0), 24.0 + _push_seen))      # 电脑：贴右沿从顶上排；右上角的手机钮 / 性能卡往下让（scripts/phone/ph_ctl.gd）
	# 拾取提示（深色斜条，HKN.Strip）
	if _toasts.size != Vector2(620, 180):
		_toasts.size = Vector2(620, 180)
	var tp := Vector2.ZERO
	if touch:
		# 手机（2026-12-09）：右边让出来了，提示条也放右上，接在提示队列下面、右沿和它对齐
		var ne2: Rect2 = _note.call("extent")
		var ty := 14.0 if ne2.size.y <= 0.0 else ne2.end.y + 10.0
		tp = Vector2(roundf(vs.x - NOTE_RIGHT_TOUCH - _toasts.size.x), roundf(_tick_title(dt, vs, ty)))
	else:
		var ne3: Rect2 = _note.call("extent")
		tp = Vector2(roundf(vs.x - 28.0 - _toasts.size.x), roundf(_tick_title(dt, vs, 24.0 if ne3.size.y <= 0.0 else ne3.end.y + 10.0)))
	if _toasts.position != tp:
		_toasts.position = tp
	# 读条：撤离优先，其次搜点。颜色：撤离青（好消息）、花钱 / 破界符黄、裂隙紫、搜点蓝
	var k: float = mgr.extract_k
	var lab := ""
	var bar_col := VK.TEAL
	if k > 0.0:
		match str(mgr.extract_kind):
			"paid":
				lab = "付 %d 信用点启阵…别挨打" % int(mgr.paid_cost())
				bar_col = VK.YELLOW
			"rune":
				lab = "破界符阵读条…位置已暴露"
				bar_col = VK.YELLOW
			"rift":
				lab = "穿过空间裂隙…"
				bar_col = VK.VIOLET
			"boss":
				lab = "镇守阵启动中…别挨打"
			_:
				lab = "传送阵启动中…别挨打"
	elif float(mgr.search_k) > 0.0:
		k = mgr.search_k
		lab = str(mgr.search.verb())
		bar_col = VK.BLUE
	var was_prog := _prog_bg.visible
	_prog_bg.visible = k > 0.0
	_prog_lab.visible = k > 0.0
	_prog_pct.visible = k > 0.0
	if k > 0.0:
		var pw := 380.0 if touch else 400.0
		var px := vs.x * 0.5 - pw * 0.5
		if _loot_wrap.visible:
			px = minf(px, _loot_wrap.position.x - 24.0 - pw)      # 别压到右边的拾取卡片
		_prog_bg.size = Vector2(pw, 12.0 if touch else 10.0)
		_prog_bg.position = Vector2(roundf(maxf(px, 16.0)), roundf(vs.y * 0.62))
		_prog_bg.set("col", bar_col)
		_prog_bg.set("col2", bar_col.lightened(0.35))
		_pf14e_txt(_prog_pct, "%d%%" % floori(clampf(k, 0.0, 1.0) * 100.0))
		if was_prog:
			_prog_bg.call("set_value", clampf(k, 0.0, 1.0), false)
		else:
			_prog_bg.call("snap", clampf(k, 0.0, 1.0))
		_pf14e_txt(_prog_lab, lab)
		var ps := _prog_lab.get_minimum_size()
		_prog_lab.size = ps
		_prog_lab.position = Vector2(roundf(_prog_bg.position.x + 2.0), _prog_bg.position.y - ps.y - 2.0)
		var qs := _prog_pct.get_minimum_size()
		_prog_pct.size = qs
		_prog_pct.position = Vector2(roundf(_prog_bg.position.x + pw - qs.x - 2.0), _prog_bg.position.y - qs.y - 2.0)
	# 拾取卡片：附近有掉落物才出现
	var loot_on: bool = not (mgr.near_loot as Array).is_empty() and not _panel.visible and bool(mgr.running)
	_loot_wrap.visible = loot_on
	if loot_on:
		var now := PackedInt64Array()
		for pk: Variant in mgr.near_loot:
			if is_instance_valid(pk):
				now.append(pk.get_instance_id())
				now.append((pk.items as Array).size())
				now.append(int(bool(mgr._shared(pk))))
		if now != _loot_now and not _loot_held():
			_loot_now = now
			_rebuild_loot()
		_place_loot(vs)
		if not touch:
			# 拾取提示挪到卡片上面，别叠在一起
			_toasts.position.y = minf(vs.y * 0.3, _loot_wrap.position.y - _toasts.size.y - 8.0)
	else:
		_loot_now.clear()
		_loot_seen.clear()      # 走开再回来：卡片重新滑进来一遍
	# 背包面板
	var used := int(mgr.bag_used())
	if used != _bag_n:
		_bag_n = used
		_bag_btn.set_meta("badge", "%d/%d" % [used, Data.BAG_SIZE])
		_bag_btn.set_meta("badge_hot", used >= Data.BAG_SIZE)     # 满了：纸签上的字变朱砂
		_bag_btn.queue_redraw()
	if _panel.visible:
		var sig := _signature()
		if sig != _sig:
			_sig = sig
			_rebuild_grid()
		_pf14e_txt(_panel_title, "%d / %d 格　共 %s 信用点" % [int(mgr.bag_used()), Data.BAG_SIZE, VK.fmt_int(int(mgr.bag_value()))])      # PF-14e：字没变不重设（背包开着时才走）
		if _open_t >= 0.0:
			_open_t += clampf(dt, 0.0, 0.05)
			if _open_t > 0.45:
				_open_t = -1.0      # 弹完了：之后按静止的样子摆
		_place_panel(vs)
	_dim.visible = _panel.visible
	pf14e_us += Time.get_ticks_usec() - pf_t0

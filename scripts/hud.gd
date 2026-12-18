class_name Hud
extends CanvasLayer
## 主界面：底部正中玩家状态条（等级章 / 气血 / 灵力 / 武器经验，player_plate.gd → vivid/status_strip.gd；2026-12-17 起主城和关卡一样）、右上角的圆按钮（大厅里是洞府；大世界的背包按钮在 raid_hud.gd，同一个位置）、
## 打起来才出现的目标面板 / 架势条 / 技能栏 / 连击数；F1 打开的调试信息（境界条、飞行方式、飞剑阵状态、速度、操作说明）。
## 升阶时右侧的毛笔题字见 realm_banner.gd。

const HeroDefs := preload("res://scripts/hero_defs.gd")      # 2026-12-03 武器表
const RealmBanner := preload("res://scripts/realm_banner.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const Plate := preload("res://scripts/player_plate.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const YuanCine := preload("res://scripts/yuanying_cine.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")      # 2026-11-23 大数短写
## 条的颜色（条框是纸底墨线，见 ui_style.gd 的 bar_frame）：纸面上要用压得住的重色
const VK := preload("res://scripts/vivid/vk.gd")
const TargetTag := preload("res://scripts/vivid/target_tag.gd")      # 2026-12-08 目标血条挂在目标身边（取代右上目标面板）
const POSTURE_COL := Color("ffc23c")                # 架势 / 蓄力：亮黄（2026-12-08 晴空漫画风，原赭黄）

var font: Font
# 正式房不能运行本地技能脚本来伪造冷却，只把显示源换成同轮本人快照。
const RoomMeter := preload("res://scripts/net_v2/inherit_view.gd")
var room_meter: RoomMeter
var compact := false  # 正式关卡（搜打撤）：收起键位说明、境界条、调试信息，见 set_compact
var lobby := false    # 主城（hub_hall.gd）：也是收起的，但右上角的洞府按钮留着
var _hints: Array[Control] = []
var _strip_row: Control
var touch := false    # 手机触屏：藏掉键位说明和调试信息，技能冷却画在触屏按钮上
var trailer := false  # 宣传片录制：只留境界条、境界名和战斗条，藏掉调试信息与操作说明
## 大厅里那几大段键位 / 招式说明、飞行参数、境界数字条：2026-11-20 用户要求默认藏起来（满屏字）；F1 临时打开 / 关上
var show_hints := false
## 2026-11-24 F_ui（gap-onboarding）：英雄档的 F1 说明按 hero_defs 的四个技能 + 共用的基本操作现写；老模式原文不动
var _help_lab: Label
var _chelp_lab: Label
var _help_for := "-"                 # 说明现在是按哪位英雄写的（"" = 老模式）
var _hero_help := false
## 2026-11-24 F_ui（gap-skills-hidden-ground）：新图里英雄档的技能框 / 觉醒槽落地也留着（以前只在空中）。主城要也这样就把它改成 true
const GROUND_SKILLS_IN_HUB := false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_F1:
		show_hints = not show_hints
		set_compact(compact)
	elif _bag_btn != null and _bag_btn.visible and InputMap.has_action("bag") and e.is_action_pressed("bag"):
		_gate("prep")      # 大厅里按 B = 点右上角的洞府按钮（大世界里 B 是 raid_hud.gd 的背包）；2026-12-14 和点按钮一样走通用进场
var _realm_fx: Control
var _strip: Array[Label] = []
var _title: Label
var _info: Label
var _speed: Label
# 性能读数挂在共用 HUD，方便用同一口径比较大厅和不同关卡。
var _perf_readout: Label
var _perf_next_update_ms := 0

# 近战：玩家架势（底部；气血 / 灵力在左上角的玩家牌上），当前目标生命/架势（右上）；"弹反""破防""斩"等短提示改成 3D 字（combat_word.gd）
var plate: Control       # 底部正中玩家状态条（player_plate.gd）
var _bag_btn: Button     # 右上角圆按钮：大厅里开洞府
var _combat: Control
var _p_pst: Control             # slim_bar（从正中往两边涨）
var _p_pst_lab: Label
# 法术空战准星：锁定到目标时变暖色、收紧
var _cross: Control
var _cross_lock := 0.0
var _cross_col := Color.WHITE
var _cross_drawn := false        # PF-14f：准星至少按当前锁定程度画过一次
## 空战斗法：技能栏（E Z X C）、连击数、蓄力条
var _sk_root: Control
var _wpn_lab: Label      # 2026-12-03 桌面：技能框上面一行「兵器」（手里那把 + 1 2 3 / Tab）
var _sk_cd: Array[ColorRect] = []
var _sk_name: Array[Label] = []
var _sk_box: Array[ColorRect] = []
var _sk_key: Array[Label] = []      # 2026-11-24 英雄档：四格的键字 E Z Q R（老模式 E Z X C，只露前两格）
var _sk_en: Array[ColorRect] = []   # 2026-11-30 化龙三期：能量制技能（龙息）格子底下的一条能量（skill_info 的 energy，-1 = 不画）
## 2026-11-26 化龙果实：技能框左边第 5 格「X 化龙」（化龙中写「化龙 Ns」+ 龙色底，冷却中盖冷却层）
var _fr_box: ColorRect
var _fr_cd: ColorRect
var _fr_key: Label
var _fr_name: Label
const DRAGON_COL := Color(0.16, 0.5, 0.78)       # 龙招的键字色（苍青）
const DRAGON_AW_COL := Color(0.86, 0.42, 0.08)   # 化龙中觉醒（金赤）
var _combo_lab: Label
var _combo_sub: Label
var _combo_n := 0
var _combo_pop := 0.0
var _chg: Control
var _clash_lab: Label
var _awk_lab: Label
var _awk_vb: Control                 # 觉醒条（slim_bar.gd 圆润描边细条，2026-12-17 起；原 vk_bar 斜切分段条）


func _ready() -> void:
	layer = 10
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + side, 22)
	if not trailer:
		root.add_theme_constant_override("margin_top", 128)    # 左上角让给玩家牌：F1 的调试信息从它下面排起
		root.add_theme_constant_override("margin_bottom", 42)  # 调出 F1 说明时给左下角的性能读数留一行。
		_build_perf_readout()
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 18
	root.theme = th
	add_child(root)
	plate = Plate.new()
	plate.font = font
	add_child(plate)
	# 2026-11-24 界面重做：右上角原来一颗「洞府」，现在是一排四个独立入口 英雄 / 备战 / 坊市 / 境界（_build_dock；2026-11-25 段位改成境界）。
	# _bag_btn 还是这个变量（B 键、别处的显隐判断都认它），现在是「备战」那一颗
	_bag_btn = _dock_button("meta_icon_prep", "备战")
	_bag_btn.visible = false
	_bag_btn.pressed.connect(_gate.bind("prep"))      # 2026-12-14 七颗入口都走通用进场（_gate）
	_bag_btn.add_to_group("touch_ui")      # 触屏操作层不把按在它上面的手指当成转镜头（touch_controls.gd）
	add_child(_bag_btn)
	_build_dock()

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)

	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 18)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(strip)
	for i in Realm.count():
		var l := _mk("%d %s" % [i + 1, Realm.LIST[i]["name"]], 20)
		strip.add_child(l)
		_strip.append(l)

	_title = _mk("", 40)
	col.add_child(_title)
	_info = _mk("", 19)
	col.add_child(_info)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(spacer)

	_speed = _mk("", 34)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_speed)

	var help := _mk(
		LEGACY_HELP, 16)
	_help_lab = help
	help.modulate = Color(1, 1, 1, 0.85)
	col.add_child(help)
	var chelp := _mk(LEGACY_CHELP, 17)
	_chelp_lab = chelp
	chelp.add_theme_color_override("font_color", Color(1.0, 0.9, 0.72))
	col.add_child(chelp)
	_hints = [_info, _speed, help, chelp]
	_strip_row = strip
	set_compact(compact)
	_build_combat()
	add_child(TargetTag.new())
	_cross = Control.new()
	_cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	add_child(_cross)
	_realm_fx = RealmBanner.new()
	add_child(_realm_fx)
	_build_air()


## 底部边距把读数放在默认触屏摇杆下方，鼠标和触摸仍可操作游戏。
func _build_perf_readout() -> void:
	_perf_readout = Label.new()
	_perf_readout.name = "PerformanceReadout"
	_perf_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perf_readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_perf_readout.add_theme_font_size_override("font_size", 14)
	_perf_readout.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.04, 0.05, 0.07, 0.78)
	background.set_corner_radius_all(3)
	background.content_margin_left = 7.0
	background.content_margin_right = 7.0
	_perf_readout.add_theme_stylebox_override("normal", background)
	add_child(_perf_readout)
	_perf_readout.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_perf_readout.offset_left = 12.0
	_perf_readout.offset_right = 192.0
	_perf_readout.offset_top = -33.0
	_perf_readout.offset_bottom = -9.0
	_refresh_perf_readout()


## 性能读数每秒采样五次，按真实时间间隔刷新，减小慢动作和频繁改字对测量的影响。
func _refresh_perf_readout() -> void:
	if _perf_readout == null or not visible or not _perf_readout.is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if now < _perf_next_update_ms:
		return
	_perf_next_update_ms = now + 200
	var fps := Engine.get_frames_per_second()
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var reading := "FPS %d   Draw Calls %d" % [fps, draws]
	if _perf_readout.text != reading:
		_perf_readout.text = reading


## F1 操作说明（老模式：境界 / 飞剑阵那一套，原文不动）
const LEGACY_HELP := ("WASD 移动　鼠标 视角（飞行时低头下降、抬头上升）　滚轮 镜头距离　空格 跳跃 / 腾空空战(共鸣者起)　"
		+ "Shift 短按闪现 · 长按疾行/疾遁（出招/受击/施法中按下即闪，可打断任何动作）\n"
		+ "Q 飞剑阵（起手耗 12% 灵力、开着每秒耗 3.5%，持续 20s，再按收起）　F 起飞/降落（空战中 F 转光遁）　E 万剑齐发(需先 Q 召剑)　G 自动出剑开关\n"
		+ "R 大罡剑阵（超越者专属，耗 50% 灵力，地面 / 空战可放）　1-8 或 [ ] 切换境界　Backspace 回出生点　Esc 释放鼠标")
const LEGACY_CHELP := ("地面近战：J / 左键 三段连招　K / 右键 点按弹反 · 按住格挡　敌人破防后 J 处决　觉醒者/掌控者：空格跳起 → J 空中斩（最多两段）
"
		+ "共鸣者起空战：点按 J / 左键 五段连击，第二段起带方向 = 派生（W 挑月 · S 坠星 · A/D 绕身击）· 长按蓄力重击（W/空格 挑飞 · S 陨落；蓄过半破防）
"
		+ "击飞后：J / Shift = 追身（和人斗法：第一下得自己冲过去打中） → 再点三下空中连击 → 终结重击（长按直接终结）　按住 Shift + 方向 = 御风突进（往哪推往哪冲），途中 J = 冲刺攻击
"
		+ "K / 右键 护体（挡不住红光重击）　对手出手前一瞬间按 K 或 Shift = 瞬身，随后 J = 瞬身反击　挨打时 K = 挣脱（耗罡气）· 被打飞时 Shift = 受身
"
		+ "E 飞剑点射 · 长按连发　Z 剑诀（三式按顺序轮放）　长按 K 聚气　往下飞碰到地面即落地")


## 大厅里右上角的圆按钮：打开洞府（储物 / 坊市，abode_ui.gd）。和择境门的菜单一样，开着的时候游戏暂停、放开鼠标。
func _open_abode() -> void:
	if _cine_busy():
		return
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return
	# 2026-11-21 QA BUG-01：入境载入 / 切场景途中、人已在关卡里，都不开洞府。以前选关「开始匹配」后的载入黑场里按 B / 点这个按钮，
	# 洞府会被带进大世界、在局内改存档（取下法宝 → 撤离后复制一份、陨落不丢）
	if bool(m.get("_switching")) or m.get("level") != null:
		return
	ui.open_abode()
	var ab: Variant = ui.get("_abode")
	if not is_instance_valid(ab):
		return
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ab.closed.connect(func() -> void:
		get_tree().paused = false
		var cam: Variant = m.get("cam")
		if is_instance_valid(cam) and bool(cam.capture_mouse):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)


var _hub_q: Array = []             # 主城里排着队要说的话 [字, 停多久]（hub_hall.say 一次只有一行）
var _hub_q_t := 0.0
var _hub_q_chk := 0.0
## 新号第一次进主城的三句引导（2026-11-25 主干解耦改成修仙版；一个号只说一次，记在 raid_profile 的 stats.intro）
## 2026-12-02 按等级开放：老的三句还写着「门 0 / 门 2 门 3、元婴才放行」，关卡早改成了头顶的星球（沙海结丹、天工元婴），改成现在的样子
const INTRO_LINES := [
	["穿过广场，走进正前方粉色的涩谷传送门：打怪当场涨修为，捡到的东西要走进亮着的传送阵才带得回来", 5.0],      # 2026-12-10 木兰草原摘掉了
	["修为满了自动突破进下一境界；下线也会慢慢涨一点修为", 4.5],
	["每升一层都会开放新的神通和去处，右上角「境界」里看下一层开放什么", 4.5],
]
const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")      # 2026-12-02 按等级开放（unlocks.gd）：右上角入口没开放的藏起来、觉醒条、开放演出 / 引导（unlock_ui.gd）
const UnlockUI := preload("res://scripts/unlock_ui.gd")
var _unl: Node = null


## 主城 / 老大厅这会儿看得见、没在切场景 / 开菜单 / 黑场 / 演出
func _hall_clear() -> bool:
	var m := get_parent()
	if m == null or m.get("level") != null or get_tree().paused or bool(m.get("_switching")) or _cine_busy():
		return false
	var ui: Variant = m.get("level_ui")
	if ui != null and is_instance_valid(ui):
		if bool(ui.call("is_open")):
			return false
		if ui.has_method("is_clear") and not bool(ui.call("is_clear")):
			return false
	return true


## 主城里排队说话：读档时的通知（Profile.notice：存档迁移、上局中途离线还回来的东西）和新号引导，一句句交给 hub.say
## （2026-11-25 主干解耦：原来这里还播搜打撤的段位晋升题字，删了）
func _hub_notes() -> void:
	var dt := get_process_delta_time()
	_hub_q_t -= dt
	_hub_q_chk -= dt
	if _hub_q_chk > 0.0:
		return
	_hub_q_chk = 0.5
	var m := get_parent()
	if not _hall_clear():
		return
	var hub: Variant = m.get("hub")
	if hub == null or not is_instance_valid(hub) or not hub.has_method("say") or not bool(hub.get("active")) or _in_duel():
		return
	if Profile.notice != "":
		_hub_q.append([Profile.notice, 5.0])
		Profile.notice = ""
	var st: Dictionary = Profile.stats()
	if int(st.get("intro", 0)) == 0 and int(st.get("raids", 0)) == 0 and not Profile.test_mode():
		st["intro"] = 1
		Profile.save()
		for e: Array in INTRO_LINES:
			_hub_q.append(e)
	if not _hub_q.is_empty() and _hub_q_t <= 0.0 and _hub_toast_idle(hub):
		var e2: Array = _hub_q.pop_front()
		hub.call("say", str(e2[0]), float(e2[1]))
		_hub_q_t = float(e2[1]) + 0.7


## 主城那一行字现在空着：hub 没有攒着要飘的（_later：开机离线闭关结算、突破结果），上一句也淡完了。
## 2026-11-25 T_hub：读档通知（上局中途离线还回来的东西）和离线闭关结算常常同一次开机出现，以前共用一行字、后说的把先说的盖掉
func _hub_toast_idle(hub: Object) -> bool:
	if str(hub.get("_later_txt")) != "":
		return false
	var t: Variant = hub.get("_toast")
	return not (t is CanvasItem) or (t as CanvasItem).modulate.a < 0.05


## 说明要不要重写：招式表或手里的武器变了
func _help_key(p: Player) -> String:
	return "%s|%s" % [p.hero_id, p.weapon]


## F1 说明：英雄档按 hero_defs 现写（四个技能 + 觉醒 + 共用的基本操作 + 局内 raid_hud 的几个键）；老模式（hero_id == ""）照旧
func _build_help(p: Player) -> void:
	_help_for = _help_key(p)
	_hero_help = p.hero_id != ""
	if _help_lab == null or _chelp_lab == null:
		return
	if not _hero_help:
		_help_lab.text = LEGACY_HELP
		_chelp_lab.text = LEGACY_CHELP
		set_compact(compact)
		return
	var d: Dictionary = p.hero_def
	_help_lab.text = ("WASD 移动　鼠标 视角　滚轮 镜头距离　空格 跳跃 / 腾空　Shift 短按闪现（两次，自己回）· 长按朝目标突进　Esc 释放鼠标\n"
			+ "J / 左键 攻（四段连打，第二段起带方向 = 上挑 / 下砸 / 绕身，长按蓄力；拿着法诀 = 放诀链）　K / 右键 护体；对手出手前一瞬按 K 或 Shift = 瞬身反打　E Z Q R 四个技能　V 觉醒（槽满时）　X 上古传承（吃下短暂爆发，期间换不了兵器）　1 拳 2 剑 3 法诀 / Tab 换兵器\n"
			+ "大世界 / 禁地里：T 拾取最近的　B 背包（用符、收进储物戒都在里面点）　站在搜点旁自动读条　点小地图 = 神识一扫　走进亮着的传送阵撤离")
	var rows: Array = ["兵器 · %s" % HeroDefs.weapon_name(p.weapon)]
	if p.fajue_mode():
		rows.append("攻　放诀链里的下一道（主城「法诀」排诀链）；法诀没有技能键、没有觉醒")
		_chelp_lab.text = "
".join(PackedStringArray(rows))
		set_compact(compact)
		return
	var sk: Variant = d.get("skills", [])
	if sk is Array:
		for s: Variant in sk:
			if s is Dictionary:
				rows.append("%s %s：%s" % [str((s as Dictionary).get("key", "")), str((s as Dictionary).get("name", "")), str((s as Dictionary).get("desc", ""))])
	var aw := str(d.get("awaken", ""))
	if aw != "":
		rows.append("觉醒　" + aw)
	_chelp_lab.text = "\n".join(PackedStringArray(rows))
	set_compact(compact)


## 2026-11-20 修：结婴演出在播时洞府按钮藏起来、B 键也不开（2026-12-10 雷劫删了，只剩结婴演出）
func _cine_busy() -> bool:
	return YuanCine.playing != null


## 主城擂台对决进行中（入场倒数 / 对决 / 结算，hub_hall.gd 的 duel_busy）。
## 这时顶上正中有双方的气血条（arena_duel.gd 的 _vs），右上角的目标面板就重复了
func _in_duel() -> bool:
	var m := get_parent()
	var hub: Variant = m.get("hub") if m != null else null
	return is_instance_valid(hub) and hub.has_method("duel_busy") and bool(hub.call("duel_busy"))


## 升阶：屏幕右侧竖排毛笔题字"××期"
func realm_up(r: Dictionary) -> void:
	_realm_fx.show_realm("%s" % r["name"], Realm.line_color(r))


func _draw_cross() -> void:
	var c := _cross.size * 0.5
	var gap := lerpf(9.0, 5.0, _cross_lock)
	var tick := lerpf(7.0, 9.0, _cross_lock)
	# 2026-12-08 晴空漫画风：四根短刺粗墨边、锁定变亮粉并收紧，中间一颗小菱形
	var shade := Color(VK.INK, 0.85)
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_cross.draw_line(c + d * (gap - 1.0), c + d * (gap + tick + 1.0), shade, 5.0)
		_cross.draw_line(c + d * gap, c + d * (gap + tick), _cross_col, 2.5)
	var dm := PackedVector2Array([c + Vector2(0, -3.5), c + Vector2(3.5, 0), c + Vector2(0, 3.5), c + Vector2(-3.5, 0)])
	_cross.draw_colored_polygon(dm, _cross_col)
	_cross.draw_polyline(dm + PackedVector2Array([dm[0]]), shade, 1.5)


func _refresh_cross(p: Player) -> void:
	_cross.visible = p.st == Player.St.AIR
	if not _cross.visible:
		return
	var locked := p.caster.aim_target() != null or (p.air.target != null and is_instance_valid(p.air.target))
	var lk := move_toward(_cross_lock, 1.0 if locked else 0.0, get_process_delta_time() * 8.0)
	# PF-14f：准星画面只取决于锁定程度（尺寸变了引擎自己会重画）：没变就不重画
	if not _pf14f_base and lk == _cross_lock and _cross_drawn:
		return
	_cross_drawn = true
	_cross_lock = lk
	_cross_col = Color(1, 1, 1, 0.9).lerp(VK.PINK, _cross_lock)
	_cross.queue_redraw()


func _build_combat() -> void:
	_combat = Control.new()
	_combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_combat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_combat)
	var th := Theme.new()
	th.default_font = font
	_combat.theme = th

	# 玩家：气血 / 灵力在底部状态条上；状态条上方再一条从中间向两边涨的架势（地面近战才有）
	_p_pst = _bar(_combat, Vector2.ZERO, Vector2(420, 7), POSTURE_COL, true)
	_p_pst_lab = _mk("架势", 15)
	_combat.add_child(_p_pst_lab)


## 一根圆润描边细条（2026-12-17 起全游戏统一 slim_bar，老的纸底墨线框 + ColorRect 填充删了）；centered=true 时从中间向两边涨（只狼式架势条）
func _bar(parent: Control, pos: Vector2, size: Vector2, fill: Color, centered := false) -> Control:
	var b := SlimBar.new()
	b.position = pos
	b.size = size
	b.set("col", fill)
	b.set("tips", false)
	b.set("centered", centered)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


func _set_bar(f: Control, ratio: float) -> void:
	f.call("snap", ratio)


static func _posture_col(r: float) -> Color:
	return POSTURE_COL.lerp(UiStyle.CINNABAR, smoothstep(0.45, 0.95, r))


func _refresh_combat(p: Player) -> void:
	var m := p.melee
	var vs := get_viewport().get_visible_rect().size
	var air_on := p.st == Player.St.AIR and p.air.engaged()
	var vis := (p.st == Player.St.GROUND and m.engaged()) or air_on
	_combat.visible = vis
	var pst_on := vis and not air_on
	_p_pst.visible = pst_on
	_p_pst_lab.visible = pst_on
	if pst_on:
		var x := vs.x * 0.5 - 210.0
		var y := vs.y - 150.0
		_p_pst.position = Vector2(x, y)
		_p_pst_lab.position = Vector2(x + 430.0, y - 9.0)
		_set_bar(_p_pst, m.posture_ratio())
		_p_pst.set("col", _posture_col(m.posture_ratio()))

	var tv: Variant = p.air.target if air_on else m.target
	var t: Node3D = null
	if is_instance_valid(tv) and (tv as Node3D).has_method("state_name"):
		t = tv   # 木桩 / Boss 没有这套面板；已释放的目标（搜打撤的怪）不取
	# 2026-11-24 用户：擂台对决时右上角这块和顶上的对决血条重复，不要了（对手的架势 / 破绽本来也用不上：陪练和真人都不会破绽）
	# 2026-12-08 用户：「血条不要做在屏幕上了，做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」→ 右上这块不再显示，
	# 锁着打的目标交给目标牌（scripts/vivid/target_tag.gd）一直挂着（右上角那块老目标面板删了）
	if vis and t != null and is_instance_valid(t) and not _in_duel():
		TargetTag.hold(t)


## 技能格里的名字 + 说明（2026-12-08）：每行不折，最宽的一行放不下就把字缩小（14 → 最小 11），文字没变就不重算
func _set_name(lab: Label, txt: String) -> void:
	if lab.text == txt:
		return
	lab.text = txt
	var f := lab.get_theme_font("font")
	var fs := 14
	if f != null:
		while fs > 11:
			var w := 0.0
			for ln: String in txt.split("\n"):
				w = maxf(w, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			if w <= lab.size.x:
				break
			fs -= 1
	lab.add_theme_font_size_override("font_size", fs)


## 纸面上的字：墨色、不描边
func _mk_ink(text: String, size: int, col := UiStyle.TEXT_INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _mk(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", UiStyle.TEXT)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 0.92))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## PF-14e（R-21）：F1 调试信息（_info 飞行 / 飞剑参数、_speed 速度高度）和宣传片档的境界名（_title）都不是战斗即时数值——
## 藏着时不拼字；显示时 _info / _speed 按 10 Hz 刷新（刚显示出来的那一帧立即刷新），字没变不重设 text。
## 气血 / 灵力 / 架势 / 技能冷却 / 觉醒条在 _refresh_combat / plate.refresh / _refresh_air 里，照旧每帧。
## `--pf14e-baseline` 走改前逻辑（每帧拼、每帧赋值），给 _tasks/perf/pf14e_ui_cost.gd 对照。
const PF14E_HINT_MS := 100
var _pf14e_base := OS.get_cmdline_user_args().has("--pf14e-baseline")
var _hint_next_ms := 0
var _hint_on_prev := false
var pf14e_us := 0              # 探针读：refresh 累计耗时（微秒）
var pf14e_sets := 0            # 探针读：经 _pf14e_txt 实际赋值 text 的次数

## PF-14f（R-21 延续）：refresh 里非即时的部分不再每帧硬算硬写——
## · 境界条 / 境界名的 modulate 只在境界变了时写；速度读数的透明度、头像按钮显隐值没变不写；
## · 玩家牌摆放、洞府按钮位置、小地图挂接只在视口尺寸 / 档位（底部条、触屏、关卡）变了时重算；
## · 右上入口排布（含按等级开放的显隐 / 锁）在「洞府按钮显隐、视口、玩家牌宽」变了时立即重排，否则 10 Hz 复查（等级变化最多晚 100 ms）；
## · F1 说明只在英雄 / 武器变了时比对；准星只在锁定程度变了时重画。
## 气血 / 灵力 / 架势 / 技能冷却 / 觉醒条 / 连击（_refresh_combat、plate.refresh、_refresh_air）照旧每帧。
## `--pf52d-baseline` 或 `--pf14f-baseline` 走改前逻辑；pf14f_parts = true 时按子项累计耗时到 pf14f_us（探针打开，平时关）。
const PF14F_SLOW_MS := 100
var _pf14f_base := OS.get_cmdline_user_args().has("--pf52d-baseline") or OS.get_cmdline_user_args().has("--pf14f-baseline")
var pf14f_parts := false       # 探针开：按子项计时
var pf14f_us := {}             # 探针读：子项名 → 累计微秒
var _pf14f_t := 0
var _pf14f_ridx := -1          # 境界条 / 境界名上次按哪一境着色
var _pf14f_spd_a := -1.0       # 速度读数上次的透明度
var _pf14f_hid := "\u0001"     # F1 说明上次比对时的英雄 / 武器
var _pf14f_wpn := "\u0001"
var _pf14f_bag_vs := Vector2(-1, -1)
var _pf14f_pp_key := Vector3(-1, -1, -1)      # 玩家牌摆放：(视口宽, 视口高, 档位位：底部条 1 + 触屏 2)
var _pf14f_lm_lv: Variant = null              # 小地图挂接：上次看到的关卡和 want
var _pf14f_lm_want := false
var _pf14f_lm_init := false
var _dk_on := false            # 右上入口：上次排布时的输入
var _dk_vs := Vector2(-1, -1)
var _dk_left := -1.0
var _dk_next := 0


## 子项计时：记下从上一个点到这里的耗时（只在 pf14f_parts 打开时调用）
func _pf14f_lap(k: String) -> void:
	var t := Time.get_ticks_usec()
	pf14f_us[k] = int(pf14f_us.get(k, 0)) + t - _pf14f_t
	_pf14f_t = t


## 改字：字没变就不赋值（对照档照旧每次赋值），顺手记次数
func _pf14e_txt(l: Label, s: String) -> void:
	if _pf14e_base or l.text != s:
		l.text = s
		pf14e_sets += 1


func refresh(p: Player, sm: SwordManager) -> void:
	var pf_t0 := Time.get_ticks_usec()
	var parts := pf14f_parts
	if parts:
		_pf14f_t = pf_t0
	# 沿用主界面的刷新路径，让性能读数在切图后继续采样。
	_refresh_perf_readout()
	if parts:
		_pf14f_lap("perf")
	var r := p.realm
	var cb: Color = r["col_b"]
	if _pf14f_base or p.realm_idx != _pf14f_ridx:      # PF-14f：境界色只随境界变
		_pf14f_ridx = p.realm_idx
		for i in _strip.size():
			_strip[i].modulate = Color.WHITE.lerp(cb, 0.6) if i == p.realm_idx else Color(1, 1, 1, 0.45)
		_title.modulate = Color.WHITE.lerp(cb, 0.45)
	if _pf14e_base or _title.is_visible_in_tree():
		_pf14e_txt(_title, "%s" % r["name"])
	# 2026-12-12 合并：develop 的 PK-01 也按「藏着不拼」做了一遍（条件含 _speed），这里并进来：_info 或 _speed 显示着才拼
	var hint_on := _info.is_visible_in_tree() or _speed.is_visible_in_tree()
	var now_ms := Time.get_ticks_msec()
	if _pf14e_base or (hint_on and (not _hint_on_prev or now_ms >= _hint_next_ms)):
		_hint_next_ms = now_ms + PF14E_HINT_MS
		var blink_txt := "%dm · %dm/s" % [int(r["blink"]), int(r["blink_spd"])] if float(r["blink"]) > 0.0 else "未掌握"
		var sw_txt := "未召出（Q）"
		if sm.is_ready():
			sw_txt = "%d 柄 · 剩 %ds" % [sm.swords.size(), int(ceil(sm.time_left()))]
		elif sm.active:
			sw_txt = "召剑中 %d/%d" % [sm.swords.size(), int(r["swords"])]
		var art := Realm.art_info(r)
		var spell_txt := "空战斗法：共鸣者起"
		if Realm.art(r) > 0:
			spell_txt = "空战剑诀 Z/X/C：%s　E 长按连发：%s %d 柄/秒" % [" · ".join(PackedStringArray(art["stages"])), art["volley"], int(r["volley"])]
		_pf14e_txt(_info, "飞行方式：%s\n飞剑阵：%s　阵型 %s · %s　出剑间隔 %.2fs　连斩 %d　索敌 %dm　自动出剑：%s\n%s\n遁速上限：%d m/s　闪现：%s　状态：%s" % [
			r["flight"], sw_txt, art["form"], art["strike"], float(r["atk_cd"]), int(r["chain"]), int(r["range"]),
			"开" if sm.auto_attack else "关", spell_txt, int(r["speed"]), blink_txt, p.state_text()])
		_pf14e_txt(_speed, "%d m/s　高度 %dm" % [int(round(p.speed())), int(round(p.global_position.y))])
	_hint_on_prev = hint_on
	var spd_a := 1.0 if p.st != Player.St.GROUND else 0.0
	if _pf14f_base or spd_a != _pf14f_spd_a:
		_pf14f_spd_a = spd_a
		_speed.modulate.a = spd_a
	if parts:
		_pf14f_lap("text")
	_refresh_combat(p)
	if parts:
		_pf14f_lap("combat")
	_refresh_cross(p)
	if parts:
		_pf14f_lap("cross")
	var vs := get_viewport().get_visible_rect().size
	_place_plate(vs)
	_tick_level_map()
	if parts:
		_pf14f_lap("place")
	plate.refresh(p)
	if parts:
		_pf14f_lap("plate")
	if _unl == null:
		_unl = UnlockUI.new()
		_unl.set("hud", self)
		add_child(_unl)
	_unl.call("tick", p)      # 开放演出（主城里）/ 第一次用的引导（关卡里）
	if parts:
		_pf14f_lap("unl")
	_hub_notes()
	if _pf14f_base:
		if _help_key(p) != _help_for:
			_build_help(p)
	elif p.hero_id != _pf14f_hid or p.weapon != _pf14f_wpn:      # PF-14f：英雄 / 武器没变就不拼说明键
		_pf14f_hid = p.hero_id
		_pf14f_wpn = p.weapon
		if _help_key(p) != _help_for:
			_build_help(p)
	if parts:
		_pf14f_lap("hub_help")
	# 右上角的洞府按钮：只在大厅（大世界里那个位置是 raid_hud.gd 的背包按钮）。显隐每帧判（点得到点不到要即时），位置只随视口变
	_bag_btn.visible = (not compact or lobby) and not trailer and get_parent().get("level") == null and not _cine_busy()
	if _bag_btn.visible and (_pf14f_base or vs != _pf14f_bag_vs):
		_pf14f_bag_vs = vs
		_bag_btn.position = UiStyle.corner_pos(vs)
	_layout_dock()
	if parts:
		_pf14f_lap("dock")
	_refresh_air(p)
	if parts:
		_pf14f_lap("air")
	pf14e_us += Time.get_ticks_usec() - pf_t0


# ---------- 空战斗法：技能栏 / 连击数 / 蓄力条 ----------

func _build_air() -> void:
	_sk_root = Control.new()
	_sk_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sk_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = font
	_sk_root.theme = th
	add_child(_sk_root)
	for i in 4:
		var box := ColorRect.new()     # 深色小块 + 白细边 + 顶上一道粉，冷却从上往下盖一层境界色（2026-12-08 晴空漫画风）
		box.color = Color(0.06, 0.07, 0.12, 0.84)
		box.size = Vector2(118, 46)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sk_root.add_child(box)
		_sk_box.append(box)
		var cd := ColorRect.new()
		cd.color = Color(0.35, 0.62, 1.0, 0.4)
		cd.size = Vector2(118, 46)
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(cd)
		_sk_cd.append(cd)
		var en := ColorRect.new()
		en.position = Vector2(2, 41)
		en.size = Vector2(114, 3)
		en.mouse_filter = Control.MOUSE_FILTER_IGNORE
		en.visible = false
		box.add_child(en)
		_sk_en.append(en)
		var rim := Panel.new()
		rim.add_theme_stylebox_override("panel", VK.sbox({"fill": Color(0, 0, 0, 0), "line": Color(1, 1, 1, 0.7), "line_w": 2.0, "top": VK.PINK, "top_w": 3.0}))
		rim.size = Vector2(118, 46)
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(rim)
		var key := _mk_ink(["E", "Z", "X", "C"][i], 24, VK.LIME)
		key.add_theme_font_override("font", VK.title())
		key.add_theme_color_override("font_outline_color", VK.INK)
		key.add_theme_constant_override("outline_size", 5)
		key.position = Vector2(8, 6)
		box.add_child(key)
		_sk_key.append(key)
		var nm := _mk_ink("", 14)
		nm.position = Vector2(27, 4)
		nm.size = Vector2(89, 40)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.clip_text = true       # 不自动折行：名字 / 说明各占一行，太长就缩字（_set_name），免得折成三行冒出格子
		box.add_child(nm)
		_sk_name.append(nm)
	_fr_box = ColorRect.new()
	_fr_box.color = Color(0.06, 0.07, 0.12, 0.84)
	_fr_box.size = Vector2(118, 46)
	_fr_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fr_box.visible = false
	_sk_root.add_child(_fr_box)
	_fr_cd = ColorRect.new()
	_fr_cd.color = Color(0.3, 0.6, 0.9, 0.42)
	_fr_cd.size = Vector2(118, 46)
	_fr_cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fr_box.add_child(_fr_cd)
	var frim := Panel.new()
	frim.add_theme_stylebox_override("panel", VK.sbox({"fill": Color(0, 0, 0, 0), "line": Color(1, 1, 1, 0.7), "line_w": 2.0, "top": VK.LIME, "top_w": 3.0}))
	frim.size = Vector2(118, 46)
	frim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fr_box.add_child(frim)
	_fr_key = _mk_ink("X", 24, DRAGON_COL)
	_fr_key.add_theme_font_override("font", VK.title())
	_fr_key.add_theme_color_override("font_outline_color", VK.INK)
	_fr_key.add_theme_constant_override("outline_size", 5)
	_fr_key.position = Vector2(8, 6)
	_fr_box.add_child(_fr_key)
	_fr_name = _mk_ink("化龙", 14)
	_fr_name.position = Vector2(27, 4)
	_fr_name.size = Vector2(89, 40)
	_fr_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fr_name.clip_text = true
	_fr_box.add_child(_fr_name)
	_wpn_lab = _mk("", 18)
	_wpn_lab.visible = false
	_sk_root.add_child(_wpn_lab)
	_combo_lab = _mk("", 58)
	_combo_lab.add_theme_font_override("font", VK.title())
	_combo_lab.add_theme_color_override("font_color", VK.YELLOW)
	_combo_lab.add_theme_color_override("font_outline_color", VK.INK)
	_combo_lab.add_theme_constant_override("outline_size", 12)
	_sk_root.add_child(_combo_lab)
	_combo_sub = _mk("", 20)
	_combo_sub.add_theme_font_override("font", VK.title())
	_sk_root.add_child(_combo_sub)
	_chg = _bar(_sk_root, Vector2.ZERO, Vector2(200, 7), POSTURE_COL)
	_clash_lab = _mk("", 36)
	_clash_lab.add_theme_font_override("font", VK.title())
	_clash_lab.add_theme_color_override("font_outline_color", VK.INK)
	_clash_lab.add_theme_constant_override("outline_size", 9)
	_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	_sk_root.add_child(_clash_lab)
	_awk_lab = _mk("", 20)
	_awk_lab.add_theme_font_override("font", VK.title())
	_sk_root.add_child(_awk_lab)
	# 2026-11-25 觉醒槽画成一根条（原来只有一行「觉醒 N%」的字），满了发金光
	_awk_vb = SlimBar.new()      # 2026-12-17 换成圆润描边细条（和底部状态条同款）
	_awk_vb.set("segs", 10)
	_awk_vb.set("edge_w", 1.6)
	_awk_vb.set("sheen", true)
	_sk_root.add_child(_awk_vb)
	if touch:
		for b in _sk_box:
			b.visible = false


## 正式关卡里不要满屏的操作说明：只留血条、技能冷却这些打起来要看的
func set_compact(on: bool) -> void:
	compact = on
	for n in _hints:
		n.visible = show_hints and not trailer and not touch and not on
	if _strip_row != null:
		_strip_row.visible = show_hints and not touch and not on and not _hero_help      # 英雄档：境界条没用（改不了战斗档）
	if _title != null:
		_title.visible = trailer and not on     # 境界名平时在玩家牌上；录宣传片不要玩家牌，留这行大字
	if plate != null:
		plate.visible = not trailer


## 2026-11-23：连击伤害 combo_dmg 累加的是原始数（base(境界) × 倍率，air_melee.gd 里，这次不动）；大世界里按 raid_manager
## 记的「最近一次 实伤 / 原始」（dmg_ratio）折成和飘字同一个口径。大厅（没有 mgr）照旧写原始数
func _combo_ratio() -> float:
	if plate == null:
		return 1.0
	var mgr: Variant = plate.get("raid")
	if mgr == null or not is_instance_valid(mgr):
		return EnemyDummy.shown_dmg(plate, 1.0)      # 主城：和木人 / 刀客 / 剑冢首领的飘字同一个口径
	var k: Variant = (mgr as Object).get("dmg_ratio")
	if k == null or not (k is float or k is int) or float(k) <= 0.0:
		return 1.0
	return float(k)


const LEGACY_KEYS := ["E", "Z", "X", "C"]
const HERO_KEYS := ["E", "Z", "Q", "R"]


## 键字 / 技能名字色只在变了的时候改（每帧 add_theme_color_override 会让 Label 重排）
func _ink_key(i: int, key: String, name_col: Color) -> void:
	if not _pf14g_base:      # PF-14g：和上次写的比（不再每帧读 text、查主题色）
		if key != _g_key[i]:
			_g_key[i] = key
			_sk_key[i].text = key
		if name_col != _g_nc[i]:
			_g_nc[i] = name_col
			_sk_name[i].add_theme_color_override("font_color", name_col)
		return
	if _sk_key[i].text != key:
		_sk_key[i].text = key
	if _sk_name[i].get_theme_color("font_color") != name_col:
		_sk_name[i].add_theme_color_override("font_color", name_col)


## 2026-12-03 桌面的「兵器」一行（手机上是右下的「换」）：手里那把 + 开放了的几把的键位；拿着法诀时技能框收起，这行写「J 放法诀」
func _refresh_weapon_lab(p: Player, hero_ui: bool, x0: float, y0: float) -> void:
	var g := not _pf14g_base
	var opened: Array = p.weapons_open() if hero_ui else []
	var wv := hero_ui and not touch and not trailer and (opened.size() >= 2 or p.fajue_mode())
	if not g or int(wv) != _g_wl_vis:
		_g_wl_vis = int(wv)
		_wpn_lab.visible = wv
	if not wv:
		return
	var fj := p.fajue_mode()
	var why := p.swap_block()
	# PF-14g：开放的兵器、手里那把、法诀态、不能换的原因都没变就不拼串
	if not g or p.weapon != _g_wl_cur or fj != _g_wl_fj or why != _g_wl_why or opened != _g_wl_open:
		_g_wl_cur = p.weapon
		_g_wl_fj = fj
		_g_wl_why = why
		_g_wl_open = opened.duplicate()
		var parts: PackedStringArray = []
		for w: String in opened:
			var d: Dictionary = HeroDefs.weapon(w)
			var nm := str(d.get("name", w))
			parts.append(("【%s %s】" if w == p.weapon else "%s %s") % [str(d.get("key", "")), nm])
		var t := "兵器　" + "　".join(parts)
		if opened.size() >= 2:
			t += "　· Tab 换"
		if fj:
			t += "　　J / 左键 放法诀"
		if why.length() > 4:
			t += "　（%s）" % why
		_wpn_lab.text = t
	var wp := Vector2(x0, y0 - 34.0)
	if not g or wp != _g_wl_pos:
		_g_wl_pos = wp
		_wpn_lab.position = wp


## 2026-11-24 搜打撤 PvP 重构：英雄档（player.hero_id != ""）的桌面技能框 —— E / Z / Q / R 四格，每格读技能脚本的
## skill_info(i)（{key, name, desc, cd, mp, cd_ratio, ready, awake_name?, awake_only?}，kit_yujian.gd / kit_canghong.gd）：
## 名字（苍鸿觉醒后换成 瞬狱 / 剑域 / 天斩 / 万剑归宗，字转朱色）、灵力、冷却从上往下盖。
## 御剑的 R（大罡剑阵）只在 kit.btn_visible(3)（觉醒中）露出来；御剑的 Z 照老框写下一式的名字和灵力（三式轮放）。手机不画（冷却画在触屏键上）
# 只调用读取界面所需的方法。传承视图没有单机动作和输入入口。
func _refresh_hero_skills(p: Player, kit: Object, x0: float, y0: float, lc: Color) -> void:
	var a := p.air
	var aw := a.awake_t > 0.0
	var g := not _pf14g_base
	# PF-14g：has_method 只在换了技能脚本实例时查；法诀态一帧内不变，提到循环外
	var k_bv: bool
	var k_tt: bool
	var k_ch: bool
	if g:
		var kid := kit.get_instance_id()
		if kid != _g_kit_id:
			_g_kit_id = kid
			_g_k_bv = kit.has_method("btn_visible")
			_g_k_tt = kit.has_method("touch_text")
			_g_k_ch = kit.has_method("skill_charges")
		k_bv = _g_k_bv
		k_tt = _g_k_tt
		k_ch = _g_k_ch
	var remote := kit == room_meter
	var fj := not remote and p.fajue_mode()
	var cd_col := Color(lc.r, lc.g, lc.b, 0.45)
	for i in 4:
		var box := _sk_box[i]
		if not g:
			box.visible = not touch and not fj and (not kit.has_method("btn_visible") or bool(kit.call("btn_visible", i)))      # 2026-12-03 拿着法诀：四格收起
			if not box.visible:
				continue
			box.position = Vector2(x0 + 124.0 * float(i), y0)
		else:
			var bv := not touch and not fj and (not k_bv or bool(kit.call("btn_visible", i)))
			if int(bv) != _g_bvis[i]:
				_g_bvis[i] = int(bv)
				box.visible = bv
			if not bv:
				continue
			var bp := Vector2(x0 + 124.0 * float(i), y0)
			if bp != _g_bpos[i]:
				_g_bpos[i] = bp
				box.position = bp
		var v: Variant = kit.call("skill_info", i)
		var info: Dictionary = v if v is Dictionary else {}
		var nm := str(info.get("name", ""))
		var mp := float(info.get("mp", 0.0))
		# 御剑的三式轮放不能覆盖当前本命 Z。
		if not remote and i == 1 and p.hero_id == "yujian":
			var k: int = a.next_skill()
			nm = a.skill_name(k)
			mp = a.skill_cost(k)
		var locked := bool(info.get("locked", false))
		var fuel := float(info.get("fuel", -1.0))      # 2026-11-27 化龙二期：按住喷火中，这一格写剩余火量（秒）、底下一条火量
		if not g:
			var sub := "灵力 %d" % int(roundf(CS.mp_shown(p.realm_idx, mp))) if mp > 0.0 else ""
			if kit.has_method("touch_text") and str(kit.call("touch_text", i)) == "收":
				sub = "再按收起"      # 御剑飞剑阵开着
			if locked:
				sub = "Lv%d 解锁" % int(info.get("unlock_lv", 1))      # 2026-11-26 上古传承：熟练没到的技能
			if kit.has_method("skill_charges") and not locked:
				var chg: Vector2i = kit.call("skill_charges", i)      # 2026-12-01 佛掌第三版：段数制的技能（佛光掌三段）写「剩几 / 共几」
				if chg.y > 1:
					sub = "%d/%d" % [chg.x, chg.y]
			if fuel >= 0.0:
				sub = "火 %.1fs" % maxf(float(info.get("fuel_s", 0.0)), 0.0)
			_set_name(_sk_name[i], nm + ("\n" + sub if sub != "" else ""))
		else:
			# PF-14g：说明行先按显示精度记成 (种类, 数, 数)——整数灵力、Lv、段数；变了（或名字变了）才拼串。火量带一位小数，喷火时每帧拼
			var sk := Vector3i(0, int(roundf(CS.mp_shown(p.realm_idx, mp))), 0) if mp > 0.0 else Vector3i(5, 0, 0)
			if k_tt and str(kit.call("touch_text", i)) == "收":
				sk = Vector3i(1, 0, 0)
			if locked:
				sk = Vector3i(2, int(info.get("unlock_lv", 1)), 0)
			if k_ch and not locked:
				var chg2: Vector2i = kit.call("skill_charges", i)
				if chg2.y > 1:
					sk = Vector3i(3, chg2.x, chg2.y)
			if fuel >= 0.0:
				sk = Vector3i(4, 0, 0)
			if sk.x == 4 or sk != _g_sub[i] or nm != _g_nm[i]:
				_g_sub[i] = sk
				_g_nm[i] = nm
				var sub2 := ""
				match sk.x:
					0:
						sub2 = "灵力 %d" % sk.y
					1:
						sub2 = "再按收起"
					2:
						sub2 = "Lv%d 解锁" % sk.y
					3:
						sub2 = "%d/%d" % [sk.y, sk.z]
					4:
						sub2 = "火 %.1fs" % maxf(float(info.get("fuel_s", 0.0)), 0.0)
				_set_name(_sk_name[i], nm + ("\n" + sub2 if sub2 != "" else ""))
		var changed := bool(info.get("aw", aw and (info.has("awake_name") or bool(info.get("awake_only", false)))))
		var kc := UiStyle.CINNABAR
		if bool(info.get("dragon", false)):
			# 2026-11-26 化龙中：四格键字换龙色；晚上起按槽觉醒（这一格用的是觉醒版才转金赤），颜色读传承的 def.palette
			kc = _layer_ui_col(p, changed)
		if g:
			if kc != _g_kc[i]:
				_g_kc[i] = kc
				_sk_key[i].add_theme_color_override("font_color", kc)
		elif _sk_key[i].get_theme_color("font_color") != kc:
			_sk_key[i].add_theme_color_override("font_color", kc)
		_ink_key(i, HERO_KEYS[i], UiStyle.CINNABAR if changed else UiStyle.TEXT_INK)
		# 冷却遮罩：先算出这一帧最终的高和色（冷却 → 火量 → 锁着，后者覆盖前者，和改前一样），值变了才写
		var cdh := 46.0 * clampf(float(info.get("cd_ratio", 0.0)), 0.0, 1.0)
		var cdc := cd_col
		if fuel >= 0.0:
			# 用掉的火量从上往下盖一层传承色（剩得越少盖得越多；停火后才换回冷却）
			cdh = 46.0 * clampf(1.0 - fuel, 0.0, 1.0)
			var fc := _layer_ui_col(p, changed)
			cdc = Color(fc.r, fc.g, fc.b, 0.5)
		if locked:
			cdh = 46.0
			cdc = Color(0.1, 0.1, 0.12, 0.38)      # 锁着：整格压一层暗
		if not g or cdh != _g_cdh[i]:
			_g_cdh[i] = cdh
			_sk_cd[i].size.y = cdh
		if not g or cdc != _g_cdc[i]:
			_g_cdc[i] = cdc
			_sk_cd[i].color = cdc
		# 2026-11-30 化龙三期：能量制的技能（龙息：松手不进冷却、喷光才进）格子底下一条能量，冷却中是空的、转完回满
		var en := float(info.get("energy", -1.0))
		var env := en >= 0.0 and not locked
		if not g or int(env) != _g_env[i]:
			_g_env[i] = int(env)
			_sk_en[i].visible = env
		if en >= 0.0:
			var enw := 114.0 * clampf(en, 0.0, 1.0)
			if not g or enw != _g_enw[i]:
				_g_enw[i] = enw
				_sk_en[i].size.x = enw
			var ec := _layer_ui_col(p, changed).lightened(0.3)
			var enc := Color(ec.r, ec.g, ec.b, 0.95)
			if not g or enc != _g_enc[i]:
				_g_enc[i] = enc
				_sk_en[i].color = enc
		var bm := Color(0.8, 0.8, 0.84, 0.82) if locked else (Color(1, 1, 1, 1.0) if bool(info.get("ready", true)) else Color(0.82, 0.82, 0.84, 0.7))
		if not g or bm != _g_mod[i]:
			_g_mod[i] = bm
			box.modulate = bm
	_refresh_fruit(p, x0 - 124.0, y0)


## 传承的键字色（def.palette 的 ui / ui_aw；没有就退回老的龙色）
func _layer_ui_col(p: Player, aw: bool) -> Color:
	var fr: Node = p.fruit
	if fr != null and fr.has_method("pal"):
		return fr.call("pal", "ui_aw" if aw else "ui", DRAGON_AW_COL if aw else DRAGON_COL)
	return DRAGON_AW_COL if aw else DRAGON_COL


## 第 5 格「X 化龙」（2026-11-26 晚 上古传承：写本命那枚的名字；没有本命不显示。§十四：不写份数，冷却中写剩几秒）
func _refresh_fruit(p: Player, x: float, y: float) -> void:
	if _fr_box == null:
		return
	# 冷却和虚弱即使已经退回兵器也要保留，直到本人新包清空。
	var remote := room_meter != null and room_meter.id != ""
	var fr: Object = p.fruit
	if remote:
		fr = room_meter
	var g := not _pf14g_base
	var fv := not touch and fr != null and (remote or bool(fr.call("has_equip")))
	if not g or int(fv) != _g_fr_vis:
		_g_fr_vis = int(fv)
		_fr_box.visible = fv
	if not fv:
		return
	var fp := Vector2(x, y)
	if not g or fp != _g_fr_pos:
		_g_fr_pos = fp
		_fr_box.position = fp
	var aw := p.air.awake_t > 0.0
	var nm := str(fr.call("display_name"))
	var act := bool(fr.get("active"))
	var kcol := _layer_ui_col(p, false).lightened(0.62 if act else 0.0)      # 传承中底色是深的传承色：键字提亮
	if g:
		if kcol != _g_fr_kc:      # PF-14g：和上次写的比，不再每帧查主题色
			_g_fr_kc = kcol
			_fr_key.add_theme_color_override("font_color", kcol)
	elif _fr_key.get_theme_color("font_color") != kcol:
		_fr_key.add_theme_color_override("font_color", kcol)
	var col: Color
	var cdh: float
	var cdc: Color
	var mod: Color
	if act:
		var t := int(ceilf(float(fr.get("fruit_t"))))
		var aw_look := aw and bool(fr.call("any_awakened"))
		# 骑乘攻键独立火池用第二行显示，不能混入 E 口的剩余秒数。
		var flame := room_meter.attack_ticks if remote else -1
		var tk := Vector3i(0, t, 2 * (flame + 1) + int(aw))      # PF-14g：按显示精度（整秒）比较，变了才拼串
		if not g or tk != _g_fr_tk or nm != _g_fr_nm:
			_g_fr_tk = tk
			_g_fr_nm = nm
			var txt := "%s %ds" % [nm, t] + ("\n觉醒中" if aw else "")
			if flame >= 0:
				txt = "%s %ds\n攻火 %.1fs" % [nm, t, float(flame) * RoomMeter.STEP]
			_set_name(_fr_name, txt)
		col = Color(_layer_ui_col(p, aw_look).darkened(0.38), 0.94)      # 深色底（界面是墨玉调，浅底上白字看不清）
		cdh = 46.0 * (1.0 - float(fr.call("ratio")))
		cdc = Color(0.05, 0.08, 0.12, 0.18)
		mod = Color.WHITE
	else:
		var weak := float(fr.get("weak_t")) > 0.0
		var cd := float(fr.get("cd_t"))
		var cds := int(ceilf(cd))
		var tk2 := Vector3i(1, 0, 0) if weak else (Vector3i(2, cds, 0) if cd > 0.0 else Vector3i(3, 0, 0))
		if not g or tk2 != _g_fr_tk or nm != _g_fr_nm:
			_g_fr_tk = tk2
			_g_fr_nm = nm
			var txt2 := "虚弱" if weak else (("%s %ds" % [nm, cds]) if cd > 0.0 else nm)
			_set_name(_fr_name, txt2)
		col = Color(UiStyle.SURF, 0.86)
		cdh = 46.0 * float(fr.call("cd_ratio"))
		cdc = Color(0.3, 0.6, 0.9, 0.42)
		# 此处只影响灰度，重吃的实际条件继续由服务端检查。
		mod = Color.WHITE if not remote and bool(fr.call("can_eat")) else Color(0.82, 0.82, 0.84, 0.7)
	if not g or col != _g_fr_col:
		_g_fr_col = col
		_fr_box.color = col
	if not g or cdh != _g_fr_cdh:
		_g_fr_cdh = cdh
		_fr_cd.size.y = cdh
	if not g or cdc != _g_fr_cdc:
		_g_fr_cdc = cdc
		_fr_cd.color = cdc
	if not g or mod != _g_fr_mod:
		_g_fr_mod = mod
		_fr_box.modulate = mod


## 英雄档的技能框 / 觉醒槽落地也留着的场合：任何关卡里（2026-11-25 主干解耦：英雄到处都用，原来只在新图）；主城看 GROUND_SKILLS_IN_HUB
func _ground_skills() -> bool:
	var m := get_parent()
	if m == null:
		return false
	if m.get("level") != null:
		return true
	return GROUND_SKILLS_IN_HUB


## PF-14g：技能栏 / 冷却 / 连击 / 对波 / 蓄力条 / 觉醒条「值没变就不写」。每帧照常算（skill_info、冷却比例、连击、觉醒值），
## 算出来的值和上次写进控件的不一样才写，变了当帧就写，没有任何延迟；文字先按显示精度（整数秒、整数灵力、整百分比、连击数）
## 比较，变了才拼串。缓存只记这一段自己写过的值：这些控件全工程只有 _refresh_air 这一串函数写（grep 过），
## 以后别处要写，就同步调 _pf14g_reset()。英雄档 / 老模式切换时整体清缓存（老模式那段照旧直接写）。
## `--pf52d-baseline` 或 `--pf14g-baseline` 走改前逻辑（每帧照写）。
var _pf14g_base := OS.get_cmdline_user_args().has("--pf52d-baseline") or OS.get_cmdline_user_args().has("--pf14g-baseline")
const _G_NOC := Color(-1, -1, -1, -1)      # 缓存里「没写过」的颜色
const _G_NOV2 := Vector2(-99999, -99999)
var _g_init := false
var _g_hero := false            # 上次是英雄档还是老模式
var _g_on := -1                 # _sk_root.visible（-1 = 没写过，下同）
var _g_kit_id := 0              # 技能脚本实例：换了才重查 has_method
var _g_k_bv := false
var _g_k_tt := false
var _g_k_ch := false
var _g_bvis: Array[int] = []    # 四格：显隐 / 位置 / 名字输入 / 键字 / 键字色 / 名字色 / 冷却遮罩高和色 / 能量条显隐宽色 / 整格 modulate
var _g_bpos: Array[Vector2] = []
var _g_nm: Array[String] = []
var _g_sub: Array[Vector3i] = []
var _g_key: Array[String] = []
var _g_kc: Array[Color] = []
var _g_nc: Array[Color] = []
var _g_cdh: Array[float] = []
var _g_cdc: Array[Color] = []
var _g_env: Array[int] = []
var _g_enw: Array[float] = []
var _g_enc: Array[Color] = []
var _g_mod: Array[Color] = []
var _g_fr_vis := -1             # 第 5 格（传承）
var _g_fr_pos := _G_NOV2
var _g_fr_kc := _G_NOC
var _g_fr_nm := "\u0001"
var _g_fr_tk := Vector3i(-1, -1, -1)
var _g_fr_col := _G_NOC
var _g_fr_cdh := -1.0
var _g_fr_cdc := _G_NOC
var _g_fr_mod := _G_NOC
var _g_wl_vis := -1             # 兵器行
var _g_wl_open: Array = []
var _g_wl_cur := "\u0001"
var _g_wl_fj := false
var _g_wl_why := "\u0001"
var _g_wl_pos := _G_NOV2
var _g_cb_vis := -1             # 连击数 + 连击伤害
var _g_cb_n := -1
var _g_cb_pk := Vector3(-1, -1, -1)
var _g_cb_dmg := -1.0
var _g_cl_vis := -1             # 对波提示
var _g_cl_mode := 0
var _g_cl_vs := _G_NOV2
var _g_ck_vis := -1             # 蓄力条
var _g_ck_vs := _G_NOV2
var _g_ck := -1.0
var _g_ck_col := _G_NOC
var _g_awk_on := -1             # 觉醒条
var _g_awk_lk := Vector4(-1, -1, -1, -1)
var _g_awk_aa := -1.0
var _g_awk_v := -1.0
var _g_awk_col := _G_NOC
var _g_awk_pulse := -1.0
var _g_awk_tk := Vector3i(-1, -1, -1)
var _g_awk_lm := _G_NOC


## 清掉 PF-14g 的写入缓存：下一帧全部重写一遍
func _pf14g_reset() -> void:
	_g_on = -1
	_g_kit_id = 0
	_g_bvis = [-1, -1, -1, -1]
	_g_bpos = [_G_NOV2, _G_NOV2, _G_NOV2, _G_NOV2]
	_g_nm = ["\u0001", "\u0001", "\u0001", "\u0001"]
	_g_sub = [Vector3i(-1, -1, -1), Vector3i(-1, -1, -1), Vector3i(-1, -1, -1), Vector3i(-1, -1, -1)]
	_g_key = ["\u0001", "\u0001", "\u0001", "\u0001"]
	_g_kc = [_G_NOC, _G_NOC, _G_NOC, _G_NOC]
	_g_nc = [_G_NOC, _G_NOC, _G_NOC, _G_NOC]
	_g_cdh = [-1.0, -1.0, -1.0, -1.0]
	_g_cdc = [_G_NOC, _G_NOC, _G_NOC, _G_NOC]
	_g_env = [-1, -1, -1, -1]
	_g_enw = [-1.0, -1.0, -1.0, -1.0]
	_g_enc = [_G_NOC, _G_NOC, _G_NOC, _G_NOC]
	_g_mod = [_G_NOC, _G_NOC, _G_NOC, _G_NOC]
	_g_fr_vis = -1
	_g_fr_pos = _G_NOV2
	_g_fr_kc = _G_NOC
	_g_fr_nm = "\u0001"
	_g_fr_tk = Vector3i(-1, -1, -1)
	_g_fr_col = _G_NOC
	_g_fr_cdh = -1.0
	_g_fr_cdc = _G_NOC
	_g_fr_mod = _G_NOC
	_g_wl_vis = -1
	_g_wl_open = []
	_g_wl_cur = "\u0001"
	_g_wl_why = "\u0001"
	_g_wl_pos = _G_NOV2
	_g_cb_vis = -1
	_g_cb_n = -1
	_g_cb_pk = Vector3(-1, -1, -1)
	_g_cb_dmg = -1.0
	_g_cl_vis = -1
	_g_cl_mode = 0
	_g_cl_vs = _G_NOV2
	_g_ck_vis = -1
	_g_ck_vs = _G_NOV2
	_g_ck = -1.0
	_g_ck_col = _G_NOC
	_g_awk_on = -1
	_g_awk_lk = Vector4(-1, -1, -1, -1)
	_g_awk_aa = -1.0
	_g_awk_v = -1.0
	_g_awk_col = _G_NOC
	_g_awk_pulse = -1.0
	_g_awk_tk = Vector3i(-1, -1, -1)
	_g_awk_lm = _G_NOC


func _refresh_air(p: Player) -> void:
	var g := not _pf14g_base
	var parts := pf14f_parts      # PF-14f / 14g 探针：air 细分子项计时
	var air := p.st == Player.St.AIR
	# 持法诀时也能进入本命，不能让兵器显隐开关吞掉四槽。
	var kit: Object = p.kit if p.hero_id != "" else null
	if room_meter != null and room_meter.active:
		kit = room_meter
	var hero_ui := kit != null and is_instance_valid(kit) and kit.has_method("skill_info")
	if not _g_init or hero_ui != _g_hero:      # PF-14g：英雄档 / 老模式切换（老模式那段直接写控件）时清缓存
		_g_init = true
		_g_hero = hero_ui
		_pf14g_reset()
	# 2026-11-24 F_ui（gap-skills-hidden-ground）：新图里英雄档在地上也露技能框（桌面）和觉醒槽：出生、走路、开箱、打地面的怪都是站着的，
	# 以前得先被打飞 / 腾空才知道有 E Z Q R 和觉醒。地上只露这两样，连击数 / 对波 / 蓄力条照旧只在空中
	var on := (air or (hero_ui and _ground_skills())) and not trailer
	if not g or int(on) != _g_on:
		_g_on = int(on)
		_sk_root.visible = on
	if not on:
		_combo_n = 0
		return
	var a := p.air
	var vs := get_viewport().get_visible_rect().size
	var x0 := vs.x - 4.0 * 124.0 - 18.0
	var y0 := vs.y - 250.0
	var lc := Realm.line_color(p.realm)
	if parts:
		_pf14f_lap("air_head")
	if hero_ui:
		_refresh_hero_skills(p, kit, x0, y0, lc)      # 2026-11-24 英雄档：E Z Q R 四格，读技能脚本
	elif _fr_box != null and (not g or _g_fr_vis != 0):
		_g_fr_vis = 0
		_fr_box.visible = false
	if parts:
		_pf14f_lap("air_skills")
	_refresh_weapon_lab(p, hero_ui, x0, y0)
	if parts:
		_pf14f_lap("air_wpn")
	if not air:
		_combo_n = 0
		if not g or _g_cb_vis != 0:
			_g_cb_vis = 0
			_combo_lab.visible = false
			_combo_sub.visible = false
		if not g or _g_cl_vis != 0:
			_g_cl_vis = 0
			_clash_lab.visible = false
		_g_cl_mode = 0
		if not g or _g_ck_vis != 0:
			_g_ck_vis = 0
			_chg.visible = false
		if parts:
			_pf14f_lap("air_combo")
		_awk_update(vs, a, lc, false)
		if parts:
			_pf14f_lap("air_awk")
		return
	x0 = vs.x - 2.0 * 124.0 - 18.0
	for i in (0 if hero_ui else 4):      # 老模式（hero_id == ""，门 0 木兰草原 / 老演示）：下面原样
		var box := _sk_box[i]
		box.visible = i < 2 and not touch     # 技能栏只剩两格：E 飞剑、Z 诀（下一式）
		if i >= 2:
			continue
		_ink_key(i, LEGACY_KEYS[i], UiStyle.TEXT_INK)      # 从英雄档切回老模式（门 0）时把键字 / 字色换回来；老模式本来就是这个样子
		_sk_en[i].visible = false
		box.position = Vector2(x0 + 124.0 * float(i), y0)
		var ready := true
		var frac := 0.0
		if i == 0:
			_set_name(_sk_name[i], "飞剑点射\n长按连发·对波")
			ready = p.mp >= a.SHOT_MP
		else:
			var k: int = a.next_skill()
			_set_name(_sk_name[i], "%s\n灵力 %d" % [a.skill_name(k), int(roundf(CS.mp_shown(a.player.realm_idx, a.skill_cost(k))))])      # 和玩家牌一样按 60 ~ 300 显示
			ready = a.skill_ready(k)
			frac = a.art_cd()      # 三式共用冷却
		_sk_cd[i].size.y = 46.0 * clampf(frac, 0.0, 1.0)
		_sk_cd[i].color = Color(lc.r, lc.g, lc.b, 0.45)
		box.modulate = Color(1, 1, 1, 1.0) if ready else Color(0.82, 0.82, 0.84, 0.7)
	if parts:
		_pf14f_lap("air_legacy")
	# 连击数：数字变化时弹一下
	if a.combo != _combo_n:
		if a.combo > _combo_n:
			_combo_pop = 1.0
		_combo_n = a.combo
	_combo_pop = maxf(_combo_pop - get_process_delta_time() * 6.0, 0.0)
	var show := a.combo >= 2
	if not g or int(show) != _g_cb_vis:
		_g_cb_vis = int(show)
		_combo_lab.visible = show
		_combo_sub.visible = show
	if show:
		if not g or a.combo != _g_cb_n:      # PF-14g：连击数变了才拼字、换色
			_g_cb_n = a.combo
			_combo_lab.text = "%d 连击" % a.combo
			_combo_lab.modulate = Color.WHITE.lerp(Color(1.0, 0.5, 0.3), clampf(float(a.combo) / 30.0, 0.0, 1.0))
		var cpk := Vector3(vs.x, vs.y, _combo_pop)      # 弹跳走完（_combo_pop = 0）后位置、缩放不再写
		if not g or cpk != _g_cb_pk:
			_g_cb_pk = cpk
			_combo_lab.position = Vector2(vs.x - 330.0, vs.y * 0.36 - 10.0 * _combo_pop)
			_combo_lab.scale = Vector2.ONE * (1.0 + 0.25 * _combo_pop)
			_combo_sub.position = Vector2(vs.x - 322.0, vs.y * 0.36 + 68.0)
		var cdmg := float(a.combo_dmg) * _combo_ratio()
		if not g or cdmg != _g_cb_dmg:      # 伤害数变了才格式化
			_g_cb_dmg = cdmg
			_combo_sub.text = "伤害 %s" % NumFmt.full(cdmg)      # 2026-12-14 战斗里的数不带万 / 亿，写全（同伤害飘字）
	if parts:
		_pf14f_lap("air_combo")
	# 觉醒槽：底部居中一行字
	_awk_update(vs, a, lc, true)
	if parts:
		_pf14f_lap("air_awk")
	# 对波：屏幕中上方提示 + 相持条（借蓄力条）
	var wk: float = a.warn_k()
	var in_cl: bool = a.in_clash()
	var cl_vis := in_cl or wk > 0.0
	if not g or int(cl_vis) != _g_cl_vis:
		_g_cl_vis = int(cl_vis)
		_clash_lab.visible = cl_vis
	# PF-14g：提示字 / 字色 / 位置只在「对波 ↔ 预警 ↔ 没有」切换或视口变了时写（字色每帧覆盖会让 Label 重排）；缩放照旧每帧跳动
	var cl_mode := 0
	if in_cl:
		cl_mode = 1
	elif wk > 0.0:
		cl_mode = 3 if touch else 2
	var cl_new := not g or cl_mode != _g_cl_mode or vs != _g_cl_vs
	_g_cl_mode = cl_mode
	_g_cl_vs = vs
	if in_cl:
		if cl_new:
			_clash_lab.text = "飞剑对波！连点「攻击」"
			_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
			_clash_lab.position = Vector2(vs.x * 0.5 - 240.0, vs.y * 0.2)
		_clash_lab.scale = Vector2.ONE * (1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.03))
	elif wk > 0.0:
		# 预警：对手的飞剑要来了，点「剑」接下来对波（下面的条是剩余时间）
		if cl_new:
			_clash_lab.text = "飞剑来袭！点「剑」对波" if touch else "飞剑来袭！按 E 对波"
			_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
			_clash_lab.position = Vector2(vs.x * 0.5 - 250.0, vs.y * 0.2)
		_clash_lab.scale = Vector2.ONE * (1.1 + 0.1 * sin(Time.get_ticks_msec() * 0.04))
	# 蓄力条：准星下方（对波时是交汇点位置，预警时是剩余时间）
	var ck := a.clash_u() if in_cl else (wk if wk > 0.0 else a.charge_k())
	var ck_vis := ck > 0.0
	if not g or int(ck_vis) != _g_ck_vis:
		_g_ck_vis = int(ck_vis)
		_chg.visible = ck_vis
	if ck_vis:
		if not g or vs != _g_ck_vs:
			_g_ck_vs = vs
			_chg.position = Vector2(vs.x * 0.5 - 100.0, vs.y * 0.5 + 60.0)
		if not g or ck != _g_ck:
			_g_ck = ck
			_set_bar(_chg, ck)
		var ckc := POSTURE_COL if ck < 1.0 else UiStyle.CINNABAR.lerp(lc, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03))
		if not g or ckc != _g_ck_col:
			_g_ck_col = ckc
			_chg.set("col", ckc)
	if parts:
		_pf14f_lap("air_clash")


# ---------- 主城右上角的四个入口（2026-11-24 界面重做）----------
## 用户原话：「英雄的入口单独领出来，仓库跟备战的入口我觉得可以合并成一个入口（备战）……商店也独立成一个单独的入口……段位也单独独立一个入口」。
## 从左到右 英雄 / 备战 / 坊市 / 段位：深色圆片 + 金线图标 + 底下一行小字（scripts/ex/meta_kit.gd 的 round_button）。
## 备战那一颗就是 _bag_btn（在 _ready 里建）；另外三颗在 _dock 里。显隐跟 _bag_btn 走（只在主城）

## 2026-11-26 上古传承：最左边加第 5 颗「传承」（_inh_btn，不进 _dock：_dock 的下标 / 个数别的自检在用），开 scripts/inherit/inherit_ui.gd；
## 有新得的传承、或材料够启灵时圆钮右上角一个小红点（InheritStore.has_news()，约每 0.6 秒查一次）
const META_KIT := "res://scripts/vivid/vk_meta.gd"      # 2026-12-08 入口换成「晴空漫画」白色斜方块（vk_meta.dock_tile）
const INHERIT_UI := "res://scripts/inherit/inherit_ui.gd"
const INHERIT_STORE := "res://scripts/inherit/inherit_store.gd"
const DOCK_D := 84.0
const DOCK_GAP := 16.0
const DOCK_GAP_ART := 2.0           # 用户的入口徽章自带透明边，挨着排（2026-12-08）
var _dock: Array[Button] = []       # [坊市, 境界]（2026-12-03 英雄去掉了）
var _inh_btn: Button                # 传承
var _inh_news := false
var _inh_poll := 0
## 2026-11-30 启灵（抽卡）单独一颗，排在传承左边（用户：「启灵作为一个单独的抽卡页进去，独立开」）：开 inherit_ui 的 open_draw。
## 红点分开：传承 = 有新得未看的，启灵 = 又攒够了材料
var _draw_btn: Button
var _draw_news := false
## 2026-11-30 图鉴也单独一颗，排在最左边（用户：「图鉴也作为一个独立的入口，未来会在这里新增其它类型的图鉴」）：开 inherit_ui 的 open_codex。
## 「有新得未看」的红点跟着图鉴走（传承那颗只剩 养成 / 炼化，不亮红点）
var _codex_btn: Button
## 2026-12-01 法诀（法术 build）单独一颗，排在最左边：开 scripts/fajue/fj_page.gd（星空试诀台 + 诀链）
const FJ_PAGE := "res://scripts/fajue/fj_page.gd"
var _fj_btn: Button


## 一颗入口方块（vk_meta.dock_tile）
func _dock_button(icon_name: String, text: String) -> Button:
	var b: Button = (load(META_KIT) as GDScript).call("dock_tile", icon_name, DOCK_D, text)
	return b


func _build_dock() -> void:
	# 2026-12-03 不再选英雄（一个主角 + 三把武器）：「英雄」入口去掉，_dock = [坊市, 境界]
	for e: Array in [["meta_icon_shop", "坊市", _gate.bind("shop")], ["meta_icon_rank", "境界", _gate.bind("rank")]]:
		var b := _dock_button(str(e[0]), str(e[1]))
		b.visible = false
		b.set_meta("unl", str(Unl.DOCK.get(str(e[1]), "")))
		b.pressed.connect(_dock_press.bind(b, e[2] as Callable))
		b.add_to_group("touch_ui")
		add_child(b)
		_dock.append(b)
	# 2026-12-14 通用进场的脚本（连着载入页、预读清单）先读好、载入页要用的大字先排一遍：第一次点入口那一帧不现读现排
	(load("res://scripts/entry_gate.gd") as GDScript).call("prime", self)
	_inh_btn = _dock_button("meta_icon_inherit", "传承")
	_inh_btn.visible = false
	_inh_btn.set_meta("unl", "inherit")
	_inh_btn.pressed.connect(_dock_press.bind(_inh_btn, _gate.bind("inherit")))
	_inh_btn.add_to_group("touch_ui")
	add_child(_inh_btn)
	_draw_btn = _dock_button("meta_icon_draw", "启灵")
	_draw_btn.visible = false
	_draw_btn.set_meta("unl", "inherit")
	_draw_btn.pressed.connect(_dock_press.bind(_draw_btn, _gate.bind("draw")))
	_draw_btn.draw.connect(_draw_draw_dot)
	_draw_btn.add_to_group("touch_ui")
	add_child(_draw_btn)
	_codex_btn = _dock_button("meta_icon_codex", "图鉴")
	_codex_btn.visible = false
	_codex_btn.set_meta("unl", "inherit")
	_codex_btn.pressed.connect(_dock_press.bind(_codex_btn, _gate.bind("codex")))
	_codex_btn.draw.connect(_draw_inh_dot)
	_codex_btn.add_to_group("touch_ui")
	add_child(_codex_btn)
	_inh_prime()
	_fj_btn = _dock_button("meta_icon_fajue", "法诀")
	_fj_btn.visible = false
	_fj_btn.set_meta("unl", "fajue")
	_fj_btn.pressed.connect(_dock_press.bind(_fj_btn, _gate.bind("fajue")))
	_fj_btn.add_to_group("touch_ui")
	add_child(_fj_btn)


## 七颗排在右上角：图鉴 启灵 传承 英雄 备战 坊市 境界（靠右对齐；后六颗的位置和加图鉴之前一样）
func _layout_dock() -> void:
	if _dock.is_empty():
		return
	var on := _bag_btn.visible
	# PF-14f：洞府按钮显隐、视口、玩家牌右边界任一变了当帧重排；都没变就 10 Hz 复查（按等级开放 / 锁的变化最多晚 100 ms）
	var vs := get_viewport().get_visible_rect().size
	var left := 12.0      # 2026-12-17 玩家条挪到底部正中了，左上角不用再让它
	var now := Time.get_ticks_msec()
	if _pf14f_base or on != _dk_on or vs != _dk_vs or left != _dk_left or now >= _dk_next:
		_dk_on = on
		_dk_vs = vs
		_dk_left = left
		_dk_next = now + PF14F_SLOW_MS
		_layout_dock_apply(on, vs, left)
	if not on:
		return
	_dock_dots()


## 右上入口排布本体（原 _layout_dock 前半段，PF-14f 拆出来按需调用）
func _layout_dock_apply(on: bool, vs: Vector2, left: float) -> void:
	# 2026-12-02 按等级开放：没开放的入口藏起来；离开放只差下一档的那几颗压暗露着、带一把小锁（点了说几层开放），算预告
	var order: Array[Button] = [_fj_btn, _codex_btn, _draw_btn, _inh_btn, _bag_btn, _dock[0], _dock[1]]
	var cur := Unl.lv()
	var nxt := Unl.next_lv(cur)
	var shown: Array[Button] = []
	for b in order:
		if b == null:
			continue
		var uid := str(b.get_meta("unl", ""))
		var need := Unl.lv_of(uid) if uid != "" else 1
		var lock := need > cur
		b.visible = on and (not lock or (need == nxt and (uid != "inherit" or b == _inh_btn)))      # 传承那三颗预告只露「传承」一颗
		if bool(b.get_meta("locked", false)) != lock:
			b.set_meta("locked", lock)
			b.modulate = Color(0.62, 0.62, 0.66, 0.72) if lock else Color.WHITE
			if lock and not b.draw.is_connected(_draw_dock_lock.bind(b)):
				b.draw.connect(_draw_dock_lock.bind(b))
			b.queue_redraw()
		if b.visible:
			shown.append(b)
	if not on:
		return
	# 2026-12-08 入口换成用户的徽章（vk_meta.dock_tile 按徽章定按钮大小，存在 meta base_size）：靠右对齐、从右往左按各颗实际宽度排，藏掉的不占位；
	# 一排放不下（窄屏 / 七颗全开时会压到左上角玩家牌）就整排等比缩小（改按钮 size，不动 scale），最小 0.7
	var want := 0.0
	for i in shown.size():
		var bs0: Vector2 = shown[i].get_meta("base_size", shown[i].size)
		want += bs0.x + (0.0 if i == 0 else (DOCK_GAP_ART if shown[i].has_meta("art") else DOCK_GAP))
	var k := clampf((vs.x - 18.0 - left) / maxf(want, 1.0), 0.7, 1.0)
	var x := vs.x - 18.0
	for i in range(shown.size() - 1, -1, -1):
		var b := shown[i]
		if b.has_meta("art"):
			var sz := ((b.get_meta("base_size") as Vector2) * k).round()
			if b.size != sz:
				b.custom_minimum_size = sz
				b.size = sz
				b.queue_redraw()
		x -= b.size.x
		b.position = Vector2(roundf(x), 10.0)
		x -= (DOCK_GAP_ART if b.has_meta("art") else DOCK_GAP) * k


## 入口红点（每帧：存档 600 ms 问一次，亮着时每帧重画让它跳）
func _dock_dots() -> void:
	# 传承的小红点：隔一会儿问一次存档；亮着时每帧重画（红点会跳）
	if _inh_btn != null:
		var now := Time.get_ticks_msec()
		if now >= _inh_poll:
			_inh_poll = now + 600
			var st := load(INHERIT_STORE) as GDScript
			var n := bool(st.call("any_new"))
			if n != _inh_news:
				_inh_news = n
				if _codex_btn != null:
					_codex_btn.queue_redraw()
			var dn := bool(st.call("draw_news"))
			if dn != _draw_news and _draw_btn != null:
				_draw_news = dn
				_draw_btn.queue_redraw()
		if _inh_news and _codex_btn != null:
			_codex_btn.queue_redraw()
		if _draw_news and _draw_btn != null:
			_draw_btn.queue_redraw()


func _draw_inh_dot() -> void:
	if _inh_news and _codex_btn != null:
		_dock_dot(_codex_btn)


func _draw_draw_dot() -> void:
	if _draw_news:
		_dock_dot(_draw_btn)


func _dock_dot(b: Button) -> void:
	# 红点：粉色圆 + 墨圈 + 白色「!」，轻轻上下跳
	var c := Vector2(b.size.x - 12.0, 8.0 + 2.0 * sin(Time.get_ticks_msec() * 0.008))
	var r := 10.0
	b.draw_circle(c, r + 3.0, Color("161a26"), true, -1.0, true)
	b.draw_circle(c, r, Color("ff3d8e"), true, -1.0, true)
	b.draw_rect(Rect2(c + Vector2(-1.5, -6.0), Vector2(3.0, 7.5)), Color.WHITE)
	b.draw_rect(Rect2(c + Vector2(-1.5, 3.0), Vector2(3.0, 3.0)), Color.WHITE)


## 右上角入口的点击：锁着（预告）的不开，主城里说一句几层开放
func _dock_press(b: Button, open_fn: Callable) -> void:
	if bool(b.get_meta("locked", false)):
		var uid := str(b.get_meta("unl", ""))
		var hub: Variant = get_parent().get("hub") if get_parent() != null else null
		if is_instance_valid(hub) and hub.has_method("say"):
			hub.call("say", "%s · %s" % [Unl.title_of(Unl.entry(uid)), Unl.lock_text(uid)], 2.2)
		return
	open_fn.call()


## 锁着的入口：右下角一枚墨色圆片 + 白锁
func _draw_dock_lock(b: Button) -> void:
	if not bool(b.get_meta("locked", false)):
		return
	var r := b.size.x * 0.17
	var c := Vector2(b.size.x - r * 1.2, b.size.y * 0.55)
	b.draw_circle(c, r * 1.15, Color("161a26"), true, -1.0, true)
	b.draw_arc(c, r * 1.15, 0.0, TAU, 24, Color.WHITE, 2.0, true)
	(load("res://scripts/vivid/vk_icons.gd") as GDScript).call("draw", b, "lock", Rect2(c - Vector2(r, r) * 0.75, Vector2(r, r) * 1.5), Color.WHITE, Color("d4f53c"))


## 2026-12-14 右上七颗入口 / 大厅里的 B 键统一走「通用进场」（scripts/entry_gate.gd，key = fajue / codex / draw / inherit / prep / shop / rank）：
## 先盖通用载入页、要现读的资源交给后台线程，盖严了才调下面的 _open_xxx 真开页 —— 点下去那一帧不再卡在读脚本 / 读贴图 / 搭页上。
## _open_xxx 照旧是当场开页的（自检、hub_hall 直接调它们，不经过进场）；能不能开的条件和它们一样，这里先问一遍（不能开就不盖载入页）。
func _gate(key: String) -> void:
	if _cine_busy():
		return
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return
	if bool(m.get("_switching")) or m.get("level") != null:
		return
	(load("res://scripts/entry_gate.gd") as GDScript).call("open", self, ui, key)


## 点「传承」：开上古传承的全屏页（它自己暂停树、放鼠标，关掉时恢复）。能不能开的条件同 _open_abode。
## draw_only = 点的是「启灵」：只开启灵那一页（没有顶栏 / 页签）
func _open_inherit(draw_only := false, codex_only := false) -> void:
	if _cine_busy():
		return
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return
	if bool(m.get("_switching")) or m.get("level") != null or not ResourceLoader.exists(INHERIT_UI):
		return
	var page: Control = (load(INHERIT_UI) as GDScript).call("open_draw" if draw_only else ("open_codex" if codex_only else "open"), ui, true)
	if page != null:
		page.connect("closed", func() -> void: _inh_poll = 0)


## 点「法诀」：开法诀页（它自己暂停树、藏界面、搭试诀台，关掉时还原）。能不能开的条件同传承
func _open_fajue() -> void:
	if _cine_busy():
		return
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return
	if bool(m.get("_switching")) or m.get("level") != null or not ResourceLoader.exists(FJ_PAGE):
		return
	(load(FJ_PAGE) as GDScript).call("open", ui)


## 传承卡的着色器先画一下（网页兼容渲染器第一次画到才现编，免得第一次开传承页卡一下）：
## 一张 8 像素的卡在左下角画三秒（几乎透明），网格 / 字两种画法都走到，然后删掉
func _inh_prime() -> void:
	var card_path := "res://scripts/inherit/inherit_card.gd"
	if not ResourceLoader.exists(card_path):
		return
	var c: Control = (load(card_path) as GDScript).new()
	# 2026-11-26 fix 轮：照真卡的大小（300 × 450）画、大半在屏幕外——8 像素的小卡会把名字 / 品阶字排成 1 号字，白开几页字库贴图
	c.size = Vector2(300.0, 450.0)
	c.position = Vector2(-260.0, get_viewport().get_visible_rect().size.y - 60.0)
	c.modulate = Color(1, 1, 1, 0.02)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.call("set_card", "hualong", false)
	get_tree().create_timer(3.0, true, false, true).timeout.connect(c.queue_free)
	# 传承页要用的字（字号 × 描边）开机后慢慢先排一遍（scripts/inherit/glyph_prime.gd；只在随包字体时排）
	var gp := "res://scripts/inherit/glyph_prime.gd"
	if ResourceLoader.exists(gp):
		add_child((load(gp) as GDScript).new())


## 开元界面的某一页（shop 坊市 / rank 境界 / prep 备战）：走洞府按钮的同一条路（暂停、放鼠标都在 _open_abode 里），再翻到那一页
func _open_meta(key: String) -> void:
	_open_abode()
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	var ab: Variant = ui.get("_abode") if is_instance_valid(ui) else null
	if is_instance_valid(ab) and (ab as Object).has_method("_set_tab"):
		ab.call("_set_tab", key)


## 2026-12-09 手机大世界：玩家牌换成「底部状态条」摆在屏幕底部正中（player_plate.set_bottom）；别处照旧左上角
const PLATE_BOT_K := 1.0
const LevelMap := preload("res://scripts/vivid/level_minimap.gd")
var _lvmap: Node3D                    # 2026-12-10 没有搜打撤管理器的关卡（涩谷 / 斗法场 / 教学场 …）的左上角小地图（level_minimap.gd）


## 关卡里没有大世界 HUD（raid_hud 自己有小地图）：补一张左上角小地图；离开关卡收掉
func _tick_level_map() -> void:
	var m := get_parent()
	var lv: Variant = m.get("level") if m != null else null
	var want := not lobby and lv != null and is_instance_valid(lv) and not is_instance_valid((lv as Node).get("raid"))
	# PF-14f：关卡和 want 都没变、小地图还在，就不再查 host / 重挂（want 仍每帧判，进出关卡当帧生效）
	if not _pf14f_base and _pf14f_lm_init and want == _pf14f_lm_want and is_same(lv, _pf14f_lm_lv) \
			and (not want or (_lvmap != null and is_instance_valid(_lvmap))):
		return
	_pf14f_lm_init = true
	_pf14f_lm_want = want
	_pf14f_lm_lv = lv
	if want and (_lvmap == null or not is_instance_valid(_lvmap) or _lvmap.get("host") != lv):
		if _lvmap != null and is_instance_valid(_lvmap):
			_lvmap.queue_free()
		_lvmap = LevelMap.new()
		_lvmap.set("host", lv)
		_lvmap.set("player", m.get("player"))
		_lvmap.set("cam", m.get("cam"))
		_lvmap.set("font", m.get("font"))
		_lvmap.set("touch", touch)
		_lvmap.set("ui_parent", self)
		(lv as Node).add_child(_lvmap)      # 挂在关卡下：关卡删了它跟着走
	elif not want and _lvmap != null and is_instance_valid(_lvmap):
		_lvmap.queue_free()
		_lvmap = null
var _awk_a := 0.0                     # 底部状态条模式下觉醒条的显隐（0 ~ 1，跟着有没有蓄力慢慢出 / 收）


## 2026-12-10 关卡里玩家牌摆到底部正中、左上角给小地图；2026-12-17 负责人：「主城的ui也改为跟游戏内一样的，统一样式，把老的代码删掉」
##   → 主城也一样（老的左上角角色牌删了），这里恒为真（留着这个名字：觉醒条等按它摆）
func plate_bottom() -> bool:
	return plate != null


func _place_plate(vs: Vector2) -> void:
	# PF-14f：视口没变就不重摆
	var key := Vector3(vs.x, vs.y, 0.0)
	if not _pf14f_base and key == _pf14f_pp_key:
		return
	_pf14f_pp_key = key
	var bs: Vector2 = Plate.BOT_SIZE * PLATE_BOT_K
	plate.scale = Vector2.ONE * PLATE_BOT_K
	plate.position = Vector2(roundf(vs.x * 0.5 - bs.x * 0.5), roundf(vs.y - bs.y - 6.0))


## 2026-11-25 觉醒槽：底部居中一根细条 + 一行字。英雄档满了提示「点『觉』/ 按 V」直接觉醒（不用再按住聚气），觉醒中条随剩余时间缩短。
## air = 人在空战里（地上觉醒不了：提示先腾空）
func _awk_update(vs: Vector2, a: Node, lc: Color, air: bool) -> void:
	var touch_on := touch
	var w := 240.0
	var x0 := vs.x * 0.5 - w * 0.5
	var y0 := vs.y - 122.0
	var bot := plate_bottom()
	if bot:
		# 底部状态条：觉醒条摆在气血条正上方、同宽（player_plate.BOT_AWK）
		var ar: Rect2 = Plate.BOT_AWK
		w = ar.size.x * plate.scale.x
		x0 = plate.position.x + ar.position.x * plate.scale.x + 4.0
		y0 = plate.position.y + ar.position.y * plate.scale.y + 6.0
	var hero: bool = a.player.hero_id != ""
	# 2026-12-02 按等级开放：觉醒元婴一层开放，之前这条整个藏起来
	var awk_on: bool = not hero or Unl.has("awaken") or a.awake_t > 0.0
	if not _pf14g_base:
		_awk_update_g(a, lc, air, w, x0, y0, bot, hero, awk_on)
		return
	_awk_lab.position = Vector2(x0 + w + 12.0, y0 - 10.0)      # 字放在条的右边：条上面那一行是锁定目标的血条 / 状态，叠在一起看不清
	_awk_vb.position = Vector2(x0 - 4.0, y0 - 6.0)
	_awk_vb.size = Vector2(w + 8.0, 16.0)
	_awk_lab.visible = awk_on
	_awk_vb.visible = awk_on
	if not awk_on:
		return
	# 底部状态条模式：动态显示——攒了觉醒（或正在觉醒）才浮出来，空槽时收掉；出来时从下面顶上来一点
	var want := 1.0 if (not bot or a.awake_t > 0.0 or a.awaken > 0.5) else 0.0
	_awk_a = move_toward(_awk_a, want, get_process_delta_time() * 4.0)
	var aa := _awk_a if bot else 1.0
	_awk_vb.modulate.a = aa
	_awk_lab.self_modulate.a = aa
	_awk_vb.position.y += 8.0 * (1.0 - aa)
	_awk_lab.position.y += 8.0 * (1.0 - aa)
	if a.awake_t > 0.0:
		var full := float(a.get("_awake_dur")) if a.get("_awake_dur") != null else 14.0
		_awk_vb.call("set_value", clampf(a.awake_t / maxf(full, 0.1), 0.0, 1.0), false)
		_awk_vb.set("col", VK.PINK)
		_awk_vb.set("pulse", 0.0)
		_awk_lab.text = "觉醒中 %ds" % int(ceil(a.awake_t))
		_awk_lab.modulate = Color.WHITE.lerp(lc, 0.6)
		return
	var k := clampf(a.awaken / 100.0, 0.0, 1.0)
	if k >= 1.0:
		_awk_vb.call("set_value", 1.0, false)
		_awk_vb.set("col", VK.YELLOW)
		_awk_vb.set("pulse", 1.0)
		var how := ("点「觉」觉醒" if touch_on else "按 V 觉醒") if hero else ("按住「御」聚气觉醒" if touch_on else "按住 V 聚气觉醒")
		_awk_lab.text = "觉醒已满　" + ("" if air else "腾空后") + how
		_awk_lab.modulate = Color(1.0, 0.86, 0.45)
	else:
		_awk_vb.call("set_value", k, false)
		_awk_vb.set("col", Color(lc.r, lc.g, lc.b).lerp(VK.SKY, 0.3))
		_awk_vb.set("pulse", 0.0)
		_awk_lab.text = "觉醒 %d%%" % int(a.awaken)
		_awk_lab.modulate = Color(1, 1, 1, 0.7)


## PF-14g：觉醒条「值没变就不写」版（数值、时机和上面的改前逻辑一致）。布局按 (x0, y0, 宽, 浮出程度) 比较；
## 觉醒条的 set_value / col / pulse 值没变不调（跳过同值 set_value 不影响画面）；
## 字按显示精度（整秒 / 整百分比 / 满条提示的三种开关）比较后才拼串
func _awk_update_g(a: Node, lc: Color, air: bool, w: float, x0: float, y0: float, bot: bool, hero: bool, awk_on: bool) -> void:
	var aa := 1.0
	if awk_on:
		# 底部状态条模式：动态显示——攒了觉醒（或正在觉醒）才浮出来，空槽时收掉；出来时从下面顶上来一点
		var want := 1.0 if (not bot or a.awake_t > 0.0 or a.awaken > 0.5) else 0.0
		_awk_a = move_toward(_awk_a, want, get_process_delta_time() * 4.0)
		aa = _awk_a if bot else 1.0
	var lk := Vector4(x0, y0, w, aa)
	if lk != _g_awk_lk:
		_g_awk_lk = lk
		var dy := 8.0 * (1.0 - aa)
		_awk_lab.position = Vector2(x0 + w + 12.0, y0 - 10.0 + dy)      # 字放在条的右边：条上面那一行是锁定目标的血条 / 状态，叠在一起看不清
		_awk_vb.position = Vector2(x0 - 4.0, y0 - 1.0 + dy)
		_awk_vb.size = Vector2(w + 8.0, 6.0)
	if int(awk_on) != _g_awk_on:
		_g_awk_on = int(awk_on)
		_awk_lab.visible = awk_on
		_awk_vb.visible = awk_on
	if not awk_on:
		return
	if aa != _g_awk_aa:
		_g_awk_aa = aa
		_awk_vb.modulate.a = aa
		_awk_lab.self_modulate.a = aa
	var bv: float
	var bcol: Color
	var bpulse: float
	var tk: Vector3i
	var lm: Color
	if a.awake_t > 0.0:
		var full := float(a.get("_awake_dur")) if a.get("_awake_dur") != null else 14.0
		bv = clampf(a.awake_t / maxf(full, 0.1), 0.0, 1.0)
		bcol = VK.PINK
		bpulse = 0.0
		tk = Vector3i(0, int(ceil(a.awake_t)), 0)
		lm = Color.WHITE.lerp(lc, 0.6)
	else:
		var k := clampf(a.awaken / 100.0, 0.0, 1.0)
		if k >= 1.0:
			bv = 1.0
			bcol = VK.YELLOW
			bpulse = 1.0
			tk = Vector3i(1, 0, int(touch) + 2 * int(hero) + 4 * int(air))
			lm = Color(1.0, 0.86, 0.45)
		else:
			bv = k
			bcol = Color(lc.r, lc.g, lc.b).lerp(VK.SKY, 0.3)
			bpulse = 0.0
			tk = Vector3i(2, int(a.awaken), 0)
			lm = Color(1, 1, 1, 0.7)
	if bv != _g_awk_v:
		_g_awk_v = bv
		_awk_vb.call("set_value", bv, false)
	if bcol != _g_awk_col:
		_g_awk_col = bcol
		_awk_vb.set("col", bcol)
	if bpulse != _g_awk_pulse:
		_g_awk_pulse = bpulse
		_awk_vb.set("pulse", bpulse)
	if tk != _g_awk_tk:
		_g_awk_tk = tk
		match tk.x:
			0:
				_awk_lab.text = "觉醒中 %ds" % tk.y
			1:
				var how := ("点「觉」觉醒" if touch else "按 V 觉醒") if hero else ("按住「御」聚气觉醒" if touch else "按住 V 聚气觉醒")
				_awk_lab.text = "觉醒已满　" + ("" if air else "腾空后") + how
			2:
				_awk_lab.text = "觉醒 %d%%" % tk.y
	if lm != _g_awk_lm:
		_g_awk_lm = lm
		_awk_lab.modulate = lm

class_name Hud
extends CanvasLayer
## 主界面：底部正中玩家状态条（等级章 / 气血 / 灵力 / 武器经验，player_plate.gd → vivid/status_strip.gd；2026-12-17 起主城和关卡一样）、右上角的入口（大厅里是计划 任务 抽传承 备战 商店；大世界的背包按钮在 raid_hud.gd，同一个位置）、
## 打起来才出现的目标面板 / 架势条 / 技能栏 / 连击数；F1 打开的调试信息（境界条、飞行方式、飞剑阵状态、速度、操作说明）。
## 升阶时右侧的毛笔题字见 realm_banner.gd。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const FontCache := preload("res://scripts/pf104_font_cache.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")      # 2026-12-03 武器表
const RealmBanner := preload("res://scripts/realm_banner.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const Plate := preload("res://scripts/player_plate.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const AwkKey := preload("res://scripts/vivid/awk_key.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const AirCaster := preload("res://scripts/air_caster.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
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
var lobby := false    # 主城（hub_hall.gd）：也是收起的，但右上角的入口留着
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
		_gate("prep")      # 大厅里按 B = 点右上角的「备战」（大世界里 B 是 raid_hud.gd 的背包）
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
var _bag_btn: Button     # 右上角「备战」。整排入口露不露都看它（_layout_dock），所以在 _ready 里单独建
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
var _awk_key: Control                # 能觉醒了才弹出来的觉醒键（vivid/awk_key.gd，电脑用）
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
	_bag_btn = _dock_add("prep", _gate.bind("prep"))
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
	_perf_next_update_ms = _slot(now, 200, 70)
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
const LEGACY_CHELP := ("地面近战：J / 左键 三段连招　敌人破防后 J 处决　觉醒者/掌控者：空格跳起 → J 空中斩（最多两段）
"
		+ "共鸣者起空战：点按 J / 左键 五段连击，第二段起带方向 = 派生（W 挑月 · S 坠星 · A/D 绕身击）
"
		+ "击飞后：J / Shift = 追身（和人斗法：第一下得自己冲过去打中） → 再点三下空中连击 → 终结重击　按住 Shift + 方向 = 御风突进（往哪推往哪冲），途中 J = 冲刺攻击
"
		+ "对手出手前一瞬间按 Shift = 瞬身，随后 J = 瞬身反击　被打飞时 Shift = 受身
"
		+ "E 飞剑点射 · 长按连发　Z 剑诀（三式按顺序轮放）　觉醒槽满了按 V 觉醒　往下飞碰到地面即落地")


## 现在开得了整屏页就返回页要挂的那一层，开不了返回 null：正在演出、切场景、在关卡里、已经开着别的页都不行。
## 切场景和关卡里也挡，是因为以前载入的黑场里能把页带进大世界，在局里改存档（取下法宝，撤离后复制一份）。
## 断线重连的挡板底下也不开
func _page_host() -> Node:
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if _cine_busy() or not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return null
	var auth: Variant = m.get("_room_auth")
	if bool(m.get("_switching")) or m.get("level") != null or is_instance_valid(auth) and bool(auth.call("blocking")):
		return null
	return ui


## 挂上备战 / 商店（页名见 level_select.page_of）。按钮、快捷键和任务都走 _gate，转场盖严了才来这里。
## 页开着的时候游戏暂停、放开鼠标
func _open_abode(tab := "prep") -> void:
	var ui := _page_host()
	if ui == null:
		return
	ui.call("open_abode", tab)
	var ab: Control = ui.get("_abode")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ab.connect("closed", _page_closed.bind(ui, ab))


## 一张整屏页关了。它写了 next（接着开哪页）就再走一遍公用转场，那页自己留着垫底，中间不露大厅；没写就回大厅
func _page_closed(ui: Node, ab: Control) -> void:
	_dock_poll = 0      # 红点马上重问一遍
	var to := str(ab.get("next"))
	if to == "inherit":
		to = "draw"
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE      # 接着开的还是要鼠标的页，先别抓回去
	if to == "" or not _gate(to, ab, _way_back(ui, ab, to)):
		_mouse_back()


## 备战接着开魔法、抽传承：那页关了要回到备战的哪一屏。别的页接着开的不用回，返回 ""
func _way_back(ui: Node, ab: Control, to: String) -> String:
	if not to in ["fajue", "draw"] or (ab.get_script() as Script).resource_path != str(ui.get("PAGES")["prep"]):
		return ""
	if to == "fajue":
		return "arms:fajue"
	return "grow:%s:%s" % [(ab.call("pane") as Node).get("id"), ab.get("_sub")] if ab.call("tab_key") == "grow" else "prep"


## 回到大厅：鼠标该抓回去的抓回去
func _mouse_back() -> void:
	var cam: Variant = get_parent().get("cam")
	if not get_tree().paused and is_instance_valid(cam) and bool(cam.capture_mouse):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


var _hub_q: Array = []             # 主城里排着队要说的话 [字, 停多久]（hub_hall.say 一次只有一行）
var _hub_q_t := 0.0
var _hub_q_chk := 0.0
## 新号第一次进主城的三句引导，一个号只说一次，记在 raid_profile 的 stats.intro
const INTRO_LINES := [
	["穿过广场，走进正前方粉色的涩谷传送门：打怪当场涨经验，捡到的东西要走进亮着的传送阵才带得回来", 5.0],
	["经验满了自动升级；下线也会慢慢涨一点", 4.5],
	["每升几级就开放点新东西，点开手机里的等级看下一级有什么", 4.5],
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
	var dt := _dt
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
			+ "J / 左键 攻（四段连打，第二段起带方向 = 上挑 / 下砸 / 绕身；拿着魔法 = 挨个放）　对手出手前一瞬按 Shift = 瞬身反打　E Z Q R 四个技能　V 觉醒（槽满时）　X 上古传承（变身短暂爆发，期间换不了兵器）　1 拳 2 剑 3 魔法 / Tab 换兵器\n"
			+ "大世界 / 禁地里：T 拾取最近的　B 背包（用符、收进储物戒都在里面点）　站在搜点旁自动读条　C 或小地图旁的圆钮 = 扫描　M 或点小地图 = 世界地图　走进亮着的传送阵撤离")
	var rows: Array = ["兵器 · %s" % HeroDefs.weapon_name(p.weapon)]
	if p.fajue_mode():
		rows.append("攻　放排好的下一个魔法（在备战的武器里排）；魔法没有技能键、没有觉醒")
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


## 2026-11-20 修：结婴演出在播时右上角入口藏起来、B 键也不开（2026-12-10 雷劫删了，只剩结婴演出）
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
	# 空战已经锁着人就不用再把全场翻一遍找目标。没锁人时手机三帧找一次，准星晚几十毫秒变色看不出来
	var locked := p.air.target != null and is_instance_valid(p.air.target)
	if not locked:
		_cross_n += 1
		if _cross_n >= 3 or not _half_on:
			_cross_n = 0
			_cross_aim = _has_aim(p)
		locked = _cross_aim
	var lk := move_toward(_cross_lock, 1.0 if locked else 0.0, get_process_delta_time() * 8.0)
	# PF-14f：准星画面只取决于锁定程度（尺寸变了引擎自己会重画）：没变就不重画
	if not _pf14f_base and lk == _cross_lock and _cross_drawn:
		return
	_cross_drawn = true
	_cross_lock = lk
	_cross_col = Color(1, 1, 1, 0.9).lerp(VK.RED, _cross_lock)
	_cross.queue_redraw()


## 空战这会儿有没有自动索敌的目标：判法同 air_caster.gd 的 _pick，只要有没有，不打那条找落点的射线
func _has_aim(p: Player) -> bool:
	var lk: Variant = p.cam.lock
	if Proj.alive(lk) and Proj.aim_of(lk).distance_to(p.center()) <= AirCaster.LOCK_RANGE:
		return true
	return Proj.pick_target(p, AirCaster.AIM_RANGE, p.air.target) != null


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
	# PF-182：snap 每次都要求重画，架势停在 0 或没变时整根条每帧白画一遍
	var k := clampf(ratio, 0.0, 1.0)
	if f.get("k") == k and f.get("lag") == k:
		return
	f.call("snap", ratio)


static func _posture_col(r: float) -> Color:
	return POSTURE_COL.lerp(UiStyle.CINNABAR, smoothstep(0.45, 0.95, r))


func _refresh_combat(p: Player) -> void:
	var m := p.melee
	var air_on := p.st == Player.St.AIR and p.air.engaged()
	var vis := (p.st == Player.St.GROUND and m.engaged()) or air_on
	# 首次离战仍收起架势条；持续离战时没有目标牌要续显，免去重复写控件和查询目标。
	if not vis and not _combat.visible:
		return
	_combat.visible = vis
	var pst_on := vis and not air_on
	_p_pst.visible = pst_on
	_p_pst_lab.visible = pst_on
	if not vis:
		return
	if pst_on:
		# 只有地面近战需要排布架势条，宽度与颜色取同一帧的同一个比例。
		var vs := get_viewport().get_visible_rect().size
		if vs != _pst_vs:
			_pst_vs = vs
			var x := vs.x * 0.5 - 210.0
			var y := vs.y - 150.0
			_p_pst.position = Vector2(x, y)
			_p_pst_lab.position = Vector2(x + 430.0, y - 9.0)
		var ratio := m.posture_ratio()
		_set_bar(_p_pst, ratio)
		_p_pst.set("col", _posture_col(ratio))

	var tv: Variant = p.air.target if air_on else m.target
	var t: Node3D = null
	if is_instance_valid(tv) and (tv as Node3D).has_method("state_name"):
		t = tv   # 木桩 / Boss 没有这套面板；已释放的目标（搜打撤的怪）不取
	# 2026-11-24 用户：擂台对决时右上角这块和顶上的对决血条重复，不要了（对手的架势 / 破绽本来也用不上：陪练和真人都不会破绽）
	# 2026-12-08 用户：「血条不要做在屏幕上了，做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」→ 右上这块不再显示，
	# 锁着打的目标交给目标牌（scripts/vivid/target_tag.gd）一直挂着（右上角那块老目标面板删了）
	if t != null and is_instance_valid(t) and not _in_duel():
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
# 总开关与单项对照需共用PF-14e 的取值。
var _pf14e_base := PerfFlags.baseline("PF-14e")
var _hint_next_ms := 0
var _hint_on_prev := false
var pf14e_us := 0              # 探针读：refresh 累计耗时（微秒）
var pf14e_sets := 0            # 探针读：经 _pf14e_txt 实际赋值 text 的次数

## PF-14f（R-21 延续）：refresh 里非即时的部分不再每帧硬算硬写——
## · 境界条 / 境界名的 modulate 只在境界变了时写；速度读数的透明度、头像按钮显隐值没变不写；
## · 玩家牌摆放、入口位置、小地图挂接只在视口尺寸 / 档位（底部条、触屏、关卡）变了时重算；
## · 右上入口排布（含按等级开放的显隐 / 锁）在「备战」显隐、视口变了时立即重排，否则 10 Hz 复查（等级变化最多晚 100 ms）；
## · F1 说明只在英雄 / 武器变了时比对；准星只在锁定程度变了时重画。
## 气血 / 灵力 / 架势 / 技能冷却 / 觉醒条 / 连击（_refresh_combat、plate.refresh、_refresh_air）照旧每帧。
## `--pf52d-baseline` 或 `--pf14f-baseline` 走改前逻辑；pf14f_parts = true 时按子项累计耗时到 pf14f_us（探针打开，平时关）。
const PF14F_SLOW_MS := 100
# 总开关与单项对照需共用PF-52d、PF-14f 的取值。
var _pf14f_base := PerfFlags.baseline("PF-52d") or PerfFlags.baseline("PF-14f")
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
var _dk_next := 0
var _dk_lv := false            # 上次排布时在不在关卡里
var _pst_vs := Vector2(-1, -1) # 架势条上次按哪个视口摆的

var _clr_in: Dictionary = {}   # 进图那一刻的清字库记录（FontCache.last）

# PF-182 对照：定时项各走各的、收着的入口照样复查、进出关卡不补排字
var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())


## 定时项的下一次时刻：落在 every 毫秒一格、错开 phase 毫秒的格子上，几样不赶在同一帧
func _slot(now: int, every: int, phase: int) -> int:
	if _pf182_base:
		return now + every
	@warning_ignore("integer_division")
	return ((now - phase) / every + 1) * every + phase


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


## PF-182：弱显卡手机上状态条、技能、提示隔帧刷新，准星和战斗反馈仍每帧。_dt 是距上次整套刷新的秒数
var _beat := Beat.new(2)
var _dt := 0.0
# 其余手机 / 网页在关卡里也隔帧刷新，专挑单数帧，和 city_level.gd 双数帧那批错开；一帧有 31 毫秒时照样每帧
var _half_on := OS.has_feature("web") or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--web-tier")
var _half_sum := 0.0
var _cross_n := 0
var _cross_aim := false


func refresh(p: Player, sm: SwordManager) -> void:
	var pf_t0 := Time.get_ticks_usec()
	_dt = _beat.due(get_process_delta_time())
	if _half_on and _dk_lv and not _pf182_base and not Beat.slow():
		_half_sum += _dt
		if Engine.get_process_frames() & 1 == 0 and _half_sum < 0.031:
			_dt = -1.0
		else:
			_dt = _half_sum
			_half_sum = 0.0
	if _dt < 0.0:
		_refresh_combat(p)
		_refresh_cross(p)
		return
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
		_hint_next_ms = _slot(now_ms, PF14E_HINT_MS, 35)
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
	plate.refresh(p, _dt)
	if parts:
		_pf14f_lap("plate")
	if _unl == null:
		_unl = UnlockUI.new()
		_unl.set("hud", self)
		add_child(_unl)
	_unl.call("tick", p, _dt)      # 开放演出（主城里）/ 第一次用的引导（关卡里）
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
	# 右上角的「备战」：只在大厅（大世界里那个位置是 raid_hud.gd 的背包按钮）。显隐每帧判（点得到点不到要即时），位置只随视口变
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
	if not touch:      # 手机那颗在 touch_controls.gd
		_awk_key = AwkKey.new()
		_sk_root.add_child(_awk_key)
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
	# 触屏的「换」键自行读开放列表。桌面行首次隐藏后不必每帧再筛三把兵器、查两次等级；
	# 切回桌面或重置显隐缓存时照常立即更新，保留对照档逐帧路径。
	if g and touch and _g_wl_vis == 0:
		return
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
			t += "　· Tab 换（按住挑）"
		if fj:
			t += "　　J / 左键 放魔法"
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
var _pf167_ui_base := OS.get_cmdline_user_args().has("--pf167-ui-baseline") or OS.get_cmdline_user_args().has("--pf167-baseline")


func _refresh_hero_skills(p: Player, kit: Object, x0: float, y0: float, lc: Color) -> void:
	# 触屏只看圆钮。五格真正收起后不用再逐帧查询桌面技能和传承；切回桌面或重置布局立即重算。
	if touch and not _pf167_ui_base and not _pf14g_base and _g_fr_vis == 0 and _g_bvis.count(0) == 4:
		return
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
			var sub := "能量 %d" % int(roundf(CS.mp_shown(p.realm_idx, mp))) if mp > 0.0 else ""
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
						sub2 = "能量 %d" % sk.y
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
# 总开关与单项对照需共用PF-52d、PF-14g 的取值。
var _pf14g_base := PerfFlags.baseline("PF-52d") or PerfFlags.baseline("PF-14g")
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
		_awk_update(vs, a, lc)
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
			_set_name(_sk_name[i], "%s\n能量 %d" % [a.skill_name(k), int(roundf(CS.mp_shown(a.player.realm_idx, a.skill_cost(k))))])      # 和玩家牌一样按 60 ~ 300 显示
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
	_combo_pop = maxf(_combo_pop - _dt * 6.0, 0.0)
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
	_awk_update(vs, a, lc)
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
			_clash_lab.text = "飞剑来袭！点攻击对波" if touch else "飞剑来袭！按 E 对波"
			_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
			_clash_lab.position = Vector2(vs.x * 0.5 - 250.0, vs.y * 0.2)
		_clash_lab.scale = Vector2.ONE * (1.1 + 0.1 * sin(Time.get_ticks_msec() * 0.04))
	# 准星下方的条：对波时是交汇点位置，预警时是剩余时间
	var ck := a.clash_u() if in_cl else wk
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


# ---------- 主城右上角的入口 ----------
## 从左到右 计划 任务 抽传承 备战 商店，最右是手机（手机那颗归 ph_ctl.gd 画和点，位置由这里给）。显隐跟「备战」走，只在主城。
## 2026-12-29 UI-01 从八九颗减下来的：魔法从备战的武器屏进，养成就是备战里的一屏，图鉴在抽传承页里，等级在手机里点等级条
const DOCK_GLYPH := "res://scripts/vivid/dock_glyph.gd"      # 2026-12-22 白色剪影图标 + 斜体白字（负责人给的参考图）
const INHERIT_UI := "res://scripts/inherit/inherit_ui.gd"
const INHERIT_STORE := "res://scripts/inherit/inherit_store.gd"
const FJ_PAGE := "res://scripts/fajue/fj_page.gd"
const DOCK_D := 84.0
const DOCK_GAP := 2.0               # 每颗自带透明边，挨着排
const DOCK_NAME := {"season": "都市计划", "quest": "任务", "draw": "抽传承", "prep": "备战", "shop": "商店"}      # 锁着时说的名字
var _quest_btn: Button               # QUEST-01 任务。这两颗只在连服务端时有
var _season_btn: Button              # SEASON-01 都市计划
var _draw_btn: Button
var _shop_btn: Button
var _dock_poll := 0
var _prep_news: Object               # loadout/lo_news.gd
const Quests := preload("res://scripts/dailyquest/dq_data.gd")
const Season := preload("res://scripts/season/sp_data.gd")


## 一颗入口。id 是 dock_glyph 里的名字；几级开放看 Unl.DOCK
func _dock_add(id: String, press: Callable) -> Button:
	var glyph := load(DOCK_GLYPH) as GDScript
	var b: Button = glyph.call("tile", "meta_icon_" + id, DOCK_D)
	b.visible = false
	b.set_meta("id", id)
	b.set_meta("unl", str(Unl.DOCK.get(id, "")))
	b.pressed.connect(_dock_press.bind(b, press))
	b.draw.connect(func() -> void:
		if bool(b.get_meta("locked", false)):
			glyph.call("lock", b)
		elif bool(b.get_meta("news", false)):
			glyph.call("dot", b, Rect2(Vector2.ZERO, b.size)))
	b.add_to_group("touch_ui")      # 触屏操作层不把按在它上面的手指当成转镜头（touch_controls.gd）
	add_child(b)
	return b


func _build_dock() -> void:
	_season_btn = _dock_add("season", _open_season)
	_quest_btn = _dock_add("quest", _open_quests)
	_draw_btn = _dock_add("draw", _gate.bind("draw"))
	_shop_btn = _dock_add("shop", _gate.bind("shop"))
	_prep_news = (load("res://scripts/loadout/lo_news.gd") as GDScript).new()
	# 载入页的脚本先读好、要用的大字先排一遍：第一次点入口那一帧不现读现排
	(load("res://scripts/entry_gate.gd") as GDScript).call("prime", self)
	# PF-184：Windows 原生客户端进大厅后用后台线程把界面、招式、音效的文件都备好（手机和网页不走）
	(load("res://scripts/pc/pc_keep.gd") as GDScript).call("start", get_parent())
	_inh_prime()


func _layout_dock() -> void:
	var on := _bag_btn.visible
	# PF-14f：显隐、视口任一变了当帧重排；都没变就 10 Hz 复查（按等级开放 / 锁的变化最多晚 100 ms）
	var vs := get_viewport().get_visible_rect().size
	var now := Time.get_ticks_msec()
	# PF-182：关卡里整排收着，升没升级都看不见，不用 10 Hz 复查；重新露出来、进出关卡都当帧重排
	var in_lv: bool = get_parent().get("level") != null
	var shut := not _pf182_base and not on and in_lv == _dk_lv
	if _pf14f_base or on != _dk_on or vs != _dk_vs or (now >= _dk_next and not shut):
		_dk_on = on
		_dk_lv = in_lv
		_dk_vs = vs
		_dk_next = _slot(now, PF14F_SLOW_MS, 0)
		_layout_dock_apply(on, vs)
	if not on:
		return
	_dock_dots()


## 右上入口排布本体（PF-14f 拆出来按需调用）。没开放的藏起来，只差下一档的那颗压暗露着、带把小锁，点了说几级开放
func _layout_dock_apply(on: bool, vs: Vector2) -> void:
	var cur := Unl.lv()
	var nxt := Unl.next_lv(cur)
	var shown: Array[Button] = []
	for b: Button in [_season_btn, _quest_btn, _draw_btn, _bag_btn, _shop_btn]:
		if (b == _quest_btn or b == _season_btn) and not Quests.Profile.is_remote():
			b.visible = false
			continue
		var uid := str(b.get_meta("unl"))
		var need := Unl.lv_of(uid) if uid != "" else 1
		var lock := need > cur
		b.visible = on and (not lock or need == nxt)
		if bool(b.get_meta("locked", false)) != lock:
			b.set_meta("locked", lock)
			b.modulate = Color(0.78, 0.8, 0.86, 0.82) if lock else Color.WHITE
			b.queue_redraw()
		if b.visible:
			shown.append(b)
	# 手机入口（scripts/phone/ph_ctl.gd）和这排同款、排在最右：位置放进它的 meta，进了关卡就清掉（它自己回到角上的深色钮）
	var ph := get_parent().get_node_or_null("Phone")
	if not on:
		if ph != null and get_parent().get("level") != null:
			ph.set_meta("dock_rect", Rect2())
		return
	# 靠右对齐，从右往左排，藏掉的不占位；一排放不下就整排等比缩小（改按钮 size，不动 scale），最小 0.7。
	# 手机上地方够就放大一点，手指好点
	var base := _bag_btn.get_meta("base_size") as Vector2
	var n := shown.size() + (1 if ph != null else 0)
	var k := clampf((vs.x - 30.0) / ((base.x + DOCK_GAP) * float(n)), 0.7, 1.18 if touch else 1.0)
	var sz := (base * k).round()
	var x := vs.x - 18.0 - sz.x
	if ph != null:
		ph.set_meta("dock_rect", Rect2(Vector2(roundf(x), 10.0), sz))
		x -= sz.x + DOCK_GAP * k
	for i in range(shown.size() - 1, -1, -1):
		var b := shown[i]
		if b.size != sz:
			b.custom_minimum_size = sz
			b.size = sz
			b.queue_redraw()
		b.position = Vector2(roundf(x), 10.0)
		x -= sz.x + DOCK_GAP * k


## 入口红点：600 ms 问一次账号，变了才重画
func _dock_dots() -> void:
	var now := Time.get_ticks_msec()
	if now < _dock_poll:
		return
	_dock_poll = _slot(now, 600, 50)
	_dock_dot(_season_btn, Season.news())
	_dock_dot(_quest_btn, Quests.news())
	_dock_dot(_draw_btn, bool((load(INHERIT_STORE) as GDScript).call("has_news")))
	_dock_dot(_bag_btn, bool(_prep_news.call("step")))


func _dock_dot(b: Button, on: bool) -> void:
	if bool(b.get_meta("news", false)) != on:
		b.set_meta("news", on)
		b.queue_redraw()


## 点「任务」：从手机系统里直接开任务页
func _open_quests() -> void:
	var ph := get_parent().get_node_or_null("Phone")
	if ph != null and not _cine_busy():
		ph.call("open_quests")


func _open_season() -> void:
	var ph := get_parent().get_node_or_null("Phone")
	if ph != null and not _cine_busy():
		ph.call("open_season")


## 点入口：锁着（预告）的不开，说一句几级开放
func _dock_press(b: Button, open_fn: Callable) -> void:
	if not bool(b.get_meta("locked", false)):
		open_fn.call()
		return
	var hub: Variant = get_parent().get("hub") if get_parent() != null else null
	if is_instance_valid(hub) and hub.has_method("say"):
		hub.call("say", "%s · %s" % [DOCK_NAME[b.get_meta("id")], Unl.lock_text(str(b.get_meta("unl")))], 2.2)


## 按钮、B 键、手机和任务里的跳转都从这里开页（entry_gate.gd）：先走公用转场，重活压在盖严之后，点下去那一帧不卡。to = draw / codex / fajue / rank，或者 level_select.page_of 认得的页名（prep stash shop:blade grow:hualong …）。
## under = 刚关掉的那页，盖严之前垫着，盖严了由入口收走。back = 新开的这页自己关了以后接着开哪页，记在它的 next 里。开不了返回 false
func _gate(to: String, under: Node = null, back := "") -> bool:
	var ui := _page_host()
	if ui != null and bool((load("res://scripts/entry_gate.gd") as GDScript).call("open", self, ui, to, under, back)):
		return true
	if is_instance_valid(under):
		under.queue_free()
	return false


## 当场开抽传承 / 图鉴（inherit_ui.gd，它自己暂停树、放鼠标，关掉时恢复）
func _open_inherit(codex := false) -> void:
	var ui := _page_host()
	if ui == null:
		return
	_mouse_back()      # 它记下现在的鼠标，关掉时照着还
	var page: Control = (load(INHERIT_UI) as GDScript).call("open", ui, true, "codex" if codex else "draw")
	page.connect("closed", _page_closed.bind(ui, page))


## 当场开魔法页（它自己暂停树、藏界面、搭试放台，关掉时还原）
func _open_fajue() -> void:
	var ui := _page_host()
	if ui == null:
		return
	# 页是透着场景的：手机钮、大厅的时钟和按钮各自有一层，一起收起来，不然叠在页的两个角上
	var more: Array = []
	for q: Array in [[get_parent().get_node_or_null("Phone"), "_top"], [get_parent().get("hub"), "_ui"]]:
		if is_instance_valid(q[0]):
			more.append((q[0] as Node).get(q[1]))
	_mouse_back()      # 同上
	var page: Control = (load(FJ_PAGE) as GDScript).call("open", ui, {"hide": more})
	page.connect("closed", _page_closed.bind(ui, page))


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


## PF-182：进涩谷的黑幕里把怪名补算齐；回大厅清过字库后再走一遍手机界面（glyph_prime.gd 的 city / phone 两种用法，做完自己删掉）
func _prime_glyphs(lv: Variant) -> void:
	var mode := "phone"
	if lv != null:
		_clr_in = FontCache.last      # 进图时记下，回来时换了一份就是清过了（联机回城可能在这一帧之前就清完）
		mode = "city" if str(get_parent().get("_level_id")) == "city" else ""
	var gp := "res://scripts/inherit/glyph_prime.gd"
	if mode == "" or not ResourceLoader.exists(gp):
		return
	var n: Control = (load(gp) as GDScript).new()
	n.set("mode", mode)
	n.set("_clr", _clr_in)
	add_child(n)


## 2026-12-09 手机大世界：玩家牌换成「底部状态条」摆在屏幕底部正中（player_plate.set_bottom）；别处照旧左上角
const PLATE_BOT_K := 1.0
const LevelMap := preload("res://scripts/vivid/level_minimap.gd")
var _lvmap: Node3D                    # 2026-12-10 没有搜打撤管理器的关卡（涩谷 / 斗法场 …）的左上角小地图（level_minimap.gd）


## 关卡里没有大世界 HUD（raid_hud 自己有小地图）：补一张左上角小地图；离开关卡收掉
func _tick_level_map() -> void:
	var m := get_parent()
	var lv: Variant = m.get("level") if m != null else null
	var want := not lobby and lv != null and is_instance_valid(lv) and not is_instance_valid((lv as Node).get("raid"))
	# PF-14f：关卡和 want 都没变、小地图还在，就不再查 host / 重挂（want 仍每帧判，进出关卡当帧生效）
	if not _pf14f_base and _pf14f_lm_init and want == _pf14f_lm_want and is_same(lv, _pf14f_lm_lv) \
			and (not want or (_lvmap != null and is_instance_valid(_lvmap))):
		return
	if not _pf182_base and _pf14f_lm_init and not is_same(lv, _pf14f_lm_lv):
		_prime_glyphs(lv)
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


# PF-182 觉醒开放没有。联机时只看本人确认档里的等级，档案有版本号，版本没变就用上次的答案；
# 换号、清档再装时版本号可能正好相同，所以一秒内必重问一次。单机照旧每次现查
var _awk_ok := false
var _awk_rev := -1
var _awk_next := 0


func _awk_open() -> bool:
	var acts: Object = Profile.remote_actions()
	if _pf182_base or acts == null or not Profile.is_remote():
		_awk_rev = -1
		return Unl.has("awaken")
	var rev := int(acts.call("view_revision"))
	var now := Time.get_ticks_msec()
	if rev != _awk_rev or now >= _awk_next:
		_awk_rev = rev
		_awk_next = now + 1000
		_awk_ok = Unl.has("awaken")
	return _awk_ok


## 觉醒槽：底部居中一根细条 + 一行字，只靠打斗攒。满了、能觉醒时条右边弹出觉醒键（手机是右下那颗），觉醒中条随剩余时间缩短。
func _awk_update(vs: Vector2, a: Node, lc: Color) -> void:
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
	# 2026-12-02 按等级开放：觉醒元婴一层开放，之前这条整个藏起来
	var awk_on: bool = a.player.hero_id == "" or _awk_open() or a.awake_t > 0.0
	if _awk_key != null:
		var ready: bool = a.awaken_ready()
		_awk_key.call("show_key", ready)
		if ready:
			var pr := plate.position.x + Plate.BOT_SIZE.x * plate.scale.x if bot else x0 + w + 140.0
			_awk_key.position = Vector2(pr + 4.0, vs.y - _awk_key.size.y - 4.0)
	if not _pf14g_base:
		_awk_update_g(a, lc, w, x0, y0, bot, awk_on)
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
	_awk_a = move_toward(_awk_a, want, _dt * 4.0)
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
		_awk_lab.text = "觉醒已满"
		_awk_lab.modulate = Color(1.0, 0.86, 0.45)
	else:
		_awk_vb.call("set_value", k, false)
		_awk_vb.set("col", Color(lc.r, lc.g, lc.b).lerp(VK.SKY, 0.3))
		_awk_vb.set("pulse", 0.0)
		_awk_lab.text = "觉醒 %d%%" % int(a.awaken)
		_awk_lab.modulate = Color(1, 1, 1, 0.7)


## PF-14g：觉醒条「值没变就不写」版（数值、时机和上面的改前逻辑一致）。布局按 (x0, y0, 宽, 浮出程度) 比较；
## 觉醒条的 set_value / col / pulse 值没变不调（跳过同值 set_value 不影响画面）；
## 字按显示精度（整秒 / 整百分比）比较后才拼串
func _awk_update_g(a: Node, lc: Color, w: float, x0: float, y0: float, bot: bool, awk_on: bool) -> void:
	var aa := 1.0
	if awk_on:
		# 底部状态条模式：动态显示——攒了觉醒（或正在觉醒）才浮出来，空槽时收掉；出来时从下面顶上来一点
		var want := 1.0 if (not bot or a.awake_t > 0.0 or a.awaken > 0.5) else 0.0
		_awk_a = move_toward(_awk_a, want, _dt * 4.0)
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
			tk = Vector3i(1, 0, 0)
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
				_awk_lab.text = "觉醒已满"
			2:
				_awk_lab.text = "觉醒 %d%%" % tk.y
	if lm != _g_awk_lm:
		_g_awk_lm = lm
		_awk_lab.modulate = lm

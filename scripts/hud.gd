class_name Hud
extends CanvasLayer
## 主界面：左上角玩家牌（头像 + 气血 / 灵力 + 境界 / 战力，player_plate.gd）、右上角的圆按钮（大厅里是洞府；大世界的背包按钮在 raid_hud.gd，同一个位置）、
## 打起来才出现的目标面板 / 架势条 / 技能栏 / 连击数；F1 打开的调试信息（境界条、飞行方式、飞剑阵状态、速度、操作说明）。
## 升阶时右侧的毛笔题字见 realm_banner.gd。

const HeroDefs := preload("res://scripts/hero_defs.gd")      # 2026-12-03 武器表
const RealmBanner := preload("res://scripts/realm_banner.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const Plate := preload("res://scripts/player_plate.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const Tribulation := preload("res://scripts/tribulation.gd")
const YuanCine := preload("res://scripts/yuanying_cine.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")      # 2026-11-23 大数短写
## 条的颜色（条框是纸底墨线，见 ui_style.gd 的 bar_frame）：纸面上要用压得住的重色
const LAG_COL := Color(1.0, 1.0, 1.0, 0.9)         # 掉血后慢慢收的那一截：白（2026-12-08 晴空漫画风，同 vk_bar.gd）
const VK := preload("res://scripts/vivid/vk.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")
const TargetTag := preload("res://scripts/vivid/target_tag.gd")      # 2026-12-08 目标血条挂在目标身边（取代右上目标面板）
const POSTURE_COL := Color("ffc23c")                # 架势 / 蓄力：亮黄（2026-12-08 晴空漫画风，原赭黄）

var font: Font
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
		_open_abode()      # 大厅里按 B = 点右上角的洞府按钮（大世界里 B 是 raid_hud.gd 的背包）
var _realm_fx: Control
var _strip: Array[Label] = []
var _title: Label
var _info: Label
var _speed: Label

# 近战：玩家架势（底部；气血 / 灵力在左上角的玩家牌上），当前目标生命/架势（右上）；"弹反""破防""斩"等短提示改成 3D 字（combat_word.gd）
var plate: Control       # 左上角玩家牌（player_plate.gd）
var _bag_btn: Button     # 右上角圆按钮：大厅里开洞府
var _hero_btn: Button    # 2026-11-24：盖在左上角头像上的透明按钮，主城里点头像 = 开英雄选择界面
var _combat: Control
var _p_pst: ColorRect
var _p_pst_lab: Label
var _tgt: Control
var _t_name: Label
var _t_hp: ColorRect
var _t_hp_lag: ColorRect
var _t_pst: ColorRect
var _t_state: Label
var _hint: Label
# 法术空战准星：锁定到目标时变暖色、收紧
var _cross: Control
var _cross_lock := 0.0
var _cross_col := Color.WHITE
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
var _chg: ColorRect
var _clash_lab: Label
var _awk_lab: Label
var _awk_bg: ColorRect
var _awk_fill: ColorRect
var _t_vb: Control                  # 2026-12-08 目标血条换成 vk_bar.gd 斜切分段条（_t_hp / _t_hp_lag 照旧算，不显示）
var _t_last: Object
var _awk_vb: Control                 # 2026-12-08 觉醒条换成 vk_bar.gd 斜切分段条（_awk_bg / _awk_fill 留着给自检读数，不显示）


func _ready() -> void:
	layer = 10
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + side, 22)
	if not trailer:
		root.add_theme_constant_override("margin_top", 128)    # 左上角让给玩家牌：F1 的调试信息从它下面排起
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 18
	root.theme = th
	add_child(root)
	plate = Plate.new()
	plate.font = font
	plate.position = Vector2(14, 12)
	if touch:
		plate.scale = Vector2(1.15, 1.15)     # 手机上字小：整块放大一点（再大就顶到中上方的 Boss 血条了）
	add_child(plate)
	# 2026-11-24 界面重做：右上角原来一颗「洞府」，现在是一排四个独立入口 英雄 / 备战 / 坊市 / 境界（_build_dock；2026-11-25 段位改成境界）。
	# _bag_btn 还是这个变量（B 键、别处的显隐判断都认它），现在是「备战」那一颗
	_bag_btn = _dock_button("meta_icon_prep", "备战", "pouch")
	_bag_btn.visible = false
	_bag_btn.pressed.connect(_open_abode)
	_bag_btn.add_to_group("touch_ui")      # 触屏操作层不把按在它上面的手指当成转镜头（touch_controls.gd）
	add_child(_bag_btn)
	_hero_btn = Button.new()
	_hero_btn.focus_mode = Control.FOCUS_NONE
	_hero_btn.visible = false
	for sk: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		_hero_btn.add_theme_stylebox_override(sk, StyleBoxEmpty.new())
	_hero_btn.size = Vector2(Plate.AV_R, Plate.AV_R) * 2.0
	_hero_btn.draw.connect(_draw_hero_btn)
	_hero_btn.pressed.connect(_open_heroes)
	_hero_btn.add_to_group("touch_ui")
	add_child(_hero_btn)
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


## F1 操作说明（老模式：境界 / 飞剑阵那一套，原文不动）
const LEGACY_HELP := ("WASD 移动　鼠标 视角（飞行时低头下降、抬头上升）　滚轮 镜头距离　空格 跳跃 / 腾空空战(结丹起)　"
		+ "Shift 短按闪现 · 长按疾行/疾遁（出招/受击/施法中按下即闪，可打断任何动作）\n"
		+ "Q 飞剑阵（起手耗 12% 灵力、开着每秒耗 3.5%，持续 20s，再按收起）　F 起飞/降落（空战中 F 转光遁）　E 万剑齐发(需先 Q 召剑)　G 自动出剑开关\n"
		+ "R 大罡剑阵（大乘专属，耗 50% 灵力，地面 / 空战可放）　1-8 或 [ ] 切换境界　Backspace 回出生点　Esc 释放鼠标")
const LEGACY_CHELP := ("地面近战：J / 左键 三段连招　K / 右键 点按弹反 · 按住格挡　敌人破防后 J 处决　炼气/筑基：空格跳起 → J 空中斩（最多两段）
"
		+ "结丹起空战：点按 J / 左键 五段连击，第二段起带方向 = 派生（W 挑月 · S 坠星 · A/D 绕身击）· 长按蓄力重击（W/空格 挑飞 · S 陨落；蓄过半破防）
"
		+ "击飞后：J = 瞬身追击 → 再点三下空中连击 → 终结重击（长按直接终结）· Shift = 追身　有目标时按住 Shift = 御风突进，途中 J = 冲刺攻击
"
		+ "K / 右键 护体（挡不住红光重击）　对手出手前一瞬间按 K 或 Shift = 瞬身，随后 J = 瞬身反击　挨打时 K = 挣脱（耗罡气）· 被打飞时 Shift = 受身
"
		+ "E 飞剑点射 · 长按连发　Z 剑诀（三式按顺序轮放）　长按 K 聚气　往下飞碰到地面即落地")


## 大厅里右上角的圆按钮：打开洞府（储物 / 坊市 / 丹房，abode_ui.gd）。和择境门的菜单一样，开着的时候游戏暂停、放开鼠标。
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
	["往天上飞，飞进木兰草原那颗星球：斩妖当场涨修为，捡到的东西要走进亮着的传送阵撤出才带得回来", 5.0],
	["修为满了凑齐破境丹和灵石，点底部「渡劫突破」；下线也会慢慢涨一点修为", 4.5],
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


## 主城那一行字现在空着：hub 没有攒着要飘的（_later：开机离线闭关结算、渡劫结果），上一句也淡完了。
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
	_help_lab.text = ("WASD 移动　鼠标 视角　滚轮 镜头距离　空格 跳跃 / 腾空　F 起飞 / 降落　Shift 短按闪现（两次，自己回）· 长按朝目标突进　Esc 释放鼠标\n"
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


## 2026-11-20 修：雷劫 / 结婴演出在播时洞府按钮藏起来、B 键也不开（以前渡劫中途能开洞府把破境丹卖掉、还会把雷劫停在半截）
func _cine_busy() -> bool:
	return Tribulation.running or YuanCine.playing != null


## 主城擂台对决进行中（入场倒数 / 对决 / 结算，hub_hall.gd 的 duel_busy）。
## 这时顶上正中有双方的气血条（arena_duel.gd 的 _vs），右上角的目标面板就重复了
func _in_duel() -> bool:
	var m := get_parent()
	var hub: Variant = m.get("hub") if m != null else null
	return is_instance_valid(hub) and hub.has_method("duel_busy") and bool(hub.call("duel_busy"))


## 升阶：屏幕右侧竖排毛笔题字"××期"
func realm_up(r: Dictionary) -> void:
	_realm_fx.show_realm("%s期" % r["name"], Realm.line_color(r))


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
	_cross_lock = move_toward(_cross_lock, 1.0 if locked else 0.0, get_process_delta_time() * 8.0)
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

	# 玩家：气血 / 灵力在左上角的玩家牌上；底部居中只留一条从中间向两边涨的架势（地面近战才有）
	_p_pst = _bar(_combat, Vector2.ZERO, Vector2(420, 8), POSTURE_COL, true)
	_p_pst_lab = _mk("架势", 15)
	_combat.add_child(_p_pst_lab)

	# 目标：右上
	_tgt = Control.new()
	_tgt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combat.add_child(_tgt)
	# 2026-12-08 晴空漫画风：目标面板垫一张局内深色斜切卡（左边一道粉 = 敌方），名字得意黑，血条换斜切分段条
	var card := Panel.new()
	card.add_theme_stylebox_override("panel", VK.sbox({"fill": VK.GLASS, "skew": 0.12, "stripe": VK.PINK, "stripe_w": 7.0,
			"shadow": Color(0, 0, 0, 0.28), "shadow_off": Vector2(5, 6)}))
	card.position = Vector2(-56.0, -8.0)
	card.size = Vector2(440.0, 98.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tgt.add_child(card)
	_t_name = _mk("", 24)
	_t_name.add_theme_font_override("font", VK.title())
	_t_name.add_theme_color_override("font_color", Color.WHITE)
	_tgt.add_child(_t_name)
	_t_state = _mk("", 15)
	_t_state.position = Vector2(0, 30)
	_tgt.add_child(_t_state)
	_t_hp_lag = _bar(_tgt, Vector2(0, 56), Vector2(360, 9), LAG_COL)
	_t_hp = _bar(_t_hp_lag.get_parent() as Control, Vector2.ZERO, Vector2(360, 9), UiStyle.CINNABAR, false, false)
	_t_pst = _bar(_tgt, Vector2(0, 76), Vector2(360, 8), POSTURE_COL, true)
	(_t_hp_lag.get_parent() as Control).visible = false
	_t_vb = VKBar.new()
	_t_vb.set("col", VK.PINK)
	_t_vb.set("segs", 8)
	_t_vb.set("edge_w", 2.5)
	_t_vb.position = Vector2(0, 50)
	_t_vb.size = Vector2(360, 18)
	_tgt.add_child(_t_vb)
	var lab := _mk("生命", 13)
	lab.position = Vector2(-40, 50)
	_tgt.add_child(lab)
	var lab2 := _mk("架势", 13)
	lab2.position = Vector2(-40, 70)
	_tgt.add_child(lab2)
	_hint = _mk("", 20)
	_hint.position = Vector2(0, 96)
	_hint.add_theme_font_override("font", VK.title())
	_hint.add_theme_color_override("font_color", VK.LIME)
	_hint.add_theme_color_override("font_outline_color", VK.INK)
	_hint.add_theme_constant_override("outline_size", 7)
	_tgt.add_child(_hint)



## 底条 + 填充条；centered=true 时填充从中间向两边涨（只狼式架势条）
## make_bg=false 时直接在 parent 里放填充（用来叠在"滞后条"上）
func _bar(parent: Control, pos: Vector2, size: Vector2, fill: Color, centered := false, make_bg := true) -> ColorRect:
	var host := parent
	if make_bg:
		var bg := Panel.new()   # 条框：纸底细墨线
		bg.add_theme_stylebox_override("panel", UiStyle.bar_frame())
		bg.position = pos
		bg.size = size
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(bg)
		host = bg
		if centered:
			var notch := ColorRect.new()
			notch.color = Color(UiStyle.LINE, 0.7)
			notch.position = Vector2(size.x * 0.5 - 1.0, -2.0)
			notch.size = Vector2(2.0, size.y + 4.0)
			notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bg.add_child(notch)
	var f := ColorRect.new()
	f.color = fill
	f.size = size
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.set_meta("w", size.x)
	f.set_meta("centered", centered)
	host.add_child(f)
	return f


func _set_bar(f: ColorRect, ratio: float) -> void:
	var w: float = f.get_meta("w")
	f.size.x = w * clampf(ratio, 0.0, 1.0)
	if f.get_meta("centered"):
		f.position.x = (w - f.size.x) * 0.5


static func _posture_col(r: float) -> Color:
	return POSTURE_COL.lerp(UiStyle.CINNABAR, smoothstep(0.45, 0.95, r))


func _refresh_combat(p: Player) -> void:
	var m := p.melee
	var vs := get_viewport().get_visible_rect().size
	var air_on := p.st == Player.St.AIR and p.air.engaged()
	var vis := (p.st == Player.St.GROUND and m.engaged()) or air_on
	_combat.visible = vis
	var pst_on := vis and not air_on
	(_p_pst.get_parent() as Control).visible = pst_on
	_p_pst_lab.visible = pst_on
	if pst_on:
		var x := vs.x * 0.5 - 210.0
		var y := vs.y - 150.0
		(_p_pst.get_parent() as Control).position = Vector2(x, y)
		_p_pst_lab.position = Vector2(x + 430.0, y - 9.0)
		_set_bar(_p_pst, m.posture_ratio())
		_p_pst.color = _posture_col(m.posture_ratio())

	var tv: Variant = p.air.target if air_on else m.target
	var t: Node3D = null
	if is_instance_valid(tv) and (tv as Node3D).has_method("state_name"):
		t = tv   # 木桩 / Boss 没有这套面板；已释放的目标（搜打撤的怪）不取
	# 2026-11-24 用户：擂台对决时右上角这块和顶上的对决血条重复，不要了（对手的架势 / 破绽本来也用不上：陪练和真人都不会破绽）
	# 2026-12-08 用户：「血条不要做在屏幕上了，做成 3d 的，显示在当前命中的这个怪物或敌对玩家身边」→ 右上这块不再显示，
	# 锁着打的目标交给目标牌（scripts/vivid/target_tag.gd）一直挂着；下面照旧算数（_t_hp 等留给自检读）
	if vis and t != null and is_instance_valid(t) and not _in_duel():
		TargetTag.hold(t)
	_tgt.visible = false
	if vis and t != null and is_instance_valid(t):
		# 大世界里右上角是背包 + 小地图 + 区域纸条（raid_hud.gd）：目标面板让到它们左下、Boss 血条下面
		_tgt.position = Vector2(vs.x - 310.0 - 360.0, 150.0) if compact else Vector2(vs.x - 22.0 - 360.0, 150.0)
		_t_name.text = str(t.get("display_name"))
		_t_state.text = t.state_name()
		_set_bar(_t_hp, t.hp_ratio())
		if t != _t_last:
			_t_last = t
			_t_vb.call("snap", t.hp_ratio())       # 换了目标：直接到位，不留掉血残影
		else:
			_t_vb.call("set_value", t.hp_ratio())
		var lag := _t_hp_lag.size.x / 360.0
		_set_bar(_t_hp_lag, lerpf(lag, t.hp_ratio(), 0.04) if lag > t.hp_ratio() else t.hp_ratio())
		_set_bar(_t_pst, t.posture_ratio())
		_t_pst.color = _posture_col(t.posture_ratio())
		_hint.text = "破绽！按 J / 左键 处决" if t.is_broken() else ""
		(_t_pst.get_parent() as Control).visible = not air_on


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


func refresh(p: Player, sm: SwordManager) -> void:
	var r := p.realm
	var cb: Color = r["col_b"]
	for i in _strip.size():
		_strip[i].modulate = Color.WHITE.lerp(cb, 0.6) if i == p.realm_idx else Color(1, 1, 1, 0.45)
	_title.text = "%s期" % r["name"]
	_title.modulate = Color.WHITE.lerp(cb, 0.45)
	var blink_txt := "%dm · %dm/s" % [int(r["blink"]), int(r["blink_spd"])] if float(r["blink"]) > 0.0 else "未掌握"
	var sw_txt := "未召出（Q）"
	if sm.is_ready():
		sw_txt = "%d 柄 · 剩 %ds" % [sm.swords.size(), int(ceil(sm.time_left()))]
	elif sm.active:
		sw_txt = "召剑中 %d/%d" % [sm.swords.size(), int(r["swords"])]
	var art := Realm.art_info(r)
	var spell_txt := "空战斗法：结丹起"
	if Realm.art(r) > 0:
		spell_txt = "空战剑诀 Z/X/C：%s　E 长按连发：%s %d 柄/秒" % [" · ".join(PackedStringArray(art["stages"])), art["volley"], int(r["volley"])]
	_info.text = "飞行方式：%s\n飞剑阵：%s　阵型 %s · %s　出剑间隔 %.2fs　连斩 %d　索敌 %dm　自动出剑：%s\n%s\n遁速上限：%d m/s　闪现：%s　状态：%s" % [
		r["flight"], sw_txt, art["form"], art["strike"], float(r["atk_cd"]), int(r["chain"]), int(r["range"]),
		"开" if sm.auto_attack else "关", spell_txt, int(r["speed"]), blink_txt, p.state_text()]
	_speed.text = "%d m/s　高度 %dm" % [int(round(p.speed())), int(round(p.global_position.y))]
	_speed.modulate.a = 1.0 if p.st != Player.St.GROUND else 0.0
	_refresh_combat(p)
	_refresh_cross(p)
	_place_plate()
	_tick_level_map()
	plate.refresh(p)
	if _unl == null:
		_unl = UnlockUI.new()
		_unl.set("hud", self)
		add_child(_unl)
	_unl.call("tick", p)      # 开放演出（主城里）/ 第一次用的引导（关卡里）
	_hub_notes()
	if _help_key(p) != _help_for:
		_build_help(p)
	# 右上角的洞府按钮：只在大厅（大世界里那个位置是 raid_hud.gd 的背包按钮）
	_bag_btn.visible = (not compact or lobby) and not trailer and get_parent().get("level") == null and not _cine_busy()
	if _bag_btn.visible:
		_bag_btn.position = UiStyle.corner_pos(get_viewport().get_visible_rect().size)
	_layout_dock()
	# 头像上的「换英雄」：和洞府按钮同进同出（只在主城）
	_hero_btn.visible = false      # 2026-12-03 不再选英雄：点头像不再开英雄页（hero_select_ui.gd 已删）
	if _hero_btn.visible:
		_hero_btn.scale = plate.scale
		_hero_btn.position = plate.position + (Plate.AV_C - Vector2(Plate.AV_R, Plate.AV_R)) * plate.scale
	_refresh_air(p)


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
	# 2026-11-25 觉醒槽画成一根条（原来只有一行「觉醒 N%」的字）：底 + 填充，满了发金光
	_awk_bg = ColorRect.new()
	_awk_bg.color = Color(0.05, 0.06, 0.08, 0.55)
	_awk_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sk_root.add_child(_awk_bg)
	_awk_fill = ColorRect.new()
	_awk_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sk_root.add_child(_awk_fill)
	_awk_bg.self_modulate.a = 0.0
	_awk_fill.self_modulate.a = 0.0
	_awk_vb = VKBar.new()
	_awk_vb.set("segs", 10)
	_awk_vb.set("edge_w", 2.5)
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
	if _sk_key[i].text != key:
		_sk_key[i].text = key
	if _sk_name[i].get_theme_color("font_color") != name_col:
		_sk_name[i].add_theme_color_override("font_color", name_col)


## 2026-12-03 桌面的「兵器」一行（手机上是右下的「换」）：手里那把 + 开放了的几把的键位；拿着法诀时技能框收起，这行写「J 放法诀」
func _refresh_weapon_lab(p: Player, hero_ui: bool, x0: float, y0: float) -> void:
	var opened: Array = p.weapons_open() if hero_ui else []
	_wpn_lab.visible = hero_ui and not touch and not trailer and (opened.size() >= 2 or p.fajue_mode())
	if not _wpn_lab.visible:
		return
	var parts: PackedStringArray = []
	for w: String in opened:
		var d: Dictionary = HeroDefs.weapon(w)
		var nm := str(d.get("name", w))
		parts.append(("【%s %s】" if w == p.weapon else "%s %s") % [str(d.get("key", "")), nm])
	var t := "兵器　" + "　".join(parts)
	if opened.size() >= 2:
		t += "　· Tab 换"
	if p.fajue_mode():
		t += "　　J / 左键 放法诀"
	var why := p.swap_block()
	if why.length() > 4:
		t += "　（%s）" % why
	_wpn_lab.text = t
	_wpn_lab.position = Vector2(x0, y0 - 34.0)


## 2026-11-24 搜打撤 PvP 重构：英雄档（player.hero_id != ""）的桌面技能框 —— E / Z / Q / R 四格，每格读技能脚本的
## skill_info(i)（{key, name, desc, cd, mp, cd_ratio, ready, awake_name?, awake_only?}，kit_yujian.gd / kit_canghong.gd）：
## 名字（苍鸿觉醒后换成 瞬狱 / 剑域 / 天斩 / 万剑归宗，字转朱色）、灵力、冷却从上往下盖。
## 御剑的 R（大罡剑阵）只在 kit.btn_visible(3)（觉醒中）露出来；御剑的 Z 照老框写下一式的名字和灵力（三式轮放）。手机不画（冷却画在触屏键上）
func _refresh_hero_skills(p: Player, kit: Node, x0: float, y0: float, lc: Color) -> void:
	var a := p.air
	var aw := a.awake_t > 0.0
	for i in 4:
		var box := _sk_box[i]
		box.visible = not touch and not p.fajue_mode() and (not kit.has_method("btn_visible") or bool(kit.call("btn_visible", i)))      # 2026-12-03 拿着法诀：四格收起
		if not box.visible:
			continue
		box.position = Vector2(x0 + 124.0 * float(i), y0)
		var v: Variant = kit.call("skill_info", i)
		var info: Dictionary = v if v is Dictionary else {}
		var nm := str(info.get("name", ""))
		var mp := float(info.get("mp", 0.0))
		if i == 1 and p.hero_id == "yujian":
			var k: int = a.next_skill()
			nm = a.skill_name(k)
			mp = a.skill_cost(k)
		var sub := "灵力 %d" % int(roundf(CS.mp_shown(p.realm_idx, mp))) if mp > 0.0 else ""
		if kit.has_method("touch_text") and str(kit.call("touch_text", i)) == "收":
			sub = "再按收起"      # 御剑飞剑阵开着
		var locked := bool(info.get("locked", false))
		if locked:
			sub = "Lv%d 解锁" % int(info.get("unlock_lv", 1))      # 2026-11-26 上古传承：熟练没到的技能
		if kit.has_method("skill_charges") and not locked:
			var chg: Vector2i = kit.call("skill_charges", i)      # 2026-12-01 佛掌第三版：段数制的技能（佛光掌三段）写「剩几 / 共几」
			if chg.y > 1:
				sub = "%d/%d" % [chg.x, chg.y]
		var fuel := float(info.get("fuel", -1.0))      # 2026-11-27 化龙二期：按住喷火中，这一格写剩余火量（秒）、底下一条火量
		if fuel >= 0.0:
			sub = "火 %.1fs" % maxf(float(info.get("fuel_s", 0.0)), 0.0)
		_set_name(_sk_name[i], nm + ("\n" + sub if sub != "" else ""))
		var changed := bool(info.get("aw", aw and (info.has("awake_name") or bool(info.get("awake_only", false)))))
		var kc := UiStyle.CINNABAR
		if bool(info.get("dragon", false)):
			# 2026-11-26 化龙中：四格键字换龙色；晚上起按槽觉醒（这一格用的是觉醒版才转金赤），颜色读传承的 def.palette
			kc = _layer_ui_col(p, changed)
		if _sk_key[i].get_theme_color("font_color") != kc:
			_sk_key[i].add_theme_color_override("font_color", kc)
		_ink_key(i, HERO_KEYS[i], UiStyle.CINNABAR if changed else UiStyle.TEXT_INK)
		_sk_cd[i].size.y = 46.0 * clampf(float(info.get("cd_ratio", 0.0)), 0.0, 1.0)
		_sk_cd[i].color = Color(lc.r, lc.g, lc.b, 0.45)
		if fuel >= 0.0:
			# 用掉的火量从上往下盖一层传承色（剩得越少盖得越多；停火后才换回冷却）
			_sk_cd[i].size.y = 46.0 * clampf(1.0 - fuel, 0.0, 1.0)
			var fc := _layer_ui_col(p, changed)
			_sk_cd[i].color = Color(fc.r, fc.g, fc.b, 0.5)
		# 2026-11-30 化龙三期：能量制的技能（龙息：松手不进冷却、喷光才进）格子底下一条能量，冷却中是空的、转完回满
		var en := float(info.get("energy", -1.0))
		_sk_en[i].visible = en >= 0.0 and not locked
		if en >= 0.0:
			_sk_en[i].size.x = 114.0 * clampf(en, 0.0, 1.0)
			var ec := _layer_ui_col(p, changed).lightened(0.3)
			_sk_en[i].color = Color(ec.r, ec.g, ec.b, 0.95)
		if locked:
			_sk_cd[i].size.y = 46.0
			_sk_cd[i].color = Color(0.1, 0.1, 0.12, 0.38)      # 锁着：整格压一层暗
			box.modulate = Color(0.8, 0.8, 0.84, 0.82)
		else:
			box.modulate = Color(1, 1, 1, 1.0) if bool(info.get("ready", true)) else Color(0.82, 0.82, 0.84, 0.7)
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
	var fr: Node = p.fruit
	_fr_box.visible = not touch and fr != null and bool(fr.call("has_equip"))
	if not _fr_box.visible:
		return
	_fr_box.position = Vector2(x, y)
	var aw := p.air.awake_t > 0.0
	var nm := str(fr.call("display_name"))
	var kcol := _layer_ui_col(p, false).lightened(0.62 if bool(fr.get("active")) else 0.0)      # 传承中底色是深的传承色：键字提亮
	if _fr_key.get_theme_color("font_color") != kcol:
		_fr_key.add_theme_color_override("font_color", kcol)
	if bool(fr.get("active")):
		var t := int(ceilf(float(fr.get("fruit_t"))))
		var aw_look := aw and bool(fr.call("any_awakened"))
		var txt := "%s %ds" % [nm, t] + ("\n觉醒中" if aw else "")
		_set_name(_fr_name, txt)
		_fr_box.color = Color(_layer_ui_col(p, aw_look).darkened(0.38), 0.94)      # 深色底（界面是墨玉调，浅底上白字看不清）
		_fr_cd.size.y = 46.0 * (1.0 - float(fr.call("ratio")))
		_fr_cd.color = Color(0.05, 0.08, 0.12, 0.18)
		_fr_box.modulate = Color.WHITE
	else:
		var weak := float(fr.get("weak_t")) > 0.0
		var cd := float(fr.get("cd_t"))
		var txt2 := "虚弱" if weak else (("%s %ds" % [nm, int(ceilf(cd))]) if cd > 0.0 else nm)
		_set_name(_fr_name, txt2)
		_fr_box.color = Color(UiStyle.SURF, 0.86)
		_fr_cd.size.y = 46.0 * float(fr.call("cd_ratio"))
		_fr_cd.color = Color(0.3, 0.6, 0.9, 0.42)
		_fr_box.modulate = Color.WHITE if bool(fr.call("can_eat")) else Color(0.82, 0.82, 0.84, 0.7)


## 英雄档的技能框 / 觉醒槽落地也留着的场合：任何关卡里（2026-11-25 主干解耦：英雄到处都用，原来只在新图）；主城看 GROUND_SKILLS_IN_HUB
func _ground_skills() -> bool:
	var m := get_parent()
	if m == null:
		return false
	if m.get("level") != null:
		return true
	return GROUND_SKILLS_IN_HUB


func _refresh_air(p: Player) -> void:
	var air := p.st == Player.St.AIR
	var kit: Node = p.kit if p.hero_id != "" else null
	var hero_ui := kit != null and is_instance_valid(kit) and kit.has_method("skill_info")
	# 2026-11-24 F_ui（gap-skills-hidden-ground）：新图里英雄档在地上也露技能框（桌面）和觉醒槽：出生、走路、开箱、打地面的怪都是站着的，
	# 以前得先被打飞 / 腾空才知道有 E Z Q R 和觉醒。地上只露这两样，连击数 / 对波 / 蓄力条照旧只在空中
	var on := (air or (hero_ui and _ground_skills())) and not trailer
	_sk_root.visible = on
	if not on:
		_combo_n = 0
		return
	var a := p.air
	var vs := get_viewport().get_visible_rect().size
	var x0 := vs.x - 4.0 * 124.0 - 18.0
	var y0 := vs.y - 250.0
	var lc := Realm.line_color(p.realm)
	if hero_ui:
		_refresh_hero_skills(p, kit, x0, y0, lc)      # 2026-11-24 英雄档：E Z Q R 四格，读技能脚本
	elif _fr_box != null:
		_fr_box.visible = false
	_refresh_weapon_lab(p, hero_ui, x0, y0)
	if not air:
		_combo_n = 0
		_combo_lab.visible = false
		_combo_sub.visible = false
		_clash_lab.visible = false
		(_chg.get_parent() as Control).visible = false
		_awk_update(vs, a, lc, false)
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
	# 连击数：数字变化时弹一下
	if a.combo != _combo_n:
		if a.combo > _combo_n:
			_combo_pop = 1.0
		_combo_n = a.combo
	_combo_pop = maxf(_combo_pop - get_process_delta_time() * 6.0, 0.0)
	var show := a.combo >= 2
	_combo_lab.visible = show
	_combo_sub.visible = show
	if show:
		_combo_lab.text = "%d 连击" % a.combo
		_combo_lab.position = Vector2(vs.x - 330.0, vs.y * 0.36 - 10.0 * _combo_pop)
		_combo_lab.scale = Vector2.ONE * (1.0 + 0.25 * _combo_pop)
		_combo_lab.modulate = Color.WHITE.lerp(Color(1.0, 0.5, 0.3), clampf(float(a.combo) / 30.0, 0.0, 1.0))
		_combo_sub.text = "伤害 %s" % NumFmt.fmt(float(a.combo_dmg) * _combo_ratio())
		_combo_sub.position = Vector2(vs.x - 322.0, vs.y * 0.36 + 68.0)
	# 觉醒槽：底部居中一行字
	_awk_update(vs, a, lc, true)
	# 对波：屏幕中上方提示 + 相持条（借蓄力条）
	var wk: float = a.warn_k()
	_clash_lab.visible = a.in_clash() or wk > 0.0
	if a.in_clash():
		_clash_lab.text = "飞剑对波！连点「攻击」"
		_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
		_clash_lab.position = Vector2(vs.x * 0.5 - 240.0, vs.y * 0.2)
		_clash_lab.scale = Vector2.ONE * (1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.03))
	elif wk > 0.0:
		# 预警：对手的飞剑要来了，点「剑」接下来对波（下面的条是剩余时间）
		_clash_lab.text = "飞剑来袭！点「剑」对波" if touch else "飞剑来袭！按 E 对波"
		_clash_lab.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
		_clash_lab.position = Vector2(vs.x * 0.5 - 250.0, vs.y * 0.2)
		_clash_lab.scale = Vector2.ONE * (1.1 + 0.1 * sin(Time.get_ticks_msec() * 0.04))
	# 蓄力条：准星下方（对波时是交汇点位置，预警时是剩余时间）
	var ck := a.clash_u() if a.in_clash() else (wk if wk > 0.0 else a.charge_k())
	(_chg.get_parent() as Control).visible = ck > 0.0
	if ck > 0.0:
		(_chg.get_parent() as Control).position = Vector2(vs.x * 0.5 - 100.0, vs.y * 0.5 + 60.0)
		_set_bar(_chg, ck)
		_chg.color = POSTURE_COL if ck < 1.0 else UiStyle.CINNABAR.lerp(lc, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03))


# ---------- 英雄选择（2026-11-24 界面专项）----------

const HERO_UI := "res://scripts/ex/hero_select_ui.gd"


## 头像左下角一枚小纸片写「换」：告诉人头像能点（右下角那枚朱印是段位）
func _draw_hero_btn() -> void:
	if not _dock.is_empty():
		return          # 右上角已经有单独的「英雄」入口：头像还能点，但不再多画一枚「换」
	var mode := _hero_btn.get_draw_mode()
	var hot := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	var c := Vector2(Plate.AV_R, Plate.AV_R) + Vector2(-37.0, 38.0)
	_hero_btn.draw_circle(c, 15.5, UiStyle.CINNABAR if hot else UiStyle.LINE, true, -1.0, true)
	_hero_btn.draw_circle(c, 13.5, UiStyle.PAPER, true, -1.0, true)
	var f: Font = font if font != null else ThemeDB.fallback_font
	var ts := f.get_string_size("换", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	_hero_btn.draw_string(f, c + Vector2(-ts.x * 0.5, f.get_ascent(16) - f.get_height(16) * 0.5), "换", HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			UiStyle.CINNABAR if hot else UiStyle.TEXT_INK)


## 主城里点左上角头像：开全屏的英雄选择界面（scripts/ex/hero_select_ui.gd，它自己暂停树、放鼠标，关掉时恢复）。
## 能不能开的条件和 _open_abode 一样：演出中 / 已经暂停 / 开着选关 / 切场景途中 / 人在关卡里都不开
func _open_heroes() -> void:
	if _cine_busy():
		return
	var m := get_parent()
	var ui: Variant = m.get("level_ui") if m != null else null
	if not is_instance_valid(ui) or get_tree().paused or bool(ui.is_open()):
		return
	if bool(m.get("_switching")) or m.get("level") != null or not ResourceLoader.exists(HERO_UI):
		return
	(load(HERO_UI) as GDScript).call("open", ui, true)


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


## 一颗入口圆片。新样式库不在（老分支）时退回原来的纸片圆按钮
func _dock_button(icon_name: String, text: String, old_icon: String) -> Button:
	var b: Button = null
	if ResourceLoader.exists(META_KIT):
		b = (load(META_KIT) as GDScript).call("dock_tile", icon_name, DOCK_D, text)
	if b == null:
		b = UiStyle.round_icon_button(old_icon)
		b.set_meta("badge", text)
	return b


func _build_dock() -> void:
	if not ResourceLoader.exists(META_KIT):
		return
	# 2026-12-03 不再选英雄（一个主角 + 三把武器）：「英雄」入口去掉，_dock = [坊市, 境界]
	for e: Array in [["meta_icon_shop", "坊市", _open_meta.bind("shop")], ["meta_icon_rank", "境界", _open_meta.bind("rank")]]:
		var b := _dock_button(str(e[0]), str(e[1]), "pouch")
		b.visible = false
		b.set_meta("unl", str(Unl.DOCK.get(str(e[1]), "")))
		b.pressed.connect(_dock_press.bind(b, e[2] as Callable))
		b.add_to_group("touch_ui")
		add_child(b)
		_dock.append(b)
	if ResourceLoader.exists(INHERIT_UI):
		_inh_btn = _dock_button("meta_icon_inherit", "传承", "pouch")
		_inh_btn.visible = false
		_inh_btn.set_meta("unl", "inherit")
		_inh_btn.pressed.connect(_dock_press.bind(_inh_btn, _open_inherit))
		_inh_btn.add_to_group("touch_ui")
		add_child(_inh_btn)
		_draw_btn = _dock_button("meta_icon_draw", "启灵", "pouch")
		_draw_btn.visible = false
		_draw_btn.set_meta("unl", "inherit")
		_draw_btn.pressed.connect(_dock_press.bind(_draw_btn, _open_inherit.bind(true)))
		_draw_btn.draw.connect(_draw_draw_dot)
		_draw_btn.add_to_group("touch_ui")
		add_child(_draw_btn)
		_codex_btn = _dock_button("meta_icon_codex", "图鉴", "pouch")
		_codex_btn.visible = false
		_codex_btn.set_meta("unl", "inherit")
		_codex_btn.pressed.connect(_dock_press.bind(_codex_btn, _open_inherit.bind(false, true)))
		_codex_btn.draw.connect(_draw_inh_dot)
		_codex_btn.add_to_group("touch_ui")
		add_child(_codex_btn)
		_inh_prime()
	if ResourceLoader.exists(FJ_PAGE):
		_fj_btn = _dock_button("meta_icon_fajue", "法诀", "pouch")
		_fj_btn.visible = false
		_fj_btn.set_meta("unl", "fajue")
		_fj_btn.pressed.connect(_dock_press.bind(_fj_btn, _open_fajue))
		_fj_btn.add_to_group("touch_ui")
		add_child(_fj_btn)


## 七颗排在右上角：图鉴 启灵 传承 英雄 备战 坊市 境界（靠右对齐；后六颗的位置和加图鉴之前一样）
func _layout_dock() -> void:
	if _dock.is_empty():
		return
	var on := _bag_btn.visible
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
	var vs := get_viewport().get_visible_rect().size
	# 2026-12-08 入口换成用户的徽章（vk_meta.dock_tile 按徽章定按钮大小，存在 meta base_size）：靠右对齐、从右往左按各颗实际宽度排，藏掉的不占位；
	# 一排放不下（窄屏 / 七颗全开时会压到左上角玩家牌）就整排等比缩小（改按钮 size，不动 scale），最小 0.7
	var want := 0.0
	for i in shown.size():
		var bs0: Vector2 = shown[i].get_meta("base_size", shown[i].size)
		want += bs0.x + (0.0 if i == 0 else (DOCK_GAP_ART if shown[i].has_meta("art") else DOCK_GAP))
	var left := 12.0
	if plate != null and is_instance_valid(plate) and plate.visible:
		left = plate.position.x + plate.size.x * plate.scale.x + 20.0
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


## 点「传承」：开上古传承的全屏页（它自己暂停树、放鼠标，关掉时恢复）。能不能开的条件同 _open_heroes。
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


## 2026-12-10 用户：「左上角不要玩家牌，要做成地图，所有大世界的关卡都一样，只有大厅才用角色牌，pc 端也是一样的」
##   → 关卡里（手机 / 电脑一样）玩家牌一律是底部正中状态条，左上角给小地图；只有主城 / 大厅用左上角的角色牌
func plate_bottom() -> bool:
	if plate == null:
		return false
	if is_instance_valid(plate.get("raid")):
		return true
	var m := get_parent()      # 万仙斗法场 / 新手教学场这类不建搜打撤管理器的关卡：在关卡里就一样摆到底部（12-09 用户：最新改动要用到所有关卡）
	return m != null and m.get("level") != null and not lobby


func _place_plate() -> void:
	var bot := plate_bottom()
	plate.call("set_bottom", bot)
	if bot:
		var vs := get_viewport().get_visible_rect().size
		var bs: Vector2 = Plate.BOT_SIZE * PLATE_BOT_K
		plate.scale = Vector2.ONE * PLATE_BOT_K
		plate.position = Vector2(roundf(vs.x * 0.5 - bs.x * 0.5), roundf(vs.y - bs.y - 6.0))
	else:
		plate.scale = Vector2(1.15, 1.15) if touch else Vector2.ONE
		plate.position = Vector2(14, 12)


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
	_awk_lab.position = Vector2(x0 + w + 12.0, y0 - 10.0)      # 字放在条的右边：条上面那一行是锁定目标的血条 / 状态，叠在一起看不清
	_awk_bg.position = Vector2(x0 - 2.0, y0 - 2.0)
	_awk_bg.size = Vector2(w + 4.0, 10.0)
	_awk_fill.position = Vector2(x0, y0)
	_awk_vb.position = Vector2(x0 - 4.0, y0 - 6.0)
	_awk_vb.size = Vector2(w + 8.0, 16.0)
	var hero: bool = a.player.hero_id != ""
	# 2026-12-02 按等级开放：觉醒元婴一层开放，之前这条整个藏起来
	var awk_on: bool = not hero or Unl.has("awaken") or a.awake_t > 0.0
	_awk_lab.visible = awk_on
	_awk_bg.visible = awk_on
	_awk_fill.visible = awk_on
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
		_awk_fill.size = Vector2(w * clampf(a.awake_t / maxf(full, 0.1), 0.0, 1.0), 6.0)
		_awk_fill.color = Color.WHITE.lerp(lc, 0.55)
		_awk_vb.call("set_value", clampf(a.awake_t / maxf(full, 0.1), 0.0, 1.0), false)
		_awk_vb.set("col", VK.PINK)
		_awk_vb.set("pulse", 0.0)
		_awk_lab.text = "觉醒中 %ds" % int(ceil(a.awake_t))
		_awk_lab.modulate = Color.WHITE.lerp(lc, 0.6)
		return
	var k := clampf(a.awaken / 100.0, 0.0, 1.0)
	_awk_fill.size = Vector2(w * k, 6.0)
	if k >= 1.0:
		var p := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		_awk_fill.color = Color(1.0, 0.8 + 0.12 * p, 0.35 + 0.25 * p)
		_awk_vb.call("set_value", 1.0, false)
		_awk_vb.set("col", VK.YELLOW)
		_awk_vb.set("pulse", 1.0)
		var how := ("点「觉」觉醒" if touch_on else "按 V 觉醒") if hero else ("按住「御」聚气觉醒" if touch_on else "按住 V 聚气觉醒")
		_awk_lab.text = "觉醒已满　" + ("" if air else "腾空后") + how
		_awk_lab.modulate = Color(1.0, 0.86, 0.45)
	else:
		_awk_fill.color = Color(lc.r, lc.g, lc.b, 0.9)
		_awk_vb.call("set_value", k, false)
		_awk_vb.set("col", Color(lc.r, lc.g, lc.b).lerp(VK.SKY, 0.3))
		_awk_vb.set("pulse", 0.0)
		_awk_lab.text = "觉醒 %d%%" % int(a.awaken)
		_awk_lab.modulate = Color(1, 1, 1, 0.7)

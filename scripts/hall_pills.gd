extends CanvasLayer
## 主城底部的「渡劫突破」条（节点名还叫 HallPills：main.gd 建、觉醒 / 法诀页 / 自检都按这个名字找它）。
## 来历：2026-11-20 起这里是「一键服丹」（吃洞府仓库里的修为丹）；2026-12-03 瓶颈时主按钮改成「渡劫突破」。
## 2026-12-04 丹药改版（用户：「我不要做吃丹这种玩法了，我想做大世界打怪升级……唯一可以保留的丹药，就是突破用的」）：
##   修为丹 / 回春丹 / 一键服丹全删，修为只从杀怪（当场涨）和离线收益来。这条只在主城里、修为到了大境界瓶颈时出现：
##   · 上面一行「渡劫所需」—— 破境丹 有 / 要、灵石 有 / 要，够的青、缺的朱砂；
##   · 左边「X期 · 修为 Lv.x　已满 · 结转 +N」+ 一道满格的朱砂条，右边主按钮「渡劫突破」（材料齐了一呼一吸地亮）；
##     都够 → 点了就地起劫（hub_hall.gd 的 start_break_here）；不够 → 点了在头上飘一行缺什么、去哪弄。键盘 H 同样。
##   · 第一次到瓶颈（炼气修为满）送一颗筑基丹（Prog.gift_first_key，每个存档一次）。
##   不在瓶颈时整条藏起来（主城不留常驻的大按钮；修为进度看左上的玩家牌）。老大厅（试剑台）没有主城那套渡劫结算，不出现。
##   擂台对战、雷劫 / 结婴演出、择境 / 洞府界面开着时也藏。
## 故意不写 class_name：用 preload 引用。

const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")
const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const Sfx := preload("res://scripts/sfx.gd")
const Tribulation := preload("res://scripts/tribulation.gd")
const YuanCine := preload("res://scripts/yuanying_cine.gd")
const Unl := preload("res://scripts/unlocks.gd")          # 坊市开没开（缺破境丹时提示去哪弄）

var main: Node                  # main.gd（看 level / level_ui 判断是不是在大厅）
var player: Node3D
var font: Font
var touch := false

var _bar: PanelContainer
var _lab: Label
var _exp_bg: Panel
var _exp: ColorRect
var _btn: Button
var _mats: HBoxContainer        # 条上面那一行「渡劫所需」
var _mat_key: Label
var _mat_key_icon: TextureRect
var _mat_ls: Label
var _mat_to := -1               # 这一行现在写的是通往哪个境界的（换了才重排图标）
var _break_mode := false        # 正在显示（修为到了瓶颈、在主城里）
var _pulse := 0.0
var _float_n := 0


func _ready() -> void:
	layer = 11
	_bar = PanelContainer.new()
	_bar.add_theme_stylebox_override("panel", UiStyle.plaque(0.96, 1, 8.0))
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 18
	_bar.theme = th
	_bar.visible = false
	add_child(_bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_bar.add_child(col)
	_build_mats(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	_lab = Label.new()
	_lab.add_theme_font_size_override("font_size", 19)
	_lab.add_theme_color_override("font_color", UiStyle.TEXT_INK)
	info.add_child(_lab)
	_exp_bg = Panel.new()
	_exp_bg.add_theme_stylebox_override("panel", UiStyle.bar_frame())
	_exp_bg.custom_minimum_size = Vector2(180, 7)
	info.add_child(_exp_bg)
	_exp = ColorRect.new()
	_exp.color = UiStyle.CINNABAR
	_exp.size = Vector2(0, 7)
	_exp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exp_bg.add_child(_exp)
	_btn = Button.new()
	_btn.icon = UiStyle.icon("key")
	_btn.expand_icon = true
	_btn.add_theme_constant_override("icon_max_width", 34)
	_btn.custom_minimum_size = Vector2(220, 56)
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.add_theme_font_size_override("font_size", 22)
	UiStyle.style_primary(_btn)
	_btn.pressed.connect(_on_main)
	row.add_child(_btn)
	if not InputMap.has_action("hall_break"):
		InputMap.add_action("hall_break")
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_H
		InputMap.action_add_event("hall_break", ev)


## 条上面那一行「渡劫所需」：小题 + 破境丹（图标 + 名字 + 有 / 要）+ 灵石（图标 + 有 / 要）
func _build_mats(host: VBoxContainer) -> void:
	_mats = HBoxContainer.new()
	_mats.add_theme_constant_override("separation", 10)
	_mats.alignment = BoxContainer.ALIGNMENT_CENTER
	host.add_child(_mats)
	var head := Label.new()
	head.text = "渡劫所需"
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", UiStyle.GOLD)
	_mats.add_child(head)
	_mat_key_icon = _mat_icon(null)
	_mat_key = _mat_chip(_mat_key_icon)
	_mat_ls = _mat_chip(_mat_icon(UiStyle.icon("lingshi")))


func _mat_icon(tex: Texture2D) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(30, 30)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 一枚材料小签：深色圆角片里 图标 + 一行字。返回那行字的 Label
func _mat_chip(icon: TextureRect) -> Label:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UiStyle.slot())
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	chip.add_child(h)
	h.add_child(icon)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 20)
	h.add_child(l)
	_mats.add_child(chip)
	return l


func in_hall() -> bool:
	if main == null or main.get("level") != null:
		return false
	# 2026-11-24 用户：擂台对战时不要这个按钮（入场倒数 / 对决 / 结算都算；匹配等人的那十秒还在大厅里，照常显示）
	var hub: Variant = main.get("hub")
	if is_instance_valid(hub) and hub.has_method("duel_busy") and bool(hub.call("duel_busy")):
		return false
	var ui: Variant = main.get("level_ui")
	return ui == null or not bool(ui.is_open())


## 2026-11-20 数值框架：修为按存档里的境界算（和 Prog 一致），不看主角身上的 realm_idx（GM 换境界时两者会不一样）
func _realm() -> int:
	return Profile.realm()


## 有雷劫 / 结婴演出在播：整条藏起来
func _busy() -> bool:
	return Tribulation.running or YuanCine.playing != null


## 主城（hub_hall.gd）开着：渡劫结算在它那边，这条才出现
func _hub() -> Node:
	var hub: Variant = main.get("hub") if main != null else null
	if is_instance_valid(hub) and bool(hub.get("active")) and hub.has_method("start_break_here"):
		return hub
	return null


## 修为到了瓶颈时要去的境界；不在瓶颈 / 已是大乘 / 不在主城返回 -1
func break_to() -> int:
	var r := _realm()
	if r >= Prog.REALMS - 1 or not Prog.profile_at_cap() or _hub() == null:
		return -1
	return r + 1


## 仓库 / 随身 / 储物戒里有几颗通往 to 的破境丹
func key_count(to: int) -> int:
	var n := 0
	for k: String in ["stash", "carry", "ring"]:
		for it: Variant in (Profile.data().get(k, []) as Array):
			if it is Dictionary and str((it as Dictionary).get("kind", "")) == "key" and int((it as Dictionary).get("to", 0)) == to:
				n += 1
	return n


## 渡劫的材料齐了没有
func break_ready(to: int) -> bool:
	return to >= 0 and key_count(to) > 0 and Profile.lingshi() >= Prog.break_cost(to)


## 主按钮：瓶颈时「渡劫突破」（不在瓶颈时整条藏着，按 H 也没反应）
func _on_main() -> void:
	if break_to() >= 0:
		start_break()


## 点了「渡劫突破」：材料够就地起劫；不够飘一行缺什么、去哪弄
func start_break() -> void:
	var to := break_to()
	var hub := _hub()
	if to < 0 or hub == null or not in_hall() or _busy():
		return
	if key_count(to) <= 0:
		var key_name := str(Items.KEYS[clampi(to, 0, Items.KEYS.size() - 1)])
		var where := "禁地里搜得到，首领掉的残片也能回丹房合"
		if Prog.SHOP_KEY.has(to) and Unl.has("shop"):
			where = "坊市有卖，禁地里也搜得到"
		_float("缺【%s】· %s" % [key_name, where], Color(1.0, 0.7, 0.45))
		Sfx.play("chip", -8.0, 0.7)
		return
	var cost := Prog.break_cost(to)
	if Profile.lingshi() < cost:
		_float("灵石不足 · 渡劫要 %s（现有 %s），去禁地带些东西回来卖" % [Prog.short_num(float(cost)), Prog.short_num(float(Profile.lingshi()))],
				Color(1.0, 0.7, 0.45))
		Sfx.play("chip", -8.0, 0.7)
		return
	var err := str(hub.call("start_break_here"))
	if err != "":
		_float(err, Color(1.0, 0.7, 0.45))


## 主角头上飘一行字：匀速往上走（1.5 m/s），连着飘的左右稍微错开，排成一列不叠在一起
func _float(text: String, col: Color, up := 0.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Vfx.font
	l.font_size = 46
	l.pixel_size = 0.0075
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0.06, 0.06, 0.08, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	player.get_parent().add_child(l)
	var k := _float_n % 2
	_float_n += 1
	var cam := player.get_viewport().get_camera_3d()
	var side := cam.global_basis.x if cam != null else Vector3.RIGHT
	l.global_position = player.global_position + Vector3.UP * (2.6 + up) + side * (0.0 if up > 0.0 else (0.3 if k == 1 else -0.3) + randf_range(-0.06, 0.06))
	l.scale = Vector3.ONE * 0.5
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position:y", l.global_position.y + 1.8, 1.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("hall_break") and _bar.visible:
		_on_main()


func _process(dt: float) -> void:
	var to := break_to() if in_hall() and not _busy() else -1
	if to == 1 and Prog.gift_first_key():
		# 第一次到瓶颈：送一颗筑基丹（每个存档一次）
		_float("初至瓶颈 · 天道降下【筑基丹】一颗", Color(1.0, 0.86, 0.45), 0.5)
		Vfx.breakthrough(player.global_position, Data.TIER_COLORS[0], 0.4)
		Sfx.play("perfect", -8.0, 1.1)
	_break_mode = to >= 0
	_bar.visible = _break_mode
	if not _break_mode:
		return
	var r := _realm()
	var cu := Profile.cult(r)
	var lv := int(cu[0])
	_lab.text = "%s期 · 修为 Lv.%d" % [Realm.LIST[r]["name"], lv]
	# 2026-11-23：瓶颈时杀怪的修为照收（突破时结转），写一下已经结转了多少
	var ov := Prog.carry_over(lv, float(cu[1]), r)      # 突破后带进下一境界的量（下一境界的单位，和渡劫成功的提示一致）
	_lab.text += ("　已满 · 结转 +%s" % Prog.short_num(ov)) if ov >= 0.5 else "　已满"
	_exp.size.x = maxf(_exp_bg.size.x, 180.0)
	_tick_break(to, dt)
	var vs := get_viewport().get_visible_rect().size
	_bar.reset_size()
	_bar.position = Vector2(roundf((vs.x - _bar.size.x) * 0.5), roundf(vs.y - 14.0 - _bar.size.y))


## 材料行（破境丹 有 / 要、灵石 有 / 要，够的青、缺的朱砂）+ 主按钮「渡劫突破」（材料齐了一呼一吸地亮）
func _tick_break(to: int, dt: float) -> void:
	if _mat_to != to:
		_mat_to = to
		var kt := UiStyle.icon("key_%d" % clampi(to, 1, 7))
		_mat_key_icon.texture = kt if kt != null else UiStyle.icon("key")
		_btn.icon = _mat_key_icon.texture
	var have := key_count(to)
	var cost := Prog.break_cost(to)
	var ls := Profile.lingshi()
	_mat_key.text = "%s  %d / 1" % [str(Items.KEYS[clampi(to, 0, Items.KEYS.size() - 1)]), have]
	_mat_key.add_theme_color_override("font_color", UiStyle.JADE if have > 0 else UiStyle.CINNABAR.lightened(0.25))
	_mat_ls.text = "灵石  %s / %s" % [Prog.short_num(float(ls)), Prog.short_num(float(cost))]
	_mat_ls.add_theme_color_override("font_color", UiStyle.JADE if ls >= cost else UiStyle.CINNABAR.lightened(0.25))
	var ready := have > 0 and ls >= cost
	_btn.text = "渡劫突破" if ready else "渡劫突破 · 材料不足"
	_btn.disabled = false
	_btn.modulate.a = 1.0 if ready else 0.72
	_pulse += dt
	var glow := (0.5 + 0.5 * sin(_pulse * 4.2)) if ready else 0.0
	_btn.self_modulate = Color(1.0 + 0.28 * glow, 1.0 + 0.2 * glow, 1.0 + 0.05 * glow)

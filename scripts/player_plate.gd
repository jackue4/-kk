extends Control
const VKMetaRealm := preload("res://scripts/vivid/vk_meta.gd")      # 2026-12-09 境界徽章图（realm_tex）
## 主界面左上角的玩家牌（hud.gd 建，大厅和大世界都有；2026-11-20 用户定的布局）：
##   圆头像：把主角当前境界那身装束的头肩现拍一张（换境界才重拍一次），外面一笔墨圆；
##           圈里那段弧 = 这一级修为攒了多少（石青；卡在瓶颈缺破境丹 / 布阵灵石时变朱砂），右下角小朱印 = 修为等级
##   头像右边一张小纸条：气血条（朱砂，掉血后有一截淡朱慢慢收）、灵力条（靛蓝，空战里不够起手时闪朱砂），数字写在条右边
##   条下面一行：当前境界（行楷）+ 战力
##   最下面一条修为条（2026-12-04 用户：「左上角的个人信息下面，加一个经验条，看着经验成长」）：卡通胶囊条，薄荷青两段色 + 高光 + 刻度，
##     条上写「Lv.x  已攒 / 这一级要」；大世界里杀怪的修为是飘字（xp_pop.gd）飞进身体那一刻才涨（还在飞的那部分先不算），涨的时候前沿发亮、
##     整条闪一下（颜色跟飘字的档，xp_pulse）；跨级先涨满、亮一下「升级！」再从头涨；卡在瓶颈变金色、写「修为已满 · 渡劫突破」。
## 数据：大世界里取 raid_manager.gd 的局内等级 / 法宝被动（raid_hud.gd 进图时把它的 mgr 交给 raid），大厅里取洞府存档。
## 气血显示的是折算后的数（上限随修为等级涨，和 raid_manager.gd 的 to_player 一个口径），血条本身还是 0~100。
## 战力只是给玩家看的一个总分，不参与任何结算：见 power()。
## 2026-12-08 整块换成「晴空漫画」风（scripts/vivid/，规范 _tasks/vivid/STYLE.md）：深色斜切底片（顶边一道粉、右下黄绿角）、
##   头像 = 粗墨圈 + 境界色底 + 黄绿修为弧 + 右下粉色等级签；气血 / 灵力 = vk_bar.gd 斜切分段条（墨描边、白色掉血残影、黄绿前沿）；
##   境界 = 境界色斜签（白字墨边）；战力 = 得意黑大号斜体黄字；最下面修为条也改成斜切分段（涨的时候前沿发亮、升级整条亮黄一下）。
## 样式小样页：_tasks/ui_kit/plate_test.gd。故意不写 class_name：用 preload 引用。
## 2026-11-25 主干解耦：去掉 11-24 搜打撤加的「新经济」模式（英雄名 / 段位 / 灵石），主城和所有图一律显示 境界 + 战力 + 修为弧；
##   头像按主角当前英雄的皮肤拍（换了英雄就重拍，见 _sync_skin）。

const UiStyle := preload("res://scripts/ink_style.gd")      # 2026-11-24 界面重做：换成墨玉样式（接口同 ui_style.gd，见那个文件头）
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const HeroSkin := preload("res://scripts/hero_skin.gd")
const Data := preload("res://scripts/raid_data.gd")
const Items := preload("res://scripts/raid_items.gd")
const CS := preload("res://scripts/combat_stats.gd")      # 战斗数值中枢（2026-11-20 夜）
const Profile := preload("res://scripts/raid_profile.gd")
const AirCaster := preload("res://scripts/air_caster.gd")
const Prog := preload("res://scripts/progression.gd")    # 2026-11-20 数值框架：修为曲线（只 preload raid_data，不成环）
const NumFmt := preload("res://scripts/num_fmt.gd")      # 2026-11-23 气血 / 战力上了万、亿：统一短写
const VK := preload("res://scripts/vivid/vk.gd")
const VKBar := preload("res://scripts/vivid/vk_bar.gd")

const GROUP := "player_plate"
const SIZE := Vector2(432.0, 140.0)   # 2026-12-04：112 → 140，底下加了修为条
const AV_C := Vector2(56.0, 56.0)      # 头像圆心（相对这块牌的左上角）
const AV_R := 50.0
const BAR_X := 122.0
const HP_W := 214.0
const MP_W := 190.0
const RIGHT := 416.0                   # 纸条里右对齐的那条线
const MP_COL := Color(0.36, 0.6, 0.96)
const SHOT := 192                      # 头像拍多大（像素）
const XP_RECT := Rect2(10.0, 113.0, 406.0, 22.0)   # 修为条（相对这块牌）
const XP_A := Color("e8ff7a")                      # 上半段（亮）：黄绿
const XP_B := Color("b5dd1c")                      # 下半段
const XP_STUCK_A := Color(1.0, 0.92, 0.5)
const XP_STUCK_B := Color(0.96, 0.62, 0.14)
const HP_COL := Color("2ee6a8")                    # 自己的气血：亮青绿（掉到三成以下转红）
const MP_COL2 := Color("4fa8ff")

var font: Font
var raid: Node3D = null                # 大世界里：raid_manager.gd（已释放的要用 is_instance_valid 判）

var _idx := -1
var _lv := 1
var _xp_k := 0.0
var _stuck := false
var _lag := 1.0
var _hall_t := 0.0
var _hall := [1, 0.0, 0.0]             # 大厅里隔一会儿才读一次存档：[修为等级, 这一级的进度, 战力]
var _av: Control
var _vp: SubViewport
var _hero: VoxelHero
var _hp: Control                       # vk_bar.gd
var _mp: Control                       # vk_bar.gd
var _slip: Control                     # 深色斜切底片 + 境界签（画）
var _hp_txt: Label
var _mp_txt: Label
var _realm: Label
var _power: Label
var _power_u: Label                    # 战力的单位（万 / 亿 / 万亿）：题字字体里没有「亿」，单位单独一个 Label 用正文字体
var _skin_key := ""                    # 头像现在拍的是哪个皮肤
var _skin_hero := "?"                  # 头像按哪位英雄拍的（player.hero_id；"?" = 还没对过）
## 修为条：显示的等级 / 这一级进度（追着真数走，跨级先涨满再翻）、各种闪
var _xpbar: Control
var _d_lv := -1
var _d_k := 0.0
var _d_need := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _rise := 0.0                       # 前沿发亮（刚涨过）
var _lvup := 9.0                       # 「升级！」亮过之后多久
var _bar_stuck := false
var lvups_shown := 0                   # 自检用：条上翻过几次级
## 2026-12-09 手机大世界「底部状态条」：用户「左上角的那行 ui 不要那么复杂了，放在屏幕底部居中的位置，血量 / 蓝条放在一排，最底部放经验值，
## 觉醒蓄力的条放在血条上面，动态显示」。bottom = true 时头像 / 底片 / 境界签 / 战力都藏起来，气血 + 灵力并成一排、修为条贴在最底下
## （境界写进修为条的字里），整块由 hud.gd 摆到屏幕底部正中；觉醒条是 hud.gd 的 _awk_vb，摆在气血条上面（BOT_AWK）。
## 同日第二版（用户：「血条跟蓝条要拼接在一起，有点设计感，别独立开，大小也不一样，丑死了」）：
##   气血 + 灵力同高、同一个斜率，共用一道斜接缝拼成一整根（灵力从气血的斜边接着往右）。
## 第三版（用户：「蓝条血条连在一起即可，中间不要东西遮挡，背景也不要黑底，跟底部的经验条要有点间距」）：去掉接缝宝石和深色外框，修为条往下让开 12 像素。
const BOT_SIZE := Vector2(600.0, 92.0)
const BOT_BAR_Y := 28.0
const BOT_BAR_H := 28.0
const BOT_SEAM := 368.0                             # 气血条右上角的 x（接缝顶端）
const BOT_HP := Rect2(0.0, BOT_BAR_Y, BOT_SEAM, BOT_BAR_H)
const BOT_MP := Rect2(BOT_SEAM - BOT_BAR_H * 0.21 + 1.5, BOT_BAR_Y, 600.0 - (BOT_SEAM - BOT_BAR_H * 0.21 + 1.5), BOT_BAR_H)      # 斜率同 VK.SKEW：左边斜边和气血右边斜边平行
const BOT_XP := Rect2(0.0, BOT_BAR_Y + BOT_BAR_H + 12.0, 600.0, 18.0)       # 修为（最底下，和上面那根隔 12）
const BOT_AWK := Rect2(4.0, 2.0, 340.0, 16.0)       # 觉醒条的位置（hud.gd 照这个摆，在气血条正上方）
var bottom := false
var _row: Control                      # 战力那一行


## 战力：公式在 combat_stats.gd（2026-11-23 对标 Hammer：(血×10 + 攻×25 + 防×50) × (0.5 + 法宝百分比)，返回 float，炼气 3.75万 → 大乘 70 多亿）
static func power(realm_idx: int, lv: int, fx: Dictionary) -> float:
	return CS.power(realm_idx, lv, fx)


## 短写的数拆成「数字」和「单位」两段（"12.34万" → ["12.34", "万"]；一万以下单位是空的）
static func split_unit(s: String) -> Array:
	var i := s.length()
	while i > 0 and s.unicode_at(i - 1) > 127:
		i -= 1
	return [s.left(i), s.substr(i)]


static func hp_cap(lv: int) -> int:
	return int(round(CS.hp(lv)))


func _ready() -> void:
	add_to_group(GROUP)
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 16
	theme = th
	# 底片：左端压在头像底下
	_slip = Control.new()
	_slip.size = SIZE
	_slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slip.draw.connect(_draw_slip)
	add_child(_slip)
	# 气血 / 灵力：斜切分段条
	_hp = VKBar.new()
	_hp.position = Vector2(BAR_X, 17.0)
	_hp.size = Vector2(HP_W, 24.0)
	_hp.set("col", HP_COL)
	_hp.set("segs", 10)
	_hp.set("edge_w", 3.0)
	_hp.set("track", Color(0.03, 0.04, 0.08, 0.9))
	add_child(_hp)
	_mp = VKBar.new()
	_mp.position = Vector2(BAR_X + 2.0, 47.0)
	_mp.size = Vector2(MP_W, 13.0)
	_mp.set("col", MP_COL2)
	_mp.set("edge_w", 2.5)
	_mp.set("tip", Color(1, 1, 1, 0.9))
	_mp.set("sheen", false)
	_mp.set("track", Color(0.03, 0.04, 0.08, 0.9))
	add_child(_mp)
	_hp_txt = _ink("", 19, Color.WHITE, true)
	_place(_hp_txt, Rect2(BAR_X + HP_W + 4.0, 13.0, RIGHT - BAR_X - HP_W - 2.0, 30.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_mp_txt = _ink("", 14, Color(0.78, 0.86, 1.0), true)
	_place(_mp_txt, Rect2(BAR_X + MP_W + 6.0, 39.0, RIGHT - BAR_X - MP_W - 4.0, 28.0), HORIZONTAL_ALIGNMENT_RIGHT)
	# 境界（压在境界色斜签上）+ 战力
	_realm = _ink("", 24, Color.WHITE, true)
	_place(_realm, Rect2(BAR_X + 8.0, 66.0, 150.0, 34.0), HORIZONTAL_ALIGNMENT_LEFT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 6)
	row.position = Vector2(RIGHT - 190.0, 64.0)
	row.size = Vector2(190.0, 38.0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_row = row
	var pl := _ink("战力", 15, Color(1, 1, 1, 0.72), false)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pl)
	# 2026-11-23：数字用题字字体、单位用正文字体（题字字体没有「亿」，落到补字字体上不好看），两段贴着
	var pv := HBoxContainer.new()
	pv.add_theme_constant_override("separation", 1)
	pv.size_flags_vertical = Control.SIZE_FILL
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pv)
	_power = _ink("", 30, VK.YELLOW, true)
	_power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pv.add_child(_power)
	_power_u = _ink("", 18, VK.YELLOW, false)
	_power_u.size_flags_vertical = Control.SIZE_SHRINK_END
	_power_u.visible = false
	pv.add_child(_power_u)
	# 修为条（2026-12-04）
	_xpbar = Control.new()
	_xpbar.position = XP_RECT.position
	_xpbar.size = XP_RECT.size
	_xpbar.pivot_offset = XP_RECT.size * 0.5
	_xpbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xpbar.draw.connect(_draw_xpbar)
	add_child(_xpbar)
	# 头像（最后加，压在底片上面）
	_build_shot()
	_av = Control.new()
	_av.size = SIZE
	_av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_av.draw.connect(_draw_avatar)
	add_child(_av)


## 深色斜切底片：右边斜、顶边一道粉 + 一小截黄绿；境界那枚斜签也画在这（字是 _realm）
func _draw_slip() -> void:
	var r := Rect2(AV_C.x - 4.0, 6.0, SIZE.x - AV_C.x - 2.0, 98.0)
	var d := r.size.y * 0.16
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x - d, r.end.y), Vector2(r.position.x, r.end.y)])
	VK.fill(_slip, VK.shift(pts, Vector2(4.0, 5.0)), Color(0.0, 0.0, 0.0, 0.28))
	VK.fill_hgrad(_slip, pts, Color(0.05, 0.06, 0.11, 0.9), Color(0.1, 0.12, 0.2, 0.8))
	VK.outline(_slip, pts, Color(1, 1, 1, 0.2), 1.5)
	_slip.draw_line(Vector2(r.position.x + 70.0, r.position.y + 1.0), Vector2(r.end.x - 70.0, r.position.y + 1.0), VK.PINK, 3.0)
	_slip.draw_line(Vector2(r.end.x - 62.0, r.position.y + 1.0), Vector2(r.end.x - 40.0, r.position.y + 1.0), VK.LIME, 3.0)
	# 境界签
	if _realm != null and _realm.text != "":
		var col := VK.realm_col(maxi(_idx, 0))
		var tw := VK.text_w(_realm.get_theme_font("font"), _realm.text, 24) + 30.0
		var tr := Rect2(BAR_X - 4.0, 68.0, tw, 30.0)
		VK.fill(_slip, VK.shift(VK.para(tr), Vector2(3.0, 3.0)), VK.INK)
		VK.fill(_slip, VK.para(tr), col)
		# 2026-12-09 美术的境界徽章：压在签的右端（签右沿往外半枚）
		var art := VKMetaRealm.realm_tex(maxi(_idx, 0))
		if art != null:
			var bs := 44.0
			_slip.draw_texture_rect(art, Rect2(Vector2(tr.end.x - 6.0, tr.get_center().y - bs * 0.5), Vector2(bs, bs)), false)


var _hp_prev := -1.0


## 掉血那一下：条闪白（vk_bar 自己闪）、数字弹一下
func _hit_flash() -> void:
	if _hp == null or not is_inside_tree():
		return
	_hp_txt.pivot_offset = _hp_txt.size * Vector2(1.0, 0.5)
	_hp_txt.scale = Vector2(1.35, 1.35)
	create_tween().tween_property(_hp_txt, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _ink(text: String, fs: int, col: Color, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if title:
		l.add_theme_font_override("font", VK.title())
	l.add_theme_color_override("font_outline_color", VK.INK)
	l.add_theme_constant_override("outline_size", 5 if fs >= 18 else 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 字放进一个定好的框里竖直居中：网页 / 手机上的字体行高和桌面不一样，按框居中就不会跑位
func _place(l: Label, r: Rect2, align: HorizontalAlignment) -> void:
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	add_child(l)


## 头像的小摄影棚：单独一个 3D 世界，里面站一个和主角同款的方块人，正交镜头对着头肩；平时不渲染，换装时拍一张
func _build_shot() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SHOT, SHOT)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.98, 0.95)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(Vector3(0.45, -0.7, 1.0).normalized(), Vector3.UP)   # 从左前上方打到脸上（方块人面朝 -Z）
	sun.light_energy = 0.85
	sun.shadow_enabled = false
	_vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.86
	var eye := Vector3(0.5, 1.72, -2.4)
	var look := Vector3(0.0, 1.58, 0.0)
	if _skin_key == "":
		_skin_key = HeroSkin.player_key()
	var skin_key := _skin_key
	if skin_key != "":
		# 皮肤模型（和主角同一个）：头大、位置低，按它脸的位置取景
		var sp := HeroSkin.profile(skin_key)
		var face: Vector3 = sp["face"]
		var sk := float(sp["scale"])
		cam.size = 0.98 * sk
		look = Vector3(0.0, face.y + 0.06 * sk, 0.0)
		eye = look + Vector3(0.5, 0.14, -2.4)
	cam.transform = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
	_vp.add_child(cam)
	_hero = VoxelHero.new({}, true, false, 0, skin_key)
	_hero.process_mode = Node.PROCESS_MODE_DISABLED     # 只是个定妆的假人：不动、不算披风
	_vp.add_child(_hero)
	if _hero.cloth != null:
		_hero.cloth.visible = false


func _set_look(idx: int) -> void:
	if idx == _idx:
		return
	_idx = idx
	_hero.set_look(idx)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _av != null:
		_av.queue_redraw()


func _draw_avatar() -> void:
	var c := AV_C
	var col := VK.realm_col(clampi(_idx, 0, Realm.count() - 1))
	# 硬投影 + 粗墨圈 + 境界色底（上亮下深）
	_av.draw_circle(c + Vector2(4.0, 5.0), AV_R + 3.0, Color(0, 0, 0, 0.3), true, -1.0, true)
	_av.draw_circle(c, AV_R + 3.0, VK.INK, true, -1.0, true)
	_av.draw_circle(c, AV_R - 2.0, col.lerp(Color.WHITE, 0.45), true, -1.0, true)
	_av.draw_circle(c + Vector2(0.0, AV_R * 0.35), AV_R * 0.78, Color(col, 0.45), true, -1.0, true)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 56:
		var d := Vector2.from_angle(TAU * float(i) / 56.0)
		pts.append(c + d * (AV_R - 2.5))
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	_av.draw_colored_polygon(pts, Color.WHITE, uvs, _vp.get_texture())
	# 修为弧：墨色底槽 + 黄绿（瓶颈时粉）
	_av.draw_arc(c, AV_R + 0.5, 0.0, TAU, 64, VK.INK, 6.0, true)
	if _xp_k > 0.001:
		_av.draw_arc(c, AV_R + 0.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(_xp_k, 0.0, 1.0), 64, VK.PINK if _stuck else VK.LIME, 4.5, true)
	_av.draw_arc(c, AV_R - 3.5, 0.0, TAU, 64, Color(1, 1, 1, 0.9), 2.0, true)
	# 修为等级：右下一枚粉色斜签「Lv12」
	var f := VK.title()
	var txt := str(_lv)
	var w := 30.0 + VK.text_w(f, txt, 21)
	var tr := Rect2(c + Vector2(AV_R * 0.32, AV_R * 0.5), Vector2(w, 26.0))
	VK.fill(_av, VK.shift(VK.para(tr.grow(2.0)), Vector2(2.0, 3.0)), VK.INK)
	VK.fill(_av, VK.para(tr.grow(2.0)), VK.INK)
	VK.fill(_av, VK.para(tr), VK.PINK)
	var x := VK.text(_av, f, "Lv", tr.position.x + 9.0, tr.get_center().y + 1.0, 14, VK.LIME)
	VK.text(_av, f, txt, tr.position.x + 11.0 + x, tr.get_center().y, 21, Color.WHITE)


## 飘字飞进身体那一下（insight_fx.gd 调）：条闪一下、弹一下
## 切「底部状态条」/ 原来的左上角牌子（hud.gd 每帧按场合调，只在变了的时候重排）
func set_bottom(on: bool) -> void:
	if on == bottom or _hp == null:
		return
	bottom = on
	_slip.visible = not on
	_av.visible = not on
	_realm.visible = not on
	_row.visible = not on
	if on:
		size = BOT_SIZE
		_hp.position = BOT_HP.position
		_hp.size = BOT_HP.size
		_mp.position = BOT_MP.position
		_mp.size = BOT_MP.size
		_mp.set("edge_w", 3.0)
		_mp.set("segs", 6)
		_mp.set("sheen", true)
		# 数字压在条上（居中、白字墨边）：一排放不下条外的数字
		_set_box(_hp_txt, Rect2(BOT_HP.position.x, BOT_HP.position.y - 4.0, BOT_HP.size.x, BOT_HP.size.y + 8.0), HORIZONTAL_ALIGNMENT_CENTER)
		_set_box(_mp_txt, Rect2(BOT_MP.position.x, BOT_MP.position.y - 8.0, BOT_MP.size.x, BOT_MP.size.y + 16.0), HORIZONTAL_ALIGNMENT_CENTER)
		_mp_txt.add_theme_font_size_override("font_size", 18)
		_xpbar.position = BOT_XP.position
		_xpbar.size = BOT_XP.size
	else:
		size = SIZE
		_hp.position = Vector2(BAR_X, 17.0)
		_hp.size = Vector2(HP_W, 24.0)
		_mp.position = Vector2(BAR_X + 2.0, 47.0)
		_mp.size = Vector2(MP_W, 13.0)
		_mp.set("edge_w", 2.5)
		_mp.set("segs", 0)
		_mp.set("sheen", false)
		_set_box(_hp_txt, Rect2(BAR_X + HP_W + 4.0, 13.0, RIGHT - BAR_X - HP_W - 2.0, 30.0), HORIZONTAL_ALIGNMENT_RIGHT)
		_set_box(_mp_txt, Rect2(BAR_X + MP_W + 6.0, 39.0, RIGHT - BAR_X - MP_W - 4.0, 28.0), HORIZONTAL_ALIGNMENT_RIGHT)
		_mp_txt.add_theme_font_size_override("font_size", 14)
		_xpbar.position = XP_RECT.position
		_xpbar.size = XP_RECT.size
	_xpbar.pivot_offset = _xpbar.size * 0.5
	_xpbar.queue_redraw()


func _set_box(l: Label, r: Rect2, align: HorizontalAlignment) -> void:
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = align


func xp_pulse(col: Color) -> void:
	_flash = 1.0
	_flash_col = col
	_rise = 1.0
	if _xpbar != null:
		_xpbar.scale = Vector2(1.035, 1.18)


func _draw_xpbar() -> void:
	var w := _xpbar.size.x
	var h := _xpbar.size.y
	var full := Rect2(Vector2.ZERO, Vector2(w, h))
	var k0 := VK.SKEW * 0.9
	var d := h * k0
	# 底：斜切墨描边 + 深色槽
	var outer := VK.para(full.grow(2.5), k0)
	VK.fill(_xpbar, VK.shift(outer, Vector2(3.0, 3.0)), Color(0, 0, 0, 0.3))
	VK.fill(_xpbar, outer, VK.INK)
	var inner := full.grow(-1.0)
	VK.fill(_xpbar, VK.para(inner, k0), Color(0.07, 0.08, 0.14, 0.92))
	var ca := XP_STUCK_A if _bar_stuck else XP_A
	var cb := XP_STUCK_B if _bar_stuck else XP_B
	var k := clampf(_d_k, 0.0, 1.0)
	var fw := (inner.size.x - d) * k + d
	var fill_pts := PackedVector2Array()
	if k > 0.0005:
		var fr := Rect2(inner.position, Vector2(fw, inner.size.y))
		fill_pts = VK.para(fr, k0)
		VK.fill_vgrad(_xpbar, fill_pts, ca, cb)
		# 高光一道
		VK.fill_clip(_xpbar, VK.para(Rect2(fr.position + Vector2(0.0, 2.0), Vector2(fr.size.x, 3.0)), 0.0), fill_pts, Color(1, 1, 1, 0.5))
		# 一道斜光慢慢扫过（只在填充里）
		var sx := fmod(float(Time.get_ticks_msec()) * 0.00018, 1.6) * inner.size.x - 40.0
		var band := PackedVector2Array([Vector2(sx, inner.end.y), Vector2(sx + 10.0, inner.position.y), Vector2(sx + 22.0, inner.position.y), Vector2(sx + 12.0, inner.end.y)])
		VK.fill_clip(_xpbar, band, fill_pts, Color(1, 1, 1, 0.35))
		# 前沿：一道白斜块；刚涨过时外面亮一圈
		var ex := inner.position.x + fw
		var tip := PackedVector2Array([Vector2(ex - 4.0, inner.position.y), Vector2(ex, inner.position.y), Vector2(ex - d, inner.end.y), Vector2(ex - d - 4.0, inner.end.y)])
		VK.fill(_xpbar, tip, Color(1, 1, 1, 0.75 + 0.25 * _rise))
		if _rise > 0.01:
			_xpbar.draw_circle(Vector2(ex - d * 0.5, inner.get_center().y), h * (0.5 + 0.4 * _rise), Color(_flash_col, 0.35 * _rise))
	# 分段刻度（每一成一道）
	for j in range(1, 10):
		var x := inner.position.x + d + (inner.size.x - d) * float(j) / 10.0
		_xpbar.draw_line(Vector2(x, inner.position.y + 1.0), Vector2(x - d, inner.end.y - 1.0), Color(0, 0, 0, 0.35), 2.0)
	# 升级：整条先亮成黄色、再退回去（新的一级从头涨）
	if _lvup < 0.75:
		var la := 1.0 - _lvup / 0.75
		VK.fill_vgrad(_xpbar, VK.para(inner, k0), Color(XP_STUCK_A.lerp(Color.WHITE, 0.4), la), Color(VK.YELLOW, la))
	elif _flash > 0.01 and fill_pts.size() > 0:
		VK.fill(_xpbar, fill_pts, Color(_flash_col.lerp(Color.WHITE, 0.6), 0.55 * _flash))
	# 字：Lv + 数，白字墨描边（得意黑）
	var f := VK.title()
	var txt := ""
	var pre := ("%s期 · " % Realm.LIST[clampi(maxi(_idx, 0), 0, Realm.count() - 1)]["name"]) if bottom else ""
	if _lvup < 0.9:
		txt = "升级！ Lv.%d" % _d_lv
	elif _bar_stuck:
		txt = pre + "Lv.%d　修为已满 · 渡劫突破" % _d_lv
	else:
		txt = pre + "Lv.%d　%s / %s" % [_d_lv, NumFmt.fmt(floorf(k * _d_need)), NumFmt.fmt(_d_need)]
	VK.text(_xpbar, f, txt, w * 0.5, h * 0.5, 16 if bottom else 17, Color.WHITE, 1, 5, VK.INK)


## 修为条每帧：显示的数追着 (lv, k) 走（涨：快追；跨级：先涨满、闪「升级！」、再从 0 起；掉 / 换档：直接对齐）
func _tick_xpbar(lv: int, k: float, need: float, stuck: bool, dt: float) -> void:
	if _xpbar == null:
		return
	k = clampf(k, 0.0, 1.0)
	if _d_lv < 0 or lv < _d_lv or lv > _d_lv + 3:
		_d_lv = lv
		_d_k = k
	elif lv > _d_lv:
		_d_k = minf(_d_k + maxf((1.0 - _d_k) * (1.0 - exp(-10.0 * dt)), 1.6 * dt), 1.0)
		_rise = 1.0
		if _d_k >= 0.995:
			_d_lv += 1
			_d_k = 0.0
			_lvup = 0.0
			_flash = 1.0
			_flash_col = Color(1.0, 0.9, 0.4)
			lvups_shown += 1
	elif k > _d_k:
		_d_k = minf(_d_k + maxf((k - _d_k) * (1.0 - exp(-9.0 * dt)), 0.05 * dt), k)
	else:
		_d_k = k
	_d_need = need if lv == _d_lv else Prog.xp_need(_d_lv)
	_bar_stuck = stuck and lv == _d_lv
	_flash = maxf(_flash - dt * 2.6, 0.0)
	_rise = maxf(_rise - dt * 1.8, 0.0)
	_lvup += dt
	_xpbar.scale = _xpbar.scale.lerp(Vector2.ONE, 1.0 - exp(-14.0 * dt))
	_xpbar.queue_redraw()


## 直接给数（小样页也用这个）。hp_k 气血比例；mp_low：灵力不够起手，条闪朱砂
func set_values(realm_idx: int, hp_k: float, hp_max: int, mp: float, mp_max: float, lv: int, xp_k: float, pw: float,
		stuck := false, mp_low := false) -> void:
	_set_look(realm_idx)
	hp_k = clampf(hp_k, 0.0, 1.0)
	# 2026-11-24 界面重做：掉血的那一下血条闪白、数字弹一下（回血 / 换场不闪）
	if _hp_prev >= 0.0 and hp_k < _hp_prev - 0.004:
		_hit_flash()
	_hp_prev = hp_k
	_hp.call("set_value", hp_k)
	_hp.set("col", VK.RED if hp_k < 0.3 else HP_COL)
	_hp.set("pulse", 1.0 if hp_k < 0.3 and hp_k > 0.0 else 0.0)
	_mp.call("set_value", mp / maxf(mp_max, 1.0), false)
	_mp.set("col", MP_COL2.lerp(VK.PINK, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)) if mp_low else MP_COL2)
	# 2026-11-23：气血上了万以后框里（76 像素）放不下「12.3万/12.3万」→ 只写当前值；一万以下照旧「当前/上限」
	if bottom:
		_hp_txt.text = "%s / %s" % [NumFmt.fmt(ceilf(hp_k * float(hp_max))), NumFmt.fmt(float(hp_max))]      # 底部条够宽：上了万也写全
	elif hp_max >= 10000:
		_hp_txt.text = NumFmt.fmt(ceilf(hp_k * float(hp_max)))
	else:
		_hp_txt.text = "%d/%d" % [int(ceil(hp_k * float(hp_max))), hp_max]
	_hp_txt.add_theme_color_override("font_color", Color("ff8a98") if hp_k < 0.3 else Color.WHITE)
	_mp_txt.text = "%d/%d" % [int(roundf(CS.mp_shown(realm_idx, mp))), int(roundf(CS.mp_shown(realm_idx, mp_max)))]      # 内部按灵力单位，显示按境界的 60 ~ 300
	var rn := "%s期" % Realm.LIST[clampi(realm_idx, 0, Realm.count() - 1)]["name"]
	if rn != _realm.text:
		_realm.text = rn
		_slip.queue_redraw()

	var ps := split_unit(NumFmt.fmt(pw))
	_power.text = str(ps[0])
	_power_u.text = str(ps[1])
	_power_u.visible = str(ps[1]) != ""
	if not _in_refresh:
		_tick_xpbar(lv, xp_k, Prog.xp_need(lv), stuck, get_process_delta_time())      # 小样页直接调 set_values 的情况
	if lv != _lv or absf(xp_k - _xp_k) > 0.002 or stuck != _stuck:
		_lv = lv
		_xp_k = xp_k
		_stuck = stuck
		_av.queue_redraw()


## 头像换皮肤（换了英雄）：拆掉小摄影棚重搭
func _rebuild_shot(key: String) -> void:
	if key == _skin_key:
		return
	_skin_key = key
	if is_instance_valid(_vp):
		_vp.queue_free()
	_build_shot()
	_idx = -1
	# 2026-11-24 F_ui（gap-portrait-blank）：头像圆里画的是旧那个小视口的贴图，换了视口要重画，不然一直画着已释放的那张（空白纸圆）
	if _av != null:
		_av.queue_redraw()


## 头像跟着主角的英雄换皮肤（player.hero_id / hero_def.skin；英雄系统关着 = 主角默认皮肤）。只在 hero_id 变了的时候重拍
func _sync_skin(p: Player) -> void:
	# 2026-12-03 换武器会在两套招式表之间换（同一个模型）：按皮肤认，皮肤没变就不重拍
	var hid := str(p.hero_id)
	var key := HeroSkin.player_key()
	if hid != "":
		key = HeroSkin.hero_key(str(p.hero_def.get("skin", "")))
	if key == _skin_hero:
		return
	_skin_hero = key
	_rebuild_shot(key)


var _in_refresh := false


## 每帧由 hud.gd 调
func refresh(p: Player) -> void:
	_sync_skin(p)
	var idx := p.realm_idx
	var lv := 1
	var xp_k := 0.0
	var pw := 0.0
	var stuck := false
	var xp_abs := -1.0
	var blv := -1                       # 修为条显示用的（扣掉还在飞的飘字）
	var bk := 0.0
	if is_instance_valid(raid):
		lv = int(raid.lv)
		xp_k = float(raid.exp_ratio())
		# 2026-12-04：杀怪的修为当场就记上了，但飘字还没飞进身体的那部分（insight - insight_shown）条上先不算：往回退到「已经飞进来的」那一刻
		var back := maxf(float(raid.insight) - float(raid.insight_shown), 0.0)
		xp_abs = float(raid.xp) - back
		blv = lv
		while xp_abs < 0.0 and blv > 1:
			blv -= 1
			xp_abs += Prog.xp_need(blv)
		bk = clampf(maxf(xp_abs, 0.0) / maxf(Prog.xp_need(blv), 1.0), 0.0, 1.0)
		pw = power(idx, lv, raid.fx)
		# 2026-11-20 数值框架：局内 lv / xp 就是存档里的修为（raid_manager 照抄 Profile.cult）；卡在瓶颈缺破境丹或缺布阵灵石都算卡住
		stuck = int(raid._need_key) >= 0 or int(raid._need_ls) >= 0
	else:
		# 大厅：修为和佩戴的法宝在洞府存档里，半秒读一次就够（换了境界立刻读）
		_hall_t -= get_process_delta_time()
		if _hall_t <= 0.0 or idx != _idx:
			_hall_t = 0.5
			var c := Profile.cult(idx)
			var hl := int(c[0])
			_hall = [hl, clampf(float(c[1]) / maxf(Prog.xp_need(hl), 1.0), 0.0, 1.0), power(idx, hl, Items.fx_total(Profile.gear()))]
		lv = int(_hall[0])
		xp_k = float(_hall[1])
		pw = float(_hall[2])
		stuck = xp_k >= 0.999 and lv % Data.LV_PER_REALM == 0 and idx < Realm.count() - 1
	var mp_low := p.st == Player.St.AIR and p.mp < AirCaster.MP_START
	if blv < 0:
		blv = lv
		bk = xp_k
	_tick_xpbar(blv, bk, Prog.xp_need(blv), stuck and blv == lv, get_process_delta_time())
	_in_refresh = true
	# 头像圈里的弧和右下角的等级跟着条上显示的走（跨级动画时也对得上）；气血上限 / 战力照真等级
	set_values(idx, p.melee.hp_ratio(), hp_cap(lv), p.mp, p.mp_max(), _d_lv if _d_lv > 0 else lv, _d_k, pw, stuck and _d_lv == lv, mp_low)
	_in_refresh = false

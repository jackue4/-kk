extends CanvasLayer
## 伤害飘字（2026-11-30 重做，用户：「优化攻击时的数字表现，可以用富文本，攻击数字加入一些动效，打出高伤害时用大一点的字号，
## 用大招的时候字号跟动效再浮夸一点……数值消失的时候做一个向上漂浮的动画，注意艺术表现形式」）。
##
## 以前是 Label3D（世界里的字，一种字号、一个放大动画）；现在画在屏幕层（CanvasLayer）上，每个数字一个 RichTextLabel：
##   · 富文本：数字和单位（万 / 亿）分两种字号，逐字的入场动效（RichTextEffect「pop」：一个个字往下砸、带一下白闪），
##     高伤 / 大招的数字逐字渐变色，大招再加一道扫过去的高光。
##   · 分四档（tier）：0 普通（小、纸白）/ 1 重击（金，砸下来）/ 2 高伤（朱橙，更大、震一下）/ 3 大招（最大、金→朱渐变、
##     底下刷一笔朱砂、震得更狠、停得更久）；AI 道友 / 别人打的伤害是 -1（小、灰蓝、淡）。
##   · 收尾：先停一拍，再加速往上飘、缩一点、淡出（「数值消失的时候向上漂浮」）。
##   · 击杀那一下：数字右边盖一枚朱砂「斩」印。
## 档位怎么定（tier_for）：重击 / 技能出手后的一小段时间里至少 1 档；比最近的平均伤害高出一截（或一下打掉目标两成五以上血）→ 2 档；
##   觉醒招 / 大罡剑阵 / 觉醒爆发后的一小段时间 → 3 档。调用方也可以直接给 tier。
## 字体用随包的粗宋（思源宋体 Heavy，桌面 / 网页一样），字号只有固定几档（换字号会现画字形），动画全靠缩放。
## 2026-12-08「晴空漫画」全游戏界面换风格（_tasks/vivid/STYLE.md）：
##   · 字换成得意黑（VK.title：斜体粗），一律粗墨描边 + 墨色硬投影（不糊）；
##   · 颜色：普通白 / 重击黄 / 高伤（暴击）粉渐变 + 「!」+ 身后一小圈放射线 / 大招黄 → 粉渐变 + 「!」+ 一大圈放射线 + 底下一道黄绿斜杠（替掉朱砂笔触）；
##     AI 道友 / 别人打的是淡蓝小字；
##   · 击杀印换成粉色斜签里一个白「斩」（硬投影、砸下来）。
##   PopFx 原样留着（break_reel.gd 借它的逐字入场）。
## 2026-12-09 用户（附图：一堆 1165!!! 叠在一起）：「伤害数值 ui 出现的时候，从左往右有个从小变大出现的动效，消失的时候也是一个道理」：
##   · 入场：逐字从左往右、每个字绕自己的中心从很小弹到略大再回到 1（PopFx.grow）；整串不再从大往下砸（只留高伤 / 大招的震动）；
##   · 收尾：照样往上飘，但不再整串淡出——逐字从左往右缩没（PopFx.out，由 _process 按收尾时间喂进去），最后一点淡出兜底。
## 故意不写 class_name：用 preload 引用（Vfx.damage_number 转到这里）。

const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")

## [字号, 单位字号比例, 存活秒, 入场起始缩放, 入场秒, 收尾上飘像素, 震动像素, 震动秒, 倾斜度数, 描边]
const TIERS := [
	[42, 0.66, 0.82, 0.45, 0.10, 62.0, 0.0, 0.0, 0.0, 10],
	[54, 0.64, 0.98, 1.75, 0.12, 72.0, 3.0, 0.10, 5.0, 12],
	[72, 0.62, 1.18, 2.5, 0.13, 86.0, 8.0, 0.18, 7.0, 14],
	[98, 0.60, 1.60, 3.3, 0.16, 104.0, 14.0, 0.26, 9.0, 16],
]
const ALLY := [32, 0.7, 0.70, 0.6, 0.08, 46.0, 0.0, 0.0, 0.0, 8]
const INK := Color("161a26")                         # 墨色描边（= VK.INK）
const PAPER := Color(1.0, 1.0, 1.0)                  # 普通档：白
const GOLD := Color("ffd23c")                        # 重击：黄（= VK.YELLOW）
const CINNABAR := Color("ff3d8e")                    # 高伤 / 大招 / 斩印：亮粉（= VK.PINK）
const MAX_LIVE := 36
const MAX_LIVE_LITE := 24

static var inst: CanvasLayer
static var ult_until := 0.0      # 真实时间（秒）：在这之前打出的伤害算大招
static var skill_until := 0.0    # 真实时间（秒）：在这之前打出的伤害算技能（至少重击档）
static var _avg := 0.0           # 主角最近打出的伤害（滑动平均，定「高伤」用）
static var _font: Font
static var _frame := -1
static var _frame_k := 0
static var _last_ult := -9.0
static var n_spawned := 0        # 自检用
static var tier_count := [0, 0, 0, 0, 0]   # 自检用：-1..3 各出过几个（下标 +1）
## 2026-12-01 法诀元素：挨打的字按目标身上的状态上色（毒绿 / 灼赤 / 感电紫 / 寒冰蓝），持续伤害自己跳的字压到最小一档。
## push_tint / pop_tint：接下来这一下（同步打出来的字）用这个颜色；tint_at：按字飘在哪找那个人身上的状态（fj_elem.gd 填）
static var tint_fill := Color(0, 0, 0, 0)
static var tint_ol := Color(0, 0, 0, 0)
static var tier_force := -9
static var tint_at := Callable()
static var tinted_n := 0         # 自检用：上过色的字一共几个


static func push_tint(fill: Color, ol: Color, tier := -9) -> void:
	tint_fill = fill
	tint_ol = ol
	tier_force = tier


static func pop_tint() -> void:
	tint_fill = Color(0, 0, 0, 0)
	tint_ol = Color(0, 0, 0, 0)
	tier_force = -9

var _live: Array = []
var _pool: Array = []
var _last_us := 0


static func now() -> float:
	return float(Time.get_ticks_msec()) * 0.001


## 技能出手：hold 秒内的伤害至少按重击档
static func mark_skill(hold := 1.4) -> void:
	skill_until = maxf(skill_until, now() + hold)


## 大招出手（觉醒招 / 觉醒爆发 / 大罡剑阵）：hold 秒内的伤害按大招档
static func mark_ult(hold := 2.4) -> void:
	ult_until = maxf(ult_until, now() + hold)


static func font() -> Font:
	if _font == null:
		_font = VK.title()      # 得意黑（缺字落到正文粗黑体）
		if _font == null:
			_font = Vfx.font
	return _font


## 定档。o：heavy / src（"me" 主角 / "ally" 道友或别人）/ kill / frac（这一下占目标血量的比例）/ ult / tier（直接指定）
static func tier_for(value: float, o: Dictionary) -> int:
	if tier_force > -9:
		return tier_force
	if o.has("tier"):
		return clampi(int(o["tier"]), -1, 3)
	if str(o.get("src", "")) == "ally":
		return -1
	var t := 1 if bool(o.get("heavy", false)) else 0
	var tn := now()
	if tn < skill_until:
		t = maxi(t, 1)
	if _avg > 0.0 and value >= _avg * 2.3:
		t = maxi(t, 2)
	if float(o.get("frac", 0.0)) >= 0.25:
		t = maxi(t, 2)
	if bool(o.get("ult", false)) or tn < ult_until:
		t = 3
	# 平均只记普通档 / 重击档（大招一下几十倍，算进去以后普通的高伤就再也出不来了）
	if t <= 1 and value > 0.0:
		_avg = value if _avg <= 0.0 else lerpf(_avg, value, 0.12)
	return t


static func spawn(pos: Vector3, value: float, o := {}) -> void:
	var t := tier_for(value, o)
	# 一招打中一群：同一帧里第一个照原档，第二个起大招降成高伤（朱砂笔触只留一笔），第四个起最多重击档——
	# 不然八只怪同时挨大招，满屏都是红笔触，反而看不出哪下狠
	var f := Engine.get_process_frames()
	if f != _frame:
		_frame = f
		_frame_k = 0
	else:
		_frame_k += 1
	if _frame_k >= 1 and t == 3:
		t = 2
	if _frame_k >= 3 and t >= 2:
		t = 1
	if _frame_k >= 2 and bool(o.get("kill", false)):
		o["kill"] = false      # 一下打死一群：只前两只盖「斩」印
	if t == 3:
		if now() - _last_ult < 0.15:
			t = 2
		else:
			_last_ult = now()
	_spawn(pos, NumFmt.fmt(maxf(value, 1.0)), t, o)


## 直接飘一串字（预热用：把会用到的字形在各档字号下都画一遍）
static func spawn_text(pos: Vector3, text: String, tier: int, o := {}) -> void:
	_spawn(pos, text, tier, o)


static func _spawn(pos: Vector3, text: String, tier: int, o: Dictionary) -> void:
	if Vfx.mute >= 2 or Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	if inst == null or not is_instance_valid(inst):
		inst = (load("res://scripts/dmg_pop.gd") as GDScript).new()
		inst.name = "DmgPop"
		inst.layer = 3
		Vfx.root.get_tree().root.add_child.call_deferred(inst)
	inst.call("_add", pos, text, tier, o)
	n_spawned += 1
	tier_count[clampi(tier + 1, 0, 4)] += 1


# ---------- 单个飘字 ----------

## 逐字入场：每个字晚 delay 秒、从上面 drop 像素砸下来、刚到时带一下白；grad 渐变色（ca → cb）；shine 一道扫过的高光
class PopFx extends RichTextEffect:
	var bbcode := "pop"
	var delay := 0.0
	var drop := 0.0
	var dur := 0.12
	var grad := false
	var ca := Color.WHITE
	var cb := Color.WHITE
	var n := 1
	var shine := false
	## 2026-12-09 逐字缩放（伤害飘字开）：grow 入场从 g0 弹到 g_peak 再回 1；out ≥ 0 时开始逐字缩没（out = 收尾开始后的秒数）
	var grow := false
	var g0 := 0.15
	var g_peak := 1.3
	var g_dur := 0.16
	var out := -1.0
	var out_delay := 0.03
	var out_dur := 0.12
	var n_main := 1        # 前几个字是大字号（数字），后面的是单位 / 「!」小字号
	var fs_main := 40
	var fs_unit := 26

	func _process_custom_fx(fx: CharFXTransform) -> bool:
		var i := float(fx.relative_index)
		var lt := fx.elapsed_time - i * delay
		if lt < 0.0:
			fx.visible = false
			return true
		if grow:
			_grow(fx, i, lt)
			return true
		var e := clampf(lt / dur, 0.0, 1.0)
		var k := 1.0 - pow(1.0 - e, 3.0)
		# 砸到位后往下压一点再弹回（3 个像素级别的小回弹，一个个字像盖章）
		var settle := sin(clampf((lt - dur) / 0.1, 0.0, 1.0) * PI) * drop * 0.08
		fx.offset = Vector2(0.0, -drop * (1.0 - k) + settle)
		var base := fx.color
		if grad:
			base = ca.lerp(cb, clampf(i / maxf(float(n - 1), 1.0), 0.0, 1.0))
		if shine:
			var s := fx.elapsed_time * 10.0 - i - 3.0
			base = base.lerp(Color.WHITE, exp(-s * s * 0.5) * 0.75)
		var a := fx.color.a
		fx.color = Color(base.lerp(Color.WHITE, (1.0 - k) * 0.85), a)
		return true

	## 逐字：绕字自己的中心缩放（字的原点在基线左端，中心 = 半个字宽、往上约三分之一个字号）
	func _grow(fx: CharFXTransform, i: float, lt: float) -> void:
		var e := clampf(lt / g_dur, 0.0, 1.0)
		var sc := 1.0
		if e < 0.6:
			var u := e / 0.6
			sc = lerpf(g0, g_peak, 1.0 - pow(1.0 - u, 3.0))
		else:
			var u2 := (e - 0.6) / 0.4
			sc = lerpf(g_peak, 1.0, u2 * u2 * (3.0 - 2.0 * u2))
		if out >= 0.0:
			var oe := clampf((out - i * out_delay) / out_dur, 0.0, 1.0)
			if oe > 0.0:
				# 先微微鼓一下再缩没（像被吸走）
				sc *= 1.0 + 0.18 * sin(minf(oe / 0.35, 1.0) * PI) if oe < 0.35 else 1.0 - pow((oe - 0.35) / 0.65, 2.0)
			if oe >= 1.0:
				fx.visible = false
				return
		var fsz := fs_main if int(i) < n_main else fs_unit
		var adv := TextServerManager.get_primary_interface().font_get_glyph_advance(fx.font, fsz, fx.glyph_index).x
		var c := Vector2(adv * 0.5, -float(fsz) * 0.36)
		# fx.transform 本身带着这个字的位置（原点 = 字的基线左端），在它上面再叠一层绕字中心的缩放
		fx.transform = fx.transform * Transform2D(0.0, Vector2(sc, sc), 0.0, c - c * sc)
		var base := fx.color
		if grad:
			base = ca.lerp(cb, clampf(i / maxf(float(n - 1), 1.0), 0.0, 1.0))
		if shine:
			var s := fx.elapsed_time * 10.0 - i - 3.0
			base = base.lerp(Color.WHITE, exp(-s * s * 0.5) * 0.75)
		# 刚弹出来时带一下白（越早越白）
		fx.color = Color(base.lerp(Color.WHITE, (1.0 - clampf(e / 0.6, 0.0, 1.0)) * 0.7), fx.color.a)


## 大招数字底下的一道斜杠（2026-12-08 起：黄绿实心斜条 + 墨边 + 墨色硬投影，替掉原来的朱砂笔触）；reveal 0 → 1 是从左往右刷出来
## 类名沿用 Swash（字典里的键也还叫 swash）
class Swash extends Node2D:
	var w := 200.0
	var h := 60.0
	var reveal := 0.0
	var col := VK.LIME

	func setup(width: float, height: float) -> void:
		w = width
		h = height
		reveal = 0.0
		queue_redraw()

	func _draw() -> void:
		if reveal <= 0.0:
			return
		var e := 1.0 - pow(1.0 - reveal, 3.0)
		var r := Rect2(Vector2(-w * 0.5, -h * 0.5), Vector2(w * e, h))
		var pts := VK.para(r, 0.45)
		VK.fill(self, VK.shift(pts, Vector2(h * 0.12, h * 0.16)), Color(VK.INK, 0.9 * col.a))
		VK.fill(self, pts, col)
		# 上沿一道白（漫画的高光边）
		VK.fill_clip(self, VK.para(Rect2(Vector2(-w, -h * 0.5), Vector2(w * 3.0, h * 0.18)), 0.0), pts, Color(1, 1, 1, 0.55 * col.a))
		VK.outline(self, pts, Color(VK.INK, col.a), maxf(h * 0.07, 2.0))


## 高伤 / 大招身后的一圈漫画放射线（u 0 → 1 往外扩、变细、淡掉）
class Burst extends Node2D:
	var col := VK.YELLOW
	var col2 := Color(0, 0, 0, 0)
	var r0 := 20.0
	var r1 := 120.0
	var n := 12
	var u := 0.0
	var seed_ := 0

	func _draw() -> void:
		if u <= 0.0 or u >= 1.0:
			return
		HK.rays(self, Vector2.ZERO, col, r0, r1, n, u, seed_)
		if col2.a > 0.0:
			HK.rays(self, Vector2.ZERO, col2, r0 * 0.8, r1 * 0.7, maxi(n / 2, 5), clampf(u * 1.15, 0.0, 1.0), seed_ + 5)


## 击杀印（2026-12-08 起）：粉色斜签里一个白「斩」，墨色硬投影 + 墨边
class Seal extends Node2D:
	var sz := 30.0
	var f: Font

	func _draw() -> void:
		var r := Rect2(Vector2(-sz * 0.62, -sz * 0.5), Vector2(sz * 1.24, sz))
		var pts := VK.para(r, 0.24)
		VK.fill(self, VK.shift(pts, Vector2(sz * 0.1, sz * 0.13)), VK.INK)
		VK.fill(self, pts, CINNABAR)
		VK.outline(self, pts, VK.INK, maxf(sz * 0.07, 1.5))
		if f != null:
			VK.text(self, f, "斩", 0.0, 0.0, int(sz * 0.74), Color.WHITE, 1, maxi(int(sz * 0.12), 2), VK.INK)


func _new_node() -> Dictionary:
	var holder := Node2D.new()
	var bu := Burst.new()
	holder.add_child(bu)
	var sw := Swash.new()
	holder.add_child(sw)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.clip_contents = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", font())
	var fx := PopFx.new()
	r.install_effect(fx)
	holder.add_child(r)
	var seal := Seal.new()
	seal.f = font()
	holder.add_child(seal)
	add_child(holder)
	return {"holder": holder, "rtl": r, "fx": fx, "swash": sw, "seal": seal, "burst": bu}


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


func _add(pos: Vector3, text: String, tier: int, o: Dictionary) -> void:
	var cap := MAX_LIVE_LITE if Vfx.lite else MAX_LIVE
	while _live.size() >= cap:
		_recycle(0)
	var n: Dictionary = _pool.pop_back() if not _pool.is_empty() else _new_node()
	var P: Array = ALLY if tier < 0 else TIERS[tier]
	var fs: int = P[0]
	var us := int(round(float(fs) * float(P[1])))
	var r: RichTextLabel = n["rtl"]
	var fx: PopFx = n["fx"]
	# 颜色
	var fill := PAPER
	var ol := INK
	var custom: Color = o.get("color", Color.WHITE)
	match tier:
		-1:
			fill = Color(0.80, 0.87, 1.0)       # 别人打的：淡蓝
		0:
			if not custom.is_equal_approx(Color.WHITE) and not custom.is_equal_approx(Color(1.0, 0.85, 0.5)):
				fill = Color.WHITE.lerp(custom, 0.5)
		1:
			fill = GOLD
		2:
			fill = Color(1.0, 0.62, 0.78)
		3:
			fill = GOLD
	r.add_theme_font_size_override("normal_font_size", fs)
	r.add_theme_constant_override("outline_size", int(P[9]))
	r.add_theme_color_override("font_outline_color", ol)
	r.add_theme_color_override("default_color", fill)
	# 墨色硬投影：往右下错开、不糊（档越高错得越开）
	var so := [2, 3, 4, 5, 6][clampi(tier + 1, 0, 4)] as int
	r.add_theme_color_override("font_shadow_color", Color(INK, 0.92))
	r.add_theme_constant_override("shadow_offset_x", so)
	r.add_theme_constant_override("shadow_offset_y", so + 1)
	r.add_theme_constant_override("shadow_outline_size", int(P[9]))
	# 拆成数字和单位（1.234万 → 「1.234」大字 +「万」小字）
	var main := text
	var unit := ""
	while main.length() > 1 and "万亿".contains(main.right(1)):
		unit = main.right(1) + unit
		main = main.left(main.length() - 1)
	# 高伤 / 大招：后面跟一个「!」（和单位一样小一号）
	var bang := "!" if tier >= 2 else ""
	var f := font()
	var tw := f.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + (f.get_string_size(unit + bang, HORIZONTAL_ALIGNMENT_LEFT, -1, us).x if unit + bang != "" else 0.0)
	fx.n = main.length() + unit.length() + bang.length()
	# 逐字从左往右弹出来（2026-12-09）：字越多每个字间隔越短，整串入场不超过 ~0.26 秒
	fx.grow = true
	fx.delay = minf([0.028, 0.032, 0.038, 0.045][maxi(tier, 0)], 0.2 / maxf(float(fx.n - 1), 1.0))
	fx.g_dur = [0.15, 0.16, 0.18, 0.2][maxi(tier, 0)]
	fx.g0 = 0.12
	fx.g_peak = [1.22, 1.28, 1.35, 1.42][maxi(tier, 0)]
	fx.out = -1.0
	fx.out_dur = 0.13
	fx.n_main = main.length()
	fx.fs_main = fs
	fx.fs_unit = us
	var ex_len := float(P[2]) * 0.42
	fx.out_delay = minf(0.04, maxf(ex_len - fx.out_dur - 0.04, 0.05) / maxf(float(fx.n - 1), 1.0))
	fx.drop = 0.0
	fx.dur = 0.1
	fx.grad = tier >= 2
	fx.ca = Color(1.0, 0.74, 0.87) if tier == 2 else GOLD          # 高伤：浅粉 → 粉；大招：黄 → 粉
	fx.cb = CINNABAR
	fx.shine = tier == 3
	# 元素上色（别人打的灰字不上）
	var tf := tint_fill
	var tol := tint_ol
	if tf.a <= 0.0 and tint_at.is_valid() and tier >= 0:
		var res: Variant = tint_at.call(pos)
		if res is Array and (res as Array).size() == 2:
			tf = (res as Array)[0]
			tol = (res as Array)[1]
	if tf.a > 0.0 and tier >= 0:
		tinted_n += 1
		r.add_theme_color_override("default_color", tf)
		r.add_theme_color_override("font_outline_color", tol)
		fx.ca = tf.lightened(0.4)
		fx.cb = tf.darkened(0.12)
	var bb := "[center][pop]" + main
	if unit + bang != "":
		bb += "[font_size=%d]%s[/font_size]" % [us, unit + bang]
	bb += "[/pop][/center]"
	r.text = bb
	var bw := tw + float(P[9]) * 2.0 + 40.0
	var bh := float(fs) * 1.6
	r.size = Vector2(bw, bh)
	r.position = Vector2(-bw * 0.5, -bh * 0.5)
	# 黄绿斜杠（只有大招档）：压在数字下半截后面
	var sw: Swash = n["swash"]
	sw.visible = tier == 3
	if tier == 3:
		sw.setup(tw * 1.15 + float(fs) * 0.5, float(fs) * 0.42)
		sw.position = Vector2(-float(fs) * 0.04, float(fs) * 0.06)
		sw.rotation = deg_to_rad(-6.0)
	# 放射线（高伤小一圈、大招一大圈）：在字的中心后面
	var bu: Burst = n["burst"]
	bu.visible = tier >= 2
	if tier >= 2:
		bu.position = Vector2(0.0, -float(fs) * 0.12)
		bu.u = 0.0
		bu.seed_ = randi()
		bu.col = GOLD if tier == 3 else Color(CINNABAR, 0.9)
		bu.col2 = Color(1, 1, 1, 0.85) if tier == 3 else Color(0, 0, 0, 0)
		bu.r0 = float(fs) * 0.45
		bu.r1 = float(fs) * (2.6 if tier == 3 else 1.6)
		bu.n = 18 if tier == 3 else 11
	# 击杀印
	var seal: Seal = n["seal"]
	var kill := bool(o.get("kill", false)) and tier >= 0
	seal.visible = false
	if kill:
		seal.sz = maxf(float(fs) * 0.62, 24.0)
		seal.position = Vector2(tw * 0.5 + seal.sz * 0.72, -float(fs) * 0.12)
		seal.queue_redraw()
	# 同一个目标连着出的字：新的出在原位，把还没飘走的老字往上顶一格（像一摞往上长），不叠成一坨
	var key: int = int(o.get("key", 0))
	var stack := 0
	if key != 0:
		for e: Dictionary in _live:
			if int(e["key"]) == key and float(e["t"]) < float((e["P"] as Array)[2]) * 0.58:
				var eo: Vector2 = e["off_t"]
				e["off_t"] = Vector2(eo.x, eo.y - float(fs) * 0.78)
				stack += 1
	var jx := randf_range(-0.3, 0.3) * float(fs) + (float(stack % 2) * 2.0 - 1.0) * float(fs) * 0.25 * float(mini(stack, 1))
	var jy := 0.0
	var rot := deg_to_rad(float(P[8])) * (1.0 if randf() < 0.5 else -1.0)
	if tier == 3:
		rot = deg_to_rad(-float(P[8]))
	var holder: Node2D = n["holder"]
	holder.visible = false
	holder.modulate = Color.WHITE
	n["pos"] = pos
	n["t"] = 0.0
	n["tier"] = tier
	n["P"] = P
	n["key"] = key
	n["off"] = Vector2(jx, jy)
	n["off_t"] = Vector2(jx, jy)      # 被后来的字顶上去时，off 往这里滑（不跳）
	n["rot"] = rot
	n["kill"] = kill
	n["shk"] = Vector2.ZERO
	_live.append(n)


func _recycle(i: int) -> void:
	var n: Dictionary = _live[i]
	_live.remove_at(i)
	(n["holder"] as Node2D).visible = false
	(n["rtl"] as RichTextLabel).text = ""
	_pool.append(n)


static func _ease_in(x: float) -> float:
	return x * x


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.1) if _last_us > 0 else 0.0
	_last_us = us
	var cam := get_viewport().get_camera_3d()
	var i := _live.size() - 1
	while i >= 0:
		var n: Dictionary = _live[i]
		var t: float = float(n["t"]) + dt
		n["t"] = t
		var P: Array = n["P"]
		var life: float = P[2]
		if t >= life or cam == null:
			_recycle(i)
			i -= 1
			continue
		var holder: Node2D = n["holder"]
		var pos: Vector3 = n["pos"]
		if cam.is_position_behind(pos):
			holder.visible = false
			i -= 1
			continue
		var tier: int = n["tier"]
		var sp := cam.unproject_position(pos)
		var dist := cam.global_position.distance_to(pos)
		var dk := clampf(pow(11.0 / maxf(dist, 0.1), 0.55), 0.85 if tier == 3 else 0.6, 1.0)
		# 入场：大于 1 的从大往下砸（砸过头一点再回到 1），小于 1 的从小弹出来
		# 2026-12-09：整串不再缩放入场（逐字从小弹大在 PopFx.grow 里做）
		var pt: float = P[4]
		var s := 1.0
		# 收尾：后四成时间加速往上飘、缩一点、淡出；前面只是慢慢往上挪一点
		var ex0 := life * 0.58
		var et := clampf((t - ex0) / (life - ex0), 0.0, 1.0)
		var rise: float = P[5]
		var y := -18.0 * minf(t / ex0, 1.0) - rise * _ease_in(et)
		# 逐字缩没在 PopFx 里（out = 收尾开始后的秒数）；整串只在最后两成兜底淡一下
		(n["fx"] as PopFx).out = (t - ex0) if t >= ex0 else -1.0
		var a := 1.0 - clampf((et - 0.8) / 0.2, 0.0, 1.0)
		if tier == 3:
			# 大招：飘走时字往上拉长一点（像被一股气托走）
			holder.scale = Vector2(s * (1.0 - 0.1 * et), s * (1.0 + 0.25 * et)) * dk
		else:
			holder.scale = Vector2.ONE * s * dk
		# 震动（高伤 / 大招刚砸下来那一下）
		var shake := Vector2.ZERO
		var sk: float = P[6]
		var st: float = P[7]
		if sk > 0.0 and t < st:
			var amp := sk * (1.0 - t / st)
			shake = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
		n["off"] = (n["off"] as Vector2).lerp(n["off_t"] as Vector2, 1.0 - exp(-24.0 * dt))
		var rot: float = n["rot"]
		holder.rotation = lerpf(rot, rot * 0.35, clampf(t / maxf(pt * 2.0, 0.01), 0.0, 1.0))
		holder.position = sp + (n["off"] as Vector2) * dk + Vector2(0.0, y * dk) + shake
		holder.modulate.a = a
		holder.visible = true
		if tier == 3:
			var sw: Swash = n["swash"]
			var rv := clampf((t - 0.02) / 0.13, 0.0, 1.0)
			if rv != sw.reveal:
				sw.reveal = rv
				sw.queue_redraw()
			sw.modulate.a = 1.0 - clampf(et * 2.6, 0.0, 1.0)      # 跟着字一起收：字缩到一半斜杠就没了
		if tier >= 2:
			var bu: Burst = n["burst"]
			var bd := 0.5 if tier == 3 else 0.36
			var bv := clampf((t - 0.03) / bd, 0.0, 1.0)
			if bv != bu.u:
				bu.u = bv
				bu.queue_redraw()
		if n["kill"]:
			var seal: Seal = n["seal"]
			var kt := t - 0.12
			seal.visible = kt > 0.0
			if kt > 0.0:
				var ke := clampf(kt / 0.1, 0.0, 1.0)
				seal.scale = Vector2.ONE * lerpf(1.9, 1.0, 1.0 - pow(1.0 - ke, 3.0))
				seal.rotation = deg_to_rad(lerpf(-24.0, -8.0, ke))
		i -= 1

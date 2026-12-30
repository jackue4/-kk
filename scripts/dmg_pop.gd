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
##   PopFx 原样留着（原来 break_reel.gd 借它的逐字入场；2026-12-10 定阶转轮随渡劫一起删了）。
## 2026-12-09 用户（附图：一堆 1165!!! 叠在一起）：「伤害数值 ui 出现的时候，从左往右有个从小变大出现的动效，消失的时候也是一个道理」：
##   · 入场：逐字从左往右、每个字绕自己的中心从很小弹到略大再回到 1（PopFx.grow）；整串不再从大往下砸（只留高伤 / 大招的震动）；
##   · 收尾：照样往上飘，但不再整串淡出——逐字从左往右缩没（PopFx.out，由 _process 按收尾时间喂进去），最后一点淡出兜底。
## 2026-12-14 用户：「战斗时的数值单位不要亿，改为大数字，将所有数字展示出来，看的更爽」：数字一位位写全（NumFmt.full），不再带万 / 亿；
##   拆单位那段留着（spawn_text 直接给带单位的字时还用得上）。
## 2026-12-14 暴击有自己的样子了（用户：「现在可能会打出暴击，但是没有特殊的标记，优化一下这块逻辑」）。以前暴击只是升到高伤档（和没暴击的高伤一个样：粉渐变 +「!」），
##   另外在头上单飘一行小字「暴击」（和数字不是一体、常被别的字盖掉）；打空战里的敌人（air_foe）暴击了连这些都没有。现在：
##   · 调用方只管在 o 里给 crit = true（raid_mob / air_foe 从 Gear.crit_flag 取），档位、样子都在这里定；
##   · 暴击至少按高伤档的字号，颜色是它专有的黄 → 橙红渐变（高伤 = 粉，大招 = 黄 → 粉 + 黄绿斜杠，三样分得开），身后一圈橙色放射线；
##   · 数字左上角贴一枚红色斜签「暴击」（跟着这串数字一起砸下来、一起飘走；一招打一群时档位会被压，但签一直在）。
## 故意不写 class_name：用 preload 引用（Vfx.damage_number 转到这里）。

const SfxLib := preload("res://scripts/sfx.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")
const VK := preload("res://scripts/vivid/vk.gd")

## [字号, 单位字号比例, 存活秒, 入场起始缩放, 入场秒, 收尾上飘像素, 震动像素, 震动秒, 倾斜度数, 描边]
const TIERS := [
	[42, 0.66, 0.82, 0.45, 0.10, 62.0, 0.0, 0.0, 0.0, 10],
	[54, 0.64, 0.98, 1.75, 0.12, 72.0, 3.0, 0.10, 5.0, 12],
	[72, 0.62, 1.18, 2.5, 0.13, 86.0, 8.0, 0.18, 7.0, 14],
	[98, 0.60, 1.60, 3.3, 0.16, 104.0, 14.0, 0.26, 9.0, 16],
]
const ALLY := [32, 0.7, 0.70, 0.6, 0.08, 46.0, 0.0, 0.0, 0.0, 8]
## 2026-12-15 负责人：「游戏的伤害飘字有点太大了，影响战斗体验了，控制一下伤害飘字的大小，不要遮挡太多视线」。
## 整串（字 + 放射线 + 斜杠 + 暴击签 + 斩印）统一再乘一个系数，越大的档压得越狠：按 900 高的画布，原来 42 / 54 / 72 / 98，
## 现在约 30 / 37 / 45 / 55（大招是普通的 1.8 倍，原来 2.3 倍）；别人打的 32 → 约 22。字号本身不动（换字号要现画字形），只动缩放。
## 要整体再调：改这一行就行。
const SIZE_K := [0.72, 0.68, 0.62, 0.56]
const ALLY_K := 0.7
const INK := Color("161a26")                         # 墨色描边（= VK.INK）
const PAPER := Color(1.0, 1.0, 1.0)                  # 普通档：白
const GOLD := Color("ffd23c")                        # 重击：黄（= VK.YELLOW）
const CINNABAR := Color("ff3d8e")                    # 高伤 / 大招 / 斩印：亮粉（= VK.PINK）
const CRIT_A := Color("ffe24a")                      # 暴击：亮黄 → 橙红（专用，别的档不用这组）
const CRIT_B := Color("ff5a1f")
const CRIT_TAG := Color("ff3a4f")                    # 「暴击」签：红（= VK.RED）
const MAX_LIVE := 36
const MAX_LIVE_LITE := 24
## 2026-12-14 负责人：「让伤害数字散开铺满屏，但是不要太遮挡视野，小范围散开」。
## 屏幕上同一小块地方 SCATTER_WIN 秒里已经有 SCATTER_MIN 个字还挂着（剑海、连发剑气这种一秒几十下的，或者几个目标在镜头里叠在一起）→
## 后面的字不再一摞往上顶，改成在落点周围一小圈里照葵花籽的排法一个个错开落位（SCATTER_SLOTS 个位置轮着用，
## 每个字试 SCATTER_TRIES 个位置、挑离旁边的字最远的那个；大字按字号把圈放大）；越密字越小一点、别把人挡住。
## 按屏幕上挨不挨着算，不按是不是同一个目标：从侧面看过去三个目标叠成一处的时候，三家的字也得互相让开。
const SCATTER_WIN := 0.5
const SCATTER_MIN := 2
const SCATTER_SLOTS := 13
const SCATTER_RX := 105.0        # 720 高的屏上往左右最多散多远（像素；跟着屏高和远近缩）。12-15 字收小了，圈跟着从 150 / 84 收到 105 / 60
const SCATTER_RY := 60.0
const SCATTER_K_MIN := 0.62      # 最密的时候字缩到几成
const SCATTER_NEAR := 120.0      # 720 高的屏上离多近算「挨着」（像素，另加两个字各半个宽）
const SCATTER_TRIES := 5

static var inst: CanvasLayer
static var ult_until := 0.0      # 真实时间（秒）：在这之前打出的伤害算大招
static var skill_until := 0.0    # 真实时间（秒）：在这之前打出的伤害算技能（至少重击档）
static var _avg := 0.0           # 主角最近打出的伤害（滑动平均，定「高伤」用）
static var _font: Font
static var _frame := -1
static var _frame_k := 0
static var _last_ult := -9.0
static var n_spawned := 0        # 自检用
static var n_crit := 0           # 自检用：带「暴击」签的出过几个
static var tier_count := [0, 0, 0, 0, 0]   # 自检用：-1..3 各出过几个（下标 +1）
## 2026-12-01 法诀元素：挨打的字按目标身上的状态上色（毒绿 / 灼赤 / 感电紫 / 寒冰蓝），持续伤害自己跳的字压到最小一档。
## push_tint / pop_tint：接下来这一下（同步打出来的字）用这个颜色；tint_at：按字飘在哪找那个人身上的状态（fj_elem.gd 填）
static var tint_fill := Color(0, 0, 0, 0)
static var tint_ol := Color(0, 0, 0, 0)
static var tier_force := -9
static var tint_at := Callable()
static var tinted_n := 0         # 自检用：上过色的字一共几个
static var n_scatter := 0        # 自检用：按「散开」落位的字一共几个


static func push_tint(fill: Color, ol: Color, tier := -9) -> void:
	tint_fill = fill
	tint_ol = ol
	tier_force = tier


static func pop_tint() -> void:
	tint_fill = Color(0, 0, 0, 0)
	tint_ol = Color(0, 0, 0, 0)
	tier_force = -9

var _live: Array = []
var _scat_i := 0                 # 散开落位已经排到第几个位置（屏上没字了归零）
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
		_font = VK.smiley()      # 得意黑（缺字落到正文粗黑体）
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
	if bool(o.get("crit", false)):
		t = maxi(t, 2)      # 暴击：字号至少和高伤一样大（样子另算，见 _add）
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
	if t < 0:
		o["crit"] = false      # 别人打的小灰字不标暴击
	if t == 3:
		if now() - _last_ult < 0.15:
			t = 2
		else:
			_last_ult = now()
	# 2026-12-14 用户：「战斗时的数值单位不要亿，改为大数字，将所有数字展示出来，看的更爽」——不再缩成「1.234亿」，一位位写全
	_spawn(pos, NumFmt.full(maxf(value, 1.0)), t, o)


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
	## PF-07e（R-19）：el = 最近一次重画时的特效时间（这个函数只在重画时被调）；still_at = 特效时间到这儿以后逐字动效停在终态
	## （_add 按字数 / 档位算；INF = 一直在动，break_reel 借用时就是这样）。飘字层据此在静止段关掉标签的逐帧重画
	var el := 0.0
	var still_at := INF
	# 描边、阴影和正文会反复回调同一字。只借当前标签这轮的字形信息，不保留字体资源。
	# 位置相同仍要核实后备字体、实际字形和主字或单位字号。长串超出上限部分仍按原路径测量。
	const ADV_LIMIT := 32
	static var _direct := OS.get_cmdline_user_args().has("--pf167-glyph-baseline") or OS.get_cmdline_user_args().has("--pf167-baseline")
	var _adv_face: Array[RID] = []
	var _adv_key := PackedInt64Array()
	var _adv_width := PackedFloat32Array()

	func _measure(face: RID, fs: int, glyph: int) -> float:
		return TextServerManager.get_primary_interface().font_get_glyph_advance(face, fs, glyph).x

	func _advance(at: int, face: RID, fs: int, glyph: int) -> float:
		if _direct or at < 0 or at >= ADV_LIMIT or not face.is_valid():
			return _measure(face, fs, glyph)
		var key := (fs << 32) | (glyph & 0xffffffff)
		if at >= _adv_face.size():
			var cap := mini(ADV_LIMIT, maxi(at + 1, n))
			_adv_face.resize(cap)
			_adv_key.resize(cap)
			_adv_width.resize(cap)
		elif _adv_face[at] == face and _adv_key[at] == key:
			return _adv_width[at]
		_adv_face[at] = face
		_adv_key[at] = key
		_adv_width[at] = _measure(face, fs, glyph)
		return _adv_width[at]

	func _reset_widths() -> void:
		# 回池时使旧字宽失效，下一次暴击即使用同一字体与字号也重新认字。
		_adv_face.fill(RID())

	func _process_custom_fx(fx: CharFXTransform) -> bool:
		el = fx.elapsed_time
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
		var adv := _advance(int(i), fx.font, fsz, fx.glyph_index)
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


## 一枚零件的图形攒成一个三角形数组，一次提交（NET-01）。网页 / 手机上每个 draw_colored_polygon、每条抗锯齿描边都单独占 1~4 次绘制，
## 一个暴击数字原来要 30 次。形状、先后、羽化边都照引擎的画法来，画出来一样
class Ink extends RefCounted:
	const SOFT := 1.25           # 引擎 4.7.2 抗锯齿线的羽化宽（线宽不到 2 时按比例收窄），下面是实色半宽，逐档量的
	const CORE_W := [0.0, 2.0, 2.25, 2.5, 2.75, 3.0, 3.25, 3.5, 4.0, 4.5, 5.0, 6.0]
	const CORE_H := [0.0, 0.5, 0.57, 0.648, 0.735, 0.845, 0.975, 1.115, 1.42, 1.785, 2.2, 2.7]
	var pts := PackedVector2Array()
	var cols := PackedColorArray()

	static func core(w: float) -> float:
		for i in range(1, CORE_W.size()):
			if w <= float(CORE_W[i]):
				return remap(w, float(CORE_W[i - 1]), float(CORE_W[i]), float(CORE_H[i - 1]), float(CORE_H[i]))
		return w * 0.5 - 0.3

	func poly(p: PackedVector2Array, col: Color) -> void:
		for i in Geometry2D.triangulate_polygon(p):
			pts.append(p[i])
			cols.append(col)

	## 同 VK.outline：闭合描边，转角斜接
	func loop(p: PackedVector2Array, col: Color, w: float) -> void:
		var n := p.size()
		var a := core(w)
		var b := a + minf(w * 0.625, SOFT)
		var side := PackedVector2Array()
		side.resize(n)
		for i in n:
			var u := (p[i] - p[(i + n - 1) % n]).normalized().orthogonal()
			var v := (p[(i + 1) % n] - p[i]).normalized().orthogonal()
			var m := (u + v).normalized()
			side[i] = m / maxf(m.dot(u), 0.05)
		var none := Color(col, 0.0)
		var off := [b, a, -a, -b]
		var tint := [none, col, col, none]
		for i in n:
			var j := (i + 1) % n
			for k in 3:
				var p0 := p[i] + side[i] * float(off[k])
				var p1 := p[j] + side[j] * float(off[k])
				var q0 := p[i] + side[i] * float(off[k + 1])
				var q1 := p[j] + side[j] * float(off[k + 1])
				pts.append_array([p0, p1, q1, p0, q1, q0])
				cols.append_array([tint[k], tint[k], tint[k + 1], tint[k], tint[k + 1], tint[k + 1]])

	## 同 VK.fill：填一块，边上补一圈一像素的抗锯齿线
	func fill(p: PackedVector2Array, col: Color) -> void:
		if col.a > 0.0 and VK.area(p) >= 0.25:
			poly(p, col)
			loop(p, col, 1.0)

	## 同 VK.fill_clip
	func clip(p: PackedVector2Array, by: PackedVector2Array, col: Color) -> void:
		if VK.area(p) < 0.25 or VK.area(by) < 0.25:
			return
		for part: PackedVector2Array in Geometry2D.intersect_polygons(p, by):
			if part.size() >= 3 and VK.area(part) >= 0.25:
				poly(part, col)

	func flush(ci: CanvasItem) -> void:
		if not pts.is_empty():
			RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), PackedInt32Array(), pts, cols)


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
		var pts := VK.skewed(r, 0.45)
		var ink := Ink.new()
		ink.fill(VK.moved(pts, Vector2(h * 0.12, h * 0.16)), Color(VK.INK, 0.9 * col.a))
		ink.fill(pts, col)
		# 上沿一道白（漫画的高光边）
		ink.clip(VK.skewed(Rect2(Vector2(-w, -h * 0.5), Vector2(w * 3.0, h * 0.18)), 0.0), pts, Color(1, 1, 1, 0.55 * col.a))
		ink.loop(pts, Color(VK.INK, col.a), maxf(h * 0.07, 2.0))
		ink.flush(self)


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
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		_rays(pts, cols, col, r0, r1, n, u, seed_)
		if col2.a > 0.0:
			_rays(pts, cols, col2, r0 * 0.8, r1 * 0.7, maxi(n / 2, 5), clampf(u * 1.15, 0.0, 1.0), seed_ + 5)
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), PackedInt32Array(), pts, cols)

	## 同 HK.rays 的形状，一圈合成一次绘制（原来一根一次，满屏数字时光这个就六七十次）
	static func _rays(pts: PackedVector2Array, cols: PackedColorArray, c: Color, a0: float, a1: float, cnt: int, k: float, sd: int) -> void:
		if k <= 0.0 or k >= 1.0:
			return
		var e := 1.0 - pow(1.0 - k, 2.5)
		var ri := lerpf(a0, a1 * 0.5, e)
		var tint := Color(c, c.a * (1.0 - k))
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		for i in cnt:
			var a := TAU * float(i) / float(cnt) + rng.randf_range(-0.1, 0.1) + k * 0.12
			var ro := lerpf(a0 * 1.3, a1 * rng.randf_range(0.6, 1.0), e)
			var wd := rng.randf_range(0.03, 0.06) * (1.0 - k * 0.5)
			pts.append(Vector2.from_angle(a - wd) * ri)
			pts.append(Vector2.from_angle(a) * ro)
			pts.append(Vector2.from_angle(a + wd) * ri)
			for _v in 3:
				cols.append(tint)


## 暴击签（2026-12-14）：红色斜签里白字「暴击」，墨色硬投影 + 墨边，右上角一颗黄色四角星。
## 固定按 SZ 这一个字号画（只现画一次字形），大小靠节点缩放
class CritTag extends Node2D:
	const SZ := 34.0
	var f: Font

	func _draw() -> void:
		var r := Rect2(Vector2(-SZ * 1.12, -SZ * 0.5), Vector2(SZ * 2.24, SZ))
		var pts := VK.skewed(r, 0.24)
		var ink := Ink.new()
		ink.fill(VK.moved(pts, Vector2(SZ * 0.1, SZ * 0.13)), VK.INK)
		ink.fill(pts, CRIT_TAG)
		ink.clip(VK.skewed(Rect2(Vector2(-SZ * 2.0, -SZ * 0.5), Vector2(SZ * 4.0, SZ * 0.2)), 0.0), pts, Color(1, 1, 1, 0.35))
		ink.loop(pts, VK.INK, maxf(SZ * 0.07, 1.5))
		var c := Vector2(SZ * 1.2, -SZ * 0.5)
		var a := SZ * 0.34
		var b := a * 0.3
		var star := PackedVector2Array([c + Vector2(0, -a), c + Vector2(b, -b), c + Vector2(a, 0), c + Vector2(b, b),
				c + Vector2(0, a), c + Vector2(-b, b), c + Vector2(-a, 0), c + Vector2(-b, -b)])
		ink.loop(star, VK.INK, maxf(SZ * 0.14, 3.0))
		ink.poly(star, VK.YELLOW)
		ink.flush(self)
		# 字和星不挨着，挪到最后画
		if f != null:
			VK.text(self, f, "暴击", 0.0, -1.0, int(SZ * 0.7), Color.WHITE, 1, maxi(int(SZ * 0.12), 2), VK.INK)


## 击杀印（2026-12-08 起）：粉色斜签里一个白「斩」，墨色硬投影 + 墨边
class Seal extends Node2D:
	var sz := 30.0
	var f: Font

	func _draw() -> void:
		var r := Rect2(Vector2(-sz * 0.62, -sz * 0.5), Vector2(sz * 1.24, sz))
		var pts := VK.skewed(r, 0.24)
		var ink := Ink.new()
		ink.fill(VK.moved(pts, Vector2(sz * 0.1, sz * 0.13)), VK.INK)
		ink.fill(pts, CINNABAR)
		ink.loop(pts, VK.INK, maxf(sz * 0.07, 1.5))
		ink.flush(self)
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
	# PF-10d：字体不再逐个覆盖，由 _style 随字号挂在共享主题上（≥ VK.BIG_FS 的档走 MSDF 孪生体）
	var fx := PopFx.new()
	r.install_effect(fx)
	holder.add_child(r)
	var seal := Seal.new()
	seal.f = font()
	holder.add_child(seal)
	var ctag := CritTag.new()
	ctag.f = font()
	ctag.visible = false
	holder.add_child(ctag)
	add_child(holder)
	return {"holder": holder, "rtl": r, "fx": fx, "swash": sw, "seal": seal, "burst": bu, "ctag": ctag}


func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


## PF-07e（R-19）：飘字的字号 / 描边 / 投影 / 颜色（原来每生成一个字都设 8 项主题覆盖，每项各触发一次主题变更通知）
## 改成按样式组合共享一份预建的 Theme，标签上只挂引用；池里的标签上次就是这个样式时什么都不做。
## 取值和原来 8 项覆盖逐项相同（覆盖和标签自己的 theme 都排在项目主题前面，没设的项照旧落到项目 / 默认主题）。
## 组合有限：5 档 × 填色（档色 / 普通档自定义色 / 元素上色）× 描边色；超过 THEME_CAP 份整张表清掉重建（在用的标签自己持有引用，不受影响）。
## LabelSettings 只给 Label 用，RichTextLabel 只能走 Theme。
const THEME_CAP := 64
static var _themes := {}


func _style(r: RichTextLabel, fs: int, ol_w: int, so: int, fill: Color, ol: Color) -> void:
	var key := [fs, ol_w, so, fill, ol]
	var th: Theme = _themes.get(key)
	if th == null:
		if _themes.size() >= THEME_CAP:
			_themes.clear()
		th = Theme.new()
		# PF-10d（M-06）：72 / 98 号这几档位图要各占一套 1024² 字库（描边、投影再各一套），换成 MSDF 孪生体共用一套；小档照旧位图
		th.set_font("normal_font", "RichTextLabel", VK.msdf(font()) if fs >= VK.BIG_FS else font())
		th.set_font_size("normal_font_size", "RichTextLabel", fs)
		th.set_constant("outline_size", "RichTextLabel", ol_w)
		th.set_color("font_outline_color", "RichTextLabel", ol)
		th.set_color("default_color", "RichTextLabel", fill)
		th.set_color("font_shadow_color", "RichTextLabel", Color(INK, 0.92))
		th.set_constant("shadow_offset_x", "RichTextLabel", so)
		th.set_constant("shadow_offset_y", "RichTextLabel", so + 1)
		th.set_constant("shadow_outline_size", "RichTextLabel", ol_w)
		_themes[key] = th
	if r.theme != th:
		r.theme = th


## PF-07e（R-19）：这个飘字的逐字动效此刻是不是停在终态（入场弹完、高光扫完、还没开始收尾）。
## fx.el 是最近一次重画时记下的特效时间，所以返回 true 时最近那一帧画出来的已经是终态
func _fx_still(fx: PopFx) -> bool:
	return fx.out < 0.0 and fx.el >= fx.still_at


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
	var crit := bool(o.get("crit", false)) and tier >= 0
	if crit:
		n_crit += 1
		SfxLib.play("hit_crit", -4.0)
		fill = CRIT_A
	# 墨色硬投影：往右下错开、不糊（档越高错得越开）
	var so := [2, 3, 4, 5, 6][clampi(tier + 1, 0, 4)] as int
	# 字号 / 描边 / 投影 / 颜色在下面元素上色之后由 _style 一次挂上（PF-07e）
	# 拆成数字和单位（1.234万 → 「1.234」大字 +「万」小字）
	var main := text
	var unit := ""
	while main.length() > 1 and "万亿".contains(main.right(1)):
		unit = main.right(1) + unit
		main = main.left(main.length() - 1)
	# 高伤 / 大招：后面跟一个「!」（和单位一样小一号）
	var bang := "!" if tier >= 2 or crit else ""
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
	fx.grad = tier >= 2 or crit
	fx.ca = Color(1.0, 0.74, 0.87) if tier == 2 else GOLD          # 高伤：浅粉 → 粉；大招：黄 → 粉
	fx.cb = CINNABAR
	if crit:
		fx.ca = CRIT_A                                             # 暴击：亮黄 → 橙红（大招暴击也用这组，斜杠照留）
		fx.cb = CRIT_B
	fx.shine = tier == 3
	# PF-07e：逐字动效从哪一刻起停在终态——最后一个字弹完（_grow 里 e ≥ 1：缩放回 1、白闪褪完）；
	# 大招的高光要等扫过最后一个字（s = 时间×10 − 字序 − 3 ≥ 4 时亮度 < 1/255）。之后到收尾前标签不必每帧重画
	fx.el = 0.0
	fx.still_at = float(fx.n - 1) * fx.delay + fx.g_dur
	if fx.shine:
		fx.still_at = maxf(fx.still_at, float(fx.n + 6) * 0.1)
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
		fill = tf
		ol = tol
		fx.ca = tf.lightened(0.4)
		fx.cb = tf.darkened(0.12)
	_style(r, fs, int(P[9]), so, fill, ol)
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
	bu.visible = tier >= 2 or crit
	if bu.visible:
		bu.position = Vector2(0.0, -float(fs) * 0.12)
		bu.u = 0.0
		bu.seed_ = randi()
		bu.col = GOLD if tier == 3 else (Color(CRIT_B, 0.95) if crit else Color(CINNABAR, 0.9))
		bu.col2 = Color(1, 1, 1, 0.85) if tier == 3 else Color(0, 0, 0, 0)
		bu.r0 = float(fs) * 0.45
		bu.r1 = float(fs) * (2.6 if tier == 3 else 1.6)
		bu.n = 18 if tier == 3 else 11
	# 暴击签：贴在数字左上角，往左歪一点（_process 里砸下来）
	var ctag: CritTag = n["ctag"]
	ctag.visible = false
	if crit:
		var cs := maxf(float(fs) * 0.46, 24.0)
		# 整枚签在数字的上沿之外、往左探出去一截：四位数这种短数字也不压住头一个字
		ctag.position = Vector2(-tw * 0.5 + cs * 0.25, -float(fs) * 0.5 - cs * 0.72)
		n["ctag_k"] = cs / CritTag.SZ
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
	# 屏幕上挨着的、还新鲜的字有几个
	var vp0 := get_viewport()      # 头一个字出来的时候这一层可能还没进场景树
	var cam0: Camera3D = vp0.get_camera_3d() if vp0 != null else null
	var vk := vp0.get_visible_rect().size.y / 720.0 if vp0 != null else 1.0
	var sp0 := Vector2(-1e6, -1e6)
	if cam0 != null and not cam0.is_position_behind(pos):
		sp0 = cam0.unproject_position(pos)
	var near: Array = []
	for e: Dictionary in _live:
		if float(e["t"]) < SCATTER_WIN and e.has("sp") and (e["sp"] as Vector2).distance_to(sp0) < SCATTER_NEAR * vk + (tw + float(e.get("w", 60.0))) * 0.5:
			near.append(e)
	var dense := near.size()
	# 旁边挨着的字里有没有别的目标的（同一个目标的头两个字还是老样子往上顶；别的目标的不会被顶开，得让）
	var other := false
	for e: Dictionary in near:
		if key == 0 or int(e["key"]) != key:
			other = true
			break
	if _live.is_empty():
		_scat_i = 0
	var jx := 0.0
	var jy := 0.0
	var sk := 1.0
	if dense >= SCATTER_MIN or other:
		# 散开：葵花籽排法（黄金角转一格、半径按根号往外），整圈偏在落点上方一点；接下来的几个位置里挑离旁边的字最远的
		var fk := clampf(float(fs) / 36.0, 1.0, 1.7)
		var best := Vector2.ZERO
		var best_d := -1.0
		var best_i := _scat_i
		for tries in SCATTER_TRIES:
			var si := _scat_i + tries
			var ang := float(si) * 2.39996
			var rr := sqrt((float(si % SCATTER_SLOTS) + 0.6) / float(SCATTER_SLOTS))
			var cand := Vector2(cos(ang) * rr * SCATTER_RX, (sin(ang) * rr - 0.45) * SCATTER_RY) * vk * fk
			var dmin := 1e9
			for e: Dictionary in near:
				var dd: Vector2 = sp0 + cand - (e["sp"] as Vector2)
				# 按两个字的宽高折算：到 1 就是正好不挨着
				var nx := absf(dd.x) / maxf((tw + float(e.get("w", 60.0))) * 0.5, 1.0)
				var ny := absf(dd.y) / maxf((float(fs) + float(e.get("h", 30.0))) * 0.5, 1.0)
				dmin = minf(dmin, maxf(nx, ny))
			if dmin > best_d:
				best_d = dmin
				best = cand
				best_i = si
			if dmin >= 1.0:
				break
		_scat_i = best_i + 1
		jx = best.x + randf_range(-6.0, 6.0)
		jy = best.y + randf_range(-5.0, 5.0)
		sk = clampf(1.0 - 0.045 * float(dense - SCATTER_MIN), SCATTER_K_MIN, 1.0)
		n_scatter += 1
	else:
		if key != 0:
			for e: Dictionary in _live:
				if int(e["key"]) == key and float(e["t"]) < float((e["P"] as Array)[2]) * 0.58:
					var eo: Vector2 = e["off_t"]
					e["off_t"] = Vector2(eo.x, eo.y - float(fs) * 0.78)
					stack += 1
		jx = randf_range(-0.3, 0.3) * float(fs) + (float(stack % 2) * 2.0 - 1.0) * float(fs) * 0.25 * float(mini(stack, 1))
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
	n["k"] = sk
	n["w"] = tw
	n["h"] = float(fs)
	n["sp"] = sp0 + Vector2(jx, jy)      # 这个字现在在屏上哪（_process 每帧更新；后来的字靠它让位）
	n["off"] = Vector2(jx, jy)
	n["off_t"] = Vector2(jx, jy)      # 被后来的字顶上去时，off 往这里滑（不跳）
	n["rot"] = rot
	n["kill"] = kill
	n["crit"] = crit
	n["shk"] = Vector2.ZERO
	_live.append(n)


func _recycle(i: int) -> void:
	var n: Dictionary = _live[i]
	_live.remove_at(i)
	(n["holder"] as Node2D).visible = false
	(n["rtl"] as RichTextLabel).text = ""
	(n["fx"] as PopFx)._reset_widths()
	_pool.append(n)


static func _ease_in(x: float) -> float:
	return x * x


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.1) if _last_us > 0 else 0.0
	_last_us = us
	if _live.is_empty():
		return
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
		dk *= ALLY_K if tier < 0 else float(SIZE_K[tier])      # 2026-12-15 整体收小（见 SIZE_K）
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
		# PF-07e：用了 RichTextEffect 的标签靠内部处理每帧推进特效时间并整段重画；逐字动效停在终态的这一段关掉它
		# （整串的位移 / 缩放 / 淡出改的是 holder 的变换和 modulate，不用重画），收尾一开始再打开。改的是标签自己的开关：
		# 换文字时引擎先关（clear）再按 [pop] 打开，回收 / 复用不受影响
		var rl: RichTextLabel = n["rtl"]
		var still := _fx_still(n["fx"] as PopFx)
		if rl.is_processing_internal() == still:
			rl.set_process_internal(not still)
		var a := 1.0 - clampf((et - 0.8) / 0.2, 0.0, 1.0)
		var sc := Vector2.ONE * s * dk * float(n["k"])
		if tier == 3:
			# 大招：飘走时字往上拉长一点（像被一股气托走）
			sc *= Vector2(1.0 - 0.1 * et, 1.0 + 0.25 * et)
		# 震动（高伤 / 大招刚砸下来那一下）
		var shake := Vector2.ZERO
		var sk: float = P[6]
		var st: float = P[7]
		if sk > 0.0 and t < st:
			var amp := sk * (1.0 - t / st)
			shake = Vector2(randf_range(-amp, amp), randf_range(-amp, amp))
		n["off"] = (n["off"] as Vector2).lerp(n["off_t"] as Vector2, 1.0 - exp(-24.0 * dt))
		var rot: float = n["rot"]
		var at := sp + (n["off"] as Vector2) * dk + Vector2(0.0, y * dk) + shake
		# 转角、大小、位置一次写进去
		holder.transform = Transform2D(lerpf(rot, rot * 0.35, clampf(t / maxf(pt * 2.0, 0.01), 0.0, 1.0)), sc, 0.0, at)
		n["sp"] = at
		if a < 1.0:
			holder.modulate.a = a      # 生成时已经是 1
		holder.visible = true
		if tier == 3:
			var sw: Swash = n["swash"]
			var rv := clampf((t - 0.02) / 0.13, 0.0, 1.0)
			if rv != sw.reveal:
				sw.reveal = rv
				sw.queue_redraw()
			sw.modulate.a = 1.0 - clampf(et * 2.6, 0.0, 1.0)      # 跟着字一起收：字缩到一半斜杠就没了
		if n["crit"]:
			# 暴击签：数字弹出来以后紧跟着砸下来（从大到原样、带一点回正），收尾时比数字先缩没
			var ctag: CritTag = n["ctag"]
			var ct := t - 0.07
			ctag.visible = ct > 0.0 and et < 0.55
			if ctag.visible:
				var ce := clampf(ct / 0.11, 0.0, 1.0)
				var ck: float = n["ctag_k"]
				ctag.scale = Vector2.ONE * ck * lerpf(2.1, 1.0, 1.0 - pow(1.0 - ce, 3.0)) * (1.0 - clampf((et - 0.3) / 0.25, 0.0, 1.0))
				ctag.rotation = deg_to_rad(lerpf(-26.0, -9.0, ce))
		if tier >= 2 or n["crit"]:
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

extends Control
## 境界突破题字：升阶时（hud.gd 的 realm_up）屏幕右侧亮出「××期」。
## 2026-12-08 换成「晴空漫画」风格（规范 _tasks/vivid/STYLE.md；原来是右侧一列竖排行楷 + 墨色烟带 + 剑翎纹章 + 朱印 + 毛笔书写遮罩）：
##   · 一块境界色斜切大色块从屏幕右缘砸进来（带回弹，墨色硬投影、上缘一道黄绿、斜纹），左上角一枚黑底斜角题签「境界突破」+ 英文小字
##   · 「××期」得意黑大字逐个砸下来，带黄绿描边残影；字身后先荡开两圈白圈 + 一圈境界色漫画放射线
##   · 字写完，右边盖一枚粉色斜切小印（印文默认「破」，四字印就写成一行小签），迸一把三色斜片
##   · 停一会儿整块往右滑出屏幕（不做半透明淡出）
## 时间按真实时间走（不受慢动作影响）；一个节点画全部，只在亮着的这 3.6 秒里每帧重画。
## 接口不变：show_realm(字, 色, 副标题, 印)、x_frac（>= 0 = 摆在屏幕宽度的这个比例处、居中）、size_k、_text / _col / _sub / _seal（space_jump.gd 会读了重放）。
## _load_font() 留着：combat_word / skill_calligraphy / trailer 借它拿行楷字体（那几处还是 3D 毛笔字，不归这次换风格）。
## yuanying_cine.gd 按脚本路径（realm_banner.gd）认这一层：结婴演出时只放回这条题字。故意不写 class_name：用 preload 引用。

const Sfx := preload("res://scripts/sfx.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const OKit := preload("res://scripts/vivid/overlay_kit.gd")
const FONT_FILES := ["C:/Windows/Fonts/STXINGKA.TTF", "C:/Windows/Fonts/FZSTK.TTF",
		"C:/Windows/Fonts/STKAITI.TTF", "C:/Windows/Fonts/simkai.ttf"]
const FONT_NAMES := ["STXingkai", "FZShuTi", "STKaiti", "KaiTi"]
const FS := 104.0         # 主字字号（以 900 高的画面为基准，按画面高度缩放）
const BLOCK_H := 150.0
const T_IN := 0.3         # 色块砸进来
const T_CHAR0 := 0.22     # 第一个字开始砸
const T_CHAR := 0.09      # 字与字的间隔
const T_HOLD := 3.2       # 开始滑走
const T_OUT := 0.42
const SUB := "境界突破"

var x_frac := -1.0     # >= 0：题字摆在画面宽度的这个比例处（居中）；默认贴右侧
var size_k := 1.0
var _tf: Font
var _bf: Font
var _text := ""
var _sub := SUB
var _seal := "破"
var _col := Color.WHITE
var _t := -1.0
var _slams := 0
var _stamped := false
var _fx: OKit.Confetti


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_tf = VK.title()
	_bf = VK.body()
	_fx = OKit.Confetti.new()
	add_child(_fx)


## 行楷 / 舒体（Windows 系统字体；网页 / 手机用随包的思源宋体）。这里自己不用了，留给 combat_word / skill_calligraphy / trailer
static func _load_font() -> Font:
	if not OS.has_feature("windows"):
		# 网页 / 手机：用随包带的开源字体（见 ui_style.gd）
		var b := load("res://assets/fonts/SourceHanSerifSC-Heavy.subset.ttf") as Font if ResourceLoader.exists("res://assets/fonts/SourceHanSerifSC-Heavy.subset.ttf") else null
		if b != null:
			return b
	for p: String in FONT_FILES:
		if FileAccess.file_exists(p):
			var f := FontFile.new()
			if f.load_dynamic_font(p) == OK:
				return f
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(FONT_NAMES)
	return sf


## 题字：text 写出（如"筑基期"），col 为该境界主色；sub 为题签字、seal 为印文
func show_realm(text: String, col: Color, sub := SUB, seal := "破") -> void:
	_text = text
	_sub = sub
	_seal = seal
	_col = col
	_t = 0.0
	_slams = 0
	_stamped = false
	visible = true
	modulate.a = 1.0
	position = Vector2.ZERO
	scale = Vector2.ONE
	Sfx.play("dodge", -10.0, 0.9)


func _done_t() -> float:
	return T_CHAR0 + T_CHAR * float(maxi(_text.length() - 1, 0)) + 0.2


func _k() -> float:
	return get_viewport_rect().size.y / 900.0 * size_k


## 色块（屏幕坐标）。贴右侧时右边是直的、伸出屏幕
func _block() -> Rect2:
	var vs := get_viewport_rect().size
	var k := _k()
	var tw := VK.text_w(_tf, _text, int(FS * k))
	var w := maxf(tw + (_seal_w() + 150.0) * k, 420.0 * k)
	var h := BLOCK_H * k
	var cy := vs.y * 0.36
	if x_frac >= 0.0:
		return Rect2(Vector2(vs.x * x_frac - w * 0.5, cy - h * 0.5), Vector2(w, h))
	return Rect2(Vector2(vs.x - w + 40.0 * k, cy - h * 0.5), Vector2(w, h))


func _seal_w() -> float:
	return 70.0 if _seal.length() <= 1 else 30.0 + 26.0 * float(_seal.length())


func _process(delta: float) -> void:
	if _t < 0.0:
		return
	var dt := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_t += dt
	var k := _k()
	var n := _text.length()
	var b := _block()
	var tw := VK.text_w(_tf, _text, int(FS * k))
	var x0 := b.position.x + 64.0 * k
	while _slams < n and _t >= T_CHAR0 + T_CHAR * float(_slams) + 0.08:
		_slams += 1
		Sfx.play("thud", -11.0, 1.1 + 0.07 * float(_slams))
	if not _stamped and _t >= _done_t():
		_stamped = true
		Sfx.play("thud", -8.0, 1.45)
		# 盖印那一下不撒彩屑（2026-12-08 主控：突破题字也用它，用户否过突破的彩带 / 射线）
	_fx.step(dt)
	if _t >= T_HOLD + T_OUT + 0.1:
		_t = -1.0
		visible = false
		return
	queue_redraw()


func _draw() -> void:
	if _t < 0.0 or _text == "":
		return
	var vs := get_viewport_rect().size
	var k := _k()
	var b := _block()
	var fs := int(FS * k)
	var tw := VK.text_w(_tf, _text, fs)
	var right := x_frac < 0.0
	# 进场：从右边砸进来（带回弹）；退场：往右滑出屏幕
	var ein := OKit.out_back(clampf(_t / T_IN, 0.0, 1.0), 1.5)
	var eout := OKit.out_cubic(clampf((_t - T_HOLD) / T_OUT, 0.0, 1.0)) if _t > T_HOLD else 0.0
	var span := vs.x - b.position.x + 60.0 * k
	var dx := span * (1.0 - ein) + span * 1.1 * eout
	var tc := Vector2(b.position.x + 64.0 * k + tw * 0.5, b.get_center().y)
	# 字身后往外扩的圈（只在开头一下）。2026-12-08 主控：放射线去掉——这条题字也是突破时的「××期」，用户否过突破的射线 / 彩带
	var rt := _t - T_CHAR0
	if rt > 0.0 and rt < 1.2:
		OKit.rings_draw(self, tc, 60.0 * k, 300.0 * k, rt / 0.9, Color(1, 1, 1, 0.95), 6.0 * k, 2, 0.24)
	draw_set_transform(Vector2(dx, 0.0), 0.0, Vector2.ONE)
	# 色块：墨色硬投影 + 境界色（上浅下深）+ 斜纹 + 上缘一道黄绿
	var pts := VK.para_side(b, VK.SKEW, true) if right else VK.para(b)
	VK.fill(self, VK.shift(pts, Vector2(8.0, 10.0) * k), Color(VK.INK, 0.85))
	VK.fill_vgrad(self, pts, _col.lightened(0.12), _col.darkened(0.12))
	OKit.stripes(self, pts, b, 30.0 * k, _t * 40.0 * k, Color(1, 1, 1, 0.14), 2.0 * k)
	VK.halftone(self, Rect2(b.position + Vector2(b.size.x * 0.55, 0.0), Vector2(b.size.x * 0.45, b.size.y)), 14.0 * k, Color(1, 1, 1, 0.16))
	var d := b.size.y * VK.SKEW
	VK.fill(self, PackedVector2Array([b.position + Vector2(d, 0.0), Vector2(b.end.x, b.position.y), Vector2(b.end.x, b.position.y + 7.0 * k),
			b.position + Vector2(d - 7.0 * k * VK.SKEW, 7.0 * k)]), VK.LIME)
	# 左上题签 + 英文小字（晚一拍滑进来）
	var tg := clampf((_t - 0.12) / 0.25, 0.0, 1.0)
	if tg > 0.0:
		var tp := Vector2(b.position.x + d + 10.0 * k + 40.0 * k * (1.0 - OKit.out_cubic(tg)), b.position.y - 24.0 * k)
		var hw := VK.head_tab(self, tp, _sub, int(24.0 * k), 44.0 * k)
		VK.text(self, _tf, "REALM // BREAKTHROUGH", tp.x + hw + 6.0 * k, tp.y + 22.0 * k, int(15.0 * k), VK.WHITE, 0, int(4.0 * k), VK.INK)
	# 大字逐个砸下来
	var lt := _t - T_CHAR0
	OKit.kinetic_draw(self, _tf, _text, tc, fs, VK.WHITE, VK.INK, int(12.0 * k), lt, T_CHAR, VK.LIME, 2.3, Transform2D(0.0, Vector2(dx, 0.0)))
	# 粉色小印
	var st := _t - _done_t()
	if st > 0.0:
		var sc := lerpf(1.9, 1.0, OKit.out_back(clampf(st / 0.24, 0.0, 1.0), 2.4))
		var sw := _seal_w() * k
		var sh := (70.0 if _seal.length() <= 1 else 46.0) * k
		var sp := Vector2(tc.x + tw * 0.5 + 24.0 * k + sw * 0.5 + dx, tc.y + 6.0 * k)
		draw_set_transform(sp, -0.08, Vector2(sc, sc))
		var sr := Rect2(Vector2(-sw * 0.5, -sh * 0.5), Vector2(sw, sh))
		OKit.plate(self, sr, VK.PINK, VK.INK, Vector2(4.0, 5.0) * k)
		VK.outline(self, VK.para(sr.grow(-5.0 * k)), Color(1, 1, 1, 0.7), 1.5 * k)
		VK.text(self, _tf, _seal, 0.0, 0.0, int((40.0 if _seal.length() <= 1 else 24.0) * k), VK.WHITE, 1)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

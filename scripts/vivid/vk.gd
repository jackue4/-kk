extends RefCounted
## 「晴空漫画」界面样式库（2026-12-08 全游戏界面换风格）。
## 用户原话：「现在整体的游戏风格ui都不好看……将现在游戏整体的界面风格改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感，艺术感的风格」，
## 参考图是 CITY SIGNAL 那套（白底 + 皇家蓝 / 亮粉 / 荧光黄绿三色、斜切平行四边形、黑底斜角题签、大号斜体数字、英文小字装饰、/// 斜杠）
## 和远光 84 的界面动效（荧光色块擦入、菱形大转场、大字逐个砸进来带描边残影、人物身后同心圆扩散）。
##
## 这一层只放「静的」东西：配色、字体、几何（平行四边形 / 切角）、画字、装饰（斜杠 / 十字 / 网点 / 三色块）、样式盒工厂。
## 会动的在 vk_fx.gd，按钮 vk_button.gd，图标 vk_icons.gd，进度条 slim_bar.gd（12-17 起，老的斜切 vk_bar.gd 删了），页面底 vk_bg.gd；
## 老界面整身换皮用 vk_style.gd（亮，接口同 ui_style.gd）/ scripts/ink_style.gd（暗，原地换成新风格）；标签、物品卡在 vk_meta.gd。规范见 _tasks/vivid/STYLE.md。
## 2026-12-22 换「圆润胶囊」（docs/10_界面设计规范.md，负责人给了 8 张参考图）：
##   · 主题色是蓝（ACCENT）。粉色不再用；老代码里的 VK.PINK 是旧名，落到的就是主题蓝。危险 / 敌方 / 倒计时告急用 RED，不要拿主题色表示危险。
##   · 形状只有胶囊、圆角卡、圆形：para() / para_side() / cut() 接口没变，画出来都是圆角；SKEW 只剩留白的意思。
##   · 字一律圆润粗体：body() 是原大，title() 小一号（老版式按窄体字排的，照样放得下）。压在画面上的字带深色描边。
##   · 局外 = 浅灰纸 + 白卡，局内 = 黑胶囊。少写字。新画的东西直接用 cap.gd。
## 故意不写 class_name：const VK := preload("res://scripts/vivid/vk.gd")。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const SkewBox := preload("res://scripts/vivid/skew_box.gd")

# ---------------------------------------------------------------- 配色
const BG := Color("e4e6ea")             # 局外页面底（浅灰纸）
const BG_DEEP := Color("d2d5db")
const GRID := Color(0.17, 0.24, 0.45, 0.075)
const WHITE := Color(1, 1, 1)
const PAPER := Color("f6f7f9")          # 卡片
const INK := Color("1b1c20")            # 字 / 黑胶囊 / 描边
const INK2 := Color("2c2e34")
const SOFT := Color("5d6068")           # 次要字
const MUTE := Color("979aa3")           # 第三层小字
const LINE := Color("cfd2d8")           # 卡片里的细分隔线
const BLUE := Color("2f6bff")           # 主题蓝（结构 / 自己 / 主数据）
const BLUE_D := Color("1f49bd")
const BLUE_L := Color("dde6ff")
const SKY := Color("4fa8ff")
const ACCENT := BLUE                    # 主操作 / 选中 / 进度：唯一的强调色
const ACCENT_D := BLUE_D
const ACCENT_L := BLUE_L
const PINK := ACCENT                    # 旧名：12-22 起不用粉色，新代码写 ACCENT
const PINK_D := ACCENT_D
const PINK_L := ACCENT_L
const LIME := Color("8cc4ff")           # 主题蓝的亮档：深底上的强调字、进度前沿、选中描边（旧名：12-22 以前是荧光黄绿）
const LIME_D := Color("4f8fe6")
const YELLOW := Color("ffd23c")         # 奖励 / 星 / 信用点
const ORANGE := Color("ff962a")
const TEAL := Color("17d7b6")           # 好消息 / 完成 / 回血
const RED := Color("ff4238")            # 危险 / 敌方 / 掉血 / 倒计时告急
const VIOLET := Color("9a5cff")
const GLASS := Color(0.086, 0.086, 0.098, 0.86)  # 局内黑胶囊
const GLASS_HI := Color(0.16, 0.165, 0.185, 0.92)

const SKEW := 0.21                      # 12-22 起不再斜切；现在只当「圆头两边的留白」用（留白 = 高 × 这个数），老代码的宽度算式照旧

## 物品品质（0 普通 … 4 传说；2026-12-10 装备系统起改名，原凡品 … 通天灵宝）：本色（描边 / 字）和淡色（卡底的渐变）
const Q_COL: Array[Color] = [Color("8f9ab0"), Color("22c57a"), Color("3a86ff"), Color("9a5cff"), Color("ff962a")]
const Q_NAME := ["普通", "精良", "稀有", "史诗", "传说"]

# ---------------------------------------------------------------- 字体
const ROUND_FILE := "res://assets/fonts/RoundUI-Bold.subset.otf"
const SMILEY_FILE := "res://assets/fonts/SmileySans-Oblique.subset.ttf"
const TITLE_EM := 1160           # title() 的 em 框（字本身 1000 一格）：同字号下比 body() 小到 0.86 倍，和原来的窄体标题字差不多宽
static var _title: Font
static var _body: Font
static var _plain: Font
static var _smiley: Font
static var _sb := {}


## 标题 / 数字 / 按钮字：圆润粗体，小一号（见 TITLE_EM）
static func title() -> Font:
	if _title != null:
		return _title
	var b := body()
	var f := _load_font(ROUND_FILE)
	if f == null or f.data.is_empty():
		_title = b
		return _title
	var n := FontFile.new()
	n.data = _with_em(f.data, TITLE_EM)
	n.antialiasing = f.antialiasing
	n.hinting = f.hinting
	n.force_autohinter = f.force_autohinter
	n.subpixel_positioning = f.subpixel_positioning
	n.allow_system_fallback = f.allow_system_fallback
	var chain: Array[Font] = [plain()]
	n.fallbacks = chain
	n.set_meta("msdf_key", TITLE_KEY)
	_title = n
	return _title


## 正文：同一款圆润粗体，原大。字库里没有的字（玩家名里的生僻字）落到 plain()
static func body() -> Font:
	if _body != null:
		return _body
	_pf10d_hook()
	var f := _load_font(ROUND_FILE)
	if f == null:
		_body = plain()
		return _body
	if f.fallbacks.is_empty():
		var chain: Array[Font] = [plain()]
		f.fallbacks = chain
	_body = f
	return _body


## 补字用的粗黑体（桌面微软雅黑粗体，网页 / 手机随包 Noto Sans 加粗）；界面不直接用它
static func plain() -> Font:
	if _plain != null:
		return _plain
	if UiStyle.system_fonts():
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "PingFang SC", "Noto Sans CJK SC", "SimHei"])
		sf.font_weight = 700
		_plain = sf
	else:
		var fv := FontVariation.new()
		fv.base_font = UiStyle.bundled(UiStyle.BODY_FILE)
		fv.variation_embolden = 0.45
		_plain = fv
	return _plain


## 得意黑：12-22 起只剩伤害飘字在用（负责人定的：飘字不改）
static func smiley() -> Font:
	if _smiley != null:
		return _smiley
	_pf10d_hook()
	var f := _load_font(SMILEY_FILE)
	if f == null:
		_smiley = body()
		return _smiley
	if f.fallbacks.is_empty():
		var chain: Array[Font] = [plain()]
		f.fallbacks = chain
	_smiley = f
	return _smiley


static func _load_font(path: String) -> FontFile:
	var f: FontFile = null
	if ResourceLoader.exists(path):
		f = load(path) as FontFile
	if f == null and not OS.has_feature("web"):
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			f = FontFile.new()
			if f.load_dynamic_font(abs_path) != OK:
				f = null
	return f


## 改字体数据里的 em 框（head.unitsPerEm）和行高（hhea）：引擎没有「整款字按比例缩」的参数，FontVariation 的变换又不改字宽。
## 不另存一份文件，包体不变；内存多一份字体数据（约 0.7 MB）
static func _with_em(src: PackedByteArray, em: int) -> PackedByteArray:
	var d := src.duplicate()
	if d.size() < 12:
		return d
	for i in _u16(d, 4):
		var at := 12 + 16 * i
		var tag_s := d.slice(at, at + 4).get_string_from_ascii()
		var off := (_u16(d, at + 8) << 16) | _u16(d, at + 10)
		if tag_s == "head":
			_put_u16(d, off + 18, em)
		elif tag_s == "hhea":
			# 行高 1.2 em，汉字和数字正好竖直居中（字框中心在基线上方 380）
			_put_u16(d, off + 4, roundi(float(em) * 0.6) + 380)
			_put_u16(d, off + 6, (380 - roundi(float(em) * 0.6)) & 0xffff)
			_put_u16(d, off + 8, 0)
	return d


static func _u16(d: PackedByteArray, i: int) -> int:
	return (d[i] << 8) | d[i + 1]


static func _put_u16(d: PackedByteArray, i: int, v: int) -> void:
	d[i] = (v >> 8) & 0xff
	d[i + 1] = v & 0xff


# ---------------------------------------------------------------- 字库（PF-10d：MSDF）
## PF-10d（2026-12-10，总表 M-06）：位图字体按「字号 × 描边 × 缩放倍率」各占一套字库贴图（字号 ≥ 65 一套 1024²，显存和内存各一份约 4 MB）。
## Label3D 和 ≥ BIG_FS 号的大字换成同一款字体的 MSDF 孪生体：一款字体只存一套 MSDF_SIZE 号的距离场，任意字号、任意描边都从它画。
## 小字（< BIG_FS 的 2D 界面字）不动：MSDF 没有 hinting，小字会发虚。字体文件和 .import 都不改。
##   · 孪生体和原字体共用同一份字体数据，后备链逐个换成孪生体；FontVariation（加粗等）照抄参数，字形、字宽、排版不变。
##   · 描边：2D 由引擎自己换算（位图描边半径 = outline_size / 4 像素，MSDF 按字号折到距离场里），最多 MSDF_RANGE / 2 − 1 个源像素。
##     Label3D 的 MSDF 描边不换算（outline_size 直接当距离场里的像素），挂上时按 outline_size × MSDF_SIZE / 4 / font_size 折回去（取整，误差 ≤ 0.5 源像素）。
##   · 接入：body() 第一次被调用时挂 SceneTree.node_added——新进树的 Label3D 当场换；Label 下一帧看字号，≥ BIG_FS 才换。
##     代码里直接画的大字走 text()（≥ BIG_FS 自动换）；dmg_pop.gd 大档飘字在它的 _style 里换。
##   · 命令行 --pf10d-baseline：全部不换，走原来的位图字库（对照用，_tasks/perf/pf10d_fonts.gd）。
const MSDF_SIZE := 48
const MSDF_RANGE := 16
const BIG_FS := 48               # 性能开发规范 §2.4：大字号（≥ 48）和 Label3D 用 MSDF
static var _msdf := {}           # 原字体 → 孪生体
static var _msdf_twins := {}     # 孪生体（以及本来就是 MSDF 的字体）→ true
static var _pf10d_on := -1       # -1 还没读命令行；0 关（--pf10d-baseline）；1 开
static var _pf10d_hooked := false
static var n_msdf_l3d := 0       # 换过的 Label3D 个数（探针读）
static var n_msdf_l2d := 0       # 换过的大字 Label 个数
static var _brush_msdf: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())      # PF-182 对照：毛笔大字也走距离场


static func pf10d_enabled() -> bool:
	if _pf10d_on < 0:
		# 总开关与单项对照需共用PF-10d 的取值。
		_pf10d_on = 0 if PerfFlags.baseline("PF-10d") else 1
	return _pf10d_on == 1


## f 的 MSDF 孪生体（同一字体数据、同样的加粗 / 后备链）。f 为空、本来就是 MSDF、或 --pf10d-baseline 时原样返回
static func msdf(f: Font) -> Font:
	if f == null or not pf10d_enabled() or _msdf_twins.has(f):
		return f
	var hit: Variant = _msdf.get(f)
	if hit != null:
		return hit as Font
	var t: Font = f
	if f is FontFile:
		var s := f as FontFile
		if not s.multichannel_signed_distance_field and not s.data.is_empty():
			var n := _twin_file(s)
			if not OS.get_cmdline_user_args().has("--msdf-live") and ResourceLoader.exists(MSDF_BAKED):
				var have := _msdf_fill(n, s, load(MSDF_BAKED))
				if _names_plain and not have.is_empty():
					_baked_has[n] = have
			t = n
	elif f is SystemFont:
		var s := f as SystemFont
		if not s.multichannel_signed_distance_field:
			var n := SystemFont.new()
			n.font_names = s.font_names
			n.font_weight = s.font_weight
			n.font_stretch = s.font_stretch
			n.font_italic = s.font_italic
			n.antialiasing = s.antialiasing
			n.disable_embedded_bitmaps = s.disable_embedded_bitmaps
			n.force_autohinter = s.force_autohinter
			n.hinting = s.hinting
			n.subpixel_positioning = s.subpixel_positioning
			n.keep_rounding_remainders = s.keep_rounding_remainders
			n.allow_system_fallback = s.allow_system_fallback
			n.modulate_color_glyphs = s.modulate_color_glyphs
			n.multichannel_signed_distance_field = true
			n.msdf_pixel_range = MSDF_RANGE
			n.msdf_size = MSDF_SIZE
			t = n
	elif f is FontVariation:
		t = _twin_var(f as FontVariation)
	_msdf[f] = t
	_msdf_twins[t] = true
	if t != f:
		if f is FontVariation:
			(t as FontVariation).base_font = msdf((f as FontVariation).base_font)
		var chain: Array[Font] = []
		for fb: Font in f.fallbacks:
			chain.append(msdf(fb))
		t.fallbacks = chain
	return t


static func _twin_file(s: FontFile) -> FontFile:
	var n := FontFile.new()
	n.data = s.data
	n.antialiasing = s.antialiasing
	n.disable_embedded_bitmaps = s.disable_embedded_bitmaps
	n.force_autohinter = s.force_autohinter
	n.hinting = s.hinting
	n.subpixel_positioning = s.subpixel_positioning
	n.keep_rounding_remainders = s.keep_rounding_remainders
	n.allow_system_fallback = s.allow_system_fallback
	n.modulate_color_glyphs = s.modulate_color_glyphs
	n.opentype_feature_overrides = s.opentype_feature_overrides
	n.multichannel_signed_distance_field = true
	n.msdf_pixel_range = MSDF_RANGE
	n.msdf_size = MSDF_SIZE
	return n


static func _twin_var(s: FontVariation) -> FontVariation:
	var n := FontVariation.new()
	n.variation_opentype = s.variation_opentype
	n.variation_face_index = s.variation_face_index
	n.variation_embolden = s.variation_embolden
	n.variation_transform = s.variation_transform
	n.opentype_features = s.opentype_features
	n.baseline_offset = s.baseline_offset
	for k: int in [TextServer.SPACING_GLYPH, TextServer.SPACING_SPACE, TextServer.SPACING_TOP, TextServer.SPACING_BOTTOM]:
		n.set_spacing(k as TextServer.SpacingType, s.get_spacing(k as TextServer.SpacingType))
	return n


## PF-137：把离线烘好的字形贴进孪生体（_tasks/ui_fonts/bake_msdf.gd）。现场算的话网页上一个毛笔字近 100 ms，开机约 300 个字，
## 黑鲨 4S 要卡 20 秒左右。没烘到的字照旧现场算。字体文件或距离场参数变了就整份不用，免得贴上对不齐的旧字形。
## --msdf-live 不用烘好的（重烘、对照用）
const MSDF_BAKED := "res://assets/fonts/msdf_baked.res"
const TITLE_KEY := "title"      # 标题字是运行时改过 em 框的，没有文件路径，烘好的字形按这个名字找
static func _msdf_fill(n: FontFile, src: FontFile, res: Resource) -> Dictionary:
	var row: Dictionary = (res.get_meta("msdf", {}) as Dictionary).get(str(src.get_meta("msdf_key", src.resource_path)), {})
	if row.is_empty():
		return {}
	if int(res.get_meta("size", 0)) != MSDF_SIZE or int(res.get_meta("range", 0)) != MSDF_RANGE or int(row["data"]) != hash(src.data):
		push_warning("[msdf] %s 变了，烘好的字形不能用，要重跑 _tasks/ui_fonts/bake_msdf.gd" % str(src.get_meta("msdf_key", src.resource_path)).get_file())
		return {}
	var have := {}
	var caches: Array = row["caches"]
	for ci in caches.size():
		var c: Array = caches[ci]
		n.set_embolden(ci, c[0])
		n.set_transform(ci, c[1])
		n.set_face_index(ci, c[2])
		n.set_variation_coordinates(ci, c[3])
		for e: Array in c[4]:
			var sz: Vector2i = e[0]
			var pages: Array = e[1]
			for i in pages.size():
				var im := Image.new()
				im.load_webp_from_buffer(pages[i][0])
				n.set_texture_image(ci, sz, i, im)
				n.set_texture_offsets(ci, sz, i, pages[i][1])
			for g: Array in e[2]:
				n.set_glyph_advance(ci, sz.x, g[0], g[1])
				n.set_glyph_offset(ci, sz, g[0], g[2])
				n.set_glyph_size(ci, sz, g[0], g[3])
				n.set_glyph_uv_rect(ci, sz, g[0], g[4])
				n.set_glyph_texture_idx(ci, sz, g[0], g[5])
				if ci == 0:
					have[g[0]] = true
	return have


## PF-182：这行大字该用哪套字。网页上只要有一个字没烘，整行就用位图字（同一款字体），不现场算距离场：K20 上现算一个字一百多毫秒
static var _baked_has := {}      # 孪生体 → {烘好的字形编号: true}
static var big_miss := {}        # 没烘的字 → 哪一句里的，只在调试版记，自检照着补 _tasks/ui_fonts/big_texts.gd
static func big(f: Font, s: String) -> Font:
	var v := f as FontVariation
	if v != null and v.variation_transform.x.y != 0.0:
		return _big_lean(v, s)
	var t := msdf(f)
	if t == f or not _baked_has.has(t):
		return t
	var miss := _lack(t as FontFile, _baked_has[t], s)
	if miss == "":
		return t
	if not _menu.is_empty() and f == _body:
		miss = _lack(_menu[0], _menu[1], s)
		if miss == "":
			return _menu[0]
	if OS.is_debug_build():
		big_miss[miss] = s
	return f


## 斜体大字：引擎把斜体当成另一套字形，烘好的那套是正的，直接用斜体就得一个个现算。所以给一份正的，斜多少记在 LEAN 里，
## 笔（hud_pen.gd）画的时候整行推斜，样子、字宽都和真斜体一样。没烘的整行还是位图斜体。
## 只有笔认得这个记号，自己画画布、交给 Label 的别拿（text() 和 Label 那边已经避开）
const LEAN := &"lean"
static var _leans := {}          # [斜体, 正的那份字] → 记着斜多少的正字
static func _big_lean(v: FontVariation, s: String) -> Font:
	var b := big(v.base_font, s)
	if b == v.base_font:
		return v
	var key := [v, b]
	if not _leans.has(key):
		var n := _twin_var(v)
		n.variation_transform = Transform2D.IDENTITY
		n.base_font = b
		n.set_meta(LEAN, v.variation_transform.x.y)
		_leans[key] = n
	return _leans[key]


## s 里头一个没烘的字，都烘过 = ""
static func _lack(t: FontFile, have: Dictionary, s: String) -> String:
	for i in s.length():
		var c := s.unicode_at(i)
		if c > 32 and not have.has(t.get_glyph_index(MSDF_SIZE, c, 0)):
			return s.substr(i, 1)
	return ""


## 备战、商店这几页自己的大字（传承名、剑光名、弹窗报幕）：烘在内容包里，开页时给、关页时撤。
## 单独一份字，不掺进常驻那份：常驻的回城时最多留 16 页（PF-104），超了整套清掉，接着在手机上现算
static var _menu: Array = []          # [正文字的孪生体, {字形编号: true}]；空 = 没给
static func menu_big(res: Resource) -> void:
	_menu = []
	_leans = {}                       # 斜体那几份底下引用着它，一起放手
	if res == null or not _names_plain or not pf10d_enabled() or not body() is FontFile:
		return
	var n := _twin_file(body() as FontFile)
	var have := _msdf_fill(n, body() as FontFile, res)
	if not have.is_empty():
		_menu = [n, have]


static func _pf10d_hook() -> void:
	if _pf10d_hooked or not pf10d_enabled():
		return
	_pf10d_hooked = true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not tree.node_added.is_connected(_pf10d_node_added):
		tree.node_added.connect(_pf10d_node_added)


static func _pf10d_node_added(n: Node) -> void:
	if n is Label3D:
		var l := n as Label3D
		if l.font == null or l.has_meta(&"pf10d"):
			return
		var t := msdf(l.font)
		if t == l.font:
			return
		l.set_meta(&"pf10d", l.outline_size)      # 记下位图描边的粗细，name_font 换回去时用
		if l.outline_size > 0 and l.font_size > 0:
			l.outline_size = maxi(1, roundi(float(l.outline_size) * float(MSDF_SIZE) / 4.0 / float(l.font_size)))
		l.font = t
		n_msdf_l3d += 1
	elif n is Label:
		_pf10d_label2d.call_deferred(n)


## PF-182：别人的昵称什么字都有，没法提前烘。网页上现算一个字的距离场，1050 Ti 要十几毫秒、K20 要一百多，
## 一个五字昵称头一回露面就卡半秒多。写昵称的 Label3D 在网页上换回位图字（同一款字体、同样粗的描边），给固定文案用时再换回来。
static func name_font(l: Label3D, free_text: bool) -> void:
	if l.has_meta(&"sdf") == free_text:
		return
	if not free_text:
		var old: Array = l.get_meta(&"sdf")
		l.remove_meta(&"sdf")
		l.font = old[0]
		l.outline_size = old[1]
	elif _names_plain:
		for f: Font in _msdf:
			if f != l.font and _msdf[f] == l.font:
				l.set_meta(&"sdf", [l.font, l.outline_size])
				l.outline_size = int(l.get_meta(&"pf10d", l.outline_size))
				l.font = f
				return


static var _names_plain: bool = (OS.has_feature("web") or OS.get_cmdline_user_args().has("--pf182-lite")) and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())


static func _pf10d_label2d(n: Variant) -> void:
	if not is_instance_valid(n):
		return
	var l := n as Label
	if l == null or not l.is_inside_tree() or l.has_meta(&"pf10d") or l.get_theme_font_size(&"font_size") < BIG_FS:
		return
	var f := l.get_theme_font(&"font")
	l.set_meta(&"pf10d", true)
	# PF-182：随包毛笔字笔画碎，现算一个字的距离场网页上要 100 毫秒上下，而全游戏只有传承图鉴右侧那行名字（3~5 个字、一种字号）
	# 用到大号的；留在位图字库里便宜得多。电脑版用系统字体，不走这里
	if not _brush_msdf and f != null and f.resource_path == UiStyle.BRUSH_WEB_FILE:
		return
	var t := big(f, l.text)
	if t != f and not t.has_meta(LEAN):      # 推斜要靠笔，Label 不会：斜体的留在位图字库
		l.add_theme_font_override(&"font", t)
		n_msdf_l2d += 1


# ---------------------------------------------------------------- 颜色小工具
static func q_col(tier: int) -> Color:
	return Q_COL[clampi(tier, 0, Q_COL.size() - 1)]


## 品阶的淡色（卡底渐变的上端）
static func q_soft(tier: int) -> Color:
	return q_col(tier).lerp(WHITE, 0.72)


static func realm_col(realm: int) -> Color:
	var c: Color = Realm.LIST[clampi(realm, 0, Realm.LIST.size() - 1)]["col_b"]
	return Color.from_hsv(c.h, clampf(c.s * 1.05, 0.0, 1.0), clampf(maxf(c.v, 0.82), 0.0, 1.0))


static func alpha(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)


# ---------------------------------------------------------------- 几何
## 圆角矩形，rad 超过半高 = 胶囊；从左上角起顺时针
static func rr(r: Rect2, rad: float) -> PackedVector2Array:
	return rr4(r, rad, rad, rad, rad)


## 四个角分别给半径（左上、右上、右下、左下）
static func rr4(r: Rect2, tl: float, tr: float, br: float, bl: float) -> PackedVector2Array:
	r = r.abs()
	var lim := minf(r.size.x, r.size.y) * 0.5
	var p := PackedVector2Array()
	var rads: Array[float] = [tl, tr, br, bl]
	for i in 4:
		var q := clampf(rads[i], 0.0, lim)
		var c := Vector2(r.position.x + q if i == 0 or i == 3 else r.end.x - q, r.position.y + q if i < 2 else r.end.y - q)
		if q < 0.5:
			p.append(c)
			continue
		var n := clampi(int(sqrt(q) * 1.6), 3, 12)
		for j in n + 1:
			# 胶囊的两个半圆会在中点碰上：跳过重合的点，不然三角化失败
			var v := c + Vector2.from_angle(PI + PI * 0.5 * (float(i) + float(j) / float(n))) * q
			if p.is_empty() or (p[p.size() - 1].distance_squared_to(v) > 0.01 and p[0].distance_squared_to(v) > 0.01):
				p.append(v)
	return p


## 一块多高的东西配多大圆角：矮的（按钮、签、条）是胶囊，高的（卡、格子）是圆角卡
static func auto_rad(h: float) -> float:
	return h * 0.5 if h <= CAPSULE_H else CARD_RAD


const CAPSULE_H := 78.0
const CARD_RAD := 20.0


## 原来的平行四边形，现在是胶囊 / 圆角卡（见 auto_rad）。k == 0 表示调用方要一条直边的带子（裁高光、铺底用），不倒角
static func para(r: Rect2, k := 1.0) -> PackedVector2Array:
	if k == 0.0:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	return rr(r, auto_rad(r.size.y))


## 只有一头是圆的（left = 左边圆，右边直；用在贴着屏幕边的条）
static func para_side(r: Rect2, _k := 1.0, left := true) -> PackedVector2Array:
	var q := auto_rad(r.size.y)
	return rr4(r, q, 0.0, 0.0, q) if left else rr4(r, 0.0, q, q, 0.0)


## 原来的切角矩形，现在是圆角卡：切得越多圆角越大，四角一样圆
static func cut(r: Rect2, tl := 0.0, tr := 0.0, br := 0.0, bl := 0.0) -> PackedVector2Array:
	return rr(r, clampf(maxf(maxf(tl, tr), maxf(br, bl)), 10.0, 26.0))


## 老的平行四边形画法：只给伤害飘字（dmg_pop.gd）用，负责人定的飘字不改
static func skewed(r: Rect2, k := 0.21) -> PackedVector2Array:
	var d := r.size.y * k
	if d > r.size.x:
		return PackedVector2Array([r.position + Vector2(d, 0.0), r.position + Vector2(d + r.size.x, 0.0), r.end, Vector2(r.position.x, r.end.y)])
	return PackedVector2Array([r.position + Vector2(d, 0.0), Vector2(r.end.x, r.position.y), Vector2(r.end.x - d, r.end.y), Vector2(r.position.x, r.end.y)])


## 垫在一块东西底下的那一圈（返回往外扩 3 像素的同一个形状）。12-22 以前是错位的硬投影，现在 off 不用了：
## 老代码都是「先填 shift(形, 偏移)、再填形」，出来就是一圈描边——墨色半透 = 深边，主题色 = 选中圈
static func shift(pts: PackedVector2Array, _off: Vector2) -> PackedVector2Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = lo.min(p)
		hi = hi.max(p)
	var c := (lo + hi) * 0.5
	var half := ((hi - lo) * 0.5).max(Vector2.ONE)
	var k := (half + Vector2(3.0, 3.0)) / half
	var o := PackedVector2Array()
	o.resize(pts.size())
	for i in pts.size():
		o[i] = c + (pts[i] - c) * k
	return o


## 真的挪一下位置
static func moved(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, off) * pts


## 多边形往里收 / 往外扩（凸多边形够用）
static func inset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var res := Geometry2D.offset_polygon(pts, -d, Geometry2D.JOIN_MITER)
	return res[0] if res.size() > 0 else pts


## 填一块多边形；aa = 边上补一圈抗锯齿细线
static func area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


static func fill(ci: Object, pts: PackedVector2Array, col: Color, aa := true) -> void:
	if pts.size() < 3 or col.a <= 0.0 or area(pts) < 0.25:
		return
	ci.draw_colored_polygon(pts, col)
	if aa:
		var lp := pts.duplicate()
		lp.append(pts[0])
		ci.draw_polyline(lp, col, 1.0, true)


static func outline(ci: Object, pts: PackedVector2Array, col: Color, w := 2.0) -> void:
	if pts.size() < 2 or col.a <= 0.0:
		return
	var lp := pts.duplicate()
	lp.append(pts[0])
	ci.draw_polyline(lp, col, w, true)


## 一块多边形和另一块的交集里填色（斜光扫过按钮、条里的高光）
static func fill_clip(ci: CanvasItem, pts: PackedVector2Array, clip: PackedVector2Array, col: Color) -> void:
	if area(pts) < 0.25 or area(clip) < 0.25:
		return
	for part: PackedVector2Array in Geometry2D.intersect_polygons(pts, clip):
		if part.size() >= 3 and area(part) >= 0.25:
			ci.draw_colored_polygon(part, col)


static var _dash_kept := {}      # [外形, 颜色] → [顶点, 颜色, 下标]


## 沿外形一圈 2 像素宽的虚线（一段实一段空，各约 6 像素）。整圈合成一个多边形：抗锯齿的 draw_line 一段要拆成 18 个小图元，
## 一个空格子就是六百个，背包一页一万多，每帧重传两兆，还会把引擎的 2D 缓冲越撑越大不还（PF-182）。
## 羽化边、先后、对角线都照引擎的抗锯齿线来，画出来一样。同样大小的格子只算一次
static func dash_loop(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	if pts.size() < 2 or col.a <= 0.0:
		return
	var key := [pts, col]
	var kept: Array = _dash_kept.get(key, [])
	if kept.is_empty():
		kept = _dash_mesh(pts, col)
		if _dash_kept.size() >= 32:
			_dash_kept.clear()
		_dash_kept[key] = kept
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), kept[2], kept[0], kept[1])


const DASH_CORE := 0.5       # 引擎 4.7.2 画 2 像素抗锯齿线：实色半宽 0.5，再羽化 1.25（逐点量的）
const DASH_SOFT := 1.25
## 一段虚线 = 4×4 个点：中间 2×2 实色，外圈透明，九块四边形
const DASH_QUADS := [5, 6, 10, 9, 5, 4, 8, 9, 6, 7, 11, 10, 5, 1, 2, 6, 9, 13, 14, 10, 5, 1, 0, 4, 6, 2, 3, 7, 9, 13, 12, 8, 10, 14, 15, 11]


static func _dash_mesh(pts: PackedVector2Array, col: Color) -> Array:
	var at := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var none := Color(col, 0.0)
	for i in pts.size():
		var p0 := pts[i]
		var p1 := pts[(i + 1) % pts.size()]
		var n := maxi(int(p0.distance_to(p1) / 12.0), 1)
		var back := (p0 - p1).normalized()
		var side := back.orthogonal()
		for k in n:
			var a := p0.lerp(p1, float(k) / float(n))
			var b := p0.lerp(p1, (float(k) + 0.5) / float(n))
			var base := at.size()
			for along: Vector2 in [a + back * DASH_SOFT, a, b, b - back * DASH_SOFT]:
				for off: float in [DASH_CORE + DASH_SOFT, DASH_CORE, -DASH_CORE, -DASH_CORE - DASH_SOFT]:
					at.append(along + side * off)
			for v in 16:
				cols.append(col if v == 5 or v == 6 or v == 9 or v == 10 else none)
			for q in 9:
				for c: int in [0, 1, 2, 0, 2, 3]:
					idx.append(base + int(DASH_QUADS[q * 4 + c]))
	return [at, cols, idx]


## 竖直渐变填一块多边形（上 a 下 b）
static func fill_vgrad(ci: CanvasItem, pts: PackedVector2Array, a: Color, b: Color) -> void:
	if pts.size() < 3:
		return
	var y0 := INF
	var y1 := -INF
	for p in pts:
		y0 = minf(y0, p.y)
		y1 = maxf(y1, p.y)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for i in pts.size():
		cols[i] = a.lerp(b, (pts[i].y - y0) / maxf(y1 - y0, 0.001))
	if area(pts) >= 0.25:
		ci.draw_polygon(pts, cols)      # 圆角形二十几个点：一次画完，别一片片三角形画


## 横向渐变（左 a 右 b）
static func fill_hgrad(ci: CanvasItem, pts: PackedVector2Array, a: Color, b: Color) -> void:
	if pts.size() < 3:
		return
	var x0 := INF
	var x1 := -INF
	for p in pts:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	for i in pts.size():
		cols[i] = a.lerp(b, (pts[i].x - x0) / maxf(x1 - x0, 0.001))
	if area(pts) >= 0.25:
		ci.draw_polygon(pts, cols)


# ---------------------------------------------------------------- 画字
## 字竖直居中在 y_mid；align 0 左（x = 左缘）/ 1 中（x = 中线）/ 2 右（x = 右缘）。ow > 0 先描一圈 oc。返回字宽
static func text(ci: Object, f: Font, s: String, x: float, y_mid: float, fs: int, col: Color, align := 0, ow := 0, oc := INK) -> float:
	if s == "" or f == null:
		return 0.0
	if fs >= BIG_FS:
		var b := big(f, s)      # PF-10d：大字走 MSDF 孪生体（见「字库」一节）
		if not (ci is CanvasItem and b.has_meta(LEAN)):      # 直接画画布的斜体留着原样：这里不知道画布另摆了什么变换，推不了
			f = b
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var px := x
	if align == 1:
		px = x - w * 0.5
	elif align == 2:
		px = x - w
	var base := y_mid + (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
	if ow > 0:
		ci.draw_string_outline(f, Vector2(px, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ow, oc)
	ci.draw_string(f, Vector2(px, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w


static func text_w(f: Font, s: String, fs: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## 字太长时缩字号塞进 max_w（不小于 min_fs）
static func fit_fs(f: Font, s: String, fs: int, max_w: float, min_fs := 12) -> int:
	if fs <= min_fs:
		return fs
	var w := text_w(f, s, fs)
	if w <= max_w:
		return fs
	if w <= 0.0:
		return min_fs
	# 字宽跟字号成正比，先估一个再前后核一两号。原来一号一号往下试，每试一号引擎就把这些字按那个大小重画一遍，
	# 成长页的大名字从一百多号试到九十号，一下停二十到九十毫秒（PF-184）
	var k := clampi(floori(float(fs) * max_w / w), min_fs, fs - 1)
	if k > min_fs and text_w(f, s, k) > max_w:
		k -= 1
		while k > min_fs and text_w(f, s, k) > max_w:
			k -= 1
	else:
		while k + 1 < fs and text_w(f, s, k + 1) <= max_w:
			k += 1
	return k


## 一个 Label（不挡点击）。heavy = 标题字
static func label(s: String, fs: int, col := INK, heavy := false) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", title() if heavy else body())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 压在场景上的字：深色描边
static func outlined(l: Label, w := 6, oc := INK) -> Label:
	l.add_theme_color_override("font_outline_color", oc)
	l.add_theme_constant_override("outline_size", w)
	return l


static func para_label(s: String, fs: int, width: float, col := SOFT) -> Label:
	var l := label(s, fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_constant_override("line_spacing", 4)
	return l


# ---------------------------------------------------------------- 装饰
## 原来的「///」斜杠：现在是 n 颗小圆点，颜色都用主题蓝、一颗比一颗淡（cols 的颜色不再用，只留接口）
static func slashes(ci: CanvasItem, pos: Vector2, h: float, n := 3, cols: Array = [], w := 0.0, gap := 0.0) -> float:
	var rad := clampf(h * 0.2, 2.5, 6.0)
	var step := maxf(w + gap, rad * 3.2)
	var a := (cols[0] as Color).a if not cols.is_empty() else 1.0
	for i in n:
		ci.draw_circle(pos + Vector2(rad + step * float(i), h * 0.5), rad, Color(ACCENT, a * (1.0 - 0.3 * float(i))), true, -1.0, true)
	return step * float(n)


## 「+」十字记号
static func cross(ci: CanvasItem, c: Vector2, s := 7.0, col := Color(INK, 0.25), w := 1.5) -> void:
	ci.draw_line(c - Vector2(s, 0.0), c + Vector2(s, 0.0), col, w, true)
	ci.draw_line(c - Vector2(0.0, s), c + Vector2(0.0, s), col, w, true)


## 网点（一片小圆点）
static func dots(ci: CanvasItem, r: Rect2, step := 14.0, rad := 1.6, col := Color(INK, 0.16)) -> void:
	var y := r.position.y
	var row := 0
	while y <= r.end.y:
		var x := r.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
		while x <= r.end.x:
			ci.draw_circle(Vector2(x, y), rad, col)
			x += step
		y += step
		row += 1


## 渐隐网点（漫画半调）：越往 dir 方向点越大
static func halftone(ci: CanvasItem, r: Rect2, step: float, col: Color, from_right := true) -> void:
	var y := r.position.y + step * 0.5
	var row := 0
	while y < r.end.y:
		var x := r.position.x + step * 0.5 + (step * 0.5 if row % 2 == 1 else 0.0)
		while x < r.end.x:
			var u := (x - r.position.x) / maxf(r.size.x, 1.0)
			if not from_right:
				u = 1.0 - u
			var rad := step * 0.48 * clampf(u * u, 0.0, 1.0)
			if rad > 0.4:
				ci.draw_circle(Vector2(x, y), rad, col)
			x += step
		y += step
		row += 1


## 右下角那三枚小色块：同上，三颗小圆点
static func tri_squares(ci: CanvasItem, pos: Vector2, s := 12.0, _gap := 6.0) -> void:
	slashes(ci, pos, s * 1.6)


## 一道细长线 + 一小段粗头（顶栏标题后面那条）
static func rule(ci: CanvasItem, a: Vector2, b: Vector2, col := Color(INK, 0.18), head := BLUE) -> void:
	ci.draw_line(a, b, col, 1.5, true)
	fill(ci, rr(Rect2(a - Vector2(0.0, 2.5), Vector2(46.0, 5.0)), 2.5), head)


## 一枚小签（品阶 / 种类）：实心小胶囊 + 字
static func tag(ci: CanvasItem, pos: Vector2, s: String, bg: Color, fg := WHITE, fs := 16, h := 0.0) -> Vector2:
	var f := title()
	var hh := h if h > 0.0 else float(fs) + 10.0
	var w := text_w(f, s, fs) + hh * 0.8
	var r := Rect2(pos, Vector2(w, hh))
	fill(ci, para(r), bg)
	text(ci, f, s, r.get_center().x, r.get_center().y, fs, fg, 1)
	return r.size


## 题签（「基础属性」）：黑胶囊 + 左边一颗蓝点 + 白字。返回占的宽度
static func head_tab(ci: CanvasItem, pos: Vector2, s: String, fs := 26, h := 46.0, bg := INK, fg := WHITE) -> float:
	var f := title()
	var w := text_w(f, s, fs) + h * 1.45
	var r := Rect2(pos, Vector2(w, h))
	fill(ci, rr(r, h * 0.5), bg)
	ci.draw_circle(pos + Vector2(h * 0.5, h * 0.5), h * 0.14, ACCENT, true, -1.0, true)
	text(ci, f, s, pos.x + h * 0.86, pos.y + h * 0.5, fs, fg)
	return w


# ---------------------------------------------------------------- 卡片 / 面板
## 白卡片：圆角 + 一圈半透深边 + 可选左侧色柱 / 描边。opt 见 skew_box.gd 的字段（fill / line / line_w / skew / cut / cut_bl / shadow / shadow_off / stripe / stripe2）
static func card(ci: CanvasItem, r: Rect2, opt := {}) -> void:
	var sb := sbox(opt)
	sb.draw(ci.get_canvas_item(), r)


## 样式盒（Panel / PanelContainer / Button 的 theme override 用）。同一组参数缓存同一个对象，要改边距先 duplicate()
static func sbox(opt := {}) -> StyleBox:
	var key := str(opt)
	if _sb.has(key):
		return _sb[key]
	var s: StyleBox = SkewBox.new()
	for k: String in opt:
		if k == "margin":
			s.set_content_margin_all(float(opt[k]))
		elif k == "margin_h":
			s.content_margin_left = float(opt[k])
			s.content_margin_right = float(opt[k])
		elif k == "margin_v":
			s.content_margin_top = float(opt[k])
			s.content_margin_bottom = float(opt[k])
		else:
			s.set(k, opt[k])
	_sb[key] = s
	return s


## 常用的几种
static func sb_card(margin := 18.0) -> StyleBox:
	return sbox({"fill": PAPER, "shadow": Color(INK, 0.14), "shadow_off": Vector2(5, 6), "margin": margin})


static func sb_glass(margin := 12.0) -> StyleBox:
	return sbox({"fill": GLASS, "skew": SKEW * 0.5, "line": Color(1, 1, 1, 0.16), "line_w": 1.5, "margin": margin})


# ---------------------------------------------------------------- 数
static func fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if v < 0 else "") + s + out

extends Control
## 地名提示（2026-12-16 负责人：「居中置顶，圆润的富文本，文字提示即可，简约好看，有个入场出场的动效」）。
## 进关卡 / 走到新地方时屏幕顶部正中亮一下：一行地名大字 + 一行小字，没有底板、色带、印签、英文。
##   · 圆润：随包黑体外面描一圈同色的圆头边（笔画变粗、拐角变圆），不另加字体；底下几层淡墨叠成软影，亮天 / 雪地上也看得清；
##   · 富文本：地名和小字都能写 [color=#rrggbb]…[/color]（只认这一种标签）；没写的地方地名是白的、小字是淡白；
##   · 入场：字从中间往两边依次弹起来，字距从宽收到正常，小字随后浮上来；出场：从中间往两边依次往上飘散；
##   · 正亮着又来一条：旧的先快速散掉再起新的；同一条再来只续时间。
## 用法：raid_hud.title(地名, 小字, 小字里「·」的颜色)。别处要用就 new 一个挂到全屏 Control / CanvasLayer 下，调 show_place()。
##   top_px 上沿离屏幕顶多远（起的时候定，-1 = 默认 TOP）；max_w > 0 = 最宽多少，放不下整块缩小。
## 按真实时间走（慢动作 / 暂停照样动完）；只在进出场那两段重画，停着的时候不重画，放完关掉 _process。
## 故意不写 class_name：const AreaToast := preload("res://scripts/vivid/area_toast.gd")

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_kit_raid.gd")
const UiStyle := preload("res://scripts/ui_style.gd")

const TOP := 26.0             # 默认上沿（900 高的界面单位）
const FS := 54.0              # 地名字号
const FS_SUB := 24.0          # 小字字号
const GAP := 12.0             # 两行之间
const TRACK := 0.1            # 地名字距（字号的几成）
const TRACK_SUB := 0.06
const ROUND := 0.024          # 同色描边半径（字号的几成）：越大越圆越粗
const INK := Color(0.07, 0.09, 0.2)      # 软影：偏蓝的墨
const SUB_COL := Color(1.0, 1.0, 1.0, 0.94)

const IN_CH := 0.46           # 一个字弹起来要多久
const IN_GAP := 0.05          # 往两边每隔一个字晚多久
const SUB_AT := 0.24          # 小字从第几秒开始
const SUB_T := 0.4
const OUT_CH := 0.34
const OUT_GAP := 0.028

var hold := 2.6               # 字到齐以后停多久
var top_px := -1.0
var max_w := 0.0:
	set(v):
		if absf(v - max_w) > 1.0:
			max_w = v
			_dirty = true

var _text := ""
var _sub := ""
var _col := Color.WHITE
var _next: Array = []         # 正亮着时来的下一条
var _t := -1.0                # 入场钟（-1 = 没在放）
var _out := -1.0              # 出场钟（-1 = 还没走）
var _rush := 1.0              # 被下一条顶掉时出场走快一点
var _last := 0
var _dirty := true
var _k := 1.0
var _shift := 0.0              # 往新位置滑的途中还差多少（slide_to）
var _rows: Array = []         # 两行：{fs, font, y, half, g: [[字, 相对中线 x（字心）, 字宽, 颜色], …]}


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(func() -> void: _dirty = true)


func _ready() -> void:
	set_process(_t >= 0.0)      # 只能写在这里：_init 里关掉的，进树时引擎见有 _process 又会打开


# ---------------------------------------------------------------- 接口

## 亮一条：text 地名、sub 小字（可空），都能带 [color]；col = 小字里分隔点「·」的颜色；top = 上沿离顶多远（-1 = 默认）
func show_place(text: String, sub := "", col := Color.WHITE, top := -1.0) -> void:
	if text == "":
		return
	if _t >= 0.0:
		if _out < 0.0 and text == _text and sub == _sub:
			_t = minf(_t, _in_len())      # 同一条：只续时间
			_next = []
			return
		_next = [text, sub, col, top]
		_rush = 1.8
		_out = maxf(_out, 0.0)
		return
	_begin(text, sub, col, top)


## 只记下来、先不放（载入画面还盖着）：揭开以后 replay()
func prime(text: String, sub := "", col := Color.WHITE) -> void:
	_text = text
	_sub = sub
	_col = col
	top_px = -1.0
	_dirty = true


## 亮着的时候换个高度：滑过去（-1 = 默认）
func slide_to(top: float) -> void:
	if _t < 0.0:
		return
	_layout()
	var y0 := float(_rows[0]["y"]) + _shift
	top_px = top
	_dirty = true
	_layout()
	_shift = y0 - float(_rows[0]["y"])


## 把最近那条从头再放一遍（space_jump.gd：进图时在隧道里放过了，落地后重放）
func replay() -> void:
	if not _next.is_empty():
		_begin(_next[0], _next[1], _next[2], _next[3])
	elif _text != "":
		_begin(_text, _sub, _col, top_px)


## 提前收掉（走出场动画）
func dismiss() -> void:
	_next = []
	if _t >= 0.0 and _out < 0.0:
		_out = 0.0


func busy() -> bool:
	return _t >= 0.0


## 正在放时整块的下沿（界面单位），没在放 = -1：别的顶部提示排到它下面
func bottom() -> float:
	if _t < 0.0:
		return -1.0
	_layout()
	if _rows.is_empty():
		return -1.0
	var r: Dictionary = _rows[-1]
	return float(r["y"]) + float(r["fs"]) * 0.62 + _shift


## 正在放时占的半宽（从屏幕中线往两边）
func half_w() -> float:
	if _t < 0.0:
		return 0.0
	_layout()
	var w := 0.0
	for r: Dictionary in _rows:
		w = maxf(w, float(r["half"]))
	return w


# ---------------------------------------------------------------- 内部

func _begin(text: String, sub: String, col: Color, top: float) -> void:
	_text = text
	_sub = sub
	_col = col
	top_px = top
	_next = []
	_t = 0.0
	_out = -1.0
	_rush = 1.0
	_shift = 0.0
	_last = 0
	_dirty = true
	visible = true
	set_process(true)
	queue_redraw()


## 离中间最远的那个字隔几个
func _reach() -> float:
	return float((_rows[0]["g"] as Array).size() - 1) * 0.5 if not _rows.is_empty() else 0.0


func _in_len() -> float:
	return maxf(_reach() * IN_GAP + IN_CH, SUB_AT + SUB_T if _sub != "" else 0.0)


func _out_len() -> float:
	return _reach() * OUT_GAP + OUT_CH


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	if _dirty:
		queue_redraw()
	_layout()
	if _shift != 0.0:
		_shift *= exp(-9.0 * dt)
		if absf(_shift) < 0.5:
			_shift = 0.0
		queue_redraw()
	if _out < 0.0:
		var moving := _t < _in_len()
		_t += dt
		if moving:
			queue_redraw()
		if _t >= _in_len() + hold:
			_out = 0.0
		return
	_out += dt * _rush
	queue_redraw()
	if _out < _out_len():
		return
	if not _next.is_empty():
		_begin(_next[0], _next[1], _next[2], _next[3])
		return
	_t = -1.0
	visible = false
	set_process(false)


static var _tag: RegEx

## 拆 [color=…]：返回 [[字, 颜色], …]
static func _spans(s: String, base: Color) -> Array:
	if _tag == null:
		_tag = RegEx.create_from_string("\\[color=([^\\]]+)\\]|\\[/color\\]")
	var out: Array = []
	var c := base
	var at := 0
	for m: RegExMatch in _tag.search_all(s):
		for ch in s.substr(at, m.get_start() - at):
			out.append([ch, c])
		c = Color.from_string(m.get_string(1), base) if m.get_string(1) != "" else base
		at = m.get_end()
	for ch in s.substr(at):
		out.append([ch, c])
	return out


static func _row(s: String, base: Color, dot: Color, fs: int, track: float) -> Dictionary:
	var f := UiStyle.bundled(UiStyle.BODY_FILE)
	if f == null:
		f = VK.body()
	if fs >= VK.BIG_FS:
		f = VK.msdf(f)      # 大字走距离场字库（性能开发规范 §2.4）
	var g: Array = []
	var x := 0.0
	var sp := float(fs) * track
	for e: Array in _spans(s, base):
		var ch := str(e[0])
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		g.append([ch, x + w * 0.5, w, dot if ch == "·" else e[1]])
		x += w + sp
	var half := (x - sp) * 0.5
	for e: Array in g:
		e[1] = float(e[1]) - half
	return {"fs": fs, "font": f, "half": half, "g": g, "y": 0.0}


## 字 / 屏幕大小 / 最宽变了才重排
func _layout() -> void:
	if not _dirty or size.y <= 0.0:
		return
	_dirty = false
	_k = clampf(size.y / 900.0, 0.6, 1.6)
	_rows = [_row(_text, Color.WHITE, _col, int(FS * _k), TRACK)]
	if _sub != "":
		_rows.append(_row(_sub, SUB_COL, _col, int(FS_SUB * _k), TRACK_SUB))
	# 放不下：整块缩
	var lim := minf(max_w if max_w > 0.0 else INF, size.x - 24.0)
	var w := 0.0
	for r: Dictionary in _rows:
		w = maxf(w, float(r["half"]) * 2.0)
	if w > lim:
		_k *= maxf(lim / w, 0.5)
		_rows[0] = _row(_text, Color.WHITE, _col, int(FS * _k), TRACK)
		if _sub != "":
			_rows[1] = _row(_sub, SUB_COL, _col, int(FS_SUB * _k), TRACK_SUB)
	var y := top_px if top_px >= 0.0 else TOP * _k
	for r: Dictionary in _rows:
		r["y"] = y + float(r["fs"]) * 0.5
		y += float(r["fs"]) + GAP * _k


func _draw() -> void:
	if _t < 0.0:
		return
	_layout()
	for i in _rows.size():
		_draw_row(_rows[i], i == 1)


## 一行：先算每个字现在的位置 / 大小 / 浓淡，再一层层画（软影 → 圆头描边 → 字芯），同一层连着画好合批
func _draw_row(r: Dictionary, is_sub: bool) -> void:
	var f: Font = r["font"]
	var fs := int(r["fs"])
	var g: Array = r["g"]
	var mid := float(g.size() - 1) * 0.5
	var base := (f.get_ascent(fs) - f.get_descent(fs)) * 0.5
	var c0 := Vector2(size.x * 0.5, float(r["y"]) + _shift)
	var spread := 1.0 + 0.16 * (1.0 - HK.out_cubic(_t / 0.6)) if not is_sub else 1.0
	var xf: Array = []
	for i in g.size():
		var d := absf(float(i) - mid)
		var a := 1.0
		var s := 1.0
		var dy := 0.0
		if is_sub:
			var u := clampf((_t - SUB_AT) / SUB_T, 0.0, 1.0)
			a = u
			dy = 12.0 * _k * (1.0 - HK.out_cubic(u))
		else:
			var u := clampf((_t - d * IN_GAP) / IN_CH, 0.0, 1.0)
			var e := HK.out_back(u, 1.5)
			a = clampf(u / 0.45, 0.0, 1.0)
			s = lerpf(0.55, 1.0, e)
			dy = 22.0 * _k * (1.0 - e)
		if _out >= 0.0:
			var q := clampf((_out - (0.0 if is_sub else d * OUT_GAP)) / OUT_CH, 0.0, 1.0)
			a *= 1.0 - q
			dy -= (10.0 if is_sub else 20.0) * _k * q * q
			s *= 1.0 - 0.08 * q
		xf.append([Vector2(c0.x + float(g[i][1]) * spread, c0.y + dy), s, a])
	var rd := float(fs) * ROUND                       # 描边半径（像素）；引擎的 outline_size = 半径 × 4
	var soft := 1.0 if not is_sub else 0.8
	for l: Array in [[4.2, 0.08], [2.8, 0.13], [1.3, 0.34]]:
		var ow := roundi((rd + float(l[0]) * _k * soft) * 4.0)
		_layer(g, xf, f, fs, base, ow, Vector2(0.0, 2.0 * _k), Color(INK, float(l[1])), true)
	_layer(g, xf, f, fs, base, maxi(roundi(rd * 4.0), 1), Vector2.ZERO, Color.WHITE, false)
	_layer(g, xf, f, fs, base, 0, Vector2.ZERO, Color.WHITE, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _layer(g: Array, xf: Array, f: Font, fs: int, base: float, ow: int, off: Vector2, col: Color, shade: bool) -> void:
	for i in g.size():
		var ch := str(g[i][0])
		var a := float(xf[i][2])
		if a <= 0.004 or ch == " ":
			continue
		var c: Color = col if shade else g[i][3]
		c.a *= a
		draw_set_transform((xf[i][0] as Vector2) + off, 0.0, Vector2.ONE * float(xf[i][1]))
		var p := Vector2(-float(g[i][2]) * 0.5, base)
		if ow > 0:
			draw_char_outline(f, p, ch, fs, ow, c)
		else:
			draw_char(f, p, ch, fs, c)

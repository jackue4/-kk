extends "res://scripts/metro/mt_pane.gd"
## UI-01 等级：右边一排九栋楼就是九个段位，一栋十扇窗，升一级亮一扇；点哪栋，哪栋旁边翻出一块牌子写它开放什么。
## 左边一大块用那个段位的颜色：徽记、名字、从几级到几级；底下压着的黑牌子一直是自己：几级、经验、下一个开放什么。
## 楼站在一条深色的地上，地面写战绩。从搭配的名牌、手机里的等级条进来。
## 进场：色块推进来，楼一栋接一栋长起来，徽记砸在上头，牌子最后翻开。换段位：色块跟着上下走，楼让开，牌子翻到新的那栋。
## 只读账号，不发交易。数都在 _read() 里读一次存着。故意不写 class_name。

const Data := preload("res://scripts/loadout/lo_data.gd")
const Realm := preload("res://scripts/realm.gd")
const Prog := preload("res://scripts/progression.gd")
const Unl := preload("res://scripts/unlocks.gd")
const VKMeta := preload("res://scripts/vivid/vk_meta.gd")
const Profile := Data.Profile
const NumFmt := Data.NumFmt

const PAPER := Color("dfe2e9")
const GHOST := Color("c3c8d5")   # 还没到的楼
const TILT := -0.09              # 大徽记歪多少
const GAP := 5.0                 # 楼和楼之间的缝
const LINE := 42.0               # 牌子上一行多高
const HEAD := 168.0              # 牌子上飞行那个大数占多高，第一行的中线
const TEXT_X := 104.0            # 牌子上级数后面的字从哪儿开始
const FAR := [0.5, 0.68, 0.58, 0.8, 0.64, 0.88, 0.72]      # 远处那排楼的影子，各占天多高
const PIN := 48.0                # 楼顶上「你」那块牌子占多高
const RAM := 2                   # 从这个段位起飞着能撞穿楼（flight/fl_tune.gd 的 RAM_TIER）
const FLAME := 4                 # 从这个段位起一段换一种尾焰，前面几段看不出差别
## 第九枚徽记还没有图：拿第八枚按明暗染成金的
const GILD := "shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = dot(t.rgb, vec3(0.3, 0.59, 0.11));
	vec3 g = mix(vec3(0.36, 0.13, 0.02), vec3(1.0, 0.66, 0.07), smoothstep(0.05, 0.55, l));
	COLOR = vec4(mix(g, vec3(1.0, 0.97, 0.78), smoothstep(0.55, 0.95, l)) * tint.rgb, t.a * tint.a);
}"

static var _gild: ShaderMaterial

var s := {}                      # 这一版账号里要画的东西，见 _read
var _sel := 0                    # 看着哪个段位
var _bw := 480.0                 # 左边色块多宽，连刘海
var _gh := 96.0                  # 地面多高
var _x0 := 0.0                   # 第一栋楼从哪儿开始
var _tw := 69.0                  # 一栋楼多宽
var _sw := 400.0                 # 牌子多宽
var _left: Control
var _right: Control
var _slab: Cell                  # 色块，徽记挂在它身上
var _shade: Cell                 # 徽记的影子
var _big: Cell
var _me: Cell
var _towers: Array[Cell] = []
var _tops: Array[Cell] = []      # 楼顶的徽记
var _pins: Array[Cell] = []      # 「你」，只有自己那栋的露出来
var _sign: Cell
var _pressed: Cell


# ====================================================================
# 数据
# ====================================================================

func _read() -> void:
	var r := Profile.realm()
	var cult: Array = Profile.cult(r)
	var lv := int(cult[0])
	var top := lv >= Prog.MAX_LV
	var need := Prog.xp_need(lv)
	var st: Dictionary = Profile.stats()
	s = {"realm": r, "lv": lv, "top": top, "k": 1.0 if top else clampf(float(cult[1]) / maxf(need, 1.0), 0.0, 1.0), "left": maxf(need - float(cult[1]), 0.0), "next": _next(),
			"road": [["战力", NumFmt.fmt(Data.power())], ["身家", NumFmt.fmt(Profile.wealth())], ["出门", str(int(st.get("raids", 0)))], ["撤离", str(int(st.get("out", 0)))],
				["倒下", str(int(st.get("dead", 0)))], ["单局最高", NumFmt.fmt(float(st.get("best", 0)))], ["擂台胜", str(int(st.get("arena_wins", 0)))]]}


static func _titles(list: Array) -> Array:
	return list.map(func(e: Dictionary) -> String: return Unl.title_of(e).get_slice(" · ", 0))


static func _next() -> String:
	var n := Unl.next_lv()
	return "%d 级开放%s" % [n, "、".join(_titles(Unl.at(n)))] if n > 0 else "该开的都开了"


static func _first(i: int) -> int:
	return i * Prog.LV_PER_REALM + 1


## 这个段位给什么：[[几级, [名字…]], …]，从低到高
static func _gives(i: int) -> Array:
	var out: Array = []
	for lv in range(_first(i), _first(i + 1)):
		var l := _titles(Unl.at(lv))
		if lv == _first(i):
			if i == RAM:
				l.append("飞着能撞穿楼")
			elif i >= FLAME:
				l.append("尾焰换成%s" % str(Realm.LIST[i]["flight"]).get_slice(" · ", 1))
		if not l.is_empty():
			out.append([lv, l])
	return out


## 段位的颜色和写在上面的字：亮的底写黑字，暗的底写白字。第一段本来是偏浅的蓝，白字黑字都压不住，换成主题蓝
static func _face(i: int) -> Color:
	return VK.realm_col(i).darkened(0.05) if i > 0 else VK.ACCENT


static func _ink(i: int) -> Color:
	return K.INK if _face(i).get_luminance() > 0.52 else Color.WHITE


func note() -> String:
	var r := int(s["realm"])
	if bool(s["top"]):
		return "到顶了，往下看全是你走过的"
	if r >= Prog.REALMS - 1:
		return "最后一段了，再练 %d 级到顶" % (Prog.MAX_LV - int(s["lv"]))
	return "再升 %d 级，就是%s" % [_first(r + 1) - int(s["lv"]), str(Realm.LIST[r + 1]["name"])]


func has_back() -> bool:
	return true


func keep() -> Dictionary:
	return {"sel": _sel}


# ====================================================================
# 摆
# ====================================================================

func build(arg: Dictionary) -> void:
	_read()
	_sel = clampi(int(arg.get("sel", s["realm"])), 0, Prog.REALMS - 1)
	_bw = 480.0 + inset + (size.x - 1600.0 - inset * 2.0) * 0.2
	_x0 = _bw + 28.0
	var w := size.x - maxf(inset, 28.0) - _x0
	_sw = clampf(w * 0.37, 390.0, 440.0)
	_tw = floorf((w - _sw - GAP * float(Prog.REALMS - 1)) / float(Prog.REALMS))
	_right = _group()
	_left = _group()
	# 色块压着纸的那边是圆角，纸多铺一截垫在圆角底下
	add(_paint_sky, Rect2(_bw - K.SHEET, 0.0, size.x - _bw + K.SHEET, size.y - _gh), _right)
	var ground := size.y - _gh
	# 从别的屏切过来是一帧画一块，照这个先后：先是两边的大块，再是楼
	_slab = _new_slab()
	_me = add(_paint_me, Rect2(inset + 24.0, size.y - 188.0, _bw - inset - 48.0, 164.0), _left)
	add(_paint_road, Rect2(_bw - K.SHEET, ground, size.x - _bw + K.SHEET, _gh), _right)
	var tall := ground - _tw - PIN - 22.0
	var low := maxf(310.0, tall * 0.6)
	for i in Prog.REALMS:
		var h := roundf(lerpf(low, tall, float(i) / float(Prog.REALMS - 1)))
		var c := add(_paint_tower, Rect2(_tower_x(i), ground - h, _tw, h), _right)
		c.i = i
		c.pivot_offset = Vector2(_tw * 0.5, h)
		_towers.append(c)
		_tops.append(_sub(_paint_top, Rect2(0.0, -_tw - 4.0, _tw, _tw), c, i))
		if i == Prog.REALMS - 1:
			_tops[i].material = _gold()
		_pins.append(_sub(_paint_pin, Rect2((_tw - 64.0) * 0.5, -_tw - 6.0 - PIN, 64.0, PIN), c, i))
		_pins[i].pivot_offset = Vector2(32.0, PIN)
		_pins[i].visible = i == int(s["realm"])
	_sign = _new_sign()


func _group() -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## 挂在别的格子上、自己不用点的一块
func _sub(paint: Callable, r: Rect2, to: Cell, i: int) -> Cell:
	var c := Cell.new()
	c.paint = paint
	c.i = i
	c.position = r.position
	c.home = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	to.add_child(c)
	return c


static func _gold() -> ShaderMaterial:
	if _gild == null:
		_gild = ShaderMaterial.new()
		_gild.shader = Shader.new()
		_gild.shader.code = GILD
	return _gild


## 第 i 栋从哪儿开始：看着的那栋右边给牌子让出地方
func _tower_x(i: int) -> float:
	return _x0 + (_tw + GAP) * float(i) + (_sw if i > _sel else 0.0)


## 牌子和那栋楼同一个颜色，站在它脚边，连成一栋；垫在后面几栋楼底下
func _new_sign() -> Cell:
	var rows := _rows(_sel)
	var h := HEAD + LINE * float(rows.size()) - 10.0
	var c := add(_paint_sign, Rect2(_tower_x(_sel) + _tw - 1.0, size.y - _gh - h, _sw - GAP + 1.0, h), _right)
	c.i = _sel
	c.e = rows
	c.pivot_offset = Vector2(0.0, h)
	_right.move_child(c, 1)
	return c


## 牌子上一行行写什么：[几级（和上一行同一级就是 0）, 字]。一行能放几个名字放几个，不把名字拆成两行
func _rows(i: int) -> Array:
	var out: Array = []
	for g: Array in _gives(i):
		var line := ""
		var lv := int(g[0])
		for nm: String in g[1]:
			if line != "" and K.width(line + "、" + nm, 24) > _sw - GAP - TEXT_X - 16.0:
				out.append([lv, line])
				line = ""
				lv = 0
			line += ("、" if line != "" else "") + nm
		out.append([lv, line])
	return out


func _new_slab() -> Cell:
	var c := add(_paint_slab, Rect2(0.0, 0.0, _bw, size.y), _left)
	c.i = _sel
	_left.move_child(c, 0 if _slab == null else 1)
	var r := _spot()
	_shade = _sub(_paint_shade, Rect2(r.position + Vector2(-10.0, 12.0), r.size), c, _sel)
	_big = _sub(_paint_big, r, c, _sel)
	_shade.turn = TILT
	_big.turn = TILT
	if _sel == Prog.REALMS - 1:
		_big.material = _gold()
	return c


## 大徽记放哪儿：名字上头那一块的正中
func _spot() -> Rect2:
	var d := minf(size.y - 372.0, _bw - inset - 110.0)
	return Rect2(inset + (_bw - inset - d) * 0.5, (size.y - 336.0 - d) * 0.5, d, d)


# ====================================================================
# 动
# ====================================================================

func enter(_dir: int, wait := 0.0) -> void:
	M.from(_left, Vector2(-_bw, 0.0), 0.24, wait)
	M.from(_right, Vector2(size.x - _bw, 0.0), 0.22, wait)
	for i in _towers.size():
		var t := wait + 0.08 + 0.02 * float(i)
		M.pop(_towers[i], Vector2(1.0, 0.0), 0.2, t)
		M.pop(_tops[i], Vector2.ZERO, 0.14, t + 0.1)
		M.pop(_pins[i], Vector2.ZERO, 0.14, t + 0.12)
	_slam(wait + 0.18)
	M.pop(_sign, Vector2(0.0, 1.0), 0.18, wait + 0.3)


## 徽记砸下来
func _slam(wait: float) -> void:
	M.pop(_big, Vector2(1.7, 1.7), 0.2, wait, false)
	M.show(_big, 0.05, wait)
	M.show(_shade, 0.08, wait + 0.12)
	_big.turn = 0.16
	M.tw(_big).tween_property(_big, "turn", TILT, 0.26).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func _pick(i: int) -> void:
	if i == _sel:
		return
	var up := 1.0 if i > _sel else -1.0
	var from: Array = _towers.map(func(c: Cell) -> float: return c.position.x + c.slip.x)
	for c: Cell in [_towers[_sel], _towers[i]]:
		c.queue_redraw()
	_sel = i
	for j in _towers.size():
		var c := _towers[j]
		var x := _tower_x(j)
		if x == c.position.x and c.slip.x == 0.0:
			continue
		c.position.x = x
		c.home = c.position
		M.from(c, Vector2(float(from[j]) - x, 0.0), 0.24)
	_drop(_sign, 0.0)
	_sign = _new_sign()
	M.pop(_sign, Vector2(0.0, 1.0), 0.2, 0.08)
	_drop(_slab, 0.28)
	_slab = _new_slab()
	M.from(_slab, Vector2(0.0, size.y * up), 0.26)
	_slam(0.1)
	M.pop(_tops[i], Vector2(1.3, 1.3), 0.26)
	Sfx.play("ui_tab", -8.0, 1.0 + 0.03 * float(i))


func _drop(c: Cell, secs: float) -> void:
	cells.erase(c)
	if secs > 0.0:
		M.after(c, secs, c.queue_free)
	else:
		c.queue_free()


func sync(_r: Dictionary) -> void:
	var was := s
	_read()
	if was["realm"] != s["realm"]:
		for i in _pins.size():
			_pins[i].visible = i == int(s["realm"])
		if _sel == int(was["realm"]):
			_pick(int(s["realm"]))
	redraw()


func tap(id: String, _p: Vector2) -> bool:
	var p := id.split(":")
	if p[0] != "rank":
		return false
	_pick(int(p[1]))
	return true


func hover(id: String) -> void:
	var c: Cell = null
	if id.begins_with("rank:") and int(page.call("hot", id)) == 2:      # 页眉的返回、叉也会报过来
		c = _me if id == _mine() else _towers[int(id.get_slice(":", 1))]
	if c == _pressed:
		return
	for q: Cell in [_pressed, c]:
		if q != null:
			M.press(q, q == c)
	_pressed = c


## 点自己的黑牌子，回到自己那一段
func _mine() -> String:
	return "rank:%d:me" % int(s["realm"])


# ====================================================================
# 画
# ====================================================================

static func _badge(i: int) -> Texture2D:
	return VKMeta.realm_tex(mini(i, Prog.REALMS - 2))


func _paint_slab(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var col := _face(c.i)
	var ink := _ink(c.i)
	var rim := Cap.rr4(Rect2(Vector2.ZERO, sz), 0.0, K.SHEET, K.SHEET, 0.0)
	pen.poly(rim, col)
	# 徽记背后一颗大四角星，尖角出了边就裁掉
	var o := _spot().get_center()
	var star := PackedVector2Array()
	for i in 8:
		star.append(o + Vector2.from_angle(TILT + TAU * float(i) / 8.0) * sz.y * (0.6 if i % 2 == 0 else 0.17))
	for p: PackedVector2Array in Geometry2D.intersect_polygons(star, rim):
		pen.poly(p, Color(1, 1, 1, 0.16))
	var x := inset + 32.0
	var y := sz.y - 290.0
	var nm := str(Realm.LIST[c.i]["name"])
	K.flat(pen, nm, x, y, 88, ink, 0, VK.big(Cap.font(), nm))
	# 还没到的写差几级，走过的和正在走的不用说
	var r := int(s["realm"])
	var a := K.flat(pen, "%d～%d 级" % [_first(c.i), _first(c.i + 1) - 1], x + 2.0, y + 66.0, 24, ink)
	if c.i > r:
		var t := "还差 %d 级" % (_first(c.i) - int(s["lv"]))
		K.tag(pen, Vector2(x + a + 26.0 + K.width(t, 20) * 0.5 + 12.0, y + 66.0), t, 20)


## 天：远处一排楼的影子，比纸只深一点
func _paint_sky(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), PAPER)
	var w := (sz.x - K.SHEET) / float(FAR.size())
	for i in FAR.size():
		var h := sz.y * float(FAR[i])
		K.soft4(pen, Rect2(K.SHEET + w * float(i), sz.y - h, w, h), K.PRINT_L, K.SHEET, K.SHEET, 0.0, 0.0)


func _paint_shade(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	pen.draw_texture_rect(_badge(c.i), Rect2(Vector2.ZERO, sz), false, Color(0.0, 0.0, 0.05, 0.3))


func _paint_big(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	pen.draw_texture_rect(_badge(c.i), Rect2(Vector2.ZERO, sz), false)


func _paint_me(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	K.soft(pen, Rect2(Vector2.ZERO, sz), K.BLACK)
	var x := 24.0
	var w := sz.x - x * 2.0
	var top := bool(s["top"])
	var a := K.flat(pen, str(s["lv"]), x, 42.0, 56, Color.WHITE, 0, VK.big(Cap.font(), "0123456789"))
	K.flat(pen, "级", x + a + 8.0, 50.0, 24)
	if top:
		K.flat(pen, "到顶了", x + w, 48.0, 24, K.GO, 2)
	else:
		K.fit(pen, "还差 %s 经验" % NumFmt.fmt(float(s["left"])), x + w, 48.0, 22, w - a - 60.0, K.TXT_SUB, 2)
	var bar := Rect2(x, 84.0, w, 14.0)
	pen.poly(Cap.rr(bar, 7.0), Color(1, 1, 1, 0.16))
	pen.poly(Cap.rr(Rect2(bar.position, Vector2(maxf(w * float(s["k"]), 14.0), 14.0)), 7.0), K.ACC)
	K.fit(pen, str(s["next"]), x, 131.0, 22, w)
	c.hits.append([_mine(), Rect2(Vector2.ZERO, sz)])


func _paint_tower(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var on := c.i == _sel
	var r := int(s["realm"])
	var face := _face(c.i) if on else (K.STAGE if c.i <= r else GHOST)
	var ink := _ink(c.i) if on else (Color.WHITE if c.i <= r else K.INK_SUB)
	K.soft4(pen, Rect2(Vector2.ZERO, sz), face, K.SOFT, K.SOFT, 0.0, 0.0)
	# 窗：从下往上、从左往右，一扇是一级
	var lit := clampi(int(s["lv"]) - c.i * Prog.LV_PER_REALM, 0, Prog.LV_PER_REALM)
	var floors := Prog.LV_PER_REALM / 2
	var o := Vector2(11.0, 14.0)
	var g := Vector2((sz.x - o.x * 2.0 + 7.0) * 0.5, (sz.y - o.y - 50.0) / float(floors))
	for k in Prog.LV_PER_REALM:
		var q := Rect2(o + g * Vector2(k % 2, floors - 1 - k / 2), g - Vector2(7.0, 8.0))
		pen.poly(Cap.rr(q, 5.0), (Color.WHITE if on else K.ACC_L) if k < lit else Color(K.INK if on else ink, 0.2))
	var t := "%d 级" % _first(c.i)
	if on:
		var q := Rect2(6.0, sz.y - 40.0, sz.x - 12.0, 30.0)
		pen.poly(Cap.rr(q.grow(3.0), 999.0), K.BLACK)
		pen.poly(Cap.rr(q, 999.0), K.GO)
	K.fit(pen, t, sz.x * 0.5, sz.y - 25.0, 20, sz.x - 12.0, K.INK if on else ink, 1)
	c.hits.append(["rank:%d" % c.i, Rect2(-GAP * 0.5, -sz.x, sz.x + GAP, sz.y + sz.x)])


func _paint_top(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	pen.draw_texture_rect(_badge(c.i), Rect2(Vector2.ZERO, sz), false, Color.WHITE if c.i <= int(s["realm"]) else Color(0.62, 0.66, 0.76, 0.6))


func _paint_pin(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	var m := sz.x * 0.5
	pen.poly(PackedVector2Array([Vector2(m - 9.0, sz.y - 14.0), Vector2(m + 9.0, sz.y - 14.0), Vector2(m, sz.y - 2.0)]), K.ACC)
	pen.poly(Cap.rr(Rect2(0.0, 0.0, sz.x, sz.y - 12.0), 999.0), K.ACC)
	K.flat(pen, "你", m, (sz.y - 12.0) * 0.5, 22, Color.WHITE, 1)


func _paint_sign(pen: HK.Pen, sz: Vector2, c: Cell) -> void:
	var ink := _ink(c.i)
	K.soft4(pen, Rect2(Vector2.ZERO, sz), _face(c.i), 0.0, K.SOFT, 0.0, 0.0)
	var v := str(int(Realm.LIST[c.i]["speed"]))
	K.flat(pen, "飞行", 22.0, 34.0, 24, ink)
	var x := 20.0 + K.flat(pen, v, 20.0, 92.0, 96, ink, 0, VK.big(Cap.slant(), v))
	K.flat(pen, "米/秒", x + 14.0, 112.0, 24, ink)
	var rows: Array = c.e
	for i in rows.size():
		var y := HEAD + LINE * float(i)
		var lv := int(rows[i][0])
		if lv > 0:
			var q := Rect2(18.0, y - 16.0, 76.0, 32.0)
			var got := lv <= int(s["lv"])
			pen.poly(Cap.rr(q, 999.0), K.BLACK)
			if not got:
				pen.poly(Cap.rr(q.grow(-2.0), 999.0), _face(c.i))
			K.fit(pen, "%d 级" % lv, q.get_center().x, y, 20, 66.0, Color.WHITE if got else ink, 1)
		K.flat(pen, str(rows[i][1]), TEXT_X, y, 24, ink)


func _paint_road(pen: HK.Pen, sz: Vector2, _c: Cell) -> void:
	K.box(pen, Rect2(Vector2.ZERO, sz), K.PANEL)
	var x := K.SHEET + 28.0
	var w := sz.x - x - maxf(inset, 28.0)
	var wide: Array = (s["road"] as Array).map(func(e: Array) -> float: return maxf(K.width(str(e[0]), 22), K.width(str(e[1]), 34)))
	var gap := (w - float(wide.reduce(func(a: float, b: float) -> float: return a + b))) / float(wide.size() - 1)
	for i in wide.size():
		var e: Array = s["road"][i]
		K.flat(pen, str(e[0]), x, 28.0, 22, K.TXT_SUB)
		K.flat(pen, str(e[1]), x, 65.0, 34)
		x += float(wide[i]) + gap

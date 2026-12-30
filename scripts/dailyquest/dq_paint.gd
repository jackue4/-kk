extends RefCounted
## QUEST-01 任务页的静态画法：每日竖卡、每周 / 活动横行、里程碑、活动主题图、奖励小签。
## 全部画进 hud_pen 的 Pen，一个控件一次提交；点击范围写进 hits（[编号, 矩形]，控件本地坐标）。
## 三种状态三种底：没做完 = 暗卡，能领 = 浅灰纸（一眼看见），领过 = 压暗打勾。规范 docs/10。故意不写 class_name。

const Cap := preload("res://scripts/vivid/cap.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const Glyph := preload("res://scripts/dailyquest/dq_glyph.gd")
const SlimBar := preload("res://scripts/vivid/slim_bar.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Txt := preload("res://scripts/dailyquest/dq_text.gd")

const CARD := Color("2b2b2f")
const CARD_DONE := Color("1c1c1f")
const WELL := Color("141416")
const GONE := Color("7b7b80")      # 领过的：实色灰，图标叠着画才不会透出接缝
const GONE_SUB := Color("5e5e63")
const TRACK := Color(1, 1, 1, 0.1)
const TRACK_L := Color(0, 0, 0, 0.13)


static func num(v: int) -> String:
	return VK.fmt_int(v)


## 图标压在圆底上
static func icon(pen: HK.Pen, nm: String, c: Vector2, s: float, col: Color, cut: Color) -> void:
	Glyph.paint(pen, nm, c, s, col, cut)


## 星钻 / 信用点 + 数字，返回占了多宽。x 是左缘
static func coin(pen: HK.Pen, kind: String, x: float, y: float, s: float, txt: String, fs: int, col: Color, a := 1.0) -> float:
	pen.icon(UiStyle.icon(kind), Vector2(x + s * 0.5, y), s, Color(1, 1, 1, a))
	return s + 6.0 + Cap.flat(pen, txt, x + s + 6.0, y, fs, Color(col, col.a * a))


static func coin_w(s: float, txt: String, fs: int) -> float:
	return s + 6.0 + VK.text_w(Cap.font(), txt, fs)


## 任务给的三样，按回执 [星钻, 信用点, 觉醒碎片] 的顺序
const KINDS: Array[String] = ["star_diamond", "lingshi", "awaken_shard"]


## 一组奖励居中（align 1）或靠左（0）、靠右（2）
static func gains(pen: HK.Pen, gain: Array, x: float, y: float, s: float, fs: int, col: Color, align := 0, a := 1.0) -> float:
	var parts: Array[Array] = []
	for i in gain.size():
		if int(gain[i]) > 0:
			parts.append([KINDS[i], num(int(gain[i]))])
	var w := 0.0
	for p: Array in parts:
		w += coin_w(s, str(p[1]), fs) + 18.0
	w = maxf(w - 18.0, 0.0)
	var at := x if align == 0 else (x - w * 0.5 if align == 1 else x - w)
	for p: Array in parts:
		at += coin(pen, str(p[0]), at, y, s, str(p[1]), fs, col, a) + 18.0
	return w


## 浅纸上的主按钮：黑胶囊白字。一屏的蓝只留给底下的「全部领取」
static func ink_button(pen: HK.Pen, r: Rect2, s: String, fs: int, down: bool) -> void:
	pen.poly(Cap.rr(r, 999.0), Color("3a3a40") if down else Cap.PLATE)
	Cap.flat(pen, s, r.get_center().x, r.get_center().y, fs, Cap.TXT, 1)


static func bar(pen: HK.Pen, r: Rect2, k: float, light: bool, gone := false) -> void:
	SlimBar.paint(pen, r, {"k": k, "col": Color("4a4a50") if gone else VK.ACCENT, "col2": Color("4a4a50") if gone else (VK.ACCENT if light else VK.LIME), "tips": false, "gloss": false,
			"track": Color("c4c4c4") if light else Color("0f0f11"), "edge": Color(0, 0, 0, 0.0 if light else 0.35)})


# ---------------------------------------------------------------- 每日竖卡
## k = 圈画到多少（动画用），chk = 打勾的大小（0~1，动画用），o：hover / down（按着的编号）/ wait（正在领）
static func daily(pen: HK.Pen, sz: Vector2, e: Dictionary, k: float, chk: float, o: Dictionary, hits: Array) -> void:
	var st := int(e["st"])
	var ready := st == 1
	var gone := st == 2
	var r := Rect2(Vector2.ZERO, sz)
	var cx := sz.x * 0.5
	pen.poly(Cap.rr(r.grow(4.0), 38.0), VK.ACCENT if ready else Color(Cap.EDGE, 0.55))
	pen.poly(Cap.rr(r, 34.0), Cap.PAPER if ready else (CARD_DONE if gone else CARD))
	var ink := Cap.INK if ready else (GONE if gone else Cap.TXT)
	var sub := Cap.INK_SUB if ready else (GONE_SUB if gone else Cap.TXT_SUB)
	# 位置名
	Cap.flat(pen, str(Txt.SLOT.get(str(e.get("slot", "")), "")), 24.0, 34.0, 18, sub)
	# 圈：进度绕着图标走
	var c := Vector2(cx, 142.0)
	var rad := 74.0
	pen.circle(c, rad - 9.0, Color("d2d2d2") if ready else WELL)
	pen.band(c, rad - 7.0, rad + 1.0, 0.0, TAU, TRACK_L if ready else TRACK)
	if k > 0.001:
		var full := k >= 0.999
		pen.band(c, rad - 7.0, rad + 1.0, -PI * 0.5, -PI * 0.5 + TAU * minf(k, 1.0), Color(1, 1, 1, 0.22) if gone else (VK.ACCENT if ready or full else VK.LIME))
	icon(pen, str(e["icon"]), c, 70.0, ink, Color("d2d2d2") if ready else WELL)
	if chk > 0.01:
		var q := c + Vector2(53.0, 50.0)
		pen.circle(q, 22.0 * chk, Cap.PAPER if ready else (CARD_DONE if gone else CARD))
		pen.circle(q, 18.0 * chk, Color("4a4a50") if gone else VK.ACCENT)
		icon(pen, "check", q, 23.0 * chk, Color.WHITE, Color.WHITE)
	# 字
	Cap.flat(pen, str(e["title"]), cx, 250.0, VK.fit_fs(Cap.font(), str(e["title"]), 27, sz.x - 36.0, 18), ink, 1)
	_wrap(pen, str(e["goal"]), cx, 287.0, 20, sz.x - 44.0, sub)
	Cap.flat(pen, "%s/%s" % [num(int(e["have"])), num(int(e["need"]))], cx, 352.0, 24, ink if not gone else sub, 1)
	# 奖励
	var gy := 402.0
	pen.poly(Cap.rr(Rect2(20.0, gy - 23.0, sz.x - 40.0, 46.0), 999.0), Color(0, 0, 0, 0.08) if ready else Color(1, 1, 1, 0.05))
	gains(pen, e["gain"], cx, gy, 27.0, 20, ink, 1, 0.45 if gone else 1.0)
	# 底下一颗
	var b := Rect2(20.0, sz.y - 76.0, sz.x - 40.0, 56.0)
	if ready:
		ink_button(pen, b, "领取中" if bool(o.get("wait", false)) else "领取", 24, str(o.get("down", "")) == str(e["at"]))
		hits.append([str(e["at"]), b.grow(6.0)])
	elif gone:
		Cap.flat(pen, "已领取", cx, b.get_center().y, 21, sub, 1)
	elif str(e["swap"]) != "":
		var id := "swap:" + str(e["swap"])
		var dn := str(o.get("down", "")) == id
		pen.poly(Cap.rr(b, 999.0), Color(1, 1, 1, 0.16 if dn else (0.12 if str(o.get("hover", "")) == id else 0.07)))
		var w := VK.text_w(Cap.font(), "换一条", 21)
		_swap_icon(pen, Vector2(cx - w * 0.5 - 6.0, b.get_center().y), 11.0, Color(1, 1, 1, 0.85))
		Cap.flat(pen, "换一条", cx + 16.0, b.get_center().y, 21, Color(1, 1, 1, 0.85), 1)
		hits.append([id, b.grow(4.0)])
	else:
		Cap.flat(pen, "进行中", cx, b.get_center().y, 21, sub, 1)


static func _swap_icon(pen: HK.Pen, c: Vector2, r: float, col: Color) -> void:
	for i in 2:
		var a0 := PI * float(i) + 0.35
		pen.band(c, r - 1.7, r + 1.7, a0, a0 + PI - 0.95, col)
		var e := a0 + PI - 0.85
		var p := c + Vector2.from_angle(e) * r
		var t := Vector2.from_angle(e + PI * 0.5)
		var n := Vector2.from_angle(e)
		pen.poly(PackedVector2Array([p + t * 5.5, p + n * 5.0 - t * 2.0, p - n * 5.0 - t * 2.0]), col)


## 居中，放不下就折成两行（中文按字折）
static func _wrap(pen: HK.Pen, s: String, cx: float, y: float, fs: int, w: float, col: Color) -> void:
	var f := Cap.font()
	if VK.text_w(f, s, fs) <= w:
		Cap.flat(pen, s, cx, y + 12.0, fs, col, 1)
		return
	# 先在标点后面折，没有合适的标点再从中间折
	var cut := -1
	for i in range(1, s.length() - 1):
		if s[i] in ["、", "，"] and VK.text_w(f, s.substr(0, i + 1), fs) <= w and VK.text_w(f, s.substr(i + 1), fs) <= w:
			cut = i + 1
	if cut < 0:
		cut = ceili(float(s.length()) * 0.5)
		while cut < s.length() - 1 and VK.text_w(f, s.substr(0, cut + 1), fs) <= w and VK.text_w(f, s.substr(cut), fs) > w:
			cut += 1
	Cap.flat(pen, s.substr(0, cut), cx, y, fs, col, 1)
	Cap.flat(pen, s.substr(cut), cx, y + 27.0, VK.fit_fs(f, s.substr(cut), fs, w, 14), col, 1)


# ---------------------------------------------------------------- 横行（每周、活动）
static func row(pen: HK.Pen, sz: Vector2, e: Dictionary, k: float, chk: float, o: Dictionary, hits: Array) -> void:
	var st := int(e["st"])
	var ready := st == 1
	var gone := st == 2
	var r := Rect2(Vector2.ZERO, sz)
	var h := sz.y
	var my := h * 0.5
	pen.poly(Cap.rr4(r.grow(3.0), 25.0, h * 0.5 + 3.0, h * 0.5 + 3.0, 25.0), VK.ACCENT if ready else Color(Cap.EDGE, 0.55))
	pen.poly(Cap.rr4(r, 22.0, h * 0.5, h * 0.5, 22.0), Cap.PAPER if ready else (CARD_DONE if gone else CARD))
	var ink := Cap.INK if ready else (GONE if gone else Cap.TXT)
	var sub := Cap.INK_SUB if ready else (GONE_SUB if gone else Cap.TXT_SUB)
	var c := Vector2(54.0, my)
	var face := Color("d2d2d2") if ready else WELL
	pen.circle(c, 32.0, face)
	icon(pen, str(e["icon"]), c, 40.0, ink, face)
	if chk > 0.01:
		var q := c + Vector2(25.0, 23.0)
		pen.circle(q, 16.0 * chk, Cap.PAPER if ready else (CARD_DONE if gone else CARD))
		pen.circle(q, 13.0 * chk, Color("4a4a50") if gone else VK.ACCENT)
		icon(pen, "check", q, 17.0 * chk, Color.WHITE, Color.WHITE)
	# 右边从右往左：按钮位、奖励
	var bw := 128.0
	var b := Rect2(sz.x - bw - 18.0, my - 29.0, bw, 58.0)
	if ready:
		ink_button(pen, b, "领取中" if bool(o.get("wait", false)) else "领取", 23, str(o.get("down", "")) == str(e["at"]))
		hits.append([str(e["at"]), b.grow(6.0)])
	else:
		Cap.flat(pen, "已领取" if gone else "%d%%" % floori(k * 100.0), b.get_center().x, my, 22, sub, 1)
	var gx := b.position.x - 22.0
	var gw := gains(pen, e["gain"], gx, my, 30.0, 22, ink, 2, 0.45 if gone else 1.0)
	# 左边：名字、目标、条
	var x := 104.0
	var room := gx - gw - 28.0 - x
	var goal := str(e["goal"])
	var alt: Dictionary = e["alt"]
	if not alt.is_empty():
		goal += "，或" + str(alt["goal"])
	var cnt := "%s/%s" % [num(int(e["have"])), num(int(e["need"]))]
	if not alt.is_empty() and st == 0:
		cnt += "  或  %s/%s" % [num(int(alt["have"])), num(int(alt["need"]))]
	var cw := VK.text_w(Cap.font(), cnt, 19)
	var named := str(e["title"]) != str(e["goal"])
	if named:
		var tw := Cap.flat(pen, str(e["title"]), x, my - 20.0, 25, ink)
		var left := room - tw - 16.0
		Cap.flat(pen, goal, x + tw + 16.0, my - 18.0, VK.fit_fs(Cap.font(), goal, 19, left, 13), sub)
	else:
		Cap.flat(pen, goal, x, my - 20.0, VK.fit_fs(Cap.font(), goal, 24, room, 16), ink)
	bar(pen, Rect2(x, my + 14.0, room - cw - 18.0, 10.0), k, ready, gone)
	Cap.flat(pen, cnt, x + room, my + 19.0, 19, sub, 2)


# ---------------------------------------------------------------- 一排节点（每日 5 点、活动里程碑）
## 沿一条横线的点：lit = 到了几个；labels 每点下面一行
static func dots_line(pen: HK.Pen, r: Rect2, n: int, k: float) -> void:
	bar(pen, Rect2(r.position.x, r.get_center().y - 4.0, r.size.x, 8.0), k, false)
	for i in n:
		var p := Vector2(r.position.x + r.size.x * float(i + 1) / float(n), r.get_center().y)
		var on := k * float(n) >= float(i + 1) - 0.01
		pen.circle(p, 13.0, Color(Cap.EDGE, 0.7))
		pen.circle(p, 10.5, VK.ACCENT if on else Color("3c3c41"))
		if on:
			icon(pen, "check", p, 14.0, Color.WHITE, Color.WHITE)


# ---------------------------------------------------------------- 活动主题图
## 每期一张原创插画（原图和出图用的话在 _tasks/dailyquest/raw）。值是压在题名底下的那层颜色，取自各图自己的暗部
const ART := {"winter": Color("131c44"), "seaside": Color("022c36"), "crossing": Color("182631"), "festival": Color("0c0b18")}


## 用到哪期才读哪期，没有图就返回 null
static func art_tex(id: String) -> Texture2D:
	var path := "res://assets/ui/quest/event_%s.webp" % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## 圆角插画直接画到画布上，要在 pen.flush 之前调（画笔里的图形都盖在它上面）。沿边一圈渐隐，圆角不起锯齿
static func art(ci: CanvasItem, r: Rect2, tex: Texture2D, id: String) -> void:
	var base: Color = ART.get(id, Color("202636"))
	var rim := Cap.rr(r.grow(-0.5), 30.0)
	var far := Cap.rr(r.grow(0.5), 31.0)
	var n := rim.size()
	var pts := PackedVector2Array([r.get_center()])
	pts.append_array(rim)
	pts.append_array(far)
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	var fill := Color.WHITE if tex != null else base
	for i in pts.size():
		uv.append((pts[i] - r.position) / r.size)
		cols.append(fill if i <= n else Color(fill, 0.0))
	var idx := PackedInt32Array()
	for i in n:
		var a := 1 + i
		var b := 1 + (i + 1) % n
		idx.append_array([0, a, b, a, a + n, b + n, a, b + n, b])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols, uv, PackedInt32Array(), PackedFloat32Array(), tex.get_rid() if tex != null else RID())


## 题名底下压暗，颜色跟着图走
static func art_shade(pen: HK.Pen, r: Rect2, id: String) -> void:
	var c: Color = ART.get(id, Color("202636"))
	var y0 := r.position.y + r.size.y * 0.56
	var y1 := r.position.y + r.size.y * 0.76
	pen.quad(Vector2(r.position.x, y0), Vector2(r.end.x, y0), Vector2(r.end.x, y1), Vector2(r.position.x, y1), Color(c, 0.0), Color(c, 0.72))
	# 不用 pen.poly：它外沿有渐隐，会和上面那块叠出一条横线
	var low := Cap.rr4(Rect2(r.position.x, y1, r.size.x, r.end.y - y1), 0.0, 0.0, 30.0, 30.0)
	var cols := PackedColorArray()
	cols.resize(low.size())
	cols.fill(Color(c, 0.72))
	pen.draw_polygon(low, cols)

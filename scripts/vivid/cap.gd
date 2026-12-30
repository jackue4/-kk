extends RefCounted
## 「圆润胶囊」界面套件（2026-12-22 用户给了 8 张参考图：「所有的游戏界面风格都要统一化，文字用圆润的富文本，带描边」）。
## 规范全文：docs/10_界面设计规范.md；样张：_tasks/vivid/cap_gallery.gd。
## 三句话：黑胶囊 / 浅灰纸两种底 + 一个强调色（主题蓝，负责人 12-22 定：不要粉色）；字一律圆润粗体，压在画面上的带深色描边；形状只有胶囊、圆角卡、圆形三种。
## 这里只放静态画法和字体、配色；全部画进 hud_pen 的 Pen（一个画布一次绘制调用），画完自己 pen.flush(画布)。
## 会动的：倒计时 cap_timer.gd。进度条仍用 slim_bar.gd（12-17 定的圆润描边细条，和这套一致）。
## 故意不写 class_name：const Cap := preload("res://scripts/vivid/cap.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

# ---------------------------------------------------------------- 配色（名字按用途起，别按颜色起）
const PLATE := Color("161518")          # 黑胶囊 / 暗底牌子
const PANEL := Color("212121")          # 暗面板、页脚
const ROW := Color("29292b")            # 暗面板上的一行
const PAPER := Color("e6e6e6")          # 浅色内容区
const BTN := Color("d8d8d8")            # 普通按钮的面、分段页签选中
const OFF := Color("858585")            # 不可用
const INK := Color("222224")            # 浅底上的字
const INK_SUB := Color("6b6b6f")        # 浅底上的次要字
const TXT := Color(1, 1, 1)             # 暗底 / 画面上的字
const TXT_SUB := Color("a9a9ad")        # 暗底上的次要字
const ACCENT := VK.ACCENT                # 唯一的强调色 = 主题蓝：选中、主操作、进度
const ACCENT_D := VK.ACCENT_D            # 蓝的暗面（大面积色带用它）
const HOT := VK.RED                      # 告急 / 危险（倒计时最后几秒、首领来袭）
const BADGE := Color("dc2430")          # 红点 / 感叹号角标，只干这一件事
const EDGE := Color(0.05, 0.045, 0.055) # 字和控件的深色描边

static var _slant: Font


# ---------------------------------------------------------------- 字
## 圆润粗体：正文、按钮、数字都是它（和 VK.body() 是同一份）
static func font() -> Font:
	return VK.body()


## 同一款字往右斜一点：只给页名、角色 / Boss 名、血量数字。48 号往上用 VK.big(Cap.slant(), 那句话) 拿，画进笔里，网页上才不现算
static func slant() -> Font:
	if _slant == null:
		var fv := FontVariation.new()
		fv.base_font = font()
		fv.variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
		_slant = fv
	return _slant


## 描边粗细（Godot 的 outline_size）：跟着字号走，小字不糊、大字不飘
static func ow(fs: int) -> int:
	return clampi(roundi(float(fs) * 0.26), 4, 14)


## 压在画面 / 半透牌子上的字：白字 + 深描边
static func text(pen: Object, s: String, x: float, y: float, fs: int, col := TXT, align := 0, f: Font = null) -> float:
	return pen.text(f if f != null else font(), s, x, y, fs, col, align, ow(fs), Color(EDGE, col.a))


## 实心面（浅灰纸、按钮、不透明暗面板）上的字：不描边
static func flat(pen: Object, s: String, x: float, y: float, fs: int, col := INK, align := 0, f: Font = null) -> float:
	return pen.text(f if f != null else font(), s, x, y, fs, col, align)


# ---------------------------------------------------------------- 形状
## 圆角矩形；rad 超过半高就是胶囊。分段数跟着半径走，大圆角不露折线
static func rr(r: Rect2, rad: float) -> PackedVector2Array:
	return VK.rr(r, rad)


## 四个角分别给半径（左上、右上、右下、左下）：暗列表行左小右大
static func rr4(r: Rect2, tl: float, tr: float, br: float, bl: float) -> PackedVector2Array:
	return VK.rr4(r, tl, tr, br, bl)


## 黑胶囊（倒计时、等级牌、页名、提示）：半透黑外圈 + 近黑的面。面不全透，压在亮天空上字也清楚
static func pill(pen: Object, r: Rect2, a := 1.0, face := 0.86, rad := 999.0) -> void:
	var g := clampf(r.size.y * 0.075, 2.0, 5.0)
	pen.poly(rr(r.grow(g), rad + g), Color(EDGE, 0.34 * a))
	pen.poly(rr(r, rad), Color(PLATE, face * a))


## 实心小胶囊标签（「BOSS」「新」）
static func tag(pen: Object, r: Rect2, s: String, fs: int, bg := ACCENT, a := 1.0) -> void:
	pen.poly(rr(r, 999.0), Color(bg, a))
	flat(pen, s, r.get_center().x, r.get_center().y, fs, Color(TXT, a), 1, slant())


## 浅纸卡（弹窗、教学、图鉴类）：深描边 + 浅灰纸 + 底下一截深色页脚；back = 背后错开露一条暗蓝
static func card(pen: Object, r: Rect2, foot_h := 0.0, rad := 44.0, back := true) -> void:
	if back:
		pen.poly(rr(Rect2(r.position + Vector2(24.0, -12.0), r.size), rad + 4.0), ACCENT_D)
	pen.poly(rr(r.grow(7.0), rad + 6.0), EDGE)
	if foot_h <= 0.0:
		pen.poly(rr(r, rad), PAPER)
		return
	pen.poly(rr(r, rad), PANEL)
	pen.poly(rr4(Rect2(r.position, r.size - Vector2(0.0, foot_h)), rad, rad, 0.0, 0.0), PAPER)


## 按钮：kind = "main" 主题蓝实底主操作（一屏最多一颗）/ "normal" 浅灰 / "off" 不可用。扁平，不要釉面和厚底座
static func button(pen: Object, r: Rect2, s: String, fs: int, kind := "normal", down := false) -> void:
	var c := r.get_center()
	pen.poly(rr(r.grow(5.0), 999.0), Color(EDGE, 0.42))
	if kind == "main":
		pen.poly(rr(r, 999.0), ACCENT_D if down else ACCENT)
		flat(pen, s, c.x, c.y, fs, TXT, 1)
		return
	pen.poly(rr(r, 999.0), OFF if kind == "off" else (Color("bdbdbd") if down else BTN))
	flat(pen, s, c.x, c.y, fs, Color("4c4c50") if kind == "off" else INK, 1)


## 圆形按钮的底（关闭、搜索、收藏）；lit = 浅色面
static func disc(pen: Object, c: Vector2, rad: float, lit := false) -> void:
	pen.circle(c, rad + 5.0, Color(EDGE, 0.42))
	pen.circle(c, rad, BTN if lit else PLATE)
	if not lit:
		pen.band(c, rad - 2.0, rad, 0.0, TAU, Color(1, 1, 1, 0.16))


static func close_x(pen: Object, c: Vector2, rad: float) -> void:
	disc(pen, c, rad)
	var d := rad * 0.3
	pen.draw_line(c + Vector2(-d, -d), c + Vector2(d, d), TXT, 4.0)
	pen.draw_line(c + Vector2(d, -d), c + Vector2(-d, d), TXT, 4.0)


## 左上角页名：圆底图标位 + 黑胶囊 + 斜体白字。返回图标圆心，图标由调用方画
static func header(pen: Object, pos: Vector2, s: String, h := 60.0, w := 240.0) -> Vector2:
	pill(pen, Rect2(pos, Vector2(w, h)))
	var c := pos + Vector2(h * 0.5, h * 0.5)
	pen.band(c, h * 0.5 - 2.5, h * 0.5, 0.0, TAU, Color(1, 1, 1, 0.18))
	flat(pen, s, pos.x + h + 18.0, c.y, int(h * 0.46), TXT, 0, slant())
	return c


## 角标：红圆 + 一个字（「!」「新」）
static func badge(pen: Object, c: Vector2, s := "!", rad := 14.0) -> void:
	pen.circle(c, rad + 2.0, Color(EDGE, 0.5))
	pen.circle(c, rad, BADGE)
	flat(pen, s, c.x, c.y, int(rad * 1.35), TXT, 1)


## 暗列表行：左边小圆角、右边半圆；选中 = 整圈蓝边 + 左侧蓝柱
static func row(pen: Object, r: Rect2, sel := false) -> void:
	var rad := r.size.y * 0.5
	if sel:
		pen.poly(rr4(r.grow(4.0), 14.0, rad + 4.0, rad + 4.0, 14.0), ACCENT)
		pen.poly(rr4(Rect2(r.position + Vector2(12.0, 0.0), r.size - Vector2(12.0, 0.0)), 8.0, rad, rad, 8.0), Color("363638"))
		return
	pen.poly(rr4(r.grow(3.0), 13.0, rad + 3.0, rad + 3.0, 13.0), Color(EDGE, 0.55))
	pen.poly(rr4(r, 10.0, rad, rad, 10.0), ROW)


## 浅底列表行（胶囊）；选中 = 黑底 + 蓝边
static func row_light(pen: Object, r: Rect2, sel := false) -> void:
	if sel:
		pen.poly(rr(r.grow(3.0), 999.0), EDGE)
		pen.poly(rr(r, 999.0), ACCENT)
		pen.poly(rr(Rect2(r.position + Vector2(26.0, 3.0), r.size - Vector2(29.0, 6.0)), 999.0), PLATE)
		return
	pen.poly(rr(r, 999.0), Color("a8a8a8"))
	pen.poly(rr(Rect2(r.position + Vector2(26.0, 3.0), r.size - Vector2(29.0, 6.0)), 999.0), Color("dedede"))


## 两段 / 多段切换：黑槽里一颗浅灰胶囊
static func segments(pen: Object, r: Rect2, items: Array[String], sel: int, fs: int) -> void:
	pen.poly(rr(r, 999.0), Color("0e0e0f"))
	var w := r.size.x / float(maxi(items.size(), 1))
	for i in items.size():
		var q := Rect2(r.position + Vector2(w * float(i), 0.0), Vector2(w, r.size.y))
		if i == sel:
			pen.poly(rr(q, 999.0), BTN)
		flat(pen, items[i], q.get_center().x, q.get_center().y, fs, INK if i == sel else TXT_SUB, 1)


## 属性行：名字靠左、数值靠右
static func stat(pen: Object, r: Rect2, k: String, v: String, fs: int) -> void:
	pen.poly(rr(r, 8.0), Color(1, 1, 1, 0.055))
	flat(pen, k, r.position.x + 14.0, r.get_center().y, fs, TXT_SUB)
	flat(pen, v, r.end.x - 14.0, r.get_center().y, fs, TXT_SUB.lightened(0.3), 2)


## 翻页小点
static func pages(pen: Object, c: Vector2, n: int, cur: int, step := 28.0) -> void:
	for i in n:
		var p := c + Vector2((float(i) - float(n - 1) * 0.5) * step, 0.0)
		pen.band(p, 9.0, 11.0, 0.0, TAU, Color(1, 1, 1, 0.55 if i == cur else 0.22))
		if i == cur:
			pen.circle(p, 7.0, TXT)

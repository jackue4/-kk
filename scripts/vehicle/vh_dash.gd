extends RefCounted
## VS-01 载具 · 数字仪表盘（2026-12-17 负责人：「进入载具后底部的血条蓝条经验条换成数字仪表盘，展示当前速度，高级、简约」；
## 同日：「飞行载具也要复用一样的仪表盘，老的那套代码删掉，接入通用的接口」）。车（vh_hud.gd）和飞行器（va_hud.gd）共用。
## 开着载具时占住底部正中玩家状态条（player_plate.BOT_SIZE 600×92）的那一块，状态条由 vh_ctl._combat_hud 压透明；手机 / 电脑同一个位置，
## 所以不会多压触屏键。版式（局内 = 暗底，晴空漫画圆润层：圆角深色玻璃片 + 白 0.14 细边 + 软影，白字）：
##   左翼：一枚方块签（车 = 挡位，过红线变粉；飞行器 = 模式：悬停 / 巡航 / 推进 …）+ 一排由矮到高的刻度（车 = 转速；飞行器 = 离地高度）
##   正中：三位等宽速度大字，前面补的 0 压得很淡（087）+ 单位
##   右翼：一根胶囊条（车 = 蓝氮；飞行器 = 推进罐）+ 可选的几格小块（车 = 漂移攒的金氮）
##   上方：可选一行字（车 = 漂移米数）
##
## 通用接口：调用方每次重画填一张表 st 交给 draw()，不填的键用默认值（见 _DEF）：
##   v 速度（km/h）· unit 单位字 · hot 是否「加力」中（速度字 / 刻度 / 顶边小条换成 hot_col）· hot_col
##   badge 方块里的字 · badge_col 方块底色（alpha = 0 → 默认玻璃色）
##   meter 刻度 0~1 · meter_lbl 刻度左上的英文小字 · meter_txt 刻度右上的数（可空）· meter_dir 升 1 / 降 -1 / 0（数字旁一枚小三角）
##   meter_red 从哪儿起是红区（> 1 = 没有）· meter_col 亮格颜色
##   bar 胶囊条 0~1 · bar_lbl · bar_txt（右上，空 = 写百分比）· bar_col · bar_blink 条闪（锁住）· deny 0~1 轨道泛红
##   chips 几格小块攒了多少（< 0 = 不画小块，条往下挪到中间）· chip_n · pulse / pulse_i 刚满一格鼓一下
##   top_txt 上方一行字 · top_a 它的不透明度 · top_col
## 位置：place(视口大小, 出现进度 0~1) 给中心点（从下面滑上来）。全部画进调用方那支笔（scripts/vivid/hud_pen.gd），一次绘制调用。
## 故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const HK := preload("res://scripts/vivid/hud_pen.gd")
const NITRO := Color("38c6ff")      # 和氮气火焰 / 推进尾焰同色
const GOLD := Color("ffc933")
const W := 600.0
const H := 92.0
const RAD := 24.0
const FACE := Color(0.045, 0.052, 0.085, 0.70)
const SEG := 20                     # 刻度格数
const _DEF := {
	"v": 0.0, "unit": "KM/H", "hot": false, "hot_col": NITRO,
	"badge": "", "badge_col": Color(1, 1, 1, 0.0),
	"meter": 0.0, "meter_lbl": "", "meter_txt": "", "meter_dir": 0, "meter_red": 0.84, "meter_col": Color.WHITE,
	"bar": 0.0, "bar_lbl": "", "bar_txt": "", "bar_col": NITRO, "bar_blink": false, "deny": 0.0,
	"chips": -1.0, "chip_n": 3, "pulse": 0.0, "pulse_i": 0,
	"top_txt": "", "top_a": 0.0, "top_col": GOLD,
}


## 仪表盘中心：底部正中，e = 出现进度（缓动后），没出现完时往下沉
static func place(vs: Vector2, e: float) -> Vector2:
	return Vector2(roundf(vs.x * 0.5), vs.y - H * 0.5 - 8.0 + (1.0 - e) * 60.0)


## 圆角矩形的顶点（顺时针）；seg = 每个角几段
static func rrect(r: Rect2, rad: float, seg := 6) -> PackedVector2Array:
	var p := PackedVector2Array()
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
			Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for k in 4:
		var a0 := -PI * 0.5 + PI * 0.5 * float(k)
		for i in seg + 1:
			var a := a0 + PI * 0.5 * float(i) / float(seg)
			p.append((cs[k] as Vector2) + Vector2(cos(a), sin(a)) * rad)
	return p


## 胶囊条：轨道 + 从左往右填 f
static func _capsule(p: HK.Pen, r: Rect2, f: float, track: Color, col: Color) -> void:
	var rad := r.size.y * 0.5
	p.poly(rrect(r, rad, 4), track)
	if f > 0.01:
		var w := maxf(r.size.x * clampf(f, 0.0, 1.0), r.size.y)
		p.poly(rrect(Rect2(r.position, Vector2(w, r.size.y)), rad, 4), col)


## c = 仪表盘中心（place() 给的）；a = 整体不透明度；st 见文件头
static func draw(p: HK.Pen, c: Vector2, a: float, st_in: Dictionary) -> void:
	var st := _DEF.duplicate()
	st.merge(st_in, true)
	var f: Font = VK.title()
	var hot := bool(st["hot"])
	var acc: Color = st["hot_col"] if hot else Color.WHITE
	var box := Rect2(c.x - W * 0.5, c.y - H * 0.5, W, H)
	# 软影：三层越外越淡
	for i in 3:
		var g := 4.0 + 5.0 * float(i)
		p.poly(rrect(box.grow(g).grow_individual(0, -g * 0.5, 0, 0), RAD + g, 6), Color(0, 0, 0, 0.07 * a))
	p.poly(rrect(box, RAD, 8), Color(FACE, FACE.a * a))
	# 上半一层很淡的亮面（釉面感）+ 白细边
	p.poly(rrect(Rect2(box.position + Vector2(6, 4), Vector2(W - 12.0, H * 0.42)), RAD - 6.0, 6), Color(1, 1, 1, 0.035 * a))
	p.outline(rrect(box, RAD, 8), Color(1, 1, 1, 0.14 * a), 1.5)
	# 顶边正中一道小亮条：加力时跟着变色
	p.poly(rrect(Rect2(c.x - 22.0, box.position.y - 1.5, 44.0, 3.5), 1.7, 2), Color(acc if hot else VK.LIME, 0.9 * a))
	# 两道分隔细线
	for sx: float in [-1.0, 1.0]:
		var x := c.x + sx * 98.0
		p.quad(Vector2(x - 0.6, c.y - 26.0), Vector2(x + 0.6, c.y - 26.0), Vector2(x + 0.6, c.y + 26.0), Vector2(x - 0.6, c.y + 26.0), Color(1, 1, 1, 0.10 * a), Color(1, 1, 1, 0.10 * a))

	# ---- 正中：速度 ----
	var sp := clampi(int(roundf(float(st["v"]))), 0, 999)
	var ds := "%03d" % sp
	var fs := 60
	var adv := VK.text_w(f, "0", fs) * 0.98
	var lead := true
	var sc := Color.WHITE.lerp(acc, 0.45) if hot else Color.WHITE
	for i in 3:
		var ch := ds.substr(i, 1)
		if ch != "0" or i == 2:
			lead = false
		var x := c.x + (float(i) - 1.0) * adv
		p.text(f, ch, x, c.y - 9.0, fs, Color(sc, (0.16 if lead else 1.0) * a), 1)
	p.text(f, str(st["unit"]), c.x, c.y + 28.0, 13, Color(1, 1, 1, 0.48 * a), 1)

	# ---- 左翼：方块签 + 刻度 ----
	var bs := str(st["badge"])
	var bfs := 30 if bs.length() <= 1 else 19
	var bw := clampf(VK.text_w(f, bs, bfs) + 18.0, 48.0, 62.0)
	var gb := Rect2(c.x - 230.0 - bw, c.y - 24.0, bw, 48.0)
	var bc: Color = st["badge_col"]
	p.poly(rrect(gb, 12.0, 4), Color(bc, 0.92 * a) if bc.a > 0.0 else Color(1, 1, 1, 0.07 * a))
	p.outline(rrect(gb, 12.0, 4), Color(1, 1, 1, (0.0 if bc.a > 0.0 else 0.16) * a), 1.2)
	var ink := bc.a > 0.0 and bc.get_luminance() > 0.62      # 浅色签（巡航的淡蓝、悬停的薄荷）上写墨字，深色签上写白字
	p.text(f, bs, gb.get_center().x, gb.get_center().y - 1.0, bfs, Color(VK.INK, a) if ink else Color(1, 1, 1, a), 1)
	var x0 := c.x - 220.0
	var x1 := c.x - 112.0
	var m := clampf(float(st["meter"]), 0.0, 1.0)
	var mred := float(st["meter_red"])
	var mcol: Color = st["meter_col"]
	p.text(f, str(st["meter_lbl"]), x0, c.y - 28.0, 11, Color(1, 1, 1, 0.42 * a), 0)
	var mt := str(st["meter_txt"])
	if mt != "":
		var tw := p.text(f, mt, x1, c.y - 28.0, 13, Color(1, 1, 1, 0.85 * a), 2)
		var dirn := int(st["meter_dir"])
		if dirn != 0:      # 升降：数字左边一枚小三角（升 = 薄荷绿朝上，降 = 金色朝下）
			var tx := x1 - tw - 9.0
			var ty := c.y - 28.0
			var up := dirn > 0
			p.poly(PackedVector2Array([Vector2(tx - 5.0, ty + (3.5 if up else -3.5)), Vector2(tx + 5.0, ty + (3.5 if up else -3.5)), Vector2(tx, ty + (-4.0 if up else 4.0))]),
					Color(Color("7ee0a8") if up else GOLD, 0.95 * a))
	var sw := (x1 - x0) / float(SEG)
	for i in SEG:
		var u := float(i) / float(SEG - 1)
		var lit := u <= m + 0.001 and m > 0.02
		var hh := lerpf(9.0, 26.0, pow(u, 1.25))
		var col := VK.PINK if u > mred else mcol
		if lit and hot:
			col = acc
		var xa := x0 + sw * float(i)
		var yb := c.y + 22.0
		var ca := Color(col, (0.95 if lit else 0.13) * a)
		p.quad(Vector2(xa, yb - hh), Vector2(xa + sw * 0.62, yb - hh), Vector2(xa + sw * 0.62, yb), Vector2(xa, yb), ca, Color(ca, ca.a * (0.75 if lit else 1.0)))

	# ---- 右翼：胶囊条 + 小块 ----
	var bar := clampf(float(st["bar"]), 0.0, 1.0)
	var rx := c.x + 116.0
	var rw := 166.0
	var bcol: Color = st["bar_col"]
	var chips := float(st["chips"])
	var by := c.y - 10.0 if chips >= 0.0 else c.y - 2.0
	p.text(f, str(st["bar_lbl"]), rx, c.y - 28.0, 11, Color(1, 1, 1, 0.42 * a), 0)
	var bt := str(st["bar_txt"])
	p.text(f, bt if bt != "" else "%d%%" % int(roundf(bar * 100.0)), rx + rw, c.y - 28.0, 13, Color(bcol.lerp(Color.WHITE, 0.4), 0.85 * a), 2)
	var t := float(Time.get_ticks_msec()) * 0.001
	var fc := bcol
	var fa := a
	if bool(st["bar_blink"]):
		fa = a * (0.55 + 0.45 * absf(sin(t * 6.0)))
	elif hot:
		fc = bcol.lerp(Color.WHITE, 0.25 + 0.25 * sin(t * 20.0))
	var track := Color(1, 1, 1, 0.10 * a).lerp(Color(VK.RED, 0.7 * a), clampf(float(st["deny"]), 0.0, 1.0))
	_capsule(p, Rect2(rx, by, rw, 10.0), bar, track, Color(fc, fa))
	if chips >= 0.0:
		var n := maxi(int(st["chip_n"]), 1)
		var pulse := float(st["pulse"])
		var pk := int(st["pulse_i"])
		var cw := (rw - 4.0 * float(n - 1)) / float(n)
		for i in n:
			var fl := clampf(chips - float(i), 0.0, 1.0)
			var big := 1.0 + (0.5 * pulse if i == pk - 1 else 0.0)
			var r := Rect2(rx + float(i) * (cw + 4.0), c.y + 11.0 - 3.0 * (big - 1.0), cw, 6.0 * big)
			_capsule(p, r, fl, Color(1, 1, 1, 0.10 * a), Color(GOLD if fl >= 1.0 else GOLD.darkened(0.25), (1.0 if fl >= 1.0 else 0.8) * a))

	# ---- 上方一行字 ----
	var ta := float(st["top_a"]) * a
	if ta > 0.01 and str(st["top_txt"]) != "":
		var tc: Color = st["top_col"]
		p.text(f, str(st["top_txt"]), c.x, box.position.y - 26.0, 30, Color(tc.lerp(Color.WHITE, 0.25), ta), 1, 6, Color(0.05, 0.06, 0.1, 0.85 * ta))

extends RefCounted
## UI-01 备战 · 武器页：拳和剑的四招——一句话干什么、现在的数、图标。
## 数照技能脚本抄（kit_zhenyue.gd / kit_canghong3.gd 顶上的常量），_tasks/metro/arms_test.gd 会拿那边的常量核对；不直接引用是因为界面不该把整套技能脚本拖进来。
## 倍率 = 攻击的几倍，已经算上武器等级加成（wx_skill.gd）。图标是代码画的白色剪影。故意不写 class_name。

const K := preload("res://scripts/metro/mt_kit.gd")
const HeroDefs := preload("res://scripts/hero_defs.gd")
const WxSk := preload("res://scripts/weapon_xp/wx_skill.gd")
const HK := K.HK

const TEXT := {
	"fist": [
		"按住，眼里射出两道热光，准星指哪烧哪，墙都能烧穿。\n松手就停，再按接着烧。",
		"绕着对手，八个方向各来一拳，最后一拳送他飞。\n第一拳打空，后面就没了。",
		"按住吹一口寒气，吹满 0.4 秒就冻住。\n先上去揍两下，再回来接着吹。",
		"双掌一拍，把围着你的人全掀上天。\n追上去还能接着打，起手时打不断。",
	],
	"sword": [
		"按一下出一道剑气，不限次数，手有多快就有多少。\n时间到了，再送两道大的。",
		"六柄光剑绕着你转。\n谁敢贴上来砍，你就闪到他背后，反砍一剑。",
		"隔空一挑，对手头顶掉下一圈剑，最后那柄最大，把人掀飞。\n不过地上有光圈，看见了躲得开。",
		"身边凝出一圈圈飞剑，一柄接一柄射出去。\n场上有首领，就全往首领身上扎。",
	],
}
## 会跟着武器等级长的：[1 级, 30 级]
const HEAT_T := [3.0, 6.0]
const HEAT_R := [32.0, 60.0]
const BREATH_T := [2.5, 5.0]
const QI_T := [3.0, 6.0]
const SEA_N := [40.0, 240.0]
const SEA_LITE := 0.6            # 手机和网页少画几柄，伤害合计一样
const SEA_DMG := [3.0, 6.0]
## 不跟等级长的倍率和距离
const HEAT_DPS := 1.0
const BLZ := [0.13, 8, 0.76]     # 每拳、几拳、最后一拳
const BREATH := [0.5, 24.0]
const CLAP := [0.9, 7.0]
const QI := [0.14, 30.0]
const SHIELD := [1.0, 0.8]       # 摆多久、反砍多重
const DROP := [0.35, 0.06, 10, 0.5, 3.6]      # 每斩（两斩）、每柄、几柄、最大那柄、范围


## 第 slot 招在武器 lv 级时的数：[[名目, 数]…]
static func stats(id: String, slot: int, lv: int) -> Array:
	var g := float(clampi(lv, 1, WxSk.WX.MAX_LV) - 1) / float(WxSk.WX.MAX_LV - 1)
	var d := 1.0 + WxSk.DMG_PER_LV * float(lv - 1)
	var sk := HeroDefs.skill(HeroDefs.weapon_hero(id), slot)
	var cut := WxSk.CD_MULT2 if lv >= WxSk.CD_LV2 else (WxSk.CD_MULT if lv >= WxSk.CD_LV else 1.0)
	var out: Array = []
	match id + str(slot):
		"fist0":
			out = [["能放多久", _s(_grow(HEAT_T, g))], ["射程", _m(_grow(HEAT_R, g))], ["每秒", _x(HEAT_DPS * d)]]
		"fist1":
			out = [["出拳", "%d 下" % (int(BLZ[1]) + 1)], ["打满", _x((float(BLZ[0]) * int(BLZ[1]) + float(BLZ[2])) * d)]]
		"fist2":
			out = [["能吹多久", _s(_grow(BREATH_T, g))], ["射程", _m(BREATH[1])], ["每秒", _x(float(BREATH[0]) * d)]]
		"fist3":
			out = [["范围", _m(CLAP[1])], ["伤害", _x(float(CLAP[0]) * d)]]
		"sword0":
			out = [["能砍多久", _s(_grow(QI_T, g))], ["射程", _m(QI[1])], ["每道", _x(float(QI[0]) * d)]]
		"sword1":
			out = [["摆多久", _s(SHIELD[0])], ["反砍", _x(float(SHIELD[1]) * d)]]
		"sword2":
			out = [["范围", _m(DROP[4])], ["打满", _x((float(DROP[0]) * 2.0 + float(DROP[1]) * int(DROP[2]) + float(DROP[3])) * d)]]
		"sword3":
			out = [["飞剑", "%d 柄" % roundi(_grow(SEA_N, g) * (SEA_LITE if Vfx.lite else 1.0))], ["打满", _x(_grow(SEA_DMG, g) * d)]]
	out.append(["冷却", _s(float(sk.get("cd", 0.0)) * cut)])
	out.append(["觉醒后", str(sk.get("awake_name", ""))])
	return out


static func _grow(r: Array, g: float) -> float:
	return lerpf(float(r[0]), float(r[1]), g)


static func _n(v: float, step: float) -> String:
	return String.num(snappedf(v, step), 2).trim_suffix(".0")


static func _s(v: float) -> String:
	return _n(v, 0.1) + " 秒"


static func _m(v: float) -> String:
	return _n(v, 0.1 if v < 10.0 else 1.0) + " 米"


static func _x(v: float) -> String:
	return "攻击 ×" + _n(v, 0.01)


# ====================================================================
# 图标：中心为原点、半径 1 = 边长一半、y 朝下
# ====================================================================
static func glyph(pen: HK.Pen, id: String, slot: int, c: Vector2, s: float, col: Color, cut: Color) -> void:
	var u := s * 0.5
	match id + str(slot):
		"fist0":
			# 一双瞪着的眼睛，两道光汇到一点炸开
			for k: float in [-1.0, 1.0]:
				_poly(pen, c, u, [0.36 * k, -0.2, 0.68 * k, -0.3, 0.16 * k, 0.6, -0.04 * k, 0.6], col)
				_blob(pen, c, u, [0.14 * k, -0.48, 0.92 * k, -0.86, 0.86 * k, -0.52, 0.44 * k, -0.4], 0.055, col)
			var star := PackedVector2Array()
			for i in 16:
				star.append(c + Vector2(0.0, 0.56) * u + Vector2.from_angle(TAU * float(i) / 16.0) * u * (0.42 if i % 2 == 0 else 0.2))
			pen.poly(star, col)
			pen.circle(c + Vector2(0.0, 0.56) * u, 0.1 * u, cut)
		"fist1":
			# 拳头后面拖着两个残影
			for i in 3:
				var at := c + Vector2(-0.5 + 0.38 * float(i), 0.3 - 0.22 * float(i)) * u
				var r := s * (0.6 + 0.1 * float(i))
				K.stamp(pen, "fist", Rect2(at - Vector2(r, r) * 0.5, Vector2(r, r)), Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), Color(col, [0.25, 0.42, 1.0][i]))
		"fist2":
			for i in 6:
				var d := Vector2.from_angle(TAU * float(i) / 6.0 + PI / 6.0)
				var n := d.orthogonal()
				_line(pen, c, u, [Vector2.ZERO, d * 0.86], 0.15, col)
				_line(pen, c, u, [d * 0.72 + (d * 0.6 + n).normalized() * 0.32, d * 0.5, d * 0.72 + (d * 0.6 - n).normalized() * 0.32], 0.12, col)
			_blob(pen, c, u, [0.0, -0.13, 0.13, 0.0, 0.0, 0.13, -0.13, 0.0], 0.05, cut)
		"fist3":
			# 中间一道雷，两边一圈圈震出去
			K.icon(pen, "bolt", c, s * 0.86, col, cut)
			for k in 2:
				var r := (0.66 + 0.27 * float(k)) * u
				for a: float in [0.0, PI]:
					pen.band(c, r - 0.065 * u, r + 0.065 * u, a - 0.62 + 0.1 * k, a + 0.62 - 0.1 * k, col)
		"sword0":
			# 三道月牙往右上排开，越前越大
			for i in 3:
				var k := 0.5 + 0.22 * float(i)
				_moon(pen, c + Vector2(-0.56 + 0.44 * float(i), 0.42 - 0.34 * float(i)) * u, k * u, -0.62, col)
		"sword1":
			_blob(pen, c, u, [0.0, -0.82, 0.62, -0.58, 0.6, 0.12, 0.0, 0.8, -0.6, 0.12, -0.62, -0.58], 0.1, col)
			_blade(pen, c + Vector2(0.0, -0.04) * u, 0.0, 1.04 * u, 0.2 * u, cut)
		"sword2":
			for e: Array in [[-0.62, -0.34, 0.86], [0.62, -0.34, 0.86], [0.0, 0.08, 1.56]]:
				_blade(pen, c + Vector2(e[0], e[1]) * u, PI, float(e[2]) * u, float(e[2]) * 0.2 * u, col)
			_line(pen, c, u, [Vector2(-0.72, 0.86), Vector2(-0.3, 0.86)], 0.1, col)
			_line(pen, c, u, [Vector2(0.72, 0.86), Vector2(0.3, 0.86)], 0.1, col)
		"sword3":
			for i in 5:
				var a := 0.62 * float(i - 2)
				_blade(pen, c + Vector2(0.0, 0.74) * u + Vector2.UP.rotated(a) * 0.96 * u, a, 1.06 * u, 0.17 * u, col)


static func _pts(c: Vector2, u: float, p: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, p.size(), 2):
		out.append(c + Vector2(float(p[i]), float(p[i + 1])) * u)
	return out


static func _poly(pen: HK.Pen, c: Vector2, u: float, p: Array, col: Color) -> void:
	pen.poly(_pts(c, u, p), col)


## 圆头圆角粗线
static func _line(pen: HK.Pen, c: Vector2, u: float, p: Array, w: float, col: Color) -> void:
	for i in p.size():
		pen.circle(c + (p[i] as Vector2) * u, w * 0.5 * u, col)
		if i > 0:
			pen.draw_line(c + (p[i - 1] as Vector2) * u, c + (p[i] as Vector2) * u, col, w * u)


static func _blob(pen: HK.Pen, c: Vector2, u: float, p: Array, rad: float, col: Color) -> void:
	var pts := _pts(c, u, p)
	pen.poly(pts, col)
	for i in pts.size():
		pen.circle(pts[i], rad * u, col)
		pen.draw_line(pts[i], pts[(i + 1) % pts.size()], col, rad * 2.0 * u)


## 月牙：两段弧围起来，尖头，朝 a 这边鼓
static func _moon(pen: HK.Pen, c: Vector2, r: float, a: float, col: Color) -> void:
	var p := PackedVector2Array()
	var d := Vector2.from_angle(a)
	for i in 21:
		p.append(c + Vector2.from_angle(a - 1.3 + 2.6 * float(i) / 20.0) * r)
	var in_c := c - d * r * 0.46
	var ra := in_c.distance_to(p[20])
	var half := absf(angle_difference(a, (p[20] - in_c).angle()))
	for i in range(1, 12):
		p.append(in_c + Vector2.from_angle(a + half - 2.0 * half * float(i) / 12.0) * ra)
	pen.poly(p, col)


## 一柄剑：c 是正中，a = 0 尖朝上，len_ 全长，w 剑身宽
static func _blade(pen: HK.Pen, c: Vector2, a: float, len_: float, w: float, col: Color) -> void:
	var m := Transform2D(a, c)
	var h := len_ * 0.5
	pen.poly(m * PackedVector2Array([Vector2(0.0, -h), Vector2(w * 0.5, -h + w * 0.8), Vector2(w * 0.5, h * 0.54), Vector2(-w * 0.5, h * 0.54), Vector2(-w * 0.5, -h + w * 0.8)]), col)
	pen.draw_line(m * Vector2(-w * 1.15, h * 0.52), m * Vector2(w * 1.15, h * 0.52), col, w * 0.5)
	for x: float in [-1.15, 1.15]:
		pen.circle(m * Vector2(w * x, h * 0.52), w * 0.25, col)
	pen.draw_line(m * Vector2(0.0, h * 0.5), m * Vector2(0.0, h * 0.92), col, w * 0.46)
	pen.circle(m * Vector2(0.0, h * 0.92), w * 0.34, col)

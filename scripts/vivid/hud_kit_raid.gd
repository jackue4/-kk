extends RefCounted
## 局内 HUD 的画法小工具（2026-12-08「晴空漫画」全游戏界面换风格，局内 = 暗底）。
## 大世界搜打撤（raid_hud.gd）、物品格 / 拾取卡（item_view.gd）、获得提示（loot_feed_row.gd）、剑冢 Boss（boss_hud.gd）、
## 擂台（arena_duel.gd）、斗法场（brawl_level.gd）共用。规范见 _tasks/vivid/STYLE.md：压在 3D 画面上的东西一律
## 黑胶囊 / 圆角卡（VK.GLASS）+ 外面一圈半透深边 + 白字；场景上直接写的字加墨描边；
## 颜色语义：蓝 = 主题色 / 自己，红 = 敌方 / 危险，黄 = 奖励，青 = 好消息。
## 这里只放静态的画法（深色斜卡、黑底名签、品阶小签、缓动）；会动的零件（提示条、题名、播报、名签、信息牌）在 hud_kit_raid_nodes.gd
## （GDScript 的内部类调不到外层的静态函数，所以拆成两个文件：那边 preload 这边）。
## 故意不写 class_name：const HK := preload("res://scripts/vivid/hud_kit_raid.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

## 场景上的字的墨描边
const OUT := Color(0.06, 0.07, 0.11, 0.95)
## 圆头两边的留白系数（留白 = 高 × K）；以前是斜度
const K := 0.16


## 深色卡：半透深边 + GLASS 底 + 左边一根 accent 小圆柱。返回卡的多边形（调用方再往里画东西 / 裁剪高光）
static func glass(ci: CanvasItem, r: Rect2, accent := VK.BLUE, k := K, a := 1.0, _line_a := 0.2, stripe_w := 6.0) -> PackedVector2Array:
	var pts := VK.para(r, k)
	VK.fill(ci, VK.shift(pts, Vector2(4.0, 5.0)), Color(0.0, 0.0, 0.0, 0.32 * a))
	VK.fill(ci, pts, Color(VK.GLASS.r, VK.GLASS.g, VK.GLASS.b, VK.GLASS.a * a))
	if accent.a > 0.0 and stripe_w > 0.0:
		VK.fill(ci, band(r, k, 0.0, stripe_w), Color(accent, accent.a * a))
	return pts


## 贴着左边的一根小圆柱（高的卡片只画在上面一行的高度里）
static func band(r: Rect2, _k: float, off: float, w: float) -> PackedVector2Array:
	var q := minf(VK.auto_rad(r.size.y), r.size.y * 0.5)
	var h := minf(r.size.y * 0.44, 30.0)
	var y := r.get_center().y if r.size.y <= VK.CAPSULE_H else r.position.y + 14.0 + h * 0.5
	return VK.rr(Rect2(Vector2(r.position.x + maxf(q * 0.42, 7.0) + off, y - h * 0.5), Vector2(minf(w, 5.0), h)), 2.5)


## 黑底斜签（名字 / 题签）：硬投影 + 墨底 + 细白边 + 得意黑白字。返回占的宽
static func name_tag(ci: CanvasItem, pos: Vector2, s: String, fs: int, h: float, bg := VK.INK, fg := VK.WHITE, a := 1.0) -> float:
	var f := VK.title()
	var w := VK.text_w(f, s, fs) + h * VK.SKEW * 2.0 + 26.0
	var r := Rect2(pos, Vector2(w, h))
	var pts := VK.para(r)
	VK.fill(ci, VK.shift(pts, Vector2(3.0, 4.0)), Color(0.0, 0.0, 0.0, 0.35 * a))
	VK.fill(ci, pts, Color(bg, bg.a * a))
	VK.text(ci, f, s, r.get_center().x, r.get_center().y, fs, Color(fg, fg.a * a), 1)
	return w


static func name_tag_w(s: String, fs: int, h: float) -> float:
	return VK.text_w(VK.title(), s, fs) + h * VK.SKEW * 2.0 + 26.0


## 实心小签（品阶 / 境界 / 等级）：浅色底（黄 / 黄绿 / 淡色）配墨字，其余白字。返回占的宽
static func chip(ci: CanvasItem, pos: Vector2, s: String, bg: Color, fs: int, h: float, a := 1.0) -> float:
	var f := VK.title()
	var w := VK.text_w(f, s, fs) + h * VK.SKEW * 2.0 + 14.0
	var r := Rect2(pos, Vector2(w, h))
	VK.fill(ci, VK.para(r), Color(bg, bg.a * a))
	var fg := VK.INK if bg.get_luminance() > 0.6 else VK.WHITE
	VK.text(ci, f, s, r.get_center().x, r.get_center().y, fs, Color(fg, a), 1)
	return w


static func chip_w(s: String, fs: int, h: float) -> float:
	return VK.text_w(VK.title(), s, fs) + h * VK.SKEW * 2.0 + 14.0


## 颜色压到 HUD 上看得清：饱和度 / 亮度至少到一定程度（老代码传进来的淡金 / 淡红在深底上发灰）
static func vivid(c: Color, s_min := 0.55, v_min := 0.92) -> Color:
	return Color.from_hsv(c.h, maxf(c.s, s_min) if c.s > 0.08 else c.s, maxf(c.v, v_min), c.a)


## 回弹缓动（过冲 s）
static func out_back(x: float, s := 1.9) -> float:
	var y := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (s + 1.0) * y * y * y + s * y * y


static func out_cubic(x: float) -> float:
	var u := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - u * u * u


## 漫画放射线（画在 ci 上，c 中心；u = 0 → 1 的进度，seed 定形状）：节点自己画的版本（VKFx.burst 要单起一个节点）
static func rays(ci: CanvasItem, c: Vector2, col: Color, r0: float, r1: float, n: int, u: float, seed_: int) -> void:
	if u <= 0.0 or u >= 1.0:
		return
	var e := 1.0 - pow(1.0 - u, 2.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.1, 0.1) + u * 0.12
		var len_k := rng.randf_range(0.6, 1.0)
		var ri := lerpf(r0, r1 * 0.5, e)
		var ro := lerpf(r0 * 1.3, r1 * len_k, e)
		var wd := rng.randf_range(0.03, 0.06) * (1.0 - u * 0.5)
		var p0 := c + Vector2.from_angle(a - wd) * ri
		var p1 := c + Vector2.from_angle(a + wd) * ri
		var p2 := c + Vector2.from_angle(a) * ro
		ci.draw_colored_polygon(PackedVector2Array([p0, p2, p1]), Color(col, col.a * (1.0 - u)))


## 「mm:ss」
static func mmss(sec: float) -> String:
	var s := maxi(int(ceilf(sec)), 0)
	return "%02d:%02d" % [s / 60, s % 60]

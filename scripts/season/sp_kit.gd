extends "res://scripts/metro/mt_kit.gd"
## SEASON-01 都市计划的画法。通用的都搬进公用套件 metro/mt_kit.gd 了（UI-01，2026-12-29），这里只剩奖励条目怎么画。故意不写 class_name。

const Art := preload("res://scripts/season/sp_art.gd")


## 48 号往上的斜体字用哪套字：烘在内容包里的（sp_art 的 TYPE），包没到、有字没烘就是位图斜体
static func big(s: String) -> Font:
	return VK.big(Cap.slant(), s)


## 几件奖励：图标，下沿压一块黑胶囊写数量。each = [中心, 图标边长, 条目, 领过没有]。
## 笔是先画完图形再画贴图，胶囊要盖住图标，所以图标先落到画布上
static func loot(pen: HK.Pen, ci: CanvasItem, each: Array, a := 1.0, face := BLACK) -> void:
	for e: Array in each:
		var s := float(e[1]) * (1.0 if str(e[2][0]) != "skill" else 0.9)
		pen.icon(Art.tex(e[2]), e[0], s, Color(1, 1, 1, a * (0.5 if bool(e[3]) else 1.0)))
	pen.flush(ci)
	for e: Array in each:
		var fs := clampi(int(float(e[1]) * 0.2), 18, 22)
		tag(pen, (e[0] as Vector2) + Vector2(0.0, float(e[1]) * 0.45), VK.fmt_int(int(e[2][2])), fs, 0.0, Color(Color("3c3f48") if bool(e[3]) else face, a))

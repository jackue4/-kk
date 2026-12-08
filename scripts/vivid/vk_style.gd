extends RefCounted
## 「晴空漫画」亮色版的换皮库，接口和 ui_style.gd（宣纸纸片）一一对应：原来用宣纸样式、字是墨色的界面（raid_hud 背包 / 储物袋、
## item_view 格子、灵田种子袋、渡劫、定阶转轮……），把顶上的 const UiStyle := preload("res://scripts/ui_style.gd")
## 换成 preload("res://scripts/vivid/vk_style.gd") 就整身换成白卡片 + 斜切 + 蓝粉黄绿，字照旧是深色（TEXT_INK = 墨）。
## 局内暗色版是 scripts/ink_style.gd（字是白的）。别把两边的常量混着用：字色跟着底走。
## 故意不写 class_name。

const Base := preload("res://scripts/ui_style.gd")
const VSkin := preload("res://scripts/vivid/vk_skin.gd")
const VK := preload("res://scripts/vivid/vk.gd")

const INK := Color("161a26")
const SURF := Color("fbfcff")
const PAPER := Color("fbfcff")                   # 卡面
const PAPER_DARK := Color("dfe5ef")
const GOLD := Color("ffb31a")                    # 原「金」→ 橙黄（白底上要压得住）
const GOLD_DIM := Color("c98a10")
const CINNABAR := Color("ff3d8e")                # 原「朱砂」→ 亮粉
const JADE := Color("10b99c")                    # 青（白底上压深一点）
const QING := Color("2f5bff")                    # 白底上的进度：皇家蓝
const INDIGO := Color("2f5bff")
const TEXT := Color(1.0, 1.0, 1.0)               # 直接压在场景上的字（配深色描边）
const TEXT_INK := Color("161a26")                # 卡片上的字
const TEXT_SOFT := Color("5a6378")
const LINE := Color("161a26")
const SELECT := Color("ff3d8e")

const TINT_PLAIN := Color(1.0, 1.0, 1.0)
const TINT_BTN := Color(0.945, 0.92, 0.865)
const TINT_PRESS := Color(0.87, 0.84, 0.78)
const TINT_TRACK := Color(0.9, 0.87, 0.8)
const TINT_CINNABAR := Color("ff3d8e")

const CORNER_BTN := 100.0
const UI_DIR := "res://assets/ui/"
const BODY_FILE := "res://assets/fonts/NotoSansSC-Medium.subset.otf"
const TITLE_FILE := "res://assets/fonts/SourceHanSerifSC-Heavy.subset.ttf"
const PATCH_FILE := "res://assets/fonts/SourceHanSansCN-Normal.patch.ttf"
const TITLE_PATCH_FILE := "res://assets/fonts/SourceHanSerifSC-Heavy.patch.ttf"
const BRUSH_WEB_FILE := "res://assets/fonts/MaShanZheng-Regular.subset.ttf"


static var force_bundled: bool:
	get:
		return Base.force_bundled
	set(v):
		Base.force_bundled = v


static func system_fonts() -> bool:
	return Base.system_fonts()


static func bundled(path: String) -> Font:
	return Base.bundled(path)


static func kai() -> Font:
	return VK.body()


static func brush() -> Font:
	return VK.title()


static func tex(name: String) -> Texture2D:
	return Base.tex(name)


static func icon(kind: String) -> Texture2D:
	return Base.icon(kind)


static func plaque(alpha := 0.96, _border := 1, margin := 10.0) -> StyleBox:
	return VSkin.plaque(false, alpha, margin)


static func scroll(margin := 26.0, _mountain := true) -> StyleBox:
	return VSkin.scroll(false, margin)


static func bar_frame() -> StyleBox:
	return VSkin.bar_frame(false)


static func slot(empty := false, hot := false) -> StyleBox:
	return VSkin.slot(false, empty, hot)


static func outline(col := SELECT) -> StyleBox:
	return VSkin.outline(false, col)


static func style_button(b: Button, _on_paper := false) -> void:
	VSkin.style_button(false, b)


static func style_primary(b: Button) -> void:
	VSkin.style_primary(b)


static func round_icon_button(icon_kind: String, d := CORNER_BTN) -> Button:
	return VSkin.round_icon_button(false, icon_kind, d)


static func corner_pos(vs: Vector2) -> Vector2:
	return VSkin.corner_pos(vs)


static func deco(_name: String, size: Vector2, _col := LINE) -> TextureRect:
	return VSkin.deco(size)


static func rule(width := 320.0, height := 9.0, col := LINE) -> TextureRect:
	return VSkin.rule(width, height, col)


static func seal(text: String, size := 44.0, col := CINNABAR) -> Control:
	return VSkin.seal(text, size, col)


## 品阶色压在白卡上：略压深一点（浅灰 / 黄在白底上会看不清）
static func on_paper(c: Color) -> Color:
	return c.darkened(0.18)

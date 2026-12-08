extends RefCounted
## 局内 / 主城 HUD 的样式（接口和 ui_style.gd 一一对应：plaque / scroll / bar_frame / slot / outline / style_button / style_primary /
## round_icon_button / deco / rule / seal + 颜色常量），用它的脚本顶上写 const UiStyle := preload("res://scripts/ink_style.gd")。
## 2026-12-08 起整身换成「晴空漫画」的暗色版（scripts/vivid/，见 vk.gd 文件头）：深色斜切片 + 细白边 + 皇家蓝 / 亮粉 / 黄绿点色，
## 字是白的，标题 / 数字用得意黑、正文粗黑体。用户原话：「将现在游戏整体的界面风格改为这种二游，漫画风，轻松明亮，简约，高饱和，有设计感」。
## 名字沿用（11-24 那版叫「墨玉」）：常量名还是 CINNABAR / JADE / GOLD……，值换成新配色的对应色（朱砂 → 亮粉、青玉 → 青、金 → 黄……），
## 调用方一行不用改。水墨装饰（云 / 远山 / 枯笔）在新风格里不要了：deco() 给空图、rule() 给一道细线、seal() 给一块粉色斜签。
## 故意不写 class_name：用 preload 引用。

const Base := preload("res://scripts/ui_style.gd")
const VSkin := preload("res://scripts/vivid/vk_skin.gd")
const VK := preload("res://scripts/vivid/vk.gd")

const INK := Color("161a26")
const SURF := Color(0.075, 0.085, 0.13)          # 深色底面（圆片 / 小方块）
const SURF_HI := Color(0.14, 0.16, 0.24)
const PAPER := Color(1.0, 1.0, 1.0)              # 亮色（压在粉 / 深色块上的字）
const PAPER_DARK := Color(0.78, 0.82, 0.9)
const GOLD := Color("ffd23c")                    # 原「金」→ 黄（奖励 / 等级）
const GOLD_DIM := Color("c79a1c")
const CINNABAR := Color("ff3d8e")                # 原「朱砂」→ 亮粉（主操作 / 危险）
const JADE := Color("17d7b6")                    # 原「青玉」→ 青（好消息）
const QING := Color("17d7b6")                    # 进度（修为 / 读条）
const INDIGO := Color("4fa8ff")                  # 灵力
const TEXT := Color(1.0, 1.0, 1.0)
const TEXT_INK := Color(0.97, 0.98, 1.0)         # 面板上的字（深色片上 = 白）
const TEXT_SOFT := Color(0.7, 0.75, 0.86)        # 面板上的次要文字
const LINE := Color(1.0, 1.0, 1.0, 0.85)         # 线（深色底上用白）
const SELECT := Color("d4f53c")                  # 选中的描边：黄绿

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


## 调试：在 Windows 上也用随包字体（和 ui_style.gd 的同名开关是同一个）
static var force_bundled: bool:
	get:
		return Base.force_bundled
	set(v):
		Base.force_bundled = v


static func system_fonts() -> bool:
	return Base.system_fonts()


static func bundled(path: String) -> Font:
	return Base.bundled(path)


## 正文：粗黑体
static func kai() -> Font:
	return VK.body()


## 标题 / 数字：得意黑
static func brush() -> Font:
	return VK.title()


static func tex(name: String) -> Texture2D:
	return Base.tex(name)


static func icon(kind: String) -> Texture2D:
	return Base.icon(kind)


static func plaque(alpha := 0.96, _border := 1, margin := 10.0) -> StyleBox:
	return VSkin.plaque(true, alpha, margin)


static func scroll(margin := 26.0, _mountain := true) -> StyleBox:
	return VSkin.scroll(true, margin)


static func bar_frame() -> StyleBox:
	return VSkin.bar_frame(true)


static func slot(empty := false, hot := false) -> StyleBox:
	return VSkin.slot(true, empty, hot)


static func outline(col := SELECT) -> StyleBox:
	return VSkin.outline(true, col)


static func style_button(b: Button, _on_paper := false) -> void:
	VSkin.style_button(true, b)


static func style_primary(b: Button) -> void:
	VSkin.style_primary(b)


static func round_icon_button(icon_kind: String, d := CORNER_BTN) -> Button:
	return VSkin.round_icon_button(true, icon_kind, d)


static func corner_pos(vs: Vector2) -> Vector2:
	return VSkin.corner_pos(vs)


static func deco(_name: String, size: Vector2, _col := LINE) -> TextureRect:
	return VSkin.deco(size)


static func rule(width := 320.0, height := 9.0, col := Color(1, 1, 1, 0.6)) -> TextureRect:
	return VSkin.rule(width, height, col)


static func seal(text: String, size := 44.0, col := CINNABAR) -> Control:
	return VSkin.seal(text, size, col)


## 深色底上本色就够亮，原样返回
static func on_paper(c: Color) -> Color:
	return c

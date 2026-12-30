extends RefCounted
## 主城右上角的入口：计划 任务 抽传承 备战 商店 手机（2026-12-29 UI-01 从十颗减下来）（2026-12-22 负责人给的参考图：纯白扁平剪影 + 圆头粗线 / 星芒 / 镂空缝，底下一行斜体白字，后面一团柔和暗底）。
## 图标是代码画的：_tasks/vivid/dock_glyph_gen.py 用距离场生成一张横条贴图（十格，暗影、字签都烘在里面），
## 这里只贴自己那一格，一颗一次绘制。改图标 / 改字 = 改脚本重跑 + --import，别手改贴图。
## 贴图里还留着 魔法 / 图鉴 / 技能 / 等级 四格，主界面不再用。
## 排布 / 显隐 / 点击在 hud.gd（_build_dock、_layout_dock_apply）；手机那颗归 scripts/phone/ph_ctl.gd 画和点，位置由 hud 给；故意不写 class_name。

const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const Base := preload("res://scripts/ex/meta_kit.gd")

const SHEET := "res://assets/ui/hub_glyph/dock_glyphs.png"
const ORDER: Array[String] = ["fajue", "codex", "draw", "inherit", "prep", "shop", "rank", "phone", "quest", "season"]      # 和生成脚本的 NAMES 一致
const SIZE_K := Vector2(92.0, 102.0) / 84.0      # 按钮大小 = d × 这个（一格贴图的一半）
const ICON_C := Vector2(0.5, 78.0 / 204.0)       # 图标中心（占按钮的比例）
const BADGE := Color("dc2430")                    # 红点固定这个色（docs/10），不跟主题色变
const IDLE := Color(0.93, 0.945, 0.975)          # 平时略收一点，悬停才是纯白


static var _tex: Texture2D      # 要一直拿着：只在画的时候 load、画完没人引用，贴图当场释放，画出来是白方块


static func tile(icon_name: String, d := 84.0) -> Button:
	var key := icon_name.trim_prefix("meta_icon_")
	var b := Button.new()
	var bs := (SIZE_K * d).round()
	b.custom_minimum_size = bs
	b.size = bs
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("art", true)            # hud 按这两个 meta 紧挨着排、窄屏等比缩
	b.set_meta("base_size", bs)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	b.draw.connect(func() -> void:
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var hot := mode == BaseButton.DRAW_HOVER
		paint(b, key, Rect2(Vector2.ZERO, b.size), hot, down))
	Base.press_fx(b)
	return b


## 在 ci 上画一颗（悬停微抬变纯白，按下微沉压暗）
static func paint(ci: CanvasItem, key: String, r: Rect2, hot := false, down := false) -> void:
	if _tex == null:
		_tex = load(SHEET) as Texture2D
	if _tex == null:
		return
	var tex := _tex
	var col := Color(0.72, 0.76, 0.86) if down else (Color.WHITE if hot else IDLE)
	var off := Vector2(0.0, 2.0 if down else (-3.0 if hot else 0.0))
	var cell := Vector2(tex.get_width() / float(ORDER.size()), tex.get_height())
	ci.draw_texture_rect_region(tex, Rect2(r.position + off, r.size), Rect2(Vector2(cell.x * maxi(ORDER.find(key), 0), 0.0), cell), col)


## 有新东西：图标右上角一粒小红点，外面一圈暗边（和图标的镂空缝一个意思）
static func dot(b: CanvasItem, r: Rect2) -> void:
	var k := r.size.x / 92.0
	var c := r.position + Vector2(r.size.x * 0.5 + 31.0 * k, 11.0 * k)
	b.draw_circle(c, 8.0 * k, Color(0.063, 0.078, 0.133, 0.9), true, -1.0, true)
	b.draw_circle(c, 5.5 * k, BADGE, true, -1.0, true)


## 还没开放：图标右下角一把白色小锁，垫一片暗圆
static func lock(b: Button) -> void:
	var k := b.size.x / 92.0
	var c := b.size * ICON_C + Vector2(23.0, 20.0) * k
	var r := 13.0 * k
	b.draw_circle(c, r, Color(0.063, 0.078, 0.133, 0.95), true, -1.0, true)
	VKIcons.draw(b, "lock", Rect2(c - Vector2(r, r) * 0.68, Vector2(r, r) * 1.36), Color.WHITE, Color(0.063, 0.078, 0.133))

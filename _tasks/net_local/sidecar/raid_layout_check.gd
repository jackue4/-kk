extends SceneTree
## 休战时文字有内容仍可能被屏幕裁掉，按实际视口和字号核对标签布局。

const UiStyle := preload("res://scripts/ui_style.gd")
const RaidView := preload("res://scripts/net_v2/raid_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 与主场景共用正文字体，防止 Web 回退到缺少中文字形的默认字体。
	# 强制走网页字体，避免桌面系统字库掩盖缺字。
	UiStyle.force_bundled = true
	Vfx.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")
	var view := RaidView.new()
	root.add_child(view)
	var tip: Label = view.get("_tip")
	tip.text = "气血 100   灵力 136   行囊 0 件   首领战 · 禁止互攻"
	await process_frame
	var area := tip.get_global_rect()
	print("PF59E LAYOUT ", area, " viewport ", root.get_visible_rect())
	var valid := root.get_visible_rect().encloses(area) and area.has_area()
	valid = valid and is_equal_approx(area.get_center().x, root.get_visible_rect().get_center().x)
	valid = valid and tip.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and area.position.x >= 180
	valid = valid and tip.get_minimum_size().x <= area.size.x
	valid = valid and tip.get_theme_font("font") == Vfx.font
	for ch in "首领战禁止互攻剩余秒助战":
		valid = valid and Vfx.font.has_char(ch.unicode_at(0))
	view.queue_free()
	quit(0 if valid else 1)

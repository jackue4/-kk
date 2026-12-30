extends SceneTree
## 任务图标放大检查：run_hidden.py . _shots/dqg --resolution 1200x640 -s res://_tasks/dailyquest/glyphs.gd → _shots/preview/dq_glyphs.jpg
const HK := preload("res://scripts/vivid/hud_pen.gd")
const Glyph := preload("res://scripts/dailyquest/dq_glyph.gd")
const P := preload("res://scripts/dailyquest/dq_paint.gd")
const NAMES := ["search", "skull", "flame", "bolt", "star", "up", "fist", "chest", "sword", "trophy", "crown", "exit", "bag", "pin", "clock", "route", "list", "check", "lock", "coin", "hammer", "cart"]


func _initialize() -> void:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(func() -> void:
		var pen := HK.Pen.new()
		pen.poly(PackedVector2Array([Vector2.ZERO, Vector2(1200, 0), Vector2(1200, 640), Vector2(0, 640)]), P.WELL)
		for i in NAMES.size():
			Glyph.paint(pen, NAMES[i], Vector2(62 + 120 * (i % 10), 70 + 130 * (i / 10)), 96.0, Color.WHITE, P.WELL)
			Glyph.paint(pen, NAMES[i], Vector2(30 + 54 * i, 480), 40.0, P.GONE, P.WELL)
		pen.flush(c))
	root.add_child(c)
	create_timer(0.6).timeout.connect(func() -> void:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://_shots/preview/dq_glyphs.jpg", 0.92)
		quit())

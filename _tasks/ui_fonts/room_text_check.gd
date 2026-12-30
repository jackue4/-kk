extends SceneTree
## 网页随包字体是否盖住脚本里会显示的字（2026-12-16，断线提示曾显示成方框）。不需要 fontTools，只核对、不补字；
## 补字用 _tasks/ui_kit/font_check.py --patch。日志（print / push_error / push_warning）不算，玩家看不到。
## 用法：godot --headless --path . -s res://_tasks/ui_fonts/room_text_check.gd
const UiStyle := preload("res://scripts/ui_style.gd")

var miss := {}
var font: Font


func _initialize() -> void:
	font = UiStyle.bundled(UiStyle.BODY_FILE)
	_walk("res://scripts/")
	print("FONT_CHECK 缺字 ", miss.size())
	for c: String in miss:
		print("  ", c, "  ", miss[c])
	quit(0 if miss.is_empty() else 1)


func _walk(dir: String) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		if d not in ["dev", "char_lab"]:
			_walk(dir + d + "/")
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd") or f.contains("test") or f.contains("_boot"):
			continue
		var n := 0
		for line: String in FileAccess.get_file_as_string(dir + f).split("\n"):
			n += 1
			var t := line.strip_edges()
			if t.begins_with("#") or t.contains("print(") or t.contains("push_error(") or t.contains("push_warning("):
				continue
			var parts := line.split("\"")
			for i in range(1, parts.size(), 2):
				for c: String in parts[i]:
					if c.unicode_at(0) > 127 and not miss.has(c) and not font.has_char(c.unicode_at(0)):
						miss[c] = "%s%s:%d  %s" % [dir.trim_prefix("res://scripts/"), f, n, parts[i].left(40)]

extends SceneTree
## 启灵卷轴的灵丹图集（fix2）：天 / 神阶 12 枚灵丹拼成一张 4 × 3 的图（每格 128，灵丹缩到 104 居中、四周留 12 像素防 mip 串色），
## 卷轴着色器（shaders/inherit_reel.gdshader）按格子下标采样，在天 / 神阶的卡背上印灵丹（CS:GO 开箱「看清哪件宝贝擦过中线」）。
## 顺序 = draw_reel.gd 的 hi_ids()（名录顺序里天阶以上的），改了名录要重跑：
##   godot --headless --path . -s res://_tasks/inherit/make_reel_atlas.gd   然后   godot --headless --path . --import
## 读的是 assets/inherit/icons/<id>.png 原图（磁盘上的 PNG，不走导入过的贴图）。

const Reel := preload("res://scripts/inherit/draw_reel.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const OUT := "res://assets/inherit/reel_icons.png"


func _initialize() -> void:
	var ids: Array = Reel.hi_ids()
	var cell := Reel.ATLAS_CELL
	var cols := Reel.ATLAS_COLS
	var rows := int(ceil(float(ids.size()) / float(cols)))
	var inner := cell - Reel.ATLAS_PAD * 2
	var atlas := Image.create(cell * cols, cell * rows, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for i in ids.size():
		var p := str(Defs.entry(str(ids[i])).get("icon", ""))
		var im := Image.load_from_file(ProjectSettings.globalize_path(p))
		if im == null or im.is_empty():
			push_error("读不到 %s" % p)
			continue
		im.convert(Image.FORMAT_RGBA8)
		im.resize(inner, inner, Image.INTERPOLATE_LANCZOS)
		var x := (i % cols) * cell + Reel.ATLAS_PAD
		var y := int(i / cols) * cell + Reel.ATLAS_PAD
		atlas.blit_rect(im, Rect2i(0, 0, inner, inner), Vector2i(x, y))
		print("[reel_atlas] %2d %s" % [i, ids[i]])
	var err := atlas.save_png(ProjectSettings.globalize_path(OUT))
	print("[reel_atlas] saved %s (%dx%d) err=%d" % [OUT, atlas.get_width(), atlas.get_height(), err])
	quit(0 if err == OK else 1)

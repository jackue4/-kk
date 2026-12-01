extends SceneTree
## 上古传承素材在引擎里的样子（2026-11-26 素材工作者自查用，不进游戏流程）：
## 主城五颗圆钮（MetaKit.round_button 染金，含新「传承」）、三种材料 + 碎片按品阶、卡背原色 / mono 染色、神阶翻牌的放射光（加色）+ 闪点。
## python -I _tasks/trailer/run_hidden.py . _shots/inherit_gallery --resolution 1280x720 [--rendering-method gl_compatibility] -s res://_tasks/inherit/asset_gallery.gd -- <输出名>
## 输出 _shots/preview/<输出名>.jpg

const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const TIER_COL := [Color(0.86, 0.89, 0.94), Color(0.2, 1.0, 0.58), Color(0.22, 0.6, 1.0), Color(0.8, 0.34, 1.0), Color(1.0, 0.76, 0.18)]

var _out := "inherit_gallery"
var _t := 0.0
var _rays: TextureRect
var _rays2: TextureRect


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		_out = a[0]
	_build.call_deferred()


func _tex(p: String) -> Texture2D:
	return load(p) as Texture2D


func _rect(parent: Control, tex: Texture2D, pos: Vector2, sz: Vector2, mod := Color.WHITE, add := false) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.position = pos
	r.size = sz
	r.pivot_offset = sz * 0.5
	r.modulate = mod
	if add:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		r.material = m
	parent.add_child(r)
	return r


func _label(parent: Control, text: String, pos: Vector2, fs := 18) -> void:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(0.92, 0.86, 0.7))
	parent.add_child(l)


func _build() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	ui.scale = Vector2.ONE * 1.25      # 项目按 1600×900 设计尺寸缩放：这里按 1280×720 排版，再放大铺满
	layer.add_child(ui)
	var bg := ColorRect.new()
	bg.size = ui.size
	bg.color = Color(0.07, 0.075, 0.1)
	ui.add_child(bg)
	# 主城圆钮
	_label(ui, "主城圆钮（MetaKit.round_button，最右 = 传承）", Vector2(24, 12))
	var names := [["meta_icon_hero", "英雄"], ["meta_icon_prep", "备战"], ["meta_icon_shop", "坊市"], ["meta_icon_rank", "段位"], ["meta_icon_inherit", "传承"]]
	for i in names.size():
		var b: Button = MetaKit.round_button(str(names[i][0]), 84.0, str(names[i][1]))
		b.position = Vector2(30 + i * 104, 46)
		ui.add_child(b)
	# 材料
	_label(ui, "材料 / 碎片（槽里 96 px · 小 48 px）", Vector2(24, 186))
	var mats := ["shougu", "lingjing", "guhun"]
	for i in mats.size():
		var slot := Panel.new()
		slot.position = Vector2(30 + i * 112, 220)
		slot.size = Vector2(100, 100)
		ui.add_child(slot)
		_rect(ui, _tex("res://assets/inherit/mats/%s.png" % mats[i]), Vector2(32 + i * 112, 222), Vector2(96, 96))
		_rect(ui, _tex("res://assets/inherit/mats/%s.png" % mats[i]), Vector2(56 + i * 112, 330), Vector2(48, 48))
	var shard := _tex("res://assets/inherit/mats/shard.png")
	for t in 5:
		_rect(ui, shard, Vector2(370 + t * 64, 226), Vector2(64, 64), TIER_COL[t])
		_rect(ui, _tex("res://assets/inherit/mats/shard_%d.png" % t), Vector2(370 + t * 64, 300), Vector2(64, 64))
	# 卡背
	_label(ui, "卡背：原色 / mono×灵 / mono×天 / mono×神", Vector2(24, 400))
	var cb := _tex("res://assets/inherit/card_back.png")
	var mono := _tex("res://assets/inherit/card_back_mono.png")
	_rect(ui, cb, Vector2(30, 432), Vector2(180, 270))
	for k in 3:
		_rect(ui, mono, Vector2(226 + k * 150, 462), Vector2(140, 210), TIER_COL[k + 1].lightened(0.1))
	# 神阶翻牌：放射光（加色、慢转）+ 卡背边框 + 化龙 + 闪点
	_label(ui, "神阶出卡示意：rays（加色，转）+ glow + 化龙 + sparkle", Vector2(720, 12))
	_rect(ui, _tex("res://assets/inherit/glow.png"), Vector2(760, 90), Vector2(460, 460), Color(1.0, 0.6, 0.2, 0.7), true)
	_rays = _rect(ui, _tex("res://assets/inherit/rays.png"), Vector2(700, 30), Vector2(580, 580), Color(1.0, 0.78, 0.3), true)
	_rays2 = _rect(ui, _tex("res://assets/inherit/rays.png"), Vector2(790, 120), Vector2(400, 400), Color(1.0, 0.95, 0.7, 0.8), true)
	_rays2.rotation = 0.4
	_rect(ui, mono, Vector2(890, 170), Vector2(200, 300), TIER_COL[4])
	_rect(ui, _tex("res://assets/inherit/icons/hualong.png"), Vector2(900, 220), Vector2(180, 180))
	var sp := _tex("res://assets/inherit/sparkle.png")
	for p: Vector2 in [Vector2(870, 160), Vector2(1080, 200), Vector2(1060, 430), Vector2(900, 440), Vector2(990, 130)]:
		_rect(ui, sp, p, Vector2(56, 56), Color(1.0, 0.92, 0.6), true)
	# 中性 / 浅纸底对照
	_label(ui, "浅底对照", Vector2(720, 610))
	var paper := ColorRect.new()
	paper.position = Vector2(820, 600)
	paper.size = Vector2(440, 104)
	paper.color = Color(0.93, 0.9, 0.83)
	ui.add_child(paper)
	for i in 4:
		var p := "res://assets/inherit/mats/%s.png" % (mats[i] if i < 3 else "shard")
		_rect(ui, _tex(p), Vector2(830 + i * 108, 604), Vector2(96, 96), TIER_COL[3] if i == 3 else Color.WHITE)
	for i in 40:
		await process_frame
		_rays.rotation += 0.004
		_rays2.rotation -= 0.006
	var img := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/%s.jpg" % _out), 0.88)
	print("GALLERY saved ", _out, " ", img.get_size(), " renderer=", RenderingServer.get_current_rendering_method())
	quit(0)

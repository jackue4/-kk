extends SceneTree

# 固定同一批资源、底色和采样尺寸，才能将转码引起的边缘变化与场景、镜头差异区分开。
# 清单也供同名批处理脚本读取，避免两份手写名单让截图漏项。
const GROUPS := {
	"mobs": [
		"assets/creatures/crystal_scorpion_texture.png",
		"assets/creatures/sand_lord_male.png",
		"assets/creatures/stone_giant_male1.png",
		"assets/creatures/crystal_golem_male_da.png",
		"assets/creatures/gel_mutant_ningjiaoguai.png",
		"assets/creatures/ice_guard_male.png",
		"assets/creatures/eye_small_xiaoshitou.png",
		"assets/creatures/mech_gunner_mach_ranged.png",
		"assets/creatures/mech_welder_mach_elite_ranged.png",
		"assets/creatures/zombie_js.png",
		"assets/creatures/mech_hunter_mach_elite_melee.png",
		"assets/creatures/mech_claw_mach_melee.png",
		"assets/creatures/bull_king_male.png"
	],
	"props": [
		"assets/creatures/chest_ruin_texture.png",
		"assets/creatures/jar_clay_jar2.png",
		"assets/creatures/jar_painted_jar3.png",
		"assets/creatures/cprop_safe_big_lockbox2.png",
		"assets/creatures/herb_starfruit_texture.png",
		"assets/creatures/mat_spaceshard_texture.png",
		"assets/creatures/scroll_paper1.png",
		"assets/creatures/cprop_safe_lockbox1.png",
		"assets/creatures/herb_starshadow_texture.png"
	],
	"skins": [
		"assets/hero/evelyn_bingxuegongzhu_2_D.png",
		"assets/hero/moyan_male.png"
	],
	"gear": [
		"assets/ui/gear/item_assault_badge.png",
		"assets/ui/gear/item_assault_core.png",
		"assets/ui/gear/item_assault_glove.png",
		"assets/ui/gear/item_assault_goggle.png",
		"assets/ui/gear/item_assault_watch.png",
		"assets/ui/gear/item_bladedance_badge.png",
		"assets/ui/gear/item_bladedance_core.png",
		"assets/ui/gear/item_bladedance_glove.png",
		"assets/ui/gear/item_bladedance_goggle.png",
		"assets/ui/gear/item_bladedance_watch.png",
		"assets/ui/gear/item_bulwark_badge.png",
		"assets/ui/gear/item_bulwark_core.png",
		"assets/ui/gear/item_bulwark_glove.png",
		"assets/ui/gear/item_bulwark_goggle.png",
		"assets/ui/gear/item_bulwark_watch.png",
		"assets/ui/gear/item_chant_badge.png",
		"assets/ui/gear/item_chant_core.png",
		"assets/ui/gear/item_chant_glove.png",
		"assets/ui/gear/item_chant_goggle.png",
		"assets/ui/gear/item_chant_watch.png",
		"assets/ui/gear/item_homebound_badge.png",
		"assets/ui/gear/item_homebound_core.png",
		"assets/ui/gear/item_homebound_glove.png",
		"assets/ui/gear/item_homebound_goggle.png",
		"assets/ui/gear/item_homebound_watch.png",
		"assets/ui/gear/item_ironfist_badge.png",
		"assets/ui/gear/item_ironfist_core.png",
		"assets/ui/gear/item_ironfist_glove.png",
		"assets/ui/gear/item_ironfist_goggle.png",
		"assets/ui/gear/item_ironfist_watch.png",
		"assets/ui/gear/item_plain_badge.png",
		"assets/ui/gear/item_plain_core.png",
		"assets/ui/gear/item_plain_glove.png",
		"assets/ui/gear/item_plain_goggle.png",
		"assets/ui/gear/item_plain_watch.png",
		"assets/ui/gear/item_scavenger_badge.png",
		"assets/ui/gear/item_scavenger_core.png",
		"assets/ui/gear/item_scavenger_glove.png",
		"assets/ui/gear/item_scavenger_goggle.png",
		"assets/ui/gear/item_scavenger_watch.png",
		"assets/ui/gear/item_symbiosis_badge.png",
		"assets/ui/gear/item_symbiosis_core.png",
		"assets/ui/gear/item_symbiosis_glove.png",
		"assets/ui/gear/item_symbiosis_goggle.png",
		"assets/ui/gear/item_symbiosis_watch.png"
	],
	"card": [
		"assets/inherit/card_back_mono.png"
	],
	"realms": [
		"assets/ui/realm/realm_1.png",
		"assets/ui/realm/realm_2.png",
		"assets/ui/realm/realm_3.png",
		"assets/ui/realm/realm_4.png",
		"assets/ui/realm/realm_5.png",
		"assets/ui/realm/realm_6.png",
		"assets/ui/realm/realm_7.png",
		"assets/ui/realm/realm_8.png"
	],
	"wheel": [
		"assets/models/fajue/feng_huo_lun_FengHuoLun_L.png",
		"assets/models/fajue/feng_huo_lun_FengHuoLun_T.png"
	]
}
const PAGE := 15

var _phase := ""
var _out := ""
var _failed := false
var _formats := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf136-phase="):
			_phase = arg.trim_prefix("--pf136-phase=")
		if arg.begins_with("--pf136-out="):
			_out = arg.trim_prefix("--pf136-out=")
	if _phase not in ["before", "after"] or not _out.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("PF136 需要图形窗口、--pf136-phase=before 或 after、--pf136-out=绝对目录")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("PF136 无法创建目录 ", _out)
		quit(2)
		return
	for key in ClassDB.class_get_enum_constants("Image", "Format"):
		_formats[ClassDB.class_get_integer_constant("Image", key)] = key
	_run.call_deferred()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	await process_frame
	for group in GROUPS:
		var paths: Array = GROUPS[group]
		for first in range(0, paths.size(), PAGE):
			var sheet := ColorRect.new()
			sheet.size = Vector2(1280, 720)
			sheet.color = Color("232732")
			root.add_child(sheet)
			for k in range(first, mini(first + PAGE, paths.size())):
				_tile(sheet, group, paths[k], k, paths.size())
			await process_frame
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var output := _out.path_join("%s_%s_%02d.png" % [_phase, group, 1 + floori(first / float(PAGE))])
			if frame == null or frame.get_size() != Vector2i(1280, 720) or frame.save_png(output) != OK:
				printerr("PF136 截图失败或尺寸不符 ", output)
				_failed = true
			else:
				print("PF136 sheet=", output, " texture_mem=", Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
			sheet.free()
	print("PF136 phase=", _phase, " ok=", not _failed)
	quit(1 if _failed else 0)


func _tile(sheet: Control, group: String, path: String, k: int, count: int) -> void:
	var tex := load("res://" + path) as Texture2D
	var image := tex.get_image() if tex != null else null
	if image == null or image.is_empty():
		printerr("PF136 无法读取 ", path)
		_failed = true
		return
	# 读取导入后纹理，不能用源 PNG 尺寸或桌面读回值替代手机 GPU 实测。
	print("PF136 ", group, " #", k + 1, " ", path, " tex=", tex.get_size(), " image=", image.get_size(),
		" format=", _formats.get(image.get_format(), image.get_format()), " mips=", image.get_mipmap_count(),
		" readback_bytes=", image.get_data_size())
	var slot := k % PAGE
	var pos := Vector2(256 * (slot % 5), 240 * floori(slot / 5.0))
	var size := Vector2(256, 240)
	if count <= 2:
		pos = Vector2(640 * slot, 0)
		size = Vector2(640, 720)
	var title := Label.new()
	title.text = "%s %02d" % [group, k + 1]
	title.position = pos + Vector2(8, 1)
	sheet.add_child(title)
	if group == "gear" or group == "realms":
		# 同时保留近看大图和背包小图，透明描边在浅底上更容易检查。
		_draw_tex(sheet, tex, pos + Vector2(4, 34), Vector2(184, 184))
		var pad := ColorRect.new()
		pad.position = pos + Vector2(192, 94)
		pad.size = Vector2(60, 60)
		pad.color = Color("c7c5bc")
		sheet.add_child(pad)
		_draw_tex(pad, tex, Vector2(2, 2), Vector2(56, 56))
	else:
		_draw_tex(sheet, tex, pos + Vector2(8, 30), size - Vector2(16, 38))


func _draw_tex(parent: Control, tex: Texture2D, pos: Vector2, size: Vector2) -> void:
	var tile := TextureRect.new()
	tile.texture = tex
	tile.position = pos
	tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tile.size = size
	parent.add_child(tile)

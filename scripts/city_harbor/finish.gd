extends RefCounted
## 只持有图内材质上的引用。Content 卸载后不留静态强引用。由 Godot 导入器切分和生成 mip。
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const PACK := "map_shibuya"
const PAGE := "textures/hb_swatches.png"

static func kit(content: Node) -> TextureLayered:
	if content == null or not bool(content.call("is_ready",PACK)):
		return null
	var result := CityArt.fetch(content, "textures/hb_kit.png", "TextureLayered") as TextureLayered
	if result != null and result.get_layers() == 48:
		return result
	return null

static func botany(content: Node) -> TextureLayered:
	if content == null or not bool(content.call("is_ready",PACK)):
		return null
	var fans := CityArt.fetch(content, "textures/hb_botany.png", "TextureLayered") as TextureLayered
	if fans != null and fans.get_layers() == 12:
		return fans
	push_warning("[harbor] 未找到叶簇图集")
	return null

static func dress(mat: ShaderMaterial) -> void:
	if mat == null or mat.shader == null:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var loader := tree.root.get_node_or_null("Content")
	if loader == null or not bool(loader.call("is_ready",PACK)):
		return
	var book := CityArt.fetch(loader, PAGE, "TextureLayered") as TextureLayered
	if book == null or book.get_layers() != 128 or book.get_width() not in [160, 256] or book.get_width() != book.get_height():
		push_warning("[harbor] 涩谷表面材质数组缺失，暂用底色")
		return
	mat.set_shader_parameter("hb_book",book)
	mat.set_shader_parameter("hb_stock",true)

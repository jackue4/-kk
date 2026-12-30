extends RefCounted
## 涩谷·樱丘街区（MC-01）· 材质：一份表面材质（房子 / 路 / 小件，贴图数组 + 招牌图集 + 商品图集）、一份树叶材质。样板间和关卡共用，保证看到的一样。
## 表面、招牌和店内陈设由 _tasks/harbor 生成，室外用品和店内陈设共用八层数组。

const CityArt := preload("res://scripts/city_harbor/palette.gd")
const PACK := "map_shibuya"
const SH_SURF := preload("res://shaders/city_machi/mc_surf.gdshader")
const CityLite := preload("res://scripts/city/city_lite.gd")
const CityArea := preload("res://scripts/city/city_area.gd")
const SH_LEAF := preload("res://shaders/city_machi/mc_leaf.gdshader")
const COLS := 7
const LAYERS := 28

var mobile := false
var compat := false
var surf: ShaderMaterial
var leaf: ShaderMaterial
var night := 0.0
var rain := 0.0
var raw := false                   # 样板间：直接读源图，不等导入
var _content: Node


func _init(is_mobile: bool) -> void:
	mobile = is_mobile
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _tex(rel: String) -> Texture2D:
	if _content == null or not bool(_content.call("is_ready", PACK)):
		return null
	return CityArt.fetch(_content, rel, "Texture2D") as Texture2D


# 样板间显式指定 raw 时仍可核对刚生成、尚未导入的源图；正式关卡不回读显存。
func _raw_array() -> TextureLayered:
	var big := Image.load_from_file(ProjectSettings.globalize_path("res://content/%s/textures/mc_surf.webp" % PACK)) if raw else null
	if big == null:
		push_warning("[city-machi] 表面贴图没取到，用白图代替")
		big = Image.create(COLS * 4, 16, false, Image.FORMAT_RGB8)
		big.fill(Color.WHITE)
	big.convert(Image.FORMAT_RGB8)
	var s := big.get_width() / COLS
	var ims: Array[Image] = []
	for i in LAYERS:
		var im := big.get_region(Rect2i((i % COLS) * s, (i / COLS) * s, s, s))
		if mobile and s > 256:
			im.resize(256, 256, Image.INTERPOLATE_BILINEAR)
		im.generate_mipmaps()
		ims.append(im)
	var arr := Texture2DArray.new()
	arr.create_from_images(ims)
	return arr


## step = 每做一小步让一帧的回调（进图黑幕里用），可以不给
func load_all(content: Node, step := Callable()) -> void:
	_content = content
	var arr := _raw_array() if raw else preload("res://scripts/city_harbor/finish.gd").kit(content)
	if arr == null:
		# PF-155：手机与桌面各自保留原层尺寸，整包只取本档的离线数组。
		if content != null and bool(content.call("is_ready", PACK)):
			var rel := "textures/mc_surf_s.webp" if mobile else "textures/mc_surf.webp"
			arr = content.call("load_res", PACK, rel, "TextureLayered") as TextureLayered
		if arr == null:
			arr = _raw_array()
	if step.is_valid():
		await step.call()
	surf = ShaderMaterial.new()
	surf.shader = CityLite.surf(SH_SURF)
	CityLite.join(surf)
	preload("res://scripts/city_harbor/finish.gd").dress(surf)
	surf.set_shader_parameter("srgb_in", not compat)
	surf.set_shader_parameter("alb", 0.90 if compat else 1.0)
	surf.set_shader_parameter("surf", arr)
	if content != null and bool(content.call("is_ready", PACK)):
		var shops := CityArt.fetch(content, "textures/hb_machi.png", "TextureLayered") as TextureLayered
		if shops != null and shops.get_layers() == 8:
			surf.set_shader_parameter("hb_machi",shops)
		else:
			push_warning("[city-machi] 陈列图集未挂载")
	if step.is_valid():
		await step.call()
	var field := _tex("textures/hb_center.png")
	if field:
		surf.set_shader_parameter("hb_center",field)
		surf.set_shader_parameter("hb_center_on",1.0)
	surf.set_shader_parameter("petal", _tex("textures/hb_petals.webp"))
	if step.is_valid():
		await step.call()
	leaf = ShaderMaterial.new()
	leaf.shader = CityLite.leaf(SH_LEAF)
	CityLite.join(leaf)
	leaf.set_shader_parameter("srgb_in", not compat)
	leaf.set_shader_parameter("alb", 0.90 if compat else 1.0)
	leaf.set_shader_parameter("hb_tree",preload("res://scripts/city_harbor/finish.gd").botany(content))
	leaf.set_shader_parameter("sway", 0.02 if mobile else 0.05)
	leaf.set_shader_parameter("puff", 0.6)
	leaf.set_shader_parameter("edge_k", 0.5)
	leaf.set_shader_parameter("trans_k", 1.0)


## 入夜几成（city_mood.gd 给）：招牌、店里的灯亮起来
func set_night(n: float) -> void:
	night = n
	if surf != null:
		CityArea.put(surf, "glow", lerpf(1.0, 2.2, n) * (1.5 if compat else 1.0))
		CityArea.put(surf, "night", n)

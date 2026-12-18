extends RefCounted
## 涩谷·樱丘街区（MC-01）· 材质：一份表面材质（房子 / 路 / 小件，贴图数组 + 招牌图集 + 商品图集）、一份树叶材质。样板间和关卡共用，保证看到的一样。
## 贴图在 content/map_shibuya/textures/mc_*，由 _tasks/city_machi/tex_*.py 画。故意不写 class_name。

const PACK := "map_shibuya"
const SH_SURF := preload("res://shaders/city_machi/mc_surf.gdshader")
const SH_LEAF := preload("res://shaders/city_machi/mc_leaf.gdshader")
const COLS := 7
const LAYERS := 28

var mobile := false
var compat := false
var surf: ShaderMaterial
var leaf: ShaderMaterial
var night := 0.0
var raw := false                   # 样板间：直接读源图，不等导入
var _content: Node


func _init(is_mobile: bool) -> void:
	mobile = is_mobile
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _tex(rel: String) -> Texture2D:
	if _content == null or not bool(_content.call("is_ready", PACK)):
		return null
	return _content.call("load_res", PACK, rel, "Texture2D") as Texture2D


func _image(rel: String) -> Image:
	if raw:
		return Image.load_from_file(ProjectSettings.globalize_path("res://content/%s/%s" % [PACK, rel]))
	var t := _tex(rel)
	var im: Image = t.get_image() if t != null else null
	if im != null and im.is_compressed():
		im.decompress()
	return im


## step = 每做一小步让一帧的回调（进图黑幕里用），可以不给
func load_all(content: Node, step := Callable()) -> void:
	_content = content
	var big := _image("textures/mc_surf.webp")
	if big == null:
		push_warning("[city-machi] 表面贴图没取到，用白图代替")
		big = Image.create(COLS * 4, 16, false, Image.FORMAT_RGB8)
		big.fill(Color.WHITE)
	big.clear_mipmaps()
	big.convert(Image.FORMAT_RGB8)
	var s := big.get_width() / COLS
	var ims: Array[Image] = []
	for i in LAYERS:
		var im := big.get_region(Rect2i((i % COLS) * s, (i / COLS) * s, s, s))
		if mobile and s > 256:
			im.resize(256, 256, Image.INTERPOLATE_BILINEAR)
		im.generate_mipmaps()
		ims.append(im)
		if step.is_valid():
			await step.call()
	var arr := Texture2DArray.new()
	arr.create_from_images(ims)
	surf = ShaderMaterial.new()
	surf.shader = SH_SURF
	surf.set_shader_parameter("srgb_in", not compat)
	surf.set_shader_parameter("alb", 0.90 if compat else 1.0)
	surf.set_shader_parameter("surf", arr)
	surf.set_shader_parameter("signs", _mip("textures/mc_sign.webp"))
	surf.set_shader_parameter("goods", _mip("textures/mc_goods.webp"))
	surf.set_shader_parameter("petal", _mip("textures/mc_petal.webp"))
	if step.is_valid():
		await step.call()
	leaf = ShaderMaterial.new()
	leaf.shader = SH_LEAF
	leaf.set_shader_parameter("srgb_in", not compat)
	leaf.set_shader_parameter("alb", 0.90 if compat else 1.0)
	leaf.set_shader_parameter("leaf", _mip("textures/mc_leaf.webp"))
	leaf.set_shader_parameter("sway", 0.02 if mobile else 0.05)
	leaf.set_shader_parameter("puff", 0.6)
	leaf.set_shader_parameter("edge_k", 0.5)
	leaf.set_shader_parameter("trans_k", 1.0)


func _mip(rel: String) -> Texture2D:
	var im := _image(rel)
	if im == null:
		return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## 入夜几成（city_mood.gd 给）：招牌、店里的灯亮起来
func set_night(n: float) -> void:
	night = n
	if surf != null:
		surf.set_shader_parameter("glow", lerpf(1.0, 2.2, n) * (1.5 if compat else 1.0))
		surf.set_shader_parameter("night", n)

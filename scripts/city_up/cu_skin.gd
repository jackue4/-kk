extends Node
## CU-01 涩谷全城升级 · 高楼墙面贴图（shaders/city_up/cu_bldg.gdshaderinc）。
## 载入 content/map_shibuya/textures/cu_skin.png（导入成 Texture2DArray，Basis 压缩 + mip，不在 CPU 上生成 mip），
## 把参数放进 skin，由 city_mood._push_mats 和 CL-01 的店面贴图一起灌给所有楼体材质（完整楼 / 远景 / DK 块 / 看穿版）。
## `-- --city-up=off` 关掉 = 原来的画法。故意不写 class_name。

const PACK := "map_shibuya"
const REL := "textures/cu_skin.png"
const CuRain := preload("res://scripts/city_up/cu_rain.gd")
const CuSites := preload("res://scripts/city_up/cu_sites.gd")

var skin := {}                       # 灌给楼体材质的参数
var screens := {}                    # 灌给广告牌材质的参数（新屏幕从城内材质共享节目单）
var rain: Node3D = null              # 雨夜的雨丝 / 溅点（cu_rain.gd），雨多大由 city_mood 给
var sites: Node3D = null             # 新场地（cu_sites.gd）：海湾新城、悬索桥、地标塔、游乐园、工地、沙排


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-up=off")


func setup(lv: Node) -> void:
	rain = CuRain.new()
	rain.name = "CuRain"
	add_child(rain)
	rain.call("setup", lv)
	sites = CuSites.new()
	sites.name = "CuSites"
	add_child(sites)
	await sites.call("setup", lv)
	if not is_inside_tree():
		return
	var content: Node = lv.get_node_or_null("/root/Content")
	# 导入后是 CompressedTexture2DArray（不是 Texture2DArray 的子类），按 TextureLayered 取
	var body := (lv.get("world") as Node).get("mat_bldg") as ShaderMaterial
	var tex: TextureLayered = body.get_shader_parameter("hb_book") as TextureLayered if body else null
	if tex == null:
		tex = _load(content, REL, "TextureLayered") as TextureLayered
	if tex == null:
		push_warning("[city-up] 墙面贴图没取到，楼照原来的画")
		return
	skin = {"cu_t": tex, "cu_on": 1.0, "cel_band": 1.0}
	var props := (lv.get("world") as Node).get("props") as Node
	var boards := props.get("board_mat") as ShaderMaterial if props else null
	if boards != null and boards.get_shader_parameter("channel") != null:
		screens = {"cu_scr_on":1.0, "cu_scr_n":20}
	else:
		var scr := _load(content, "textures/cu_screens.png", "Texture2D") as Texture2D
		if scr != null:
			screens = {"cu_scr": scr, "cu_scr_on": 1.0}
	print("[city-up] 高楼墙面贴图 %d 层 %d²" % [tex.get_layers(), tex.get_width()])


func _load(content: Node, rel: String, hint: String) -> Resource:
	var r: Resource = null
	if content != null and bool(content.call("is_ready", PACK)):
		r = content.call("load_res", PACK, rel, hint) as Resource
	if r == null and ResourceLoader.exists("res://content/%s/%s" % [PACK, rel]):
		r = load("res://content/%s/%s" % [PACK, rel])
	return r


## city_mood 按时辰混出来的雨量 0~1
func set_rain(v: float) -> void:
	if rain != null:
		rain.call("set_k", v)


## city_mood 的夜色 0~1：新场地自己载的贴图材质（没开樱丘街区时）要跟着亮灯
func set_night(n: float) -> void:
	if sites != null:
		sites.call("set_night", n)

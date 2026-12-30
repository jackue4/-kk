extends RefCounted
## PF-182 弱显卡档：涩谷的着色器在这里换成精简版。只在兼容渲染器生效，桌面 Forward+ 永远拿到原着色器。故意不写 class_name。
## 谁用精简版：
##   · 玩家选了画质档：低档用，中 / 高 / 极高不用（quality.gd 的 lite_city）
##   · 没选档：低内存档（mem_tier.gd 的统一判定）和原生安卓的中低端显卡用，其余不用
##   · 命令行 --pf182-lite / --pf182-no-lite 强制，--pf182-baseline 等于 no-lite
## 手机中档（mid()）：不算弱的手机用。地面换 city_ground_mid（材质、砖缝、标线都在，取样排好了队），楼体用精简片元，
##   街道、天空、招牌仍是原着色器。黑鲨 4S（骁龙 870）满分辨率一帧：原版地面 55 ms → 4.6 ms，精品楼 10 ms → 1.4 ms。
##   命令行 --pf182-mid 在电脑上强制打开，--pf182-no-mid 关掉做对照
## 精简版怎么来：
##   · FILES：另有一份独立文件，参数名相同，直接换
##   · BODIES：沿用原 include 的参数、顶点段和破坏接口，只把片元换成精简片元。拼成一整份源码，看穿效果（cl_wall.weave）才认得出结构
##   · 其余：在原源码前面加 #define HB_LITE，由各 include 自己的分支收细节
## 受光的着色器再接上 hb_air.gdshaderinc，环境光和雾自己算（见 one()）。
## 运行时拼出来的 Shader 没有资源路径，按文件名认着色器的地方一律用 file_of()。

const MemTier := preload("res://scripts/mem_tier.gd")
const Quality := preload("res://scripts/quality.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")

const STREET := "res://shaders/city/hb_street_lite.gdshader"      # city_cel.gd 合并着色器（UNI_BODY）的重写版
const FILES := {"city_ground.gdshader": "res://shaders/city/city_ground_lite.gdshader"}
const CITY := ["res://shaders/city/city_bldg.gdshaderinc", "res://shaders/city/city_bldg_lite.gdshaderinc"]
const HERO := ["res://shaders/city_hero/hr_bldg.gdshaderinc", "res://shaders/city_hero/hr_bldg_lite.gdshaderinc"]
const BODIES := {
	"city_bldg.gdshader": [CITY, ""], "city_bldg_dk.gdshader": [CITY, "#define DK_HIDE\n"], "city_dk.gdshader": [CITY, "#define DK_QUAD\n"],
	"hr_bldg.gdshader": [HERO, "#define HB_SOLID\n"], "hr_bldg_dk.gdshader": [HERO, "#define DK_HIDE\n"],
}
const CUTS := {"hr_bldg.gdshader": [HERO, "#define HB_CUT\n"]}      # 正片不带 discard，要镂空的件由它在第二遍补画，见 hr_bldg.gdshaderinc 的顶点段

# 街区、海岸的表面：手机中档也走 HB_LITE。值是各段地方专用的代码，默认全带，city_area.gd 再按地块减
const SURF := {
	"mc_surf.gdshader": ["MC_ISLE"], "ce_surf.gdshader": [], "co_road.gdshader": [],
	"co_surf.gdshader": ["CO_HAMA"], "co_land.gdshader": ["CO_HAMA", "CO_MEADOW", "CO_PATH", "CO_QUAY"],
}

# 街区树叶：手机上环境光和雾自己算，叶簇一次取样。树多的岛上省得最多
const LEAF := ["mc_leaf.gdshader"]

# 手机上分两遍画的地图包着色器：先画不镂空的大面，再补小件，见各自的顶点段
const PAIRS := ["hb_hama.gdshader"]

const MID := {"city_ground.gdshader": "res://shaders/city/city_ground_mid.gdshader"}

static var towns := 0        # 场上有几座涩谷。街道通用材质别的地图也用，只有涩谷在场时才换（那边没人同步环境光）
static var _street := {}
static var _air: Variant = null       # 环境光和雾压成的一个矩阵，见 hb_air.gdshaderinc
static var _air_was: Array = []
static var _mats: Array[WeakRef] = []      # 登记过的材质
static var _sweep := 256
static var _cache := {}      # 原路径 → 弱引用。材质用着就在，回城后跟着材质一起释放


static func on() -> bool:
	var args := OS.get_cmdline_user_args()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or args.has("--pf182-no-lite") or PerfFlags.baseline("PF-182", args):
		return false
	if args.has("--pf182-lite"):
		return true
	return bool(Quality.value("lite_city", weak()))


## 没选画质档时，这台机器算不算弱显卡
static func weak() -> bool:
	return MemTier.low_mem or (OS.has_feature("android") and MemTier.gpu_low(RenderingServer.get_video_adapter_name()) != "")


## 不算弱的手机。原着色器按桌面显卡写，骁龙 870 上光地面就要 55 ms，手选「高」也一样跑不动，所以只看是不是手机。
static func mid() -> bool:
	var args := OS.get_cmdline_user_args()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or args.has("--pf182-no-mid") or args.has("--pf182-no-lite") \
			or PerfFlags.baseline("PF-182", args) or on():
		return false
	return args.has("--pf182-mid") or OS.has_feature("android") or OS.has_feature("ios") or MemTier.mobile_family(MemTier.info) != ""


## parts：街区表面只带哪几段地方专用的代码（SURF），不给就全带
static func pick(src: Shader, parts: Variant = null) -> Shader:
	if src == null or src.has_meta("lite_of"):
		return src
	var path := src.resource_path
	var file := path.get_file()
	var half := mid()
	if not on() and not (half and (MID.has(file) or BODIES.has(file) or (SURF.has(file) or LEAF.has(file)) and split_on())):
		return src
	var files := MID if half else FILES
	var head := "#define HB_LITE\n"
	for part: String in (parts if parts != null else SURF.get(file, [])):
		head += "#define %s\n" % part
	# 玩家在设置里换档后两份都可能还活着，按档分开记
	var slot := path + ("|mid" if half else "") + (head if SURF.has(file) else "")
	var held := _cache.get(slot) as WeakRef
	if held != null and held.get_ref() != null:
		return held.get_ref() as Shader
	var out: Shader = null
	if files.has(file):
		out = load(str(files[file])) as Shader
	else:
		var code := _body(BODIES[file]) if BODIES.has(file) else head + src.code
		if code == "":
			return src
		out = Shader.new()
		out.code = _tree(code) if LEAF.has(file) else one(code)
	if out == null:
		push_warning("[PF182] 没有拼出精简着色器，沿用原版：" + path)
		return src
	out.set_meta("lite_of", path)
	tag(out)
	_cache[slot] = weakref(out)
	return out


## 精简版实墙的第二遍：只画栏杆、招牌这些镂空件。没有这一遍的着色器和原版返回 null
static func cut_of(sh: Shader) -> Shader:
	var file := file_of(sh)
	if sh == null or not sh.has_meta("lite_of") or not CUTS.has(file):
		return null
	var out := Shader.new()
	out.code = one(_body(CUTS[file]))
	out.set_meta("lite_of", str(sh.get_meta("lite_of")))
	tag(out)
	return out


## 手机（弱机和中档）用不用拆开的街区、海岸、天空着色器。--bs-surf=off 关掉做对照
static func split_on() -> bool:
	return (on() or mid()) and not OS.get_cmdline_user_args().has("--bs-surf=off")


## 街区、海岸的表面。别的着色器原样返回
static func surf(src: Shader) -> Shader:
	return pick(src) if src != null and SURF.has(src.resource_path.get_file()) and split_on() else src


## 街区树叶。别的着色器原样返回。复制出来的材质也要 join()，它们一直在场上
static func leaf(src: Shader) -> Shader:
	return pick(src) if src != null and LEAF.has(src.resource_path.get_file()) and split_on() else src


## 树叶的受光函数写在片元后面，one() 要求片元在最后，先挪到前面
static func _tree(code: String) -> String:
	var frag := code.find("void fragment()")
	var lit := code.find("void light()")
	if frag < 0 or lit < frag:
		return code
	return one(code.left(frag) + code.substr(lit) + "\n" + code.substr(frag, lit - frag), true)


## 两遍画的一对 [大面, 小件]。桌面和不分的着色器返回空
static func pair(src: Shader) -> Array[Shader]:
	var out: Array[Shader] = []
	if src == null or not PAIRS.has(src.resource_path.get_file()) or not split_on():
		return out
	for part: String in ["HB_SOLID", "HB_CUT"]:
		var sh := Shader.new()
		sh.code = one("#define HB_LITE\n#define %s\n" % part + src.code)
		sh.set_meta("lite_of", src.resource_path)
		tag(sh)
		out.append(sh)
	return out


## 涩谷的天，手机上不带银河和现算云那两大段
static func sky(src: Shader) -> Shader:
	if src == null or src.has_meta("lite_of") or not split_on():
		return src
	if _sky != null and _sky.get_meta("lite_of") == src.resource_path:      # 建场时先做好的那份
		return _sky
	var sh := Shader.new()
	sh.code = "#define SKY_BANKS\n" + src.code
	sh.set_meta("lite_of", src.resource_path)
	_sky = sh
	return sh


static var _sky: Shader


## 着色器对应的源文件名，精简版也返回原来的名字
static func file_of(sh: Shader) -> String:
	return str(sh.get_meta("lite_of", sh.resource_path)).get_file() if sh != null else ""


## 地面精简版平时不带街道分区和旧 RGBA 图那两支，用得上的图（单机扩展地图、旧数据对照）在这里换成带的
static func ground_any(sh: Shader) -> Shader:
	if sh == null or not sh.has_meta("lite_of") or sh.has_meta("ground_any"):
		return sh
	var out := Shader.new()
	# 手机中档的地面也没有这两支，这类图退到弱机那份
	out.code = "#define GND_ANY\n" + (load(str(FILES["city_ground.gdshader"])) as Shader).code
	out.set_meta("lite_of", sh.get_meta("lite_of"))
	out.set_meta("ground_any", true)
	tag(out)
	return out


## 街上现拼源码的通用材质（道具、街车、高架、树）用：涩谷在场而且走精简档时换成精简源码，否则原样返回。
## uni：city_cel.gd 的合并着色器，"" 普通、"elev" 高架、"debris" 碎块，各有一份重写版。别的源码不给。
static func street(code: String, uni: Variant = null) -> String:
	if towns <= 0 or not on():
		return code
	var key := code if uni == null else "uni " + str(uni)
	if not _street.has(key):
		if uni == null:
			_street[key] = one("#define HB_LITE\n" + code)
		else:
			_street[key] = ("#define UNI_%s\n" % str(uni).to_upper() if uni != "" else "") + one((load(STREET) as Shader).code)
	return _street[key]


## 引擎自带的环境光和雾在弱显卡上很贵，给受光的着色器接上 hb_air.gdshaderinc 自己算。画面差 1～3 级。
## 片元必须是源码里最后一个函数，而且自己写了 ALBEDO。
## lit：自己写了受光函数、没走通用受光 include 的着色器（树叶）传 true
static func one(code: String, lit := false) -> String:
	var head := "shader_type spatial;"
	if not code.contains(head) or code.contains("hb_air.gdshaderinc") or not (lit or code.contains("hb_sun.gdshaderinc") or code.contains("cel_light.gdshaderinc")):
		return code
	if OS.get_cmdline_user_args().has("--pf182-no-air"):      # 对照用：环境光和雾照旧交给引擎
		return code
	var modes := RegEx.create_from_string("(?m)^render_mode ")
	var extra := "render_mode ambient_light_disabled"
	var had := modes.search(code) != null
	code = modes.sub(code, extra + ", ", true)
	var at := code.find(head) + head.length()
	code = code.insert(at, ("" if had else "\n" + extra + ";") + "\n#include \"res://shaders/city/hb_air.gdshaderinc\"")
	var end := code.rfind("}")
	return code.insert(end, "\n\tAIR_END\n") if code.contains("void fragment()") else code


## 给自己算环境光和雾的着色器挂上登记入口。破坏套件不认识涩谷，只看着色器上有没有这个 meta。
static func tag(sh: Shader) -> void:
	if sh.code.contains("hb_air.gdshaderinc"):
		sh.set_meta("air", join)


## 用这类着色器新建的材质都要登记一次，环境光和雾才跟着变。别的材质传进来不理。
## 从登记过的材质复制出来的自带当时的值，活不过几秒的（倒下的楼、落下的广告牌）不用再登记。
static func join(mat: ShaderMaterial) -> void:
	if mat == null or mat.shader == null or not mat.shader.has_meta("air"):
		return
	if _air != null:
		mat.set_shader_parameter("air", _air)
	_mats.append(weakref(mat))
	if _mats.size() > _sweep:
		_mats = _mats.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
		_sweep = maxi(256, _mats.size() * 2)


## 整座城建好后补登一遍：各片区会从街树这类公用材质复制自己的一份，复制出来的不在登记表里，昼夜一变就停在旧颜色。返回补了几份
static func join_all(root: Node) -> int:
	if _mats.is_empty():
		return 0
	var known := {}
	for w: WeakRef in _mats:
		known[w.get_ref()] = true
	var added := 0
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var list: Array = [g.material_override]
		if g is MeshInstance3D:
			for s in g.get_surface_override_material_count():
				list.append(g.get_active_material(s))
		elif g is MultiMeshInstance3D and g.multimesh != null and g.multimesh.mesh != null:
			for s in g.multimesh.mesh.get_surface_count():
				list.append(g.multimesh.mesh.surface_get_material(s))
		for one_mat: Variant in list:
			var mat := one_mat as ShaderMaterial
			while mat != null and not known.has(mat):
				known[mat] = true
				if mat.shader != null and mat.shader.has_meta("air"):
					join(mat)
					added += 1
				mat = mat.next_pass as ShaderMaterial
	return added


## 每帧把环境里的数对一遍，变了才写。昼夜和 Boss 压暗天色是连着变的，差不到半级颜色的先攒着。
## 换算和引擎一致：颜色先转线性再乘能量。桌面和中高档一个材质都没登记，直接返回。
static func air(env: Environment) -> void:
	if env == null or _mats.is_empty():
		return
	var amb := env.ambient_light_color
	var fog := env.fog_light_color
	var now := [amb.r, amb.g, amb.b, env.ambient_light_energy, fog.r, fog.g, fog.b, env.fog_light_energy, env.fog_density if env.fog_enabled else 0.0,
			env.fog_depth_curve, env.fog_depth_begin * 0.01, env.fog_depth_end * 0.01]
	if _air != null and _air_was.size() == now.size():
		var same := true
		for i in now.size():
			if absf(float(now[i]) - float(_air_was[i])) > 0.002:
				same = false
				break
		if same:
			return
	_air_was = now
	amb = amb.srgb_to_linear() * env.ambient_light_energy
	fog = fog.srgb_to_linear() * env.fog_light_energy
	var k0 := Vector3.ZERO
	var k1 := Vector3.ZERO
	for i in 3:
		var lo := _unlin(_lin(0.2) * amb[i]) / 0.2
		k1[i] = (_unlin(_lin(0.8) * amb[i]) / 0.8 - lo) / 0.6
		k0[i] = lo - k1[i] * 0.2
	_air = Projection(Vector4(k0.x, k0.y, k0.z, env.fog_depth_begin), Vector4(k1.x, k1.y, k1.z, 1.0 / maxf(env.fog_depth_end - env.fog_depth_begin, 0.01)),
			Vector4(fog.r, fog.g, fog.b, float(now[8])), Vector4(env.fog_depth_curve, 0.0, 0.0, 0.0))
	var alive: Array[WeakRef] = []
	for w: WeakRef in _mats:
		var mat := w.get_ref() as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("air", _air)
			alive.append(w)
	_mats = alive


## 引擎屏幕色转线性用的近似式，和它的反函数
static func _lin(c: float) -> float:
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878)


static func _unlin(y: float) -> float:
	var lo := 0.0
	var hi := 2.0
	for i in 24:
		var mid := (lo + hi) * 0.5
		if _lin(mid) < y:
			lo = mid
		else:
			hi = mid
	return hi


static func _body(row: Array) -> String:
	var pair: Array = row[0]
	var head := load(str(pair[0])) as ShaderInclude
	var tail := load(str(pair[1])) as ShaderInclude
	var cut := head.code.find("void fragment()") if head != null else -1
	if cut < 0 or tail == null:
		return ""
	return "shader_type spatial;\n#define HB_LITE\n" + str(row[1]) + head.code.substr(0, cut) + "\n" + tail.code

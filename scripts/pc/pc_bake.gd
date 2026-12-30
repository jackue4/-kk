extends RefCounted
## PF-184：只给 Windows 原生客户端（Forward+）用的着色器整理。画面不变，去掉每个像素白算的部分。故意不写 class_name。
## 场景着色器里有一大把建场时定下、之后不再变的开关（贴图取没取到、分区图有没有）。它们是 uniform，显卡编译时不知道取值，
## 两边的代码都留着，寄存器也按两边留。这里等场建好，把当时的值写成常量再编一份，走不到的整段就没了。
## 之后还会变的（时辰、下雨、破坏）不能放进名单。

const PcKeep := preload("res://scripts/pc/pc_keep.gd")
const GRID := 2048               # 随机格点图边长，格号 −1024～1023


static func on() -> bool:
	return PcKeep.on() and not OS.get_cmdline_user_args().has("--pc-bake=off")


## 把 #include 展开成一份源码
static func open(code: String) -> String:
	var re := RegEx.create_from_string("(?m)^[ \\t]*#include[ \\t]+\"([^\"]+)\"[^\\n]*$")
	var out := ""
	var at := 0
	for m: RegExMatch in re.search_all(code):
		out += code.substr(at, m.get_start() - at)
		var inc := load(m.get_string(1)) as ShaderInclude
		if inc == null:
			return ""
		out += open(inc.code.replace("\r\n", "\n"))
		at = m.get_end()
	return out + code.substr(at)


## names 里的参数写成 mat 现在的值，返回整份源码。对不上返回空串，调用方照旧用原着色器
static func text(src: Shader, mat: ShaderMaterial, names: Array) -> String:
	var code := open(src.code.replace("\r\n", "\n"))
	if code.is_empty():
		return ""
	# 参数都声明在 fragment() 前面，只在那一段里找，后面几百行不用每个名字扫一遍
	var cut := code.find("\nvoid fragment()")
	var tail := code.substr(maxi(cut, 0)) if cut > 0 else ""
	if cut > 0:
		code = code.substr(0, cut)
	for nm: String in names:
		var re := RegEx.create_from_string("(?m)^[ \\t]*uniform[ \\t]+(\\w+)[ \\t]+" + nm + "[ \\t]*(:[^=;]*)?(=[^;]*)?;")
		var m := re.search(code)
		if m == null:
			continue
		var now: Variant = mat.get_shader_parameter(nm)
		var fixed := ""
		if now != null:
			fixed = _text(m.get_string(1), now)
		elif not m.get_string(3).is_empty():
			fixed = m.get_string(3).substr(1).strip_edges()
		if fixed.is_empty():
			continue
		code = code.substr(0, m.get_start()) + "const %s %s = %s;" % [m.get_string(1), nm, fixed] + code.substr(m.get_end())
	# 注释去掉：引擎逐字过预处理，每编一份都要走一遍
	return RegEx.create_from_string("//[^\\n]*").sub(code + tail, "", true)


## 整理过的源码前面加上 defines
static func build(code: String, defines: Array) -> Shader:
	var head := ""
	for one: String in defines:
		head += "#define %s\n" % one
	var out := Shader.new()
	out.code = head + code
	return out


static func _text(kind: String, v: Variant) -> String:
	match kind:
		"bool":
			return "true" if bool(v) else "false"
		"int":
			return str(int(v))
		"float":
			return _num(float(v))
		"vec2":
			return "vec2(%s, %s)" % [_num(v.x), _num(v.y)] if v is Vector2 else ""
		"vec3":
			return "vec3(%s, %s, %s)" % [_num(v.x), _num(v.y), _num(v.z)] if v is Vector3 else ""
		"vec4":
			return "vec4(%s, %s, %s, %s)" % [_num(v.x), _num(v.y), _num(v.z), _num(v.w)] if v is Vector4 else ""
	return ""


static func _num(v: float) -> String:
	var s := String.num(v, 7)
	return s if s.contains(".") else s + ".0"


# ---------- 随机格点图 ----------

## 着色器里 h21() 那套整数散列，格号 −1024～1023 各算一次存成图。八个后台任务分着算，返回还没填好的活，finish() 收
static func grid_begin() -> Array:
	var rows: Array = []
	rows.resize(16)
	var id := WorkerThreadPool.add_group_task(func(i: int) -> void: rows[i] = _rows(i), 16, 8, false, "PF-184 随机格点")
	return [id, rows]


static func grid_done(job: Array) -> bool:
	return WorkerThreadPool.is_group_task_completed(int(job[0]))


static func grid_finish(job: Array) -> Texture2D:
	WorkerThreadPool.wait_for_group_task_completion(int(job[0]))
	var all := PackedByteArray()
	for part: PackedByteArray in job[1]:
		all.append_array(part)
	return ImageTexture.create_from_image(Image.create_from_data(GRID, GRID, false, Image.FORMAT_R16, all))


static func _rows(part: int) -> PackedByteArray:
	var n := GRID / 16
	var out := PackedByteArray()
	out.resize(GRID * n * 2)
	var at := 0
	for j in n:
		var row := ((part * n + j - 1024) * 1013904223 + 31337) & 0xffffffff
		for i in GRID:
			var s := ((i - 1024) * 1664525 + row) & 0xffffffff
			s = ((s ^ (s >> 15)) * 2246822519) & 0xffffffff
			s = ((s ^ (s >> 13)) * 3266489917) & 0xffffffff
			out.encode_u16(at, int(float(s >> 8) / 16777216.0 * 65535.0 + 0.5))
			at += 2
	return out

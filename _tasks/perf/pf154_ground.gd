extends SceneTree
## PF-154：只在离线自检中展开广场两道收边的共同覆盖率，正式材质仍然保留。
## --pf154-out=已存在的验收目录绝对路径 时额外输出一份试样，供同场双视口核对。

const GROUND := "res://shaders/tokyo_tower/tt_ground.gdshader"
# 复用同一处候选文段，防止离线检查与实房逐像素比对测成两个版本。
const Example := preload("res://_tasks/sim_test/pf154_room.gd")
const BASE_LF := Example.BASE_LF
const A := Example.A
const B := Example.B


func _candidate(source: String) -> String:
	if source.sha256_text() != BASE_LF or source.count(A) != 1:
		return ""
	return source.replace(A, B)


# 展开原来的 band 和试样局部变量。逐字符比较整个程序，顶点、条件、导数、隐式采样和混色次序均须相同。
func _same(a: String, b: String) -> bool:
	if a.sha256_text() != BASE_LF or a.count(A) != 1 or b.count(B) != 1:
		return false
	var before := a.replace("band(0.0, 0.9, pz, px)", "aastep(0.0, pz, px) * (1.0 - aastep(0.9, pz, px))")
	before = before.replace("band(0.9, 1.05, pz, px)", "aastep(0.9, pz, px) * (1.0 - aastep(1.05, pz, px))")
	var body := B.substr(B.find("\t\tslab = mix"))
	body = body.replace("slab_begin", "aastep(0.0, pz, px)").replace("slab_join", "aastep(0.9, pz, px)")
	return before == b.replace(B, body)


func _aa(edge: float, pz: float, px: float) -> float:
	return smoothstep(edge - px * 0.5, edge + px * 0.5, pz)


func _weights(pz: float, px: float) -> bool:
	var left := _aa(0.0, pz, px) * (1.0 - _aa(0.9, pz, px))
	var right := _aa(0.9, pz, px) * (1.0 - _aa(1.05, pz, px))
	var begin := _aa(0.0, pz, px)
	var joint := _aa(0.9, pz, px)
	return left == begin * (1.0 - joint) and right == joint * (1.0 - _aa(1.05, pz, px)) \
			and _aa(0.0, pz, px) == begin


# 不在工程里落第二份着色器，也不覆盖别轮实测。只认本项目及其模拟副本所属的 artifacts 子目录。
func _save(folder: String, code: String) -> bool:
	var project := ProjectSettings.globalize_path("res://").replace("\\", "/").trim_suffix("/")
	var artifacts := project.get_base_dir().path_join("artifacts")
	if project.ends_with("/artifacts/web-pf58/project_sim"):
		artifacts = project.get_base_dir().get_base_dir()
	var dest := folder.replace("\\", "/").simplify_path()
	if not dest.is_absolute_path() or not dest.begins_with(artifacts + "/") or not DirAccess.dir_exists_absolute(dest):
		return false
	var path := dest.path_join("pf154_ground_B.gdshader.txt")
	if FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var bytes := code.replace("\n", "\r\n").to_utf8_buffer()
	f.store_buffer(bytes)
	f.close()
	print("PF154 B ", path)
	return bytes == FileAccess.get_file_as_bytes(path)


func _initialize() -> void:
	var a := FileAccess.get_file_as_string(GROUND).replace("\r\n", "\n")
	var b := _candidate(a)
	var ok := _same(a, b)
	# 反例必须拒绝：同版、锚点重复、顶点变化、阈值变化、导数改写及水面采样移位。
	for bad: String in [a, b + B, b.replace("v_wp = VERTEX;", "v_wp = -VERTEX;"),
			b.replace("if (w > 0.01)", "if (w > 0.02)"), b.replace("fwidth(p.x)", "abs(p.x)"),
			b.replace("TIME * 0.35", "TIME * 0.36"), b.replace("0.9, pz, px", "0.899, pz, px")]:
		ok = ok and not _same(a, bad)
	# 按地类图 B 通道穷举纹素中心，再补连续插值碰到边界及两侧的情况。仅为标量验证，不代替驱动逐像素对照。
	var n := 0
	for px: float in [0.004, 0.04, 0.1, 0.5, 1.0, 2.0, 4.0, 8.0]:
		for channel in 256:
			ok = _weights((channel - 128.0) / 127.0 * 8.0, px) and ok
			n += 1
		for edge: float in [0.0, 0.9, 1.05]:
			for offset: float in [-0.500001, -0.5, -0.499999, 0.0, 0.499999, 0.5, 0.500001]:
				ok = _weights(edge + offset * px, px) and ok
				n += 1
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf154-out="):
			ok = ok and _save(arg.trim_prefix("--pf154-out="), b)
	print("PF154 ok=", ok, " scalar=", n, " A_lf=", a.sha256_text(), " B_lf=", b.sha256_text())
	quit(0 if ok else 1)

extends SceneTree
## PF-62a 内容包接口自检：示例包 ensure 就绪、path 正确、release 后无残留引用、依赖违规能报错。
## 跑法（主控）：
##   Godot_v4.7.2-stable_win64_console.exe --path 游戏源码 -s res://_tasks/perf/pf62a_content_selftest.gd
##   （不需要渲染，加 --headless 也行；编辑器窗口版同样跑这一条）
## 末行 `PF62A RESULT pass=<bool> …`，失败退出码 1。
## 中途会有若干 `[content] …` ERROR / WARNING：那是故意构造的违规声明，属于预期输出，pass 只看本脚本的核对项。
## 用一个新建的 content.gd 实例做核对，不动自动加载的 Content 的状态；自动加载只核对是否已注册。

const ContentScript := preload("res://scripts/content/content.gd")
const ContentPack := preload("res://scripts/content/content_pack.gd")
const EX := "common_example"

var _fails: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_fails.append(what)


func _run() -> void:
	print("PF62A 内容包接口自检开始")

	# 1. 自动加载已注册
	_check(ProjectSettings.get_setting("autoload/Content", "") == "*res://scripts/content/content.gd", "project.godot 注册了自动加载 Content")
	_check(root.get_node_or_null("Content") != null, "运行时存在 /root/Content")

	var c: ContentScript = ContentScript.new()
	c.name = "ContentUnderTest"
	root.add_child(c)
	var events: Array = []
	c.progress.connect(func(pack: String, st: int, _d: int, _t: int) -> void: events.append([pack, st]))
	var st_ready: int = ContentScript.Stage.READY
	var st_none: int = ContentScript.Stage.NONE
	var st_failed: int = ContentScript.Stage.FAILED

	# 2. path
	print("[path]")
	_check(c.path(EX, "materials/example.tres") == "res://content/common_example/materials/example.tres", "path 返回 res://content/<包>/<相对路径>")
	_check(c.path(EX, "data/sub/x.bin") == "res://content/common_example/data/sub/x.bin", "path 支持多级子目录")
	print("  （下面 3 条 ERROR 为预期：非法相对路径 / 非固定子目录 / 非法包名）")
	_check(c.path(EX, "../secret.tres") == "", "path 拒绝 ..")
	_check(c.path(EX, "misc/a.png") == "", "path 拒绝非固定子目录")
	_check(c.path("Example", "data/a.json") == "", "path 拒绝非法包名")

	# 3. 示例包 ensure 就绪
	print("[ensure 示例包]")
	var err0: int = (c.get_errors() as PackedStringArray).size()
	_check(c.ensure(EX) == true, "ensure(common_example) 立即返回 true")
	_check(c.is_ready(EX), "is_ready(common_example)")
	_check(c.stage(EX) == st_ready, "stage = READY")
	_check(c.refcount(EX) == 1, "引用计数 = 1")
	_check((c.get_errors() as PackedStringArray).size() == err0, "示例包解析无错误")
	_check(events.has([EX, st_ready]), "progress 信号发了 READY")
	var ok_wait: bool = await c.wait_ready(EX)
	_check(ok_wait, "wait_ready 返回 true")
	var desc: Dictionary = c.get_desc(EX)
	_check(desc.get("id", "") == EX and desc.get("kind", "") == "mixed", "pack.json 字段读到（id / kind）")
	var wp: PackedStringArray = c.warmup_paths(EX)
	_check(wp.size() == 1 and wp[0] == "res://content/common_example/materials/example.tres", "warmup_paths 返回完整路径")

	# 4. 取用资源与数据
	print("[load_res / read_bytes]")
	var mat: Resource = c.load_res(EX, "materials/example.tres")
	_check(mat is StandardMaterial3D, "load_res 取到示例材质")
	_check(c.held_count(EX) == 1, "Content 持有 1 个资源")
	_check(c.load_res(EX, "materials/example.tres") == mat, "重复 load_res 复用同一份")
	var wr: WeakRef = weakref(mat)
	mat = null
	_check(wr.get_ref() != null, "调用方放掉后仍由 Content 持有（未 release）")
	var bytes: PackedByteArray = c.read_bytes(EX, "data/example.json")
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	_check(parsed is Dictionary and (parsed as Dictionary).get("pack", "") == EX, "read_bytes 读到 data/example.json")

	# 5. 引用计数与 release
	print("[release]")
	_check(c.ensure(EX) == true and c.refcount(EX) == 2, "第二次 ensure：计数 2")
	c.release(EX)
	_check(c.refcount(EX) == 1 and c.is_ready(EX) and c.held_count(EX) == 1 and wr.get_ref() != null, "release 一次：计数 1，仍就绪、资源仍在")
	c.release(EX)
	_check(c.refcount(EX) == 0, "release 两次：计数 0")
	_check(not c.is_ready(EX) and c.stage(EX) == st_none, "计数归零后不再就绪（stage = NONE）")
	_check(c.held_count(EX) == 0, "计数归零后 Content 不再持有资源")
	_check(wr.get_ref() == null, "计数归零后示例材质已释放（WeakRef 为空，无残留引用）")
	print("  （下面 1 条 WARNING 为预期：多余的 release）")
	c.release(EX)
	_check(c.refcount(EX) == 0, "多余 release 不会变负")
	print("  （下面 1 条 ERROR 为预期：未就绪时 load_res）")
	_check(c.load_res(EX, "materials/example.tres") == null, "release 后 load_res 被拒")

	# 6. 依赖规则：静态判断
	print("[依赖规则]")
	_check(ContentPack.dep_allowed("map_a", "common_x"), "map → common 允许")
	_check(ContentPack.dep_allowed("map_a", "mob_x"), "map → mob 允许")
	_check(ContentPack.dep_allowed("level_a", "mob_x"), "level → mob 允许")
	_check(ContentPack.dep_allowed("mob_a", "common_x"), "mob → common 允许")
	_check(ContentPack.dep_allowed("common_a", "common_b"), "common → common 允许")
	_check(not ContentPack.dep_allowed("map_a", "map_b"), "map → map 禁止")
	_check(not ContentPack.dep_allowed("map_a", "level_b"), "map → level 禁止")
	_check(not ContentPack.dep_allowed("level_a", "map_b"), "level → map 禁止")
	_check(not ContentPack.dep_allowed("mob_a", "mob_b"), "mob → mob 禁止")
	_check(not ContentPack.dep_allowed("mob_a", "map_b"), "mob → map 禁止")
	_check(not ContentPack.dep_allowed("common_a", "mob_b"), "common → mob 禁止")
	_check(not ContentPack.name_ok("Map_A") and not ContentPack.name_ok("map_") and not ContentPack.name_ok("foo_a") and ContentPack.name_ok("map_shibuya_2"), "包名校验")

	# 7. 依赖违规：临时构造声明（不在工程里建违规目录）
	print("[依赖违规报错]（下面若干 ERROR 为预期）")
	var r_bad: Dictionary = ContentPack.parse_text('{"id":"map_pf62a_a","deps":["map_pf62a_b"]}', "map_pf62a_a")
	_check(not r_bad["ok"] and (r_bad["errors"] as PackedStringArray).size() > 0, "pack.json 写 map_a 依赖 map_b：解析即报错")
	var r_mis: Dictionary = ContentPack.parse_text('{"id":"map_pf62a_x"}', "map_pf62a_y")
	_check(not r_mis["ok"], "id 与目录名不一致：报错")
	var r_path: Dictionary = ContentPack.parse_text('{"id":"map_pf62a_x","warmup":["../a.tres"]}', "map_pf62a_x")
	_check(not r_path["ok"], "warmup 路径含 ..：报错")

	var e1: int = (c.get_errors() as PackedStringArray).size()
	_check(c._debug_put_desc({"id": "map_pf62a_b"}) == true, "注入合法声明 map_pf62a_b")
	_check(c._debug_put_desc({"id": "map_pf62a_a", "deps": ["map_pf62a_b"]}) == false, "注入 map_a 依赖 map_b：被拒")
	_check((c.get_errors() as PackedStringArray).size() > e1, "注入违规声明时记了错误（push_error）")
	_check(c.ensure("map_pf62a_a") == false, "ensure 违规包返回 false")
	_check(c.stage("map_pf62a_a") == st_failed and c.refcount("map_pf62a_a") == 0 and c.refcount("map_pf62a_b") == 0, "违规包失败、不留计数，被依赖方也没被拉起")

	# 绕过解析直接塞一份违规声明（模拟以后清单下发的声明），ensure 时的二次校验也要拦住
	var e2: int = (c.get_errors() as PackedStringArray).size()
	c._descs["map_pf62a_c"] = {"id": "map_pf62a_c", "deps": PackedStringArray(["map_pf62a_b"]), "warmup": PackedStringArray(), "required": PackedStringArray()}
	_check(c.ensure("map_pf62a_c") == false and c.refcount("map_pf62a_b") == 0, "ensure 时二次校验拦住 map → map")
	_check((c.get_errors() as PackedStringArray).size() > e2, "二次校验记了错误")

	# 依赖成环（只可能出现在 common_* 之间）
	c._debug_put_desc({"id": "common_pf62a_c1", "deps": ["common_pf62a_c2"]})
	c._debug_put_desc({"id": "common_pf62a_c2", "deps": ["common_pf62a_c1"]})
	_check(c.ensure("common_pf62a_c1") == false, "依赖成环：ensure 返回 false")
	_check(c.refcount("common_pf62a_c1") == 0 and c.refcount("common_pf62a_c2") == 0, "依赖成环：不留计数")

	# 不存在的包 / 依赖
	_check(c.ensure("map_pf62a_missing") == false, "不存在的包：ensure 返回 false")
	c._debug_put_desc({"id": "map_pf62a_d", "deps": ["common_pf62a_missing"]})
	_check(c.ensure("map_pf62a_d") == false and c.refcount("map_pf62a_d") == 0, "依赖不存在：ensure 返回 false")

	# 8. 合法依赖链：递归 ensure、随父包 release
	print("[递归依赖]")
	c._debug_put_desc({"id": "map_pf62a_ok", "deps": [EX]})
	_check(c.ensure("map_pf62a_ok") == true, "map_pf62a_ok（依赖 common_example）ensure 就绪")
	_check(c.is_ready(EX) and c.refcount(EX) == 1, "依赖包被递归 ensure，计数 1")
	_check(c.ensure(EX) == true and c.refcount(EX) == 2, "调用方再直接 ensure 依赖包：计数 2")
	c.release("map_pf62a_ok")
	_check(c.refcount("map_pf62a_ok") == 0 and c.refcount(EX) == 1 and c.is_ready(EX), "release 父包：依赖包计数回到 1，仍就绪")
	c.release(EX)
	_check(c.refcount(EX) == 0 and not c.is_ready(EX), "依赖包计数归零")

	c.queue_free()
	var passed := _fails.is_empty()
	if not passed:
		print("失败项：", ", ".join(_fails))
	print("PF62A RESULT pass=%s checks=%d fails=%d" % [str(passed).to_lower(), _checks, _fails.size()])
	quit(0 if passed else 1)

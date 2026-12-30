extends RefCounted
## 网页版：等后台正在编的着色器编完再亮场（2026-12-11 PK-01）。
## 网页版的着色器是「第一次要画它时才在后台编，编好之前先不画」（_tasks/perf_kit/web/pk_gl.js，嵌在导出页开头），
## 所以载入幕布 / 黑场后面调一下：`await PkGl.settle(get_tree())`，幕布拉开时东西就都在。桌面 / 手机原生立刻返回。
## 关卡的 prewarm 末尾、scripts/warmup.gd 的末尾都接了；新关卡照着加一行就行。
## 故意不写 class_name：用 preload 引用。
## PF-182 预编：`PkGl.warm("city")` 趁读脚本、建场时显卡线程空着，照随包带的清单先把这张图用过的着色器编好，引擎要用时直接接过去。
## 清单 assets/pk/shaders.bin 由 _tasks/perf_kit/web/pk_list.py 从实跑抓的源码生成；改了着色器没重新生成也不出错，只是少省一点。
## --pf182-no-prelink 关掉（对照用）。

const Beat := preload("res://scripts/perf_kit/pk_beat.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const LIST := "res://assets/pk/shaders.bin"

static var _fed := -1      # 清单里有几个程序。-1 = 还没给过
static var _js: JavaScriptObject
static var _phone := false      # 清单里有没有单独给「不算弱的手机」抓的那一份（:phone）
static var _loose := false
static var _want := ""      # 等黑幕盖严再预编的地点


## 还有几个着色器在编（不是网页 / 没有补丁 = 0）
static func pending() -> int:
	if not OS.has_feature("web"):
		return 0
	var v: Variant = JavaScriptBridge.eval("window.__pkGL?window.__pkGL.n():0", true)
	return int(v) if v != null else 0


## 先编好某个场景（hub / city）用过的着色器。batch = 一批交几个，0 = 按浏览器定；开机时主线程要连着堵几十秒，给 999 一次全交
static func warm(place: String, batch := 0) -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.has_feature("web") or args.has("--pf182-no-prelink") or PerfFlags.baseline("PF-182", args):
		return
	var js := JavaScriptBridge.get_interface("__pkGL")
	if js == null or js.feed == null:
		return
	_js = js
	if _fed < 0:
		var raw := FileAccess.get_file_as_bytes(LIST) if FileAccess.file_exists(LIST) else PackedByteArray()
		var text := raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8() if not raw.is_empty() else ""
		_phone = text.contains(":phone")
		_fed = int(js.feed(text))
	if _fed > 0:
		js.warm(place + _tier(), batch)


## 编哪一档的程序。不算弱的手机（黑鲨 4S）特效走合批，那些程序电脑档那份里没有；它自己的一份还没抓时先照电脑档编，
## 差的几个由 warmup.gd 在黑幕里画一次补上。特效脚本要到进图才用得着，这里最早在引擎刚起来时就跑，所以现用现读，不 preload
static func _tier() -> String:
	if Beat.slow():
		return ":lite"
	if _phone and bool((load("res://scripts/nova_fx/fx_batch.gd") as GDScript).call("on")):
		return ":phone"
	return ":web"


## 切图时用：能在后台线程编的浏览器马上开始；老内核一编就占住显卡线程，遮幕淡入的每一帧都要等它（K20 实测淡入拖了 12 秒），
## 所以先记着，等黑幕盖严了由 scene_gate 的 Blackout 调 go()
static func warm_covered(place: String) -> void:
	_want = place
	if _js == null or str(_js.mode) == "parallel":
		go()


static func go() -> void:
	if _want.is_empty():
		return
	var place := _want
	_want = ""
	warm(place)


## 编译期间主循环不等浏览器的动画帧（老内核这时不派发），只在黑幕停画时开
static func loose(on: bool) -> void:
	if _js != null and on != _loose:
		_loose = on
		_js.loose = on


## 揭幕或取消切图：没轮到的不编了，免得在大厅或城里占住显卡线程
static func stop() -> void:
	_want = ""
	loose(false)
	if _js != null and str(_js.mode) != "parallel":
		_js.rest()


## 人站在大厅时先编下一张图的着色器。只给能在后台线程编译的浏览器用（电脑上完整画质有四个程序各要编 5～8 秒），
## 老内核在显卡线程上编会卡画面，低内存机不提前占内存，这两种留到进图的黑幕里
static func idle(tree: SceneTree, place: String, wait_s := 3.0) -> void:
	if not OS.has_feature("web") or Beat.slow() or Beat.MemTier.low_mem:
		return
	await tree.create_timer(wait_s, true, false, true).timeout
	var js := JavaScriptBridge.get_interface("__pkGL")
	if js != null and str(js.mode) == "parallel":
		warm(place, 2)


## 显卡线程正在编着色器、这时再画一帧会让主线程干等（只有不能后台编译的老内核会）
static func jammed() -> bool:
	if _js == null:
		return false
	return int(_js.jam()) == 1


## 一直等到连着 3 帧没有在编的（最多 max_s 秒）。返回等了几秒
static func settle(tree: SceneTree, max_s := 10.0) -> float:
	if not OS.has_feature("web"):
		return 0.0
	var t0 := Time.get_ticks_msec()
	var clean := 0
	# 快揭幕了，没轮到的预编就算了，留到真用时再编
	JavaScriptBridge.eval("window.__pkGL&&window.__pkGL.rest&&window.__pkGL.rest()", true)
	while clean < 3 and Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		await tree.process_frame
		clean = clean + 1 if pending() == 0 else 0
	return float(Time.get_ticks_msec() - t0) / 1000.0

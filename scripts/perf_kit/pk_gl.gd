extends RefCounted
## 网页版：等后台正在编的着色器编完再亮场（2026-12-11 PK-01）。
## 网页版的着色器是「第一次要画它时才在后台编，编好之前先不画」（_tasks/perf_kit/web/pk_gl.js，嵌在导出页开头），
## 所以载入幕布 / 黑场后面调一下：`await PkGl.settle(get_tree())`，幕布拉开时东西就都在。桌面 / 手机原生立刻返回。
## 关卡的 prewarm 末尾、scripts/warmup.gd 的末尾都接了；新关卡照着加一行就行。
## 故意不写 class_name：用 preload 引用。


## 还有几个着色器在编（不是网页 / 没有补丁 = 0）
static func pending() -> int:
	if not OS.has_feature("web"):
		return 0
	var v: Variant = JavaScriptBridge.eval("window.__pkGL?window.__pkGL.n():0", true)
	return int(v) if v != null else 0


## 一直等到连着 3 帧没有在编的（最多 max_s 秒）。返回等了几秒
static func settle(tree: SceneTree, max_s := 10.0) -> float:
	if not OS.has_feature("web"):
		return 0.0
	var t0 := Time.get_ticks_msec()
	var clean := 0
	while clean < 3 and Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		await tree.process_frame
		clean = clean + 1 if pending() == 0 else 0
	return float(Time.get_ticks_msec() - t0) / 1000.0

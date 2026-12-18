extends RefCounted
## 调试面板的内存读数（PF-58 第 5 轮，仅开发面板，不进导出包）。只在开了「收集性能数据」后每 0.5 s 读一次，或在读数行按需读。
## - 网页 wasm 堆：引擎的 WebAssembly.Memory 大小。Godot 网页包不把它挂到全局，这里按顺序找：
##   web_probe 的钩子 window.__mem.wasm → PF-60 的钩子 window.__pf60h.wasm → PF-80 的钩子 window.__xxmem.wasm
##   → 页面里的 engine.rtenv（官方导出页 `const engine`）
##   → 全局 Module.HEAP8。都拿不到就返回 -1（显示「—」），改看「静态内存」（调试模板引擎自己记的分配量）。
## - 网页 JS 堆：performance.memory.usedJSHeapSize，只有 Chromium 系有，其余 -1。不用 measureUserAgentSpecificMemory（要跨源隔离、很慢）。
## - 两端：RenderingServer 的显存 / 贴图 / 缓冲（兼容渲染器是引擎自己的估算，标「估」），静态内存（发行模板为 0 → -1），对象数、节点数。
## - 桌面原生没有可靠的进程内存接口，不加。

# 主控 2026-12-10：去掉读 engine.rtenv.wasmMemory / HEAP8 / Module.HEAP8 的兜底。调试版模板（ASSERTIONS）里这些是未导出的运行时符号，
# 一读就 abort 整个引擎（iPhone 实测：打开调试面板放元气弹时画面卡死，原文 "'wasmMemory' was not exported"）。只用页面钩子抓到的内存对象。
const MIB := 1048576.0
const JS := """(function(){try{
var MiB=1048576,c=null,src='';
try{if(window.__mem&&window.__mem.wasm){c=window.__mem.wasm.buffer;src='web_probe';}}catch(e){}
try{if(!c&&window.__pf60h&&window.__pf60h.wasm){c=window.__pf60h.wasm.buffer;src='pf60';}}catch(e){}
try{if(!c&&window.__xxmem&&window.__xxmem.wasm){c=window.__xxmem.wasm.buffer;src='pf80';}}catch(e){}
var w=c?c.byteLength/MiB:-1;
var js=(window.performance&&performance.memory)?performance.memory.usedJSHeapSize/MiB:-1;
return w.toFixed(2)+','+js.toFixed(2)+','+src;
}catch(e){return '-1,-1,';}})()"""


## {wasm, js, src, static, vram, tex, buf, objects, nodes, est}；拿不到的是 -1
static func read() -> Dictionary:
	var out := {"wasm": -1.0, "js": -1.0, "src": "", "est": RenderingServer.get_current_rendering_method() == "gl_compatibility"}
	if OS.has_feature("web"):
		var parts := str(JavaScriptBridge.eval(JS, true)).split(",")
		if parts.size() >= 3:
			out["wasm"] = float(parts[0])
			out["js"] = float(parts[1])
			out["src"] = parts[2]
	var st := OS.get_static_memory_usage()
	out["static"] = float(st) / MIB if st > 0 else -1.0
	out["vram"] = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / MIB
	out["tex"] = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / MIB
	out["buf"] = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / MIB
	out["objects"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	out["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	return out


static func mb(v: float) -> String:
	return "—" if v < 0.0 else "%.1f" % v


## 一行文字（读数行、[yqd-city] 稳定行共用）
static func line(m: Dictionary) -> String:
	var est := "（估）" if bool(m.get("est", false)) else ""
	var text := ""
	if OS.has_feature("web"):
		text = "wasm 堆 %s MB · JS 堆 %s MB · " % [mb(float(m["wasm"])), mb(float(m["js"]))]
	text += "静态内存 %s MB · 显存%s %s MB（贴图 %s，缓冲 %s）· 对象 %d · 节点 %d" % [mb(float(m["static"])), est,
			mb(float(m["vram"])), mb(float(m["tex"])), mb(float(m["buf"])), int(m["objects"]), int(m["nodes"])]
	return text

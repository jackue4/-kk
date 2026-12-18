extends Node3D
# PF-60 资源分包实测：最小 Godot Web 探针（CV-01 / CV-02 / CV-04 / CV-05，另带 wasm 内 SHA-256 速度）。
# 只做测量，不是游戏代码；导出、运行、读数方法见 docs/性能优化/2026-12-10-资源分包实测.md 第 4 节。
#
# 地址栏参数（index.html?t=...）：
#   t=info                 只报环境和内存（默认）
#   t=cv01w&mb=64          CV-01 写：往 user://pf60_cv01/ 写 mb 个 1 MiB 文件并同步到 IndexedDB
#   t=cv01r                CV-01 读：刷新页面后立刻报告开机时引擎从 IndexedDB 读了多少、花了多久、内存多少
#   t=cv01c                CV-01 清：删掉 user://pf60_cv01/（做基线前跑一次）
#   t=cv02&mb=16&n=3       CV-02：下载 n 个 mb MiB 的测试 pck → 放进内存文件系统 → 挂载 → 读 → 删文件，逐步记内存
#   t=cv04                 CV-04：JS 字节交给 GDScript（1/4/8/16 MiB 多种做法）＋ 64 B / 1 KB / 16 KB 小消息双向（与 PF-43 NV-13 共用）
#   t=cv05&mb=32&kbps=4096&work=4   CV-05：下载期间游戏帧时（work = 每帧模拟工作量毫秒）
#   t=hash&mb=16           wasm 里 HashingContext 算 SHA-256 的速度（CV-08 补充：非安全上下文的校验兜底）
#   t=all                  依次 info、cv04、cv02、hash、cv05（CV-01 要刷新页面，单独跑）
# 输出：每条结果一行 `[pf60] {json}`；需要外部采样内存的时刻打印 `[pf60] MARK <名字>` 并停 2.5 秒；
#       全部结束打印 `[pf60] DONE`。屏幕左上角同时显示。

const MiB := 1048576

# 页面里的 JS 辅助函数。开机 eval 一次，挂在 window.__pf60 上。
# wasm 内存、开机读 IndexedDB 的计数由导出预设 head_include 里的钩子（window.__pf60h）提供，必须在引擎加载前装。
const JS_HELPERS := """
(function(){
  if (window.__pf60) return;
  const MiB = 1048576;
  const H = window.__pf60h || {};
  const P = window.__pf60 = { ua: null, uaBusy: false, done: true, err: '', buf: null, chunk: null, dl: null, small: null, b64: '' };
  const rnd = (n) => { const u = new Uint8Array(n); for (let i = 0; i < n; i += 65536) crypto.getRandomValues(u.subarray(i, Math.min(n, i + 65536))); return u; };
  P.mem = function () {
    const o = { wasmMB: H.wasm ? H.wasm.buffer.byteLength / MiB : -1 };
    if (performance.memory) { o.jsUsedMB = performance.memory.usedJSHeapSize / MiB; o.jsTotalMB = performance.memory.totalJSHeapSize / MiB; }
    o.uaMB = P.ua;
    return JSON.stringify(o);
  };
  P.measure = function () {
    if (!performance.measureUserAgentSpecificMemory || !self.crossOriginIsolated) { P.ua = -1; P.uaBusy = false; return; }
    P.uaBusy = true;
    performance.measureUserAgentSpecificMemory().then((m) => { P.ua = m.bytes / MiB; P.uaBusy = false; }, () => { P.ua = -2; P.uaBusy = false; });
  };
  P.env = function () {
    return JSON.stringify({ origin: location.origin, secure: self.isSecureContext, coi: self.crossOriginIsolated, ua: navigator.userAgent,
      hasEngine: (typeof engine !== 'undefined') && !!engine.copyToFS, hasUAMem: !!performance.measureUserAgentSpecificMemory });
  };
  P.boot = function () {
    const nav = performance.getEntriesByType('navigation')[0];
    return JSON.stringify({ now: performance.now(), idbBoot: H.boot || null, domContentLoaded: nav ? nav.domContentLoadedEventEnd : -1 });
  };
  P.makeBuf = function (mb) { const t = performance.now(); P.buf = rnd(Math.round(mb * MiB)); return performance.now() - t; };
  P.dropBuf = function () { P.buf = null; P.chunk = null; P.dl = null; P.b64 = ''; return 0; };
  P.sub = function (i, n) { P.chunk = P.buf.subarray(i * n, Math.min(P.buf.length, (i + 1) * n)); return P.chunk.length; };
  P.makeB64 = function () {
    const t = performance.now(); let s = '';
    for (let i = 0; i < P.buf.length; i += 32768) s += String.fromCharCode.apply(null, P.buf.subarray(i, i + 32768));
    P.b64 = btoa(s); return performance.now() - t;
  };
  P.makeSmall = function (n) { P.small = rnd(n); return n; };
  P.recvB64 = function (s) { const b = atob(s); const u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); return u.length; };
  P.copyFS = function (path) {
    if (typeof engine === 'undefined' || !engine.copyToFS) return -1;
    const t = performance.now(); engine.copyToFS(path, P.buf); return performance.now() - t;
  };
  const WSRC = `self.onmessage = async (ev) => { const { url, idb } = ev.data; const t0 = performance.now();
    const buf = await (await fetch(url)).arrayBuffer(); const dl = performance.now() - t0;
    if (idb) { await new Promise((res, rej) => { const rq = indexedDB.open('pf60_probe', 1);
      rq.onupgradeneeded = () => rq.result.createObjectStore('blobs');
      rq.onsuccess = () => { const db = rq.result; const tx = db.transaction('blobs', 'readwrite'); tx.objectStore('blobs').put(buf, 'dl');
        tx.oncomplete = () => { db.close(); res(); }; tx.onerror = () => rej(tx.error); }; rq.onerror = () => rej(rq.error); });
      self.postMessage({ dl, bytes: buf.byteLength }); }
    else self.postMessage({ dl, bytes: buf.byteLength, buf }, [buf]); };`;
  // 下载：mode = main | worker | worker_idb | main_fs（main_fs 下完直接 copyToFS 到 path）
  P.fetchTo = function (url, mode, path) {
    P.done = false; P.err = ''; P.dlMs = -1; P.bytes = 0;
    const t0 = performance.now();
    const fin = (bytes) => { P.dlMs = performance.now() - t0; P.bytes = bytes; P.done = true; };
    const fail = (e) => { P.err = String(e); P.done = true; };
    if (mode === 'worker' || mode === 'worker_idb') {
      const w = new Worker(URL.createObjectURL(new Blob([WSRC], { type: 'text/javascript' })));
      w.onmessage = (ev) => { if (ev.data.buf) P.dl = new Uint8Array(ev.data.buf); w.terminate(); fin(ev.data.bytes); };
      w.onerror = (e) => { w.terminate(); fail(e.message || e); };
      w.postMessage({ url: new URL(url, location.href).href, idb: mode === 'worker_idb' });
      return 0;
    }
    fetch(url).then((r) => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.arrayBuffer(); }).then((b) => {
      if (mode === 'main_fs') {
        if (typeof engine === 'undefined' || !engine.copyToFS) throw new Error('页面上没有 engine.copyToFS');
        const t1 = performance.now(); engine.copyToFS(path, b); P.copyMs = performance.now() - t1;
      } else { P.dl = new Uint8Array(b); }
      fin(b.byteLength);
    }).catch(fail);
    return 0;
  };
  // 数 Godot 的 user:// 在 IndexedDB 里存了几个文件、多少字节（IDBFS 库名 = 挂载点 /userfs，表 FILE_DATA）
  P.idbUser = function () {
    P.done = false; P.idb = null;
    const rq = indexedDB.open('/userfs');
    rq.onsuccess = () => {
      const db = rq.result;
      if (!db.objectStoreNames.contains('FILE_DATA')) { P.idb = { n: 0, bytes: 0, note: 'no store' }; db.close(); P.done = true; return; }
      let n = 0, bytes = 0;
      const cur = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').openCursor();
      cur.onsuccess = () => { const c = cur.result; if (c) { n++; const v = c.value; if (v && v.contents) bytes += v.contents.byteLength; c.continue(); }
        else { P.idb = { n: n, bytes: bytes }; db.close(); P.done = true; } };
      cur.onerror = () => { P.err = String(cur.error); db.close(); P.done = true; };
    };
    rq.onerror = () => { P.err = String(rq.error); P.done = true; };
    return 0;
  };
})();
"""

var _label: Label
var _q: Dictionary = {}
var _shown: PackedStringArray = PackedStringArray()
var _rec: bool = false
var _frames: PackedInt64Array = PackedInt64Array()
var _last_us: int = 0
var _work_ms: float = 0.0
var _spin: Node3D


func _ready() -> void:
	_build_scene()
	_q = _parse_query()
	_work_ms = float(_q.get("work", "0"))
	if not OS.has_feature("web"):
		_emit({"test": "env", "err": "不是网页环境：本探针只在 Web 导出里有意义"})
		_out("[pf60] DONE")
		return
	JavaScriptBridge.eval(JS_HELPERS, true)
	await get_tree().process_frame
	await _run(str(_q.get("t", "info")))
	_out("[pf60] DONE")


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _rec and _last_us > 0:
		_frames.append(now - _last_us)
	_last_us = now
	if _spin:
		_spin.rotate_y(delta * 1.5)
	if _work_ms > 0.0:
		# 模拟游戏一帧的脚本工作量（忙等），让下载对帧的影响叠在真实负载上
		var end_us: int = now + int(_work_ms * 1000.0)
		while Time.get_ticks_usec() < end_us:
			pass


func _build_scene() -> void:
	# 一点点 3D 内容，让引擎每帧真的在画东西（GL Compatibility）
	var cam := Camera3D.new()
	cam.position = Vector3(0, 3, 9)
	add_child(cam)
	cam.look_at(Vector3.ZERO)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	_spin = Node3D.new()
	add_child(_spin)
	var mesh := BoxMesh.new()
	for i in range(200):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3((i % 20) - 10, floorf(i / 20.0) * 0.6 - 3.0, -float(i % 7))
		mi.scale = Vector3.ONE * 0.4
		_spin.add_child(mi)
	_label = Label.new()
	_label.position = Vector2(8, 8)
	_label.add_theme_font_size_override("font_size", 13)
	add_child(_label)


func _parse_query() -> Dictionary:
	var d: Dictionary = {}
	if not OS.has_feature("web"):
		return d
	var s: String = str(JavaScriptBridge.eval("location.search", true))
	for part in s.trim_prefix("?").split("&", false):
		var kv: PackedStringArray = part.split("=", true, 1)
		d[kv[0]] = kv[1].uri_decode() if kv.size() > 1 else ""
	return d


func _out(line: String) -> void:
	print(line)
	_shown.append(line.substr(0, 160))
	while _shown.size() > 36:
		_shown.remove_at(0)
	if _label:
		_label.text = "\n".join(_shown)


func _emit(d: Dictionary) -> void:
	d["ms_since_start"] = Time.get_ticks_msec()
	_out("[pf60] " + JSON.stringify(d))


func _js(code: String) -> Variant:
	return JavaScriptBridge.eval(code, true)


func _js_num(code: String) -> float:
	var v: Variant = _js(code)
	return float(v) if (v is float or v is int) else -1.0


func _wait_js_done(timeout_s: float) -> bool:
	var t0: int = Time.get_ticks_msec()
	while not bool(_js("window.__pf60.done")):
		if Time.get_ticks_msec() - t0 > int(timeout_s * 1000.0):
			return false
		await get_tree().process_frame
	return true


# 内存快照：wasm 堆、JS 堆（performance.memory）、整页内存（measureUserAgentSpecificMemory，需跨源隔离，可能要等十几秒）、
# Godot 自己记的静态内存（只有 debug 模板有）。打 MARK 行给外部 CDP 脚本采样进程内存。
func _snap(name: String, with_ua: bool = true) -> Dictionary:
	_out("[pf60] MARK " + name)
	if with_ua:
		_js("window.__pf60.measure()")
		var t0: int = Time.get_ticks_msec()
		while bool(_js("window.__pf60.uaBusy")) and Time.get_ticks_msec() - t0 < 30000:
			await get_tree().process_frame
	var t1: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 2500:
		await get_tree().process_frame
	var m: Variant = JSON.parse_string(str(_js("window.__pf60.mem()")))
	var d: Dictionary = m if m is Dictionary else {}
	d["godotStaticMB"] = OS.get_static_memory_usage() / float(MiB)
	d["snap"] = name
	return d


func _run(t: String) -> void:
	_emit({"test": "env", "page": JSON.parse_string(str(_js("window.__pf60.env()"))), "godot": Engine.get_version_info().get("string", ""),
		"debug_build": OS.is_debug_build(), "has_unload_resource_pack": ProjectSettings.has_method("unload_resource_pack"),
		"query": _q})
	match t:
		"info":
			var m_info: Dictionary = await _snap("info")
			_emit({"test": "mem", "m": m_info})
		"cv01w":
			await _cv01_write(int(_q.get("mb", "64")))
		"cv01r":
			await _cv01_read()
		"cv01c":
			await _cv01_clear()
		"cv02":
			await _cv02(int(_q.get("mb", "16")), int(_q.get("n", "3")))
		"cv04":
			await _cv04()
		"cv05":
			await _cv05(int(_q.get("mb", "32")), int(_q.get("kbps", "4096")))
		"hash":
			_hash(int(_q.get("mb", "16")))
		"all":
			await _cv04()
			await _cv02(int(_q.get("mb", "16")), int(_q.get("n", "3")))
			_hash(16)
			await _cv05(int(_q.get("dlmb", "32")), int(_q.get("kbps", "4096")))
		_:
			_emit({"test": "error", "err": "不认识的 t=" + t})


# ---------------- CV-01：user:// 是否开机整体读进内存 ----------------
func _cv01_write(mb: int) -> void:
	var m0: Dictionary = await _snap("cv01w_before")
	DirAccess.make_dir_recursive_absolute("user://pf60_cv01")
	var crypto := Crypto.new()
	var t0: int = Time.get_ticks_usec()
	for i in range(mb):
		var f := FileAccess.open("user://pf60_cv01/f_%03d.bin" % i, FileAccess.WRITE)
		if f == null:
			_emit({"test": "cv01w", "err": "写文件失败 %d：%s" % [i, error_string(FileAccess.get_open_error())]})
			return
		f.store_buffer(crypto.generate_random_bytes(MiB))
		f.close()
	var write_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	JavaScriptBridge.force_fs_sync()
	# 同步是异步的：反复数 IndexedDB 里的条目，直到字节数够了或超时
	var t1: int = Time.get_ticks_msec()
	var idb: Variant = null
	while Time.get_ticks_msec() - t1 < 60000:
		_js("window.__pf60.idbUser()")
		await _wait_js_done(10.0)
		idb = JSON.parse_string(str(_js("JSON.stringify(window.__pf60.idb)")))
		if idb is Dictionary and float(idb.get("bytes", 0)) >= mb * MiB:
			break
		await get_tree().create_timer(0.5).timeout
	var m1: Dictionary = await _snap("cv01w_after")
	_emit({"test": "cv01w", "mb": mb, "write_ms": write_ms, "sync_wait_ms": Time.get_ticks_msec() - t1, "idb_userfs": idb,
		"mem_before": m0, "mem_after": m1, "next": "刷新为 ?t=cv01r 看开机读数；基线先 ?t=cv01c 再刷新为 ?t=cv01r"})


func _cv01_read() -> void:
	# 越早越好：引擎开机时 IDBFS 已经把 /userfs 全部读进内存文件系统，head_include 的钩子记下了读了几条、多少字节、什么时候
	var boot: Variant = JSON.parse_string(str(_js("window.__pf60.boot()")))
	var total: int = 0
	var n: int = 0
	var d := DirAccess.open("user://pf60_cv01")
	if d:
		for fn in d.get_files():
			n += 1
			var f := FileAccess.open("user://pf60_cv01/" + fn, FileAccess.READ)
			if f:
				total += f.get_length()
	var m: Dictionary = await _snap("cv01r_boot")
	_emit({"test": "cv01r", "boot": boot, "user_files": n, "user_bytes": total, "mem": m,
		"how_to_read": "boot.idbBoot.gets/bytes = 开机从 IndexedDB 读进内存的条目和字节；对照 cv01c 后的基线看 now、uaMB、渲染进程内存"})


func _cv01_clear() -> void:
	var d := DirAccess.open("user://pf60_cv01")
	var n: int = 0
	if d:
		for fn in d.get_files():
			DirAccess.remove_absolute("user://pf60_cv01/" + fn)
			n += 1
		DirAccess.remove_absolute("user://pf60_cv01")
	JavaScriptBridge.force_fs_sync()
	await get_tree().create_timer(3.0).timeout
	_js("window.__pf60.idbUser()")
	await _wait_js_done(10.0)
	_emit({"test": "cv01c", "removed": n, "idb_userfs": JSON.parse_string(str(_js("JSON.stringify(window.__pf60.idb)")))})


# ---------------- CV-02：挂载 pck 的内存，能否卸载 ----------------
func _cv02(mb: int, count: int) -> void:
	var steps: Array = []
	var s0: Dictionary = await _snap("cv02_start")
	steps.append(s0)
	for k in range(count):
		var url: String = "pf60_test_%d_%d.pck" % [mb, k]
		var path: String = "/tmp/pf60/p%d.pck" % k
		_js("window.__pf60.fetchTo('%s', 'main_fs', '%s')" % [url, path])
		var dl_done: bool = await _wait_js_done(120.0)
		if not dl_done or str(_js("window.__pf60.err")) != "":
			_emit({"test": "cv02", "err": "下载 / 放进内存文件系统失败：" + str(_js("window.__pf60.err")), "url": url})
			return
		var dl_ms: float = _js_num("window.__pf60.dlMs")
		var copy_ms: float = _js_num("window.__pf60.copyMs")
		var s1: Dictionary = await _snap("cv02_%d_in_memfs" % k)
		var t0: int = Time.get_ticks_usec()
		var ok: bool = ProjectSettings.load_resource_pack(path, false)
		var mount_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		var s2: Dictionary = await _snap("cv02_%d_mounted" % k)
		var hello: String = FileAccess.get_file_as_string("res://pf60_test_%d/hello.txt" % k)
		t0 = Time.get_ticks_usec()
		var blob: PackedByteArray = FileAccess.get_file_as_bytes("res://pf60_test_%d/blob_000.bin" % k)
		var read_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		var blob_len: int = blob.size()
		blob = PackedByteArray()
		var s3: Dictionary = await _snap("cv02_%d_read_and_dropped" % k)
		steps.append({"k": k, "dl_ms": dl_ms, "copyToFS_ms": copy_ms, "mount_ok": ok, "mount_ms": mount_ms, "hello": hello.strip_edges(),
			"blob_read_bytes": blob_len, "blob_read_ms": read_ms, "in_memfs": s1, "mounted": s2, "after_read": s3})
	# 卸载：4.7.2 没有 unload_resource_pack（has_method 会报 false）。能做的只有删掉内存文件系统里的 pck 文件，看内存回不回落、还能不能读
	var can_unload: bool = ProjectSettings.has_method("unload_resource_pack")
	var unload_res: Variant = null
	if can_unload:
		unload_res = ProjectSettings.call("unload_resource_pack", "/tmp/pf60/p0.pck")
	for k in range(count):
		DirAccess.remove_absolute("/tmp/pf60/p%d.pck" % k)
	var still: String = FileAccess.get_file_as_string("res://pf60_test_0/hello.txt")
	var still_err: String = error_string(FileAccess.get_open_error())
	var s4: Dictionary = await _snap("cv02_files_removed")
	_emit({"test": "cv02", "mb": mb, "count": count, "steps": steps, "has_unload_resource_pack": can_unload, "unload_result": unload_res,
		"read_after_remove": still.strip_edges(), "read_after_remove_err": still_err, "after_remove": s4})


# ---------------- CV-04：JS 字节交给 GDScript ----------------
func _cv04() -> void:
	var sizes: Array = [1, 4, 8, 16]
	var reps: int = 3
	for mb in sizes:
		var make_ms: float = _js_num("window.__pf60.makeBuf(%d)" % mb)
		var wasm0: float = _wasm_mb()
		for r in range(reps):
			# A：js_buffer_to_packed_byte_array，一次拷进 wasm 堆
			var obj: JavaScriptObject = JavaScriptBridge.get_interface("__pf60")
			var t0: int = Time.get_ticks_usec()
			var pba: PackedByteArray = JavaScriptBridge.js_buffer_to_packed_byte_array(obj.buf)
			var a_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			var a_ok: bool = pba.size() == mb * MiB
			pba = PackedByteArray()
			# B：eval 直接返回 Uint8Array（同样一次拷贝）
			t0 = Time.get_ticks_usec()
			var ev: Variant = _js("window.__pf60.buf")
			var b_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
			var b_ok: bool = ev is PackedByteArray and (ev as PackedByteArray).size() == mb * MiB
			ev = null
			# C：JS 写进内存文件系统（copyToFS），GDScript 再 FileAccess 整个读出
			var c_js: float = _js_num("window.__pf60.copyFS('/tmp/pf60/cv04.bin')")
			var c_read: float = -1.0
			if c_js >= 0.0:
				t0 = Time.get_ticks_usec()
				var fb: PackedByteArray = FileAccess.get_file_as_bytes("/tmp/pf60/cv04.bin")
				c_read = (Time.get_ticks_usec() - t0) / 1000.0
				fb = PackedByteArray()
				DirAccess.remove_absolute("/tmp/pf60/cv04.bin")
			# D：base64 字符串（常见的笨办法，只测 ≤ 4 MiB）
			var d_js: float = -1.0
			var d_gd: float = -1.0
			if mb <= 4:
				d_js = _js_num("window.__pf60.makeB64()")
				t0 = Time.get_ticks_usec()
				var s: String = str(_js("window.__pf60.b64"))
				var raw: PackedByteArray = Marshalls.base64_to_raw(s)
				d_gd = (Time.get_ticks_usec() - t0) / 1000.0
				raw = PackedByteArray()
				s = ""
				_js("window.__pf60.b64 = ''")
			_emit({"test": "cv04", "mb": mb, "rep": r, "make_js_ms": make_ms, "A_js_buffer_to_pba_ms": a_ms, "A_ok": a_ok,
				"B_eval_uint8array_ms": b_ms, "B_ok": b_ok, "C_copyToFS_js_ms": c_js, "C_fileaccess_read_ms": c_read,
				"D_base64_js_ms": d_js, "D_base64_gd_ms": d_gd, "wasm_before_MB": wasm0, "wasm_after_MB": _wasm_mb()})
			await get_tree().process_frame
		# E：按 1 MiB 分块、每帧一块，看单帧最大拷贝耗时
		var chunks: int = mb
		var worst: float = 0.0
		var sum: float = 0.0
		var obj2: JavaScriptObject = JavaScriptBridge.get_interface("__pf60")
		for i in range(chunks):
			_js("window.__pf60.sub(%d, %d)" % [i, MiB])
			var t1: int = Time.get_ticks_usec()
			var part: PackedByteArray = JavaScriptBridge.js_buffer_to_packed_byte_array(obj2.chunk)
			var ms: float = (Time.get_ticks_usec() - t1) / 1000.0
			worst = maxf(worst, ms)
			sum += ms
			part = PackedByteArray()
			await get_tree().process_frame
		_emit({"test": "cv04_chunked", "mb": mb, "chunk_MiB": 1, "chunks": chunks, "sum_ms": sum, "worst_chunk_ms": worst})
		_js("window.__pf60.dropBuf()")
	await _cv04_small()


# 小消息（PF-43 NV-13 同一测量）：64 B / 1 KB / 16 KB 各 300 次，JS→GD 两种做法、GD→JS 一种（base64 字符串，因为 4.7.2 的
# JavaScriptObject.call 不能直接传 PackedByteArray：variant2js 只认空、布尔、数字、字符串、对象）
func _cv04_small() -> void:
	var obj: JavaScriptObject = JavaScriptBridge.get_interface("__pf60")
	for n in [64, 1024, 16384]:
		_js("window.__pf60.makeSmall(%d)" % n)
		var a: Array = []
		var b: Array = []
		var c: Array = []
		var payload: PackedByteArray = Crypto.new().generate_random_bytes(n)
		for i in range(300):
			var t0: int = Time.get_ticks_usec()
			var x: PackedByteArray = JavaScriptBridge.js_buffer_to_packed_byte_array(obj.small)
			a.append(Time.get_ticks_usec() - t0)
			t0 = Time.get_ticks_usec()
			var y: Variant = _js("window.__pf60.small")
			b.append(Time.get_ticks_usec() - t0)
			t0 = Time.get_ticks_usec()
			var back: Variant = obj.recvB64(Marshalls.raw_to_base64(payload))
			c.append(Time.get_ticks_usec() - t0)
			if i == 0 and (x.size() != n or int(back) != n):
				_emit({"test": "cv04_small", "n": n, "err": "长度不对", "x": x.size(), "back": back})
			y = null
		_emit({"test": "cv04_small", "bytes": n, "count": 300,
			"js_to_gd_js_buffer_to_pba_us": _pct(a), "js_to_gd_eval_us": _pct(b), "gd_to_js_base64_call_us": _pct(c)})
		await get_tree().process_frame


func _pct(arr: Array) -> Dictionary:
	var s: Array = arr.duplicate()
	s.sort()
	var n: int = s.size()
	return {"p50": s[int(n / 2.0)], "p95": s[mini(n - 1, int(n * 0.95))], "p99": s[mini(n - 1, int(n * 0.99))], "max": s[n - 1]}


func _wasm_mb() -> float:
	var m: Variant = JSON.parse_string(str(_js("window.__pf60.mem()")))
	return float((m as Dictionary).get("wasmMB", -1)) if m is Dictionary else -1.0


# ---------------- CV-05：下载期间的游戏帧时 ----------------
func _cv05(mb: int, kbps: int) -> void:
	await _frames_phase("空闲基线 3 秒", "", mb, kbps)
	await _frames_phase("JS 主线程 fetch→arrayBuffer", "main", mb, kbps)
	await _frames_phase("JS Worker fetch→转移回主线程", "worker", mb, kbps)
	await _frames_phase("JS Worker fetch + Worker 写 IndexedDB", "worker_idb", mb, kbps)
	await _frames_phase("JS 主线程 fetch + copyToFS 进内存文件系统", "main_fs", mb, kbps)
	await _frames_phase("Godot HTTPRequest 下到内存", "godot_http", mb, kbps)
	await _frames_phase("下完后一次性 js_buffer_to_packed_byte_array", "transfer_once", mb, kbps)
	_js("window.__pf60.dropBuf()")
	DirAccess.remove_absolute("/tmp/pf60/cv05.bin")


func _frames_phase(name: String, mode: String, mb: int, kbps: int) -> void:
	await get_tree().create_timer(0.3).timeout
	_frames = PackedInt64Array()
	_last_us = 0
	_rec = true
	var t0: int = Time.get_ticks_msec()
	var info: Dictionary = {}
	# HTTPRequest 要完整地址，按页面地址拼出同源绝对 URL
	var url: String = str(_js("new URL('blob/cv05_%s.bin?mb=%d&kbps=%d&seed=%d', location.href).href" % [mode, mb, kbps, randi()]))
	if mode == "":
		await get_tree().create_timer(3.0).timeout
	elif mode == "godot_http":
		var req := HTTPRequest.new()
		add_child(req)
		req.request(url)
		var res: Array = await req.request_completed
		info = {"result": res[0], "code": res[1], "bytes": (res[3] as PackedByteArray).size()}
		req.queue_free()
	elif mode == "transfer_once":
		var obj: JavaScriptObject = JavaScriptBridge.get_interface("__pf60")
		if _js_num("(window.__pf60.dl ? window.__pf60.dl.length : (window.__pf60.makeBuf(%d), window.__pf60.dl = window.__pf60.buf, window.__pf60.dl.length))" % mb) > 0:
			await get_tree().process_frame
			var t1: int = Time.get_ticks_usec()
			var pba: PackedByteArray = JavaScriptBridge.js_buffer_to_packed_byte_array(obj.dl)
			info = {"transfer_ms": (Time.get_ticks_usec() - t1) / 1000.0, "bytes": pba.size()}
			pba = PackedByteArray()
		await get_tree().create_timer(0.5).timeout
	else:
		_js("window.__pf60.fetchTo('%s', '%s', '/tmp/pf60/cv05.bin')" % [url, mode])
		await _wait_js_done(600.0)
		info = {"js_dl_ms": _js_num("window.__pf60.dlMs"), "bytes": _js_num("window.__pf60.bytes"), "err": str(_js("window.__pf60.err"))}
		if mode == "main_fs":
			info["copyToFS_ms"] = _js_num("window.__pf60.copyMs")
	var total_ms: int = Time.get_ticks_msec() - t0
	await get_tree().create_timer(0.3).timeout
	_rec = false
	var arr: Array = Array(_frames)
	arr.sort()
	var n: int = arr.size()
	var st: Dictionary = {}
	if n > 0:
		var over33: int = 0
		var over50: int = 0
		for v in arr:
			if v > 33400:
				over33 += 1
			if v > 50000:
				over50 += 1
		st = {"frames": n, "p50_ms": arr[int(n / 2.0)] / 1000.0, "p95_ms": arr[mini(n - 1, int(n * 0.95))] / 1000.0,
			"p99_ms": arr[mini(n - 1, int(n * 0.99))] / 1000.0, "max_ms": arr[n - 1] / 1000.0, "over33": over33, "over50": over50}
	_emit({"test": "cv05", "phase": name, "mb": mb, "kbps": kbps, "work_ms": _work_ms, "phase_ms": total_ms, "info": info, "frames": st})


# ---------------- wasm 里算 SHA-256 ----------------
func _hash(mb: int) -> void:
	var data: PackedByteArray = Crypto.new().generate_random_bytes(mb * MiB)
	var ctx := HashingContext.new()
	var t0: int = Time.get_ticks_usec()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	var h: PackedByteArray = ctx.finish()
	var whole_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	var worst: float = 0.0
	ctx.start(HashingContext.HASH_SHA256)
	for i in range(mb):
		var t1: int = Time.get_ticks_usec()
		ctx.update(data.slice(i * MiB, (i + 1) * MiB))
		worst = maxf(worst, (Time.get_ticks_usec() - t1) / 1000.0)
	var h2: PackedByteArray = ctx.finish()
	_emit({"test": "hash", "mb": mb, "whole_ms": whole_ms, "MiB_per_s": mb / maxf(whole_ms / 1000.0, 0.0001),
		"per_MiB_worst_ms": worst, "same": h == h2, "sha_head": h.hex_encode().substr(0, 16)})

/* PF-80 真机内存读数钩子（2026-12-10，第 2 轮加诊断）。
 * 只放进 make_mem_page.py 生成的「*_mem.html / *_memhud.html」入口页，放在 <script src="index.js"> 之前；
 * 官方导出的 index.html / hub.html 等不动，引擎 JS（index.js）也不动。
 *
 * 做的事：
 *  1. 每 2 s 记一条读数，写进 localStorage（同一个服务地址 = 同一个源，崩溃 / 重新加载后读数页还能看到）：
 *     wasm 堆容量、内存文件系统（首包预载 + copyToFS 写入的合计；user:// 由游戏侧统计）、performance.memory（只有 Chromium）、
 *     活着的 GL 程序数和累计链接次数、画布像素尺寸、引擎出帧计数（GL clear + drawArrays 次数）和引擎 rAF 回调次数，
 *     以及游戏侧经 JavaScriptBridge 写进 window.__xxmem_game 的引擎静态内存 / 显存 / 贴图 / 缓冲 / 节点数 / 对象数 / user:// /
 *     关卡 id / 场景（`--mem-hud` 或 `--mem-hud=feed` 时才有）。
 *  2. 每次打开页面算一次「会话」，保留最近 MAX_SESS 次，每次最多 MAX_ROWS 条（2 s 一条 ≈ 10 分钟）。
 *     页面正常关闭（pagehide）会记「正常结束」；下次打开时，上一次没记到的就是「异常结束」（多半是被系统回收 / 页面崩溃）。
 *  3. 监听画布的 webglcontextlost：当场补记一条读数、标「上下文丢失」，弹中文提示和「看读数」按钮。只监听，不调 preventDefault，
 *     引擎原有的处理（英文 alert）照旧。本监听在引擎之前注册，所以弹窗前读数已经落盘。
 *  4. 页面上角落一个很小的读数条（DOM，不画进游戏），点一下收起 / 展开；入口页 <script data-hud="0"> 或网址 ?memhud=0 关掉。
 *  5. 第 2 轮（iPhone 涩谷放元气弹后卡死、只抓到一条 Script error.）：
 *     - 引擎输出：console.log / info / warn / error 套一层，原样输出，同时留最后 MAX_PRINT 行进 localStorage。
 *       Godot 的 print / printErr 缺省就走 console.log / console.error（Engine 配置 onPrint / onPrintError 的缺省实现，调用时才取 console），
 *       emscripten 自己的 err()（扩容失败、Aborted(...)）在模块初始化时 bind 的 console.error —— 本钩子先于 index.js 套好，所以都能抓到；
 *       因此不用改入口页给 startGame 传 onPrint / onPrintError。
 *     - wasm 扩容：WebAssembly.Memory.prototype.grow 套一层，记每次前后大小、成败和异常；emscripten_resize_heap 超上限时不调 grow、
 *       只 err("Cannot enlarge memory…")，按输出文字也记成一次失败。
 *     - 错误详情：error 事件（捕获阶段，含资源加载失败）记 message / filename / lineno / colno / error.stack；unhandledrejection；
 *       requestAnimationFrame 回调套 try/catch（记下原始异常再原样抛出）——Safari 对 wasm 抛出的异常在 onerror 里只给「Script error.」，
 *       这里能拿到真正的 message 和 stack；engine.rtenv.onAbort 链上一层（保留原来的），abort 文字另外从 console.error 里认。
 *     - 主循环停摆：自己跑一个 rAF 心跳（页面可见、主线程没被卡住时才会跳），引擎出帧计数 MAX_STALL_MS 不涨就记「主循环停摆」，
 *       恢复出帧再记恢复；停摆时弹中文提示。
 * 对页面行为的改动只有：WebAssembly.instantiate(Streaming)、WebAssembly.Memory.prototype.grow、WebGL 的 createProgram / deleteProgram /
 * linkProgram / clear / drawArrays、console.log / info / warn / error、requestAnimationFrame 各套一层（原样转发、异常原样抛出）。
 * 存储格式见 mem_report.html（读数页）；两边共用 KEY 前缀和 COLS 列名。
 */
(function () {
	'use strict';
	if (window.__xxmem) {
		return;
	}
	var PREFIX = 'xxmem1.';
	var IDX_KEY = PREFIX + 'index';
	var PERIOD_MS = 2000;
	var MAX_ROWS = 300;
	var MAX_SESS = 6;
	var MAX_ERR = 20;
	var MAX_PRINT = 80;
	var MAX_GROW = 40;
	var MAX_EVT = 20;
	var MAX_STALL_MS = 3000;     // 心跳在跳、引擎这么久没出帧 = 停摆
	var URGENT_GAP_MS = 500;     // 报错 / 扩容失败这类要马上落盘的，最密 0.5 s 写一次
	var GAME_STALE_MS = 10000;
	var MiB = 1048576;
	// 一条读数的列（数组，省 localStorage 空间）。null = 这一项拿不到。新列只往后加（读数页按会话索引里的 cols 认）
	var COLS = ['t', 'wasm', 'fs', 'jsu', 'jst', 'prog', 'link', 'cw', 'ch',
		'st', 'vr', 'tx', 'bf', 'nd', 'ob', 'usr', 'gc', 'lv', 'sc', 'fr', 'raf'];
	var script = document.currentScript;
	var t0 = performance.now();
	var raf0 = window.requestAnimationFrame;

	var H = window.__xxmem = {
		wasm: null,          // WebAssembly.Memory（map_perf_mem.gd 也认这个）
		prog: 0,             // 活着的 GL 程序
		link: 0,             // 累计 linkProgram 次数
		frames: 0,           // 引擎出帧计数：GL clear + drawArrays 次数
		lastFrame: 0,        // 最后一次 clear 的 performance.now()
		raf: 0,              // 引擎（页面别的代码）的 rAF 回调次数
		hb: 0,               // 本钩子自己的 rAF 心跳
		fsx: 0,              // copyToFS 写入的字节（以后的内容包走这里）
		cols: COLS,
		rows: [],
		prints: [],
		sess: null,
		last: null,
		stalled: false,
		sample: null,
		flush: null,
	};
	function now() {
		return Math.round((performance.now() - t0) / 100) / 10;
	}
	function cut(s, n) {
		s = String(s === undefined || s === null ? '' : s);
		return s.length > n ? s.slice(0, n) + '…' : s;
	}

	// ---------------------------------------------------------------- 取 wasm 内存
	function grab(res) {
		try {
			var inst = res && (res.instance || res);
			var ex = inst && inst.exports;
			if (ex) {
				for (var k in ex) {
					if (ex[k] instanceof WebAssembly.Memory) {
						H.wasm = ex[k];
					}
				}
			}
		} catch (e) { /* 只读 */ }
		return res;
	}
	try {
		var inst0 = WebAssembly.instantiate;
		WebAssembly.instantiate = function () {
			var p = inst0.apply(this, arguments);
			return p && p.then ? p.then(grab) : p;
		};
		if (WebAssembly.instantiateStreaming) {
			var str0 = WebAssembly.instantiateStreaming;
			WebAssembly.instantiateStreaming = function () {
				return str0.apply(this, arguments).then(grab);
			};
		}
	} catch (e) { /* 拿不到就退回 engine.rtenv */ }

	function wasmBytes() {
		try {
			if (H.wasm) {
				return H.wasm.buffer.byteLength;
			}
		} catch (e) { /* 往下找 */ }
		// 主控 2026-12-10：不再读 engine.rtenv.wasmMemory / HEAP8。调试版模板里它们是未导出的运行时符号，一读就 abort 整个引擎
		// （iPhone 实测原文 "'wasmMemory' was not exported"）。只用上面 instantiate / grow 钩子拿到的内存对象。
		return -1;
	}

	// ---------------------------------------------------------------- wasm 扩容（原样转发、异常原样抛出）
	try {
		var grow0 = WebAssembly.Memory.prototype.grow;
		WebAssembly.Memory.prototype.grow = function (delta) {
			var from = -1;
			try { from = this.buffer.byteLength; } catch (e) { /* 读不到 */ }
			if (!H.wasm) {
				H.wasm = this;
			}
			var r;
			try {
				r = grow0.apply(this, arguments);
			} catch (e) {
				noteGrow(from, from >= 0 ? from + (delta >>> 0) * 65536 : -1, false, 'grow', e && e.message ? e.message : e);
				throw e;
			}
			var to = -1;
			try { to = this.buffer.byteLength; } catch (e) { /* 读不到 */ }
			noteGrow(from, to, true, 'grow', '');
			return r;
		};
	} catch (e) { /* 不计 */ }

	// ---------------------------------------------------------------- GL 计数（原样转发）
	function wrapGL(proto) {
		if (!proto || proto.__xxmemWrapped) {
			return;
		}
		proto.__xxmemWrapped = true;
		var cp = proto.createProgram;
		var dp = proto.deleteProgram;
		var lp = proto.linkProgram;
		var cl = proto.clear;
		var da = proto.drawArrays;
		proto.createProgram = function () {
			var p = cp.apply(this, arguments);
			if (p) {
				H.prog++;
			}
			return p;
		};
		proto.deleteProgram = function (p) {
			if (p && !p.__xxmemDel) {
				try { p.__xxmemDel = true; } catch (e) { /* 冻结对象不记 */ }
				H.prog--;
			}
			return dp.apply(this, arguments);
		};
		proto.linkProgram = function () {
			H.link++;
			return lp.apply(this, arguments);
		};
		proto.clear = function () {
			H.frames++;
			H.lastFrame = performance.now();
			return cl.apply(this, arguments);
		};
		proto.drawArrays = function () {
			H.frames++;
			return da.apply(this, arguments);
		};
	}
	try {
		if (window.WebGL2RenderingContext) {
			wrapGL(WebGL2RenderingContext.prototype);
		}
		if (window.WebGLRenderingContext) {
			wrapGL(WebGLRenderingContext.prototype);
		}
	} catch (e) { /* 不计 */ }

	// ---------------------------------------------------------------- rAF：引擎回调计数 + 抓原始异常；自己的心跳
	if (typeof raf0 === 'function') {
		window.requestAnimationFrame = function (cb) {
			if (typeof cb !== 'function') {
				return raf0.apply(window, arguments);
			}
			return raf0.call(window, function (ts) {
				H.raf++;
				try {
					return cb(ts);
				} catch (e) {
					noteError({ kind: 'raf', msg: e && e.message ? e.message : String(e), name: e && e.name, stack: e && e.stack });
					throw e;
				}
			});
		};
		var beat = function () {
			H.hb++;
			raf0.call(window, beat);
		};
		raf0.call(window, beat);
	}

	// ---------------------------------------------------------------- 内存文件系统
	// 首包预载：GODOT_CONFIG.fileSizes 里除 .wasm 以外的文件（pck）整份复制进内存文件系统常驻（方案第 2 节）。
	var pckBytes = -1;
	function preloadBytes() {
		if (pckBytes >= 0) {
			return pckBytes;
		}
		try {
			/* global GODOT_CONFIG */
			if (typeof GODOT_CONFIG !== 'undefined' && GODOT_CONFIG.fileSizes) {
				var sum = 0;
				for (var f in GODOT_CONFIG.fileSizes) {
					if (!/\.wasm$/.test(f)) {
						sum += GODOT_CONFIG.fileSizes[f] || 0;
					}
				}
				pckBytes = sum;
			}
		} catch (e) { /* 下次再试 */ }
		return pckBytes;
	}
	var copyWrapped = false;
	function wrapCopyToFS() {
		if (copyWrapped) {
			return;
		}
		try {
			if (typeof engine !== 'undefined' && engine && typeof engine.copyToFS === 'function') {
				var orig = engine.copyToFS;
				engine.copyToFS = function (path, buffer) {
					try { H.fsx += buffer ? buffer.byteLength : 0; } catch (e) { /* 不计 */ }
					return orig.apply(this, arguments);
				};
				copyWrapped = true;
			}
		} catch (e) { /* 不计 */ }
	}
	// engine.rtenv 就是 emscripten 的 Module，abort() 时先调 Module.onAbort(what)
	var abortHooked = false;
	function hookAbort() {
		if (abortHooked) {
			return;
		}
		try {
			if (typeof engine !== 'undefined' && engine && engine.rtenv) {
				var r = engine.rtenv;
				var prevAbort = r.onAbort;
				r.onAbort = function (what) {
					noteAbort('onAbort', what);
					if (typeof prevAbort === 'function') {
						return prevAbort.apply(this, arguments);
					}
					return undefined;
				};
				abortHooked = true;
			}
		} catch (e) { /* 下次再试 */ }
	}

	// ---------------------------------------------------------------- localStorage
	function load(key, dflt) {
		try {
			var s = localStorage.getItem(key);
			return s ? JSON.parse(s) : dflt;
		} catch (e) {
			return dflt;
		}
	}
	function rowsKey(id) {
		return PREFIX + 's.' + id;
	}
	function printsKey(id) {
		return PREFIX + 'p.' + id;
	}
	function dropSession(o) {
		try {
			localStorage.removeItem(rowsKey(o.id));
			localStorage.removeItem(printsKey(o.id));
		} catch (e) { /* 忽略 */ }
	}
	var index = load(IDX_KEY, null);
	if (!index || !index.sessions) {
		index = { v: 1, sessions: [] };
	}
	index.cols = COLS;
	var params = (function () {
		try { return new URLSearchParams(location.search); } catch (e) { return null; }
	}());
	var prev = index.sessions.length ? index.sessions[index.sessions.length - 1] : null;
	var sess = H.sess = {
		id: Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36),
		page: location.pathname.split('/').pop() || 'index.html',
		path: location.pathname,
		start: Date.now(),
		last: Date.now(),
		ended: false,
		ua: navigator.userAgent,
		dpr: window.devicePixelRatio || 1,
		scr: (screen.width || 0) + 'x' + (screen.height || 0),
		n: 0,
		lost: [],
		restored: 0,
		errors: [],
		grows: [],
		growFail: 0,
		stalls: [],
		aborts: [],
		cost: { n: 0, sum: 0, max: 0 },
	};
	index.sessions.push(sess);
	while (index.sessions.length > MAX_SESS) {
		dropSession(index.sessions.shift());
	}

	var printsDirty = false;
	var lastSave = 0;
	var saveTimer = 0;
	function save() {
		lastSave = performance.now();
		if (saveTimer) {
			clearTimeout(saveTimer);
			saveTimer = 0;
		}
		sess.last = Date.now();
		sess.n = H.rows.length;
		for (var attempt = 0; attempt < 3; attempt++) {
			try {
				localStorage.setItem(rowsKey(sess.id), JSON.stringify(H.rows));
				if (printsDirty) {
					localStorage.setItem(printsKey(sess.id), JSON.stringify(H.prints));
					printsDirty = false;
				}
				localStorage.setItem(IDX_KEY, JSON.stringify(index));
				return true;
			} catch (e) {
				// 配额满：先丢最老的一次会话，再不行就砍掉本次一半读数
				if (index.sessions.length > 1) {
					dropSession(index.sessions.shift());
				} else {
					H.rows = H.rows.slice(Math.floor(H.rows.length / 2));
				}
			}
		}
		return false;
	}
	// 要紧的事（报错 / 扩容失败 / abort / 停摆）：距上次写盘够 URGENT_GAP_MS 就马上写，否则排到那时再写
	function saveUrgent() {
		var gap = performance.now() - lastSave;
		if (gap >= URGENT_GAP_MS) {
			save();
		} else if (!saveTimer) {
			saveTimer = setTimeout(save, URGENT_GAP_MS - gap);
		}
	}
	H.flush = save;

	// ---------------------------------------------------------------- 事件记录
	function pushCap(list, item, cap) {
		list.push(item);
		if (list.length > cap) {
			list.splice(0, list.length - cap);
		}
	}
	function noteGrow(from, to, ok, src, msg) {
		try {
			pushCap(sess.grows, { at: Date.now(), t: now(), from: from >= 0 ? Math.round(from / MiB * 10) / 10 : null,
				to: to >= 0 ? Math.round(to / MiB * 10) / 10 : null, ok: ok, src: src, msg: cut(msg, 300) }, MAX_GROW);
			if (!ok) {
				if (src !== 'summary') {
					sess.growFail++;      // emscripten 的「Failed to grow the heap」是前面几次 grow 失败的总结，不重复计数
				}
				saveUrgent();
			}
		} catch (e) { /* 忽略 */ }
	}
	function noteError(o) {
		try {
			var last = sess.errors.length ? sess.errors[sess.errors.length - 1] : null;
			var msg = cut(o.msg, 400);
			if (last && last.kind === o.kind && last.msg === msg) {
				last.n = (last.n || 1) + 1;
				last.lastAt = Date.now();
			} else {
				pushCap(sess.errors, { at: Date.now(), t: now(), kind: o.kind, msg: msg, name: o.name ? cut(o.name, 60) : undefined,
					file: o.file ? cut(o.file, 200) : undefined, line: o.line || undefined, col: o.col || undefined,
					stack: o.stack ? cut(o.stack, 1500) : undefined }, MAX_ERR);
			}
			saveUrgent();
		} catch (e) { /* 忽略 */ }
	}
	var lastAbortAt = 0;
	function noteAbort(src, what) {
		try {
			var t = Date.now();
			// onAbort 先到，紧跟着同一次 abort 的 console.error「Aborted(...)」只补来源
			if (t - lastAbortAt < 1000 && sess.aborts.length) {
				var a = sess.aborts[sess.aborts.length - 1];
				if (a.src.indexOf(src) < 0) {
					a.src += '+' + src;
				}
				return;
			}
			lastAbortAt = t;
			pushCap(sess.aborts, { at: t, t: now(), src: src, what: cut(what, 600) }, MAX_EVT);
			saveUrgent();
			showStall('引擎已中止（abort）', cut(what, 160));
		} catch (e) { /* 忽略 */ }
	}

	// ---------------------------------------------------------------- 引擎输出（console 原样输出 + 留最后 MAX_PRINT 行）
	// growMemory: Attempted… 是 grow 抛异常后的输出，grow 那层已记过，这里不认
	var HEAP_MAX_RE = /Cannot enlarge memory/;
	var GROW_SUM_RE = /Failed to grow the heap/;
	function argText(a) {
		if (a instanceof Error) {
			return a.stack || (a.name + ': ' + a.message);
		}
		if (typeof a === 'object' && a !== null) {
			try { return JSON.stringify(a); } catch (e) { return String(a); }
		}
		return String(a);
	}
	function notePrint(level, args) {
		var parts = [];
		for (var i = 0; i < args.length; i++) {
			parts.push(argText(args[i]));
		}
		var text = parts.join(' ');
		pushCap(H.prints, [now(), level, cut(text, 500)], MAX_PRINT);
		printsDirty = true;
		if (level === 'E') {
			if (HEAP_MAX_RE.test(text)) {
				noteGrow(-1, -1, false, 'heap-max', text);      // 超过上限，emscripten 没调 grow
			} else if (GROW_SUM_RE.test(text)) {
				noteGrow(-1, -1, false, 'summary', text);
			}
			if (/Aborted\(/.test(text)) {
				noteAbort('console', text);
			}
			saveUrgent();
		} else if (level === 'W') {
			saveUrgent();
		}
	}
	[['log', 'L'], ['info', 'L'], ['warn', 'W'], ['error', 'E']].forEach(function (p) {
		try {
			var f = console[p[0]];
			if (typeof f !== 'function') {
				return;
			}
			console[p[0]] = function () {
				try { notePrint(p[1], arguments); } catch (e) { /* 记不下也要照常输出 */ }
				return f.apply(console, arguments);
			};
		} catch (e) { /* 不计 */ }
	});

	// ---------------------------------------------------------------- 采样
	function mb(bytes) {
		return bytes >= 0 ? Math.round(bytes / MiB * 10) / 10 : null;
	}
	function num(v) {
		return typeof v === 'number' && isFinite(v) && v >= 0 ? Math.round(v * 10) / 10 : null;
	}
	var lastHb = 0;
	var lastRaf = 0;
	function checkStall() {
		var dHb = H.hb - lastHb;
		var dRaf = H.raf - lastRaf;
		lastHb = H.hb;
		lastRaf = H.raf;
		if (H.frames === 0 || H.lastFrame === 0) {
			return;      // 引擎还没画过第一帧（加载中）
		}
		var since = performance.now() - H.lastFrame;
		if (!H.stalled && since > MAX_STALL_MS && dHb >= 10) {
			// 心跳在跳（页面可见、主线程没卡住），引擎却 MAX_STALL_MS 没 clear 过
			H.stalled = true;
			pushCap(sess.stalls, { at: Date.now(), t: now(), lastFrameT: Math.round((H.lastFrame - t0) / 100) / 10,
				engineRaf: dRaf, beats: dHb, row: H.last }, MAX_EVT);
			saveUrgent();
			showStall('引擎主循环停了', '已经 ' + Math.round(since / 1000) + ' 秒没出帧（页面还活着）。' +
				(dRaf === 0 ? '引擎的 rAF 回调也停了，多半是 wasm 中止。' : '引擎 rAF 还在跑，但没在画。'));
		} else if (H.stalled && since < MAX_STALL_MS) {
			H.stalled = false;
			var s = sess.stalls[sess.stalls.length - 1];
			if (s && !s.resumeT) {
				s.resumeT = now();
			}
			saveUrgent();
		}
	}
	function sample() {
		var a = performance.now();
		wrapCopyToFS();
		hookAbort();
		var pre = preloadBytes();
		var fs = pre >= 0 ? pre + H.fsx : (H.fsx > 0 ? H.fsx : -1);
		var pm = performance.memory;
		var cv = document.getElementById('canvas');
		var g = window.__xxmem_game;
		if (!g || typeof g !== 'object' || !g.at || Date.now() - g.at > GAME_STALE_MS) {
			g = null;
		}
		var row = [
			now(),
			mb(wasmBytes()),
			mb(fs),
			pm ? mb(pm.usedJSHeapSize) : null,
			pm ? mb(pm.totalJSHeapSize) : null,
			H.prog,
			H.link,
			cv ? cv.width : null,
			cv ? cv.height : null,
			g ? num(g.st) : null,
			g ? num(g.vr) : null,
			g ? num(g.tx) : null,
			g ? num(g.bf) : null,
			g ? num(g.nd) : null,
			g ? num(g.ob) : null,
			g ? num(g.usr) : null,
			g ? num(g.gc) : null,
			g ? String(g.lv || '') : null,
			g ? String(g.sc || '') : null,
			H.frames,
			H.raf,
		];
		pushCap(H.rows, row, MAX_ROWS);
		H.last = row;
		checkStall();
		save();
		var cost = performance.now() - a;
		sess.cost.n++;
		sess.cost.sum = Math.round((sess.cost.sum + cost) * 1000) / 1000;
		sess.cost.max = Math.max(sess.cost.max, Math.round(cost * 1000) / 1000);
		drawHud(row);
		return row;
	}
	H.sample = sample;
	setInterval(sample, PERIOD_MS);

	// ---------------------------------------------------------------- 会话结束 / 报错
	window.addEventListener('pagehide', function () {
		sess.ended = true;
		save();
	});
	window.addEventListener('pageshow', function (ev) {
		if (ev.persisted) {
			sess.ended = false;
			save();
		}
	});
	document.addEventListener('visibilitychange', function () {
		if (document.visibilityState === 'hidden') {
			save();     // iOS 切后台后常被直接回收，先落盘
		}
	});
	// 捕获阶段：资源加载失败（脚本 / 图片 404）也会到这里，target 是那个元素
	window.addEventListener('error', function (ev) {
		var tg = ev.target;
		if (tg && tg !== window && tg.tagName) {
			noteError({ kind: 'res', msg: '资源加载失败 <' + String(tg.tagName).toLowerCase() + '> ' + (tg.src || tg.href || '') });
			return;
		}
		var er = ev.error;
		noteError({ kind: 'error', msg: ev.message || (er && er.message) || 'error', name: er && er.name,
			file: ev.filename, line: ev.lineno, col: ev.colno, stack: er && er.stack });
	}, true);
	window.addEventListener('unhandledrejection', function (ev) {
		var r = ev.reason;
		noteError({ kind: 'promise', msg: r && r.message ? r.message : String(r), name: r && r.name, stack: r && r.stack });
	});

	// ---------------------------------------------------------------- 界面（DOM，不进游戏画面）
	var css = '#xxmem-bar{position:fixed;top:0;left:50%;transform:translateX(-50%);z-index:1000;display:flex;align-items:center;gap:6px;' +
		'padding:2px 8px;background:rgba(19,22,33,.78);color:#fff;font:bold 11px/16px -apple-system,"PingFang SC",sans-serif;' +
		'border-radius:0 0 6px 6px;white-space:nowrap;pointer-events:auto;-webkit-user-select:none;user-select:none}' +
		'#xxmem-bar.bad{background:rgba(207,31,105,.9)}' +
		'#xxmem-bar canvas{width:72px;height:16px}' +
		'.xxmem-box{position:fixed;left:50%;top:50%;transform:translate(-50%,-50%);z-index:1001;width:min(88vw,420px);' +
		'background:#fbfcff;color:#161a26;border-radius:10px;box-shadow:0 6px 30px rgba(0,0,0,.45);' +
		'font:15px/1.5 -apple-system,"PingFang SC",sans-serif;padding:16px 18px;border-top:6px solid #ff3d8e}' +
		'.xxmem-box b{font-size:17px}.xxmem-box p{margin:6px 0;color:#5a6378;font-size:13px}' +
		'.xxmem-box .row{display:flex;gap:10px;margin-top:12px}' +
		'.xxmem-box a,.xxmem-box button{flex:1;text-align:center;padding:9px 0;border:0;border-radius:6px;font:bold 15px sans-serif;' +
		'text-decoration:none;cursor:pointer}' +
		'.xxmem-pri{background:#2f5bff;color:#fff}.xxmem-sec{background:#dde6ff;color:#1c3bc2}' +
		'.xxmem-toast{top:auto;bottom:12px;transform:translateX(-50%);border-top-color:#ffd23c;padding:10px 14px}';
	var hudOn = !(script && script.dataset && script.dataset.hud === '0');
	if (params && params.get('memhud') !== null) {
		hudOn = params.get('memhud') !== '0';
	}
	var bar = null;
	var barText = null;
	var spark = null;
	var barCollapsed = false;

	function el(tag, attrs, text) {
		var e = document.createElement(tag);
		for (var k in attrs || {}) {
			e.setAttribute(k, attrs[k]);
		}
		if (text) {
			e.textContent = text;
		}
		return e;
	}
	function ensureStyle() {
		if (!document.getElementById('xxmem-css')) {
			var st = el('style', { id: 'xxmem-css' });
			st.textContent = css;
			(document.head || document.documentElement).appendChild(st);
		}
	}
	function fmt(v) {
		return v === null || v === undefined ? '—' : String(Math.round(v));
	}
	function esc(s) {
		return String(s).replace(/[&<>"']/g, function (c) {
			return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
		});
	}
	function drawHud(row) {
		if (!hudOn || !document.body) {
			return;
		}
		if (!bar) {
			ensureStyle();
			bar = el('div', { id: 'xxmem-bar' });
			barText = el('span');
			spark = el('canvas', { width: '144', height: '32' });
			bar.appendChild(barText);
			bar.appendChild(spark);
			bar.addEventListener('click', function () {
				barCollapsed = !barCollapsed;
				spark.style.display = barCollapsed ? 'none' : '';
				drawHud(H.last);
			});
			document.body.appendChild(bar);
		}
		if (!row) {
			return;
		}
		var bad = H.stalled || sess.aborts.length > 0;
		bar.className = bad ? 'bad' : '';
		var flag = sess.aborts.length ? '【中止】' : (H.stalled ? '【停摆】' : '');
		if (barCollapsed) {
			barText.textContent = flag + 'MEM ' + fmt(row[1]);
			return;
		}
		var s = flag + 'wasm ' + fmt(row[1]) + ' · 文件 ' + fmt(row[2]);
		if (row[9] !== null) {
			s += ' · 静态 ' + fmt(row[9]) + ' · 显存 ' + fmt(row[10]);
		}
		if (row[3] !== null) {
			s += ' · JS ' + fmt(row[3]);
		}
		s += ' MB · 程序 ' + row[5];
		if (sess.growFail) {
			s += ' · 扩容失败 ' + sess.growFail;
		}
		barText.textContent = s;
		// 小曲线：最近 72 条的 wasm 堆
		var ctx = spark.getContext('2d');
		var w = spark.width;
		var h = spark.height;
		ctx.clearRect(0, 0, w, h);
		var rs = H.rows.slice(-72);
		var hi = 1;
		for (var i = 0; i < rs.length; i++) {
			hi = Math.max(hi, rs[i][1] || 0);
		}
		ctx.strokeStyle = '#d4f53c';
		ctx.lineWidth = 2;
		ctx.beginPath();
		for (var j = 0; j < rs.length; j++) {
			var x = rs.length > 1 ? j / (rs.length - 1) * (w - 2) + 1 : w / 2;
			var y = h - 2 - (rs[j][1] || 0) / hi * (h - 4);
			if (j === 0) {
				ctx.moveTo(x, y);
			} else {
				ctx.lineTo(x, y);
			}
		}
		ctx.stroke();
	}

	function box(cls, html) {
		ensureStyle();
		var d = el('div', { class: 'xxmem-box ' + cls });
		d.innerHTML = html;
		document.body.appendChild(d);
		return d;
	}
	function when(ms) {
		var d = new Date(ms);
		function p(n) { return (n < 10 ? '0' : '') + n; }
		return p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds());
	}
	function rowText(row) {
		return row ? 'wasm 堆 ' + fmt(row[1]) + ' MB · 文件 ' + fmt(row[2]) + ' MB' +
			(row[9] !== null ? ' · 静态 ' + fmt(row[9]) + ' MB · 显存 ' + fmt(row[10]) + ' MB' : '') +
			' · GL 程序 ' + row[5] : '';
	}
	function showLost(row) {
		if (!document.body || document.getElementById('xxmem-lost')) {
			return;
		}
		var d = box('', '<b>画面已停止：WebGL 上下文丢失</b>' +
			'<p>多半是手机内存不够，浏览器把图形上下文收回了。丢失时的读数已经存下，刷新以后也能在读数页看到。</p>' +
			'<p>' + rowText(row) + '</p>' +
			'<div class="row"><a class="xxmem-pri" href="mem_report.html" target="_blank">看读数</a>' +
			'<button class="xxmem-sec" type="button">用低画质重新进入</button></div>');
		d.id = 'xxmem-lost';
		d.querySelector('button').addEventListener('click', function () {
			// PF-86：游戏侧（scripts/mem_tier.gd）在丢失时已写这个标记；旧包没有游戏侧兜底时这里补写，下次开机进低内存档（网址 ?lowmem=0 清掉）
			try { localStorage.setItem('xx.lowmem.lost', JSON.stringify({ at: Date.now(), page: location.pathname, by: 'mem_hud' })); } catch (e) { /* 忽略 */ }
			location.reload();
		});
	}
	// 停摆 / 中止：一次会话只弹一次（上下文丢失框在时不弹）
	function showStall(title, detail) {
		if (!document.body || document.getElementById('xxmem-stall') || document.getElementById('xxmem-lost')) {
			return;
		}
		var d = box('', '<b>' + esc(title) + '</b><p>' + esc(detail) + '</p>' +
			'<p>最后的引擎输出、报错和扩容记录已经存下，刷新以后在读数页能看到。</p>' +
			'<div class="row"><a class="xxmem-pri" href="mem_report.html" target="_blank">看读数</a>' +
			'<button class="xxmem-sec" type="button">关闭</button></div>');
		d.id = 'xxmem-stall';
		d.querySelector('button').addEventListener('click', function () {
			d.style.display = 'none';
		});
	}

	function hookCanvas() {
		var cv = document.getElementById('canvas');
		if (!cv) {
			return false;
		}
		cv.addEventListener('webglcontextlost', function () {
			// 不调 preventDefault：引擎原有处理不变
			var row = null;
			try { row = sample(); } catch (e) { /* 读不到也要记事件 */ }
			sess.lost.push({ at: Date.now(), t: now(), row: row });
			save();
			try { localStorage.setItem(PREFIX + 'lastlost', JSON.stringify({ sid: sess.id, at: Date.now(), page: sess.page })); } catch (e) { /* 忽略 */ }
			showLost(row);
		}, false);
		cv.addEventListener('webglcontextrestored', function () {
			sess.restored++;
			save();
		}, false);
		return true;
	}

	// 上一次的结局提示（上下文丢失 / 中止 / 停摆 / 异常结束）
	function showPrevNotice() {
		if (!prev) {
			return;
		}
		var msg = '';
		if (prev.lost && prev.lost.length) {
			msg = '上次（' + when(prev.lost[prev.lost.length - 1].at) + '）WebGL 上下文丢失，丢失前的读数已保存。';
		} else if (prev.aborts && prev.aborts.length) {
			msg = '上次（' + when(prev.aborts[0].at) + '）引擎中止（abort），输出和报错已保存。';
		} else if (prev.stalls && prev.stalls.length) {
			msg = '上次（' + when(prev.stalls[0].at) + '）引擎主循环停摆，输出和报错已保存。';
		} else if (!prev.ended && Date.now() - prev.last > PERIOD_MS * 3) {
			msg = '上次页面没有正常关闭（最后读数 ' + when(prev.last) + '），可能被系统回收或崩溃。';
		}
		if (!msg) {
			return;
		}
		var d = box('xxmem-toast', '<p style="margin:0 0 6px;color:#161a26">' + msg + '</p>' +
			'<div class="row" style="margin-top:6px"><a class="xxmem-pri" href="mem_report.html" target="_blank">看读数</a>' +
			'<button class="xxmem-sec" type="button">知道了</button></div>');
		d.querySelector('button').addEventListener('click', function () {
			d.remove();
		});
		setTimeout(function () {
			if (d.parentNode) {
				d.remove();
			}
		}, 12000);
	}

	function onReady() {
		if (!hookCanvas()) {
			setTimeout(onReady, 50);
			return;
		}
		showPrevNotice();
		save();
	}
	if (document.getElementById('canvas')) {
		hookCanvas();
		if (document.readyState === 'loading') {
			document.addEventListener('DOMContentLoaded', showPrevNotice);
		} else {
			showPrevNotice();
		}
		save();
	} else if (document.readyState === 'loading') {
		document.addEventListener('DOMContentLoaded', onReady);
	} else {
		onReady();
	}
}());

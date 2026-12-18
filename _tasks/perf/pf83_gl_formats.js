/* PF-83 真机读贴图实际格式（2026-12-10）。回答「Basis 贴图在 iPhone Safari 上到底转成了 ASTC / ETC2，还是退回 RGBA8」。
 *
 * 用法（二选一）：
 *  A. 入口页：pf83_make_page.py 生成 X_pf83.html，本文件插在 <script src="index.js"> 之前——开机起所有贴图上传都记得到。
 *  B. 控制台：有 Mac 的话 Safari「开发」菜单连上 iPhone，把本文件全文粘进控制台。只记粘贴之后的上传；
 *     PF-83 起序列帧是进关卡时才读，所以先粘贴、再进关卡，照样看得到序列帧的格式。
 *
 * 做的事（只套一层计数，参数原样转发）：
 *  · 包 WebGL2 / WebGL 的 compressedTexImage2D、texImage2D、texStorage2D、deleteTexture：按 GL 内部格式记「活着的贴图」张数和字节数
 *    （压缩格式按上传的数据字节算；非压缩按 宽×高×每像素字节，含各级 mip）。
 *  · 认出 7 张像素特效序列帧（按尺寸）和两张全景天空（2048×1024 / 1024×512），单列它们的格式。
 *  · 记浏览器支持的压缩扩展（getSupportedExtensions 里的 *compressed_texture*）。
 *  · 屏幕左下角一个小读数条（点一下收起 / 展开；网址加 ?pf83hud=0 不显示），每 2 s 刷新，同时写 localStorage 的 xxpf83.last。
 *  · 控制台：__xxpf83.report() 打印汇总，__xxpf83.list() 列每张活着的贴图。
 * 判读：序列帧那几行是 ASTC_4x4 / ETC2_RGBA8 / BPTC / DXT5 = 1 B/px（Basis 生效）；是 RGBA8 = 退回未压缩（4 B/px，Basis 在这台机器上不省显存）。
 */
(function () {
	'use strict';
	if (window.__xxpf83) {
		return;
	}
	var MiB = 1048576;
	var FMT = {
		0x93B0: ['ASTC_4x4', 16], 0x93D0: ['ASTC_4x4_SRGB', 16],
		0x8E8C: ['BPTC', 16], 0x8E8D: ['BPTC_SRGB', 16], 0x8E8E: ['BPTC_RGB_F', 16], 0x8E8F: ['BPTC_RGB_UF', 16],
		0x83F0: ['DXT1', 8], 0x83F1: ['DXT1A', 8], 0x83F2: ['DXT3', 16], 0x83F3: ['DXT5', 16],
		0x8C4C: ['DXT1_SRGB', 8], 0x8C4D: ['DXT1A_SRGB', 8], 0x8C4E: ['DXT3_SRGB', 16], 0x8C4F: ['DXT5_SRGB', 16],
		0x9274: ['ETC2_RGB8', 8], 0x9275: ['ETC2_SRGB8', 8], 0x9276: ['ETC2_RGB8A1', 8], 0x9277: ['ETC2_SRGB8A1', 8],
		0x9278: ['ETC2_RGBA8', 16], 0x9279: ['ETC2_SRGB8_A8', 16], 0x9270: ['EAC_R11', 8], 0x9271: ['EAC_R11S', 8],
		0x9272: ['EAC_RG11', 16], 0x9273: ['EAC_RG11S', 16], 0x8D64: ['ETC1', 8],
		0x8DBB: ['RGTC1', 8], 0x8DBC: ['RGTC1S', 8], 0x8DBD: ['RGTC2', 16], 0x8DBE: ['RGTC2S', 16]
	};
	var RAW = {
		0x8058: ['RGBA8', 4], 0x8051: ['RGB8', 3], 0x8C43: ['SRGB8_A8', 4], 0x8C41: ['SRGB8', 3], 0x8229: ['R8', 1], 0x822B: ['RG8', 2],
		0x881A: ['RGBA16F', 8], 0x881B: ['RGB16F', 6], 0x822D: ['R16F', 2], 0x822F: ['RG16F', 4], 0x8814: ['RGBA32F', 16],
		0x822E: ['R32F', 4], 0x8059: ['RGB10_A2', 4], 0x8C3A: ['R11G11B10F', 4], 0x8D62: ['RGB565', 2], 0x8056: ['RGBA4', 2],
		0x88F0: ['D24S8', 4], 0x81A6: ['D24', 4], 0x8CAC: ['D32F', 4], 0x81A5: ['D16', 2], 0x8C3D: ['RGB9E5', 4],
		0x1908: ['RGBA', 4], 0x1907: ['RGB', 3], 0x1909: ['L', 1], 0x1906: ['A', 1], 0x190A: ['LA', 2], 0x1903: ['RED', 1]
	};
	var KNOWN = {
		'3600x720': 'fire_burst', '1568x1600': 'plasma', '1456x1472': 'implosion', '1080x816': 'crit_hit',
		'1000x784': 'parry', '544x504': 'fireball', '544x320': 'hit_spark', '2048x1024': '全景天空', '1024x512': '全景天空(1k)'
	};
	var live = new Map();          // WebGLTexture → {fmt, bytes, w, h, name}
	var exts = null;
	var seen = {};                 // 认出来的那几张：name → 'FMT WxH'
	var H = window.__xxpf83 = { live: live, seen: seen, exts: null };

	function fmtName(f) {
		return FMT[f] ? FMT[f][0] : (RAW[f] ? RAW[f][0] : ('0x' + Number(f).toString(16)));
	}
	function cur(gl, target) {
		try {
			var pname = target === 0x8513 || (target >= 0x8515 && target <= 0x851A) ? 0x8514 : 0x8069;   // CUBE / 2D
			return gl.getParameter(pname);
		} catch (e) {
			return null;
		}
	}
	function note(gl, target, level, ifmt, w, h, bytes) {
		var t = cur(gl, target);
		if (!t) {
			return;
		}
		var e = live.get(t);
		if (!e || level === 0 && e.w && (e.w !== w || e.h !== h || e.fmt !== ifmt)) {
			e = { fmt: ifmt, bytes: 0, w: w, h: h, name: '' };
			live.set(t, e);
		}
		if (level === 0) {
			e.fmt = ifmt;
			e.w = w;
			e.h = h;
			var k = w + 'x' + h;
			if (KNOWN[k]) {
				e.name = KNOWN[k];
				seen[KNOWN[k]] = fmtName(ifmt) + ' ' + k;
			}
		}
		e.bytes += bytes;
	}
	function grabExts(gl) {
		if (exts) {
			return;
		}
		try {
			exts = (gl.getSupportedExtensions() || []).filter(function (s) { return /compressed_texture/i.test(s); });
			H.exts = exts;
		} catch (e) { /* 只读 */ }
	}
	function rawBytes(ifmt, w, h, fmt, type) {
		var r = RAW[ifmt];
		var bpp = r ? r[1] : 4;
		if (ifmt === 0x1908 && type === 0x1406) {
			bpp = 16;          // RGBA + FLOAT（WebGL1 式写法）
		}
		return w * h * bpp;
	}
	function wrap(proto) {
		var cti = proto.compressedTexImage2D;
		proto.compressedTexImage2D = function (target, level, ifmt, w, h, border, a6, a7) {
			grabExts(this);
			var n = 0;
			if (a6 && a6.byteLength !== undefined) {
				n = a6.byteLength;
			} else if (typeof a6 === 'number') {
				n = a6;      // PBO 写法：(…, imageSize, offset)
			} else {
				var f = FMT[ifmt];
				n = f ? Math.ceil(w / 4) * Math.ceil(h / 4) * f[1] : 0;
			}
			note(this, target, level, ifmt, w, h, n);
			return cti.apply(this, arguments);
		};
		var ti = proto.texImage2D;
		proto.texImage2D = function (target, level, ifmt) {
			grabExts(this);
			try {
				if (arguments.length >= 8) {
					note(this, target, level, ifmt, arguments[3], arguments[4], rawBytes(ifmt, arguments[3], arguments[4], arguments[6], arguments[7]));
				} else if (arguments.length === 6 && arguments[5] && arguments[5].width) {
					var s = arguments[5];
					note(this, target, level, ifmt, s.width, s.height, rawBytes(ifmt, s.width, s.height, arguments[3], arguments[4]));
				}
			} catch (e) { /* 只计数，不影响原调用 */ }
			return ti.apply(this, arguments);
		};
		if (proto.texStorage2D) {
			var ts = proto.texStorage2D;
			proto.texStorage2D = function (target, levels, ifmt, w, h) {
				grabExts(this);
				try {
					var total = 0;
					var ww = w;
					var hh = h;
					for (var i = 0; i < levels; i++) {
						var f = FMT[ifmt];
						total += f ? Math.ceil(ww / 4) * Math.ceil(hh / 4) * f[1] : rawBytes(ifmt, ww, hh, 0, 0);
						ww = Math.max(1, ww >> 1);
						hh = Math.max(1, hh >> 1);
					}
					note(this, target, 0, ifmt, w, h, total);
				} catch (e) { /* 只计数 */ }
				return ts.apply(this, arguments);
			};
		}
		var dt = proto.deleteTexture;
		proto.deleteTexture = function (t) {
			live.delete(t);
			return dt.apply(this, arguments);
		};
	}
	if (window.WebGL2RenderingContext) {
		wrap(WebGL2RenderingContext.prototype);
	}
	if (window.WebGLRenderingContext) {
		wrap(WebGLRenderingContext.prototype);
	}

	function summary() {
		var by = {};
		live.forEach(function (e) {
			var k = fmtName(e.fmt);
			var b = by[k] || (by[k] = { n: 0, bytes: 0 });
			b.n += 1;
			b.bytes += e.bytes;
		});
		var keys = Object.keys(by).sort(function (a, b) { return by[b].bytes - by[a].bytes; });
		var total = 0;
		var parts = keys.map(function (k) {
			total += by[k].bytes;
			return k + ' ' + (by[k].bytes / MiB).toFixed(1) + 'MB×' + by[k].n;
		});
		var sheets = Object.keys(seen).map(function (k) { return k + '→' + seen[k]; });
		return {
			exts: (exts || []).join(' ').replace(/WEBGL_compressed_texture_|EXT_texture_compression_|WEBKIT_/g, '') || '(还没有上传)',
			total: (total / MiB).toFixed(1) + ' MB / ' + live.size + ' 张',
			byFmt: parts.join(' | '),
			sheets: sheets.join(' | ') || '(序列帧还没读：进关卡后再看)'
		};
	}
	H.report = function () {
		var s = summary();
		console.log('[pf83] 压缩扩展：' + s.exts + '\n[pf83] 活贴图 ' + s.total + '：' + s.byFmt + '\n[pf83] 认出的：' + s.sheets);
		return s;
	};
	H.list = function () {
		var rows = [];
		live.forEach(function (e) {
			rows.push({ fmt: fmtName(e.fmt), w: e.w, h: e.h, MB: +(e.bytes / MiB).toFixed(2), name: e.name });
		});
		rows.sort(function (a, b) { return b.MB - a.MB; });
		if (console.table) {
			console.table(rows.slice(0, 60));
		}
		return rows;
	};

	var hudOff = /[?&]pf83hud=0/.test(location.search);
	var box = null;
	var folded = false;
	function draw() {
		var s = summary();
		try {
			localStorage.setItem('xxpf83.last', JSON.stringify({ t: Date.now(), ua: navigator.userAgent, s: s }));
		} catch (e) { /* 存不下就算了 */ }
		if (hudOff || !document.body) {
			return;
		}
		if (!box) {
			box = document.createElement('div');
			box.style.cssText = 'position:fixed;left:2px;bottom:2px;z-index:99999;max-width:96vw;font:10px/1.35 monospace;' +
				'color:#fff;background:rgba(0,0,0,.6);padding:2px 4px;border-radius:3px;white-space:pre-wrap;pointer-events:auto';
			box.addEventListener('click', function () { folded = !folded; draw(); });
			document.body.appendChild(box);
		}
		box.textContent = folded ? 'pf83' : ('pf83 扩展: ' + s.exts + '\n贴图 ' + s.total + ': ' + s.byFmt + '\n' + s.sheets);
	}
	setInterval(draw, 2000);
})();

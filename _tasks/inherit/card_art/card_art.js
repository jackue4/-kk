// 启灵（抽卡）卡片 · 超能学院版（2026-12-23）——全部用代码画（Canvas 2D），不用生图服务。
// 设计坐标 1000 × 1500（卡宽 = 1000）；K = 输出倍率。每个品阶一处学院场景，分层画（天 / 中景 / 近景 / 卡框），接进立体卡时可以各自走视差。
// 用法见 render.py。

const W = 1000, H = 1500;
let K = 1, OX = 0, OY = 0;          // OX / OY：四周多画多少（立体卡的分层要露得出边）

// ---------------- 小工具 ----------------
function rng(seed) {
	let s = seed >>> 0;
	return () => {
		s = (s + 0x6D2B79F5) | 0;
		let t = Math.imul(s ^ (s >>> 15), 1 | s);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}
const lerp = (a, b, t) => a + (b - a) * t;
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
function hex(c) { const n = parseInt(c.slice(1), 16); return [n >> 16, (n >> 8) & 255, n & 255]; }
function mix(a, b, t) { const p = hex(a), q = hex(b); return '#' + p.map((v, i) => Math.round(lerp(v, q[i], t)).toString(16).padStart(2, '0')).join(''); }
function rgba(c, a) { const p = hex(c); return `rgba(${p[0]},${p[1]},${p[2]},${a})`; }
function grad(c, x0, y0, x1, y1, stops) {
	const g = c.createLinearGradient(x0, y0, x1, y1);
	stops.forEach(s => g.addColorStop(s[0], s[1]));
	return g;
}
function radial(c, x, y, r, stops) {
	const g = c.createRadialGradient(x, y, 0, x, y, r);
	stops.forEach(s => g.addColorStop(s[0], s[1]));
	return g;
}
function newLayer() {
	const cv = document.createElement('canvas');
	cv.width = Math.round((W + OX * 2) * K); cv.height = Math.round((H + OY * 2) * K);
	const c = cv.getContext('2d');
	c.scale(K, K); c.translate(OX, OY);
	c.lineCap = 'round'; c.lineJoin = 'round';
	return c;
}
function put(dst, src, alpha = 1, op = 'source-over', blur = 0) {
	dst.save();
	dst.setTransform(1, 0, 0, 1, 0, 0);
	dst.globalAlpha = alpha; dst.globalCompositeOperation = op;
	if (blur > 0) dst.filter = `blur(${blur * K}px)`;
	dst.drawImage(src.canvas, 0, 0);
	dst.restore();
}
function rrPath(c, x, y, w, h, r) { c.beginPath(); c.roundRect(x, y, w, h, r); }
function disc(c, x, y, r, col) { c.beginPath(); c.arc(x, y, r, 0, 7); c.fillStyle = col; c.fill(); }
function cap(c, x0, y0, x1, y1, w, col) { c.strokeStyle = col; c.lineWidth = w; c.lineCap = 'round'; c.beginPath(); c.moveTo(x0, y0); c.lineTo(x1, y1); c.stroke(); }
function poly(c, pts, col) { c.beginPath(); pts.forEach((p, i) => i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1])); c.closePath(); c.fillStyle = col; c.fill(); }

// ---------------- 云：赛璐璐积云（左上受光，三档明暗，底下化进天色）----------------
// 圆里靠 th 方向的一弯影子（两段弧围出来，不会在亮的那边留细线）
function crescent(c, x, y, r, d, th, col) {
	const a = Math.acos(-d / (2 * r)), b = Math.acos(d / (2 * r));
	c.beginPath(); c.arc(x, y, r, th - a, th + a); c.arc(x - Math.cos(th) * d, y - Math.sin(th) * d, r, th + b, th - b, true); c.closePath();
	c.fillStyle = col; c.fill();
}
// p = {hi, mid, sh}；fade = 底下化成什么颜色（不给 = 直接淡出）
function cumulus(dst, cx, by, w, h, seed, p, o = {}) {
	const R = rng(seed), ps = [];
	const n = o.n || 42;
	const l1 = R() * 6.28, l2 = R() * 6.28;
	const env = u => {                       // u -1..1：几个大鼓包的轮廓
		const d = Math.pow(Math.max(0, 1 - Math.abs(u) ** 2.2), 0.72);
		return h * d * (0.66 + 0.2 * Math.sin(u * 5.2 + l1) + 0.14 * Math.sin(u * 9.4 + l2));
	};
	for (let i = 0; i < n; i++) {
		const u = (i + 0.5) / n * 2 - 1 + (R() - 0.5) * 0.06;
		const e = Math.max(env(u), h * 0.08);
		for (let k = 0; k < 2; k++) {
			const f = k === 0 ? 1 : R() * 0.8;
			let r = h * lerp(0.15, 0.28, R()) * (1 - 0.3 * f) * (0.55 + 0.45 * Math.sqrt(e / h));
			r = Math.min(r, e * 0.62 + 6);
			ps.push([cx + u * w * 0.5, by - Math.max(e * f - r, r * 0.2), r, u, R() < 0.62 && r > h * 0.07]);
		}
	}
	ps.sort((a, b) => a[1] - b[1]);
	const L = newLayer();
	for (const q of ps) {
		const lit = clamp(0.6 - q[3] * 0.4 + (by - q[1]) / h * 0.8 - 0.25, 0, 1);      // 左上亮、右下暗
		const lv = lit > 0.56 ? 2 : (lit > 0.3 ? 1 : 0);
		disc(L, q[0], q[1], q[2], [p.mid, mix(p.mid, p.hi, 0.6), p.hi][lv]);
		if (q[4]) crescent(L, q[0], q[1], q[2], q[2] * 0.36, 0.95, [p.sh, mix(p.sh, p.mid, 0.55), p.mid][lv]);
	}
	// 底下整片压一层淡影，再化掉
	L.globalCompositeOperation = 'source-atop';
	L.fillStyle = grad(L, 0, by - h * 0.55, 0, by + h * 0.1, [[0, rgba(p.sh, 0)], [1, rgba(o.fade || p.sh, o.fade ? 0.95 : (o.hard ? 0.26 : 0.55))]]);
	L.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	if (!o.hard) {
		L.globalCompositeOperation = 'destination-out';
		L.fillStyle = grad(L, 0, by - h * 0.12, 0, by + h * 0.2, [[0, 'rgba(0,0,0,0)'], [1, 'rgba(0,0,0,1)']]);
		L.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	}
	put(dst, L, o.alpha || 1, 'source-over', o.blur || 0);
}
// 横着的薄云：几条圆头长条
function wisps(c, list, col) {
	list.forEach(q => { cap(c, q[0], q[1], q[0] + q[2], q[1], q[3], rgba(col, q[4])); });
}

// ---------------- 学院建筑 ----------------
// p = {wall, wallLo, side, trim, roof, roofHi, side2, win, winHi, gold}
function archWin(c, x, yb, w, h, p, lit) {
	const r = w / 2;
	c.beginPath(); c.roundRect(x - w / 2 - 5, yb - h - 5, w + 10, h + 9, [r + 5, r + 5, 3, 3]); c.fillStyle = p.trim; c.fill();
	c.beginPath(); c.roundRect(x - w / 2, yb - h, w, h, [r, r, 2, 2]);
	c.fillStyle = lit ? grad(c, 0, yb - h, 0, yb, [[0, p.lit], [1, p.lit2]]) : grad(c, 0, yb - h, 0, yb, [[0, p.win], [1, p.winHi]]); c.fill();
	if (w > 15) {
		c.fillStyle = p.trim;
		c.fillRect(x - 1.6, yb - h + 2, 3.2, h - 2);
		for (let y = yb - h + r + 4; y < yb - 6; y += Math.max(18, h / 4)) c.fillRect(x - w / 2, y, w, 2.6);
	}
}
function spire(c, x, y, w, h, p, split = 0.3) {      // 尖顶：微微内凹，右边一面背光
	const bow = 0.1;
	const face = (x0, x1, col) => {
		c.beginPath();
		c.moveTo(x + x0, y);
		c.quadraticCurveTo(x + x0 * (0.42 - bow), y - h * 0.44, x, y - h);
		c.quadraticCurveTo(x + x1 * (0.42 - bow), y - h * 0.44, x + x1, y);
		c.closePath(); c.fillStyle = col; c.fill();
	};
	const hw = w / 2;
	face(-hw, hw, grad(c, 0, y - h, 0, y, [[0, p.roof], [1, p.roofHi]]));
	face(hw * split, hw, p.side2);
	// 瓦线
	c.save();
	c.beginPath(); c.moveTo(x - hw, y); c.quadraticCurveTo(x - hw * (0.42 - bow), y - h * 0.44, x, y - h); c.quadraticCurveTo(x + hw * (0.42 - bow), y - h * 0.44, x + hw, y); c.closePath(); c.clip();
	c.strokeStyle = rgba(p.side2, 0.45); c.lineWidth = Math.max(1.6, w * 0.014);
	for (let i = 1; i < 7; i++) {
		const yy = y - h * (i * 0.115);
		c.beginPath(); c.moveTo(x - hw, yy); c.quadraticCurveTo(x, yy + w * 0.05, x + hw, yy); c.stroke();
	}
	c.restore();
	// 檐口
	rrPath(c, x - hw - w * 0.03, y - w * 0.03, w * 1.06, w * 0.075, w * 0.036); c.fillStyle = p.trim; c.fill();
	// 顶上的金球
	cap(c, x, y - h + 4, x, y - h - w * 0.2, Math.max(2.4, w * 0.024), p.gold);
	disc(c, x, y - h - w * 0.03, w * 0.052, p.gold);
}
function block(c, x, yb, w, h, sd, p) {               // 一段塔身：正面 + 右侧背光面
	c.fillStyle = grad(c, 0, yb - h, 0, yb, [[0, p.wall], [1, p.wallLo]]); c.fillRect(x - w / 2, yb - h, w, h);
	c.fillStyle = p.side; c.fillRect(x + w / 2 - sd, yb - h, sd, h);
}
function cornice(c, x, y, w, t, p) {
	rrPath(c, x - w / 2, y - t / 2, w, t, t / 2); c.fillStyle = p.trim; c.fill();
	c.fillStyle = rgba(p.side, 0.75); c.fillRect(x - w / 2 + 8, y + t / 2, w - 16, t * 0.42);
}
function clock(c, x, y, r, p) {
	disc(c, x, y, r * 1.2, p.gold);
	disc(c, x, y, r * 1.06, p.side2);
	disc(c, x, y, r * 0.95, p.face || '#ffffff');
	for (let i = 0; i < 12; i++) {
		const a = i * Math.PI / 6, k = i % 3 === 0 ? 0.62 : 0.74;
		cap(c, x + Math.cos(a) * r * k, y + Math.sin(a) * r * k, x + Math.cos(a) * r * 0.82, y + Math.sin(a) * r * 0.82, r * (i % 3 === 0 ? 0.09 : 0.05), p.side2);
	}
	cap(c, x, y, x - r * 0.36, y - r * 0.3, r * 0.12, p.side2);
	cap(c, x, y, x + r * 0.2, y - r * 0.62, r * 0.09, p.side2);
	disc(c, x, y, r * 0.11, p.gold);
}
// 钟楼：原点 = 塔底正中，整高约 1000
function tower(c, x, y, s, p, o = {}) {
	c.save(); c.translate(x, y); c.scale(s, s);
	const lit = !!o.lit;
	block(c, 0, 0, 190, 420, 48, p);
	[-58, 0].forEach(q => { archWin(c, q - 2, -250, 30, 104, p, lit); archWin(c, q - 2, -70, 30, 116, p, lit && q < 0); });
	cornice(c, 0, -196, 208, 16, p);
	cornice(c, 0, -420, 216, 20, p);
	// 钟那一层
	block(c, 0, -430, 216, 210, 52, p);
	[-108, 108].forEach(q => { c.fillStyle = q < 0 ? p.trim : mix(p.side, p.trim, 0.35); rrPath(c, q - 11, -640, 22, 212, 6); c.fill(); });
	clock(c, -18, -534, 70, p);
	cornice(c, 0, -642, 246, 22, p);
	// 四角小尖塔
	[-106, 106].forEach(q => { block(c, q, -650, 34, 44, 10, p); spire(c, q, -692, 46, 92, p); });
	// 钟室
	block(c, 0, -652, 150, 96, 38, p);
	[-46, -8, 30].forEach(q => archWin(c, q - 4, -664, 22, 66, p, lit));
	cornice(c, 0, -748, 176, 16, p);
	spire(c, 0, -754, 196, 300, p, 0.36);
	// 尖顶上的小老虎窗
	poly(c, [[-40, -800], [-16, -852], [8, -800]], p.trim); c.fillStyle = p.wall; c.fillRect(-32, -802, 32, 30); archWin(c, -16, -774, 13, 24, p, lit);
	if (o.flag) {
		c.beginPath(); c.moveTo(3, -1094); c.bezierCurveTo(34, -1112, 52, -1074, 92, -1092); c.lineTo(88, -1046); c.bezierCurveTo(52, -1030, 34, -1064, 3, -1046); c.closePath(); c.fillStyle = o.flag; c.fill();
		cap(c, 0, -1050, 0, -1098, 5, p.gold);
	}
	c.restore();
}
// 侧楼：一长条教学楼（坡屋顶 + 老虎窗 + 两排拱窗）。x = 左端
function wing(c, x, y, w, h, p, o = {}) {
	c.fillStyle = grad(c, 0, y - h, 0, y, [[0, p.wall], [1, p.wallLo]]); c.fillRect(x, y - h, w, h);
	if (o.shade) { c.fillStyle = rgba(p.side, o.shade); c.fillRect(x, y - h, w, h); }
	const rh = h * 0.42;
	c.beginPath(); c.moveTo(x - 12, y - h); c.lineTo(x + rh * 0.5, y - h - rh); c.lineTo(x + w - rh * 0.5, y - h - rh); c.lineTo(x + w + 12, y - h); c.closePath();
	c.fillStyle = grad(c, 0, y - h - rh, 0, y - h, [[0, p.roof], [1, p.roofHi]]); c.fill();
	if (o.shade) { c.fillStyle = rgba(p.side2, o.shade * 0.8); c.fill(); }
	rrPath(c, x + rh * 0.5 - 6, y - h - rh - 5, w - rh + 12, 9, 4); c.fillStyle = p.trim; c.fill();
	rrPath(c, x - 16, y - h - 6, w + 32, 13, 6); c.fill();
	const n = Math.max(2, Math.round(w / 62)), st = w / n;
	for (let i = 0; i < n; i++) {
		const cx = x + st * (i + 0.5);
		archWin(c, cx, y - h * 0.52, st * 0.4, h * 0.34, p, o.lit && (i * 7 + 3) % 5 < 3);
		archWin(c, cx, y - h * 0.06, st * 0.4, h * 0.34, p, o.lit && (i * 5 + 1) % 4 < 2);
		if (i % 2 === 0 && n > 3) {
			const dy = y - h - rh * 0.28;
			c.fillStyle = p.wall; c.fillRect(cx - 15, dy - 20, 30, 26);
			poly(c, [[cx - 23, dy - 18], [cx, dy - 46], [cx + 23, dy - 18]], p.trim); archWin(c, cx, dy + 4, 12, 22, p, o.lit);
		}
	}
}
// 天文台圆顶
function dome(c, x, y, s, p, o = {}) {
	c.save(); c.translate(x, y); c.scale(s, s);
	block(c, 0, 0, 230, 170, 60, p);
	[-74, -20].forEach(q => archWin(c, q, -34, 30, 88, p, o.lit));
	cornice(c, 0, -172, 264, 20, p);
	c.beginPath(); c.arc(0, -180, 118, Math.PI, 0); c.closePath(); c.fillStyle = grad(c, 0, -300, 0, -180, [[0, p.roof], [1, p.roofHi]]); c.fill();
	c.save(); c.clip(); c.beginPath(); c.ellipse(70, -180, 78, 140, 0, 0, 7); c.fillStyle = rgba(p.side2, 0.75); c.fill(); c.restore();
	c.strokeStyle = rgba(p.trim, 0.55); c.lineWidth = 4;
	[-70, 0, 70].forEach(q => { c.beginPath(); c.moveTo(q, -182); c.quadraticCurveTo(q * 0.8, -262, 0, -298); c.stroke(); });
	// 望远镜
	c.save(); c.translate(-34, -262); c.rotate(-0.72);
	rrPath(c, 0, -17, 116, 34, 10); c.fillStyle = p.trim; c.fill();
	rrPath(c, 104, -22, 26, 44, 9); c.fillStyle = p.gold; c.fill();
	c.restore();
	cornice(c, 0, -182, 248, 14, p);
	c.restore();
}
// 浮空岛（岛面 + 倒锥岩），上面的楼由调用者另画
function isle(c, x, y, w, p, seed) {
	const R = rng(seed), h = w * 0.62;
	const pts = [];
	for (let i = 0; i <= 14; i++) {
		const u = i / 14 * 2 - 1;
		pts.push([x + u * w / 2, y + 6 + h * Math.pow(1 - Math.abs(u) ** 1.5, 1.15) * (0.72 + 0.4 * R())]);
	}
	poly(c, [[x - w / 2, y], ...pts, [x + w / 2, y]], p.rock);
	// 岩块的亮面 / 暗面
	for (let i = 1; i < 14; i += 2) poly(c, [[pts[i][0] - w * 0.045, y], [pts[i][0] + w * 0.04, y], pts[i]], i < 7 ? p.rockHi : p.rockSh);
	c.beginPath(); c.ellipse(x, y, w * 0.53, w * 0.075, 0, 0, 7); c.fillStyle = p.grassSh; c.fill();
	c.beginPath(); c.ellipse(x, y - w * 0.014, w * 0.525, w * 0.062, 0, 0, 7); c.fillStyle = p.grass; c.fill();
}
// 树冠：和云同一套鼓包
function tree(c, x, y, w, h, seed, p) {
	cap(c, x, y, x, y - h * 0.4, w * 0.09, p.trunk);
	cumulus(c, x, y - h * 0.18, w, h * 0.86, seed, p, { hard: true, n: 26 });
}

function bigTree(c, x, y, s, seed, p) {
	c.save(); c.translate(x, y); c.scale(s, s);
	c.beginPath(); c.moveTo(-34, 0); c.quadraticCurveTo(-12, -200, -22, -420); c.lineTo(26, -420); c.quadraticCurveTo(18, -200, 44, 0); c.closePath(); c.fillStyle = p.trunk; c.fill();
	cap(c, 0, -330, -120, -470, 26, p.trunk); cap(c, 6, -300, 110, -430, 22, p.trunk);
	c.restore();
	const dk = { hi: mix(p.mid, p.sh, 0.35), mid: mix(p.mid, p.sh, 0.75), sh: mix(p.sh, '#0a5560', 0.35) };
	[[30, -430, 420, 250, dk], [-150, -400, 300, 200, dk], [150, -350, 280, 190, dk], [20, -610, 330, 230, p], [-130, -480, 280, 190, p], [150, -470, 270, 190, p], [-20, -380, 300, 170, p], [-190, -330, 220, 130, p], [130, -310, 250, 140, p]].forEach((q, i) =>
		cumulus(c, x + q[0] * s, y + q[1] * s, q[2] * s, q[3] * s, seed + i * 7, q[4], { hard: true, n: 20 }));
}

// ---------------- 光环：立绘背后那一圈 ----------------
function halo(dst, x, y, r, col, core, o = {}) {
	const L = newLayer();
	const ring = (rr, w, c2) => { L.strokeStyle = c2; L.lineWidth = w; L.beginPath(); L.arc(x, y, rr, 0, 7); L.stroke(); };
	const arc = (rr, w, a0, a1, c2) => { L.strokeStyle = c2; L.lineWidth = w; L.lineCap = 'round'; L.beginPath(); L.arc(x, y, rr, a0, a1); L.stroke(); };
	const rot = o.rot || -0.5;
	const seg = o.seg || 4;
	for (let i = 0; i < seg; i++) {
		const a = rot + i * 2 * Math.PI / seg;
		arc(r, 20, a + 0.13, a + 2 * Math.PI / seg - 0.13, core);
		L.beginPath(); L.arc(x + Math.cos(a) * r, y + Math.sin(a) * r, 15, 0, 7); L.fillStyle = core; L.fill();
	}
	if (o.lv >= 1) ring(r - 34, 4, core);
	if (o.lv >= 2) for (let i = 0; i < 48; i++) { const a = i * Math.PI / 24; if (i % 12 !== 0) cap(L, x + Math.cos(a) * (r - 50), y + Math.sin(a) * (r - 50), x + Math.cos(a) * (r - (i % 4 ? 58 : 70)), y + Math.sin(a) * (r - (i % 4 ? 58 : 70)), 5, core); }
	if (o.lv >= 3) { for (let i = 0; i < seg; i++) { const a = rot + (i + 0.5) * 2 * Math.PI / seg; arc(r + 32, 7, a - 0.34, a + 0.34, core); } }
	if (o.lv >= 4) { for (let i = 0; i < seg * 2; i++) { const a = rot + (i + 0.5) * Math.PI / seg; arc(r + 54, 5, a - 0.1, a + 0.1, core); disc(L, x + Math.cos(a) * (r + 54) , y + Math.sin(a) * (r + 54), 8, core); } }
	// 发光：同一个形状模糊两遍垫在底下（柔，不扎眼）
	const G = newLayer(); put(G, L); G.globalCompositeOperation = 'source-in'; G.fillStyle = col; G.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	const D = newLayer(); put(D, L); D.globalCompositeOperation = 'source-in'; D.fillStyle = o.deep || col; D.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	put(dst, D, 0.5, 'source-over', 9);
	put(dst, G, 0.75, 'source-over', 26);
	put(dst, G, 0.8, 'source-over', 7);
	put(dst, L, o.alpha || 0.96);
}

// ---------------- 点缀 ----------------
function petal(c, x, y, s, rot, a, b) {
	c.save(); c.translate(x, y); c.rotate(rot); c.scale(s, s);
	c.beginPath(); c.moveTo(0, 26); c.bezierCurveTo(-26, 10, -22, -22, -6, -26); c.lineTo(0, -18); c.lineTo(6, -26); c.bezierCurveTo(22, -22, 26, 10, 0, 26); c.closePath();
	c.fillStyle = grad(c, 0, -26, 0, 26, [[0, a], [1, b]]); c.fill();
	c.restore();
}
function leaf(c, x, y, s, rot, a, b) {
	c.save(); c.translate(x, y); c.rotate(rot); c.scale(s, s);
	c.beginPath(); c.moveTo(0, 28); c.quadraticCurveTo(-24, 0, 0, -28); c.quadraticCurveTo(24, 0, 0, 28); c.fillStyle = a; c.fill();
	c.beginPath(); c.moveTo(0, 28); c.quadraticCurveTo(24, 0, 0, -28); c.closePath(); c.fillStyle = b; c.fill();
	c.restore();
}
function ginkgo(c, x, y, s, rot) {                    // 银杏叶
	c.save(); c.translate(x, y); c.rotate(rot); c.scale(s, s);
	cap(c, 0, 4, 0, 34, 4, '#e08a1e');
	c.beginPath(); c.moveTo(0, 8); c.quadraticCurveTo(-26, 0, -30, -16); c.quadraticCurveTo(-18, -32, -2, -20); c.lineTo(0, -10); c.lineTo(2, -20); c.quadraticCurveTo(18, -32, 30, -16); c.quadraticCurveTo(26, 0, 0, 8); c.closePath();
	c.fillStyle = grad(c, -30, -20, 30, 10, [[0, '#fff0a0'], [1, '#ffb52a']]); c.fill();
	c.restore();
}
function plane(c, x, y, s, rot, a, b) {             // 纸飞机
	c.save(); c.translate(x, y); c.rotate(rot); c.scale(s, s);
	poly(c, [[60, -6], [-46, -40], [-20, 0]], a);
	poly(c, [[60, -6], [-20, 0], [-28, 30]], b);
	poly(c, [[60, -6], [-20, 0], [-40, 14]], mix(b, '#24407a', 0.35));
	c.restore();
}
function scatter(dst, list, fn) { list.forEach(q => { const L = q[5] ? newLayer() : dst; fn(L, ...q.slice(0, 4)); if (q[5]) put(dst, L, 1, 'source-over', q[5]); }); }
function dots(c, seed, n, x0, y0, x1, y1, col, rmin, rmax) {
	const R = rng(seed);
	for (let i = 0; i < n; i++) disc(c, lerp(x0, x1, R()), lerp(y0, y1, R()), lerp(rmin, rmax, R() * R()), rgba(col, 0.35 + 0.65 * R()));
}
function plus(c, x, y, s, col) { cap(c, x - s, y, x + s, y, s * 0.62, col); cap(c, x, y - s, x, y + s, s * 0.62, col); }

// ---------------- 六个品阶 ----------------
const TIER = [
	{ ch: '凡', main: '#7f8fab', deep: '#5a6985', line: '#c9d4e6', soft: '#eef2f8', lv: 0 },
	{ ch: '灵', main: '#18b487', deep: '#0b8369', line: '#9ff0cf', soft: '#e6fff5', lv: 1 },
	{ ch: '玄', main: '#2f6bff', deep: '#1c47cf', line: '#a8d2ff', soft: '#eaf4ff', lv: 2 },
	{ ch: '天', main: '#8450f0', deep: '#5a2bc4', line: '#dcc2ff', soft: '#f5edff', lv: 3 },
	{ ch: '神', main: '#ff9f1c', deep: '#e0641a', line: '#ffe08a', soft: '#fff8e0', lv: 4 },
	{ ch: '帝', main: '#5f7de8', deep: '#2f3f9a', line: '#d6e6ff', soft: '#ffffff', lv: 4 },
];
const MASCOT = { x: 500, y: 570, s: 850 };          // 立绘放哪、多大

// 建筑只在左右两侧露得出来（立绘挡住中间）：标志性的东西都靠边放；tilt = 整个中景歪几度
function tilt(c, deg, fn) { c.save(); c.translate(500, 1130); c.rotate(deg * Math.PI / 180); c.translate(-500, -1130); fn(); c.restore(); }
function wash(c, col, a0, a1) { c.globalCompositeOperation = 'source-atop'; c.fillStyle = grad(c, 0, 250, 0, 1130, [[0, rgba(col, a0)], [1, rgba(col, a1)]]); c.fillRect(-OX, -OY, W + OX * 2, H + OY * 2); c.globalCompositeOperation = 'source-over'; }
// L = {sky 天, cloud 云, far 教学楼, mark 标志建筑, near 树丛 / 近云, spill 溢到卡框外面的}；flat = 只出平面样张（不画溢出）
function ground(c, y, a, b) { c.fillStyle = grad(c, 0, y, 0, y + 420, [[0, a], [1, b]]); c.fillRect(-OX, y, W + OX * 2, H + OY - y); }
function hedge(c, seed, g, base, hs) {                 // 一排树丛，底下填实
	ground(c, base - 34, mix(g.mid, g.sh, 0.5), g.sh);
	hs.forEach((q, i) => tree(c, q[0], base, q[1], q[2], seed + i * 5, g));
}
function rowWings(c, y, w, h, p, o, xs) { xs.forEach((x, i) => wing(c, x, y, w, h * (i % 2 ? 0.9 : 1), p, Object.assign({}, o, { shade: i % 2 ? 0.2 : 0 }))); }
function vfill(c, col) { c.fillStyle = col; c.fillRect(-OX, -OY, W + OX * 2, H + OY * 2); }
// 花枝 / 叶枝：从角上伸进来，花团 + 散瓣
function branch(c, x, y, dir, s, seed, g, fn) {
	c.save(); c.translate(x, y); c.scale(s * dir, s);
	c.strokeStyle = g.trunk; c.lineCap = 'round';
	[[0, 0, 150, 30, 330, 150, 20], [140, 40, 200, 120, 210, 240, 13], [60, 10, 90, 90, 70, 170, 11], [230, 84, 320, 60, 420, 100, 10]].forEach(q => { c.lineWidth = q[6]; c.beginPath(); c.moveTo(q[0], q[1]); c.quadraticCurveTo(q[2], q[3], q[4], q[5]); c.stroke(); });
	c.restore();
	[[20, 30, 190, 120], [120, 60, 210, 130], [240, 110, 200, 120], [330, 180, 170, 110], [205, 270, 160, 100], [72, 200, 150, 95], [420, 125, 130, 80]].forEach((q, i) => cumulus(c, x + q[0] * s * dir, y + (q[1] + 40) * s, q[2] * s, q[3] * s, seed + i * 3, g, { hard: true, n: 14 }));
	const R = rng(seed);
	for (let i = 0; i < 16; i++) fn(c, x + lerp(-20, 460, R()) * s * dir, y + lerp(20, 330, R()) * s, lerp(0.5, 0.85, R()) * s, R() * 6.28);
}
const PINK = { hi: '#ffe4f3', mid: '#efaae4', sh: '#b069d6', trunk: '#4a2f78' };
const LEAFG = { hi: '#b4f580', mid: '#4ccb78', sh: '#149270', trunk: '#5a5146' };
const SCENES = [
	// 凡 · 清晨的校门口：淡银蓝，安静
	L => {
		const { sky, cloud, far, mark, near } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#7f9fd0'], [0.45, '#b3caea'], [0.85, '#e8f0fa'], [1, '#f6f9fd']]));
		wisps(sky, [[600, 120, 200, 18, 0.5], [660, 152, 260, 12, 0.4], [-260, 200, 240, 16, 0.4]], '#ffffff');
		const cl = { hi: '#ffffff', mid: '#dbe6f5', sh: '#a9bddd' };
		cumulus(cloud, -270, 980, 560, 420, 15, cl); cumulus(cloud, 1290, 960, 560, 480, 25, cl); cumulus(cloud, 120, 900, 700, 560, 11, cl); cumulus(cloud, 940, 980, 520, 330, 5, cl);
		const p = { wall: '#f1f4fa', wallLo: '#d7e0ee', side: '#a7b6d1', trim: '#ffffff', roof: '#5f77a6', roofHi: '#849ac4', side2: '#4a6090', win: '#6a83b4', winHi: '#b4c8e8', gold: '#dcc68c', lit: '#fff', lit2: '#fff' };
		ground(far, 1140, '#dfe8f2', '#a9b9cf');
		tilt(far, 2.5, () => rowWings(far, 1150, 560, 180, p, {}, [-740, -160, 480, 1060]));
		tilt(mark, 2.5, () => tower(mark, 852, 1160, 0.9, p, {}));
		wash(far, '#cfdcf0', 0.06, 0.3); wash(mark, '#cfdcf0', 0.04, 0.2);
		const g = { hi: '#b4d0c4', mid: '#83aca4', sh: '#5b868a', trunk: '#6a6f7c' };
		hedge(near, 21, g, 1210, [[-300, 330, 300], [40, 330, 330], [1300, 330, 290], [980, 300, 250], [270, 280, 190], [720, 300, 180], [500, 300, 150], [-110, 260, 210], [1150, 260, 190]]);
	},
	// 灵 · 林荫道：满眼绿，风里飘叶子
	L => {
		const { sky, cloud, far, mark, near, spill } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#0f9fc6'], [0.42, '#55d3d8'], [0.82, '#d2f9e4'], [1, '#f4fff0']]));
		const cl = { hi: '#ffffff', mid: '#c6f0ec', sh: '#7fcfd6' };
		wisps(sky, [[250, 92, 220, 18, 0.5], [310, 126, 260, 12, 0.4], [-250, 160, 260, 16, 0.4]], '#ffffff');
		cumulus(cloud, -260, 960, 560, 520, 31, cl); cumulus(cloud, 1300, 900, 600, 600, 47, cl); cumulus(cloud, 700, 860, 900, 700, 17, cl); cumulus(cloud, 60, 980, 560, 360, 26, cl);
		const p = { wall: '#fdfef6', wallLo: '#d9f0e2', side: '#93c9bb', trim: '#ffffff', roof: '#0f917b', roofHi: '#36c49a', side2: '#0a665f', win: '#27858c', winHi: '#a8ebe0', gold: '#ffd66b', lit: '#fff', lit2: '#fff' };
		ground(far, 1140, '#8fe09a', '#3dae7c');
		tilt(far, -3.5, () => rowWings(far, 1155, 600, 190, p, {}, [-780, -160, 520, 1140]));
		tilt(mark, -3.5, () => tower(mark, 140, 1160, 0.86, p, { flag: '#18b487' }));
		wash(far, '#d4f7e8', 0.04, 0.22); wash(mark, '#d4f7e8', 0.02, 0.14);
		bigTree(mark, 900, 1200, 1.08, 3, LEAFG);
		hedge(near, 12, LEAFG, 1225, [[-310, 360, 320], [10, 360, 290], [1310, 360, 320], [990, 280, 260], [270, 320, 200], [760, 330, 210], [520, 320, 160], [-140, 280, 220], [1150, 280, 220]]);
		if (spill) { branch(spill, 1060, 20, -1, 0.92, 9, LEAFG, (c, x, y, s2, r) => leaf(c, x, y, s2, r, '#b8f28a', '#5fd07e')); [[-10, 1240, 330, 230, 8], [90, 1262, 250, 150, 18]].forEach(q => cumulus(spill, ...q, LEAFG, { hard: true, n: 22 })); }
	},
	// 玄 · 盛夏蓝天下的钟楼（主城那座）
	L => {
		const { sky, cloud, far, mark, near, spill } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#0a4fdc'], [0.4, '#2f8bfa'], [0.8, '#9fdaff'], [1, '#e4f6ff']]));
		const cl = { hi: '#ffffff', mid: '#c4e0ff', sh: '#6fadf4' };
		wisps(sky, [[240, 86, 200, 18, 0.45], [300, 120, 260, 12, 0.35], [1010, 180, 240, 16, 0.4]], '#ffffff');
		cumulus(cloud, -290, 960, 560, 560, 13, cl); cumulus(cloud, 1310, 960, 560, 660, 33, cl); cumulus(cloud, 130, 990, 860, 860, 41, cl, { n: 46 }); cumulus(cloud, 960, 1040, 620, 520, 23, cl);
		const p = { wall: '#ffffff', wallLo: '#d6e6fb', side: '#92b5e8', trim: '#ffffff', roof: '#1b4cd0', roofHi: '#4583f6', side2: '#17389a', win: '#2a5dc0', winHi: '#a7d5ff', gold: '#ffd05a', lit: '#fff', lit2: '#fff' };
		const g = { hi: '#93e688', mid: '#3dbd86', sh: '#178283', trunk: '#3c5a6a' };
		ground(far, 1140, '#8fdc9a', '#2f9f86');
		tilt(far, 4, () => rowWings(far, 1155, 620, 200, p, {}, [-830, -190, 470, 1110]));
		tilt(mark, 4, () => tower(mark, 842, 1165, 0.88, p, { flag: '#ff4d5e' }));
		wash(far, '#bfe0ff', 0.05, 0.24); wash(mark, '#bfe0ff', 0.02, 0.14);
		hedge(near, 9, g, 1225, [[-310, 360, 300], [20, 380, 300], [1310, 360, 300], [990, 300, 270], [290, 320, 190], [760, 320, 180], [520, 300, 150], [-140, 280, 210], [1150, 280, 210]]);
		if (spill) { const c2 = { hi: '#ffffff', mid: '#d3e7ff', sh: '#86b8f4' }; [[-10, 1262, 420, 210, 8], [130, 1276, 260, 120, 18], [1010, 1262, 400, 230, 28], [860, 1278, 240, 110, 38]].forEach(q => cumulus(spill, ...q, c2, { hard: true, n: 24 })); }
	},
	// 天 · 夜里的天文台：月亮、亮着灯的窗、夜樱
	L => {
		const { sky, cloud, far, mark, near, spill } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#1c1166'], [0.38, '#5230c4'], [0.74, '#a874f0'], [1, '#ffcfe6']]));
		dots(sky, 7, 90, -320, -300, 1320, 560, '#ffffff', 2, 5);
		sky.fillStyle = radial(sky, 770, 230, 420, [[0, 'rgba(255,240,208,0.8)'], [0.36, 'rgba(214,170,255,0.4)'], [1, 'rgba(160,110,255,0)']]); sky.fillRect(300, -300, 1000, 1000);
		disc(sky, 770, 230, 138, '#fff4d6'); [[722, 196, 24], [800, 292, 34], [826, 184, 16], [738, 296, 12]].forEach(q => disc(sky, q[0], q[1], q[2], '#f2dfbe'));
		const cl = { hi: '#efd6ff', mid: '#b98ff4', sh: '#7a4fdc' };
		cumulus(cloud, -290, 980, 560, 480, 53, cl); cumulus(cloud, 1310, 960, 560, 560, 63, cl); cumulus(cloud, 900, 960, 700, 500, 29, cl); cumulus(cloud, 80, 990, 660, 420, 37, cl);
		const p = { wall: '#b29aee', wallLo: '#d3b2ee', side: '#6446bd', trim: '#e9dbff', roof: '#33198c', roofHi: '#5636c2', side2: '#220f66', win: '#352088', winHi: '#6c4cd0', gold: '#ffd27a', lit: '#fff3c0', lit2: '#ffbf5e', face: '#fff6dc' };
		ground(far, 1140, '#c78fe6', '#7442c0');
		tilt(far, -3, () => rowWings(far, 1155, 620, 175, p, { lit: true }, [-800, -160, 500, 1140]));
		tilt(mark, -3, () => {
			block(mark, 900, 1170, 190, 430, 50, p); [[850, 1060], [900, 1060], [850, 900], [900, 900]].forEach(q => archWin(mark, q[0], q[1], 28, 96, p, true));
			dome(mark, 890, 750, 0.92, p, { lit: true }); tower(mark, 128, 1160, 0.86, p, { lit: true });
		});
		hedge(near, 15, PINK, 1225, [[-310, 380, 320], [20, 400, 310], [1310, 380, 320], [970, 400, 280], [300, 330, 200], [740, 320, 190], [530, 300, 150], [-150, 300, 220], [1150, 300, 230]]);
		if (spill) { branch(spill, -60, 30, 1, 0.9, 12, PINK, (c, x, y, s2, r) => petal(c, x, y, s2, r, '#fff0fa', '#f4b0e4')); [[1010, 1250, 360, 250, 8], [880, 1270, 260, 150, 18]].forEach(q => cumulus(spill, ...q, PINK, { hard: true, n: 22 })); }
	},
	// 神 · 黄昏的浮空学院：落日、金云
	L => {
		const { sky, cloud, far, mark, near, spill } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#c92f3c'], [0.3, '#fb6d2a'], [0.66, '#ffbd46'], [1, '#fff2b4']]));
		sky.fillStyle = radial(sky, 500, 620, 760, [[0, 'rgba(255,250,214,0.95)'], [0.5, 'rgba(255,222,120,0.5)'], [1, 'rgba(255,150,50,0)']]); sky.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
		const cl = { hi: '#fff3c4', mid: '#ffb964', sh: '#e8693f' };
		wisps(sky, [[250, 84, 240, 18, 0.55], [230, 118, 180, 12, 0.45], [560, 100, 160, 12, 0.4], [-260, 240, 260, 16, 0.4], [1040, 260, 240, 14, 0.4]], '#ffd98a');
		cumulus(cloud, -290, 1000, 560, 620, 57, cl); cumulus(cloud, 1310, 1000, 580, 700, 67, cl); cumulus(cloud, 60, 1010, 760, 640, 44, cl); cumulus(cloud, 960, 1060, 700, 460, 50, cl);
		const p = { wall: '#fff2cf', wallLo: '#ffd68e', side: '#dc8449', trim: '#fffbe9', roof: '#b02d20', roofHi: '#ea5c30', side2: '#7d1c18', win: '#a5461f', winHi: '#ffb45a', gold: '#ffe07a', lit: '#fffbe0', lit2: '#ffd25a', rock: '#b9623f', rockHi: '#e8935a', rockSh: '#8c4032', grass: '#ffe08a', grassSh: '#dd8b34' };
		isle(far, 96, 560, 270, p, 9); tower(far, 104, 556, 0.36, p, { lit: true }); isle(far, 1230, 420, 220, p, 15); tower(far, 1230, 416, 0.3, p, { lit: true }); isle(far, 360, 300, 110, p, 19);
		isle(mark, 872, 700, 350, p, 5); wing(mark, 755, 696, 240, 92, p, { lit: true }); tower(mark, 876, 696, 0.55, p, { lit: true, flag: '#ff5a3c' });
		const c2 = { hi: '#fff9dc', mid: '#ffd488', sh: '#f09048' };
		ground(near, 1210, '#ffdb96', '#f09a50');
		[[-300, 700, 380, 91], [1300, 700, 400, 96], [20, 620, 330, 61], [980, 660, 350, 66], [480, 640, 220, 71]].forEach(q => cumulus(near, q[0], 1262, q[1], q[2], q[3], c2, { hard: true }));
		if (spill) [[-20, 1262, 470, 270, 8], [150, 1282, 280, 140, 18], [1020, 1262, 470, 290, 28], [850, 1284, 280, 140, 38], [1040, 150, 260, 110, 48]].forEach(q => cumulus(spill, ...q, c2, { hard: true, n: 26 }));
	},
	// 帝 · 云海之上的天空学院：深空、极光
	L => {
		const { sky, cloud, far, mark, near, spill } = L;
		vfill(sky, grad(sky, 0, 0, 0, 1150, [[0, '#0a1550'], [0.36, '#2547b4'], [0.72, '#74adf4'], [1, '#e8f5ff']]));
		dots(sky, 19, 90, -320, -300, 1320, 480, '#ffffff', 2, 5);
		const A = newLayer();                      // 极光：几条宽的软带
		[['#8df5e2', 90], ['#b8a4ff', 200], ['#ffc4e4', 300]].forEach(q => { A.strokeStyle = rgba(q[0], 0.75); A.lineWidth = 78; A.beginPath(); A.moveTo(-460, q[1] + 40); A.quadraticCurveTo(-200, q[1] + 300, -80, q[1] + 170); A.bezierCurveTo(260, q[1] - 160, 560, q[1] + 260, 1100, q[1] - 90); A.lineTo(1460, q[1] - 200); A.stroke(); });
		put(sky, A, 0.7, 'screen', 26);
		const cl = { hi: '#ffffff', mid: '#cfe2ff', sh: '#82adf0' };
		cumulus(cloud, -290, 1020, 560, 560, 77, cl); cumulus(cloud, 1310, 1020, 580, 640, 87, cl); cumulus(cloud, 80, 1040, 760, 560, 72, cl); cumulus(cloud, 950, 1060, 700, 480, 79, cl);
		const p = { wall: '#ffffff', wallLo: '#dfeaff', side: '#9fb4e8', trim: '#ffffff', roof: '#c08f30', roofHi: '#f2cf7a', side2: '#80602c', win: '#4c6dc8', winHi: '#bfe2ff', gold: '#ffdf8a', lit: '#fff8d8', lit2: '#ffdf90', rock: '#8199d6', rockHi: '#bccff8', rockSh: '#5c78c0', grass: '#e2f3ff', grassSh: '#9bbbea' };
		isle(far, 96, 580, 270, p, 21); tower(far, 104, 576, 0.38, p, {}); isle(far, 1230, 440, 220, p, 25); tower(far, 1230, 436, 0.3, p, {}); isle(far, 350, 280, 110, p, 29);
		isle(mark, 872, 720, 360, p, 12); wing(mark, 750, 716, 250, 96, p, {}); tower(mark, 876, 716, 0.57, p, { flag: '#6f8cff' });
		const c2 = { hi: '#ffffff', mid: '#dbe9ff', sh: '#98baf4' };
		ground(near, 1210, '#e2eeff', '#9fbff2');
		[[-300, 700, 380, 93], [1300, 700, 400, 98], [20, 660, 360, 83], [970, 680, 370, 88], [490, 660, 240, 90]].forEach(q => cumulus(near, q[0], 1262, q[1], q[2], q[3], c2, { hard: true }));
		if (spill) [[-20, 1262, 490, 280, 8], [150, 1282, 280, 140, 18], [1020, 1262, 490, 300, 28], [850, 1284, 280, 140, 38], [-40, 330, 260, 110, 48]].forEach(q => cumulus(spill, ...q, c2, { hard: true, n: 26 }));
	},
];
const LAYERS = ['sky', 'cloud', 'far', 'mark', 'near'];
function sceneLayers(t, spill) {
	const L = {}; LAYERS.forEach(k => { L[k] = newLayer(); });
	if (spill) L.spill = newLayer();
	SCENES[t](L);
	return L;
}

// 光环在中景和近景之间；飘的东西在最前面
const HALO = [
	{ col: '#ffffff', core: '#ffffff' }, { col: '#3fe0a4', core: '#f4fff8' }, { col: '#5aa8ff', core: '#ffffff' },
	{ col: '#c07bff', core: '#fff4ff' }, { col: '#ff9a2a', core: '#fffbe0' }, { col: '#8fc4ff', core: '#ffffff' },
];
function floats(c, t) {
	const pk = (a, b) => (L, x, y, s, r) => petal(L, x, y, s, r, a, b);
	const lf = (a, b) => (L, x, y, s, r) => leaf(L, x, y, s, r, a, b);
	const gk = (L, x, y, s, r) => ginkgo(L, x, y, s, r);
	if (t === 0) scatter(c, [[86, 470, 0.7, 0.6], [918, 900, 0.8, 2.2], [120, 980, 0.6, 1.1]], lf('#c6d6d0', '#9cb3b2'));
	if (t === 1) scatter(c, [[92, 360, 1.0, 0.7], [910, 300, 0.8, 2.3], [70, 820, 1.2, 1.4], [930, 1020, 1.0, 0.3], [190, 1010, 0.7, 2.7], [760, 110, 0.7, 1.2], [960, 640, 2.0, 0.9, 5]], lf('#b8f28a', '#5fd07e'));
	if (t === 2) { plane(c, 150, 330, 1.25, -0.5, '#ffffff', '#cfe2fb'); plane(c, 900, 990, 0.8, -0.35, '#ffffff', '#cfe2fb'); scatter(c, [[70, 700, 0.8, 0.8], [935, 770, 0.7, 2.0], [240, 1030, 0.7, 2.6], [90, 1000, 1.0, 1.2]], pk('#ffffff', '#cfe4ff')); }
	if (t === 3) scatter(c, [[90, 470, 1.0, 0.7], [930, 420, 0.9, 2.2], [70, 800, 1.2, 1.5], [930, 900, 1.0, 0.4], [210, 1020, 0.8, 2.6], [760, 1040, 0.8, 1.0], [740, 90, 0.8, 1.7], [40, 1060, 2.2, 0.8, 5], [965, 640, 2.0, 2.4, 5]], pk('#ffe9f7', '#f2a8e2'));
	if (t === 4) scatter(c, [[92, 700, 1.05, 0.6], [925, 820, 0.95, 2.3], [70, 960, 0.8, 1.5], [230, 1040, 0.8, 2.7], [800, 1050, 1.0, 0.4], [420, 92, 0.7, 1.9], [968, 470, 1.8, 2.2, 5]], gk);
	if (t === 5) scatter(c, [[90, 740, 1.0, 0.7], [925, 860, 0.95, 2.2], [76, 960, 0.8, 1.5], [230, 1050, 0.8, 2.6], [790, 1050, 0.9, 0.4], [40, 850, 2.2, 0.8, 5], [966, 440, 2.0, 2.4, 5]], pk('#ffffff', '#cbdcff'));
}

// ---------------- 卡框：白相框 + 底下的弧形色带 + 名牌 ----------------
const PLATE = { x: 500, y: 1284, w: 800, h: 136 };
const RO = 86, FR = 30, RI = 62;
function bandPath(c, dy) {
	c.beginPath(); c.moveTo(-20, 1196 + dy);
	c.bezierCurveTo(220, 1120 + dy, 420, 1118 + dy, 560, 1146 + dy);
	c.bezierCurveTo(720, 1178 + dy, 880, 1170 + dy, 1020, 1112 + dy);
	c.lineTo(1020, 1520); c.lineTo(-20, 1520); c.closePath();
}
function frameFill(c, t) {
	if (t === 4) return grad(c, 0, 0, W, H, [[0, '#fff3c4'], [0.25, '#ffcf5a'], [0.5, '#fff0b4'], [0.75, '#ffbf47'], [1, '#ffe9a6']]);
	if (t === 5) return grad(c, 0, 0, W, H, [[0, '#ffffff'], [0.2, '#dff3ff'], [0.4, '#eee4ff'], [0.6, '#ffe9f4'], [0.8, '#fff4da'], [1, '#e6fbff']]);
	if (t === 3) return grad(c, 0, 0, W, H, [[0, '#ffffff'], [0.5, '#f1e6ff'], [1, '#ffffff']]);
	return '#ffffff';
}
function drawFrame(c, t, noPlate) {
	const T = TIER[t];
	c.save();
	rrPath(c, FR, FR, W - FR * 2, H - FR * 2, RI); c.clip();
	// 色带：上沿一道浅色、一道白，下面品阶色
	bandPath(c, -34); c.fillStyle = rgba(T.line, 0.85); c.fill();
	bandPath(c, -12); c.fillStyle = '#ffffff'; c.fill();
	bandPath(c, 0); c.fillStyle = grad(c, 0, 1120, 0, 1480, [[0, T.main], [1, T.deep]]); c.fill();
	// 色带里的斜胶囊暗纹
	c.save(); bandPath(c, 0); c.clip();
	for (let j = 0; j < 7; j++) for (let i = -2; i < 14; i++) {
		const x = i * 96 + (j % 2) * 48, y = 1130 + j * 62;
		cap(c, x, y + 20, x + 34, y - 20, 13, rgba('#ffffff', 0.085));
	}
	[124, 876].forEach(x => { shieldPath(c, x, 1408, 0.36); c.strokeStyle = 'rgba(255,255,255,0.42)'; c.lineWidth = 6; c.lineJoin = 'round'; c.stroke(); bolt(c, x, 1409, 0.38, 'rgba(255,255,255,0.42)'); });
	c.restore();
	c.restore();
	// 相框
	c.beginPath(); c.roundRect(0, 0, W, H, RO); c.roundRect(FR, FR, W - FR * 2, H - FR * 2, RI);
	c.fillStyle = frameFill(c, t); c.fill('evenodd');
	c.strokeStyle = t === 5 ? grad(c, 0, 0, W, H, [[0, '#8fe6ff'], [0.3, '#b9a6ff'], [0.55, '#ffb3dc'], [0.8, '#ffe0a0'], [1, '#8fe6ff']]) : (t === 0 ? T.line : T.main);
	c.lineWidth = t >= 3 ? 9 : 7; rrPath(c, FR, FR, W - FR * 2, H - FR * 2, RI); c.stroke();
	c.strokeStyle = rgba(t === 4 ? '#e08a1e' : T.deep, 0.28); c.lineWidth = 3; rrPath(c, 1.5, 1.5, W - 3, H - 3, RO - 1.5); c.stroke();
	// 高阶：相框四边中点的小胶囊扣
	if (t >= 3) [[500, 15, 1], [500, H - 15, 1], [15, 640, 0], [W - 15, 640, 0]].forEach(q => {
		const a = q[2] ? 46 : 0, b = q[2] ? 0 : 46;
		cap(c, q[0] - a, q[1] - b, q[0] + a, q[1] + b, 14, t === 5 ? '#9db6f5' : T.main);
	});
	if (!noPlate) drawPlate(c, t, true);
}
function drawPlate(c, t, shadow) {
	const T = TIER[t];
	// 名牌：白胶囊
	const P = PLATE;
	c.save(); if (shadow) { c.shadowColor = rgba(T.deep, 0.55); c.shadowBlur = 22 * K; c.shadowOffsetY = 8 * K; }
	rrPath(c, P.x - P.w / 2, P.y - P.h / 2, P.w, P.h, P.h / 2); c.fillStyle = '#ffffff'; c.fill(); c.restore();
	rrPath(c, P.x - P.w / 2, P.y - P.h / 2, P.w, P.h, P.h / 2); c.fillStyle = grad(c, 0, P.y - P.h / 2, 0, P.y + P.h / 2, [[0, '#ffffff'], [1, T.soft]]); c.fill();
	c.strokeStyle = T.line; c.lineWidth = 6; rrPath(c, P.x - P.w / 2 + 11, P.y - P.h / 2 + 11, P.w - 22, P.h - 22, P.h / 2 - 11); c.stroke();
}

function glowBack(c, t) {                               // 立绘背后托一团亮（金卡自己有落日）
	if (t === 4) return;
	c.fillStyle = radial(c, 500, 600, 470, [[0, rgba(['#ffffff', '#f0fff4', '#dff3ff', '#e6c8ff', '#ffffff', '#cfe6ff'][t], 0.5)], [1, 'rgba(255,255,255,0)']]);
	c.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
}
function drawFace(t, o) {
	const S = sceneLayers(t, false), fr = newLayer(), h = HALO[t];
	glowBack(S.sky, t);
	halo(S.mark, MASCOT.x, MASCOT.y, 432, h.col, h.core, { deep: TIER[t].deep, lv: TIER[t].lv, seg: t === 5 ? 6 : 4, rot: -0.62 });
	floats(S.near, t);
	drawFrame(fr, t);
	const out = newLayer(), L = o.layer || 'all';
	LAYERS.forEach(k => { if (L === 'all' && k === 'near' && o.icon) drawMascot(out, o.icon, t); if (L === 'all' || L === k) put(out, S[k]); });
	if (L === 'all' || L === 'frame') put(out, fr);
	if (L === 'all' && o.name) drawTexts(out, t, o);
	out.globalCompositeOperation = 'destination-in'; rrPath(out, 0, 0, W, H, RO); out.fillStyle = '#000'; out.fill();
	return out;
}
// ---------------- 立体卡用的零件 ----------------
// 分层：sky / cloud / far / mark / near / spill（四周多画 OX / OY）；frame = 相框 + 色带（不带名牌）
// ring0..2 = 三只光环（方图，设计坐标 1200 见方，圆心在中间）；plate = 名牌带字；badge / ming / cnt = 小章；bit = 飘的花瓣
function part(kind, t, o) {
	const T = TIER[t], h = HALO[t];
	if (LAYERS.includes(kind) || kind === 'spill') { const S = sceneLayers(t, true); if (kind === 'sky') glowBack(S.sky, t); return S[kind]; }
	const c = newLayer();
	if (kind === 'frame') { drawFrame(c, t, true); c.globalCompositeOperation = 'destination-in'; rrPath(c, 0, 0, W, H, RO); c.fillStyle = '#000'; c.fill(); }
	if (kind === 'plate') { drawPlate(c, t, false); outText(c, o.name, PLATE.x, PLATE.y + 4, o.name.length > 4 ? 84 : 92, '#1b2340', null, 0); }
	if (kind === 'badge') { disc(c, 500, 750, 76, '#ffffff'); disc(c, 500, 750, 63, T.main); outText(c, T.ch, 500, 754, 80, '#ffffff', T.deep, 14); }
	if (kind === 'ming') { disc(c, 500, 750, 76, '#ffffff'); disc(c, 500, 750, 63, '#ff4d5e'); outText(c, '命', 500, 753, 74, '#ffffff', '#c2243a', 14); }
	if (kind === 'cnt') { rrPath(c, 410, 712, 180, 76, 38); c.fillStyle = '#ffffff'; c.fill(); rrPath(c, 418, 720, 164, 60, 30); c.fillStyle = T.deep; c.fill(); outText(c, '×' + o.cnt, 500, 752, 46, '#ffffff', null, 0); }
	if (kind === 'bit') { const f = [(x, y, r) => leaf(c, x, y, 1.6, r, '#c6d6d0', '#9cb3b2'), (x, y, r) => leaf(c, x, y, 1.6, r, '#b8f28a', '#5fd07e'), (x, y, r) => plane(c, x, y, 0.95, r, '#ffffff', '#c3dbfa'), (x, y, r) => petal(c, x, y, 1.7, r, '#ffe9f7', '#f2a8e2'), (x, y, r) => ginkgo(c, x, y, 1.6, r), (x, y, r) => petal(c, x, y, 1.7, r, '#ffffff', '#cbdcff')][t]; f(500, 750, 0); }
	if (kind.startsWith('ring')) {
		const n = +kind[4], x = 500, y = 750, r = 500, seg = t === 5 ? 6 : 4, G0 = newLayer(), lv = T.lv;
		const arc = (rr, w, a0, a1) => { G0.strokeStyle = h.core; G0.lineWidth = w; G0.lineCap = 'round'; G0.beginPath(); G0.arc(x, y, rr, a0, a1); G0.stroke(); };
		if (n === 0) for (let i = 0; i < seg; i++) { const a = i * 6.28319 / seg; arc(r, 24, a + 0.12, a + 6.28319 / seg - 0.12); disc(G0, x + Math.cos(a) * r, y + Math.sin(a) * r, 17, h.core); }
		if (n === 1 && lv >= 1) { arc(r, 6, 0, 6.2832); for (let i = 0; i < 60; i++) { const a = i * Math.PI / 30, l = i % 5 ? 14 : 30; if (lv >= 2) cap(G0, x + Math.cos(a) * (r - 14), y + Math.sin(a) * (r - 14), x + Math.cos(a) * (r - 14 - l), y + Math.sin(a) * (r - 14 - l), 6, h.core); } }
		if (n === 2 && lv >= 3) for (let i = 0; i < seg * 2; i++) { const a = i * Math.PI / seg; arc(r, i % 2 ? 8 : 13, a + 0.1, a + Math.PI / seg - 0.18); disc(G0, x + Math.cos(a) * r, y + Math.sin(a) * r, i % 2 ? 9 : 14, h.core); }
		const G = newLayer(); put(G, G0); G.globalCompositeOperation = 'source-in'; vfill(G, h.col);
		put(c, G, 0.7, 'source-over', 20); put(c, G, 0.85, 'source-over', 7); put(c, G0);
	}
	return c;
}
function drawMascot(c, img, t) {
	const m = MASCOT, T = TIER[t], S = newLayer();
	S.drawImage(img, m.x - m.s / 2, m.y - m.s / 2, m.s, m.s);
	S.globalCompositeOperation = 'source-in'; S.fillStyle = mix(T.deep, '#101a3a', 0.35); S.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	c.save(); c.setTransform(1, 0, 0, 1, 14 * K, 26 * K); c.globalAlpha = 0.42; c.filter = `blur(${20 * K}px)`; c.drawImage(S.canvas, 0, 0); c.restore();
	c.imageSmoothingQuality = 'high';
	c.drawImage(img, m.x - m.s / 2, m.y - m.s / 2, m.s, m.s);
}
function outText(c, s, x, y, fs, fill, line, lw) {
	c.font = `${fs}px RoundUI`; c.textAlign = 'center'; c.textBaseline = 'middle'; c.lineJoin = 'round';
	if (lw) { c.strokeStyle = line; c.lineWidth = lw; c.strokeText(s, x, y); }
	c.fillStyle = fill; c.fillText(s, x, y);
}
// 样张上的字和章（游戏里是代码写的，这里照位置摆给人看）
function drawTexts(c, t, o) {
	const T = TIER[t];
	disc(c, 128, 128, 74, '#ffffff'); disc(c, 128, 128, 62, T.main);
	outText(c, T.ch, 128, 132, 78, '#ffffff', T.deep, 14);
	outText(c, o.name, PLATE.x, PLATE.y + 4, o.name.length > 4 ? 82 : 90, '#1b2340', null, 0);
	if (o.ming) { disc(c, 872, 128, 66, '#ffffff'); disc(c, 872, 128, 55, '#ff4d5e'); outText(c, '命', 872, 131, 64, '#ffffff', '#c2243a', 12); }
	if (o.cnt) { rrPath(c, 752, 1066, 176, 74, 37); c.fillStyle = '#ffffff'; c.fill(); rrPath(c, 759, 1073, 162, 60, 30); c.fillStyle = T.deep; c.fill(); outText(c, '×' + o.cnt, 840, 1105, 46, '#ffffff', null, 0); }
	for (let i = 0; i < 4; i++) cap(c, 500 + (i - 1.5) * 92 - 17, 1409, 500 + (i - 1.5) * 92 + 17, 1409, 20, i < (o.aw || 0) ? '#ffffff' : rgba('#ffffff', 0.32));
}

// ---------------- 卡背 ----------------
// 四块颜色：field 底 / dark 深 / line 线 / cream 白；mask 模式各填 R / G / B / 黑 = 游戏里按品阶换色用的分色图
const BACK = [
	{ field: '#8494b2', field2: '#6d7d9c', dark: '#57668a', line: '#cdd8ea', cream: '#ffffff' },
	{ field: '#1fbf92', field2: '#12a07e', dark: '#0b7f6a', line: '#a5f2d2', cream: '#ffffff' },
	{ field: '#3b7bff', field2: '#2a5ff0', dark: '#1c47cf', line: '#a8d2ff', cream: '#ffffff' },
	{ field: '#9160f5', field2: '#7844e6', dark: '#5629c0', line: '#dcc2ff', cream: '#ffffff' },
	{ field: '#ffb32e', field2: '#ff9420', dark: '#e0641a', line: '#ffeaa6', cream: '#ffffff' },
	{ field: '#c9d6f4', field2: '#aabce8', dark: '#6f86cc', line: '#f5e3b4', cream: '#ffffff' },
];
const BACK_MASK = { field: '#ff0000', field2: '#ff0000', dark: '#00ff00', line: '#0000ff', cream: '#000000' };
function shieldPath(c, x, y, k) {
	c.beginPath(); c.moveTo(x - 92 * k, y - 84 * k); c.quadraticCurveTo(x, y - 118 * k, x + 92 * k, y - 84 * k);
	c.bezierCurveTo(x + 104 * k, y + 30 * k, x + 62 * k, y + 92 * k, x, y + 124 * k); c.bezierCurveTo(x - 62 * k, y + 92 * k, x - 104 * k, y + 30 * k, x - 92 * k, y - 84 * k); c.closePath();
}
// 把一层画上去，外面先描一圈 col（同色的东西叠在一起也分得开）
function outlined(c, L, col, r) {
	const E = newLayer(); put(E, L); E.globalCompositeOperation = 'source-in'; E.fillStyle = col; E.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	for (let i = 0; i < 28; i++) { c.save(); c.setTransform(1, 0, 0, 1, Math.cos(i / 28 * 6.2832) * r * K, Math.sin(i / 28 * 6.2832) * r * K); c.drawImage(E.canvas, 0, 0); c.restore(); }
	put(c, L);
}
function bolt(c, x, y, s, col) {                       // 圆角闪电
	c.save(); c.translate(x, y); c.scale(s, s);
	c.beginPath(); [[14, -62], [-34, 10], [-4, 10], [-16, 62], [36, -14], [4, -14]].forEach((p, i) => i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1])); c.closePath();
	c.lineJoin = 'round'; c.lineWidth = 14; c.strokeStyle = col; c.stroke(); c.fillStyle = col; c.fill(); c.restore();
}
function wingShape(c, x, y, s, dir, a, b) {             // 徽章两侧的翅膀：两层圆头羽，往外上方扬
	c.save(); c.translate(x, y); c.scale(s * dir, s);
	const feather = (x0, y0, x1, y1, w, col) => { c.strokeStyle = col; c.lineWidth = w; c.lineCap = 'round'; c.beginPath(); c.moveTo(x0, y0); c.quadraticCurveTo(lerp(x0, x1, 0.62), y0 + 14, x1, y1); c.stroke(); };
	[[0, 6, 300, -96, 34], [0, 30, 262, -34, 34], [0, 52, 214, 18, 32], [0, 70, 160, 58, 28]].forEach(q => feather(...q, a));
	[[0, -6, 168, -62, 26], [0, 18, 138, -18, 24], [0, 40, 104, 20, 22]].forEach(q => feather(...q, b));
	c.restore();
}
function drawBack(p, mono) {
	const c = newLayer();
	c.fillStyle = grad(c, 0, 0, 0, H, [[0, p.field], [1, p.field2]]); c.fillRect(-OX, -OY, W + OX * 2, H + OY * 2);
	// 底纹：斜胶囊 + 圆头小十字
	for (let j = 0; j < 17; j++) for (let i = -1; i < 11; i++) {
		const x = i * 108 + (j % 2) * 54, y = 50 + j * 92;
		if ((i + j * 2) % 3 === 0) plus(c, x + 16, y, 15, rgba(p.dark, 0.42)); else cap(c, x, y + 22, x + 32, y - 22, 15, rgba(p.dark, 0.42));
	}
	const cx = 500, cy = 690;
	// 内框
	c.strokeStyle = p.line; c.lineWidth = 9; rrPath(c, 78, 78, W - 156, H - 156, 46); c.stroke();
	c.strokeStyle = rgba(p.line, 0.6); c.lineWidth = 4; rrPath(c, 98, 98, W - 196, H - 196, 30); c.stroke();
	// 四角：四分之一光环
	[[78, 78, 0], [W - 78, 78, 1], [W - 78, H - 78, 2], [78, H - 78, 3]].forEach(q => {
		c.save(); rrPath(c, 73.5, 73.5, W - 147, H - 147, 50); c.clip();
		disc(c, q[0], q[1], 150, p.dark);
		const a0 = q[2] * Math.PI / 2;
		c.strokeStyle = p.line; c.lineWidth = 9; c.beginPath(); c.arc(q[0], q[1], 150, 0, 7); c.stroke();
		c.strokeStyle = p.cream; c.lineWidth = 14; c.beginPath(); c.arc(q[0], q[1], 112, a0 + 0.2, a0 + 0.62); c.stroke(); c.beginPath(); c.arc(q[0], q[1], 112, a0 + 0.95, a0 + 1.37); c.stroke();
		disc(c, q[0] + Math.cos(a0 + 0.785) * 66, q[1] + Math.sin(a0 + 0.785) * 66, 15, p.line);
		c.restore();
		c.strokeStyle = p.line; c.lineWidth = 9; rrPath(c, 78, 78, W - 156, H - 156, 46); c.stroke();
	});
	// 大光环
	const ring = (r, w, col) => { c.strokeStyle = col; c.lineWidth = w; c.beginPath(); c.arc(cx, cy, r, 0, 7); c.stroke(); };
	disc(c, cx, cy, 376, p.field); disc(c, cx, cy, 350, p.dark);
	ring(362, 26, p.cream); ring(328, 6, p.line);
	for (let i = 0; i < 60; i++) { const a = i * Math.PI / 30, l = i % 5 ? 12 : 26; cap(c, cx + Math.cos(a) * 306, cy + Math.sin(a) * 306, cx + Math.cos(a) * (306 - l), cy + Math.sin(a) * (306 - l), 6, i % 5 ? rgba(p.line, 0.7) : p.line); }
	[2, 3].forEach(i => { const a = i * Math.PI / 2 + Math.PI / 4; disc(c, cx + Math.cos(a) * 362, cy + Math.sin(a) * 362, 30, p.cream); disc(c, cx + Math.cos(a) * 362, cy + Math.sin(a) * 362, 16, p.field); });
	// 环里：星点 + 教学楼 + 云；钟楼的尖顶探出环外，压在环上面
	[[318, 566, 9], [372, 500, 6], [286, 660, 6], [690, 520, 8], [668, 442, 5], [722, 640, 7]].forEach(q => disc(c, q[0], q[1], q[2], p.line));
	const bp = { wall: p.cream, wallLo: p.cream, side: p.line, trim: p.cream, roof: p.line, roofHi: p.line, side2: p.field, win: p.dark, winHi: p.dark, gold: p.line, face: p.cream };
	const inRing = f => { c.save(); c.beginPath(); c.arc(cx, cy, 349, 0, 7); c.clip(); f(); c.restore(); };
	const B = newLayer(); wing(B, 232, 920, 230, 124, bp); B.save(); B.translate(1000, 0); B.scale(-1, 1); wing(B, 232, 920, 230, 124, bp); B.restore();
	inRing(() => outlined(c, B, p.dark, 9));
	const Tw = newLayer(); tower(Tw, 500, 940, 0.75, bp, {});
	outlined(c, Tw, p.dark, 10);
	const cl = { hi: p.line, mid: mix(p.line, p.field, 0.45), sh: mix(p.line, p.field, 0.85) };
	const C = newLayer();
	[[232, 1000, 190, 130, 7], [768, 1000, 190, 130, 13], [330, 1010, 180, 110, 3], [670, 1010, 180, 110, 9], [430, 1020, 170, 90, 5], [570, 1020, 170, 90, 15]].forEach(q => cumulus(C, ...q, cl, { hard: true, n: 16 }));
	C.fillStyle = mix(p.line, p.field, 0.6); C.fillRect(100, 985, 800, 200);
	inRing(() => outlined(c, C, p.dark, 6));
	c.save(); c.beginPath(); c.rect(0, cy - 60, W, H); c.clip(); ring(362, 26, p.cream); ring(347, 5, p.dark); c.restore();
	// 徽章：盾 + 闪电，压在环的下沿，两边翅膀
	const sy = 1050, S = newLayer();
	wingShape(S, 560, sy, 1, 1, p.cream, p.line); wingShape(S, 440, sy, 1, -1, p.cream, p.line);
	outlined(c, S, p.dark, 10);
	[[1.2, p.dark], [1.06, p.cream], [0.84, p.field]].forEach(q => { shieldPath(c, cx, sy, q[0]); c.fillStyle = q[1]; c.fill(); c.lineJoin = 'round'; c.lineWidth = 14; c.strokeStyle = q[1]; c.stroke(); });
	bolt(c, cx, sy + 2, 1.05, p.cream);
	// 底下的校名胶囊
	rrPath(c, 268, 1242, 464, 66, 33); c.fillStyle = p.dark; c.fill(); c.strokeStyle = p.line; c.lineWidth = 6; c.stroke();
	outText(c, 'SUPER  ACADEMY', 500, 1277, 40, p.cream, null, 0);
	// 白相框
	c.beginPath(); c.roundRect(-10, -10, W + 20, H + 20, 0); c.roundRect(FR, FR, W - FR * 2, H - FR * 2, RI); c.fillStyle = p.cream; c.fill('evenodd');
	c.strokeStyle = p.dark; c.lineWidth = 5; rrPath(c, FR, FR, W - FR * 2, H - FR * 2, RI); c.stroke();
	c.globalCompositeOperation = 'destination-in'; rrPath(c, 0, 0, W, H, RO); c.fillStyle = '#000'; c.fill();
	return c;
}

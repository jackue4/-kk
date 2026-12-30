const GODOT_CONFIG = $GODOT_CONFIG;
const GODOT_THREADS_ENABLED = $GODOT_THREADS_ENABLED;
(function () {
'use strict';
const byID = id => document.getElementById(id);
const boot = byID('boot'), card = byID('bootcard'), notice = byID('bootnotice'), skip = byID('bootskip'), bar = byID('bootbar'), note = byID('bootnote');
const fill = bar.querySelector('.fill'), tipEl = bar.querySelector('.tip'), numEl = bar.querySelector('.number'), game = byID('canvas');
const calm = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
const touch = !!(window.matchMedia && matchMedia('(pointer: coarse)').matches);
const T = %TIMES%, PLATE = %PLATE%, CODE = %GLSL%, LOGO = %LOGO%;
%PAINTER%
// 进度条的分法照实测的用时：下载、引擎启动（页面整个停住）、游戏自己的开机预热
const DOWN = .45, START = .72;
let tell = () => {}, worker = null, threaded = false, look = '', serial = 0;      // look：'' 还没画出来 / 'gl' / 'poster'
let zero = 0, until = 0, air = false, started = false, finished = false, failed = false, released = false, shown = 0, watchdog = 0;
let blocked = false, pinned = false;      // blocked：引擎正占着页面；pinned：停在出品卡上，不知道停到什么时候
let furnished = false, built = 0;      // 涩谷那半的程序和贴图好了没有、编了多久（毫秒，走查用）
let cues = [], timers = [], plain = false, barOn = false, showing;
const drawn = new Promise(r => { showing = r; });      // 开场放起来了（或者确定放不了）
let landed;
const home = new Promise(r => { landed = r; });        // 镜头拉远完，进度条已经亮出来
const art = {};

// 整页重载、半分钟内回来的，直接从循环段接上，不再看一遍开场。写这个键的有三处：联机断线重连（服务端/xiuxian-server/src/client/network.ts）、
// 丢了显卡自动重进（scripts/mem_tier.gd）、这一页自己的「重新加载」
const AGAIN = 'xiuxian:room-intro:' + location.pathname;
let fast = false;
try {
	const left = Number(sessionStorage.getItem(AGAIN)) - Date.now();
	sessionStorage.removeItem(AGAIN);
	fast = left > 0 && left <= 30000;
} catch (_) {}
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const wait = ms => new Promise(r => setTimeout(r, ms));

function pixels() {      // 开场是大字和硬边，给足像素；循环段要陪着引擎启动，省一点
	const w = Math.max(1, boot.clientWidth), h = Math.max(1, boot.clientHeight), d = window.devicePixelRatio || 1;
	const k = Math.min(d, 2, 2560 / Math.max(w, h)), k2 = Math.min(k, touch ? 1.5 : 2, 1920 / Math.max(w, h));
	return {w: Math.round(w * k), h: Math.round(h * k), w2: Math.round(w * k2), h2: Math.round(h * k2)};
}

// ---- 一只时钟：在 painter 手里，它把起点告诉这边，文字按同一个起点提前排好。
// 引擎启动会占住页面十几秒，这期间脚本和定时器都不走，只有事先交给合成线程的透明度动画照样准点
const wall = c => c <= T.CARD ? zero + c * 1000 : Math.max(until, zero + T.CARD * 1000) + (c - T.CARD) * 1000;
const clock = () => { const c = (Date.now() - zero) / 1000, o = until ? (until - zero) / 1000 : 0; return !zero ? 0 : c <= T.CARD ? c : c < o ? T.CARD : until > zero + T.CARD * 1000 ? T.CARD + (Date.now() - until) / 1000 : c; };
function cue(el, frames, at, ms, hold) {
	const delay = at - Date.now();
	if (!el.animate) { timers.push(setTimeout(() => { el.style.opacity = frames[frames.length - 1].opacity; }, Math.max(0, delay))); return; }
	cues.push(el.animate(frames, {duration: ms, delay, fill: hold ? 'both' : 'forwards', easing: 'linear'}));
}
const line = (...v) => v.map(([offset, opacity]) => ({offset, opacity}));
function plan() {
	if (!barOn && parseFloat(getComputedStyle(bar).opacity) > .5) barOn = true;
	cues.forEach(a => a.cancel());
	timers.forEach(clearTimeout);
	cues = []; timers = [];
	if (look !== 'gl' || air) return;
	const soft = calm ? 400 : 0, stay = pinned || !furnished;
	notice.style.opacity = plain ? 1 : 0;
	if (!plain) cue(notice, soft ? line([0, 0], [1, 1]) : line([0, 0], [.3, .85], [.55, .25], [1, 1]), wall(T.NOTICE_AT), soft || 240, true);
	if (!stay) cue(notice, soft ? line([0, 1], [1, 0]) : line([0, 1], [.35, .35], [.6, .8], [1, 0]), wall(T.NOTICE_AT + T.NOTICE_LEN) - (soft || 210), soft || 210);
	// 进度条平时等镜头拉远了再出来。画面要停下来等的话早点亮：停在出品卡上就跟着忠告，手机停在字标上就跟着字标
	bar.style.opacity = barOn ? 1 : 0;
	if (!barOn) cue(bar, line([0, 0], [1, 1]), wall(stay ? T.CARD : blocked && touch ? T.HOLD : T.BAR), 400, true);
	const at = c => Math.max(0, wall(c) - Date.now());
	// 点了没用的时候不亮「跳过」：涩谷还没备好，或者引擎正占着
	if (!furnished || blocked) { skip.hidden = true; return; }
	timers.push(setTimeout(() => { skip.hidden = clock() >= T.HOLD || blocked; }, at(T.SKIP_FROM)));
	timers.push(setTimeout(() => { skip.hidden = true; }, at(T.HOLD)));
}
function heard(m) {
	if (released) return;
	if (m.ev === 'ready') {
		if (look) return;
		look = 'gl';
		plain = !fast && parseFloat(getComputedStyle(notice).opacity) > .5;      // 网慢时忠告早就在屏上了，别灭了再亮
		if (plain) notice.style.opacity = 1;
		card.remove();
		boot.classList.add('on');
		tell({do: 'day', v: shown});
		tell({do: 'go'});
	} else if (m.ev === 'zero') {
		zero = m.zero;
		if (until && until - zero < T.CARD * 1000 + 1) until = 0;
		plan();
		showing();
	} else if (m.ev === 'skipped') { until = 0; notice.hidden = skip.hidden = true; plan(); }
	else if (m.ev === 'room') { furnished = true; built = m.ms; if (look === 'gl') plan(); }
	else if (m.ev === 'until') { until = m.until; plan(); }
	else if (m.ev === 'air') onAir();
	else if (m.ev === 'dive') plunge(m);
	else if (m.ev === 'left') release();
	else if (m.ev === 'fail') {
		console.warn('[boot] ' + m.why);
		const again = !!worker && !look;      // 这个浏览器的 Worker 里开不了画布：换一张画布在页面线程画。中途丢了显卡就用静图，别从头重放
		if (worker) { worker.terminate(); worker = null; threaded = false; }
		if (again) paint(false); else poster(m.clock);
	}
}
function paint(tryThread) {
	let canvas = byID('bootfx');
	if (!tryThread && canvas.dataset.used) { const c = canvas.cloneNode(false); canvas.replaceWith(c); canvas = c; }
	const mine = ++serial, dims = pixels(), hear = m => { if (mine === serial) heard(m); };
	const msg = {do: 'init', canvas, mark: art.mark, names: ['mark', 'morning', 'noon', 'evening', 'guide', 'hero', 'cards'], code: CODE, ...dims, calm, slow: touch, from: fast ? T.HOME : 0};
	if (tryThread && window.Worker && canvas.transferControlToOffscreen) {
		try {
			const url = URL.createObjectURL(new Blob([bootWide + ';' + bootCam + ';const paint=(' + bootPainter + ')(m=>postMessage(m));onmessage=e=>paint(e.data);'], {type: 'text/javascript'}));
			worker = new Worker(url);
			worker.onmessage = e => hear(e.data);
			worker.onerror = e => { e.preventDefault(); hear({ev: 'fail', why: 'worker ' + e.message}); };
			setTimeout(() => URL.revokeObjectURL(url), 5000);
			canvas.dataset.used = 1;
			msg.canvas = canvas.transferControlToOffscreen();
			tell = m => worker && worker.postMessage(m);
			worker.postMessage(msg, [msg.canvas]);
			threaded = true;
			furnish();
			return;
		} catch (e) { if (worker) worker.terminate(); worker = null; threaded = false; return paint(false); }
	}
	tell = bootPainter(hear);
	tell(msg);
	furnish();
}
function furnish() {
	if (!art.noon) return;
	const {w2, h2} = pixels(), {mark, ...rest} = art;
	tell({do: 'art', art: rest, wide: 1920 * Math.min(1, Math.max(w2 / 1500, h2 / 750))});
}
// 页面读到一份贴图就叫一次：1 = 图集，够放开场；2 = 涩谷
window.__bootArt = function (n) {
	const data = byID('boot-art' + n);
	try { Object.assign(art, JSON.parse(data.textContent)); } catch (_) {}
	if (data) data.remove();
	if (n === 2) delete window.__bootArt;
	if (released || failed || look === 'poster') return;
	if (n === 2) { if (art.mark) furnish(); else poster(); return; }
	if (!art.mark) return;
	paint(true);
	// 绘制线程一直不吭声：先放引擎走，再等一会换静图
	setTimeout(() => setTimeout(showing, 200), 5000);
	setTimeout(() => setTimeout(() => { if (!look && !released) { if (worker) worker.terminate(); worker = null; threaded = false; poster(); } }, 200), 10000);
};
// 显卡画不了：字卡 4.4 秒，再换成涩谷静图，流程照走。中途才坏的直接接到对应的那一步
function poster(clock0) {
	if (released || look === 'poster') return;
	serial++;
	const from = clock0 || (fast ? T.HOME : 0);
	look = 'poster';
	tell = () => {};
	zero = 0; plan();
	skip.hidden = true;
	const old = byID('bootfx');
	if (old) old.remove();
	notice.style.opacity = bar.style.opacity = '';
	boot.classList.add('on', 'poster');
	showing();
	setTimeout(room, air || from > T.CARD ? 0 : 4400);
}
function room() {
	if (released || byID('bootroom')) return;
	card.remove();
	boot.classList.remove('poster');
	boot.classList.add('room');
	bar.style.opacity = 1;
	const box = document.createElement('div');
	box.id = 'bootroom';
	if (art.morning) {
		const img = new Image();
		img.alt = ''; img.src = 'data:image/webp;base64,' + art.morning;
		const tube = document.createElement('div');
		tube.className = 'tube';
		tube.innerHTML = LOGO;
		box.append(img, tube);
	}
	boot.prepend(box);
	onAir();
}
function onAir() {
	if (air) return;
	air = true;
	plan();
	bar.style.opacity = 1;
	notice.hidden = skip.hidden = true;
	landed();
	if (finished) leave();
}
function setBar(p, tip) {
	if (failed || released || !Number.isFinite(p)) return;
	if (tip) tipEl.textContent = tip;
	if (p < shown) return;
	shown = Math.min(p, 1);
	const pct = Math.floor(shown * 100 + .0001);
	numEl.textContent = pct + '%';
	fill.style.transform = 'translateX(' + (shown * 100 - 100) + '%)';
	bar.setAttribute('aria-valuenow', pct);
	tell({do: 'day', v: shown});
}
// 引擎启动那一下页面停住，数字动不了：收起数字，条子交给合成线程自己慢慢往前走
function busy(on) {
	bar.classList.toggle('busy', on);
	fill.style.transition = on ? 'transform 16s cubic-bezier(.12,.62,.3,1)' : '';
	if (on) fill.style.transform = 'translateX(' + (START * 100 - 102) + '%)';
}
function skipNow() { if (look === 'gl' && !air && !blocked && !skip.hidden) { skip.hidden = true; tell({do: 'skip'}); } }
function keydown(e) {
	if (failed || finished && air || e.target.closest && e.target.closest('#bootnote')) return;
	e.stopPropagation();      // 盖着的时候按键不传给底下的游戏。松开的照传，开始离场就放行：提前按住方向键的人一进去就能走
	if (!air && ['Escape', ' ', 'Enter'].includes(e.key)) { e.preventDefault(); skipNow(); }
}
function resize() { if (!released) tell({do: 'size', ...pixels()}); }
function release() {
	if (released) return;
	released = true;
	serial++;
	clearTimeout(watchdog);
	timers.forEach(clearTimeout);
	window.removeEventListener('resize', resize);
	window.removeEventListener('keydown', keydown, true);
	window.removeEventListener('error', crashed);
	window.removeEventListener('unhandledrejection', crashed);
	if (worker) { const w = worker; setTimeout(() => w.terminate(), 300); } else tell({do: 'free'});
	worker = null; tell = () => {};
	if (dive) dive.cancel();
	boot.remove();
	game.focus({preventScroll: true});      // 点过这一页的话键盘焦点在外面，不还给画布按键没反应
	delete window.__boot;
}
let dive = null;
// 把游戏画布钉在大屏上：和着色器里大屏同一个单应矩阵，写成 CSS 的 matrix3d（原点在画布中心，单位像素）
function bootPin(asp, h, view) {
	const m = bootCam(PLATE, asp, view, 0, 0).inner, v = [m[0], m[3], 0, m[6] / h, m[1], m[4], 0, m[7] / h, 0, 0, 1, 0, m[2] * h, m[5] * h, 0, m[8]];
	return 'matrix3d(' + v.map(x => (x / m[8]).toFixed(9)).join(',') + ')';
}
// 画面开始往大屏里扎：游戏画布照同一条镜头路线钉在屏幕上，交给合成线程走
function plunge(m) {
	if (calm || !game.animate) return;
	const w = boot.clientWidth, h = boot.clientHeight, n = 60;
	dive = game.animate(Array.from({length: n + 1}, (_, i) => ({transform: bootPin(w / h, h, bootWide(T, w / h, T.HOME + 1, m.day, i / n, 0))})),
		{duration: T.LEAVE * 1000, delay: m.at - Date.now(), fill: 'both', easing: 'linear'});
}
function leave() {
	boot.classList.add('leaving');
	bar.style.transition = 'opacity .25s'; bar.style.opacity = 0;
	clearTimeout(watchdog);
	if (look !== 'gl') { boot.style.transition = 'opacity .4s'; boot.style.opacity = 0; setTimeout(release, 420); return; }
	tell({do: 'leave'});
	watchdog = setTimeout(release, 5000);      // 页面切到后台时画面线程会停，别让它一直盖着
}
function finish() {
	if (finished || failed) return;
	setBar(1, '信号良好');
	note.hidden = true;
	finished = true;
	if (air) leave();
	else watchdog = setTimeout(release, 16000);
}
let beats = 0, heardGame = false;      // 游戏多久没报进度了。只数页面真在走的秒数，被占住的时候不算
window.__boot = {
	set: function (p, tip) { beats = 0; heardGame = true; if (!failed) note.hidden = true; if (!finished) setBar(START + (1 - START) * clamp(p, 0, 1), tip); },
	done: finish
};
function offer(text, grab) {
	note.querySelector('p').textContent = text;
	note.hidden = false;
	if (grab) note.querySelector('button').focus({preventScroll: true});      // 还在载的时候别抢焦点，不然按一下空格就重载了
}
note.querySelector('button').addEventListener('click', () => {
	try { sessionStorage.setItem(AGAIN, String(Date.now() + 30000)); } catch (_) {}
	location.reload();
});
const FAULT = {net: '网络连接失败，请检查网络后重试', old: '浏览器版本过低，请更新后再试', memory: '设备内存不足，请关闭其他页面后重试', other: '启动失败，请重新加载'};
function fail(err, kind) {
	if (failed || finished) return;
	console.error(err);
	const why = String(err && err.message || err);
	if (!kind) kind = /memory|alloc/i.test(why) ? 'memory' : !started && /fetch|network|load|download|status|404|50\d/i.test(why) ? 'net' : 'other';
	busy(false);
	failed = true;
	plan();
	cues.forEach(a => a.cancel()); timers.forEach(clearTimeout);
	notice.hidden = skip.hidden = bar.hidden = true;
	boot.classList.add('on');
	tell({do: 'lost'});
	offer(FAULT[kind], true);
}
// 引擎起来以后才垮掉的（内存不够、脚本中止）。别的零散报错游戏还能跑，不管
function crashed(e) {
	const err = e.reason || e.error || e.message;
	if (started && (err instanceof WebAssembly.RuntimeError || /out of memory|abort\(|memory access out of bounds/i.test(String(err && err.message || err)))) fail(err);
}
window.addEventListener('resize', resize);
window.addEventListener('keydown', keydown, true);
window.addEventListener('error', crashed);
window.addEventListener('unhandledrejection', crashed);
boot.addEventListener('pointerdown', e => { if (!note.contains(e.target)) skipNow(); });
%HOOK%
if (typeof Engine === 'undefined') { fail('engine script missing', 'net'); return; }

const engine = new Engine(GODOT_CONFIG);
// 自定义壳把实例放在闭包内，下载桥无法直接调用 copyToFS。复用宿主命名空间，保留已注入的配置和监听。
(globalThis.XiuxianWeb ??= {}).engine = engine;
const missing = Engine.getMissingFeatures({ threads: GODOT_THREADS_ENABLED });
if (missing.length !== 0) {
	if (GODOT_CONFIG['serviceWorker'] && GODOT_CONFIG['ensureCrossOriginIsolationHeaders'] && 'serviceWorker' in navigator) {
		let reg;
		try { reg = navigator.serviceWorker.getRegistration(); } catch (err) { reg = Promise.reject(new Error('Service worker registration failed.')); }
		Promise.race([
			reg.then(function (r) { return r != null ? Promise.reject(new Error('Service worker already exists.')) : r; }).then(function () { return engine.installServiceWorker(); }),
			new Promise(function (resolve) { setTimeout(resolve, 2000); }),
		]).then(function () { window.location.reload(); }).catch(function (err) { console.error('Error while registering service worker:', err); });
	} else {
		fail('missing features: ' + missing.join(', '), 'old');
	}
	return;
}

// 照 engine.startGame 拆开：init（下载 + 编译 wasm）和 preloadFile（下载 pck）现在就开始，
// start 要占住页面十几秒、在手机上还会让显卡停几秒，挑画面静止的时候进（见 settle）。
engine.config.update({
	onProgress: function (cur, total) {
		if (shown < DOWN && total > 0) setBar(DOWN * cur / total, '正在下载资源');
	},
	onExit: function (code) { fail('engine exit ' + code); },
});
// 游戏画布第一次分配早于 main._apply_mobile_tier，不能先按原屏 3 倍申请再缩小。
// 先用已有上限和明确的开机参数。不提前建 WebGL 上下文猜 GPU，自动档仍由 MemTier 决定。
function limitStartupDpr() {
	if (engine.config.canvasResizePolicy !== 2 || window.__dprCap) return;
	const all = engine.config.args;
	const args = all.includes('--') ? all.slice(all.indexOf('--') + 1) : [];
	const baseline = new Set(args.filter(a => a.startsWith('--perf-baseline='))
		.flatMap(a => a.slice('--perf-baseline='.length).split(',').map(id => id.trim().toLowerCase())));
	const old = n => baseline.has('all') || baseline.has('pf-' + n) || args.includes('--pf' + n + '-baseline');
	let cap = 2;
	if (!old(84)) {
		const low = (new URLSearchParams(location.search).get('lowmem') || '').toLowerCase();
		if (!old(86)) {
			if (['1', 'on', 'true', 'yes'].includes(low)) cap = 1.5;
			else if (!['0', 'off', 'false', 'no'].includes(low) && !args.includes('--no-low-mem')) {
				if (args.includes('--low-mem')) cap = 1.5;
				else if (!args.includes('--pf86-no-lost')) {
					try { if (localStorage.getItem('xx.lowmem.lost')) cap = 1.5; } catch (_) {}
				}
			}
		}
		for (const a of args) {
			if (a.startsWith('--dpr-cap=')) {
				const value = Number(a.slice('--dpr-cap='.length));
				if (Number.isFinite(value)) cap = Math.max(0.5, Math.min(4, value));
			}
		}
	}
	// 主脚本稍后会包住此 getter 并写 __dprCap，此时须透传实时原值，避免二次封顶影响换屏与旋转。
	try {
		const d = Object.getOwnPropertyDescriptor(window, 'devicePixelRatio')
			|| Object.getOwnPropertyDescriptor(Window.prototype, 'devicePixelRatio');
		if (!d || !d.get) return;
		Object.defineProperty(window, 'devicePixelRatio', {
			configurable: true, enumerable: d.enumerable,
			get() {
				const raw = d.get.call(window) || 1;
				return window.__dprCap ? raw : Math.min(raw, cap);
			}
		});
	} catch (_) {
		// 部分嵌入宿主不允许改属性，保留宿主提供的尺寸，不能为优化阻断启动。
	}
}
limitStartupDpr();

const exe = engine.config.executable;
const pack = engine.config.mainPack || (exe + '.pck');
engine.config.args = ['--main-pack', pack].concat(engine.config.args);


// 等到一个停得住的画面再启动引擎：
//   开场还没走到出品卡结束 → 停在 miniwan 那张卡上，画面照动，时钟按整拍往后推；
//   开场放到一半 → 电脑上直接启动；手机等到校徽快拼好再启动，显卡停的那两回都落在拼好的字标上（painter 停在那里等）；
//   已经在循环段 → 大屏切回校徽停一会。
// 只能在页面线程画的浏览器，启动时画面整个停住：停在出品卡或者拼好的字标上。
async function settle() {
	await drawn;
	if (look !== 'gl' || failed) return;
	const stall = 5000;      // 引擎启动后三四秒会占住显卡一下（电脑一秒多，手机两三秒），要让它落在停住的画面上
	if (!threaded && !air) {
		if (clock() < T.CARD - .15) {
			if (clock() < T.SKIP_FROM) await wait((T.SKIP_FROM - clock()) * 1000);
			pinned = true;
		} else if (clock() < T.HOLD) await wait((T.HOLD - .1 - clock()) * 1000);
		if (look === 'gl' && !air) blocked = true;
		plan();
		return;
	}
	if (!air) {
		if (clock() < 2.1) await wait((2.1 - clock()) * 1000);
		if (clock() < T.CARD - .15 && !until) {
			const from = zero + T.CARD * 1000, more = Date.now() + stall - from;
			until = more > 0 ? from + Math.ceil(more / 1700) * 1700 : 0;
			blocked = true;
			tell({do: 'hold', until});
			plan();
			return;
		}
		if (touch && clock() < 5.3) await wait((5.3 - clock()) * 1000);
		if (!touch || clock() < T.HOLD - .1) { blocked = true; tell({do: 'hold', until: 0}); plan(); return; }
	}
	await home;
	if (look !== 'gl') return;
	tell({do: 'rest', ms: stall});
	await wait(460);
}
Promise.all([engine.init(exe), engine.preloadFile(pack, pack)]).then(settle).then(function () {
	if (failed) return Promise.reject(new Error('stopped'));
	started = blocked = true;
	setBar(DOWN + .01, '正在启动');
	busy(true);
	// 先让这一帧画出来（启动会占住页面好一会）
	return new Promise(function (r) { requestAnimationFrame(function () { setTimeout(r, 40); }); });
}).then(function () {
	return engine.start();
}).then(function () {
	busy(false);
	blocked = pinned = false;
	tell({do: 'awake'});
	plan();
	setBar(START, '正在进入学院');
	const id = setInterval(function () {
		if (finished || failed || released) { clearInterval(id); return; }
		beats++;
		if (!heardGame && beats >= 120) finish();      // 不会报进度的旧包：别永远盖着
		else if (heardGame && beats === 45) offer('载入时间比平常久，可以继续等，或重新加载');
	}, 1000);
}).catch(fail);
}());

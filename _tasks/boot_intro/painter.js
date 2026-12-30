// 画面和唯一的时钟。整段文字既能在 Worker 里跑，也能在页面里跑，所以不碰 DOM。时刻都用 Date.now() 那种毫秒，两边直接能比。
// 收：init 画布和图集 / art 其余贴图 / go 开始 / size / day 进度（镜头跟着往大屏靠） / skip / hold 停在出品卡上到某时刻 / rest 停在台标上一会 /
//     awake 引擎起来了 / lost 没信号 / leave 离场 / free。
// 发：ready / room 涩谷备齐了 / zero 时钟起点变了 / until 出品卡改到什么时候放完 / skipped / air 镜头拉远完 / dive 开始离场，镜头停在哪 / left 离场完 / fail。
function bootPainter(say) {
	'use strict';
	const T = %TIMES%, PLATE = %PLATE%;
	const skew = Date.now() - performance.now();
	let gl, canvas, code = '', textures = [], names = [], buffer, intro = null, main = null, on = null,      // 两个程序：整屏开场、涩谷
		 raf = 0, last = 0, due = 0, running = false, slow = false;
	let zero = 0, until = 0, clock = 0, idle = 0, furnished = false, blind = false;      // furnished：涩谷的贴图和程序都好了；blind：引擎占着页面
	let dead = false, shift = 0, show = 0, cut = 0, park = null, lost = 0;
	let day = 0, goal = 0, leaveAt = 0, left = 0, air = false, calm = 0;
	let steady = 0, ripe = 0;      // steady：连着几帧是顺的；ripe：停在字标上等引擎，第几拍放行
	let dims = {w: 1, h: 1, w2: 1, h2: 1}, keep = 1, late = 0, seen = 0, good = 0;
	const next = self.requestAnimationFrame ? f => self.requestAnimationFrame(f) : f => setTimeout(() => f(performance.now()), 16);
	const stop = self.cancelAnimationFrame ? id => self.cancelAnimationFrame(id) : id => clearTimeout(id);

	async function picture(b64, wide) {
		const raw = atob(b64), bytes = new Uint8Array(raw.length);
		for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
		const how = {premultiplyAlpha: 'none', colorSpaceConversion: 'none'};
		const map = await createImageBitmap(new Blob([bytes], {type: 'image/webp'}), how);
		if (!wide || wide >= map.width) return map;
		const small = await createImageBitmap(map, {...how, resizeWidth: Math.round(wide), resizeHeight: Math.round(map.height * wide / map.width), resizeQuality: 'high'});
		map.close();
		return small;
	}
	function shader(type, src) {
		const s = gl.createShader(type);
		gl.shaderSource(s, src);
		gl.compileShader(s);
		return s;
	}
	function build(part) {      // 只交给驱动去编，不等
		const program = gl.createProgram();
		gl.attachShader(program, shader(gl.VERTEX_SHADER, 'attribute vec2 p;void main(){gl_Position=vec4(p,0.,1.);}'));
		gl.attachShader(program, shader(gl.FRAGMENT_SHADER, '#define ' + part + '\n' + code));
		gl.bindAttribLocation(program, 0, 'p');
		gl.linkProgram(program);
		return {program, at: {}};
	}
	function finish(p) {        // 编好了（没好就在这里等到好）
		const {program, at} = p;
		if (!gl.getProgramParameter(program, gl.LINK_STATUS))
			throw Error('shader: ' + gl.getAttachedShaders(program).map(s => gl.getShaderInfoLog(s)).join('') + gl.getProgramInfoLog(program));
		gl.useProgram(program);
		for (const u of ['clock', 'loopt', 'show', 'idle', 'cut', 'lost', 'leave', 'res', 'calm', 'cam_x', 'cam_y', 'cam_z', 'grain', 'wide', 'fit']) at[u] = gl.getUniformLocation(program, u);
		names.forEach((n, i) => gl.uniform1i(gl.getUniformLocation(program, 't_' + n), i));
		if (on) gl.useProgram(on.program);
		return p;
	}
	function use(p) { if (p && p !== on) { on = p; gl.useProgram(p.program); } }
	function upload(name, map) {
		const i = names.indexOf(name);
		gl.activeTexture(gl.TEXTURE0 + i);
		if (!textures[i]) {
			textures[i] = gl.createTexture();
			gl.bindTexture(gl.TEXTURE_2D, textures[i]);
			for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]])
				gl.texParameteri(gl.TEXTURE_2D, k, v);
		}
		const kind = name === 'hero' ? gl.RGBA : gl.RGB;
		if (map) { gl.texImage2D(gl.TEXTURE_2D, 0, kind, kind, gl.UNSIGNED_BYTE, map); map.close(); }
		else gl.texImage2D(gl.TEXTURE_2D, 0, kind, 1, 1, 0, kind, gl.UNSIGNED_BYTE, new Uint8Array(4));
	}
	async function init(m) {
		canvas = m.canvas; calm = m.calm ? 1 : 0; slow = m.slow; names = m.names; clock = m.from || 0; code = m.code;
		gl = canvas.getContext('webgl', {alpha: true, premultipliedAlpha: true, antialias: false, depth: false, stencil: false, powerPreference: 'low-power'});
		if (!gl) throw Error('no webgl');
		gl.getExtension('EXT_shader_texture_lod');
		if (canvas.addEventListener) canvas.addEventListener('webglcontextlost', () => { running = false; stop(raf); if (left < 1) say({ev: 'fail', why: 'context lost', clock}); });
		buffer = gl.createBuffer();
		gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
		gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
		gl.enableVertexAttribArray(0);
		gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
		gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL, gl.NONE);
		if (!m.from) intro = build('INTRO');
		const mark = await picture(m.mark);
		for (const n of names) upload(n, n === 'mark' ? mark : null);
		resize(m);
		if (m.from) return;
		use(finish(intro));
		draw();
		say({ev: 'ready'});
	}
	async function furnish(m) {      // 涩谷：贴图一张一帧地传，程序在驱动那边慢慢编，出品卡的动画不顿
		const later = () => new Promise(r => next(r));
		const maps = await Promise.all(Object.keys(m.art).map(async n => [n, await picture(m.art[n], /^(morning|noon|evening)$/.test(n) ? m.wide : 0)]));
		while (!dead && (!buffer || !clock && !running)) await later();
		for (const [n, map] of maps) {
			if (!gl) return;
			upload(n, map);
			await later();
		}
		const side = gl && gl.getExtension('KHR_parallel_shader_compile');
		const from = performance.now(), room = gl && build('ROOM');
		while (gl && side && !gl.getProgramParameter(room.program, side.COMPLETION_STATUS_KHR)) await later();
		while (gl && !side && clock && clock < 2.1) await later();      // 问不到进度的浏览器会停一下，等字都落定再停
		if (!gl) return;
		main = finish(room);
		furnished = true;
		say({ev: 'room', ms: Math.round(performance.now() - from)});
		if (!intro) { use(main); draw(); say({ev: 'ready'}); }
	}
	function resize(m) {
		if (m) dims = {w: m.w, h: m.h, w2: m.w2, h2: m.h2};
		const w = Math.max(1, Math.round((clock < T.AIR ? dims.w : dims.w2) * keep)), h = Math.max(1, Math.round((clock < T.AIR ? dims.h : dims.h2) * keep));
		if (!gl || (canvas.width === w && canvas.height === h)) return;
		canvas.width = w; canvas.height = h;
		gl.viewport(0, 0, w, h);
	}
	function draw() {
		use(clock < T.AIR ? intro : main);
		if (!on) return;
		const at = on.at;
		gl.uniform1f(at.clock, Math.min(clock, 60));
		const loopt = clock < T.AIR ? 0 : (clock - T.AIR) % T.LOOP;
		gl.uniform1f(at.loopt, loopt);
		gl.uniform1f(at.show, show);
		gl.uniform1f(at.idle, idle);
		gl.uniform1f(at.cut, cut);
		gl.uniform1f(at.lost, lost);
		gl.uniform1f(at.leave, left);
		gl.uniform1f(at.calm, calm);
		gl.uniform2f(at.res, canvas.width, canvas.height);
		if (at.cam_x) {
			const view = bootWide(T, canvas.width / canvas.height, clock, day, left, calm), w = Math.PI * 2 * loopt / T.LOOP, sway = calm ? 0 : .0035;
			const cam = bootCam(PLATE, canvas.width / canvas.height, view, sway * Math.sin(w * 2), sway * .5 * Math.sin(w * 4));
			gl.uniform1f(at.wide, view.wide);
			gl.uniform1f(at.grain, cam.grain);
			gl.uniform1f(at.fit, cam.fit);
			['cam_x', 'cam_y', 'cam_z'].forEach((n, i) => gl.uniform3f(at[n], cam.back[i * 3], cam.back[i * 3 + 1], cam.back[i * 3 + 2]));
		}
		gl.drawArrays(gl.TRIANGLES, 0, 3);
	}
	function tell(t) { if (Math.abs(t - zero) > 1) { zero = t; say({ev: 'zero', zero}); } }
	function tick(t, gap) {
		// 切到后台、显卡被引擎占住几秒：时钟停一停，回来接着放，不跳过画面。
		// 只有停在出品卡上等 until 的时候不能动——忠告是照那个时刻排好的，页面这会儿改不了
		if (gap > 250 && (!blind || clock > T.CARD)) tell(zero + gap - 16);
		if (lost && main && clock < T.AIR) { clock = T.AIR; tell(t - T.AIR * 1000); idle = 0; }      // 载入失败：直接拉远，大屏上没信号
		const before = clock;
		let c = (t - zero) / 1000;
		if (c > T.CARD && clock <= T.CARD && (t < until || !furnished)) { idle = c - T.CARD; c = T.CARD; }
		// 手机上引擎启动会让显卡停两回，每回两三秒，第二回正好赶上镜头拉远。所以停在拼好的字标上等它起来，
		// 起来以后画面连着顺了几帧、凑满一拍（1.7 秒，和字标蹦的节奏一样）再往下放
		else if (slow && c > T.HOLD && clock <= T.HOLD && (blind || idle && (!ripe || c - T.HOLD < ripe * 1.7))) {
			idle = c - T.HOLD; c = T.HOLD;
			if (blind) ripe = steady = 0;
			else if (!ripe && steady >= 6) ripe = Math.floor(idle / 1.7) + 1;
		} else if (idle && clock === T.HOLD) {
			idle = 0;
			tell(zero + ripe * 1700);
			c = (t - zero) / 1000;
		} else if (idle) {      // 页面按 until 排好了文字，引擎占着的时候也得照它走
			idle = 0;
			tell((until && (blind || t - until < 40) ? until : t) - T.CARD * 1000);
			c = (t - zero) / 1000;
		}
		clock = c;
		if (before < T.AIR && clock >= T.AIR) resize();
		show = clock < T.AIR ? 0 : (clock - T.AIR + shift + T.LOOP * 4) % T.LOOP;
		if (park) {
			const e = t - park.from;
			cut = !park.burst ? 0 : e < 180 ? e / 180 : Math.max(0, 1 - (e - 180) / 260);
			if (!park.burst || e >= 180) show = park.show;
			if (t >= park.to) { shift = (park.show - (clock - T.AIR)) % T.LOOP; park = null; cut = 0; }
		}
		if (!air && clock >= T.HOME) { air = true; say({ev: 'air'}); }
		if (leaveAt) left = Math.min(1, Math.max(0, (t - leaveAt) / 1000 / T.LEAVE));
		// 进度是一跳一跳来的，镜头不能跟着窜：限速，慢到看不出在动
		const dt = Math.min(gap, 100) / 1000;
		if (!leaveAt) day += Math.min((goal - day) * (1 - Math.exp(-dt * 1.3)), .05 * dt);
	}
	// 显卡跟不上就把画布缩到七成。单独一下特别长的不算（那是别人在占显卡），缓过来再放回去一次
	function judge(gap) {
		if (blind || gap > 200) return;
		seen++;
		if (gap > 40) late++;
		if (seen < 30) return;
		if (late > 10 && keep === 1) { keep = .7; resize(); good = 0; }
		else if (late === 0 && keep < 1 && good >= 0 && ++good >= 8) { keep = 1; resize(); good = -1; }
		seen = late = 0;
	}
	function frame(now) {
		if (!running) return;
		raf = next(frame);
		// 高刷屏按 60 画；手机上循环段只画 30，把显卡让给正在启动的引擎
		if (now < due - 2) return;
		due = Math.max(due + (slow && air && !leaveAt ? 1000 / 30 : 1000 / 60), now);
		const gap = now - last;
		last = now;
		steady = gap < 60 ? steady + 1 : 0;
		judge(gap);
		tick(now + skew, gap);
		draw();
		if (left >= 1) { say({ev: 'left'}); free(); }
	}
	function free() {
		running = false; dead = true;
		stop(raf);
		if (!gl) return;
		textures.forEach(t => gl.deleteTexture(t));
		gl.deleteBuffer(buffer);
		for (const p of [intro, main]) if (p) gl.deleteProgram(p.program);
		const end = gl.getExtension('WEBGL_lose_context');
		textures = [];
		gl = null;
		// 等最后一帧（全透明）交出去再还上下文
		setTimeout(() => { if (end) end.loseContext(); }, 60);
	}
	const bad = e => { dead = true; say({ev: 'fail', why: String(e && e.message || e), clock}); };
	return function (m) {
		switch (m.do) {
		case 'init': init(m).catch(bad); break;
		case 'art': furnish(m).catch(bad); break;
		case 'go':
			if (gl && !running) {
				running = true; last = performance.now();
				zero = Date.now() - clock * 1000;
				say({ev: 'zero', zero});
				raf = next(frame);
			}
			break;
		case 'size': resize(m); if (gl && !running) draw(); break;
		case 'day': goal = m.v; break;
		case 'skip':
			if (clock >= T.SKIP_FROM && clock < T.HOLD && furnished && !blind) { until = idle = 0; clock = T.HOLD; tell(Date.now() - T.HOLD * 1000); say({ev: 'skipped'}); }
			break;
		case 'hold': until = m.until; blind = true; break;
		case 'rest': {
			blind = true;
			const mine = show > 1 && show < 3.3;      // 正好在放台标，原地停住就行
			park = {from: Date.now(), to: Date.now() + 440 + m.ms, burst: !mine && !calm, show: mine ? show : 2.6};
			break;
		}
		case 'awake':
			blind = false;
			if (idle && clock === T.CARD && until > Date.now()) until = zero + T.CARD * 1000 + Math.ceil(idle / 1.7) * 1700;      // 起得快就别把人按在出品卡上
			else if (clock < T.CARD) until = 0;
			else break;
			say({ev: 'until', until});
			break;
		case 'lost': lost = 1; until = 0; break;
		case 'leave': leaveAt = Date.now(); say({ev: 'dive', at: leaveAt, day}); break;
		case 'free': free(); break;
		%STILL%
		}
	};
}
// 镜头拉多远（wide：1 拉远、0 大屏撑满）：开场后退出去，载入时跟着进度慢慢靠近，离场时一头扎进去，越扎越快、最后收住。
// lead 是「转正」的进度，离场时走得比推近早：大屏先摆正再撞上屏幕边，不然游戏画面会先涨过头再缩回来，竖屏最明显。
// 带鱼屏慢一点：转得太快，左右会露出底图的边
function bootWide(T, asp, clock, day, leave, calm) {
	const soft = x => { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); };
	if (calm) return clock < T.AIR ? {wide: 0, lead: 0} : {wide: 1, lead: 1};
	const x = Math.pow(Math.max(0, (leave - .10) / .90), 1.4), base = soft((clock - T.AIR) / (T.HOME - T.AIR)) * (1 - .16 * soft(day));
	return {wide: base * (1 - soft(x)), lead: base * (1 - soft(x * (asp < 1 ? 3 : asp > 2.1 ? 1.3 : 1.5)))};
}
// 镜头。大屏平面坐标（屏心为原点，竖 ±1）→ 屏幕（中心为原点，高 = 1）的单应矩阵，拉远和贴脸两头各一个，中间按距离混，
// 等于一台真镜头沿直线推过去。boot_screen.gd 的 _camera() 是同一套算式。
// 返回 {to: 平面→屏幕九个数, back: 屏幕→平面九个数, grain: 一屏高合平面多长, fit: 游戏画面的倍数, inner: 游戏画布的单应矩阵（单位屏高）}
function bootCam(P, asp, view, sx, sy) {
	const mid = (a, b, x) => Math.max(a, Math.min(b, x)), AS = %ASPECT%;
	const s0 = Math.min(.94, 2.38 / asp), half = s0 * asp / 2 + .012;
	const ex = half * 2 > AS ? AS / 2 : mid(half, AS - half, P[2] + (asp < 1 ? 0 : .235 * asp * s0));
	const g = .5 / (.97 * Math.min(1, 1.8 / asp));
	const far = [];
	for (let i = 0; i < 3; i++) { far[i] = (P[i] - ex * P[6 + i]) / s0; far[3 + i] = (P[3 + i] - .5 * P[6 + i]) / s0; far[6 + i] = P[6 + i]; }
	const m0 = far[4] - far[5] * far[7], zoom = w => Math.pow(m0, w) * Math.pow(g, 1 - w), {wide, lead} = view, m = zoom(wide), b = (zoom(lead) - m0) / (g - m0);
	const near = [g, 0, 0, 0, g, 0, 0, 0, 1], F = far.map((v, i) => v * (1 - b) + near[i] * b);
	const z = m / (F[4] - F[5] * F[7]);      // 不管转正到哪，屏心处的倍数都照 wide 走
	for (let i = 0; i < 6; i++) F[i] *= z;
	F[2] += sx * wide; F[5] += sy * wide;
	const [A, B, C, D, E, G, H, I, J] = F;
	const back = [E * J - G * I, C * I - B * J, B * G - C * E, G * H - D * J, A * J - C * H, C * D - A * G, D * I - E * H, B * H - A * I, A * E - B * D];
	const det = A * back[0] + B * back[3] + C * back[6];
	for (let i = 0; i < 9; i++) back[i] /= det;
	// 游戏画面在大屏平面上原本占 屏幕/g 那么大。看得见的大屏里不能露出它的边：不够就放大一点，贴脸时正好是原样
	let c1 = 0;
	for (const x of [-asp / 2, asp / 2]) for (const y of [-.5, .5]) {
		const q = back[6] * x + back[7] * y + back[8];
		c1 = Math.max(c1, Math.min(1.8, Math.abs((back[0] * x + back[1] * y + back[2]) / q)) * g / (asp / 2), Math.min(1, Math.abs((back[3] * x + back[4] * y + back[5]) / q)) * g / .5);
	}
	c1 = Math.max(1, c1);
	return {to: F, back, grain: 1 / m, fit: g / c1, inner: F.map((v, i) => i % 3 < 2 ? v * c1 / g : v)};
}

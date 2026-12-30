// 量画面：闪烁是否安全、循环接缝、单帧开销，顺手出预览视频。
//   node _tasks/boot_intro/measure.cjs [flash] [seam] [cost] [video]     默认前三项
// 闪烁按 WCAG 2.3.1：相对亮度来回各变 10% 以上（暗的一头低于 0.8）算一次闪，任一秒内、同时超过四分之一画面，不能多于 3 次。
const path = require('node:path'), fs = require('node:fs'), {pathToFileURL} = require('node:url'), {spawnSync} = require('node:child_process');
const {chromium} = require('playwright-core');
const work = path.resolve(__dirname, '../../../artifacts/boot-signal');
const T = Object.fromEntries([.../^\/\/@(.*)$/m.exec(fs.readFileSync(path.join(__dirname, 'signal.glsl'), 'utf8'))[1].matchAll(/(\w+)=([\d.]+)/g)].map(m => [m[1], +m[2]]));
if (['signal.glsl', 'painter.js', 'shell.js', 'shell_head.html', 'build.py'].some(f => fs.statSync(path.join(__dirname, f)).mtimeMs > fs.statSync(path.join(work, 'preview.html')).mtimeMs)) { console.error('预览页比源文件旧，先跑 build.py'); process.exit(1); }
const want = process.argv.slice(2), on = k => (want.length ? want : ['flash', 'seam', 'cost']).includes(k);
(async () => {
	const browser = await chromium.launch({headless: true, executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe',
		args: ['--allow-file-access-from-files', '--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist']});
	const open = async (w, h) => {
		const page = await browser.newPage({viewport: {width: w, height: h}});
		page.on('pageerror', e => console.log('PAGE', e.message));
		await page.addInitScript(() => { delete window.Worker; });       // 在页面线程画，才能逐帧取像素
		await page.goto(pathToFileURL(path.join(work, 'preview.html')) + '?hold');
		await page.waitForFunction(() => window.bootPreview && bootPreview.state().started && bootPreview.state().room, null, {timeout: 30000});
		await page.evaluate(() => bootPreview.quiet());
		return page;
	};
	const jobs = [];
	if (on('flash')) for (const [w, h] of [[960, 540], [1266, 585], [1170, 540], [960, 720], [390, 844]]) jobs.push((async () => {
		const page = await open(w, h);
		const got = await page.evaluate(async T => {
			const fx = document.getElementById('bootfx'), c = document.createElement('canvas'), W = 64, H = 36, S = 8, WW = c.width = W * S, HH = c.height = H * S, g = c.getContext('2d', {willReadFrequently: true});
			const lin = Array.from({length: 256}, (_, i) => (i /= 255) <= .04045 ? i / 12.92 : ((i + .055) / 1.055) ** 2.4);
			const run = async (list) => {
				// 每格记「上一个极值」，亮度离它 10% 以上、方向反过来就算一次跳变，记下时刻
				const ref = new Float32Array(W * H), dir = new Int8Array(W * H), hits = Array.from({length: W * H}, () => []); let first = true, red = 0;
				for (const s of list) {
					bootPreview.tell({do: 'still', ...s});
					g.drawImage(fx, 0, 0, WW, HH);
					const d = g.getImageData(0, 0, WW, HH).data;
					for (let i = 0; i < W * H; i++) {
						// 每格取平均。只取一点的话，镜头扫过细线也会被当成闪
						let R = 0, G = 0, B = 0;
						for (let y = 1; y < S; y += 2) for (let x = 1; x < S; x += 2) { const k = ((Math.floor(i / W) * S + y) * WW + i % W * S + x) * 4; R += lin[d[k]]; G += lin[d[k + 1]]; B += lin[d[k + 2]]; }
						R /= 16; G /= 16; B /= 16;
						const L = .2126 * R + .7152 * G + .0722 * B;
						if (R + G + B > .15 && R / (R + G + B) >= .8) red++;
						if (first) { ref[i] = L; continue; }
						const k = L > ref[i] ? 1 : -1;
						if (dir[i] === k) ref[i] = L;
						else if (Math.abs(L - ref[i]) >= .1 && Math.min(L, ref[i]) < .8) { dir[i] = k; ref[i] = L; hits[i].push(s.clock); }
					}
					first = false;
				}
				// 每个一秒窗口里：跳变 7 次以上（3 闪以上）的格子占多少画面
				let worst = 0, when = 0, most = 0;
				for (let t = list[0].clock; t < list.at(-1).clock; t += .1) {
					let n = 0;
					for (const h of hits) { let c = 0; for (const x of h) if (x >= t && x < t + 1) c++; if (c >= 7) n++; most = Math.max(most, c); }
					if (n > worst) { worst = n; when = t; }
				}
				return {worst: worst / W / H, when, most, red: red / W / H / list.length};
			};
			const intro = [], loop = [], leave = [];
			for (let t = 0; t < T.HOME; t += 1 / 60) intro.push({clock: t, day: 0, leave: 0});
			for (let t = T.HOME; t < T.HOME + T.LOOP; t += 1 / 60) loop.push({clock: t, day: .5, leave: 0});
			for (let t = 0; t < 1; t += 1 / 120) leave.push({clock: 41.5 + t * 2, day: 1, leave: t});
			return {开场: await run(intro), 循环: await run(loop), 离场: await run(leave)};
		}, T);
		if (Object.values(got).some(v => v.worst >= .25)) process.exitCode = 1;
		for (const [k, v] of Object.entries(got)) console.log(v.worst < .25 ? 'PASS' : 'FAIL', `${w}x${h}`, k, `一秒内超过 3 闪的面积最多占 ${(v.worst * 100).toFixed(1)}%（限 25%）@${v.when.toFixed(1)}s，单点最多跳变 ${v.most} 次，大红占比 ${v.red.toFixed(4)}`);
	})());
	if (on('seam')) jobs.push((async () => {
		const page = await open(1280, 720);
		const got = await page.evaluate(() => {
			const fx = document.getElementById('bootfx'), c = document.createElement('canvas'); c.width = 1280; c.height = 720;
			const g = c.getContext('2d', {willReadFrequently: true});
			const grab = clock => { bootPreview.tell({do: 'still', clock, day: .5, leave: 0}); g.drawImage(fx, 0, 0, 1280, 720); return g.getImageData(0, 0, 1280, 720).data; };
			const diff = (a, b) => { let s = 0, big = 0; for (let i = 0; i < a.length; i += 4) { const d = Math.max(Math.abs(a[i] - b[i]), Math.abs(a[i + 1] - b[i + 1]), Math.abs(a[i + 2] - b[i + 2])); s += d; if (d > 24) big++; } return [+(s / a.length * 4).toFixed(3), +(big / a.length * 400).toFixed(3)]; };
			const f = 1 / 60, at = t => 40 + t;      // 40 = 8 + 32，正好一圈
			return {接缝前后一帧: diff(grab(at(-f / 2)), grab(at(f / 2))), 平时相邻一帧: [1.5, 6.5, 17.5, 26.5].map(t => diff(grab(at(t)), grab(at(t + f)))), 隔一整圈同一刻: [0.5, 9, 25].map(t => diff(grab(at(t)), grab(at(t + 32)))), 开场接循环: diff(grab(8 - f / 2), grab(8 + f / 2)), 换节目: [4, 12, 20, 28].map(t => diff(grab(at(t - f / 2)), grab(at(t + f / 2))))};
		});
		console.log('接缝 [平均差/255, 差得明显的像素 %]', JSON.stringify(got));
	})());
	await Promise.all(jobs);
	if (on('cost')) for (const [w, h] of [[1920, 1080], [1266, 585]]) {
		const page = await open(w, h);
		console.log(`单帧显卡耗时 ${w}x${h}`, JSON.stringify(await page.evaluate(() => {
			const gl = document.getElementById('bootfx').getContext('webgl'), px = new Uint8Array(4), out = {gpu: gl.getParameter(gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL)};
			for (const [k, s] of Object.entries({忠告: {clock: 2.6}, 串台: {clock: 5.4}, 台标: {clock: 7.6}, 拉远: {clock: 8.7}, 循环: {clock: 30, day: .5}, 傍晚: {clock: 35, day: .9}, 离场: {clock: 30, day: 1, leave: .6}})) {
				const n = 60; bootPreview.tell({do: 'still', ...s}); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
				const t = performance.now();
				for (let i = 0; i < n; i++) bootPreview.tell({do: 'still', ...s, clock: s.clock + i / 1000});
				gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
				out[k] = +((performance.now() - t) / n).toFixed(2);
			}
			return out;
		})));
	}
	if (on('video')) {
		const dir = path.join(work, 'frames'); fs.rmSync(dir, {recursive: true, force: true}); fs.mkdirSync(dir, {recursive: true});
		// 开场 + 循环一圈（早 → 午 → 晚）+ 离场，30 帧
		const real = path.join(work, 'web/engine_game.jpg');      // web_test.cjs engine 留下的真游戏画面，垫在离场后面
		const shot = fs.existsSync(real) ? 'data:image/jpeg;base64,' + fs.readFileSync(real, 'base64') : '';
		const all = []; const L = 41.4;
		// 进度照真机那样一跳一跳：下载匀速、启动那段不动、预热分几下。镜头用 painter.js 同一条限速跟上去
		const at = t => t < 12 ? t / 12 * .45 : t < 24 ? .47 : t < 27 ? .72 : t < 31 ? .8 : t < 36 ? .9 : t < 40 ? .97 : 1, slow = [0];
		for (let i = 1; i < 6000; i++) { const d = slow[i - 1]; slow.push(d + Math.min((at(i / 60) - d) * (1 - Math.exp(-1.3 / 60)), .05 / 60)); }
		const near = t => slow[Math.round(t * 60)];
		for (let i = 0; i < (L + 2.6) * 30; i++) { const t = i / 30; all.push([i, {clock: t, bar: at(t), day: near(t), leave: t > L ? Math.min(1, (t - L) / 2) : 0}]); }
		await Promise.all([0, 1, 2, 3].map(async k => {
			const page = await open(1280, 720);
			for (const [i, s] of all.filter(x => x[0] % 4 === k)) {
				await page.evaluate(({s, shot, T}) => {
					const $ = id => document.getElementById(id), ramp = (a, b) => Math.min(1, Math.max(0, (s.clock - a) / (b - a)));
					$('boot').className = 'on' + (s.leave ? ' leaving' : '');
					const g = $('canvas');
					g.style.cssText = `position:fixed;inset:0;width:100vw;height:100vh;background:url(${shot}) center/cover;transform:${s.leave ? bootPreview.pin(innerWidth / innerHeight, innerHeight, s.day, s.leave) : 'none'}`;
					$('bootnotice').hidden = false;
					$('bootnotice').style.opacity = ramp(.86, 1.1) * (1 - ramp(4, 4.21));
					$('bootskip').hidden = !(s.clock > 3 && s.clock < 7.9);
					$('bootbar').style.opacity = s.leave ? Math.max(0, 1 - s.leave * 5) : ramp(T.BAR, T.BAR + .4);
					document.querySelector('#bootbar .fill').style.transition = 'none';
					bootPreview.setBar(Math.max(.01, s.bar), s.bar < .46 ? '正在下载资源' : s.bar < .7 ? '正在启动' : '正在进入学院');
					bootPreview.tell({do: 'still', ...s});
				}, {s, shot, T});
				await page.screenshot({path: path.join(dir, String(i).padStart(4, '0') + '.jpg'), type: 'jpeg', quality: 90});
			}
		}));
		const ff = spawnSync('python', ['-c', 'import imageio_ffmpeg;print(imageio_ffmpeg.get_ffmpeg_exe())'], {encoding: 'utf8'}).stdout.trim();
		const r = spawnSync(ff, ['-y', '-loglevel', 'error', '-framerate', '30', '-i', path.join(dir, '%04d.jpg'), '-c:v', 'libx264', '-crf', '17', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', path.join(work, 'boot.mp4')], {encoding: 'utf8'});
		console.log('视频', r.status, r.stderr, fs.statSync(path.join(work, 'boot.mp4')).size);
	}
	await browser.close();
})().catch(e => { console.error(e); process.exitCode = 1; });

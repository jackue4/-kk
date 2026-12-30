// 离线预览页定格截图，拼成一张图看。
//   node _tasks/boot_intro/shot.cjs <输出.jpg> <宽x高[@dpr]> <时刻,时刻,...> [列数]
//   时刻写法：3.2 = 开场秒；L6.5 = 循环第 6.5 秒；L6.5d0.8 = 载入八成；X0.4 = 离场四成
// 依赖 playwright-core、sharp（NODE_PATH 指到装了它们的 node_modules）和本机 Chrome。
const path = require('node:path'), fs = require('node:fs'), {pathToFileURL} = require('node:url');
const {chromium} = require('playwright-core'), sharp = require('sharp');
const work = path.resolve(__dirname, '../../../artifacts/boot-signal');
const T = Object.fromEntries([.../^\/\/@(.*)$/m.exec(fs.readFileSync(path.join(__dirname, 'signal.glsl'), 'utf8'))[1].matchAll(/(\w+)=([\d.]+)/g)].map(m => [m[1], +m[2]]));
if (['signal.glsl', 'painter.js', 'shell.js', 'shell_head.html', 'build.py'].some(f => fs.statSync(path.join(__dirname, f)).mtimeMs > fs.statSync(path.join(work, 'preview.html')).mtimeMs)) { console.error('预览页比源文件旧，先跑 build.py'); process.exit(1); }
const [out, dims, list, cols = '4'] = process.argv.slice(2);
const [, W, H, D = '1'] = /^(\d+)x(\d+)(?:@([\d.]+))?$/.exec(dims);
(async () => {
	const browser = await chromium.launch({headless: true, executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe',
		args: ['--allow-file-access-from-files', '--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist']});
	try {
		const page = await browser.newPage({viewport: {width: +W, height: +H}, deviceScaleFactor: +D});
		page.on('console', m => { if (/error|warning/.test(m.type())) console.log(m.text().slice(0, 900)); });
		page.on('pageerror', e => console.log('PAGE', e.message));
		await page.goto(pathToFileURL(path.join(work, 'preview.html')) + '?hold');
		await page.waitForFunction(() => window.bootPreview && bootPreview.state().started && bootPreview.state().ready && bootPreview.state().room, null, {timeout: 30000});
		console.log('ROOM', await page.evaluate(() => bootPreview.state().built), 'ms');
		await page.evaluate(() => bootPreview.quiet());
		const shots = [];
		for (const s of list.split(',')) {
			const m = /^(L|X)?([\d.]+)(?:d([\d.]+))?$/.exec(s);
			const v = +m[2], day = m[3] ? +m[3] : m[1] === 'X' ? 1 : 0;
			const clock = m[1] === 'L' ? 40 + v : m[1] === 'X' ? 41.5 : v;
			await page.evaluate(({clock, day, leave, T}) => {
				const $ = id => document.getElementById(id), boot = $('boot'), g = $('canvas');
				boot.className = 'on' + (leave ? ' leaving' : '');
				for (const id of ['bootnotice', 'bootbar']) for (const a of $(id).getAnimations()) a.cancel();
				$('bootnotice').hidden = false;
				$('bootnotice').style.opacity = clock > 1.1 && clock < 4 ? 1 : 0;
				$('bootskip').hidden = !(clock > 3 && clock < 7.9);
				$('bootbar').style.opacity = clock > T.BAR + .35 && !leave ? 1 : 0;
				if (!g.dataset.on) {
					g.dataset.on = 1; g.width = innerWidth; g.height = innerHeight;
					const x = g.getContext('2d'), k = x.createLinearGradient(0, 0, 0, g.height);
					k.addColorStop(0, '#59b4ff'); k.addColorStop(1, '#cfeaff'); x.fillStyle = k; x.fillRect(0, 0, g.width, g.height);
					x.fillStyle = '#4a9c55'; x.fillRect(0, g.height * .7, g.width, g.height); x.fillStyle = '#fff'; x.fillRect(20, 20, g.width * .2, g.height * .06);
					x.font = '700 ' + g.height * .1 + 'px sans-serif'; x.textAlign = 'center'; x.fillText('GAME', g.width / 2, g.height / 2);
				}
				g.style.transform = leave ? bootPreview.pin(innerWidth / innerHeight, innerHeight, day, leave) : '';
				bootPreview.setBar(Math.max(day, .01), day > .72 ? '正在进入学院' : '正在下载资源');
				bootPreview.tell({do: 'still', clock, day, leave});
			}, {clock, day, leave: m[1] === 'X' ? v : 0, T});
			await page.waitForTimeout(170);
			shots.push([s, await page.screenshot({type: 'png'})]);
		}
		const n = Math.min(+cols, shots.length), w = Math.round(Math.min(2000 / n, W * D)), h = Math.round(w * H / W);
		const cells = await Promise.all(shots.map(async ([s, b], i) => ({left: i % n * w, top: Math.floor(i / n) * h,
			input: await sharp(b).resize(w, h).composite([{input: Buffer.from(`<svg width="90" height="22"><text x="4" y="16" font-size="15" font-family="Arial" fill="#ff0">${s}</text></svg>`), left: 0, top: 0}]).toBuffer()})));
		await sharp({create: {width: n * w, height: Math.ceil(shots.length / n) * h, channels: 3, background: '#222'}}).composite(cells).jpeg({quality: 88}).toFile(out);
	} finally { await browser.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });

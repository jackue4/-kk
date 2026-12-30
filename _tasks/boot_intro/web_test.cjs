// 网页开机页走查。
//   node _tasks/boot_intro/web_test.cjs flow              假引擎，逐条走流程（跳过 / 提前载完 / 换房间 / 各种退路 / 出错）
//   node _tasks/boot_intro/web_test.cjs engine <模拟包目录>  用现成模拟包的真引擎跑一遍，只在本机换掉 HTML，不改包
// 依赖同 shot.cjs。截图和结果在 artifacts/boot-signal/web/。
const fs = require('node:fs'), path = require('node:path'), http = require('node:http'), {once} = require('node:events');
const {execFileSync} = require('node:child_process');
const {chromium} = require('playwright-core'), sharp = require('sharp');
const game = path.resolve(__dirname, '../..'), root = path.dirname(game), out = path.join(root, 'artifacts/boot-signal/web');
fs.mkdirSync(out, {recursive: true});
const shell = () => fs.readFileSync(path.join(game, 'web/boot_shell.html'), 'utf8');
const launch = () => chromium.launch({headless: true, executablePath: process.env.CHROME || 'C:/Program Files/Google/Chrome/Application/chrome.exe',
	args: ['--use-angle=d3d11', '--enable-gpu', '--ignore-gpu-blocklist', '--mute-audio']});
const wait = ms => new Promise(r => setTimeout(r, ms));
let bad = 0;
const check = (name, ok, more = '') => { console.log(ok ? 'PASS' : 'FAIL', name, more); if (!ok) bad++; };

// 在画面线程里数帧：引擎占住页面线程时动画有没有断，只有这里知道
const spy = `addEventListener('message',e=>{if(e.data.do==='gaps')new BroadcastChannel('gaps').postMessage(__g);if(e.data.do==='jamlater')setTimeout(()=>{const t=Date.now();while(Date.now()-t<3000);},5200);if(e.data.do==='clock')new BroadcastChannel('gaps').postMessage(__c);if(e.data.do==='kill')__gl.getExtension('WEBGL_lose_context').loseContext();if(e.data.do==='look')new BroadcastChannel('gaps').postMessage([__gl.canvas.width,__gl.canvas.height,__n])});
let __g=[],__l=0,__gl,__n=0,__c=[];{const G=OffscreenCanvas.prototype.getContext;OffscreenCanvas.prototype.getContext=function(...a){__gl=G.apply(this,a);if(__gl){const L=__gl.getUniformLocation,F=__gl.uniform1f;let at=[];__gl.getUniformLocation=function(p,n){const l=L.call(this,p,n);if(n==='clock')at.push(l);return l};__gl.uniform1f=function(l,v){if(at.includes(l))__c.push(v);return F.call(this,l,v)};const d=__gl.drawArrays;__gl.drawArrays=function(...b){const n=performance.now();if(__l)__g.push([n,n-__l]);__l=n;__n++;return d.apply(this,b)}}return __gl}}`;
function hook({spy, noThread, noGL, mute}) {
	const B = Blob;
	window.Blob = class extends B {
		constructor(parts, opt) {
			if (typeof parts?.[0] === 'string' && parts[0].includes(';const paint=(')) parts = [mute ? '' : (noThread || noGL ? 'OffscreenCanvas.prototype.getContext=()=>null;' : spy) + parts[0]];
			super(parts, opt);
		}
	};
	const W = Worker;
	window.Worker = class extends W { constructor(...a) { super(...a); if (String(a[0]).startsWith('blob:')) window.__worker ??= this; } };
	if (noGL) { const g = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (k, ...a) { return /webgl/.test(k) ? null : g.call(this, k, ...a); }; }
	window.__ask = what => new Promise(r => { const c = new BroadcastChannel('gaps'); c.onmessage = e => { c.close(); r(e.data); }; window.__worker.postMessage({do: what}); setTimeout(() => r([]), 3000); });
	window.__gaps = () => __ask('gaps');
	addEventListener('DOMContentLoaded', () => new MutationObserver(() => { if (!window.__log && !window.__clock && window.__worker && document.getElementById('boot')?.classList.contains('leaving')) { window.__clock = []; __ask('clock').then(c => { window.__clock = c; }); } }).observe(document.body, {subtree: true, attributes: true}));
}
const stub = `<script>
const q=new URLSearchParams(location.search),num=(k,d)=>+(q.get(k)??d);window.stub={};
class Engine{constructor(c){this.config={...c,executable:'index',canvasResizePolicy:2,update(o){Object.assign(this,o)}}}
 static getMissingFeatures(){return q.has('missing')?['WebGL2']:[]}
 init(){if(q.has('bad'))return new Promise((_,r)=>setTimeout(()=>r(Error('Failed to fetch')),num('bad',500)));
  const ms=num('load',1500),t0=performance.now();return new Promise(r=>{const id=setInterval(()=>{const p=Math.min(1,(performance.now()-t0)/ms);this.config.onProgress(p*100,100);if(p>=1){clearInterval(id);r()}},50)})}
 preloadFile(){return Promise.resolve()}
 async start(){stub.start=performance.now();const end=performance.now()+num('block',0);if(q.has('jam'))__worker.postMessage({do:'jamlater'});while(performance.now()<end);stub.blocked=performance.now();
  document.getElementById('canvas').tabIndex=0;stub.keys=[];addEventListener('keydown',e=>stub.keys.push(e.key));
  document.getElementById('canvas').style.cssText='position:fixed;inset:0;width:100vw;height:100vh;background:linear-gradient(#58b0ff,#ffd9a0)';
  if(q.has('crash')){setTimeout(()=>{throw new WebAssembly.RuntimeError('memory access out of bounds')},300);return}
  if(q.has('stuck')){window.__boot.set(.3,'正在进入学院');return}
  setTimeout(()=>{window.__boot&&window.__boot.set(.5,'正在进入学院');},num('warm',400)/2);
  setTimeout(()=>{stub.done=performance.now();window.__boot&&window.__boot.done()},num('warm',400))}}
</script>`;
async function serve(handler) {
	const srv = http.createServer(handler);
	srv.listen(0, '127.0.0.1');
	await once(srv, 'listening');
	return [srv, 'http://127.0.0.1:' + srv.address().port];
}

async function flow() {
	const page = shell().replaceAll('$GODOT_PROJECT_NAME', '走查').replaceAll('$GODOT_HEAD_INCLUDE', '').replace('<script src="$GODOT_URL"></script>', () => stub)
		.replaceAll('$GODOT_CONFIG', '{"args":[]}').replaceAll('$GODOT_THREADS_ENABLED', 'false');
	const [srv, base] = await serve((q, r) => {
		r.setHeader('content-type', 'text/html; charset=utf-8'); 
		const [mark, ms] = q.url.includes('slow') ? ['<style>@font-face', 4000] : q.url.includes('late2') ? ['<script type="application/octet-stream" id="boot-art2">', 9000] : ['', 0];
		if (!ms) return r.end(page);
		const cut = page.indexOf(mark);
		r.write(page.slice(0, cut)); setTimeout(() => r.end(page.slice(cut)), ms);      // slow 只来了头几 KB；late2 涩谷那份贴图迟迟不来
	});
	const browser = await launch();
	const open = async (query, opt = {}) => {
		const ctx = await browser.newContext({viewport: {width: 960, height: 540}, reducedMotion: opt.calm ? 'reduce' : 'no-preference', ...opt.ctx});
		const p = await ctx.newPage();
		p.errors = [];
		p.on('pageerror', e => p.errors.push(e.message));
		await p.addInitScript(hook, {spy, ...opt});
		if (opt.before) await p.addInitScript(opt.before);
		await p.goto(base + '/?' + query, {waitUntil: 'commit'});
		if (opt.raw) { p.t0 = Date.now(); }
		if (!opt.raw) await p.waitForFunction(() => /on/.test(document.getElementById('boot')?.className), null, {timeout: 20000}).then(() => { p.t0 = Date.now(); });
		p.at = async ms => wait(Math.max(0, p.t0 + ms - Date.now()));
		p.shot = n => p.screenshot({path: path.join(out, n + '.jpg'), type: 'jpeg', quality: 88});
		p.cls = () => p.evaluate(() => document.getElementById('boot')?.className ?? 'gone');
		p.seen = id => p.evaluate(id => { const e = document.getElementById(id); return e && !e.hidden ? +getComputedStyle(e).opacity : 0; }, id);
		p.gone = async () => { await p.waitForFunction(() => !document.getElementById('boot'), null, {timeout: 30000}); return Date.now() - p.t0; };
		return p;
	};
	const clean = async (p, n) => check(n + ' 收干净', !p.errors.length && await p.evaluate(() => !window.__boot && document.querySelectorAll('canvas').length === 1), p.errors.join('|'));
	const cases = {
		async early() {      // 缓存命中：停在出品卡上启动引擎，忠告跟着留在屏上
			const p = await open('load=300&block=3000&warm=600');
			await p.at(1700);
			check('忠告按时亮出来', await p.seen('bootnotice') === 1);
			const at = await p.gone(), s = await p.evaluate(() => stub);
			check('出品卡停稳才启动引擎', s.start > 1900 && s.start < 5200, Math.round(s.start) + 'ms');
			check('开场放完才离场', at > 9300 && at < 16500, at + 'ms');
			await clean(p, 'early');
		},
		async held() {       // 引擎占住页面期间，忠告和进度条照样准点（截图走浏览器进程，不靠页面脚本）
			const p = await open('load=300&block=14000&warm=600');
			const cdp = await p.context().newCDPSession(p), film = [];
			cdp.on('Page.screencastFrame', f => { film.push([Date.now() - p.t0, f.data]); cdp.send('Page.screencastFrameAck', {sessionId: f.sessionId}).catch(() => {}); });
			await cdp.send('Page.startScreencast', {format: 'jpeg', quality: 80, everyNthFrame: 6});
			await p.gone();
			const s = await p.evaluate(() => stub);
			check('页面确实停住过', s.blocked - s.start > 13900);
			// 忠告那几行字的位置有多少亮像素、进度条里有多少蓝像素
			const near = async (t, want) => {
				const [when, data] = film.reduce((a, b) => Math.abs(b[0] - t) < Math.abs(a[0] - t) ? b : a, [1e9, '']), im = sharp(Buffer.from(data, 'base64')), {width: w, height: h} = await im.metadata();
				const px = await im.extract({left: Math.round(w * .3), top: Math.round(h * .8), width: Math.round(w * .4), height: Math.round(h * .19)}).removeAlpha().raw().toBuffer();
				let n = 0; for (let i = 0; i < px.length; i += 3) if (want === 'text' ? px[i] > 200 && px[i + 1] > 200 : px[i] < 90 && px[i + 1] > 70 && px[i + 1] < 140 && px[i + 2] > 200) n++;
				return [n, Math.round(when)];
			};
			const a = await near(5000, 'text'), b = await near(8600, 'text'), c = await near(14200, 'fill');
			check('页面停住时忠告还在', a[0] > 300 && Math.abs(a[1] - 5000) < 400, String(a));
			check('页面停住时忠告照样到点收掉', b[0] < a[0] * .2 && Math.abs(b[1] - 8600) < 400, String(b));
			check('页面停住时进度条照样亮出来', c[0] > 150 && Math.abs(c[1] - 14200) < 400, String(c));
			await clean(p, 'held');
		},
		async jam() {        // 引擎占着页面，画面线程自己又卡住 3 秒：回来接着放，不许跳
			const p = await open('jam&load=300&block=11000&warm=600');
			await p.gone();
			const c = await p.evaluate(() => window.__clock), leap = Math.max(...c.slice(1).map((v, i) => v - c[i]));
			check('卡住以后接着放，不跳画面', c.length > 300 && leap < .3, `最大一跳 ${leap.toFixed(2)} 秒`);
			await clean(p, 'jam');
		},
		async late() {       // 载得慢：停在循环段，进度条在
			const p = await open('load=14000&block=1500&warm=500');
			await p.at(4700);
			check('忠告到点收掉', await p.seen('bootnotice') === 0);
			await p.at(10300);
			check('循环段有进度条', await p.seen('bootbar') === 1, await p.cls());
			await p.setViewportSize({width: 540, height: 960});
			await wait(500);
			const [w, h] = await p.evaluate(() => __ask('look'));
			check('转屏后画布跟着变', Math.abs(w / h - 540 / 960) < .01, w + '×' + h);
			await p.shot('rotate');
			await p.gone(); await clean(p, 'late');
		},
		async skip() {
			const p = await open('load=13000&warm=300');
			await p.at(1500); await p.mouse.click(400, 300);
			await p.at(2500);
			check('3 秒前点了不跳', await p.seen('bootnotice') === 1);
			await p.at(3400);
			check('跳过按钮亮着', await p.seen('bootskip') === 1);
			await p.click('#bootskip');
			await wait(1900);
			check('跳过后直接拉远看全城', await p.seen('bootbar') === 1 && await p.seen('bootnotice') === 0);
			await p.waitForFunction(() => stub.keys, null, {timeout: 20000});
			await p.keyboard.press('w');
			check('盖着的时候按键不传给游戏', await p.evaluate(() => !stub.keys.length && !!document.getElementById('boot')));
			await p.gone();
			await p.keyboard.press('w');
			check('点过开机页以后键盘还是归游戏', await p.evaluate(() => document.activeElement.id === 'canvas' && stub.keys.join() === 'w'), await p.evaluate(() => document.activeElement.id + ' ' + stub.keys));
			await clean(p, 'skip');
		},
		async touch() {      // 手机：不等镜头拉远就启动；启动期间停在拼好的字标上，醒了再往下放
			const p = await open('load=5000&block=6000&warm=600', {ctx: {hasTouch: true, isMobile: true}});
			await p.waitForFunction(() => stub.start, null, {timeout: 15000});
			const s = Date.now() - p.t0;
			const at = await p.gone(), c = await p.evaluate(() => window.__clock), held = c.filter(v => Math.abs(v - 7.92) < .001).length, leap = Math.max(...c.slice(1).map((v, i) => v - c[i]));
			check('手机不等镜头拉远就启动', await p.evaluate(() => matchMedia('(pointer: coarse)').matches), '启动那段放完 ' + s + 'ms');
			check('启动期间停在字标上', held > 60 && leap < .3, `停了 ${held} 帧，最大一跳 ${leap.toFixed(2)}`);
			check('手机走完', at < 24000, at + 'ms');
			await clean(p, 'touch');
		},
		async late2() {      // 涩谷的贴图来得很晚：忠告留在屏上、进度条亮着，不给点了没用的「跳过」
			const p = await open('late2&load=300&warm=300');
			await p.at(6000); await p.shot('late2');
			check('贴图没到时忠告和进度条都在', await p.seen('bootnotice') === 1 && await p.seen('bootbar') === 1 && await p.seen('bootskip') === 0, [await p.seen('bootnotice'), await p.seen('bootbar'), await p.seen('bootskip')].join());
			await p.gone(); await clean(p, 'late2');
		},
		async key() {
			const p = await open('load=13000&warm=300');
			await p.at(3300); await p.keyboard.press('Escape');
			await wait(1900);
			check('按键也能跳', await p.seen('bootbar') === 1);
		},
		async room() {       // 换房间回来
			const p = await open('load=1200&warm=300', {before: () => sessionStorage.setItem('xiuxian:room-intro:' + location.pathname, String(Date.now() + 9000))});
			await wait(300);
			check('换房间直接进循环段', await p.seen('bootbar') === 1 && await p.seen('bootnotice') === 0);
			await p.shot('room');
			const at = await p.gone();
			check('换房间不等开场', at < 6000, at + 'ms');
			await clean(p, 'room');
		},
		async page_thread() { // Worker 里开不了画布
			const p = await open('load=500&block=1500&warm=300', {noThread: true});
			await p.at(2200); await p.shot('page_thread');
			check('退回页面线程照样画', await p.evaluate(() => !stub.start && !document.getElementById('bootroom')), '引擎等开场放完再启动');
			await p.gone(); await clean(p, 'page_thread');
		},
		async poster() {     // 没有 WebGL
			const p = await open('load=500&warm=9000', {noGL: true});
			await p.at(2200); await p.shot('poster_card');
			check('没有 WebGL 时先出字卡', await p.seen('bootcard') === 1 && await p.seen('bootnotice') === 1);
			await p.at(5400); await p.shot('poster_room');
			check('再换成涩谷静图', await p.evaluate(() => document.querySelectorAll('#bootroom img').length === 1 && document.querySelectorAll('#bootroom svg').length === 2 && [...document.querySelectorAll('#bootroom img')].every(i => i.naturalWidth > 0)));
			await p.gone(); await clean(p, 'poster');
		},
		async lost_early() { // 开场放到一半丢了显卡：接静图，不重放
			const p = await open('load=9000&warm=300');
			await p.at(5000); await p.evaluate(() => { __worker.postMessage({do: 'kill'}); }); await wait(700);
			check('开场中途丢显卡接静图', await p.evaluate(() => !!document.getElementById('bootroom')) && await p.seen('bootbar') === 1);
			await p.gone(); await clean(p, 'lost_early');
		},
		async lost_late() {
			const p = await open('load=13000&warm=300');
			await p.at(10500); await p.evaluate(() => { __worker.postMessage({do: 'kill'}); }); await wait(700);
			await p.shot('lost_late');
			check('循环段丢显卡接静图', await p.evaluate(() => !!document.getElementById('bootroom')));
			await p.gone(); await clean(p, 'lost_late');
		},
		async mute() {       // 画面线程一声不吭
			const p = await open('load=300&warm=9000', {mute: true, raw: true});
			await p.waitForFunction(() => window.stub && stub.start, null, {timeout: 9000});
			const s = await p.evaluate(() => stub.start);
			check('画面线程没反应时照样启动引擎', s > 4500 && s < 7000, Math.round(s) + 'ms');
			await p.waitForFunction(() => document.getElementById('boot')?.classList.contains('poster'), null, {timeout: 8000}).then(() => check('随后换静图', true), () => check('随后换静图', false));
			await p.gone(); await clean(p, 'mute');
		},
		async slow() {       // 页面只来了头几 KB
			const p = await open('slow&load=500&warm=300', {raw: true});
			await p.at(3300); await p.shot('slow');
			check('网慢时先有字卡、忠告和进度条', await p.seen('bootcard') === 1 && await p.seen('bootnotice') === 1 && await p.seen('bootbar') === 1);
			await p.waitForFunction(() => /on/.test(document.getElementById('boot')?.className), null, {timeout: 9000});
			await wait(150);
			check('画面接上时忠告不灭', await p.seen('bootnotice') === 1);
			await p.gone(); await clean(p, 'slow');
		},
		async failed() {
			const p = await open('bad=1200');
			await p.at(3400); await p.shot('failed');
			const n = await p.evaluate(() => { const n = document.getElementById('bootnote'); return [n.hidden, n.innerText, document.activeElement.textContent]; });
			check('断网有中文提示和重试按钮', !n[0] && /网络/.test(n[1]) && !/[a-z]{4}/i.test(n[1]) && n[2] === '重新加载', n[1].replace(/\s+/g, ' '));
			check('忠告和进度条让开', await p.seen('bootnotice') === 0 && await p.seen('bootbar') === 0);
			await p.at(9900);
			check('出错后不会自己离场', await p.cls() !== 'gone');
		},
		async crash() {      // 引擎起来以后才垮
			const p = await open('load=300&crash');
			await wait(6500);
			check('启动后崩溃也有提示', await p.seen('bootnote') === 1, (await p.evaluate(() => document.getElementById('bootnote').innerText)).replace(/\s+/g, ' '));
		},
		async stuck() {      // 游戏很久没报进度。秒表拨快 15 倍
			const p = await open('load=300&stuck', {before: () => { const si = setInterval; window.setInterval = (f, ms, ...a) => si(f, ms === 1000 ? 66 : ms, ...a); }});
			await wait(9000);
			check('很久没动静时给重新加载，不抢焦点', await p.seen('bootnote') === 1 && await p.evaluate(() => document.activeElement.tagName !== 'BUTTON'));
			await p.evaluate(() => { __boot.set(.6); });
			check('又有进度就收起来', await p.seen('bootnote') === 0);
			await p.evaluate(() => __boot.done());
			await p.gone(); await clean(p, 'stuck');
		},
		async calm() {       // 系统设了「减少动态效果」
			const p = await open('load=9000&warm=300', {calm: true});
			for (const t of [1500, 5000, 7000, 8600, 10500]) { await p.at(t); await p.shot('calm_' + t); }
			await p.gone(); await clean(p, 'calm');
		},
	};
	const pick = process.argv.slice(3);
	const todo = Object.entries(cases).filter(([k]) => !pick.length || pick.includes(k));
	await Promise.all(Array.from({length: 5}, async () => { for (let c; (c = todo.shift());) await c[1]().catch(e => check(c[0], false, e.message.slice(0, 300))); }));
	await browser.close(); srv.closeAllConnections(); srv.close();
}

async function engine(dir) {
	const sim = fs.realpathSync(dir), name = 'hub_e01on.html', base = fs.readFileSync(path.join(sim, name), 'utf8');
	const grab = r => { const m = r.exec(base); if (!m) throw Error('模拟包页面里找不到 ' + r); return m[1]; };
	const html = shell().replaceAll('$GODOT_PROJECT_NAME', '超能学院').replaceAll('$GODOT_HEAD_INCLUDE', () => grab(/(<link id="-gd-engine-icon"[\s\S]*?)<\/head>/))
		.replaceAll('$GODOT_URL', 'index.js').replaceAll('$GODOT_CONFIG', () => grab(/const GODOT_CONFIG = (\{.*?\});/)).replaceAll('$GODOT_THREADS_ENABLED', 'false');
	const py = "import runpy,sys,pathlib;ex=runpy.run_path('网页出包/export_web.py');pk='<script>'+pathlib.Path('游戏源码/_tasks/perf_kit/web_gl_patch.js').read_text(encoding='utf8').strip()+'</script>';ex['check_launch'](sys.stdin.read(),sys.argv[1],pk);print('ok')";
	let said = '';
	try { said = execFileSync('python', ['-I', '-B', '-X', 'utf8', '-c', py, name], {cwd: root, input: html, encoding: 'utf8', windowsHide: true}).trim(); } catch (e) { said = String(e.stderr).slice(-400); }
	check('出包脚本认这张页面（check_launch）', said === 'ok', said === 'ok' ? '' : said);
	const mime = {'.html': 'text/html; charset=utf-8', '.wasm': 'application/wasm', '.json': 'application/json', '.js': 'application/javascript', '.png': 'image/png'};
	const [srv, url] = await serve((q, r) => {
		const to = decodeURIComponent(new URL(q.url, 'http://x').pathname);
		if (to === '/' + name) { r.setHeader('content-type', mime['.html']); r.end(html); return; }
		const f = path.resolve(sim, '.' + to);
		if (!f.startsWith(sim + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) { r.writeHead(404); r.end(); return; }
		r.writeHead(200, {'Content-Type': mime[path.extname(f)] || 'application/octet-stream', 'Content-Length': fs.statSync(f).size});
		fs.createReadStream(f).pipe(r);
	});
	const browser = await launch();
	const page = await browser.newPage({viewport: {width: 1280, height: 720}});
	const errors = [], log = [];
	await page.route('**/*', r => r.request().url().startsWith(url + '/') || r.request().url().startsWith('blob:') || r.request().url().startsWith('data:') ? r.continue() : r.abort());
	page.on('pageerror', e => { if (!/Pointer Lock/.test(e.message)) errors.push(e.message.slice(0, 200)); });   // 没人点过屏幕，浏览器不给锁鼠标，正常
	page.on('console', m => { const s = m.text(); if (/SCRIPT ERROR|Uncaught|Aborted\(|\[boot\]/.test(s)) errors.push(s.slice(0, 200)); });
	await page.addInitScript(hook, {spy});
	await page.addInitScript(() => {
		window.__log = []; let last = '', prev = 0; window.__main = [];
		(function f(n) { if (prev && n - prev > 100) __main.push([Math.round(prev), Math.round(n - prev)]); prev = n; requestAnimationFrame(f); })(performance.now());
		addEventListener('DOMContentLoaded', () => new MutationObserver(() => {
			const b = document.getElementById('bootbar'), s = b ? b.getAttribute('aria-valuenow') + ' ' + b.querySelector('.tip').textContent + ' ' + document.getElementById('boot').className : 'gone';
			if (s !== last) { last = s; __log.push([Math.round(performance.now()), s]); if (s.includes('leaving') && window.__worker && !window.__left) window.__left = __gaps(); }
		}).observe(document.body, {childList: true, subtree: true, attributes: true}));
	});
	await page.goto(url + '/' + name);
	const t0 = Date.now();
	let i = 0;
	while (Date.now() - t0 < 170000) {
		if (await page.evaluate(() => !document.getElementById('boot'))) break;
		if (process.argv.includes('--snap')) await page.screenshot({path: path.join(out, 'engine_' + String(i++).padStart(2, '0') + '.jpg'), type: 'jpeg', quality: 80}).catch(() => {});
		await wait(process.argv.includes('--snap') ? 900 : 250);
	}
	const got = await page.evaluate(async () => ({log: __log, main: __main, gaps: await window.__left}));
	await wait(1200);
	await page.screenshot({path: path.join(out, 'engine_game.jpg'), type: 'jpeg', quality: 88});
	for (const [t, s] of got.log.filter((x, k, a) => !k || k === a.length - 1 || x[1].replace(/^\d+/, '') !== a[k - 1][1].replace(/^\d+/, ''))) console.log((t / 1000).toFixed(2) + 's', s);
	const g = (got.gaps || []).map(x => x[1]).sort((a, b) => a - b);
	console.log('页面线程卡住的时段 [起点,毫秒]', JSON.stringify(got.main));
	if (g.length) console.log('画面线程 帧数', g.length, '中位', g[g.length >> 1].toFixed(1), 'p95', g[Math.floor(g.length * .95)].toFixed(1), 'p99', g[Math.floor(g.length * .99)].toFixed(1), '最长', g.at(-1).toFixed(1), '超过 50ms 的', JSON.stringify(got.gaps.filter(x => x[1] > 50).map(x => x.map(Math.round))));
	check('走完并让出画面', got.log.at(-1)?.[1] === 'gone');
	check('没有报错', !errors.length, errors.slice(0, 4).join(' | '));
	check('引擎启动时画面没断', g.length > 100 && g[Math.floor(g.length * .99)] < 50);
	await browser.close(); srv.closeAllConnections(); srv.close();
}
(process.argv[2] === 'engine' ? engine(process.argv[3]) : flow()).then(() => { process.exitCode = bad ? 1 : 0; }, e => { console.error(e); process.exitCode = 1; });

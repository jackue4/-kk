// 镜头走查：1 网页和 Windows 两份算式一致（cam_test.gd）；2 离场时屏里的游戏画面一路变大到原样，不先涨过头再缩；3 镜头不露出底图的边。
//   node _tasks/boot_intro/cam_test.cjs        GODOT 环境变量可以指定引擎
const fs = require('node:fs'), path = require('node:path'), {spawnSync} = require('node:child_process');
const read = f => fs.readFileSync(path.join(__dirname, f), 'utf8'), glsl = read('signal.glsl'), src = read('painter.js');
const T = Object.fromEntries([.../^\/\/@(.*)$/m.exec(glsl)[1].matchAll(/(\w+)=([\d.]+)/g)].map(m => [m[1], +m[2]])), P = /^\/\/#(.*)$/m.exec(glsl)[1].trim().split(/\s+/).map(Number);
const {bootWide, bootCam} = new Function(src.slice(src.indexOf('function bootWide')).replace('%ASPECT%', T.ASPECT) + ';return {bootWide, bootCam}')();
const rows = [], shapes = [390 / 844, .75, 4 / 3, 1.6, 16 / 9, 1266 / 585, 2.2222, 21.5 / 9, 32 / 9];
let bad = 0;
const check = (ok, ...more) => { console.log('[cam]', ok ? 'PASS' : 'FAIL', ...more); if (!ok) bad++; };
for (const asp of shapes) {
	let peak = 0, when = 0, edge = 0;
	for (let i = 0; i <= 200; i++) for (const day of [.3, 1]) {
		const leave = i / 200, cam = bootCam(P, asp, bootWide(T, asp, T.HOME + 1, day, leave, 0), 0, 0), M = cam.inner, B = cam.back;
		const x = X => (M[0] * X + M[2]) / (M[6] * X + M[8]), big = (x(.1) - x(-.1)) / .2;
		if (leave > .28 && big > peak) { peak = big; when = leave; }
		for (const X of [-asp / 2, asp / 2]) for (const Y of [-.5, .5]) {
			const q = B[6] * X + B[7] * Y + B[8], u = (B[0] * X + B[1] * Y + B[2]) / q, v = (B[3] * X + B[4] * Y + B[5]) / q, w = P[6] * u + P[7] * v + P[8];
			const px = (P[0] * u + P[1] * v + P[2]) / w / T.ASPECT, py = (P[3] * u + P[4] * v + P[5]) / w;
			edge = Math.max(edge, -px, px - 1, -py, py - 1);
		}
	}
	check(peak < (asp > 3 ? 1.09 : 1.04) && edge < .012, `比例 ${asp.toFixed(2)}：游戏画面最大到 ${peak.toFixed(3)} 倍（离场 ${when}），底图最多缺 ${(edge * 100).toFixed(1)}%`);
	for (const [clock, day, leave] of [[8.6, 0, -1], [9.4, .1, -1], [10.6, .3, -1], [14.3, .5, -1], [30.7, .9, -1], [30, 1, .05], [30.4, 1, .2], [30.7, 1, .35], [31, 1, .5], [31.2, .8, .65], [31.4, 1, .8], [31.7, 1, .95], [31.8, 1, 1]]) {
		const loopt = (clock - T.AIR) % T.LOOP, w = Math.PI * 2 * loopt / T.LOOP, view = bootWide(T, asp, clock, day, Math.max(0, leave), 0), cam = bootCam(P, asp, view, .0035 * Math.sin(w * 2), .00175 * Math.sin(w * 4));
		rows.push({asp, clock, day, leave, loopt, got: [...cam.back, cam.grain, cam.fit, view.wide]});
	}
}
const out = path.resolve(__dirname, '../../../artifacts/boot-signal/cam.json');
fs.writeFileSync(out, JSON.stringify(rows));
const r = spawnSync(process.env.GODOT || 'D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe', ['--headless', '--path', path.resolve(__dirname, '../..'), '-s', 'res://_tasks/boot_intro/cam_test.gd'], {env: {...process.env, BOOT_CAM: out}, encoding: 'utf8', timeout: 90000});
console.log((r.stdout + r.stderr).split(/\r?\n/).filter(l => /\[cam\]|差 |SCRIPT ERROR|Parse Error/.test(l)).slice(0, 12).join('\n'));
process.exitCode = bad || r.status ? 1 : 0;

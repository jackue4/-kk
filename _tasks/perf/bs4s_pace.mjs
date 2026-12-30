// 核对网页数拍子限帧（scripts/web_frame_policy.gd 的 PACE_JS）：在 60 / 90 / 120 / 144 Hz 屏上限 30 / 60，带抖动和偶发慢帧，
// 看平均帧率和帧间隔，并和引擎自己按时钟限帧的老办法对照。用法（游戏源码/ 下）：node _tasks/perf/bs4s_pace.mjs
import { readFileSync } from "node:fs";
const src = readFileSync("scripts/web_frame_policy.gd", "utf8").replace(/\r/g, "").match(/PACE_JS := """([\s\S]*?)"""/)[1];
let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
function run(hz, cap, engine, late) {
  const win = { requestAnimationFrame: (f) => { win.q.push(f); } }; win.q = [];
  globalThis.window = win;
  if (!engine) (0, eval)(src.replace("%s", String(1000 / cap)));
  const at = []; let target = 0, busyTill = 0;
  function MainLoop_runner(t) {
    const now = t + 0.3 + rnd() * 0.8;                       // 回调比屏幕节拍晚一点点、每次不一样
    win.requestAnimationFrame(MainLoop_runner);
    if (engine) { if (now < target) return; if (now - target > 1000) target = now; target += 1000 / cap; }
    at.push(t); busyTill = now + (late && at.length % 97 === 0 ? 30 : 4);
  }
  win.requestAnimationFrame(MainLoop_runner);
  for (let i = 0; i < hz * 20; i++) {
    const t = 1000 + i * 1000 / hz; if (t < busyTill) continue;    // 上一帧还没做完，这一拍错过
    const q = win.q; win.q = []; q.forEach((f) => f(t));
  }
  const d = at.slice(1).map((t, i) => t - at[i]), avg = d.reduce((a, b) => a + b, 0) / d.length, goal = 1000 / cap;
  return { fps: +(1000 / avg).toFixed(1), off: +(100 * d.filter((x) => Math.abs(x - goal) > 3).length / d.length).toFixed(1), max: +Math.max(...d).toFixed(1) };
}
let bad = 0;
for (const cap of [60, 30]) for (const hz of [60, 90, 120, 144]) for (const late of [false, true]) {
  const a = run(hz, cap, false, late), b = run(hz, cap, true, late), even = hz % cap === 0;
  const ok = Math.abs(a.fps - cap) < (late ? 2.5 : 0.6) && (!even || a.off <= (late ? 3 : 0));
  bad += !ok;
  console.log(`${ok ? "通过" : "不对"} 限 ${cap} · ${hz} Hz${late ? " · 偶发慢帧" : ""}：新 ${a.fps} 帧，偏离 ${a.off}%，最长 ${a.max}｜老 ${b.fps} 帧，偏离 ${b.off}%，最长 ${b.max}`);
}
process.exit(bad ? 1 : 0);

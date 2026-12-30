// PF-182 诊断：显卡每帧真正干了多久。route_probe.py / k20_route.py --gpu 时注入。
// 屏幕锁 60 Hz，帧率顶满时看不出还剩多少显卡余量，调画质要看这个数。
// 有 EXT_disjoint_timer_query_webgl2 就用它（ext = 1，单位毫秒）；没有就用 fence 量「交完命令到显卡做完」，会包含排队，只能当上限看。
(() => {
  const get = HTMLCanvasElement.prototype.getContext, raf = window.requestAnimationFrame.bind(window);
  let gl = null, ext = null, busy = false, draws = 0, dropped = 0;
  const free = [], wait = [], sums = new Map(); let fences = [], fenceMs = [];
  HTMLCanvasElement.prototype.getContext = function (...a) {
    const c = get.apply(this, a);
    if (c && a[0] === 'webgl2' && !gl) { gl = c; ext = c.getExtension('EXT_disjoint_timer_query_webgl2'); }
    return c;
  };
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  for (const k of ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced']) { const o = P[k]; P[k] = function (...a) { draws++; return o.apply(this, a); }; }
  const collect = () => {
    if (ext) {
      const bad = gl.getParameter(ext.GPU_DISJOINT_EXT);
      while (wait.length && (bad || gl.getQueryParameter(wait[0][0], gl.QUERY_RESULT_AVAILABLE))) {
        const [q, t] = wait.shift();
        if (bad) dropped++; else sums.set(t, (sums.get(t) || 0) + gl.getQueryParameter(q, gl.QUERY_RESULT) / 1e6);
        free.push(q);
      }
    } else while (fences.length && gl.getSyncParameter(fences[0][0], gl.SYNC_STATUS) === gl.SIGNALED) { const [s, t] = fences.shift(); fenceMs.push(performance.now() - t); gl.deleteSync(s); }
  };
  window.requestAnimationFrame = (cb) => raf((t) => {
    if (!gl || busy || gl.isContextLost()) return cb(t);
    collect(); busy = true; draws = 0;
    let q = null;
    if (ext && wait.length < 12) { q = free.pop() || gl.createQuery(); gl.beginQuery(ext.TIME_ELAPSED_EXT, q); }
    try { cb(t); } finally {
      busy = false;
      if (q) { gl.endQuery(ext.TIME_ELAPSED_EXT); if (draws) wait.push([q, t]); else { free.push(q); } }
      else if (!ext && draws && fences.length < 6) { fences.push([gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0), performance.now()]); gl.flush(); }
    }
  });
  if (!('requestAnimationFrame' in window)) return;
  setInterval(() => { if (gl && !ext) collect(); }, 1);
  window.__glGpu = () => {
    const v = (ext ? [...sums.values()] : fenceMs).sort((x, y) => x - y), at = (k) => v.length ? Math.round(v[Math.min(v.length - 1, Math.floor(v.length * k))] * 10) / 10 : null;
    const out = { ext: ext ? 1 : 0, n: v.length, p50: at(0.5), p95: at(0.95), max: at(1), dropped };
    sums.clear(); fenceMs = []; dropped = 0; return out;
  };
})();

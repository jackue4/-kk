// PF-182 诊断：状态去重补丁在同一次运行里每 12 帧开关一次，成对比每帧耗时，手机温度和场景变化对两边一样。route_probe.py / k20_route.py --glab 时注入。
// 站点要用 gl_ab_site.py 处理过（index.js 里多一个作废账目的入口）。每段读数附 gl_ab：开 / 关各多少帧、主循环毫秒、整帧毫秒（各去掉切换后头两帧和长帧）。
// 两种状态都多过一层函数，所以量到的是差值，不是补丁自己的绝对开销。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  let on = true, flip = () => {}, ready = false;
  const start = (gl) => {
    if (!gl.__reset) { console.error('[perf] 站点没经过 gl_ab_site.py，开关对照没装上'); return; }
    const vaos = [], texs = [], progs = [];
    const made = (k, list) => { const f = gl[k]; gl[k] = function () { const o = f.call(gl); if (o) list.push(new WeakRef(o)); return o; }; };
    const keep = {};
    for (const k of Object.keys(gl)) if (typeof gl[k] === 'function' && typeof P[k] === 'function') keep[k] = gl[k];
    for (const k in keep) {
      const a = keep[k], b = P[k], n = b.length;
      // 参数个数固定的直接转，传数据那几个有好几种写法，照原样转
      if (/^(tex|compressed|copyTex|buffer|getBuffer|getTex|clear|read)/.test(k)) gl[k] = function () { return (on ? a : b).apply(gl, arguments); };
      else if (/^uniform.*v$/.test(k)) gl[k] = (l, x, y, z, w) => { if (l) (on ? a : b).call(gl, l, x, y, z, w); };
      else if (n < 2) gl[k] = (x) => (on ? a : b).call(gl, x);
      else if (n < 4) gl[k] = (x, y, z) => (on ? a : b).call(gl, x, y, z);
      else gl[k] = (x, y, z, w, u, v) => (on ? a : b).call(gl, x, y, z, w, u, v);
    }
    made('createVertexArray', vaos); made('createTexture', texs); made('createProgram', progs);
    const each = (list, f) => { let j = 0; for (const r of list) { const o = r.deref(); if (o) { f(o); list[j++] = r; } } list.length = j; };
    const q = (n) => P.getParameter.call(gl, n);
    flip = () => {
      if (on) { keep.getParameter(34016); on = false; return; }
      // 关着的时候账目没人记，全部作废再打开
      each(vaos, (o) => { o.__s = undefined; }); each(texs, (o) => { o.__p = undefined; }); each(progs, (o) => { o.__ep = (o.__ep || 1) + 1; });
      gl.__reset(q(34229), q(34964), q(35368), q(34016) - 33984, q(35725)); on = true;
    };
    ready = true;
    console.log('[perf] 状态去重开关对照已装');
  };
  const make = P.createShader;
  P.createShader = function (type) { P.createShader = make; start(this); return make.call(this, type); };
  const T = { on: [0, 0, 0, []], off: [0, 0, 0, []] };
  let last = -1, begin = 0, busy = 0, n = 0;
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => raf((ts) => {
    const t = performance.now();
    if (ts !== last) {
      if (last >= 0 && ready) {
        const wall = t - begin, s = on ? T.on : T.off;
        if (n % 12 >= 2 && wall < 70) { s[0]++; s[1] += busy; s[2] += wall; s[3].push(busy); }
        if (++n % 12 === 0) flip();
      }
      last = ts; begin = performance.now(); busy = 0;
      const t1 = performance.now(); try { f(ts); } finally { busy += performance.now() - t1; }
      return;
    }
    try { f(ts); } finally { busy += performance.now() - t; }
  });
  window.__glAB = () => {
    const out = {};
    for (const k in T) { const s = T[k], v = s[3].sort((a, b) => a - b), m = s[1] / Math.max(s[0], 1);
      out[k] = { n: s[0], raf: +m.toFixed(3), mid: +(v[v.length >> 1] || 0).toFixed(2), sd: +Math.sqrt(v.reduce((a, x) => a + (x - m) * (x - m), 0) / Math.max(v.length, 1)).toFixed(2), wall: +(s[2] / Math.max(s[0], 1)).toFixed(3) };
      s[0] = s[1] = s[2] = 0; s[3] = []; }
    return out;
  };
})();

// 诊断：浏览器自己的动画帧节拍、引擎每次真出画面的间隔，和真实内核版本（系统浏览器的标识会写旧版本号）。k20_route.py --inject= 时注入。
// 每段附 js_ms.beat = {vs: 动画帧间隔直方图, fr: 出画间隔直方图, busy: 主循环占时直方图}，单位毫秒取整。
(() => {
  const vs = {}, fr = {}, busy = {}, add = (h, v) => { const k = Math.min(Math.round(v), 99); h[k] = (h[k] || 0) + 1; };
  const raf = window.requestAnimationFrame.bind(window);
  let last = 0, tick = (t) => { if (last) add(vs, t - last); last = t; raf(tick); };
  raf(tick);
  const P = WebGL2RenderingContext.prototype, de = P.drawElements, dei = P.drawElementsInstanced, bf = P.bindFramebuffer;
  let drew = false;
  P.bindFramebuffer = function (a, b) { drew = true; return bf.call(this, a, b); };
  let lastDraw = 0;
  window.requestAnimationFrame = (f) => raf((t) => {
    drew = false; const a = performance.now();
    try { return f(t); } finally { if (drew) { const n = performance.now(); add(busy, n - a); if (lastDraw) add(fr, a - lastDraw); lastDraw = a; } }
  });
  setTimeout(() => {
  const has = { hasOwn93: !!Object.__nativeHasOwn, findLast97: !![].findLast, clone98: typeof structuredClone, sort110: !![].toSorted, setUnion122: !!(Set.prototype.union), promiseTry128: !!Promise.try, isErr134: !!Error.isError };
  console.log('[perf] 内核探测 ' + JSON.stringify(has));
  const c = document.createElement('canvas').getContext('webgl2');
  if (c) { const i = c.getExtension('WEBGL_debug_renderer_info'); console.log('[perf] 显卡 ' + (i ? c.getParameter(i.UNMASKED_RENDERER_WEBGL) : c.getParameter(c.RENDERER)) + ' ｜ ' + c.getSupportedExtensions().join(' ')); c.getExtension('WEBGL_lose_context').loseContext(); }
  }, 3000);
  const wrap = () => { const f = window.__jsTime; window.__jsTime = () => { const o = f ? f() : {}; o.beat = { vs: { ...vs }, fr: { ...fr }, busy: { ...busy } }; for (const h of [vs, fr, busy]) for (const k in h) delete h[k]; return o; }; };
  setTimeout(wrap, 0);
})();

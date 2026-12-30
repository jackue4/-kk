// PF-182 诊断：显卡缓冲涨在哪一帧。route_probe.py / k20_route.py --glbuf 时注入。
// 兼容渲染器每画一遍 2D 画布就占一块合批缓冲（item_buffer_size 2048 项 = 256 KB），画完放一个 fence；排到的下一块还没被显卡用完时就再新开一块，不回收。
// 每段读数上报时附 gl_buf：live = 现有大块缓冲数，added = 本段新开几块，fence_p50 / fence_max = 每帧画了几遍画布，grow = 新开的那些帧 [第几帧, 画布遍数, 新开几块, 建新画布目标几个]。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  let live = 0, added = 0, n = 0, fence = 0, fresh = 0, fbo = 0, fences = [], grow = [];
  const big = new WeakSet(); let bound = null;
  const wrap = (k, f) => { const o = P[k]; P[k] = function (...a) { f(a); return o.apply(this, a); }; };
  wrap('bindBuffer', (a) => { if (a[0] === 34962) bound = a[1]; });
  wrap('bufferData', (a) => {
    const size = typeof a[1] === 'number' ? a[1] : a[1] ? (a[4] || a[1].length) * (a[1].BYTES_PER_ELEMENT || 1) : 0;
    if (a[0] === 34962 && size === 262144 && bound && !big.has(bound)) { big.add(bound); live++; added++; fresh++; }
  });
  wrap('deleteBuffer', (a) => { if (a[0] && big.has(a[0])) live--; });
  wrap('fenceSync', () => { fence++; });
  wrap('createFramebuffer', () => { fbo++; });
  const tick = () => {
    n++; fences.push(fence);
    if (fresh && grow.length < 60) grow.push([n, fence, fresh, fbo]);
    fence = fresh = fbo = 0; requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
  window.__glBuf = () => {
    const s = fences.slice().sort((x, y) => x - y);
    const out = { live, added, frames: n, fence_p50: s[s.length >> 1], fence_max: s[s.length - 1], grow };
    fences = []; grow = []; added = 0; n = 0;
    return out;
  };
})();

// PF-182 诊断：主线程的时间按入口拆开。k20_route.py / route_probe.py --jstime 时注入，只包了几个回调，开销可以忽略。
// 每段读数上报时附 js_ms：每帧平均毫秒，raf = 游戏主循环，audio = 声音混音，ws = 网络消息，timer = 定时器，rest = 剩下的（浏览器自己的排版提交、垃圾回收和空闲）。
(() => {
  const sum = { raf: 0, audio: 0, ws: 0, timer: 0 }, cnt = { raf: 0, audio: 0, ws: 0, timer: 0 };
  let t0 = performance.now(), depth = 0;
  const time = (key, fn) => typeof fn !== 'function' ? fn : function (...a) {
    if (depth) return fn.apply(this, a);
    depth++; const t = performance.now();
    try { return fn.apply(this, a); } finally { sum[key] += performance.now() - t; cnt[key]++; depth--; }
  };
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => raf(time('raf', f));
  const st = window.setTimeout.bind(window), si = window.setInterval.bind(window);
  window.setTimeout = (f, ...r) => st(time('timer', f), ...r);
  window.setInterval = (f, ...r) => si(time('timer', f), ...r);
  const prop = (proto, key) => {
    const d = Object.getOwnPropertyDescriptor(proto, 'onmessage');
    if (d && d.set) Object.defineProperty(proto, 'onmessage', { ...d, set(f) { d.set.call(this, time(key, f)); } });
    const add = proto.addEventListener;
    proto.addEventListener = function (n, f, ...r) { return add.call(this, n, n === 'message' ? time(key, f) : f, ...r); };
  };
  prop(MessagePort.prototype, 'audio');
  prop(WebSocket.prototype, 'ws');
  if (window.ScriptProcessorNode) { const d = Object.getOwnPropertyDescriptor(ScriptProcessorNode.prototype, 'onaudioprocess'); if (d) Object.defineProperty(ScriptProcessorNode.prototype, 'onaudioprocess', { ...d, set(f) { d.set.call(this, time('audio', f)); } }); }
  window.__jsTime = () => {
    const now = performance.now(), wall = now - t0, n = Math.max(cnt.raf, 1), r = (v) => Math.round(v / n * 100) / 100;
    const out = { frames: cnt.raf, wall: r(wall), raf: r(sum.raf), audio: r(sum.audio), ws: r(sum.ws), timer: r(sum.timer), rest: r(wall - sum.raf - sum.audio - sum.ws - sum.timer), n_audio: cnt.audio, n_ws: cnt.ws };
    for (const k in sum) sum[k] = cnt[k] = 0;
    t0 = now;
    return out;
  };
})();

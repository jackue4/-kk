// PF-182 诊断：每帧发了多少 WebGL 调用，其中多少是把同一个状态又设了一遍。route_probe.py / k20_route.py --glcount 时注入。
// 每段读数上报时附 gl_calls：[接口, 每帧次数, 每帧重复次数]。包了每一次调用，这一轮的帧率不能当成绩。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  const cnt = new Map(), dup = new Map();
  let frames = 0, prog = null, vao = null, unit = 33984;
  const state = new Map(), perProg = new WeakMap(), perVao = new WeakMap(), none = {}, elem = new WeakMap();
  const of = (wm, k) => { k = k || none; let m = wm.get(k); if (!m) wm.set(k, m = new Map()); return m; };
  const same = (m, k, v) => {
    const o = m.get(k);
    if (o && o.length === v.length && v.every((x, i) => x === o[i])) return true;
    m.set(k, v); return false;
  };
  const flat = (a) => { const o = []; for (const x of a) if (x && x.BYTES_PER_ELEMENT) o.push('#'); else o.push(x); return o; };
  // 数组参数按 (数据, 起点, 个数) 取出真正的值来比
  const vec = (a, n) => { const d = a[a.length > 3 ? a.length - 3 : a.length - 1]; const s = a.length > 3 ? a[a.length - 2] : 0, c = a.length > 3 ? a[a.length - 1] : d.length; return Array.from(d.subarray ? d.subarray(s, s + (c || d.length - s)) : d); };
  const check = {
    useProgram: (a) => { const r = prog === a[0]; prog = a[0]; return r; },
    bindVertexArray: (a) => { const r = vao === a[0]; vao = a[0]; return r; },
    activeTexture: (a) => { const r = unit === a[0]; unit = a[0]; return r; },
    bindTexture: (a) => same(state, 'tex' + unit + '/' + a[0], [a[1]]),
    bindBuffer: (a) => a[0] === 34963 ? same(of(perVao, vao), 'elem', [a[1]]) : same(state, 'buf' + a[0], [a[1]]),
    bindBufferBase: (a) => { state.set('buf' + a[0], [a[2]]); return same(state, 'ubo' + a[0] + '/' + a[1], [a[2]]); },
    bindBufferRange: (a) => { state.set('buf' + a[0], [a[2]]); return same(state, 'ubo' + a[0] + '/' + a[1], a.slice(2)); },
    bindFramebuffer: (a) => { if (a[0] === 36160) { state.set('fb36009', [a[1]]); state.set('fb36008', [a[1]]); } return same(state, 'fb' + a[0], [a[1]]); },
    enable: (a) => same(state, 'cap' + a[0], [1]), disable: (a) => same(state, 'cap' + a[0], [0]),
    enableVertexAttribArray: (a) => same(of(perVao, vao), 'on' + a[0], [1]), disableVertexAttribArray: (a) => same(of(perVao, vao), 'on' + a[0], [0]),
    vertexAttribDivisor: (a) => same(of(perVao, vao), 'div' + a[0], [a[1]]),
    vertexAttribPointer: (a) => same(of(perVao, vao), 'ptr' + a[0], [...a.slice(1), (state.get('buf34962') || [])[0]]),
    vertexAttribIPointer: (a) => same(of(perVao, vao), 'ptr' + a[0], [...a.slice(1), (state.get('buf34962') || [])[0]]),
  };
  for (const k of ['blendFunc', 'blendFuncSeparate', 'blendEquation', 'blendEquationSeparate', 'depthMask', 'depthFunc', 'colorMask', 'cullFace', 'frontFace', 'viewport', 'scissor',
    'polygonOffset', 'clearColor', 'clearDepth', 'stencilMask']) check[k] = (a) => same(state, k, a.slice());
  for (const k of ['vertexAttrib4f', 'vertexAttribI4ui']) check[k] = (a) => same(state, 'va' + a[0], a.slice(1));
  for (const k of Object.getOwnPropertyNames(P)) if (/^uniform[1-4]/.test(k)) check[k] = /v$/.test(k) ? ((a) => a[0] ? same(of(perProg, prog), a[0], vec(a.slice(1))) : true) : ((a) => a[0] ? same(of(perProg, prog), a[0], a.slice(1)) : true);
    else if (/^uniformMatrix/.test(k)) check[k] = (a) => a[0] ? same(of(perProg, prog), a[0], vec(a.slice(2))) : true;
  for (const k of Object.getOwnPropertyNames(P)) {
    const d = Object.getOwnPropertyDescriptor(P, k);
    if (typeof d.value !== 'function' || k === 'constructor') continue;
    const old = d.value, f = check[k];
    P[k] = function (...a) {
      cnt.set(k, (cnt.get(k) || 0) + 1);
      if (f && f(a)) dup.set(k, (dup.get(k) || 0) + 1);
      return old.apply(this, a);
    };
  }
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => raf((t) => { frames++; f(t); });
  window.__glCount = () => {
    const n = Math.max(frames, 1), r = (v) => Math.round((v || 0) / n * 10) / 10;
    const rows = [...cnt].map(([k, v]) => [k, r(v), r(dup.get(k))]).sort((x, y) => y[1] - x[1]).slice(0, 40);
    let all = 0, two = 0; for (const [k, v] of cnt) { all += v; two += dup.get(k) || 0; }
    cnt.clear(); dup.clear(); frames = 0;
    return { frames: n, all: r(all), dup: r(two), rows };
  };
})();

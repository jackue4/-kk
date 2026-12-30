// PF-182 核对：状态去重补丁（网页出包/patch_gl_keep.py）有没有漏设。route_probe.py / k20_route.py --glkeep 时注入。
// 在补丁外面再包一层，记下游戏要求的状态；抽样在绘制后绕过补丁直接问浏览器真实状态，逐项比。每段读数附 gl_keep：核对次数、比过的项数、不一致清单。
// 问状态要等显卡进程，这一轮帧率不能当成绩。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  const bad = new Map(); let checks = 0, items = 0, draws = 0, every = 97;
  const start = (gl) => {
    const S = { prog: undefined, vao: undefined, unit: 0, tex: new Map(), par: new WeakMap(), cap: new Map(), blend: null, eq: null, ubo: new Map(), ab: undefined, ub: undefined };
    const V = new WeakMap(), none = {}, U = new WeakMap(), zero = [0, 0, 0, 0];
    const vs = () => { const k = S.vao || none; let v = V.get(k); if (!v) V.set(k, v = { el: undefined, at: new Map() }); return v; };
    const at = (i) => { const m = vs().at; let a = m.get(i); if (!a) m.set(i, a = {}); return a; };
    const us = () => { let m = U.get(S.prog); if (!m) U.set(S.prog, m = new Map()); return m; };
    const on = (k, f) => { const old = gl[k]; gl[k] = function (...a) { f(a); return old.apply(this, a); }; };
    on('useProgram', (a) => { S.prog = a[0] || null; });
    on('linkProgram', (a) => { U.delete(a[0]); });
    on('bindVertexArray', (a) => { S.vao = a[0] || null; });
    on('deleteVertexArray', (a) => { if (a[0] && a[0] === S.vao) S.vao = null; });
    on('activeTexture', (a) => { S.unit = a[0] - 33984; });
    on('bindTexture', (a) => { S.tex.set(S.unit + '/' + a[0], a[1] || null); });
    on('deleteTexture', (a) => { for (const [k, v] of S.tex) if (v === a[0]) S.tex.set(k, null); });
    for (const k of ['texParameteri', 'texParameterf']) on(k, (a) => { const t = S.tex.get(S.unit + '/' + a[0]); if (t) { let m = S.par.get(t); if (!m) S.par.set(t, m = new Map()); m.set(a[1], a[2]); } });
    on('enable', (a) => S.cap.set(a[0], true)); on('disable', (a) => S.cap.set(a[0], false));
    on('blendFuncSeparate', (a) => { S.blend = a.slice(); }); on('blendFunc', (a) => { S.blend = [a[0], a[1], a[0], a[1]]; });
    on('blendEquation', (a) => { S.eq = [a[0], a[0]]; }); on('blendEquationSeparate', (a) => { S.eq = a.slice(); });
    on('bindBuffer', (a) => { if (a[0] === 34962) S.ab = a[1] || null; else if (a[0] === 35345) S.ub = a[1] || null; else if (a[0] === 34963) vs().el = a[1] || null; });
    on('bindBufferBase', (a) => { if (a[0] === 35345) { S.ub = a[2] || null; S.ubo.set(a[1], [a[2] || null, 0, 0]); } });
    on('bindBufferRange', (a) => { if (a[0] === 35345) { S.ub = a[2] || null; S.ubo.set(a[1], [a[2] || null, a[3], a[4]]); } });
    on('deleteBuffer', (a) => { const b = a[0]; if (!b) return; if (S.ab === b) S.ab = null; if (S.ub === b) S.ub = null; for (const [k, v] of S.ubo) if (v[0] === b) S.ubo.delete(k);
      const v = vs(); if (v.el === b) v.el = null; for (const x of v.at.values()) if (x.p && x.p[0] === b) delete x.p; });
    on('enableVertexAttribArray', (a) => { at(a[0]).on = true; }); on('disableVertexAttribArray', (a) => { at(a[0]).on = false; });
    on('vertexAttribDivisor', (a) => { at(a[0]).div = a[1]; });
    on('vertexAttribPointer', (a) => { at(a[0]).p = [S.ab, a[1], a[2], !!a[3], a[4], a[5], false]; });
    on('vertexAttribIPointer', (a) => { at(a[0]).p = [S.ab, a[1], a[2], false, a[3], a[4], true]; });
    for (const k in gl) {
      if (!/^uniform([1-4]|Matrix)/.test(k)) continue;
      const mat = /Matrix/.test(k), vec = mat || /v$/.test(k), size = mat ? { 2: 4, 3: 9, 4: 16 }[k[13]] : +k[7];
      on(k, (a) => {
        if (!a[0] || !S.prog) return;
        if (!vec) { us().set(a[0], /ui$/.test(k) ? a.slice(1, 1 + size).map((x) => x >>> 0) : a.slice(1, 1 + size)); return; }
        const d = a[mat ? 2 : 1], from = a[mat ? 3 : 2] || 0, n = a[mat ? 4 : 3] || d.length - from;
        // 成组写的数组只核对首项，同一个着色器先前按单项记的都不再算数
        if (n > size) U.set(S.prog, new Map());
        if (!(mat && a[1])) us().set(a[0], Array.from(d.subarray ? d.subarray(from, from + size) : d.slice(from, from + size)));
      });
    }
    const cmp = (name, want, got) => { items++; const same = want === got || (typeof want === 'number' && typeof got === 'number' && (Math.fround(want) === Math.fround(got) || (want !== want && got !== got)));
      if (!same) { const w = bad.get(name) || [0, String(want), String(got)]; w[0]++; bad.set(name, w); } };
    const q = (n, ...a) => P[n].apply(gl, a);
    const verify = () => {
      checks++;
      if (S.prog !== undefined) cmp('着色器', S.prog, q('getParameter', 35725));
      if (S.vao !== undefined) cmp('顶点布局', S.vao, q('getParameter', 34229));
      if (S.ab !== undefined) cmp('顶点缓冲', S.ab, q('getParameter', 34964));
      if (S.ub !== undefined) cmp('参数缓冲', S.ub, q('getParameter', 35368));
      const v = vs();
      if (v.el !== undefined) cmp('索引缓冲', v.el, q('getParameter', 34965));
      for (const [i, a] of v.at) {
        if (a.on !== undefined) cmp('属性开关', a.on, q('getVertexAttrib', i, 34338));
        if (a.div !== undefined) cmp('属性步进', a.div, q('getVertexAttrib', i, 35070));
        if (a.p) {
          cmp('属性缓冲', a.p[0], q('getVertexAttrib', i, 34975)); cmp('属性个数', a.p[1], q('getVertexAttrib', i, 34339)); cmp('属性类型', a.p[2], q('getVertexAttrib', i, 34341));
          cmp('属性归一', a.p[3], q('getVertexAttrib', i, 34922)); cmp('属性间隔', a.p[4], q('getVertexAttrib', i, 34340)); cmp('属性整数', a.p[6], q('getVertexAttrib', i, 35069));
          cmp('属性起点', a.p[5], q('getVertexAttribOffset', i, 34373));
        }
      }
      const unit = q('getParameter', 34016), name = { 3553: 32873, 35866: 35869, 34067: 34068, 32879: 32874 };
      for (const [k, t] of S.tex) {
        const [u, target] = k.split('/').map(Number);
        q('activeTexture', 33984 + u);
        cmp('贴图', t, q('getParameter', name[target]));
        const m = t && S.par.get(t);
        if (m) for (const [p, x] of m) if (p !== 34046) cmp('贴图参数 ' + p, x, q('getTexParameter', target, p));
      }
      q('activeTexture', unit);
      for (const [c, x] of S.cap) cmp('开关 ' + c, x, q('isEnabled', c));
      if (S.blend) [32969, 32968, 32971, 32970].forEach((p, i) => cmp('混合', S.blend[i], q('getParameter', p)));
      if (S.eq) [32777, 34877].forEach((p, i) => cmp('混合式', S.eq[i], q('getParameter', p)));
      for (const [i, b] of S.ubo) { cmp('参数块缓冲', b[0], q('getIndexedParameter', 35368, i)); if (b[2]) { cmp('参数块起点', b[1], q('getIndexedParameter', 35369, i)); cmp('参数块大小', b[2], q('getIndexedParameter', 35370, i)); } }
      if (S.prog && U.get(S.prog)) for (const [l, w] of U.get(S.prog)) {
        if (!(l instanceof WebGLUniformLocation)) { cmp('位置对象不对 ' + Object.prototype.toString.call(l) + typeof l, 1, 0); continue; }
        const g = q('getUniform', S.prog, l), got = g !== null && typeof g === 'object' ? Array.from(g) : [g];
        w.forEach((x, i) => cmp('着色器参数', typeof got[i] === 'boolean' ? !!x : x, got[i]));
      }
      const e = q('getError'); if (e) { const w = bad.get('报错') || [0, '0', String(e)]; w[0]++; bad.set('报错', w); }
    };
    for (const k of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced']) {
      const old = gl[k];
      gl[k] = function (...a) { old.apply(this, a); if (++draws % every === 0) verify(); };
    }
    console.log('[perf] 状态核对已接上，补丁' + (Object.prototype.hasOwnProperty.call(gl, 'getParameter') ? '在' : '不在'));
  };
  // 要夹在两层中间：去重补丁在建上下文时装，后台编译补丁在建第一个着色器时才装（它会跳过没编好的绘制，套在它外面会误报）。
  // 所以抢在它前面接手第一次 createShader。
  const make = P.createShader;
  P.createShader = function (type) { P.createShader = make; start(this); return make.call(this, type); };
  window.__glKeepCheck = () => { const out = { checks, items, draws, bad: [...bad].map(([k, v]) => [k, ...v]) }; checks = items = draws = 0; bad.clear(); return out; };
})();

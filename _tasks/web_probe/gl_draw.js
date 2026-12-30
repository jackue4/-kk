// PF-182 诊断：显卡驱动崩在某次绘制里时，找出是哪一次。k20_route.py --gldraw 时注入，不影响正式包。
// 每种「着色器 + 顶点布局」第一次绘制前先同步报给电脑，画完马上查一次错误逼显卡执行。最后报的那条就是崩的那次。这一轮不看帧率。
(() => {
  const P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P) return;
  const ids = new WeakMap(), info = new Map(), seen = new Set();
  let next = 1, prog = null, vao = null, n = 0;
  // 开机和大厅不记，看到涩谷地面的着色器才开始；红绿灯出现后每一次绘制都记，连同绑着的贴图。
  let stage = 0;
  const tex = new Map(), bound = {};
  const id = (o) => { if (!o) return 0; if (!ids.has(o)) ids.set(o, next++); return ids.get(o); };
  const send = (o) => { const x = new XMLHttpRequest(); x.open('POST', '/glmark', false); x.send(JSON.stringify(o)); };
  const hook = (name, fn) => { const old = P[name]; P[name] = function (...a) { fn(a); return old.apply(this, a); }; };
  hook('useProgram', (a) => { prog = a[0]; });
  hook('bindVertexArray', (a) => { vao = a[0]; });
  hook('bindTexture', (a) => { bound[a[0]] = a[1]; });
  const face = (t) => (t >= 34069 && t <= 34074 ? 34067 : t);
  for (const k of ['texImage2D', 'texStorage2D', 'texStorage3D', 'texImage3D', 'compressedTexImage2D', 'compressedTexImage3D', 'copyTexImage2D'])
    hook(k, (a) => { const t = bound[face(a[0])]; if (t) { const r = tex.get(id(t)) || []; if (r.length < 14) r.push([k, a[0], ...a.slice(1, 7).map((x) => (typeof x === 'number' ? x : '-'))].join(' ')); tex.set(id(t), r); } });
  hook('deleteTexture', (a) => { if (a[0]) tex.set(id(a[0]), [...(tex.get(id(a[0])) || []), '已删']); });
  const told = new Set();
  const units = (gl, p) => {
    const out = [], old = gl.getParameter(34016);
    for (const x of about(gl, p).s.split(',').filter(Boolean)) {
      const [name, type] = x.split(':'), u = gl.getUniform(p, gl.getUniformLocation(p, name));
      gl.activeTexture(33984 + u);
      const t = gl.getParameter({ 35678: 32873, 35682: 32873, 35680: 34068, 36293: 34068, 36289: 35869, 36298: 32873, 36306: 32873, 35679: 32874 }[type] || 32873);
      const i = id(t);
      out.push(name + '@' + u + '=' + i + (told.has(i) ? '' : '(' + (tex.get(i) || ['没记到']).slice(0, 4).join(' | ') + ')'));
      told.add(i);
    }
    gl.activeTexture(old);
    return out;
  };
  // 把着色器原文、顶点属性和参数块大小带回来，另做小页面在手机上几秒一轮地重放
  const dump = (gl, p) => send({ dump: about(gl, p).u.slice(0, 40), src: gl.getAttachedShaders(p).map((x) => gl.getShaderSource(x)),
    attribs: Array.from({ length: gl.getProgramParameter(p, 35721) }, (_, i) => { const x = gl.getActiveAttrib(p, i), l = gl.getAttribLocation(p, x.name); return [x.name, x.type, l, gl.getVertexAttrib(l, 34338), Array.from(gl.getVertexAttrib(l, 34342))]; }),
    state: [2884, 2929, 3042, 3089, 32823, 2960, 32926].map((x) => [x, gl.isEnabled(x)]), fbo: [36064, 36096].map((x) => { try { return gl.getFramebufferAttachmentParameter(36160, x, 36048); } catch (e) { return String(e); } }) });
  const about = (gl, p) => {
    if (!info.has(p)) {
      const u = [], s = [];
      for (let i = 0, c = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS); i < c; i++) {
        const x = gl.getActiveUniform(p, i);
        if (/^m_/.test(x.name)) u.push(x.name);
        if (/sampler/i.test(x.name) || [35678, 35679, 35680, 35682, 36289, 36298, 36306, 36293].includes(x.type)) s.push(x.name + ':' + x.type);
      }
      info.set(p, { u: u.slice(0, 24).join(','), s: s.join(',') });
    }
    return info.get(p);
  };
  for (const name of ['drawElements', 'drawElementsInstanced', 'drawArrays', 'drawArraysInstanced']) {
    const old = P[name];
    P[name] = function (...a) {
      const inst = name.endsWith('Instanced') ? a[a.length - 1] : 0;
      if (!stage && prog && about(this, prog).u.includes('m_hr_gnd_on')) { stage = 1; dump(this, prog); }
      if (stage === 1 && about(this, prog).u.startsWith('m_cel_band,m_state')) { stage = 2; dump(this, prog); }
      if (!stage) return old.apply(this, a);
      if (stage === 2 && n < 6000) {
        send({ n: ++n, t: Math.round(performance.now()), name, a, prog: id(prog), vao: id(vao), fb: id(this.getParameter(36006)), units: units(this, prog), u: about(this, prog).u.slice(0, 60) });
        const r = old.apply(this, a), e = this.getError();
        if (e) send({ n, err: e });
        return r;
      }
      const key = name + id(prog) + '/' + id(vao) + '/' + (inst > 0 ? 1 : 0);
      if (seen.has(key)) return old.apply(this, a);
      seen.add(key);
      const at = [];
      for (let i = 0; i < 16; i++) {
        if (!this.getVertexAttrib(i, 34338)) continue;
        at.push([i, this.getVertexAttrib(i, 34339), this.getVertexAttrib(i, 34341), this.getVertexAttrib(i, 34340), this.getVertexAttribOffset(i, 34373), this.getVertexAttrib(i, 35070), id(this.getVertexAttrib(i, 34975))].join(':'));
      }
      const e0 = this.getError();
      send({ n: ++n, t: Math.round(performance.now()), name, a, prog: id(prog), vao: id(vao), at, fb: id(this.getParameter(36006)), e0, ...about(this, prog) });
      const r = old.apply(this, a);
      const e = this.getError();
      if (e) send({ n, err: e });
      return r;
    };
  }
})();

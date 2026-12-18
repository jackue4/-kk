// PK-01 网页 WebGL 补丁（2026-12-11）。任何关卡自动生效，游戏代码不用管；地址后面加 ?nopk 就不装（对照用）。
// 源文件是这个；改完跑 `python -I _tasks/perf_kit/web/build.py`，它压成一行写进 export_presets.cfg 的 head_include（和 web_gl_patch.js）。
//
// ① 引擎每帧末尾同步问一次「裁剪开着没」（emscripten blitOffscreenFramebuffer）→ 主线程干等显卡进程。这里自己记着，不问。
// ② 着色器：引擎每个着色器一建好就先干等着编 4 个默认版本（几乎从来不画：涩谷一趟 785 个程序里 521 个没画过，占了开机现编时间的四分之三），
//    真用到时再干等着编一个特化版本（带光照的一个 0.2~2.7 秒 = 打起来卡一下）。这里改成：
//      · 场景材质的程序先只记账、不编（引擎问「编好没」就说好了，问有哪些 uniform 就从源码里找）；
//      · 引擎第二次绑它（= 真要画了）才交给浏览器后台并行编（KHR_parallel_shader_compile），没编好之前跳过它的绘制，主线程不等；
//      · 编好了下一次绑它时补上引擎当初设的贴图单元 / uniform 块。
//    只管场景材质（scene.glsl）；界面、天空、粒子计算、后处理照旧当场编。画到「不像主画面」的缓冲里（烘小地图 / 图标只画一帧）照旧当场等它编好。
//    ?pkcheck = 校对上面从源码里找的 uniform 有没有漏（漏了报 console.error）。
//    window.__pkGL.n() = 还有几个在编：载入幕布后面等它归零再亮场（scripts/perf_kit/pk_gl.gd）。
(function () {
  'use strict';
  var P = window.WebGL2RenderingContext && WebGL2RenderingContext.prototype;
  if (!P || P.__pk || /[?&]nopk\b/.test(location.search)) return;
  P.__pk = 1;
  var o = {};
  function keep(n) { o[n] = P[n]; return o[n]; }

  // ---------- ① 裁剪开关 ----------
  var SC = 0x0C11;
  keep('getParameter'); keep('enable'); keep('disable');
  P.enable = function (c) { if (c === SC) this.__sc = true; o.enable.call(this, c); };
  P.disable = function (c) { if (c === SC) this.__sc = false; o.disable.call(this, c); };
  P.getParameter = function (n) { return n === SC ? !!this.__sc : o.getParameter.call(this, n); };

  // ---------- ② 着色器 ----------
  var LINK = 0x8B82, COMP = 0x8B81, DONE = 0x91B1, NUNI = 0x8B86, INVALID = 0xFFFFFFFF, CHECK = /[?&]pkcheck\b/.test(location.search);
  var gl = null, ext = null, cur = null, skip = false, pend = [], groups = new Map(), vw = 0, vh = 0, mainv = true;
  var st = window.__pkGL = {
    made: 0, issued: 0, ready: 0, sync: 0, syncMs: 0, hid: 0, fail: 0, maxWait: 0,
    n: function () { return pend.length; },
    s: function () { return JSON.stringify(st) + ' 在编 ' + pend.length; }
  };

  ['shaderSource', 'compileShader', 'getShaderParameter', 'getShaderInfoLog', 'getShaderSource', 'attachShader', 'linkProgram', 'getProgramParameter',
    'getProgramInfoLog', 'useProgram', 'deleteProgram', 'getUniformLocation', 'getActiveUniform', 'getUniformBlockIndex', 'uniformBlockBinding',
    'transformFeedbackVaryings', 'viewport'].forEach(keep);

  P.shaderSource = function (sh, s) {
    sh.__lz = s.indexOf('uniform SceneDataBlock') >= 0 ? 1 : 0;
    return o.shaderSource.call(this, sh, s);
  };
  P.compileShader = function (sh) { if (!sh.__lz) return o.compileShader.call(this, sh); };
  P.getShaderParameter = function (sh, n) { return sh && sh.__lz && n === COMP ? true : o.getShaderParameter.call(this, sh, n); };
  P.getShaderInfoLog = function (sh) { return sh && sh.__lz ? '' : o.getShaderInfoLog.call(this, sh); };
  P.attachShader = function (p, sh) { (p.__sh = p.__sh || []).push(sh); return o.attachShader.call(this, p, sh); };
  P.transformFeedbackVaryings = function (p, v, m) { p.__tf = 1; return o.transformFeedbackVaryings.call(this, p, v, m); };

  // 这个程序是哪种材质（片元源码去掉开头那些 #define）：同一种材质的颜色版本还没编好时，深度版本也不画，免得先露出一块黑影子
  function group(s) {
    var i = Math.max(0, s.indexOf('precision highp float;')), h = 2166136261;
    for (var n = s.length; i < n; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
    h = s.length + ':' + (h >>> 0).toString(36);
    var g = groups.get(h);
    if (!g) groups.set(h, g = { n: 0 });
    return g;
  }
  // 源码里有哪些 uniform。引擎记下「这个程序里没有」的就再也不设它，所以宁多勿漏；多出来的每次画都白调一次（一帧几千次），
  // 所以特化版（真会画的）先按 #define 走一遍 #ifdef、再去掉声明了没用到的；默认版（多半不画）直接全算
  var UNI = /\buniform\s+(?:(?:highp|mediump|lowp)\s+)?\w+(?:\s*\[[^\]]*\])?\s+(\w+)\s*[;[]/g;
  function cond(e, defs) {      // #if 后面那一句：1 真 / 0 假 / 2 看不懂
    e = e.replace(/\/\/.*$/, '').replace(/\/\*.*?\*\//g, ' ').replace(/defined\s*\(\s*(\w+)\s*\)|defined\s+(\w+)/g, function (a, b, c) { return defs.has(b || c) ? '1' : '0'; })
      .replace(/[A-Za-z_]\w*/g, function (a) { var v = defs.get(a); return v !== undefined && /^\d+$/.test(v) ? v : '0'; }).replace(/(\d)u\b/g, '$1');
    if (!/^[\d\s()!&|<>=+*-]+$/.test(e)) return 2;
    try { return Function('return (' + e + ')')() ? 1 : 0; } catch (x) { return 2; }
  }
  function active(src) {
    var defs = new Map([['GL_ES', '1'], ['__VERSION__', '300']]), L = src.split('\n'), out = [], st = [], on = true;
    for (var i = 0; i < L.length; i++) {
      var l = L[i], t = l.trimStart();
      if (t[0] !== '#') { if (on) out.push(l); continue; }
      var m = /^#\s*(\w+)\s*(.*)$/.exec(t);
      if (!m) continue;
      var k = m[1], x = m[2], r;
      if (k === 'ifdef' || k === 'ifndef' || k === 'if') {
        r = k === 'if' ? cond(x, defs) : (defs.has(x.split(/\W/)[0]) === (k === 'ifdef') ? 1 : 0);
        st.push([on, r === 1]);
        on = on && r > 0;
      } else if (k === 'elif' || k === 'else') {
        var p = st[st.length - 1];
        if (!p) continue;
        r = p[1] ? 0 : (k === 'else' ? 1 : cond(x, defs));
        if (r === 1) p[1] = true;
        on = p[0] && r > 0;
      } else if (k === 'endif') {
        var q = st.pop();
        on = q ? q[0] : true;
      } else if (on && k === 'define') {
        m = /^(\w+)\s*(.*)$/.exec(x);
        if (m) { defs.set(m[1], m[2].trim()); if (m[2]) out.push(m[2]); }
      } else if (on && k === 'undef') defs.delete(x.trim());
    }
    return out.join('\n');
  }
  function uniforms(v) {
    if (v.uni) return v.uni;
    var out = new Set();
    v.sh.forEach(function (sh) {
      var s = o.getShaderSource.call(gl, sh) || '', m, exact = s.lastIndexOf('#define DISABLE_LIGHTMAP\n', 2500) >= 0;
      if (exact) s = active(s);
      UNI.lastIndex = 0;
      while ((m = UNI.exec(s))) if (!exact || s.indexOf(m[1], UNI.lastIndex) >= 0) out.add(m[1]);
    });
    return (v.uni = Array.from(out));
  }

  P.linkProgram = function (p) {
    if (!gl) {
      gl = this;
      ext = gl.getExtension('KHR_parallel_shader_compile');
      requestAnimationFrame(poll);
    }
    var sh = p.__sh || [];
    if (sh.length === 2 && sh[0].__lz && sh[1].__lz && !p.__tf && this === gl) {
      var fs = o.getShaderSource.call(gl, sh[1]) || '', def = fs.lastIndexOf('#define MODE_RENDER_DEPTH', 2500) >= 0;
      p.__v = { p: p, sh: sh, st: 0, ready: false, dead: false, rec: [], blk: [], bind: [], uni: null, depth: def, g: null };
      p.__v.g = group(fs);
      if (def) p.__g = p.__v.g;
      st.made++;
      return;
    }
    for (var i = 0; i < sh.length; i++) if (sh[i].__lz) { sh[i].__lz = 0; o.compileShader.call(this, sh[i]); }
    p.__v = null;
    return o.linkProgram.call(this, p);
  };
  P.getProgramParameter = function (p, n) {
    var v = p && p.__v;
    if (v) {
      if (n === LINK) return v.st !== 3;
      if (n === NUNI) return uniforms(v).length;
    }
    return o.getProgramParameter.call(this, p, n);
  };
  P.getProgramInfoLog = function (p) { return p && p.__v && p.__v.st < 3 ? '' : o.getProgramInfoLog.call(this, p); };
  P.getActiveUniform = function (p, i) {
    var v = p && p.__v;
    return v ? { name: uniforms(v)[i], size: 1, type: 0x1406 } : o.getActiveUniform.call(this, p, i);
  };
  P.getUniformLocation = function (p, n) { return p && p.__v ? { __f: 1, n: n } : o.getUniformLocation.call(this, p, n); };
  P.getUniformBlockIndex = function (p, n) {
    var v = p && p.__v;
    return v ? v.blk.push(n) - 1 : o.getUniformBlockIndex.call(this, p, n);
  };
  P.uniformBlockBinding = function (p, i, b) {
    var v = p && p.__v;
    if (v) v.bind.push([v.blk[i], b]);
    else o.uniformBlockBinding.call(this, p, i, b);
  };
  P.deleteProgram = function (p) {
    var v = p && p.__v;
    if (v) {
      p.__v = null;
      if (v.st === 2 && !v.ready) { v.dead = true; return; }
    }
    return o.deleteProgram.call(this, p);
  };

  P.useProgram = function (p) {
    skip = false;
    cur = null;
    var v = p && p.__v;
    if (!v) {
      o.useProgram.call(this, p);
      if (p && p.__g && p.__g.n > 0) skip = true;
      return;
    }
    cur = v;
    skip = true;
    if (v.st === 0) { v.st = 1; return; }       // 引擎刚「编」完自己绑一次，设贴图单元：只记下来
    if (v.st === 1) issue(v);
    if (v.st === 2 && (v.ready || !(ext && (v.depth || mainv)))) finish(v);
    else st.hid++;
  };
  function issue(v) {
    for (var i = 0; i < 2; i++) { v.sh[i].__lz = 0; o.compileShader.call(gl, v.sh[i]); }
    o.linkProgram.call(gl, v.p);
    v.st = 2;
    v.t = performance.now();
    st.issued++;
    if (ext) {
      pend.push(v);
      if (!v.depth) v.g.n++;
    } else v.ready = true;
  }
  function settle(v) {       // 编好了（或者当场等好了）：从在编的名单里划掉
    if (v.ready) return;
    v.ready = true;
    st.ready++;
    st.maxWait = Math.max(st.maxWait, Math.round(performance.now() - v.t));
    var i = pend.indexOf(v);
    if (i >= 0) { pend.splice(i, 1); if (!v.depth) v.g.n--; }
    if (v.dead) o.deleteProgram.call(gl, v.p);
  }
  function finish(v) {
    var tab, k, p = v.p, t = performance.now(), ok = o.getProgramParameter.call(gl, p, LINK);
    t = performance.now() - t;
    if (!v.ready) { st.sync++; st.syncMs += t; }
    settle(v);
    if (!ok) {
      v.st = 3;
      st.fail++;
      console.error('[pk-gl] 着色器没编过：' + o.getProgramInfoLog.call(gl, p) + ' ' + v.sh.map(function (s) { return o.getShaderInfoLog.call(gl, s); }).join(' '));
      return;
    }
    p.__v = null;
    skip = false;
    cur = null;
    o.useProgram.call(gl, p);
    if (CHECK) {
      for (var n = o.getProgramParameter.call(gl, p, NUNI), j = 0; j < n; j++) {
        var nm = o.getActiveUniform.call(gl, p, j).name.replace(/\[.*$/, '');
        if (o.getUniformLocation.call(gl, p, nm) && uniforms(v).indexOf(nm) < 0) console.error('[pk-gl] 漏了 uniform ' + nm);
      }
      st.uni = (st.uni || 0) + n;
      st.uniAll = (st.uniAll || 0) + uniforms(v).length;
    }
    v.rec.forEach(function (r) {
      var l = o.getUniformLocation.call(gl, p, r[0]);
      if (l) { if (typeof r[1] === 'number') o.uniform1i.call(gl, l, r[1]); else o.uniform1iv.call(gl, l, r[1]); }
    });
    v.bind.forEach(function (b) {
      var i = o.getUniformBlockIndex.call(gl, p, b[0]);
      if (i !== INVALID) o.uniformBlockBinding.call(gl, p, i, b[1]);
    });
    tab = p.uniformLocsById;      // emscripten 缓存的假位置 → 0（它下次用到自己会去查真的）
    if (tab) for (k in tab) if (tab[k] && tab[k].__f) tab[k] = 0;
    v.sh = v.rec = v.bind = v.blk = null;
  }
  function poll() {
    for (var i = pend.length - 1; i >= 0; i--) {
      var v = pend[i];
      if (v && o.getProgramParameter.call(gl, v.p, DONE)) settle(v);
    }
    requestAnimationFrame(poll);
  }

  // 主画面：缓冲的长宽比和画布一样、不太小（3D 分辨率可能缩过）。别的（小地图烘图、图标）多半只画一帧，跳过就永远空着
  P.viewport = function (x, y, w, h) {
    o.viewport.call(this, x, y, w, h);
    if (w !== vw || h !== vh) {
      vw = w;
      vh = h;
      var cw = this.drawingBufferWidth, ch = this.drawingBufferHeight;
      mainv = w * h > cw * ch * 0.2 && Math.abs(w * ch - h * cw) < 0.03 * w * ch;
    }
  };

  // 没编好的程序绑着的时候：画和设 uniform 都跳过（引擎每次绑程序都会重新设一遍）
  ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements'].forEach(function (k) {
    var f = keep(k);
    P[k] = function (a, b, c, d, e, g) { if (!skip) f.call(this, a, b, c, d, e, g); };
  });
  ['uniform1f', 'uniform1fv', 'uniform1ui', 'uniform1uiv', 'uniform2f', 'uniform2fv', 'uniform2i', 'uniform2iv', 'uniform2ui', 'uniform2uiv', 'uniform3f', 'uniform3fv',
    'uniform3i', 'uniform3iv', 'uniform3uiv', 'uniform4f', 'uniform4fv', 'uniform4i', 'uniform4iv', 'uniform4uiv', 'uniformMatrix2fv', 'uniformMatrix3fv',
    'uniformMatrix4fv'].forEach(function (k) {
    var f = keep(k);
    P[k] = function (a, b, c, d, e) { if (!skip && a !== null) f.call(this, a, b, c, d, e); };
  });
  keep('uniform1i');
  keep('uniform1iv');
  P.uniform1i = function (l, x) {
    if (!skip) o.uniform1i.call(this, l, x);
    else if (cur && cur.st === 1 && l) cur.rec.push([l.n, x]);
  };
  P.uniform1iv = function (l, a, i, n) {
    if (!skip) { if (i === undefined) o.uniform1iv.call(this, l, a); else o.uniform1iv.call(this, l, a, i, n); }
    else if (cur && cur.st === 1 && l) cur.rec.push([l.n, i === undefined ? Array.from(a) : Array.from(a.subarray(i, i + n))]);
  };
})();

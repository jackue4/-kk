// PK-01 网页 WebGL 补丁（2026-12-11）。任何关卡自动生效，游戏代码不用管；地址后面加 ?nopk 就不装（对照用）。
// 源文件是这个；改完跑 `python -I _tasks/perf_kit/web/build.py`，它压成一行写进 export_presets.cfg 的 head_include（和 web_gl_patch.js）。
//
// ① 缓存裁剪开关，避免 getParameter 同步查询。锁定模板的 E-06 在帧末改用 isEnabled，仍由浏览器自己回答。
// ② 着色器：引擎每个着色器一建好就先干等着编 4 个默认版本（几乎从来不画：涩谷一趟 785 个程序里 521 个没画过，占了开机现编时间的四分之三），
//    真用到时再干等着编一个特化版本（带光照的一个 0.2~2.7 秒 = 打起来卡一下）。这里改成：
//      · 场景材质的程序先只记账、不编（引擎问「编好没」就说好了，问有哪些 uniform 就从源码里找）；
//      · 引擎第二次绑它（= 真要画了）才交给浏览器后台并行编（KHR_parallel_shader_compile），没编好之前跳过它的绘制，主线程不等；
//      · 编好了下一次绑它时补上引擎当初设的贴图单元 / uniform 块。
//    仅支持并行编译时才拦截场景材质（scene.glsl）；界面、天空、粒子计算、后处理照旧当场编。画到「不像主画面」的缓冲里（烘小地图 / 图标只画一帧）照旧当场等它编好。
//    ?pkcheck = 校对上面从源码里找的 uniform 有没有漏（漏了报 console.error）。
//    PF-182：没有这个扩展的老内核（安卓系统 WebView 92 一类）走「栅栏」：交一批程序，后面跟一个 fenceSync，每帧看它过了没有；
//    过了说明 GPU 线程已经编完，这时再问结果只等积压的几帧画完。平时一批一个，排队多时（黑幕里）一批几个，几个合着只等一次。
//    排着队的程序同样先不画。?nofence 退回当场编（对照用），?pkfence 在有扩展的浏览器上也走栅栏（电脑上查错用）。
// ③ 预编（PF-182）：feed(清单) 收下随包带的着色器源码清单，warm(标签) 在读脚本、建场那段显卡线程空着的时候先编好；
//    引擎真要编同一份源码时把编好的程序直接接过去（p.__q），不再编第二次。清单过期只是白编几个，画面不受影响。
//    清单由 _tasks/perf_kit/web/pk_list.py 从实跑抓的源码生成。rest() = 揭幕后不再开新的预编。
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
  var FENCE = 0x9117, SYNC_ST = 0x9114, PASSED = 0x9119, NOFENCE = /[?&]nofence\b/.test(location.search), ONLYFENCE = /[?&]pkfence\b/.test(location.search);
  var LINK = 0x8B82, COMP = 0x8B81, DONE = 0x91B1, NUNI = 0x8B86, INVALID = 0xFFFFFFFF, CHECK = /[?&]pkcheck\b/.test(location.search);
  var pend = [];
  var st = window.__pkGL = {
    mode: 'init', khr: null, made: 0, issued: 0, ready: 0, sync: 0, syncMs: 0, hid: 0, fail: 0, maxWait: 0,
    checks: 0, clean: 0, pre: 0, hit: 0,
    n: function () {
      st.checks++;
      var left = pend.length + st.busy();
      st.clean = left ? 0 : Math.min(3, st.clean + 1);
      return left;
    },
    busy: function () { return 0; },
    s: function () { return JSON.stringify(st) + ' 在编 ' + pend.length; }
  };

  // PF-116：等到链接才探测已经太迟，编译和状态查询可能都被截住了。在引擎首次创建着色器时用真实上下文判断。
  // 缺扩展就只保留裁剪缓存，不拦截编译、绑定、绘制和错误报告，也不排每帧轮询。
  var create = P.createShader;
  P.createShader = function first(type) {
    var shader = create.call(this, type);
    if (!shader || st.khr !== null) return shader;
    if (P.createShader === first) P.createShader = create;
    var ext = null;
    try { ext = this.getExtension('KHR_parallel_shader_compile'); } catch (_) {}
    st.khr = !!ext && ext.COMPLETION_STATUS_KHR === DONE && !ONLYFENCE;
    var fence = !st.khr && !NOFENCE && typeof this.fenceSync === 'function' && typeof this.getSyncParameter === 'function';
    st.mode = st.khr ? 'parallel' : fence ? 'fence' : 'scissor';
    if (st.khr || fence) install(this, fence);
    return shader;
  };

  // 只给引擎使用的上下文装延迟编译，避免其他画布共用当前程序和跳画状态。
  function install(gl, fence) {
    var queue = [], fly = null;      // 栅栏模式：排队等着编的；正在编的那一批 {jobs, sync, t}
    var list = null, ahead = [], todo = new Map(), pre = new Map(), used = new Set(), known = new Set(), batch = 8;   // 预编：清单、还没编的（todo 按记号查，rest 之后也留着）、编好或在编的、引擎编过的、清单里非场景着色器的源码
    var P = gl, o = {}, cur = null, skip = false, scheduled = false, groups = new Map(), vw = 0, vh = 0, mainv = true;
    function keep(n) { o[n] = P[n]; return o[n]; }

    ['shaderSource', 'compileShader', 'getShaderParameter', 'getShaderInfoLog', 'getShaderSource', 'attachShader', 'linkProgram', 'getProgramParameter',
      'getProgramInfoLog', 'useProgram', 'deleteProgram', 'getUniformLocation', 'getActiveUniform', 'getUniformBlockIndex', 'uniformBlockBinding',
      'transformFeedbackVaryings', 'viewport'].forEach(keep);
    // 接过预编好的程序之后，所有按程序问的接口都转到那一个上
    function real(p) { return p && p.__q || p; }
    ['useProgram', 'getProgramParameter', 'getProgramInfoLog', 'getUniformLocation', 'getActiveUniform', 'getUniformBlockIndex', 'uniformBlockBinding'].forEach(function (n) {
      var f = o[n];
      o[n] = function (p, a, b) { return f.call(this, real(p), a, b); };
    });
    ['getAttribLocation', 'getActiveAttrib', 'getActiveUniformBlockParameter', 'getActiveUniformBlockName', 'getActiveUniforms', 'getUniformIndices', 'getFragDataLocation',
      'getUniform', 'getTransformFeedbackVarying', 'validateProgram'].forEach(function (n) {
      var f = P[n];
      if (f) P[n] = function (p, a, b) { return f.call(this, real(p), a, b); };
    });
    var del = o.deleteProgram;
    o.deleteProgram = function (p) {
      if (p && p.__q) { del.call(this, p.__q); p.__q = null; }
      return del.call(this, p);
    };

    // 源码的短记号（长度 + 32 位散列），pk_list.py 用同一个算法
    function mark(s) {
      for (var i = 0, n = s.length, h = 2166136261; i < n; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
      return s.length + '.' + (h >>> 0).toString(36);
    }

    P.shaderSource = function (sh, s) {
      sh.__lz = s.indexOf('uniform SceneDataBlock') >= 0 ? 1 : 0;
      sh.__hold = false;
      if (!sh.__lz && known.size) { sh.__m = mark(s); sh.__hold = known.has(sh.__m); }     // 预编清单里有它：先不编，链接时看能不能直接接
      return o.shaderSource.call(this, sh, s);
    };
    P.compileShader = function (sh) { if (!sh.__lz && !sh.__hold) return o.compileShader.call(this, sh); };
    P.getShaderParameter = function (sh, n) { return sh && (sh.__lz || sh.__hold) && n === COMP ? true : o.getShaderParameter.call(this, sh, n); };
    P.getShaderInfoLog = function (sh) { return sh && (sh.__lz || sh.__hold) ? '' : o.getShaderInfoLog.call(this, sh); };
    P.attachShader = function (p, sh) { (p.__sh = p.__sh || []).push(sh); return o.attachShader.call(this, p, sh); };
    P.transformFeedbackVaryings = function (p, v, m) { p.__tf = m + ',' + v.join(','); return o.transformFeedbackVaryings.call(this, p, v, m); };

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
      var sh = p.__sh || [];
      if (sh.length === 2 && sh[0].__lz && sh[1].__lz && !p.__tf) {
        var fs = o.getShaderSource.call(gl, sh[1]) || '', def = fs.lastIndexOf('#define MODE_RENDER_DEPTH', 2500) >= 0;
        p.__v = { p: p, sh: sh, st: 0, ready: false, dead: false, rec: [], blk: [], bind: [], uni: null, depth: def, g: null };
        p.__v.g = group(fs);
        if (def) p.__g = p.__v.g;
        st.made++;
        return;
      }
      p.__v = null;
      if (sh.length === 2 && sh[0].__hold && sh[1].__hold) {
        var k = keyOf(sh[0].__m, sh[1].__m, p.__tf), e = pre.get(k);
        used.add(k);
        if (e) {
          pre.delete(k);
          p.__q = e.p;
          e.p = null;                                            // 归引擎了，落地时不用再管它
          if (o.getProgramParameter.call(this, p, LINK)) { st.hit++; return; }
          del.call(this, p.__q);
          p.__q = null;
        }
      }
      for (var i = 0; i < sh.length; i++) if (sh[i].__lz || sh[i].__hold) { sh[i].__lz = 0; sh[i].__hold = false; o.compileShader.call(this, sh[i]); }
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
        if (v.wait) { drop(v); return o.deleteProgram.call(this, p); }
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
      if (v.st === 2 && (v.ready || !(v.depth || mainv))) finish(v);
    };
    // 引擎先挂片元还是先挂顶点不一定，两份源码的记号排个序再拼
    function keyOf(a, b, tf) { return (a < b ? a + '_' + b : b + '_' + a) + (tf ? '_' + tf : ''); }
    function compile(v) {
      v.wait = false;
      // 清单里有、只是还没轮到预编的：照样编裁过的那份，一份 30 KB，引擎原文 130 KB
      if (v.e) { build(v.e); v.p.__q = v.e.p; v.sh[0].__lz = v.sh[1].__lz = 0; st.hit++; return; }
      for (var i = 0; i < 2; i++) { v.sh[i].__lz = 0; o.compileShader.call(gl, v.sh[i]); }
      o.linkProgram.call(gl, v.p);
    }
    // 裁过的没编过：放掉它，退回引擎原文再编。返回真 = 已经重新编了
    function again(v) {
      if (!v.e) return false;
      del.call(gl, v.p.__q);
      v.p.__q = v.e = null;
      st.bad = (st.bad || 0) + 1;
      compile(v);
      return true;
    }
    // 预编一个：照清单拼出源码，建一个引擎不知道的程序
    function build(e) {
      var p = e.p = gl.createProgram();
      [[0x8B31, e.d[4]], [0x8B30, e.d[5]]].forEach(function (s) {
        var sh = gl.createShader(s[0]);
        o.shaderSource.call(gl, sh, s[1].map(function (i) { return list.c[i]; }).join(''));
        o.compileShader.call(gl, sh);
        o.attachShader.call(gl, p, sh);
        gl.deleteShader(sh);
      });
      if (e.d[1]) { var tf = e.d[1].split(','); o.transformFeedbackVaryings.call(gl, p, tf.slice(1), +tf[0]); }
      o.linkProgram.call(gl, p);
      st.pre++;
    }
    // 交下一批。引擎真要的先编；预编的只在没有别的可编时补上
    function pump() {
      if (fly) return;
      var jobs = [], n = ahead.length ? batch : queue.length > 6 ? 4 : 1;
      while (jobs.length < n && queue.length) { jobs.push(queue[0]); compile(queue.shift()); }
      // 老内核上每份源码一百多 KB，传输缓冲被贴图占着时，再交主线程就会一直堵到前面的编完（K20 一批 8 个堵过 1.6 秒）：一觉得慢就停手
      var t0 = performance.now();
      while (jobs.length < n && ahead.length && (n > 99 || !jobs.length || performance.now() - t0 < 30)) {
        var e = ahead.shift();
        if (used.has(e.k) || pre.has(e.k)) continue;
        pre.set(e.k, e);
        build(e);
        jobs.push(e);
      }
      if (!jobs.length) return;
      fly = { jobs: jobs, sync: fence ? gl.fenceSync(FENCE, 0) : null, t: performance.now() };
      gl.flush();
      wake();
    }
    // 老内核编译时占满显卡线程，浏览器这期间不派发动画帧。黑幕里本来就不画（scene_gate 的 Blackout 置 loose），
    // 主循环改由定时器推着走，读脚本和建场就不用陪着等
    st.loose = false;
    if (fence) {
      var raf = window.requestAnimationFrame;
      window.requestAnimationFrame = function (f) {
        return st.loose && (fly || ahead.length) ? setTimeout(function () { f(performance.now()); }, 0) : raf.call(window, f);
      };
    }
    function wake() { if (!scheduled) { scheduled = true; requestAnimationFrame(poll); } }
    // 这一批编完没有。三秒还没动静就不等了，直接问结果
    function passed() {
      if (performance.now() - fly.t > (fence ? 3000 : 20000)) return true;
      if (fence) return gl.getSyncParameter(fly.sync, SYNC_ST) === PASSED;
      return fly.jobs.every(function (v) { return !v.p || o.getProgramParameter.call(gl, v.p, DONE); });
    }
    // 还没轮到就不要了（引擎把着色器放掉了）：从队里和名单里划掉
    function drop(v) {
      var i = queue.indexOf(v);
      if (i >= 0) queue.splice(i, 1);
      v.wait = false;
      v.ready = true;
      i = pend.indexOf(v);
      if (i >= 0) { pend.splice(i, 1); if (!v.depth) v.g.n--; }
    }
    // 编完的一批：把浏览器自己缓存的那几样先问出来，之后引擎再问都不用等。第一个要等积压的几帧画完，后面的紧跟着问
    function landed() {
      var b = fly;
      fly = null;
      if (b.sync) gl.deleteSync(b.sync);
      b.jobs.forEach(function (v) {
        if (v.k ? v.v && v.v.ready : v.ready) { v.ready = true; return; }      // 等不及的已经当场问过了，这时它可能都删掉了
        var ok = v.p && !v.dead && o.getProgramParameter.call(gl, v.p, LINK);
        if (ok) {
          o.getUniformLocation.call(gl, v.p, 'pk');
          o.getUniformBlockIndex.call(gl, v.p, 'pk');
        }
        if (!v.k) {
          if (!ok && v.p && !v.dead && v.e) { del.call(gl, v.p.__q); v.p.__q = v.e = null; st.bad = (st.bad || 0) + 1; v.wait = true; queue.push(v); return; }
          return settle(v);
        }
        // 预编的
        v.ready = true;
        if (!ok && v.p) { pre.delete(v.k); del.call(gl, v.p); v.p = null; st.bad = (st.bad || 0) + 1; }
        var w = v.v;
        if (!w) return;
        if (ok) return settle(w);
        w.p.__q = null;            // 预编的没编过：引擎那个照常自己编
        w.wait = true;
        queue.push(w);
      });
      st.fenceMs = Math.round((st.fenceMs || 0) + performance.now() - b.t);
    }
    function issue(v) {
      var k = null, e = null;
      if (list) { k = keyOf(mark(o.getShaderSource.call(gl, v.sh[0])), mark(o.getShaderSource.call(gl, v.sh[1]))); used.add(k); e = pre.get(k); }
      v.st = 2;
      v.t = performance.now();
      st.issued++;
      if (e) {                     // 预编过：接过来。编好了的当场能画，在编的等它落地
        pre.delete(k);
        v.p.__q = e.p;
        v.sh[0].__lz = v.sh[1].__lz = 0;
        st.hit++;
        if (e.ready) { v.ready = true; st.ready++; return; }
        e.v = v;
      } else if (fence) { var d = k && todo.get(k); v.e = d ? { d: d, p: null } : null; v.wait = true; queue.push(v); }
      else compile(v);
      // 只有在编时才轮询；新任务使上一次连续清零记录失效，避免误判揭幕前已收敛。
      // 离屏强制同步可能在同一帧把队列清空又填满，确保一帧始终只有一个回调。
      st.clean = 0;
      pend.push(v);
      if (!v.depth) v.g.n++;
      pump();
      wake();
    }
    st.feed = function (text) {
      st.fed = true;             // 抓源码的诊断靠它分出「清单还没到、引擎就已经编了」的那几个
      if (!text) return 0;
      list = JSON.parse(text);
      return list.p.length;
    };
    // n = 一批几个，不给就按浏览器定：老内核 2 个（在编的越多，主线程碰上同步查询时等得越久）；能并行编的一次全交，有的程序单个要好几秒，早开始早完
    st.warm = function (tag, n) {
      if (!list) return 0;
      batch = n || (fence ? 2 : 999);
      list.p.forEach(function (d) {
        var k = keyOf(d[2], d[3], d[1]);
        if (d[0].indexOf(tag) < 0 || used.has(k) || pre.has(k)) return;
        if (!d[6]) { known.add(d[2]); known.add(d[3]); }
        ahead.push({ k: k, d: d, p: null, ready: false, v: null });
        todo.set(k, d);
      });
      // 开机那次要赶在主线程连堵几十秒之前交出去，不等引擎自己先编的那几个落地
      var first = batch > 99 ? fly : null;
      if (first) fly = null;
      pump();
      if (first) { if (fly) fly.jobs = first.jobs.concat(fly.jobs); else fly = first; }
      return ahead.length + (fly ? fly.jobs.length : 0);
    };
    st.busy = function () { return fly && !pend.length ? 1 : 0; };
    // 显卡线程正忙着编：这时交新的一帧，主线程会等到它编完。每 0.9 秒放一帧过去更新进度
    var shown = 0;
    st.jam = function () {
      if (!fence || !fly) return 0;
      var now = performance.now();
      if (now - shown < 900) return 1;
      shown = now;
      return 0;
    };
    st.rest = function () { var n = ahead.length; ahead = []; return n; };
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
      if (v.wait) {               // 离屏只画一帧的等不起排队：当场编
        queue.splice(queue.indexOf(v), 1);
        compile(v);
      }
      var tab, k, p = v.p, t = performance.now(), ok = o.getProgramParameter.call(gl, p, LINK);
      if (!ok && again(v)) ok = o.getProgramParameter.call(gl, p, LINK);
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
      var done = fly && passed();
      if (done) landed();
      if (!fence) for (var i = pend.length - 1; i >= 0; i--) {
        var v = pend[i];
        if (v && o.getProgramParameter.call(gl, v.p, DONE)) settle(v);
      }
      // 老内核刚编完一批就空一帧再交下一批：编译时显卡线程画不了东西，黑幕里靠这一帧更新进度，平时靠它把刚编好的画出来
      if (!(done && fence) || st.loose) pump();
      scheduled = pend.length > 0 || !!fly || ahead.length > 0;
      if (scheduled) requestAnimationFrame(poll);
    }

    // 主画面：缓冲的长宽比和画布一样、不太小（3D 分辨率可能缩过）。别的（小地图烘图、图标）多半只画一帧，跳过就永远空着
    P.viewport = function (x, y, w, h) {
      o.viewport.call(this, x, y, w, h);
      if (w !== vw || h !== vh) {
        vw = w;
        vh = h;
        var cw = this.drawingBufferWidth, ch = this.drawingBufferHeight;
        mainv = w * h > cw * ch * 0.08 && Math.abs(w * ch - h * cw) < 0.03 * w * ch;
      }
    };

    // 没编好的程序绑着的时候：画和设 uniform 都跳过（引擎每次绑程序都会重新设一遍）
    ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements'].forEach(function (k) {
      var f = keep(k);
      // 一次绑定可能没有绘制，也可能连画多次；在实际跳过时计数，连同被颜色编译挡住的深度绘制一起统计。
      P[k] = function (a, b, c, d, e, g) { if (skip) st.hid++; else f.call(this, a, b, c, d, e, g); };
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
  }
})();

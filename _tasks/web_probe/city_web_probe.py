"""PF-50 涩谷网页基线探针：有窗口 Edge + CDP，跑游戏的 --city-web-perf 测量模式，把 PFCITY 各段和内存存成 JSON。

用法（在 游戏源码/ 下）：
  python -I _tasks/web_probe/city_web_probe.py --site <导出目录> [--port 8060] [--serve]
         [--cache both|cold|warm] [--profile <Edge 用户目录>] [--game-args="--touch --cwp-boss-sec=20"]
         [--out <结果.json>] [--timeout 900] [--hold 5] [--width 1280 --height 720] [--cdp-port 9431]
         [--page probe_city_web_perf.html] [--no-write-page] [--gl-trace] [--dry-run]

  --site      Web 导出目录（index.html / index.js / index.wasm / index.pck 所在处；先按 PF-00w 打音频补丁、跑 web_release_check.py）。
              探针把 index.html 复制成 <site>/<--page>，只把 GODOT_CONFIG.args 换成 ["--", "--city-web-perf", "--max-lv", <--game-args>]。
  --port      本地服务端口（缺省 8060）。缺省认为已经用 serve2.py 起好服务：
                python artifacts/web-perf-20261209-pf00w/serve2.py <site> 8060
              加 --serve 则由探针自己在 127.0.0.1:<port> 起同样的静态服务（.js / .wasm 给正确 MIME），跑完关掉。
  --cache     both（缺省）：新建临时 Edge 用户目录跑一遍（冷缓存），关掉浏览器后用同一个目录再跑一遍（热缓存）；
              cold：只跑冷缓存；warm：只跑一遍，用 --profile 给的现成目录（之前跑过才算热）。
  --game-args 追加给游戏的参数（写成 --game-args="..." 的形式，空格分隔）：--touch、--cwp-sky、--cwp-no-boss、--cwp-secs=4、
              --cwp-boss-sec=30 等，见 scripts/city/city_boot.gd 末尾「网页测量模式」一节。缺省只带 --max-lv（Boss 血量、星球入口一致）。
  --hold      游戏报 done 之后再采几秒内存（稳态 / 常驻），然后关页。
  --gl-trace  （PF-55f）页面加载前再注入 GL 计时钩子：每个 rAF 帧（= Godot 一帧）里 compileShader / linkProgram 以及
              Chrome 真正同步等待的 getShaderParameter(COMPILE_STATUS) / getProgramParameter(LINK_STATUS) 各花多少，
              单次超过 5 ms 的 draw（ANGLE 可能把 D3D 编译推迟到首次绘制）也记下，每个程序按片元源码签名
              （Godot 材质 UBO 里的 m_* 名字 + 特化 #define，PF-00w 的做法）认是哪个着色器。同时记下游戏打印的
              [warm-trace] / [city] / [city-boss] / [enter] / [warm] / PFCITY 行（同一时钟），结果写进每遍的 gl 段：
              黑场窗口内的长帧（≥ 100 ms）各自的 GL 编译 / 链接毫秒数、前几个程序签名和之前最近一行游戏打印，
              以及按签名汇总的耗时排行。建议同时给游戏加 --game-args="--warm-trace"。
              兼容渲染器成功编译 / 链接时引擎本身不打日志（只在失败时打），所以只能在 JS 层量。
              钩子本身每次 GL 调用多一两次 performance.now()，前后对比的读数用不带 --gl-trace 的那一遍。
  --dry-run   只检查站点、打印要写的探针页参数和 Edge 命令行，不写文件、不开浏览器（Python 层自检用）。

做法（PF-00w / PF-43 的教训）：
  · 有窗口 Edge（真 GPU），启动加 --disable-features=CalculateNativeWinOcclusion：窗口被别的窗口盖住时 Edge 会当它不可见，
    rAF 停摆、Godot 停帧；每一遍单独开一个新窗口（Target.createTarget newWindow），摆到左上角、置前。
    采样时看 document.visibilityState，变 hidden 就再置前一次并记在 hidden_samples 里（这种轮次的读数要作废重跑）。
  · 页面加载前注入内存钩子（同 mem_probe.py 的做法）：wasm 堆（WebAssembly.Memory）、JS 堆、WebGL 贴图 / 缓冲估算；
    每 --mem-every 秒（缺省 2）记一次，同时用 PowerShell 读 Edge 渲染进程和显卡进程的专用内存。
  · 游戏每段打印 `PFCITY <段名> {json}`（控制台）并写 window.__pfCity；探针两路都收，结束时以 window.__pfCity 为准。
  · 游戏跑完不 quit()（避开 R-39 网页音频报错），探针见 done 后再等 --hold 秒，读完整的 window.__pfCity 再关浏览器。

结果 JSON：{"tool", "started", "site", "url", "game_args", "runs": [每遍一条]}；每遍：
  cache / profile / status（ok|timeout|crash|browser_failed）/ elapsed_s / browser / webgl / window（inner 尺寸、dpr）/
  nav（DOMContentLoaded、load）/ resources（index.wasm / .pck / .js 的耗时、transferSize：热缓存应接近 0 或只是 304 头）/
  summary（页面到可玩 page_to_playable_ms = boot 段的 page_ms、黑场 black_ms、各机位 p50/p95/max/绘制调用/图元、破坏与 Boss 最长帧）/
  pfcity（按段名的完整记录）/ pfcity_console（控制台里收到的 PFCITY 段名顺序）/
  mem（timeline、peak、final：wasm_mb / js_used_mb / gl_tex_mb / gl_buf_mb / renderer_mb / gpu_mb）/
  console_errors、exceptions、navs、hidden_samples、console_tail（最后 80 行控制台）。
只访问 127.0.0.1 上给定的本地地址；临时用户目录不碰用户自己的浏览器配置。
"""
import argparse
import asyncio
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

# 内存钩子：取自 mem_probe.py（wasm 堆、WebGL 贴图 / 缓冲字节估算、上下文丢失），只留本探针要的几项，返回 JSON 便于存盘
HOOK = r"""
(() => {
  const M = window.__mem = {wasm: null, tex: 0, tex_bytes: 0, buf: 0, buf_bytes: 0, ctx_lost: 0};
  const grab = (res) => { try { const inst = res.instance || res; const e = inst.exports; for (const k in e) { if (e[k] instanceof WebAssembly.Memory) M.wasm = e[k]; } } catch (err) {} return res; };
  const i0 = WebAssembly.instantiate;
  WebAssembly.instantiate = function () { return i0.apply(this, arguments).then(grab); };
  if (WebAssembly.instantiateStreaming) {
    const s0 = WebAssembly.instantiateStreaming;
    WebAssembly.instantiateStreaming = function () { return s0.apply(this, arguments).then(grab); };
  }
  const P = WebGL2RenderingContext.prototype;
  const texB = new WeakMap(), bufB = new WeakMap();
  const curT = {}, curB = {};
  const wrap = (name, fn) => { const o = P[name]; if (!o) return; P[name] = function () { const r = o.apply(this, arguments); try { fn.apply(this, [arguments, r]); } catch (e) {} return r; }; };
  wrap('createTexture', (a, r) => { M.tex++; texB.set(r, 0); });
  wrap('deleteTexture', (a) => { if (a[0] && texB.has(a[0])) { M.tex--; M.tex_bytes -= texB.get(a[0]); texB.delete(a[0]); } });
  wrap('bindTexture', (a) => { curT[a[0]] = a[1]; });
  const tgt = (t) => (t >= 0x8515 && t <= 0x851A) ? 0x8513 : t;
  const addTex = (target, bytes, level) => { const t = curT[tgt(target)]; if (!t || !texB.has(t)) return; if (level === 0 && tgt(target) !== 0x8513) { M.tex_bytes -= texB.get(t); texB.set(t, 0); }
    texB.set(t, texB.get(t) + bytes); M.tex_bytes += bytes; };
  const bpp = (f) => { switch (f) { case 0x1903: case 0x8229: case 0x1909: case 0x1906: return 1; case 0x822B: case 0x822D: return 2; case 0x881A: return 8; case 0x8814: return 16; default: return 4; } };
  wrap('texImage2D', (a) => { addTex(a[0], (a[3] | 0) * (a[4] | 0) * bpp(a[2]), a[1]); });
  wrap('texStorage2D', (a) => { let b = 0, w = a[3], h = a[4]; for (let i = 0; i < a[1]; i++) { b += w * h * bpp(a[2]); w = Math.max(1, w >> 1); h = Math.max(1, h >> 1); } addTex(a[0], b, 0); });
  wrap('texImage3D', (a) => { addTex(a[0], (a[3] | 0) * (a[4] | 0) * (a[5] | 0) * bpp(a[2]), a[1]); });
  wrap('texStorage3D', (a) => { addTex(a[0], (a[3] | 0) * (a[4] | 0) * (a[5] | 0) * bpp(a[2]) * 1.33, 0); });
  wrap('compressedTexImage2D', (a) => { const d = a[6]; let n = 0; if (typeof d === 'number') n = d; else if (a.length >= 9 && a[8]) n = a[8]; else n = (d && d.byteLength) || 0; addTex(a[0], n, a[1]); });
  wrap('createBuffer', (a, r) => { M.buf++; bufB.set(r, 0); });
  wrap('deleteBuffer', (a) => { if (a[0] && bufB.has(a[0])) { M.buf--; M.buf_bytes -= bufB.get(a[0]); bufB.delete(a[0]); } });
  wrap('bindBuffer', (a) => { curB[a[0]] = a[1]; });
  wrap('bufferData', (a) => { const b = curB[a[0]]; if (!b || !bufB.has(b)) return; let n = 0; if (typeof a[1] === 'number') n = a[1]; else if (a.length >= 5 && a[4]) n = a[4] * ((a[1] && a[1].BYTES_PER_ELEMENT) || 1);
    else if (a.length >= 4 && a[1]) n = a[1].byteLength - (a[3] | 0) * (a[1].BYTES_PER_ELEMENT || 1); else n = (a[1] && a[1].byteLength) || 0; M.buf_bytes += n - bufB.get(b); bufB.set(b, n); });
  addEventListener('webglcontextlost', () => { M.ctx_lost++; }, true);
  window.__mem_snap = () => {
    const mb = (v) => Math.round(v / 1048576 * 10) / 10;
    const pm = performance.memory;
    const C = window.__pfCity;
    return JSON.stringify({t: Math.round(performance.now()), wasm_mb: M.wasm ? mb(M.wasm.buffer.byteLength) : null,
      js_used_mb: pm ? mb(pm.usedJSHeapSize) : null, js_total_mb: pm ? mb(pm.totalJSHeapSize) : null,
      gl_tex: M.tex, gl_tex_mb: mb(M.tex_bytes), gl_buf: M.buf, gl_buf_mb: mb(M.buf_bytes), ctx_lost: M.ctx_lost,
      vis: document.visibilityState, segs: C ? C.segs.length : 0, done: !!(C && C.done)});
  };
})();
"""

# PF-55f：GL 编译 / 链接计时钩子（--gl-trace）。只读计时，不改任何 GL 行为；数据存在 window.__glt，结束时一次取回。
GL_HOOK = r"""
(() => {
  const now = () => performance.now();
  const G = window.__glt = {frames: [], links: [], draws: [], logs: [], n_frames: 0, n_link: 0, n_compile: 0,
    sum: {compile: 0, link: 0, draw_slow: 0}, cur: null};
  const MARK = /^(\[warm-trace\]|\[warm\]|\[city\]|\[city-boss\]|\[enter\]|\[boss\]|PFCITY )/;
  for (const k of ['log', 'warn', 'error']) {
    const o = console[k];
    console[k] = function () {
      try { const t = String(arguments[0]); if (MARK.test(t)) G.logs.push([Math.round(now()), t.slice(0, 220)]); } catch (e) {}
      return o.apply(this, arguments);
    };
  }
  const raf0 = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = function (cb) {
    return raf0(function (ts) {
      const f = {s: now(), comp: 0, link: 0, draw: 0, nl: 0, nc: 0, progs: {}};
      G.cur = f;
      try { return cb(ts); } finally {
        const d = now() - f.s;
        G.cur = null;
        G.n_frames++;
        if (d >= 50) {
          const top = Object.entries(f.progs).sort((a, b) => b[1] - a[1]).slice(0, 6).map(e => [Math.round(e[1]), e[0]]);
          G.frames.push({s: Math.round(f.s), ms: Math.round(d), comp: Math.round(f.comp), link: Math.round(f.link),
            draw: Math.round(f.draw), nl: f.nl, nc: f.nc, top: top});
        }
      }
    });
  };
  const P = WebGL2RenderingContext.prototype;
  const src = new WeakMap(), att = new WeakMap(), sigOf = new WeakMap();
  let curProg = null;
  const sig = (fs) => {
    if (!fs) return 'no-fs';
    const head = fs.slice(0, 4000);
    const defs = [...new Set((head.match(/#define +[A-Z][A-Z0-9_]+/g) || []).map(x => x.replace(/#define +/, '')))]
      .filter(d => !/^(M_PI|SHADER_|MAX_|M_TAU|M_E)/.test(d)).slice(0, 16);
    const i = fs.indexOf('MaterialUniforms');
    let u = 'no-ubo';
    if (i >= 0) {
      const blk = fs.slice(i, fs.indexOf('}', i) > 0 ? fs.indexOf('}', i) : i + 600);
      u = [...new Set((blk.match(/\bm_[A-Za-z0-9_]+/g) || []))].slice(0, 8).join(',') || 'ubo-empty';
    }
    return 'len=' + fs.length + ' u=' + u + ' d=' + defs.join(' ');
  };
  const add = (key, dt, prog) => {
    const f = G.cur;
    G.sum[key] += dt;
    if (!f) return;
    f[key === 'compile' ? 'comp' : (key === 'link' ? 'link' : 'draw')] += dt;
    if (prog !== undefined) f.progs[prog] = (f.progs[prog] || 0) + dt;
  };
  const wrap = (name, fn) => { const o = P[name]; if (!o) return; P[name] = function () { return fn.call(this, o, arguments); }; };
  wrap('shaderSource', function (o, a) { try { src.set(a[0], String(a[1])); } catch (e) {} return o.apply(this, a); });
  wrap('attachShader', function (o, a) { try { const l = att.get(a[0]) || []; l.push(a[1]); att.set(a[0], l); } catch (e) {} return o.apply(this, a); });
  wrap('compileShader', function (o, a) { const t = now(); const r = o.apply(this, a); add('compile', now() - t); G.n_compile++; if (G.cur) G.cur.nc++; return r; });
  wrap('getShaderParameter', function (o, a) {
    if (a[1] !== this.COMPILE_STATUS) return o.apply(this, a);
    const t = now(); const r = o.apply(this, a); add('compile', now() - t); return r; });
  wrap('linkProgram', function (o, a) {
    let s = 'no-fs';
    try { const l = att.get(a[0]) || []; for (const sh of l) { if (this.getShaderParameter(sh, this.SHADER_TYPE) === this.FRAGMENT_SHADER) s = sig(src.get(sh)); } } catch (e) { s = 'err ' + e; }
    sigOf.set(a[0], s);
    const t = now(); const r = o.apply(this, a); const dt = now() - t;
    add('link', dt, s); G.n_link++; if (G.cur) G.cur.nl++;
    G.links.push([Math.round(t), Math.round(dt), s]);
    return r; });
  wrap('getProgramParameter', function (o, a) {
    if (a[1] !== this.LINK_STATUS) return o.apply(this, a);
    const t = now(); const r = o.apply(this, a); const dt = now() - t;
    const s = sigOf.get(a[0]) || '?';
    add('link', dt, s);
    const L = G.links; for (let k = L.length - 1; k >= 0 && k >= L.length - 4; k--) { if (L[k][2] === s) { L[k][1] += Math.round(dt); break; } }
    return r; });
  wrap('useProgram', function (o, a) { curProg = a[0]; return o.apply(this, a); });
  for (const name of ['drawElements', 'drawArrays', 'drawElementsInstanced', 'drawArraysInstanced', 'drawRangeElements']) {
    wrap(name, function (o, a) {
      const t = now(); const r = o.apply(this, a); const dt = now() - t;
      if (dt >= 5) { const s = (curProg && sigOf.get(curProg)) || '?'; add('draw_slow', dt, s); if (G.draws.length < 400) G.draws.push([Math.round(t), Math.round(dt), s]); }
      return r; });
  }
  window.__glt_dump = () => JSON.stringify({n_frames: G.n_frames, n_link: G.n_link, n_compile: G.n_compile,
    sum: {compile: Math.round(G.sum.compile), link: Math.round(G.sum.link), draw_slow: Math.round(G.sum.draw_slow)},
    frames: G.frames.slice(-3000), links: G.links.slice(-3000), draws: G.draws, logs: G.logs.slice(-2000)});
})();
"""


def gl_report(raw: dict) -> dict:
    """把 __glt 的原始数据整理成 gl 段：窗口 = 「PFCITY boot」那行到「[city] 载入 …黑场起」那行（游戏打印，同一时钟）。"""
    logs = raw.get("logs") or []
    def t_of(pred, default=None):
        for t, line in logs:
            if pred(line):
                return t
        return default
    t_boot = t_of(lambda l: l.startswith("PFCITY boot"), 0)
    t_end = t_of(lambda l: l.startswith("[city] 载入 ") and "黑场起" in l)
    if t_end is None:
        t_end = t_of(lambda l: l.startswith("PFCITY entry"), 1e18)
    def last_log(t):
        best = ""
        for lt, line in logs:
            if lt > t:
                break
            best = line
        return best[:160]
    def window(a, b):
        fr = [f for f in raw.get("frames", []) if a <= f["s"] < b]
        lk = [x for x in raw.get("links", []) if a <= x[0] < b]
        by: dict = {}
        for t, ms, s in lk:
            e = by.setdefault(s, [0, 0])
            e[0] += ms
            e[1] += 1
        for t, ms, s in raw.get("draws", []):
            if a <= t < b:
                e = by.setdefault(s, [0, 0])
                e[0] += ms
        long_ = [f for f in fr if f["ms"] >= 100]
        return {
            "span_ms": round(b - a) if b < 1e17 else None,
            "links": len(lk), "link_ms": sum(x[1] for x in lk),
            "long100": len(long_), "long100_ms": sum(f["ms"] for f in long_),
            "long100_gl_ms": sum(f["comp"] + f["link"] + f["draw"] for f in long_),
            "worst": max((f["ms"] for f in fr), default=0),
            "frames_long": [{"at_ms": f["s"] - a, "ms": f["ms"], "compile": f["comp"], "link": f["link"], "draw_slow": f["draw"],
                             "n_link": f["nl"], "n_compile": f["nc"], "top": f["top"], "after": last_log(f["s"])} for f in long_],
            "by_sig": sorted(([v[0], v[1], k] for k, v in by.items()), reverse=True)[:40],
        }
    return {"n_frames": raw.get("n_frames"), "n_link": raw.get("n_link"), "n_compile": raw.get("n_compile"), "sum": raw.get("sum"),
            "boot": window(0, t_boot), "city": window(t_boot, t_end), "t_boot_ms": t_boot, "t_city_end_ms": t_end,
            "logs": logs[-400:], "slow_draws": raw.get("draws", [])[:200]}


INFO_JS = r"""JSON.stringify((() => {
  let gl = 'no webgl2';
  try { const c = document.createElement('canvas'); const g = c.getContext('webgl2'); if (g) { const e = g.getExtension('WEBGL_debug_renderer_info'); gl = e ? g.getParameter(e.UNMASKED_RENDERER_WEBGL) : 'unknown'; } } catch (e) { gl = 'err ' + e; }
  const nav = performance.getEntriesByType('navigation')[0];
  const res = performance.getEntriesByType('resource').filter(r => /index\.(wasm|pck|js)(\?|$)/.test(r.name) || /\.(wasm|pck)(\?|$)/.test(r.name)).map(r => ({
    name: r.name.split('/').pop(), start_ms: Math.round(r.startTime), end_ms: Math.round(r.responseEnd), dur_ms: Math.round(r.duration),
    transfer: r.transferSize, encoded: r.encodedBodySize, decoded: r.decodedBodySize}));
  return {webgl: gl, inner: [innerWidth, innerHeight], dpr: devicePixelRatio, ua: navigator.userAgent,
    nav: nav ? {dcl_ms: Math.round(nav.domContentLoadedEventEnd), load_ms: Math.round(nav.loadEventEnd), transfer: nav.transferSize} : null,
    resources: res};
})())"""

MEM_KEYS = ["wasm_mb", "js_used_mb", "gl_tex_mb", "gl_buf_mb", "renderer_mb", "gpu_mb"]


def proc_mem(root_pid: int) -> dict:
    """Edge 主进程的子进程里，渲染进程（取最大的那个）和显卡进程的专用内存（MB）。同 mem_probe.py 的 proc_mem。"""
    ps = ("$c = Get-CimInstance Win32_Process -Filter \"ParentProcessId=%d\"; foreach ($p in $c) { $t = 'other'; "
          "if ($p.CommandLine -match '--type=renderer') { $t = 'renderer' } elseif ($p.CommandLine -match '--type=gpu-process') { $t = 'gpu' } "
          "else { continue }; $g = Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue; if ($g) { '{0}:{1}' -f $t, [int]($g.PrivateMemorySize64 / 1MB) } }") % root_pid
    try:
        out = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True, timeout=20).stdout.split()
    except Exception:
        return {"renderer_mb": None, "gpu_mb": None}
    r = [int(x.split(":")[1]) for x in out if x.startswith("renderer:")]
    g = [int(x.split(":")[1]) for x in out if x.startswith("gpu:")]
    return {"renderer_mb": max(r) if r else None, "gpu_mb": sum(g) if g else None}


def http_json(port: int, path: str):
    return json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}{path}", timeout=2))


class Cdp:
    """一条 CDP websocket：请求按 id 配对，事件交给 on_event。"""

    def __init__(self, ws, on_event=None):
        self.ws = ws
        self.mid = 0
        self.pending: dict[int, asyncio.Future] = {}
        self.on_event = on_event
        self.task = asyncio.get_running_loop().create_task(self._reader())

    async def _reader(self):
        try:
            async for raw in self.ws:
                msg = json.loads(raw)
                if "id" in msg and msg["id"] in self.pending:
                    self.pending.pop(msg["id"]).set_result(msg)
                elif self.on_event is not None and "method" in msg:
                    self.on_event(msg)
        except Exception:
            pass
        for f in self.pending.values():
            if not f.done():
                f.set_result({"error": "closed"})

    async def call(self, method: str, params: dict | None = None, timeout: float = 15.0) -> dict:
        self.mid += 1
        fut = asyncio.get_running_loop().create_future()
        self.pending[self.mid] = fut
        await self.ws.send(json.dumps({"id": self.mid, "method": method, "params": params or {}}))
        try:
            return await asyncio.wait_for(fut, timeout)
        except asyncio.TimeoutError:
            self.pending.pop(self.mid, None)
            return {"error": "timeout"}

    async def ev(self, expr: str, timeout: float = 15.0):
        r = await self.call("Runtime.evaluate", {"expression": expr, "returnByValue": True}, timeout)
        return r.get("result", {}).get("result", {}).get("value")


def make_page(site: str, page: str, game_args: list[str], write: bool) -> str:
    """把 index.html 的 GODOT_CONFIG.args 换成测量参数，写成 <site>/<page>；返回新的 args JSON。"""
    with open(os.path.join(site, "index.html"), encoding="utf-8") as f:
        html = f.read()
    m = re.search(r'(const GODOT_CONFIG = \{"args":)\[[^\]]*\]', html)
    if not m:
        raise SystemExit("index.html 里找不到 GODOT_CONFIG 的 \"args\":[…]（导出模板变了？）")
    args_json = json.dumps(["--", "--city-web-perf", *game_args], ensure_ascii=False)
    if write:
        out = html[:m.start()] + m.group(1) + args_json + html[m.end():]
        with open(os.path.join(site, page), "w", encoding="utf-8", newline="") as f:
            f.write(out)
    return args_json


def edge_args(port: int, profile: str, w: int, h: int) -> list[str]:
    return [EDGE, f"--remote-debugging-port={port}", f"--user-data-dir={profile}",
            f"--window-size={w},{h}", "--window-position=0,0",
            "--disable-features=CalculateNativeWinOcclusion",      # PF-43：被盖住的窗口不当成不可见，免得 Godot 停帧
            "--no-first-run", "--no-default-browser-check", "--mute-audio", "--autoplay-policy=no-user-gesture-required",
            "--use-angle=d3d11", "--ignore-gpu-blocklist", "--enable-precise-memory-info",
            "--disable-background-timer-throttling", "--disable-renderer-backgrounding", "--disable-backgrounding-occluded-windows",
            "about:blank"]


def start_server(site: str, port: int) -> ThreadingHTTPServer:
    class H(SimpleHTTPRequestHandler):
        extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".wasm": "application/wasm"}

        def log_message(self, *a):
            pass
    srv = ThreadingHTTPServer(("127.0.0.1", port), partial(H, directory=site))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    return srv


def summarize(seg: dict) -> dict:
    s: dict = {}
    boot = seg.get("boot") or {}
    entry = seg.get("entry") or {}
    ready = seg.get("ready") or {}
    s["page_to_playable_ms"] = boot.get("page_ms")
    s["boot_warm"] = boot.get("boot_warm")
    s["renderer"] = boot.get("renderer")
    s["entry_path"] = entry.get("path")
    s["black_ms"] = entry.get("black_ms")
    s["black_worst_ms"] = (entry.get("black_frames") or {}).get("max_ms")
    s["trigger_to_playable_ms"] = entry.get("trigger_to_playable_ms")
    s["load_wall_ms"] = ready.get("load_wall_ms")
    s["load_work_ms"] = ready.get("work_ms")
    for name in ("view_far", "view_mid", "view_near"):
        v = seg.get(name)
        if v:
            fr = v.get("frames") or {}
            s[name] = {"p50": fr.get("p50_ms"), "p95": fr.get("p95_ms"), "max": fr.get("max_ms"), "fps": fr.get("fps"),
                       "draws": (v.get("draw_calls") or {}).get("avg"), "prims": (v.get("primitives") or {}).get("avg")}
    d = seg.get("destruct")
    if d:
        s["destruct"] = {"max": (d.get("frames") or {}).get("max_ms"), "p95": (d.get("frames") or {}).get("p95_ms"),
                         "hits_max": (d.get("frames_hits") or {}).get("max_ms"), "collapse_max": (d.get("frames_collapse") or {}).get("max_ms"),
                         "collapsed": d.get("collapsed"), "settle_ms": d.get("settle_ms")}
    b = seg.get("boss")
    if b and b.get("ok"):
        fr = b.get("frames_fight") or {}
        s["boss"] = {"p50": fr.get("p50_ms"), "p95": fr.get("p95_ms"), "p99": fr.get("p99_ms"), "max": fr.get("max_ms"),
                     "intro_max": (b.get("frames_intro") or {}).get("max_ms")}
    return s


async def run_once(a, url: str, profile: str, cache: str, cdp_port: int) -> dict:
    res: dict = {"cache": cache, "profile": profile, "status": "browser_failed", "started": time.strftime("%Y-%m-%d %H:%M:%S")}
    console_tail: list[str] = []
    errors: list[str] = []
    exceptions: list[str] = []
    pf_console: list[str] = []
    pf_segs: dict = {}
    timeline: list[dict] = []
    state = {"navs": 0, "crash": False, "done_seen": False}
    t0 = time.time()

    def on_event(msg: dict) -> None:
        m = msg.get("method")
        p = msg.get("params", {})
        now = round(time.time() - t0, 1)
        if m == "Runtime.consoleAPICalled":
            text = " ".join(str(x.get("value", x.get("description", ""))) for x in p.get("args", []))
            if text.startswith("PFCITY "):
                parts = text.split(" ", 2)
                name = parts[1] if len(parts) > 1 else "?"
                pf_console.append(name)
                try:
                    pf_segs[name] = json.loads(parts[2])
                except Exception:
                    pass
                if name == "done":
                    state["done_seen"] = True
            if p.get("type") in ("error", "warning") or "ERROR" in text or "SCRIPT ERROR" in text:
                errors.append("%6.1fs <%s> %s" % (now, p.get("type"), text[:400]))
            console_tail.append("%6.1fs %s" % (now, text[:300]))
            del console_tail[:-80]
        elif m == "Runtime.exceptionThrown":
            ed = p.get("exceptionDetails", {})
            desc = str((ed.get("exception") or {}).get("description", ""))[:800]
            exceptions.append("%6.1fs %s" % (now, desc or json.dumps(ed, ensure_ascii=False)[:600]))
        elif m == "Page.frameNavigated" and not p.get("frame", {}).get("parentId"):
            state["navs"] += 1
        elif m == "Inspector.targetCrashed":
            state["crash"] = True

    proc = subprocess.Popen(edge_args(cdp_port, profile, a.width, a.height), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    import websockets
    browser = page = None
    try:
        ver = None
        for _ in range(80):
            try:
                ver = http_json(cdp_port, "/json/version")
                break
            except Exception:
                await asyncio.sleep(0.25)
        if ver is None:
            res["error"] = "Edge 没起来（CDP 端口 %d 连不上；同一用户目录的旧 Edge 还没退？）" % cdp_port
            return res
        res["browser"] = ver.get("Browser")
        browser = Cdp(await websockets.connect(ver["webSocketDebuggerUrl"], max_size=None))
        old_pages = [t["id"] for t in http_json(cdp_port, "/json/list") if t.get("type") == "page"]
        # 每遍一个新窗口：先开 about:blank、挂好钩子再导航，钩子才能赶在引擎之前
        r = await browser.call("Target.createTarget", {"url": "about:blank", "newWindow": True})
        tid = r.get("result", {}).get("targetId")
        info = None
        for _ in range(40):
            info = next((t for t in http_json(cdp_port, "/json/list") if t.get("id") == tid), None)
            if info:
                break
            await asyncio.sleep(0.25)
        if info is None:
            res["error"] = "新窗口没建出来"
            return res
        for pid in old_pages:      # 启动时那个空白窗口关掉，免得叠在测量窗口上
            await browser.call("Target.closeTarget", {"targetId": pid})
        page = Cdp(await websockets.connect(info["webSocketDebuggerUrl"], max_size=None), on_event)
        for meth in ("Runtime.enable", "Page.enable", "Inspector.enable"):
            await page.call(meth)
        await page.call("Page.addScriptToEvaluateOnNewDocument", {"source": HOOK})
        if a.gl_trace:
            await page.call("Page.addScriptToEvaluateOnNewDocument", {"source": GL_HOOK})
        win = await browser.call("Browser.getWindowForTarget", {"targetId": tid})
        wid = win.get("result", {}).get("windowId")
        if wid is not None:
            await browser.call("Browser.setWindowBounds", {"windowId": wid, "bounds": {"windowState": "normal"}})
            await browser.call("Browser.setWindowBounds", {"windowId": wid, "bounds": {"left": 0, "top": 0, "width": a.width, "height": a.height}})
        await page.call("Page.bringToFront")
        t0 = time.time()
        await page.call("Page.navigate", {"url": url})
        res["status"] = "timeout"
        hidden = 0
        done_at = None
        next_mem = 0.0
        while True:
            now = time.time() - t0
            if state["crash"]:
                res["status"] = "crash"
                break
            if done_at is None and now > a.timeout:
                break
            if done_at is not None and now - done_at >= a.hold:
                res["status"] = "ok"
                break
            if now >= next_mem:
                next_mem = now + a.mem_every
                snap_raw = await page.ev("window.__mem_snap ? __mem_snap() : null")
                snap = json.loads(snap_raw) if isinstance(snap_raw, str) else {}
                snap.update(await asyncio.to_thread(proc_mem, proc.pid))
                snap["s"] = round(now, 1)
                timeline.append(snap)
                if snap.get("vis") == "hidden":
                    hidden += 1
                    await page.call("Page.bringToFront")
                if done_at is None and (snap.get("done") or state["done_seen"]):
                    done_at = now
                    res["done_s"] = round(now, 1)
            await asyncio.sleep(0.2)
        res["hidden_samples"] = hidden
        raw = await page.ev("JSON.stringify(window.__pfCity || null)", 30)
        city = json.loads(raw) if isinstance(raw, str) else None
        if city and isinstance(city.get("by"), dict):
            pf_segs.update(city["by"])
            res["pfcity_page_order"] = [s.get("seg") for s in city.get("segs", [])]
        if a.gl_trace:
            glr = await page.ev("window.__glt_dump ? __glt_dump() : null", 60)
            if isinstance(glr, str):
                try:
                    res["gl"] = gl_report(json.loads(glr))
                except Exception as e:      # 整理失败也别丢掉整遍读数
                    res["gl"] = {"error": str(e)}
        info_raw = await page.ev(INFO_JS)
        if isinstance(info_raw, str):
            info2 = json.loads(info_raw)
            res["webgl"] = info2.get("webgl")
            res["window"] = {"inner": info2.get("inner"), "dpr": info2.get("dpr")}
            res["nav"] = info2.get("nav")
            res["resources"] = info2.get("resources")
            res["ua"] = info2.get("ua")
        try:
            await browser.call("Browser.close", timeout=5)
        except Exception:
            pass
    finally:
        res["elapsed_s"] = round(time.time() - t0, 1)
        res["navs"] = state["navs"]
        res["pfcity"] = pf_segs
        res["pfcity_console"] = pf_console
        res["summary"] = summarize(pf_segs)
        peak = {}
        for k in MEM_KEYS:
            vals = [x.get(k) for x in timeline if isinstance(x.get(k), (int, float))]
            peak[k] = max(vals) if vals else None
        res["mem"] = {"peak": peak, "final": timeline[-1] if timeline else None, "timeline": timeline}
        res["console_errors"] = errors[-60:]
        res["exceptions"] = exceptions[-30:]
        res["console_tail"] = console_tail
        for c in (page, browser):
            if c is not None:
                try:
                    await c.ws.close()
                except Exception:
                    pass
        # 等浏览器整个退干净再返回：热缓存那一遍要复用同一个用户目录，旧进程没退会把新启动转交给它（CDP 端口不开）
        for _ in range(40):
            if proc.poll() is not None:
                break
            await asyncio.sleep(0.25)
        if proc.poll() is None:
            subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)
        await asyncio.sleep(2.0)
    return res


async def main() -> None:
    ap = argparse.ArgumentParser(description="PF-50 涩谷网页基线探针（有窗口 Edge + CDP）。详细说明见文件头。")
    ap.add_argument("--site", required=True, help="Web 导出目录（含 index.html）")
    ap.add_argument("--port", type=int, default=8060, help="本地服务端口（缺省 8060，配 serve2.py）")
    ap.add_argument("--serve", action="store_true", help="探针自己在 127.0.0.1:<port> 起静态服务")
    ap.add_argument("--page", default="probe_city_web_perf.html", help="写进站点目录的探针页文件名")
    ap.add_argument("--no-write-page", action="store_true", help="不改写探针页，直接用现成的 <site>/<page>")
    ap.add_argument("--game-args", default="", help='追加给游戏的参数，写成 --game-args="--touch --cwp-sky"')
    ap.add_argument("--no-max-lv", action="store_true", help="不带 --max-lv（缺省带）")
    ap.add_argument("--cache", choices=["both", "cold", "warm"], default="both", help="冷缓存 / 热缓存 / 两遍都跑（缺省 both）")
    ap.add_argument("--profile", default="", help="Edge 用户目录（warm 时必给；both / cold 缺省新建临时目录）")
    ap.add_argument("--keep-profile", action="store_true", help="跑完保留临时用户目录（缺省删掉）")
    ap.add_argument("--out", default="", help="结果 JSON 路径（缺省 ./city_web_probe-<时间>.json）")
    ap.add_argument("--timeout", type=float, default=900.0, help="一遍最长等多少秒见 done（缺省 900）")
    ap.add_argument("--hold", type=float, default=5.0, help="见 done 后再采几秒内存（缺省 5）")
    ap.add_argument("--mem-every", type=float, default=2.0, help="内存采样间隔秒数（缺省 2）")
    ap.add_argument("--width", type=int, default=1280, help="窗口宽（缺省 1280）")
    ap.add_argument("--height", type=int, default=720, help="窗口高（缺省 720）")
    ap.add_argument("--cdp-port", type=int, default=9431, help="Edge 调试端口（热缓存那遍用 +1）")
    ap.add_argument("--gl-trace", action="store_true", help="PF-55f：注入 GL 编译 / 链接计时钩子，结果写进每遍的 gl 段")
    ap.add_argument("--dry-run", action="store_true", help="只检查并打印计划，不写文件、不开浏览器")
    a = ap.parse_args()

    site = os.path.abspath(a.site)
    if not os.path.isfile(os.path.join(site, "index.html")):
        raise SystemExit("站点目录里没有 index.html：%s" % site)
    if a.cache == "warm" and not a.profile:
        raise SystemExit("--cache warm 要用 --profile 指定之前跑过的 Edge 用户目录")
    game_args = ([] if a.no_max_lv else ["--max-lv"]) + [x for x in a.game_args.split() if x]
    if "--cwp-quit" in game_args:
        raise SystemExit("网页别加 --cwp-quit（退出会触发 R-39 音频报错，探针自己关页）")
    url = "http://127.0.0.1:%d/%s" % (a.port, a.page)
    args_json = make_page(site, a.page, game_args, write=not (a.dry_run or a.no_write_page))
    if a.dry_run:
        print("[dry-run] 站点：", site)
        print("[dry-run] 探针页：", os.path.join(site, a.page), "args =", args_json)
        print("[dry-run] 地址：", url, "（--serve=%s）" % a.serve)
        print("[dry-run] 缓存：", a.cache, "用户目录：", a.profile or "<临时目录>")
        print("[dry-run] Edge：", " ".join(edge_args(a.cdp_port, a.profile or "<临时目录>", a.width, a.height)))
        print("[dry-run] Edge 在不在：", os.path.isfile(EDGE))
        print("[dry-run] GL 计时钩子：", "开（%d 字）" % len(GL_HOOK) if a.gl_trace else "关")
        return
    srv = start_server(site, a.port) if a.serve else None
    try:
        try:
            urllib.request.urlopen(url, timeout=5).read(64)
        except Exception as e:
            raise SystemExit("探针页打不开：%s（%s）。先起 serve2.py，或加 --serve" % (url, e))
        tmp_profile = ""
        profile = a.profile
        if not profile:
            profile = tmp_profile = tempfile.mkdtemp(prefix="xian_city_")
        plan = {"both": ["cold", "warm"], "cold": ["cold"], "warm": ["warm"]}[a.cache]
        out = {"tool": "city_web_probe", "started": time.strftime("%Y-%m-%d %H:%M:%S"), "site": site, "url": url,
               "game_args": json.loads(args_json), "runs": []}
        for i, cache in enumerate(plan):
            print("[city_web_probe] 第 %d 遍（%s）……" % (i + 1, cache), flush=True)
            r = await run_once(a, url, profile, cache, a.cdp_port + i)
            out["runs"].append(r)
            sm = r.get("summary", {})
            print("[city_web_probe]   状态 %s 用时 %ss 页面到可玩 %s ms 黑场 %s ms 段 %s 内存峰值 %s" % (
                r.get("status"), r.get("elapsed_s"), sm.get("page_to_playable_ms"), sm.get("black_ms"),
                ",".join(r.get("pfcity_console", [])) or "-", json.dumps(r.get("mem", {}).get("peak"), ensure_ascii=False)), flush=True)
            g = (r.get("gl") or {}).get("city")
            if g:
                print("[city_web_probe]   GL（进涩谷窗口）：链接 %d 个共 %d ms｜≥100 ms 帧 %d 个共 %d ms，其中 GL %d ms｜最长 %d ms" % (
                    g["links"], g["link_ms"], g["long100"], g["long100_ms"], g["long100_gl_ms"], g["worst"]), flush=True)
        if tmp_profile and not a.keep_profile:
            shutil.rmtree(tmp_profile, ignore_errors=True)
        elif tmp_profile:
            out["profile_kept"] = tmp_profile
        path = a.out or os.path.abspath("city_web_probe-%s.json" % time.strftime("%Y%m%d-%H%M%S"))
        with open(path, "w", encoding="utf-8") as f:
            json.dump(out, f, ensure_ascii=False, indent=1)
        print("WROTE", path)
    finally:
        if srv is not None:
            srv.shutdown()


if __name__ == "__main__":
    asyncio.run(main())

"""PF-107 四图 + 大厅统一网页测量：电脑 Edge 或安卓手机打开同一个包、同一条路线，读数由页面自己回传。

用法（在 xiuxian-RPG/ 下，站点须用 build_sim.py --with-probe 出）：
  电脑：python -I -X utf8 游戏源码/_tasks/web_probe/route_probe.py --site <站点> --target edge --out artifacts/PF-107/x.json
  手机：python -I -X utf8 游戏源码/_tasks/web_probe/route_probe.py --site <站点> --target phone --serial <序列号> --out ...
  vivo：再加 --browser com.magnolia.starblade.webtest（「星刃 Web 测试」宿主，手机端固定用 39484 端口）
  可选：--maps city,nyc  --rounds 2  --secs 4  --args "--low-mem"（追加给游戏）  --no-e01

手机和其他项目共用，规则（2026-12-16）：
  · 按序列号分机加锁，黑鲨沿用旧名，K20 和 MW-04F 共用单独的设备锁，
    拿不到缺省直接退出，加 --wait=N 则每分钟看一次。锁持有到设置和端口映射全部恢复为止。
  · 两台手机分开测、分开记。黑鲨 4S 是必须达标的验收机，vivo NEX A 只收集读数。
  · 只按 --serial 操作，只撤自己建的映射；不重启 ADB、不清浏览器数据。拿到锁之后会停一次浏览器进程再打开。
  · 旋转等系统设置先记原值，结束后还原。
网页版只有联机流程，所以本脚本另起一个本机试玩服（play_server.mjs，独立存档 artifacts/route-probe），页面经 route_boot.ts 连它。
做法：手机浏览器没有可用的调试套接字，所以不走 CDP。页面把 map_route.gd 的每段读数 POST 回本机，
adb reverse 让手机从 127.0.0.1 加载（回环地址算安全上下文，不用证书）。
页面钩子只抓 wasm 内存对象、程序数和上下文丢失，不包装高频 GL 调用，免得测量本身拖慢帧率。
"""
import os
import argparse
import ctypes
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
PHONE_PORT = 39484      # 几个项目约定的手机端口，测试宿主只放行它
MUTEX = "Local\\MagnoliaGames.Android.WebTest"
PAGE = "/route_probe.html"
HERE = Path(__file__).resolve().parent
# PF_SERVER = 服务端源码快照的目录。别的会话正在改服务端时用它，前后两轮也能保证是同一份服务端
SERVER = Path(os.environ.get("PF_SERVER") or HERE.parents[2] / "服务端/xiuxian-server")
HOOK = r"""<script>(() => {
  const M = {wasm: null, prog: 0, links: 0, lost: 0, errors: [], seen: new WeakSet(), linkMs: 0};
  // 回包里带下一站：测完自己跳走。每次都新开标签的话，旧的游戏页留在后台占着内存，读数会翻倍。
  const post = d => fetch('/report', {method: 'POST', body: JSON.stringify(d), keepalive: true}).then(r => r.text()).then(t => { if (t) location.replace(t); }).catch(() => {});
  const grab = r => { try { const e = (r.instance || r).exports; for (const k in e) if (e[k] instanceof WebAssembly.Memory) M.wasm = e[k]; } catch (_) {} return r; };
  for (const n of ['instantiate', 'instantiateStreaming']) { const o = WebAssembly[n]; if (o) WebAssembly[n] = function () { return o.apply(this, arguments).then(grab); }; }
  const P = WebGL2RenderingContext.prototype, link = P.linkProgram, del = P.deleteProgram;
  // 逐程序记编译和链接等待。按材质变量名认是哪个着色器，超过 60 毫秒的随日志带回。
  // 多个短链接可能集中在同一长帧。仅在诊断机位内记时间和程序引用，段尾再取材质名，避免在绘制中逐条发请求。
  const viewLinks = {on: false, rows: [], dropped: 0};
  const src = new WeakMap(), frag = new WeakMap(), cost = new WeakMap(), ss = P.shaderSource, at = P.attachShader, gp = P.getProgramParameter, gs = P.getShaderParameter, cs = P.compileShader;
  P.shaderSource = function (o, t) { src.set(o, t); return ss.call(this, o, t); };
  const kind = new WeakMap(), mk = P.createShader;      // 类型在创建时记下：现问 SHADER_TYPE 是同步查询，会把主线程堵到显卡编完前一个
  P.createShader = function (t) { const o = mk.call(this, t); if (o) kind.set(o, t); return o; };
  P.attachShader = function (p, o) { if (kind.get(o) === 0x8B30) frag.set(p, o); return at.call(this, p, o); };
  const name = p => { const t = src.get(frag.get(p)) || ''; const i = t.indexOf('MaterialUniforms'); const u = i < 0 ? [] : t.slice(i, t.indexOf('}', i)).match(/\bm_\w+/g) || [];
    return 'len=' + t.length + ' ' + [...new Set(u)].slice(0, 6).join(',') + ' | ' + [...new Set((t.slice(0, 3000).match(/#define +[A-Z_0-9]+/g) || []).map(x => x.slice(8)))].slice(0, 14).join(' '); };
  const timed = (f, key) => function (o, q) { const t = performance.now(), v = f.apply(this, arguments), d = performance.now() - t; cost.set(o, (cost.get(o) || 0) + d); return v; };
  P.compileShader = timed(cs); P.getShaderParameter = timed(gs);
  P.getProgramParameter = function (p, q) { const t = performance.now(), v = gp.call(this, p, q), d = performance.now() - t; const all = d + (cost.get(p) || 0) + (cost.get(frag.get(p)) || 0);
    if (q === 0x8B82 && !M.seen.has(p)) { M.seen.add(p); M.linkMs += all;
      if (viewLinks.on) {
        if (viewLinks.rows.length < 24) viewLinks.rows.push([performance.now(), all, p]);
        else viewLinks.dropped++;
      }
      if (all > 60) post({seg: 'log', page_ms: Math.round(performance.now()), text: 'GLSLOW ' + Math.round(all) + ' ms ' + name(p)}); } return v; };
  P.linkProgram = function (p) { M.prog++; M.links++; const t = performance.now(); const v = link.call(this, p); cost.set(p, performance.now() - t); return v; };
  P.deleteProgram = function (p) { if (p) M.prog--; return del.call(this, p); };
  // 引擎日志里的预热和载入分段一起带回来，手机上没有别的办法看控制台
  for (const n of ['log', 'warn', 'error']) { const o = console[n]; console[n] = function () { const t = String(arguments[0]);
    if (/^(\[(boot|warm|warm-trace|city|nyc|sf|tokyo|perf|pf10e|boss-aid|net01)\]|PF109B|PF113A)|未就绪|没补上/.test(t) || /SCRIPT ERROR|ERROR:/.test(t)) post({seg: 'log', page_ms: Math.round(performance.now()), text: t.slice(0, 600)}); return o.apply(this, arguments); }; }
  addEventListener('webglcontextlost', () => { M.lost++; post({seg: 'ctx_lost', page_ms: performance.now()}); }, true);
  addEventListener('error', e => { if (M.errors.length < 20) { M.errors.push(String(e.message)); post({seg: 'js_error', text: String(e.message)}); } });
  const mb = v => Math.round(v / 104857.6) / 10;
  window.__mem_snap = () => JSON.stringify({wasm_mb: M.wasm ? mb(M.wasm.buffer.byteLength) : null, js_mb: performance.memory ? mb(performance.memory.usedJSHeapSize) : null,
    prog: M.prog, links: M.links, link_ms: Math.round(M.linkMs), pk: window.__pkGL ? window.__pkGL.s() : null, lost: M.lost, size: innerWidth + 'x' + innerHeight, vis: document.visibilityState});
  window.__pfRoutePost = r => {
    if (window.__jsTime) r.js_ms = window.__jsTime();
    if (window.__glCount) r.gl_calls = window.__glCount();
    if (window.__glBuf) r.gl_buf = window.__glBuf();
    if (window.__glGpu) r.gl_gpu = window.__glGpu();
    if (window.__glKeepCheck) r.gl_keep = window.__glKeepCheck();
    if (window.__glAB) r.gl_ab = window.__glAB();
    if (viewLinks.on) {
      r.view_links = viewLinks.rows.map(([end, ms, program]) => ({page_ms: Math.round(end), ms: Math.round(ms * 10) / 10, material: name(program)}));
      r.view_links_dropped = viewLinks.dropped;
      viewLinks.rows.length = viewLinks.dropped = 0;
    }
    // 首进之后到第三机位结束。只读已有链接状态，不添加额外的 GPU 同步查询。
    viewLinks.on = window.__pfTraceViewLinks === true && /[.](enter1|near|mid)$/.test(r.seg);
    if (r.seg === 'boot') {
      const c = document.getElementById('canvas');
      r.device = {ua: navigator.userAgent, dpr: devicePixelRatio, inner: [innerWidth, innerHeight], canvas: c ? [c.width, c.height] : null,
        res: performance.getEntriesByType('resource').filter(e => /\.(wasm|pck)$/.test(e.name)).map(e => ({n: e.name.split('/').pop(), end_ms: Math.round(e.responseEnd), bytes: e.encodedBodySize}))};
    }
    post(r);
  };
  setInterval(() => post({seg: 'beat', page_ms: Math.round(performance.now()), snap: JSON.parse(window.__mem_snap())}), 10000);
})();</script>"""


# 诊断用：给所有图形接口和几个浏览器接口计时，长帧把耗时最多的调用带回来。本身有开销，量成绩时不开。
GLTIME = r"""<script>(() => {
  let sum = {}, n = {}, t0 = 0;
  const wrap = (o, k, tag) => { const f = o[k]; if (typeof f !== 'function') return; o[k] = function () { const t = performance.now(); try { return f.apply(this, arguments); } finally { const d = performance.now() - t; sum[tag + k] = (sum[tag + k] || 0) + d; n[tag + k] = (n[tag + k] || 0) + 1; } }; };
  const P = WebGL2RenderingContext.prototype;
  for (const k of Object.getOwnPropertyNames(P)) { const d = Object.getOwnPropertyDescriptor(P, k); if (d && typeof d.value === 'function' && k !== 'constructor') wrap(P, k, 'gl.'); }
  wrap(BaseAudioContext.prototype, 'createBuffer', 'audio.'); wrap(AudioBuffer.prototype, 'copyToChannel', 'audio.'); wrap(AudioBuffer.prototype, 'getChannelData', 'audio.');
  const raf = window.requestAnimationFrame.bind(window); let last = 0;
  window.requestAnimationFrame = cb => raf(ts => { const a = performance.now(); sum = {}; n = {}; try { return cb(ts); } finally { const d = performance.now() - a, gap = a - last; last = performance.now();
    if (d > 300 || gap > 300) { const top = Object.entries(sum).sort((x, y) => y[1] - x[1]).slice(0, 6).map(e => e[0] + ' ' + Math.round(e[1]) + 'ms×' + n[e[0]]).join(' ｜ '); console.log('[warm] 长帧 脚本 ' + Math.round(d) + ' 帧外 ' + Math.round(gap) + ' ｜ ' + top); } } });
})();</script>"""


def die_with_me():
    """把本进程放进「关闭即全部结束」的作业对象。外层超时强杀时 finally 不会执行，靠它收掉 Edge 窗口和试玩服。"""
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateJobObjectW.restype = k.GetCurrentProcess.restype = ctypes.c_void_p
    job = k.CreateJobObjectW(None, None)
    info = (ctypes.c_byte * 144)()      # JOBOBJECT_EXTENDED_LIMIT_INFORMATION，LimitFlags 在偏移 16
    ctypes.c_uint32.from_buffer(info, 16).value = 0x2000      # KILL_ON_JOB_CLOSE
    ok = k.SetInformationJobObject(ctypes.c_void_p(job), 9, ctypes.byref(info), 144) \
        and k.AssignProcessToJobObject(ctypes.c_void_p(job), ctypes.c_void_p(k.GetCurrentProcess()))
    if not ok:
        print("提示：作业对象没建成，强杀时要手动关测试窗口", file=sys.stderr)
    return job


def take_mutex(wait_min, serial=""):
    # 兼容旧批次和矩阵入口，避免测试 K20 时误占黑鲨。
    from runpy import run_path
    name = run_path(str(HERE / "pf66_phone.py"))["mutex_for"](MUTEX, serial)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateMutexW.restype = ctypes.c_void_p
    kernel.WaitForSingleObject.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
    handle = kernel.CreateMutexW(None, False, name)
    code = kernel.WaitForSingleObject(handle, 0) if handle else 0xFFFFFFFF
    end = time.monotonic() + wait_min * 60
    while code == 0x102 and time.monotonic() < end:
        # 对方可能分好几批跑，批与批之间会短暂放锁。隔久一点再看，不跟对方抢那几秒空档。
        print(time.strftime("%H:%M:%S"), "手机占用中，等待", flush=True)
        time.sleep(60)
        code = kernel.WaitForSingleObject(handle, 0)
    if code == 0x80:
        kernel.ReleaseMutex(ctypes.c_void_p(handle))      # 拿到的是别人异常留下的锁，不放掉的话下一个人还会遇到同样的提示
        raise SystemExit("上一个占用手机的进程异常退出，先人工核对旋转设置和端口映射，再重跑一次")
    if code != 0:
        raise SystemExit("手机正被其他项目占用（会话锁在用），稍后再试")
    return kernel, handle


def split_maps(text):
    """旧金山、东京铁塔在房间里只能撤离离开，所以各作一段的终点，后面的图重开页面再跑。"""
    groups = [[]]
    for name in text.split(","):
        groups[-1].append(name)
        if name in ("sfgate", "tokyo_tower"):
            groups.append([])
    return [",".join(g) for g in groups if g]


# 只在测量页观察真实桥。应用完成、基线抵达和导航恢复是三个时刻，不能把总耗时算作准备超时。
ENTRY_TIMING = r"""<script>(() => {
  const bridge = window.XiuxianTransport;
  if (!bridge) return;
  let sample;
  const mark = key => {
    if (!sample || key in sample) return;
    sample[key] = +(performance.now() - sample.click_ms).toFixed(2);
    if (key === 'sweep_start' || key === 'sweep_end') sample[key + '_links'] = window.__pf149Links();
  };
  window.__pf149Begin = target => { sample = {target, click_ms: performance.now(), submissions: 0}; };
  window.__pf149Mark = mark;
  const start = bridge.start, change = bridge.switchScene, applied = bridge.applied;
  bridge.start = function (receiver) {
    return start.call(this, (kind, json, bytes) => {
      if (sample && kind === 'baseline') {
        const h = JSON.parse(json);
        if (h.scene?.mapId === sample.target && !sample.round) {
          sample.round = h.recoveryId;
          mark('baseline');
        }
      }
      return receiver(kind, json, bytes);
    });
  };
  bridge.switchScene = function (...args) {
    const sent = change.apply(this, args);
    if (sent && sample && args[0] === sample.target) {
      sample.submissions++;
      mark('submitted');
    }
    return sent;
  };
  bridge.applied = function (round) {
    const ok = applied.call(this, round);
    if (ok && sample?.round === round) mark('applied');
    return ok;
  };
  const post = window.__pfRoutePost;
  window.__pfRoutePost = r => {
    if (sample && r.seg.startsWith(sample.target + '.enter')) {
      r.entry_timing = sample;
      sample = null;
    }
    return post(r);
  };
})();</script>"""


def build_page(site, args, maps):
    html = (site / "index.html").read_text(encoding="utf-8")
    game = ["--", "--max-lv", "--quality=none", "--map-route=" + maps, f"--mr-rounds={args.rounds}", f"--mr-secs={args.secs:g}", *args.args.split()]
    if not args.no_e01:
        game.insert(0, "--e01-on")
    html, count = re.subn(r'(const GODOT_CONFIG = \{"args":)\[[^\]]*\]', lambda m: m[1] + json.dumps(game), html)
    if count != 1:
        raise SystemExit("index.html 里找不到 GODOT_CONFIG 的 args")
    # 正常测量保持原样，诊断按段附上短链接，方便分辨揭幕和切换机位的首编。
    trace = "<script>window.__pfTraceViewLinks=true;</script>" if getattr(args, "trace_view_links", False) else ""
    timing = ENTRY_TIMING if "--mr-entry-timing" in game else ""
    # 诊断脚本要赶在引擎建图形上下文之前装好
    trace += "".join(f"<script>{(HERE / name).read_text(encoding='utf-8')}</script>" for name, on in (("gl_count.js", args.glcount), ("gl_buf.js", args.glbuf), ("gl_gpu.js", args.gpu), ("gl_keep_check.js", args.glkeep), ("gl_ab.js", args.glab), ("gl_src_dump.js", args.dumpsrc)) if on)
    probe = HOOK.replace("window.__mem_snap =", "window.__pf149Links = () => M.links; window.__mem_snap =") if timing else HOOK
    html, count = re.subn(r'(<script\b[^>]*\bsrc="index\.js"[^>]*>)', lambda m: (GLTIME if args.gltime else "") + trace + probe + '<script src="route_boot.js"></script>' + timing + m[1], html, count=1)
    if count != 1:
        raise SystemExit("index.html 里找不到 index.js")
    return html.encode("utf-8"), game


def bundle_boot():
    return subprocess.run(["node", "node_modules/esbuild/bin/esbuild", HERE / "route_boot.ts", "--bundle", "--platform=browser",
                           "--format=iife", "--target=es2020"], cwd=SERVER, check=True, capture_output=True).stdout


class Room:
    """只给这一轮测量用的试玩服。每轮新建账号，存档进度不会影响下一轮读数。"""

    def __init__(self, log, gate_return=False):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            self.port = s.getsockname()[1]
        self.log = open(log, "w", encoding="utf-8")
        self.proc = subprocess.Popen(["node", "--import", "tsx", HERE.parent / "net_local/play_server.mjs", f"--port={self.port}", f"--store=route-probe/{self.port}",
                                      *(["--pf165-gates"] if gate_return else []),
                                      # 固定 Boss 活动的抽签：PF_BOSS_ROLL=0 每次都来，0.99 一直不来，不设就照常随机
                                      *([f"--boss-roll={os.environ['PF_BOSS_ROLL']}"] if os.environ.get("PF_BOSS_ROLL") else [])],
                                     stdin=subprocess.PIPE if gate_return else None,
                                     cwd=SERVER, stdout=self.log, stderr=subprocess.STDOUT)
        for _ in range(120):
            if self.proc.poll() is not None:
                raise SystemExit(f"试玩服没起来，见 {log}")
            with socket.socket() as s:
                if s.connect_ex(("127.0.0.1", self.port)) == 0:
                    return
            time.sleep(0.5)
        self.close()
        raise SystemExit(f"试玩服 60 秒没监听，见 {log}")

    def close(self):
        subprocess.run(["taskkill", "/PID", str(self.proc.pid), "/T", "/F"], capture_output=True)
        self.log.close()
        # 文件存档同一时刻只许一个服用，所以按端口各开一份，用完即删
        shutil.rmtree(SERVER.parents[1] / "artifacts/route-probe" / str(self.port), ignore_errors=True)


class Run:
    def __init__(self, site, pages, boot):
        self.segs, self.beats, self.events, self.logs = [], [], [], []
        self.last = time.monotonic()
        self.done = threading.Event()
        self.on_seg = None
        self.group = 0
        self.room_port = 0
        self.gate_pipe = None  # 仅隔离进程可用，避免把站位参数发送到游戏服。
        self.urls = []
        self.stop_at = ""
        self.bad = ""
        self.links = []      # 活着的房间连接，--drop-at 用来模拟断网
        self.drop_at = ""
        self.capture = None
        self.src_out = None      # --dumpsrc 时存着色器源码的文件
        self.src_lock = threading.Lock()
        self.capture_origin = ""
        run = self

        class Handler(SimpleHTTPRequestHandler):
            extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".wasm": "application/wasm"}

            def end_headers(self):
                self.send_header("Cache-Control", "no-store")
                super().end_headers()

            def send_body(self, body, kind):
                self.send_response(200)
                self.send_header("Content-Type", kind)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def relay(self):
                """把房间的撮合请求和 WebSocket 原样转给试玩服，两头只搬字节。"""
                with socket.create_connection(("127.0.0.1", run.room_port), timeout=10) as up:
                    up.settimeout(None)
                    head = [f"{self.command} {self.path} HTTP/1.1"] + [f"{k}: {v}" for k, v in self.headers.items()]
                    if "Upgrade" not in self.headers:
                        # 普通请求用完就断，免得同一条连接上的下一个请求被一起转走
                        head = [line for line in head if not line.lower().startswith("connection:")] + ["Connection: close"]
                    up.sendall(("\r\n".join(head) + "\r\n\r\n").encode("latin-1"))
                    size = int(self.headers.get("Content-Length") or 0)
                    if size:
                        up.sendall(self.rfile.read(size))
                    self.close_connection = True

                    def back():
                        try:
                            while data := up.recv(65536):
                                self.connection.sendall(data)
                        except OSError:
                            pass
                        try:
                            self.connection.shutdown(socket.SHUT_RDWR)
                        except OSError:
                            pass

                    if "Upgrade" in self.headers:
                        run.links.append(self.connection)
                    worker = threading.Thread(target=back, daemon=True)
                    worker.start()
                    try:
                        while data := self.rfile.read1(65536):
                            up.sendall(data)
                    except OSError:
                        pass
                    # 普通请求发完就没有上行了，等回包走完再关
                    if "Upgrade" not in self.headers:
                        worker.join(30)

            def do_GET(self):
                if "Upgrade" in self.headers:
                    self.relay()
                    return
                path = self.path.split("?", 1)[0]
                if path == PAGE:
                    self.send_body(pages[int(re.search(r"\bg=(\d+)", self.path)[1])], "text/html; charset=utf-8")
                elif path == "/route_boot.js":
                    self.send_body(boot, "text/javascript")
                elif path == "/done.html":
                    self.send_body("<meta charset=utf-8>测试已结束，可以关闭此页。".encode(), "text/html; charset=utf-8")
                else:
                    super().do_GET()

            def do_POST(self):
                if self.path == "/src" and run.src_out:
                    with run.src_lock, run.src_out.open("ab") as out:
                        out.write(self.rfile.read(int(self.headers["Content-Length"])) + b"\n")
                    self.send_body(b"ok", "text/plain")
                    return
                if self.path.startswith("/capture/"):
                    # 仅显式启用的同源模拟页可写有限个视角。禁路径拼接、覆盖旧证据或上传无界请求。
                    # 诊断只接收约定的地图、方向和机位，路径、扩展名和重复检查仍由服务端控制。
                    match = re.fullmatch(
                        # 回厅只取允许正常退出两图的前两次，保持上传名称固定且数量有界。
                        # 手机和设置页只加两个固定名称，用于核对手机和桌面的控件是否被裁切。
                        r"/capture/(phone|settings|hub|(?:city|nyc)_hub[12]|city_pf182_(?:boss|crowd|cast|blast)|(?:city|sfgate|tokyo_tower|nyc)_(?:near|mid|far)"
                        r"|(?:sfgate|tokyo_tower|nyc)_edge_(?:n|ne|e|se|s|sw|w|nw)_(?:ground|air)"
                        r"|tokyo_tower_pf154_(?:low|mid|far)_[ab])", self.path)
                    length = self.headers.get("Content-Length", "")
                    if (run.capture is None or not match or self.headers.get("Origin") != run.capture_origin
                            or self.headers.get_content_type() != "image/png" or not re.fullmatch(r"[0-9]{1,8}", length)
                            or not 32 <= int(length) <= 16 * 1024 * 1024):
                        self.send_error(400)
                        return
                    data = self.rfile.read(int(length))
                    if len(data) != int(length) or not data.startswith(b"\x89PNG\r\n\x1a\n"):
                        self.send_error(400)
                        return
                    name = f"{run.capture.stem}_g{run.group}_{match[1]}.png"
                    try:
                        with run.capture.with_name(name).open("xb") as out:
                            out.write(data)
                    except OSError:
                        self.send_error(409)
                        return
                    self.send_body(b"ok", "text/plain")
                    return
                if self.path != "/report":
                    self.relay()
                    return
                data = json.loads(self.rfile.read(int(self.headers["Content-Length"])).decode("utf-8", "replace"))
                run.take(data)
                go = ""
                if data.get("seg") == run.stop_at:
                    go = "/done.html"
                elif data.get("seg") == "done":
                    # 切图失败就停在本次回报，避免下一页冲掉失败现场或继续计入成功样本。
                    if not run.bad:
                        go = run.urls[run.group + 1] if run.group + 1 < len(run.urls) else "/done.html"
                self.send_body(go.encode(), "text/plain")

            def log_message(self, *_):
                pass

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=str(site)))
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def take(self, data):
        self.last = time.monotonic()
        seg = data.get("seg")
        if seg == "beat":
            self.beats.append(data)
            return
        if seg == "log":
            self.logs.append([data["page_ms"], data["text"]])
            return
        if seg in ("ctx_lost", "js_error"):
            self.events.append(data)
            print("事件", data, flush=True)
            return
        data["group"] = self.group
        self.segs.append(data)
        # 等正常采样结束再站阵，不能用改站位后的镜头当作性能样本。
        if self.gate_pipe is not None and data.get("valid") is True and re.fullmatch(r"(sfgate|tokyo_tower)\.in[12]\.cache", seg):
            self.gate_pipe.write((seg.split(".")[0] + "\n").encode("ascii"))
            self.gate_pipe.flush()
        frames = data.get("frames") or data.get("black") or {}
        if not isinstance(frames, dict):      # 分脚本计时那几段的 frames 是帧数
            frames = {}
        print(f"{seg:22} fps {frames.get('fps', '-')} p95 {frames.get('p95', '-')} max {frames.get('max', '-')} "
              f"绘制 {data.get('draws', '-')} 面 {data.get('prims', '-')} 总 {data.get('total_ms', '-')} {data.get('page')}", flush=True)
        if seg == self.drop_at:
            self.cut()
        if self.on_seg:
            threading.Thread(target=self.on_seg, args=(data,), daemon=True).start()
        inner = (data.get("device") or {}).get("inner")
        if inner and inner[0] <= inner[1]:
            self.bad = f"画面是竖屏 {inner}，读数作废"
            self.done.set()
        # 页面正常上报结束并不代表进图成功。保留首条失败，避免只看进程退出码时误判。
        if data.get("valid") is False or (seg == "done" and data.get("ok") is False):
            self.bad = self.bad or f"无效路线 {data.get('failed_seg', seg)} {data.get('reason', '未完成')}"
        if seg in ("done", self.stop_at):
            self.done.set()

    def cut(self):
        for link in self.links:
            try:
                link.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
        print(f"已掐断 {len(self.links)} 条房间连接", flush=True)
        self.links.clear()

    def begin(self, group):
        self.group = group
        self.done.clear()
        self.last = time.monotonic()

    def wait(self, timeout, silence=150):
        end = time.monotonic() + timeout
        while not self.done.wait(1):
            if time.monotonic() > end:
                return "timeout"
            # 页面每 10 秒报一次心跳。长时间没有，说明页面崩了、被系统杀了或者切到后台。
            if time.monotonic() - self.last > silence:
                return "silent"
        time.sleep(2)
        return self.bad or "ok"


class Phone:
    def __init__(self, serial, browser):
        self.serial, self.browser = serial, browser
        self.saved, self.port, self.info = {}, None, {}

    def adb(self, *args, check=True):
        r = subprocess.run(["adb", "-s", self.serial, *args], capture_output=True, encoding="utf-8", errors="replace", timeout=30)
        if check and r.returncode:
            raise RuntimeError(f"adb {' '.join(args)}：{r.stderr.strip() or r.stdout.strip()}")
        return r.stdout.strip()

    def state(self):
        battery = self.adb("shell", "dumpsys battery")
        return {"temp_c": int(re.search(r"temperature: (\d+)", battery)[1]) / 10, "level": int(re.search(r"level: (\d+)", battery)[1]),
                "thermal": (re.search(r"Thermal Status: (\d+)", self.adb("shell", "dumpsys thermalservice")) or [None, None])[1]}

    def pss(self):
        """浏览器包名下所有进程（宿主、渲染）的 PSS 合计，MB。系统 WebView 渲染进程另按名字找。"""
        out = {}
        names = {line.split()[-1] for line in self.adb("shell", "ps -A -o NAME").splitlines()
                 if self.browser in line or "webview:sandboxed" in line or "webview:webview_service" in line}
        for name in names:
            # 取明细表的 TOTAL 首列。安卓 10 的摘要行写法不一样，明细行两个版本一致
            m = re.search(r"^\s+TOTAL\s+(\d+)", self.adb("shell", f"dumpsys meminfo '{name}'", check=False), re.M)
            if m:
                out[name] = round(int(m[1]) / 1024, 1)
        return {"total_mb": round(sum(out.values()), 1), "by": out}

    def open(self, pc_port, url):
        if "isKeyguardShowing=true" in self.adb("shell", "dumpsys window"):
            raise RuntimeError("手机锁屏，需要先解锁")
        if self.adb("reverse", "--list"):
            raise RuntimeError("手机上还有别人的端口映射，先核对是谁在用")
        self.info = {"model": self.adb("shell", "getprop ro.product.model"), "android": self.adb("shell", "getprop ro.build.version.release"),
                     "soc": self.adb("shell", "getprop ro.board.platform"), "before": self.state()}
        self.adb("reverse", "--no-rebind", f"tcp:{PHONE_PORT}", f"tcp:{pc_port}")
        self.port = PHONE_PORT
        for key, value in (("accelerometer_rotation", "0"), ("user_rotation", "1")):
            self.saved[key] = self.adb("shell", f"settings get system {key}")
            self.adb("shell", f"settings put system {key} {value}")
        # 从干净的浏览器进程开始，别的标签和上一轮的残留不混进内存读数。只停进程，不清数据
        self.adb("shell", f"am force-stop {self.browser}")
        time.sleep(2)
        self.adb("shell", "input keyevent WAKEUP")
        self.view(url)
        self.landscape()

    def landscape(self):
        """冷启动的浏览器会把屏幕转回竖屏，所以打开之后再锁一次，并以系统实际方向为准。"""
        for _ in range(12):
            for key, value in (("accelerometer_rotation", "0"), ("user_rotation", "1")):
                self.adb("shell", f"settings put system {key} {value}")
            # 安卓 11 改了这条命令的名字，两种都试，不认的那条会报错，忽略即可
            self.adb("shell", "wm set-user-rotation lock 1 2>/dev/null || wm user-rotation lock 1 2>/dev/null", check=False)
            time.sleep(1)
            if re.search(r"mRotation=1\b", self.adb("shell", "dumpsys window displays")):
                return
        raise RuntimeError("手机没能转成横屏")

    def view(self, path):
        self.adb("shell", f"am start -W -a android.intent.action.VIEW -d 'http://127.0.0.1:{self.port}{path}' -p {self.browser}")

    def shot(self, path):
        with open(path, "wb") as f:
            subprocess.run(["adb", "-s", self.serial, "exec-out", "screencap", "-p"], stdout=f, timeout=30)

    def close(self):
        if self.port is None:
            return
        steps = []
        # 先还方向再还自动旋转，反过来会让屏幕先跳一次
        steps += [partial(self.adb, "shell", f"settings put system {k} {v}") for k, v in reversed(self.saved.items())]
        steps += [partial(self.adb, "reverse", "--remove", f"tcp:{self.port}")]
        for step in steps:
            try:
                step()
            except Exception as e:
                print("收尾失败，需人工核对：", e, file=sys.stderr)
        if self.saved.get("accelerometer_rotation") == "1":
            self.adb("shell", "wm set-user-rotation free 2>/dev/null || wm user-rotation free 2>/dev/null", check=False)
        self.info["restored"] = {k: self.adb("shell", f"settings get system {k}") for k in self.saved}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--site", type=Path, required=True)
    ap.add_argument("--target", choices=["edge", "phone"], required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--maps", default="city,nyc,sfgate,tokyo_tower")
    ap.add_argument("--rounds", type=int, default=1)
    ap.add_argument("--secs", type=float, default=6)
    ap.add_argument("--args", default="", help="追加给游戏的参数，空格分隔。--mr-web-shot 另存各机位截图，截图轮不计性能")
    ap.add_argument("--drop-at", default="", help="某一段报完就掐断房间连接，验断线重连，如 city.near")
    ap.add_argument("--stop-at", default="", help="某一段报完就结束，只看开机时用 hub")
    ap.add_argument("--query", default="r=1", help="追加网址参数，如 nopk（关掉着色器后台编译补丁）、lowmem=1")
    ap.add_argument("--cdp-port", type=int, default=0, help="只限 edge：打开调试端口，供 cpu_profile.py 抓采样")
    ap.add_argument("--trace-view-links", action="store_true", help="仅列出首进各机位新增链接的时间和材质特征，最多 24 条")
    ap.add_argument("--gltime", action="store_true", help="诊断：长帧时列出最耗时的图形接口调用")
    ap.add_argument("--glcount", action="store_true", help="诊断：每段附每帧的图形接口调用次数和重复次数")
    ap.add_argument("--glbuf", action="store_true", help="PF-182：记 2D 合批缓冲在哪一帧新开、每帧画几遍画布")
    ap.add_argument("--gpu", action="store_true", help="PF-182：显卡每帧真实耗时，调画质时看还剩多少余量")
    ap.add_argument("--glab", action="store_true", help="诊断：状态去重补丁在同一次运行里来回开关，成对比每帧耗时")
    ap.add_argument("--dumpsrc", action="store_true", help="只限 edge，诊断：把引擎链接过的着色器源码存到结果旁边的 .src.jsonl")
    ap.add_argument("--uncap", action="store_true", help="电脑浏览器不锁帧，看离 120 帧还有多少余量（显示器只有 60 赫兹时用）")
    ap.add_argument("--glkeep", action="store_true", help="核对：状态去重补丁有没有漏设，抽样问浏览器的真实状态")
    ap.add_argument("--no-e01", action="store_true")
    ap.add_argument("--serial", default="")
    ap.add_argument("--browser", default="com.ume.browser.hs")
    ap.add_argument("--wait", type=float, default=0, help="手机被占用时最多等几分钟，缺省不等")
    ap.add_argument("--timeout", type=float, default=1200)
    args = ap.parse_args()
    site = args.site.resolve()
    if args.out.exists():
        raise SystemExit(f"结果已存在，换个名字：{args.out}")
    if args.target == "phone" and not args.serial:
        raise SystemExit("手机要用 --serial 指定")
    args.out.parent.mkdir(parents=True, exist_ok=True)
    # 重进要保留原页面和原席。普通采样仍按地图分页，不自动移动玩家。
    gate_return = "--mr-pf165-roundtrip" in args.args.split()
    if gate_return and ("--mr-pf165" not in args.args.split() or args.rounds not in (1, 2)
                        or not set(args.maps.split(",")) <= {"sfgate", "tokyo_tower", "nyc", "city"}):
        ap.error("回厅路线只支持四图缓存自检和一至两轮")
    groups = [args.maps] if gate_return else split_maps(args.maps)
    job = die_with_me()      # 句柄要一直拿着，进程结束时系统关它
    built = [build_page(site, args, maps) for maps in groups]
    lock = take_mutex(args.wait, args.serial) if args.target == "phone" else None
    boot = bundle_boot()
    run = Run(site, [page for page, _ in built], boot)
    if args.dumpsrc:
        run.src_out = args.out.with_suffix(".src.jsonl")
    if "--mr-web-shot" in args.args.split():
        run.capture = args.out
        # 黑鲨经端口转发，浏览器看到的是手机固定端口。只接受本次实际测试页的来源。
        run.capture_origin = f"http://127.0.0.1:{PHONE_PORT if args.target == 'phone' else run.port}"
    room = None
    result = {"site": site.name, "pck_bytes": (site / "index.pck").stat().st_size, "target": args.target, "args": [game for _, game in built], "started": time.strftime("%F %T")}
    phone = proc = profile = None
    try:
        room = Room(args.out.with_suffix(".room.log"), gate_return)
        run.gate_pipe = room.proc.stdin
        run.room_port = room.port
        run.drop_at = args.drop_at
        run.stop_at = args.stop_at
        urls = [f"{PAGE}?{args.query}&g={i}&seat=r{int(time.time())}g{i}" for i in range(len(groups))]
        run.urls = urls
        if args.target == "phone":
            phone = Phone(args.serial, args.browser)
            pss = result["pss"] = {}
            # 两页都会上报大厅。保留原字段供旧读数器使用，按页读数另存以免第二页覆盖第一段。
            by_group = result["pss_by_group"] = {}

            def on_seg(data):
                # 只在一段采完、下一段还在等待稳定时查，避免 dumpsys 落进采样窗口
                if data["seg"] == "hub" or data["seg"].endswith((".near", ".back1")):
                    sample = {**phone.pss(), **phone.state()}
                    by_group.setdefault(str(data["group"]), {})[data["seg"]] = sample
                    pss[data["seg"]] = sample
                if data["seg"].endswith(".near") or data["seg"] == "hub":
                    phone.shot(args.out.with_name(f"{args.out.stem}_{data['seg']}.png"))

            run.on_seg = on_seg
            phone.open(run.port, urls[0])
        else:
            profile = tempfile.mkdtemp(prefix="xian_route_")
            # 隔离档首次启动若经兼容层重启，原进程号会失效，显卡采样和临时目录清理都找不到本轮浏览器。
            proc = subprocess.Popen([EDGE, "--edge-skip-compat-layer-relaunch", f"--user-data-dir={profile}", "--window-size=1280,800", "--window-position=0,0", "--no-first-run",
                                     "--no-default-browser-check", "--mute-audio", "--autoplay-policy=no-user-gesture-required", "--use-angle=d3d11",
                                     "--ignore-gpu-blocklist", "--disable-features=CalculateNativeWinOcclusion", "--disable-renderer-backgrounding",
                                     "--disable-backgrounding-occluded-windows", "--enable-precise-memory-info", *(["--disable-gpu-vsync", "--disable-frame-rate-limit"] if args.uncap else []), *([f"--remote-debugging-port={args.cdp_port}", "--remote-allow-origins=*"] if args.cdp_port else []), f"http://127.0.0.1:{run.port}{urls[0]}"])
        result["status"] = run.wait(args.timeout)
        for i in range(1, len(groups)):
            if result["status"] != "ok":
                break
            run.begin(i)      # 页面收到上一段的回包后会自己跳到下一段
            result["status"] = run.wait(args.timeout)
        if gate_return and result["status"] == "ok":
            # 只看回城画面会漏掉阵亡和异常退出。逐图核对服务端完成的免费阵次数与客户端往返。
            log = args.out.with_suffix(".room.log").read_text("utf-8", errors="replace")
            for key in ("sfgate", "tokyo_tower"):
                want = args.maps.split(",").count(key) * args.rounds
                count = log.count("PF165 GATE out " + key + " ")
                backs = sum(bool(re.fullmatch(key + r"\.out[12]\.cache", x["seg"])) for x in run.segs)
                if count != want or backs != want:
                    result["status"] = f"{key} 撤离次数不符，服务端 {count} 回厅 {backs} 预期 {want}"
        if phone:
            phone.info["after"] = phone.state()
            if result["status"] != "ok":
                phone.shot(args.out.with_name(f"{args.out.stem}_fail.png"))
    except Exception as e:
        result["status"] = f"error: {e}"
    finally:
        if phone:
            phone.close()
            result["phone"] = phone.info
        if proc:
            subprocess.run(["taskkill", "/PID", str(proc.pid), "/T", "/F"], capture_output=True)
            time.sleep(1)
            shutil.rmtree(profile, ignore_errors=True)
        if room:
            room.close()
        if lock:
            lock[0].ReleaseMutex(ctypes.c_void_p(lock[1]))
        run.server.shutdown()
        result.update(segs=run.segs, events=run.events, logs=run.logs, beats=run.beats)
        args.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\r\n")
    print("状态", result["status"], "→", args.out)
    return 0 if result["status"] == "ok" else 1


if __name__ == "__main__":
    sys.exit(main())

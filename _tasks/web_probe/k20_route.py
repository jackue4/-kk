"""PF-182 Redmi K20 专用入口：同一条 route_probe 路线，换成 K20 上的 WebView 测试宿主和能在它上面启动的引擎。

用法（在 xiuxian-RPG/ 下）：
  python -I -X utf8 游戏源码/_tasks/web_probe/k20_route.py --site <站点> --out artifacts/k20-opt-1222/x.json --maps city
  其余参数同 route_probe.py，另加：
    --reserve=352   引擎实例化后立即把 wasm 堆扩到这么多 MiB，用来核对「加载途中扩容失败」的崩溃
    --silence=300   页面多少秒没有心跳就判定崩溃
    --serial=<序列号> --host=com.android.chrome
                    换一台手机。没装测试宿主的机器用它自带的 Chrome（三星 A31 就这样测），引擎用站点里的原版，不转换

和 route_probe 的三处不同，都只作用于测试页，不改站点里的文件：
  · 系统 WebView 92 不认 wasm 异常指令。index.wasm 换成 strip_eh.mjs 转出来的版本，按原文件摘要缓存。
  · 缺 Object.hasOwn，页面最前面补上。
  · 宿主只放行 http://127.0.0.1:39795/go/<编号>，首页在这个地址上直接给出，再把地址改回正常测量网址。
宿主自带帧率角标，会多一次很小的叠加绘制，前后两版口径相同。
"""
import argparse
from functools import partial
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import threading
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
K20_HOST = "com.bladeblocks.webtest.fps"
SERIAL = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--serial=")), "3b27bf5")
HOST = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--host=")), K20_HOST)
# 渲染进程的名字：测试宿主用系统 WebView 的，浏览器用自己的。方括号免得 pgrep 找到这条命令自己
RENDER = "webview:sandboxed_process0" if HOST in (K20_HOST, "com.ume.browser.hs") else HOST + ":[s]andboxed_process"      # 黑鲨系统浏览器也是系统 WebView 的壳，标识写着 Chrome 83，内核跟着系统走
GO = "/go/00000000-0000-4000-8000-000000000182"
FULL = "<script>addEventListener('pointerup',()=>document.documentElement.requestFullscreen({navigationUI:'hide'}).catch(e=>console.log('[perf] 全屏没成 '+e)),{once:true,capture:true});</script>"
# --inject=<文件.js>：排在页面最前面的一段脚本，试网页侧改法用，不用重新打包
INJECT = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--inject=")), "")
INJECT = "<script>" + Path(INJECT).read_text(encoding="utf-8") + "</script>" if INJECT else ""
POLYFILL = ("" if HOST == K20_HOST else FULL) + INJECT + "<script>if(!Object.hasOwn)Object.hasOwn=(o,k)=>Object.prototype.hasOwnProperty.call(o,k);</script>"

spec = importlib.util.spec_from_file_location("route_probe", HERE / "route_probe.py")
rp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rp)
rp.PHONE_PORT = 39795
opts = argparse.Namespace(reserve=0, silence=300.0)


def engine(site):
    src = site / "index.wasm"
    if HOST != K20_HOST:
        return src.read_bytes()
    cache = ROOT / "artifacts/k20-opt-1222/wasm"
    cache.mkdir(parents=True, exist_ok=True)
    tool = HERE / "strip_eh.mjs"
    key = hashlib.sha256(src.read_bytes() + tool.read_bytes()).hexdigest()[:16]
    out = cache / f"{key}.wasm"
    if not out.exists():
        subprocess.run(["node", tool, src, out], check=True)
    return out.read_bytes()


class K20Run(rp.Run):
    def __init__(self, site, pages, boot):
        wasm = engine(site)
        super().__init__(site, pages, boot)
        run, base = self, self.server.RequestHandlerClass.func
        marks = Path(opts.out).with_suffix(".draws.jsonl") if opts.gldraw else None

        class Handler(base):
            def do_POST(self):
                if self.path != "/glmark":
                    return super().do_POST()
                # 显卡崩了页面就没了，所以来一条落盘一条。
                with open(marks, "ab") as f:
                    f.write(self.rfile.read(int(self.headers["Content-Length"])) + b"\n")
                run.last = time.monotonic()
                self.send_body(b"", "text/plain")

            def do_GET(self):
                path = self.path.split("?", 1)[0]
                if path == GO:
                    # 地址先换回测量网址，页面里的相对路径和席位参数才和电脑上一致。
                    url = run.urls[run.group]
                    page = pages[int(re.search(r"\bg=(\d+)", url)[1])].decode("utf-8")
                    first = f"<script>history.replaceState(null,'',{url!r});</script>"
                    page, n = re.subn(r"<head[^>]*>", lambda m: m[0] + first, page, count=1)
                    self.send_body(page.encode("utf-8") if n else b"no head", "text/html; charset=utf-8")
                elif path == "/index.wasm":
                    self.send_body(wasm, "application/wasm")
                elif path == "/index.js" and opts.heap:
                    # 只在这一次测量里换预占大小，站点文件不动：--heap=起始MB,上限MB
                    text = (site / "index.js").read_text(encoding="utf-8")
                    first, top = opts.heap.split(",")
                    text, n = re.subn(r"for \(const mb of \[[\d, ]+\]\)", f"for (const mb of [{first}])", text)
                    text, m = re.subn(r"make\(mb, \d+\)", f"make(mb, {top})", text)
                    if n != 1 or m != 1:
                        raise SystemExit("这个站点没打 patch_wasm_memory.py，--heap 用不了")
                    self.send_body(text.encode("utf-8"), "text/javascript")
                else:
                    super().do_GET()

        self.server.RequestHandlerClass = partial(Handler, directory=str(site))

    def wait(self, timeout, silence=0):
        self.clock_start()
        try:
            return self.watch(timeout)
        finally:
            self.clock_stop()

    def watch(self, timeout):
        end = time.monotonic() + timeout
        since = time.strftime("%m-%d %H:%M:%S.000")
        threading.Thread(target=self.threads, daemon=True).start()
        threading.Thread(target=self.gpu, daemon=True).start()
        checked = 0.0
        while not self.done.wait(1):
            now = time.monotonic()
            if now > end:
                return "timeout"
            if now - self.last > opts.silence:
                return "silent"
            # 引擎在 wasm 里越界或主动中止后不会再出画面，页面心跳却还在，等满超时没有意义。
            trap = [e for e in self.events if e.get("seg") == "js_error" and re.search(r"RuntimeError|Aborted|unreachable|out of memory", str(e.get("text")))]
            if trap:
                print("引擎停了：" + str(trap[0].get("text")), flush=True)
                time.sleep(3)
                return "wasm_trap"
            # 渲染进程被系统杀掉或自己崩溃时页面不会再说话，直接看宿主日志，不用等满静默时间。
            if now - checked > 6:
                checked = now
                # 宿主和渲染进程一起没了时不会留下 rendererGone，只能看进程还在不在。
                self.lost = 0 if self.space() else getattr(self, "lost", 0) + 1
                if self.lost >= 3 and self.events:
                    print("测试宿主的进程不见了", flush=True)
                    return "renderer_gone"
                log = subprocess.run(["adb", "-s", SERIAL, "logcat", "-d", "-v", "time", "-T", since], capture_output=True,
                                     encoding="utf-8", errors="replace", timeout=30).stdout
                gone = [x for x in log.splitlines() if "rendererGone" in x or "crash detected" in x]
                if gone:
                    print("渲染进程没了：" + gone[-1], flush=True)
                    return "renderer_gone"
        time.sleep(2)
        return self.bad or "ok"

    def take(self, data):
        data["host_t"] = time.time()
        super().take(data)
        # 测试代码 gd=hold 会把这一组设置多留一会儿，趁这时截图对画面
        if "gd=hold" in str(data.get("seg")):
            self.held = getattr(self, "held", 0) + 1
            png = subprocess.run(["adb", "-s", SERIAL, "exec-out", "screencap", "-p"], capture_output=True, timeout=20).stdout
            Path(opts.out).with_name(f"{Path(opts.out).stem}_h{self.held:02d}.png").write_bytes(png)

    # 每 3 秒读一次关键线程用掉的处理器时间。主线程、显卡线程都没占满还是慢，就是显卡自己跟不上。
    THREADS = {"CrRendererMain": "主线程", "Chrome_InProcGp": "显卡线程", "RenderThread": "系统渲染", "VizWebView": "合成", "Compositor": "页面合成", "AudioWorklet": "声音"}

    def threads(self):
        cmd = ("for p in $(pgrep -f %s) $(pgrep -f %s); do for t in /proc/$p/task/*; do read -r n < $t/comm 2>/dev/null; "
               "case \"$n\" in %s) echo \"$n $(cat $t/stat)\";; esac; done; done; for c in 0 6 7; do echo hz $c $(cat /sys/devices/system/cpu/cpu$c/cpufreq/stats/time_in_state); done; "
               "echo up $(cat /proc/uptime)") % (RENDER, HOST, "|".join(k + "*" for k in self.THREADS))
        last, at = {}, 0.0
        clock = {}
        while not self.done.wait(2):
            try:
                out = subprocess.run(["adb", "-s", SERIAL, "shell", cmd], capture_output=True, encoding="utf-8", errors="replace", timeout=15).stdout
            except subprocess.TimeoutExpired:
                continue
            now, up, cores = {}, 0.0, {}
            mhz = {}
            for row in out.splitlines():
                if row.startswith("hz "):
                    # 各档主频累计停留时间（10 毫秒一格），两次之差就是这几秒的实际平均主频，空转的最低档不算
                    core, *v = row.split()[1:]
                    spent = {int(f): int(n) for f, n in zip(v[::2], v[1::2])}
                    if core in clock:
                        used = {f: n - clock[core].get(f, 0) for f, n in spent.items() if f > 700000 and n > clock[core].get(f, 0)}
                        mhz[core] = round(sum(f * n for f, n in used.items()) / max(sum(used.values()), 1) / 1000)
                    clock[core] = spent
                    continue
                if row.startswith("up "):
                    up = float(row.split()[1])
                    continue
                name, _, rest = row.partition(" ")
                tail = rest.rpartition(")")[2].split()
                if len(tail) > 12:
                    now[(name, rest.split(" ", 1)[0])] = int(tail[11]) + int(tail[12])
                    if name.startswith("CrRendererMain"):
                        cores[rest.split(" ", 1)[0]] = tail[36]
            if last and up > at:
                use = {}
                for k, v in now.items():
                    if k in last:
                        label = next((t for n, t in self.THREADS.items() if k[0].startswith(n)), k[0])
                        use[label] = max(use.get(label, 0), round((v - last[k]) / (up - at)))
                print(time.strftime("%H:%M:%S"), "线程%", " ".join(f"{k} {v}" for k, v in sorted(use.items(), key=lambda x: -x[1])),
                      f"主频 超大核 {mhz.get('7', '-')} 大核 {mhz.get('6', '-')} 小核 {mhz.get('0', '-')} 主线程在 {'/'.join(cores.values())}", flush=True)
            last, at = now, up

    def gpu(self):
        """三星的机器能读显卡占用率和主频。占用 × 主频 × 帧时间 = 一帧花的显卡周期，不受降频影响。
        高通不给主频，只有忙碌时间和总时间，主频记 1，看占用就行。两种文件都没有就直接退出。"""
        cmd = ("if [ -r /sys/kernel/gpu/gpu_clock ]; then cd /sys/kernel/gpu; while true; do echo $(cat gpu_busy gpu_clock gpu_max_clock); sleep 0.1; done; "
               "elif cd /sys/class/kgsl/kgsl-3d0 2>/dev/null; then while true; do set -- $(cat gpubusy); "
               "[ \"${2:-0}\" -gt 0 ] && echo $(($1 * 100 / $2)) 1000 1000; sleep 0.1; done; fi")
        p = subprocess.Popen(["adb", "-s", SERIAL, "shell", cmd], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, encoding="utf-8", errors="replace")
        rows, t0 = [], time.time()
        self.busy = []
        for line in p.stdout:
            n = [int(x) for x in re.findall(r"\d+", line)]
            if len(n) == 3:
                rows.append(n)
                self.busy.append((time.time(), n[0]))
            if time.time() - t0 >= 1.0 and rows:
                k = len(rows)
                print(time.strftime("%H:%M:%S"), "显卡占用", round(sum(v[0] for v in rows) / k), "主频", round(sum(v[1] for v in rows) / k / 1000),
                      "周期", round(sum(v[0] * v[1] for v in rows) / k / 1e5), "上限", rows[-1][2] // 1000, flush=True)
                rows, t0 = [], time.time()
            if self.done.is_set():
                break
        p.kill()

    # 高通的主频文件不给读，系统跟踪服务却肯报每次变频。占用 99% 可能只是跑在低频，不看主频会误判。
    CLOCK = ('buffers: { size_kb: 4096 fill_policy: RING_BUFFER } data_sources: { config { name: "linux.ftrace" ftrace_config '
             '{ ftrace_events: "power/gpu_frequency" } } } duration_ms: 1200000')
    CLOCK_FILE = "/data/misc/perfetto-traces/pf_gpu.pb"

    def clock_start(self):
        def sh(cmd):
            return subprocess.run(["adb", "-s", SERIAL, "shell", cmd], capture_output=True, encoding="utf-8", errors="replace", timeout=20).stdout.strip()
        if sh("[ -r /sys/kernel/gpu/gpu_clock ] && echo 1") == "1":
            return
        self.boot0 = time.time() - float(sh("cat /proc/uptime").split()[0])
        self.clock_pid = sh(f"rm -f {self.CLOCK_FILE}; echo '{self.CLOCK}' | perfetto --background --txt -c - -o {self.CLOCK_FILE} 2>/dev/null").split()[-1:]

    def clock_stop(self):
        """每段配上显卡占用、平均主频和折算负载（占用 × 主频 ÷ 最高主频），写进结果。"""
        if not getattr(self, "clock_pid", None):
            return
        subprocess.run(["adb", "-s", SERIAL, "shell", f"kill {self.clock_pid[0]}; sleep 1.5"], timeout=20)
        raw = subprocess.run(["adb", "-s", SERIAL, "exec-out", "cat", self.CLOCK_FILE], capture_output=True, timeout=60).stdout
        steps = sorted((self.boot0 + t / 1e9, khz / 1000) for t, khz in gpu_steps(raw))
        # 原始读数也留着：占用 × 主频 ÷ 帧数 = 一帧的显卡周期，和降频、主线程快慢都无关，单项对照按它比（_tasks/perf/bs4s_gpu_cycles.py）
        Path(opts.out).with_suffix(".gpu.json").write_text(json.dumps({"busy": [[round(t, 3), b] for t, b in getattr(self, "busy", [])],
            "steps": [[round(t, 3), round(m)] for t, m in steps]}), encoding="utf-8")
        top = 670.0
        for s in self.segs:
            f = s.get("frames")
            if not isinstance(f, dict) or not f.get("fps") or not steps:
                continue
            end, begin = s["host_t"], s["host_t"] - f["n"] / f["fps"]
            busy = [b for t, b in getattr(self, "busy", []) if begin <= t <= end]
            total, at, mhz = 0.0, begin, next((m for t, m in reversed(steps) if t <= begin), 0.0)
            for t, m in steps:
                if begin < t < end:
                    total, at, mhz = total + mhz * (t - at), t, m
            mean = (total + mhz * (end - at)) / max(end - begin, 0.001)
            use = sum(busy) / len(busy) if busy else 0
            if mean < 100:      # 还没变过频，不知道在哪一档
                continue
            s["gpu_clock"] = {"busy": round(use), "mhz": round(mean), "load": round(use * mean / top)}

    def space(self):
        """32 位渲染进程先用光的常常是地址，不是物理内存，所以虚拟占用也要记。"""
        cmd = f"for p in $(pgrep -f {RENDER}); do grep -E '^Vm(Peak|Size|RSS)' /proc/$p/status; done"
        out = subprocess.run(["adb", "-s", SERIAL, "shell", cmd], capture_output=True, encoding="utf-8", errors="replace", timeout=20).stdout
        # 按名字找会连这条命令自己的 shell 一起找到，驻留最大的才是渲染进程。
        rows = [[int(v) // 1024 for v in m] for m in re.findall(r"VmPeak:\s+(\d+).*?VmSize:\s+(\d+).*?VmRSS:\s+(\d+)", out, re.S)]
        mb = dict(zip(("Peak", "Size", "RSS"), max(rows, key=lambda r: r[2]))) if rows else {}
        if mb.get("RSS", 0) > 30:
            wasm = [e.get("wasm_mb") for e in self.events if e.get("wasm_mb")]
            print(time.strftime("%H:%M:%S"), "地址", mb.get("Size"), "峰值", mb.get("Peak"), "驻留", mb.get("RSS"), "堆", wasm[-1] if wasm else "-", flush=True)
        return bool(rows)


def gpu_steps(raw):
    """从 perfetto 文件里拆出 gpu_frequency 事件 [(纳秒, 千赫)]，不装解析工具。"""
    def var(b, i):
        v = s = 0
        while True:
            c = b[i]
            i += 1
            v |= (c & 127) << s
            s += 7
            if c < 128:
                return v, i

    def fields(b):
        i = 0
        while i < len(b):
            k, i = var(b, i)
            if k & 7 == 0:
                v, i = var(b, i)
            elif k & 7 == 2:
                n, i = var(b, i)
                v, i = b[i:i + n], i + n
            elif k & 7 in (1, 5):
                n = 8 if k & 7 == 1 else 4
                v, i = b[i:i + n], i + n
            else:
                return
            yield k >> 3, v

    out = []
    for f, packet in fields(raw):
        for f2, bundle in fields(packet) if f == 1 else ():
            for f3, event in fields(bundle) if f2 == 1 and isinstance(bundle, bytes) else ():
                if f3 != 2 or not isinstance(event, bytes):
                    continue
                e = dict(fields(event))
                if isinstance(e.get(332), bytes):
                    out.append((e[1], dict(fields(e[332])).get(2, 0)))
    return out


class K20Phone(rp.Phone):
    def open(self, pc_port, url):
        # 整轮没有触摸，默认 30 秒熄屏会把页面切到后台。close() 会按原值还原。
        self.saved["screen_off_timeout"] = self.adb("shell", "settings get system screen_off_timeout")
        self.adb("shell", "settings put system screen_off_timeout 1800000")
        super().open(pc_port, url)

    def view(self, _path):
        if HOST != K20_HOST:
            # 浏览器的地址栏占掉四分之一画面，读数会偏好看。页面收到第一下点按就进全屏，这里替人点一下
            super().view(_path)
            self.fill()
            return
        # 这台机器上带 -W 会一直等不到返回。
        self.adb("shell", f"am start -n {HOST}/.Main -d http://127.0.0.1:{self.port}{GO}")

    def fill(self):
        """点一下进全屏，并核对真的进去了。系统浏览器会弹自己的升级窗盖住游戏，见到就按返回关掉，绝不点「立刻升级」。"""
        look = lambda: self.adb("shell", "uiautomator dump /data/local/tmp/ui.xml >/dev/null 2>&1; cat /data/local/tmp/ui.xml", check=False)
        for _ in range(8):
            time.sleep(4)
            ui = look()
            if re.search(r"立刻升级|立即升级|检测到最新版本|稍后", ui):
                print("浏览器弹了升级窗，按返回关掉", flush=True)
                self.adb("shell", "input keyevent BACK")
                continue
            # 控件名各家不同，看网页那块是不是顶满了窗口的高。系统导航条占的一条边不归网页管
            tall = [int(b) - int(a) for a, b in re.findall(r'class="android.webkit.WebView"[^>]*bounds="\[\d+,(\d+)\]\[\d+,(\d+)\]"', ui)]
            if ("url_bar" not in ui and "toolbar_container" not in ui) or max(tall, default=0) >= 1070:
                print("已进全屏", flush=True)
                return
            self.adb("shell", "input tap 1200 560")
        print("提醒：没进全屏，画布比实际玩的时候小", flush=True)

    def close(self):
        if self.port is None and "screen_off_timeout" in self.saved:
            self.adb("shell", f"settings put system screen_off_timeout {self.saved['screen_off_timeout']}")
        super().close()
        self.adb("shell", f"am force-stop {HOST}", check=False)


def page_with_polyfill(build):
    def wrapped(site, args, maps):
        html, game = build(site, args, maps)
        text, n = re.subn(r"<head[^>]*>", lambda m: m[0] + POLYFILL + "".join(f"<script>{(HERE / name).read_text(encoding='utf-8')}</script>" for name, on in (("gl_upload.js", opts.glup), ("gl_draw.js", opts.gldraw), ("js_time.js", opts.jstime)) if on), html.decode("utf-8"), count=1)
        if n != 1:
            raise SystemExit("index.html 里找不到 head")
        return text.encode("utf-8"), game
    return wrapped


def relax_recovery(ms):
    """优化前的代码在这台手机上过不了进图后的 8 秒确认时限，量不到帧率。只在这次测量的页面脚本和试玩服里放宽，源码不动。"""
    bundle = rp.bundle_boot

    def relaxed():
        text, n = re.subn(rb"RECOVERY_TIMEOUT_MS = 8e3", b"RECOVERY_TIMEOUT_MS = %d" % ms, bundle())
        if n != 1:
            raise SystemExit("页面脚本里找不到确认时限")
        return text

    rp.bundle_boot = relaxed
    hook = ("export async function load(url, context, next) { const made = await next(url, context); "
            "if (!url.includes('/shared/constants.ts')) return made; const text = String(made.source); "
            f"const out = text.replace(/RECOVERY_TIMEOUT_MS\\s*=\\s*(8000|8e3)/, 'RECOVERY_TIMEOUT_MS = {ms}'); "
            "if (out === text) throw new Error('试玩服里找不到确认时限'); return { ...made, source: out }; }")
    start = "import { register } from 'node:module'; register('data:text/javascript,' + encodeURIComponent(" + json.dumps(hook) + "));"
    import base64
    # tsx 先注册、这里后注册，拿到的是已经转成 JS 的源码
    os.environ["NODE_OPTIONS"] = "--import=data:text/javascript;base64," + base64.b64encode(start.encode()).decode()


def main():
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--reserve", type=int, default=0)
    ap.add_argument("--silence", type=float, default=300)
    ap.add_argument("--heap", default="")
    ap.add_argument("--recover", type=int, default=0)
    ap.add_argument("--glup", action="store_true")
    ap.add_argument("--gldraw", action="store_true")
    ap.add_argument("--jstime", action="store_true")
    ap.add_argument("--out", default="k20.json")
    ap.parse_known_args(namespace=opts)
    rest = [a for a in sys.argv[1:] if a not in ("--glup", "--gldraw", "--jstime") and not re.match(r"--(reserve|silence|heap|recover|serial|host|inject)=", a)]
    if opts.reserve:
        old = "if (e[k] instanceof WebAssembly.Memory) M.wasm = e[k];"
        if rp.HOOK.count(old) != 1:
            raise SystemExit("测量钩子变了，--reserve 找不到落点")
        # 一次要不到就逐级往小试。结果写进日志，不能让钩子里的 catch 把失败吞掉。
        rp.HOOK = rp.HOOK.replace(old, "if (e[k] instanceof WebAssembly.Memory) { M.wasm = e[k]; const tried = []; "
                                  f"for (let mb = {opts.reserve}; mb > e[k].buffer.byteLength / 1048576; mb -= 16) {{ "
                                  "try { e[k].grow(mb * 16 - e[k].buffer.byteLength / 65536); tried.push(mb + ' ok'); break; } catch (x) { tried.push(mb + ' ' + x.message); } } "
                                  "console.log('[perf] K20 预留堆 ' + tried.join(' | ')); }")
    # 每次扩容记大小、耗时和成败。32 位渲染进程里失败时引擎只会报越界，看不出是要不到内存。
    rp.HOOK = rp.HOOK.replace("<script>", "<script>{const g = WebAssembly.Memory.prototype.grow; WebAssembly.Memory.prototype.grow = function (n) { "
                              "const from = this.buffer.byteLength / 1048576, t = performance.now(); let why = 'ok'; "
                              "try { return g.call(this, n); } catch (x) { why = String(x.message); throw x; } finally { "
                              "console.log('[perf] K20 扩容 ' + from + '→' + (from + n / 16) + ' MB ' + (performance.now() - t).toFixed(1) + ' ms ' + why); } }; }</script><script>", 1)
    if opts.recover:
        relax_recovery(opts.recover * 1000)
    rp.build_page = page_with_polyfill(rp.build_page)
    rp.Run, rp.Phone = K20Run, K20Phone
    sys.argv = [sys.argv[0], "--target", "phone", "--serial", SERIAL, "--browser", HOST, *rest]
    return rp.main()


if __name__ == "__main__":
    sys.exit(main())

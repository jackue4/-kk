r"""真机走查开机页：现成模拟包的真引擎 + 新开机页，经 adb reverse 从手机自带浏览器打开。
  python -I -X utf8 _tasks/boot_intro/phone_test.py <模拟包目录> [--serial 1614ce4a] [--browser com.ume.browser.hs] [--shots]
设备锁、横屏、端口映射、恢复都用 web_probe/route_probe.py 现成的。不改模拟包。结果在 artifacts/boot-signal/phone/。
--shots 会隔一秒截一张屏，截屏本身会卡手机，帧率只看不带它的那次。"""
import argparse
import ctypes
import http.server
import importlib.util
import json
import re
import threading
import time
from functools import partial
from pathlib import Path

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[1]
OUT = GAME.parent / "artifacts/boot-signal/phone"
spec = importlib.util.spec_from_file_location("route_probe", GAME / "_tasks/web_probe/route_probe.py")
route = importlib.util.module_from_spec(spec)
spec.loader.exec_module(route)

SPY = r"""<script>(()=>{
const inner=`let __gl,__g=[],__l=0;addEventListener('message',e=>{if(e.data.do==='gaps')new BroadcastChannel('gaps').postMessage({g:__g,w:__gl&&__gl.canvas.width,h:__gl&&__gl.canvas.height,at:performance.timeOrigin})});{const G=OffscreenCanvas.prototype.getContext;OffscreenCanvas.prototype.getContext=function(...a){__gl=G.apply(this,a);if(__gl){const d=__gl.drawArrays;__gl.drawArrays=function(...b){const n=performance.now();if(__l)__g.push([Math.round(__l),Math.round((n-__l)*10)/10]);__l=n;return d.apply(this,b)}}return __gl}};`;
const B=Blob;window.Blob=class extends B{constructor(p,o){if(typeof p?.[0]==='string'&&p[0].includes(';const paint=('))p=[inner+p[0]];super(p,o)}};
const W=Worker;let w=null;window.Worker=class extends W{constructor(...a){super(...a);if(!w&&String(a[0]).startsWith('blob:'))w=this}};
const log=[],main=[],warn=[];let prev=0,last='',asked=null;
for(const k of['warn','error']){const f=console[k];console[k]=(...a)=>{warn.push(a.join(' ').slice(0,200));f.apply(console,a)}}
addEventListener('error',e=>warn.push('error '+e.message));
(function f(n){if(prev&&n-prev>100)main.push([Math.round(prev),Math.round(n-prev)]);prev=n;requestAnimationFrame(f)})(performance.now());
const ask=()=>new Promise(r=>{if(!w)return r(null);const c=new BroadcastChannel('gaps');c.onmessage=e=>{c.close();r(e.data)};w.postMessage({do:'gaps'});setTimeout(()=>r(null),2500)});
const send=async end=>fetch('/__report',{method:'POST',body:JSON.stringify({end,log,main,warn:warn.slice(0,30),gaps:await asked,at:performance.timeOrigin,ua:navigator.userAgent,dpr:devicePixelRatio,view:[innerWidth,innerHeight],visible:document.visibilityState})});
addEventListener('DOMContentLoaded',()=>new MutationObserver(()=>{const b=document.getElementById('bootbar'),s=b?b.getAttribute('aria-valuenow')+' '+b.querySelector('.tip').textContent+' '+document.getElementById('boot').className:'gone';
if(s===last)return;last=s;log.push([Math.round(performance.now()),s]);if(s.includes('leaving')&&!asked)asked=ask();if(s==='gone')setTimeout(()=>send(true),800)}).observe(document.body,{childList:true,subtree:true,attributes:true}));
})()</script>"""


def page(sim):
    base = (sim / "hub_e01on.html").read_text(encoding="utf-8")
    head = re.search(r'(<link id="-gd-engine-icon"[\s\S]*?)</head>', base)[1]
    config = re.search(r"const GODOT_CONFIG = (\{.*?\});", base)[1]
    html = (GAME / "web/boot_shell.html").read_text(encoding="utf-8")
    for a, b in (("$GODOT_PROJECT_NAME", "超能学院"), ("$GODOT_HEAD_INCLUDE", SPY + head), ("$GODOT_URL", "index.js"), ("$GODOT_CONFIG", config), ("$GODOT_THREADS_ENABLED", "false")):
        html = html.replace(a, b)
    return html.encode()


class Handler(http.server.SimpleHTTPRequestHandler):
    html, got = b"", []

    def do_GET(self):
        if self.path.split("?")[0] == "/boot.html":
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(self.html)))
            self.end_headers()
            self.wfile.write(self.html)
        else:
            super().do_GET()

    def do_POST(self):
        self.got.append(json.loads(self.rfile.read(int(self.headers["Content-Length"]))))
        self.send_response(204)
        self.end_headers()

    def log_message(self, *_):
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("site", type=Path)
    ap.add_argument("--serial", default="1614ce4a")
    ap.add_argument("--browser", default="com.ume.browser.hs")
    ap.add_argument("--shots", action="store_true")
    a = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    kernel, handle = route.take_mutex(0, a.serial)
    phone = route.Phone(a.serial, a.browser)
    Handler.html = page(a.site.resolve())
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), partial(Handler, directory=str(a.site.resolve())))
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    try:
        phone.open(srv.server_port, f"/boot.html?t={int(time.time())}")
        t0, n = time.time(), 0
        while time.time() - t0 < 100 and not Handler.got:
            if a.shots:
                phone.shot(OUT / f"s{n:02d}.png")
                n += 1
            time.sleep(0.3 if a.shots else 0.5)
        phone.shot(OUT / "end.png")
        phone.info["after"] = phone.state()
    finally:
        phone.adb("shell", f"am force-stop {a.browser}", check=False)
        phone.close()
        kernel.ReleaseMutex(ctypes.c_void_p(handle))
        srv.shutdown()
    print(json.dumps(phone.info, ensure_ascii=False))
    if not Handler.got:
        raise SystemExit("页面没报结果")
    r = Handler.got[-1]
    (OUT / "report.json").write_text(json.dumps(r, ensure_ascii=False), encoding="utf-8")
    print(r["ua"], r["dpr"], r["view"])
    for i, (t, s) in enumerate(r["log"]):
        if i in (0, len(r["log"]) - 1) or re.sub(r"^\d+", "", s) != re.sub(r"^\d+", "", r["log"][i - 1][1]):
            print(f"{t / 1000:.2f}s {s}")
    print("页面线程卡住的时段", r["main"])
    print("告警", r["warn"][:12])
    if r["gaps"]:
        g = sorted(x[1] for x in r["gaps"]["g"])
        print(f"画面线程 画布 {r['gaps']['w']}x{r['gaps']['h']} 帧数 {len(g)} 中位 {g[len(g) // 2]} p95 {g[int(len(g) * .95)]} p99 {g[int(len(g) * .99)]} 最长 {g[-1]}，超过 60ms {[[round(x[0] + r['gaps']['at'] - r['at']), x[1]] for x in r['gaps']['g'] if x[1] > 60][:40]}（时刻已换算到页面时间）")
    late = r["gaps"] and sorted(x[1] for x in r["gaps"]["g"])
    if r["log"][-1][1] != "gone" or not late or late[int(len(late) * .99)] > 60:
        raise SystemExit("FAIL 没走完，或者画面线程 p99 超过 60 毫秒")
    print("PASS")


if __name__ == "__main__":
    main()

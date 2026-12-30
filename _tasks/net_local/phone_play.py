"""手机联机试玩：电脑上开服务端和网页包，手机上点「修仙联机测试」就能玩。开着一直服务，Ctrl+C 停。

用法（在 xiuxian-RPG/ 下）：
  python -X utf8 游戏源码/_tasks/net_local/phone_play.py --site artifacts/web-pf58/site_sim/<站点> [--serial 1614ce4a] [--store phone-play] [--launch]
手机要插着数据线（走 adb reverse，拔线重插后本脚本会自动重接）。进度存在 artifacts/<store>，关掉再开还在。
同一个房间里再开电脑客户端：start-game.ps1 --server=http://127.0.0.1:<启动时打印的服务端端口> --debug-player=pc
只监听本机回环地址。页面报错和帧率写到 artifacts/<store>/page.log。
"""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import threading
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SERVER = Path(os.environ.get("PF_SERVER") or ROOT / "服务端/xiuxian-server")
PORT = 39484          # 写死在手机壳里（phone_shell/build_apk.py）
APP = "com.xiuxian.mptest"
# 页面侧只记三样：报错、丢显卡上下文、每 10 秒的帧率和最长一帧
NOTE = """<script>(()=>{const post=o=>fetch('/note',{method:'POST',body:JSON.stringify(o)}).catch(()=>{});
addEventListener('error',e=>post({error:String(e.message),at:e.filename+':'+e.lineno}));
addEventListener('unhandledrejection',e=>post({reject:String(e.reason)}));
addEventListener('webglcontextlost',()=>post({lost:1}),true);
const ce=console.error;console.error=(...a)=>{ce(...a);post({log:a.join(' ').slice(0,600)})};
let n=0,over=0,worst=0,last=0,t0=performance.now();
const tick=t=>{if(last){const d=t-last;n++;if(d>worst)worst=d;if(d>50)over++}last=t;
if(t-t0>10000){post({fps:+(n*1000/(t-t0)).toFixed(1),worst:Math.round(worst),over50:over,hidden:document.hidden});n=over=worst=0;t0=t}requestAnimationFrame(tick)};requestAnimationFrame(tick);
if(!Object.hasOwn)Object.hasOwn=(o,k)=>Object.prototype.hasOwnProperty.call(o,k)})()</script>"""


def bundle_boot():
    return subprocess.run(["node", "node_modules/esbuild/bin/esbuild", HERE.parent / "web_probe/route_boot.ts", "--bundle", "--platform=browser",
                           "--format=iife", "--target=es2020"], cwd=ROOT / "服务端/xiuxian-server", check=True, capture_output=True).stdout


def page(site, game):
    html = (site / "index.html").read_text(encoding="utf-8")
    html, a = re.subn(r'(const GODOT_CONFIG = \{"args":)\[[^\]]*\]', lambda m: m[1] + json.dumps(["--e01-on", "--", *game]), html)
    html, b = re.subn(r'(<script\b[^>]*\bsrc="index\.js"[^>]*>)', lambda m: NOTE + '<script src="play_boot.js"></script>' + m[1], html, count=1)
    if a != 1 or b != 1:
        sys.exit("站点里的 index.html 和预期不一样")
    return html


def serve(site, html, boot, room_port, log):
    lock = threading.Lock()

    class Handler(SimpleHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".wasm": "application/wasm"}

        def body(self, data, kind, code=200, extra=()):
            self.send_response(code)
            for k, v in (("Content-Type", kind), ("Content-Length", str(len(data))), *extra):
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(data)

        def end_headers(self):
            self.send_header("Cache-Control", "no-cache")
            super().end_headers()

        def relay(self):
            # 撮合请求和 WebSocket 原样转给服务端，只搬字节
            with socket.create_connection(("127.0.0.1", room_port), timeout=10) as up:
                up.settimeout(None)
                for s in (up, self.connection):
                    s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                live = "Upgrade" in self.headers
                head = [f"{self.command} {self.path} HTTP/1.1"] + [f"{k}: {v}" for k, v in self.headers.items() if live or k.lower() != "connection"]
                if not live:
                    head.append("Connection: close")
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
                worker = threading.Thread(target=back, daemon=True)
                worker.start()
                if live:
                    try:
                        while data := self.rfile.read1(65536):
                            up.sendall(data)
                    except OSError:
                        pass
                else:
                    worker.join(30)

        def do_GET(self):
            if "Upgrade" in self.headers:
                return self.relay()
            path, _, query = self.path.partition("?")
            if path == "/" and "seat=" not in query:
                return self.body(b"", "text/plain", 302, [("Location", "/?seat=" + self.server.seat)])
            if path == "/":
                return self.body(html.encode(), "text/html; charset=utf-8")
            if path == "/play_boot.js":
                return self.body(boot, "text/javascript")
            super().do_GET()

        def do_POST(self):
            if self.path != "/note":
                return self.relay()
            data = self.rfile.read(min(int(self.headers.get("Content-Length") or 0), 65536)).decode("utf-8", "replace")
            with lock, open(log, "a", encoding="utf-8") as f:
                f.write(time.strftime("%m-%d %H:%M:%S ") + data + "\n")
            self.body(b"", "text/plain", 204)

        def log_message(self, *_):
            pass

    class Server(ThreadingHTTPServer):
        daemon_threads = True
        allow_reuse_address = False
    return Server(("127.0.0.1", PORT), partial(Handler, directory=str(site)))


def adb(serial, *a):
    cmd = ["adb", "-s", serial, *a]
    try:
        return subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace", timeout=30)
    except subprocess.TimeoutExpired:      # 数据线抖一下 adb 会挂住，别连服务端一起带走，下一轮再接
        return subprocess.CompletedProcess(cmd, 1, "", "adb 没回话")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--site", required=True)
    ap.add_argument("--serial", default="1614ce4a")
    ap.add_argument("--store", default="phone-play")
    ap.add_argument("--room-port", type=int, default=39485)
    ap.add_argument("--seat", default="phone")
    ap.add_argument("--game", default="", help="额外的游戏参数")
    ap.add_argument("--server-arg", action="append", default=[])
    ap.add_argument("--launch", action="store_true", help="起好后在手机上打开")
    a = ap.parse_args()
    site = Path(a.site).resolve()
    keep = ROOT / "artifacts" / a.store
    keep.mkdir(parents=True, exist_ok=True)
    log = open(keep / "server.log", "a", encoding="utf-8")
    room = subprocess.Popen([shutil.which("node"), "--import", "tsx", str(HERE / "play_server.mjs"), f"--port={a.room_port}", f"--store={a.store}", *a.server_arg],
                            cwd=SERVER, stdout=log, stderr=subprocess.STDOUT)
    try:
        for _ in range(240):
            if room.poll() is not None:
                sys.exit(f"服务端没起来，见 {keep / 'server.log'}")
            with socket.socket() as s:
                if s.connect_ex(("127.0.0.1", a.room_port)) == 0:
                    break
            time.sleep(0.5)
        web = serve(site, page(site, a.game.split()), bundle_boot(), a.room_port, keep / "page.log")
        web.seat = a.seat
        threading.Thread(target=web.serve_forever, daemon=True).start()
        print(f"服务端 {a.room_port}，网页 http://127.0.0.1:{PORT}/，进度在 {keep}", flush=True)
        launched = False
        while room.poll() is None:
            if f"tcp:{PORT}" not in adb(a.serial, "reverse", "--list").stdout:
                if adb(a.serial, "reverse", f"tcp:{PORT}", f"tcp:{PORT}").returncode == 0:
                    print("手机已接上", flush=True)
                    if a.launch and not launched:
                        launched = True
                        adb(a.serial, "shell", f"am force-stop {APP}; input keyevent WAKEUP; am start -n {APP}/.Main")
            time.sleep(5)
        print("服务端退出了", room.returncode, flush=True)
    except KeyboardInterrupt:
        pass
    finally:
        subprocess.run(["taskkill", "/PID", str(room.pid), "/T", "/F"], capture_output=True)
        adb(a.serial, "reverse", "--remove", f"tcp:{PORT}")


main()

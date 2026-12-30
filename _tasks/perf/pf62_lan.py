"""PF-62 仅回环的有窗口 Edge 测试。HTTP 用 .test 模拟非安全上下文，不能替代局域网验收。每次命令使用新临时档，--pages 2 在同一档重开一页测热缓存。"""
import argparse
import base64
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import select
import socket
import ssl
import subprocess
import sys
from urllib.parse import unquote, urlsplit

HERE = Path(__file__).resolve().parent
WEB = HERE.parent / "web_probe"
CERT = HERE.parents[2] / "artifacts/pf60/cert"
# 监听目标和来源均硬限制为 IPv4 回环，测试域名只在本次临时浏览器进程内解析。
LOOPBACK = "127.0.0.1"
TEST_NAME = "pf62.test"
spec = importlib.util.spec_from_file_location("pf62_route", WEB / "route_probe.py")
route = importlib.util.module_from_spec(spec)
spec.loader.exec_module(route)


def change(text, old, new):
    if text.count(old) != 1:
        raise ValueError("原探针已变化，请核对 " + old[:70])
    return text.replace(old, new)


# 页面没到首报时仅输出固定故障分类，避免把地址、账号或房间参数写入诊断。
DIAGNOSTIC = """<script>(() => {
  const kind = e => ['randomUUID','subtle','SecurityError','WebAssembly','WebGL','IndexedDB',
    'CORS','TypeError','ReferenceError','SyntaxError','fetch','network'].find(s=>String(e).includes(s)) || 'other';
  let left = 8;
  const send = type => {
    if (left-- > 0) fetch('/report', {method:'POST', body:JSON.stringify({seg:'pf62_diag', type})}).catch(()=>{});
  };
  addEventListener('unhandledrejection', e => send(kind(e.reason)));
  addEventListener('error', e => send(e.message ? kind(e.message) : 'resource'), true);
  addEventListener('securitypolicyviolation', () => send('CSP'));
  send(isSecureContext ? 'secure' : 'insecure');
  // 只读取原模板已写出的缺失项，避免再次调用引擎探测或绕开启动条件。
  if (!isSecureContext) addEventListener('DOMContentLoaded', () => {
    const message = document.getElementById('status-notice')?.textContent || '';
    if (message.includes('Secure Context - Check web server configuration (use HTTPS)'))
      send('missing_secure_context');
  }, {once:true});
})();</script>"""


def observer(origin):
    # 沿用 PF-66 已有的同源资源时序和缓存旁听。用同一段回调间隔分别统计整窗、与下载交叠的帧。
    js = (WEB / "pf66_observer.js").read_text(encoding="utf8")
    js = change(js, 'location.hostname !== "127.0.0.1"', "location.origin !== " + json.dumps(origin))
    js = change(js, "function gaps(rows) {", "function gaps(rows, all) {")
    js = change(js, "if (!spans.length)", "if (!all && !spans.length)")
    js = change(js, "if (spans.some(", "if (all || spans.some(")
    js = change(js, "n:n, p95:", """n:n, p50:values[Math.floor((n-1)*0.5)], p99:values[Math.floor((n-1)*0.99)],
      over33:values.filter(v=>v>33).length, over50:values.filter(v=>v>50).length, p95:""")
    js = change(js, "download_raf:gaps(rows)", """download_raf:gaps(rows), window_raf:gaps(rows,true),
        secure:isSecureContext, origin:location.origin, hidden:inactive""")
    # 轻量路径不改引擎脚本，不扫描虚拟文件系统；保留 PF-66 的空值语义。
    js = change(js, "window.__pf66sizes() || null", "null")
    js = change(js, "var store = null", """var inactive = document.hidden;
  document.addEventListener("visibilitychange", () => { inactive ||= document.hidden; });
  var store = null""")
    return "<script>" + js + "</script>"


def pin():
    # 只提取现有公钥指纹，不导入证书，不改系统信任或正常浏览器档。
    code = """const c = require('crypto'), fs = require('fs');
const cert = new c.X509Certificate(fs.readFileSync(process.argv[1]));
if (!cert.checkIP(process.argv[2])) throw Error('证书未覆盖本机地址');
console.log(c.createHash('sha256').update(cert.publicKey.export({format:'der',type:'spki'})).digest('base64'))"""
    value = subprocess.check_output(["node", "-e", code, CERT / "cert.pem", LOOPBACK], text=True).strip()
    if len(base64.b64decode(value, validate=True)) != 32:
        raise ValueError("证书公钥摘要异常")
    return "--ignore-certificate-errors-spki-list=" + value


def allowed(method, path, headers, authority, origin):
    # 不接受跨源表单、外站资源、重绑定的主机名或重复头。非安全上下文可能不带 Sec-Fetch-Site。
    if headers.get_all("Host") != [authority] or method not in ("GET", "POST"):
        return False
    if not path.startswith("/") or path.startswith("//") or "\\" in path:
        return False
    origins = headers.get_all("Origin", [])
    if origins and origins != [origin]:
        return False
    ref = headers.get_all("Referer", [])
    if ref and (len(ref) != 1 or not ref[0].startswith(origin + "/")):
        return False
    if headers.get("Sec-Fetch-Site", "none") not in ("none", "same-origin"):
        return False
    if "Transfer-Encoding" in headers or len(headers.get_all("Content-Length", [])) > 1:
        return False
    size = headers.get("Content-Length", "0")
    if not re.fullmatch(r"[0-9]{1,7}", size) or int(size) > 1048576:
        return False
    if method == "POST" or "Upgrade" in headers:
        return origins == [origin]
    # 只有新开导航没有引用页；其余请求须来自同一测试页。
    return bool(ref or origins or path.startswith(route.PAGE + "?"))


def relay(handler, port):
    # TLS 套接字不能同时在两个线程中读写。同线程转发升级流，先消费已解密的记录。
    client = handler.connection
    handler.close_connection = True
    upgrade = "Upgrade" in handler.headers
    with socket.create_connection(("127.0.0.1", port), timeout=10) as upstream:
        lines = [f"{handler.command} {handler.path} HTTP/1.1"]
        lines.extend(f"{k}: {v}" for k, v in handler.headers.items() if upgrade or k.lower() != "connection")
        if not upgrade:
            lines.append("Connection: close")
        upstream.sendall(("\r\n".join(lines) + "\r\n\r\n").encode("latin1"))
        count = int(handler.headers.get("Content-Length", "0"))
        if count:
            upstream.sendall(handler.rfile.read(count))
        upstream.settimeout(30)
        client.settimeout(30)
        while True:
            if not upgrade:
                ready = [upstream]
            elif isinstance(client, ssl.SSLSocket) and client.pending():
                ready = [client]
            else:
                ready, _, _ = select.select([client, upstream], [], [], 60)
                if not ready:
                    return
            for side in ready:
                block = side.recv(65536)
                if not block:
                    return
                (client if side is upstream else upstream).sendall(block)


def install(opts):
    port = 8181 if opts.https else 8180
    # 同为 HTTP，回环字面地址是安全上下文，临时域名不是，不能从协议推断启动条件。
    secure = opts.https or getattr(opts, "http_loopback", False)
    host = f"{LOOPBACK if secure else TEST_NAME}:{port}"
    origin = ("https://" if opts.https else "http://") + host
    tls = None
    if opts.https:
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(CERT / "cert.pem", CERT / "key.pem")
    # 禁止隔离页将其他主机名解析到外站，HTTPS 只允许测试证书这一枚公钥。
    resolver = f"MAP {TEST_NAME} {LOOPBACK}, MAP * ~NOTFOUND, EXCLUDE {LOOPBACK}"
    flags = ["--host-resolver-rules=" + resolver]
    if tls:
        flags.append(pin())
    root = opts.site.resolve(strict=True)
    manifest = (root / "content_manifest.json").read_bytes()
    if json.loads(manifest).get("root") != "content/":
        raise ValueError("只接受同源 content/ 站点")
    source = {"origin": origin, "secure": secure, "pinned": opts.https, "loopback_only": True, "manifest": hashlib.sha256(manifest).hexdigest()}
    with (root / "index.pck").open("rb") as f:
        source["pck"] = hashlib.file_digest(f, "sha256").hexdigest()
    route.HOOK = change(route.HOOK, "window.__mem_snap = () =>",
                        "window.__pf66wasm = () => M.wasm ? M.wasm.buffer.byteLength : null; window.__mem_snap = () =>")
    route.HOOK = DIAGNOSTIC + route.HOOK + observer(origin)
    bundle = route.bundle_boot
    # 仅替换内存中的测试引导脚本，精确到协议和端口，不能回落到默认房间。
    route.bundle_boot = lambda: change(bundle().decode(), 'location.hostname === "127.0.0.1"',
                                       "location.origin === " + json.dumps(origin)).encode()
    route.split_maps = lambda _: ["city"] * opts.pages

    class Edge:
        def __getattr__(self, name):
            return getattr(subprocess, name)

        def Popen(self, cmd, **kw):
            if cmd[0] == route.EDGE:
                prefix = f"http://127.0.0.1:{port}"
                if not cmd[-1].startswith(prefix + route.PAGE) or not any(str(v).startswith("--user-data-dir=") for v in cmd):
                    raise ValueError("只允许临时档打开本次测量页")
                cmd = [*cmd[:-1], "--no-proxy-server", "--disable-background-networking", *flags,
                       origin + cmd[-1][len(prefix):]]
            return subprocess.Popen(cmd, **kw)

    route.subprocess = Edge()

    class Server(route.ThreadingHTTPServer):
        # 先核对来源，再在请求线程处理握手，避免一个空连接占用所有下载任务。
        def verify_request(self, request, address):
            return address[0] == LOOPBACK and request.getsockname()[0] == LOOPBACK

        def process_request_thread(self, request, address):
            request.settimeout(30)
            if tls:
                try:
                    request = tls.wrap_socket(request, server_side=True)
                except OSError:
                    request.close()
                    return
            super().process_request_thread(request, address)

    class Run(route.Run):
        def __init__(self, *args):
            self.gets = []
            route.ThreadingHTTPServer = self.make_server
            super().__init__(*args)

        def make_server(run, addr, handler):
            class Handler(handler.func):
                # 按固定类别记录入口状态，既能看见首个失败请求，又不输出请求参数和原始报错。
                def log_request(self, code="-", size="-"):
                    path = getattr(self, "path", "").split("?")[0]
                    known = (route.PAGE, "/route_boot.js", "/index.js", "/index.wasm", "/index.pck",
                             "/content_manifest.json", "/done.html")
                    if path in known or code != 200:
                        label = path if path in known else ("report" if path == "/report" else "other")
                        print("PF62 HTTP", label, code, flush=True)

                def parse_request(self):
                    if not super().parse_request():
                        return False
                    if not allowed(self.command, self.path, self.headers, host, origin):
                        self.send_error(403)
                        return False
                    return True

                def end_headers(self):
                    ws = "wss" if tls else "ws"
                    self.send_header("Content-Security-Policy", f"connect-src 'self' {ws}://{host} blob: data:")
                    super().end_headers()

                def list_directory(self, path):
                    self.send_error(403)

                def relay(self):
                    try:
                        print("PF62 转发", "WS" if "Upgrade" in self.headers else "POST", flush=True)
                        relay(self, run.room_port)
                    except OSError as exc:
                        print("PF62 转发失败", type(exc).__name__, flush=True)
                        self.close_connection = True

                def do_GET(self):
                    path = unquote(urlsplit(self.path).path)
                    if "Upgrade" not in self.headers:
                        if path == route.PAGE:
                            if self.path not in run.urls:
                                return self.send_error(403)
                        elif path not in ("/route_boot.js", "/done.html"):
                            p = Path(self.translate_path(self.path))
                            if not p.is_file() or p.resolve() != p or root not in p.parents:
                                return self.send_error(404)
                            if path.startswith("/content/") or path == "/content_manifest.json":
                                run.gets.append(path)
                    super().do_GET()

            return Server((LOOPBACK, port), route.partial(Handler, directory=str(root)))

        def take(self, data):
            # 启动前的日志在进程超时时也应可见。只显示受控枚举，拒绝复制第三方报错中的明文参数。
            if data.get("seg") == "pf62_diag":
                key = data.get("type")
                if key == "missing_secure_context" and not secure:
                    self.bad = "模板未启动：原页提示缺少 Secure Context，需 HTTPS。非安全上下文未进入引擎。"
                    self.events.append({"seg": "pf62_diag", "type": key})
                    print("PF62", self.bad, flush=True)
                    self.done.set()
                    return
                kinds = ("secure", "insecure", "CSP", "resource", "randomUUID", "subtle", "SecurityError",
                         "WebAssembly", "WebGL", "IndexedDB", "CORS", "TypeError", "ReferenceError",
                         "SyntaxError", "fetch", "network")
                print("PF62 页面", key if key in kinds else "other", flush=True)
                return
            if data.get("seg") == "js_error":
                data = {"seg": "js_error", "text": "页面错误，见 PF62 分类"}
            if data.get("seg") == "beat" and not self.segs:
                print("PF62 等待首报", data.get("page_ms"), "ms", flush=True)
            if data.get("seg") not in ("beat", "log", "js_error", "ctx_lost"):
                data["pf62_gets"], self.gets = self.gets, []
                info = data.get("pf66") or {}
                if info.get("origin") != origin or info.get("secure") != secure or info.get("hidden"):
                    self.bad = self.bad or "来源、安全上下文或页面前台状态不符"
                if data["seg"] == "boot":
                    data["pf62_source"] = source
                if data["seg"] == "city.near" and not data.get("content_probe"):
                    self.bad = self.bad or "缺少真实取图回报"
            super().take(data)

    route.Run = Run
    return origin


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--site", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    protocol = ap.add_mutually_exclusive_group()
    protocol.add_argument("--https", action="store_true")
    protocol.add_argument("--http-loopback", action="store_true", help="HTTP 回环字面地址，预期为安全上下文")
    ap.add_argument("--pages", type=int, choices=range(1, 11), default=1)
    ap.add_argument("--rounds", type=int, choices=range(1, 11), default=1)
    ap.add_argument("--secs", type=float, default=6)
    ap.add_argument("--timeout", type=int, default=250)
    ap.add_argument("--trace-view-links", action="store_true")
    opts = ap.parse_args()
    if not 0.5 <= opts.secs <= 60 or opts.timeout <= 0:
        ap.error("采样时长须在 0.5～60 秒之间，超时须为正数")
    if opts.out.exists() or opts.out.with_suffix(".room.log").exists():
        ap.error("请使用新的结果名")
    print("PF62 仅本机回环，局域网未验", install(opts), flush=True)
    sys.argv[1:] = ["--site", str(opts.site), "--out", str(opts.out), "--target", "edge", "--maps", "city",
                    "--rounds", str(opts.rounds), "--secs", str(opts.secs), "--timeout", str(opts.timeout),
                    "--args=--mr-reveal --mr-first-only --mr-content-trace"]
    if opts.trace_view_links:
        sys.argv.append("--trace-view-links")
    return route.main()


if __name__ == "__main__":
    raise SystemExit(main())

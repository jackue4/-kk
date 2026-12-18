"""PF-60 探针用的本机静态服务（只给主控做浏览器实测用，不进游戏、不进导出包）。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/content_pack/serve_pf60.py --dir <目录> [--port 8760] [--bind 127.0.0.1|0.0.0.0]
         [--https] [--no-coi]

- 默认只听 127.0.0.1（localhost 环境）。测「局域网 HTTP」时加 --bind 0.0.0.0，用本机局域网 IP 访问
  （启动时会打印本机的 IP 列表）；测 HTTPS 时加 --https（自签证书，首次运行用 openssl 生成到
  artifacts/pf60/cert/，浏览器会提示证书不受信任，手动点「继续前往」）。
- 默认发 COOP / COEP 头（Cross-Origin-Opener-Policy: same-origin、Cross-Origin-Embedder-Policy:
  require-corp），让安全上下文里 crossOriginIsolated 为真，页面能用 performance.measureUserAgentSpecificMemory()
  量到「含 ArrayBuffer、内存文件系统在内的整页内存」。--no-coi 关掉做对照。
- 所有响应 Cache-Control: no-store，避免 HTTP 缓存掺进读数。
- 测试数据路由（不落盘）：
    /blob/<任意名>.bin?mb=<兆>&kbps=<限速 KB/s，可省略>&seed=<整数>
  返回 <mb> MiB 的伪随机字节（不可压缩，同一 seed 内容固定），可按 kbps 限速，模拟真实下载速度。
- .wasm 给 application/wasm，.js / .mjs 给 text/javascript，.pck 给 application/octet-stream。
"""
import argparse
import os
import random
import socket
import ssl
import subprocess
import sys
import time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

MiB = 1048576
_BLOB_CACHE = {}


def blob_bytes(mb, seed):
    key = (mb, seed)
    if key not in _BLOB_CACHE:
        rnd = random.Random(seed)
        _BLOB_CACHE[key] = rnd.randbytes(int(mb * MiB))
    return _BLOB_CACHE[key]


class Handler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".mjs": "text/javascript",
                      ".wasm": "application/wasm", ".pck": "application/octet-stream", ".bin": "application/octet-stream"}
    coi = True

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        if self.coi:
            self.send_header("Cross-Origin-Opener-Policy", "same-origin")
            self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
            self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        super().end_headers()

    def do_GET(self):
        u = urlparse(self.path)
        if u.path.startswith("/blob/"):
            q = parse_qs(u.query)
            mb = float(q.get("mb", ["16"])[0])
            kbps = float(q.get("kbps", ["0"])[0])
            seed = int(q.get("seed", ["60"])[0])
            data = blob_bytes(mb, seed)
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            chunk = 64 * 1024
            t0 = time.perf_counter()
            try:
                for i in range(0, len(data), chunk):
                    self.wfile.write(data[i:i + chunk])
                    if kbps > 0:
                        # 按累计字节限速：到这一块为止应当用掉的时间
                        due = (i + chunk) / (kbps * 1024.0)
                        lag = due - (time.perf_counter() - t0)
                        if lag > 0:
                            time.sleep(lag)
            except (BrokenPipeError, ConnectionResetError):
                pass
            return
        return super().do_GET()

    def log_message(self, fmt, *args):
        sys.stdout.write("%s %s\n" % (time.strftime("%H:%M:%S"), fmt % args))
        sys.stdout.flush()


def lan_ips():
    ips = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ips.add(info[4][0])
    except OSError:
        pass
    return sorted(ip for ip in ips if not ip.startswith("127."))


def ensure_cert(cert_dir, ips):
    cert_dir.mkdir(parents=True, exist_ok=True)
    cert, key = cert_dir / "cert.pem", cert_dir / "key.pem"
    if cert.exists() and key.exists():
        return cert, key
    san = ",".join(["DNS:localhost", "IP:127.0.0.1"] + ["IP:" + ip for ip in ips])
    cmd = ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", str(key), "-out", str(cert),
           "-days", "30", "-subj", "/CN=pf60-local", "-addext", "subjectAltName=" + san]
    try:
        subprocess.run(cmd, check=True, capture_output=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        raise SystemExit("生成自签证书失败（需要 PATH 里有 openssl，Git Bash 自带）：%s" % exc)
    return cert, key


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--port", type=int, default=8760)
    ap.add_argument("--bind", default="127.0.0.1")
    ap.add_argument("--https", action="store_true")
    ap.add_argument("--no-coi", action="store_true")
    ap.add_argument("--cert-dir", default=str(Path("artifacts") / "pf60" / "cert"))
    a = ap.parse_args()
    Handler.coi = not a.no_coi
    httpd = ThreadingHTTPServer((a.bind, a.port), partial(Handler, directory=a.dir))
    ips = lan_ips()
    scheme = "http"
    if a.https:
        cert, key = ensure_cert(Path(a.cert_dir), ips)
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(str(cert), str(key))
        httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
        scheme = "https"
    print("PF-60 服务：目录 %s，%s://%s:%d/，COOP/COEP %s" % (os.path.abspath(a.dir), scheme, a.bind, a.port,
                                                              "开" if Handler.coi else "关"))
    if a.bind == "0.0.0.0":
        for ip in ips:
            print("  局域网地址：%s://%s:%d/" % (scheme, ip, a.port))
    print("  本机地址：%s://localhost:%d/" % (scheme, a.port))
    sys.stdout.flush()
    httpd.serve_forever()


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()

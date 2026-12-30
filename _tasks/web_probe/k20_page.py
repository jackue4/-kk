"""PF-182：在 K20 的 WebView 测试宿主里打开一张小测试页，等它把结果 POST 回来。手机设置的保存和还原沿用 k20_route。

用法（在 xiuxian-RPG/ 下）：python -I -X utf8 游戏源码/_tasks/web_probe/k20_page.py <页面.html> [等待秒数]
页面把结果 fetch('/report', {method:'POST', body: JSON.stringify(...)})，里面带 done:true 就结束。
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import importlib.util
import json
from pathlib import Path
import sys
import threading

spec = importlib.util.spec_from_file_location("k20_route", Path(__file__).with_name("k20_route.py"))
k = importlib.util.module_from_spec(spec)
spec.loader.exec_module(k)


def main():
    page = Path(sys.argv[1]).read_bytes()
    done = threading.Event()

    class Handler(BaseHTTPRequestHandler):
        def send(self, body, kind="text/plain"):
            self.send_response(200)
            self.send_header("Content-Type", kind + "; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            self.send(page if self.path.startswith("/go/") else b"", "text/html")

        def do_POST(self):
            data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            print(json.dumps(data, ensure_ascii=False), flush=True)
            self.send(b"")
            if data.get("done"):
                done.set()

        def log_message(self, *_):
            pass

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    phone = k.K20Phone(k.SERIAL, k.HOST)
    try:
        phone.open(server.server_port, k.GO)
        if not done.wait(float(sys.argv[2]) if len(sys.argv) > 2 else 60):
            print("超时，页面没有报完", flush=True)
            return 1
    finally:
        phone.close()
        server.shutdown()
    return 0


if __name__ == "__main__":
    sys.exit(main())
